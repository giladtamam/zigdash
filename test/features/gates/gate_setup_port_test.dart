import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_pin.dart';
import 'package:zigdash/features/gates/gate_setup.dart';
import 'package:zigdash/features/gates/gate_setup_port.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';

const _relay = '0x00124b0012345678';
const _lamp = '0x00124b00aaaaaaaa';
const _door = '0x00124b00dddddddd';

/// A broker with retained messages that the port's requests reach: [onPublish]
/// plays the Engine or the relay.
class _Hub extends MqttManager {
  _Hub()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final published = <(String, Map<String, Object?>)>[];
  final retained = <String, String>{};
  final _streams = <String, StreamController<MqttRxMessage>>{};
  final _all = StreamController<MqttRxMessage>.broadcast();
  MqttEndpoint endpoint = MqttEndpoint.local;
  void Function(String topic, Map<String, Object?> body)? onPublish;

  static bool matches(String pattern, String topic) {
    final p = pattern.split('/');
    final t = topic.split('/');
    for (var i = 0; i < p.length; i++) {
      if (p[i] == '#') return true;
      if (i >= t.length) return false;
      if (p[i] != '+' && p[i] != t[i]) return false;
    }
    return p.length == t.length;
  }

  MqttRxMessage _msg(String topic, String payload) => MqttRxMessage(
    topic: topic,
    payload: payload,
    receivedAt: DateTime.now(),
    connectionGeneration: 1,
  );

  /// A message from the broker; [retain] also keeps it for new subscribers.
  void send(String topic, Object payload, {bool retain = false}) {
    final text = payload is String ? payload : jsonEncode(payload);
    if (retain) retained[topic] = text;
    final m = _msg(topic, text);
    for (final e in _streams.entries) {
      if (matches(e.key, topic)) e.value.add(m);
    }
    _all.add(m);
  }

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final live = _streams.putIfAbsent(
      pattern,
      StreamController<MqttRxMessage>.broadcast,
    );
    return Stream.multi((c) {
      for (final e in retained.entries) {
        if (matches(pattern, e.key)) c.add(_msg(e.key, e.value));
      }
      final sub = live.stream.listen(c.add);
      c.onCancel = sub.cancel;
    });
  }

  @override
  void unsubscribe(String pattern) {}

  @override
  Future<void> subscribedOn(String pattern) => Future.value();

  @override
  Stream<MqttRxMessage> get messages => _all.stream;

  @override
  List<MqttRxMessage> liveUnder(String prefix) => [
    for (final e in retained.entries)
      if (e.key.startsWith(prefix)) _msg(e.key, e.value),
  ];

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  bool get isConnected => true;

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    final body = Map<String, Object?>.from(jsonDecode(template) as Map);
    published.add((topic, body));
    final handler = onPublish;
    if (handler != null) scheduleMicrotask(() => handler(topic, body));
  }
}

EngineView _engine({
  HubEnginePhase phase = HubEnginePhase.running,
  int gates = 1,
}) => EngineView(
  phase: phase,
  report: EngineReport(
    version: '3.9.0',
    runningOn: 'hub',
    rulesLoaded: 0,
    rulesUnknown: const [],
    stoppedSelf: false,
    at: DateTime(2026, 11, 30),
    gates: gates,
  ),
);

Map<String, Object?> _device(String name, String ieee, List<Object?> exposes) =>
    {
      'friendly_name': name,
      'ieee_address': ieee,
      'type': 'Router',
      'supported': true,
      'definition': {'exposes': exposes},
    };

final _devices = jsonEncode([
  _device('Gate relay', _relay, [
    {
      'type': 'switch',
      'features': [
        {
          'type': 'binary',
          'name': 'state',
          'property': 'state',
          'access': 7,
          'value_on': 'ON',
          'value_off': 'OFF',
        },
      ],
    },
  ]),
  _device('Lamp', _lamp, const []),
  _device('Gate door', _door, [
    {
      'type': 'binary',
      'name': 'contact',
      'property': 'contact',
      'access': 1,
      'value_on': false,
      'value_off': true,
    },
  ]),
]);

({_Hub hub, MqttGateSetupPort port}) _setup({
  EngineView? engine,
  List<Automation> rules = const [],
  bool lists = true,
}) {
  final hub = _Hub();
  if (lists) {
    hub.retained['zigbee2mqtt/bridge/devices'] = _devices;
    hub.retained['zigbee2mqtt/bridge/groups'] = '[]';
  }
  final port = MqttGateSetupPort(
    mgr: hub,
    base: 'zigbee2mqtt',
    ieee: _relay,
    name: 'Gate relay',
    engine: () async => engine ?? _engine(),
    rules: () async => rules,
    answerWait: const Duration(milliseconds: 400),
    listWait: const Duration(milliseconds: 200),
  );
  addTearDown(port.dispose);
  addTearDown(hub.dispose);
  return (hub: hub, port: port);
}

Map<String, Object?> _pinHash(String pin) {
  final salt = List<int>.generate(16, (i) => i);
  return {
    'v': 1,
    'salt': base64.encode(salt),
    'iter': 10,
    'hash': base64.encode(pbkdf2Sha256(utf8.encode(pin), salt, 10, 32)),
  };
}

void main() {
  test('the Engine\'s why words, and anything else stops setup', () {
    expect(gateSetupErrorOf('wrong_pin'), GateSetupError.wrongPin);
    expect(gateSetupErrorOf('not_home'), GateSetupError.notHome);
    expect(gateSetupErrorOf('stopped'), GateSetupError.engineOff);
    expect(gateSetupErrorOf('check_expired'), GateSetupError.checkExpired);
    expect(gateSetupErrorOf('pin_exists'), GateSetupError.pinExists);
    expect(gateSetupErrorOf('not_ready'), GateSetupError.noAnswer);
    expect(gateSetupErrorOf('blocked'), GateSetupError.blocked);
    expect(gateSetupErrorOf('something_new'), GateSetupError.blocked);
    expect(gateSetupErrorOf(null), GateSetupError.blocked);
  });

  group('blockers', () {
    test(
      'nothing blocks a free relay, and the door sensors are listed',
      () async {
        final s = _setup();
        expect(await s.port.blockers(), isEmpty);
        expect(s.port.sensors, [
          (ieee: _door, name: 'Gate door', property: 'contact'),
        ]);
      },
    );

    test('an Engine without gate support, off or stopped', () async {
      expect(await _setup(engine: _engine(gates: 0)).port.blockers(), {
        GateSetupBlocker.engineOutdated,
      });
      expect(
        await _setup(
          engine: _engine(phase: HubEnginePhase.notInstalled),
        ).port.blockers(),
        {GateSetupBlocker.engineOff},
      );
      expect(
        await _setup(
          engine: _engine(phase: HubEnginePhase.stoppedSelf),
        ).port.blockers(),
        {GateSetupBlocker.engineOff},
      );
    });

    test('away from home', () async {
      final s = _setup();
      s.hub.endpoint = MqttEndpoint.relay;
      expect(await s.port.blockers(), {GateSetupBlocker.notHome});
    });

    test('a rule, an auto-close or a group that uses the relay', () async {
      final rule = Automation(
        id: 'r1',
        name: 'Night',
        enabled: true,
        trigger: const TimeTrigger(at: '22:00', days: [1]),
        action: const AutomationAction(
          kind: ActionKind.device,
          commands: [
            EngineCommand(ieee: _relay, payload: {'state': 'ON'}),
          ],
        ),
      );
      expect(await _setup(rules: [rule]).port.blockers(), {
        GateSetupBlocker.usedByRule,
      });

      final s = _setup();
      s.hub.retained['zigdash/automation/autoclose/p1/config'] = jsonEncode({
        'name': 'Close',
        'target': 'zigbee2mqtt/Gate relay/set',
      });
      s.hub.retained['zigbee2mqtt/bridge/groups'] = jsonEncode([
        {
          'id': 3,
          'friendly_name': 'Outside',
          'members': [
            {'ieee_address': _relay, 'endpoint': 1},
          ],
        },
      ]);
      expect(await s.port.blockers(), {
        GateSetupBlocker.usedByRule,
        GateSetupBlocker.inGroup,
      });
    });

    test('without the device list nothing is cleared', () async {
      await expectLater(
        _setup(lists: false).port.blockers(),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('the gate PIN', () {
    test('checked against the retained hash; none yet is no answer', () async {
      final s = _setup();
      await expectLater(
        s.port.checkPin('2468'),
        throwsA(isA<TimeoutException>()),
      );
      expect(s.port.homeHasPin, isFalse);
      s.hub.send(GateTopics.pinHash, _pinHash('2468'), retain: true);
      await pumpEventQueue();
      expect(s.port.homeHasPin, isTrue);
      expect(await s.port.checkPin('2468'), isTrue);
      expect(await s.port.checkPin('1357'), isFalse);
    });

    test('{none: true}: no PIN', () async {
      final s = _setup();
      s.hub.send(GateTopics.pinHash, {'v': 1, 'none': true}, retain: true);
      await pumpEventQueue();
      expect(s.port.homeHasPin, isFalse);
    });

    test('setPin: the Engine\'s answer with our id', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) {
        if (topic != GateTopics.pin) return;
        // Another phone's answer first: ignored.
        s.hub.send(gatePinResultTopic, {'id': 'other', 'why': 'wrong_pin'});
        s.hub.send(gatePinResultTopic, {'id': body['id'], 'ok': true});
      };
      expect(await s.port.setPin('2468'), isNull);
      expect(s.hub.published.single.$1, GateTopics.pin);
      expect(s.hub.published.single.$2['new'], '2468');
    });

    test('setPin: refused, or the answer lost but the hash shows it', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(gatePinResultTopic, {
        'id': body['id'],
        'why': 'pin_exists',
      });
      expect(await s.port.setPin('2468'), GateSetupError.pinExists);

      s.hub.onPublish = (topic, body) =>
          s.hub.send(GateTopics.pinHash, _pinHash('2468'), retain: true);
      expect(await s.port.setPin('2468'), isNull);

      s.hub.onPublish = null;
      expect(await s.port.setPin('1357'), GateSetupError.noAnswer);
    });

    test('away, nothing is sent', () async {
      final s = _setup();
      s.hub.endpoint = MqttEndpoint.remote;
      expect(await s.port.setPin('2468'), GateSetupError.notHome);
      expect(s.hub.published, isEmpty);
    });
  });

  group('mark', () {
    const sensor = GateSensor(
      ieee: _door,
      property: 'contact',
      closedValue: true,
    );

    test('sends the gate with the PIN; ok is stored', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) =>
          s.hub.send(GateTopics.result(_relay), {'id': body['id'], 'ok': true});
      expect(
        await s.port.mark(input: GateInput.step, sensor: sensor, pin: '2468'),
        isNull,
      );
      final (topic, body) = s.hub.published.single;
      expect(topic, GateTopics.mark(_relay));
      expect(body['pin'], '2468');
      expect(body['gate'], {
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
        'sensor': sensor.toJson(),
        'pressSeconds': 1,
      });
    });

    test('the answer lost, the retained copy shows it: stored', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(GateTopics.gate(_relay), {
        ...(body['gate']! as Map),
        'v': 1,
        'rev': 1,
      }, retain: true);
      expect(
        await s.port.mark(input: GateInput.step, sensor: null, pin: '2468'),
        isNull,
      );
      expect(s.port.isGate, isTrue);
    });

    test('a copy with another input is not the answer', () async {
      final s = _setup();
      s.hub.send(GateTopics.gate(_relay), {
        'v': 1,
        'rev': 1,
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
      }, retain: true);
      await pumpEventQueue();
      expect(
        await s.port.mark(input: GateInput.open, sensor: null, pin: '2468'),
        GateSetupError.noAnswer,
      );
    });

    test('refused with a reason', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(GateTopics.result(_relay), {
        'id': body['id'],
        'why': 'check_expired',
      });
      expect(
        await s.port.mark(input: GateInput.open, sensor: null, pin: '2468'),
        GateSetupError.checkExpired,
      );
    });
  });

  group('the guided press', () {
    test('a hub press tagged as the check; Pressed is true', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) =>
          s.hub.send(GateTopics.result(_relay), {'id': body['id'], 'ok': true});
      expect(await s.port.press(), isTrue);
      final (topic, body) = s.hub.published.single;
      expect(topic, GateTopics.press(_relay));
      expect(body['expect'], 'any');
      expect(body['check'], true);
      expect(body['at'], isA<int>());
    });

    test('refused, unanswered or away: false', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(GateTopics.result(_relay), {
        'id': body['id'],
        'why': 'late',
      });
      expect(await s.port.press(), isFalse);
      s.hub.onPublish = null;
      expect(await s.port.press(), isFalse);
      s.hub.endpoint = MqttEndpoint.relay;
      final sent = s.hub.published.length;
      expect(await s.port.press(), isFalse);
      expect(s.hub.published, hasLength(sent));
    });
  });

  group('layer 1 on the relay', () {
    test('the settings, read back from a live report', () async {
      final s = _setup();
      s.hub.send('zigbee2mqtt/Gate relay', {
        'state': 'OFF',
        'power_on_behavior': 'on',
      }, retain: true);
      s.hub.onPublish = (topic, body) {
        // A report from before the write, then the one that shows it.
        s.hub.send('zigbee2mqtt/Gate relay', {
          'state': 'OFF',
          'power_on_behavior': 'on',
        });
        s.hub.send('zigbee2mqtt/Gate relay', {
          'state': 'OFF',
          'power_on_behavior': 'off',
        });
      };
      final state = await s.port.writeRelaySettings(1);
      expect(state['power_on_behavior'], 'off');
      final (topic, body) = s.hub.published.single;
      expect(topic, 'zigbee2mqtt/Gate relay/set');
      expect(body, gateRelaySettings(1));
    });

    test('no report at all: no answer', () async {
      final s = _setup();
      await expectLater(
        s.port.writeRelaySettings(1),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('the test press: ON then OFF by itself', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) {
        if (body['state'] != 'ON') return;
        s.hub.send('zigbee2mqtt/Gate relay', {'state': 'ON'});
        Timer(const Duration(milliseconds: 100), () {
          s.hub.send('zigbee2mqtt/Gate relay', {'state': 'OFF'});
        });
      };
      final r = await s.port.testPress(0.5);
      expect(r.onAt, isNotNull);
      expect(r.offAt, isNotNull);
      expect(s.hub.published.map((p) => p.$2), [
        {'state': 'ON'},
      ]);
    });

    test('a stored OFF is not the relay ending the press', () async {
      final s = _setup();
      s.hub.send('zigbee2mqtt/Gate relay', {'state': 'OFF'}, retain: true);
      s.hub.onPublish = (topic, body) {
        if (body['state'] == 'ON') {
          s.hub.send('zigbee2mqtt/Gate relay', {'state': 'ON'});
        }
      };
      final r = await s.port.testPress(0.2);
      expect(r.onAt, isNotNull);
      expect(r.offAt, isNull);
      // It didn't end the press itself: switched off here.
      expect(s.hub.published.map((p) => p.$2), [
        {'state': 'ON'},
        {'state': 'OFF'},
      ]);
    });

    test('a gang of a two-gang relay', () async {
      final hub = _Hub();
      addTearDown(hub.dispose);
      final port = MqttGateSetupPort(
        mgr: hub,
        base: 'zigbee2mqtt',
        ieee: _relay,
        name: 'Gate relay',
        endpoint: 'l2',
        engine: () async => _engine(),
        rules: () async => const [],
      );
      addTearDown(port.dispose);
      await port.testPress(0.1);
      expect(hub.published.first.$2, {'state_l2': 'ON'});
    });

    test('never on a relay that is a gate, nor away', () async {
      final s = _setup();
      s.hub.endpoint = MqttEndpoint.relay;
      await expectLater(s.port.testPress(1), throwsStateError);
      s.hub.endpoint = MqttEndpoint.local;
      s.hub.send(GateTopics.gate(_relay), {
        'v': 1,
        'rev': 1,
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
      }, retain: true);
      await pumpEventQueue();
      await expectLater(s.port.testPress(1), throwsStateError);
      await expectLater(s.port.writeRelaySettings(1), throwsStateError);
      expect(s.hub.published, isEmpty);
    });
  });

  test('the door sensor: its value now, then only new readings', () async {
    final s = _setup();
    s.hub.send('zigbee2mqtt/Gate door', {'contact': true}, retain: true);
    await s.port.blockers();
    final door = s.port.sensors.single;
    expect(s.port.sensorValueNow(door), true);
    final got = <Object?>[];
    final sub = s.port.sensorReadings(door).listen(got.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(got, isEmpty, reason: 'the stored value is not a new reading');
    s.hub.send('zigbee2mqtt/Gate door', {'contact': false});
    s.hub.send('zigbee2mqtt/Gate door', {'battery': 90});
    await pumpEventQueue();
    expect(got, [false]);
  });
}
