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
  HomeGateGuard._(this._mgr, this._follower, this._lanQuiet)
    : _fixed = null,
      _generation = _mgr!.isConnected ? _mgr.connectionGeneration : -1;

  /// A guard that answers at once with [gates] and reads no lists (tests).
  @visibleForTesting
  HomeGateGuard.fixed(HomeGates gates, {MqttManager? mgr})
    : _mgr = mgr,
      _follower = null,
      _fixed = gates,
      _lanQuiet = Duration.zero,
      _generation = 0;

  /// Subscribes and starts following; [quiet] and [cap] as in
  /// HomeGatesFollower.
  static Future<HomeGateGuard> open({
    required SharedPreferences prefs,
    required String connectionId,
    required MqttManager mgr,
    Duration quiet = const Duration(milliseconds: 300),
    Duration cap = const Duration(seconds: 3),
  }) async {
    final initial = await readHomeGates(prefs, connectionId);
    final follower = HomeGatesFollower(
      prefs: prefs,
      connectionId: connectionId,
      initial: initial,
      messages: mgr.subscribe(GateTopics.gatesFilter),
      quiet: _quietFor(mgr, quiet),
      cap: cap,
    );
    return HomeGateGuard._(mgr, follower, quiet);
  }

  /// [lan] on the home network; off it (a remote address, 4G, TLS) the
  /// burst may come slower, so the quiet time is longer.
  static Duration _quietFor(MqttManager mgr, Duration lan) =>
      mgr.activeEndpoint == null || mgr.activeEndpoint == MqttEndpoint.local
      ? lan
      : lan * 4 > const Duration(seconds: 1)
      ? lan * 4
      : const Duration(seconds: 1);

  final MqttManager? _mgr;
  final HomeGatesFollower? _follower;
  final HomeGates? _fixed;
  final Duration _lanQuiet;

  // The connection the follower last waited a burst for; -1: none yet.
  int _generation;

  /// The Home's gates once the burst of the current connection has
  /// arrived. A connection made (or remade, after a broker restart or a
  /// frozen app) since the last burst means a new one, so a verdict never
  /// rests on a view from before it. Callers connect first; while
  /// disconnected this answers from the last view (the command then fails
  /// to reach home anyway).
  ///
  /// Over the relay no gate list arrives yet: the Engine's mirror of the
  /// gates to away phones comes with its gate support (task C6), and until
  /// then a remote phone answers from its cache, which the follower keeps
  /// from the last time it was home or on a direct address.
  Future<HomeGates> gates() async {
    final follower = _follower;
    if (follower == null) return _fixed!;
    final mgr = _mgr!;
    // Until the generation holds still: a reconnect during the wait means
    // one more burst.
    while (mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay &&
        mgr.connectionGeneration != _generation) {
      _generation = mgr.connectionGeneration;
      follower
        ..quiet = _quietFor(mgr, _lanQuiet)
        ..subscribed();
      await follower.settled;
    }
    await follower.settled;
    // The hub's list came on a direct connection, with at least one gate
    // message and a full quiet time after it: a cache that couldn't be
    // read is replaced. Silence alone never confirms anything.
    if (follower.gates.suspect &&
        follower.burstComplete &&
        follower.heardFromHub &&
        mgr.isConnected &&
        mgr.activeEndpoint != MqttEndpoint.relay) {
      await follower.confirm();
    }
    return follower.gates;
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
