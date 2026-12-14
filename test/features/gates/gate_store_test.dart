import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart' show MqttRxMessage;
import 'package:zigdash/shortcuts/shortcut_store.dart' show shortcutGateKey;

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
    await f.saved;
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

  test('missingOnHub lists cached gates the hub did not send', () async {
    const gone = '0x0000000000000009';
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()
        ..apply(GateTopics.gate(gone), jsonEncode(_gate))
        ..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
      messages: input.stream,
      quiet: const Duration(milliseconds: 20),
    );
    expect(f.missingOnHub, isEmpty, reason: 'not settled yet');
    input.add(_msg(GateTopics.gate(_ieee), _gate));
    await f.settled;
    expect(f.missingOnHub, {gone});
    await f.dispose();
  });

  test('forget sticks for another follower until the hub sends it', () async {
    const gone = '0x0000000000000009';
    HomeGates cache() =>
        HomeGates()..apply(GateTopics.gate(gone), jsonEncode(_gate));
    final a = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(),
      messages: const Stream.empty(),
      quiet: const Duration(milliseconds: 10),
    );
    final bInput = StreamController<MqttRxMessage>();
    final b = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(),
      messages: bInput.stream,
      quiet: const Duration(milliseconds: 10),
    );
    await a.settled;
    await b.settled;
    await a.forget(gone);
    expect((await readHomeGates(prefs, 'c1')).isGate(gone), isFalse);
    // b still holds it in memory; its next save leaves it out.
    bInput.add(_msg(GateTopics.gate(_ieee), _gate));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await b.dispose();
    final saved = await readHomeGates(prefs, 'c1');
    expect(saved.isGate(gone), isFalse);
    expect(saved.isGate(_ieee), isTrue);
    // The hub sends it again: it is a gate once more.
    final cInput = StreamController<MqttRxMessage>();
    final c = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: saved,
      messages: cInput.stream,
      quiet: const Duration(milliseconds: 10),
    );
    cInput.add(_msg(GateTopics.gate(gone), _gate));
    await c.settled;
    await c.dispose();
    expect((await readHomeGates(prefs, 'c1')).isGate(gone), isTrue);
    await a.dispose();
  });

  test('a reconnect near the cap gets one more cap, never more', () {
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
      // A slow burst: a gate message every 250 ms keeps the quiet time open.
      var n = 0;
      void tick() {
        async.elapse(const Duration(milliseconds: 250));
        input.add(
          _msg(
            'zigdash/gates/0x00000000000000${(n++).toString().padLeft(2, '0')}',
            _gate,
          ),
        );
      }

      for (var i = 0; i < 11; i++) {
        tick(); // to 2.75 s
      }
      f.subscribed(); // near the cap: the cap restarts once (to ~5.75 s)
      tick(); // 3.0 s: the first cap would have fired here
      async.flushMicrotasks();
      expect(done, isFalse, reason: 'cap restarted once');
      for (var i = 0; i < 6; i++) {
        tick(); // to 4.5 s
      }
      f.subscribed(); // a second reconnect doesn't restart the cap again
      for (var i = 0; i < 6; i++) {
        tick(); // to 6.0 s
      }
      async.flushMicrotasks();
      expect(done, isTrue, reason: 'never more than twice the cap');
    });
  });

  test('an unchanged copy from the hub un-forgets the gate', () async {
    const gone = '0x0000000000000009';
    HomeGates cache() =>
        HomeGates()..apply(GateTopics.gate(gone), jsonEncode(_gate));
    final a = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(),
      messages: const Stream.empty(),
      quiet: const Duration(milliseconds: 10),
    );
    await a.settled;
    await a.forget(gone);
    final bInput = StreamController<MqttRxMessage>();
    final b = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(), // B still holds it
      messages: bInput.stream,
      quiet: const Duration(milliseconds: 10),
    );
    // The hub sends it unchanged: apply() reports no change.
    bInput.add(_msg(GateTopics.gate(gone), _gate));
    await b.settled;
    await b.saved;
    expect(b.gates.isGate(gone), isTrue);
    expect((await readHomeGates(prefs, 'c1')).isGate(gone), isTrue);
    expect(prefs.getStringList(forgottenGatesKey('c1')) ?? [], isEmpty);
    await a.dispose();
    await b.dispose();
  });

  test('confirm during an open wait is saved on dispose', () async {
    await prefs.setString(homeGatesKey('c1'), 'garbage');
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: await readHomeGates(prefs, 'c1'),
      messages: const Stream.empty(),
    );
    await f.confirm();
    await f.dispose();
    expect((await readHomeGates(prefs, 'c1')).suspect, isFalse);
  });

  test('a save that drops a forgotten gate tells listeners', () async {
    const gone = '0x0000000000000009';
    await prefs.setStringList(forgottenGatesKey('c1'), [gone]);
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()..apply(GateTopics.gate(gone), jsonEncode(_gate)),
      messages: const Stream.empty(),
      quiet: const Duration(milliseconds: 10),
    );
    final events = <bool>[];
    f.changes.listen((g) => events.add(g.isGate(gone)));
    await f.settled;
    await f.saved;
    await Future<void>.delayed(Duration.zero);
    expect(f.gates.isGate(gone), isFalse);
    expect(events, contains(false));
    await f.dispose();
  });

  test('forget does nothing for a gate the hub has sent', () async {
    final input = StreamController<MqttRxMessage>();
    final f = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
      messages: input.stream,
      quiet: const Duration(milliseconds: 10),
    );
    input.add(_msg(GateTopics.gate(_ieee), _gate));
    await f.settled;
    await f.forget(_ieee); // a stale screen still offered Forget
    await f.saved;
    expect(f.gates.isGate(_ieee), isTrue);
    expect((await readHomeGates(prefs, 'c1')).isGate(_ieee), isTrue);
    expect(prefs.getStringList(forgottenGatesKey('c1')) ?? [], isEmpty);
    await f.dispose();
  });

  test(
    'missingOnHub is announced at settle and follows a cleared copy',
    () async {
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
        messages: input.stream,
        quiet: const Duration(milliseconds: 10),
      );
      final missing = <Set<String>>[];
      f.changes.listen((_) => missing.add(f.missingOnHub));
      input.add(_msg(GateTopics.gate(_ieee), _gate));
      await f.settled;
      await Future<void>.delayed(Duration.zero);
      expect(missing.last, isEmpty);
      input.add(_msg(GateTopics.gate(_ieee), ''));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(missing.last, {_ieee});
      await f.dispose();
    },
  );

  test("a long-lived follower un-forgets another follower's forget", () async {
    const x = '0x0000000000000009';
    HomeGates cache() =>
        HomeGates()..apply(GateTopics.gate(x), jsonEncode(_gate));
    // B starts first and has already seen X from the hub.
    final bInput = StreamController<MqttRxMessage>();
    final b = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(),
      messages: bInput.stream,
      quiet: const Duration(milliseconds: 10),
    );
    bInput.add(_msg(GateTopics.gate(x), _gate));
    await b.settled;
    // A (an offline follower) forgets X, which it never saw from the hub.
    final a = HomeGatesFollower(
      prefs: prefs,
      connectionId: 'c1',
      initial: cache(),
      messages: const Stream.empty(),
      quiet: const Duration(milliseconds: 10),
    );
    await a.settled;
    await a.forget(x);
    await a.dispose();
    expect(prefs.getStringList(forgottenGatesKey('c1')), [x]);
    // B saves again (any change): the hub has X, so it is un-forgotten.
    bInput.add(_msg(GateTopics.gate(_ieee), _gate));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await b.saved;
    expect(prefs.getStringList(forgottenGatesKey('c1')) ?? [], isEmpty);
    expect((await readHomeGates(prefs, 'c1')).isGate(x), isTrue);
    await b.dispose();
  });

  test('no gate is called missing after a wait the cap cut short', () {
    fakeAsync((async) {
      final input = StreamController<MqttRxMessage>();
      final f = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(_gate)),
        messages: input.stream,
      );
      for (var i = 0; i < 13; i++) {
        async.elapse(const Duration(milliseconds: 250));
        input.add(
          _msg(
            'zigdash/gates/0x00000000000000${i.toString().padLeft(2, '0')}',
            _gate,
          ),
        );
      }
      async.flushMicrotasks();
      expect(f.missingOnHub, isEmpty, reason: 'cap settle: burst incomplete');
    });
  });

  test(
    'unchanged hub copies alone restore a forgotten gate in the cache',
    () async {
      const x = '0x0000000000000009';
      HomeGates cache() =>
          HomeGates()..apply(GateTopics.gate(x), jsonEncode(_gate));
      final bInput = StreamController<MqttRxMessage>();
      final b = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: cache(),
        messages: bInput.stream,
        quiet: const Duration(milliseconds: 10),
      );
      bInput.add(_msg(GateTopics.gate(x), _gate));
      await b.settled;
      final a = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: cache(),
        messages: const Stream.empty(),
        quiet: const Duration(milliseconds: 10),
      );
      await a.settled;
      await a.forget(x); // A never saw X from the hub
      await a.dispose();
      expect((await readHomeGates(prefs, 'c1')).isGate(x), isFalse);
      // Only an unchanged copy of X arrives at B (apply reports no change).
      bInput.add(_msg(GateTopics.gate(x), _gate));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await b.saved;
      await b.dispose();
      expect(prefs.getStringList(forgottenGatesKey('c1')) ?? [], isEmpty);
      expect((await readHomeGates(prefs, 'c1')).isGate(x), isTrue);
      // A follower starting offline from the cache sees a gate.
      final c = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: await readHomeGates(prefs, 'c1'),
        messages: const Stream.empty(),
        quiet: const Duration(milliseconds: 10),
      );
      expect(c.gates.isGate(x), isTrue);
      await c.dispose();
    },
  );

  test(
    "un-forgetting one gate doesn't bring back another forgotten one",
    () async {
      const x = '0x0000000000000009';
      const y = '0x0000000000000008';
      HomeGates cache() => HomeGates()
        ..apply(GateTopics.gate(x), jsonEncode(_gate))
        ..apply(GateTopics.gate(y), jsonEncode(_gate));
      final bInput = StreamController<MqttRxMessage>();
      final b = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: cache(),
        messages: bInput.stream,
        quiet: const Duration(milliseconds: 10),
      );
      bInput.add(_msg(GateTopics.gate(x), _gate)); // the hub has X, not Y
      await b.settled;
      // The other isolate forgets both.
      await prefs.setStringList(forgottenGatesKey('c1'), [x, y]);
      bInput.add(_msg(GateTopics.gate(x), _gate)); // unchanged copy of X
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await b.saved;
      await b.dispose();
      expect(prefs.getStringList(forgottenGatesKey('c1')), [y]);
      final cached = await readHomeGates(prefs, 'c1');
      expect(cached.isGate(x), isTrue);
      expect(cached.isGate(y), isFalse);
    },
  );

  test(
    'the ZigGate view setting left from an earlier build is removed',
    () async {
      SharedPreferences.setMockInitialValues({
        'ziggate_view': 'c1',
        'ziggate_view_waiting': true,
        gatePhoneIdKey: 'abc',
      });
      final prefs = await SharedPreferences.getInstance();
      await forgetZigGateView(prefs);
      expect(prefs.containsKey('ziggate_view'), isFalse);
      expect(prefs.containsKey('ziggate_view_waiting'), isFalse);
      expect(prefs.getString(gatePhoneIdKey), 'abc');
      // Nothing left: nothing to do.
      await forgetZigGateView(prefs);
    },
  );

  group('press with one tap (gate-one-tap.md)', () {
    const other = '0x00124b00aaaaaaaa';

    test('off until turned on; per gate and per Home; any case of the '
        'address', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      expect(gatesOneTap(p, 'h1'), isEmpty);
      await setGateOneTap(p, 'h1', _ieee.toUpperCase(), on: true);
      expect(gatesOneTap(p, 'h1'), {_ieee});
      expect(gatesOneTap(p, 'h2'), isEmpty);
      await setGateOneTap(p, 'h1', other, on: true);
      await setGateOneTap(p, 'h1', _ieee, on: false);
      expect(gatesOneTap(p, 'h1'), {other});
      await setGateOneTap(p, 'h1', other, on: false);
      expect(gatesOneTap(p, 'h1'), isEmpty);
    });

    test('nothing is written when nothing changes', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      await setGateOneTap(p, 'h1', _ieee, on: false);
      expect(p.containsKey(gatesOneTapKey('h1')), isFalse);
      await setGateOneTap(p, 'h1', _ieee, on: true);
      final written = p.getString(gatesOneTapKey('h1'));
      await setGateOneTap(p, 'h1', _ieee, on: true);
      expect(p.getString(gatesOneTapKey('h1')), written);
    });

    test('a list that can\'t be read is off', () async {
      for (final raw in ['{', '{"$_ieee":true}', '[1, null, "$_ieee"]']) {
        SharedPreferences.setMockInitialValues({gatesOneTapKey('h1'): raw});
        final p = await SharedPreferences.getInstance();
        expect(
          gatesOneTap(p, 'h1'),
          raw.startsWith('[') ? {_ieee} : isEmpty,
          reason: raw,
        );
      }
    });
  });

  test('deleting a Home forgets its gates on this phone, not the phone\'s '
      'own id and name, nor another Home\'s', () async {
    SharedPreferences.setMockInitialValues({
      homeGatesKey('h1'): '{}',
      gateEngineKey('h1'): '{"gates":true,"at":1}',
      gatesOpenUnconfirmedKey('h1'): '{"$_ieee":1}',
      forgottenGatesKey('h1'): '["$_ieee"]',
      gatesOneTapKey('h1'): '["$_ieee"]',
      shortcutGateKey('h1', _ieee): 'state',
      homeGatesKey('h2'): '{}',
      gateEngineKey('h2'): '{"gates":true,"at":1}',
      shortcutGateKey('h2', _ieee): 'state',
      gatePhoneIdKey: 'abcdef0123456789',
      'gate.phone.name': 'Dana',
      'gate.phone.model': 'Galaxy S24 FE',
    });
    final p = await SharedPreferences.getInstance();
    await forgetHomeGates(p, 'h1');
    expect(p.getKeys().where((k) => k.contains('h1')), isEmpty);
    expect(p.getKeys(), {
      homeGatesKey('h2'),
      gateEngineKey('h2'),
      shortcutGateKey('h2', _ieee),
      gatePhoneIdKey,
      'gate.phone.name',
      'gate.phone.model',
    });
  });
}
