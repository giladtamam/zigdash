/// Turning ZigGate People on for a Home (P14): the owner, at home, on a
/// full-home phone. One step per screen: the broker check (R1) and, when
/// the broker lets anyone in, the broker-login guide (a login for this
/// phone and Zigbee2MQTT first, then anonymous off;
/// docs/design/people-broker-login.md §1), sign-in
/// with the owner's own email address, the owner claim, the service key
/// handed to the hub and the Engine's key handed back, auto-close for each
/// step-by-step gate with a sensor, and the phones told about every press.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/repositories/connection_repo.dart';
import '../../engine/engine_installer.dart';
import '../../engine/engine_providers.dart' show MqttHubLink, engineViewProvider;
import '../../mqtt/connection_failure.dart';
import '../../mqtt/mqtt_manager.dart' show MqttManager;
import '../connections/discovery/hub_probe.dart' show HubKind;
import '../scenes/scenes_providers.dart' show homeBaseTopic;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../mqtt/endpoint.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/founder.dart' show FounderStore, founderStatusProvider;
import '../../remote/remote_home.dart';
import '../gates/gate.dart';
import '../gates/gates_providers.dart' show homeGatesNow;
import '../panels/widgets/device_tile_panel.dart' show ltr;
import 'people_client.dart';
import 'people_broker_login.dart';
import 'people_code_again.dart';
import 'people_homes.dart' show PeopleHome, peopleHomesProvider;
import 'people_hub.dart';
import 'people_account.dart' show peopleAccountProvider, peopleSessionProvider;
import 'people_push.dart';

enum _Step { broker, brokerLogin, brokerAnon, signedIn, notice, email, code, keys, owned, notOffered, autoClose, everyone }

class PeopleOnScreen extends ConsumerStatefulWidget {
  const PeopleOnScreen({super.key, required this.connectionId, this.brokerOnly = false, this.onDone});

  final String connectionId;

  /// Only the broker-login guide, from the gate page's warning (People is
  /// on): done pops back, with no sign-in, no key change and no auto-close
  /// question, and no need for the Home's remote login.
  final bool brokerOnly;

  /// "That's everyone" hands over the Home this phone now owns, once the
  /// People list is refreshed (PeopleFlow shows People in its place).
  /// Without it, or with no such Home found, the screen pops `true`.
  final void Function(PeopleHome owned)? onDone;

  @override
  ConsumerState<PeopleOnScreen> createState() => _PeopleOnScreenState();
}

class _PeopleOnScreenState extends ConsumerState<PeopleOnScreen> {
  var _step = _Step.broker;
  var _busy = false;
  String? _error;

  /// What failed and can be run again from the error.
  Future<void> Function()? _retry;
  PeopleNotice? _notice;
  final _email = TextEditingController();
  final _code = TextEditingController();

  /// Codes sent: "Send a new code" waits after each.
  var _sends = 0;
  final _user = TextEditingController();
  final _pass = TextEditingController();
  RemoteHome? _login;

  /// Where the hub's kind is asked, once the broker lets anyone in.
  String? _hubHost;

  /// The address the live connection reached, kept while it was known: a
  /// Mosquitto restart clears the manager's, and a `.local` name can't be
  /// dialed for the checks.
  String? _pinnedIp;

  /// The contact this phone is signed in with, masked.
  String? _signedInAs;
  PeopleHubState? _state;
  List<Gate> _gates = const [];

  PeopleClient get _client => ref.read(peopleClientProvider);

  @override
  void initState() {
    super.initState();
    _user.addListener(_typed);
    _pass.addListener(_typed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(_checkBroker));
  }

  /// The app's providers and the Home's id, taken while the screen is up:
  /// [_notOffered] needs them after it is gone, when `ref` can't be read.
  late ProviderContainer _container;
  late String _homeId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
    _homeId = widget.connectionId;
  }

  void _typed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  /// Runs [step] with the screen busy; its error stays with a way to run it again.
  Future<void> _run(Future<void> Function() step) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _retry = null;
    });
    try {
      await step();
    } finally {
      // A throw must never leave the screen on its spinner.
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String error, [Future<void> Function()? retry]) {
    if (!mounted) return;
    setState(() {
      _error = error;
      _retry = retry;
    });
  }

  void _go(_Step step) {
    if (mounted) setState(() => _step = step);
  }

  Future<void> _checkBroker() async {
    final l10n = context.l10n;
    final id = widget.connectionId;
    final mgr = await ref.read(mqttManagerProvider(id).future);
    if (!mounted) return;
    _login = await ref.read(remoteHomeStoreProvider).read(id);
    if (!mounted) return;
    if (_login == null && !widget.brokerOnly) return _fail(l10n.peopleRefused);
    if (!mgr.isConnected || mgr.activeEndpoint != MqttEndpoint.local) {
      return _fail(l10n.remoteNotAtHome, _checkBroker);
    }
    _pinnedIp = mgr.connectedIp ?? _pinnedIp;
    final open = await ref.read(peopleBrokerCheckProvider)(id, pinnedIp: _pinnedIp);
    if (!mounted) return;
    if (open == null) return _fail(l10n.peopleBrokerNoAnswer, _checkBroker);
    if (!open) return _brokerClosed();
    await peopleKeepBrokerCheck(ref.read(sharedPreferencesProvider), id, true, ref.read(peopleCheckNowProvider)());
    if (!mounted) return;
    ref.invalidate(peopleBrokerOpenProvider(id));
    final repo = ref.read(connectionRepoProvider);
    final conn = await repo.getById(id);
    final pass = await repo.readPassword(id) ?? '';
    if (!mounted) return;
    // The hub's kind, asked in the background at the address the broker
    // connection reached.
    setState(() => _hubHost = _pinnedIp ?? conn?.host);
    // A login saved on this phone already (anonymous back on after a hub
    // update): everything behind Save runs with it; on any failure screen 1
    // shows, filled in.
    final user = conn?.username?.trim() ?? '';
    if (user.isNotEmpty && pass.isNotEmpty) {
      _user.text = user;
      _pass.text = pass;
      if (await _saveLogin() == null) return;
    }
    _go(_Step.brokerLogin);
  }

  /// Screen 1's Save: on failure, its one line under the button.
  Future<void> _save() async {
    final line = await _saveLogin();
    if (line == null) return;
    _go(_Step.brokerLogin);
    _fail(line);
  }

  /// Everything behind Save: the login proven on the broker and kept on
  /// this phone, the local connection with it, the login given to
  /// Zigbee2MQTT, then the screen-2 check once. Null when it went on (to
  /// screen 2 or past it), else the line saying what failed.
  Future<String?> _saveLogin() async {
    final l10n = context.l10n;
    final id = widget.connectionId;
    final user = _user.text.trim();
    final pass = _pass.text;
    final waits = ref.read(peopleBrokerWaitsProvider);
    // Outlives this screen: the new login's manager is made even if it closes.
    final container = ProviderScope.containerOf(context, listen: false);
    final r = await ref.read(peopleBrokerLoginProvider)(id, user, pass, pinnedIp: _pinnedIp);
    if (!mounted) return null;
    switch (r) {
      case BrokerLogin.ok:
        break;
      case BrokerLogin.notChecked:
        return l10n.peopleBrokerNotChecked;
      case BrokerLogin.refused:
        return l10n.peopleBrokerLoginRefused;
      case BrokerLogin.noAnswer:
        return l10n.peopleBrokerNoAnswer;
    }
    // Proven: kept, whatever fails in Zigbee2MQTT after this.
    try {
      await container.read(connectionRepoProvider).setCredentials(id, username: user, password: pass);
    } catch (_) {
      return l10n.guidedSaveFailed;
    }
    // Saved: the managers with the old login go, whether or not this screen is still up.
    container.invalidate(mqttManagerProvider(id));
    container.invalidate(engineViewProvider(id));
    if (!mounted) return null;
    final MqttManager mgr;
    try {
      mgr = await container.read(mqttManagerProvider(id).future);
    } catch (_) {
      return l10n.peopleBrokerNoAnswer;
    }
    if (!mounted) return null;
    if (!await mgr.reconnectLocal(waits.local)) return l10n.peopleBrokerNoAnswer;
    if (!mounted) return null;
    _pinnedIp = mgr.connectedIp ?? _pinnedIp;

    final base = await homeBaseTopic(ref, id) ?? 'zigbee2mqtt';
    if (!mounted) return null;
    final bridge = await readZ2mBridge(mgr, base, within: waits.bridge);
    if (!mounted) return null;
    if (!bridge.online || bridge.info == null) return l10n.peopleZ2mUnreached;
    if (!z2mKeepsOwnLogin(bridge, user)) {
      final saved = await EngineInstaller(MqttHubLink(mgr), base: base)
          .setBrokerLogin(user, pass, backWithin: waits.restart);
      if (!mounted) return null;
      switch (saved) {
        case BrokerLoginSave.ok:
          break;
        case BrokerLoginSave.refused:
          return l10n.peopleZ2mRefused;
        case BrokerLoginSave.restartTimedOut:
          return l10n.peopleZ2mNotBack;
        case BrokerLoginSave.userNotSaved:
          return l10n.peopleZ2mNotKept;
      }
    }
    // Anonymous may be off already: then screen 2 is skipped.
    final open = await ref.read(peopleBrokerCheckProvider)(id, pinnedIp: _pinnedIp);
    if (!mounted) return null;
    if (open == false) {
      await _brokerClosed();
    } else {
      _go(_Step.brokerAnon);
    }
    return null;
  }

  /// Screen 2's Check again: the local connection back after Mosquitto's
  /// restart, then the broker check.
  Future<void> _checkAgain() async {
    final l10n = context.l10n;
    final id = widget.connectionId;
    final mgr = await ref.read(mqttManagerProvider(id).future);
    if (!mounted) return;
    if (!await mgr.reconnectLocal(ref.read(peopleBrokerWaitsProvider).again)) {
      if (!mounted) return;
      if (mgr.lastFailure == FailureKind.loginRejected) {
        _go(_Step.brokerLogin);
        return _fail(l10n.peopleBrokerLoginRefused);
      }
      return _fail(l10n.peopleBrokerNoAnswer);
    }
    if (!mounted) return;
    _pinnedIp = mgr.connectedIp ?? _pinnedIp;
    final open = await ref.read(peopleBrokerCheckProvider)(id, pinnedIp: _pinnedIp);
    if (!mounted) return;
    if (open == null) return _fail(l10n.peopleBrokerNoAnswer);
    if (open) return _fail(l10n.peopleBrokerStillOpen);
    await _brokerClosed();
  }

  /// The broker refuses anonymous logins: kept, so the gate page doesn't
  /// warn from an old answer; then sign-in, or back to the gate page.
  Future<void> _brokerClosed() async {
    final id = widget.connectionId;
    await peopleKeepBrokerCheck(ref.read(sharedPreferencesProvider), id, false, ref.read(peopleCheckNowProvider)());
    if (!mounted) return;
    ref.invalidate(peopleBrokerOpenProvider(id));
    if (widget.brokerOnly) {
      Navigator.of(context).pop(true);
      return;
    }
    // Signed in before: the owner sees as whom before the claim.
    final session = await _client.session();
    if (!mounted) return;
    if (session?.contact case final contact?) {
      if (mounted) setState(() => _signedInAs = contact);
      return _go(_Step.signedIn);
    }
    if (session != null) return _signInAgain();
    await _loadNotice();
  }

  /// Not the owner's address: signed out here, then sign-in again.
  Future<void> _signInAgain() async {
    await ref.read(peopleAccountProvider).signOut();
    if (mounted) await _loadNotice();
  }

  Future<void> _loadNotice() async {
    final l10n = context.l10n;
    _go(_Step.notice);
    final notice = await _client.notice(lang: Localizations.localeOf(context).languageCode);
    if (notice == null) return _fail(l10n.peopleUnreachable, _loadNotice);
    if (mounted) setState(() => _notice = notice);
  }

  Future<void> _sendCode() async {
    final l10n = context.l10n;
    final r = await _client.startSignIn(_email.text, _notice!,
        lang: Localizations.localeOf(context).languageCode, login: _login);
    switch (r) {
      case PeopleStart.sent:
        // A new code replaces the last one.
        _code.clear();
        _sends++;
        _go(_Step.code);
      case PeopleStart.badEmail:
        _fail(l10n.peopleBadEmail);
      case PeopleStart.badNumber:
        _fail(l10n.peopleBadNumber);
      case PeopleStart.tooMany:
        _fail(l10n.peopleTooMany);
      case PeopleStart.sendDown:
        _fail(l10n.peopleSendDown);
      case PeopleStart.unreachable:
        _fail(l10n.peopleUnreachable);
      case PeopleStart.refused:
        _fail(l10n.peopleRefused);
      case PeopleStart.notOffered:
        await _notOffered();
    }
  }

  /// The server says People isn't offered for this Home: said, with only
  /// Back left. A status this phone keeps is corrected (only its `people`),
  /// so the gate page stops offering the row; with none kept, none is made
  /// up (it would hide a pass or a plan for a day). The correction is made
  /// even when the screen was left while the server was asked: only the
  /// line needs the screen.
  Future<void> _notOffered() async {
    // Outlives this screen: the row hears of it even after a Back.
    final container = _container;
    final id = _homeId;
    _go(_Step.notOffered);
    try {
      final store = container.read(remoteHomeStoreProvider);
      final kept = await store.readFounder(id);
      if (kept == null) return;
      if (kept.people) await store.writeFounder(id, kept.copyWith(people: false));
      container.invalidate(founderStatusProvider(id));
    } catch (_) {}
  }

  /// Back from the code step: the address again, to change it; nothing
  /// while a call is on its way (people-polish.md, change 3).
  void _back() {
    if (_busy) return;
    _code.clear();
    setState(() {
      _step = _Step.email;
      _error = null;
      _retry = null;
    });
  }

  Future<void> _signIn() async {
    final l10n = context.l10n;
    final r = await _client.verifySignIn(_email.text, _code.text);
    if (!mounted) return;
    switch (r) {
      case PeopleVerify.signedIn:
        ref.invalidate(peopleSessionProvider);
        unawaited(ref.read(peoplePushProvider).sync());
        return _keys();
      case PeopleVerify.wrongCode:
        _fail(l10n.peopleWrongCode);
      case PeopleVerify.deviceTaken:
        _code.clear();
        _go(_Step.email); // a new code works, with a new key
        _fail(l10n.peopleDeviceTaken);
      case PeopleVerify.revoked:
        _fail(l10n.peopleRevoked);
      case PeopleVerify.unreachable:
        _fail(l10n.peopleUnreachable);
      case PeopleVerify.refused:
        _fail(l10n.peopleRefused);
    }
  }

  /// A signed call's failure, said; signed out goes back to sign-in. Not
  /// offered is acted on even with the screen gone ([_notOffered]).
  Future<void> _callFailed(PeopleCall r) async {
    if (r == PeopleCall.notOffered) return _notOffered();
    if (!mounted) return;
    final l10n = context.l10n;
    switch (r) {
      case PeopleCall.owned || PeopleCall.notOwner:
        _go(_Step.owned);
      case PeopleCall.notOffered:
        await _notOffered();
      case PeopleCall.pending:
        _fail(l10n.peopleWaiting);
      case PeopleCall.signedOut:
        await _loadNotice();
      case PeopleCall.unreachable:
        _fail(l10n.peopleUnreachable, _keys);
      case PeopleCall.ok || PeopleCall.refused || PeopleCall.gone || PeopleCall.tooMany:
        _fail(l10n.peopleRefused, _keys);
    }
  }

  /// The owner claim, the service key to the hub, the Engine's key to the verifier.
  Future<void> _keys() async {
    final l10n = context.l10n;
    _go(_Step.keys);
    final login = _login!;
    final claim = await _client.claimOwner(login);
    // Owned already: by this person (People on again) the service call goes through.
    if (claim != PeopleCall.ok && claim != PeopleCall.owned) return _callFailed(claim);
    if (!mounted) return;
    // A People off still waiting for the server must not drop the new key:
    // one on its way is let finish, the rest forgotten once the new key is
    // made (a refused one leaves it waiting).
    await _client.settleDrops();
    final (r, servicePub) = await _client.newService(login);
    if (r != PeopleCall.ok) return _callFailed(r);
    await _client.forgetDrop(widget.connectionId);
    if (!mounted) return;
    final mgr = await ref.read(mqttManagerProvider(widget.connectionId).future);
    if (!mounted) return;
    final state = await peopleSetAndWait(mgr, login.key, {'servicePub': servicePub});
    if (!mounted) return;
    if (state == null) return _fail(l10n.peopleHubNoAnswer, _keys);
    if (!mounted) return;
    final engine = await _client.registerEngine(login, state.enginePub!);
    if (engine != PeopleCall.ok) return _callFailed(engine);
    if (!mounted) return;
    await ref.read(sharedPreferencesProvider).setBool(peopleOnKey(widget.connectionId), true);
    if (!mounted) return;
    ref.invalidate(peopleOnProvider(widget.connectionId));
    // The gate page's row reads the kept list: right even after a Back
    // before "That's everyone".
    unawaited(_refreshHomes());
    _state = state;
    _gates = [
      for (final e in homeGatesNow(ref, widget.connectionId, listen: false).gates.gates)
        if (e.gate case final g? when g.input == GateInput.step && g.sensor != null && !state.autoClose.contains(g.ieee)) g,
    ];
    _go(_gates.isEmpty ? _Step.everyone : _Step.autoClose);
  }

  /// The People list from the server; not reached, the kept one stays.
  Future<void> _refreshHomes() async {
    try {
      await ref.read(peopleHomesProvider.notifier).refresh();
    } catch (_) {}
  }

  /// "That's everyone" with [PeopleOnScreen.onDone]: the Home this phone
  /// owns, from the refreshed list (or the kept one), else back as before.
  Future<void> _done() async {
    await _refreshHomes();
    if (!mounted) return;
    final login = _login;
    final owned = login == null
        ? null
        : ref.read(peopleHomesProvider).where((h) => h.home == login.homeId && h.role == 'owner' && !h.pending).firstOrNull;
    if (owned == null) {
      Navigator.of(context).pop(true);
      return;
    }
    widget.onDone!(owned);
  }

  /// The owner's answer for the first gate left; "yes" tells the hub.
  Future<void> _autoClose(bool yes) async {
    final l10n = context.l10n;
    final gate = _gates.first;
    if (yes) {
      final mgr = await ref.read(mqttManagerProvider(widget.connectionId).future);
      if (!mounted) return;
      final state = await peopleSetAndWait(
        mgr,
        _login!.key,
        {
          'autoClose': {'gate': gate.ieee, 'on': true},
        },
        also: (s) => s.autoClose.contains(gate.ieee),
      );
      if (state == null) return _fail(l10n.peopleHubNoAnswer, () => _autoClose(true));
      _state = state;
    }
    if (!mounted) return;
    setState(() {
      _gates = _gates.sublist(1);
      if (_gates.isEmpty) _step = _Step.everyone;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    Widget spinner(String text) => Column(
          key: const Key('people-busy'),
          children: [
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center),
          ],
        );
    // Asked once the broker lets anyone in, in the background.
    final hubHost = _hubHost;
    final smlight = hubHost != null && ref.watch(hubKindProvider(hubHost)).valueOrNull == HubKind.smlight;
    final canSave = _user.text.trim().isNotEmpty && _pass.text.isNotEmpty;
    final body = <Widget>[
      ...switch (_step) {
        _Step.broker => [if (_error == null) spinner(l10n.peopleCheckingBroker)],
        _Step.brokerLogin || _Step.brokerAnon when _busy => [spinner(l10n.peopleBrokerOneMoment)],
        _Step.brokerLogin => [
            Text(l10n.peopleBrokerAddLogin, key: const Key('people-broker-open'), style: theme.textTheme.titleMedium),
            if (smlight) ...[
              const SizedBox(height: 8),
              Text(l10n.peopleBrokerAddLoginSmlight, key: const Key('people-broker-smlight')),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const Key('people-broker-user'),
              controller: _user,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.username],
              decoration: InputDecoration(labelText: l10n.connUsername),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('people-broker-pass'),
              controller: _pass,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(labelText: l10n.peopleBrokerPassword),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-broker-save'),
              onPressed: _busy || !canSave ? null : () => _run(_save),
              child: Text(l10n.save),
            ),
          ],
        _Step.brokerAnon => [
            Text(l10n.peopleBrokerAnonOff, key: const Key('people-broker-anon'), style: theme.textTheme.titleMedium),
            if (smlight) ...[
              const SizedBox(height: 8),
              Text(l10n.peopleBrokerAnonOffSmlight, key: const Key('people-broker-smlight')),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-broker-check-again'),
              onPressed: _busy ? null : () => _run(_checkAgain),
              child: Text(l10n.peopleBrokerCheckAgain),
            ),
          ],
        _Step.signedIn => [
            Text(l10n.peopleSignedInAs(ltr(_signedInAs ?? '')), key: const Key('people-signed-in'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-continue'),
              onPressed: _busy ? null : () => _run(_keys),
              child: Text(l10n.peopleContinue),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('people-not-you'),
              onPressed: _busy ? null : () => _run(_signInAgain),
              child: Text(l10n.peopleNotYou),
            ),
          ],
        _Step.notice => [
            if (_notice != null) ...[
              Text(_notice!.text, key: const Key('people-notice')),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('people-agree'),
                onPressed: _busy ? null : () => _go(_Step.email),
                child: Text(l10n.peopleAgree),
              ),
            ] else if (_error == null)
              const Center(child: CircularProgressIndicator()),
          ],
        _Step.email => [
            TextField(
              key: const Key('people-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: l10n.peopleEmail),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-send-code'),
              onPressed: _busy ? null : () => _run(_sendCode),
              child: Text(l10n.peopleSendCode),
            ),
          ],
        _Step.code => [
            TextField(
              key: const Key('people-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: InputDecoration(labelText: l10n.peopleEmailCode),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-sign-in'),
              onPressed: _busy ? null : () => _run(_signIn),
              child: Text(l10n.peopleSignIn),
            ),
            const SizedBox(height: 8),
            PeopleCodeAgain(sends: _sends, busy: _busy, onPressed: () => _run(_sendCode)),
          ],
        _Step.keys => [if (_error == null) spinner(l10n.peopleTurningOn)],
        _Step.owned => [Text(l10n.peopleOwned, key: const Key('people-owned'), style: theme.textTheme.titleMedium)],
        _Step.notOffered => [
            Text(l10n.peopleNotOffered, key: const Key('people-not-offered'), style: theme.textTheme.titleMedium),
          ],
        _Step.autoClose => [
            Text(l10n.peopleAutoClose(_gates.first.name), key: const Key('people-auto-close'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('people-auto-close-no'),
                    onPressed: _busy ? null : () => _run(() => _autoClose(false)),
                    child: Text(l10n.peopleNo),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('people-auto-close-yes'),
                    onPressed: _busy ? null : () => _run(() => _autoClose(true)),
                    child: Text(l10n.peopleYes),
                  ),
                ),
              ],
            ),
          ],
        _Step.everyone => [
            Text(l10n.peopleEveryone, key: const Key('people-everyone'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_state?.phones.isEmpty ?? true) Text(l10n.peopleEveryoneNone),
            for (final p in _state?.phones ?? const <PeoplePhone>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smartphone),
                title: Text(p.name ?? p.id),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-everyone-yes'),
              onPressed: _busy
                  ? null
                  : widget.onDone == null
                  ? () => Navigator.of(context).pop(true)
                  : () => _run(_done),
              child: Text(l10n.peopleEveryoneYes),
            ),
          ],
      },
      if (_error != null) ...[
        const SizedBox(height: 16),
        Text(_error!, key: const Key('people-error'), style: TextStyle(color: theme.colorScheme.error)),
        if (_retry != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const Key('people-retry'),
              onPressed: _busy ? null : () => _run(_retry!),
              child: Text(l10n.retry),
            ),
          ),
        ],
      ],
    ];
    return PopScope(
      canPop: _step != _Step.code,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.peopleTitle)),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: body),
        ),
      ),
    );
  }
}
