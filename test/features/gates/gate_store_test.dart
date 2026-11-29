import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart' show MqttRxMessage;

const _ieee = '0x00124b0012345678';

MqttRxMessage _msg(String topic, Object payload) => MqttRxMessage(
  topic: topic,
  payload: payload is String ? payload : jsonEncode(payload),
  receivedAt: DateTime(2026, 11, 29),
  connectionGeneration: 1,
);

final _gate = {'v': 1, 'rev': 1, 'name': 'Gate', 'input': 'step'};

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('a Home with no gates settles after the quiet time', () {
    fakeAsync((async) {
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: input.stream,
      );
      HomeGates? settled;
      f.settled.then((g) => settled = g);
      async.elapse(const Duration(milliseconds: 299));
      expect(settled, isNull);
      async.elapse(const Duration(milliseconds: 2));
      expect(settled!.isEmpty, isTrue);
    });
  });

  test('each message restarts the quiet time; the cap ends it', () {
    fakeAsync((async) {
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: input.stream,
      );
      var done = false;
      f.settled.then((_) => done = true);
      for (var i = 0; i < 12; i++) {
        async.elapse(const Duration(milliseconds: 250));
        input.add(_msg('zigdash/gates/0x000000000000000$i', _gate));
      }
      async.flushMicrotasks();
      expect(done, isTrue, reason: 'capped at 3 s');
    });
  });

  test('a retained gate is applied, saved and read back', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates(),
      messages: input.stream,
      quiet: const Duration(milliseconds: 20),
    );
    input.add(_msg(GateTopics.gate(_ieee), _gate));
    final settled = await f.settled;
    expect(settled.isGate(_ieee), isTrue);
    final cached = await readHomeGates(prefs, 'c1');
    expect(cached.isGate(_ieee), isTrue);
    expect((await readHomeGates(prefs, 'c2')).isEmpty, isTrue);
    await f.dispose();
  });

  test('a tombstone saves the relay as a plain switch again', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
      messages: input.stream,
      quiet: const Duration(milliseconds: 20),
    );
    input.add(
      _msg(GateTopics.gate(_ieee), {'v': 1, 'rev': 2, 'removed': true}),
    );
    await f.settled;
    expect((await readHomeGates(prefs, 'c1')).isGate(_ieee), isFalse);
    await f.dispose();
  });

  test('other topics and empty payloads change nothing', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
      messages: input.stream,
      quiet: const Duration(milliseconds: 20),
    );
    final changes = <HomeGates>[];
    f.changes.listen(changes.add);
    input
      ..add(_msg('zigbee2mqtt/Lamp', {'state': 'ON'}))
      ..add(_msg(GateTopics.gate(_ieee), ''));
    await f.settled;
    expect(changes, isEmpty);
    expect(f.gates.isGate(_ieee), isTrue);
    await f.dispose();
  });

  test(
    'a suspect cache stays suspect until confirmed, then saved trusted',
    () async {
      await prefs.setString(homeGatesKey('c1'), 'garbage');
      final cached = await readHomeGates(prefs, 'c1');
      expect(cached.suspect, isTrue);
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: cached,
        messages: input.stream,
        quiet: const Duration(milliseconds: 20),
      );
      input.add(_msg(GateTopics.gate(_ieee), _gate));
      await f.settled;
      expect((await readHomeGates(prefs, 'c1')).suspect, isTrue);
      await f.confirm();
      final trusted = await readHomeGates(prefs, 'c1');
      expect(trusted.suspect, isFalse);
      expect(trusted.isGate(_ieee), isTrue);
      await f.dispose();
    },
  );

  test('only gate messages restart the quiet time', () {
    fakeAsync((async) {
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: input.stream,
      );
      var done = false;
      f.settled.then((_) => done = true);
      for (var i = 0; i < 5; i++) {
        async.elapse(const Duration(milliseconds: 100));
        input.add(_msg('zigbee2mqtt/Lamp', {'state': 'ON'}));
      }
      async.elapse(const Duration(milliseconds: 1));
      expect(done, isTrue, reason: 'settled at 300 ms despite lamp traffic');
    });
  });

  test('dispose completes a pending wait', () {
    fakeAsync((async) {
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: const Stream.empty(),
      );
      var done = false;
      f.settled.then((_) => done = true);
      f.dispose();
      async.flushMicrotasks();
      expect(done, isTrue);
    });
  });

  test('subscribed() waits for a new burst after a reconnect', () {
    fakeAsync((async) {
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: const Stream.empty(),
      );
      async.elapse(const Duration(seconds: 1));
      f.subscribed();
      var done = false;
      f.settled.then((_) => done = true);
      async.elapse(const Duration(milliseconds: 200));
      expect(done, isFalse);
      async.elapse(const Duration(milliseconds: 150));
      expect(done, isTrue);
    });
  });

  test('nothing is written before the burst has arrived', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates(),
      messages: input.stream,
      quiet: const Duration(milliseconds: 50),
    );
    input.add(_msg(GateTopics.gate(_ieee), _gate));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(prefs.getString(homeGatesKey('c1')), isNull);
    await f.settled;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect((await readHomeGates(prefs, 'c1')).isGate(_ieee), isTrue);
    await f.dispose();
  });

  test('a tombstone with the same rev clears the gate in the cache', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
      messages: input.stream,
      quiet: const Duration(milliseconds: 20),
    );
    await f.settled;
    input.add(
      _msg(GateTopics.gate(_ieee), {'v': 1, 'rev': 1, 'removed': true}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect((await readHomeGates(prefs, 'c1')).isGate(_ieee), isFalse);
    await f.dispose();
  });

  test('dispose before the burst gives a suspect copy', () async {
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates(),
      messages: const Stream.empty(),
    );
    final waiting = f.settled;
    await f.dispose();
    expect((await waiting).suspect, isTrue);
  });

  test('reconnecting while waiting keeps the cap', () {
    fakeAsync((async) {
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: const Stream.empty(),
      );
      var done = false;
      f.settled.then((_) => done = true);
      for (var i = 0; i < 14; i++) {
        async.elapse(const Duration(milliseconds: 250));
        f.subscribed();
      }
      async.flushMicrotasks();
      expect(done, isTrue, reason: 'capped at 3 s');
    });
  });
}
