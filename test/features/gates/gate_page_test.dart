import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsFlag;

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/dashboards/wall_display.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_service.dart' show alertsConfigProvider;
import 'package:zigdash/data/database/daos/device_registry_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_page.dart';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gate_history_screen.dart';
import 'package:zigdash/features/gates/gate_page_rows.dart';
import 'package:zigdash/features/gates/gate_phone.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/screens/add_tile_screen.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_row.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_on_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart'
    show RemoteSetup, remoteFitsProvider, remoteHomeProvider, remoteSetupProvider;

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';
const _door = '0x00124b00dddddddd';
const _doorTopic = 'zigbee2mqtt/Gate door';
final _state = jsonEncode({'engine': '3.9.0', 'gates': 1});
final _state2 = jsonEncode({'engine': '3.10.0', 'gates': 2});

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

Map<String, Object?> _gateJson({
  bool sensor = false,
  String input = 'step',
  String kind = 'relay',
  String? endpoint,
  num pressSeconds = 1,
  int v = 1,
  int rev = 1,
  String name = 'Front gate',
}) => {
  'v': v,
  'rev': rev,
  'ieee': _ieee,
  'name': name,
  'endpoint': ?endpoint,
  'input': input,
  'kind': kind,
  'pressSeconds': pressSeconds,
  if (sensor)
    'sensor': {'ieee': _door, 'property': 'contact', 'closedValue': true},
};

HomeGates _gates({
  bool removed = false,
  bool sensor = false,
  String input = 'step',
  String kind = 'relay',
  String? endpoint,
  num pressSeconds = 1,
  int v = 1,
  String name = 'Front gate',
}) => HomeGates()
  ..apply(
    GateTopics.gate(_ieee),
    jsonEncode(
      removed
          ? {'v': 1, 'removed': true}
          : _gateJson(
              sensor: sensor,
              input: input,
              kind: kind,
              endpoint: endpoint,
              pressSeconds: pressSeconds,
              v: v,
              name: name,
            ),
    ),
  );

typedef _Opened = ({
  String ieee,
  String? endpoint,
  Gate? existing,
  GateSetupStart start,
  bool openUnconfirmed,
});

Panel _panel() => Panel(
  id: 'p1',
  dashboardId: 'd1',
  name: 'Gate',
  type: PanelType.device,
  topic: 'set',
  subscribeTopic: '',
  topicPrefixOverride: 'zigbee2mqtt/Gate relay',
  qos: 1,
  retain: false,
  width: PanelWidth.wide,
  sortOrder: 0,
  config: DeviceTileConfig(profile: classifyExposes(_relayExposes)).encode(),
  mergeFlags: 0,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
  deviceIeee: _ieee,
);

/// What the page needs from a Home: its gates, the Engine's phase and the
/// broker ([hub]; none: a broker that never answers).
List<Override> _overrides({
  required HomeGates gates,
  required SharedPreferences prefs,
  FakeHub? hub,
  HubEnginePhase phase = HubEnginePhase.running,
  Set<String> missing = const {},
  DateTime Function()? now,
  bool? brokerOpen,
  List<Z2mDevice>? devices,
}) => [
  // The battery watch and the door sensor's row use the device registry,
  // whose flags hang off the Home's row.
  appDatabaseProvider.overrideWith((ref) {
    final db = AppDatabase.test(NativeDatabase.memory());
    unawaited(
      db
          .into(db.connections)
          .insert(
            ConnectionsCompanion.insert(
              id: 'c1',
              name: 'Home',
              host: 'x',
              port: 1883,
              protocol: MqttProtocol.tcp,
              createdAt: DateTime(2026, 12, 1),
              updatedAt: DateTime(2026, 12, 1),
            ),
          ),
    );
    ref.onDispose(db.close);
    return db;
  }),
  if (now != null) gateNowProvider.overrideWithValue(now),
  peopleBrokerCheckProvider.overrideWithValue(
    (_, {pinnedIp}) async => brokerOpen,
  ),
  mqttManagerProvider.overrideWith(
    (ref, _) async => hub ?? await Completer<FakeHub>().future,
  ),
  connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
  baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
  bridgeDevicesStreamProvider.overrideWith(
    (ref, _) => Stream.value(
      devices ??
          const [
            Z2mDevice(
              friendlyName: 'Gate relay',
              type: 'Router',
              ieeeAddress: _ieee,
              rawExposes: _relayExposes,
            ),
            Z2mDevice(
              friendlyName: 'Gate door',
              type: 'EndDevice',
              ieeeAddress: _door,
              rawExposes: [],
            ),
          ],
    ),
  ),
  homeGatesProvider.overrideWith(
    (ref, _) => Stream.value(HomeGatesView(gates, missing)),
  ),
  homeGateGuardProvider.overrideWith(
    (ref, _) async => HomeGateGuard.fixed(gates),
  ),
  engineViewProvider.overrideWith(
    (ref, _) => Stream.value(EngineView(phase: phase)),
  ),
  sharedPreferencesProvider.overrideWithValue(prefs),
  connectionStatusProvider.overrideWith(
    (ref, _) => Stream.value(MqttStatus.connected),
  ),
  deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
  panelValueProvider.overrideWith((ref, _) => Stream.value('{"state":"OFF"}')),
  panelValueSnapshotProvider.overrideWith(
    (ref, _) => Stream.value(
      PanelValueSnapshot(
        value: '{"state":"OFF"}',
        receivedAt: DateTime(2026, 12, 1),
        connectionGeneration: 1,
        freshness: PanelFreshness.fresh,
      ),
    ),
  ),
];

Widget _app(
  List<Override> overrides, {
  List<_Opened>? opened,
  Locale locale = const Locale('en'),
  double textScale = 1,
  bool withTile = false,
  bool tileLocked = true,
  Future<void>? setupOpen,
  GlobalKey<NavigatorState>? pushPage,
}) {
  final page = GatePage(
    connectionId: 'c1',
    ieee: _ieee,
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
          opened?.add((
            ieee: ieee,
            endpoint: endpoint,
            existing: existing,
            start: start,
            openUnconfirmed: openUnconfirmed,
          ));
          await setupOpen;
          return null;
        },
  );
  final tile = SizedBox(
    width: 380,
    child: Material(
      child: PanelTile(
        connectionId: 'c1',
        dashboardId: 'd1',
        topicPrefix: 'zigbee2mqtt',
        panel: _panel(),
        locked: tileLocked,
      ),
    ),
  );
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      navigatorKey: pushPage,
      // [pushPage]: the dashboard's tile alone, and the page pushed over it
      // by `pushNamed('/gate')`, as the app does (its tile goes offstage).
      routes: {if (pushPage != null) '/gate': (_) => page},
      home: pushPage != null
          ? Scaffold(body: Column(children: [tile]))
          : withTile
          ? Column(children: [tile, Expanded(child: page)])
          : page,
    ),
  );
}

class _Sink implements AnalyticsSink {
  /// "name {props}", as sent.
  final sent = <String>[];

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

/// The Gate alerts switch (a gate with no sensor has a second one, "Press
/// with one tap").
final _alertsSwitch = find.widgetWithText(SwitchListTile, 'Gate alerts');

/// Takes the page down and lets the subscriptions it released go.
Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  late SharedPreferences prefs;
  late DateTime now;
  late FakeHub hub;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    now = DateTime.now();
    hub = FakeHub(now: () => now);
  });

  // The device list, the sensor's subscription, the Engine's report: a few
  // rounds of microtasks and no timers.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  }

  Future<void> later(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
  }

  /// The Engine heard live: its pong and a live report.
  Future<void> engineLive(WidgetTester tester) async {
    hub.answerPings(() => now.millisecondsSinceEpoch);
    hub.setGates({_ieee}, from: 'phone-a');
    hub.send(EngineTopics.state, _state, at: now);
    await settle(tester);
  }

  Future<void> show(
    WidgetTester tester,
    HomeGates gates, {
    List<_Opened>? opened,
    HubEnginePhase phase = HubEnginePhase.running,
    Set<String> missing = const {},
    bool withHub = true,
    bool withTile = false,
    bool tileLocked = true,
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool? brokerOpen,
    List<Override> extra = const [],
    List<Z2mDevice>? devices,
    GlobalKey<NavigatorState>? pushPage,
  }) async {
    addTearDown(hub.dispose);
    await tester.pumpWidget(
      _app(
        [
          ..._overrides(
            gates: gates,
            prefs: prefs,
            hub: withHub ? hub : null,
            phase: phase,
            missing: missing,
            now: () => now,
            brokerOpen: brokerOpen,
            devices: devices,
          ),
          ...extra,
        ],
        opened: opened,
        locale: locale,
        textScale: textScale,
        withTile: withTile,
        tileLocked: tileLocked,
        pushPage: pushPage,
      ),
    );
    await settle(tester);
  }

  List<String> sentTopics() => [for (final (t, _) in hub.published) t];

  List<Map<String, Object?>> presses() => [
    for (final (t, b) in hub.published)
      if (t == GateTopics.press(_ieee)) b,
  ];

  group('People on, and a broker that lets anyone in', () {
    // The Home key is read from secure storage.
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    testWidgets('the warning card', (tester) async {
      await prefs.setBool(peopleOnKey('c1'), true);
      hub.send(PeopleTopics.state, {'v': 1, 'on': true}, retain: true);
      await show(tester, _gates(sensor: true), brokerOpen: true);
      await settle(tester);
      expect(find.byKey(const Key('gate-people-broker-open')), findsOneWidget);
      expect(
        find.text('Your broker lets anyone in. Turn on a password.'),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets(
      'a forged retained `on:false` doesn\'t hide it: this phone turned People on',
      (tester) async {
        await prefs.setBool(peopleOnKey('c1'), true);
        hub.send(PeopleTopics.state, {'v': 1, 'on': false}, retain: true);
        await show(tester, _gates(sensor: true), brokerOpen: true);
        await settle(tester);
        expect(
          find.byKey(const Key('gate-people-broker-open')),
          findsOneWidget,
        );
        await _done(tester);
      },
    );

    testWidgets('at home, a tap opens the broker-login guide alone', (
      tester,
    ) async {
      await prefs.setBool(peopleOnKey('c1'), true);
      hub.send(PeopleTopics.state, {'v': 1, 'on': true}, retain: true);
      await show(
        tester,
        _gates(sensor: true),
        brokerOpen: true,
        extra: [connectionRepoProvider.overrideWithValue(_NoHome())],
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('gate-people-broker-open')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final screen = tester.widget<PeopleOnScreen>(find.byType(PeopleOnScreen));
      expect(screen.brokerOnly, isTrue);
      expect(find.byType(SnackBar), findsNothing);
      await _done(tester);
    });

    testWidgets('away, a tap only says why', (tester) async {
      await prefs.setBool(peopleOnKey('c1'), true);
      // The answer kept at home: away the page doesn't check again.
      await peopleKeepBrokerCheck(prefs, 'c1', true, now);
      hub.endpoint = MqttEndpoint.relay;
      hub.send(PeopleTopics.state, {'v': 1, 'on': true}, retain: true);
      await show(tester, _gates(sensor: true), brokerOpen: true);
      await settle(tester);
      await tester.tap(find.byKey(const Key('gate-people-broker-open')));
      await tester.pump();
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(
        find.text('Turn this on at home, connected to your broker.'),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets('away on a remote broker, a tap only says why', (tester) async {
      await prefs.setBool(peopleOnKey('c1'), true);
      await peopleKeepBrokerCheck(prefs, 'c1', true, now);
      hub.endpoint = MqttEndpoint.remote;
      hub.send(PeopleTopics.state, {'v': 1, 'on': true}, retain: true);
      await show(tester, _gates(sensor: true), brokerOpen: true);
      await settle(tester);
      await tester.tap(find.byKey(const Key('gate-people-broker-open')));
      await tester.pump();
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(
        find.text('Turn this on at home, connected to your broker.'),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets('People off: no check, no card', (tester) async {
      hub.send(PeopleTopics.state, {'v': 1, 'on': false}, retain: true);
      await show(tester, _gates(sensor: true), brokerOpen: true);
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byKey(const Key('gate-people-broker-open')), findsNothing);
      expect(prefs.getKeys().where((k) => k.startsWith('people.')), isEmpty);
      await _done(tester);
    });
  });

  group('the hero: the tile states, from the same wiring', () {
    testWidgets('nothing heard of the Engine: Checking…, nothing to press', (
      tester,
    ) async {
      await show(tester, _gates(sensor: true), withHub: false);
      expect(find.text('Front gate'), findsOneWidget);
      expect(find.text('Checking…'), findsOneWidget);
      expect(find.byType(GateActionButton), findsNothing);
      expect(find.textContaining('Last seen'), findsNothing);
      // The gear (outlined, as the board); the Door sensor is behind it.
      expect(find.byTooltip('Gate settings'), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.text('Door sensor'), findsNothing);
      await _done(tester);
    });

    testWidgets('a live sensor: Closed, Open gate, no sensor line until it '
        'goes silent ("Last seen 3 h ago"); Open gate presses through the '
        'hub only', (tester) async {
      await show(tester, _gates(sensor: true));
      await engineLive(tester);
      hub.send(_doorTopic, {'contact': true}, at: now);
      await settle(tester);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Open gate'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);
      expect(find.textContaining('Last seen'), findsNothing);

      await tester.tap(find.text('Open gate'));
      await settle(tester);
      expect(find.text('Pressing…'), findsOneWidget);
      expect(presses().single['expect'], 'closed');
      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': true,
        'hub': now.millisecondsSinceEpoch,
      });
      await settle(tester);
      expect(find.text('Pressed'), findsOneWidget);
      expect(find.text('Opening'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);

      await later(tester, const Duration(minutes: 5));
      // A live report keeps the Engine ready past its 90 s window.
      hub.send(EngineTopics.state, _state, at: now);
      await settle(tester);
      expect(find.textContaining('Last seen'), findsNothing);

      // Silent for over 3 h: Unknown, and when it was last heard.
      await later(tester, const Duration(hours: 3));
      hub.send(EngineTopics.state, _state, at: now);
      await settle(tester);
      expect(find.text('Unknown'), findsWidgets);
      expect(find.text('Last seen 3 h ago'), findsOneWidget);
      // No command to the relay itself, ever.
      expect(sentTopics().where((t) => t.endsWith('/set')), isEmpty);
      expect(sentTopics().where((t) => t.startsWith('zigbee2mqtt/')), isEmpty);
      await _done(tester);
    });

    testWidgets("one press client: the tile's press while the page's is on "
        'its way is dropped; both then say Pressed', (tester) async {
      await prefs.setString(gatePhoneNameKey, 'Dana');
      await show(tester, _gates(sensor: true), withTile: true);
      await engineLive(tester);
      hub.send(_doorTopic, {'contact': true}, at: now);
      await settle(tester);
      expect(find.text('Open gate'), findsNWidgets(2));
      // The page's button (the tile's comes first in the tree).
      await tester.tap(find.text('Open gate').last);
      await settle(tester);
      expect(find.text('Pressing…'), findsNWidgets(2));
      // Past the disabled button: the tile's own press callback, called
      // while the page's press waits for the hub. One client per Home, so
      // it is dropped (a second client would send it).
      final tilePress = tester
          .widgetList<GateActionButton>(find.byType(GateActionButton))
          .first
          .onPress;
      expect(tilePress, isNotNull);
      tilePress!();
      await settle(tester);
      expect(presses(), hasLength(1));
      // The app's press: this phone's name and how (ziggate-history.md
      // §2.1); no model read in tests, so the name typed in Settings.
      expect((presses().single['n'], presses().single['h']), ('Dana', 'app'));
      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': true,
        'hub': now.millisecondsSinceEpoch,
      });
      await settle(tester);
      expect(find.text('Pressed'), findsNWidgets(2));
      expect(presses(), hasLength(1));
      await _done(tester);
    });

    testWidgets("a kept sensor value only: one tap, no sensor line", (
      tester,
    ) async {
      hub.retained[_doorTopic] = jsonEncode({'contact': true});
      await show(tester, _gates(sensor: true));
      await engineLive(tester);
      expect(find.text('Open gate'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);
      await _done(tester);
    });

    testWidgets('no sensor: the hold with its warning, pressing any state', (
      tester,
    ) async {
      await show(tester, _gates());
      await engineLive(tester);
      expect(find.text('No sensor'), findsWidgets);
      expect(find.text('Hold to press'), findsOneWidget);
      expect(find.text('May stop or close the gate'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);
      final hold = await tester.startGesture(
        tester.getCenter(find.text('Hold to press')),
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await hold.up();
      await settle(tester);
      expect(presses().single['expect'], 'any');
      expect(sentTopics().where((t) => t.endsWith('/set')), isEmpty);
      await _done(tester);
    });

    group('press with one tap (gate-one-tap.md)', () {
      const row = 'Press with one tap';
      late _Sink sink;
      List<Override> counted() => [
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
      ];
      setUp(() => sink = _Sink());

      Future<void> answerOk(WidgetTester tester) async {
        hub.send(GateTopics.result(_ieee), {
          'id': presses().last['id'],
          'ok': true,
          'hub': now.millisecondsSinceEpoch,
        });
        await settle(tester);
      }

      testWidgets('no sensor: off by default; on, the page and the tile say '
          'Press and one tap sends the hold\'s press', (tester) async {
        await show(tester, _gates(), withTile: true, extra: counted());
        await engineLive(tester);
        expect(
          tester
              .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, row))
              .value,
          isFalse,
        );
        expect(find.text('Hold to press'), findsNWidgets(2));
        await tester.tap(find.text(row));
        await settle(tester);
        expect(gatesOneTap(prefs, 'c1'), {_ieee});
        expect(sink.sent, ['gate_one_tap_changed {to: on}']);
        expect(find.text('Hold to press'), findsNothing);
        expect(find.text('Press'), findsNWidgets(2));
        // The warning stays under both buttons.
        expect(find.text('May stop or close the gate'), findsNWidgets(2));
        expect(presses(), isEmpty);
        await tester.tap(find.text('Press').last);
        await settle(tester);
        expect(presses().single['expect'], 'any');
        expect(sentTopics().where((t) => t.endsWith('/set')), isEmpty);
        // Counted only once the hub took it.
        expect(sink.sent, hasLength(1));
        await answerOk(tester);
        expect(find.text('Pressed'), findsWidgets);
        expect(sink.sent.last, 'gate_app_press {one_tap: on}');
        expect(sink.sent, hasLength(2));
        // Off again: the hold is back, on this phone only.
        await later(tester, const Duration(seconds: 4));
        await settle(tester);
        await tester.tap(find.text(row));
        await settle(tester);
        expect(gatesOneTap(prefs, 'c1'), isEmpty);
        expect(find.text('Hold to press'), findsNWidgets(2));
        expect(sink.sent.last, 'gate_one_tap_changed {to: off}');
        await _done(tester);
      });

      for (final locked in [true, false]) {
        testWidgets('the dashboard tile itself: one tap on its Press sends '
            "the hold's press (${locked ? 'locked' : 'unlocked'})", (
          tester,
        ) async {
          await setGateOneTap(prefs, 'c1', _ieee, on: true);
          await show(tester, _gates(), withTile: true, tileLocked: locked);
          await engineLive(tester);
          expect(find.text('Press'), findsNWidgets(2));
          await tester.tap(find.text('Press').first);
          await settle(tester);
          expect(presses().single['expect'], 'any');
          await _done(tester);
        });
      }

      testWidgets('a dimmed wall display: the touch that wakes it does not '
          'press from the tile; the next tap does', (tester) async {
        await setGateOneTap(prefs, 'c1', _ieee, on: true);
        await show(tester, _gates(), withTile: true);
        await engineLive(tester);
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(GatePage)),
        );
        scope.read(wallDimmedProvider.notifier).state = true;
        await settle(tester);
        await tester.tap(find.text('Press').first, warnIfMissed: false);
        await settle(tester);
        expect(presses(), isEmpty);
        // As WallDisplayScope does on that touch.
        scope.read(wallDimmedProvider.notifier).state = false;
        await settle(tester);
        await tester.tap(find.text('Press').first);
        await settle(tester);
        expect(presses(), hasLength(1));
        await _done(tester);
      });

      testWidgets('the choice is per gate: on for another gate of the Home, '
          'this one keeps the hold', (tester) async {
        const other = '0x00124b00aaaaaaaa';
        await setGateOneTap(prefs, 'c1', other, on: true);
        await show(
          tester,
          _gates()..apply(
            GateTopics.gate(other),
            jsonEncode({..._gateJson(name: 'Back gate'), 'ieee': other}),
          ),
        );
        await engineLive(tester);
        expect(find.text('Hold to press'), findsOneWidget);
        expect(find.text('Press'), findsNothing);
        expect(
          tester
              .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, row))
              .value,
          isFalse,
        );
        await _done(tester);
      });

      Future<void> holdOnce(WidgetTester tester) async {
        final hold = await tester.startGesture(
          tester.getCenter(find.text('Hold to press')),
        );
        await tester.pump(const Duration(milliseconds: 1100));
        await hold.up();
        await settle(tester);
      }

      testWidgets('off: a hold the hub took counts as a hold', (tester) async {
        await show(tester, _gates(), extra: counted());
        await engineLive(tester);
        await holdOnce(tester);
        expect(sink.sent, isEmpty);
        await answerOk(tester);
        expect(sink.sent, ['gate_app_press {one_tap: off}']);
        await _done(tester);
      });

      for (final on in [false, true]) {
        testWidgets('a press the hub refused counts as nothing '
            '(${on ? 'one tap' : 'the hold'})', (tester) async {
          await setGateOneTap(prefs, 'c1', _ieee, on: on);
          await show(tester, _gates(), extra: counted());
          await engineLive(tester);
          if (on) {
            await tester.tap(find.text('Press'));
            await settle(tester);
          } else {
            await holdOnce(tester);
          }
          hub.send(GateTopics.result(_ieee), {
            'id': presses().single['id'],
            'why': 'busy',
          });
          await settle(tester);
          expect(sink.sent, isEmpty);
          // Another phone pressed just now: the hold, whatever the switch.
          expect(find.text('Hold to press'), findsOneWidget);
          expect(find.text('Press'), findsNothing);
          await _done(tester);
        });
      }

      testWidgets('a gate with a sensor: no switch, and a kept choice does '
          'nothing; its presses are not counted', (tester) async {
        await setGateOneTap(prefs, 'c1', _ieee, on: true);
        await show(tester, _gates(sensor: true), extra: counted());
        await engineLive(tester);
        hub.send(_doorTopic, {'contact': false}, at: now);
        await settle(tester);
        expect(find.text(row), findsNothing);
        expect(find.text('Press'), findsNothing);
        expect(find.text('Hold to press'), findsOneWidget);
        await holdOnce(tester);
        await answerOk(tester);
        expect(sink.sent, isEmpty);
        await _done(tester);
      });

      testWidgets('an OPEN input: no switch, Open gate as before', (
        tester,
      ) async {
        await setGateOneTap(prefs, 'c1', _ieee, on: true);
        await show(tester, _gates(input: 'open'));
        await engineLive(tester);
        expect(find.text(row), findsNothing);
        expect(find.text('Open gate'), findsOneWidget);
        await _done(tester);
      });

      testWidgets('an OPEN input this phone left unconfirmed: no switch, '
          'the hold', (tester) async {
        await setGateOneTap(prefs, 'c1', _ieee, on: true);
        await setGateOpenUnconfirmed(prefs, 'c1', _ieee, 1);
        await show(tester, _gates(input: 'open'));
        await engineLive(tester);
        expect(find.text(row), findsNothing);
        expect(find.text('Hold to press'), findsOneWidget);
        await _done(tester);
      });

      testWidgets('on iPhone too, and in Hebrew', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await setGateOneTap(prefs, 'c1', _ieee, on: true);
          await show(tester, _gates(), locale: const Locale('he'));
          await engineLive(tester);
          expect(find.text('לחיצה בנגיעה אחת'), findsOneWidget);
          expect(find.text('לחיצה'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _done(tester);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    });

    // TalkBack keeps its focus on a node only while that node lives
    // (gate-polish.md §2).
    group('the button keeps one screen-reader node', () {
      const hold = 'Long-press to press the gate. May stop or close the gate';
      const onePress = 'Press the gate. May stop or close the gate';

      // The node a phone's screen reader gets for the button. The chip may
      // say the same word, but it is no button.
      int buttonNode(WidgetTester tester, String label) {
        final nodes = find.semantics.byPredicate((node) {
          final data = node.getSemanticsData();
          return !node.isMergedIntoParent &&
              data.flagsCollection.isButton &&
              data.label == label;
        }).evaluate();
        expect(nodes, hasLength(1), reason: label);
        return nodes.single.id;
      }

      Future<void> answerOk(WidgetTester tester) async {
        hub.send(GateTopics.result(_ieee), {
          'id': presses().last['id'],
          'ok': true,
          'hub': now.millisecondsSinceEpoch,
        });
        await settle(tester);
      }

      testWidgets('a sensor that goes silent and is heard again: Open gate, '
          'the hold with "Last seen" above it and the warning under it, and '
          'Open gate again', (tester) async {
        final semantics = tester.ensureSemantics();
        await show(tester, _gates(sensor: true));
        await engineLive(tester);
        hub.send(_doorTopic, {'contact': true}, at: now);
        await settle(tester);
        final id = buttonNode(tester, 'Open gate');

        // Silent for over 3 h, with the Engine reporting all along, as a
        // running hub does: the button never goes away.
        for (var minute = 0; minute < 185; minute++) {
          await later(tester, const Duration(minutes: 1));
          hub.send(EngineTopics.state, _state, at: now);
          await settle(tester);
        }
        expect(find.textContaining('Last seen'), findsOneWidget);
        expect(find.text('May stop or close the gate'), findsOneWidget);
        expect(buttonNode(tester, hold), id);

        hub.send(_doorTopic, {'contact': true}, at: now);
        await settle(tester);
        expect(find.textContaining('Last seen'), findsNothing);
        expect(buttonNode(tester, 'Open gate'), id);
        semantics.dispose();
        await _done(tester);
      });

      testWidgets('no sensor: the hold, Pressing…, Pressed and the hold', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await show(tester, _gates());
        await engineLive(tester);
        final id = buttonNode(tester, hold);
        final touch = await tester.startGesture(
          tester.getCenter(find.text('Hold to press')),
        );
        await tester.pump(const Duration(milliseconds: 1100));
        await touch.up();
        await settle(tester);
        expect(buttonNode(tester, 'Pressing…'), id);
        await answerOk(tester);
        expect(buttonNode(tester, 'Pressed'), id);
        await later(tester, const Duration(seconds: 4));
        expect(buttonNode(tester, hold), id);
        semantics.dispose();
        await _done(tester);
      });

      testWidgets('one tap: Press, Pressing…, Pressed and Press', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await setGateOneTap(prefs, 'c1', _ieee, on: true);
        await show(tester, _gates());
        await engineLive(tester);
        final id = buttonNode(tester, onePress);
        await tester.tap(find.text('Press'));
        await settle(tester);
        expect(buttonNode(tester, 'Pressing…'), id);
        await answerOk(tester);
        expect(buttonNode(tester, 'Pressed'), id);
        await later(tester, const Duration(seconds: 4));
        expect(buttonNode(tester, onePress), id);
        semantics.dispose();
        await _done(tester);
      });

      testWidgets('a sensor: Open gate, Pressing…, Pressed and Open gate', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await show(tester, _gates(sensor: true));
        await engineLive(tester);
        hub.send(_doorTopic, {'contact': true}, at: now);
        await settle(tester);
        final id = buttonNode(tester, 'Open gate');
        await tester.tap(find.text('Open gate'));
        await settle(tester);
        expect(buttonNode(tester, 'Pressing…'), id);
        await answerOk(tester);
        expect(find.text('Opening'), findsOneWidget);
        expect(buttonNode(tester, 'Pressed'), id);
        await later(tester, const Duration(seconds: 4));
        expect(buttonNode(tester, 'Open gate'), id);
        semantics.dispose();
        await _done(tester);
      });

      testWidgets("the dashboard's tile, through its panel: Open gate, "
          'Pressing…, Pressed and Open gate', (tester) async {
        final semantics = tester.ensureSemantics();
        await show(
          tester,
          _gates(sensor: true),
          pushPage: GlobalKey<NavigatorState>(),
        );
        await engineLive(tester);
        hub.send(_doorTopic, {'contact': true}, at: now);
        await settle(tester);
        final id = buttonNode(tester, 'Open gate');
        await tester.tap(
          find.descendant(
            of: find.byType(PanelTile),
            matching: find.text('Open gate'),
          ),
        );
        await settle(tester);
        expect(buttonNode(tester, 'Pressing…'), id);
        await answerOk(tester);
        expect(buttonNode(tester, 'Pressed'), id);
        await later(tester, const Duration(seconds: 4));
        expect(buttonNode(tester, 'Open gate'), id);
        semantics.dispose();
        await _done(tester);
      });
    });

    testWidgets("Engine off: Can't reach the gate, nothing to press, and no "
        '"Last seen" even with a live sensor', (tester) async {
      await show(
        tester,
        _gates(sensor: true),
        phase: HubEnginePhase.notInstalled,
      );
      hub.send(_doorTopic, {'contact': true}, at: now);
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsWidgets);
      expect(find.textContaining('Engine'), findsNothing);
      expect(find.byType(GateActionButton), findsNothing);
      expect(find.textContaining('Last seen'), findsNothing);
      await _done(tester);
    });

    testWidgets("away with the hub off the relay: Can't reach the gate", (
      tester,
    ) async {
      hub
        ..endpoint = MqttEndpoint.relay
        ..relay = FakeRelayLink(hubOnline: false);
      hub.retained[EngineTopics.state] = _state;
      await show(tester, _gates(sensor: true));
      expect(find.text("Can't reach the gate"), findsWidgets);
      expect(find.byType(GateActionButton), findsNothing);
      expect(find.textContaining('Last seen'), findsNothing);
      await _done(tester);
    });
  });

  group('the tile and the page show the same view', () {
    GateTileView tileView(WidgetTester tester) =>
        tester.widget<GateTile>(find.byType(GateTile)).view;
    GateChip pageChip(WidgetTester tester) => tester
        .widgetList<GateChipLabel>(find.byType(GateChipLabel))
        .firstWhere((c) => c.large)
        .chip;
    GateTileView? pageAction(WidgetTester tester) {
      final buttons = tester
          .widgetList<GateActionButton>(find.byType(GateActionButton))
          .toList();
      // The tile's comes first in the tree.
      return buttons.length < 2 ? null : buttons.last.view;
    }

    final cases =
        <
          ({
            String what,
            HomeGates Function() gates,
            HubEnginePhase phase,
            Set<String> missing,
            bool live,
            bool? closed,
            bool unconfirmed,
          })
        >[
          (
            what: 'checking',
            gates: () => _gates(sensor: true),
            phase: HubEnginePhase.running,
            missing: const {},
            live: false,
            closed: null,
            unconfirmed: false,
          ),
          (
            what: 'Engine off',
            gates: () => _gates(),
            phase: HubEnginePhase.notInstalled,
            missing: const {},
            live: false,
            closed: null,
            unconfirmed: false,
          ),
          (
            what: 'missing on the hub',
            gates: () => _gates(sensor: true),
            phase: HubEnginePhase.running,
            missing: const {_ieee},
            live: true,
            closed: true,
            unconfirmed: false,
          ),
          (
            what: 'closed',
            gates: () => _gates(sensor: true),
            phase: HubEnginePhase.running,
            missing: const {},
            live: true,
            closed: true,
            unconfirmed: false,
          ),
          (
            what: 'open',
            gates: () => _gates(sensor: true),
            phase: HubEnginePhase.running,
            missing: const {},
            live: true,
            closed: false,
            unconfirmed: false,
          ),
          (
            what: 'no sensor',
            gates: () => _gates(),
            phase: HubEnginePhase.running,
            missing: const {},
            live: true,
            closed: null,
            unconfirmed: false,
          ),
          (
            what: 'OPEN input',
            gates: () => _gates(input: 'open'),
            phase: HubEnginePhase.running,
            missing: const {},
            live: true,
            closed: null,
            unconfirmed: false,
          ),
          (
            what: 'OPEN input, unconfirmed on this phone',
            gates: () => _gates(input: 'open'),
            phase: HubEnginePhase.running,
            missing: const {},
            live: true,
            closed: null,
            unconfirmed: true,
          ),
        ];

    for (final c in cases) {
      testWidgets(c.what, (tester) async {
        if (c.unconfirmed) await setGateOpenUnconfirmed(prefs, 'c1', _ieee, 1);
        await show(
          tester,
          c.gates(),
          phase: c.phase,
          missing: c.missing,
          withTile: true,
        );
        if (c.live) await engineLive(tester);
        if (c.closed != null) {
          hub.send(_doorTopic, {'contact': c.closed}, at: now);
          await settle(tester);
        }
        final tile = tileView(tester);
        expect(pageChip(tester), tile.chip);
        if (tile.action == GateAction.none) {
          expect(pageAction(tester), isNull);
        } else {
          expect(pageAction(tester), tile);
        }
        await _done(tester);
      });
    }
  });

  group('the gear: why, Gate setup and Door sensor', () {
    Future<void> gear(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Gate settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('with the gate, its endpoint and the right start; no Door '
        'sensor row on the page', (tester) async {
      final opened = <_Opened>[];
      await show(
        tester,
        _gates(sensor: true, endpoint: 'l1', pressSeconds: 1.5),
        opened: opened,
        withHub: false,
      );
      expect(find.text('Door sensor'), findsNothing);
      await gear(tester);
      // Nothing to fix: just the two rows, the sensor's name under its.
      expect(find.text('Gate setup'), findsOneWidget);
      expect(find.text('Door sensor'), findsOneWidget);
      expect(find.text('Gate door'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      await tester.tap(find.text('Gate setup'));
      await tester.pumpAndSettle();
      await gear(tester);
      await tester.tap(find.text('Door sensor'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(2));
      expect(opened.map((o) => o.start), [
        GateSetupStart.input,
        GateSetupStart.sensor,
      ]);
      for (final o in opened) {
        expect(o.ieee, _ieee);
        expect(o.endpoint, 'l1');
        expect(o.existing?.endpoint, 'l1');
        expect(o.existing?.pressSeconds, 1.5);
        expect(o.existing?.sensor?.ieee, _door);
        expect(o.openUnconfirmed, isFalse);
      }
      await _done(tester);
    });

    testWidgets('a gate this phone holds says so (setup starts at press '
        'twice)', (tester) async {
      await setGateOpenUnconfirmed(prefs, 'c1', _ieee, 1);
      final opened = <_Opened>[];
      await show(
        tester,
        _gates(input: 'open', sensor: true),
        opened: opened,
        withHub: false,
      );
      await gear(tester);
      await tester.tap(find.text('Door sensor'));
      await tester.pumpAndSettle();
      expect(opened.single.start, GateSetupStart.sensor);
      expect(opened.single.openUnconfirmed, isTrue);
      await _done(tester);
    });

    testWidgets('one setup at a time', (tester) async {
      final opened = <_Opened>[];
      final setupOpen = Completer<void>();
      addTearDown(hub.dispose);
      await tester.pumpWidget(
        _app(
          _overrides(gates: _gates(sensor: true), prefs: prefs),
          opened: opened,
          setupOpen: setupOpen.future,
        ),
      );
      await settle(tester);
      await gear(tester);
      await tester.tap(find.text('Door sensor'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      await gear(tester);
      await tester.tap(find.text('Gate setup'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1), reason: 'the first is still open');
      setupOpen.complete();
      await settle(tester);
      await gear(tester);
      await tester.tap(find.text('Door sensor'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(2));
      await _done(tester);
    });

    testWidgets('no sensor: the row says so', (tester) async {
      await show(tester, _gates(), withHub: false);
      expect(find.text('No sensor'), findsNothing);
      await gear(tester);
      expect(find.text('Door sensor'), findsOneWidget);
      expect(find.text('No sensor'), findsOneWidget);
      await _done(tester);
    });

    for (final (what, phase, cause, fix) in [
      (
        'Engine not installed',
        HubEnginePhase.notInstalled,
        'Hub needs setting up',
        'Set up',
      ),
      (
        'Engine waiting for consent',
        HubEnginePhase.needsConsent,
        'Hub needs setting up',
        'Set up',
      ),
      (
        'Engine stopped itself',
        HubEnginePhase.stoppedSelf,
        'Hub is off',
        'Turn on',
      ),
    ]) {
      testWidgets('$what: Can\'t reach the gate, "$cause" under it; the '
          'gear says it too, and $fix opens the setup\'s install', (
        tester,
      ) async {
        final opened = <_Opened>[];
        await show(tester, _gates(sensor: true), phase: phase, opened: opened);
        expect(find.text("Can't reach the gate"), findsOneWidget);
        // On the page, under the chip (the tile never says it).
        expect(find.text(cause), findsOneWidget);
        await gear(tester);
        expect(find.text(cause), findsNWidgets(2));
        expect(find.textContaining('Engine'), findsNothing);
        await tester.tap(find.widgetWithText(OutlinedButton, fix));
        await tester.pumpAndSettle();
        expect(opened.single.start, GateSetupStart.hub);
        expect(opened.single.existing?.ieee, _ieee);
        await _done(tester);
      });
    }

    testWidgets('settings missing on the hub: said, Gate setup under it', (
      tester,
    ) async {
      final opened = <_Opened>[];
      await show(
        tester,
        _gates(sensor: true),
        missing: const {_ieee},
        opened: opened,
      );
      expect(find.text("Can't reach the gate"), findsOneWidget);
      expect(find.text('Gate settings missing on the hub'), findsOneWidget);
      await gear(tester);
      expect(find.text('Gate settings missing on the hub'), findsNWidgets(2));
      expect(find.byType(OutlinedButton), findsNothing);
      await tester.tap(find.text('Gate setup'));
      await tester.pumpAndSettle();
      expect(opened.single.start, GateSetupStart.input);
      await _done(tester);
    });

    testWidgets("connection lost: no cause line, nothing to fix", (
      tester,
    ) async {
      hub
        ..endpoint = MqttEndpoint.relay
        ..relay = FakeRelayLink(hubOnline: false);
      hub.retained[EngineTopics.state] = _state;
      await show(tester, _gates(sensor: true));
      await gear(tester);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.text('Gate setup'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('a gate or garage controller: no Gate setup, no Door '
        'sensor; the gear holds only Add to a dashboard', (tester) async {
      await show(tester, _gates(kind: 'trigger'), withHub: false);
      expect(find.text('Door sensor'), findsNothing);
      await gear(tester);
      expect(find.text('Add to a dashboard'), findsOneWidget);
      expect(find.text('Gate setup'), findsNothing);
      expect(find.text('Door sensor'), findsNothing);
      expect(find.text('Buttons'), findsNothing);
      await _done(tester);
    });

    testWidgets('a controller whose device the list lacks: no gear', (
      tester,
    ) async {
      await show(
        tester,
        _gates(kind: 'trigger'),
        withHub: false,
        devices: const [],
      );
      expect(find.byTooltip('Gate settings'), findsNothing);
      await _done(tester);
    });

    testWidgets('a gate copy from a newer Engine: Update ZigDash, the gear '
        "holds only Add to a dashboard, the relay's own name as the title", (
      tester,
    ) async {
      await show(tester, _gates(v: 2), withHub: false);
      expect(find.text('Update ZigDash'), findsOneWidget);
      expect(find.text('Door sensor'), findsNothing);
      expect(find.text('Gate relay'), findsOneWidget);
      await gear(tester);
      expect(find.text('Add to a dashboard'), findsOneWidget);
      expect(find.text('Gate setup'), findsNothing);
      await _done(tester);
    });

    testWidgets('the gear scrolls: at text size 2, with why on top, every '
        'row is reachable', (tester) async {
      await show(
        tester,
        _gates(sensor: true),
        withHub: false,
        phase: HubEnginePhase.notInstalled,
        textScale: 2,
        extra: [
          dashboardsForConnectionProvider.overrideWith(
            (ref, _) => Stream.value(const []),
          ),
        ],
      );
      await gear(tester);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Add to a dashboard'),
        50,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Add to a dashboard'));
      await tester.pumpAndSettle();
      expect(find.byType(AddDeviceSheet), findsOneWidget);
      await _done(tester);
    });

    testWidgets('Add to a dashboard (people-invite-simple.md A5): last in '
        "the gear, it opens the Devices menu's sheet for the relay", (
      tester,
    ) async {
      await show(
        tester,
        _gates(sensor: true),
        withHub: false,
        extra: [
          dashboardsForConnectionProvider.overrideWith(
            (ref, _) => Stream.value(const []),
          ),
        ],
      );
      await gear(tester);
      final rows = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title! as Text).data)
          .toList();
      expect(rows.last, 'Add to a dashboard');
      await tester.tap(find.text('Add to a dashboard'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<AddDeviceSheet>(find.byType(AddDeviceSheet));
      expect(sheet.connectionId, 'c1');
      expect(sheet.device.ieeeAddress, _ieee);
      expect(sheet.device.friendlyName, 'Gate relay');
      expect(sheet.dashboardId, isNull, reason: "as the Devices tab's menu");
      await _done(tester);
    });

    testWidgets("its dashboard tile's name comes first", (tester) async {
      await tester.pumpWidget(
        _app([
          ..._overrides(gates: _gates(), prefs: prefs),
          deviceTilesProvider.overrideWith(
            (ref, _) => Stream.value([
              (
                _panel().copyWith(name: 'Driveway'),
                Dashboard(
                  id: 'd1',
                  connectionId: 'c1',
                  name: 'Home',
                  topicPrefix: 'zigbee2mqtt',
                  colorSeed: 0xFF3B82F6,
                  iconCodepoint: 0xe318,
                  locked: false,
                  sortOrder: 0,
                  createdAt: DateTime(2026, 12, 1),
                  updatedAt: DateTime(2026, 12, 1),
                ),
                null,
              ),
            ]),
          ),
        ]),
      );
      await settle(tester);
      expect(find.text('Driveway'), findsOneWidget);
      expect(find.text('Front gate'), findsNothing);
      await _done(tester);
    });

    testWidgets("a gate set up under the relay's address: the relay's name "
        'as the title, not the address', (tester) async {
      await show(tester, _gates(name: _ieee), withHub: false);
      expect(find.text('Gate relay'), findsOneWidget);
      expect(find.text(_ieee), findsNothing);
      await _done(tester);
    });
  });

  group('the rows that wait for gate history (H2)', () {
    testWidgets('hidden by default', (tester) async {
      await show(tester, _gates(sensor: true), withHub: false);
      expect(find.text('Gate alerts'), findsNothing);
      expect(find.text('Set up alerts'), findsNothing);
      expect(find.text('History'), findsNothing);
      await _done(tester);
    });

    for (final (state, shows) in [
      (GateNoticeRow.setUp, 'Set up alerts'),
      (GateNoticeRow.off, 'Gate alerts'),
      (GateNoticeRow.on, 'Gate alerts'),
    ]) {
      testWidgets('alerts: ${state.name}', (tester) async {
        addTearDown(hub.dispose);
        await tester.pumpWidget(
          _app([
            ..._overrides(gates: _gates(), prefs: prefs),
            gateNoticeRowProvider.overrideWith((ref, _) => state),
          ]),
        );
        await settle(tester);
        expect(find.text(shows), findsOneWidget);
        if (state != GateNoticeRow.setUp) {
          expect(
            tester.widget<SwitchListTile>(_alertsSwitch).value,
            state == GateNoticeRow.on,
          );
        }
        await _done(tester);
      });
    }

    testWidgets('History with its newest row', (tester) async {
      addTearDown(hub.dispose);
      await tester.pumpWidget(
        _app([
          ..._overrides(gates: _gates(), prefs: prefs, now: () => now),
          gateHistoryRowProvider.overrideWith(
            (ref, _) => GateHistoryRow(
              GateHistoryKind.history,
              GateRow(
                GateRowKind.closed,
                DateTime(now.year, now.month, now.day, 18, 21),
              ),
            ),
          ),
        ]),
      );
      await settle(tester);
      expect(find.text('History'), findsOneWidget);
      // The phone's 12 h clock (the test's default).
      expect(find.text('Closed · 6:21 PM'), findsOneWidget);
      // Its icon in the title's ink.
      expect(tester.widget<Icon>(find.byIcon(Icons.history)).color, isNull);
      await _done(tester);
    });
  });

  group('gate history and notices from the hub (H2)', () {
    /// An Engine that keeps the log, live, and its log and phones map.
    Future<void> engineKeepsLog(
      WidgetTester tester, {
      List<Map<String, Object?>> log = const [],
      Map<String, Object?> phones = const {},
    }) async {
      hub.answerPings(() => now.millisecondsSinceEpoch);
      hub.setGates({_ieee}, from: 'phone-a');
      hub.send(GateTopics.log, {
        'v': 1,
        'at': now.millisecondsSinceEpoch,
        'e': log,
      }, retain: true);
      hub.send(GateTopics.phones, phones, retain: true);
      hub.send(EngineTopics.state, _state2, at: now);
      await settle(tester);
    }

    AlertsConfig alertsWith(List<String> ids) => AlertsConfig(
      connectionId: 'c1',
      home: 'Home',
      base: 'zigbee2mqtt',
      timeZone: 'UTC',
      phones: [
        for (final id in ids)
          AlertPhone(id: id, name: id, endpoint: 'e', p256dh: 'k', auth: 'a'),
      ],
    );

    Future<void> showWith(
      WidgetTester tester, {
      AlertsConfig? alerts,
      MqttEndpoint endpoint = MqttEndpoint.local,
    }) async {
      addTearDown(hub.dispose);
      hub.endpoint = endpoint;
      await tester.pumpWidget(
        _app([
          ..._overrides(gates: _gates(sensor: true), prefs: prefs, hub: hub),
          alertsConfigProvider.overrideWith((ref, _) => Stream.value(alerts)),
        ]),
      );
      await settle(tester);
    }

    List<Map<String, Object?>> phoneSets() => [
      for (final (t, b) in hub.published)
        if (t == GateTopics.phonesSet) b,
    ];

    testWidgets('an old Engine (gates: 1) heard live: no History row, no '
        'switch, no Engine words', (tester) async {
      await prefs.setString('alerts.phone.id', 'p1');
      await showWith(tester, alerts: alertsWith(['p1']));
      await engineLive(tester);
      expect(find.text('History'), findsNothing);
      expect(find.byIcon(Icons.history), findsNothing);
      expect(find.textContaining('Engine'), findsNothing);
      expect(find.text('Gate alerts'), findsNothing);
      await tester.tap(find.byTooltip('Gate settings'));
      await tester.pumpAndSettle();
      expect(find.text('Hub needs an update'), findsOneWidget);
      await _done(tester);
    });

    group('opens today (gate-polish.md §4)', () {
      final today = find.byKey(const Key('gate-history-today'));
      Map<String, Object?> opened(DateTime t) => {
        't': t.millisecondsSinceEpoch,
        'g': _ieee,
        'k': 'o',
      };

      Future<void> showAt(
        WidgetTester tester,
        DateTime at,
        List<Map<String, Object?>> log, {
        bool sensor = true,
      }) async {
        now = at;
        addTearDown(hub.dispose);
        await tester.pumpWidget(
          _app(
            _overrides(
              gates: _gates(sensor: sensor),
              prefs: prefs,
              hub: hub,
              now: () => now,
            ),
          ),
        );
        await settle(tester);
        await engineKeepsLog(tester, log: log);
      }

      testWidgets('"3 today" before the chevron; gone once midnight passes '
          'and the minute timer redraws the page', (tester) async {
        await showAt(tester, DateTime(2026, 12, 18, 23, 58), [
          opened(DateTime(2026, 12, 17, 23)),
          opened(DateTime(2026, 12, 18, 7)),
          opened(DateTime(2026, 12, 18, 8)),
          opened(DateTime(2026, 12, 18, 9)),
        ]);
        expect(find.text('History'), findsOneWidget);
        expect(find.text('3 today'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('3 today')).dx,
          lessThan(
            tester
                .getTopLeft(
                  find.descendant(
                    of: find.ancestor(
                      of: find.text('History'),
                      matching: find.byType(ListTile),
                    ),
                    matching: find.byIcon(Icons.chevron_right),
                  ),
                )
                .dx,
          ),
        );
        // Nothing but the clock moves: the page's minute timer redraws it.
        await later(tester, const Duration(minutes: 1));
        expect(find.text('3 today'), findsOneWidget);
        await later(tester, const Duration(minutes: 2));
        expect(find.text('History'), findsOneWidget);
        expect(today, findsNothing);
        await _done(tester);
      });

      testWidgets('a gate with no sensor: the presses the relay confirmed, '
          'not one with no answer nor a refusal', (tester) async {
        Map<String, Object?> entry(DateTime t, String k, {String? w}) => {
          't': t.millisecondsSinceEpoch,
          'g': _ieee,
          'k': k,
          'w': ?w,
        };
        await showAt(tester, DateTime(2026, 12, 18, 12), [
          entry(DateTime(2026, 12, 17, 22), 'p'),
          entry(DateTime(2026, 12, 18, 7), 'p'),
          entry(DateTime(2026, 12, 18, 8), 'p', w: 'no_answer'),
          entry(DateTime(2026, 12, 18, 9), 'x', w: 'busy'),
          entry(DateTime(2026, 12, 18, 10), 'p'),
        ], sensor: false);
        expect(find.text('2 today'), findsOneWidget);
        await _done(tester);
      });

      testWidgets('none when nothing opened today', (tester) async {
        await showAt(tester, DateTime(2026, 12, 18, 12), [
          opened(DateTime(2026, 12, 17, 9)),
        ]);
        expect(find.text('History'), findsOneWidget);
        expect(today, findsNothing);
        await _done(tester);
      });

      testWidgets("none when the log can't show all of today (its first "
          'entry is from today)', (tester) async {
        await showAt(tester, DateTime(2026, 12, 18, 12), [
          opened(DateTime(2026, 12, 18, 7)),
          opened(DateTime(2026, 12, 18, 8)),
        ]);
        expect(find.text('History'), findsOneWidget);
        expect(today, findsNothing);
        await _done(tester);
      });
    });

    testWidgets('History shows the newest row of this gate', (tester) async {
      await showWith(tester);
      final t = DateTime(now.year, now.month, now.day, 18, 21);
      await engineKeepsLog(
        tester,
        log: [
          {'t': t.millisecondsSinceEpoch, 'g': _ieee, 'k': 'c'},
          {'t': t.millisecondsSinceEpoch + 1, 'g': '0xother', 'k': 'o', 'z': 1},
        ],
      );
      expect(find.text('History'), findsOneWidget);
      // The phone's 12 h clock (the test's default).
      expect(find.text('Closed · 6:21 PM'), findsOneWidget);
      await _done(tester);
    });

    testWidgets("no Alerts on this phone: Set up alerts", (tester) async {
      await showWith(tester, alerts: alertsWith(['someone-else']));
      await engineKeepsLog(tester);
      expect(find.text('Set up alerts'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, 'Gate alerts'), findsNothing);
      await _done(tester);
    });

    // docs/design/ios-3.12.md §8: the same Home on an iPhone, which has no
    // push yet: the gate page opens with History, without the alerts row,
    // and offers nothing Android-only.
    testWidgets('on an iPhone: no alerts row, nothing Android-only', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await showWith(tester, alerts: alertsWith(['someone-else']));
        await engineKeepsLog(tester);
        expect(find.byType(GatePage), findsOneWidget);
        expect(find.text('History'), findsOneWidget);
        expect(find.text('Set up alerts'), findsNothing);
        expect(find.text('Gate alerts'), findsNothing);
        expect(find.byType(SwitchListTile), findsNothing);
        final android = RegExp(
          r'NFC|widget|Quick Settings|notification|Android|Google',
          caseSensitive: false,
        );
        for (final t in tester.widgetList<Text>(find.byType(Text))) {
          final text = t.data ?? t.textSpan?.toPlainText() ?? '';
          expect(android.hasMatch(text), isFalse, reason: text);
        }
        await _done(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    for (final (answer, staysOn) in [
      ({'ok': true}, true),
      ({'why': 'not_home'}, false),
      ({'why': 'blocked'}, false),
      ({'why': 'stopped'}, false),
      (null, false),
    ]) {
      testWidgets('the switch writes this phone\'s entry; the hub answers '
          '${answer ?? 'nothing'}', (tester) async {
        await prefs.setString('alerts.phone.id', 'p1');
        await prefs.setString(gatePhoneNameKey, 'Dana');
        await showWith(tester, alerts: alertsWith(['p1']));
        await engineKeepsLog(tester);
        if (answer != null) {
          hub.onPublish = (topic, body) {
            if (topic != GateTopics.phonesSet) return;
            hub.send(GateTopics.phonesResult, {'id': body['id'], ...answer});
          };
        }
        bool value() => tester.widget<SwitchListTile>(_alertsSwitch).value;
        expect(value(), isFalse);
        await tester.tap(_alertsSwitch);
        await settle(tester);
        final [set] = phoneSets();
        expect(set['from'], gatePhoneId(prefs));
        expect(
          {
            for (final k in ['n', 'alerts', 'notify']) k: set[k],
          },
          {'n': 'Dana', 'alerts': 'p1', 'notify': true},
        );
        await later(tester, const Duration(seconds: 6));
        expect(value(), staysOn, reason: 'a refusal puts it back, quietly');
        expect(find.byType(SnackBar), findsNothing);
        expect(presses(), isEmpty, reason: 'never a press');
        await _done(tester);
      });
    }

    testWidgets('the page closed while the write waits: nothing breaks', (
      tester,
    ) async {
      await prefs.setString('alerts.phone.id', 'p1');
      await showWith(tester, alerts: alertsWith(['p1']));
      await engineKeepsLog(tester);
      await tester.tap(_alertsSwitch);
      await settle(tester);
      expect(phoneSets(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 7));
      expect(tester.takeException(), isNull);
    });

    testWidgets('once the phones map agrees, the map draws the switch again: '
        'a later change there shows', (tester) async {
      await prefs.setString('alerts.phone.id', 'p1');
      await showWith(tester, alerts: alertsWith(['p1']));
      await engineKeepsLog(tester);
      final me = gatePhoneId(prefs);
      hub.onPublish = (topic, body) {
        if (topic != GateTopics.phonesSet) return;
        hub.send(GateTopics.phonesResult, {'id': body['id'], 'ok': true});
        hub.send(GateTopics.phones, {
          me: {'n': 'Dana', 'alerts': 'p1', 'notify': true},
        }, retain: true);
      };
      bool value() => tester.widget<SwitchListTile>(_alertsSwitch).value;
      await tester.tap(_alertsSwitch);
      await settle(tester);
      expect(value(), isTrue);
      // Turned off elsewhere (the entry aged out of a full map).
      hub.send(GateTopics.phones, {
        me: {'n': 'Dana', 'alerts': 'p1', 'notify': false},
      }, retain: true);
      await settle(tester);
      expect(value(), isFalse);
      await _done(tester);
    });

    testWidgets("the phones map's notify draws the switch on", (tester) async {
      await prefs.setString('alerts.phone.id', 'p1');
      await showWith(tester, alerts: alertsWith(['p1']));
      await engineKeepsLog(
        tester,
        phones: {
          gatePhoneId(prefs): {'n': 'Dana', 'alerts': 'p1', 'notify': true},
        },
      );
      expect(tester.widget<SwitchListTile>(_alertsSwitch).value, isTrue);
      await _done(tester);
    });

    testWidgets('away (through the relay): the switch is drawn but writes '
        'nothing', (tester) async {
      await prefs.setString('alerts.phone.id', 'p1');
      await showWith(
        tester,
        alerts: alertsWith(['p1']),
        endpoint: MqttEndpoint.relay,
      );
      await engineKeepsLog(tester);
      final tile = tester.widget<SwitchListTile>(_alertsSwitch);
      expect(tile.onChanged, isNull);
      await tester.tap(_alertsSwitch);
      await settle(tester);
      expect(phoneSets(), isEmpty);
      await _done(tester);
    });

    testWidgets('no switch on iPhone', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await prefs.setString('alerts.phone.id', 'p1');
        await showWith(tester, alerts: alertsWith(['p1']));
        await engineKeepsLog(tester);
        expect(find.text('History'), findsOneWidget);
        expect(find.text('Gate alerts'), findsNothing);
        expect(find.text('Set up alerts'), findsNothing);
        await _done(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a name renamed in Settings reaches the phones map, once, at '
        'home', (tester) async {
      await prefs.setString(gatePhoneNameKey, 'Dana S24');
      await showWith(tester);
      await engineKeepsLog(
        tester,
        phones: {
          gatePhoneId(prefs): {'n': 'Dana', 'notify': false},
        },
      );
      expect(phoneSets(), hasLength(1));
      expect(phoneSets().single['n'], 'Dana S24');
      expect(phoneSets().single.containsKey('notify'), isFalse);
      await _done(tester);
    });

    testWidgets('a hub that keeps the name differently is never chased: one '
        'write while the page is open', (tester) async {
      await prefs.setString(gatePhoneNameKey, 'Dana S24');
      await showWith(tester);
      // Each write answered and the map republished, with another name.
      hub.onPublish = (topic, body) {
        if (topic != GateTopics.phonesSet) return;
        hub.send(GateTopics.phonesResult, {'id': body['id'], 'ok': true});
        hub.send(GateTopics.phones, {
          gatePhoneId(prefs): {'n': 'Dana S2', 'notify': false},
        }, retain: true);
      };
      await engineKeepsLog(
        tester,
        phones: {
          gatePhoneId(prefs): {'n': 'Dana', 'notify': false},
        },
      );
      for (var i = 0; i < 5; i++) {
        await later(tester, const Duration(seconds: 2));
      }
      expect(phoneSets(), hasLength(1));
      await _done(tester);
    });
  });

  group('ways out, through the router', () {
    Widget routed(List<Override> overrides, GoRouter router) => ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );

    GoRouter router(String initial) => GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/dash',
          builder: (_, _) => Scaffold(
            body: SizedBox(
              width: 380,
              child: PanelTile(
                connectionId: 'c1',
                dashboardId: 'd1',
                topicPrefix: 'zigbee2mqtt',
                panel: _panel(),
                locked: true,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/connections/:id/automations',
          builder: (_, _) => const Scaffold(body: Text('Automations tab')),
        ),
        GoRoute(
          path: '/connections/:id/gates/:ieee',
          builder: (_, state) => GatePage(
            connectionId: state.pathParameters['id']!,
            ieee: state.pathParameters['ieee']!,
          ),
        ),
        GoRoute(
          path: '/connections/:id/devices/:ieee',
          builder: (_, state) => Scaffold(
            body: Text('device ${state.pathParameters['ieee']}'),
          ),
        ),
        GoRoute(
          path: '/connections/:id/gates/:ieee/history',
          builder: (_, state) => GateHistoryScreen(
            connectionId: state.pathParameters['id']!,
            ieee: state.pathParameters['ieee']!,
          ),
        ),
      ],
    );

    testWidgets('History opens the gate\'s history; Back is the page', (
      tester,
    ) async {
      final r = router(Routes.homeGate('c1', _ieee));
      addTearDown(r.dispose);
      await tester.pumpWidget(
        routed([
          ..._overrides(gates: _gates(), prefs: prefs),
          gateHistoryRowProvider.overrideWith(
            (ref, _) => const GateHistoryRow(GateHistoryKind.history),
          ),
        ], r),
      );
      await settle(tester);
      await tester.tap(find.text('History'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GateHistoryScreen), findsOneWidget);
      expect(r.canPop(), isTrue, reason: 'pushed on the page');
      r.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GatePage), findsOneWidget);
      await _done(tester);
    });

    Future<void> showRouted(
      WidgetTester tester,
      HomeGates gates, {
      HubEnginePhase phase = HubEnginePhase.running,
    }) async {
      addTearDown(hub.dispose);
      final r = router(Routes.homeGate('c1', _ieee));
      addTearDown(r.dispose);
      await tester.pumpWidget(
        routed(
          _overrides(
            gates: gates,
            prefs: prefs,
            hub: hub,
            phase: phase,
            now: () => now,
          ),
          r,
        ),
      );
      await settle(tester);
    }

    Future<void> updateGoesToAutomations(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Gate settings'));
      await tester.pumpAndSettle();
      expect(find.text('Hub needs an update'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Update'));
      await tester.pumpAndSettle();
      expect(find.text('Automations tab'), findsOneWidget);
      expect(find.byType(GatePage), findsNothing);
    }

    testWidgets("the door sensor's battery row opens the sensor's own page "
        '(gate-polish.md §3)', (tester) async {
      await showRouted(tester, _gates(sensor: true));
      await engineLive(tester);
      hub.send(_doorTopic, {'contact': true, 'battery': 10}, at: now);
      await settle(tester);
      await tester.tap(find.byKey(const Key('gate-sensor-battery')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('device $_door'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('an Engine without gates, heard live: Hub needs an update; '
        'Update goes to Automations', (tester) async {
      await showRouted(tester, _gates(sensor: true));
      hub.answerPings(() => now.millisecondsSinceEpoch);
      hub.send(EngineTopics.state, jsonEncode({'engine': '3.8.0'}), at: now);
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsOneWidget);
      await updateGoesToAutomations(tester);
      await _done(tester);
    });

    testWidgets('Zigbee2MQTT too old: Hub needs an update; Update goes to '
        'Automations', (tester) async {
      await showRouted(
        tester,
        _gates(sensor: true),
        phase: HubEnginePhase.tooOld,
      );
      expect(find.text("Can't reach the gate"), findsOneWidget);
      await updateGoesToAutomations(tester);
      await _done(tester);
    });

    testWidgets('a controller (no setup): the gear says why and its Set up '
        'goes to Automations; the tooltip fits a sheet with no setup row', (
      tester,
    ) async {
      await showRouted(
        tester,
        _gates(kind: 'trigger'),
        phase: HubEnginePhase.notInstalled,
      );
      await tester.tap(find.byTooltip('Gate settings'));
      await tester.pumpAndSettle();
      expect(find.text('Hub needs setting up'), findsNWidgets(2));
      expect(find.text('Gate setup'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Set up'));
      await tester.pumpAndSettle();
      expect(find.text('Automations tab'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('an Engine without the log: no History row at all', (
      tester,
    ) async {
      final r = router(Routes.homeGate('c1', _ieee));
      addTearDown(r.dispose);
      await tester.pumpWidget(
        routed([
          ..._overrides(gates: _gates(), prefs: prefs),
          gateHistoryRowProvider.overrideWith(
            (ref, _) => const GateHistoryRow(GateHistoryKind.updateEngine),
          ),
        ], r),
      );
      await settle(tester);
      expect(find.text('History'), findsNothing);
      expect(find.byIcon(Icons.history), findsNothing);
      expect(find.textContaining('Engine'), findsNothing);
      // Why is behind the gear; its Update goes to Automations, as the
      // History row's Update the Engine did.
      await tester.tap(find.byTooltip('Gate settings'));
      await tester.pumpAndSettle();
      expect(find.text('Hub needs an update'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Update'));
      await tester.pumpAndSettle();
      expect(find.text('Automations tab'), findsOneWidget);
      expect(find.byType(GatePage), findsNothing);
      await _done(tester);
    });

    testWidgets('the tile: its header pushes the gate page; Engine off offers '
        'nothing to press', (tester) async {
      final r = router('/dash');
      addTearDown(r.dispose);
      await tester.pumpWidget(
        routed(
          _overrides(
            gates: _gates(),
            prefs: prefs,
            phase: HubEnginePhase.notInstalled,
          ),
          r,
        ),
      );
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsOneWidget);
      expect(find.byType(GateActionButton), findsNothing);

      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.byType(GatePage), findsOneWidget);
      expect(find.text('Front gate'), findsOneWidget);
      expect(r.canPop(), isTrue);
      await _done(tester);
    });
    testWidgets("the tile when the broker can't be reached: no age chip over "
        'its own state, and its header still opens the page', (tester) async {
      final r = router('/dash');
      addTearDown(r.dispose);
      await tester.pumpWidget(
        routed([
          ..._overrides(gates: _gates(), prefs: prefs),
          connectionStatusProvider.overrideWith(
            (ref, _) => Stream.value(MqttStatus.disconnected),
          ),
          panelValueSnapshotProvider.overrideWith(
            (ref, _) => Stream.value(
              PanelValueSnapshot(
                value: '{"state":"OFF"}',
                receivedAt: DateTime(2026, 12, 1),
                connectionGeneration: 1,
                freshness: PanelFreshness.stale,
              ),
            ),
          ),
        ], r),
      );
      await settle(tester);
      expect(find.text('Last known'), findsNothing);
      expect(find.text('Dec 1'), findsNothing);
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.byType(GatePage), findsOneWidget);
      await _done(tester);
    });
  });

  testWidgets('opened before the gates are known: a wait, not the device '
      'page', (tester) async {
    await tester.pumpWidget(
      _app([
        ..._overrides(gates: HomeGates(), prefs: prefs),
        homeGatesProvider.overrideWith(
          (ref, _) => const Stream<HomeGatesView>.empty(),
        ),
      ]),
    );
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(DevicePage), findsNothing);
    await _done(tester);
  });

  List<Override> devicePageOverrides() {
    final db = AppDatabase.test(NativeDatabase.memory());
    return [
      appDatabaseProvider.overrideWith((ref) {
        ref.onDispose(db.close);
        return db;
      }),
      dashboardsForConnectionProvider.overrideWith(
        (ref, _) => Stream.value(const []),
      ),
      deviceHealthProvider.overrideWith((ref, _) => Stream.value(const [])),
      availabilityConfigProvider.overrideWith(
        (ref, _) => Stream.value(AvailabilityConfig.unknown),
      ),
      unassignedDevicesProvider.overrideWith(
        (ref, _) => const AsyncValue.data([]),
      ),
    ];
  }

  testWidgets("the gates can't be read: the device page, no endless wait", (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([
        ..._overrides(gates: HomeGates(), prefs: prefs),
        homeGatesProvider.overrideWith(
          (ref, _) => Stream<HomeGatesView>.error(StateError('no guard')),
        ),
        ...devicePageOverrides(),
      ]),
    );
    await settle(tester);
    expect(find.byType(DevicePage), findsOneWidget);
    await _done(tester);
  });

  testWidgets('a gate unmarked while its page is open: the device page', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([
        ..._overrides(gates: _gates(removed: true), prefs: prefs),
        ...devicePageOverrides(),
      ]),
    );
    await settle(tester);
    expect(find.byType(DevicePage), findsOneWidget);
    expect(find.byType(GateChipLabel), findsNothing);
    await _done(tester);
  });

  testWidgets('Hebrew at text size 2: the hold and its rows lay out', (
    tester,
  ) async {
    await show(
      tester,
      _gates(sensor: true),
      locale: const Locale('he'),
      textScale: 2,
    );
    await engineLive(tester);
    hub.send(_doorTopic, {'contact': false}, at: now);
    await settle(tester);
    expect(find.text('עלול לעצור או לסגור את השער'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester);
  });

  group('People\'s row (people-navigation.md, change 1)', () {
    final people = find.byKey(const Key('gate-people'));

    testWidgets('the last row of the card under Open, right above History', (tester) async {
      await show(tester, _gates(), extra: [
        peopleGateRowProvider.overrideWith((ref, _) => true),
        gateNoticeRowProvider.overrideWith((ref, _) => GateNoticeRow.on),
        gateHistoryRowProvider.overrideWith((ref, _) => const GateHistoryRow(GateHistoryKind.history)),
      ]);
      await settle(tester);
      expect(people, findsOneWidget);
      expect(find.descendant(of: people, matching: find.text('People')), findsOneWidget);
      expect(find.descendant(of: people, matching: find.byIcon(Icons.group_outlined)), findsOneWidget);
      final card = find.ancestor(of: people, matching: find.byType(Card));
      expect(find.descendant(of: card, matching: _alertsSwitch), findsOneWidget);
      expect(tester.getTopLeft(people).dy, greaterThan(tester.getTopLeft(_alertsSwitch).dy));
      expect(tester.getTopLeft(people).dy, lessThan(tester.getTopLeft(find.text('History')).dy));
      await _done(tester);
    });

    testWidgets('hidden when its rule says so', (tester) async {
      await show(tester, _gates(), extra: [peopleGateRowProvider.overrideWith((ref, _) => false)]);
      await settle(tester);
      expect(people, findsNothing);
      await _done(tester);
    });

    testWidgets('building the page asks the People server nothing: the row reads what the phone keeps', (tester) async {
      final client = _CountingPeople();
      await prefs.setBool(peopleOnKey('c1'), true);
      await show(tester, _gates(), extra: [
        remoteSoldForProvider.overrideWith((ref, _) => true),
        remoteFitsProvider.overrideWith((ref, _) => true),
        remoteHomeProvider.overrideWith((ref, _) async => _remoteLogin),
        peopleClientProvider.overrideWithValue(client),
        peopleHomesProvider.overrideWith(() => _KeptHomes(const [PeopleHome(home: 'h1', role: 'owner')])),
      ]);
      await settle(tester);
      expect(people, findsOneWidget);
      expect(client.serverCalls, isEmpty);
      await _done(tester);
    });

    testWidgets('a tap opens People\'s address; Back is the page', (tester) async {
      addTearDown(hub.dispose);
      final r = GoRouter(
        initialLocation: Routes.homeGate('c1', _ieee),
        routes: [
          GoRoute(
            path: '/connections/:id/gates/:ieee',
            builder: (_, s) => GatePage(connectionId: s.pathParameters['id']!, ieee: s.pathParameters['ieee']!),
          ),
          GoRoute(
            path: '/connections/:id/people',
            builder: (_, s) => Scaffold(appBar: AppBar(title: Text('people of ${s.pathParameters['id']}'))),
          ),
        ],
      );
      addTearDown(r.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ..._overrides(gates: _gates(), prefs: prefs, hub: hub, now: () => now),
          peopleGateRowProvider.overrideWith((ref, _) => true),
        ],
        child: MaterialApp.router(
          routerConfig: r,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));
      await settle(tester);
      await tester.tap(people);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('people of c1'), findsOneWidget);
      r.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GatePage), findsOneWidget);
      await _done(tester);
    });

    // docs/design/people-prepared-hubs.md, "Seeing a new mark".
    group('a hub an installer set up since the relay was last asked', () {
      late List<String> asks;

      setUp(() => asks = []);

      /// The page over a kept status ([kept]: none), counting the asks.
      Future<void> open(
        WidgetTester tester, {
        FounderStatus? kept,
        Map<String, String>? storage,
        RemoteHomeStore? store,
      }) async {
        FlutterSecureStorage.setMockInitialValues(
          storage ??
              {
                'remote_home::c1': jsonEncode(_remoteLogin.toJson()),
                if (kept != null)
                  'remote_founder::c1': jsonEncode(kept.toJson()),
              },
        );
        await show(
          tester,
          _gates(),
          extra: [
            founderNowProvider.overrideWithValue(() => now),
            founderRefreshProvider.overrideWithValue(
              (id) async => asks.add(id),
            ),
            if (store != null) remoteHomeStoreProvider.overrideWithValue(store),
          ],
        );
        await settle(tester);
      }

      FounderStatus aged(
        Duration age, {
        bool people = false,
        bool deleted = false,
      }) => FounderStatus(
        people: people,
        deleted: deleted,
        fetchedAt: now.subtract(age),
      );

      testWidgets('a "no People" kept over an hour ago: asked again, once', (
        tester,
      ) async {
        await open(tester, kept: aged(const Duration(hours: 1, minutes: 1)));
        expect(asks, ['c1']);
        // The page redraws (its minute tick): no second ask.
        await later(tester, const Duration(minutes: 3));
        await settle(tester);
        expect(asks, ['c1']);
        await _done(tester);
      });

      testWidgets('just under a day old: still asked here', (tester) async {
        await open(tester, kept: aged(const Duration(hours: 23, minutes: 59)));
        expect(asks, ['c1']);
        await _done(tester);
      });

      testWidgets('under an hour old: it stands', (tester) async {
        await open(tester, kept: aged(const Duration(minutes: 59)));
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('a day old or more: left to the status itself, which asks '
          'then (no two requests)', (tester) async {
        await open(tester, kept: aged(const Duration(hours: 24)));
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('People offered already: nothing to look for', (
        tester,
      ) async {
        await open(tester, kept: aged(const Duration(hours: 5), people: true));
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('a deleted Home: not asked', (tester) async {
        await open(tester, kept: aged(const Duration(hours: 5), deleted: true));
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('nothing kept: not asked from here', (tester) async {
        await open(tester);
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('a status dated after this phone\'s clock: not asked from '
          'here', (tester) async {
        await open(tester, kept: aged(const Duration(hours: -5)));
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('one kept by a build from before People was asked about: '
          'not asked from here (the status asks)', (tester) async {
        await open(
          tester,
          storage: {
            'remote_home::c1': jsonEncode(_remoteLogin.toJson()),
            'remote_founder::c1': jsonEncode({
              'kind': null,
              'ended': false,
              'deleted': false,
              'fetched_at': now
                  .subtract(const Duration(hours: 5))
                  .millisecondsSinceEpoch,
            }),
          },
        );
        expect(asks, isEmpty);
        await _done(tester);
      });

      testWidgets('a store that can\'t be read changes nothing', (
        tester,
      ) async {
        await open(tester, store: _UnreadableStore());
        expect(asks, isEmpty);
        expect(tester.takeException(), isNull);
        expect(find.byType(GatePage), findsOneWidget);
        await _done(tester);
      });

      testWidgets('a pull asks at once, whatever is kept', (tester) async {
        await open(tester, kept: aged(const Duration(minutes: 2)));
        expect(asks, isEmpty);
        expect(
          tester.widget<ListView>(find.byType(ListView).first).physics,
          isA<AlwaysScrollableScrollPhysics>(),
          reason: 'a short page can be pulled too',
        );
        await tester.drag(find.byType(ListView).first, const Offset(0, 300));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(asks, ['c1']);
        await _done(tester);
      });

      testWidgets('after the pull the People row is there, with one request', (
        tester,
      ) async {
        FlutterSecureStorage.setMockInitialValues({
          'remote_home::c1': jsonEncode(_remoteLogin.toJson()),
          'remote_founder::c1': jsonEncode(
            aged(const Duration(minutes: 2)).toJson(),
          ),
        });
        final relay = _MarkedRelay(now);
        hub.send(PeopleTopics.state, {'v': 1, 'on': false}, retain: true);
        await show(
          tester,
          _gates(),
          extra: [
            founderNowProvider.overrideWithValue(() => now),
            remoteSetupProvider.overrideWithValue(relay),
            remoteSoldForProvider.overrideWith((ref, _) => true),
            remoteFitsProvider.overrideWith((ref, _) => true),
          ],
        );
        await settle(tester);
        expect(people, findsNothing);
        expect(relay.asked, 0);
        await tester.drag(find.byType(ListView).first, const Offset(0, 300));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(relay.asked, 1);
        expect(people, findsOneWidget);
        await _done(tester);
      });

      testWidgets('a pull with no answer (offline): one request, the row as '
          'it was', (tester) async {
        FlutterSecureStorage.setMockInitialValues({
          'remote_home::c1': jsonEncode(_remoteLogin.toJson()),
          'remote_founder::c1': jsonEncode(
            aged(const Duration(minutes: 2)).toJson(),
          ),
        });
        final relay = _MarkedRelay(now)..silent = true;
        hub.send(PeopleTopics.state, {'v': 1, 'on': false}, retain: true);
        await show(
          tester,
          _gates(),
          extra: [
            founderNowProvider.overrideWithValue(() => now),
            remoteSetupProvider.overrideWithValue(relay),
            remoteSoldForProvider.overrideWith((ref, _) => true),
            remoteFitsProvider.overrideWith((ref, _) => true),
          ],
        );
        await settle(tester);
        await tester.drag(find.byType(ListView).first, const Offset(0, 300));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(relay.asked, 1);
        expect(people, findsNothing);
        await _done(tester);
      });
    });

    group('Back from People reads what may have changed there', () {
      late _CountingPeople client;

      /// The gate's page with its real People row (shown: this phone owns
      /// the Home and turned People on), over a stand-in People page.
      Future<GoRouter> openPeople(WidgetTester tester, {List<PeopleHome> homes = const [PeopleHome(home: 'h1', role: 'owner')]}) async {
        addTearDown(hub.dispose);
        client = _CountingPeople();
        await prefs.setBool(peopleOnKey('c1'), true);
        final r = GoRouter(
          initialLocation: Routes.homeGate('c1', _ieee),
          routes: [
            GoRoute(
              path: '/connections/:id/gates/:ieee',
              builder: (_, s) => GatePage(connectionId: s.pathParameters['id']!, ieee: s.pathParameters['ieee']!),
            ),
            GoRoute(
              path: '/connections/:id/people',
              builder: (_, s) => Scaffold(appBar: AppBar(title: const Text('People'))),
            ),
          ],
        );
        addTearDown(r.dispose);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            ..._overrides(gates: _gates(), prefs: prefs, hub: hub, now: () => now, brokerOpen: true),
            remoteSoldForProvider.overrideWith((ref, _) => true),
            remoteFitsProvider.overrideWith((ref, _) => true),
            remoteHomeProvider.overrideWith((ref, _) async => _remoteLogin),
            peopleClientProvider.overrideWithValue(client),
            peopleHomesProvider.overrideWith(() => _KeptHomes(homes)),
          ],
          child: MaterialApp.router(
            routerConfig: r,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ));
        await settle(tester);
        expect(people, findsOneWidget);
        expect(find.byKey(const Key('gate-people-broker-open')), findsOneWidget);
        await tester.tap(people);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(GatePage), findsNothing);
        return r;
      }

      Future<void> back(WidgetTester tester, GoRouter r) async {
        r.pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(GatePage), findsOneWidget);
      }

      testWidgets('People turned off there: the row and the broker warning go', (tester) async {
        final r = await openPeople(tester, homes: const [PeopleHome(home: 'h1', role: 'owner', offline: true)]);
        await prefs.setBool(peopleOnKey('c1'), false);
        await back(tester, r);
        expect(people, findsNothing);
        expect(find.byKey(const Key('gate-people-broker-open')), findsNothing);
        await _done(tester);
      });

      testWidgets('signed out there: the row goes', (tester) async {
        final r = await openPeople(tester);
        client.signedIn = null;
        await back(tester, r);
        expect(people, findsNothing);
        await _done(tester);
      });
    });
  });

  group("the door sensor's battery (gate-polish.md §3)", () {
    final row = find.byKey(const Key('gate-sensor-battery'));

    Future<void> sensorSays(WidgetTester tester, int battery) async {
      hub.send(_doorTopic, {'contact': true, 'battery': battery}, at: now);
      await settle(tester);
    }

    testWidgets('low at its first reading: the row, first in the card of '
        'rows, with the chip', (tester) async {
      await show(
        tester,
        _gates(sensor: true),
        extra: [gateNoticeRowProvider.overrideWith((ref, _) => GateNoticeRow.off)],
      );
      await engineLive(tester);
      expect(row, findsNothing);
      await sensorSays(tester, 10);
      expect(row, findsOneWidget);
      for (final part in [
        find.text('Door sensor'),
        find.text('Battery low'),
        find.byIcon(Icons.battery_alert),
        find.byIcon(Icons.chevron_right),
      ]) {
        expect(find.descendant(of: row, matching: part), findsOneWidget);
      }
      // A problem goes first: above Gate alerts, in the same card.
      final card = find.ancestor(of: row, matching: find.byType(Card)).first;
      expect(find.descendant(of: card, matching: _alertsSwitch), findsOneWidget);
      expect(
        tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(_alertsSwitch).dy),
      );
      await _done(tester);
    });

    testWidgets('low after a good reading: the row; above 20 % again: gone', (
      tester,
    ) async {
      await show(tester, _gates(sensor: true));
      await engineLive(tester);
      await sensorSays(tester, 90);
      expect(row, findsNothing);
      await sensorSays(tester, 15);
      expect(row, findsOneWidget);
      await sensorSays(tester, 100);
      expect(row, findsNothing);
      await _done(tester);
    });

    testWidgets("seen on the sensor's page while still low: the row stays", (
      tester,
    ) async {
      await show(tester, _gates(sensor: true));
      await engineLive(tester);
      await sensorSays(tester, 90);
      await sensorSays(tester, 15);
      expect(row, findsOneWidget);
      // What the sensor's page does when it opens (device_page.dart).
      final dao = DeviceRegistryDao(
        ProviderScope.containerOf(
          tester.element(find.byType(GatePage)),
        ).read(appDatabaseProvider),
      );
      expect(await tester.runAsync(() => dao.watchBatteryAlerts('c1').first),
          {_door});
      await tester.runAsync(() => dao.acknowledgeBattery('c1', _door));
      await settle(tester);
      expect(await tester.runAsync(() => dao.watchBatteryAlerts('c1').first),
          isEmpty);
      expect(row, findsOneWidget);
      await _done(tester);
    });

    testWidgets("no row on a gate with no sensor, even when that device's "
        'battery is low', (tester) async {
      await show(tester, _gates());
      await engineLive(tester);
      await sensorSays(tester, 5);
      expect(row, findsNothing);
      expect(find.text('Battery low'), findsNothing);
      await _done(tester);
    });
  });

  group('the press you can see, with the page over the tile '
      '(gate-polish.md §2)', () {
    final line = find.byKey(const Key('gate-press-line'));
    final glow = find.byKey(const Key('gate-press-glow'));
    final onTile = find.byType(PanelTile);
    final onPage = find.byType(GatePage);
    // The press client's clock (gateClockProvider), moved with the time
    // the test pumps.
    var clock = Duration.zero;
    late List<Object?> clicks;
    // An animation ends at the first frame after its time.
    const frame = Duration(milliseconds: 16);

    setUp(() {
      clock = Duration.zero;
      clicks = [];
    });

    Future<void> wait(WidgetTester tester, Duration d) async {
      clock += d;
      now = now.add(d);
      await tester.pump(d);
    }

    double lineDone(WidgetTester tester, Finder within) =>
        tester.getSize(find.descendant(of: within, matching: line)).width /
        tester
            .getSize(
              find.descendant(of: within, matching: find.byType(FilledButton)),
            )
            .width;

    double lineOpacity(WidgetTester tester, Finder within) => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.descendant(of: within, matching: line),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;

    /// Counts the haptic clicks in [clicks].
    void countClicks(WidgetTester tester) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            clicks.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    /// The dashboard's tile with a closed gate, its page pushed over it.
    Future<GlobalKey<NavigatorState>> pageOverTile(WidgetTester tester) async {
      countClicks(tester);
      final nav = GlobalKey<NavigatorState>();
      await show(
        tester,
        _gates(sensor: true),
        pushPage: nav,
        extra: [gateClockProvider.overrideWithValue(() => clock)],
      );
      await engineLive(tester);
      hub.send(_doorTopic, {'contact': true}, at: now);
      await settle(tester);
      expect(find.descendant(of: onTile, matching: find.text('Open gate')),
          findsOneWidget);
      unawaited(nav.currentState!.pushNamed('/gate'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      // The tile is under the page, offstage: one Open gate on screen.
      expect(onTile, findsNothing);
      expect(find.text('Open gate'), findsOneWidget);
      return nav;
    }

    Future<void> answer(WidgetTester tester, {bool ok = true}) async {
      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': ok,
        if (ok) 'hub': now.millisecondsSinceEpoch else 'why': 'busy',
      });
      await settle(tester);
    }

    Future<void> pressOk(WidgetTester tester) async {
      await tester.tap(find.text('Open gate'));
      await settle(tester);
      await answer(tester);
    }

    /// The gate's page alone, the gate closed when it has a sensor.
    Future<void> pageAlone(WidgetTester tester, HomeGates gates) async {
      countClicks(tester);
      await show(
        tester,
        gates,
        extra: [gateClockProvider.overrideWithValue(() => clock)],
      );
      await engineLive(tester);
      hub.send(_doorTopic, {'contact': true}, at: now);
      await settle(tester);
    }

    testWidgets('a press on the page: one click, and its line; Back 0.4 s '
        "later: the tile's line is at 40 % and ends on time", (tester) async {
      final nav = await pageOverTile(tester);
      await pressOk(tester);
      expect(clicks, ['HapticFeedbackType.lightImpact']);
      expect(find.text('Pressed'), findsOneWidget);
      expect(lineDone(tester, onPage), lessThan(0.05));

      await wait(tester, const Duration(milliseconds: 400));
      expect(lineDone(tester, onPage), closeTo(0.4, 0.03));
      nav.currentState!.pop();
      await tester.pump();
      // Back on screen as the page slides away: where the clock says.
      expect(lineDone(tester, onTile), closeTo(0.4, 0.03));
      expect(lineOpacity(tester, onTile), 1);

      await wait(tester, const Duration(milliseconds: 600));
      await wait(tester, frame);
      expect(lineOpacity(tester, onTile), 0);
      await wait(tester, const Duration(milliseconds: 300));
      await wait(tester, frame);
      expect(find.descendant(of: onTile, matching: line), findsNothing);
      expect(clicks, hasLength(1));
      await _done(tester);
    });

    testWidgets('Back 1.5 s later: the tile says Pressed with its tick; no '
        'line, no glow, nothing fades', (tester) async {
      final nav = await pageOverTile(tester);
      await pressOk(tester);
      await wait(tester, const Duration(milliseconds: 1500));
      nav.currentState!.pop();
      await tester.pump();
      await wait(tester, const Duration(milliseconds: 100));
      expect(find.descendant(of: onTile, matching: find.text('Pressed')),
          findsOneWidget);
      expect(find.descendant(of: onTile, matching: find.byIcon(Icons.check)),
          findsOneWidget);
      expect(find.descendant(of: onTile, matching: line), findsNothing);
      expect(find.descendant(of: onTile, matching: glow), findsNothing);
      await wait(tester, const Duration(seconds: 1));
      expect(find.descendant(of: onTile, matching: line), findsNothing);
      await _done(tester);
    });

    testWidgets('no click for a refused press, nor for a second press that '
        'was dropped', (tester) async {
      await pageOverTile(tester);
      await tester.tap(find.text('Open gate'));
      await settle(tester);
      // The tile's own press while the page's waits: dropped (one client).
      final tilePress = tester
          .widgetList<GateActionButton>(
            find.byType(GateActionButton, skipOffstage: false),
          )
          .first
          .onPress;
      tilePress!();
      await settle(tester);
      expect(presses(), hasLength(1));
      // Refused: someone else's press is on.
      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': false,
        'why': 'busy',
      });
      await settle(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(clicks, isEmpty);
      await _done(tester);
    });

    testWidgets('an ok that came after "no answer": Pressed, with no click '
        'and no line', (tester) async {
      await pageOverTile(tester);
      await tester.tap(find.text('Open gate'));
      await settle(tester);
      await wait(tester, const Duration(seconds: 8));
      expect(find.text('Try again'), findsOneWidget);
      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': true,
        'hub': now.millisecondsSinceEpoch,
      });
      await settle(tester);
      expect(find.text('Pressed'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.descendant(of: onPage, matching: line), findsNothing);
      expect(find.descendant(of: onPage, matching: glow), findsNothing);
      expect(clicks, isEmpty);
      await _done(tester);
    });

    testWidgets("with the page over the tile, the press's outcome is one live "
        'region, on the page', (tester) async {
      final semantics = tester.ensureSemantics();
      await pageOverTile(tester);
      await pressOk(tester);
      final live = find.semantics.byFlag(SemanticsFlag.isLiveRegion);
      expect(live.evaluate(), hasLength(1));
      expect(live.evaluate().single.label, contains('Opening'));
      semantics.dispose();
      await _done(tester);
    });

    testWidgets('a hold press: one click, the tick and the line', (
      tester,
    ) async {
      await pageAlone(tester, _gates());
      final hold = await tester.startGesture(
        tester.getCenter(find.text('Hold to press')),
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await hold.up();
      await settle(tester);
      await answer(tester);
      expect(clicks, ['HapticFeedbackType.lightImpact']);
      // A hold's chip says Pressed too: the button's word, with its tick.
      expect(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.text('Pressed'),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(line, findsOneWidget);
      await _done(tester);
    });

    testWidgets('a gate or garage controller: one click and the tick, no '
        'line and no glow (it has no press length)', (tester) async {
      await pageAlone(tester, _gates(sensor: true, kind: 'trigger'));
      await pressOk(tester);
      expect(clicks, ['HapticFeedbackType.lightImpact']);
      expect(find.text('Pressed'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(line, findsNothing);
      expect(glow, findsNothing);
      await _done(tester);
    });

    testWidgets("the line runs the gate's own press length (2 s)", (
      tester,
    ) async {
      await pageAlone(tester, _gates(sensor: true, pressSeconds: 2));
      await pressOk(tester);
      await wait(tester, const Duration(seconds: 1));
      expect(lineDone(tester, onPage), closeTo(0.5, 0.03));
      expect(lineOpacity(tester, onPage), 1);
      await wait(tester, const Duration(seconds: 1));
      await wait(tester, frame);
      expect(lineOpacity(tester, onPage), 0);
      await _done(tester);
    });

    testWidgets("the page's chip is a live region for a refusal, and not "
        'while nothing happened', (tester) async {
      final semantics = tester.ensureSemantics();
      final live = find.semantics.byFlag(SemanticsFlag.isLiveRegion);
      await pageAlone(tester, _gates(sensor: true));
      expect(find.text('Closed'), findsOneWidget);
      expect(live.evaluate(), isEmpty);
      await tester.tap(find.text('Open gate'));
      await settle(tester);
      await answer(tester, ok: false);
      expect(find.text('Not pressed'), findsOneWidget);
      expect(live.evaluate(), hasLength(1));
      expect(live.evaluate().single.label, contains('Not pressed'));
      expect(clicks, isEmpty);
      semantics.dispose();
      await _done(tester);
    });
  });
}

/// No Home row: the guide opened from the page shows screen 1, empty.
class _NoHome implements ConnectionRepo {
  @override
  Future<Connection?> getById(String id) async => null;

  @override
  Future<String?> readPassword(String id) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

}

final _remoteLogin = RemoteHome(homeId: 'h1', url: 'https://relay.example', username: 'u', password: 'p', key: Uint8List(32));

/// A store whose secure storage can't be read.
class _UnreadableStore extends RemoteHomeStore {
  _UnreadableStore() : super(const FlutterSecureStorage());

  @override
  Future<RemoteHome?> read(String connectionId) =>
      Future.error(StateError('keystore'));

  @override
  Future<Map<String, Object?>?> readFounderJson(String connectionId) =>
      Future.error(StateError('keystore'));
}

/// The relay after an installer marked the Home: People is offered. It
/// keeps what it says, as the real one does; [silent]: no answer.
class _MarkedRelay extends RemoteSetup {
  _MarkedRelay(this._at)
    : super(
        RemoteHomeStore(const FlutterSecureStorage()),
        (_) => throw StateError('no hub in this test'),
      );

  final DateTime _at;
  var silent = false;
  var asked = 0;

  @override
  Future<FounderStatus?> founderStatus(String connectionId) async {
    asked++;
    if (silent) return null;
    final s = FounderStatus(people: true, fetchedAt: _at);
    await RemoteHomeStore(
      const FlutterSecureStorage(),
    ).writeFounder(connectionId, s);
    return s;
  }
}

/// A People client that is signed in on this phone and counts every call
/// that would reach the People server.
class _CountingPeople extends PeopleClient {
  _CountingPeople() : super(const FlutterSecureStorage());

  final serverCalls = <String>[];

  /// The sign-in this phone keeps.
  PeopleSession? signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1');

  @override
  Future<PeopleSession?> session() async => signedIn;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    serverCalls.add('homes');
    return (PeopleCall.ok, const <PeopleHome>[], 0);
  }

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async {
    serverCalls.add('members');
    return (PeopleCall.ok, const <PeopleMember>[]);
  }

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async {
    serverCalls.add('invites');
    return (PeopleCall.ok, const <PeopleInvite>[]);
  }

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async {
    serverCalls.add('links');
    return (PeopleCall.ok, const <PeopleLink>[]);
  }
}

class _KeptHomes extends PeopleHomes {
  _KeptHomes(this.list);
  final List<PeopleHome> list;

  @override
  List<PeopleHome> build() => list;
}
