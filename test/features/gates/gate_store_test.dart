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
}
