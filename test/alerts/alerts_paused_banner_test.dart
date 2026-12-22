import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alerts_config.dart';
import 'package:zigdash/alerts/alerts_paused_banner.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _id = 'home';

EngineView _engine(HubEnginePhase phase, String runner) => EngineView(
  phase: phase,
  connected: true,
  report: EngineReport(
    version: '3.21.0',
    runningOn: 'hub',
    rulesLoaded: 0,
    rulesUnknown: const [],
    stoppedSelf: false,
    at: DateTime(2026, 12, 22),
    alerts: 2,
    alertsRunner: runner,
  ),
);

/// Returns how many times the Home's alerts config was asked for. Default:
/// the Engine that runs the alerts has gone quiet past its grace.
Future<int> _pump(
  WidgetTester tester, {
  EngineView? engine,
  Stream<EngineView>? engines,
}) async {
  var builds = 0;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        alertsConfigProvider.overrideWith((ref, _) {
          builds++;
          return Stream.value(
            const AlertsConfig(
              connectionId: _id,
              home: 'Home',
              base: 'zigbee2mqtt',
              timeZone: 'UTC',
            ),
          );
        }),
        // The hub's alerts flow has gone quiet.
        alertsBridgeOnlineProvider.overrideWith(
          (ref, _) => Stream.value(false),
        ),
        engineViewProvider.overrideWith(
          (ref, _) =>
              engines ??
              Stream.value(engine ?? _engine(HubEnginePhase.paused, 'engine')),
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
  return builds;
}

void main() {
  testWidgets('a quiet alerts flow shows the banner on Android', (
    tester,
  ) async {
    expect(await _pump(tester), 1);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets(
    'no banner while the Engine restarts (offline, report "starting")',
    (tester) async {
      await _pump(tester, engine: _engine(HubEnginePhase.running, 'starting'));
      // Past the heartbeat's own grace too: the Engine's word decides.
      await tester.pump(const Duration(seconds: 91));
      expect(find.byType(TextButton), findsNothing);
    },
  );

  testWidgets('no banner on an iPhone: it has no pushes', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(await _pump(tester), 0, reason: 'iPhone opens no alert stream');
      expect(find.byType(TextButton), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('dismissed stays dismissed until alerts run again', (
    tester,
  ) async {
    final engines = StreamController<EngineView>();
    addTearDown(engines.close);
    final paused = _engine(HubEnginePhase.paused, 'engine');
    final running = _engine(HubEnginePhase.running, 'engine');
    // Demo: nothing to say (null).
    const unknown = EngineView(phase: HubEnginePhase.demo);
    Future<void> send(EngineView v) async {
      engines.add(v);
      await tester.pumpAndSettle();
    }

    await _pump(tester, engines: engines.stream);
    await send(paused);
    expect(find.byType(TextButton), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(TextButton), findsNothing);
    // Not known for a moment, then paused again: still dismissed.
    await send(unknown);
    await send(paused);
    expect(find.byType(TextButton), findsNothing);
    // Running again, then a new pause: shown again.
    await send(running);
    await send(paused);
    expect(find.byType(TextButton), findsOneWidget);
  });
}
