import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/review/command_confirmations.dart';
import 'package:zigdash/core/router/last_dashboard_store.dart';
import 'package:zigdash/core/theme/signal_icons.dart';
import 'package:zigdash/data/database/daos/dashboard_dao.dart';
import 'package:zigdash/data/database/daos/panel_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/last_known/last_known_db.dart';
import 'package:zigdash/data/last_known/last_known_store.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/features/connections/screens/connection_form_screen.dart';
import 'package:zigdash/features/devices/control_tracker.dart';
import 'package:zigdash/features/devices/screens/devices_screen.dart';
import 'package:zigdash/features/onboarding/demo_service.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/widgets/panel_reliability_frame.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/scenes/all_shutters.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/features/scenes/screens/scene_form_screen.dart';
import 'package:zigdash/features/scenes/screens/scenes_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/settings_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

// Taps in the demo home, the way they go in the app: the home made by
// DemoService, its database, and the app's own manager. Nothing stands in
// for them (docs/design/demo-home-taps.md).

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

class _Demo {
  _Demo._(this._prefs);

  static Future<_Demo> make() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final demo = _Demo._(await SharedPreferences.getInstance());
    demo.home = await demo.c.read(demoServiceProvider.notifier).activate();
    await demo.c.read(mqttManagerProvider(demo.home).future);
    return demo;
  }

  final SharedPreferences _prefs;
  final db = AppDatabase.test(NativeDatabase.memory());
  final lastKnown = LastKnownDb.test(NativeDatabase.memory());
  final sink = _Sink();
  late ProviderContainer c = _start();

  /// The demo home's id.
  late final String home;
  MqttManager get manager => c.read(mqttManagerProvider(home)).requireValue;

  ProviderContainer _start() => ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      appDatabaseProvider.overrideWithValue(db),
      lastKnownStoreProvider.overrideWithValue(LastKnownStore(() => lastKnown)),
      analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
    ],
  );

  /// The app closed and started again: the same databases, and nothing is
  /// loaded yet.
  void restart() {
    c.dispose();
    c = _start();
  }

  Future<Dashboard> get dashboard async =>
      (await DashboardDao(db).getByConnection(home)).single;

  Future<Panel> tile(String name) async =>
      (await PanelDao(db).getByDashboard((await dashboard).id))
          .singleWhere((p) => p.name == name);

  /// What the app last heard from [device].
  Map<String, Object?> state(String device) =>
      json.decode(
            manager
                .latestUnder('zigbee2mqtt/$device')
                .singleWhere((m) => m.topic == 'zigbee2mqtt/$device')
                .payload,
          )
          as Map<String, Object?>;

  /// A tile someone adds to the demo's dashboard.
  Future<Panel> add(
    WidgetTester tester,
    String name,
    PanelType type,
    PanelConfig config, {
    String topic = '',
  }) async => (await tester.runAsync(() async {
    final panels = PanelRepo(PanelDao(db));
    final id = await panels.create(
      dashboardId: (await dashboard).id,
      name: name,
      type: type,
      topic: topic,
      subscribeTopic: topic,
      topicPrefixOverride: '',
      config: config,
    );
    return (await panels.getById(id))!;
  }))!;

  /// A real home next to the demo, whose broker doesn't answer.
  Future<String> realHome(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        final id = await c
            .read(connectionRepoProvider)
            .create(
              name: 'Cabin',
              host: '127.0.0.1',
              port: 1,
              protocol: MqttProtocol.tcp,
            );
        await c.read(mqttManagerProvider(id).future);
        return id;
      }))!;

  Future<void> close() async {
    c.dispose();
    await db.close();
    await lastKnown.close();
  }
}

void _demoTest(
  String name,
  Future<void> Function(WidgetTester tester, _Demo demo) body,
) => testWidgets(name, (tester) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final demo = (await tester.runAsync(_Demo.make))!;
  await body(tester, demo);
  // The screen first, then what it watched, then the timers they end with.
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(demo.close);
  await tester.pump(const Duration(seconds: 1));
});

Future<void> _show(WidgetTester tester, _Demo demo, Widget child) async {
  await tester.pumpWidget(_app(demo, child));
  await _settle(tester);
}

Widget _app(_Demo demo, Widget child) => UncontrolledProviderScope(
  container: demo.c,
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  ),
);

/// The home's database and manager live on the real clock ([_demoTest]), the
/// screen on the test's: each gets its turns.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _tiles(String home, Dashboard dashboard, List<Panel> panels) => Scaffold(
  body: Column(
    children: [
      ControlTracker(connectionId: home),
      for (final p in panels)
        SizedBox(
          width: 380,
          height: 200,
          child: PanelTile(
            key: ValueKey(p.id),
            connectionId: home,
            dashboardId: dashboard.id,
            topicPrefix: dashboard.topicPrefix,
            panel: p,
            locked: true,
          ),
        ),
    ],
  ),
);

/// Finds text ignoring the left-to-right isolates wrapped around values.
Finder _text(String s) => find.byWidgetPredicate(
  (w) =>
      w is Text && w.data?.replaceAll(RegExp('[\u2066-\u2069]'), '') == s,
);

/// How old a value is, on a tile that isn't current.
final _age = find.descendant(
  of: find.byType(PanelReliabilityFrame),
  matching: find.byType(Chip),
);

/// Whether [panel]'s tile lets taps through.
bool _open(WidgetTester tester, Panel panel) => !tester
    .widget<AbsorbPointer>(
      find
          .descendant(
            of: find.descendant(
              of: find.byKey(ValueKey(panel.id)),
              matching: find.byType(PanelReliabilityFrame),
            ),
            matching: find.byType(AbsorbPointer),
          )
          .first,
    )
    .absorbing;

const _notSent = 'Not connected — change not sent';

void main() {
  _demoTest('a lamp goes off and on again, and nothing saves or counts it', (
    tester,
    demo,
  ) async {
    final working = <Object>[];
    demo.c
      ..listen(commandConfirmedProvider(demo.home), (_, now) {
        if (now.hasValue) working.add(now);
      })
      ..listen(deviceReportedProvider(demo.home), (_, now) {
        if (now.hasValue) working.add(now);
      });
    await _show(
      tester,
      demo,
      _tiles(demo.home, await demo.dashboard, [await demo.tile('Desk lamp')]),
    );
    expect(_text('On · 70%'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.lightbulb));
    await _settle(tester);
    expect(_text('Off'), findsOneWidget);
    expect(find.text(_notSent), findsNothing);
    expect(_age, findsNothing, reason: 'a demo value is always current');

    await tester.tap(find.byIcon(Symbols.lightbulb));
    await _settle(tester);
    expect(_text('On · 70%'), findsOneWidget, reason: 'as bright as before');

    expect(working, isEmpty, reason: 'the rating request counts real homes');
    expect(
      demo.sink.sent.where((e) => e.startsWith('feature_used')),
      isEmpty,
      reason: 'and so does the use of controls',
    );
    final saved = await tester.runAsync(() async {
      await demo.c.read(lastKnownStoreProvider).flush();
      return demo.lastKnown.select(demo.lastKnown.lastKnownValues).get();
    });
    expect(saved, isEmpty, reason: 'the next app start begins anew');
  });

  _demoTest('the colour lamp: the button tapped lights up, and the slider '
      'dims', (tester, demo) async {
    final semantics = tester.ensureSemantics();
    await _show(
      tester,
      demo,
      _tiles(demo.home, await demo.dashboard, [
        await demo.tile('Living room bulb'),
      ]),
    );
    expect(_text('On · 100% · 2200 K'), findsOneWidget);
    await tester.tap(find.text('Living room bulb'));
    await _settle(tester);

    final red = find.bySemanticsLabel('#ff6060');
    expect(tester.getSemantics(red), isSemantics(isSelected: false));
    await tester.tap(red);
    await _settle(tester);
    expect(tester.getSemantics(red), isSemantics(isSelected: true));

    // The middle of the sheet's first slider, the brightness.
    await tester.tap(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Slider),
          )
          .first,
    );
    await _settle(tester);
    expect(_text('On · 50%'), findsWidgets);
    expect(tester.getSemantics(red), isSemantics(isSelected: true));
    expect(find.text(_notSent), findsNothing);
    semantics.dispose();
  });

  _demoTest('the plug off: its power tile and the Devices tab say so', (
    tester,
    demo,
  ) async {
    await _show(
      tester,
      demo,
      _tiles(demo.home, await demo.dashboard, [
        await demo.tile('Kitchen plug'),
        await demo.tile('Kitchen plug power'),
      ]),
    );
    expect(_text('On · 42 W'), findsOneWidget);
    expect(_text('42 W'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.powerSettingsNew));
    await _settle(tester);
    expect(_text('Off · 0 W'), findsOneWidget);
    expect(_text('0 W'), findsOneWidget);

    await _show(tester, demo, DevicesScreen(connectionId: demo.home));
    expect(
      find.descendant(
        of: find.widgetWithText(DeviceHealthRow, 'Kitchen plug'),
        matching: _text('Off · 0 W'),
      ),
      findsOneWidget,
    );
  });

  _demoTest('Close all shutters, then Open on a scene tile', (
    tester,
    demo,
  ) async {
    await _show(tester, demo, ScenesScreen(connectionId: demo.home));
    await tester.tap(find.text('Close all shutters'));
    await _settle(tester);
    expect(find.text('Activated Close all shutters'), findsOneWidget);
    expect(demo.state('Bedroom blinds'), {'state': 'CLOSE', 'position': 0});

    final open = await demo.add(
      tester,
      'Open up',
      PanelType.scene,
      SceneConfig(sceneId: allShuttersSceneId(ShutterCommand.open)),
    );
    await _show(
      tester,
      demo,
      _tiles(demo.home, await demo.dashboard, [
        open,
        await demo.tile('Bedroom blinds'),
      ]),
    );
    expect(_open(tester, open), isTrue);
    expect(_text('Closed · 0%'), findsOneWidget);
    await tester.tap(find.text('Open up'));
    await _settle(tester);
    expect(_text('Open · 100%'), findsOneWidget);
  });

  _demoTest('a switch tile on a topic of its own', (tester, demo) async {
    final own = await demo.add(
      tester,
      'Garden',
      PanelType.toggle,
      const ToggleConfig(),
      topic: 'garden/light',
    );
    await _show(
      tester,
      demo,
      _tiles(demo.home, await demo.dashboard, [own]),
    );
    expect(_open(tester, own), isTrue);
    await tester.tap(find.text('Garden'));
    await _settle(tester);
    expect(_text('On'), findsOneWidget);
    await tester.tap(find.text('Garden'));
    await _settle(tester);
    expect(_text('Off'), findsOneWidget);
    expect(find.text(_notSent), findsNothing);
  });

  _demoTest('a new scene holds what the devices say, and brings it back', (
    tester,
    demo,
  ) async {
    await _show(
      tester,
      demo,
      SceneFormScreen(connectionId: demo.home, onDone: () {}),
    );
    expect(find.widgetWithText(CheckboxListTile, 'Desk lamp'), findsOneWidget);
    expect(find.textContaining('Reading current state'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Evening');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Desk lamp'));
    await _settle(tester);
    await tester.tap(find.text('Save'));
    await _settle(tester);
    final scene = (await tester.runAsync(
      () => demo.db.select(demo.db.scenes).get(),
    ))!.single;
    final action = SceneAction.decodeList(scene.actions).single;
    expect(action.setTopic, 'zigbee2mqtt/Desk lamp/set');
    expect(json.decode(action.payload), {'state': 'ON', 'brightness': 178});

    demo.manager.publishRaw('zigbee2mqtt/Desk lamp/set', 'OFF');
    await _show(tester, demo, ScenesScreen(connectionId: demo.home));
    expect(demo.state('Desk lamp')['state'], 'OFF');
    await tester.tap(find.text('Evening'));
    await _settle(tester);
    expect(demo.state('Desk lamp'), {'state': 'ON', 'brightness': 178});
  });

  _demoTest('a tile made before 2.0, on its older topic', (tester, demo) async {
    final lamp = (await demo.tile('Desk lamp')).copyWith(
      topicPrefixOverride: const Value('zigbee2mqtt/desk_lamp'),
    );
    await _show(tester, demo, _tiles(demo.home, await demo.dashboard, [lamp]));
    expect(_text('On · 70%'), findsOneWidget);
    await tester.tap(find.byIcon(Symbols.lightbulb));
    await _settle(tester);
    expect(_text('Off'), findsOneWidget);
    expect(demo.state('Desk lamp')['state'], 'OFF', reason: 'one lamp');
  });

  _demoTest('the app started again: a scene tile there before the home is '
      'opens with it', (tester, demo) async {
    final close = await demo.add(
      tester,
      'Shut them',
      PanelType.scene,
      SceneConfig(sceneId: allShuttersSceneId(ShutterCommand.close)),
    );
    final blinds = await demo.tile('Bedroom blinds');
    final dashboard = await demo.dashboard;
    await tester.runAsync(() async => demo.restart());

    await tester.pumpWidget(
      _app(demo, _tiles(demo.home, dashboard, [close, blinds])),
    );
    expect(_open(tester, close), isFalse, reason: 'built before the home');
    await _settle(tester);
    expect(_open(tester, close), isTrue);
    expect(_text('Open · 70%'), findsOneWidget);
    await tester.tap(find.text('Shut them'));
    await _settle(tester);
    expect(_text('Closed · 0%'), findsOneWidget);
  });

  _demoTest("the demo's address changed on its form: nothing pretends", (
    tester,
    demo,
  ) async {
    final close = await demo.add(
      tester,
      'Shut them',
      PanelType.scene,
      SceneConfig(sceneId: allShuttersSceneId(ShutterCommand.close)),
    );
    final tiles = _tiles(demo.home, await demo.dashboard, [
      await demo.tile('Desk lamp'),
      close,
    ]);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => tiles,
          routes: [
            GoRoute(
              path: 'form',
              builder: (_, _) => ConnectionFormScreen(connectionId: demo.home),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: demo.c,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await _settle(tester);
    final pretending = demo.manager;
    expect(pretending.takesCommands, isTrue);
    expect(_open(tester, close), isTrue);

    router.go('/form');
    await _settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'demo.local'),
      '127.0.0.1',
    );
    // Nothing answers on port 1.
    await tester.enterText(find.widgetWithText(TextFormField, '1883'), '1');
    await tester.tap(find.text('Save'));
    await _settle(tester);

    expect(find.byType(ConnectionFormScreen), findsNothing);
    expect(demo.manager, isNot(same(pretending)));
    expect(demo.manager.hasPretendHub, isFalse);
    expect(pretending.takesCommands, isFalse, reason: 'it is gone');
    expect(
      demo.c.read(mqttManagerRegistryProvider).hasPretendHub(demo.home),
      isFalse,
    );
    expect(_open(tester, close), isFalse);
    await tester.tap(find.byIcon(Symbols.lightbulb));
    await _settle(tester);
    expect(find.text(_notSent), findsOneWidget);
  });

  _demoTest('a real home that is offline still takes no taps', (
    tester,
    demo,
  ) async {
    final cabin = await demo.realHome(tester);
    final tiles = [
      await demo.tile('Desk lamp'),
      await demo.add(
        tester,
        'Shutters',
        PanelType.scene,
        SceneConfig(sceneId: allShuttersSceneId(ShutterCommand.close)),
      ),
      await demo.add(
        tester,
        'Garden',
        PanelType.toggle,
        const ToggleConfig(),
        topic: 'garden/light',
      ),
    ];
    await _show(tester, demo, _tiles(cabin, await demo.dashboard, tiles));
    expect(_open(tester, tiles[1]), isFalse);
    expect(_open(tester, tiles[2]), isFalse);
    // A device tile takes the tap, and says why nothing happens.
    await tester.tap(find.byIcon(Symbols.lightbulb));
    await _settle(tester);
    expect(find.text(_notSent), findsOneWidget);
  });

  _demoTest('Settings calls the demo a demo, and gives a real home its '
      'address and state', (tester, demo) async {
    final cabin = await demo.realHome(tester);
    Finder under(String name, String text) => find.descendant(
      of: find.widgetWithText(ListTile, name),
      matching: _text(text),
    );
    for (final current in [cabin, demo.home]) {
      await demo.c.read(lastDashboardStoreProvider).remember(current);
      await _show(tester, demo, SettingsScreen(key: ValueKey(current)));
      expect(under('Demo Smart Home', 'Demo'), findsOneWidget);
      // The state is the current home's only.
      expect(
        under(
          'Cabin',
          current == cabin
              ? "127.0.0.1:1 · Can't reach your broker"
              : '127.0.0.1:1',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('demo.local'), findsNothing);
    }
  });
}
