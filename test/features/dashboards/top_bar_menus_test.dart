import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/automation_editor_screen.dart';
import 'package:zigdash/engine/automations_repo.dart';
import 'package:zigdash/engine/automations_screen.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/dashboards/edit_mode.dart';
import 'package:zigdash/features/dashboards/screens/dashboards_screen.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/devices/device_state_refresher.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/home/home_shell.dart';
import 'package:zigdash/features/home/list_detail.dart';
import 'package:zigdash/features/kiosk/wall_display_sheet.dart';
import 'package:zigdash/core/theme/signal_icons.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/pro/pro_trial.dart';
import 'package:zigdash/features/scenes/scenes_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/support/help_bubble.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// The dashboards' top bar from 3.9 (add-menu-device-pages.md §1–2, §4):
/// globe, ⊕ and ⋯, through the real router shape (the home's shell, its
/// tabs, root-navigator pages on top).

final _stamp = DateTime(2026, 12, 1);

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

Dashboard _dash(String id, String name, {bool locked = false}) => Dashboard(
  id: id,
  connectionId: 'c1',
  name: name,
  topicPrefix: 'zigbee2mqtt',
  colorSeed: 0xFF3B82F6,
  iconCodepoint: 0xe318,
  locked: locked,
  sortOrder: 0,
  createdAt: _stamp,
  updatedAt: _stamp,
);

Automation _rule(String id) => Automation(
  id: id,
  name: 'Rule $id',
  enabled: true,
  trigger: const TimeTrigger(at: '07:00'),
  action: const AutomationAction(
    kind: ActionKind.device,
    commands: [
      EngineCommand(ieee: '0xlight', payload: {'state': 'ON'}),
    ],
    label: 'Hallway light',
  ),
);

final _running = EngineView(
  phase: HubEnginePhase.running,
  report: EngineReport(
    version: '3.0.0',
    runningOn: 'hub',
    rulesLoaded: 0,
    rulesUnknown: const [],
    stoppedSelf: false,
    at: DateTime(2026),
  ),
);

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

/// A trial that runs: records what was used.
class _Trial extends ProTrialController {
  final used_ = <ProTrialUse>[];
  @override
  ProTrial build() => const ProTrial(loaded: true);
  @override
  Future<void> used(ProTrialUse what) async => used_.add(what);
}

class _Harness {
  _Harness({
    required this.router,
    required this.sink,
    required this.engineViewBuilds,
  });

  final GoRouter router;
  final _Sink sink;

  /// How often the Engine's view was built: never from the dashboard.
  final List<int> engineViewBuilds;

  String get location =>
      router.routerDelegate.currentConfiguration.uri.toString();
}

Widget _stub(String label) => Scaffold(
  appBar: AppBar(title: Text('$label page')),
  body: Text(label),
);

Future<_Harness> _pump(
  WidgetTester tester, {
  List<Dashboard>? dashboards,
  EngineView? engine,
  int rules = 0,
  bool pro = false,
  int homes = 1,
  Locale? locale,
  Size size = const Size(412, 915),
  Map<String, Object> prefs = const {},
  Stream<List<Automation>> Function()? rulesStream,
  String host = '192.168.1.5',
  _Trial? trial,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final sink = _Sink();
  final builds = <int>[0];
  final rootKey = GlobalKey<NavigatorState>();
  GoRoute onRoot(String path, String label) => GoRoute(
    parentNavigatorKey: rootKey,
    path: path,
    builder: (_, s) => _stub(label),
  );
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: Routes.homeDashboards('c1'),
    routes: [
      ShellRoute(
        builder: (_, state, child) => HomeShell(
          connectionId: state.pathParameters['id']!,
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/connections/:id/dashboards',
            pageBuilder: (_, s) => NoTransitionPage(
              child: DashboardsScreen(connectionId: s.pathParameters['id']!),
            ),
            routes: [
              onRoot('form', 'dashboard form'),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/edit',
                builder: (_, s) =>
                    _stub('dashboard form ${s.pathParameters['dashboardId']}'),
              ),
            ],
          ),
          GoRoute(
            path: '/connections/:id/devices',
            pageBuilder: (_, s) => NoTransitionPage(
              child: DevicesDestination(connectionId: s.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: '/connections/:id/scenes',
            pageBuilder: (_, s) => NoTransitionPage(
              child: ScenesDestination(connectionId: s.pathParameters['id']!),
            ),
            routes: [onRoot('new', 'new scene')],
          ),
          GoRoute(
            path: '/connections/:id/automations',
            pageBuilder: (_, s) => NoTransitionPage(
              child: AutomationsScreen(
                connectionId: s.pathParameters['id']!,
                startNew: s.uri.queryParameters['new'] == '1',
              ),
            ),
          ),
        ],
      ),
      GoRoute(path: Routes.settings, builder: (_, __) => _stub('settings')),
      GoRoute(
        path: '/settings/home/:id/share',
        builder: (_, __) => _stub('share home'),
      ),
      GoRoute(path: Routes.setup, builder: (_, __) => _stub('setup')),
      GoRoute(
        path: '/connections/:id/pair',
        builder: (_, s) => _stub('pair ${s.uri.queryParameters['dashboard']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  final home = _home.copyWith(host: host);
  final all = [
    home,
    for (var i = 1; i < homes; i++)
      _home.copyWith(id: 'c${i + 1}', name: 'Home ${i + 1}'),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
        appDatabaseProvider.overrideWith((ref) {
          final db = AppDatabase.test(NativeDatabase.memory());
          ref.onDispose(db.close);
          return db;
        }),
        connectionsStreamProvider.overrideWith((ref) => Stream.value(all)),
        connectionByIdProvider.overrideWith((ref, _) async => home),
        dashboardsForConnectionProvider.overrideWith(
          (ref, _) => Stream.value(
            dashboards ?? [_dash('d1', 'Living'), _dash('d2', 'Garden')],
          ),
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
        homeBaseTopicProvider.overrideWith((ref, _) => null),
        batteryWatchProvider.overrideWith((ref, _) {}),
        batteryAlertsProvider.overrideWith((ref, _) => Stream.value(const {})),
        unassignedCountProvider.overrideWith(
          (ref, _) => const AsyncValue.data(0),
        ),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.value(const []),
        ),
        scenesForConnectionProvider.overrideWith(
          (ref, _) => Stream.value(const <Scene>[]),
        ),
        engineViewProvider.overrideWith((ref, _) {
          builds[0]++;
          return Stream.value(engine ?? _running);
        }),
        automationsProvider.overrideWith(
          (ref, _) =>
              rulesStream?.call() ??
              Stream.value([for (var i = 0; i < rules; i++) _rule('$i')]),
        ),
        // The real Devices and Scenes tabs, quiet.
        deviceHealthProvider.overrideWith(
          (ref, _) => Stream.value(deviceHealthFrom(const <Z2mDevice>[])),
        ),
        availabilityConfigProvider.overrideWith(
          (ref, _) => Stream.value(AvailabilityConfig.unknown),
        ),
        linkedIeeesProvider.overrideWith((ref, _) => Stream.value(const {})),
        unassignedDevicesProvider.overrideWith(
          (ref, _) => const AsyncValue.data([]),
        ),
        if (trial != null) proTrialProvider.overrideWith(() => trial),
        automationRunsProvider.overrideWith((ref, _) => Stream.value(const [])),
        proAccessProvider.overrideWithValue(pro),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return _Harness(router: router, sink: sink, engineViewBuilds: builds);
}

Future<void> _open(WidgetTester tester, String menu) async {
  await tester.tap(find.byKey(Key(menu)));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String menu, String row) async {
  await _open(tester, menu);
  await tester.tap(find.byKey(Key(row)));
  await tester.pumpAndSettle();
}

int _tab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

void main() {
  testWidgets('the top bar has the globe, ⊕ and ⋯ only: no pencil, no gear; '
      'Add tile and the help bubble stay', (tester) async {
    await _pump(tester);
    expect(find.byKey(const Key('add-menu')), findsOneWidget);
    expect(find.byKey(const Key('more-menu')), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    expect(find.text('Add tile'), findsOneWidget);
    expect(find.byType(HelpBubble), findsOneWidget);
  });

  testWidgets('the real Devices, Scenes and Automations tabs keep their '
      'gear, and each counts as the gear', (tester) async {
    final h = await _pump(tester);
    for (final tab in ['Devices', 'Scenes', 'Automations']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsAction), findsOneWidget, reason: tab);
      expect(find.byKey(const Key('add-menu')), findsNothing, reason: tab);
      await tester.tap(find.byType(SettingsAction));
      await tester.pumpAndSettle();
      expect(find.text('settings'), findsOneWidget, reason: tab);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(h.sink.named('settings_opened'), [
      for (var i = 0; i < 3; i++) {'from': 'gear'},
    ]);
  });

  testWidgets('⊕ lists its six rows in order, shows × above the scrim, and '
      'a tap outside closes it', (tester) async {
    final h = await _pump(tester);
    await _open(tester, 'add-menu');
    final rows = [
      'Add device',
      'Add scene',
      'Add automation',
      'Add dashboard',
      'Share this home',
      'Add a home',
    ];
    final tops = [for (final r in rows) tester.getTopLeft(find.text(r)).dy];
    expect(tops, [...tops]..sort());
    expect(tester.getSize(find.byKey(const Key('add-menu-device'))).height, 60);
    expect(find.byTooltip('Close menu'), findsOneWidget);
    expect(find.byIcon(Symbols.share), findsOneWidget);
    // Named for screen readers, as Flutter's popup menus are.
    final menu = tester.widget<Semantics>(
      find
          .ancestor(
            of: find.byKey(const Key('add-menu-card')),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.scopesRoute == true,
            ),
          )
          .first,
    );
    expect(menu.properties.label, 'Add');
    expect(menu.properties.namesRoute, isTrue);

    await tester.tapAt(const Offset(200, 800));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-menu-card')), findsNothing);
    expect(h.sink.named('add_menu'), isEmpty);

    // × closes it too.
    await _open(tester, 'add-menu');
    await tester.tap(find.byTooltip('Close menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-menu-card')), findsNothing);
    expect(h.location, Routes.homeDashboards('c1'));
  });

  for (final (locale, side, close) in [
    (null, 'ltr', 'Close menu'),
    (const Locale('he'), 'rtl', 'סגירת התפריט'),
  ]) {
    testWidgets('each lifted × sits exactly on its button, 8 dp from the '
        'edge ($side)', (tester) async {
      await _pump(tester, locale: locale);
      const width = 412.0;
      for (final menu in ['more-menu', 'add-menu']) {
        final button = tester.getRect(find.byKey(Key(menu)));
        await _open(tester, menu);
        expect(tester.getRect(find.byTooltip(close)), button, reason: menu);
        await tester.tap(find.byTooltip(close));
        await tester.pumpAndSettle();
      }
      final more = tester.getRect(find.byKey(const Key('more-menu')));
      if (side == 'ltr') {
        expect(more.right, width - 8);
      } else {
        expect(more.left, 8);
      }
    });
  }

  testWidgets('opening ⊕ starts no Engine view of its own', (tester) async {
    final h = await _pump(tester);
    await _open(tester, 'add-menu');
    expect(h.engineViewBuilds.single, 0);
  });

  testWidgets('with the Engine known here the banner keeps one view; ⊕ adds '
      'none', (tester) async {
    final h = await _pump(tester, prefs: {'engine.installed.c1': true});
    expect(h.engineViewBuilds.single, 1, reason: 'the paused banner');
    await _open(tester, 'add-menu');
    await tester.tapAt(const Offset(200, 800));
    await tester.pumpAndSettle();
    expect(h.engineViewBuilds.single, 1);
  });

  testWidgets('a rotation closes an open menu', (tester) async {
    await _pump(tester);
    await _open(tester, 'more-menu');
    expect(find.byKey(const Key('more-menu-card')), findsOneWidget);
    tester.view.physicalSize = const Size(915, 412);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more-menu-card')), findsNothing);
  });

  testWidgets('the demo home has no Share this home', (tester) async {
    // Wide: the demo's banner needs the room with the test font.
    await _pump(tester, host: demoHost, size: const Size(1000, 900));
    await _open(tester, 'add-menu');
    expect(find.text('Share this home'), findsNothing);
    expect(find.text('Add a home'), findsOneWidget);
    expect(find.text('Add automation'), findsOneWidget);
  });

  testWidgets('⊕ Add device opens the pairing screen for the dashboard on '
      'screen', (tester) async {
    final h = await _pump(tester);
    // The second dashboard is the one showing.
    await tester.tap(find.text('Garden'));
    await tester.pumpAndSettle();
    await _pick(tester, 'add-menu', 'add-menu-device');
    expect(find.text('pair d2'), findsOneWidget);
    expect(
      h.router.state.uri.toString(),
      Routes.homePair('c1', dashboardId: 'd2'),
    );
    expect(h.sink.named('add_menu'), [
      {'item': 'device'},
    ]);
  });

  for (final (prefs, last) in [
    (const <String, Object>{'last_dashboard_of_c1': 'd2'}, 'd2'),
    (const <String, Object>{}, null),
  ]) {
    testWidgets('the Devices tab\'s Add device opens the pairing screen for '
        'the dashboard used last ($last)', (tester) async {
      final h = await _pump(tester, prefs: prefs);
      await tester.tap(find.text('Devices').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add device'));
      await tester.pumpAndSettle();
      expect(find.text('pair $last'), findsOneWidget);
      expect(
        h.router.state.uri.toString(),
        Routes.homePair('c1', dashboardId: last),
      );
    });
  }

  testWidgets('a fast double tap on Add device pushes one pairing screen', (
    tester,
  ) async {
    final h = await _pump(tester);
    await tester.tap(find.text('Devices').last);
    await tester.pumpAndSettle();
    final add = find.widgetWithText(FloatingActionButton, 'Add device');
    await tester.tap(add);
    await tester.tap(add, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('pair null'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('pair null'), findsNothing);
    expect(h.router.state.uri.toString(), Routes.homeDevices('c1'));
    // Closed: it opens again.
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('pair null'), findsOneWidget);
  });

  testWidgets('⊕ Add scene opens the new scene above the shell; Back '
      'returns to Dashboards', (tester) async {
    final h = await _pump(tester);
    await _pick(tester, 'add-menu', 'add-menu-scene');
    expect(find.text('new scene'), findsOneWidget);
    expect(h.sink.named('add_menu'), [
      {'item': 'scene'},
    ]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(h.location, Routes.homeDashboards('c1'));
    expect(_tab(tester), 0);
    expect(find.byKey(const Key('add-menu')), findsOneWidget);
  });

  for (final (row, page, item) in [
    ('add-menu-dashboard', 'dashboard form', 'dashboard'),
    ('add-menu-share', 'share home', 'share_home'),
    ('add-menu-home', 'setup', 'add_home'),
  ]) {
    testWidgets('⊕ $item opens $page', (tester) async {
      final h = await _pump(tester);
      await _pick(tester, 'add-menu', row);
      expect(find.text(page), findsOneWidget);
      expect(h.sink.named('add_menu'), [
        {'item': item},
      ]);
    });
  }

  testWidgets('⊕ Add automation: the Automations tab opens the editor once; '
      'Back returns to the tab, which never opens it again', (tester) async {
    final h = await _pump(tester);
    await _pick(tester, 'add-menu', 'add-menu-automation');
    expect(find.byType(AutomationEditorScreen), findsOneWidget);
    expect(h.location, Routes.homeAutomations('c1'), reason: 'flag used');
    expect(h.sink.named('add_menu'), [
      {'item': 'automation'},
    ]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AutomationEditorScreen), findsNothing);
    expect(find.byType(AutomationsScreen), findsOneWidget);
    expect(_tab(tester), 3);

    // Leaving the tab and coming back: no editor.
    await tester.tap(find.text('Dashboards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automations').last);
    await tester.pumpAndSettle();
    expect(find.byType(AutomationEditorScreen), findsNothing);

    // A rotation rebuilds the screen: no editor either.
    tester.view.physicalSize = const Size(915, 412);
    await tester.pumpAndSettle();
    expect(find.byType(AutomationEditorScreen), findsNothing);
  });

  testWidgets('⊕ Add automation at the free limit shows the Pro sheet', (
    tester,
  ) async {
    await _pump(tester, rules: freeAutomations);
    await _pick(tester, 'add-menu', 'add-menu-automation');
    expect(find.byKey(const Key('auto-ceiling-pro')), findsOneWidget);
    expect(find.byType(AutomationEditorScreen), findsNothing);
  });

  /// The list arrives after the screen opens, as it does from the broker.
  Stream<List<Automation>> Function() late3() =>
      () => Stream.fromFuture(
        Future.delayed(const Duration(milliseconds: 400), () {
          return [for (var i = 0; i < freeAutomations; i++) _rule('$i')];
        }),
      );

  testWidgets('the free limit holds when the Engine view is ready before the '
      'list (the banner keeps it alive)', (tester) async {
    final h = await _pump(
      tester,
      prefs: {'engine.installed.c1': true},
      rulesStream: late3(),
    );
    expect(h.engineViewBuilds.single, 1, reason: 'kept by the banner');
    await _open(tester, 'add-menu');
    await tester.tap(find.byKey(const Key('add-menu-automation')));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AutomationEditorScreen), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auto-ceiling-pro')), findsOneWidget);
    expect(find.byType(AutomationEditorScreen), findsNothing);
    expect(h.location, Routes.homeAutomations('c1'));
  });

  testWidgets('at the limit with the trial running: the editor, and the '
      'trial counts it', (tester) async {
    final trial = _Trial();
    await _pump(
      tester,
      prefs: {'engine.installed.c1': true},
      rulesStream: late3(),
      pro: true,
      trial: trial,
    );
    await _open(tester, 'add-menu');
    await tester.tap(find.byKey(const Key('add-menu-automation')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(AutomationEditorScreen), findsOneWidget);
    expect(trial.used_, [ProTrialUse.automation]);
  });

  testWidgets('a list that never comes (a dead manager): the flag is dropped '
      'after the check wait, no editor', (tester) async {
    final h = await _pump(
      tester,
      rulesStream: () => StreamController<List<Automation>>().stream,
    );
    await _open(tester, 'add-menu');
    await tester.tap(find.byKey(const Key('add-menu-automation')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(h.location, Routes.homeAutomationsNew('c1'), reason: 'waiting');
    expect(find.byType(AutomationEditorScreen), findsNothing);
    await tester.pump(const Duration(seconds: 21));
    await tester.pump();
    await tester.pump();
    expect(h.location, Routes.homeAutomations('c1'));
    expect(find.byType(AutomationEditorScreen), findsNothing);
  });

  testWidgets('a list that fails with nothing to count: the flag is dropped, '
      'no editor past the free limit', (tester) async {
    final h = await _pump(
      tester,
      rulesStream: () => Stream<List<Automation>>.error(StateError('broker')),
    );
    await _open(tester, 'add-menu');
    await tester.tap(find.byKey(const Key('add-menu-automation')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(h.location, Routes.homeAutomations('c1'));
    expect(find.byType(AutomationEditorScreen), findsNothing);
  });

  testWidgets('an Engine check that never ends: the flag is dropped with the '
      'check, no editor', (tester) async {
    final h = await _pump(
      tester,
      engine: const EngineView(phase: HubEnginePhase.checking),
    );
    await _open(tester, 'add-menu');
    await tester.tap(find.byKey(const Key('add-menu-automation')));
    await tester.pump(const Duration(seconds: 1));
    expect(h.location, Routes.homeAutomationsNew('c1'), reason: 'checking');
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    await tester.pump();
    expect(h.location, Routes.homeAutomations('c1'));
    expect(find.byType(AutomationEditorScreen), findsNothing);
    expect(find.byKey(const Key('engine-check-again')), findsOneWidget);
  });

  testWidgets('⊕ Add automation where the Engine cannot take one shows the '
      "screen's Engine prompt, no editor", (tester) async {
    final h = await _pump(
      tester,
      engine: const EngineView(phase: HubEnginePhase.needsBroker),
    );
    await _pick(tester, 'add-menu', 'add-menu-automation');
    expect(find.byKey(const Key('engine-needs-broker')), findsOneWidget);
    expect(find.byType(AutomationEditorScreen), findsNothing);
    expect(h.location, Routes.homeAutomations('c1'));
  });

  testWidgets('⊕ Add automation with the Engine not on the hub yet opens the '
      'editor, as the button does (3.6.2: saving offers the Engine)', (
    tester,
  ) async {
    await _pump(
      tester,
      engine: const EngineView(phase: HubEnginePhase.notInstalled),
    );
    await _pick(tester, 'add-menu', 'add-menu-automation');
    expect(find.byType(AutomationEditorScreen), findsOneWidget);
  });

  testWidgets('⋯ lists Edit dashboard, Wall display, Export and import, '
      'Settings', (tester) async {
    await _pump(tester);
    await _open(tester, 'more-menu');
    final rows = [
      'Edit dashboard',
      'Wall display',
      'Export and import',
      'Settings',
    ];
    final tops = [for (final r in rows) tester.getTopLeft(find.text(r)).dy];
    expect(tops, [...tops]..sort());
    expect(find.text('Add dashboard'), findsNothing);
    expect(find.text('Add a home'), findsNothing);
  });

  testWidgets('⋯ Edit dashboard enters Edit mode', (tester) async {
    final h = await _pump(tester);
    await _pick(tester, 'more-menu', 'more-menu-edit');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardsScreen)),
    );
    expect(container.read(editModeProvider), 'd1');
    expect(h.sink.named('more_menu'), [
      {'item': 'edit'},
    ]);
  });

  testWidgets('⋯ Edit dashboard on a locked dashboard opens its form', (
    tester,
  ) async {
    await _pump(tester, dashboards: [_dash('d1', 'Living', locked: true)]);
    await _pick(tester, 'more-menu', 'more-menu-edit');
    expect(find.text('dashboard form d1'), findsOneWidget);
  });

  testWidgets('⋯ Wall display opens its sheet for the dashboard on screen', (
    tester,
  ) async {
    final h = await _pump(tester, size: const Size(412, 2400));
    await _pick(tester, 'more-menu', 'more-menu-wall');
    expect(find.byType(WallDisplaySheet), findsOneWidget);
    expect(h.sink.named('more_menu'), [
      {'item': 'wall'},
    ]);
  });

  testWidgets('a home with no dashboard keeps its own bar, without Wall '
      'display', (tester) async {
    await _pump(tester, dashboards: const []);
    expect(find.byKey(const Key('add-menu')), findsNothing);
    expect(find.byKey(const Key('more-menu')), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(
      find.text('Add dashboard'),
      findsNWidgets(2),
      reason: 'and its button',
    );
    expect(find.text('Export dashboards'), findsOneWidget);
    expect(find.text('Wall display'), findsNothing);
  });

  testWidgets('⋯ Export and import offers both, each opening today\'s', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _pick(tester, 'more-menu', 'more-menu-export-import');
    expect(find.text('Export dashboards'), findsOneWidget);
    expect(find.text('Import dashboards'), findsOneWidget);
    expect(h.sink.named('more_menu'), [
      {'item': 'export_import'},
    ]);

    await tester.tap(find.text('Import dashboards'));
    await tester.pumpAndSettle();
    expect(find.text('Choose file'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await _pick(tester, 'more-menu', 'more-menu-export-import');
    await tester.tap(find.text('Export dashboards'));
    await tester.pumpAndSettle();
    expect(find.text('Save file'), findsOneWidget);
  });

  testWidgets('⋯ Settings opens Settings and counts both ways', (tester) async {
    final h = await _pump(tester);
    await _pick(tester, 'more-menu', 'more-menu-settings');
    expect(find.text('settings'), findsOneWidget);
    expect(h.sink.named('more_menu'), [
      {'item': 'settings'},
    ]);
    expect(h.sink.named('settings_opened'), [
      {'from': 'more'},
    ]);
  });

  testWidgets('the home switcher\'s Manage homes counts as the switcher', (
    tester,
  ) async {
    final h = await _pump(tester, homes: 2);
    await tester.tap(find.text('My Home').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage homes'));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
    expect(h.sink.named('settings_opened'), [
      {'from': 'switcher'},
    ]);
  });

  testWidgets('with a rail the header keeps the status chip beside ⊕ and ⋯', (
    tester,
  ) async {
    await _pump(tester, size: const Size(1000, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.byKey(const Key('add-menu')), findsOneWidget);
    expect(find.byKey(const Key('more-menu')), findsOneWidget);
    expect(find.text('Add tile'), findsOneWidget);
  });

  testWidgets('right to left, the menus open at the end side (the left)', (
    tester,
  ) async {
    await _pump(tester, locale: const Locale('he'));
    await _open(tester, 'add-menu');
    final card = tester.getRect(find.byKey(const Key('add-menu-card')));
    expect(card.left, 12);
    expect(card.width, 264);
    expect(find.text('הוספת סצנה'), findsOneWidget);
    // The row's label starts at the right, its icon at the left.
    final row = find.byKey(const Key('add-menu-scene'));
    expect(
      tester.getCenter(find.text('הוספת סצנה')).dx,
      greaterThan(tester.getCenter(row).dx),
    );
    await tester.tapAt(const Offset(200, 800));
    await tester.pumpAndSettle();

    await _open(tester, 'more-menu');
    expect(tester.getRect(find.byKey(const Key('more-menu-card'))).left, 12);
  });

  testWidgets('left to right, at the right', (tester) async {
    await _pump(tester);
    await _open(tester, 'add-menu');
    final card = tester.getRect(find.byKey(const Key('add-menu-card')));
    expect(card.right, 412 - 12);
    final button = tester.getRect(find.byKey(const Key('add-menu')));
    expect(card.top, button.bottom);
  });
}
