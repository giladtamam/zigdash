import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:zigdash/alerts/alert_editor_screen.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show homeBaseTopicProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/l10n/app_localizations.dart';

Future<void> _pump(WidgetTester tester, AlertsConfig? config) async {
  final router = GoRouter(
    initialLocation: Routes.homeAlertFor('c1', 'contact', '0x01'),
    routes: [
      GoRoute(
        path: '/settings/home/:id/alerts',
        builder: (_, _) => const Text('Alerts screen'),
        routes: [
          GoRoute(
            path: ':alertId',
            builder: (_, state) => AlertEditorScreen(
              connectionId: state.pathParameters['id']!,
              alertId: state.pathParameters['alertId']!,
              kind: state.uri.queryParameters['kind'],
              ieee: state.uri.queryParameters['ieee'],
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        alertsConfigProvider.overrideWith((ref, id) => Stream.value(config)),
        homeBaseTopicProvider.overrideWith((ref, id) => 'zigbee2mqtt'),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, args) => Stream.value(const <Z2mDevice>[]),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Notify me… on a Home without Alerts opens the Alerts screen, '
      'not an empty editor', (tester) async {
    await _pump(tester, null);
    expect(find.text('Alerts screen'), findsOneWidget);
    expect(find.byType(AlertEditorScreen), findsNothing);
  });

  testWidgets('with Alerts set up, Notify me… opens the editor', (
    tester,
  ) async {
    await _pump(
      tester,
      const AlertsConfig(
        connectionId: 'c1',
        home: 'My Home',
        base: 'zigbee2mqtt',
        timeZone: 'Asia/Jerusalem',
        vapid: VapidKeys(publicKey: 'PUB', privateJwk: {'d': 'D'}),
      ),
    );
    expect(find.byType(AlertEditorScreen), findsOneWidget);
    expect(find.text('Alerts screen'), findsNothing);
  });
}
