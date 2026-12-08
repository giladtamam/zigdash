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
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart' show deviceTilesProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_page.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

const _ieee = '0x00124b0012345678';

/// A gate's page through the real router (the gate release): a full screen
/// above the home's bottom bar.
void main() {
  testWidgets('/connections/:id/gates/:ieee opens the gate page on the root '
      'navigator', (tester) async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    final prefs = await SharedPreferences.getInstance();
    final gates = HomeGates()
      ..apply(
        GateTopics.gate(_ieee),
        '{"v":1,"rev":1,"ieee":"$_ieee","name":"Front gate",'
        '"input":"step","kind":"relay"}',
      );
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectionsStreamProvider.overrideWith(
          (ref) => Stream<List<Connection>>.value(const <Connection>[]),
        ),
        // No broker: the Engine is still being checked.
        mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
        homeBaseTopicProvider.overrideWith((ref, _) => null),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.value(const <Z2mDevice>[]),
        ),
        dashboardsForConnectionProvider.overrideWith(
          (ref, _) => Stream.value(const <Dashboard>[]),
        ),
        // No dashboard tile for the gate: the page titles it by the hub's name
        // (it waits for the tiles first, 3.10.1).
        deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
        homeGatesProvider.overrideWith(
          (ref, _) => Stream.value(HomeGatesView(gates, const {})),
        ),
        homeGateGuardProvider.overrideWith(
          (ref, _) async => HomeGateGuard.fixed(gates),
        ),
        engineViewProvider.overrideWith(
          (ref, _) =>
              Stream.value(const EngineView(phase: HubEnginePhase.checking)),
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

    c.read(routerProvider).go(Routes.homeGate('c1', _ieee));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final page = tester.widget<GatePage>(find.byType(GatePage));
    expect(page.connectionId, 'c1');
    expect(page.ieee, _ieee);
    expect(find.text('Front gate'), findsOneWidget);
    expect(find.text('Checking…'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
