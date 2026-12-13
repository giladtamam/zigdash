import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_tap.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/shortcuts/shortcut_app_bridge.dart';
import 'package:zigdash/shortcuts/shortcut_service.dart';

import '../features/gates/fake_hub.dart';

/// Shortcuts with no native side.
class _Shortcuts implements ShortcutService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

const _home = '0123456789abcdef';

RemoteHome _login(String homeId) =>
    RemoteHome(homeId: homeId, url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: Uint8List(32));

/// The hubs' remote logins; [unreadable] ones can't be read.
class _Store extends RemoteHomeStore {
  _Store(this.logins, this.unreadable) : super(const FlutterSecureStorage());
  final Map<String, RemoteHome> logins;
  final Set<String> unreadable;

  @override
  Future<RemoteHome?> read(String connectionId) async {
    if (unreadable.contains(connectionId)) throw StateError('keystore');
    return logins[connectionId];
  }
}

/// A tap on a People notification opens People on its hub, over the screen
/// (people-navigation.md, change 7): while the app runs and at its start.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// The app on c1's dashboards, with hubs c1 ("Home") and c2 ("Beach
  /// house"), the People route as a page naming its hub; [launched]: the
  /// tap that started the app.
  Future<GoRouter> app(
    WidgetTester tester, {
    Map<String, RemoteHome>? logins,
    Set<String> unreadable = const {},
    PeopleTap? launched,
    KioskState kiosk = const KioskState(),
    List<(String, String)> hubs = const [('c1', 'Home'), ('c2', 'Beach house')],
  }) async {
    SharedPreferences.setMockInitialValues({
      'onboarding_complete': true,
      // This phone's People Home is named like hub c2.
      'people_homes': jsonEncode([const PeopleHome(home: _home, role: 'owner', name: 'Beach house').toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    final hub = FakeHub();
    addTearDown(hub.dispose);
    final t = DateTime(2026, 12, 13);
    for (final (id, name) in hubs) {
      await db.into(db.connections).insert(
            ConnectionsCompanion.insert(id: id, name: name, host: 'h', port: 1883, protocol: MqttProtocol.tcp, createdAt: t, updatedAt: t),
          );
    }
    Widget page(String text) => Scaffold(body: Text(text));
    final router = GoRouter(
      initialLocation: Routes.homeDashboards('c1'),
      // As the app's router: a kiosk never leaves its pinned dashboards.
      redirect: (_, s) => kioskRedirect(kiosk: kiosk, location: s.matchedLocation),
      routes: [
        GoRoute(path: '/connections/:id/dashboards', builder: (_, s) => page('dashboards ${s.pathParameters['id']}')),
        GoRoute(path: '/connections/:id/people', builder: (_, s) => page('people ${s.pathParameters['id']}')),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        routerProvider.overrideWithValue(router),
        appDatabaseProvider.overrideWithValue(db),
        shortcutServiceProvider.overrideWithValue(_Shortcuts()),
        remoteHomeStoreProvider.overrideWithValue(_Store(logins ?? {'c1': _login('other'), 'c2': _login(_home)}, unreadable)),
        peopleLaunchTapProvider.overrideWithValue(() async => launched),
      ],
    );
    addTearDown(container.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, (_) async => true);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => ShortcutAppBridge(child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The bridge follows taps after its first frame's platform calls; the
    // hubs are looked up in the database (real I/O).
    for (var i = 0; i < 20 && !AlertPush.peopleTaps.hasListener; i++) {
      await settle(tester);
    }
    expect(AlertPush.peopleTaps.hasListener, isTrue);
    await settle(tester);
    return router;
  }

  /// Taps from the live handler, as `onDidReceiveNotificationResponse` adds them.
  Future<void> tap(WidgetTester tester, PeopleTap t) async {
    AlertPush.peopleTaps.add(t);
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(AlertPush.peopleTaps.hasListener, isFalse, reason: 'the bridge stops following taps');
  }

  /// Not Android: no notifications plugin to set up; taps still flow.
  void bridgeTest(String description, Future<void> Function(WidgetTester tester) body) {
    testWidgets(description, (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await body(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final kind in ['phone_waiting', 'invite_accepted', 'link_used']) {
    bridgeTest("$kind, tapped while the app runs: People on the hub whose login is the notice's Home, over the screen", (tester) async {
      final router = await app(tester);
      await tap(tester, PeopleTap(_home, kind));
      expect(find.text('people c2'), findsOneWidget);
      expect(router.canPop(), isTrue, reason: "People's Turn off has a page to go back to");
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('dashboards c1'), findsOneWidget);
      await done(tester);
    });

    bridgeTest('$kind, the tap that started the app: the same', (tester) async {
      final router = await app(tester, launched: PeopleTap(_home, kind));
      expect(find.text('people c2'), findsOneWidget);
      expect(router.canPop(), isTrue);
      await done(tester);
    });
  }

  bridgeTest("a login that can't be read before the right hub: still found, while running and at the start", (tester) async {
    final router = await app(tester, unreadable: {'c1'}, launched: const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('people c2'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tap(tester, const PeopleTap(_home, 'link_used'));
    expect(find.text('people c2'), findsOneWidget);
    await done(tester);
  });

  bridgeTest('move_pending: the app as it is, while running and at the start', (tester) async {
    final router = await app(tester, launched: const PeopleTap(_home, 'move_pending'));
    expect(find.text('dashboards c1'), findsOneWidget);
    await tap(tester, const PeopleTap(_home, 'move_pending'));
    expect(find.text('dashboards c1'), findsOneWidget);
    expect(router.canPop(), isFalse, reason: 'nothing pushed');
    await done(tester);
  });

  bridgeTest('a Home no hub here has: the app as it is, though a hub has its name', (tester) async {
    final router = await app(tester, logins: {'c1': _login('other'), 'c2': _login('another')});
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('dashboards c1'), findsOneWidget, reason: 'hub c2 is named like the People Home, by another id');
    expect(router.canPop(), isFalse);
    await done(tester);
  });

  bridgeTest('a Home no hub here has, on a phone with one hub: the app as it is, live and at the start', (tester) async {
    final router = await app(
      tester,
      hubs: const [('c1', 'Home')],
      logins: {'c1': _login('other')},
      launched: const PeopleTap(_home, 'invite_accepted'),
    );
    expect(find.text('dashboards c1'), findsOneWidget);
    await tap(tester, const PeopleTap(_home, 'link_used'));
    expect(find.text('dashboards c1'), findsOneWidget);
    expect(router.canPop(), isFalse, reason: 'never the only hub');
    await done(tester);
  });

  bridgeTest('a kiosk stays on its pinned dashboards, live and at the start, and Back keeps it there', (tester) async {
    final router = await app(
      tester,
      kiosk: const KioskState(connectionId: 'c1', dashboardId: 'd1'),
      launched: const PeopleTap(_home, 'invite_accepted'),
    );
    expect(find.text('people c2'), findsNothing);
    expect(find.text('dashboards c1'), findsOneWidget);
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('people c2'), findsNothing);
    expect(find.text('dashboards c1'), findsOneWidget);
    // The router sends the pushed People back to the pinned dashboards, as
    // it does an Alerts tap's page: Back shows the same dashboards.
    while (router.canPop()) {
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('dashboards c1'), findsOneWidget);
    }
    await done(tester);
  });
}

/// Lets the database's real I/O run, then the frames it leads to.
Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}
