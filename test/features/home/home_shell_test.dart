import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:zigdash/core/router/last_dashboard_store.dart'
    show peopleHomeKey;
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/history/app_history_recorder.dart';
import 'package:zigdash/features/home/home_shell.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart' show remoteHomeProvider;

final _stamp = DateTime(2026, 9, 26);
Connection _home(String id, String name) => Connection(
  transport: ConnectionTransport.mqtt,
  id: id,
  name: name,
  host: 'h',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: _stamp,
  updatedAt: _stamp,
);

Widget _app(
  List<Connection> homes, {
  int newDevices = 0,
  Set<String> lowBatteries = const {},
  Locale? locale,
  String? initial,
  Stream<List<Connection>>? connections,
  Future<RemoteHome?> Function(String id)? login,
}) {
  Widget page(String label, String id) => Scaffold(
    appBar: AppBar(title: HomeTitle(connectionId: id)),
    body: Text(label),
  );
  GoRoute tab(String name) => GoRoute(
    path: '/connections/:id/$name',
    builder: (_, s) =>
        page('$name ${s.pathParameters['id']}', s.pathParameters['id']!),
  );
  final router = GoRouter(
    initialLocation: initial ?? Routes.homeDashboards('c1'),
    routes: [
      ShellRoute(
        builder: (_, state, child) => HomeShell(
          connectionId: state.pathParameters['id']!,
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          tab('dashboards'),
          tab('devices'),
          tab('scenes'),
          tab('automations'),
        ],
      ),
      GoRoute(
        path: '/people/:home',
        builder: (_, s) => page(
          'people ${s.pathParameters['home']}',
          peopleHomeKey(s.pathParameters['home']!),
        ),
      ),
      GoRoute(path: Routes.setup, builder: (_, __) => const Text('setup')),
      GoRoute(path: Routes.settings, builder: (_, __) => const Text('homes')),
    ],
  );
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      connectionsStreamProvider.overrideWith(
        (ref) => connections ?? Stream.value(homes),
      ),
      remoteHomeProvider.overrideWith(
        (ref, id) => login?.call(id) ?? Future.value(null),
      ),
      unassignedCountProvider.overrideWith(
        (ref, _) => AsyncValue.data(newDevices),
      ),
      homeBaseTopicProvider.overrideWith((ref, _) => null),
      batteryAlertsProvider.overrideWith(
        (ref, _) => Stream.value(lowBatteries),
      ),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  );
}

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('the history recorder lives with the home, not a tab (2.9.1)', (
    tester,
  ) async {
    await tester.pumpWidget(_app([_home('c1', 'My Home')]));
    await tester.pumpAndSettle();
    final first = tester.state(find.byType(AppHistoryRecorder));
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('devices c1'), findsOneWidget);
    expect(
      tester.state(find.byType(AppHistoryRecorder)),
      same(first),
      reason: 'switching tabs must not restart (or stop) recording',
    );
  });

  testWidgets('one home: plain name, no switcher', (tester) async {
    await tester.pumpWidget(_app([_home('c1', 'My Home')]));
    await tester.pumpAndSettle();
    expect(find.text('My Home'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
  });

  testWidgets('two homes: the name switches home; tabs follow the home', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([_home('c1', 'My Home'), _home('c2', 'SMHUB')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Home'));
    await tester.pumpAndSettle();
    expect(find.text('Add a home'), findsOneWidget);
    expect(find.text('Manage homes'), findsOneWidget);
    await tester.tap(find.text('SMHUB').last);
    await tester.pumpAndSettle();
    expect(find.text('dashboards c2'), findsOneWidget);

    await tester.tap(find.text('Scenes'));
    await tester.pumpAndSettle();
    expect(find.text('scenes c2'), findsOneWidget);
  });

  testWidgets('the Devices destination carries a dot for new devices', (
    tester,
  ) async {
    await tester.pumpWidget(_app([_home('c1', 'My Home')], newDevices: 2));
    await tester.pumpAndSettle();
    final badges = tester.widgetList<Badge>(find.byType(Badge));
    expect(badges.any((b) => b.isLabelVisible), isTrue);
  });

  testWidgets('a battery that went low also lights the dot, and says so', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app([_home('c1', 'My Home')], lowBatteries: {'0x01'}),
    );
    await tester.pumpAndSettle();
    final badges = tester.widgetList<Badge>(find.byType(Badge));
    expect(badges.first.isLabelVisible, isTrue);
    final devices =
        tester.widget<NavigationBar>(find.byType(NavigationBar)).destinations[1]
            as NavigationDestination;
    expect(devices.tooltip, 'Devices, Battery low');
  });

  testWidgets('from 600 dp a navigation rail replaces the bar, dot included', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app([_home('c1', 'My Home')], newDevices: 1));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // TalkBack reaches the rail beside the page (regression: the page's
    // route hid it).
    expect(find.bySemanticsLabel(RegExp('^Scenes')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Devices')), findsOneWidget);
    expect(
      tester.widgetList<Badge>(find.byType(Badge)).first.isLabelVisible,
      isTrue,
    );
    await tester.tap(find.text('Scenes'));
    await tester.pumpAndSettle();
    expect(find.text('scenes c1'), findsOneWidget);
  });

  testWidgets('Automations is a tab of its own (3.1.1)', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app([_home('c1', 'My Home')]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automations'));
    await tester.pumpAndSettle();
    expect(find.text('automations c1'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
  });

  testWidgets('four tabs fit a narrow phone in the longest languages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final l in const ['es', 'fr', 'nl', 'ru', 'de']) {
      await tester.pumpWidget(
        _app([_home('c1', 'My Home')], locale: Locale(l)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: l);
    }
  });

  group(
    'the switcher lists each home once (people-navigation.md, change 6)',
    () {
      RemoteHome loginFor(String homeId) => RemoteHome(
        homeId: homeId,
        url: 'wss://relay.example/mqtt',
        username: 'u',
        password: 'p',
        key: Uint8List(32),
      );
      const beach = PeopleHome(home: 'h1', role: 'owner', name: 'Beach house');
      final arrow = find.byIcon(Icons.arrow_drop_down);

      Future<void> keep(List<PeopleHome> homes) => _prefs.setString(
        'people_homes',
        jsonEncode([for (final h in homes) h.toJson()]),
      );

      /// Whether the switcher opened from [title] lists [name]; closed after,
      /// so a later check opens it again.
      Future<bool> lists(WidgetTester tester, String title, String name) async {
        final items = find.byType(PopupMenuItem<String>);
        await tester.tap(find.text(title).first);
        await tester.pumpAndSettle();
        expect(items, findsWidgets, reason: 'the switcher opened');
        final found = find
            .descendant(of: items, matching: find.text(name))
            .evaluate()
            .isNotEmpty;
        Navigator.of(tester.element(items.first)).pop();
        await tester.pumpAndSettle();
        expect(items, findsNothing, reason: 'the switcher closed');
        return found;
      }

      testWidgets("with its hub on this phone, the owner's People home is "
          'left out: one home, a plain name', (tester) async {
        await keep([beach]);
        await tester.pumpWidget(
          _app([
            _home('c1', 'My Home'),
          ], login: (id) async => id == 'c1' ? loginFor('h1') : null),
        );
        await tester.pumpAndSettle();
        expect(find.text('My Home'), findsOneWidget);
        expect(arrow, findsNothing);
      });

      testWidgets("with its hub among others, it isn't in the switcher", (
        tester,
      ) async {
        await keep([beach]);
        await tester.pumpWidget(
          _app([
            _home('c1', 'My Home'),
            _home('c2', 'SMHUB'),
          ], login: (id) async => id == 'c1' ? loginFor('h1') : null),
        );
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'SMHUB'), isTrue);
        expect(await lists(tester, 'My Home', 'Beach house'), isFalse);
      });

      testWidgets("without its hub (the owner's other phone), and for a role "
          "that isn't owner, it stays", (tester) async {
        await keep([beach, const PeopleHome(home: 'h2', name: 'Cabin')]);
        await tester.pumpWidget(
          _app([
            _home('c1', 'My Home'),
          ], login: (id) async => id == 'c1' ? loginFor('h2') : null),
        );
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isTrue);
        expect(await lists(tester, 'My Home', 'Cabin'), isTrue);
      });

      testWidgets('turning remote control on or off updates it', (
        tester,
      ) async {
        await keep([beach]);
        RemoteHome? kept;
        await tester.pumpWidget(
          _app([
            _home('c1', 'My Home'),
            _home('c2', 'SMHUB'),
          ], login: (id) async => id == 'c1' ? kept : null),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeShell)),
        );
        expect(await lists(tester, 'My Home', 'Beach house'), isTrue);
        kept = loginFor('h1');
        container.invalidate(remoteHomeProvider('c1'));
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isFalse);
        kept = null;
        container.invalidate(remoteHomeProvider('c1'));
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isTrue);
      });

      testWidgets("removing its hub brings the owner's People home back", (
        tester,
      ) async {
        await keep([beach]);
        final hubs = StreamController<List<Connection>>.broadcast();
        addTearDown(hubs.close);
        final both = [_home('c1', 'My Home'), _home('c2', 'SMHUB')];
        await tester.pumpWidget(
          _app(
            both,
            connections: hubs.stream,
            login: (id) async => id == 'c2' ? loginFor('h1') : null,
          ),
        );
        hubs.add(both);
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isFalse);
        hubs.add([_home('c1', 'My Home')]);
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isTrue);
      });

      testWidgets("on the People home's own page, its entry and the switcher "
          'stay', (tester) async {
        await keep([beach]);
        await tester.pumpWidget(
          _app(
            [_home('c1', 'My Home')],
            initial: Routes.peopleHome('h1'),
            login: (id) async => id == 'c1' ? loginFor('h1') : null,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('people h1'), findsOneWidget);
        expect(find.text('Beach house'), findsOneWidget);
        expect(arrow, findsOneWidget);
        await tester.tap(find.text('Beach house'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.check), findsOneWidget);
        await tester.tap(find.text('My Home'));
        await tester.pumpAndSettle();
        // On the hub's own page it is left out again: one home.
        expect(find.text('dashboards c1'), findsOneWidget);
        expect(arrow, findsNothing);
      });

      testWidgets('while the logins are read, or one can\'t be, nothing is '
          'left out', (tester) async {
        await keep([beach]);
        final reading = Completer<RemoteHome?>();
        await tester.pumpWidget(
          _app(
            [_home('c1', 'My Home'), _home('c2', 'SMHUB')],
            login: (id) => id == 'c1'
                ? reading.future
                : Future.error(StateError('keystore')),
          ),
        );
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isTrue);
        reading.complete(loginFor('h1'));
        await tester.pumpAndSettle();
        expect(await lists(tester, 'My Home', 'Beach house'), isFalse);
      });
    },
  );
}
