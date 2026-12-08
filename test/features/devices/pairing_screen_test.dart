import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/daos/dashboard_dao.dart';
import 'package:zigdash/data/database/daos/panel_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/pairing_screen.dart';
import 'package:zigdash/features/devices/widgets/pairing_look.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_setup_entry.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// Add device as a full screen (3.9, add-menu-device-pages.md §3, §4, §6):
/// the route's states, Add to dashboard and its target, Added and On a
/// dashboard, leaving, and the `pair` event.

const _relay = '0x00124b0012345678';
const _event = 'zigbee2mqtt/bridge/event';
const _permitJoin = 'zigbee2mqtt/bridge/request/permit_join';

const _relayExposes = [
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

/// A broker that records what is published and hands [send] to the
/// subscribers of its topic.
class _Hub extends MqttManager {
  _Hub()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  /// Where it connects; null: as the manager says (nowhere yet). At home
  /// the Gate chip offers Set up.
  MqttEndpoint? at;

  @override
  MqttEndpoint? get activeEndpoint => at ?? super.activeEndpoint;

  @override
  Stream<MqttEndpoint?> get endpoint$ =>
      at == null ? super.endpoint$ : Stream.value(at);

  final published = <(String, Map<String, Object?>)>[];
  final _topics = <String, StreamController<MqttRxMessage>>{};

  void send(String topic, Object payload) => _topics[topic]?.add(
    MqttRxMessage(
      topic: topic,
      payload: jsonEncode(payload),
      receivedAt: DateTime.now(),
      connectionGeneration: 1,
    ),
  );

  int permits(bool enable) => [
    for (final (t, b) in published)
      if (t == _permitJoin && b['value'] == enable) b,
  ].length;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) =>
      _topics.putIfAbsent(pattern, StreamController.broadcast).stream;

  @override
  void unsubscribe(String pattern) {}

  @override
  bool get isConnected => true;

  @override
  void publishRaw(
    String topic,
    String payload, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    published.add((
      topic,
      Map<String, Object?>.from(jsonDecode(payload) as Map),
    ));
  }
}

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));

  List<Map<String, String>> named(String name) => [
    for (final (n, p) in sent)
      if (n == name) p,
  ];
}

Map<String, Object?> _interview(
  String ieee, {
  String status = 'successful',
  bool definition = true,
}) => {
  'type': 'device_interview',
  'data': {
    'friendly_name': ieee,
    'ieee_address': ieee,
    'status': status,
    if (status == 'successful' && definition)
      'definition': {
        'model': 'ZBMINI-L2',
        'vendor': 'SONOFF',
        'description': 'Zigbee smart switch',
        'exposes': _relayExposes,
      },
  },
};

final _stamp = DateTime(2026, 12, 1);

Dashboard _dash(String id) => Dashboard(
  id: id,
  connectionId: 'c1',
  name: id,
  topicPrefix: 'zigbee2mqtt',
  colorSeed: 0xFF3B82F6,
  iconCodepoint: 0xe318,
  locked: false,
  sortOrder: 0,
  createdAt: _stamp,
  updatedAt: _stamp,
);

/// One call of the add-tile sheet: where it would add, and what.
typedef _Opened = ({String? dashboardId, Z2mDevice device});

class _Screen {
  _Screen(this.hub, this.sink, this.router, this.opened);
  final _Hub hub;
  final _Sink sink;
  final GoRouter router;
  final List<_Opened> opened;

  /// The top page's location, pushed ones included.
  String get location => router.state.uri.toString();
}

/// The pair route as app_router.dart has it, pushed over a stub home.
Future<_Screen> _open(
  WidgetTester tester, {
  String? dashboardId,
  Set<String> linked = const {},
  bool addSheetResult = true,
  List<Z2mDevice> devices = const [],
  bool brokerHangs = false,
  bool deepLink = false,
  MqttEndpoint? at,
  AppDatabase? db,
  GateSetupOpener openSetup = openGateSetup,
  Stream<List<Dashboard>>? dashboards,
}) async {
  final hub = _Hub()..at = at;
  final sink = _Sink();
  final opened = <_Opened>[];
  // The gate side's chips read the homes, the prefs and the gates.
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final pair = Routes.homePair('c1', dashboardId: dashboardId);
  final router = GoRouter(
    initialLocation: deepLink ? pair : '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, __) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/connections/:id/dashboards',
        builder: (_, __) => const Scaffold(body: Text('dashboards')),
      ),
      GoRoute(
        path: '/connections/:id/pair',
        builder: (_, state) => PairingScreen(
          connectionId: state.pathParameters['id']!,
          dashboardId: state.uri.queryParameters['dashboard'],
          openAddSheet:
              (
                context, {
                required connectionId,
                dashboardId,
                required device,
              }) async {
                opened.add((dashboardId: dashboardId, device: device));
                return addSheetResult;
              },
          openSetup: openSetup,
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
        if (db != null) appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectionsStreamProvider.overrideWith(
          (ref) => Stream<List<Connection>>.value(const []),
        ),
        homeGatesProvider.overrideWith(
          (ref, _) => Stream.value(HomeGatesView(HomeGates(), const {})),
        ),
        mqttManagerProvider.overrideWith(
          (ref, _) =>
              brokerHangs ? Completer<Never>().future : Future.value(hub),
        ),
        if (dashboards == null)
          homeBaseTopicProvider.overrideWith((ref, _) => null),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.value(devices),
        ),
        linkedIeeesProvider.overrideWith((ref, _) => Stream.value(linked)),
        dashboardsForConnectionProvider.overrideWith(
          (ref, _) => dashboards ?? Stream.value([_dash('d1'), _dash('d2')]),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  if (!deepLink) unawaited(router.push(pair));
  await _settle(tester);
  return _Screen(hub, sink, router, opened);
}

Future<void> _send(WidgetTester tester, _Hub hub, Object event) async {
  hub.send(_event, event);
  await _settle(tester);
}

/// The radar pulses while it searches: pumpAndSettle never ends.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pageBack();
  await _settle(tester);
}

void main() {
  testWidgets('searching: Add device, the instruction, Searching… (no '
      'countdown) and Stop; pairing opened once', (tester) async {
    final s = await _open(tester, dashboardId: 'd1');
    expect(s.location, '/connections/c1/pair?dashboard=d1');
    expect(Routes.homePair('c1'), '/connections/c1/pair');
    expect(find.text('Add device'), findsOneWidget);
    expect(find.text("Press the device's button"), findsOneWidget);
    expect(find.text('Searching…'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d+ ?s\b')), findsNothing);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.byType(PairCard), findsNothing);
    expect(s.hub.permits(true), 1);
  });

  testWidgets('a home made a moment ago: pairing waits for its own base topic',
      (tester) async {
    final dashboards = StreamController<List<Dashboard>>();
    addTearDown(dashboards.close);
    final s = await _open(tester, dashboards: dashboards.stream);
    expect(s.hub.published, isEmpty);

    dashboards.add([_dash('d1').copyWith(topicPrefix: const Value('home/zigbee'))]);
    await _settle(tester);

    expect(s.hub.published.single.$1, 'home/zigbee/bridge/request/permit_join');
  });

  testWidgets('the radar pulses while it searches, and is still with '
      'animations off or when the time ran out', (tester) async {
    await _open(tester);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 254));
    await _settle(tester);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the largest ring (1.55 × 160) fits under the app bar', (
    tester,
  ) async {
    await _open(tester);
    final radar = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == 160 && w.height == 160,
      ),
    );
    final reach = 160 * (1.55 - 1) / 2;
    expect(
      radar.top - reach,
      greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
    );
  });

  testWidgets('with animations off the radar never pulses', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester);
    expect(find.text("Press the device's button"), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a device joins: Joining…, no address, the instruction goes', (
    tester,
  ) async {
    final s = await _open(tester);
    await _send(tester, s.hub, {
      'type': 'device_joined',
      'data': {'friendly_name': _relay, 'ieee_address': _relay},
    });
    expect(find.text('Joining…'), findsOneWidget);
    expect(find.textContaining('0x'), findsNothing);
    expect(find.text("Press the device's button"), findsNothing);
    expect(find.text('Stop'), findsOneWidget);
  });

  testWidgets('Ready: Add to dashboard opens the sheet for the dashboard ⊕ '
      'was tapped on; true reads Added', (tester) async {
    final s = await _open(tester, dashboardId: 'd2');
    await _send(tester, s.hub, _interview(_relay));
    expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
    expect(find.text('SONOFF ZBMINI-L2'), findsOneWidget);
    await tester.tap(find.text('Add to dashboard'));
    await _settle(tester);
    expect(s.opened, hasLength(1));
    expect(s.opened.single.dashboardId, 'd2');
    // The interview's device, with its exposes, to make the tile from.
    expect(s.opened.single.device.ieeeAddress, _relay);
    expect(s.opened.single.device.rawExposes, isNotEmpty);
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('Add to dashboard'), findsNothing);

    await _leave(tester);
    expect(s.sink.named('pair'), [
      {'outcome': 'joined', 'added': 'yes'},
    ]);
  });

  testWidgets('the sheet closed without a tile: the button stays', (
    tester,
  ) async {
    final s = await _open(tester, dashboardId: 'd1', addSheetResult: false);
    await _send(tester, s.hub, _interview(_relay));
    await tester.tap(find.text('Add to dashboard'));
    await _settle(tester);
    expect(s.opened.single.dashboardId, 'd1');
    expect(find.text('Added'), findsNothing);
    expect(find.text('Add to dashboard'), findsOneWidget);
    await _leave(tester);
    expect(s.sink.named('pair'), [
      {'outcome': 'joined', 'added': 'no'},
    ]);
  });

  // A deleted one would make the sheet create a new dashboard.
  for (final (target, what) in [(null, 'none'), ('gone', 'deleted since')]) {
    testWidgets('a dashboard $what: the sheet chooses', (tester) async {
      final s = await _open(tester, dashboardId: target);
      await _send(tester, s.hub, _interview(_relay));
      await tester.tap(find.text('Add to dashboard'));
      await _settle(tester);
      expect(s.opened.single.dashboardId, isNull);
    });
  }

  testWidgets('a device already on a dashboard, in any case of its IEEE: '
      'On a dashboard, no button', (tester) async {
    final s = await _open(tester, linked: {_relay.toUpperCase()});
    await _send(tester, s.hub, _interview(_relay));
    expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
    expect(find.text('On a dashboard'), findsOneWidget);
    expect(find.text('Add to dashboard'), findsNothing);
  });

  testWidgets('a successful interview with no definition: Ready, no button', (
    tester,
  ) async {
    final s = await _open(tester);
    await _send(tester, s.hub, _interview(_relay, definition: false));
    // Never the raw address.
    expect(find.text('Ready: Device 5678'), findsOneWidget);
    expect(find.textContaining('0x'), findsNothing);
    expect(find.text('Add to dashboard'), findsNothing);
    expect(find.text('On a dashboard'), findsNothing);
    expect(find.text('Added'), findsNothing);
  });

  testWidgets('nothing joined: Try again opens pairing again; the event '
      'says nothing', (tester) async {
    final s = await _open(tester);
    await tester.pump(const Duration(seconds: 254));
    await _settle(tester);
    expect(find.text('Nothing joined'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('Searching…'), findsNothing);
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(s.hub.permits(true), 2);
    expect(find.text("Press the device's button"), findsOneWidget);
    await _leave(tester);
    expect(s.sink.named('pair'), [
      {'outcome': 'nothing', 'added': 'no'},
    ]);
  });

  testWidgets('Pairing failed: Try again on its card; the event says '
      'failed', (tester) async {
    final s = await _open(tester);
    await _send(tester, s.hub, _interview(_relay, status: 'failed'));
    expect(find.text('Pairing failed'), findsOneWidget);
    // The card's title: "Device" and the address's last four, never the
    // address.
    expect(find.text('Device 5678'), findsOneWidget);
    expect(find.textContaining('0x'), findsNothing);
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(s.hub.permits(true), 2);
    expect(find.text('Pairing failed'), findsNothing);
    await _leave(tester);
    expect(s.sink.named('pair'), [
      {'outcome': 'failed', 'added': 'no'},
    ]);
  });

  testWidgets('Stop closes the screen; pairing closes once; stopped', (
    tester,
  ) async {
    final s = await _open(tester);
    await tester.tap(find.text('Stop'));
    await _settle(tester);
    expect(find.byType(PairingScreen), findsNothing);
    expect(s.location, '/home');
    expect(s.hub.permits(false), 1);
    expect(s.sink.named('pair'), [
      {'outcome': 'stopped', 'added': 'no'},
    ]);
  });

  testWidgets('Back closes the screen; pairing closes once', (tester) async {
    final s = await _open(tester);
    await _leave(tester);
    expect(find.byType(PairingScreen), findsNothing);
    expect(s.hub.permits(false), 1);
    expect(s.sink.named('pair'), hasLength(1));
  });

  testWidgets('Android\'s Back closes as Stop does: back where it was '
      'opened; pairing closes once; stopped', (tester) async {
    final s = await _open(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(PairingScreen), findsNothing);
    expect(s.location, '/home');
    expect(s.hub.permits(false), 1);
    expect(s.sink.named('pair'), [
      {'outcome': 'stopped', 'added': 'no'},
    ]);
  });

  testWidgets('opened by a link with nothing under it: Android\'s Back goes '
      'to the Home\'s dashboards, as Stop', (tester) async {
    final s = await _open(tester, deepLink: true, dashboardId: 'd1');
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byType(PairingScreen), findsNothing);
    expect(s.location, '/connections/c1/dashboards');
    expect(find.text('dashboards'), findsOneWidget);
    expect(s.hub.permits(false), 1);
    expect(s.sink.named('pair'), [
      {'outcome': 'stopped', 'added': 'no'},
    ]);
  });

  // Opened by a link, the close is a go() to the dashboards: the setup
  // opens after it, or the new pages would drop the setup's route.
  for (final (deepLink, back, under) in [
    (false, '/home', 'home'),
    (true, '/connections/c1/dashboards', 'dashboards'),
  ]) {
    testWidgets(
      'the Gate chip\'s Set up${deepLink ? ', opened by a link' : ''}: '
      'leaves through the screen\'s close, the gate setup opens once and '
      'stays; its tile is no Add to dashboard: added no',
      (tester) async {
        final db = AppDatabase.test(NativeDatabase.memory());
        await db
            .into(db.connections)
            .insert(
              ConnectionsCompanion.insert(
                id: 'c1',
                name: 'Home',
                host: 'h',
                port: 1883,
                protocol: MqttProtocol.tcp,
                createdAt: _stamp,
                updatedAt: _stamp,
              ),
            );
        final dashboard = await DashboardRepo(DashboardDao(db)).create(
          connectionId: 'c1',
          name: 'Home',
          topicPrefix: 'zigbee2mqtt',
          colorSeed: 0,
          iconCodepoint: 0,
        );
        final setups = <({String ieee, String? expectName})>[];
        final s = await _open(
          tester,
          deepLink: deepLink,
          at: MqttEndpoint.local,
          db: db,
          // A relay the Home knows: it keeps its name, no rename to wait on.
          devices: const [
            Z2mDevice(
              friendlyName: 'Front gate',
              type: 'Router',
              vendor: 'SONOFF',
              model: 'ZBMINI-L2',
              ieeeAddress: _relay,
              rawExposes: _relayExposes,
              interviewState: 'SUCCESSFUL',
            ),
          ],
          openSetup:
              ({
                required container,
                required navigator,
                required messenger,
                required notSent,
                required connectionId,
                required ieee,
                endpoint,
                expectName,
                existing,
                start = GateSetupStart.input,
                openUnconfirmed = false,
              }) async {
                setups.add((ieee: ieee, expectName: expectName));
                // A route of its own, as the real setup.
                unawaited(
                  navigator.push(
                    MaterialPageRoute<GateSetupResult>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(),
                        body: const Text('gate setup'),
                      ),
                    ),
                  ),
                );
                return null;
              },
        );
        await tester.tap(find.widgetWithText(ChoiceChip, 'Gate'));
        await _settle(tester);
        await _send(tester, s.hub, {
          'type': 'device_joined',
          'data': {'friendly_name': 'Front gate', 'ieee_address': _relay},
        });
        await tester.tap(find.text('Set up'));
        await _settle(tester);

        expect(find.byType(PairingScreen), findsNothing);
        expect(s.location, back);
        expect(find.text('gate setup'), findsOneWidget);
        expect(setups, [(ieee: _relay, expectName: 'Front gate')]);
        expect(s.hub.permits(false), 1);
        expect(s.opened, isEmpty, reason: 'Add to dashboard was not used');
        // The gate's tile is there, made by the Set up itself.
        final tiles = await PanelRepo(PanelDao(db)).getByDashboard(dashboard);
        expect(tiles.single.deviceIeee, _relay);
        expect(s.sink.named('pair'), [
          {'outcome': 'joined', 'added': 'no'},
        ]);
        // Leaving the setup: what the screen was opened over.
        await tester.pageBack();
        await _settle(tester);
        expect(find.text('gate setup'), findsNothing);
        expect(find.text(under), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await db.close();
      },
    );
  }

  testWidgets('the broker never answers: Connecting…, still, no countdown; '
      'Stop still leaves', (tester) async {
    final s = await _open(tester, brokerHangs: true);
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text("Press the device's button"), findsNothing);
    expect(find.text('Searching…'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await _settle(tester);
    expect(find.byType(PairingScreen), findsNothing);
    expect(s.hub.permits(true), 0);
    expect(s.sink.named('pair'), [
      {'outcome': 'stopped', 'added': 'no'},
    ]);
  });

  testWidgets('opened by a link with nothing under it: Stop goes to the '
      'Home\'s dashboards', (tester) async {
    final s = await _open(tester, deepLink: true, dashboardId: 'd1');
    expect(find.byType(PairingScreen), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await _settle(tester);
    expect(s.location, '/connections/c1/dashboards');
    expect(find.text('dashboards'), findsOneWidget);
    expect(s.hub.permits(false), 1);
  });

  testWidgets('the device list\'s entry, with exposes, is preferred over the '
      'interview\'s definition', (tester) async {
    final s = await _open(
      tester,
      dashboardId: 'd1',
      devices: const [
        Z2mDevice(
          friendlyName: 'Hall light',
          type: 'Router',
          vendor: 'IKEA',
          model: 'E1603',
          ieeeAddress: _relay,
          rawExposes: _relayExposes,
          interviewState: 'SUCCESSFUL',
        ),
      ],
    );
    await _send(tester, s.hub, _interview(_relay));
    expect(find.text('Ready: Hall light'), findsOneWidget);
    expect(find.text('IKEA E1603'), findsOneWidget);
    await tester.tap(find.text('Add to dashboard'));
    await _settle(tester);
    expect(s.opened.single.device.friendlyName, 'Hall light');
    expect(s.opened.single.device.model, 'E1603');
  });

  testWidgets('listed without exposes and no definition: Ready, no button', (
    tester,
  ) async {
    final s = await _open(
      tester,
      devices: const [
        Z2mDevice(
          friendlyName: _relay,
          type: 'EndDevice',
          ieeeAddress: _relay,
          interviewState: 'SUCCESSFUL',
        ),
      ],
    );
    await _send(tester, s.hub, _interview(_relay, definition: false));
    expect(find.text('Ready: Device 5678'), findsOneWidget);
    expect(find.text('Add to dashboard'), findsNothing);
  });

  testWidgets('a radar with nothing to ask for: no instruction, no rings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PairingRadar(
            secondsLeft: 200,
            joined: false,
            searching: false,
            onStop: () {},
          ),
        ),
      ),
    );
    expect(find.text("Press the device's button"), findsNothing);
    expect(find.text('Searching…'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a card reads as one node: its state and name', (tester) async {
    final handle = tester.ensureSemantics();
    final s = await _open(tester);
    await _send(tester, s.hub, _interview(_relay));
    expect(
      find.bySemanticsLabel(
        RegExp(r'Ready: Zigbee smart switch 5678\nSONOFF ZBMINI-L2'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
