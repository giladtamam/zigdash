import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/features/dashboards/screens/dashboards_screen.dart';
import 'package:zigdash/features/dashboards/wall_display.dart';
import 'package:zigdash/features/devices/device_state_refresher.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/kiosk/wall_display_sheet.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'kiosk_test.dart' show FakeKioskPinStore;

final _stamp = DateTime(2026, 10, 12);

final _home = Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'My Home',
  host: '192.168.1.5',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: _stamp,
  updatedAt: _stamp,
);

Dashboard _dash(String id, String name) => Dashboard(
  id: id,
  connectionId: 'c1',
  name: name,
  topicPrefix: 'zigbee2mqtt',
  colorSeed: 0xFF3B82F6,
  iconCodepoint: 0xe318,
  locked: false,
  sortOrder: 0,
  createdAt: _stamp,
  updatedAt: _stamp,
);

class _Sink implements AnalyticsSink {
  final sent = <Map<String, String>>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) =>
      sent.add({'name': name, ...props});
}

class _Wake extends ScreenWake {
  final lockCalls = <bool>[];
  final fullscreenCalls = <bool>[];
  @override
  Future<void> keepOn(bool on) async {}
  @override
  Future<void> fullscreen(bool on) async => fullscreenCalls.add(on);
  @override
  Future<void> dim(bool on) async {}
  @override
  Future<bool> lockTask(bool on) async {
    lockCalls.add(on);
    return true;
  }
}

void main() {
  late SharedPreferences prefs;
  late FakeKioskPinStore pins;
  late _Sink sink;
  late _Wake wake;

  Future<void> setPrefs(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    prefs = await SharedPreferences.getInstance();
  }

  setUp(() async {
    await setPrefs({'analytics_consent': true});
    pins = FakeKioskPinStore();
    sink = _Sink();
    wake = _Wake();
  });

  Widget app({ProStatus? pro, Future<Connection?> Function()? home}) => ProviderScope(
    overrides: [
      if (pro != null) proStatusProvider.overrideWithValue(pro),
      sharedPreferencesProvider.overrideWithValue(prefs),
      kioskPinStoreProvider.overrideWithValue(pins),
      analyticsSinkProvider.overrideWithValue(sink),
      analyticsAvailableProvider.overrideWithValue(true),
      screenWakeProvider.overrideWithValue(wake),
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase.test(NativeDatabase.memory());
        ref.onDispose(db.close);
        return db;
      }),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([_home])),
      connectionByIdProvider.overrideWith(
        (ref, _) => home?.call() ?? Future.value(_home),
      ),
      dashboardsForConnectionProvider.overrideWith(
        (ref, _) =>
            Stream.value([_dash('d1', 'Living'), _dash('d2', 'Garden')]),
      ),
      sectionsForDashboardProvider.overrideWith(
        (ref, _) => Stream<List<Section>>.value(const []),
      ),
      panelsForDashboardProvider.overrideWith(
        (ref, _) => Stream<List<Panel>>.value(const []),
      ),
      connectionStatusProvider.overrideWith(
        (ref, _) => Stream.value(MqttStatus.connected),
      ),
      mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
      alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
      deviceStateRefresherProvider.overrideWith(
        (ref, _) => Completer<DeviceStateRefresher>().future,
      ),
      batteryWatchProvider.overrideWith((ref, _) {}),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const DashboardsScreen(connectionId: 'c1'),
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    ProStatus? pro,
    Future<Connection?> Function()? home,
  }) async {
    // A tall tablet: the Wall display sheet grew in 2.9 and builds lazily.
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(pro: pro, home: home));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('"Record history on this device" in the Wall display sheet', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('more-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wall display'));
      await tester.pumpAndSettle();
      expect(find.byType(WallDisplaySheet), findsOneWidget);
    }

    testWidgets('a home on its broker: the switch is there', (tester) async {
      await pump(tester);
      await open(tester);
      expect(
        find.text('Record history on this device', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets("a home through Zigbee2MQTT's page: no switch", (tester) async {
      await pump(
        tester,
        home: () async =>
            _home.copyWith(transport: const Value(ConnectionTransport.z2mPage)),
      );
      await open(tester);
      expect(find.text('Kiosk lock', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Record history on this device', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('while the home is not read yet: no switch', (tester) async {
      await pump(tester, home: () => Completer<Connection?>().future);
      await open(tester);
      expect(
        find.text('Record history on this device', skipOffstage: false),
        findsNothing,
      );
    });
  });

  testWidgets('outside kiosk the header has ⊕ and ⋯, and ⋯ opens '
      'the Wall display sheet', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('more-menu')), findsOneWidget);
    expect(find.byKey(const Key('add-menu')), findsOneWidget);
    expect(find.text('Add tile'), findsOneWidget);

    await tester.tap(find.byKey(const Key('more-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wall display'));
    await tester.pumpAndSettle();
    expect(find.byType(WallDisplaySheet), findsOneWidget);
    expect(find.text('Kiosk lock'), findsOneWidget);
    expect(find.text('Fullscreen'), findsOneWidget);
    expect(
      find.text('Export backup', skipOffstage: false),
      findsOneWidget,
      reason: 'offered before a PIN is set',
    );
  });

  group('the idle screen and Pro (wall-tablet-2.9.md)', () {
    Future<void> openSheet(WidgetTester tester, ProStatus pro) async {
      await setPrefs({'analytics_consent': true, 'wall_dim_d1': 5});
      await pump(tester, pro: pro);
      await tester.tap(find.byKey(const Key('more-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wall display'));
      await tester.pumpAndSettle();
    }

    testWidgets('where Pro cannot be had, Readings is not offered', (
      tester,
    ) async {
      await openSheet(tester, ProStatus.unavailable);
      expect(find.text('When no one touches it'), findsOneWidget);
      expect(find.text('Clock'), findsOneWidget);
      expect(find.textContaining('Readings'), findsNothing);
      expect(find.textContaining('part of ZigDash Pro'), findsNothing);
    });

    testWidgets('where it can be bought: Readings marked Pro, one note', (
      tester,
    ) async {
      await openSheet(tester, ProStatus.locked);
      expect(find.text('Readings · Pro'), findsOneWidget);
      expect(find.textContaining('part of ZigDash Pro'), findsOneWidget);
      await tester.tap(find.text('Readings · Pro'));
      await tester.pumpAndSettle();
      expect(prefs.getString('wall_idle_show_d1'), isNull, reason: 'locked');
    });

    testWidgets('unlocked: Readings opens the picker', (tester) async {
      await openSheet(tester, ProStatus.unlocked);
      await tester.tap(find.text('Readings'));
      await tester.pumpAndSettle();
      expect(prefs.getString('wall_idle_show_d1'), 'readings');
      expect(
        find.textContaining('no readings yet'),
        findsOneWidget,
        reason: 'this dashboard has no tiles',
      );
      expect(find.textContaining('part of ZigDash Pro'), findsNothing);
    });
  });

  testWidgets('turning the Kiosk lock on starts kiosk with fullscreen and a '
      '5-minute dim, closes the sheet and is measured', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('more-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wall display'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kiosk lock'));
    await tester.pumpAndSettle();

    expect(prefs.getString('kiosk_dashboard'), 'd1');
    expect(prefs.getBool('wall_fullscreen_d1'), isTrue);
    expect(prefs.getInt('wall_dim_d1'), 5);
    expect(find.byType(WallDisplaySheet), findsNothing);
    expect(
      find.text('Kiosk on. Long-press the title to leave.'),
      findsOneWidget,
    );
    expect(sink.sent.where((e) => e['feature'] == 'kiosk').single, {
      'name': 'feature_used',
      'feature': 'kiosk',
      'lock': 'none',
      'os_pin': 'no',
      'dim': '5m',
      'idle_show': 'dim',
      'motion': 'no',
      'night': 'no',
      'alarms': 'no',
    });
    // The header lost its actions and the add-tile button; tabs stay.
    expect(find.byKey(const Key('more-menu')), findsNothing);
    expect(find.byKey(const Key('add-menu')), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    expect(find.text('Add tile'), findsNothing);
    expect(find.text('Garden'), findsOneWidget);
  });

  testWidgets('in kiosk a long-press on the title asks to leave; Stay keeps '
      'it, Leave ends it', (tester) async {
    await setPrefs({'kiosk_connection': 'c1', 'kiosk_dashboard': 'd1'});
    await pump(tester);
    expect(find.byKey(const Key('more-menu')), findsNothing);

    await tester.longPress(find.text('My Home'));
    await tester.pumpAndSettle();
    expect(find.text('Leave kiosk?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(prefs.getString('kiosk_dashboard'), 'd1');

    await tester.longPress(find.text('My Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(prefs.getString('kiosk_dashboard'), isNull);
    expect(find.byKey(const Key('more-menu')), findsOneWidget);
  });

  testWidgets('with a PIN set, leaving asks for it and refuses a wrong one', (
    tester,
  ) async {
    await setPrefs({'kiosk_connection': 'c1', 'kiosk_dashboard': 'd1'});
    pins.pin = '2468';
    await pump(tester);

    await tester.longPress(find.text('My Home'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong PIN.'), findsOneWidget);
    expect(prefs.getString('kiosk_dashboard'), 'd1');

    await tester.tap(find.text('Forgot the PIN?'));
    await tester.pumpAndSettle();
    expect(find.textContaining("clearing ZigDash's data"), findsOneWidget);

    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
    await tester.pumpAndSettle();
    expect(prefs.getString('kiosk_dashboard'), isNull);
  });

  testWidgets('OS pinning is asked for when chosen, and released on leaving', (
    tester,
  ) async {
    await setPrefs({
      'kiosk_connection': 'c1',
      'kiosk_dashboard': 'd1',
      'kiosk_os_pinning': true,
      'wall_fullscreen_d1': true,
    });
    await pump(tester);
    expect(wake.lockCalls, [true]);
    expect(wake.fullscreenCalls, [true]);

    // A sibling dashboard is allowed, and stays pinned and fullscreen.
    await tester.tap(find.text('Garden'));
    await tester.pumpAndSettle();
    expect(wake.lockCalls, [true], reason: 'kiosk is app-wide');
    expect(wake.fullscreenCalls, [true]);
    expect(find.byKey(const Key('more-menu')), findsNothing);

    await tester.longPress(find.text('My Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(wake.lockCalls, [true, false]);
  });
}
