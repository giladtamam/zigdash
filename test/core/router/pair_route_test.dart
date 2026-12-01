import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/pairing_screen.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// Add device's address through the real router (3.9,
/// add-menu-device-pages.md §3): a full screen above the home's bottom bar,
/// with the dashboard from `?dashboard=`.
void main() {
  testWidgets('/connections/:id/pair opens the pairing screen on the root '
      'navigator', (tester) async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectionsStreamProvider.overrideWith(
          (ref) => Stream<List<Connection>>.value(const <Connection>[]),
        ),
        // No broker: the screen waits on Connecting…
        mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
        homeBaseTopicProvider.overrideWith((ref, _) => null),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.value(const <Z2mDevice>[]),
        ),
        linkedIeeesProvider.overrideWith((ref, _) => Stream.value(const {})),
        dashboardsForConnectionProvider.overrideWith(
          (ref, _) => Stream.value(const <Dashboard>[]),
        ),
      ],
    );
    addTearDown(c.dispose);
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
    await tester.pump();

    c.read(routerProvider).go(Routes.homePair('c1', dashboardId: 'd1'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final screen = tester.widget<PairingScreen>(find.byType(PairingScreen));
    expect(screen.connectionId, 'c1');
    expect(screen.dashboardId, 'd1');
    expect(find.text('Add device'), findsOneWidget);
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
