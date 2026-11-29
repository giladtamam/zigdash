import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../engine/engine_status.dart';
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
  HomeGateGuard._(this._mgr, this._follower, this._cap)
    : _fixed = null,
      _generation = -1 {
    // Counted per connection, from what really arrived: a value replayed
    // from an earlier connection (generation -1 or older) is not this
    // connection's.
    _subs.add(
      _mgr!.subscribe(GateTopics.gatesFilter).listen((m) {
        if (_isCurrent(m)) _heardGen = m.connectionGeneration;
      }),
    );
    _subs.add(
      _mgr.subscribe(EngineTopics.state).listen((m) {
        if (!_isCurrent(m)) return;
        _markerGen = m.connectionGeneration;
        for (final c in _markerWaiters) {
          if (!c.isCompleted) c.complete();
        }
        _markerWaiters.clear();
      }),
    );
  }

  /// A guard that answers at once with [gates] and reads no lists (tests).
  @visibleForTesting
  HomeGateGuard.fixed(HomeGates gates, {MqttManager? mgr})
    : _mgr = mgr,
      _follower = null,
      _fixed = gates,
      _cap = Duration.zero,
      _generation = 0;

  /// Subscribes and starts following. [silence] is how long nothing at
  /// all may arrive before the guard concludes no Engine is answering
  /// (doubled off the home network); [cap] bounds every wait.
  static Future<HomeGateGuard> open({
    required SharedPreferences prefs,
    required String connectionId,
    required MqttManager mgr,
    Duration silence = const Duration(seconds: 1),
    Duration cap = const Duration(seconds: 3),
  }) async {
    final initial = await readHomeGates(prefs, connectionId);
    final follower = HomeGatesFollower(
      prefs: prefs,
      connectionId: connectionId,
      initial: initial,
      messages: mgr.subscribe(GateTopics.gatesFilter),
      quiet: silence,
      cap: cap,
    );
    return HomeGateGuard._(mgr, follower, cap).._silence = silence;
  }

  final MqttManager? _mgr;
  final HomeGatesFollower? _follower;
  final HomeGates? _fixed;
  final Duration _cap;
  Duration _silence = const Duration(seconds: 1);
  final _subs = <StreamSubscription<MqttRxMessage>>[];

  // The connection the last burst was waited for; -1: none yet.
  int _generation;
  // The latest connection on which a gate message, and the Engine's
  // state, arrived.
  int _heardGen = -1;
  int _markerGen = -1;
  final _markerWaiters = <Completer<void>>[];

  bool _isCurrent(MqttRxMessage m) =>
      m.connectionGeneration >= 0 &&
      m.connectionGeneration == _mgr!.connectionGeneration;

  Duration get _silenceNow =>
      _mgr!.activeEndpoint == MqttEndpoint.local ? _silence : _silence * 2;

  /// The Home's gates once this connection's list is known
  /// (docs/design/gate-press.md §3.1): the Engine publishes every gate copy
  /// before its state message, so its state arriving on this connection
  /// means the list before it is complete. With no gate message and no
  /// state for [_silenceNow], no Engine is answering, and without one there
  /// is no gate. Gate copies with no state yet wait for it, up to the cap.
  /// A reconnect (a broker restart, a frozen app) means a new list. While
  /// disconnected this answers from the last view (the command then fails
  /// to reach home anyway).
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
      follower
        ..quiet = _silenceNow
        ..subscribed();
      await _listKnown(gen);
    }
    await follower.settled;
    final gen = _generation;
    final complete =
        _markerGen == gen || (_heardGen != gen && follower.burstComplete);
    // A cache that couldn't be read is replaced only by a list known
    // complete on a direct connection, never by a guess.
    if (follower.gates.suspect &&
        complete &&
        mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay &&
        mgr.connectionGeneration == gen) {
      await follower.confirm();
    }
    return follower.gates;
  }

  /// Waits for connection [gen]'s list: the Engine's state, or silence,
  /// or (gate copies but no state) the state up to the cap.
  Future<void> _listKnown(int gen) async {
    final follower = _follower!;
    Future<void> marker() {
      if (_markerGen == gen) return Future.value();
      final c = Completer<void>();
      _markerWaiters.add(c);
      return c.future;
    }

    try {
      await Future.any([
        marker(),
        follower.settled.then((_) async {
          if (_heardGen == gen && _markerGen != gen) await marker();
        }),
      ]).timeout(_cap);
    } on TimeoutException {
      // The cap: answer from what arrived.
    }
  }

  /// What a surface may do with [command] on device [ieee] (null command: a
  /// plain toggle of [toggleKey]). Until the Engine answers that it
  /// supports gate presses (C7), a gate is never pressed from here.
  Future<GateShortcutVerdict> verdict({
    required String ieee,
    required Map<String, Object?>? command,
    required String? toggleKey,
    bool engineSupportsGates = false,
  }) async {
    final gates = await this.gates();
    return gateShortcutVerdict(
      command,
      gates[ieee],
      toggleKey: toggleKey,
      suspect: gates.suspect,
      topicTargetsGate: false,
      engineSupportsGates: engineSupportsGates,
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
    final gates = await this.gates();
    if (gates.isEmpty) return actions;
    final (devices, groups) = base.isEmpty || _mgr == null
        ? (null, null)
        : await (
            _retained('$base/bridge/devices', listWait),
            _retained('$base/bridge/groups', listWait),
          ).wait;
    final matcher = GateMatcher(
      base: base,
      gates: gates,
      ieeeByName: devices == null ? null : _ieeeByName(devices),
      groups: groups == null ? null : parseBridgeGroups(groups),
    );
    return [
      for (final a in actions)
        if (!matcher.targetsGate(a.setTopic)) a,
    ];
  }

  /// A retained list's payload, or null when none arrives within [wait].
  Future<String?> _retained(String topic, Duration wait) async {
    try {
      final m = await _mgr!
          .subscribe(topic)
          .firstWhere((m) => m.payload.isNotEmpty)
          .timeout(wait);
      return m.payload;
    } catch (_) {
      return null;
    } finally {
      _mgr!.unsubscribe(topic);
    }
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
    final follower = _follower;
    if (follower == null) return;
    for (final sub in _subs) {
      await sub.cancel();
    }
    for (final c in _markerWaiters) {
      if (!c.isCompleted) c.complete();
    }
    await follower.dispose();
    // The follower's subscription and the guard's own two.
    _mgr?.unsubscribe(GateTopics.gatesFilter);
    _mgr?.unsubscribe(GateTopics.gatesFilter);
    _mgr?.unsubscribe(EngineTopics.state);
  }
}
