import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../discovery/models/z2m_device.dart';
import '../scenes/models/scene.dart';
import 'gate.dart';
import 'gate_matcher.dart';
import 'gate_shortcuts.dart';
import 'gate_store.dart';

/// One Home's gates for code that sends commands outside the widget tree
/// (the headless shortcut engine: Quick Settings tiles, widgets, Device
/// Controls, NFC tags, scene shortcuts). It follows the hub's retained
/// `zigdash/gates/#` copies and answers only once their burst has arrived,
/// so a cold tap never treats a gate as a plain relay
/// (docs/design/gate-press.md §3.3, §3.5).
class HomeGateGuard {
  HomeGateGuard._(
    this._mgr,
    this._follower,
    this._lanQuiet,
    this._cap,
    String phoneId,
  ) : _fixed = null,
      _phoneId = phoneId,
      _generation = -1 {
    // Each new connection's list is awaited when it connects, not at the
    // first tap, and a view is redrawn on every status or endpoint change
    // ([missingOnHub] depends on both).
    final mgr = _mgr!;
    final follower = _follower!;
    // With any gate the manager asks the hub's clock on every connection
    // (gate-press.md §3.3).
    void tell(HomeGates g) =>
        mgr.setGates({for (final e in g.gates) e.ieee}, from: phoneId);
    tell(follower.gates);
    _connection = [
      mgr.status$.listen((_) => _connectionChanged()),
      mgr.endpoint$.listen((_) => _connectionChanged()),
      follower.changes.listen(tell),
    ];
  }

  /// A guard that answers at once with [gates] and reads no lists (tests).
  @visibleForTesting
  HomeGateGuard.fixed(HomeGates gates, {MqttManager? mgr})
    : _mgr = mgr,
      _follower = null,
      _fixed = gates,
      _phoneId = '',
      _lanQuiet = Duration.zero,
      _cap = Duration.zero,
      _generation = 0;

  /// Subscribes and starts following. [quiet] is how long after the
  /// broker's SUBACK nothing more may arrive for the list to be complete
  /// (four times longer off the home network, at least 1 s); [cap] bounds
  /// every wait.
  static Future<HomeGateGuard> open({
    required SharedPreferences prefs,
    required String connectionId,
    required MqttManager mgr,
    Duration quiet = const Duration(milliseconds: 300),
    Duration cap = const Duration(seconds: 3),
  }) async {
    final initial = await readHomeGates(prefs, connectionId);
    // This session's gate copies first: a wildcard subscription replays
    // only its last message, and a watcher back within the grace period
    // sends no new SUBSCRIBE.
    final seen = mgr.liveUnder('zigdash/gates/');
    final live = mgr.subscribe(GateTopics.gatesFilter);
    final follower = HomeGatesFollower(
      prefs: prefs,
      connectionId: connectionId,
      initial: initial,
      messages: seen.isEmpty ? live : _seeded(seen, live),
      quiet: _quietFor(mgr, quiet),
      cap: cap,
    );
    return HomeGateGuard._(mgr, follower, quiet, cap, gatePhoneId(prefs));
  }

  static Stream<MqttRxMessage> _seeded(
    List<MqttRxMessage> seen,
    Stream<MqttRxMessage> live,
  ) async* {
    yield* Stream.fromIterable(seen);
    yield* live;
  }

  /// [lan] on the home network; off it (a remote address, 4G, TLS) the
  /// retained copies may come slower after the SUBACK.
  static Duration _quietFor(MqttManager mgr, Duration lan) =>
      mgr.activeEndpoint == null || mgr.activeEndpoint == MqttEndpoint.local
      ? lan
      : (lan * 4 > const Duration(seconds: 1)
            ? lan * 4
            : const Duration(seconds: 1));

  final MqttManager? _mgr;
  final HomeGatesFollower? _follower;
  final HomeGates? _fixed;
  final String _phoneId;
  final Duration _lanQuiet;
  final Duration _cap;

  // The connection whose list was last waited for; -1: none yet.
  int _generation;
  // That connection's SUBACK arrived before the cap.
  var _acked = false;
  // The wait for that connection's list, shared: a second tap at the same
  // moment waits for the same SUBACK, never only for the follower's first
  // quiet time.
  Future<void>? _listWait;
  // That wait has ended for [_generation] (SUBACK or cap, then the quiet).
  var _listKnown = false;
  // The Home's retained device and group lists, followed from the first
  // check that needs them (a gate Home's taps and scenes) until [dispose].
  final _lists = <String, _RetainedList>{};
  // Wakes [watch] when the list wait ends or the connection changes
  // ([missingOnHub] may change).
  final _listEnded = StreamController<void>.broadcast();
  var _connection = const <StreamSubscription<Object?>>[];
  var _disposed = false;

  // What [missingOnHub] last depended on, so a broker retrying in the
  // background (connecting, error, connecting…) redraws nothing.
  (bool, MqttEndpoint?, int)? _lastConnection;

  void _connectionChanged() {
    if (_disposed) return;
    unawaited(gates());
    final mgr = _mgr!;
    final now = (mgr.isConnected, mgr.activeEndpoint, mgr.connectionGeneration);
    if (now == _lastConnection) return;
    _lastConnection = now;
    if (!_listEnded.isClosed) _listEnded.add(null);
  }

  /// The Home's gates once this connection's list is known
  /// (docs/design/gate-press.md §3.1): the broker sends the retained gate
  /// copies right after its SUBACK, so the wait is the quiet time measured
  /// from the SUBACK, with no new copy in it. A reconnect (a broker
  /// restart, a frozen app) means a new list. While disconnected this
  /// answers from the last view (the command then fails to reach home
  /// anyway).
  ///
  /// Over the relay no list arrives yet: the Engine's mirror of the gates
  /// to away phones comes with its gate support (task C6); until then a
  /// remote phone answers from its cache, kept from the last time it was
  /// home or on a direct address.
  Future<HomeGates> gates() async {
    final follower = _follower;
    if (follower == null) return _fixed!;
    final mgr = _mgr!;
    // Until the generation holds still: a reconnect during the wait means
    // one more list.
    while (mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay &&
        mgr.connectionGeneration != _generation) {
      final gen = mgr.connectionGeneration;
      _generation = gen;
      await (_listWait = _waitForList(gen));
    }
    await _listWait;
    await follower.settled;
    // A cache that couldn't be read is replaced only by a list known
    // complete: SUBACK, then a full quiet time, on a direct connection
    // that is still the same one. Never by a guess.
    if (follower.gates.suspect &&
        _acked &&
        follower.burstComplete &&
        mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay &&
        mgr.connectionGeneration == _generation) {
      await follower.confirm();
    }
    return follower.gates;
  }

  /// Connection [gen]'s list: its SUBACK (or the cap, or a refusal), then
  /// the quiet time from there.
  Future<void> _waitForList(int gen) async {
    final follower = _follower!;
    final mgr = _mgr!;
    _listKnown = false;
    var refused = false;
    try {
      await mgr.subscribedOn(GateTopics.gatesFilter).timeout(_cap);
      _acked = mgr.connectionGeneration == gen;
    } on TimeoutException {
      // The cap: answer from the cache, confirm nothing.
      _acked = false;
    } catch (_) {
      // Refused (a page home has no gate list, a broker's ACL): the same,
      // and no quiet time for copies that can't come, so a tap isn't
      // delayed.
      _acked = false;
      refused = true;
    }
    if (refused) {
      follower.refused();
    } else {
      follower
        ..quiet = _quietFor(mgr, _lanQuiet)
        ..subscribed();
    }
    await follower.settled;
    if (_generation == gen) _listKnown = true;
    if (!_listEnded.isClosed) _listEnded.add(null);
  }

  /// Gates this phone has that the hub didn't send in this connection's
  /// list ("Gate settings missing on the hub", §3.1). Empty until that list
  /// is known (SUBACK, then a full quiet time, on a direct connection that
  /// is still the same one), so a slow burst never reads as missing.
  Set<String> get missingOnHub {
    final follower = _follower;
    final mgr = _mgr;
    if (follower == null ||
        mgr == null ||
        !_acked ||
        !_listKnown ||
        !mgr.isConnected ||
        mgr.activeEndpoint == MqttEndpoint.relay ||
        mgr.connectionGeneration != _generation) {
      return const {};
    }
    return follower.missingOnHub;
  }

  /// Whether this connection's list is known whole: its SUBACK came before
  /// the cap, the copies then stopped for a full quiet time (the wait didn't
  /// end on the cap), and the connection is direct and still the same one.
  /// Only then does "the hub has no such gate" say something of the hub and
  /// not of the wait. A fixed guard's list is all there is.
  bool get listComplete {
    final follower = _follower;
    if (follower == null) return true;
    final mgr = _mgr!;
    return _acked &&
        _listKnown &&
        follower.burstComplete &&
        mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay &&
        mgr.connectionGeneration == _generation;
  }

  /// The gates as the dashboard draws them: at once from what is known (the
  /// cache, then each hub copy as it arrives), again on every change. A
  /// guard awaits each connection's list as it connects, so [missingOnHub]
  /// and [HomeGatesView.complete] fill in once it is known. Drawing never
  /// waits: what a tap may send is decided by [targetsGate] and [verdict],
  /// which do.
  Stream<HomeGatesView> watch() {
    final follower = _follower;
    if (follower == null) {
      return Stream.value(HomeGatesView(_fixed!, const {}, complete: true));
    }
    return Stream.multi((out) {
      HomeGatesView view() => HomeGatesView(
        follower.gates,
        missingOnHub,
        complete: listComplete,
      );
      final subs = [
        follower.changes.listen((_) => out.add(view())),
        _listEnded.stream.listen((_) => out.add(view())),
      ];
      out.onCancel = () => Future.wait([for (final s in subs) s.cancel()]);
      out.add(view());
    });
  }

  /// What a surface may do with [command] on device [ieee] (null command: a
  /// plain toggle of [toggleKey], or of the gate's own switch when the
  /// shortcut was [pickedAsGate]). Until the Engine answers that it
  /// supports gate presses (C7), a gate is never pressed from here.
  /// [openUnconfirmed] is this phone's gatesOpenUnconfirmed.
  Future<GateShortcutVerdict> verdict({
    required String ieee,
    required Map<String, Object?>? command,
    required String? toggleKey,
    bool pickedAsGate = false,
    bool engineSupportsGates = false,
    Map<String, int> openUnconfirmed = const {},
  }) async {
    final gates = await this.gates();
    final entry = gates[ieee];
    return gateShortcutVerdict(
      command,
      entry,
      toggleKey: toggleKey,
      pickedAsGate: pickedAsGate,
      suspect: gates.suspect,
      topicTargetsGate: false,
      engineSupportsGates: engineSupportsGates,
      openUnconfirmed:
          entry != null && gateOpenUnconfirmed(openUnconfirmed, entry),
    );
  }

  /// [actions] without those that could switch a gate: a scene never
  /// presses a gate (§3.3). Matched by topic, as a scene keeps only
  /// `{setTopic, payload}`, with the Home's retained device and group
  /// lists so a lamp is told from a gate; a target that still can't be told
  /// is dropped. A Home with no gates reads nothing and keeps every action.
  Future<List<SceneAction>> sceneActions(
    List<SceneAction> actions, {
    required String base,
    Duration listWait = const Duration(seconds: 3),
  }) async {
    final matcher = await _matcher(base, listWait);
    if (matcher == null) return actions;
    return [
      for (final a in actions)
        if (!matcher.targetsGate(a.setTopic)) a,
    ];
  }

  /// As [sceneActions], for a copy the hub keeps (a rule that runs a
  /// scene): null when the Home has gates and its device or group list
  /// couldn't be read, so the caller says so instead of saving a rule with
  /// every unknown action dropped.
  Future<List<SceneAction>?> sceneActionsToKeep(
    List<SceneAction> actions, {
    required String base,
    Duration listWait = const Duration(seconds: 3),
  }) async {
    final matcher = await _matcher(base, listWait);
    if (matcher == null) return actions;
    if (matcher.ieeeByName == null || matcher.groups == null) return null;
    return [
      for (final a in actions)
        if (!matcher.targetsGate(a.setTopic)) a,
    ];
  }

  /// Whether publishing to [topic] could switch a gate: the in-app check
  /// before any tile, sheet or own tile sends (§3.3). A gate is pressed
  /// only through the hub, so every command to a gate's device is refused,
  /// its other gangs and settings too. Matched as [sceneActions] matches.
  Future<bool> targetsGate(
    String topic, {
    required String base,
    Duration listWait = const Duration(seconds: 3),
  }) async {
    final matcher = await _matcher(base, listWait);
    return matcher != null && matcher.targetsGate(topic);
  }

  /// The matcher for this connection's gates, or null when the Home has
  /// none (nothing to match, no lists read).
  Future<GateMatcher?> _matcher(String base, Duration listWait) async {
    final gates = await this.gates();
    if (gates.isEmpty) return null;
    final (devices, groups) = base.isEmpty || _mgr == null
        ? (null, null)
        : await (
            _retained('$base/bridge/devices', listWait),
            _retained('$base/bridge/groups', listWait),
          ).wait;
    return GateMatcher(
      base: base,
      gates: gates,
      ieeeByName: devices == null ? null : _ieeeByName(devices),
      groups: groups == null ? null : parseBridgeGroups(groups),
    );
  }

  /// A retained list's latest payload, or null when none arrived within
  /// [wait] of the first ask. Followed from then on, so later taps don't
  /// fetch it again.
  Future<String?> _retained(String topic, Duration wait) async {
    if (_disposed) return null;
    return _lists
        .putIfAbsent(topic, () => _RetainedList(_mgr!, topic))
        .read(wait);
  }

  static Map<String, String>? _ieeeByName(String payload) {
    try {
      return {
        for (final d in parseBridgeDevices(payload))
          if (d.ieeeAddress != null) d.friendlyName: d.ieeeAddress!,
      };
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final s in _connection) {
      await s.cancel();
    }
    for (final l in _lists.values) {
      await l.close();
    }
    _lists.clear();
    await _listEnded.close();
    final follower = _follower;
    if (follower == null) return;
    _mgr?.setGates(const {}, from: _phoneId);
    await follower.dispose();
    _mgr?.unsubscribe(GateTopics.gatesFilter);
  }
}

/// A Home's gates for drawing: [gates] is the guard's live list (read it
/// during the build that this view triggered); [missingOnHub] and
/// [complete] as [HomeGateGuard.missingOnHub] and
/// [HomeGateGuard.listComplete] were when it was made. A new object on
/// every change, so a provider over [HomeGateGuard.watch] always notifies.
class HomeGatesView {
  HomeGatesView(this.gates, this.missingOnHub, {this.complete = false});

  final HomeGates gates;
  final Set<String> missingOnHub;

  /// The hub's whole list for this connection is in [gates]. False unless
  /// said: the phone's kept copy, a list still arriving or one cut off.
  final bool complete;

  /// The gate entry of device [ieee], or null when it isn't a gate.
  GateEntry? gateOf(String? ieee) {
    if (ieee == null) return null;
    final e = gates[ieee];
    return e != null && e.isGate ? e : null;
  }
}

/// A retained list followed for the guard's life: its latest non-empty
/// payload, kept current as the hub republishes it.
class _RetainedList {
  _RetainedList(this._mgr, this._topic) {
    _sub = _mgr.subscribe(_topic).listen((m) {
      if (m.payload.isEmpty) return;
      _latest = m.payload;
      if (!_first.isCompleted) _first.complete();
    }, onError: (Object _) {});
  }

  final MqttManager _mgr;
  final String _topic;
  late final StreamSubscription<MqttRxMessage> _sub;
  final _first = Completer<void>();
  String? _latest;
  // The first wait has run out: later asks answer at once (still null
  // until the hub sends the list), so a gate Home with Zigbee2MQTT down
  // doesn't make every tap wait again.
  var _waited = false;

  Future<String?> read(Duration wait) async {
    if (_latest != null || _waited) return _latest;
    try {
      await _first.future.timeout(wait);
    } on TimeoutException {
      // Nothing yet: the caller treats the list as missing.
    }
    _waited = true;
    return _latest;
  }

  Future<void> close() async {
    await _sub.cancel();
    _mgr.unsubscribe(_topic);
  }
}
