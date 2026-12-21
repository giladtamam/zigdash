import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/alerts/alerts_screen.dart';
import 'package:zigdash/alerts/alerts_service.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import '../stored_home.dart';

/// Follows the broker's copy as [follow] says.
class _Service extends AlertsService {
  _Service(AppDatabase db, SharedPreferences prefs, this.follow)
    : super(db, prefs, (_) async => null);

  final Future<StreamSubscription<Object?>?> Function() follow;

  @override
  Future<StreamSubscription<Object?>?> followRetained(String connectionId) =>
      follow();
}

Future<void> _pump(
  WidgetTester tester,
  Future<StreamSubscription<Object?>?> Function() follow,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storedHome(),
        alertsServiceProvider.overrideWithValue(_Service(db, prefs, follow)),
        alertsConfigProvider.overrideWith((ref, id) => Stream.value(null)),
        alertsBridgeOnlineProvider.overrideWith(
          (ref, id) => Stream.value(true),
        ),
        recentAlertsProvider.overrideWith(
          (ref, id) => Stream.value(const <AlertEvent>[]),
        ),
        pushAvailabilityProvider.overrideWith(
          (ref) async => PushAvailability.push,
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AlertsScreen(connectionId: 'c1'),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

bool _setUpEnabled(WidgetTester tester) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Set up alerts on the hub'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    )
    .enabled;

void main() {
  testWidgets("Set up waits 3 s for the broker's copy before it starts a "
      'new config', (tester) async {
    final copies = StreamController<Object?>();
    addTearDown(copies.close);
    await _pump(tester, () async => copies.stream.listen((_) {}));
    expect(_setUpEnabled(tester), isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(_setUpEnabled(tester), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(_setUpEnabled(tester), isTrue);
  });

  testWidgets('no connection to follow: Set up at once', (tester) async {
    await _pump(tester, () async => null);
    expect(_setUpEnabled(tester), isTrue);
  });

  testWidgets("following fails (no such Home): Set up isn't stuck", (
    tester,
  ) async {
    await _pump(
      tester,
      () => Future.error(StateError('Connection c1 not found')),
    );
    expect(_setUpEnabled(tester), isTrue);
  });
}
