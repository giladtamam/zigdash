import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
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

/// The hubs' remote logins; [unreadable] ones can't be read; the next read
/// once [holdNext] is set waits for it.
class _Store extends RemoteHomeStore {
  _Store(this.logins, [this.unreadable = const {}]) : super(const FlutterSecureStorage());
  final Map<String, RemoteHome> logins;
  final Set<String> unreadable;
  Future<void>? holdNext;

  @override
  Future<RemoteHome?> read(String connectionId) async {
    final hold = holdNext;
    holdNext = null;
    if (hold != null) await hold;
    if (unreadable.contains(connectionId)) throw StateError('keystore');
    return logins[connectionId];
  }
}

/// A page that notes each time it is opened anew.
class _Page extends StatefulWidget {
  const _Page(this.text, this.opened);
  final String text;
  final List<String> opened;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    widget.opened.add(widget.text);
  }

  @override
  Widget build(BuildContext context) => Scaffold(body: Text(widget.text));
}

/// A tap on a People notification opens People on its hub, over the screen
/// (people-navigation.md, change 7): while the app runs and at its start.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// The pages opened, in order (a page opened again counts again).
  late List<String> opened;
  setUp(() => opened = []);

  /// The app on c1's dashboards, with hubs c1 ("Home") and c2 ("Beach
  /// house"), the People route as a page naming its hub; [launched]: the
  /// tap that started the app ([onLaunchRead] when it is asked for, the
  /// answer held until [launchHeld]);
  /// [channel]: the app's platform side; [started]: wait for the bridge to
  /// follow taps.
  Future<GoRouter> app(
    WidgetTester tester, {
    Map<String, RemoteHome>? logins,
    Set<String> unreadable = const {},
    _Store? store,
    PeopleTap? launched,
    void Function()? onLaunchRead,
    Future<void>? launchHeld,
    Future<Object?> Function(MethodCall call)? channel,
    Future<Object?> Function(MethodCall call)? referrer,
    bool started = true,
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
    Widget page(String text) => _Page(text, opened);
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
        remoteHomeStoreProvider.overrideWithValue(store ?? _Store(logins ?? {'c1': _login('other'), 'c2': _login(_home)}, unreadable)),
        peopleLaunchTapProvider.overrideWithValue(() async {
          onLaunchRead?.call();
          await launchHeld;
          return launched;
        }),
      ],
    );
    addTearDown(container.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, channel ?? (_) async => true);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, null));
    if (referrer != null) {
      const install = MethodChannel('zigdash/referrer');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(install, referrer);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(install, null));
    }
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
    if (!started) return router;
    // The start ends after its first frame's platform calls (Alerts' taps
    // followed), then reads the launch tap; the hubs are looked up in the
    // database (real I/O).
    for (var i = 0; i < 20 && !AlertPush.taps.hasListener; i++) {
      await settle(tester);
    }
    expect(AlertPush.taps.hasListener, isTrue);
    expect(AlertPush.peopleTaps.hasListener, isTrue);
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    return router;
  }

  /// Taps from the live handler, as `onDidReceiveNotificationResponse` adds them.
  Future<void> tap(WidgetTester tester, PeopleTap t) async {
    AlertPush.peopleTaps.add(t);
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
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

  bridgeTest('a Home no hub here has: the app as it is, though a hub has its name, live and at the start', (tester) async {
    final router = await app(
      tester,
      logins: {'c1': _login('other'), 'c2': _login('another')},
      launched: const PeopleTap(_home, 'invite_accepted'),
    );
    expect(find.text('dashboards c1'), findsOneWidget);
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('dashboards c1'), findsOneWidget, reason: 'hub c2 is named like the People Home, by another id');
    expect(router.canPop(), isFalse);
    expect(opened, ['dashboards c1']);
    await done(tester);
  });

  bridgeTest('a second notice for the hub whose People is open: People again in its place, Back still to the page under it', (tester) async {
    final router = await app(tester);
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('people c2'), findsOneWidget);
    await tap(tester, const PeopleTap(_home, 'invite_accepted'));
    expect(find.text('people c2'), findsOneWidget);
    expect(opened, ['dashboards c1', 'people c2', 'people c2'], reason: 'opened anew, fresh');
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('dashboards c1'), findsOneWidget);
    expect(router.canPop(), isFalse, reason: 'one People page, not two');
    await done(tester);
  });

  bridgeTest('two notices tapped at once: one People, the later tap', (tester) async {
    final router = await app(tester);
    AlertPush.peopleTaps
      ..add(const PeopleTap(_home, 'phone_waiting'))
      ..add(const PeopleTap(_home, 'link_used'));
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(find.text('people c2'), findsOneWidget);
    expect(opened, ['dashboards c1', 'people c2'], reason: 'the earlier tap, still looking up its hub, gave way');
    router.pop();
    await tester.pumpAndSettle();
    expect(router.canPop(), isFalse);
    await done(tester);
  });

  bridgeTest("an earlier tap found after a later one, for another hub: the later tap's People stays, alone", (tester) async {
    const other = 'fedcba9876543210';
    final store = _Store({'c1': _login(other), 'c2': _login(_home)});
    final router = await app(tester, store: store);
    final hold = Completer<void>();
    store.holdNext = hold.future;
    // Its hub is c2; the first login it reads (c1's) is slow.
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    expect(find.text('dashboards c1'), findsOneWidget);
    // Hub c1, found at once.
    await tap(tester, const PeopleTap(other, 'phone_waiting'));
    expect(find.text('people c1'), findsOneWidget);
    hold.complete();
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(find.text('people c1'), findsOneWidget);
    expect(opened, ['dashboards c1', 'people c1'], reason: 'the earlier tap gave way');
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('dashboards c1'), findsOneWidget);
    expect(router.canPop(), isFalse);
    await done(tester);
  });

  bridgeTest('the app gone while a tap looks up its hub: nothing opened, nothing thrown', (tester) async {
    final store = _Store({'c1': _login('other'), 'c2': _login(_home)});
    await app(tester, store: store);
    final hold = Completer<void>();
    store.holdNext = hold.future;
    await tap(tester, const PeopleTap(_home, 'phone_waiting'));
    await done(tester);
    hold.complete();
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(opened, ['dashboards c1']);
  });

  bridgeTest('the app gone while the tap that started it is read: nothing opened, nothing thrown', (tester) async {
    final hold = Completer<void>();
    var launchReads = 0;
    await app(
      tester,
      launched: const PeopleTap(_home, 'phone_waiting'),
      onLaunchRead: () => launchReads++,
      launchHeld: hold.future,
    );
    expect(launchReads, 1, reason: 'the read is under way');
    await done(tester);
    hold.complete();
    for (var i = 0; i < 3; i++) {
      await settle(tester);
    }
    expect(opened, ['dashboards c1']);
  });

  // Each wait of the start, held while the app goes (the app's platform
  // side, then the install referrer): nothing after it runs.
  for (final held in ['takeAction', 'referrer']) {
    bridgeTest('the app gone while its start waits ($held): nothing followed after, the launch tap never asked for', (tester) async {
      final wait = Completer<Object?>();
      var launchReads = 0;
      await app(
        tester,
        channel: (call) => held == 'takeAction' && call.method == 'takeAction' ? wait.future : Future.value(true),
        referrer: (call) => held == 'referrer' ? wait.future : Future.value(),
        started: false,
        launched: const PeopleTap(_home, 'phone_waiting'),
        onLaunchRead: () => launchReads++,
      );
      expect(AlertPush.taps.hasListener, isFalse, reason: 'the start still waits');
      await tester.pumpWidget(const SizedBox());
      expect(AlertPush.peopleTaps.hasListener, isFalse, reason: 'stopped with the app');
      wait.complete(null);
      for (var i = 0; i < 3; i++) {
        await settle(tester);
      }
      expect(AlertPush.taps.hasListener, isFalse, reason: 'never followed');
      expect(AlertPush.peopleTaps.hasListener, isFalse);
      expect(launchReads, 0);
      expect(opened, ['dashboards c1']);
    });
  }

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
