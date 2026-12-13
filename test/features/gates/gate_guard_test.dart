import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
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

  // Whether "the hub has no such gate" may be read off the view (People's
  // Invite stops on it): only from the hub's whole list for this connection.
  group('the list is complete', () {
    /// The guard's views, as the dashboard and People watch them.
    Future<(List<HomeGatesView>, Future<void> Function())> watched(
      HomeGateGuard guard,
    ) async {
      final views = <HomeGatesView>[];
      final sub = guard.watch().listen(views.add);
      await Future<void>.delayed(Duration.zero);
      return (
        views,
        () async {
          await sub.cancel();
          await guard.dispose();
        },
      );
    }

    test('after the SUBACK and a full quiet time, not before', () async {
      await _cacheGate(prefs);
      final broker = _Broker()..ack = Completer<void>();
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      // Well past the follower's own quiet time, but no SUBACK yet.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(guard.listComplete, isFalse);
      expect(views.every((v) => !v.complete), isTrue, reason: 'the kept copy');
      broker.ack!.complete();
      await guard.gates();
      await Future<void>.delayed(Duration.zero);
      expect(guard.listComplete, isTrue);
      expect(views.last.complete, isTrue);
      await end();
    });

    test('never when the SUBACK comes after the cap', () async {
      final broker = _Broker()..ack = Completer<void>();
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      await guard.gates(); // ends on the 300 ms cap
      broker.ack!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(guard.listComplete, isFalse);
      expect(views.every((v) => !v.complete), isTrue);
      expect(views.last.gates.isEmpty, isTrue, reason: 'an empty list that says nothing');
      await end();
    });

    test('not when the cap cuts the list short', () {
      fakeAsync((async) {
        final broker = _Broker();
        late HomeGateGuard guard;
        unawaited(_guard(prefs, broker).then((g) => guard = g));
        async.flushMicrotasks();
        final views = <HomeGatesView>[];
        final sub = guard.watch().listen(views.add);
        var done = false;
        unawaited(guard.gates().then((_) => done = true));
        // A copy every 10 ms: the 20 ms quiet time never ends, the cap does.
        for (var i = 1; i <= 60 && !done; i++) {
          broker.retained(_gateIeee, {..._gate, 'rev': i});
          async.elapse(const Duration(milliseconds: 10));
        }
        expect(done, isTrue, reason: 'capped');
        expect(guard.listComplete, isFalse);
        expect(views.last.complete, isFalse);
        expect(views.last.gateOf(_gateIeee), isNotNull, reason: 'what came is drawn');
        unawaited(sub.cancel());
        unawaited(guard.dispose());
        async.flushMicrotasks();
      });
    });

    test('never over the relay', () async {
      final broker = _Broker()..endpoint = MqttEndpoint.relay;
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      await guard.gates();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(guard.listComplete, isFalse);
      expect(views.every((v) => !v.complete), isTrue);
      await end();
    });

    test('a reconnect: not until the new list is known', () async {
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      await guard.gates();
      expect(guard.listComplete, isTrue);
      // The new connection's SUBACK is still to come: the last list's own
      // SUBACK and quiet time say nothing of this one.
      broker.ack = Completer<void>();
      broker.generation = 2;
      broker.statuses.add(MqttStatus.connected);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(guard.listComplete, isFalse);
      expect(views.last.complete, isFalse, reason: 'drawn away at once');
      broker.ack!.complete();
      await guard.gates();
      await Future<void>.delayed(Duration.zero);
      expect(guard.listComplete, isTrue);
      expect(views.last.complete, isTrue);
      await end();
    });

    test('home, then the relay: not complete at once', () async {
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      await guard.gates();
      await Future<void>.delayed(Duration.zero);
      expect(views.last.complete, isTrue);
      // The same connection count: only the endpoint says it.
      broker.endpoint = MqttEndpoint.relay;
      broker.endpoints.add(MqttEndpoint.relay);
      await Future<void>.delayed(Duration.zero);
      expect(guard.listComplete, isFalse);
      expect(views.last.complete, isFalse);
      await end();
    });

    test('a new connection is not the one whose list was known', () async {
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      await guard.gates();
      expect(guard.listComplete, isTrue);
      // Counted before its status is told: that list was another
      // connection's.
      broker.generation = 2;
      expect(guard.listComplete, isFalse);
      await guard.dispose();
    });

    test('not while disconnected', () async {
      final broker = _Broker();
      final guard = await _guard(prefs, broker);
      final (views, end) = await watched(guard);
      await guard.gates();
      expect(guard.listComplete, isTrue);
      broker.connected = false;
      broker.statuses.add(MqttStatus.reconnecting);
      await Future<void>.delayed(Duration.zero);
      expect(guard.listComplete, isFalse);
      expect(views.last.complete, isFalse);
      await end();
    });

    test('a fixed guard is complete; a view is not unless said', () async {
      final guard = HomeGateGuard.fixed(HomeGates());
      expect(guard.listComplete, isTrue);
      expect((await guard.watch().first).complete, isTrue);
      expect(HomeGatesView(HomeGates(), const {}).complete, isFalse);
    });

    testWidgets('the kept copy drawn while the guard opens is not', (tester) async {
      await _cacheGate(prefs);
      late HomeGatesView view;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            homeGatesProvider.overrideWith((ref, _) => const Stream.empty()),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              view = homeGatesNow(ref, 'c1');
              return const SizedBox();
            },
          ),
        ),
      );
      expect(view.gateOf(_gateIeee), isNotNull, reason: 'the kept gate is drawn');
      expect(view.complete, isFalse);
    });
  });
}
