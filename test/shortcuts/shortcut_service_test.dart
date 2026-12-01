import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/daos/shortcut_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/database/tables/shortcuts.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/ziggate_setting.dart' show zigGateViewKey, zigGateViewWaitingKey;
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/shortcuts/shortcut_service.dart';
import 'package:zigdash/shortcuts/shortcut_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SharedPreferences prefs;
  late ShortcutService service;
  final t = DateTime(2026, 10, 10);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
    await db.into(db.connections).insert(ConnectionsCompanion.insert(
        id: 'home', name: 'Home', host: 'h', port: 1883,
        protocol: MqttProtocol.tcp, createdAt: t, updatedAt: t));
    service = ShortcutService(db, prefs, now: () => t);
  });
  tearDown(() => db.close());

  test('slots fill in order and a device keeps its slot', () async {
    expect(await service.freeTileSlot(), 1);
    await service.assignTile(1, connectionId: 'home', ieee: '0x1', name: 'Lamp');
    await service.assignTile(2, connectionId: 'home', ieee: '0x2', name: 'Plug');
    expect(await service.freeTileSlot(), 3);
    expect(await service.tileSlotOf('home', '0x2'), 2);
    expect(await service.tileSlotOf('home', '0x9'), isNull);
    for (var s = 3; s <= shortcutTileSlots; s++) {
      await service.assignTile(s, connectionId: 'home', ieee: '0x$s', name: 'D$s');
    }
    expect(await service.freeTileSlot(), isNull);
  });

  test('assigning writes what the native tile reads; clearing removes it',
      () async {
    await service.assignTile(2, connectionId: 'home', ieee: '0x2', name: 'Plug');
    expect(jsonDecode(prefs.getString(shortcutTileKey(2))!),
        {'connectionId': 'home', 'ieee': '0x2', 'name': 'Plug'});
    // Replacing a slot keeps one row.
    await service.assignTile(2, connectionId: 'home', ieee: '0x3', name: 'Lamp');
    expect(await db.select(db.shortcuts).get(), hasLength(1));
    await service.clearTile(2);
    expect(prefs.getString(shortcutTileKey(2)), isNull);
    expect(await db.select(db.shortcuts).get(), isEmpty);
  });

  test('the native words come in the app language', () async {
    await service.writeStrings(lookupAppLocalizations(const Locale('en')));
    final words = jsonDecode(prefs.getString(shortcutStringsKey)!) as Map;
    expect(words.keys, containsAll(
        ['working', 'cantReach', 'notConfirmed', 'removed', 'chooseDevice']));
    // The gate words (C8).
    expect(words['gatePressed'], 'Pressed');
    expect(words['gatePressAgain'], 'Press again');
    expect(words['gateJustPressed'], 'Just pressed');
    expect(words['gateNoAnswer'], 'Not responding');
    expect(words['appOnly'], 'App only');
    expect(words['cantReach'], "Can't reach home");
  });

  test('outside Android, adding a tile reports unsupported', () async {
    expect(await service.requestAddTile(1, 'Plug'), AddTileResult.unsupported);
  });

  group('Device Controls', () {
    Future<void> dashboard(String id, String name) => db
        .into(db.dashboards)
        .insert(DashboardsCompanion.insert(
            id: id, connectionId: 'home', name: name, colorSeed: 0,
            iconCodepoint: 0, createdAt: t, updatedAt: t));

    Future<void> tile(String id, String dash, String ieee, String name,
            List<Map<String, Object?>> exposes) =>
        db.into(db.panels).insert(PanelsCompanion.insert(
            id: id, dashboardId: dash, name: name, type: PanelType.device,
            topic: name, width: PanelWidth.wide,
            config: DeviceTileConfig(profile: classifyExposes(exposes)).encode(),
            createdAt: t, updatedAt: t, deviceIeee: Value(ieee)));

    const light = [
      {
        'type': 'light',
        'features': [
          {'type': 'binary', 'name': 'state', 'property': 'state',
            'value_on': 'ON', 'value_off': 'OFF', 'access': 7},
          {'type': 'numeric', 'name': 'brightness', 'property': 'brightness',
            'value_min': 0, 'value_max': 254, 'access': 7},
        ]
      }
    ];
    const plug = [
      {
        'type': 'switch',
        'features': [
          {'type': 'binary', 'name': 'state', 'property': 'state',
            'value_on': 'ON', 'value_off': 'OFF', 'access': 7},
        ]
      }
    ];
    const cover = [
      {
        'type': 'cover',
        'features': [
          {'type': 'enum', 'name': 'state', 'property': 'state',
            'values': ['OPEN', 'CLOSE', 'STOP'], 'access': 7},
          {'type': 'numeric', 'name': 'position', 'property': 'position',
            'access': 7},
        ]
      }
    ];
    const sensor = [
      {'type': 'numeric', 'name': 'temperature', 'property': 'temperature',
        'access': 5, 'unit': '°C'},
    ];

    test('every device on a dashboard is offered once, with its kind',
        () async {
      await dashboard('d1', 'Main');
      await dashboard('d2', 'Bedroom');
      await tile('p1', 'd1', '0x1', 'אור חדר שרות', light);
      await tile('p2', 'd1', '0x2', 'Plug', plug);
      await tile('p3', 'd2', '0x3', 'תריס 1', cover);
      await tile('p4', 'd2', '0x4', 'Climate', sensor);
      await tile('p5', 'd2', '0x1', 'אור חדר שרות', light); // on both
      await service.resyncControls();
      final list = (jsonDecode(prefs.getString(shortcutControlsKey)!) as List)
          .cast<Map<String, dynamic>>();
      expect(list.map((c) => c['ieee']), ['0x1', '0x2', '0x3', '0x4']);
      expect(list.map((c) => c['kind']), ['dimmer', 'switch', 'cover', 'sensor']);
      expect(list.first, {
        'connectionId': 'home', 'home': 'Home', 'ieee': '0x1',
        'name': 'אור חדר שרות', 'class': 'light', 'kind': 'dimmer',
        'switch': 'state',
      });
      expect(list.last, isNot(contains('switch')), reason: 'a sensor');
    });

    test('while the ZigGate view is on: only its Home\'s gates', () async {
      await dashboard('d1', 'Main');
      await tile('p1', 'd1', '0x1', 'Lamp', plug);
      await tile('p2', 'd1', '0x2', 'Gate', plug);
      await prefs.setString(shortcutGateKey('home', '0x2'), 'state');
      await prefs.setString(zigGateViewKey, 'home');
      await service.resyncControls();
      List<Object?> ieees() =>
          (jsonDecode(prefs.getString(shortcutControlsKey)!) as List)
              .map((c) => (c as Map)['ieee'])
              .toList();
      expect(ieees(), ['0x2']);
      // Still waiting for the Home's gates: the dashboard shows, and so
      // does everything else.
      await prefs.setBool(zigGateViewWaitingKey, true);
      await service.resyncControls();
      expect(ieees(), ['0x1', '0x2']);
      await prefs.remove(zigGateViewWaitingKey);
      await prefs.setString(zigGateViewKey, 'elsewhere');
      await service.resyncControls();
      expect(ieees(), isEmpty);
      await prefs.remove(zigGateViewKey);
      await service.resyncControls();
      expect(ieees(), ['0x1', '0x2']);
    });

    test("a gate's tile is picked as the gate, and stays so when rewritten",
        () async {
      await dashboard('d1', 'Main');
      await tile('p1', 'd1', '0x2', 'Gate', plug);
      await tile('p2', 'd1', '0x1', 'Lamp', plug);
      await prefs.setString(shortcutGateKey('home', '0x2'), 'state');
      await service.assignTile(1, connectionId: 'home', ieee: '0x2', name: 'Gate');
      await service.assignTile(2, connectionId: 'home', ieee: '0x1', name: 'Lamp');
      expect(jsonDecode(prefs.getString(shortcutTileKey(1))!)['pickedAsGate'],
          isTrue);
      expect(jsonDecode(prefs.getString(shortcutTileKey(2))!),
          isNot(contains('pickedAsGate')));
      await service.resyncTiles();
      expect(jsonDecode(prefs.getString(shortcutTileKey(1))!)['pickedAsGate'],
          isTrue);
      expect(jsonDecode(prefs.getString(shortcutTileKey(2))!),
          isNot(contains('pickedAsGate')));
    });

    test('a gate only the app presses is never picked as the gate', () async {
      await dashboard('d1', 'Main');
      await tile('p1', 'd1', '0x2', 'Gate', plug);
      await prefs.setString(
          shortcutGateKey('home', '0x2'), shortcutGateAppOnly);
      await service.assignTile(1, connectionId: 'home', ieee: '0x2', name: 'Gate');
      expect(jsonDecode(prefs.getString(shortcutTileKey(1))!),
          isNot(contains('pickedAsGate')));
    });
  });

  group('which devices are gates, for drawing (C8)', () {
    HomeGates gates(Map<String, Map<String, Object?>> copies,
            {bool suspect = false}) {
      final g = HomeGates();
      for (final e in copies.entries) {
        g.apply(GateTopics.gate(e.key), jsonEncode(e.value));
      }
      return suspect ? g.asSuspect() : g;
    }

    const open = {'v': 1, 'rev': 1, 'name': 'Gate', 'input': 'open'};
    const step = {'v': 1, 'rev': 1, 'name': 'Door', 'input': 'step'};

    test('written per device, app-only marked, dropped when unmarked',
        () async {
      await syncShortcutGates(
          prefs, 'home', gates({'0xA': open, '0xB': step}), const {});
      expect(prefs.getString(shortcutGateKey('home', '0xa')), 'state');
      expect(prefs.getString(shortcutGateKey('home', '0xb')),
          shortcutGateAppOnly);
      await syncShortcutGates(prefs, 'home',
          gates({'0xA': open, '0xB': {'v': 1, 'rev': 2, 'removed': true}}),
          const {});
      expect(prefs.getString(shortcutGateKey('home', '0xb')), isNull);
      // An OPEN input this phone treats as step-by-step.
      await syncShortcutGates(
          prefs, 'home', gates({'0xA': open}), const {'0xa': 1});
      expect(prefs.getString(shortcutGateKey('home', '0xa')),
          shortcutGateAppOnly);
    });

    test('a suspect list changes nothing', () async {
      await syncShortcutGates(prefs, 'home', gates({'0xA': open}), const {});
      await syncShortcutGates(prefs, 'home', gates({}, suspect: true), const {});
      expect(prefs.getString(shortcutGateKey('home', '0xa')), 'state');
    });

    test('at app start, from each Home\'s cached list', () async {
      await prefs.setString(
          homeGatesKey('home'), gates({'0xC': open}).encode());
      await service.resyncGates();
      expect(prefs.getString(shortcutGateKey('home', '0xc')), 'state');
    });
  });

  group('home-screen widgets', () {
    test('widgets set up on the home screen become shortcuts the app follows',
        () async {
      await prefs.setString('shortcut.widget.7',
          '{"connectionId":"home","ieee":"0x1","name":"Lamp","class":"light"}');
      await prefs.setString('shortcut.widget.9',
          '{"connectionId":"home","ieee":"0x2","name":"Blind","class":"cover","cover":true}');
      await service.syncWidgets();
      final rows = await db.select(db.shortcuts).get();
      expect(rows.map((r) => '${r.appWidgetId} ${shortcutTargets(r)}').toSet(),
          {'7 [0x1]', '9 [0x2]'});

      // A widget removed from the home screen goes away here too.
      await prefs.remove('shortcut.widget.7');
      await service.syncWidgets();
      expect((await db.select(db.shortcuts).get()).single.appWidgetId, 9);
    });

    test('a scene widget becomes a scene shortcut', () async {
      await prefs.setString('shortcut.widget.4',
          '{"connectionId":"home","kind":"scene","sceneId":"s1","name":"Evening"}');
      await service.syncWidgets();
      final row = (await db.select(db.shortcuts).get()).single;
      expect(row.kind, ShortcutKind.scene);
      expect(shortcutTargets(row), ['s1']);
      expect(row.appWidgetId, 4);
    });

    test('a widget for a Home that no longer exists is skipped', () async {
      await prefs.setString('shortcut.widget.3',
          '{"connectionId":"gone","ieee":"0x1","name":"Lamp"}');
      await service.syncWidgets();
      expect(await db.select(db.shortcuts).get(), isEmpty);
    });
  });

  test('the scenes the native picker offers, per Home in the app\'s order',
      () async {
    Future<void> scene(String id, String name, int order) =>
        db.into(db.scenes).insert(ScenesCompanion.insert(
            id: id, connectionId: 'home', name: name, iconCodepoint: 0,
            colorSeed: 0, actions: '[]', createdAt: t, updatedAt: t,
            sortOrder: Value(order)));
    await scene('s2', 'Night', 1);
    await scene('s1', 'Evening', 0);
    await service.resyncScenes();
    expect(jsonDecode(prefs.getString(shortcutScenesKey)!), [
      {'connectionId': 'home', 'home': 'Home', 'sceneId': 's1', 'name': 'Evening'},
      {'connectionId': 'home', 'home': 'Home', 'sceneId': 's2', 'name': 'Night'},
    ]);
  });

  test('a Home with a shutter tile offers the built-in All shutters scenes first',
      () async {
    await db.into(db.dashboards).insert(DashboardsCompanion.insert(
        id: 'd', connectionId: 'home', name: 'Home', colorSeed: 0,
        iconCodepoint: 0, createdAt: t, updatedAt: t));
    const cover = [
      {
        'type': 'cover',
        'features': [
          {'type': 'enum', 'name': 'state', 'property': 'state', 'access': 3},
          {'type': 'numeric', 'name': 'position', 'property': 'position', 'access': 7},
        ]
      }
    ];
    await service.resyncScenes();
    expect(jsonDecode(prefs.getString(shortcutScenesKey)!), isEmpty,
        reason: 'no shutter, no built-ins');
    await db.into(db.panels).insert(PanelsCompanion.insert(
        id: 'blind', dashboardId: 'd', name: 'Blind', type: PanelType.device,
        topic: 'blind', width: PanelWidth.small,
        config: DeviceTileConfig(profile: classifyExposes(cover)).encode(),
        createdAt: t, updatedAt: t, deviceIeee: const Value('0xb1')));
    await db.into(db.scenes).insert(ScenesCompanion.insert(
        id: 's1', connectionId: 'home', name: 'Evening', iconCodepoint: 0,
        colorSeed: 0, actions: '[]', createdAt: t, updatedAt: t));
    await service.writeStrings(lookupAppLocalizations(const Locale('fr')));
    await service.resyncScenes();
    final out = jsonDecode(prefs.getString(shortcutScenesKey)!) as List;
    expect(out.map((o) => o['sceneId']), [
      'all_shutters:close', 'all_shutters:open', 'all_shutters:stop', 's1',
    ]);
    expect(out.first['name'], 'Fermer tous les volets');
  });

  test("a deleted scene's last run is forgotten; devices' states stay",
      () async {
    await db.into(db.scenes).insert(ScenesCompanion.insert(
        id: 'kept', connectionId: 'home', name: 'Evening', iconCodepoint: 0,
        colorSeed: 0, actions: '[]', createdAt: t, updatedAt: t));
    await prefs.setString(shortcutStateKey('home', 'kept'), '{"line":"Sent"}');
    await prefs.setString(shortcutStateKey('home', 'gone'), '{"line":"Sent"}');
    await prefs.setString(
        shortcutStateKey('home', '0x00158d0001'), '{"line":"On"}');
    await service.resyncScenes();
    expect(prefs.getString(shortcutStateKey('home', 'kept')), isNotNull);
    expect(prefs.getString(shortcutStateKey('home', 'gone')), isNull);
    expect(prefs.getString(shortcutStateKey('home', '0x00158d0001')),
        isNotNull);
  });

  group('group widgets', () {
    const plug = [
      {
        'type': 'switch',
        'features': [
          {'type': 'binary', 'name': 'state', 'property': 'state',
            'value_on': 'ON', 'value_off': 'OFF', 'access': 7},
        ]
      }
    ];
    var order = 0;
    Future<void> dashboard(String id, String name) => db
        .into(db.dashboards)
        .insert(DashboardsCompanion.insert(
            id: id, connectionId: 'home', name: name, colorSeed: 0,
            iconCodepoint: 0, createdAt: t, updatedAt: t));
    Future<void> section(String id, String dash, String name, int sort) =>
        db.into(db.sections).insert(SectionsCompanion.insert(
            id: id, dashboardId: dash, name: name, createdAt: t, updatedAt: t,
            sortOrder: Value(sort)));
    Future<void> device(String id, String dash, String? sec, String ieee) =>
        db.into(db.panels).insert(PanelsCompanion.insert(
            id: id, dashboardId: dash, name: ieee, type: PanelType.device,
            topic: ieee, width: PanelWidth.wide,
            config: DeviceTileConfig(profile: classifyExposes(plug)).encode(),
            createdAt: t, updatedAt: t, deviceIeee: Value(ieee),
            sectionId: Value(sec), sortOrder: Value(order++)));
    Future<void> sceneTile(String id, String dash, String? sec, String scene) =>
        db.into(db.panels).insert(PanelsCompanion.insert(
            id: id, dashboardId: dash, name: scene, type: PanelType.scene,
            topic: '', width: PanelWidth.small,
            config: SceneConfig(sceneId: scene).encode(),
            createdAt: t, updatedAt: t,
            sectionId: Value(sec), sortOrder: Value(order++)));

    test('each dashboard section is offered as a group: 5 devices, 3 scenes',
        () async {
      await dashboard('d1', 'Main');
      await section('s1', 'd1', 'Lights', 0);
      await section('s2', 'd1', 'Covers', 1);
      await device('p0', 'd1', null, '0x0'); // no section: the dashboard's
      for (var i = 1; i <= 6; i++) {
        await device('p$i', 'd1', 's1', '0x$i');
      }
      await device('p7', 'd1', 's1', '0x1'); // twice: once in the group
      for (var i = 1; i <= 4; i++) {
        await sceneTile('c$i', 'd1', 's1', 'scene$i');
      }
      await device('p8', 'd1', 's2', '0x8');
      await service.resyncGroups();
      final groups = (jsonDecode(prefs.getString(shortcutGroupsKey)!) as List)
          .cast<Map<String, dynamic>>();
      expect(groups.map((g) => g['name']), ['Main', 'Lights', 'Covers']);
      expect(groups.map((g) => g['id']), ['dashboard:d1', 's1', 's2']);
      expect(groups[1], {
        'connectionId': 'home',
        'id': 's1',
        'home': 'Home',
        'dashboard': 'Main',
        'name': 'Lights',
        'ieees': ['0x1', '0x2', '0x3', '0x4', '0x5'],
        'scenes': ['scene1', 'scene2', 'scene3'],
      });
      expect(groups[0]['ieees'], ['0x0']);
    });

    test('a section with no devices or scenes is not offered', () async {
      await dashboard('d1', 'Main');
      await section('s1', 'd1', 'Empty', 0);
      await service.resyncGroups();
      expect(jsonDecode(prefs.getString(shortcutGroupsKey)!), isEmpty);
    });

    test('a group widget becomes a group shortcut of its devices', () async {
      await prefs.setString('shortcut.widget.5',
          '{"kind":"group","connectionId":"home","name":"Lights",'
          '"ieees":["0x1","0x2","0x3"],"scenes":["scene1"]}');
      await service.syncWidgets();
      final row = (await db.select(db.shortcuts).get()).single;
      expect(row.kind, ShortcutKind.group);
      expect(shortcutTargets(row), ['0x1', '0x2', '0x3']);

      // Changing its devices (set up again) updates the row.
      await prefs.setString('shortcut.widget.5',
          '{"kind":"group","connectionId":"home","name":"Lights",'
          '"ieees":["0x1","0x4"],"scenes":[]}');
      await service.syncWidgets();
      expect(shortcutTargets((await db.select(db.shortcuts).get()).single),
          ['0x1', '0x4']);
    });
  });
}
