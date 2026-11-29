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
  HomeGateGuard._(this._mgr, this._follower, this._lanQuiet, this._cap)
    : _fixed = null,
      _generation = -1;

  /// A guard that answers at once with [gates] and reads no lists (tests).
  @visibleForTesting
  HomeGateGuard.fixed(HomeGates gates, {MqttManager? mgr})
    : _mgr = mgr,
      _follower = null,
      _fixed = gates,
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
    return HomeGateGuard._(mgr, follower, quiet, cap);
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
    try {
      await mgr.subscribedOn(GateTopics.gatesFilter).timeout(_cap);
      _acked = mgr.connectionGeneration == gen;
    } catch (_) {
      // The cap, or the broker refused: answer from the cache, confirm
      // nothing.
      _acked = false;
    }
    follower
      ..quiet = _quietFor(mgr, _lanQuiet)
      ..subscribed();
    await follower.settled;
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
    await follower.dispose();
    _mgr?.unsubscribe(GateTopics.gatesFilter);
  }
}
