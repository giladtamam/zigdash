import 'dart:async';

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

const _config = AlertsConfig(
  connectionId: 'c1',
  home: 'My Home',
  base: 'zigbee2mqtt',
  timeZone: 'Asia/Jerusalem',
  vapid: VapidKeys(publicKey: 'PUB', privateJwk: {'d': 'D'}),
);

/// A device page at /device that pushes the editor, as Notify me… does.
Future<GoRouter> _pump(
  WidgetTester tester,
  Stream<AlertsConfig?> config,
) async {
  final router = GoRouter(
    initialLocation: '/device',
    routes: [
      GoRoute(path: '/device', builder: (_, _) => const Text('Device page')),
      GoRoute(
        path: '/settings/home/:id/alerts/:alertId',
        builder: (_, state) => AlertEditorScreen(
          connectionId: state.pathParameters['id']!,
          alertId: state.pathParameters['alertId']!,
          kind: state.uri.queryParameters['kind'],
          ieee: state.uri.queryParameters['ieee'],
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        alertsConfigProvider.overrideWith((ref, id) => config),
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
  router.push(Routes.homeAlertFor('c1', 'contact', '0x01'));
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('with alerts set up, the editor opens', (tester) async {
    await _pump(tester, Stream.value(_config));
    expect(find.byType(AlertEditorScreen), findsOneWidget);
  });

  testWidgets('a Home without alerts: the editor goes back, never stays '
      'empty', (tester) async {
    final router = await _pump(tester, Stream.value(null));
    expect(find.byType(AlertEditorScreen, skipOffstage: false), findsNothing);
    expect(find.text('Device page'), findsOneWidget);
    expect(router.state.uri.path, '/device');
  });

  testWidgets('alerts turned off on another phone while editing: back, '
      'without an error', (tester) async {
    final config = StreamController<AlertsConfig?>();
    addTearDown(config.close);
    config.add(_config);
    final router = await _pump(tester, config.stream);
    expect(find.byType(AlertEditorScreen), findsOneWidget);
    config.add(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertEditorScreen, skipOffstage: false), findsNothing);
    expect(router.state.uri.path, '/device');
  });
}
