import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/people/people_move_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/shortcuts/shortcut_app_bridge.dart';
import 'package:zigdash/shortcuts/shortcut_service.dart';

import '../features/gates/fake_hub.dart';

/// Shortcuts with no native side.
class _Shortcuts implements ShortcutService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// [action] from the native side, as a launcher shortcut, a Device
/// Controls card or another app's share sheet sends it.
Future<void> _fromAndroid(Map<String, Object?> action) async {
  final binding = TestDefaultBinaryMessengerBinding.instance;
  await binding.defaultBinaryMessenger.handlePlatformMessage(
    appChannel.name,
    appChannel.codec.encodeMethodCall(MethodCall('action', action)),
    (_) {},
  );
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('a Device Controls card opens its device over the screen', (
    tester,
  ) async {
    // Not Android: no notifications plugin and no share target to set up.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      SharedPreferences.setMockInitialValues({'onboarding_complete': true});
      final prefs = await SharedPreferences.getInstance();
      final hub = FakeHub();
      addTearDown(hub.dispose);
      Widget page(String text) => Scaffold(body: Text(text));
      final router = GoRouter(
        initialLocation: Routes.homeDashboards('c1'),
        routes: [
          GoRoute(
            path: '/connections/:id/dashboards',
            builder: (_, s) => page('dashboards ${s.pathParameters['id']}'),
          ),
          GoRoute(
            path: '/connections/:id/devices/:ieee',
            builder: (_, s) => page('device ${s.pathParameters['ieee']}'),
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionsStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
          routerProvider.overrideWithValue(router),
          appDatabaseProvider.overrideWithValue(db),
          shortcutServiceProvider.overrideWithValue(_Shortcuts()),
        ],
      );
      addTearDown(container.dispose);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        appChannel,
        (_) async => true,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          appChannel,
          null,
        ),
      );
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
      expect(find.text('dashboards c1'), findsOneWidget);
      await _fromAndroid({
        'action': 'openDevice',
        'connectionId': 'c1',
        'ieee': '0x1',
      });
      await tester.pumpAndSettle();
      expect(find.text('device 0x1'), findsOneWidget);
      expect(router.canPop(), isTrue, reason: 'pushed, Back returns');
      // Takes the app down and lets released subscriptions go.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  // (what, payload, the screen it opens; a gate notice's Back: its page).
  final taps = [
    for (final kind in ['gateOpened', 'gatePressed', 'gateLeftOpen'])
      ("a $kind notice: the gate's history over its page", 'other-phone-id|0xgate|Home|$kind', 'history 0xgate'),
    ('a leak: the device', 'other-phone-id|0xgate|Home|leak', 'device 0xgate'),
    ('an older notification: the device', 'c1|0xgate|Home', 'device 0xgate'),
    (
      "an ownership move: its cancel screen, on the Home",
      'c1||Home | Beach|peopleOwnerMove;+97250****123;1765281600000',
      'move peopleOwnerMove +97250****123 1765281600000',
    ),
    ('an owner phone: its cancel screen', 'c1||Home|peopleOwnerPhone;;1765281600000', 'move peopleOwnerPhone null 1765281600000'),
    // A move only on its own Home's id: no name or only-Home fallback.
    for (final kind in ['peopleOwnerMove', 'peopleOwnerPhone'])
      ('a $kind of another id, though the name matches: nothing', 'other-phone-id||Home|$kind;;1765281600000', 'dashboards'),
  ];
  for (final (what, payload, opens) in taps) {
    testWidgets(
      'a tap on $what',
      (tester) async {
        // Not Android: no notifications plugin to set up; taps still flow.
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          SharedPreferences.setMockInitialValues({'onboarding_complete': true});
          final prefs = await SharedPreferences.getInstance();
          final hub = FakeHub();
          addTearDown(hub.dispose);
          final t = DateTime(2026, 12, 1);
          await db
              .into(db.connections)
              .insert(
                ConnectionsCompanion.insert(
                  id: 'c1',
                  name: 'Home',
                  host: 'h',
                  port: 1883,
                  protocol: MqttProtocol.tcp,
                  createdAt: t,
                  updatedAt: t,
                ),
              );
          Widget page(String text) => Scaffold(body: Text(text));
          final router = GoRouter(
            initialLocation: Routes.homeDashboards('c1'),
            routes: [
              GoRoute(
                path: '/connections/:id/dashboards',
                builder: (_, s) => page('dashboards'),
              ),
              GoRoute(
                path: '/connections/:id/devices/:ieee',
                builder: (_, s) => page('device ${s.pathParameters['ieee']}'),
              ),
              GoRoute(
                path: '/connections/:id/gates/:ieee',
                builder: (_, s) => page('gate ${s.pathParameters['ieee']}'),
              ),
              GoRoute(
                path: '/connections/:id/gates/:ieee/history',
                builder: (_, s) => page('history ${s.pathParameters['ieee']}'),
              ),
              GoRoute(
                path: '/connections/:id/people/move',
                builder: (_, s) {
                  // The move rides in `extra`, never in the address.
                  expect(s.uri.queryParameters, isEmpty);
                  final m = s.extra! as PeopleMove;
                  return page('move ${m.kind} ${m.masked} ${m.effective}');
                },
              ),
            ],
          );
          final container = ProviderContainer(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              connectionsStreamProvider.overrideWith(
                (ref) => Stream.value(const []),
              ),
              mqttManagerProvider.overrideWith((ref, _) async => hub),
              routerProvider.overrideWithValue(router),
              appDatabaseProvider.overrideWithValue(db),
              shortcutServiceProvider.overrideWithValue(_Shortcuts()),
            ],
          );
          addTearDown(container.dispose);
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            appChannel,
            (_) async => true,
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(appChannel, null),
          );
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
          // The bridge starts following taps after its first frame's
          // platform calls; the Home is looked up in the database (real
          // I/O).
          for (var i = 0; i < 20 && !AlertPush.taps.hasListener; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump();
          }
          expect(AlertPush.taps.hasListener, isTrue);
          await tester.runAsync(() async {
            AlertPush.taps.add(
              AlertTap.parse(payload)!,
            );
            await Future<void>.delayed(const Duration(milliseconds: 200));
          });
          await tester.pumpAndSettle();
          expect(find.text(opens), findsOneWidget);
          expect(router.state.pathParameters['id'], 'c1', reason: "this phone's Home");
          expect(router.canPop(), opens != 'dashboards', reason: 'nothing pushed');
          if (opens.startsWith('history')) {
            router.pop();
            await tester.pumpAndSettle();
            expect(find.text('gate 0xgate'), findsOneWidget, reason: 'Back');
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 5));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}
