import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/engine_status.dart';

const _gateIeee = '0x00124b0012345678';
const _lampIeee = '0x00124b00aaaaaaaa';

/// Hands the guard a stream for `zigdash/gates/#` and records unsubscribes.
class _Broker extends MqttManager {
  _Broker()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'localhost',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final gates = StreamController<MqttRxMessage>.broadcast();
  final state = StreamController<MqttRxMessage>.broadcast();
  final unsubscribed = <String>[];
  var connected = true;
  var generation = 1;
  MqttEndpoint? endpoint = MqttEndpoint.local;

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  bool get isConnected => connected;

  @override
  int get connectionGeneration => generation;

  /// Retained payloads by topic (the bridge's device and group lists).
  final retainedLists = <String, String>{};

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    if (pattern == GateTopics.gatesFilter) return gates.stream;
    if (pattern == EngineTopics.state) return state.stream;
    final payload = retainedLists[pattern];
    if (payload == null) return const Stream.empty();
    return Stream.value(
      MqttRxMessage(
        topic: pattern,
        payload: payload,
        receivedAt: DateTime(2026, 11, 29),
        connectionGeneration: 1,
      ),
    );
  }

  @override
  void unsubscribe(String pattern) => unsubscribed.add(pattern);

  void retained(String ieee, Map<String, Object?> payload) => gates.add(
    MqttRxMessage(
      topic: GateTopics.gate(ieee),
      payload: jsonEncode(payload),
      receivedAt: DateTime(2026, 11, 29),
      connectionGeneration: generation,
    ),
  );

  /// The Engine's state: it always follows its gate copies.
  void engineState() => state.add(
    MqttRxMessage(
      topic: EngineTopics.state,
      payload: '{"v":1}',
      receivedAt: DateTime(2026, 11, 29),
      connectionGeneration: generation,
    ),
  );

  /// A gate copy, then the Engine's state (one Engine publish pass).
  void pass(String ieee, Map<String, Object?> payload) {
    retained(ieee, payload);
    engineState();
  }
}

const _gate = {
  'v': 1,
  'rev': 1,
  'ieee': _gateIeee,
  'name': 'Gate',
  'input': 'step',
  'kind': 'relay',
};

const _quiet = Duration(milliseconds: 20);

Future<HomeGateGuard> _guard(SharedPreferences prefs, _Broker broker) =>
    HomeGateGuard.open(
      prefs: prefs,
      connectionId: 'c1',
      mgr: broker,
      silence: _quiet,
      cap: const Duration(milliseconds: 200),
    );

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('a Home with no gates: plain switches, every scene action', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    expect(
      await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
      GateShortcutVerdict.plainSwitch,
    );
    const actions = [
      SceneAction(setTopic: 'zigbee2mqtt/Lamp/set', payload: '{"state":"ON"}'),
    ];
    expect(await guard.sceneActions(actions, base: 'zigbee2mqtt'), actions);
  });

  test('a cold tap waits for the burst: a gate is never toggled', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    // The retained copy arrives just after the subscribe.
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
    expect(
      await guard.verdict(
        ieee: _gateIeee,
        command: {'state': 'OFF'},
        toggleKey: 'state',
      ),
      GateShortcutVerdict.refuse,
    );
    // Other devices still switch.
    expect(
      await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
      GateShortcutVerdict.plainSwitch,
    );
  });

  test('until the Engine presses gates, an open is presses-off', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    expect(
      await guard.verdict(
        ieee: _gateIeee,
        command: {'state': 'ON'},
        toggleKey: 'state',
      ),
      GateShortcutVerdict.pressesOff,
    );
  });

  test('a scene keeps every action but the gate', () async {
    final broker = _Broker()
      ..retainedLists['zigbee2mqtt/bridge/devices'] = jsonEncode([
        {'friendly_name': 'Lamp', 'ieee_address': _lampIeee, 'type': 'Router'},
        {'friendly_name': 'Gate', 'ieee_address': _gateIeee, 'type': 'Router'},
      ])
      ..retainedLists['zigbee2mqtt/bridge/groups'] = jsonEncode([]);
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    const lamp = SceneAction(
      setTopic: 'zigbee2mqtt/Lamp/set',
      payload: '{"state":"ON"}',
    );
    const gate = SceneAction(
      setTopic: 'zigbee2mqtt/Gate/set',
      payload: '{"state":"ON"}',
    );
    const byIeee = SceneAction(
      setTopic: 'zigbee2mqtt/$_gateIeee/set',
      payload: '{"state":"ON"}',
    );
    expect(
      await guard.sceneActions(const [lamp, gate, byIeee], base: 'zigbee2mqtt'),
      [lamp],
    );
  });

  test('no device list: an unknown target is dropped (fail-safe)', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    const lamp = SceneAction(
      setTopic: 'zigbee2mqtt/Lamp/set',
      payload: '{"state":"ON"}',
    );
    expect(
      await guard.sceneActions(
        const [lamp],
        base: 'zigbee2mqtt',
        listWait: const Duration(milliseconds: 10),
      ),
      isEmpty,
    );
  });

  test('a cached gate counts even before the hub answers', () async {
    await prefs.setString(
      homeGatesKey('c1'),
      (HomeGates()..apply(GateTopics.gate(_gateIeee), jsonEncode(_gate)))
          .encode(),
    );
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test('dispose unsubscribes', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    await guard.gates();
    await guard.dispose();
    expect(broker.unsubscribed, contains(GateTopics.gatesFilter));
  });

  test(
    'opened before the broker connects: waits for the burst after',
    () async {
      final broker = _Broker()
        ..connected = false
        ..generation = 0;
      final guard = await _guard(prefs, broker);
      // Disconnected: only this phone's (empty) view.
      expect((await guard.gates()).isEmpty, isTrue);
      broker
        ..connected = true
        ..generation = 1;
      scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
      expect(
        await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
        isNot(GateShortcutVerdict.plainSwitch),
      );
    },
  );

  test('a reconnect waits for the new burst', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    expect((await guard.gates()).isEmpty, isTrue);
    // The broker restarted; the gate was marked meanwhile.
    broker.generation = 2;
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    expect((await guard.gates())[_gateIeee]?.isGate, isTrue);
  });

  test('an unreadable cache is confirmed once the hub sent its list', () async {
    await prefs.setString(homeGatesKey('c1'), 'not json');
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() => broker.pass(_gateIeee, _gate));
    final gates = await guard.gates();
    expect(gates.suspect, isFalse);
    expect(
      await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
      GateShortcutVerdict.plainSwitch,
    );
  });

  test(
    'no Engine answering on a direct connection: confirmed, no gates',
    () async {
      await prefs.setString(homeGatesKey('c1'), 'not json');
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      expect((await guard.gates()).suspect, isFalse);
    },
  );

  test('disconnected: an unreadable cache is never confirmed', () async {
    await prefs.setString(homeGatesKey('c1'), 'not json');
    final broker = _Broker()..connected = false;
    final guard = await _guard(prefs, broker);
    expect((await guard.gates()).suspect, isTrue);
    expect(
      await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test('gate copies with no state yet: waits for the Engine marker', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    const second = '0x00124b00bbbbbbbb';
    scheduleMicrotask(() async {
      broker.retained(_lampIeee, {..._gate, 'ieee': _lampIeee});
      // Slower than the silence time, before the cap.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      broker.retained(second, {..._gate, 'ieee': second});
      broker.engineState();
    });
    final gates = await guard.gates();
    expect(gates[second]?.isGate, isTrue);
  });

  test(
    'over the relay: the cache answers, no wait, nothing confirmed',
    () async {
      await prefs.setString(
        homeGatesKey('c1'),
        (HomeGates()..apply(GateTopics.gate(_gateIeee), jsonEncode(_gate)))
            .encode(),
      );
      final broker = _Broker()
        ..endpoint = MqttEndpoint.relay
        ..generation = 5;
      final guard = await _guard(prefs, broker);
      expect(
        await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
        isNot(GateShortcutVerdict.plainSwitch),
      );
    },
  );
}
