import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

/// Play's answer to Restore purchase, without a channel.
class _Restoring extends ProBilling {
  _Restoring(this.answer);
  final String? answer;
  @override
  ProStatus build() => ProStatus.locked;
  static void Function()? asked;
  @override
  Future<String?> refresh() async {
    asked?.call();
    return answer;
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required ProStatus status,
  Future<String?> Function()? buy,
  String? price,
  String? restoreAnswer,
  bool pending = false,
  bool buying = false,
  bool refused = false,
  bool soldBuild = false,
  bool answered = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        proStatusProvider.overrideWithValue(status),
        proPurchaseProvider.overrideWithValue(buy),
        proPriceProvider.overrideWith((ref) async => price),
        proBillingProvider.overrideWith(() => _Restoring(restoreAnswer)),
        proPendingProvider.overrideWith((ref) => pending),
        proBuyingProvider.overrideWith((ref) => buying),
        proPlayRefusedProvider.overrideWith((ref) => refused),
        proSoldBuildProvider.overrideWithValue(soldBuild),
        proAnsweredProvider.overrideWith((ref) => answered),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProScreen(),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  // A reinstall or a new phone: Restore purchase asks Play again and says
  // what it found.
  for (final (answer, says) in [
    ('unlocked', 'Pro is unlocked on this phone.'),
    ('unlocked_unacked', 'Pro is unlocked on this phone.'),
    ('pending', 'Your payment is waiting in Google Play.'),
    ('locked', 'Google Play has no Pro purchase for this Google account.'),
    ('unavailable', "Google Play can't sell Pro on this phone right now."),
    ('error', "Couldn't reach Google Play. Try again in a moment."),
  ]) {
    testWidgets('Restore purchase: $answer', (tester) async {
      await _pump(
        tester,
        status: ProStatus.locked,
        buy: () async => null,
        price: '€7.99',
        restoreAnswer: answer,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('pro-restore')),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      tester
          .widget<TextButton>(find.byKey(const Key('pro-restore')))
          .onPressed!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining(says), findsOneWidget);
    });
  }

  // 2.9.6: Unlock used to open Play's sheet straight away; now Pro says
  // what it adds, what stays free, and why it exists, first.
  testWidgets('says what Pro adds and what stays free, with Play\'s price', (
    tester,
  ) async {
    var bought = 0;
    await _pump(
      tester,
      status: ProStatus.locked,
      buy: () async {
        bought++;
        return null;
      },
      price: '€7.99',
    );
    expect(find.textContaining('open source'), findsOneWidget);
    expect(
      find.text('History for 7 and 30 days, not just today'),
      findsOneWidget,
    );
    expect(find.text('Free forever'), findsOneWidget);
    await tester.tap(find.text('Get Pro · €7.99'));
    expect(bought, 1);
  });

  testWidgets('no price from Play: the button still works', (tester) async {
    await _pump(tester, status: ProStatus.locked, buy: () async => null);
    expect(find.text('Get Pro'), findsOneWidget);
  });

  testWidgets('bought: thanks, and nothing to buy', (tester) async {
    await _pump(tester, status: ProStatus.unlocked);
    expect(
      find.text('Unlocked. Thank you for supporting ZigDash.'),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
  });

  // pro-billing-fixes.md §1: a payment waiting in Play shows only that.
  testWidgets('pending: the pending line only', (tester) async {
    await _pump(
      tester,
      status: ProStatus.locked,
      buy: () async => null,
      price: '€7.99',
      pending: true,
    );
    expect(find.byKey(const Key('pro-pending')), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byKey(const Key('pro-restore')), findsNothing);
    expect(find.textContaining('once'), findsNothing);
  });

  // §7: one line and one button where Play can't sell or didn't answer.
  for (final (refused, says) in [
    (true, "Google Play can't sell Pro on this phone right now."),
    (false, "Couldn't reach Google Play."),
  ]) {
    testWidgets('unavailable (refused: $refused): one line, one button', (
      tester,
    ) async {
      await _pump(tester, status: ProStatus.unavailable, refused: refused);
      expect(find.text(says), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byKey(const Key('pro-restore')), findsNothing);
    });
  }

  testWidgets('before Play\'s first answer: only a spinner', (tester) async {
    await _pump(tester, status: ProStatus.unavailable, soldBuild: true);
    expect(find.byKey(const Key('pro-waiting')), findsOneWidget);
    expect(find.byKey(const Key('pro-unavailable')), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('Try again asks Play again', (tester) async {
    var asked = 0;
    await _pump(tester, status: ProStatus.unavailable);
    _Restoring.asked = () => asked++;
    await tester.ensureVisible(find.byKey(const Key('pro-try-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro-try-again')));
    await tester.pump();
    expect(asked, 1);
    _Restoring.asked = null;
  });

  // §5: while a purchase is open, Get Pro shows a spinner.
  testWidgets('buying: a spinner on Get Pro', (tester) async {
    await _pump(tester, status: ProStatus.locked, price: '€7.99', buying: true);
    expect(
      find.descendant(
        of: find.byKey(const Key('pro-buy')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.text('Get Pro · €7.99'), findsNothing);
  });

  for (final (answer, says) in [
    ('unavailable', "Google Play can't sell Pro on this phone right now."),
    ('error', "Couldn't reach Google Play. Try again in a moment."),
  ]) {
    testWidgets('a purchase answering $answer says so', (tester) async {
      await _pump(
        tester,
        status: ProStatus.locked,
        buy: () async => answer,
        price: '€7.99',
      );
      await tester.ensureVisible(find.byKey(const Key('pro-buy')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Pro · €7.99'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(says), findsOneWidget);
    });
  }

  for (final answer in ['cancelled', 'locked', 'busy']) {
    testWidgets('a purchase answering $answer says nothing', (tester) async {
      await _pump(
        tester,
        status: ProStatus.locked,
        buy: () async => answer,
        price: '€7.99',
      );
      await tester.ensureVisible(find.byKey(const Key('pro-buy')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Pro · €7.99'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsNothing);
    });
  }
}
