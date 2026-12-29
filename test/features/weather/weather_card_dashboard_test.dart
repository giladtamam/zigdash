// Where the weather card shows on the dashboards screen
// (docs/design/weather-card.md, "Where it shows"). A fake fetcher stands in
// for MET: no test calls it.
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/engine/automations_repo.dart' show Town;
import 'package:zigdash/features/dashboards/screens/dashboards_screen.dart';
import 'package:zigdash/features/dashboards/wall_display.dart';
import 'package:zigdash/features/devices/device_state_refresher.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/weather/weather_card.dart';
import 'package:zigdash/features/weather/weather_provider.dart';
import 'package:zigdash/features/weather/weather_source.dart';
import 'package:zigdash/features/weather/weather_store.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../kiosk/kiosk_test.dart' show FakeKioskPinStore;

final _stamp = DateTime(2026, 10, 12);
final _now = DateTime.utc(2026, 12, 28, 6, 30);
const _haifa = Town(name: 'Haifa, IL', lat: 32.79, lon: 34.99);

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
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) {}
}

class _Wake extends ScreenWake {
  @override
  Future<void> keepOn(bool on) async {}
  @override
  Future<void> fullscreen(bool on) async {}
  @override
  Future<void> dim(bool on) async {}
  @override
  Future<bool> lockTask(bool on) async => true;
}

void main() {
  late SharedPreferences prefs;
  var asked = 0;

  Future<void> setPrefs(Map<String, Object> values, {bool on = true}) async {
    SharedPreferences.setMockInitialValues(values);
    prefs = await SharedPreferences.getInstance();
    final store = WeatherStore(prefs);
    await store.setTown('c1', _haifa);
    await store.setOn('c1', on);
    await store.setCache(
      'c1',
      WeatherCache(
        lat: _haifa.lat,
        lon: _haifa.lon,
        forecast: WeatherForecast(
          hours: [WeatherHour(time: DateTime.utc(2026, 12, 28, 6), temperature: 17, humidity: 63, symbol: 'cloudy')],
          highs: const {'2026-12-29': 19},
        ),
        fetchedAt: _now,
        expires: _now.add(const Duration(minutes: 20)),
      ),
    );
  }

  setUp(() async {
    asked = 0;
    await setPrefs({'analytics_consent': true});
  });

  Widget app({Connection? home, List<Dashboard>? dashboards}) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          kioskPinStoreProvider.overrideWithValue(FakeKioskPinStore()),
          analyticsSinkProvider.overrideWithValue(_Sink()),
          analyticsAvailableProvider.overrideWithValue(true),
          screenWakeProvider.overrideWithValue(_Wake()),
          weatherClockProvider.overrideWithValue(() => _now),
          weatherOffsetProvider.overrideWithValue((_) => Duration.zero),
          weatherFetchProvider.overrideWithValue(({required lat, required lon, required now, lastModified}) {
            asked++;
            return Completer<WeatherAnswer>().future;
          }),
          appDatabaseProvider.overrideWith((ref) {
            final db = AppDatabase.test(NativeDatabase.memory());
            ref.onDispose(db.close);
            return db;
          }),
          connectionsStreamProvider.overrideWith((ref) => Stream.value([home ?? _home])),
          connectionByIdProvider.overrideWith((ref, _) => Future.value(home ?? _home)),
          dashboardsForConnectionProvider.overrideWith(
            (ref, _) => Stream.value(dashboards ?? [_dash('d1', 'Living'), _dash('d2', 'Garden')]),
          ),
          sectionsForDashboardProvider.overrideWith((ref, _) => Stream<List<Section>>.value(const [])),
          panelsForDashboardProvider.overrideWith((ref, _) => Stream<List<Panel>>.value(const [])),
          connectionStatusProvider.overrideWith((ref, _) => Stream.value(MqttStatus.connected)),
          mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
          alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
          deviceStateRefresherProvider.overrideWith((ref, _) => Completer<DeviceStateRefresher>().future),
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
    Size size = const Size(412, 915),
    Connection? home,
    List<Dashboard>? dashboards,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(home: home, dashboards: dashboards));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Finder card() => find.byKey(const Key('weather-card'));

  testWidgets('first in the body column, pinned above the tab content', (tester) async {
    await pump(tester);
    expect(card(), findsOneWidget);
    final column = tester.widget<Column>(
      find.ancestor(of: find.byType(WeatherCard), matching: find.byType(Column)).first,
    );
    expect(column.children.first, isA<WeatherCard>());
    expect(find.ancestor(of: card(), matching: find.byType(TabBarView)), findsNothing);
    expect(find.ancestor(of: card(), matching: find.byType(Scrollable)), findsNothing, reason: 'it does not scroll away');
    expect(tester.getRect(card()).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(TabBarView)).dy));
    expect(tester.getSize(card()).height, 88);
    expect(asked, 0, reason: 'the kept answer is fresh');
  });

  testWidgets('hidden when switched off', (tester) async {
    await setPrefs({'analytics_consent': true}, on: false);
    await pump(tester);
    expect(find.byType(TabBarView), findsOneWidget);
    expect(card(), findsNothing);
  });

  testWidgets('hidden in Edit mode, back when it ends', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('more-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more-menu-edit')));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    expect(card(), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(card(), findsOneWidget);
  });

  testWidgets('hidden on the empty-dashboards screen', (tester) async {
    await pump(tester, dashboards: const []);
    expect(find.text('Add dashboard'), findsOneWidget);
    expect(card(), findsNothing);
  });

  testWidgets('hidden in the demo home', (tester) async {
    // A tablet: the demo banner's own row is too wide for the test font
    // on a phone.
    await pump(tester, size: const Size(1280, 800), home: _home.copyWith(host: demoHost));
    expect(find.byType(TabBarView), findsOneWidget);
    expect(card(), findsNothing);
    expect(asked, 0);
  });

  testWidgets('hidden when the window is 480 dp high or less', (tester) async {
    await pump(tester, size: const Size(915, 480));
    expect(find.byType(TabBarView), findsOneWidget);
    expect(card(), findsNothing);
    await pump(tester, size: const Size(915, 481));
    expect(card(), findsOneWidget);
  });

  testWidgets('shown in kiosk', (tester) async {
    await setPrefs({'analytics_consent': true, 'kiosk_connection': 'c1', 'kiosk_dashboard': 'd1'});
    await pump(tester, size: const Size(1280, 800));
    expect(find.byKey(const Key('more-menu')), findsNothing, reason: 'kiosk is on');
    expect(card(), findsOneWidget);
    expect(tester.getSize(card()).height, 120);
  });
}
