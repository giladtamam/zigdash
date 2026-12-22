// What a home connected through Zigbee2MQTT's page is not offered
// (docs/design/plus-all-z2m.md, Scope): gates, Alerts and Chat stay with
// homes on their broker (and Home Assistant homes), even with the Engine
// running on the page home. History is read over the page since stage 4. Each row of the Scope table: there
// on a broker home and a Home Assistant home, gone on the page home.

import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_providers.dart' show EngineView, engineViewProvider;
import 'package:zigdash/engine/engine_status.dart' show HubEnginePhase;
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_hint_card.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_screen.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/features/chat/chat_linker.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_setup_entry.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/history/history_service.dart';
import 'package:zigdash/features/history/history_sheet.dart';
import 'package:zigdash/features/history/history_sync.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/device_sheet.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/home_settings_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/mqtt/providers/not_page_provider.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_setup.dart';
import 'package:zigdash/shortcuts/add_tile_button.dart';

import '../mqtt/fake_z2m_page.dart';

enum _Kind {
  broker(ConnectionTransport.mqtt, true),
  homeAssistant(ConnectionTransport.homeAssistant, true),
  page(ConnectionTransport.z2mPage, false);

  const _Kind(this.transport, this.offered);
  final ConnectionTransport transport;

  /// Gates and Alerts are offered here.
  final bool offered;
  Matcher get shown => offered ? findsOneWidget : findsNothing;
}

const _relayExposes = [
  {
    'type': 'switch',
    'features': [
      {'type': 'binary', 'name': 'state', 'property': 'state', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF'},
    ],
  },
];

const _relay = Z2mDevice(
  friendlyName: 'Gate relay',
  type: 'Router',
  ieeeAddress: '0x04',
  rawExposes: _relayExposes,
);

const _door = Z2mDevice(
  friendlyName: 'Back door',
  type: 'EndDevice',
  ieeeAddress: '0x03',
  powerSource: 'Battery',
  rawExposes: [
    {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1},
    {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
  ],
);

Connection _row(_Kind kind) => Connection(
  transport: kind.transport,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.10',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Future<void> _settle(WidgetTester tester, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The Home's connection: for the page home a real one over a fake page
/// whose Engine runs and answers on the door.
Future<MqttManager> _manager(WidgetTester tester, _Kind kind) async {
  final MqttManager mgr;
  if (kind == _Kind.page) {
    final page = FakeZ2mPage()..install(doorEngineSource('4.0.0'));
    mgr = page.manager(id: 'c1');
    unawaited(mgr.connect());
    await tester.pump();
    await _settle(tester);
    expect(mgr.doorState, PageDoorState.open, reason: 'the Engine runs on this page home');
  } else {
    mgr = MqttManager(
      config: BrokerConfig(
        id: 'c1',
        host: '192.168.1.10',
        port: 1883,
        protocol: MqttProtocol.tcp,
        transport: kind.transport,
      ),
      password: '',
    );
  }
  addTearDown(mgr.dispose);
  return mgr;
}

/// [home] in a Home whose connection is up, as under the app's shell: the
/// stored Home is known from the first frame ([stored] says otherwise).
Future<void> _pump(
  WidgetTester tester,
  MqttManager mgr,
  Widget home, {
  List<Override> overrides = const [],
  FutureOr<Connection?> Function()? stored,
}) async {
  final kind = _Kind.values.firstWhere((k) => k.transport == mgr.config.transport);
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mqttManagerProvider.overrideWith((ref, _) async => mgr),
        connectionByIdProvider.overrideWith((ref, _) => stored == null ? _row(kind) : stored()),
        ...overrides,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (_, ref, _) {
            ref.watch(mqttManagerProvider('c1'));
            return home;
          },
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// The sheet of a relay's tile.
Widget _relaySheet() {
  final config = DeviceTileConfig(profile: classifyExposes(_relayExposes));
  final panel = Panel(
    id: 'p1',
    dashboardId: 'd1',
    name: 'Gate',
    type: PanelType.device,
    topic: 'set',
    subscribeTopic: '',
    topicPrefixOverride: 'zigbee2mqtt/Gate',
    qos: 1,
    retain: false,
    width: PanelWidth.wide,
    sortOrder: 0,
    config: config.encode(),
    mergeFlags: 0,
    createdAt: DateTime(2026, 11, 30),
    updatedAt: DateTime(2026, 11, 30),
    deviceIeee: '0x04',
  );
  return Scaffold(
    body: DeviceSheet(
      connectionId: 'c1',
      publishTopic: 'zigbee2mqtt/Gate/set',
      subscribeTopic: 'zigbee2mqtt/Gate',
      panel: panel,
      config: config,
    ),
  );
}

/// A page home's connection that keeps every topic asked of it.
class _SpyPageManager extends MqttManager {
  _SpyPageManager(FakeZ2mPage page)
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'hub.test',
          port: 8080,
          protocol: MqttProtocol.ws,
          transport: ConnectionTransport.z2mPage,
        ),
        password: '',
        clientIdOverride: 'zd-test',
        now: page.now,
        clientFactory: (config, clientId, {host}) => Z2mFrontendClient(
          Uri(scheme: 'ws', host: 'hub.test', port: 8080, path: '/api'),
          clientId,
          connector: page.connect,
        ),
        watchCert: (mc.MqttClient _, BrokerConfig _, void Function() _) {},
      );

  final asked = <String>[];

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    asked.add(pattern);
    return super.subscribe(pattern);
  }
}

/// What [notPage] and [pageNotKnown] said at every build.
class _Probe extends ConsumerWidget {
  const _Probe(this.said);
  final List<(bool notPage, bool notKnown)> said;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    said.add((notPage(ref, 'c1'), pageNotKnown(ref, 'c1')));
    return const SizedBox.shrink();
  }
}

class _HistorySpy implements HistoryService {
  final published = <String>[];
  @override
  Future<bool> publishConfig(String connectionId, {String? current}) async {
    published.add(connectionId);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  List<Override> devicePage(List<Z2mDevice> devices) {
    final db = AppDatabase.test(NativeDatabase.memory());
    return [
      homeGateGuardProvider.overrideWith((ref, _) async => HomeGateGuard.fixed(HomeGates())),
      homeGatesProvider.overrideWith((ref, _) => Stream.value(HomeGatesView(HomeGates(), const {}))),
      sharedPreferencesProvider.overrideWithValue(prefs),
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
              'Back door': (payload: '{"contact":true,"battery":80}', at: DateTime(2026, 9, 27)),
              'Gate relay': (payload: '{"state":"OFF"}', at: DateTime(2026, 9, 27)),
            },
          ))),
      availabilityConfigProvider.overrideWith((ref, _) => Stream.value(AvailabilityConfig.unknown)),
      deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
      unassignedDevicesProvider.overrideWith((ref, _) => AsyncValue.data(devices)),
    ];
  }

  for (final kind in _Kind.values) {
    group('${kind.name} home', () {
      testWidgets("gates: a relay's page offers \"This relay opens a gate\": ${kind.offered}", (tester) async {
        final mgr = await _manager(tester, kind);
        await _pump(tester, mgr, const DevicePage(connectionId: 'c1', ieee: '0x04'),
            overrides: devicePage(const [_relay]));
        expect(find.text('Gate relay'), findsWidgets);
        expect(find.text('This relay opens a gate'), kind.shown);
      });

      testWidgets("gates: a relay tile's sheet offers it: ${kind.offered}", (tester) async {
        final mgr = await _manager(tester, kind);
        await _pump(
          tester,
          mgr,
          _relaySheet(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            homeGatesProvider.overrideWith((ref, _) => Stream.value(HomeGatesView(HomeGates(), const {}))),
            panelValueProvider.overrideWith((ref, _) => Stream.value('{"state":"OFF"}')),
          ],
        );
        expect(find.text('Gate'), findsOneWidget);
        expect(find.text('This relay opens a gate'), kind.shown);
      });

      testWidgets('Alerts: "Notify me…" on a sensor\'s page: ${kind.offered}', (tester) async {
        AddShortcutButton.debugAvailable = true;
        addTearDown(() => AddShortcutButton.debugAvailable = null);
        final mgr = await _manager(tester, kind);
        await _pump(tester, mgr, const DevicePage(connectionId: 'c1', ieee: '0x03'),
            overrides: devicePage(const [_door]));
        expect(find.text('Back door'), findsWidgets);
        expect(find.byIcon(Icons.notifications_outlined), kind.shown);
      });

      testWidgets('Alerts: no "Notify me…" on an iPhone: ${kind.offered}', (tester) async {
        AddShortcutButton.debugAvailable = true;
        addTearDown(() => AddShortcutButton.debugAvailable = null);
        final mgr = await _manager(tester, kind);
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await _pump(tester, mgr, const DevicePage(connectionId: 'c1', ieee: '0x03'),
              overrides: devicePage(const [_door]));
          expect(find.text('Back door'), findsWidgets);
          expect(find.byIcon(Icons.notifications_outlined), findsNothing);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });

      testWidgets('Alerts: the pointer on the Automations tab: ${kind.offered}', (tester) async {
        final mgr = await _manager(tester, kind);
        await _pump(
          tester,
          mgr,
          const Scaffold(body: AlertsHintCard(connectionId: 'c1')),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
          ],
        );
        expect(find.byKey(const Key('alerts-hint')), kind.shown);
      });

      testWidgets("Alerts and Chat: the rows in the Home's settings: ${kind.offered}", (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final mgr = await _manager(tester, kind);
        await _pump(
          tester,
          mgr,
          const HomeSettingsScreen(connectionId: 'c1'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            connectionsStreamProvider.overrideWith((ref) => Stream.value([_row(kind)])),
            homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
            remoteHomeProvider.overrideWith((ref, _) async => null),
            founderStatusProvider.overrideWith((ref, _) async => null),
            // The Play build with Pro: Chat is offered wherever it fits.
            chatOfferedProvider.overrideWithValue(true),
            proStatusProvider.overrideWithValue(ProStatus.unlocked),
          ],
        );
        expect(find.text('Automations'), findsOneWidget);
        final alerts = find.widgetWithText(ListTile, 'Alerts');
        final chat = find.byKey(const Key('home-chat'));
        debugDefaultTargetPlatformOverride = null;
        expect(alerts, kind.shown);
        // Chat stays with a home on its broker (peopleFits), also now that
        // Remote reaches the others (stage 3).
        expect(chat, kind == _Kind.broker ? findsOneWidget : findsNothing);
        // Remote: a broker home and a page home; a Home Assistant home
        // only once Zigbee2MQTT was seen on it, and none was here.
        expect(
          find.byKey(const Key('home-remote'), skipOffstage: false),
          kind == _Kind.homeAssistant ? findsNothing : findsOneWidget,
        );
      });

      testWidgets('Alerts: the screen ${kind.offered ? 'sets alerts up' : 'asks for the broker instead'}', (
        tester,
      ) async {
        final mgr = await _manager(tester, kind);
        final db = AppDatabase.test(NativeDatabase.memory());
        addTearDown(db.close);
        final service = AlertsService(db, prefs, (_) async => mgr);
        await _pump(
          tester,
          mgr,
          const AlertsScreen(connectionId: 'c1'),
          overrides: [
            alertsServiceProvider.overrideWithValue(service),
            alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
            alertsBridgeOnlineProvider.overrideWith((ref, _) => Stream.value(true)),
            engineViewProvider.overrideWith((ref, _) => Stream.value(const EngineView(phase: HubEnginePhase.running, connected: true))),
            recentAlertsProvider.overrideWith((ref, _) => Stream.value(const <AlertEvent>[])),
            pushAvailabilityProvider.overrideWith((ref) async => PushAvailability.push),
          ],
        );
        await tester.pump(const Duration(seconds: 4));
        expect(find.byKey(const Key('alerts-need-broker')), kind.offered ? findsNothing : findsOneWidget);
        if (!kind.offered) {
          expect(find.text('Alerts need your MQTT broker'), findsOneWidget);
          // One action: the way to the broker's details. No set-up button.
          expect(find.byType(FilledButton), findsOneWidget);
          expect(find.text('Add broker details'), findsOneWidget);
        }
        // Nothing is subscribed on a page home.
        final followed = await tester.runAsync(() => service.followRetained('c1'));
        expect(followed, kind.offered ? isNotNull : isNull);
        await tester.runAsync(() async => followed?.cancel());
      });

      if (!kind.offered) {
        testWidgets('Alerts: a rules write is refused, nothing saved', (tester) async {
          final mgr = await _manager(tester, kind);
          final db = AppDatabase.test(NativeDatabase.memory());
          addTearDown(db.close);
          final service = AlertsService(db, prefs, (_) async => mgr);
          const updated = AlertsConfig(
            connectionId: 'c1',
            home: 'Home',
            base: 'zigbee2mqtt',
            timeZone: 'UTC',
            vapid: VapidKeys(publicKey: 'PUB', privateJwk: {'d': 'D'}),
          );
          final status = await tester.runAsync(() => service.commitRules('c1', updated));
          expect(status, AlertPublishStatus.offline);
          expect(await tester.runAsync(() => service.load('c1')), isNull);
        });
      }

      // Stage 4: History is on every transport, the page home included.
      testWidgets('History: a reading\'s sheet shows History', (tester) async {
        final mgr = await _manager(tester, kind);
        await _pump(
          tester,
          mgr,
          Scaffold(
            body: HistorySheet(
              connectionId: 'c1',
              ieee: '0xa1',
              path: 'temperature',
              title: 'Living room',
              unit: '°C',
              now: () => DateTime(2026, 12, 1, 12),
            ),
          ),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            proStatusProvider.overrideWithValue(ProStatus.unlocked),
            // The Engine's heartbeat reads as a recorder that is online.
            historyRecorderOnlineProvider.overrideWith((ref, _) => Stream.value(true)),
            historyDaysProvider.overrideWith((ref, _) => Stream.value(const {})),
            historyRetainedConfigProvider.overrideWith((ref, _) => Stream.value('')),
          ],
        );
        expect(find.byKey(const Key('history-needs-broker')), findsNothing);
        expect(find.textContaining('Only numbers shown on a dashboard are recorded'), findsOneWidget);
      });
    });
  }

  // Whether a home is a page home is read from the stored Home, so a
  // screen opened before the Home is connected, or before the homes are
  // read (a link, a notification), neither offers nor subscribes early.
  group('before the stored home is known', () {
    Widget app(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

    for (final kind in [_Kind.page, _Kind.broker]) {
      testWidgets('Alerts opened cold on a ${kind.name} home: nothing offered or subscribed while unknown, '
          'then ${kind.offered ? 'set up' : 'the broker line, and never an alerts topic'}', (tester) async {
        tester.view.physicalSize = const Size(1080, 6000);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(tester.view.reset);
        final page = FakeZ2mPage()..install(doorEngineSource('4.0.0'));
        final spy = _SpyPageManager(page);
        addTearDown(spy.dispose);
        final broker = await _manager(tester, _Kind.broker);
        final mgr = kind == _Kind.page ? spy : broker;
        final db = AppDatabase.test(NativeDatabase.memory());
        addTearDown(db.close);
        final stored = Completer<Connection?>();
        var mounted = 0;
        // No connection before the screen: the route itself is the first
        // to ask for the Home's manager.
        late final ProviderContainer container;
        container = ProviderContainer(
          overrides: [
            mqttManagerProvider.overrideWith((ref, _) async {
              mounted++;
              if (mgr == spy) unawaited(spy.connect());
              return mgr;
            }),
            connectionByIdProvider.overrideWith((ref, _) => stored.future),
            // As in the app: the service reaches the Home's manager
            // through its provider.
            alertsServiceProvider.overrideWithValue(
              AlertsService(db, prefs, (id) => container.read(mqttManagerProvider(id).future)),
            ),
            alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
            pushAvailabilityProvider.overrideWith((ref) async => PushAvailability.push),
            engineViewProvider.overrideWith((ref, _) => Stream.value(const EngineView(phase: HubEnginePhase.running, connected: true))),
          ],
        );
        addTearDown(container.dispose);
        expect(container.exists(mqttManagerProvider('c1')), isFalse);
        await tester.pumpWidget(
          UncontrolledProviderScope(container: container, child: app(const AlertsScreen(connectionId: 'c1'))),
        );
        await _settle(tester);
        await tester.pump(const Duration(seconds: 4));
        // Unknown: an empty page under its title.
        expect(find.text('Alerts'), findsOneWidget);
        expect(find.byKey(const Key('alerts-need-broker')), findsNothing);
        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(ListView), findsNothing);
        expect(spy.asked.where((t) => t.startsWith('zigdash/alerts')), isEmpty);

        stored.complete(_row(kind));
        await _settle(tester);
        await tester.pump(const Duration(seconds: 4));
        expect(find.byKey(const Key('alerts-need-broker')), kind.offered ? findsNothing : findsOneWidget);
        expect(find.byType(ListView), kind.shown);
        if (kind == _Kind.page) {
          expect(mounted, greaterThan(0), reason: 'the screen did reach the manager');
          expect(spy.doorState, PageDoorState.open);
          expect(find.byType(FilledButton), findsOneWidget, reason: 'only the way to the broker details');
          expect(find.text('Add broker details'), findsOneWidget);
          expect(spy.asked.where((t) => t.startsWith('zigdash/alerts')), isEmpty);
        } else {
          expect(find.byType(FilledButton), findsWidgets, reason: 'alerts can be set up here');
        }
        // The screen gone: its subscriptions' grace runs out.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 30));
      });
    }

    testWidgets('a relay\'s page, its sheet and a sensor\'s page offer nothing while unknown', (tester) async {
      AddShortcutButton.debugAvailable = true;
      addTearDown(() => AddShortcutButton.debugAvailable = null);
      final mgr = await _manager(tester, _Kind.broker);
      final never = Completer<Connection?>();
      await _pump(tester, mgr, const DevicePage(connectionId: 'c1', ieee: '0x04'),
          overrides: devicePage(const [_relay]), stored: () => never.future);
      expect(find.text('Gate relay'), findsWidgets);
      expect(find.text('This relay opens a gate'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        mgr,
        _relaySheet(),
        stored: () => never.future,
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          homeGatesProvider.overrideWith((ref, _) => Stream.value(HomeGatesView(HomeGates(), const {}))),
          panelValueProvider.overrideWith((ref, _) => Stream.value('{"state":"OFF"}')),
        ],
      );
      expect(find.text('Gate'), findsOneWidget);
      expect(find.text('This relay opens a gate'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(tester, mgr, const DevicePage(connectionId: 'c1', ieee: '0x03'),
          overrides: devicePage(const [_door]), stored: () => never.future);
      expect(find.text('Back door'), findsWidgets);
      expect(find.byIcon(Icons.notifications_outlined), findsNothing);
    });

    testWidgets('the Alerts pointer and a reading\'s History show nothing while unknown, '
        'and their own side once the home is read', (tester) async {
      final mgr = await _manager(tester, _Kind.broker);
      final stored = Completer<Connection?>();
      await _pump(
        tester,
        mgr,
        Scaffold(
          body: Column(
            children: [
              const AlertsHintCard(connectionId: 'c1'),
              HistorySheet(
                connectionId: 'c1',
                ieee: '0xa1',
                path: 'temperature',
                title: 'Living room',
                unit: '°C',
                now: () => DateTime(2026, 12, 1, 12),
              ),
            ],
          ),
        ),
        stored: () => stored.future,
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          proStatusProvider.overrideWithValue(ProStatus.unlocked),
          alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
          historyRecorderOnlineProvider.overrideWith((ref, _) => Stream.value(true)),
          historyDaysProvider.overrideWith((ref, _) => Stream.value(const {})),
          historyRetainedConfigProvider.overrideWith((ref, _) => Stream.value('')),
        ],
      );
      expect(find.byKey(const Key('alerts-hint')), findsNothing);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(find.descendant(of: find.byType(HistorySheet), matching: find.byType(Text)), findsNothing);

      stored.complete(_row(_Kind.broker));
      await _settle(tester);
      expect(find.byKey(const Key('alerts-hint')), findsOneWidget);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(find.descendant(of: find.byType(HistorySheet), matching: find.byType(Text)), findsWidgets);
    });

    for (final kind in [_Kind.page, _Kind.broker]) {
      // Stage 4: History is kept in step on every home, so nothing waits
      // for the stored home to say which it is.
      testWidgets('History: a recorder heard while unknown is kept in step (${kind.name} home)', (tester) async {
        final mgr = await _manager(tester, kind);
        final history = _HistorySpy();
        final stored = Completer<Connection?>();
        await _pump(
          tester,
          mgr,
          const Scaffold(body: HistorySync(connectionId: 'c1')),
          stored: () => stored.future,
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            historyRecorderOnlineProvider.overrideWith((ref, _) => Stream.value(true)),
            historyRetainedConfigProvider.overrideWith((ref, _) => Stream.value('')),
            historyServiceProvider.overrideWithValue(history),
            appDatabaseProvider.overrideWith((ref) {
              final db = AppDatabase.test(NativeDatabase.memory());
              ref.onDispose(db.close);
              return db;
            }),
          ],
        );
        await tester.pump(const Duration(seconds: 5));
        stored.complete(_row(kind));
        await _settle(tester);
        await tester.pump(const Duration(seconds: 5));
        await _settle(tester);
        expect(history.published, contains('c1'));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('gates: setup waits for the stored home, and opens nothing on a page home', (tester) async {
      final mgr = await _manager(tester, _Kind.page);
      final stored = Completer<Connection?>();
      late BuildContext at;
      await _pump(
        tester,
        mgr,
        Scaffold(body: Builder(builder: (context) {
          at = context;
          return const Text('home');
        })),
        stored: () => stored.future,
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      Object? result = 'waiting';
      unawaited(openGateSetup(
        container: ProviderScope.containerOf(at, listen: false),
        navigator: Navigator.of(at, rootNavigator: true),
        messenger: ScaffoldMessenger.of(at),
        notSent: 'not sent',
        connectionId: 'c1',
        ieee: '0x04',
      ).then((r) => result = r));
      await _settle(tester);
      expect(result, 'waiting');
      expect(find.byType(GateSetupScreen), findsNothing);
      stored.complete(_row(_Kind.page));
      await _settle(tester);
      expect(result, isNull);
      expect(find.byType(GateSetupScreen), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('a home that is gone, or cannot be read, is offered nothing', (tester) async {
      final mgr = await _manager(tester, _Kind.broker);
      for (final stored in <FutureOr<Connection?> Function()>[() => null, () => Future.error(StateError('no'))]) {
        final said = <(bool, bool)>[];
        await _pump(tester, mgr, _Probe(said), stored: stored);
        expect(said.last, (false, true));
        expect(said.where((s) => s.$1), isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    for (final kind in _Kind.values) {
      testWidgets('a warm start on a ${kind.name} home: known on the first frame, no flash either way', (tester) async {
        // The homes are read (the app's shell lists them) before a screen
        // of one of them is built; the stored Home itself is not overridden.
        final container = ProviderContainer(overrides: [
          connectionsStreamProvider.overrideWith((ref) => Stream.value([_row(kind)])),
        ]);
        addTearDown(container.dispose);
        final sub = container.listen(connectionsStreamProvider, (_, _) {});
        addTearDown(sub.close);
        await tester.runAsync(() => container.read(connectionsStreamProvider.future));
        expect(container.exists(mqttManagerProvider('c1')), isFalse);
        final said = <(bool, bool)>[];
        await tester.pumpWidget(UncontrolledProviderScope(container: container, child: _Probe(said)));
        expect(said, [(kind.offered, false)], reason: 'the first frame already knows');
        await _settle(tester);
        expect(said.toSet(), {(kind.offered, false)});
        expect(notPageIn(container, 'c1'), kind.offered);
        // Asking opened no connection.
        expect(container.exists(mqttManagerProvider('c1')), isFalse);
      });
    }
  });

  group('page home', () {
    testWidgets('gates: setup opens nothing, whatever asked for it', (tester) async {
      final mgr = await _manager(tester, _Kind.page);
      late BuildContext at;
      await _pump(
        tester,
        mgr,
        Scaffold(
          body: Builder(
            builder: (context) {
              at = context;
              return const Text('home');
            },
          ),
        ),
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      final result = await openGateSetup(
        container: ProviderScope.containerOf(at, listen: false),
        navigator: Navigator.of(at, rootNavigator: true),
        messenger: ScaffoldMessenger.of(at),
        notSent: 'not sent',
        connectionId: 'c1',
        ieee: '0x04',
      );
      await tester.pump();
      expect(result, isNull);
      expect(find.byType(GateSetupScreen), findsNothing);
      expect(find.text('not sent'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    // Stage 4: as on a broker home.
    testWidgets('History: the recorder\'s list is kept in step', (tester) async {
      final mgr = await _manager(tester, _Kind.page);
      final history = _HistorySpy();
      final db = AppDatabase.test(NativeDatabase.memory());
      addTearDown(db.close);
      await _pump(
        tester,
        mgr,
        const Scaffold(body: HistorySync(connectionId: 'c1')),
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          historyRecorderOnlineProvider.overrideWith((ref, _) => Stream.value(true)),
          historyServiceProvider.overrideWithValue(history),
        ],
      );
      await tester.pump(const Duration(seconds: 5));
      expect(history.published, ['c1']);
      // The config it follows is let go 3 s after the tree is gone.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 4));
    });

    test('Alerts: the config topic stays outside the door', () {
      expect(PageDoorTopics.sendsOut(AlertsConfig.configTopic), isFalse);
      expect(PageDoorTopics.takesIn(AlertsConfig.configTopic), isFalse);
      expect(PageDoorTopics.sendsOut(AlertsConfig.rulesTopic), isFalse);
      expect(PageDoorTopics.takesIn(AlertsConfig.rulesTopic), isFalse);
    });
  });
}
