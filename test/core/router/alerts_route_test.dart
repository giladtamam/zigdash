import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// An Alerts link (zigdash:// deep links are on) on a phone without pushes.
Future<String> _land(WidgetTester tester, String location) async {
  SharedPreferences.setMockInitialValues({'onboarding_complete': true});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      connectionsStreamProvider.overrideWith(
        (ref) => Stream<List<Connection>>.value(const <Connection>[]),
      ),
      mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
    ],
  );
  addTearDown(c.dispose);
  final GoRouter router = c.read(routerProvider);
  // Only where the router lands is checked, not what the screen shows.
  router.go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return router.routerDelegate.currentConfiguration.uri.toString();
}

void main() {
  for (final location in [
    Routes.homeAlerts('h'),
    Routes.homeAlertEdit('h', 'a1'),
    Routes.homeAlertsFor('h', 'leak', '0x01'),
    Routes.homeAlertFor('h', 'leak', '0x01'),
  ]) {
    testWidgets('$location opens the home instead on an iPhone', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        expect(await _land(tester, location), Routes.settingsHome('h'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('an Alerts link opens Alerts on Android', (tester) async {
    expect(await _land(tester, Routes.homeAlerts('h')), Routes.homeAlerts('h'));
    await tester.pumpWidget(const SizedBox());
    // The Alerts screen's own timers end.
    await tester.pump(const Duration(seconds: 30));
  });
}
