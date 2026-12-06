import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/hub_backup/hub_backup.dart';
import 'package:zigdash/features/hub_backup/hub_backup_providers.dart';
import 'package:zigdash/features/hub_backup/hub_backup_screen.dart';
import 'package:zigdash/features/hub_backup/hub_restore.dart';
import 'package:zigdash/l10n/app_localizations.dart';

/// Answers at once (before the progress dialog's first frame), or throws.
class _Restorer extends HubRestoreRunner {
  _Restorer(super.ref, {this.fail = false});
  final bool fail;
  static var runs = 0;

  /// When set, the restore waits for it (the dialog is on screen meanwhile).
  static Completer<void>? wait;

  @override
  Future<(HubRestoreBlocked?, HubRestoreOutcome?)> run(
    String connectionId,
    HubBackupEntry entry, {
    void Function(HubRestoreStage stage)? onStage,
  }) async {
    runs++;
    onStage?.call(HubRestoreStage.values.first);
    await wait?.future;
    if (fail) throw StateError('boom');
    return (HubRestoreBlocked.offline, null);
  }
}

class _Backer extends HubBackupRunner {
  _Backer(super.ref);
  @override
  Future<HubBackupOutcome> run(
    String connectionId, {
    required bool auto,
    int? attempt,
    DateTime? now,
    int? generation,
  }) async => throw StateError('boom');
}

void main() {
  final entry = HubBackupEntry(
    at: DateTime.utc(2026, 12, 1, 8),
    file: File('/nonexistent/20261201T080000Z.zdbk'),
  );

  Future<void> pump(WidgetTester tester, {bool fail = false}) async {
    _Restorer.runs = 0;
    _Restorer.wait = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hubBackupsProvider.overrideWith((ref, _) async => [entry]),
          hubRestoreRunnerProvider.overrideWith(
            (ref) => _Restorer(ref, fail: fail),
          ),
          hubBackupRunnerProvider.overrideWith(_Backer.new),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: HubBackupScreen(connectionId: 'home-a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> restore(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.settings_backup_restore));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-restore-go')));
    await tester.pumpAndSettle();
  }

  testWidgets('a restore that answers at once closes its dialog cleanly', (
    tester,
  ) async {
    await pump(tester);
    await restore(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('hub-restore-result')), findsOneWidget);
    expect(_Restorer.runs, 1);
    // Not stuck busy: a second restore can start.
    await restore(tester);
    expect(_Restorer.runs, 2);
  });

  testWidgets('a restore that throws still closes its dialog', (tester) async {
    await pump(tester, fail: true);
    await restore(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('hub-restore-result')), findsOneWidget);
  });

  testWidgets('a backup that throws ends busy, with a result', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('hub-backup-now')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hub-backup-result')), findsOneWidget);
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('hub-backup-now')),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('a slow restore closes only its own dialog', (tester) async {
    await pump(tester);
    _Restorer.wait = Completer<void>();
    await tester.tap(find.byIcon(Icons.settings_backup_restore));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-restore-go')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    // A screen pushed over the dialog meanwhile (a shortcut).
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('on top')),
    )));
    await tester.pump(const Duration(milliseconds: 400));
    _Restorer.wait!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('on top'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('hub-restore-result')), findsOneWidget);
  });
}
