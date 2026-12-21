import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import '../../stored_home.dart';

const _door = Z2mDevice(
  friendlyName: 'Back door',
  type: 'EndDevice',
  ieeeAddress: '0x03',
  powerSource: 'Battery',
  rawExposes: [
    {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1},
    {'type': 'numeric', 'name': 'device_temperature', 'property': 'device_temperature', 'access': 1, 'unit': '°C'},
    {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
  ],
);

const _relay = Z2mDevice(
  friendlyName: 'Gate relay',
  type: 'Router',
  ieeeAddress: '0x04',
  rawExposes: [
    {
      'type': 'switch',
      'features': [
        {'type': 'binary', 'name': 'state', 'property': 'state', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF'},
      ],
    },
  ],
);

class _KioskOn extends KioskController {
  @override
  KioskState build() => const KioskState(connectionId: 'c1', dashboardId: 'd1');
}

Widget _app({
  List<Z2mDevice> devices = const [_door],
  String ieee = '0x03',
  HomeGates? gates,
  bool kiosk = false,
}) {
  final db = AppDatabase.test(NativeDatabase.memory());
  return ProviderScope(
    overrides: [
      storedHome(),
      // No gates in these Homes; the cached list is read from prefs.
      homeGateGuardProvider.overrideWith(
        (ref, _) async => HomeGateGuard.fixed(gates ?? HomeGates()),
      ),
      homeGatesProvider.overrideWith(
        (ref, _) => Stream.value(HomeGatesView(gates ?? HomeGates(), const {})),
      ),
      if (kiosk) kioskProvider.overrideWith(_KioskOn.new),
      sharedPreferencesProvider.overrideWithValue(_gatePrefs),
      appDatabaseProvider.overrideWith((ref) {
        ref.onDispose(db.close);
        return db;
      }),
      connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
      dashboardsForConnectionProvider.overrideWith((ref, _) => Stream.value(const [])),
      bridgeDevicesStreamProvider.overrideWith((ref, _) => Stream.value(devices)),
      deviceHealthProvider.overrideWith((ref, _) => Stream.value(deviceHealthFrom(
            devices,
            states: {
              'Back door': (
                payload: '{"contact":true,"device_temperature":22.1,"battery":8,"linkquality":112}',
                at: DateTime(2026, 9, 27)
              ),
              'Gate relay': (payload: '{"state":"OFF"}', at: DateTime(2026, 9, 27)),
            },
          ))),
      availabilityConfigProvider
          .overrideWith((ref, _) => Stream.value(AvailabilityConfig.unknown)),
      deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
      unassignedDevicesProvider.overrideWith((ref, _) => AsyncValue.data(devices)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DevicePage(connectionId: 'c1', ieee: ieee),
    ),
  );
}

late SharedPreferences _gatePrefs;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _gatePrefs = await SharedPreferences.getInstance();
  });
  testWidgets('card titles are headings; low battery and readings shown',
      (tester) async {
    // 2.7 added the History card; a tall view keeps every card built.
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump();

    for (final title in ['Readings', 'History', 'Health', 'On dashboards']) {
      final node = tester.getSemantics(find.text(title));
      expect(node.getSemanticsData().flagsCollection.isHeader, isTrue,
          reason: '$title is announced as a heading');
    }
    expect(find.text('Device temperature'), findsWidgets,
        reason: 'in Readings and in the History card');
    expect(find.textContaining('Battery low'), findsWidgets);
    expect(find.text('Off in Zigbee2MQTT'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget, reason: 'a new device');
    await tester.pumpWidget(const SizedBox());
  });

  group('This relay opens a gate', () {
    Future<void> open(WidgetTester tester, {HomeGates? gates, bool kiosk = false, Z2mDevice device = _relay}) async {
      await tester.pumpWidget(_app(
          devices: [device], ieee: device.ieeeAddress!, gates: gates, kiosk: kiosk));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('on a relay; with no hub the setup says so', (tester) async {
      await open(tester);
      expect(find.text('This relay opens a gate'), findsOneWidget);
      await tester.tap(find.text('This relay opens a gate'));
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.text('Change not sent, try again'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('not on a gate, in a kiosk, or on a sensor', (tester) async {
      await open(tester,
          gates: HomeGates({
            '0x04': GateEntry.parse('0x04', '{"v":1,"rev":1,"name":"Gate","input":"step"}')!,
          }));
      expect(find.text('This relay opens a gate'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, kiosk: true);
      expect(find.text('This relay opens a gate'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, device: _door);
      expect(find.text('This relay opens a gate'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets("a gate's page line is its sensor's word, never Off",
      (tester) async {
    Future<void> open({HomeGates? gates}) async {
      await tester.pumpWidget(_app(devices: [_relay], ieee: '0x04', gates: gates));
      await tester.pump();
      await tester.pump();
    }

    await open();
    expect(find.text('Off'), findsOneWidget, reason: 'a plain relay');
    await tester.pumpWidget(const SizedBox());
    await open(
        gates: HomeGates({
      '0x04': GateEntry.parse('0x04', '{"v":1,"rev":1,"name":"Gate","input":"step"}')!,
    }));
    expect(find.text('No sensor'), findsOneWidget);
    expect(find.text('Off'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    // A copy this app can't read: Update ZigDash, as its tile says.
    await open(gates: HomeGates({'0x04': GateEntry.parse('0x04', '{"v":99}')!}));
    expect(find.text('Update ZigDash'), findsOneWidget);
    expect(find.text('Off'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a device no longer in Zigbee2MQTT says so', (tester) async {
    await tester.pumpWidget(_app(ieee: '0xgone'));
    await tester.pump();
    await tester.pump();
    expect(find.text('This device is no longer in Zigbee2MQTT.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
