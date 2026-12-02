import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/onboarding/demo_service.dart';
import 'package:zigdash/features/onboarding/onboarding_provider.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

/// 3.9.1: phones that joined a shared home on 3.1.7–3.9.0 and were left on
/// Welcome with the home saved. Before the app starts, a saved real home
/// ends first run.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<void> addHome(String id, {String host = '192.168.1.10'}) async {
    final now = DateTime.now();
    await db
        .into(db.connections)
        .insert(
          ConnectionsCompanion.insert(
            id: id,
            name: 'Home',
            host: host,
            port: 1883,
            protocol: MqttProtocol.tcp,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  ProviderContainer container(SharedPreferences prefs) => ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
    ],
  );

  Future<String> startAt(WidgetTester tester, ProviderContainer c) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          routerConfig: c.read(routerProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
    return c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets('a saved home with first run open: the home opens and first '
      'run is over for good', (tester) async {
    final prefs = await prefsWith({});
    await tester.runAsync(() => addHome('h1'));

    final healed = await tester.runAsync(() => healFirstRun(prefs, () => db));
    expect(healed, isTrue);
    expect(prefs.getBool('onboarding_complete'), isTrue);

    final c = container(prefs);
    addTearDown(c.dispose);
    expect(c.read(onboardingProvider).needsOnboarding, isFalse);
    final at = await startAt(tester, c);
    expect(at, Routes.homeDashboards('h1'));
    expect(find.text('Find my setup'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a fresh install with no home still goes to setup', (
    tester,
  ) async {
    final prefs = await prefsWith({});

    final healed = await tester.runAsync(() => healFirstRun(prefs, () => db));
    expect(healed, isFalse);
    expect(prefs.getBool('onboarding_complete'), isNull);

    final c = container(prefs);
    addTearDown(c.dispose);
    expect(await startAt(tester, c), Routes.setup);
    expect(find.text('Find my setup'), findsOneWidget);
    await unmount(tester);
  });

  test('the demo home alone is not a saved home', () async {
    final prefs = await prefsWith({});
    await addHome('demo', host: demoHost);
    expect(await healFirstRun(prefs, () => db), isFalse);
    expect(prefs.getBool('onboarding_complete'), isNull);
  });

  test('demo mode is left as it is', () async {
    final prefs = await prefsWith({'demo_mode': true});
    await addHome('demo', host: demoHost);
    await addHome('h1');
    expect(await healFirstRun(prefs, () => db), isFalse);
    expect(prefs.getBool('onboarding_complete'), isNull);
    expect(prefs.getBool('demo_mode'), isTrue);
  });

  test('first run already over: the database is not opened', () async {
    final prefs = await prefsWith({'onboarding_complete': true});
    expect(
      await healFirstRun(prefs, () => throw StateError('opened')),
      isFalse,
    );
  });
}
