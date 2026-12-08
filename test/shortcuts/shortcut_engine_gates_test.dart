import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/shortcuts/shortcut_engine.dart';

import '../features/gates/fake_hub.dart';

const _relay = '0x00124b0012345678';
const _hub0 = 1764504000000;

/// Reached at once, as a connected broker is.
class _Hub extends FakeHub {
  _Hub({super.elapsed, super.now});

  @override
  Future<bool> ensureConnected({
    Duration timeout = const Duration(seconds: 8),
    Duration? maxSilence,
  }) async => connected;
}

/// A 2-gang relay: "Garden" on l1 first, then l2.
const _twoGang = [
  {
    'type': 'switch',
    'endpoint': 'l1',
    'features': [
      {
        'type': 'binary',
        'name': 'state',
        'property': 'state_l1',
        'endpoint': 'l1',
        'value_on': 'ON',
        'value_off': 'OFF',
        'access': 7,
      },
    ],
  },
  {
    'type': 'switch',
    'endpoint': 'l2',
    'features': [
      {
        'type': 'binary',
        'name': 'state',
        'property': 'state_l2',
        'endpoint': 'l2',
        'value_on': 'ON',
        'value_off': 'OFF',
        'access': 7,
      },
    ],
  },
];

typedef _Rig = ({_Hub hub, ShortcutEngine engine});

/// The Home "c1" with the 2-gang relay on a dashboard, whose Engine
/// presses gates.
Future<AppDatabase> _home(SharedPreferences prefs) async {
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  final t = DateTime(2026, 12, 1);
  await db
      .into(db.connections)
      .insert(
        ConnectionsCompanion.insert(
          id: 'c1',
          name: 'Home',
          host: 'h',
          port: 1883,
          protocol: MqttProtocol.tcp,
          createdAt: t,
          updatedAt: t,
        ),
      );
  await db
      .into(db.dashboards)
      .insert(
        DashboardsCompanion.insert(
          id: 'd1',
          connectionId: 'c1',
          name: 'Main',
          colorSeed: 0,
          iconCodepoint: 0,
          createdAt: t,
          updatedAt: t,
        ),
      );
  await db
      .into(db.panels)
      .insert(
        PanelsCompanion.insert(
          id: 'p1',
          dashboardId: 'd1',
          name: 'Garden',
          type: PanelType.device,
          topic: 'Garden',
          width: PanelWidth.wide,
          config: DeviceTileConfig(
            profile: classifyExposes(_twoGang),
          ).encode(),
          createdAt: t,
          updatedAt: t,
          deviceIeee: const Value(_relay),
        ),
      );
  await saveGateEngine(prefs, 'c1', true);
  return db;
}

/// The hub's copy of the relay's gate is [copy] (null: not a gate); the
/// Engine answers every press.
_Rig _rig(AppDatabase db, FakeAsync async, Map<String, Object?>? copy) {
  final hub = _Hub(
    elapsed: () => async.elapsed,
    now: () => DateTime(2026, 12, 1, 12).add(async.elapsed),
  );
  hub.answerPings(() => _hub0 + async.elapsed.inMilliseconds);
  if (copy != null) hub.retained[GateTopics.gate(_relay)] = jsonEncode(copy);
  hub.onPublish = (topic, body) {
    if (topic != GateTopics.press(_relay)) return;
    hub.send(GateTopics.result(_relay), {
      'id': body['id'],
      'ok': true,
      'hub': _hub0,
    });
  };
  final engine = ShortcutEngine(
    database: Future.value(db),
    manager: (_) async => hub,
  );
  return (hub: hub, engine: engine);
}

Map<String, Object?> _gate(String endpoint) => {
  'v': 1,
  'rev': 1,
  'name': 'Gate',
  'input': 'open',
  'kind': 'relay',
  'endpoint': endpoint,
  'sensor': {'ieee': '0x2', 'property': 'contact', 'closedValue': true},
};

List<Map<String, Object?>> _presses(FakeHub hub) => [
  for (final (t, b) in hub.published)
    if (t == GateTopics.press(_relay)) b,
];

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// Runs [body] on the fake clock, the database set up on the real one.
  Future<void> run(
    Map<String, Object?>? copy,
    void Function(FakeAsync async, _Rig r) body,
  ) async {
    final db = await _home(prefs);
    fakeAsync((async) => body(async, _rig(db, async, copy)));
  }

  Map<String, Object?>? ended(FakeAsync async, Future<Map<String, Object?>> f) {
    Map<String, Object?>? got;
    f.then((v) => got = v);
    async.elapse(const Duration(seconds: 15));
    return got;
  }

  group('Device Controls (never picked as a gate)', () {
    test("a garden light on l1 of a relay whose gate is on l2: refused, "
        "also the second time; nothing sent", () async {
      await run(_gate('l2'), (async, r) {
        for (var i = 0; i < 2; i++) {
          expect(
            ended(async, r.engine.control('c1', _relay, on: true)),
            containsPair('outcome', 'gate_refused'),
          );
        }
        expect(r.hub.published, isEmpty);
      });
    });

    test('a gate on the first switch: pressed', () async {
      await run(_gate('l1'), (async, r) {
        expect(
          ended(async, r.engine.control('c1', _relay, on: true)),
          containsPair('outcome', 'gate_pressed'),
        );
        final [press] = _presses(r.hub);
        expect(press['expect'], 'closed');
      });
    });

    test('off is refused, never a press', () async {
      await run(_gate('l1'), (async, r) {
        expect(
          ended(async, r.engine.control('c1', _relay, on: false)),
          containsPair('outcome', 'gate_refused'),
        );
        expect(r.hub.published, isEmpty);
      });
    });

    test('no longer a gate: "on" switches it on, never a toggle', () async {
      await run({'v': 1, 'rev': 2, 'removed': true}, (async, r) {
        ended(async, r.engine.control('c1', _relay, on: true));
        final [(topic, body)] = r.hub.published;
        expect(topic, 'Garden');
        expect(body, {'state_l1': 'ON'});
      });
    });
  });

  group('the time since the tap, end to end (sinceTapMs)', () {
    test('7.5 s at the call: too late, nothing sent', () async {
      await run(_gate('l2'), (async, r) {
        r.hub.noAck.add(GateTopics.result(_relay));
        expect(
          ended(
            async,
            r.engine.toggle(
              'c1',
              _relay,
              pickedAsGate: true,
              sinceTapMs: 7500,
              from: 'qs',
            ),
          ),
          {'outcome': 'gate_late'},
        );
        expect(_presses(r.hub), isEmpty);
      });
    });

    test('6 s at the call: the press waits 2 s at most', () async {
      await run(_gate('l2'), (async, r) {
        // A first tap reads the hub's list.
        ended(async, r.engine.control('c1', _relay, on: false));
        r.hub.noAck.add(GateTopics.result(_relay));
        Map<String, Object?>? got;
        r.engine
            .toggle(
              'c1',
              _relay,
              pickedAsGate: true,
              sinceTapMs: 6000,
              from: 'qs',
            )
            .then((v) => got = v);
        async.elapse(const Duration(milliseconds: 1900));
        expect(got, isNull);
        async.elapse(const Duration(milliseconds: 200));
        expect(got, {'outcome': 'gate_late'});
      });
    });

    test('none from the surface: pressed', () async {
      await run(_gate('l2'), (async, r) {
        expect(
          ended(
            async,
            r.engine.toggle('c1', _relay, pickedAsGate: true, from: 'qs'),
          ),
          {'outcome': 'gate_pressed'},
        );
      });
    });
  });

  test('a second tap while the press is on its way: gate_busy', () async {
    await run(_gate('l2'), (async, r) {
      r.hub.onPublish = null; // the Engine doesn't answer
      final first = r.engine.toggle('c1', _relay, pickedAsGate: true);
      async.elapse(const Duration(seconds: 1));
      expect(
        ended(async, r.engine.toggle('c1', _relay, pickedAsGate: true)),
        {'outcome': 'gate_busy'},
      );
      expect(ended(async, first), {'outcome': 'gate_no_answer'});
      expect(_presses(r.hub), hasLength(1));
    });
  });
}
