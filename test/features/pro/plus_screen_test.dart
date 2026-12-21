// The Play build's Plus screen, the Settings row, the trial and the sale
// card where Plus is sold (docs/design/pro-subscription.md, "Screens" and
// "Trials"), and that a build without Plus keeps the Pro screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/pro/plus_screen.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_screen.dart';
import 'package:zigdash/features/pro/pro_trial.dart';
import 'package:zigdash/features/settings/screens/settings_screen.dart'
    show privacyPolicyUrl;
import 'package:zigdash/features/pro/sale_card.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/settings_screen.dart'
    show proRowSubtitle, proRowTitle;
import 'package:zigdash/l10n/app_localizations.dart';

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

/// The billing notifier without a channel.
class _Still extends ProBilling {
  @override
  ProStatus build() => ProStatus.locked;
  @override
  Future<String?> refresh() async => 'locked';
}

const _both = PlusOffer(
  month: PlusPlan(price: '€2.99', period: 'P1M', trialDays: 7),
  year: PlusPlan(price: '€24.99', period: 'P1Y', trialDays: 7),
);

Future<List<Uri>> _pump(
  WidgetTester tester, {
  ProStatus status = ProStatus.locked,
  ProKind kind = ProKind.none,
  PlusOffer? offer = _both,
  Future<String?> Function(String plan)? buy,
  bool canBuy = true,
  bool pending = false,
  bool refused = false,
  bool answered = true,
  bool plus = true,
  Widget? home,
  _Sink? sink,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'analytics_consent': true});
  final prefs = await SharedPreferences.getInstance();
  final opened = <Uri>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (sink != null) ...[
          analyticsAvailableProvider.overrideWithValue(true),
          analyticsSinkProvider.overrideWithValue(sink),
        ],
        proPlusBuildProvider.overrideWithValue(plus),
        proStatusProvider.overrideWithValue(status),
        proKindProvider.overrideWith((ref) => kind),
        plusOfferProvider.overrideWith((ref) async => offer),
        plusPurchaseProvider.overrideWithValue(
          canBuy ? (buy ?? (_) async => 'cancelled') : null,
        ),
        proPurchaseProvider.overrideWithValue(null),
        proPriceProvider.overrideWith((ref) async => null),
        proOfferProvider.overrideWith((ref) async => null),
        proBillingProvider.overrideWith(_Still.new),
        proPendingProvider.overrideWith((ref) => pending),
        proPlayRefusedProvider.overrideWith((ref) => refused),
        proSoldBuildProvider.overrideWithValue(true),
        proAnsweredProvider.overrideWith((ref) => answered),
        proRemoteLineProvider.overrideWithValue(true),
        proPeopleLineProvider.overrideWithValue(true),
        proTrialOfferedProvider.overrideWithValue(true),
        proTrialStoreProvider.overrideWithValue(
          ProTrialStore(read: () async => null, write: (_) async {}),
        ),
        plusLinkOpenerProvider.overrideWithValue((uri) async => opened.add(uri)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home ?? const PlusScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return opened;
}

void main() {
  group('the Plus screen', () {
    testWidgets('nothing held: two buttons with price and period, the free '
        'trial, renews until you cancel, and the way to Google Play', (
      tester,
    ) async {
      final bought = <String>[];
      final opened = await _pump(
        tester,
        buy: (plan) async {
          bought.add(plan);
          return 'cancelled';
        },
      );
      expect(find.text('ZigDash Plus'), findsOneWidget);
      expect(find.text('7 days free, then €2.99 a month'), findsOneWidget);
      expect(find.text('7 days free, then €24.99 a year'), findsOneWidget);
      expect(find.text('Renews until you cancel.'), findsOneWidget);
      expect(
        find.text('After a change in Google Play, open ZigDash once.'),
        findsOneWidget,
      );
      // Nothing of the one-time Pro.
      expect(find.byKey(const Key('pro-buy')), findsNothing);
      expect(find.byKey(const Key('pro-restore')), findsNothing);
      expect(find.textContaining('One payment'), findsNothing);
      expect(find.textContaining('no monthly fee'), findsNothing);

      await tester.tap(find.byKey(const Key('plus-buy-month')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('plus-buy-year')));
      await tester.pump();
      expect(bought, ['month', 'year']);

      await tester.tap(find.byKey(const Key('plus-manage')));
      expect(opened.single.toString(), plusManageUrl);
      expect(
        plusManageUrl,
        'https://play.google.com/store/account/subscriptions'
        '?sku=zigdash_plus&package=com.giladtamam.zigdash',
      );
    });

    testWidgets('what you get: remote control and Chat, with a chat icon; '
        'People is not named (people-prepared-hubs.md)', (tester) async {
      await _pump(tester);
      final chat = find.text('Chat');
      expect(chat, findsOneWidget);
      final line = find.ancestor(of: chat, matching: find.byType(Row)).first;
      expect(
        find.descendant(
          of: line,
          matching: find.byIcon(Icons.chat_bubble_outline),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.group_outlined), findsNothing);
      expect(find.textContaining('People'), findsNothing);
    });

    testWidgets('in no language does the Plus screen or the Settings row '
        'name People', (tester) async {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = await AppLocalizations.delegate.load(locale);
        final en = await AppLocalizations.delegate.load(const Locale('en'));
        expect(l10n.plusGetChat, isNotEmpty, reason: '$locale');
        expect(l10n.peopleNotOffered, contains('People'), reason: '$locale');
        if (locale.languageCode != 'en') {
          expect(
            l10n.peopleNotOffered,
            isNot(en.peopleNotOffered),
            reason: '$locale',
          );
          expect(l10n.plusAbout, isNot(en.plusAbout), reason: '$locale');
        }
        // "A, B and more": the old line had one more part.
        expect(
          l10n.plusAbout.split(',').length,
          2,
          reason: '$locale: ${l10n.plusAbout}',
        );
      }
    });

    testWidgets('an account past its trial sees the plain prices', (
      tester,
    ) async {
      await _pump(
        tester,
        offer: const PlusOffer(
          month: PlusPlan(price: '€2.99', period: 'P1M'),
          year: PlusPlan(price: '€24.99', period: 'P1Y'),
        ),
      );
      expect(find.text('€2.99 a month'), findsOneWidget);
      expect(find.text('€24.99 a year'), findsOneWidget);
      expect(find.textContaining('days free'), findsNothing);
    });

    testWidgets('a plan Play does not list has no button', (tester) async {
      await _pump(
        tester,
        offer: const PlusOffer(month: PlusPlan(price: '€2.99', period: 'P1M')),
      );
      expect(find.byKey(const Key('plus-buy-month')), findsOneWidget);
      expect(find.byKey(const Key('plus-buy-year')), findsNothing);
    });

    testWidgets('an owner: "You have everything, for good." and no buttons', (
      tester,
    ) async {
      await _pump(
        tester,
        status: ProStatus.unlocked,
        kind: ProKind.owner,
        canBuy: false,
      );
      expect(find.text('You have everything, for good.'), findsOneWidget);
      // An owner keeps seeing "Pro".
      expect(find.text('ZigDash Pro'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byKey(const Key('plus-manage')), findsNothing);
      expect(find.textContaining('a month'), findsNothing);
    });

    testWidgets('a subscriber: Plus is on, and Manage in Google Play', (
      tester,
    ) async {
      final opened = await _pump(
        tester,
        status: ProStatus.unlocked,
        kind: ProKind.plus,
        canBuy: false,
      );
      expect(find.text('ZigDash Plus is on.'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      await tester.tap(find.byKey(const Key('plus-manage')));
      expect(opened, hasLength(1));
      expect(find.byKey(const Key('plus-after-change')), findsOneWidget);
    });

    testWidgets('terms of use and privacy links open their pages', (
      tester,
    ) async {
      final opened = await _pump(tester);
      await tester.ensureVisible(find.byKey(const Key('plus-terms')));
      await tester.tap(find.byKey(const Key('plus-terms')));
      await tester.ensureVisible(find.byKey(const Key('plus-privacy')));
      await tester.tap(find.byKey(const Key('plus-privacy')));
      expect(opened, [Uri.parse(plusTermsUrl), privacyPolicyUrl]);
    });

    testWidgets('open for this run, plan unknown: on, and nothing to tap', (
      tester,
    ) async {
      await _pump(tester, status: ProStatus.unlocked, canBuy: false);
      expect(find.text('ZigDash Plus is on.'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byKey(const Key('plus-manage')), findsNothing);
    });

    testWidgets('a waiting payment: only that', (tester) async {
      await _pump(tester, pending: true, canBuy: false);
      expect(find.byKey(const Key('plus-pending')), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('Play cannot sell here: one line and Try again', (
      tester,
    ) async {
      await _pump(tester, status: ProStatus.unavailable, refused: true);
      expect(
        find.text("Google Play can't sell Plus on this phone right now."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plus-try-again')), findsOneWidget);
      expect(find.byKey(const Key('plus-buy-month')), findsNothing);
    });

    testWidgets('before Play answered: a spinner, no line', (tester) async {
      await _pump(tester, status: ProStatus.unavailable, answered: false);
      expect(find.byKey(const Key('plus-waiting')), findsOneWidget);
      expect(find.byKey(const Key('plus-unavailable')), findsNothing);
    });

    testWidgets('no offer from Play: Try again, never a button without a '
        'price', (tester) async {
      await _pump(tester, offer: null);
      expect(find.byKey(const Key('plus-try-again')), findsOneWidget);
      expect(find.byKey(const Key('plus-buy-month')), findsNothing);
    });

    testWidgets('a purchase Play could not make says so', (tester) async {
      await _pump(tester, buy: (_) async => 'unavailable');
      await tester.tap(find.byKey(const Key('plus-buy-month')));
      await tester.pump();
      expect(
        find.text("Google Play can't sell Plus on this phone right now."),
        findsOneWidget,
      );
    });

    testWidgets('screen_shown says owner for an owner', (tester) async {
      final sink = _Sink();
      await _pump(
        tester,
        status: ProStatus.unlocked,
        kind: ProKind.owner,
        canBuy: false,
        sink: sink,
      );
      expect(
        sink.sent.where((e) => e.contains('screen_shown')).single,
        contains('plan: owner'),
      );
    });

    testWidgets('every language draws the screen with its own texts', (
      tester,
    ) async {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = await AppLocalizations.delegate.load(locale);
        expect(l10n.plusTrialThenMonth(7, '€2.99'), contains('€2.99'));
        expect(l10n.plusTrialThenMonth(7, '€2.99'), contains('7'));
        expect(l10n.plusTrialThenYear(7, '€24.99'), contains('€24.99'));
        expect(l10n.plusMonthPrice('€2.99'), contains('€2.99'));
        expect(l10n.plusYearPrice('€24.99'), contains('€24.99'));
        expect(l10n.plusEnded('1.2.2027'), contains('1.2.2027'));
        for (final text in [
          l10n.plusOwner,
          l10n.plusRenews,
          l10n.plusManage,
          l10n.plusAfterChange,
          l10n.plusGet,
          l10n.plusPaymentFailed,
          l10n.plusFixInPlay,
          l10n.peoplePlanEnded,
          l10n.plusTrialKeep,
        ]) {
          expect(text, isNotEmpty, reason: '$locale');
        }
        // "Plus" and "Google Play" are names: never translated away.
        expect(l10n.plusManage, contains('Google Play'));
        expect(l10n.plusGet, contains('Plus'));
      }
    });
  });

  group('openPro', () {
    Widget door() => Builder(
      builder: (context) => TextButton(
        onPressed: () => openPro(context, from: ProFrom.settings),
        child: const Text('open'),
      ),
    );

    testWidgets('leads to the Plus screen where Plus is sold', (tester) async {
      await _pump(tester, home: door());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(PlusScreen), findsOneWidget);
      expect(find.byType(ProScreen), findsNothing);
    });

    testWidgets('and to the Pro screen everywhere else (App Store)', (
      tester,
    ) async {
      await _pump(tester, plus: false, home: door());
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ProScreen), findsOneWidget);
      expect(find.byType(PlusScreen), findsNothing);
      // Today's one-time offer, as it was (its own tests, unchanged, pin
      // what it shows: pro_screen_test, pro_appstore_test).
      expect(find.text('ZigDash Pro'), findsOneWidget);
      expect(find.byKey(const Key('plus-buy-month')), findsNothing);
    });
  });

  group('the Settings row', () {
    Future<(String, String)> row(
      WidgetTester tester, {
      required bool plus,
      required ProStatus status,
      ProKind kind = ProKind.none,
    }) async {
      late (String, String) got;
      await _pump(
        tester,
        plus: plus,
        status: status,
        kind: kind,
        home: Consumer(
          builder: (context, ref, _) {
            final l10n = AppLocalizations.of(context);
            got = (proRowTitle(ref, l10n), proRowSubtitle(ref, l10n));
            return const SizedBox();
          },
        ),
      );
      return got;
    }

    testWidgets('says Plus in the Play build', (tester) async {
      final (title, sub) = await row(
        tester,
        plus: true,
        status: ProStatus.locked,
      );
      expect(title, 'ZigDash Plus');
      // People is not sold with Plus (people-prepared-hubs.md).
      expect(sub, 'Remote control, longer history and more');
    });

    testWidgets('says Plus is on for a subscriber', (tester) async {
      final (title, sub) = await row(
        tester,
        plus: true,
        status: ProStatus.unlocked,
        kind: ProKind.plus,
      );
      expect(title, 'ZigDash Plus');
      expect(sub, 'ZigDash Plus is on.');
    });

    testWidgets('says Pro for an owner', (tester) async {
      final (title, sub) = await row(
        tester,
        plus: true,
        status: ProStatus.unlocked,
        kind: ProKind.owner,
      );
      expect(title, 'ZigDash Pro');
      expect(sub, 'You have everything, for good.');
    });

    testWidgets('is unchanged where Plus is not sold', (tester) async {
      final (title, sub) = await row(
        tester,
        plus: false,
        status: ProStatus.locked,
      );
      expect(title, 'ZigDash Pro');
      expect(sub, startsWith('Unlimited automations'));
      final (_, owned) = await row(
        tester,
        plus: false,
        status: ProStatus.unlocked,
      );
      expect(owned, startsWith('Unlocked.'));
    });
  });

  group('the local trial where Plus is sold', () {
    Future<(ProviderContainer, List<String?>)> rig({
      String? stored,
      required bool plus,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      final file = <String?>[stored];
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(p),
          proPlusBuildProvider.overrideWithValue(plus),
          proTrialOfferedProvider.overrideWithValue(true),
          proStatusProvider.overrideWithValue(ProStatus.locked),
          proTrialNowProvider.overrideWithValue(() => DateTime(2026, 12, 21)),
          proTrialInstallWeekProvider.overrideWith((_) async => '2026-W51'),
          proTrialStoreProvider.overrideWithValue(
            ProTrialStore(
              read: () async => file.last,
              write: (s) async => file.add(s),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.read(proTrialProvider);
      await Future<void>.delayed(Duration.zero);
      return (c, file);
    }

    test('may start only where Plus is not sold', () {
      expect(proTrialStartsFor(offered: true, plus: false), isTrue);
      expect(proTrialStartsFor(offered: true, plus: true), isFalse);
      expect(proTrialStartsFor(offered: false, plus: false), isFalse);
    });

    test('is never started: not by Turn on History, not by the recorder, '
        'not by the offer', () async {
      final (c, file) = await rig(plus: true);
      final trial = c.read(proTrialProvider.notifier);
      await trial.markOwnAction(ProTrialFrom.card);
      await trial.recorderOnline(ConnectionTransport.mqtt);
      await trial.startFromOffer(ConnectionTransport.mqtt);
      expect(c.read(proTrialProvider).start, isNull);
      expect(c.read(proTrialProvider).pendingFrom, isNull);
      expect(file, [null]);
      expect(c.read(proAccessProvider), isFalse);
    });

    test('a pending "Turn on History" from before Plus starts nothing',
        () async {
      final (c, _) = await rig(
        plus: true,
        stored: const ProTrial(pendingFrom: ProTrialFrom.card).toJson(),
      );
      await c
          .read(proTrialProvider.notifier)
          .recorderOnline(ConnectionTransport.mqtt);
      expect(c.read(proTrialProvider).start, isNull);
    });

    test('one already running ends as promised', () async {
      final start = DateTime(2026, 12, 15);
      final (c, _) = await rig(
        plus: true,
        stored: ProTrial(start: start, seenMax: start).toJson(),
      );
      expect(c.read(proAccessProvider), isTrue);
      expect(
        c.read(proTrialProvider).end,
        start.add(const Duration(days: 14)),
      );
    });

    test('still starts where Plus is not sold', () async {
      final (c, _) = await rig(plus: false);
      await c
          .read(proTrialProvider.notifier)
          .startFromOffer(ConnectionTransport.mqtt);
      expect(c.read(proTrialProvider).start, isNotNull);
    });
  });

  group('the sale card', () {
    test('is off where Plus is sold, before anything else is read', () {
      final c = ProviderContainer(
        overrides: [proPlusBuildProvider.overrideWithValue(true)],
      );
      addTearDown(c.dispose);
      c.listen(saleCardLineProvider('c1'), (_, _) {});
      expect(c.read(saleCardLineProvider('c1')), isNull);
    });
  });
}
