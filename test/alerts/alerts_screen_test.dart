import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_screen.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show homeBaseTopicProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import '../stored_home.dart';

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

/// Follows the broker's copy as [follow] says and records committed updates.
class _Service extends AlertsService {
  _Service(AppDatabase db, SharedPreferences prefs, this.follow, {this.seedConfig})
      : super(db, prefs, (_) async => null);

  final Future<StreamSubscription<Object?>?> Function() follow;
  AlertsConfig? seedConfig;
  AlertPublishStatus nextStatus = AlertPublishStatus.ok;
  AlertPublishStatus clearStatus = AlertPublishStatus.ok;
  int clearCalls = 0;
  int ensureCalls = 0;
  final committedRules = <AlertsConfig>[];
  final committedConfigs = <AlertsConfig>[];

  @override
  Future<StreamSubscription<Object?>?> followRetained(String connectionId) =>
      follow();

  @override
  Future<AlertPublishStatus> clearRules(String connectionId) async {
    clearCalls++;
    return clearStatus;
  }

  @override
  Future<AlertsConfig> ensure(String connectionId, AppLocalizations l10n) async {
    ensureCalls++;
    return seedConfig ?? _baseConfig;
  }

  @override
  Future<AlertPublishStatus> mutateRules(
      String connectionId, AlertsConfig Function(AlertsConfig) transform) async {
    final cur = seedConfig ?? _baseConfig;
    if (nextStatus != AlertPublishStatus.ok) return nextStatus;
    final next = transform(cur);
    seedConfig = next;
    committedRules.add(next);
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> mutateConfig(
      String connectionId, AlertsConfig Function(AlertsConfig) transform) async {
    final cur = seedConfig ?? _baseConfig;
    if (nextStatus != AlertPublishStatus.ok) return nextStatus;
    final next = transform(cur);
    seedConfig = next;
    committedConfigs.add(next);
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> commitRules(
      String connectionId, AlertsConfig updated) async {
    if (nextStatus != AlertPublishStatus.ok) return nextStatus;
    committedRules.add(updated);
    return AlertPublishStatus.ok;
  }

  @override
  Future<AlertPublishStatus> commitConfig(
      String connectionId, AlertsConfig updated) async {
    if (nextStatus != AlertPublishStatus.ok) return nextStatus;
    committedConfigs.add(updated);
    return AlertPublishStatus.ok;
  }
}

EngineView _engineView({
  HubEnginePhase phase = HubEnginePhase.running,
  int alerts = 2,
  String? alertsRunner = 'engine',
  bool connected = true,
  bool away = false,
}) =>
    EngineView(
      phase: phase,
      connected: connected,
      away: away,
      report: EngineReport(
        version: alerts >= 2 ? '3.21.0' : '3.17.0',
        runningOn: 'hub',
        rulesLoaded: 0,
        rulesUnknown: const [],
        stoppedSelf: phase == HubEnginePhase.stoppedSelf,
        at: DateTime(2026, 12, 21),
        alerts: alerts,
        alertsRunner: alertsRunner,
      ),
    );

Future<_Service> _pump(
  WidgetTester tester,
  Future<StreamSubscription<Object?>?> Function() follow, {
  AlertsConfig? config,
  EngineView? engineView,
  bool online = true,
  List<Z2mDevice> devices = const [],
  _FakeInstaller? installer,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  final service = _Service(db, prefs, follow, seedConfig: config);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storedHome(),
        alertsServiceProvider.overrideWithValue(service),
        alertsConfigProvider.overrideWith((ref, id) => Stream.value(config)),
        alertsBridgeOnlineProvider.overrideWith(
          (ref, id) => Stream.value(online),
        ),
        engineViewProvider.overrideWith(
          (ref, id) => Stream.value(engineView ?? _engineView()),
        ),
        if (installer != null) ...[
          engineInstallerProvider.overrideWith((ref, id) async => installer),
          engineSourceProvider.overrideWith((ref) async => '// engine 3.21.0'),
        ],
        recentAlertsProvider.overrideWith(
          (ref, id) => Stream.value(const <AlertEvent>[]),
        ),
        pushAvailabilityProvider.overrideWith(
          (ref) async => PushAvailability.push,
        ),
        homeBaseTopicProvider.overrideWith((ref, id) => 'zigbee2mqtt'),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, args) => Stream.value(devices),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AlertsScreen(connectionId: 'c1'),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return service;
}

bool _setUpEnabled(WidgetTester tester) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Set up alerts on the hub'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    )
    .enabled;

const _baseConfig = AlertsConfig(
  connectionId: 'c1',
  home: 'My Home',
  base: 'zigbee2mqtt',
  timeZone: 'Asia/Jerusalem',
  vapid: VapidKeys(publicKey: 'PUB', privateJwk: {'d': 'D'}),
);

void main() {
  testWidgets("Set up waits 3 s for the broker's copy before it starts a "
      'new config', (tester) async {
    final copies = StreamController<Object?>();
    addTearDown(copies.close);
    await _pump(tester, () async => copies.stream.listen((_) {}));
    expect(_setUpEnabled(tester), isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(_setUpEnabled(tester), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(_setUpEnabled(tester), isTrue);
  });

  testWidgets('no connection to follow: Set up at once', (tester) async {
    await _pump(tester, () async => null);
    expect(_setUpEnabled(tester), isTrue);
  });

  testWidgets("following fails (no such Home): Set up isn't stuck", (
    tester,
  ) async {
    await _pump(
      tester,
      () => Future.error(StateError('Connection c1 not found')),
    );
    expect(_setUpEnabled(tester), isTrue);
  });

  testWidgets('lists v1 + v2 alerts with scannable reading-limit title', (tester) async {
    final cfg = _baseConfig.copyWith(
      alerts: const [
        AlertRule(
          id: 'a1',
          kind: AlertKind.smoke,
          devices: [AlertDevice(ieee: '0x1', topic: 'zigbee2mqtt/Hall', name: 'Hall')],
        ),
      ],
      v2Alerts: const [
        AlertRule(
          id: 'v2co',
          kind: AlertKind.co,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/CO', name: 'CO detector')],
        ),
        AlertRule(
          id: 'v2voc',
          kind: AlertKind.limit,
          devices: [AlertDevice(ieee: '0xair', topic: 'zigbee2mqtt/Air', name: 'Living air')],
          property: 'voc',
          reading: 'VOC',
          direction: LimitDirection.above,
          limit: 50,
          unit: 'ppb',
        ),
      ],
    );
    await _pump(tester, () async => null, config: cfg);
    expect(find.text('Smoke'), findsOneWidget);
    expect(find.text('Carbon monoxide'), findsOneWidget);
    expect(find.text('VOC above \u206650 ppb\u2069'), findsOneWidget);
    expect(find.text('Living air'), findsOneWidget);
  });

  testWidgets('toggling a v2 rule switch uses mutateRules and shows error SnackBar when away/offline', (tester) async {
    final cfg = _baseConfig.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2co',
          kind: AlertKind.co,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/CO', name: 'CO detector')],
        ),
      ],
    );
    final service = await _pump(tester, () async => null, config: cfg);
    // Tap the rule's Switch (line 175, before the "Notify this phone" SwitchListTile).
    final ruleSwitch = find.byType(Switch).first;
    await tester.tap(ruleSwitch);
    await tester.pump();
    expect(service.committedRules, hasLength(1));
    expect(service.committedRules.single.v2Alerts.single.enabled, isFalse);

    // Away refusal shows SnackBar and doesn't commit.
    service.nextStatus = AlertPublishStatus.away;
    await tester.tap(ruleSwitch);
    await tester.pump();
    expect(service.committedRules, hasLength(1));
    expect(find.text('Connect at home to change alerts.'), findsOneWidget);
  });

  testWidgets('Set up clears orphaned retained rules first and aborts with SnackBar when offline', (tester) async {
    final service = await _pump(tester, () async => null);
    service.clearStatus = AlertPublishStatus.offline;
    await tester.tap(find.text('Set up alerts on the hub'));
    await tester.pump();
    expect(service.clearCalls, 1);
    expect(service.ensureCalls, 0);
    expect(find.text('Not connected to the hub'), findsOneWidget);
  });

  testWidgets('suggests CO (not limit) and tapping Turn on commits v2Alerts + v2Text', (tester) async {
    final devices = [
      Z2mDevice(
        ieeeAddress: '0xco',
        friendlyName: 'Hallway CO',
        type: 'EndDevice',
        rawExposes: const [
          {'type': 'binary', 'name': 'carbon_monoxide', 'property': 'carbon_monoxide', 'access': 1},
          {'type': 'numeric', 'name': 'co', 'property': 'co', 'access': 1, 'unit': 'ppm'},
        ],
      ),
      Z2mDevice(
        ieeeAddress: '0xair',
        friendlyName: 'Air box',
        type: 'EndDevice',
        rawExposes: const [
          {'type': 'numeric', 'name': 'voc', 'property': 'voc', 'access': 1, 'unit': 'ppb'},
        ],
      ),
    ];
    final service = await _pump(tester, () async => null, config: _baseConfig, devices: devices);
    expect(find.text('Carbon monoxide'), findsOneWidget);
    expect(find.text('Reading limit'), findsNothing);
    await tester.tap(find.text('Turn on'));
    await tester.pump();
    expect(service.committedRules, hasLength(1));
    expect(service.committedRules.single.v2Alerts.single.kind, AlertKind.co);
    expect(AlertsService.hasAllV2Texts(service.committedRules.single.v2Text), isTrue);
  });

  testWidgets('shows warning card with Update hub when v2Alerts exist on outdated Engine and tapping invokes installer', (tester) async {
    final cfg = _baseConfig.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2co',
          kind: AlertKind.co,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/CO', name: 'CO')],
        ),
      ],
    );
    final installer = _FakeInstaller();
    await _pump(
      tester,
      () async => null,
      config: cfg,
      engineView: _engineView(alerts: 0, alertsRunner: null),
      installer: installer,
    );
    expect(find.byKey(const Key('alerts-v2-hub-warning')), findsOneWidget);
    final btn = find.byKey(const Key('alerts-update-hub'));
    expect(btn, findsOneWidget);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(installer.installedSources, ['// engine 3.21.0']);
    expect(find.text('The alerts flow on the hub is up to date'), findsOneWidget);
  });

  testWidgets('stoppedSelf with alerts=2 does not show Node-RED warning', (tester) async {
    final cfg = _baseConfig.copyWith(
      v2Alerts: const [
        AlertRule(
          id: 'v2co',
          kind: AlertKind.co,
          devices: [AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/CO', name: 'CO')],
        ),
      ],
    );
    await _pump(
      tester,
      () async => null,
      config: cfg,
      engineView: _engineView(phase: HubEnginePhase.stoppedSelf, alerts: 2, alertsRunner: 'engine'),
    );
    expect(find.byKey(const Key('alerts-v2-hub-warning')), findsNothing);
  });

  testWidgets('an Engine restart (offline heartbeat, report "starting") is not "paused"', (tester) async {
    await _pump(
      tester,
      () async => null,
      config: _baseConfig,
      online: false,
      engineView: _engineView(alerts: 2, alertsRunner: 'starting'),
    );
    expect(find.textContaining('Alerts are paused'), findsNothing);
  });

  testWidgets('the Engine paused past its grace shows "paused"', (tester) async {
    await _pump(
      tester,
      () async => null,
      config: _baseConfig,
      engineView: _engineView(phase: HubEnginePhase.paused, alerts: 2, alertsRunner: 'engine'),
    );
    expect(find.textContaining('Alerts are paused'), findsOneWidget);
  });
}
