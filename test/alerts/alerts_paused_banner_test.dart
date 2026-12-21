import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_paused_banner.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _id = 'home';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        alertsConfigProvider.overrideWith(
          (ref, _) => Stream.value(
            const AlertsConfig(
              connectionId: _id,
              home: 'Home',
              base: 'zigbee2mqtt',
              timeZone: 'UTC',
            ),
          ),
        ),
        // The hub's alerts flow has gone quiet.
        alertsBridgeOnlineProvider.overrideWith(
          (ref, _) => Stream.value(false),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AlertsPausedBanner(connectionId: _id)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a quiet alerts flow shows the banner on Android', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('no banner on an iPhone: it has no pushes', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await _pump(tester);
      expect(find.byType(TextButton), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
