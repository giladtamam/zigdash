import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/features/gates/gate_store.dart' show gateListChanged, homeGatesKey;
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/shortcuts/shortcut_service.dart' show appChannel;
import 'package:zigdash/shortcuts/shortcut_store.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/shortcuts/ios_widgets.dart';

final _lamp = classifyExposes([
  {
    'type': 'light',
    'features': [
      {
        'type': 'binary', 'name': 'state', 'property': 'state',
        'value_on': 'ON', 'value_off': 'OFF', 'value_toggle': 'TOGGLE',
        'access': 7
      },
    ]
  }
]);

final _shutter = classifyExposes([
  {
    'type': 'cover',
    'features': [
      {
        'type': 'enum', 'name': 'state', 'property': 'state',
        'values': ['OPEN', 'CLOSE', 'STOP'], 'access': 7
      },
      {'type': 'numeric', 'name': 'position', 'property': 'position', 'access': 7},
    ]
  }
]);

Map<String, Object?> _device(DeviceProfile p) => iosWidgetDevice(
      connectionId: 'home',
      home: 'My Home',
      ieee: '0x1',
      name: 'Lamp',
      publishTopic: 'zigbee2mqtt/Lamp/set',
      subscribeTopic: 'zigbee2mqtt/Lamp',
      profile: p,
    );

Connection _conn({
  MqttProtocol protocol = MqttProtocol.tcp,
  ConnectionTransport? transport,
  String host = '192.168.68.64',
}) =>
    Connection(
      id: 'home',
      name: 'My Home',
      host: host,
      port: 1883,
      protocol: protocol,
      keepAliveSeconds: 60,
      autoConnect: true,
      transport: transport,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  gateTests();
  test('a light carries the payloads a tap sends', () {
    final d = _device(_lamp);
    expect(d['kind'], 'switch');
    expect(d['pub'], 'zigbee2mqtt/Lamp/set');
    expect(d['on'], {'state': 'ON'});
    expect(d['off'], {'state': 'OFF'});
    expect(d['toggle'], {'state': 'TOGGLE'});
    expect(d['onValue'], 'ON');
    // Swift decodes it back as plain JSON.
    expect(jsonDecode(jsonEncode(d)), isA<Map<String, Object?>>());
  });

  test('a shutter carries open, stop, close and its position', () {
    final d = _device(_shutter);
    expect(d['kind'], 'cover');
    expect(d['open'], {'state': 'OPEN'});
    expect(d['stop'], {'state': 'STOP'});
    expect(d['close'], {'state': 'CLOSE'});
    expect(d['positionProperty'], 'position');
    expect(d.containsKey('toggle'), isFalse);
  });

  test('only plain MQTT Homes are reached from a widget', () {
    final mqtt = iosWidgetHome(_conn());
    expect(mqtt['direct'], isTrue);
    expect(mqtt['host'], '192.168.68.64');
    expect(mqtt['tls'], isFalse);
    expect(iosWidgetHome(_conn(protocol: MqttProtocol.tcpSsl))['tls'], isTrue);
    expect(iosWidgetHome(_conn(protocol: MqttProtocol.wss))['direct'], isFalse);
    final ha = iosWidgetHome(_conn(transport: ConnectionTransport.homeAssistant));
    expect(ha['direct'], isFalse);
    expect(ha.containsKey('host'), isFalse);
    // It never connects: no button that can only say "Can't reach home".
    final demo = iosWidgetHome(_conn(host: demoHost));
    expect(demo['direct'], isFalse);
    expect(demo.containsKey('host'), isFalse);
  });

  test('a password is shared only for a home a widget logs in to', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final t = DateTime(2026, 12, 15);
    for (final (id, host, user) in [
      ('home', 'h', 'me'),
      ('no-name', 'h', ''),
      ('demo', demoHost, 'me'),
    ]) {
      await db.into(db.connections).insert(ConnectionsCompanion.insert(
          id: id, name: id, host: host, port: 1883, protocol: MqttProtocol.tcp,
          username: Value(user), createdAt: t, updatedAt: t));
    }
    FlutterSecureStorage.setMockInitialValues(
        {for (final id in ['home', 'no-name', 'demo']) 'mqtt_pw::$id': 'secret'});
    SharedPreferences.setMockInitialValues({});
    Map<Object?, Object?>? sent;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      if (call.method == 'shareWidgets') sent = call.arguments as Map<Object?, Object?>;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(appChannel, null));

    await shareIosWidgets(
        db, await SharedPreferences.getInstance(), lookupAppLocalizations(const Locale('en')));

    expect(sent!['passwords'], {'home': 'secret'});
  });
}

// A widget publishes the tile's plain on/off itself; a gate is opened only
// by a hub-checked press, so a gate never reaches the widgets' data.
void gateTests() {
  group('gates stay out of the widgets', () {
    late AppDatabase db;
    late SharedPreferences prefs;
    final t = DateTime(2026, 12, 8);
    const active = GateEntry(ieee: '0xgate', status: GateStatus.active);

    Future<List<Object?>> offered() async => [
      for (final d in (await iosWidgetDevices(db, prefs)).devices) d['ieee'],
    ];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = AppDatabase.test(NativeDatabase.memory());
      await db.into(db.connections).insert(ConnectionsCompanion.insert(
          id: 'home', name: 'Home', host: 'h', port: 1883,
          protocol: MqttProtocol.tcp, createdAt: t, updatedAt: t));
      await db.into(db.dashboards).insert(DashboardsCompanion.insert(
          id: 'd', connectionId: 'home', name: 'Main', colorSeed: 0,
          iconCodepoint: 0, createdAt: t, updatedAt: t));
      for (final (id, ieee) in [('p1', '0xlamp'), ('p2', '0xgate')]) {
        await db.into(db.panels).insert(PanelsCompanion.insert(
            id: id, dashboardId: 'd', name: id, type: PanelType.device,
            topic: id, width: PanelWidth.wide,
            config: DeviceTileConfig(profile: _lamp).encode(),
            createdAt: t, updatedAt: t, deviceIeee: Value(ieee)));
      }
    });
    tearDown(() => db.close());

    test('no gates: every dashboard device is offered', () async {
      expect(await offered(), ['0xlamp', '0xgate']);
    });

    test('a gate in the saved list is left out, a newer Engine\'s too; an '
        'unmarked one comes back', () async {
      await prefs.setString(homeGatesKey('home'), HomeGates({'g': active}).encode());
      expect(await offered(), ['0xlamp']);
      await prefs.setString(
        homeGatesKey('home'),
        HomeGates({
          'g': const GateEntry(ieee: '0xGATE', status: GateStatus.unknownVersion),
        }).encode(),
      );
      expect(await offered(), ['0xlamp']);
      await prefs.setString(
        homeGatesKey('home'),
        HomeGates({
          'g': const GateEntry(ieee: '0xgate', status: GateStatus.removed),
        }).encode(),
      );
      expect(await offered(), ['0xlamp', '0xgate']);
    });

    // As on connect: the hub's copy of a gate marked on another phone
    // arrives, the shortcut key is written and the widgets are shared
    // again, all before the list itself is saved.
    test('a gate that just arrived from the hub is left out by the share '
        'its arrival causes', () async {
      final shares = <List<Object?>>[];
      Future<void>? last;
      void share() => last = offered().then(shares.add);
      gateListChanged.addListener(share);
      addTearDown(() => gateListChanged.removeListener(share));
      await syncShortcutGates(prefs, 'home', HomeGates({'g': active}), const {});
      await last;
      expect(prefs.getString(homeGatesKey('home')), isNull);
      expect(shares, [
        ['0xlamp'],
      ]);
      // Unmarked later: shared again, and it is back.
      await syncShortcutGates(prefs, 'home', HomeGates(), const {});
      await last;
      expect(shares.last, ['0xlamp', '0xgate']);
    });

    test('a list that can\'t be trusted offers nothing from that Home',
        () async {
      await prefs.setString(homeGatesKey('home'), HomeGates().asSuspect().encode());
      expect(await offered(), isEmpty);
      await prefs.setString(homeGatesKey('home'), 'not json');
      expect(await offered(), isEmpty);
    });
  });
}
