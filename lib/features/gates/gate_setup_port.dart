/// The setup's link to the Home (GateSetupPort): the relay over MQTT, and
/// the Engine, which owns gates and the gate PIN
/// (docs/design/gate-press.md §3.1, §3.2, §3.4b). The Engine answers a
/// `/mark` on the gate's `result` topic and a `/pin` on `pin/result`,
/// `{id, ok: true}` or `{id, why}`, never retained; the retained copies
/// (`zigdash/gates/<ieee>`, `zigdash/gate/pinhash`) also count as the answer,
/// so a request whose answer was lost isn't repeated.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../engine/automation.dart';
import '../../engine/engine_providers.dart' show EngineView;
import '../../engine/engine_status.dart' show HubEnginePhase;
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../devices/device_profile.dart';
import '../discovery/models/z2m_device.dart';
import '../panels/services/auto_close_config_publisher.dart';
import '../panels/services/automation_config_publisher.dart';
import 'gate.dart';
import 'gate_matcher.dart';
import 'gate_pin.dart';
import 'gate_relay_uses.dart';
import 'gate_setup.dart';
import 'gate_setup_screen.dart';

/// Where the Engine answers a `/pin` (it has no gate of its own).
const String gatePinResultTopic = 'zigdash/gate/pin/result';

/// The Engine's `why` on a refused `/mark` or `/pin`. Anything this app
/// doesn't know stops setup at the blockers screen, never reads as "no
/// answer" (which invites another try).
GateSetupError gateSetupErrorOf(Object? why) => switch (why) {
  'wrong_pin' => GateSetupError.wrongPin,
  'not_home' => GateSetupError.notHome,
  'stopped' => GateSetupError.engineOff,
  'check_expired' => GateSetupError.checkExpired,
  'pin_exists' => GateSetupError.pinExists,
  // The no-file settle (§3.1): the same request works a moment later.
  'not_ready' => GateSetupError.noAnswer,
  // A rule, group or second gang uses it, and anything newer.
  _ => GateSetupError.blocked,
};

/// [GateSetupPort] for the relay [ieee] (friendly name [name], gang
/// [endpoint], null for the whole device) under the Zigbee2MQTT [base].
class MqttGateSetupPort implements GateSetupPort {
  MqttGateSetupPort({
    required MqttManager mgr,
    required this.base,
    required String ieee,
    required this.name,
    this.endpoint,
    required Future<EngineView> Function() engine,
    required Future<List<Automation>> Function() rules,
    DateTime Function() now = DateTime.now,
    Random? random,
    this.answerWait = const Duration(seconds: 5),
    this.listWait = const Duration(seconds: 3),
  }) : _mgr = mgr,
       ieee = normalizeIeee(ieee),
       _engine = engine,
       _rules = rules,
       _now = now,
       _random = random ?? Random.secure() {
    _follow(GateTopics.gate(this.ieee), (m) {
      _gateCopy = GateEntry.parse(this.ieee, m.payload) ?? _gateCopy;
      _copies.add(null);
    });
    _follow(GateTopics.pinHash, (m) {
      try {
        _pinHash = m.payload.isEmpty ? null : jsonDecode(m.payload);
        _pinHashHeard = true;
      } catch (_) {}
      _copies.add(null);
    });
  }

  final MqttManager _mgr;
  final String base;
  final String ieee;
  final String name;
  final String? endpoint;
  final Future<EngineView> Function() _engine;
  final Future<List<Automation>> Function() _rules;
  final DateTime Function() _now;
  final Random _random;

  /// How long the Engine has to answer a request.
  final Duration answerWait;

  /// How long a retained list (devices, groups, configs) may take.
  final Duration listWait;

  final _subs = <StreamSubscription<Object?>>[];

  /// Fires after a retained gate copy or PIN hash was taken in.
  final _copies = StreamController<void>.broadcast();
  final _topics = <String>[];
  var _disposed = false;

  GateEntry? _gateCopy;
  Object? _pinHash;
  var _pinHashHeard = false;
  var _sensors = const <GateSensorChoice>[];

  String get _stateTopic => '$base/$name';
  String get _switchKey => endpoint == null ? 'state' : 'state_$endpoint';
  bool get _atHome => _mgr.activeEndpoint == MqttEndpoint.local;

  void _follow(String topic, void Function(MqttRxMessage) onMessage) {
    _topics.add(topic);
    _subs.add(_mgr.subscribe(topic).listen(onMessage));
  }

  /// This session's new messages on [topic] only: never a replay of a
  /// stored one (a stale OFF would pass a relay that never moved).
  Stream<MqttRxMessage> _live(String topic) =>
      _mgr.messages.where((m) => m.topic == topic);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    for (final t in _topics) {
      _mgr.unsubscribe(t);
    }
    unawaited(_copies.close());
  }

  // PIN and gate ------------------------------------------------------------

  @override
  bool get homeHasPin =>
      GatePinHash.fromJson(_pinHash) != null || GatePinHash.isNewer(_pinHash);

  @override
  bool get isGate => _gateCopy?.isGate ?? false;

  @override
  Future<bool> checkPin(String pin) async {
    if (!_pinHashHeard) {
      await _mgr
          .subscribe(GateTopics.pinHash)
          .first
          .timeout(answerWait)
          .whenComplete(() => _mgr.unsubscribe(GateTopics.pinHash));
    }
    return GatePinHash.fromJson(_pinHash)?.verify(pin) ?? false;
  }

  @override
  Future<GateSetupError?> setPin(String pin) {
    if (!_atHome) return Future.value(GateSetupError.notHome);
    return _ask(
      topic: GateTopics.pin,
      resultTopic: gatePinResultTopic,
      body: {'new': pin},
      stored: () => GatePinHash.fromJson(_pinHash)?.verify(pin) ?? false,
    );
  }

  @override
  Future<GateSetupError?> mark({
    required GateInput input,
    required GateSensor? sensor,
    required String pin,
  }) {
    if (!_atHome) return Future.value(GateSetupError.notHome);
    final gate = Gate(
      ieee: ieee,
      name: name,
      endpoint: endpoint,
      input: input,
      sensor: sensor,
    );
    return _ask(
      topic: GateTopics.mark(ieee),
      resultTopic: GateTopics.result(ieee),
      body: {'gate': gate.toJson(), 'pin': pin},
      stored: () {
        final now = _gateCopy?.gate;
        return now != null &&
            _gateCopy!.status == GateStatus.active &&
            now.input == input &&
            jsonEncode(now.sensor?.toJson()) == jsonEncode(sensor?.toJson());
      },
    );
  }

  /// Sends [body] with a fresh id and waits for the Engine's answer with
  /// that id, or for [stored] to turn true from a retained copy.
  Future<GateSetupError?> _ask({
    required String topic,
    required String resultTopic,
    required Map<String, Object?> body,
    required bool Function() stored,
  }) async {
    final id = _newId();
    final answer = Completer<GateSetupError?>();
    void settle(GateSetupError? e) {
      if (!answer.isCompleted) answer.complete(e);
    }

    final results = _mgr.subscribe(resultTopic);
    final subs = [
      results.listen((m) {
        final r = _decode(m.payload);
        // Another phone's request, or one this phone has given up on.
        if (r == null || r['id'] != id) return;
        settle(r['ok'] == true ? null : gateSetupErrorOf(r['why']));
      }),
      _copies.stream.listen((_) {
        if (stored()) settle(null);
      }),
    ];
    try {
      // The answer comes once, right after the request: be subscribed
      // first.
      await _mgr.subscribedOn(resultTopic).timeout(listWait);
    } catch (_) {}
    if (!_mgr.isConnected) {
      for (final s in subs) {
        await s.cancel();
      }
      _mgr.unsubscribe(resultTopic);
      return GateSetupError.noAnswer;
    }
    _mgr.publish(topic, jsonEncode({'id': id, ...body}), '');
    try {
      return await answer.future.timeout(
        answerWait,
        onTimeout: () => stored() ? null : GateSetupError.noAnswer,
      );
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
      _mgr.unsubscribe(resultTopic);
    }
  }

  // The hub press (guided check) -------------------------------------------

  @override
  Future<bool> press() async {
    if (!_atHome) return false;
    final id = _newId();
    final resultTopic = GateTopics.result(ieee);
    final sub = _mgr.subscribe(resultTopic);
    final answer = Completer<bool>();
    final listener = sub.listen((m) {
      final r = _decode(m.payload);
      if (r == null || r['id'] != id || answer.isCompleted) return;
      answer.complete(r['ok'] == true);
    });
    try {
      try {
        await _mgr.subscribedOn(resultTopic).timeout(listWait);
      } catch (_) {}
      if (!_mgr.isConnected) return false;
      // `at` is the phone's clock until C7 brings hub time (ping/pong).
      _mgr.publish(
        GateTopics.press(ieee),
        jsonEncode({
          'id': id,
          'at': _now().millisecondsSinceEpoch,
          'expect': 'any',
          'check': true,
        }),
        '',
      );
      return await answer.future.timeout(answerWait, onTimeout: () => false);
    } finally {
      await listener.cancel();
      _mgr.unsubscribe(resultTopic);
    }
  }

  // Layer 1: the relay times itself ---------------------------------------

  /// The first live report that shows the settings, else the last one
  /// that came (a report sent just before the write still shows the old
  /// values); throws when the relay sent none.
  @override
  Future<Map<String, Object?>> writeRelaySettings(num pressSeconds) async {
    _refuseIfGate();
    Map<String, Object?>? last;
    final report = _waitForState((s) {
      last = s;
      return gateRelaySettingsReadBack(s);
    }, listWait);
    _mgr.publish(
      '$_stateTopic/set',
      jsonEncode(gateRelaySettings(pressSeconds)),
      '',
    );
    final state = await report ?? last;
    if (state == null) throw TimeoutException('no state after the settings');
    return state;
  }

  @override
  Future<({DateTime? onAt, DateTime? offAt})> testPress(
    num pressSeconds,
  ) async {
    _refuseIfGate();
    final limit = Duration(milliseconds: ((pressSeconds + 1) * 1000).round());
    DateTime? onAt;
    DateTime? offAt;
    final done = Completer<void>();
    _topics.add(_stateTopic);
    final keep = _mgr.subscribe(_stateTopic).listen((_) {});
    final sub = _live(_stateTopic).listen((m) {
      final v = _decode(m.payload)?[_switchKey];
      if (v == 'ON') onAt ??= _now();
      if (v == 'OFF' && onAt != null) {
        offAt ??= _now();
        if (!done.isCompleted) done.complete();
      }
    });
    try {
      // A direct ON with no on_time and no hub OFF: the relay isn't a gate
      // yet, and the wire to the board is off (§3.2 layer 1).
      _mgr.publish('$_stateTopic/set', jsonEncode({_switchKey: 'ON'}), '');
      final sent = _now();
      while (!done.isCompleted) {
        final started = onAt ?? sent;
        // Waiting for ON: as long as a press may take; then the limit.
        final left = limit - _now().difference(started);
        if (left <= Duration.zero) break;
        await Future.any([
          done.future,
          Future<void>.delayed(
            left > const Duration(milliseconds: 200)
                ? const Duration(milliseconds: 200)
                : left,
          ),
        ]);
      }
    } finally {
      await sub.cancel();
      await keep.cancel();
    }
    if (offAt == null) {
      // It didn't end the press itself: end it here (safe with the wire
      // off), and it can't be a gate.
      _mgr.publish('$_stateTopic/set', jsonEncode({_switchKey: 'OFF'}), '');
    }
    return (onAt: onAt, offAt: offAt);
  }

  /// The direct relay commands are for a relay that isn't a gate yet, at
  /// home only (§3.1, §3.2).
  void _refuseIfGate() {
    if (isGate || !_atHome) {
      throw StateError('direct relay commands: not a gate, at home only');
    }
  }

  /// The relay's next live state report that passes [test], or null.
  Future<Map<String, Object?>?> _waitForState(
    bool Function(Map<String, Object?>) test,
    Duration wait,
  ) async {
    _topics.add(_stateTopic);
    final keep = _mgr.subscribe(_stateTopic).listen((_) {});
    try {
      return await _live(_stateTopic)
          .map((m) => _decode(m.payload))
          .where((s) => s != null && test(s))
          .cast<Map<String, Object?>?>()
          .first
          .timeout(wait, onTimeout: () => null);
    } finally {
      await keep.cancel();
    }
  }

  // Door sensors ------------------------------------------------------------

  @override
  List<GateSensorChoice> get sensors => _sensors;

  @override
  Object? sensorValueNow(GateSensorChoice sensor) {
    for (final m in _mgr.liveUnder('$base/${sensor.name}')) {
      if (m.topic == '$base/${sensor.name}') {
        return _decode(m.payload)?[sensor.property];
      }
    }
    return null;
  }

  @override
  Stream<Object?> sensorReadings(GateSensorChoice sensor) =>
      _live('$base/${sensor.name}')
          .map((m) => _decode(m.payload))
          .where((s) => s != null && s.containsKey(sensor.property))
          .map((s) => s![sensor.property]);

  // What blocks setup -------------------------------------------------------

  /// Throws when the Engine, the device or group list, or the rules can't
  /// be read: the screen then says the hub didn't answer, and nothing is
  /// cleared.
  @override
  Future<Set<GateSetupBlocker>> blockers() async {
    final out = <GateSetupBlocker>{};
    if (!_atHome) out.add(GateSetupBlocker.notHome);
    final view = await _engine();
    final report = view.report;
    if (view.phase == HubEnginePhase.running && report != null) {
      if (!report.supportsGates) out.add(GateSetupBlocker.engineOutdated);
    } else {
      out.add(GateSetupBlocker.engineOff);
    }

    final (devicesRaw, groupsRaw) = await (
      _retained('$base/bridge/devices'),
      _retained('$base/bridge/groups'),
    ).wait;
    final devices = devicesRaw == null ? null : parseBridgeDevices(devicesRaw);
    final groups = groupsRaw == null ? null : parseBridgeGroups(groupsRaw);
    final (autoCloses, schedules, rules) = await (
      _configs(AutoCloseConfigPublisher.configTopic('+')),
      _configs(AutomationConfigPublisher.configTopic('+')),
      _rules(),
    ).wait;
    final uses = relayUses(
      ieee: ieee,
      name: name,
      base: base,
      ieeeByName: devices == null
          ? null
          : {
              for (final d in devices)
                if (d.ieeeAddress != null) d.friendlyName: d.ieeeAddress!,
            },
      groups: groups,
      rules: rules,
      autoCloses: autoCloses,
      schedules: schedules,
    );
    if (uses == null) throw StateError('the device or group list is missing');
    if (uses.usedByRule) out.add(GateSetupBlocker.usedByRule);
    if (uses.inGroup) out.add(GateSetupBlocker.inGroup);
    _listSensors(devices!);
    return out;
  }

  void _listSensors(List<Z2mDevice> devices) {
    final choices = <GateSensorChoice>[];
    for (final d in devices) {
      final dIeee = d.ieeeAddress;
      if (dIeee == null || normalizeIeee(dIeee) == ieee) continue;
      for (final f in classifyExposes(d.rawExposes).doorContacts) {
        choices.add((ieee: dIeee, name: d.friendlyName, property: f.property));
      }
    }
    for (final c in choices) {
      final topic = '$base/${c.name}';
      if (_topics.contains(topic)) continue;
      // Followed for the sensor step: its value now and its new readings.
      _follow(topic, (_) {});
    }
    _sensors = choices;
  }

  /// A retained message's payload, or null when none comes in [listWait].
  Future<String?> _retained(String topic) async {
    final stream = _mgr.subscribe(topic);
    try {
      final m = await stream.first.timeout(listWait);
      return m.payload;
    } on TimeoutException {
      return null;
    } finally {
      _mgr.unsubscribe(topic);
    }
  }

  /// Every retained config under a `…/+/config` [pattern]: what has come by
  /// the subscription's SUBACK plus a quiet time.
  Future<List<({String name, String target})>> _configs(String pattern) async {
    final payloads = <String, String>{};
    final prefix = pattern.substring(0, pattern.indexOf('+'));
    for (final m in _mgr.liveUnder(prefix)) {
      if (m.topic.endsWith('/config')) payloads[m.topic] = m.payload;
    }
    var last = _now();
    final sub = _mgr.subscribe(pattern).listen((m) {
      payloads[m.topic] = m.payload;
      last = _now();
    });
    try {
      try {
        await _mgr.subscribedOn(pattern).timeout(listWait);
      } catch (_) {}
      last = _now();
      const quiet = Duration(milliseconds: 300);
      while (_now().difference(last) < quiet) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      await sub.cancel();
      _mgr.unsubscribe(pattern);
    }
    return [
      for (final p in payloads.values)
        if (parseAutomationConfig(p) case final c?) c,
    ];
  }

  // -------------------------------------------------------------------------

  String _newId() =>
      List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join();

  static Map<String, Object?>? _decode(String payload) {
    try {
      final j = jsonDecode(payload);
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null;
    }
  }
}
