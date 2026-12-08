import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/devices_screen.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_live.dart' show GateSensorState;
import 'package:zigdash/features/gates/gate_press_client.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

final _stamp = DateTime(2026, 9, 26);
const _light = [
  {
    'type': 'light',
    'features': [
      {'type': 'binary', 'name': 'state', 'property': 'state', 'access': 7},
    ],
  },
];

const _door = [
  {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1},
  {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1},
];

const _deskDevice = Z2mDevice(
    friendlyName: 'desk', type: 'Router', ieeeAddress: '0x1', rawExposes: _light);
const _hallDevice = Z2mDevice(
    friendlyName: 'hall',
    type: 'Router',
    vendor: 'Tuya',
    model: 'CK-BL702-AL-01',
    ieeeAddress: '0x2',
    rawExposes: _light);
const _doorDevice = Z2mDevice(
    friendlyName: 'back door',
    type: 'EndDevice',
    ieeeAddress: '0x3',
    rawExposes: _door);

const _gateIeee = '0x00124b0012345678';
const _relay = [
  {
    'type': 'switch',
    'features': [
      {
        'type': 'binary',
        'name': 'state',
        'property': 'state',
        'access': 7,
        'value_on': 'ON',
        'value_off': 'OFF',
      },
    ],
  },
];
const _gateDevice = Z2mDevice(
    friendlyName: 'Gate',
    type: 'Router',
    model: 'MINI-ZBD',
    ieeeAddress: _gateIeee,
    rawExposes: _relay);

/// The Home's gates: the relay above marked as a gate, with a door
/// [sensor] (closed when its contact is true) or none.
HomeGates _gates({bool sensor = false, String sensorIeee = '0x00124b00dddddddd'}) =>
    HomeGates()
  ..apply(
    GateTopics.gate(_gateIeee),
    jsonEncode({
      'v': 1,
      'rev': 1,
      'ieee': _gateIeee,
      'name': 'Gate',
      'input': 'step',
      'kind': 'relay',
      if (sensor)
        'sensor': {
          'ieee': sensorIeee,
          'property': 'contact',
          'closedValue': true,
        },
    }),
  );

/// The gate press's providers the Devices tab built (it must build none).
final _built = <String>[];

/// Kiosk mode on this phone.
class _Kiosk extends KioskController {
  @override
  KioskState build() => const KioskState(connectionId: 'c1', dashboardId: 'd1');
}

late SharedPreferences _prefs;

/// The Devices tab under a router whose device and gate pages are stubs.
/// [relay] adds the relay [_gateDevice] ([relayHealth]: `ok`, `offline` or
/// `noAnswer`); [gates] says which are gates, [sensor] what a gate's sensor
/// says (null: nothing yet), [engine] the Engine as the gate tile sees it.
Widget _app({
  AvailabilityConfig availability = AvailabilityConfig.unknown,
  ValueChanged<String>? onSelect,
  bool relay = false,
  String relayHealth = 'ok',
  HomeGates? gates,
  GateSensorState? sensor,
  GateEngine engine = GateEngine.ready,
  bool kiosk = false,
  int doorBattery = 8,
  bool doorOffline = false,
  bool doorReported = true,
}) {
  final devices = [
    _deskDevice,
    _hallDevice,
    _doorDevice,
    if (relay) _gateDevice,
  ];
  final rows = deviceHealthFrom(
    devices,
    states: {
      'desk': (payload: '{"state":"ON","linkquality":80}', at: _stamp),
      'hall': (payload: '{"state":"OFF","linkquality":60}', at: _stamp),
      if (doorReported)
        'back door': (
          payload: '{"contact":true,"battery":$doorBattery,"linkquality":90}',
          at: _stamp
        ),
      if (relay && relayHealth != 'noAnswer')
        'Gate': (payload: '{"state":"OFF","linkquality":150}', at: _stamp),
    },
    availability: {
      if (relayHealth == 'offline') 'Gate': 'offline',
      if (doorOffline) 'back door': 'offline',
    },
    tracked: (_) => true,
    notResponding: {if (relayHealth == 'noAnswer') 'Gate'},
  );
  final home = gates ?? HomeGates();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      homeGateGuardProvider
          .overrideWith((ref, _) async => HomeGateGuard.fixed(home)),
      homeGatesProvider.overrideWith(
          (ref, _) => Stream.value(HomeGatesView(home, const {}))),
      gateSensorProvider.overrideWith((ref, _) =>
          sensor == null ? const Stream.empty() : Stream.value(sensor)),
      // The gate press: recorded if built, which the list never does.
      gateEngineProvider.overrideWith((ref, _) {
        _built.add('engine');
        return engine;
      }),
      gateEngineHeardProvider.overrideWith((ref, _) {
        _built.add('heard');
        return const Stream.empty();
      }),
      gatePressClientProvider.overrideWith((ref, _) {
        _built.add('press');
        return Completer<GatePressClient>().future;
      }),
      gatePressChangesProvider.overrideWith((ref, _) {
        _built.add('changes');
        return const Stream.empty();
      }),
      gateAtHomeOnlyProvider.overrideWith((ref, _) {
        _built.add('atHome');
        return false;
      }),
      if (kiosk) kioskProvider.overrideWith(_Kiosk.new),
      connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
      dashboardsForConnectionProvider.overrideWith((ref, _) => Stream.value([
            Dashboard(
              id: 'd1',
              connectionId: 'c1',
              name: 'Home',
              topicPrefix: 'zigbee2mqtt',
              colorSeed: 0,
              iconCodepoint: 0,
              locked: false,
              sortOrder: 0,
              createdAt: _stamp,
              updatedAt: _stamp,
            ),
          ])),
      bridgeDevicesStreamProvider
          .overrideWith((ref, _) => Stream.value(devices)),
      deviceHealthProvider.overrideWith((ref, _) => Stream.value(rows)),
      availabilityConfigProvider
          .overrideWith((ref, _) => Stream.value(availability)),
      linkedIeeesProvider.overrideWith((ref, _) => Stream.value({'0x1', '0x3'})),
      unassignedDevicesProvider.overrideWith((ref, _) =>
          AsyncValue.data([_hallDevice, if (relay) _gateDevice])),
      sectionsForDashboardProvider
          .overrideWith((ref, _) => Stream.value(const <Section>[])),
      panelsForDashboardProvider
          .overrideWith((ref, _) => Stream.value(const <Panel>[])),
    ],
    child: MaterialApp.router(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                DevicesScreen(connectionId: 'c1', onSelect: onSelect),
          ),
          GoRoute(
            path: '/connections/:c/devices/network-map',
            builder: (_, s) => Text('map of ${s.pathParameters['c']}'),
          ),
          GoRoute(
            path: '/connections/:c/devices/:ieee',
            builder: (_, s) => Text('device page ${s.pathParameters['ieee']}'),
          ),
          GoRoute(
            path: '/connections/:c/gates/:ieee',
            builder: (_, s) => Text('gate page ${s.pathParameters['ieee']}'),
          ),
        ],
      ),
    ),
  );
}

/// The Devices tab for a home with no devices; [missing] says whether
/// Zigbee2MQTT's device list never arrived, [presence] whether Zigbee2MQTT
/// is on the broker at all.
Widget _emptyApp({
  required bool missing,
  Z2mPresence presence = (here: true, otherBases: const <String>[]),
}) =>
    ProviderScope(
      overrides: [
        connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
        sharedPreferencesProvider.overrideWithValue(_prefs),
        homeGatesProvider.overrideWith(
            (ref, _) => Stream.value(HomeGatesView(HomeGates(), const {}))),
        bridgeDevicesMissingProvider.overrideWith((ref, _) async => missing),
        z2mPresenceProvider.overrideWith((ref, _) async => presence),
        deviceHealthProvider
            .overrideWith((ref, _) => Stream.value(const <DeviceHealth>[])),
        availabilityConfigProvider
            .overrideWith((ref, _) => Stream.value(AvailabilityConfig.unknown)),
        linkedIeeesProvider
            .overrideWith((ref, _) => Stream.value(const <String>{})),
        unassignedDevicesProvider
            .overrideWith((ref, _) => const AsyncValue.data(<Z2mDevice>[])),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const DevicesScreen(connectionId: 'c1'),
      ),
    );

void main() {
  setUp(() async {
    _built.clear();
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('the menu: Refresh, and Network map, which opens the map',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Refresh'), findsOneWidget);
    await tester.tap(find.text('Network map'));
    await tester.pumpAndSettle();
    expect(find.text('map of c1'), findsOneWidget);
  });

  testWidgets('the menu\'s Refresh still only refreshes', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('map of c1'), findsNothing);
    expect(find.byType(DevicesScreen), findsOneWidget);
  });

  testWidgets('no devices: says so plainly when the list arrived empty',
      (tester) async {
    await tester.pumpWidget(_emptyApp(missing: false));
    await tester.pumpAndSettle();
    expect(find.text('No devices found.'), findsOneWidget);
    expect(find.text('Restart Zigbee2MQTT'), findsNothing);
  });

  testWidgets('device list never arrived: explains it and offers a restart',
      (tester) async {
    await tester.pumpWidget(_emptyApp(missing: true));
    await tester.pumpAndSettle();
    expect(find.textContaining("hasn't sent its device list"), findsOneWidget);
    expect(find.text('Restart Zigbee2MQTT'), findsOneWidget);
    expect(find.text('No devices found.'), findsNothing);
  });

  testWidgets('no Zigbee2MQTT on the broker: says so, no restart offered',
      (tester) async {
    await tester.pumpWidget(_emptyApp(
        missing: true, presence: (here: false, otherBases: const <String>[])));
    await tester.pumpAndSettle();
    expect(find.text('No Zigbee2MQTT here'), findsOneWidget);
    expect(find.byKey(const Key('devices-edit-connection')), findsOneWidget);
    expect(find.text('Restart Zigbee2MQTT'), findsNothing);
  });

  testWidgets('Zigbee2MQTT under another base topic: offers to use it',
      (tester) async {
    await tester.pumpWidget(_emptyApp(
        missing: true, presence: (here: false, otherBases: const ['z2m'])));
    await tester.pumpAndSettle();
    expect(find.textContaining('base topic “z2m”'), findsOneWidget);
    expect(find.textContaining('looks for “zigbee2mqtt”'), findsOneWidget);
    expect(find.text('Use “z2m”'), findsOneWidget);
    expect(find.text('No Zigbee2MQTT here'), findsNothing);
    expect(find.text('Restart Zigbee2MQTT'), findsNothing);
  });

  testWidgets('attention first, with filter counts; unassigned marked',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Not on a dashboard'), findsOneWidget);
    expect(find.text('Needs attention · 1'), findsOneWidget);
    expect(find.text('Not on a dashboard · 1'), findsOneWidget);
    final names = tester
        .widgetList<DeviceHealthRow>(find.byType(DeviceHealthRow))
        .map((r) => r.health.friendlyName);
    expect(names, ['back door', 'desk', 'hall']);
    expect(find.byIcon(Icons.battery_alert), findsOneWidget);
  });

  testWidgets('availability off: no online/offline claims, one footnote',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsNothing);
    expect(find.text('How to turn it on'), findsOneWidget);
  });

  testWidgets('availability on: the footnote goes away', (tester) async {
    await tester.pumpWidget(
        _app(availability: const AvailabilityConfig(enabled: true)));
    await tester.pumpAndSettle();
    expect(find.text('How to turn it on'), findsNothing);
  });

  testWidgets('filtering to Needs attention shows only those', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Needs attention · 1'));
    await tester.pumpAndSettle();
    expect(find.byType(DeviceHealthRow), findsOneWidget);
    expect(find.text('back door'), findsOneWidget);
  });

  testWidgets('tapping a device opens it', (tester) async {
    String? opened;
    await tester.pumpWidget(_app(onSelect: (ieee) => opened = ieee));
    await tester.pumpAndSettle();
    await tester.tap(find.text('hall'));
    expect(opened, '0x2');
  });

  testWidgets('long-press offers Add to a dashboard, and Dismiss when new',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.longPress(find.text('hall'));
    await tester.pumpAndSettle();
    expect(find.text('Add to a dashboard'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
  });

  group("a gate's door sensor belongs to its gate", () {
    List<String> names(WidgetTester tester) => [
          for (final r in tester
              .widgetList<DeviceHealthRow>(find.byType(DeviceHealthRow)))
            r.health.friendlyName,
        ];

    testWidgets('fine: its row leaves the list, the gate says its word',
        (tester) async {
      await tester.pumpWidget(_app(
        relay: true,
        gates: _gates(sensor: true, sensorIeee: '0x3'),
        sensor: const GateSensorState(true),
        doorBattery: 100,
      ));
      await tester.pumpAndSettle();
      expect(names(tester), isNot(contains('back door')));
      expect(names(tester), contains('Gate'));
      expect(find.text('Closed'), findsOneWidget);
      // Not counted under a filter either.
      expect(find.textContaining('Needs attention'), findsNothing);
    });

    for (final (what, sensor, reported) in [
      ('silent for hours (the gate says Unknown)',
          const GateSensorState(true, silent: true), true),
      ('no reading for the gate yet', null, true),
      ('never reported', const GateSensorState(true), false),
    ]) {
      testWidgets('$what: its row stays, so a dead sensor is never hidden',
          (tester) async {
        await tester.pumpWidget(_app(
          relay: true,
          gates: _gates(sensor: true, sensorIeee: '0x3'),
          sensor: sensor,
          doorBattery: 100,
          doorReported: reported,
        ));
        await tester.pumpAndSettle();
        expect(names(tester), contains('back door'));
      });
    }

    for (final (what, battery, offline) in [
      ('battery low', 8, false),
      ('offline', 100, true),
    ]) {
      testWidgets('$what: its row stays, with its problem', (tester) async {
        await tester.pumpWidget(_app(
          relay: true,
          gates: _gates(sensor: true, sensorIeee: '0x3'),
          availability: const AvailabilityConfig(enabled: true),
          doorBattery: battery,
          doorOffline: offline,
        ));
        await tester.pumpAndSettle();
        expect(names(tester), contains('back door'));
        expect(find.text('Needs attention · 1'), findsOneWidget);
        if (offline) {
          expect(find.text('Offline'), findsOneWidget);
        } else {
          // Labelled, never a bare "8%".
          expect(find.text('Battery 8%'), findsOneWidget);
          expect(find.text('Closed · Battery 8%'), findsOneWidget);
          expect(find.textContaining(RegExp(r'(?<!Battery )8%')), findsNothing);
        }
      });
    }

    testWidgets('a sensor that belongs to no gate keeps its row and its '
        'bare percent', (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates(sensor: true)));
      await tester.pumpAndSettle();
      expect(names(tester), contains('back door'));
      expect(find.textContaining('8%'), findsWidgets);
      expect(find.textContaining('Battery'), findsNothing);
    });
  });

  group('a gate in the list (gate-press.md §3.4)', () {
    Finder gateRow() => find.ancestor(
        of: find.text('Gate'), matching: find.byType(DeviceHealthRow));
    Finder inRow(Finder f) => find.descendant(of: gateRow(), matching: f);

    testWidgets('the gate\'s icon and its sensor\'s word, nothing to press',
        (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates()));
      await tester.pumpAndSettle();
      final row = tester.widget<DeviceHealthRow>(gateRow());
      expect((row.gate, row.gateWord), (true, GateChip.noSensor));
      expect(inRow(find.byIcon(Icons.fence)), findsOneWidget);
      expect(inRow(find.text('No sensor')), findsOneWidget);
      expect(inRow(find.text('Off')), findsNothing);
      // No switch, chip, button or swipe on the row: the list can't press
      // a gate. Its one gesture is the row's own tap target.
      for (final type in [
        Switch,
        IconButton,
        TextButton,
        FilledButton,
        ElevatedButton,
        OutlinedButton,
        ActionChip,
        Dismissible,
      ]) {
        expect(inRow(find.byType(type)), findsNothing, reason: '$type');
      }
      expect(inRow(find.byType(InkWell)), findsOneWidget);
      expect(
        inRow(find.byType(GestureDetector)),
        findsOneWidget,
        reason: 'only the InkWell\'s own',
      );
      expect(
        find.descendant(
          of: inRow(find.byType(InkWell)),
          matching: find.byType(GestureDetector),
        ),
        findsOneWidget,
      );
      expect(find.text('Open gate'), findsNothing);
      expect(find.text('Hold to press'), findsNothing);
      // Not the gate press: no Engine, press client or press watch.
      expect(_built, isEmpty);
    });

    for (final (value, silent, word) in [
      (true, false, 'Closed'),
      (false, false, 'Open'),
      (true, true, 'Unknown'),
    ]) {
      testWidgets('a sensor that says $word', (tester) async {
        await tester.pumpWidget(_app(
          relay: true,
          gates: _gates(sensor: true),
          sensor: GateSensorState(value, silent: silent),
        ));
        await tester.pumpAndSettle();
        expect(inRow(find.text(word)), findsOneWidget);
      });
    }

    testWidgets('a sensor heard nothing yet: Unknown', (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates(sensor: true)));
      await tester.pumpAndSettle();
      expect(inRow(find.text('Unknown')), findsOneWidget);
    });

    for (final engine in [
      GateEngine.off,
      GateEngine.stopped,
      GateEngine.outdated,
      GateEngine.checking,
      GateEngine.notResponding,
      GateEngine.cantReach,
    ]) {
      testWidgets('the Engine ${engine.name}: still the sensor\'s word',
          (tester) async {
        await tester.pumpWidget(_app(
          relay: true,
          gates: _gates(sensor: true),
          sensor: const GateSensorState(true),
          engine: engine,
        ));
        await tester.pumpAndSettle();
        expect(inRow(find.text('Closed')), findsOneWidget);
        for (final word in [
          "Can't reach the gate",
          'Checking…',
          'Not responding',
          'At home only',
        ]) {
          expect(inRow(find.text(word)), findsNothing, reason: word);
        }
      });
    }

    for (final (health, reason) in [
      ('offline', 'Offline'),
      ('noAnswer', 'Not responding'),
    ]) {
      testWidgets('a relay $reason: the health reason, not the gate word',
          (tester) async {
        await tester.pumpWidget(_app(
          relay: true,
          relayHealth: health,
          gates: _gates(sensor: true),
          sensor: const GateSensorState(true),
          availability: const AvailabilityConfig(enabled: true),
        ));
        await tester.pumpAndSettle();
        expect(inRow(find.text(reason)), findsOneWidget);
        expect(inRow(find.text('Closed')), findsNothing);
        expect(inRow(find.byIcon(Icons.fence)), findsOneWidget);
      });
    }

    testWidgets('a gate copy this app can\'t read: Update ZigDash, not Off',
        (tester) async {
      final unreadable = HomeGates()
        ..apply(GateTopics.gate(_gateIeee), '{"v":99}');
      await tester.pumpWidget(_app(relay: true, gates: unreadable));
      await tester.pumpAndSettle();
      final row = tester.widget<DeviceHealthRow>(gateRow());
      expect((row.gate, row.gateWord), (true, GateChip.updateApp));
      expect(inRow(find.text('Update ZigDash')), findsOneWidget);
      expect(inRow(find.text('Off')), findsNothing);
      expect(inRow(find.byIcon(Icons.fence)), findsOneWidget);
    });

    testWidgets('long-press: Add to a dashboard and Dismiss, nothing else',
        (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates()));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Gate'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(
        tester
            .widgetList<ListTile>(
                find.descendant(of: sheet, matching: find.byType(ListTile)))
            .map((t) => (t.title! as Text).data),
        ['Add to a dashboard', 'Dismiss'],
      );
      expect(_built, isEmpty);
    });

    testWidgets('tapping it opens the gate page', (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.text('gate page $_gateIeee'), findsOneWidget);
    });

    testWidgets('beside the list too: the gate page, not the device page',
        (tester) async {
      String? selected;
      await tester.pumpWidget(_app(
          relay: true, gates: _gates(), onSelect: (ieee) => selected = ieee));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.text('gate page $_gateIeee'), findsOneWidget);
      expect(selected, isNull);
    });

    testWidgets('a plain relay: its switch state and device page, as before',
        (tester) async {
      await tester.pumpWidget(_app(relay: true));
      await tester.pumpAndSettle();
      final row = tester.widget<DeviceHealthRow>(gateRow());
      expect((row.gate, row.gateWord), (false, null));
      expect(find.byIcon(Icons.fence), findsNothing);
      expect(inRow(find.text('Off')), findsOneWidget);
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.text('device page $_gateIeee'), findsOneWidget);
    });

    testWidgets('a kiosk keeps the device page', (tester) async {
      await tester.pumpWidget(_app(relay: true, gates: _gates(), kiosk: true));
      await tester.pumpAndSettle();
      expect(inRow(find.byIcon(Icons.fence)), findsOneWidget);
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.text('device page $_gateIeee'), findsOneWidget);
    });
  });
}
