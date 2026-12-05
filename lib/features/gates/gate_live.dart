/// What a gate tile needs to hear before it offers a press
/// (docs/design/gate-press.md §3.4, §4): the Engine heard live, and whether
/// the gate's door sensor is known to be silent. Messages the broker hands
/// over as kept (retained), or values saved or replayed from an earlier
/// connection, say what was, never that anyone is there now.
library;

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../engine/engine_status.dart';
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/mqtt_status.dart';
import 'gate.dart' show ShellyGateState;
import 'gate_store.dart' show saveGateEngine;
import 'gate_tile_view.dart';

/// Keeps whether the Home's Engine presses gates for the headless shortcut
/// engine (gate_store.dart, C8), from a report heard live on this
/// connection only: a retained or saved report may be an Engine since
/// replaced or removed.
Future<void> rememberGateEngine(
  SharedPreferences prefs,
  String connectionId,
  GateEngineHeard heard,
) async {
  final report = heard.report;
  if (report == null || !heard.reportLive) return;
  await saveGateEngine(prefs, connectionId, report.supportsGates);
}

/// What the phone has heard of the Engine on this connection.
class GateEngineHeard {
  const GateEngineHeard({
    this.report,
    this.reportLive = false,
    this.live = false,
    this.away = false,
    this.hubOnline,
    this.lost = false,
  });

  /// The Engine's latest report, retained or not.
  final EngineReport? report;

  /// That report came live on this connection.
  final bool reportLive;

  /// The Engine was heard live within the last 90 s: a pong to this
  /// phone's ping, or a report as it was sent.
  final bool live;

  /// Through the relay.
  final bool away;

  /// Away: whether the hub is on the relay; null when not known.
  final bool? hubOnline;

  /// Not connected, after a connection that was up (or every try failed),
  /// for longer than a quick reconnect takes: nothing reaches home now.
  final bool lost;
}

/// The gate tile's Engine word (§4): pressed through only when it says it
/// handles gates and was heard live within 90 s. Not installed (or waiting
/// for consent or the broker's details), it is off; Zigbee2MQTT too old for
/// it, outdated; stopped after errors, stopped; the connection lost, or
/// away with the hub off the relay, can't reach; a live report without
/// gates, outdated; a report but silent for over 90 s (the Engine paused),
/// not responding; else still waiting for its first word.
GateEngine gateEngineFor(HubEnginePhase? phase, GateEngineHeard heard) {
  switch (phase) {
    case HubEnginePhase.notInstalled ||
        HubEnginePhase.needsConsent ||
        HubEnginePhase.needsBroker:
      return GateEngine.off;
    case HubEnginePhase.tooOld:
      return GateEngine.outdated;
    case HubEnginePhase.stoppedSelf:
      return GateEngine.stopped;
    default:
      break;
  }
  final report = heard.report;
  if (report != null && report.stoppedSelf) return GateEngine.stopped;
  if (heard.lost ||
      (heard.away &&
          (heard.hubOnline == false || phase == HubEnginePhase.unreachable))) {
    return GateEngine.cantReach;
  }
  if (report != null && report.supportsGates && heard.live) {
    return GateEngine.ready;
  }
  if (report != null && !report.supportsGates && heard.reportLive) {
    return GateEngine.outdated;
  }
  if (report != null && phase == HubEnginePhase.paused) {
    return GateEngine.notResponding;
  }
  return GateEngine.checking;
}

/// Follows a Home's Engine for its gate tiles: its report (with whether it
/// came live) and the hub clock's pongs, again when the 90 s window ends.
class GateEngineWatch {
  GateEngineWatch(
    this._mgr, {
    DateTime Function()? now,
    this.liveFor = const Duration(seconds: 90),
    this.lostAfter = const Duration(seconds: 5),
  }) : _now = now ?? DateTime.now {
    _subs = [
      _mgr.subscribe(EngineTopics.state).listen(_onState),
      _mgr.hubClock.heard.listen((_) => _changed()),
      _mgr.status$.listen((_) => _changed()),
      _mgr.endpoint$.listen((_) {
        _followRelay();
        _changed();
      }),
    ];
  }

  final MqttManager _mgr;
  final DateTime Function() _now;

  /// Heard this long ago is still live (the Engine reports every 30 s).
  final Duration liveFor;

  /// A connection that drops counts as lost only after this long, counted
  /// from the manager's drop so a tile built mid-switch waits too: a switch
  /// between home and the relay (the relay starts 1.5 s in, then its TLS
  /// connect) is back within it.
  final Duration lostAfter;

  late final List<StreamSubscription<Object?>> _subs;
  StreamSubscription<bool>? _relay;
  Timer? _window;
  Timer? _grace;
  final _out = StreamController<GateEngineHeard>.broadcast();
  var _disposed = false;

  EngineReport? _report;
  var _reportLive = false;
  var _reportGen = -1;
  DateTime? _liveAt;
  var _liveGen = -1;

  /// What is known now, then again on every change.
  Stream<GateEngineHeard> get states => Stream.multi((c) {
    c.add(now);
    final sub = _out.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });

  /// When the Engine was last heard live on this connection.
  DateTime? get heardAt {
    final gen = _mgr.connectionGeneration;
    final report = _liveGen == gen ? _liveAt : null;
    final pong = _mgr.hubClock.heardAt;
    if (report == null) return pong;
    if (pong == null) return report;
    return pong.isAfter(report) ? pong : report;
  }

  GateEngineHeard get now {
    final at = heardAt;
    final connected = _mgr.isConnected;
    return GateEngineHeard(
      report: _report,
      reportLive: _reportLive && _reportGen == _mgr.connectionGeneration,
      // A dropped connection hears nothing, whatever came before.
      live: connected && at != null && _now().difference(at) < liveFor,
      away: _mgr.activeEndpoint == MqttEndpoint.relay,
      hubOnline: _mgr.relayLink?.hubOnline,
      // Not while the app's first connection is still coming up, nor during
      // a quick reconnect.
      lost:
          !connected &&
          (_mgr.status == MqttStatus.error ||
              (_mgr.connectionGeneration > 0 && _graceLeft == null)),
    );
  }

  void _onState(MqttRxMessage m) {
    _report = EngineReport.decode(m.payload);
    // Live: sent while this connection listened, not handed over as kept
    // nor saved from an earlier session (generation -1).
    final live =
        !m.retained &&
        m.connectionGeneration >= 0 &&
        m.connectionGeneration == _mgr.connectionGeneration;
    _reportLive = live && _report != null;
    _reportGen = m.connectionGeneration;
    if (_reportLive) {
      _liveAt = m.receivedAt;
      _liveGen = m.connectionGeneration;
    }
    _changed();
  }

  /// What is left of the grace after a drop; null when there is none.
  Duration? get _graceLeft {
    final at = _mgr.droppedAt;
    if (at == null || _mgr.isConnected) return null;
    final left = at.add(lostAfter).difference(_now());
    return left > Duration.zero ? left : null;
  }

  void _followRelay() {
    unawaited(_relay?.cancel());
    _relay = _mgr.relayLink?.hubOnline$.listen((_) => _changed());
  }

  void _changed() {
    if (_disposed) return;
    // Wake again when the live window ends.
    _window?.cancel();
    final at = heardAt;
    if (at != null) {
      final left = at.add(liveFor).difference(_now());
      if (left > Duration.zero) _window = Timer(left, _changed);
    }
    // And when a drop's grace ends.
    _grace?.cancel();
    final grace = _graceLeft;
    if (grace != null) _grace = Timer(grace, _changed);
    if (!_out.isClosed) _out.add(now);
  }

  void dispose() {
    _disposed = true;
    _window?.cancel();
    _grace?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_relay?.cancel());
    _mgr.unsubscribe(EngineTopics.state);
    unawaited(_out.close());
  }
}

/// A gate's door sensor as its tile needs it.
class GateSensorState {
  const GateSensorState(
    this.value, {
    this.silent = false,
    this.heardAt,
    this.offline = false,
  });

  /// Its property's last value (kept ones included); null: none yet.
  final Object? value;

  /// The phone knows it is silent: no live message from it on this
  /// connection for 3 h (§3.4: a sleepy sensor reports on change or about
  /// hourly; the hub's answer is the authority).
  final bool silent;

  /// When this app last heard it report live in this session, whoever
  /// watched it then (the gate page's "Last seen 3 h ago" once it is
  /// silent); null before its first live report, whatever value was kept
  /// or saved from before.
  final DateTime? heardAt;

  /// A Shelly gate the hub hears offline (`online: false` in its /state,
  /// from the Shelly's Last Will): nothing presses. For a Shelly, [heardAt]
  /// and [silent] count the Engine's /state (at home, sent every 30 s).
  final bool offline;
}

/// Follows a door sensor's topic ([topic], the device's Zigbee2MQTT
/// name) for [property]; with [shelly], a Shelly gate's
/// `zigdash/gate/<id>/state` for its input and whether it is online.
class GateSensorWatch {
  GateSensorWatch(
    this._mgr,
    this.topic,
    this.property, {
    DateTime Function()? now,
    this.silentAfter = const Duration(hours: 3),
    this.shelly = false,
  }) : _now = now ?? DateTime.now {
    _gen = _mgr.connectionGeneration;
    _since = _connectionStart();
    _lastLive = _liveOn(_gen);
    _subs = [
      _mgr.subscribe(topic).listen(_onMessage),
      _mgr.status$.listen((_) => _connection()),
    ];
    _changed();
  }

  final MqttManager _mgr;
  final String topic;
  final String property;
  final DateTime Function() _now;

  /// No live message for this long: silent.
  final Duration silentAfter;

  /// [topic] is a Shelly gate's state ([ShellyGateState]).
  final bool shelly;

  late final List<StreamSubscription<Object?>> _subs;
  final _out = StreamController<GateSensorState>.broadcast();
  Timer? _timer;
  var _disposed = false;

  Object? _value;
  var _offline = false;
  late int _gen;
  // Since when this connection has listened, and when it last heard the
  // sensor live.
  late DateTime _since;
  DateTime? _lastLive;

  /// What is known now, then again on every change.
  Stream<GateSensorState> get states => Stream.multi((c) {
    c.add(now);
    final sub = _out.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });

  GateSensorState get now {
    final from = _lastLive ?? _since;
    return GateSensorState(
      _value,
      silent: _now().difference(from) > silentAfter,
      heardAt: _heardAt,
      offline: _offline,
    );
  }

  /// The manager's newest live message for [topic], when it came on
  /// connection [gen]. A watch built after the report (the page opened,
  /// the tile rebuilt) may get only a kept copy from its subscribe: the
  /// report itself still counts.
  DateTime? _liveOn(int gen) {
    final m = _mgr.lastLive(topic);
    return m != null && m.connectionGeneration == gen ? m.receivedAt : null;
  }

  /// This app session's last live report, on any connection.
  DateTime? get _heardAt {
    final session = _mgr.lastLive(topic)?.receivedAt;
    final own = _lastLive;
    if (session == null) return own;
    if (own == null) return session;
    return session.isAfter(own) ? session : own;
  }

  // From when this connection has listened: its start, not this watch's
  // (rebuilt with the tile), so a remount never makes the sensor fresh.
  DateTime _connectionStart() => _mgr.connectedAt ?? _now();

  void _connection() {
    final gen = _mgr.connectionGeneration;
    if (gen == _gen) return;
    _gen = gen;
    _since = _connectionStart();
    _lastLive = _liveOn(gen);
    _changed();
  }

  void _onMessage(MqttRxMessage m) {
    _connection();
    if (shelly) {
      final st = ShellyGateState.parse(m.payload);
      if (st != null) {
        _value = st.input;
        _offline = st.online == false;
      }
    } else {
      Object? j;
      try {
        j = jsonDecode(m.payload);
      } catch (_) {
        j = null;
      }
      if (j is Map && j.containsKey(property)) _value = j[property];
    }
    if (!m.retained &&
        m.connectionGeneration >= 0 &&
        m.connectionGeneration == _gen) {
      final at = m.receivedAt;
      final last = _lastLive;
      if (last == null || at.isAfter(last)) _lastLive = at;
    }
    _changed();
  }

  void _changed() {
    if (_disposed) return;
    _timer?.cancel();
    final left = (_lastLive ?? _since).add(silentAfter).difference(_now());
    if (left >= Duration.zero) {
      _timer = Timer(left + const Duration(milliseconds: 1), _changed);
    }
    if (!_out.isClosed) _out.add(now);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _mgr.unsubscribe(topic);
    unawaited(_out.close());
  }
}
