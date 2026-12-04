import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_phone.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/shortcuts/shortcut_gates.dart';
import 'package:zigdash/shortcuts/shortcut_store.dart';
import 'package:zigdash/shortcuts/shortcut_usage.dart';

import '../features/gates/fake_hub.dart';

const _gate = '0x00124b0012345678';
const _lamp = '0x00124b00aaaaaaaa';
const _hub0 = 1764504000000;

Map<String, Object?> _copy({
  String input = 'open',
  String? endpoint = 'l2',
  bool sensor = true,
  bool removed = false,
  int rev = 1,
}) => removed
    ? {'v': 1, 'rev': rev, 'removed': true}
    : {
        'v': 1,
        'rev': rev,
        'name': 'Gate',
        'input': input,
        'kind': 'relay',
        'endpoint': ?endpoint,
        if (sensor)
          'sensor': {'ieee': '0x2', 'property': 'contact', 'closedValue': true},
      };

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

typedef _Rig = ({FakeHub hub, ShortcutGates gates});

/// A Home with one gate (on l2 of a 2-gang relay, with a sensor) whose
/// Engine answers every press with [answer]; [engine] is the Engine's
/// saved gate verdict.
_Rig _rig(
  FakeAsync async,
  SharedPreferences prefs, {
  Map<String, Object?> copy = const {},
  Map<String, Object?>? answer = const {'ok': true},
  bool engine = true,
}) {
  final hub = FakeHub(
    elapsed: () => async.elapsed,
    now: () => DateTime(2026, 11, 30, 12).add(async.elapsed),
  );
  hub.answerPings(() => _hub0 + async.elapsed.inMilliseconds);
  hub.retained[GateTopics.gate(_gate)] = jsonEncode(
    copy.isEmpty ? _copy() : copy,
  );
  if (engine) unawaited(saveGateEngine(prefs, 'c1', true));
  if (answer != null) {
    hub.onPublish = (topic, body) {
      if (topic != GateTopics.press(_gate)) return;
      hub.send(GateTopics.result(_gate), {
        'id': body['id'],
        ...answer,
        'hub': _hub0,
      });
    };
  }
  final gates = ShortcutGates.open(
    prefs: prefs,
    connectionId: 'c1',
    mgr: hub,
    now: () => DateTime(2026, 11, 30, 12).add(async.elapsed),
  );
  // Not awaited: its timers belong to the fake clock.
  addTearDown(() {
    unawaited(gates.dispose());
    hub.dispose();
  });
  async.elapse(Duration.zero);
  return (hub: hub, gates: gates);
}

Future<Map<String, Object?>?> _tap(
  ShortcutGates gates, {
  String ieee = _gate,
  Map<String, Object?>? command,
  String? toggleKey = 'state_l2',
  bool picked = false,
  Future<bool> Function()? reach,
  Duration Function()? sinceTap,
  String from = 'qs',
}) => gates.toggle(
  ieee: ieee,
  command: command,
  toggleKey: toggleKey,
  pickedAsGate: picked,
  reach: reach ?? () async => true,
  from: from,
  cold: false,
  sinceTap: sinceTap,
);

List<Map<String, Object?>> _presses(FakeHub hub) => [
  for (final (t, b) in hub.published)
    if (t == GateTopics.press(_gate)) b,
];

/// Runs [tap] to its end inside [async].
Map<String, Object?>? _run(
  FakeAsync async,
  Future<Map<String, Object?>?> tap, {
  Duration upTo = const Duration(seconds: 12),
}) {
  Map<String, Object?>? got;
  var done = false;
  tap.then((v) {
    got = v;
    done = true;
  });
  async.elapse(upTo);
  expect(done, isTrue, reason: 'the tap ended');
  return got;
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group("the Engine's saved verdict (§2)", () {
    test('saved true: the gate is pressed', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_pressed'});
        expect(_presses(r.hub), hasLength(1));
      });
    });

    test('never heard: presses off, nothing sent', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, engine: false);
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_off'});
        expect(r.hub.published, isEmpty);
      });
    });
  });

  test('one press, expecting closed, from this phone', () {
    fakeAsync((async) {
      final r = _rig(async, prefs);
      _run(async, _tap(r.gates));
      final [press] = _presses(r.hub);
      expect(press['expect'], 'closed');
      expect(press['from'], gatePhoneId(prefs));
      expect(press['at'], isA<int>());
    });
  });

  test('the id read at each tap: one the app renewed since this engine '
      'opened (a restored phone) is the one sent', () {
    fakeAsync((async) {
      unawaited(prefs.setString(gatePhoneIdKey, 'aaaaaaaaaaaaaaaa'));
      final r = _rig(async, prefs);
      _run(async, _tap(r.gates));
      expect(_presses(r.hub).last['from'], 'aaaaaaaaaaaaaaaa');
      // The app's start renews it (install_binding.dart).
      unawaited(prefs.setString(gatePhoneIdKey, 'bbbbbbbbbbbbbbbb'));
      async.elapse(const Duration(seconds: 5));
      _run(async, _tap(r.gates));
      expect(_presses(r.hub).last['from'], 'bbbbbbbbbbbbbbbb');
    });
  });

  group('who and how: n and h on every surface (ziggate-history.md §2.1)', () {
    for (final from in ['widget', 'qs', 'nfc', 'controls']) {
      test(from, () {
        fakeAsync((async) {
          final r = _rig(async, prefs);
          unawaited(prefs.setString(gatePhoneModelKey, 'Pixel 8'));
          _run(async, _tap(r.gates, from: from));
          final [press] = _presses(r.hub);
          expect((press['n'], press['h']), ('Pixel 8', from));
        });
      });
    }

    test('the name typed in Settings, read again at each tap', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        unawaited(prefs.setString(gatePhoneModelKey, 'Pixel 8'));
        unawaited(prefs.setString(gatePhoneNameKey, 'Dana'));
        _run(async, _tap(r.gates, from: 'widget'));
        expect(_presses(r.hub).single['n'], 'Dana');
      });
    });

    test('a surface with no word (an older native side): no h', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        _run(async, _tap(r.gates, from: ''));
        final [press] = _presses(r.hub);
        expect(press.containsKey('h'), isFalse);
        expect(press.containsKey('n'), isFalse, reason: 'no model read yet');
      });
    });
  });

  group('the deadline (§3)', () {
    test('7.5 s after the tap: too late, nothing sent', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        r.hub.noAck.add(GateTopics.result(_gate));
        final t0 = async.elapsed;
        final got = _run(
          async,
          _tap(
            r.gates,
            sinceTap: () =>
                const Duration(milliseconds: 7500) + (async.elapsed - t0),
          ),
        );
        expect(got, {'outcome': 'gate_late'});
        expect(_presses(r.hub), isEmpty);
      });
    });

    test('8 s − the time since the tap, when that is under 3 s', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        // The list is known before the tap, so only the SUBACK waits.
        _run(async, _tap(r.gates, ieee: _lamp, toggleKey: 'state'));
        r.hub.noAck.add(GateTopics.result(_gate));
        Map<String, Object?>? got;
        final t0 = async.elapsed;
        _tap(
          r.gates,
          sinceTap: () => const Duration(seconds: 6) + (async.elapsed - t0),
        ).then((v) => got = v);
        async.elapse(const Duration(milliseconds: 1990));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 20));
        expect(got, {'outcome': 'gate_late'});
        expect(_presses(r.hub), isEmpty);
      });
    });

    test('no time from the surface: 3 s from the press', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        _run(async, _tap(r.gates, ieee: _lamp, toggleKey: 'state'));
        r.hub.noAck.add(GateTopics.result(_gate));
        Map<String, Object?>? got;
        _tap(r.gates).then((v) => got = v);
        async.elapse(const Duration(milliseconds: 2990));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 20));
        expect(got, {'outcome': 'gate_late'});
      });
    });
  });

  test('the gate list and the press answers subscribe while reach waits', () {
    fakeAsync((async) {
      // Known as a gate on this phone from an earlier tap or the app.
      unawaited(
        prefs.setString(
          homeGatesKey('c1'),
          (HomeGates()..apply(GateTopics.gate(_gate), jsonEncode(_copy())))
              .encode(),
        ),
      );
      final r = _rig(async, prefs);
      final reached = Completer<bool>();
      Map<String, Object?>? got;
      _tap(r.gates, reach: () => reached.future).then((v) => got = v);
      async.elapse(Duration.zero);
      expect(r.hub.refs[GateTopics.gatesFilter], greaterThan(0));
      expect(r.hub.refs[GateTopics.result(_gate)], greaterThan(0));
      expect(got, isNull);
      reached.complete(true);
      async.elapse(const Duration(seconds: 5));
      expect(got, {'outcome': 'gate_pressed'});
    });
  });

  test('unreachable: nothing pressed', () {
    fakeAsync((async) {
      final r = _rig(async, prefs);
      expect(_run(async, _tap(r.gates, reach: () async => false)), {
        'outcome': 'unreachable',
      });
      expect(r.hub.published, isEmpty);
    });
  });

  group('what may press (§3)', () {
    test('an explicit command to another gang is refused', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        expect(_run(async, _tap(r.gates, command: {'state_l1': 'ON'})), {
          'outcome': 'gate_refused',
        });
        expect(r.hub.published, isEmpty);
      });
    });

    test('a garden light on l1 of a gate-on-l2 relay is refused, also on '
        'the second tap after the engine marked the device', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        expect(_run(async, _tap(r.gates, toggleKey: 'state_l1')), {
          'outcome': 'gate_refused',
        });
        expect(prefs.getString(shortcutGateKey('c1', _gate)), 'state_l2');
        expect(_run(async, _tap(r.gates, toggleKey: 'state_l1')), {
          'outcome': 'gate_refused',
        });
        expect(r.hub.published, isEmpty);
      });
    });

    test('picked as the gate: the gate on l2 is pressed', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        expect(
          _run(async, _tap(r.gates, toggleKey: 'state_l1', picked: true)),
          {'outcome': 'gate_pressed'},
        );
        expect(_presses(r.hub), hasLength(1));
      });
    });

    test('the engine marks the device as a gate, never as picked', () {
      fakeAsync((async) {
        final tile = encodeTileAssignment(
          connectionId: 'c1',
          ieee: _gate,
          name: 'Garden',
        );
        unawaited(prefs.setString(shortcutTileKey(1), tile));
        final r = _rig(async, prefs);
        _run(async, _tap(r.gates, toggleKey: 'state_l1'));
        expect(prefs.getString(shortcutGateKey('c1', _gate)), 'state_l2');
        expect(prefs.getString(shortcutTileKey(1)), tile);
        expect(
          prefs.getKeys().where(
            (k) => (prefs.get(k)?.toString() ?? '').contains('pickedAsGate'),
          ),
          isEmpty,
        );
      });
    });

    test('picked as the gate, then unmarked: a plain switch again', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, copy: _copy(removed: true, rev: 2));
        expect(
          _run(async, _tap(r.gates, toggleKey: 'state_l1', picked: true)),
          isNull,
        );
        expect(r.hub.published, isEmpty);
      });
    });

    test('a step-by-step gate with no sensor: refused from the cache, no '
        'round trip', () {
      fakeAsync((async) {
        final copy = _copy(input: 'step', sensor: false);
        unawaited(
          prefs.setString(
            homeGatesKey('c1'),
            (HomeGates()..apply(GateTopics.gate(_gate), jsonEncode(copy)))
                .encode(),
          ),
        );
        final r = _rig(async, prefs, copy: copy);
        var reached = false;
        expect(
          _run(
            async,
            _tap(
              r.gates,
              picked: true,
              reach: () async {
                reached = true;
                return true;
              },
            ),
          ),
          {'outcome': 'gate_refused'},
        );
        expect(reached, isFalse);
        expect(r.hub.published, isEmpty);
      });
    });

    test('… and from the hub\'s list when this phone had none', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, copy: _copy(input: 'step', sensor: false));
        expect(_run(async, _tap(r.gates, picked: true)), {
          'outcome': 'gate_refused',
        });
        expect(
          prefs.getString(shortcutGateKey('c1', _gate)),
          shortcutGateAppOnly,
        );
        expect(r.hub.published, isEmpty);
      });
    });

    test('an OPEN input left unconfirmed in the app since the last tap: '
        'step-by-step here, refused', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, copy: _copy(sensor: false));
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_pressed'});
        unawaited(setGateOpenUnconfirmed(prefs, 'c1', _gate, 1));
        async.elapse(Duration.zero);
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_refused'});
        expect(_presses(r.hub), hasLength(1));
        expect(
          prefs.getString(shortcutGateKey('c1', _gate)),
          shortcutGateAppOnly,
        );
      });
    });

    test('off, level, cover and position stay refused', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        for (final c in <Map<String, Object?>>[
          {'state_l2': 'OFF'},
          {'brightness': 200},
          {'state': 'OPEN'},
          {'position': 50},
        ]) {
          expect(_run(async, _tap(r.gates, command: c)), {
            'outcome': 'gate_refused',
          }, reason: '$c');
        }
        expect(r.hub.published, isEmpty);
      });
    });

    test('a scene still leaves the gate out', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        r.hub.retained['zigbee2mqtt/bridge/devices'] = jsonEncode([
          {'friendly_name': 'Gate', 'ieee_address': _gate, 'type': 'Router'},
          {'friendly_name': 'Lamp', 'ieee_address': _lamp, 'type': 'Router'},
        ]);
        r.hub.retained['zigbee2mqtt/bridge/groups'] = jsonEncode([]);
        List<SceneAction>? kept;
        r.gates.guard.then(
          (g) => g
              .sceneActions(const [
                SceneAction(
                  setTopic: 'zigbee2mqtt/Gate/set',
                  payload: '{"state_l2":"ON"}',
                ),
                SceneAction(
                  setTopic: 'zigbee2mqtt/Lamp/set',
                  payload: '{"state":"ON"}',
                ),
              ], base: 'zigbee2mqtt')
              .then((v) => kept = v),
        );
        async.elapse(const Duration(seconds: 5));
        expect([for (final a in kept!) a.setTopic], ['zigbee2mqtt/Lamp/set']);
      });
    });

    test('a plain switch is left to the caller', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        expect(_run(async, _tap(r.gates, ieee: _lamp, toggleKey: 'state')), isNull);
        expect(r.hub.published, isEmpty);
        expect(prefs.getString(shortcutGateKey('c1', _lamp)), isNull);
      });
    });
  });

  group('outcomes (§4)', () {
    test('every press result has its outcome', () {
      expect({
        for (final r in [...GatePressResult.values, null])
          r?.name: gateShortcutOutcome(r),
      }, {
        'none': 'gate_no_answer',
        'pressed': 'gate_pressed',
        'pressedHold': 'gate_pressed',
        'maybeOpen': 'gate_refused',
        'late': 'gate_late',
        'unreachable': 'unreachable',
        'noAnswer': 'gate_no_answer',
        'notSent': 'gate_late',
        'pressedElsewhere': 'gate_elsewhere',
        'sending': 'gate_busy',
        'engineStopped': 'gate_off',
        'missingOnHub': 'gate_off',
        'unconfirmed': 'gate_no_answer',
        'outOfService': 'gate_off',
        null: 'gate_busy',
      });
    });

    for (final (why, outcome) in [
      ('may_be_open', 'gate_refused'),
      ('busy', 'gate_elsewhere'),
      ('not_pressed', 'gate_no_answer'),
      ('stopped', 'gate_off'),
      ('blocked', 'gate_off'),
    ]) {
      test('the hub says $why: $outcome', () {
        fakeAsync((async) {
          final r = _rig(async, prefs, answer: {'ok': false, 'why': why});
          expect(_run(async, _tap(r.gates)), {'outcome': outcome});
        });
      });
    }

    test('no answer within the wait: gate_no_answer', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, answer: null);
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_no_answer'});
      });
    });

    test('a second tap while the first is on its way: gate_busy', () {
      fakeAsync((async) {
        final r = _rig(async, prefs, answer: null);
        final first = _tap(r.gates);
        async.elapse(const Duration(seconds: 1));
        expect(_run(async, _tap(r.gates)), {'outcome': 'gate_busy'});
        expect(_run(async, first), {'outcome': 'gate_no_answer'});
        expect(_presses(r.hub), hasLength(1));
      });
    });
  });

  group('the gate_press event (§7)', () {
    test('the time in ranges', () {
      expect(
        [0, 999, 1000, 2500, 3000, 5999, 6000, 8000, 8001]
            .map((ms) => gatePressTime(Duration(milliseconds: ms))),
        ['<1s', '<1s', '1-2s', '2-3s', '3-6s', '3-6s', '6-8s', '6-8s', '>8s'],
      );
    });

    test('each press under its own key, sent at the next start and removed',
        () async {
      late Map<String, Object?> kept;
      fakeAsync((async) {
        final r = _rig(async, prefs);
        _run(async, _tap(r.gates));
        // A refusal before any press is no press.
        _run(async, _tap(r.gates, command: {'state_l2': 'OFF'}));
        final keys = gatePressEventKeys(prefs);
        expect(keys, hasLength(1));
        kept = jsonDecode(prefs.getString(keys.single)!) as Map<String, Object?>;
      });
      expect(kept, {
        'from': 'qs',
        'cold': false,
        'ms': '<1s',
        'result': 'ok',
      });
      final sink = _Sink();
      await reportGatePresses(prefs, Analytics(sink, enabled: true));
      final [(name, props)] = sink.sent;
      expect(name, 'gate_press');
      expect(props, {
        'from': 'qs',
        'cold': 'false',
        'ms': '<1s',
        'result': 'ok',
      });
      expect(gatePressEventKeys(prefs), isEmpty);
    });

    test('at most 50 kept, the oldest dropped', () {
      fakeAsync((async) {
        final r = _rig(async, prefs);
        for (var i = 0; i < 52; i++) {
          _run(async, _tap(r.gates), upTo: const Duration(seconds: 4));
        }
        final keys = gatePressEventKeys(prefs);
        expect(keys, hasLength(gatePressEventsKept));
      });
    });
  });
}
