import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'package:zigdash/features/pro/plus_screen.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/plan_keeper.dart';
import 'package:zigdash/remote/plan_payment_card.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart' show planTokenHash, remoteHomeProvider;

final _t0 = DateTime(2026, 12, 20, 12);

FounderStatus _home({String? kind = 'plus', bool issue = true, bool ended = false, bool deleted = false}) =>
    FounderStatus(
        kind: kind,
        expiresAt: DateTime(2027, 1, 20),
        paymentIssue: issue,
        ended: ended,
        deleted: deleted,
        fetchedAt: _t0);

class _Keeper implements PlanKeeper {
  int runs = 0;
  final spoke = <bool>[];

  @override
  Future<Map<String, PlanKept>> run({bool playSpoke = false}) async {
    runs++;
    spoke.add(playSpoke);
    return const {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final card = find.byKey(const Key('plan-payment-card'));

  Future<List<Uri>> show(
    WidgetTester tester, {
    bool plusBuild = true,
    ProKind kind = ProKind.plus,
    bool mine = true,
    FounderStatus? status,
    bool none = false,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      if (mine) 'remote_plan_sent::c1': planTokenHash('sub-token'),
    });
    final opened = <Uri>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        proPlusBuildProvider.overrideWithValue(plusBuild),
        proKindProvider.overrideWith((ref) => kind),
        founderStatusProvider.overrideWith((ref, _) async => none ? null : status ?? _home()),
        plusLinkOpenerProvider.overrideWithValue((uri) async => opened.add(uri)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: PlanPaymentCard(connectionId: 'c1')),
      ),
    ));
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets("the Home answers payment_issue: the line, and one button to Google Play's subscriptions",
      (tester) async {
    final opened = await show(tester);
    expect(card, findsOneWidget);
    expect(find.text("Your payment didn't go through."), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byType(FilledButton)), findsOneWidget);
    await tester.tap(find.text('Fix it in Google Play'));
    await tester.pump();
    expect(opened, [Uri.parse(plusManageUrl)]);
    expect(plusManageUrl,
        'https://play.google.com/store/account/subscriptions?sku=zigdash_plus&package=com.giladtamam.zigdash');
  });

  testWidgets('the tap forgets the waits, so the Home is looked at on the way back', (tester) async {
    SharedPreferences.setMockInitialValues({
      planCheckedKey('c1'): _t0.millisecondsSinceEpoch,
      planRetriesKey('c1'): 5,
    });
    final prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({'remote_plan_sent::c1': planTokenHash('sub-token')});
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        proPlusBuildProvider.overrideWithValue(true),
        proKindProvider.overrideWith((ref) => ProKind.plus),
        founderStatusProvider.overrideWith((ref, _) async => _home()),
        plusLinkOpenerProvider.overrideWithValue((uri) async {}),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: PlanPaymentCard(connectionId: 'c1')),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix it in Google Play'));
    await tester.pump();
    expect(prefs.getInt(planCheckedKey('c1')), isNull);
    expect(prefs.getInt(planRetriesKey('c1')), isNull);
  });

  testWidgets('a plus Home that is paid: nothing', (tester) async {
    await show(tester, status: _home(issue: false));
    expect(card, findsNothing);
  });

  testWidgets('an ended or deleted Home: the ended screens speak, not this card', (tester) async {
    await show(tester, status: _home(ended: true));
    expect(card, findsNothing);
    await show(tester, status: _home(deleted: true));
    expect(card, findsNothing);
  });

  testWidgets('a phone that joined by QR code has nothing to fix: nothing', (tester) async {
    await show(tester, mine: false);
    expect(card, findsNothing);
  });

  testWidgets('an owner of Pro is never told to pay', (tester) async {
    await show(tester, kind: ProKind.owner);
    expect(card, findsNothing);
  });

  testWidgets("a Home of Pro, a founder's Home or no remote at all: nothing", (tester) async {
    await show(tester, status: _home(kind: null));
    expect(card, findsNothing);
    await show(tester, status: _home(kind: 'founder'));
    expect(card, findsNothing);
    await show(tester, none: true);
    expect(card, findsNothing);
  });

  testWidgets('outside the Play build: nothing, whatever the Home says', (tester) async {
    await show(tester, plusBuild: false);
    expect(card, findsNothing);
  });

  testWidgets('remote control set up in this session: the card shows without a restart', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final c = ProviderContainer(overrides: [
      proPlusBuildProvider.overrideWithValue(true),
      proKindProvider.overrideWith((ref) => ProKind.plus),
      founderNowProvider.overrideWithValue(() => _t0),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: PlanPaymentCard(connectionId: 'c1')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    // What setting up does: the login, the Home's status and the token's
    // hash are kept, then the Remote screen reads the login again.
    final store = c.read(remoteHomeStoreProvider);
    await tester.runAsync(() async {
      await store.write(
          'c1',
          RemoteHome(
              homeId: 'h0me1d', url: 'wss://relay.example/mqtt', username: 'phone-h0me1d-ff', password: 'pw', key: Uint8List(32)));
      await store.writeFounder('c1', _home());
      await store.writePlanSent('c1', planTokenHash('sub-token'));
    });
    c.invalidate(remoteHomeProvider('c1'));
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    // Turned off again: gone, in the same session too.
    await tester.runAsync(() async {
      await store.delete('c1');
      await store.deletePlanSent('c1');
    });
    c.invalidate(remoteHomeProvider('c1'));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  test('what shows it, as a rule', () {
    expect(planPaymentShows(_home()), isTrue);
    expect(planPaymentShows(null), isFalse);
    expect(planPaymentShows(_home(issue: false)), isFalse);
    expect(planPaymentShows(_home(ended: true)), isFalse);
    expect(planPaymentShows(_home(kind: 'founder')), isFalse);
    // Kept across a restart with the Home's status.
    expect(planPaymentShows(FounderStatus.fromJson(jsonDecode(jsonEncode(_home().toJson())))), isTrue);
  });

  group('the keeper runs by itself', () {
    Future<(_Keeper, ProviderContainer)> start(WidgetTester tester, {required bool plusBuild, ProKind kind = ProKind.none}) async {
      final keeper = _Keeper();
      final c = ProviderContainer(overrides: [
        proPlusBuildProvider.overrideWithValue(plusBuild),
        proKindProvider.overrideWith((ref) => kind),
        proStatusProvider.overrideWithValue(ProStatus.locked),
        planKeeperProvider.overrideWithValue(keeper),
      ]);
      addTearDown(c.dispose);
      final sub = c.listen(planKeeperRunnerProvider, (_, _) {});
      addTearDown(sub.close);
      await tester.pump();
      return (keeper, c);
    }

    testWidgets('at the start, at every resume, and when Play says this phone holds Plus', (tester) async {
      final (keeper, c) = await start(tester, plusBuild: true);
      expect(keeper.runs, 1);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
      expect(keeper.runs, 2);
      c.read(proKindProvider.notifier).state = ProKind.plus;
      await tester.pump();
      expect(keeper.runs, 3);
      // An owner's answer starts nothing.
      c.read(proKindProvider.notifier).state = ProKind.owner;
      await tester.pump();
      expect(keeper.runs, 3);
      // none to plus: Plus came back on this phone (a card fixed after a
      // hold keeps the token), so that pass skips the wait.
      expect(keeper.spoke, [false, false, true]);
    });

    testWidgets('and when Play itself reports a status, though nothing changed here: that pass skips the wait',
        (tester) async {
      final (keeper, c) = await start(tester, plusBuild: true, kind: ProKind.plus);
      expect(keeper.spoke, [false]);
      c.read(proPlayWordProvider.notifier).state++;
      await tester.pump();
      expect(keeper.spoke, [false, true]);
    });

    testWidgets('outside the Play build nothing runs, ever', (tester) async {
      final (keeper, _) = await start(tester, plusBuild: false);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
      expect(keeper.runs, 0);
    });
  });
}
