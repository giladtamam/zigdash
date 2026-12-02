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

  for (final kind in ['gateOpened', 'gatePressed', 'gateLeftOpen', 'leak']) {
    testWidgets(
      'a tap on a $kind notice opens '
      '${kind == 'leak' ? 'the device' : "the gate's history over its page"}',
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
              AlertTap.parse('other-phone-id|0xgate|Home|$kind')!,
            );
            await Future<void>.delayed(const Duration(milliseconds: 200));
          });
          await tester.pumpAndSettle();
          if (kind == 'leak') {
            expect(find.text('device 0xgate'), findsOneWidget);
          } else {
            expect(find.text('history 0xgate'), findsOneWidget);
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
