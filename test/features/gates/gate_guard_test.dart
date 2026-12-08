import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';

const _gateIeee = '0x00124b0012345678';
const _lampIeee = '0x00124b00aaaaaaaa';

/// A broker whose SUBACK for `zigdash/gates/#` the test controls: [ack]
/// null acknowledges at once; otherwise [subscribedOn] waits for it.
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
  final retainedLists = <String, String>{};
  final live = <MqttRxMessage>[];
  var connected = true;
  var generation = 1;
  MqttEndpoint? endpoint = MqttEndpoint.local;
  Completer<void>? ack;

  @override
  bool get isConnected => connected;

  @override
  int get connectionGeneration => generation;

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  List<MqttRxMessage> liveUnder(String prefix) => [
    for (final m in live)
      if (m.topic.startsWith(prefix)) m,
  ];

  final statuses = StreamController<MqttStatus>.broadcast();
  final endpoints = StreamController<MqttEndpoint?>.broadcast();
  var acksAsked = 0;

  @override
  Stream<MqttStatus> get status$ => statuses.stream;

  @override
  Stream<MqttEndpoint?> get endpoint$ => endpoints.stream;

  @override
  Future<void> subscribedOn(String pattern) {
    acksAsked++;
    return ack?.future ?? Future<void>.value();
  }

  final subscribed = <String>[];

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    subscribed.add(pattern);
    if (pattern == GateTopics.gatesFilter) return gates.stream;
    final payload = retainedLists[pattern];
    if (payload == null) return const Stream.empty();
    return Stream.value(_msg(pattern, payload));
  }

  @override
  void unsubscribe(String pattern) => unsubscribed.add(pattern);

  MqttRxMessage _msg(String topic, String payload) => MqttRxMessage(
    topic: topic,
    payload: payload,
    receivedAt: DateTime(2026, 11, 29),
    connectionGeneration: generation,
  );

  void retained(String ieee, Map<String, Object?> payload) =>
      gates.add(_msg(GateTopics.gate(ieee), jsonEncode(payload)));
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
      cap: const Duration(milliseconds: 300),
    );

Future<void> _cacheGate(SharedPreferences prefs) => prefs.setString(
  homeGatesKey('c1'),
  (HomeGates()..apply(GateTopics.gate(_gateIeee), jsonEncode(_gate))).encode(),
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

  test('a cold tap waits for the list: a gate is never toggled', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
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
    expect(
      await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
      GateShortcutVerdict.plainSwitch,
    );
  });

  test(
    'a SUBACK slower than the quiet time: the copy after it counts',
    () async {
      final broker = _Broker()..ack = Completer();
      final guard = await _guard(prefs, broker);
      scheduleMicrotask(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        broker.ack!.complete();
        // Retained copies follow the SUBACK.
        broker.retained(_gateIeee, _gate);
      });
      expect(
        await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
        isNot(GateShortcutVerdict.plainSwitch),
      );
    },
  );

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
    await _cacheGate(prefs);
    final broker = _Broker()..connected = false;
    final guard = await _guard(prefs, broker);
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test("this session's copies count without a new SUBSCRIBE", () async {
    final broker = _Broker();
    broker.live.add(
      MqttRxMessage(
        topic: GateTopics.gate(_gateIeee),
        payload: jsonEncode(_gate),
        receivedAt: DateTime(2026, 11, 29),
        connectionGeneration: 1,
      ),
    );
    final guard = await _guard(prefs, broker);
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test('a tap check reads the lists once and follows them after', () async {
    final broker = _Broker()
      ..retainedLists['zigbee2mqtt/bridge/devices'] = jsonEncode([
        {'friendly_name': 'Lamp', 'ieee_address': _lampIeee, 'type': 'Router'},
        {'friendly_name': 'Gate', 'ieee_address': _gateIeee, 'type': 'Router'},
      ])
      ..retainedLists['zigbee2mqtt/bridge/groups'] = jsonEncode([]);
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
    expect(
      await guard.targetsGate('zigbee2mqtt/Gate/set', base: 'zigbee2mqtt'),
      isTrue,
    );
    expect(
      await guard.targetsGate('zigbee2mqtt/Lamp/set', base: 'zigbee2mqtt'),
      isFalse,
    );
    expect(
      broker.subscribed.where((t) => t.endsWith('/bridge/devices')),
      hasLength(1),
    );
    await guard.dispose();
    expect(
      broker.unsubscribed,
      containsAll([
        'zigbee2mqtt/bridge/devices',
        'zigbee2mqtt/bridge/groups',
        GateTopics.gatesFilter,
      ]),
    );
  });

  test('a Home with no gates checks no topic and reads no list', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    expect(
      await guard.targetsGate('zigbee2mqtt/Gate/set', base: 'zigbee2mqtt'),
      isFalse,
    );
    expect(broker.subscribed, [GateTopics.gatesFilter]);
  });

  test('watch: the cache at once, then each hub copy', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    final views = <HomeGatesView>[];
    final sub = guard.watch().listen(views.add);
    await Future<void>.delayed(Duration.zero);
    expect(views, isNotEmpty);
    expect(views.last.gateOf(_gateIeee), isNull);
    broker.retained(_gateIeee, _gate);
    await Future<void>.delayed(Duration.zero);
    expect(views.last.gateOf(_gateIeee), isNotNull);
    await sub.cancel();
    await guard.dispose();
  });

  test('missing on the hub only once the SUBACK-timed list is known', () async {
    await _cacheGate(prefs);
    final broker = _Broker()..ack = Completer<void>();
    final guard = await _guard(prefs, broker);
    final views = <HomeGatesView>[];
    final sub = guard.watch().listen(views.add);
    // Well past the follower's own quiet time, but no SUBACK yet: a slow
    // burst is never read as missing.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(guard.missingOnHub, isEmpty);
    expect(views.every((v) => v.missingOnHub.isEmpty), isTrue);
    broker.ack!.complete();
    await guard.gates();
    await Future<void>.delayed(Duration.zero);
    expect(guard.missingOnHub, {_gateIeee});
    expect(views.last.missingOnHub, {_gateIeee});
    await sub.cancel();
    await guard.dispose();
  });

  test('missing on the hub: never over the relay', () async {
    await _cacheGate(prefs);
    final broker = _Broker()..endpoint = MqttEndpoint.relay;
    final guard = await _guard(prefs, broker);
    await guard.gates();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(guard.missingOnHub, isEmpty);
    await guard.dispose();
  });

  test(
    "a reconnect's list is awaited when it connects, not at a tap",
    () async {
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      await guard.gates();
      final before = broker.acksAsked;
      broker.generation = 2;
      broker.statuses.add(MqttStatus.connected);
      await Future<void>.delayed(Duration.zero);
      expect(broker.acksAsked, before + 1);
      // A tap after the quiet time answers at once from that list.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final sw = Stopwatch()..start();
      await guard.gates();
      expect(sw.elapsedMilliseconds, lessThan(15));
      expect(broker.acksAsked, before + 1);
      await guard.dispose();
    },
  );

  test('home, then the relay: "missing" is drawn away at once', () async {
    await _cacheGate(prefs);
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    final views = <HomeGatesView>[];
    final sub = guard.watch().listen(views.add);
    await guard.gates();
    await Future<void>.delayed(Duration.zero);
    expect(views.last.missingOnHub, {_gateIeee});
    broker
      ..endpoint = MqttEndpoint.relay
      ..generation = 2;
    broker.endpoints.add(MqttEndpoint.relay);
    await Future<void>.delayed(Duration.zero);
    expect(views.last.missingOnHub, isEmpty);
    await sub.cancel();
    await guard.dispose();
  });

  test('dispose unsubscribes', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    await guard.gates();
    await guard.dispose();
    expect(broker.unsubscribed, [GateTopics.gatesFilter]);
  });

  test('opened before the broker connects: waits for the list after', () async {
    final broker = _Broker()
      ..connected = false
      ..generation = 0;
    final guard = await _guard(prefs, broker);
    expect((await guard.gates()).isEmpty, isTrue);
    broker
      ..connected = true
      ..generation = 1;
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test('a reconnect waits for the new list', () async {
    final broker = _Broker();
    final guard = await _guard(prefs, broker);
    expect((await guard.gates()).isEmpty, isTrue);
    broker.generation = 2;
    scheduleMicrotask(() => broker.retained(_gateIeee, _gate));
    expect((await guard.gates())[_gateIeee]?.isGate, isTrue);
  });

  test(
    'an unreadable cache: confirmed after SUBACK and a full quiet',
    () async {
      await prefs.setString(homeGatesKey('c1'), 'not json');
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      expect((await guard.gates()).suspect, isFalse);
      expect(
        await guard.verdict(ieee: _lampIeee, command: null, toggleKey: 'state'),
        GateShortcutVerdict.plainSwitch,
      );
    },
  );

  test('no SUBACK before the cap: an unreadable cache stays suspect', () async {
    await prefs.setString(homeGatesKey('c1'), 'not json');
    final broker = _Broker()..ack = Completer();
    final guard = await _guard(prefs, broker);
    expect((await guard.gates()).suspect, isTrue);
  });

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

  test('over the relay: the cache answers, nothing confirmed', () async {
    await _cacheGate(prefs);
    final broker = _Broker()
      ..endpoint = MqttEndpoint.relay
      ..generation = 5;
    final guard = await _guard(prefs, broker);
    expect(
      await guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      isNot(GateShortcutVerdict.plainSwitch),
    );
  });

  test('two taps at once both wait for the SUBACK', () async {
    final broker = _Broker()..ack = Completer();
    final guard = await _guard(prefs, broker);
    scheduleMicrotask(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      broker.ack!.complete();
      broker.retained(_gateIeee, _gate);
    });
    final taps = await Future.wait([
      guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
      guard.verdict(ieee: _gateIeee, command: null, toggleKey: 'state'),
    ]);
    expect(taps, everyElement(isNot(GateShortcutVerdict.plainSwitch)));
  });

  test(
    'a refused subscription: no wait for the cap, nothing confirmed',
    () async {
      await prefs.setString(homeGatesKey('c1'), 'not json');
      final broker = _Broker()..ack = Completer();
      final guard = await _guard(prefs, broker);
      scheduleMicrotask(() => broker.ack!.completeError(StateError('refused')));
      final sw = Stopwatch()..start();
      expect((await guard.gates()).suspect, isTrue);
      expect(sw.elapsed, lessThan(const Duration(milliseconds: 250)));
    },
  );
}
