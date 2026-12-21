import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/analytics/analytics.dart';
import '../core/l10n/l10n_ext.dart';
import '../core/router/routes.dart';
import '../data/database/database.dart' show Connection;
import '../data/database/tables/connections.dart';
import '../data/repositories/connection_repo.dart';
import '../engine/engine_providers.dart';
import '../engine/engine_status.dart';
import '../features/people/people_client.dart' show peopleClientProvider;
import '../features/people/people_hub.dart' show peopleForgetOn, peopleOnKey, peopleOnProvider;
import '../features/people/people_row.dart';
import '../features/pro/pro.dart';
import '../features/pro/pro_screen.dart';
import '../l10n/app_localizations.dart';
import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../mqtt/endpoint.dart';
import '../mqtt/mqtt_status.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import 'founder.dart';
import 'founder_ui.dart';
import 'remote_phones.dart';
import 'remote_setup.dart';
import 'z2m_seen.dart';

/// Step 1 of remote control, ZigDash Engine on the hub, as far as this
/// phone can tell right now.
enum RemoteEngineStep {
  /// On the hub.
  installed,

  /// Connected, and it isn't there: it can be installed (free).
  install,

  /// Connected, and this Zigbee2MQTT can't run it.
  tooOld,

  /// Connected, the hub hasn't said yet.
  checking,

  /// Connected through Zigbee2MQTT's page, and the Engine there is from
  /// before the page door: "Update the Engine".
  update,

  /// Connected through Zigbee2MQTT's page, and the Engine can't be
  /// reached there: remote control needs the broker's details.
  needsBroker,

  /// Not connected; it was there when this phone last saw the hub.
  seenBefore,

  /// Not connected, and nothing certain is kept: not there, too old and
  /// never looked are one stored value, so the page claims none of them.
  unknown,
}

RemoteEngineStep remoteEngineStep({
  required bool connected,
  required HubEnginePhase? phase,
  required bool seenInstalled,
}) {
  if (!connected) {
    return seenInstalled ? RemoteEngineStep.seenBefore : RemoteEngineStep.unknown;
  }
  return switch (phase) {
    HubEnginePhase.running ||
    HubEnginePhase.paused ||
    HubEnginePhase.stoppedSelf => RemoteEngineStep.installed,
    HubEnginePhase.tooOld => RemoteEngineStep.tooOld,
    HubEnginePhase.notInstalled ||
    HubEnginePhase.needsConsent => RemoteEngineStep.install,
    HubEnginePhase.needsUpdate => RemoteEngineStep.update,
    // Never checking: a page home that fell back would spin for good.
    HubEnginePhase.needsBroker => RemoteEngineStep.needsBroker,
    _ => RemoteEngineStep.checking,
  };
}

/// What the Remote control page shows (3.4.4, docs/design/remote-tab.md).
/// Every state is decided before anything is tapped. A founder's pass
/// (founders-pass.md) counts as Pro while it runs; once it ends the page
/// says so ([RemoteState.passEnded]), and once the relay deleted the Home,
/// that ([RemoteState.deleted]). [hubHasRemote]: a hub heard now says
/// remote control is set up on it; [startOver]: the person said yes to
/// starting it over on this visit.
RemoteState remoteStateOf({
  required bool fits,
  required bool sold,
  required bool on,
  required bool pro,
  required bool connected,
  required bool atHome,
  required RemoteEngineStep engine,
  bool founder = false,
  bool passEnded = false,
  bool deleted = false,
  bool hubHasRemote = false,
  bool startOver = false,
}) {
  if (!fits) return RemoteState.unfit;
  if (on && deleted) return RemoteState.deleted;
  if (on && passEnded) return RemoteState.passEnded;
  if (on) return RemoteState.on;
  // The hub, heard now at home, has remote control and this phone has no
  // login: setting it up again would cut the other phones off. Before Pro:
  // a second phone needs none to be added.
  if (atHome && hubHasRemote && !startOver) return RemoteState.already;
  if (!sold) return RemoteState.notSold;
  if (!pro && !founder) return connected ? RemoteState.noPro : RemoteState.noProOffline;
  if (!connected) return RemoteState.proOffline;
  if (engine != RemoteEngineStep.installed) return RemoteState.noEngine;
  return atHome ? RemoteState.ready : RemoteState.away;
}

/// Homes whose Remote control page was counted as opened since the app
/// started: `remote opened` is once per app start and home.
final remoteOpenedThisLaunchProvider = Provider<Set<String>>((ref) => {});

/// Whether "See Pro" on the Remote control page was counted since the app
/// started.
final remoteSeeProThisLaunchProvider = StateProvider<bool>((ref) => false);

/// Remote control through the ZigDash relay (3.1, zigdash-3.0.md §5), and
/// from 3.4.4 the place for "away from home": how this phone reaches the
/// home now, the two ways to reach it from away, and what remote control
/// takes, with the price last.
class RemoteScreen extends ConsumerStatefulWidget {
  const RemoteScreen({
    super.key,
    required this.connectionId,
    this.from = RemoteFrom.settings,
  });

  final String connectionId;

  /// The door on the dashboard, or Settings › Home.
  final RemoteFrom from;

  @override
  ConsumerState<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends ConsumerState<RemoteScreen>
    with WidgetsBindingObserver {
  bool _busy = false;
  String? _error;
  bool _counted = false;

  /// The founder's code field is open.
  bool _codeOpen = false;
  final _code = TextEditingController();

  /// Said once remote control is on: the pass's end date.
  String? _notice;

  /// "Yes" to the Start over question, kept for this visit to the page.
  bool _startOver = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The founder status is asked again whenever the page opens; an upgrade
    // a lost connection left half done goes on.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final l10n = context.l10n;
      final messenger = ScaffoldMessenger.of(context);
      await ref.read(founderRefreshProvider)(widget.connectionId);
      if (!mounted) return;
      await resumeFounderUpgrade(ref, widget.connectionId, messenger, l10n);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _code.dispose();
    super.dispose();
  }

  /// Back in front: a sale may have ended while the app was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(proOfferProvider);
  }

  Future<void> _turnOn() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final setup = ref.read(remoteSetupProvider);
    RemoteSetupResult r;
    try {
      r = await setup.setUp(widget.connectionId, startOver: _startOver);
      if (!mounted) return;
      // The relay knows a Home the hub didn't report: the same question.
      if (r == RemoteSetupResult.homeInUse) {
        setState(() => _busy = false);
        if (!await _askStartOver() || !mounted) return;
        setState(() => _busy = true);
        r = await setup.setUp(widget.connectionId, startOver: true);
        if (!mounted) return;
      }
    } catch (_) {
      // The phone couldn't keep the login, so the hub wasn't told. Trying
      // again sets it up.
      if (!mounted) return;
      r = RemoteSetupResult.refused;
    }
    // Not reached: remote control is on all the same (the relay and this
    // phone have it); the page says so and offers Reconnect hub.
    if (r == RemoteSetupResult.ready || r == RemoteSetupResult.hubNotReached) {
      ref.read(analyticsProvider).track(const RemoteEvent(RemoteStep.turnedOn));
      ref.invalidate(remoteHomeProvider(widget.connectionId));
      ref.invalidate(mqttManagerProvider(widget.connectionId)); // the relay joins the endpoints
    }
    setState(() {
      _busy = false;
      _error = switch (r) {
        RemoteSetupResult.ready => null,
        RemoteSetupResult.hubNotReached => l10n.remoteHubNotReached,
        RemoteSetupResult.noPro => plusSoldIn(context) ? l10n.plusRemoteNeeds : l10n.remoteNeedsPro,
        RemoteSetupResult.notAtHome => _atHomeFirst(l10n),
        RemoteSetupResult.unreachable => l10n.remoteUnreachable,
        RemoteSetupResult.refused || RemoteSetupResult.homeInUse => l10n.remoteRefused,
      };
    });
  }

  /// "Other phones lose remote control. People turns off." True only on a
  /// yes, which is kept for this visit and sends nothing by itself.
  Future<bool> _askStartOver() async {
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.remoteStartOver),
        content: Text(l10n.remoteStartOverAsk),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
          FilledButton(
            key: const Key('remote-start-over-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.remoteStartOver),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return false;
    ref.read(analyticsProvider).track(const RemoteEvent(RemoteStep.startOver));
    setState(() => _startOver = true);
    return true;
  }

  /// A founder's code, at home: the relay admits the Home for the pass and
  /// the rest is the same as turning it on with Pro.
  Future<void> _redeem() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    FounderRedeemResult r;
    DateTime? ends;
    try {
      (r, ends) = await ref.read(remoteSetupProvider).redeem(widget.connectionId, _code.text);
    } catch (_) {
      // The phone couldn't keep the login or the pass: trying again, the
      // same nonce brings fresh logins for the same Home.
      r = FounderRedeemResult.refused;
    }
    if (!mounted) return;
    // Not reached: the pass is in, as in [_turnOn].
    final done = r == FounderRedeemResult.ready || r == FounderRedeemResult.hubNotReached;
    if (done) {
      ref.invalidate(remoteHomeProvider(widget.connectionId));
      ref.invalidate(founderStatusProvider(widget.connectionId));
      ref.invalidate(mqttManagerProvider(widget.connectionId)); // the relay joins the endpoints
      _code.clear();
    }
    setState(() {
      _busy = false;
      _codeOpen = !done;
      _notice = ends == null ? null : l10n.founderCodeDone(founderDate(context, ends));
      _error = switch (r) {
        FounderRedeemResult.ready => null,
        FounderRedeemResult.hubNotReached => l10n.remoteHubNotReached,
        FounderRedeemResult.wrongCode => l10n.founderCodeWrong,
        FounderRedeemResult.used => l10n.founderCodeUsed,
        FounderRedeemResult.deadline => l10n.founderCodeDeadline,
        FounderRedeemResult.revoked => l10n.founderCodeRevoked,
        FounderRedeemResult.tooMany => l10n.chatFailTooMany,
        FounderRedeemResult.notAtHome => _atHomeFirst(l10n),
        FounderRedeemResult.unreachable => l10n.remoteUnreachable,
        FounderRedeemResult.refused => l10n.remoteRefused,
      };
    });
  }

  /// The relay deleted this Home: its login here is dead. Forgotten on
  /// this phone, and the page offers remote control with Pro again.
  Future<void> _setUpAgain() async {
    setState(() => _busy = true);
    await ref.read(remoteSetupProvider).turnOff(widget.connectionId, everywhere: false);
    if (!mounted) return;
    ref.invalidate(remoteHomeProvider(widget.connectionId));
    ref.invalidate(founderStatusProvider(widget.connectionId));
    ref.invalidate(mqttManagerProvider(widget.connectionId));
    setState(() => _busy = false);
    if (ref.read(proStatusProvider) != ProStatus.unlocked) _seePro();
  }

  Future<void> _reconnectHub() async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref.read(remoteSetupProvider).reconnectHub(widget.connectionId);
    if (!mounted) return;
    // A 402 pass_ended or a 410 was kept: the page shows it.
    ref.invalidate(founderStatusProvider(widget.connectionId));
    setState(() {
      _busy = false;
      _error = switch (r) {
        RemoteSetupResult.ready => null,
        RemoteSetupResult.hubNotReached => l10n.remoteHubNotReached,
        RemoteSetupResult.notAtHome => _atHomeFirst(l10n),
        RemoteSetupResult.unreachable => l10n.remoteUnreachable,
        _ => l10n.remoteRefused,
      };
    });
  }

  /// "At home first": a home on its broker reads as before; Zigbee2MQTT's
  /// page and Home Assistant have no broker to name.
  String _atHomeFirst(AppLocalizations l10n) {
    final home = ref.read(connectionByIdProvider(widget.connectionId)).valueOrNull;
    return home == null || transportOf(home.transport) == ConnectionTransport.mqtt
        ? l10n.remoteNotAtHome
        : l10n.remoteOnAtHome;
  }

  Future<void> _turnOff() async {
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.remoteTurnOff),
        content: Text(l10n.remoteTurnOffConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.remoteTurnOff)),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    // The verifier drops its keys while this phone's relay login still
    // works: one try, a few seconds at most. Remote off goes on whatever it
    // answers: the hub turns People off with remote control.
    final login = await ref.read(remoteHomeProvider(widget.connectionId).future);
    final people = ref.read(peopleClientProvider);
    // This phone's own setting too: a forged `on:false` must not keep the keys.
    final peopleOn = ref.read(peopleOnProvider(widget.connectionId)) ||
        ref.read(sharedPreferencesProvider).getBool(peopleOnKey(widget.connectionId)) == true;
    try {
      if (login != null && (peopleOn || await people.dropWaiting(widget.connectionId))) {
        await people.dropServiceOnce(widget.connectionId, login);
      }
    } catch (_) {} // nothing here stops remote off
    // The Engine on Zigbee2MQTT's page says when it took the off; no
    // answer is said below. Any other home reads as before.
    final manager = mqttManagerProvider(widget.connectionId);
    final viaPage = ref.exists(manager) && ref.read(manager).valueOrNull?.pageDoor != null;
    final told = await ref.read(remoteSetupProvider).turnOff(widget.connectionId);
    await peopleForgetOn(ref.read(sharedPreferencesProvider), widget.connectionId);
    ref.read(analyticsProvider).track(const RemoteEvent(RemoteStep.turnedOff));
    if (viaPage && !told) messenger.showSnackBar(SnackBar(content: Text(l10n.remoteOffHubLater)));
    if (!mounted) return;
    ref.invalidate(remoteHomeProvider(widget.connectionId));
    ref.invalidate(mqttManagerProvider(widget.connectionId));
    setState(() => _busy = false);
  }

  /// `remote opened`, once per app start and home, when the page knows
  /// what it shows.
  void _count(RemoteState state, bool pro) {
    if (_counted) return;
    _counted = true;
    if (!ref.read(remoteOpenedThisLaunchProvider).add(widget.connectionId)) {
      return;
    }
    // A founder's pass adds no analytics (founders-pass.md): its ended
    // and deleted pages count as "on", as before.
    if (state == RemoteState.passEnded || state == RemoteState.deleted) {
      state = RemoteState.on;
    }
    // Called while building: the event goes out after the frame.
    final analytics = ref.read(analyticsProvider);
    final from = widget.from;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      analytics.track(
        RemoteEvent(RemoteStep.opened, pro: pro, from: from, state: state),
      );
    });
  }

  void _seePro() {
    if (!ref.read(remoteSeeProThisLaunchProvider)) {
      ref.read(remoteSeeProThisLaunchProvider.notifier).state = true;
      ref.read(analyticsProvider).track(
        RemoteEvent(RemoteStep.seePro, pro: false, from: widget.from),
      );
    }
    openPro(
      context,
      from: widget.from == RemoteFrom.door
          ? ProFrom.remoteDoor
          : ProFrom.remoteSettings,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final id = widget.connectionId;
    final homeAsync = ref.watch(connectionByIdProvider(id));
    final home = homeAsync.valueOrNull;
    final login = ref.watch(remoteHomeProvider(id));
    final on = login.valueOrNull != null;
    // The yes was for one setup: once this phone has a login (set up, a
    // founder's code, or restored), a later setup asks again.
    if (on) _startOver = false;
    final fits = home != null && remoteFits(home, ref.watch(haZ2mSeenProvider));

    // A home that can't use the relay: say so, and keep the way out for
    // one that got in before 3.4.4.
    if (homeAsync.hasValue && !fits) {
      if (login.hasValue) {
        _count(RemoteState.unfit, ref.watch(proStatusProvider) == ProStatus.unlocked);
      }
      return Scaffold(
        appBar: AppBar(title: Text(l10n.remoteTitle)),
        body: SafeArea(
          child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Only a Home Assistant home with no Zigbee2MQTT seen (and the
            // demo) is left here.
            Text(
              l10n.remoteUnfitHa,
              key: const Key('remote-unfit'),
              style: theme.textTheme.bodyLarge,
            ),
            if (on) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                key: const Key('remote-off'),
                onPressed: _busy ? null : _turnOff,
                child: Text(l10n.remoteTurnOff),
              ),
            ],
          ],
          ),
        ),
      );
    }

    final status = ref.watch(connectionStatusProvider(id)).valueOrNull;
    final connected = status == MqttStatus.connected;
    final endpoint = ref.watch(connectionEndpointProvider(id)).valueOrNull;
    final engineAsync = ref.watch(engineViewProvider(id));
    final engine = engineAsync.valueOrNull;
    // Only a hub heard now: an old report, kept by the broker or from
    // before the connection dropped, says nothing about the relay.
    final heard = connected &&
            (engine?.phase == HubEnginePhase.running ||
                engine?.phase == HubEnginePhase.stoppedSelf)
        ? engine?.report
        : null;
    final hubOnRelay = heard?.remoteConnected == true;
    final sold = ref.watch(remoteSoldForProvider(id)) || relayIsTest;
    final pro = ref.watch(proStatusProvider) == ProStatus.unlocked || relayIsTest;
    final founder = on ? ref.watch(founderStatusProvider(id)).valueOrNull : null;
    final now = ref.read(founderNowProvider)();
    final step1 = remoteEngineStep(
      connected: connected,
      phase: engine?.phase,
      seenInstalled: engineKnownInstalled(ref.watch(sharedPreferencesProvider), id),
    );
    final state = remoteStateOf(
      fits: fits,
      sold: sold,
      on: on,
      pro: pro,
      connected: connected,
      atHome: ref.watch(atHomeProvider(id)),
      engine: step1,
      founder: founder?.activeAt(now) ?? false,
      passEnded: founder?.endedAt(now) ?? false,
      deleted: founder?.deleted ?? false,
      hubHasRemote: heard?.remoteConnected != null,
      startOver: _startOver,
    );
    final atHome = ref.watch(atHomeProvider(id));
    // Installed, but no fresh word from the hub: it can't be asked whether
    // remote control is already set up, so nothing is turned on from here.
    final unheard = connected && engine?.phase == HubEnginePhase.paused;
    // Counted once the page knows its state: the home and its login are
    // read, and a connected hub has said whether the Engine is there.
    // Connected at home, with or without Pro, that means past "checking":
    // the stream's first word comes before the hub's, and would count an
    // installed Engine as missing, or a hub that has remote control as
    // "no Pro".
    if (homeAsync.hasValue &&
        login.hasValue &&
        (on || !connected || step1 != RemoteEngineStep.checking || (!pro && !atHome))) {
      _count(state, pro);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.remoteTitle)),
      body: SafeArea(
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (home != null)
            _Now(
              home: home,
              connected: connected,
              endpoint: endpoint,
              z2mVersion: connected ? engine?.hub?.version : null,
            ),
          const SizedBox(height: 16),
          // Ended or deleted: the founder line says what is true instead.
          if (state != RemoteState.passEnded && state != RemoteState.deleted) ...[
            Text(on ? l10n.remoteOnTitle : l10n.remoteIntroTitle, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(on ? l10n.remoteOnBody : l10n.remoteIntroBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
          ],
          if (state == RemoteState.deleted) ...[
            Text(
              founder?.founder == false ? l10n.remoteRemoved : l10n.founderDeleted,
              key: const Key('remote-deleted'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('remote-set-up-with-pro'),
              onPressed: _busy ? null : _setUpAgain,
              child: Text(ref.watch(plusWordsProvider) ? l10n.plusSetUp : l10n.founderSetUpWithPro),
            ),
          ] else if (state == RemoteState.passEnded) ...[
            // Reconnect hub and Phones are gone: the relay refuses both
            // until the Home moves to Pro.
            endedHomeLine(
              context,
              key: const Key('remote-pass-ended'),
              connectionId: id,
              status: founder,
              from: _proFrom,
            ),
            const SizedBox(height: 8),
            SelectableText(l10n.remoteHomeId(login.value!.homeId), style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            OutlinedButton(
              key: const Key('remote-off'),
              onPressed: _busy ? null : _turnOff,
              child: Text(l10n.remoteTurnOff),
            ),
          ] else if (state == RemoteState.on) ...[
            if (_notice != null) ...[
              Text(_notice!, key: const Key('remote-notice'), style: TextStyle(color: theme.colorScheme.primary)),
              const SizedBox(height: 8),
            ],
            // 7 days before the end, or Pro bought elsewhere: the date and
            // the way on.
            // A founder's pass only: a plus Home renews, and never shows
            // "ends soon" or "Use Pro".
            if (founder != null &&
                founder.founder &&
                founder.activeAt(now) &&
                (founder.endsSoonAt(now) || pro) &&
                founder.expiresAt != null) ...[
              FounderProLine(
                key: const Key('remote-founder-line'),
                connectionId: id,
                text: founder.endsSoonAt(now)
                    ? founderEndsOnText(l10n, founderDate(context, founder.expiresAt!), plus: ref.watch(plusWordsProvider))
                    : l10n.founderCodeDone(founderDate(context, founder.expiresAt!)),
                from: _proFrom,
              ),
              const SizedBox(height: 8),
            ],
            // Not connected, or still checking: this phone can't tell.
            if (connected && engine != null && engine.phase != HubEnginePhase.checking)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(hubOnRelay ? Icons.cloud_done_outlined : Icons.cloud_off_outlined),
                title: Text(
                  hubOnRelay
                      ? l10n.remoteHubOnline
                      : heard?.remoteRefused == true
                      ? l10n.remoteHubRefused
                      : l10n.remoteHubOffline,
                  key: const Key('remote-hub-status'),
                ),
              ),
            // Gives the hub a new login, which only a running Engine takes,
            // and only where the Home's key may be handed over.
            if (heard != null && !hubOnRelay && atHome)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('remote-reconnect-hub'),
                  onPressed: _busy ? null : _reconnectHub,
                  icon: const Icon(Icons.sync),
                  label: Text(l10n.remoteReconnectHub),
                ),
              ),
            RemotePhonesSection(connectionId: id),
            PeopleRow(connectionId: id, fromPeople: widget.from == RemoteFrom.people),
            const SizedBox(height: 8),
            // Quoted when asking for the relay's data about this Home (privacy policy).
            SelectableText(l10n.remoteHomeId(login.value!.homeId), style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            OutlinedButton(
              key: const Key('remote-off'),
              onPressed: _busy ? null : _turnOff,
              child: Text(l10n.remoteTurnOff),
            ),
          ] else if (state == RemoteState.already) ...[
            Text(
              l10n.remoteAlready(l10n.remoteTitle, l10n.remoteAddPhone),
              key: const Key('remote-already'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('remote-restore'),
                onPressed: _busy ? null : () => restoreRemoteBackup(context, ref, id),
                icon: const Icon(Icons.key_outlined),
                label: Text(l10n.remoteBackupRestore),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('remote-start-over'),
                onPressed: _busy ? null : _askStartOver,
                icon: const Icon(Icons.restart_alt),
                label: Text(l10n.remoteStartOver),
              ),
            ),
          ] else ...[
            if (home != null) _Ways(home: home),
            const SizedBox(height: 16),
            if (state == RemoteState.notSold && !ref.watch(founderCodeOfferedProvider)) ...[
              // The App Store build has no "Play version" to point to.
              if (proFlavor != 'appstore')
                Text(l10n.remotePlayOnly, key: const Key('remote-play-only')),
            ]
            else if (state != RemoteState.notSold) ...[
              _Steps(
                engine: step1,
                pro: pro,
                atHome: state == RemoteState.ready || atHome,
              ),
              const SizedBox(height: 16),
              ..._action(context, state, step1, unheard: unheard),
            ],
            // A founder's code instead of Pro: the Play build, even where
            // Play billing isn't available.
            if (!pro && ref.watch(founderCodeOfferedProvider))
              ..._founderCode(
                context,
                ready: atHome && step1 == RemoteEngineStep.installed,
                unheard: unheard,
              ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
        ),
      ),
    );
  }

  ProFrom get _proFrom => widget.from == RemoteFrom.door ? ProFrom.remoteDoor : ProFrom.remoteSettings;

  /// "Have a founder's code?": a field that ignores case, spaces and
  /// dashes. It sets remote control up at home, like the Pro way.
  /// [unheard]: the hub is silent, so the button waits, with no hint.
  List<Widget> _founderCode(BuildContext context, {required bool ready, bool unheard = false}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (!_codeOpen) {
      return [
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('founder-code-ask'),
            onPressed: () => setState(() => _codeOpen = true),
            icon: const Icon(Icons.confirmation_number_outlined),
            label: Text(l10n.founderCodeAsk),
          ),
        ),
      ];
    }
    return [
      const SizedBox(height: 16),
      TextField(
        key: const Key('founder-code'),
        controller: _code,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(labelText: l10n.founderCodeLabel, hintText: 'ZD-XXXX-XXXX-XX'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => ready && !unheard && !_busy && _code.text.trim().isNotEmpty ? _redeem() : null,
      ),
      if (!ready) ...[
        const SizedBox(height: 8),
        Text(l10n.founderCodeAtHome, key: const Key('founder-code-at-home'), style: theme.textTheme.bodyMedium),
      ],
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.tonal(
          key: const Key('founder-code-use'),
          onPressed: ready && !unheard && !_busy && _code.text.trim().isNotEmpty ? _redeem : null,
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(l10n.founderCodeUse),
        ),
      ),
    ];
  }

  /// The one thing to do next, for a home where remote control is off.
  /// [unheard]: the Engine is installed but silent; the way on is the
  /// Automations tab, where it is woken.
  List<Widget> _action(BuildContext context, RemoteState state, RemoteEngineStep step1, {bool unheard = false}) {
    final l10n = context.l10n;
    final id = widget.connectionId;
    Widget restore() => TextButton.icon(
      key: const Key('remote-restore'),
      onPressed: _busy ? null : () => restoreRemoteBackup(context, ref, id),
      icon: const Icon(Icons.key_outlined),
      label: Text(l10n.remoteBackupRestore),
    );
    switch (state) {
      case RemoteState.noPro || RemoteState.noProOffline:
        final price = ref.watch(proPriceProvider).valueOrNull;
        return [
          FilledButton(
            key: const Key('remote-see-pro'),
            onPressed: _seePro,
            child: Text(
              plusSoldIn(context)
                  ? l10n.plusSee
                  : price == null
                  ? l10n.autoCeilingSeePro
                  : l10n.remoteSeePro(price),
            ),
          ),
        ];
      case RemoteState.noEngine:
        return [
          if (step1 == RemoteEngineStep.install || step1 == RemoteEngineStep.update)
            FilledButton.tonal(
              key: const Key('remote-engine'),
              onPressed: () => context.go(Routes.homeAutomations(id)),
              child: Text(l10n.automationsTitle),
            ),
          if (step1 == RemoteEngineStep.needsBroker)
            FilledButton.tonal(
              key: const Key('remote-broker'),
              onPressed: () => context.push('/connections/$id/edit'),
              child: Text(l10n.engineNeedsBrokerButton),
            ),
          restore(),
        ];
      case RemoteState.away || RemoteState.proOffline:
        return [
          Text(
            state == RemoteState.away ? _atHomeFirst(l10n) : l10n.remoteStepOnLater,
            key: const Key('remote-at-home-first'),
          ),
          const SizedBox(height: 8),
          restore(),
        ];
      case RemoteState.ready:
        return [
          if (unheard)
            FilledButton.tonal(
              key: const Key('remote-engine'),
              onPressed: () => context.go(Routes.homeAutomations(id)),
              child: Text(l10n.automationsTitle),
            )
          else
          FilledButton(
            key: const Key('remote-on'),
            onPressed: _busy ? null : _turnOn,
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(l10n.remoteSetUp),
          ),
          const SizedBox(height: 8),
          restore(),
        ];
      case RemoteState.on ||
            RemoteState.already ||
            RemoteState.unfit ||
            RemoteState.notSold ||
            RemoteState.passEnded ||
            RemoteState.deleted:
        return const [];
    }
  }
}

/// How this phone reaches the home right now, and the hub's Zigbee2MQTT.
class _Now extends StatelessWidget {
  const _Now({
    required this.home,
    required this.connected,
    required this.endpoint,
    required this.z2mVersion,
  });

  final Connection home;
  final bool connected;
  final MqttEndpoint? endpoint;
  final String? z2mVersion;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // A Home Assistant home keeps a URL: printed as it is, with no second
    // port after it.
    final transport = transportOf(home.transport);
    final (icon, text) = !connected
        ? (Icons.cloud_off_outlined, l10n.remoteNowOffline)
        : switch (endpoint) {
            MqttEndpoint.relay => (Icons.public, l10n.remoteNowRelay),
            MqttEndpoint.remote => (
              Icons.vpn_lock_outlined,
              l10n.remoteNowOwn(home.remoteHost ?? home.host),
            ),
            // At home each kind of home is reached its own way: only a
            // broker home goes straight to its broker.
            _ => (
              Icons.home_outlined,
              switch (transport) {
                ConnectionTransport.homeAssistant => l10n.remoteNowHomeHa(home.host),
                ConnectionTransport.z2mPage => l10n.remoteNowHomePage('${home.host}:${home.port}'),
                _ => l10n.remoteNowHome('${home.host}:${home.port}'),
              },
            ),
          };
    final version = z2mVersion;
    return Card(
      key: const Key('remote-now'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.remoteNowTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 22, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
              ],
            ),
            if (version != null && version.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Zigbee2MQTT $version', style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// The free way and the Pro way to reach the home from away, side by side:
/// nothing free moves behind Pro, and the page says so.
class _Ways extends ConsumerWidget {
  const _Ways({required this.home});

  final Connection home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final own = home.remoteHost?.trim() ?? '';
    // The connection form would turn a page home into a broker home, and
    // can't edit a Home Assistant address: no "Your own address" there.
    final ownWay = transportOf(home.transport) == ConnectionTransport.mqtt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // "Two ways": only where both are offered.
        if (ownWay)
          Text(l10n.remoteWaysTitle, style: theme.textTheme.titleMedium),
        if (ownWay)
        ListTile(
          key: const Key('remote-way-own'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.vpn_lock_outlined),
          title: Text(l10n.remoteWayOwnTitle),
          subtitle: Text(
            own.isEmpty ? l10n.remoteWayOwnUnset : l10n.remoteWayOwnSet(own),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/connections/${home.id}/edit'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public),
          title: Text(l10n.remoteTitle),
          subtitle: Text(ref.watch(plusWordsProvider) ? l10n.plusWayRelayBody : l10n.remoteWayRelayBody),
        ),
      ],
    );
  }
}

/// The three things remote control takes, each with its real state, shown
/// before the price: a person should know their hub can run it first.
class _Steps extends ConsumerWidget {
  const _Steps({required this.engine, required this.pro, required this.atHome});

  final RemoteEngineStep engine;
  final bool pro;

  /// Connected straight to the broker: step 3 can be done from here.
  final bool atHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final plus = ref.watch(plusWordsProvider);
    final offer = ref.watch(proOfferProvider).valueOrNull;
    final sale = !pro && offer != null && offer.onSale(DateTime.now())
        ? proSaleLine(context, l10n, offer)
        : null;

    Widget step(int n, String title, String? detail, {required bool done}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              done
                  ? Icon(
                      Icons.check_circle,
                      size: 24,
                      color: theme.colorScheme.primary,
                      semanticLabel: l10n.remoteStepDone,
                    )
                  : CircleAvatar(
                      radius: 12,
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      child: Text('$n', style: theme.textTheme.labelMedium),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyLarge),
                    if (detail != null)
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

    return Column(
      key: const Key('remote-steps'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.remoteStepsTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        step(
          1,
          l10n.remoteStepEngine,
          switch (engine) {
            RemoteEngineStep.installed => l10n.remoteStepDone,
            RemoteEngineStep.install => l10n.remoteStepEngineInstall,
            RemoteEngineStep.tooOld => l10n.remoteStepEngineTooOld,
            RemoteEngineStep.checking => l10n.engineChecking,
            RemoteEngineStep.update => l10n.remoteStepEngineUpdate,
            RemoteEngineStep.needsBroker => l10n.remoteNeedsBroker,
            RemoteEngineStep.seenBefore => l10n.remoteStepEngineSeen,
            RemoteEngineStep.unknown => l10n.remoteStepEngineLater,
          },
          done: engine == RemoteEngineStep.installed,
        ),
        // Where Plus is sold, step 2 is Plus (an owner of Pro reads "Pro").
        step(
          2,
          plus ? l10n.plusTitle : l10n.proTitle,
          pro
              ? l10n.remoteStepDone
              : plus
              ? l10n.plusStepNeeded
              : sale ?? l10n.remoteStepProNeeded,
          done: pro,
        ),
        step(
          3,
          l10n.remoteSetUp,
          atHome ? null : l10n.remoteStepOnLater,
          done: false,
        ),
      ],
    );
  }
}
