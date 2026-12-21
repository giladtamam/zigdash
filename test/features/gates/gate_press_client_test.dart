import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_phone.dart';
import 'package:zigdash/features/gates/gate_press_client.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';
const _gate = Gate(ieee: _ieee, name: 'Gate relay');
const _hub0 = 1764504000000;

/// The contract shared with the Engine's tests (hub/test/gates.test.js).
final _contract =
    jsonDecode(File('test/fixtures/gate_contract.json').readAsStringSync())
        as Map<String, Object?>;

typedef _Rig = ({FakeHub hub, GatePressClient client});

/// The name the rig's client reads at each press (null: none known).
String? _name = 'Dana';

_Rig _rig(FakeAsync async, {bool clock = true}) {
  _name = 'Dana';
  final hub = FakeHub(
    elapsed: () => async.elapsed,
    now: () => DateTime(2026, 11, 30, 12).add(async.elapsed),
  );
  if (clock) hub.answerPings(() => _hub0 + async.elapsed.inMilliseconds);
  hub.setGates({_ieee}, from: 'phone-a');
  final client = GatePressClient(
    mgr: hub,
    phoneId: 'phone-a',
    phoneName: () => _name,
    elapsed: () => async.elapsed,
  );
  addTearDown(() {
    client.dispose();
    hub.dispose();
  });
  // The connection's ping is answered before the first tap.
  async.elapse(Duration.zero);
  return (hub: hub, client: client);
}

List<Map<String, Object?>> _presses(FakeHub hub) => [
  for (final (t, b) in hub.published)
    if (t == GateTopics.press(_ieee)) b,
];

/// The Engine answering every press with [answer] (merged with the id).
void _answer(FakeHub hub, Map<String, Object?> answer) {
  hub.onPublish = (topic, body) {
    if (topic != GateTopics.press(_ieee)) return;
    hub.send(GateTopics.result(_ieee), {
      'id': body['id'],
      ...answer,
      'hub': _hub0,
    });
  };
}

void main() {
  test('the phone id is made once and kept', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final id = gatePhoneId(prefs);
    expect(id, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(gatePhoneId(prefs), id);
    expect(prefs.getString(gatePhoneIdKey), id);
  });

  group('the contract (test/fixtures/gate_contract.json)', () {
    test('topics are the Engine\'s', () {
      final topics = _contract['topics']! as Map;
      expect(GateTopics.press('<ieee>'), topics['press']);
      expect(GateTopics.result('<ieee>'), topics['result']);
      expect(GateTopics.ping, topics['ping']);
      expect(GateTopics.pong, topics['pong']);
    });

    test('every why the Engine answers is mapped as agreed', () {
      final why = (_contract['why']! as Map).cast<String, String>();
      for (final e in why.entries) {
        expect(
          gatePressResultOf({'id': 'x', 'why': e.key}, hold: false).name,
          e.value,
          reason: e.key,
        );
      }
      expect(
        gatePressResultOf({'id': 'x', 'why': 'something_new'}, hold: false),
        GatePressResult.missingOnHub,
      );
      expect(
        gatePressResultOf({'id': 'x', 'ok': true}, hold: false),
        GatePressResult.pressed,
      );
      expect(
        gatePressResultOf({'id': 'x', 'ok': true}, hold: true),
        GatePressResult.pressedHold,
      );
    });

    test('a press and a ping carry the agreed fields', () {
      fakeAsync((async) {
        final r = _rig(async);
        final fields = _contract['fields']! as Map;
        expect(
          r.hub.pings.single.keys,
          unorderedEquals(fields['ping']! as List),
        );
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(Duration.zero);
        final press = _presses(r.hub).single;
        expect(press.keys, unorderedEquals(fields['press']! as List));
        expect(_contract['expect'], contains(press['expect']));
      });
    });
  });

  group('who and how (ziggate-history.md §2.1)', () {
    test('the name is read at each press: a rename applies to the next', () {
      fakeAsync((async) {
        final r = _rig(async);
        _answer(r.hub, {'ok': true});
        r.client.press(_gate, hold: false, how: GateHow.widget);
        async.elapse(const Duration(seconds: 4));
        _name = 'Dana S24';
        r.client.press(_gate, hold: true, how: GateHow.nfc);
        async.elapse(const Duration(seconds: 4));
        expect(
          [for (final p in _presses(r.hub)) (p['n'], p['h'])],
          [('Dana', 'widget'), ('Dana S24', 'nfc')],
        );
      });
    });

    test('no name known, no surface word: neither is sent', () {
      fakeAsync((async) {
        final r = _rig(async);
        _name = null;
        r.client.press(_gate, hold: false, how: null);
        async.elapse(Duration.zero);
        final press = _presses(r.hub).single;
        expect(press.containsKey('n'), isFalse);
        expect(press.containsKey('h'), isFalse);
        expect(press.keys, unorderedEquals(['id', 'at', 'expect', 'from']));
      });
    });

    test('a name that can\'t be read: the press goes without one, and the '
        'next press still works', () {
      fakeAsync((async) {
        final hub = FakeHub(elapsed: () => async.elapsed);
        hub.answerPings(() => _hub0 + async.elapsed.inMilliseconds);
        var throws = true;
        final client = GatePressClient(
          mgr: hub,
          phoneId: 'phone-a',
          phoneName: () => throws ? throw StateError('prefs') : 'Dana',
          elapsed: () => async.elapsed,
        );
        addTearDown(() {
          client.dispose();
          hub.dispose();
        });
        async.elapse(Duration.zero);
        _answer(hub, {'ok': true});
        GatePressResult? got;
        client.press(_gate, hold: false, how: GateHow.app).then((v) => got = v);
        async.elapse(const Duration(seconds: 4));
        expect(got, GatePressResult.pressed);
        expect(_presses(hub).single.containsKey('n'), isFalse);
        throws = false;
        client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(const Duration(seconds: 4));
        expect(_presses(hub).last['n'], 'Dana');
      });
    });

    test('every how the app sends is one the contract knows', () {
      expect(
        GateHow.values.map((h) => h.name),
        unorderedEquals(_contract['how']! as List),
      );
    });

    test('a surface\'s word is its how; an unknown one sends none', () {
      for (final h in GateHow.values) {
        expect(gateHowOf(h.name), h);
      }
      expect(gateHowOf(''), isNull);
      expect(gateHowOf('tile'), isNull);
    });
  });

  group('refused without sending', () {
    test('not connected: Can\'t reach home', () {
      fakeAsync((async) {
        final r = _rig(async);
        r.hub.connected = false;
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(Duration.zero);
        expect(got, GatePressResult.unreachable);
        expect(r.hub.published, isEmpty);
      });
    });

    test('away, the hub not on the relay: Can\'t reach home', () {
      fakeAsync((async) {
        final r = _rig(async);
        r.hub.relay = FakeRelayLink(hubOnline: false);
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(Duration.zero);
        expect(got, GatePressResult.unreachable);
        expect(r.hub.published, isEmpty);
        // Not known yet: the press goes.
        r.hub.relay = FakeRelayLink();
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(Duration.zero);
        expect(_presses(r.hub), hasLength(1));
      });
    });

    test('no hub clock after 2 s: Not pressed (nothing sent), never the '
        'phone clock', () {
      fakeAsync((async) {
        final r = _rig(async, clock: false);
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 1999));
        expect(got, isNull);
        expect(r.client.shown(_ieee), GatePressResult.sending);
        async.elapse(const Duration(milliseconds: 1));
        expect(got, GatePressResult.notSent);
        expect(r.hub.published, isEmpty);
      });
    });

    test("the connection lost while waiting for the hub clock: Can't reach "
        'home', () {
      fakeAsync((async) {
        final r = _rig(async, clock: false);
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 500));
        r.hub.drop();
        async.elapse(const Duration(seconds: 2));
        expect(got, GatePressResult.unreachable);
        expect(r.hub.published, isEmpty);
      });
    });

    test('more than 3 s after the tap: too late, nothing sent (C8)', () {
      fakeAsync((async) {
        final r = _rig(async);
        r.hub.noAck.add(GateTopics.result(_ieee));
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 2999));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(got, GatePressResult.late);
        expect(r.hub.published, isEmpty);
        expect(r.hub.pings, hasLength(1), reason: 'no hub clock re-ask');
      });
    });

    test('a tighter deadline: sent within it, or late with nothing sent', () {
      fakeAsync((async) {
        final r = _rig(async);
        _answer(r.hub, {'ok': true});
        r.hub.ackDelay = const Duration(milliseconds: 600);
        GatePressResult? got;
        r.client
            .press(
              _gate,
              hold: false,
              how: GateHow.app,
              deadline: const Duration(milliseconds: 500),
            )
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 500));
        expect(got, GatePressResult.late);
        expect(_presses(r.hub), isEmpty);
        // A deadline already over: refused at once.
        r.client
            .press(
              _gate,
              hold: false,
              how: GateHow.app,
              deadline: Duration.zero,
            )
            .then((v) => got = v);
        async.elapse(Duration.zero);
        expect(got, GatePressResult.late);
        expect(_presses(r.hub), isEmpty);
      });
    });
  });

  test('the payload: hub time, closed for a tap, any for a hold, from', () {
    fakeAsync((async) {
      final r = _rig(async);
      async.elapse(const Duration(seconds: 4));
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(seconds: 8));
      r.client.press(_gate, hold: true, how: GateHow.app);
      async.elapse(Duration.zero);
      final [tap, hold] = _presses(r.hub);
      expect(tap['at'], _hub0 + 4000);
      expect(tap['expect'], 'closed');
      expect(tap['from'], 'phone-a');
      expect(hold['at'], _hub0 + 12000);
      expect(hold['expect'], 'any');
      expect(tap['id'], isNot(hold['id']));
    });
  });

  test('subscribed to the result (SUBACK) before the press goes', () {
    fakeAsync((async) {
      final r = _rig(async);
      r.hub.ackDelay = const Duration(milliseconds: 400);
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(milliseconds: 300));
      expect(r.hub.open, contains(GateTopics.result(_ieee)));
      expect(_presses(r.hub), isEmpty);
      async.elapse(const Duration(milliseconds: 100));
      expect(_presses(r.hub), hasLength(1));
    });
  });

  test('one press per gate at a time, from any surface', () {
    fakeAsync((async) {
      final r = _rig(async);
      final results = <GatePressResult?>[];
      r.client.press(_gate, hold: false, how: GateHow.app).then(results.add);
      // Another tile of the same gate, a moment later.
      r.client.press(_gate, hold: true, how: GateHow.app).then(results.add);
      async.elapse(Duration.zero);
      expect(results, [null]);
      expect(_presses(r.hub), hasLength(1));
    });
  });

  test('each answer, end to end', () {
    fakeAsync((async) {
      final r = _rig(async);
      final cases = <(Map<String, Object?>, bool, GatePressResult)>[
        ({'ok': true}, false, GatePressResult.pressed),
        ({'ok': true}, true, GatePressResult.pressedHold),
        ({'why': 'may_be_open'}, false, GatePressResult.maybeOpen),
        ({'why': 'late'}, false, GatePressResult.late),
        ({'why': 'busy'}, false, GatePressResult.pressedElsewhere),
        ({'why': 'not_pressed'}, false, GatePressResult.noAnswer),
        // Refused before pressing: nothing went out.
        ({'why': 'not_ready'}, false, GatePressResult.notSent),
        ({'why': 'unsupported'}, false, GatePressResult.notSent),
        ({'why': 'stopped'}, false, GatePressResult.engineStopped),
        ({'why': 'blocked'}, false, GatePressResult.missingOnHub),
        ({'why': 'newer'}, true, GatePressResult.missingOnHub),
      ];
      for (final (answer, hold, want) in cases) {
        _answer(r.hub, answer);
        GatePressResult? got;
        r.client
            .press(_gate, hold: hold, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(const Duration(seconds: 2));
        expect(got, want, reason: '$answer');
      }
    });
  });

  test('another phone\'s answer, or one replayed, is not ours', () {
    fakeAsync((async) {
      final r = _rig(async);
      r.hub.onPublish = (topic, body) {
        if (topic != GateTopics.press(_ieee)) return;
        r.hub.send(GateTopics.result(_ieee), {'id': 'other', 'ok': true});
      };
      GatePressResult? got;
      r.client.press(_gate, hold: false, how: GateHow.app).then((v) => got = v);
      async.elapse(const Duration(seconds: 6));
      expect(got, isNull);
      expect(r.client.shown(_ieee), GatePressResult.sending);
    });
  });

  test(
    'waits 7 s for the answer; a late one still replaces Not responding',
    () {
      fakeAsync((async) {
        final r = _rig(async);
        GatePressResult? got;
        r.client
            .press(_gate, hold: false, how: GateHow.app)
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 6999));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(got, GatePressResult.noAnswer);
        expect(r.client.shown(_ieee), GatePressResult.noAnswer);
        final id = _presses(r.hub).single['id'];
        r.hub.send(GateTopics.result(_ieee), {'id': id, 'ok': true, 'hub': 1});
        async.elapse(Duration.zero);
        expect(r.client.shown(_ieee), GatePressResult.pressed);
        // No retry of its own.
        async.elapse(const Duration(seconds: 30));
        expect(_presses(r.hub), hasLength(1));
      });
    },
  );

  test('an answer after Not responding stopped showing is dropped', () {
    fakeAsync((async) {
      final r = _rig(async);
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(seconds: 7 + 10));
      expect(r.client.shown(_ieee), GatePressResult.none);
      final id = _presses(r.hub).single['id'];
      r.hub.send(GateTopics.result(_ieee), {'id': id, 'ok': true});
      async.elapse(Duration.zero);
      expect(r.client.shown(_ieee), GatePressResult.none);
    });
  });

  test('a late answer does not replace a newer press', () {
    fakeAsync((async) {
      final r = _rig(async);
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(seconds: 7));
      final first = _presses(r.hub).single['id'];
      _answer(r.hub, {'why': 'may_be_open'});
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(seconds: 1));
      expect(r.client.shown(_ieee), GatePressResult.maybeOpen);
      r.hub.send(GateTopics.result(_ieee), {'id': first, 'ok': true});
      async.elapse(Duration.zero);
      expect(r.client.shown(_ieee), GatePressResult.maybeOpen);
    });
  });

  test("the answer topic can't be subscribed: Not pressed, nothing sent", () {
    fakeAsync((async) {
      final r = _rig(async);
      r.hub.subscribeFails.add(GateTopics.result(_ieee));
      GatePressResult? got;
      r.client.press(_gate, hold: false, how: GateHow.app).then((v) => got = v);
      async.elapse(Duration.zero);
      expect(got, GatePressResult.notSent);
      expect(_presses(r.hub), isEmpty);
    });
  });

  test('a new connection before sending: Not pressed, nothing sent', () {
    fakeAsync((async) {
      final r = _rig(async);
      r.hub.onSubscribedOn = (_) => r.hub.generation++;
      GatePressResult? got;
      r.client.press(_gate, hold: false, how: GateHow.app).then((v) => got = v);
      async.elapse(Duration.zero);
      expect(got, GatePressResult.notSent);
      expect(_presses(r.hub), isEmpty);
    });
  });

  test('a new connection while waiting ends it as Not responding', () {
    fakeAsync((async) {
      final r = _rig(async);
      GatePressResult? got;
      r.client.press(_gate, hold: false, how: GateHow.app).then((v) => got = v);
      async.elapse(const Duration(seconds: 1));
      expect(got, isNull);
      r.hub.reconnect();
      async.elapse(Duration.zero);
      expect(got, GatePressResult.noAnswer);
      expect(_presses(r.hub), hasLength(1));
    });
  });

  test('late: Too late, and the hub clock is asked again', () {
    fakeAsync((async) {
      final r = _rig(async);
      _answer(r.hub, {'why': 'late'});
      async.elapse(const Duration(seconds: 2));
      final pings = r.hub.pings.length;
      r.client.press(_gate, hold: false, how: GateHow.app);
      async.elapse(const Duration(seconds: 1));
      expect(r.client.shown(_ieee), GatePressResult.late);
      expect(r.hub.pings, hasLength(pings + 1));
      expect(r.hub.hubClock.hubNow(), isNotNull, reason: 'measured again');
      expect(_presses(r.hub), hasLength(1), reason: 'no retry');
    });
  });

  group('what the tile shows', () {
    test('Pressed for the 3 s gap; other results for 10 s', () {
      fakeAsync((async) {
        final r = _rig(async);
        final changes = <String>[];
        r.client.changes.listen(changes.add);
        _answer(r.hub, {'ok': true});
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(Duration.zero);
        expect(r.client.shown(_ieee), GatePressResult.pressed);
        async.elapse(const Duration(milliseconds: 2999));
        expect(r.client.shown(_ieee), GatePressResult.pressed);
        changes.clear();
        async.elapse(const Duration(milliseconds: 1));
        expect(r.client.shown(_ieee), GatePressResult.none);
        expect(changes, [normalizeIeee(_ieee)], reason: 'redrawn');

        _answer(r.hub, {'why': 'busy'});
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(const Duration(milliseconds: 9999));
        expect(r.client.shown(_ieee), GatePressResult.pressedElsewhere);
        async.elapse(const Duration(milliseconds: 1));
        expect(r.client.shown(_ieee), GatePressResult.none);
      });
    });

    test('Engine stopped and Settings missing stay until the report or the '
        'gate copy changes', () {
      fakeAsync((async) {
        final r = _rig(async);
        for (final (why, want) in [
          ('stopped', GatePressResult.engineStopped),
          ('blocked', GatePressResult.missingOnHub),
        ]) {
          _answer(r.hub, {'why': why});
          r.client.press(
            _gate,
            hold: false,
            how: GateHow.app,
            keep: ('3.9.0', 1),
          );
          async.elapse(const Duration(minutes: 5));
          expect(r.client.shown(_ieee, keep: ('3.9.0', 1)), want);
          expect(
            r.client.shown(_ieee, keep: ('3.9.1', 1)),
            GatePressResult.none,
          );
          expect(
            r.client.shown(_ieee, keep: ('3.9.0', 2)),
            GatePressResult.none,
          );
        }
      });
    });
  });

  group('the run: the line on the button (gate-polish.md §2)', () {
    test("a tap's or a hold's ok: its run for the 3 s of Pressed, on the "
        "client's clock; none after, none for a failure", () {
      fakeAsync((async) {
        final r = _rig(async);
        for (final hold in [false, true]) {
          _answer(r.hub, {'ok': true});
          r.client.press(_gate, hold: hold, how: GateHow.app);
          async.elapse(Duration.zero);
          final run = r.client.run(_ieee)!;
          expect(run.late, isFalse);
          expect(run.at, r.client.record(_ieee)!.at);
          expect(run.now() - run.at, Duration.zero);
          async.elapse(const Duration(milliseconds: 400));
          expect(run.now() - run.at, const Duration(milliseconds: 400));
          expect(r.client.now(), run.now());
          async.elapse(const Duration(milliseconds: 2599));
          expect(r.client.run(_ieee), isNotNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(r.client.run(_ieee), isNull, reason: 'Pressed went');
        }
        for (final why in ['busy', 'may_be_open', 'not_pressed', 'stopped']) {
          _answer(r.hub, {'why': why});
          r.client.press(_gate, hold: false, how: GateHow.app);
          async.elapse(Duration.zero);
          expect(r.client.run(_ieee), isNull, reason: why);
          async.elapse(const Duration(seconds: 11));
        }
      });
    });

    test('a press on its way has no run', () {
      fakeAsync((async) {
        final r = _rig(async);
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(Duration.zero);
        expect(r.client.shown(_ieee), GatePressResult.sending);
        expect(r.client.run(_ieee), isNull);
      });
    });

    test('an ok after "no answer" makes a late run, from its arrival', () {
      fakeAsync((async) {
        final r = _rig(async);
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(const Duration(seconds: 7));
        expect(r.client.shown(_ieee), GatePressResult.noAnswer);
        expect(r.client.run(_ieee), isNull);
        async.elapse(const Duration(seconds: 2));
        final id = _presses(r.hub).single['id'];
        r.hub.send(GateTopics.result(_ieee), {'id': id, 'ok': true, 'hub': 1});
        async.elapse(Duration.zero);
        final run = r.client.run(_ieee)!;
        expect(run.late, isTrue);
        expect(run.at, const Duration(seconds: 9));
        expect(r.client.record(_ieee)!.late, isTrue);
        // The next press's ok is on time again.
        async.elapse(const Duration(seconds: 3));
        _answer(r.hub, {'ok': true});
        r.client.press(_gate, hold: false, how: GateHow.app);
        async.elapse(Duration.zero);
        expect(r.client.run(_ieee)!.late, isFalse);
      });
    });
  });
}
