/// ZigGate people: the owner's People screen (people P16b). The Home's name,
/// then the phones waiting for approval, the people in the Home, the
/// invites not yet accepted and the one-time links; + invites someone. Every
/// change goes to the verifier (relay/verifier/invites.mjs, links.mjs).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/repositories/connection_repo.dart' show connectionsStreamProvider;
import '../../l10n/app_localizations.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart';
import '../gates/gate.dart';
import '../gates/gate_guard.dart' show HomeGatesView;
import '../gates/gate_setup_entry.dart';
import '../gates/gate_store.dart' show gateOpenUnconfirmed;
import '../gates/gates_providers.dart';
import '../panels/widgets/device_tile_panel.dart' show ltr;
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'people_add_screen.dart';
import 'people_client.dart';
import 'people_homes.dart';
import 'people_hub.dart';
import 'people_limits_screen.dart' show PeopleLimitsScreen;
import 'people_link_screen.dart';
import 'people_off.dart';

/// The Home this phone owns on the verifier for [connectionId], as `GET
/// /v1/people/home` lists it; null when it isn't the owner's here (signed
/// out, another person's, or this phone still waiting), after asking the
/// verifier again (not reached, or the asking failing on this phone, such
/// as a write of what it heard: the kept list). So it fails only where the
/// login or the sign-in can't be read, and there Remote control, where the
/// People route then goes, offers the off switch (people_row.dart).
final peopleOwnedHomeProvider = FutureProvider.autoDispose.family<PeopleHome?, String>((ref, connectionId) async {
  final login = await ref.watch(remoteHomeStoreProvider).read(connectionId);
  if (login == null) return null;
  if (await ref.watch(peopleClientProvider).session() == null) return null;
  try {
    await ref.read(peopleHomesProvider.notifier).refresh();
  } catch (_) {}
  return ref.read(peopleHomesProvider).where((h) => h.home == login.homeId && h.role == 'owner' && !h.pending).firstOrNull;
});

/// A short line for a call that didn't go through, or null.
String? peopleCallError(AppLocalizations l10n, PeopleCall r) => switch (r) {
      PeopleCall.ok => null,
      PeopleCall.unreachable => l10n.peopleUnreachable,
      PeopleCall.tooMany => l10n.peopleWaitMoment,
      PeopleCall.signedOut => l10n.peopleSignedOut,
      _ => l10n.peopleRefused,
    };

/// Kept once the owner was asked for the Home's name at Invite, by the
/// People Home's id: asked once on this phone (people-navigation.md,
/// change 5).
String peopleNameAskedKey(String home) => 'people.nameAsked.$home';

/// [name] cut to 40 characters as the verifier counts them (code points),
/// the way [PeopleMemberPhone.cleanModel] cuts, so an emoji is never split.
String _cutName(String name) => String.fromCharCodes(name.trim().runes.take(40)).trim();

/// Whether People may take [gate], as the Engine's `peopleCan` decides
/// (hub/src/people.js): an OPEN input, or a door sensor and the owner's
/// auto-close confirmation. The state lists only confirmations that still
/// hold for the gate as it is.
bool peopleCanTake(Gate gate, PeopleHubState state) =>
    gate.input == GateInput.open ||
    (gate.sensor?.closedValue != null && state.autoClose.any((k) => normalizeIeee(k) == normalizeIeee(gate.ieee)));

/// What the owner's People screen says when no gate can be shared: its
/// first line, and the stop at Invite.
sealed class PeopleNoGate {
  const PeopleNoGate();
}

/// A step-by-step gate with a sensor, not yet said to close by itself.
class PeopleNoGateAsk extends PeopleNoGate {
  const PeopleNoGateAsk(this.gate);
  final Gate gate;
}

/// The one relay gate with no OPEN input and no sensor: its setup.
class PeopleNoGateSetUp extends PeopleNoGate {
  const PeopleNoGateSetUp(this.entry, this.gate);
  final GateEntry entry;
  final Gate gate;
}

/// Several such gates, none, or only triggers: nothing to tap.
class PeopleNoGateNone extends PeopleNoGate {
  const PeopleNoGateNone();
}

/// Whether a gate of the Home can be shared with People, as far as this
/// phone can tell ([peopleShare]).
sealed class PeopleShare {
  const PeopleShare();
}

/// A gate can be shared.
class PeopleShareCan extends PeopleShare {
  const PeopleShareCan();
}

/// No gate can be shared; [form] is what to say.
class PeopleShareNone extends PeopleShare {
  const PeopleShareNone(this.form);
  final PeopleNoGate form;
}

/// This phone can't tell: nothing is said, and nothing is stopped.
class PeopleShareNotKnown extends PeopleShare {
  const PeopleShareNotKnown();
}

/// Decides for the first line and for Invite alike. Not known unless the
/// phone is at home, the hub's People [state] says on, [gates] is the
/// hub's whole list for this connection (not the kept copy, not a list
/// still arriving or cut off, not an unreadable cache), every gate in it
/// can be read, and the hub sent every gate this phone has. A gate the hub
/// didn't send ([HomeGatesView.missingOnHub]) is a doubt, not a gate gone:
/// a broker may hand a copy over before its SUBACK, and that copy then
/// counts as not sent until the hub publishes it again. A removed gate (a
/// tombstone) is no gate.
PeopleShare peopleShare({required bool atHome, required PeopleHubState? state, required HomeGatesView? gates}) {
  if (!atHome || state == null || !state.on) return const PeopleShareNotKnown();
  if (gates == null || !gates.complete || gates.gates.suspect) return const PeopleShareNotKnown();
  if (gates.missingOnHub.isNotEmpty) return const PeopleShareNotKnown();
  final sent = gates.gates.gates;
  // Written by a newer Engine, or unreadable: People may be able to take it.
  if (sent.any((e) => e.status == GateStatus.unknownVersion)) return const PeopleShareNotKnown();
  final all = [
    for (final e in sent)
      if (e.gate case final g?) (e, g),
  ];
  if (all.any((x) => peopleCanTake(x.$2, state))) return const PeopleShareCan();
  for (final (_, g) in all) {
    if (g.sensor?.closedValue != null) return PeopleShareNone(PeopleNoGateAsk(g));
  }
  final bare = [
    for (final x in all)
      if (x.$2.kind == GateKind.relay && x.$2.input == GateInput.step && x.$2.sensor?.closedValue == null) x,
  ];
  return PeopleShareNone(bare.length == 1 ? PeopleNoGateSetUp(bare.single.$1, bare.single.$2) : const PeopleNoGateNone());
}

/// How long Invite's tap waits for the verifier at most, its second ask
/// included ([peopleInviteCheck]).
const peopleInviteCheckCap = Duration(seconds: 8);

/// When Invite asks the verifier again after an empty list while this phone
/// says a gate can be shared: the hub may hold a change's push that long.
const peopleInviteAskAgain = Duration(seconds: 2);

/// Invite's answer at the tap (people-invite-simple.md, step A2), at home
/// and away. [local] is [peopleShare]'s live answer; a [PeopleShareNone]
/// stops at once, with its own form. Otherwise [ask] gets the verifier's
/// gates for this Home now: null when it gave none for it (not heard,
/// signed out, offline, pending, not listed), never the list kept on the
/// phone. A list with a gate goes. An empty one stops with "No gate can be
/// shared yet" ([PeopleNoGateNone]), after one more ask [peopleInviteAskAgain]
/// later when [local] says a gate can be shared. No answer leaves it to
/// [local]: not known goes ahead, as before. All within [cap]: run out
/// before the first answer, [local] decides; during the second ask, the
/// empty list stands.
Future<PeopleShare> peopleInviteCheck({
  required PeopleShare local,
  required Future<List<PeopleGate>?> Function() ask,
  Duration cap = peopleInviteCheckCap,
  Duration again = peopleInviteAskAgain,
}) async {
  if (local is PeopleShareNone) return local;
  const none = PeopleShareNone(PeopleNoGateNone());
  var heardEmpty = false;
  Future<PeopleShare> check() async {
    final gates = await ask();
    if (gates == null) return local;
    if (gates.isNotEmpty) return const PeopleShareCan();
    heardEmpty = true;
    if (local is! PeopleShareCan) return none;
    await Future<void>.delayed(again);
    final later = await ask();
    return later != null && later.isNotEmpty ? const PeopleShareCan() : none;
  }

  try {
    return await check().timeout(cap);
  } catch (_) {
    return heardEmpty ? none : local;
  }
}

/// The People list offers a search past this many rows: waiting phones,
/// invites, links and people (people-polish.md, change 1).
const peopleSearchFrom = 10;

final _nameChunk = RegExp(r'\d+|\D+');

/// [name] as it sorts: its runs of digits as numbers, the rest without case.
List<Object> _nameKey(String name) => [
      for (final m in _nameChunk.allMatches(name.trim().toLowerCase()))
        if (int.tryParse(m[0]!) case final n?) n else m[0]!,
    ];

int _keyOrder(List<Object> a, List<Object> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    final c = switch ((a[i], b[i])) {
      (final int x, final int y) => x.compareTo(y),
      (int(), _) => -1,
      (_, int()) => 1,
      (final x, final y) => (x as String).compareTo(y as String),
    };
    if (c != 0) return c;
  }
  return a.length.compareTo(b.length);
}

/// [a] before [b] as a person reads names: "3 Avi" before "12 Dana".
int peopleNameOrder(String a, String b) => _keyOrder(_nameKey(a), _nameKey(b));

/// [items] by [name] in [peopleNameOrder], those [first] says first (the
/// owner); equal names keep the verifier's order.
List<T> peopleSorted<T>(Iterable<T> items, String Function(T) name, {bool Function(T)? first}) {
  final keyed = [for (final (i, x) in items.indexed) (i, x, _nameKey(name(x)), first?.call(x) ?? false)];
  keyed.sort((a, b) {
    if (a.$4 != b.$4) return a.$4 ? -1 : 1;
    final c = _keyOrder(a.$3, b.$3);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final k in keyed) k.$2];
}

/// The owner's ⋯ menu on [PeopleScreen].
enum _Menu { limits, off }

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({
    super.key,
    required this.home,
    required this.connectionId,
    this.name,
    this.openSetup = openGateSetup,
  });

  /// The Home's id on the verifier.
  final String home;

  /// The Home's connection on this phone.
  final String connectionId;

  /// Opens a gate's setup (tests replace it).
  final GateSetupOpener openSetup;

  /// The wait before the gates are asked once more, when the verifier
  /// didn't list a gate just made shareable.
  static const gatesRetry = Duration(seconds: 2);

  /// The Home's name, as last heard.
  final String? name;

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  late String? _name = widget.name ?? _listedName(ref.read(peopleHomesProvider));
  List<PeopleMember>? _members;
  List<PeopleInvite> _invites = const [];
  List<PeopleLink> _links = const [];
  String? _error;

  /// A change on its way: no second one until it's answered.
  var _working = false;

  /// Invite on its way: the no-gate stop's Yes to the hub, or the Home's
  /// name asked first, to the verifier. The button shows it.
  var _inviting = false;

  /// Counts the loads: only the last one's answer is shown.
  var _loads = 0;

  /// The gates asked once more, after Yes or a gate's setup.
  Timer? _gatesRetry;

  /// The search over the list, and what it holds.
  final _search = TextEditingController();
  var _query = '';

  PeopleClient get _client => ref.read(peopleClientProvider);

  @override
  void initState() {
    super.initState();
    // The name as the People list has it, once a refresh brings one: a name
    // set on another phone shows here too (people-navigation.md, change 5).
    ref.listenManual(peopleHomesProvider.select(_listedName), (_, name) {
      if (name != null && name != _name) setState(() => _name = name);
    });
    _search.addListener(() {
      if (_search.text != _query) setState(() => _query = _search.text);
    });
    _load(gates: true);
  }

  /// This Home's name in the People list, as this phone last heard it.
  String? _listedName(List<PeopleHome> homes) => homes.where((h) => h.home == widget.home).firstOrNull?.name;

  @override
  void dispose() {
    _gatesRetry?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// The Home's People gates asked again; once more after a moment when
  /// gate [ieee] isn't among them yet.
  Future<void> _gatesAgain(String ieee) async {
    _gatesRetry?.cancel();
    final homes = ref.read(peopleHomesProvider.notifier);
    bool listed() =>
        ref.read(peopleHomesProvider).where((h) => h.home == widget.home).firstOrNull?.gates.any((g) => normalizeIeee(g.key) == normalizeIeee(ieee)) ??
        false;
    await homes.refresh();
    if (!mounted || listed()) return;
    _gatesRetry = Timer(PeopleScreen.gatesRetry, () {
      if (mounted) unawaited(homes.refresh());
    });
  }

  /// "Yes, it closes by itself": told to the hub, then the gates asked again.
  Future<void> _autoCloseYes(Gate gate) async {
    if (!await _closesByItself(gate)) return;
    if (mounted) await _gatesAgain(gate.ieee);
  }

  /// Tells the hub that [gate] closes by itself: whether the hub's state
  /// then listed it. Says so when it didn't.
  Future<bool> _closesByItself(Gate gate) async {
    if (_working) return false;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _working = true);
    String? error;
    try {
      final login = await ref.read(remoteHomeStoreProvider).read(widget.connectionId);
      if (!mounted) return false;
      if (login == null) {
        error = l10n.peopleRefused;
      } else {
        final mgr = await ref.read(mqttManagerProvider(widget.connectionId).future);
        if (!mounted) return false;
        final state = await peopleSetAndWait(
          mgr,
          login.key,
          {
            'autoClose': {'gate': gate.ieee, 'on': true},
          },
          also: (s) => s.autoClose.contains(gate.ieee),
        );
        if (state == null) error = l10n.peopleHubNoAnswer;
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return false;
    }
    return true;
  }

  /// The gate's setup; what it ends with is read again from the hub.
  Future<void> _setUp(GateEntry entry, Gate gate) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await widget.openSetup(
        container: ProviderScope.containerOf(context, listen: false),
        navigator: Navigator.of(context, rootNavigator: true),
        messenger: ScaffoldMessenger.of(context),
        notSent: context.l10n.controlNotSent,
        connectionId: widget.connectionId,
        ieee: gate.ieee,
        endpoint: gate.endpoint,
        existing: gate,
        openUnconfirmed: gateOpenUnconfirmed(ref.read(gatesOpenUnconfirmedProvider(widget.connectionId)), entry),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (mounted) await _gatesAgain(gate.ieee);
  }

  /// [peopleShare] for this Home now: watched for the first line
  /// ([listen]), read at Invite's tap. Away, neither the hub's People state
  /// nor its gates are asked for; with People not on, not its gates.
  PeopleShare _share({required bool listen}) {
    T get<T>(ProviderListenable<T> p) => listen ? ref.watch(p) : ref.read(p);
    final atHome = get(gateAtHomeProvider(widget.connectionId));
    final state = atHome ? peopleHeard(get(peopleStateProvider(widget.connectionId))) : null;
    final gates = state != null && state.on ? get(homeGatesProvider(widget.connectionId)).valueOrNull : null;
    return peopleShare(atHome: atHome, state: state, gates: gates);
  }

  /// The first line when no gate can be shared yet: only at home, with
  /// People on and the hub's whole gate list known.
  Widget? _noGateRow(AppLocalizations l10n) {
    final form = switch (_share(listen: true)) {
      PeopleShareNone(:final form) => form,
      PeopleShareCan() || PeopleShareNotKnown() => null,
    };
    return switch (form) {
      null => null,
      PeopleNoGateAsk(:final gate) => ListTile(
          key: const Key('people-no-gate-ask'),
          leading: const Icon(Icons.fence),
          title: Text(l10n.peopleAutoClose(gate.name)),
          trailing: FilledButton(
            key: const Key('people-no-gate-yes'),
            onPressed: _working ? null : () => _autoCloseYes(gate),
            child: Text(l10n.peopleYes),
          ),
        ),
      PeopleNoGateSetUp(:final entry, :final gate) => ListTile(
          key: const Key('people-no-gate-setup'),
          leading: const Icon(Icons.fence),
          title: Text(l10n.peopleNoGateSetUp(gate.name)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _working ? null : () => _setUp(entry, gate),
        ),
      PeopleNoGateNone() => ListTile(
          key: const Key('people-no-gate'),
          leading: const Icon(Icons.fence),
          title: Text(l10n.peopleNoGateShareable),
        ),
    };
  }

  /// Asks for the lists again; with [gates], the Home's People gates too
  /// (for New link: a hub heard again brings them), not waited for: the
  /// verifier may ping the hub for them.
  Future<void> _load({bool gates = false}) async {
    final load = ++_loads;
    if (gates) unawaited(ref.read(peopleHomesProvider.notifier).refresh());
    final (m, members) = await _client.members(widget.home);
    final (i, invites) = await _client.invites(widget.home);
    final (l, links) = await _client.links(widget.home);
    if (!mounted || load != _loads) return;
    final r = [m, i, l].firstWhere((r) => r != PeopleCall.ok, orElse: () => PeopleCall.ok);
    setState(() {
      _error = peopleCallError(context.l10n, r);
      // Not heard: no lists left to act on, only the error.
      _members = m == PeopleCall.ok ? members : null;
      _invites = i == PeopleCall.ok ? invites : const [];
      _links = l == PeopleCall.ok ? links : const [];
    });
  }

  /// [r] said when it didn't go through ([said] instead, when given); the
  /// lists asked again either way.
  Future<void> _done(PeopleCall r, {String? said}) async {
    if (!mounted) return;
    final error = said ?? peopleCallError(context.l10n, r);
    if (error != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    await _load();
  }

  Future<void> _renameHome() async {
    if (_working) return;
    final got = await showDialog<_NameAction>(
      context: context,
      builder: (_) => _NameDialog(title: context.l10n.peopleHomeName, name: _name),
    );
    final name = got?.name;
    if (name == null || name == _name || !mounted) return;
    await _once(() async {
      final r = await _client.setHomeName(widget.home, name);
      if (r == PeopleCall.ok && mounted) {
        setState(() => _name = name);
        // The name as the verifier kept it (cleaned), when it lists it.
        await ref.read(peopleHomesProvider.notifier).refresh();
        final kept = ref.read(peopleHomesProvider).where((h) => h.home == widget.home).firstOrNull?.name;
        if (kept != null && mounted) setState(() => _name = kept);
      }
      return r;
    });
  }

  /// One change at a time: a second tap waits for the first's answer.
  /// [said], when it gives a line, replaces the one for the call's answer.
  Future<void> _once(Future<PeopleCall> Function() call, {String? Function()? said}) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final r = await call();
      await _done(r, said: said?.call());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Limits, as on Remote control before: it talks to the hub only, so it
  /// opens while the People server can't be reached too.
  Future<void> _limits() => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => PeopleLimitsScreen(connectionId: widget.connectionId)),
      );

  /// People off, asked first. The screen closes once the hub was told (the
  /// gate's page under it reads People again); when the hub didn't answer it
  /// stays, with the line.
  Future<void> _turnOff() async {
    if (_working) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    if (!await peopleAskOff(context) || !mounted) return;
    setState(() => _working = true);
    final PeopleOff r;
    try {
      r = await peopleOff(container, widget.connectionId);
    } finally {
      if (mounted) setState(() => _working = false);
    }
    final line = switch (r) {
      PeopleOff.done => null,
      // The line the Remote control row used to show, said as People closes.
      PeopleOff.serverLater => l10n.peopleDropLater,
      PeopleOff.hubNoAnswer => l10n.peopleHubNoAnswer,
      PeopleOff.noLogin || PeopleOff.serverRefused => l10n.peopleRefused,
    };
    if (line != null) messenger.showSnackBar(SnackBar(content: Text(line)));
    if (r.told && mounted) await navigator.maybePop();
  }

  Future<void> _reject(PeopleMemberPhone phone) =>
      _once(() => _client.decidePhone(widget.home, phone.phone, approve: false));

  /// Asks first, naming the person and the model the phone gave.
  Future<void> _approve(PeopleMember m, PeopleMemberPhone phone) async {
    if (_working) return;
    final l10n = context.l10n;
    final name = m.name ?? l10n.peopleNoName;
    final model = phone.model;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(model == null ? l10n.peopleApproveConfirmNoModel(name) : l10n.peopleApproveConfirm(name, model)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('people-approve-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.peopleApprove),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _once(() => _client.decidePhone(widget.home, phone.phone, approve: true));
  }

  Future<void> _member(PeopleMember m) async {
    if (_working) return;
    final l10n = context.l10n;
    final action = await showDialog<_NameAction>(
      context: context,
      builder: (_) => _NameDialog(title: l10n.peopleMemberName, name: m.name, removable: !m.owner),
    );
    if (action == null || !mounted) return;
    if (action.remove) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.peopleRemoveConfirm(m.name ?? l10n.peopleNoName)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
            ),
            FilledButton(
              key: const Key('people-remove-yes'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.peopleRemove),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      await _once(() => _client.removeMember(widget.home, m.person));
    } else if (action.name != null && action.name != m.name) {
      await _once(() => _client.renameMember(widget.home, m.person, action.name!));
    }
  }

  /// Invite: the form, unless no gate can be shared (the person would join
  /// a home with nothing in it). The hub's own list, as the first line is
  /// drawn from, stops at once; otherwise the verifier is asked for this
  /// Home's gates, + busy meanwhile ([peopleInviteCheck], at most 8 s), and
  /// no answer leaves it to the hub's list: any doubt opens the form.
  Future<void> _add() async {
    if (_working || _inviting) return;
    var share = _share(listen: false);
    if (share is! PeopleShareNone) {
      setState(() => _inviting = true);
      try {
        share = await peopleInviteCheck(local: share, ask: _verifierGates);
      } finally {
        if (mounted) setState(() => _inviting = false);
      }
      // Not over another screen, if this one was left meanwhile.
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    }
    switch (share) {
      case PeopleShareNone(:final form):
        await _noGateStop(form);
      case PeopleShareCan() || PeopleShareNotKnown():
        await _invite();
    }
  }

  /// The gates the verifier offers People in this Home now, or null when it
  /// gave none for it (not heard, offline, pending). Never the kept list.
  Future<List<PeopleGate>?> _verifierGates() async {
    final (r, homes, _) = await _client.homes();
    if (r != PeopleCall.ok) return null;
    final home = homes.where((h) => h.home == widget.home).firstOrNull;
    if (home == null || home.offline || home.pending) return null;
    return home.gates;
  }

  Future<void> _invite() async {
    if (_asksName() && !await _askName()) return;
    if (!mounted) return;
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PeopleAddScreen(home: widget.home)),
    );
    if (sent == true && mounted) await _load();
  }

  /// Whether Invite asks for the Home's name first: once on this phone, and
  /// only while the Home has none. Decided at once, so an Invite that
  /// doesn't ask opens with no wait.
  bool _asksName() => _name == null && ref.read(sharedPreferencesProvider).getBool(peopleNameAskedKey(widget.home)) != true;

  /// The Home's name, asked before Invite (people-navigation.md, change 5):
  /// the name dialog, filled in with the hub's name in ZigDash. Save sends
  /// it, + showing it on its way, then the People list is asked again; Cancel
  /// goes on; a refusal or no answer is said, then goes on. A name the list
  /// brings while the ask is open stays, and nothing is sent. The ask, the
  /// save and the list all run under [_working], so a second tap of + doesn't
  /// ask again. Whether Invite opens: this screen still on top.
  Future<bool> _askName() async {
    if (_working) return false;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final client = _client;
    final homes = ref.read(peopleHomesProvider.notifier);
    final prefs = ref.read(sharedPreferencesProvider);
    setState(() => _working = true);
    try {
      String? hub;
      try {
        // As ZigDash has it now: a hub renamed since is offered by its new
        // name. Not waited for long: the field can be empty.
        final all = await ref.read(connectionsStreamProvider.future).timeout(const Duration(seconds: 2));
        hub = all.where((c) => c.id == widget.connectionId).firstOrNull?.name;
      } catch (_) {
        // No hub's name to offer: an empty field.
      }
      if (!mounted) return false;
      try {
        // Asked once, whatever the answer.
        await prefs.setBool(peopleNameAskedKey(widget.home), true);
      } catch (_) {}
      if (!mounted) return false;
      final got = await showDialog<_NameAction>(
        context: context,
        // A second tap of + lands here: it mustn't answer for the owner.
        barrierDismissible: false,
        builder: (_) => _NameDialog(title: l10n.peopleHomeName, name: hub == null ? null : _cutName(hub)),
      );
      final name = got?.name;
      // A name the list brought while the ask was open stays.
      if (name != null && _name == null) {
        if (mounted) setState(() => _inviting = true);
        try {
          PeopleCall r;
          try {
            r = await client.setHomeName(widget.home, name);
          } catch (_) {
            r = PeopleCall.refused;
          }
          if (r == PeopleCall.ok) {
            if (mounted) setState(() => _name = name);
            // The name as the verifier kept it (cleaned) comes with the list.
            try {
              await homes.refresh();
            } catch (_) {}
          } else {
            messenger.showSnackBar(SnackBar(content: Text(peopleCallError(l10n, r) ?? l10n.peopleRefused)));
          }
        } finally {
          if (mounted) setState(() => _inviting = false);
        }
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
    return mounted && (ModalRoute.of(context)?.isCurrent ?? false);
  }

  /// Invite with no gate to share: the first line's words as a dialog,
  /// whose button is the fix where one tap can be.
  Future<void> _noGateStop(PeopleNoGate form) async {
    final l10n = context.l10n;
    final (title, fix) = switch (form) {
      PeopleNoGateAsk(:final gate) => (l10n.peopleAutoClose(gate.name), l10n.peopleYes),
      PeopleNoGateSetUp(:final gate) => (l10n.peopleNoGateSetUp(gate.name), l10n.gatePairSetUp),
      PeopleNoGateNone() => (l10n.peopleNoGateShareable, null),
    };
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final material = MaterialLocalizations.of(ctx);
        return AlertDialog(
          key: const Key('people-invite-no-gate'),
          title: Text(title),
          actions: fix == null
              ? [
                  TextButton(
                    key: const Key('people-invite-no-gate-ok'),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(material.okButtonLabel),
                  ),
                ]
              : [
                  // Never Yes as the only way out of a question about the gate.
                  TextButton(
                    key: const Key('people-invite-no-gate-cancel'),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(material.cancelButtonLabel),
                  ),
                  FilledButton(
                    key: const Key('people-invite-no-gate-fix'),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(fix),
                  ),
                ],
        );
      },
    );
    if (go != true || !mounted) return;
    switch (form) {
      case PeopleNoGateAsk(:final gate):
        if (_working) return;
        setState(() => _inviting = true);
        final bool took;
        try {
          took = await _closesByItself(gate);
        } finally {
          if (mounted) setState(() => _inviting = false);
        }
        if (!took || !mounted) return;
        // The hub has said it: the form doesn't wait for the verifier's list.
        unawaited(_gatesAgain(gate.ieee));
        // Not over another screen, if this one was left meanwhile.
        if (ModalRoute.of(context)?.isCurrent ?? false) await _invite();
      case PeopleNoGateSetUp(:final entry, :final gate):
        // Back on People when setup ends; the form doesn't open by itself.
        await _setUp(entry, gate);
      case PeopleNoGateNone():
        break;
    }
  }

  Future<void> _cancel(PeopleInvite i) => _once(() => _client.cancelInvite(i.id));

  Future<void> _newLink(List<PeopleGate> gates) async {
    if (_working) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PeopleLinkScreen(home: widget.home, gates: gates)),
    );
    // Made or not, the list as the verifier has it now.
    if (mounted) await _load(gates: true);
  }

  /// Asks first, naming the link.
  Future<void> _revoke(PeopleLink link) async {
    if (_working) return;
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.peopleLinkRevokeConfirm(link.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('people-link-revoke-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.peopleLinkRevoke),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    var hourly = false;
    await _once(() async {
      final (r, overHour) = await _client.revokeLink(link.id);
      hourly = overHour;
      return r;
    }, said: () => hourly ? l10n.peopleLinkTooMany : null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final when = DateFormat.MMMd(locale).add_Hm();
    final members = _members;
    final now = DateTime.now();
    final gates = ref.watch(peopleHomesProvider).where((h) => h.home == widget.home).firstOrNull?.gates ?? const <PeopleGate>[];
    String gateName(String key) => gates.where((g) => g.key == key).firstOrNull?.name ?? l10n.peopleLinkGateNoName;
    final query = _query.trim().toLowerCase();
    bool found(String text) => query.isEmpty || text.toLowerCase().contains(query);
    String nameOf(PeopleMember m) => m.name ?? l10n.peopleNoName;
    final waiting = peopleSorted([
      for (final m in members ?? const <PeopleMember>[])
        for (final p in m.phones)
          if (!p.approved) (m, p),
    ], (x) => nameOf(x.$1));
    final invites = peopleSorted(_invites, (i) => i.name);
    final people = peopleSorted(members ?? const <PeopleMember>[], nameOf, first: (m) => m.owner);
    final live = [for (final l in _links) if (!l.endedAt(now)) l];
    final ended = [for (final l in _links) if (l.endedAt(now)) l];
    // The field shows for a long list, and stays while it holds text.
    final searchable = waiting.length + invites.length + live.length + people.length + ended.length > peopleSearchFrom || _query.isNotEmpty;
    final noGate = _noGateRow(l10n);

    Widget heading(String key, String text, int count) => Padding(
          key: ValueKey('people-heading-$key'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(count > 0 ? '$text · $count' : text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
        );

    // One flat list of rows, built as they scroll into view.
    final rows = <Widget Function()>[
      if (noGate != null) () => noGate,
      () => ListTile(
            key: const Key('people-home-name'),
            title: Text(_name ?? l10n.peopleHomeNameEmpty, style: theme.textTheme.titleLarge),
            trailing: const Icon(Icons.edit_outlined),
            onTap: _renameHome,
          ),
      if (_error != null)
        () => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, key: const Key('people-error'), style: TextStyle(color: theme.colorScheme.error)),
            ),
      if (members == null && _error == null) () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
    ];
    var shown = 0;
    void section(String key, String title, List<Widget Function()> items, {int? count, Widget Function()? top}) {
      if (items.isEmpty && top == null) return;
      shown += items.length;
      rows.add(() => heading(key, title, count ?? items.length));
      if (top != null) rows.add(top);
      rows.addAll(items);
    }

    section('waiting', l10n.peopleWaitingList, [
      for (final (m, p) in waiting)
        if (found(nameOf(m)))
          () => ListTile(
                key: ValueKey('people-waiting-${p.phone}'),
                title: Text(nameOf(m)),
                subtitle: p.model == null && p.signedInAt == null
                    ? null
                    : Row(
                        children: [
                          // What the phone said it is: anyone's words, kept to one line.
                          if (p.model != null)
                            Flexible(
                              child: Text(
                                l10n.peopleSaysModel(p.model!),
                                key: ValueKey('people-waiting-model-${p.phone}'),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          if (p.model != null && p.signedInAt != null) const Text(' · '),
                          if (p.signedInAt != null) Text(when.format(p.signedInAt!), maxLines: 1),
                        ],
                      ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: ValueKey('people-reject-${p.phone}'),
                      onPressed: _working ? null : () => _reject(p),
                      child: Text(l10n.peopleReject),
                    ),
                    FilledButton(
                      key: ValueKey('people-approve-${p.phone}'),
                      onPressed: _working ? null : () => _approve(m, p),
                      child: Text(l10n.peopleApprove),
                    ),
                  ],
                ),
              ),
    ]);
    section('invited', l10n.peopleInvitedList, [
      for (final i in invites)
        if (found(i.name))
          () => ListTile(
                key: ValueKey('people-invite-${i.id}'),
                title: Text(i.name),
                subtitle: Text([if (i.contact case final c?) ltr(c), l10n.peopleInviteUntil(when.format(i.expires))].join(' · ')),
                trailing: IconButton(
                  key: ValueKey('people-invite-cancel-${i.id}'),
                  tooltip: l10n.peopleCancelInvite,
                  icon: const Icon(Icons.close),
                  onPressed: _working ? null : () => _cancel(i),
                ),
              ),
    ]);
    if (members != null) {
      final liveRows = [
        for (final link in live)
          if (found(link.label))
            () => ListTile(
                  key: ValueKey('people-link-${link.id}'),
                  title: Text(link.label),
                  subtitle: Text([
                    gateName(link.gate),
                    l10n.peopleLinkPressesLeft(link.pressesLeft),
                    l10n.peopleLinkUntil(when.format(link.expires)),
                  ].join(' · ')),
                  trailing: IconButton(
                    key: ValueKey('people-link-revoke-${link.id}'),
                    tooltip: l10n.peopleLinkRevoke,
                    icon: const Icon(Icons.link_off),
                    onPressed: _working ? null : () => _revoke(link),
                  ),
                ),
      ];
      // New link is no match for a search: it hides while one is typed.
      section(
        'links',
        l10n.peopleLinksList,
        liveRows,
        top: gates.isNotEmpty && query.isEmpty
            ? () => ListTile(
                  key: const Key('people-link-new'),
                  leading: const Icon(Icons.add_link),
                  title: Text(l10n.peopleLinkNew),
                  onTap: _working ? null : () => _newLink(gates),
                )
            : null,
      );
    }
    section('members', l10n.peopleMembersList, [
      for (final m in people)
        if (found(nameOf(m)))
          () => ListTile(
                key: ValueKey('people-member-${m.person}'),
                leading: Icon(m.owner ? Icons.star_outline : Icons.person_outline),
                title: Text(nameOf(m)),
                subtitle: Text(m.owner ? l10n.peopleOwnerRole : l10n.peopleMemberRole),
                onTap: () => _member(m),
              ),
    ]);
    if (members != null) {
      section('ended', l10n.peopleLinksEnded, [
        for (final link in ended)
          if (found(link.label))
            () => ListTile(
                  key: ValueKey('people-link-${link.id}'),
                  enabled: false,
                  title: Text(link.label),
                  subtitle: Text('${gateName(link.gate)} · ${l10n.peopleLinkEnded}'),
                  // Expired by this phone's clock only: the verifier's may
                  // be behind, so it can still be revoked.
                  trailing: link.revoked || link.pressesLeft <= 0
                      ? null
                      : IconButton(
                          key: ValueKey('people-link-revoke-${link.id}'),
                          tooltip: l10n.peopleLinkRevoke,
                          icon: const Icon(Icons.link_off),
                          onPressed: _working ? null : () => _revoke(link),
                        ),
                ),
      ]);
    }
    if (query.isNotEmpty && shown == 0) {
      rows.add(() => Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.peopleSearchNone, key: const Key('people-search-none')),
          ));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.peopleTitle),
        actions: [
          PopupMenuButton<_Menu>(
            key: const Key('people-menu'),
            enabled: !_working,
            onSelected: (m) => unawaited(m == _Menu.limits ? _limits() : _turnOff()),
            itemBuilder: (_) => [
              PopupMenuItem(key: const Key('people-menu-limits'), value: _Menu.limits, child: Text(l10n.peopleLimits)),
              PopupMenuItem(key: const Key('people-menu-off'), value: _Menu.off, child: Text(l10n.peopleTurnOffYes)),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('people-add'),
        onPressed: _inviting ? null : _add,
        label: Text(l10n.peopleInviteAdd),
        icon: _inviting
            ? Builder(
                builder: (context) => SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    key: const Key('people-add-working'),
                    strokeWidth: 2.5,
                    color: IconTheme.of(context).color,
                  ),
                ),
              )
            : const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  key: const Key('people-search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.peopleSearch,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('people-search-clear'),
                            tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                            icon: const Icon(Icons.close),
                            onPressed: _search.clear,
                          ),
                  ),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(gates: true),
                child: ListView.builder(
                  key: const Key('people-list'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  // Room under the last row for the Invite button.
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[i](),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the owner chose: a new name, or (a person) out of the Home.
class _NameAction {
  const _NameAction({this.name, this.remove = false});
  final String? name;
  final bool remove;
}

/// A name to change (1 to 40 characters); Remove when [removable].
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, this.name, this.removable = false});
  final String title;
  final String? name;
  final bool removable;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final v = _controller.text.trim();
    if (v.isNotEmpty) Navigator.pop(context, _NameAction(name: v));
  }

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('people-name-field'),
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _save(),
      ),
      actions: [
        if (widget.removable)
          TextButton(
            key: const Key('people-remove'),
            onPressed: () => Navigator.pop(context, const _NameAction(remove: true)),
            child: Text(context.l10n.peopleRemove),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(material.cancelButtonLabel)),
        FilledButton(key: const Key('people-name-save'), onPressed: _save, child: Text(material.saveButtonLabel)),
      ],
    );
  }
}
