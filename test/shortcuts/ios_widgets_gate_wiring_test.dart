// The iOS widgets follow the gate list as the app really wires it: the
// follower, syncShortcutGates and a share on every gateListChanged bump
// (written by the independent review of the iOS 3.12.1 merge).
import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart' show MqttRxMessage;
import 'package:zigdash/shortcuts/ios_widgets.dart';
import 'package:zigdash/shortcuts/shortcut_store.dart';

final _lamp = classifyExposes([
  {
    'type': 'light',
    'features': [
      {'type': 'binary', 'name': 'state', 'property': 'state', 'value_on': 'ON', 'value_off': 'OFF', 'value_toggle': 'TOGGLE', 'access': 7},
    ]
  }
]);

MqttRxMessage msg(Object payload) => MqttRxMessage(
      topic: 'zigdash/gates/0xgate',
      payload: payload is String ? payload : jsonEncode(payload),
      receivedAt: DateTime(2026, 12, 8),
      connectionGeneration: 1,
    );
final gate = {'v': 1, 'rev': 1, 'name': 'Gate', 'input': 'step'};
final gone = {'v': 1, 'rev': 2, 'removed': true};

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  final t = DateTime(2026, 12, 8);
  late List<List<Object?>> shares;
  late int bumps;
  final pending = <Future<void>>[];
  late StreamController<MqttRxMessage> input;
  late HomeGatesFollower f;
  StreamSubscription<Object?>? sub;

  Future<List<Object?>> offered() async => [for (final d in (await iosWidgetDevices(db, prefs)).devices) d['ieee']];
  void share() {
    bumps++;
    pending.add(offered().then(shares.add));
  }

  Future<void> drain() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await f.saved;
      await Future.wait(pending.toList());
    }
  }

  Future<void> start(HomeGates initial) async {
    input = StreamController<MqttRxMessage>();
    f = HomeGatesFollower(
        prefs: prefs, connectionId: 'home', initial: initial, messages: input.stream,
        quiet: const Duration(milliseconds: 100), cap: const Duration(seconds: 1));
    // gates_providers.dart: guard.watch() emits at once, then on each change.
    Future<void> sync(HomeGates g) async {
      await releaseGateHolds(prefs, 'home', g);
      await syncShortcutGates(prefs, 'home', g, gatesOpenUnconfirmed(prefs, 'home'));
    }
    unawaited(sync(f.gates));
    sub = f.changes.listen((g) => unawaited(sync(g)));
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
    await db.into(db.connections).insert(ConnectionsCompanion.insert(
        id: 'home', name: 'Home', host: 'h', port: 1883, protocol: MqttProtocol.tcp, createdAt: t, updatedAt: t));
    await db.into(db.dashboards).insert(DashboardsCompanion.insert(
        id: 'd', connectionId: 'home', name: 'Main', colorSeed: 0, iconCodepoint: 0, createdAt: t, updatedAt: t));
    for (final (id, ieee) in [('p1', '0xlamp'), ('p2', '0xgate')]) {
      await db.into(db.panels).insert(PanelsCompanion.insert(
          id: id, dashboardId: 'd', name: id, type: PanelType.device, topic: id, width: PanelWidth.wide,
          config: DeviceTileConfig(profile: _lamp).encode(), createdAt: t, updatedAt: t, deviceIeee: Value(ieee)));
    }
    shares = [];
    bumps = 0;
    pending.clear();
    gateListChanged.addListener(share);
  });
  tearDown(() async {
    gateListChanged.removeListener(share);
    await sub?.cancel();
    await f.dispose();
    await db.close();
  });

  test('gate arrives before settle: never offered; unmarked before next settle: back', () async {
    await start(HomeGates());
    input.add(msg(gate));
    await drain();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await drain();
    expect(shares, isNotEmpty);
    for (final s in shares) {
      expect(s, ['0xlamp']);
    }
    final before = bumps;
    // Republished unchanged copies: no extra shares.
    for (var i = 0; i < 5; i++) {
      input.add(msg(gate));
    }
    await drain();
    expect(bumps, before);
    // After settle: tombstone.
    input.add(msg(gone));
    await drain();
    expect(shares.last, ['0xlamp', '0xgate']);
    expect(await offered(), ['0xlamp', '0xgate']);
  });

  test('gate arrives after settle: every later share leaves it out', () async {
    await start(HomeGates());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await drain();
    expect(shares.last, ['0xlamp', '0xgate']);
    final n = shares.length;
    input.add(msg(gate));
    await drain();
    expect(shares.length, greaterThan(n));
    for (final s in shares.sublist(n)) {
      expect(s, ['0xlamp']);
    }
  });

  test('tombstone before settle (cached gate): back after settle', () async {
    final cached = HomeGates({'g': const GateEntry(ieee: '0xgate', status: GateStatus.unknownVersion)});
    await prefs.setString(homeGatesKey('home'), cached.encode());
    await start(await readHomeGates(prefs, 'home'));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(await offered(), ['0xlamp']);
    input.add(msg(gone));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await drain();
    expect(shares.last, ['0xlamp', '0xgate']);
  });

  test('suspect cache: nothing until confirm, then all', () async {
    await prefs.setString(homeGatesKey('home'), 'not json');
    await start(await readHomeGates(prefs, 'home'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await drain();
    expect(await offered(), isEmpty);
    await f.confirm();
    await drain();
    expect(shares.last, ['0xlamp', '0xgate']);
  });
}
