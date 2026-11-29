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
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/data/database/tables/connections.dart';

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
  final unsubscribed = <String>[];

  /// Retained payloads by topic (the bridge's device and group lists).
  final retainedLists = <String, String>{};

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    if (pattern == GateTopics.gatesFilter) return gates.stream;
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
      connectionGeneration: 1,
    ),
  );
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
      quiet: _quiet,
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
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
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
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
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
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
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
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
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
}
