import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_pin.dart';
import 'package:zigdash/features/gates/gate_setup.dart';
import 'package:zigdash/features/gates/gate_setup_port.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/shelly_setup.dart';
import 'package:zigdash/mqtt/endpoint.dart';

import 'fake_hub.dart';
import 'fake_shelly_link.dart';

const _relay = '0x00124b0012345678';
const _lamp = '0x00124b00aaaaaaaa';
const _door = '0x00124b00dddddddd';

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

({FakeHub hub, MqttGateSetupPort port}) _setup({
  EngineView? engine,
  Stream<EngineView>? views,
  List<Automation> rules = const [],
  bool lists = true,
  bool engineStated = true,
  bool knownGate = false,
  String? endpoint,
  num pressSeconds = 1,
  Duration ack = Duration.zero,
  Map<String, Object?>? pinHash,
  Duration? pinAck,
  ShellySetup? shelly,
}) {
  final hub = FakeHub()..ackDelay = ack;
  if (pinHash != null) hub.retained[GateTopics.pinHash] = jsonEncode(pinHash);
  if (pinAck != null) hub.ackDelays[GateTopics.pinHash] = pinAck;
  if (lists) {
    hub.retained['zigbee2mqtt/bridge/devices'] = _devices;
    hub.retained['zigbee2mqtt/bridge/groups'] = '[]';
  }
  for (final r in rules) {
    hub.retained[EngineTopics.rule(r.id)] = r.encode();
  }
  // The Engine stated itself on this connection.
  if (engineStated) {
    hub.send(EngineTopics.state, {'engine': '3.9.0', 'gates': 1});
  }
  final port = MqttGateSetupPort(
    mgr: hub,
    base: 'zigbee2mqtt',
    ieee: shelly == null ? _relay : shellyTestId,
    name: shelly == null ? 'Gate relay' : 'Gate',
    endpoint: endpoint,
    pressSeconds: pressSeconds,
    shelly: shelly,
    engine: () async => engine ?? _engine(),
    // The Engine's views after an install: the first that passes.
    engineUntil: (ok, wait) => (views ?? Stream.value(engine ?? _engine()))
        .firstWhere(ok)
        .timeout(wait),
    engineSource: () async => 'engine source',
    knownGate: () async => knownGate,
    phoneId: 'phone-a',
    phoneName: 'Dana',
    answerWait: const Duration(milliseconds: 400),
    listWait: const Duration(milliseconds: 300),
    quiet: const Duration(milliseconds: 30),
    engineStateWait: const Duration(milliseconds: 300),
    installWait: const Duration(milliseconds: 300),
    engineUpWait: const Duration(milliseconds: 500),
    clockWait: const Duration(milliseconds: 300),
  );
  // The Engine answers the hub-time ping, its clock 10 min behind ours.
  hub.answerPings(() => DateTime.now().millisecondsSinceEpoch - 600000);
  addTearDown(hub.dispose);
  return (hub: hub, port: port);
}

/// Disposes [s]'s port and checks every subscription was released.
void _released(({FakeHub hub, MqttGateSetupPort port}) s) {
  s.port.dispose();
  expect(s.hub.open, isEmpty);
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

    test('rules the phone has not seen yet this session', () async {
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
      // A slow broker: the rules come only after their SUBACK.
      final s = _setup(rules: [rule], ack: const Duration(milliseconds: 100));
      expect(s.hub.liveUnder('zigdash/automations/rules/'), isEmpty);
      expect(await s.port.blockers(), {GateSetupBlocker.usedByRule});
    });

    test('a PIN in a newer format: update ZigDash', () async {
      final s = _setup();
      s.hub.send(GateTopics.pinHash, {'v': 2, 'x': 1}, retain: true);
      await pumpEventQueue();
      expect(await s.port.blockers(), {GateSetupBlocker.appOutdated});
      await expectLater(
        s.port.checkPin('2468'),
        throwsA(isA<GatePinFormatNewer>()),
      );
    });

    test('rules whose SUBACK never comes clear nothing', () async {
      final s = _setup();
      s.hub.noAck.add('zigdash/automations/rules/+');
      // The screen says the hub didn't answer, for any error.
      await expectLater(s.port.blockers(), throwsA(isA<ParallelWaitError>()));
    });

    test('without the device list nothing is cleared', () async {
      await expectLater(
        _setup(lists: false).port.blockers(),
        throwsA(isA<StateError>()),
      );
    });

    test("the gear's Turn on (hub only): no device list is no failure; the "
        'Engine is still answered and its install can be sent', () async {
      final s = _setup(
        lists: false,
        engine: _engine(phase: HubEnginePhase.stoppedSelf),
      );
      expect(await s.port.blockers(hubOnly: true), {
        GateSetupBlocker.engineOff,
      });
      expect(s.port.engineInstallable, isTrue);
      final outdated = _setup(lists: false, engine: _engine(gates: 0));
      expect(await outdated.port.blockers(hubOnly: true), {
        GateSetupBlocker.engineOutdated,
      });
    });
  });

  group('installEngine (Turn on / Update)', () {
    const save = 'zigbee2mqtt/bridge/request/extension/save';
    final rule = Automation(
      id: 'r1',
      name: 'Night',
      enabled: true,
      trigger: const TimeTrigger(at: '22:00', days: [1]),
      action: const AutomationAction(
        kind: ActionKind.device,
        commands: [
          EngineCommand(ieee: _lamp, payload: {'state': 'ON'}),
        ],
      ),
    );

    /// Zigbee2MQTT answering the Engine's save with [status].
    void answer(FakeHub hub, {String status = 'ok'}) =>
        hub.onPublish = (topic, body) {
          if (topic != save) return;
          hub.send('zigbee2mqtt/bridge/response/extension/save', {
            'status': status,
            'transaction': body['transaction'],
            if (status != 'ok') 'error': 'nope',
          });
        };

    List<String> saves(FakeHub hub) => [
      for (final (t, b) in hub.published)
        if (t == save) b['code'] as String,
    ];

    test('whether it can be sent, as the blockers found', () async {
      Future<bool> installable(
        EngineView engine, {
        List<Automation> rules = const [],
        bool away = false,
      }) async {
        final s = _setup(engine: engine, rules: rules);
        if (away) s.hub.endpoint = MqttEndpoint.relay;
        await s.port.blockers();
        return s.port.engineInstallable;
      }

      expect(await installable(_engine(gates: 0)), isTrue);
      expect(
        await installable(_engine(phase: HubEnginePhase.stoppedSelf)),
        isTrue,
      );
      expect(
        await installable(_engine(phase: HubEnginePhase.notInstalled)),
        isTrue,
      );
      expect(
        await installable(
          _engine(phase: HubEnginePhase.notInstalled),
          rules: [rule],
        ),
        isFalse,
        reason: 'rules waiting: asked in Automations',
      );
      expect(
        await installable(_engine(phase: HubEnginePhase.needsConsent)),
        isFalse,
      );
      expect(await installable(_engine(phase: HubEnginePhase.tooOld)), isFalse);
      expect(await installable(_engine(gates: 0), away: true), isFalse);
    });

    test('a first install waits for the Engine running with gates', () async {
      final views = StreamController<EngineView>.broadcast();
      addTearDown(views.close);
      final s = _setup(
        engine: _engine(phase: HubEnginePhase.notInstalled),
        views: views.stream,
      );
      answer(s.hub);
      GateEngineInstall? result;
      final done = s.port.installEngine().then((r) => result = r);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(saves(s.hub), ['engine source']);
      // Still the phase from before the save, then running without gates.
      views
        ..add(_engine(phase: HubEnginePhase.notInstalled))
        ..add(_engine(gates: 0));
      await pumpEventQueue();
      expect(result, isNull, reason: 'the check would still see it off');
      views.add(_engine());
      await done;
      expect(result, GateEngineInstall.installed);
      _released(s);
    });

    test('an update: the outdated Engine is saved again', () async {
      final s = _setup(engine: _engine(gates: 0), rules: [rule]);
      answer(s.hub);
      expect(await s.port.installEngine(), GateEngineInstall.installed);
      expect(saves(s.hub), hasLength(1));
    });

    test('the Engine not up in time: the check says what is left', () async {
      final s = _setup(
        engine: _engine(phase: HubEnginePhase.stoppedSelf),
        views: const Stream.empty(),
      );
      answer(s.hub);
      expect(await s.port.installEngine(), GateEngineInstall.installed);
    });

    test(
      'rules waiting for the Engine: asked in Automations, nothing installed',
      () async {
        final s = _setup(
          engine: _engine(phase: HubEnginePhase.notInstalled),
          rules: [rule],
        );
        answer(s.hub);
        expect(await s.port.installEngine(), GateEngineInstall.needsUser);
        expect(saves(s.hub), isEmpty);
        _released(s);
      },
    );

    test('external JavaScript off, too old, away: nothing sent', () async {
      for (final phase in [
        HubEnginePhase.needsConsent,
        HubEnginePhase.tooOld,
        HubEnginePhase.needsBroker,
        HubEnginePhase.unreachable,
      ]) {
        final s = _setup(engine: _engine(phase: phase));
        answer(s.hub);
        expect(await s.port.installEngine(), GateEngineInstall.notSent);
        expect(saves(s.hub), isEmpty);
      }
      final s = _setup(engine: _engine(phase: HubEnginePhase.notInstalled));
      s.hub.endpoint = MqttEndpoint.relay;
      answer(s.hub);
      expect(await s.port.installEngine(), GateEngineInstall.notSent);
      expect(saves(s.hub), isEmpty);
    });

    test('refused or unanswered: not sent', () async {
      final s = _setup(engine: _engine(phase: HubEnginePhase.notInstalled));
      answer(s.hub, status: 'error');
      expect(await s.port.installEngine(), GateEngineInstall.notSent);
      final quiet = _setup(engine: _engine(phase: HubEnginePhase.paused));
      expect(await quiet.port.installEngine(), GateEngineInstall.notSent);
      expect(saves(quiet.hub), hasLength(1));
    });
  });

  test('blockers wait for the PIN hash the broker keeps', () async {
    // Its SUBACK (and so the kept hash) comes after the device lists'.
    final s = _setup(
      pinHash: _pinHash('2468'),
      pinAck: const Duration(milliseconds: 250),
    );
    expect(s.port.homeHasPin, isFalse);
    expect(await s.port.blockers(), isEmpty);
    expect(s.port.homeHasPin, isTrue);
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

    test('run again on a gate: its endpoint and press length', () async {
      final s = _setup(endpoint: 'l2', pressSeconds: 1.5);
      s.hub.onPublish = (topic, body) =>
          s.hub.send(GateTopics.result(_relay), {'id': body['id'], 'ok': true});
      expect(await s.port.mark(input: GateInput.step, sensor: sensor), isNull);
      final (_, body) = s.hub.published.single;
      final gate = body['gate']! as Map;
      expect(gate['endpoint'], 'l2');
      expect(gate['pressSeconds'], 1.5);
    });

    test('no PIN on the Home: the mark carries none', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) =>
          s.hub.send(GateTopics.result(_relay), {'id': body['id'], 'ok': true});
      expect(await s.port.mark(input: GateInput.step, sensor: null), isNull);
      final (_, body) = s.hub.published.single;
      expect(body.containsKey('pin'), isFalse);
      expect(body['gate'], isNotNull);
    });

    test('away, nothing is sent', () async {
      final s = _setup();
      s.hub.endpoint = MqttEndpoint.remote;
      expect(
        await s.port.mark(input: GateInput.step, sensor: null),
        GateSetupError.notHome,
      );
      expect(s.hub.published, isEmpty);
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

    test('a copy that already showed it is no answer when refused', () async {
      final s = _setup();
      s.hub.send(GateTopics.gate(_relay), {
        'v': 1,
        'rev': 4,
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
      }, retain: true);
      await pumpEventQueue();
      s.hub.onPublish = (topic, body) {
        // The Engine's 30 s pass republishes the same copy, then refuses.
        s.hub.send(
          GateTopics.gate(_relay),
          s.hub.retained[GateTopics.gate(_relay)]!,
        );
        s.hub.send(GateTopics.result(_relay), {
          'id': body['id'],
          'why': 'wrong_pin',
        });
      };
      expect(
        await s.port.mark(input: GateInput.step, sensor: null, pin: '0000'),
        GateSetupError.wrongPin,
      );
    });

    test("another gang's copy is not this gang's answer", () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(GateTopics.gate(_relay), {
        ...(body['gate']! as Map),
        'endpoint': 'l2',
        'v': 1,
        'rev': 1,
      }, retain: true);
      expect(
        await s.port.mark(input: GateInput.step, sensor: null, pin: '2468'),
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
      expect(body['from'], 'phone-a');
      // Named in the gate history as any press from the app.
      expect((body['n'], body['h']), ('Dana', 'app'));
      // In the hub's clock, after a ping from this phone.
      expect(s.hub.pings.single['from'], 'phone-a');
      final hubNow = DateTime.now().millisecondsSinceEpoch - 600000;
      // Within the round trip (the fake stamps its answer when it sends it,
      // not at the midpoint), never the phone's clock 10 min ahead.
      expect((body['at']! as int) - hubNow, inInclusiveRange(-2000, 1000));
    });

    test('late: the hub clock is asked again, so a retry is on time', () async {
      final s = _setup();
      s.hub.onPublish = (topic, body) => s.hub.send(GateTopics.result(_relay), {
        'id': body['id'],
        'why': 'late',
      });
      expect(await s.port.press(), isFalse);
      expect(s.hub.pings, hasLength(1));
      expect(s.hub.hubClock.hubNow(), isNull, reason: 'the offset is dropped');
      // Pinged again (1.1 s after the first).
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(s.hub.pings, hasLength(2));
    });

    test('no answer to the ping: not pressed, nothing sent', () async {
      final s = _setup();
      s.hub.answerPings(() => 0, roundTrip: const Duration(seconds: 30));
      expect(await s.port.press(), isFalse);
      expect(s.hub.pings, isNotEmpty);
      expect(s.hub.published, isEmpty);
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
      expect(await s.port.writeRelaySettings(1), isTrue);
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

    test('a gang of a two-gang relay', () async {
      final s = _setup(endpoint: 'l2');
      await s.port.testPress(0.1);
      expect(s.hub.published.first.$2, {'state_l2': 'ON'});
    });

    test('a stored ON is not the relay answering', () async {
      final s = _setup();
      s.hub.send('zigbee2mqtt/Gate relay', {'state': 'ON'}, retain: true);
      // The relay never answers the ON.
      final r = await s.port.testPress(0.1);
      expect(r.onAt, isNull, reason: 'judged no answer, not a stuck relay');
      expect(s.hub.published.last.$2, {'state': 'OFF'});
    });

    test('not before this connection has heard the Engine', () async {
      final s = _setup(engineStated: false);
      await expectLater(s.port.testPress(1), throwsA(isA<TimeoutException>()));
      expect(s.hub.published, isEmpty);
    });

    test('an Engine state from an earlier connection is not enough', () async {
      final s = _setup(engineStated: false);
      s.hub.send(EngineTopics.state, {'engine': '3.9.0', 'gates': 1}, gen: 0);
      await expectLater(s.port.testPress(1), throwsA(isA<TimeoutException>()));
      expect(s.hub.published, isEmpty);
    });

    test('marked by another phone while waiting: nothing is sent', () async {
      final s = _setup();
      final press = s.port.testPress(1);
      // The copy comes while the port waits out the relay's stored state.
      s.hub.send(GateTopics.gate(_relay), {
        'v': 1,
        'rev': 1,
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
      }, retain: true);
      await expectLater(press, throwsStateError);
      expect(s.hub.published, isEmpty);
    });

    test("not on a relay this phone's cache counts as a gate", () async {
      final s = _setup(knownGate: true);
      await expectLater(s.port.writeRelaySettings(1), throwsStateError);
      expect(s.hub.published, isEmpty);
    });

    test("waits for the relay's retained copy, however slow", () async {
      final s = _setup();
      s.hub.ackDelay = const Duration(milliseconds: 150);
      s.hub.retained[GateTopics.gate(_relay)] = jsonEncode({
        'v': 1,
        'rev': 1,
        'ieee': _relay,
        'name': 'Gate relay',
        'input': 'step',
        'kind': 'relay',
      });
      // A port opened while the broker is slow to answer.
      final port = MqttGateSetupPort(
        mgr: s.hub,
        base: 'zigbee2mqtt',
        ieee: _relay,
        name: 'Gate relay',
        engine: () async => _engine(),
        engineUntil: (ok, wait) async => _engine(),
        engineSource: () async => '',
        knownGate: () async => false,
        phoneId: 'phone-a',
        quiet: const Duration(milliseconds: 30),
      );
      addTearDown(port.dispose);
      await expectLater(port.testPress(1), throwsStateError);
      expect(s.hub.published, isEmpty);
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
    // The broker's stored value again (a returning subscription), then the
    // quiet time: none of it is a new reading.
    s.hub.send('zigbee2mqtt/Gate door', {'contact': true});
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(got, isEmpty, reason: 'the stored value is not a new reading');
    s.hub.send('zigbee2mqtt/Gate door', {'contact': false});
    s.hub.send('zigbee2mqtt/Gate door', {'battery': 90});
    await pumpEventQueue();
    expect(got, [false]);
  });

  test("a Shelly gate's input: from the Engine's /state, only new readings "
      'the hub heard', () async {
    final s = _setup();
    const shelly = 'shelly1g4-a0b1c2d3e4f5';
    const input = (ieee: shelly, name: 'Gate', property: shellyGateInput);
    Map<String, Object?> st(bool? input) => {
      'v': 1,
      'output': false,
      'input': input,
      'online': true,
      'at': 1,
    };
    s.hub.send(GateTopics.state(shelly), st(false), retain: true);
    expect(s.port.sensorValueNow(input), false);
    final got = <Object?>[];
    final sub = s.port.sensorReadings(input).listen(got.add);
    addTearDown(sub.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(got, isEmpty, reason: 'the stored state is not a new reading');
    s.hub.send(GateTopics.state(shelly), st(true));
    s.hub.send(GateTopics.state(shelly), st(null));
    s.hub.send('zigbee2mqtt/Gate', {'input:0': false});
    s.hub.send(GateTopics.state(shelly), st(false));
    await pumpEventQueue();
    expect(got, [true, false], reason: 'its input, never null');
  });

  group('a Shelly gate', () {
    ({FakeHub hub, MqttGateSetupPort port}) shellySetup(
      FakeShellyLink link, {
      bool knownGate = false,
      bool lists = true,
    }) => _setup(
      knownGate: knownGate,
      lists: lists,
      shelly: ShellySetup(
        link: link,
        host: shellyTestHost,
        id: shellyTestId,
        password: 'gate-pass',
      ),
    );

    test('its no-stick config over the local network, read back', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      final s = shellySetup(link);
      expect(s.port.kind, GateKind.shelly);
      expect(await s.port.writeRelaySettings(1), isTrue);
      expect(link.config['switch'], containsPair('auto_off', true));
      expect(link.config['switch'], containsPair('in_mode', 'detached'));
      expect(s.hub.published, isEmpty, reason: 'no Zigbee /set');
    });

    test('a read-back mismatch: not kept', () async {
      final link = FakeShellyLink(password: 'gate-pass')
        ..ignore.add('Switch.SetConfig');
      expect(await shellySetup(link).port.writeRelaySettings(1), isFalse);
    });

    test('no answer from it: throws', () async {
      final link = FakeShellyLink(password: 'gate-pass')..gone = true;
      await expectLater(
        shellySetup(link).port.writeRelaySettings(1),
        throwsStateError,
      );
    });

    test('the test press: Switch.Set with toggle_after, never /set', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      final s = shellySetup(link);
      final r = await s.port.testPress(0.3);
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.3),
        GateTestResult.works,
      );
      final (method, params) = link.calls.first;
      expect(method, 'Switch.Set');
      expect(params, {'id': 0, 'on': true, 'toggle_after': 0.3});
      expect(s.hub.published, isEmpty);
    });

    test('an output that stays on: the press did not end', () async {
      final link = FakeShellyLink(password: 'gate-pass')..stuck = true;
      final r = await shellySetup(link).port.testPress(0.1);
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.1),
        GateTestResult.didNotEnd,
      );
      expect(link.output, isFalse, reason: 'switched off by setup');
    });

    test('never on a Shelly this phone counts as a gate', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      final s = shellySetup(link, knownGate: true);
      await expectLater(s.port.writeRelaySettings(1), throwsStateError);
      await expectLater(s.port.testPress(1), throwsStateError);
      expect(link.calls, isEmpty);
    });

    test(
      'blockers: no Zigbee list needed; its input is the only sensor',
      () async {
        final s = shellySetup(FakeShellyLink(), lists: false);
        expect(await s.port.blockers(), isEmpty);
        expect(s.port.sensors, [
          (ieee: shellyTestId, name: 'Gate', property: shellyGateInput),
        ]);
      },
    );

    test('saved as kind shelly, keyed by its Shelly id', () async {
      final s = shellySetup(FakeShellyLink());
      s.hub.onPublish = (topic, body) => s.hub.send(
        GateTopics.result(shellyTestId),
        {'id': body['id'], 'ok': true},
      );
      const sensor = GateSensor(
        ieee: shellyTestId,
        property: shellyGateInput,
        closedValue: true,
      );
      expect(await s.port.mark(input: GateInput.step, sensor: sensor), isNull);
      final (topic, body) = s.hub.published.single;
      expect(topic, GateTopics.mark(shellyTestId));
      expect(body['gate'], {
        'ieee': shellyTestId,
        'name': 'Gate',
        'input': 'step',
        'kind': 'shelly',
        'sensor': sensor.toJson(),
        'pressSeconds': 1,
      });
    });
  });

  test('every subscription is released', () async {
    final s = _setup();
    s.hub.onPublish = (topic, body) {
      if (body['id'] != null) {
        s.hub.send(GateTopics.result(_relay), {'id': body['id'], 'ok': true});
      }
      if (body['state'] == 'ON') {
        s.hub.send('zigbee2mqtt/Gate relay', {'state': 'ON'});
        s.hub.send('zigbee2mqtt/Gate relay', {'state': 'OFF'});
      }
      if (body.containsKey('power_on_behavior')) {
        s.hub.send('zigbee2mqtt/Gate relay', {'power_on_behavior': 'off'});
      }
    };
    await s.port.blockers();
    await s.port.writeRelaySettings(1);
    await s.port.testPress(0.1);
    await s.port.mark(input: GateInput.step, sensor: null, pin: '2468');
    await s.port.press();
    _released(s);
  });
}
