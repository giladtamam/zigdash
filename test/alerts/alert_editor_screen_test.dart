import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_editor_screen.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show homeBaseTopicProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _config = AlertsConfig(
  connectionId: 'c1',
  home: 'My Home',
  base: 'zigbee2mqtt',
  timeZone: 'Asia/Jerusalem',
  vapid: VapidKeys(publicKey: 'PUB', privateJwk: {'d': 'D'}),
);

class _NoopLink implements HubLink {
  @override
  bool get connected => true;
  @override
  Stream<String> listen(String topic) => const Stream.empty();
  @override
  void publish(String topic, String payload, {bool retain = false}) {}
  @override
  Future<bool> ready(String topic) async => true;
}

class _FakeInstaller extends EngineInstaller {
  _FakeInstaller() : super(_NoopLink(), base: 'zigbee2mqtt');
  final installedSources = <String>[];
  @override
  Future<(HubAnswer, String?)> install(String source) async {
    installedSources.add(source);
    return (HubAnswer.ok, null);
  }
}

class _FakeService extends AlertsService {
  _FakeService(AppDatabase db, SharedPreferences prefs, {this.seedConfig})
      : super(db, prefs, (_) async => null);

  AlertsConfig? seedConfig;
  final commits = <(String, AlertsConfig)>[];

  @override
  Future<AlertPublishStatus> mutateConfig(
      String connectionId, AlertsConfig Function(AlertsConfig) transform) async {
    final next = transform(seedConfig ?? _config);
    seedConfig = next;
    commits.add(('config', next));
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> mutateRules(
      String connectionId, AlertsConfig Function(AlertsConfig) transform) async {
    final next = transform(seedConfig ?? _config);
    seedConfig = next;
    commits.add(('rules', next));
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> mutateBoth(
      String connectionId, AlertsConfig Function(AlertsConfig) transform) async {
    final next = transform(seedConfig ?? _config);
    seedConfig = next;
    commits.add(('both', next));
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> commitConfig(
      String connectionId, AlertsConfig updated) async {
    commits.add(('config', updated));
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> commitRules(
      String connectionId, AlertsConfig updated) async {
    commits.add(('rules', updated));
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> commitBoth(
      String connectionId, AlertsConfig updated) async {
    commits.add(('both', updated));
    return AlertPublishStatus.ok;
  }
}

EngineView _engine({
  HubEnginePhase phase = HubEnginePhase.running,
  int alerts = 2,
  String? runner = 'engine',
  bool connected = true,
  bool away = false,
  bool withReport = true,
}) =>
    EngineView(
      phase: phase,
      connected: connected,
      away: away,
      report: withReport
          ? EngineReport(
              version: alerts >= 2 ? '3.21.0' : '3.17.0',
              runningOn: 'hub',
              rulesLoaded: 0,
              rulesUnknown: const [],
              stoppedSelf: phase == HubEnginePhase.stoppedSelf,
              at: DateTime(2026, 12, 21),
              alerts: alerts,
              alertsRunner: runner,
            )
          : null,
    );

final _moesCo = Z2mDevice(
  ieeeAddress: '0xco',
  friendlyName: 'Hallway CO',
  type: 'EndDevice',
  rawExposes: const [
    {'type': 'binary', 'name': 'carbon_monoxide', 'property': 'carbon_monoxide', 'access': 1},
    {'type': 'numeric', 'name': 'co', 'property': 'co', 'access': 1, 'unit': 'ppm'},
    {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%'},
  ],
);

final _tuyaAir = Z2mDevice(
  ieeeAddress: '0xair',
  friendlyName: 'Air sensor',
  type: 'EndDevice',
  rawExposes: const [
    {'type': 'numeric', 'name': 'temperature', 'property': 'temperature', 'access': 1, 'unit': '°C'},
    {'type': 'numeric', 'name': 'humidity', 'property': 'humidity', 'access': 1, 'unit': '%'},
    {'type': 'numeric', 'name': 'co2', 'property': 'co2', 'access': 1, 'unit': 'ppm'},
    {'type': 'numeric', 'name': 'voc', 'property': 'voc', 'access': 1, 'unit': 'ppb'},
    {'type': 'numeric', 'name': 'formaldehyd', 'property': 'formaldehyd', 'access': 1, 'unit': 'mg/m³'},
    {'type': 'numeric', 'name': 'pm25', 'property': 'pm25', 'access': 1, 'unit': 'µg/m³'},
    // Writable config knob without category: must be excluded from alertReadingsOf.
    {'type': 'numeric', 'name': 'reporting_interval', 'property': 'reporting_interval', 'access': 3, 'unit': 's'},
  ],
);

/// A device page at /device that pushes the editor, as Notify me… does.
Future<(GoRouter, _FakeService)> _pump(
  WidgetTester tester,
  Stream<AlertsConfig?> config, {
  AlertsConfig? seedConfig,
  String? route,
  List<Z2mDevice> devices = const [],
  EngineView? engineView,
  bool online = true,
  Locale? locale,
  _FakeInstaller? installer,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  final service = _FakeService(db, prefs, seedConfig: seedConfig);
  final router = GoRouter(
    initialLocation: '/device',
    routes: [
      GoRoute(path: '/device', builder: (_, _) => const Text('Device page')),
      GoRoute(
        path: '/settings/home/:id/alerts/:alertId',
        builder: (_, state) => AlertEditorScreen(
          connectionId: state.pathParameters['id']!,
          alertId: state.pathParameters['alertId']!,
          kind: state.uri.queryParameters['kind'],
          ieee: state.uri.queryParameters['ieee'],
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        alertsServiceProvider.overrideWithValue(service),
        alertsConfigProvider.overrideWith((ref, id) => config),
        alertsBridgeOnlineProvider.overrideWith((ref, id) => Stream.value(online)),
        engineViewProvider.overrideWith(
          (ref, id) => Stream.value(engineView ?? _engine()),
        ),
        if (installer != null) ...[
          engineInstallerProvider.overrideWith((ref, id) async => installer),
          engineSourceProvider.overrideWith((ref) async => '// engine 3.21.0'),
        ],
        homeBaseTopicProvider.overrideWith((ref, id) => 'zigbee2mqtt'),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, args) => Stream.value(devices),
        ),
      ],
      child: MaterialApp.router(
        locale: locale,
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  router.push(route ?? Routes.homeAlertFor('c1', 'contact', '0x01'));
  await tester.pumpAndSettle();
  return (router, service);
}

void main() {
  test('alertKindFor & alertReadingsOf classify Moes ZC-HM and Tuya TS0601 cleanly', () {
    final coProfile = classifyExposes(_moesCo.rawExposes);
    expect(alertKindFor(coProfile), 'co');
    expect(alertKindsOf(coProfile), containsAll([AlertKind.co, AlertKind.limit, AlertKind.battery]));

    final airProfile = classifyExposes(_tuyaAir.rawExposes);
    expect(alertKindFor(airProfile), 'limit');
    final props = [for (final f in alertReadingsOf(airProfile)) f.property];
    expect(props, containsAll(['temperature', 'humidity', 'co2', 'voc', 'formaldehyd', 'pm25']));
    expect(props, isNot(contains('reporting_interval')));

    expect(parseAlertLimit('0,08', commaDecimal: true), 0.08);
    expect(parseAlertLimit('0.085', commaDecimal: true), 0.085);
    expect(parseAlertLimit('-5,5', commaDecimal: true), -5.5);
    expect(parseAlertLimit('1.000', commaDecimal: true), isNull);
    expect(parseAlertLimit('2.500', commaDecimal: true), isNull);
    expect(parseAlertLimit('1,000.5', commaDecimal: true), isNull);
    expect(parseAlertLimit('1,2,3', commaDecimal: true), isNull);
    expect(parseAlertLimit('1,000', commaDecimal: false), isNull);
    expect(parseAlertLimit('0.08', commaDecimal: false), 0.08);
    expect(parseAlertLimit(''), isNull);
    expect(parseAlertLimit('abc'), isNull);
  });

  testWidgets('with alerts set up, the editor opens', (tester) async {
    await _pump(tester, Stream.value(_config));
    expect(find.byType(AlertEditorScreen), findsOneWidget);
  });

  testWidgets('a Home without alerts: the editor goes back, never stays '
      'empty', (tester) async {
    final (router, _) = await _pump(tester, Stream.value(null));
    expect(find.byType(AlertEditorScreen, skipOffstage: false), findsNothing);
    expect(find.text('Device page'), findsOneWidget);
    expect(router.state.uri.path, '/device');
  });

  testWidgets('alerts turned off on another phone while editing: back, '
      'without an error', (tester) async {
    final config = StreamController<AlertsConfig?>();
    addTearDown(config.close);
    config.add(_config);
    final (router, _) = await _pump(tester, config.stream);
    expect(find.byType(AlertEditorScreen), findsOneWidget);
    config.add(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertEditorScreen, skipOffstage: false), findsNothing);
    expect(router.state.uri.path, '/device');
  });

  testWidgets('Tuya TS0601 limit editor accepts German comma 0,08 in de locale and saves via mutateRules', (tester) async {
    final (_, service) = await _pump(
      tester,
      Stream.value(_config),
      route: Routes.homeAlertFor('c1', 'limit', '0xair'),
      devices: [_tuyaAir],
      locale: const Locale('de'),
    );
    await tester.tap(find.text('Formaldehyd'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('alert-limit-value')), '0,08');
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(service.commits, hasLength(1));
    expect(service.commits.single.$1, 'rules');
    final saved = service.commits.single.$2;
    expect(saved.v2Alerts.single.property, 'formaldehyd');
    expect(saved.v2Alerts.single.limit, 0.08);
    expect(saved.v2Alerts.single.unit, 'mg/m³');
    expect(AlertsService.hasAllV2Texts(saved.v2Text), isTrue);
  });

  testWidgets('English locale rejects "1,000" instead of silently saving 1.0', (tester) async {
    await _pump(
      tester,
      Stream.value(_config),
      route: Routes.homeAlertFor('c1', 'limit', '0xair'),
      devices: [_tuyaAir],
      locale: const Locale('en'),
    );
    await tester.enterText(find.byKey(const Key('alert-limit-value')), '1,000');
    await tester.pump();
    expect(
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
      isNull,
    );
  });

  testWidgets('editing an existing limit rule when devices list is empty does not crash and deleting uses mutateRules', (tester) async {
    final cfg = _config.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2voc',
          kind: AlertKind.limit,
          devices: [AlertDevice(ieee: '0xair', topic: 'zigbee2mqtt/Air', name: 'Air sensor')],
          property: 'voc',
          reading: 'VOC',
          direction: LimitDirection.above,
          limit: 50,
          unit: 'ppb',
        ),
      ],
    );
    final (_, service) = await _pump(
      tester,
      Stream.value(cfg),
      seedConfig: cfg,
      route: Routes.homeAlertEdit('c1', 'v2voc'),
      devices: const [],
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Air sensor'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(service.commits.single.$1, 'rules');
    expect(service.commits.single.$2.v2Alerts, isEmpty);
  });

  testWidgets('German: an existing 1.125 limit shows as 1,125 and saves unchanged', (tester) async {
    final cfg = _config.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2form',
          kind: AlertKind.limit,
          devices: [AlertDevice(ieee: '0xair', topic: 'zigbee2mqtt/Air', name: 'Air sensor')],
          property: 'formaldehyd',
          reading: 'Formaldehyd',
          direction: LimitDirection.above,
          limit: 1.125,
          unit: 'mg/m³',
        ),
      ],
    );
    final (_, service) = await _pump(
      tester,
      Stream.value(cfg),
      seedConfig: cfg,
      route: Routes.homeAlertEdit('c1', 'v2form'),
      devices: [_tuyaAir],
      locale: const Locale('de'),
    );
    final field = tester.widget<TextField>(find.byKey(const Key('alert-limit-value')));
    expect(field.controller!.text, '1,125');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(service.commits.single.$2.v2Alerts.single.limit, 1.125);
  });

  testWidgets('re-saving an existing rule refreshes renamed device topic and name by IEEE', (tester) async {
    final cfg = _config.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2co',
          kind: AlertKind.co,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/Old CO', name: 'Old CO')],
        ),
      ],
    );
    final (_, service) = await _pump(
      tester,
      Stream.value(cfg),
      seedConfig: cfg,
      route: Routes.homeAlertEdit('c1', 'v2co'),
      devices: [_moesCo], // IEEE 0xco now named "Hallway CO"
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final savedDevice = service.commits.single.$2.v2Alerts.single.devices.single;
    expect(savedDevice.name, 'Hallway CO');
    expect(savedDevice.topic, 'zigbee2mqtt/Hallway CO');
  });

  testWidgets('switching an existing rule across v1 <-> v2 commits both topics', (tester) async {
    final cfg = _config.copyWith(
      alerts: const [
        AlertRule(
          id: 'r1',
          kind: AlertKind.battery,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO')],
        ),
      ],
    );
    final (_, service) = await _pump(
      tester,
      Stream.value(cfg),
      seedConfig: cfg,
      route: Routes.homeAlertEdit('c1', 'r1'),
      devices: [_moesCo],
    );
    await tester.tap(find.text('Carbon monoxide'));
    await tester.pump();
    await tester.tap(find.text('Hallway CO'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(service.commits.single.$1, 'both');
    expect(service.commits.single.$2.alerts, isEmpty);
    expect(service.commits.single.$2.v2Alerts.single.kind, AlertKind.co);
  });

  group('hub readiness in AlertEditorScreen', () {
    testWidgets('outdated Engine blocks Save and Update hub invokes installer', (tester) async {
      final installer = _FakeInstaller();
      await _pump(
        tester,
        Stream.value(_config),
        route: Routes.homeAlertFor('c1', 'co', '0xco'),
        devices: [_moesCo],
        engineView: _engine(alerts: 0, runner: null),
        installer: installer,
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsOneWidget);
      expect(find.byKey(const Key('alert-editor-update-hub')), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('alert-editor-update-hub')));
      await tester.pumpAndSettle();
      expect(installer.installedSources, ['// engine 3.21.0']);
      expect(find.text('The alerts flow on the hub is up to date'), findsOneWidget);
    });

    testWidgets('nodeRedRunning blocks Save with banner', (tester) async {
      await _pump(
        tester,
        Stream.value(_config),
        route: Routes.homeAlertFor('c1', 'co', '0xco'),
        devices: [_moesCo],
        engineView: _engine(alerts: 2, runner: 'node_red'),
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNull,
      );
    });

    testWidgets('away blocks Save and Delete with banner', (tester) async {
      final existingCfg = _config.copyWith(
        v2Alerts: const [
          AlertRule(
            id: 'v2co',
            kind: AlertKind.co,
            devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO')],
          ),
        ],
      );
      await _pump(
        tester,
        Stream.value(existingCfg),
        seedConfig: existingCfg,
        route: Routes.homeAlertEdit('c1', 'v2co'),
        devices: [_moesCo],
        engineView: _engine(away: true),
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsOneWidget);
      expect(find.text('Connect at home to change alerts.'), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.delete_outline)).onPressed,
        isNull,
      );
    });

    testWidgets('offline blocks Save and Delete with banner', (tester) async {
      final existingCfg = _config.copyWith(
        v2Alerts: const [
          AlertRule(
            id: 'v2co',
            kind: AlertKind.co,
            devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO')],
          ),
        ],
      );
      await _pump(
        tester,
        Stream.value(existingCfg),
        seedConfig: existingCfg,
        route: Routes.homeAlertEdit('c1', 'v2co'),
        devices: [_moesCo],
        engineView: _engine(connected: false),
        online: false,
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsOneWidget);
      expect(find.text('Not connected to the hub'), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.delete_outline)).onPressed,
        isNull,
      );
    });

    testWidgets('checking blocks Save with Checking your hub banner', (tester) async {
      await _pump(
        tester,
        Stream.value(_config),
        route: Routes.homeAlertFor('c1', 'co', '0xco'),
        devices: [_moesCo],
        engineView: _engine(phase: HubEnginePhase.checking, withReport: false),
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsOneWidget);
      expect(find.text('Checking your hub…'), findsOneWidget);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNull,
      );
    });

    testWidgets('starting with alerts=2 allows Save', (tester) async {
      await _pump(
        tester,
        Stream.value(_config),
        route: Routes.homeAlertFor('c1', 'co', '0xco'),
        devices: [_moesCo],
        engineView: _engine(alerts: 2, runner: 'starting'),
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsNothing);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNotNull,
      );
    });

    testWidgets('stoppedSelf with alerts=2 allows Save', (tester) async {
      await _pump(
        tester,
        Stream.value(_config),
        route: Routes.homeAlertFor('c1', 'co', '0xco'),
        devices: [_moesCo],
        engineView: _engine(phase: HubEnginePhase.stoppedSelf, alerts: 2, runner: 'engine'),
      );
      expect(find.byKey(const Key('alert-editor-blocked')), findsNothing);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed,
        isNotNull,
      );
    });
  });
}
