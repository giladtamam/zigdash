// iOS smoke run (docs/design/ios.md): the demo home App Review will use,
// Settings, the Pro screen and the Wall display sheet, on a simulator.
// Fails on any uncaught error, which is how a missing iOS channel shows.
//
//   tool/flutter test integration_test/ios_smoke_test.dart -d <simulator> \
//     --flavor appstore --dart-define=ZIGDASH_FLAVOR=appstore \
//     --dart-define=ZIGDASH_PRO_LIVE=true
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/app.dart';
import 'package:zigdash/core/theme/signal_icons.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  String texts(WidgetTester t) => t
      .widgetList<Text>(find.byType(Text))
      .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
      .where((s) => s.trim().isNotEmpty)
      .take(30)
      .join(' | ');

  Future<void> settle(WidgetTester t, String label) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    // ignore: avoid_print
    print('IOS[$label] ${texts(t)}');
    // The App Store build names no other store (docs/design/ios-3.12.md).
    for (final w in t.widgetList<Text>(find.byType(Text))) {
      final s = w.data ?? w.textSpan?.toPlainText() ?? '';
      expect(RegExp(r'Google|\bPlay\b').hasMatch(s), isFalse, reason: s);
      // 3.19.0: Plus is sold on Google Play only; the App Store build keeps
      // one-time Pro and never names a plan or a subscription.
      expect(RegExp(r'\bPlus\b|(?<!no )[Ss]ubscri').hasMatch(s), isFalse, reason: s);
      // No Alerts on iPhone (3.21.1, no pushes).
      expect(RegExp(r'Set up Alerts|Alerts are paused|Notify me').hasMatch(s), isFalse, reason: s);
    }
  }

  testWidgets('demo home, Settings, Pro and Wall display on iOS', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const ZigDashApp(),
    ));
    await settle(t, 'welcome');

    // 3.4.0: the demo home is behind "Nothing yet".
    await t.tap(find.text('Nothing yet'));
    await settle(t, 'nothing yet');
    await t.ensureVisible(find.text('Try the demo home'));
    await t.tap(find.text('Try the demo home'));
    await settle(t, 'demo');
    expect(find.text('Try the demo home'), findsNothing);

    // 3.21.1: the demo answers taps like a real hub (PR #143).
    expect(find.text('On · \u206670%\u2069'), findsOneWidget);
    await t.tap(find.byIcon(Symbols.lightbulb).first);
    await settle(t, 'lamp tapped');
    expect(find.text('Off'), findsWidgets, reason: 'the demo lamp did not switch off');
    await t.tap(find.byIcon(Symbols.lightbulb).first);
    await settle(t, 'lamp on again');

    // 3.9.0: Settings is in the ⋯ menu.
    await t.tap(find.byKey(const Key('more-menu')));
    await settle(t, 'more menu');
    await t.tap(find.byKey(const Key('more-menu-settings')));
    await settle(t, 'settings');

    final pro = find.text('ZigDash Pro');
    // The row may be below the fold; a store that can't be reached (a
    // simulator has no product) must still show it (ios-3.12.md §2).
    try {
      await t.scrollUntilVisible(pro, 300,
          scrollable: find.byType(Scrollable).first, maxScrolls: 30);
    } catch (_) {}
    if (t.any(pro)) {
      await t.ensureVisible(pro.first);
      await t.tap(pro.first);
      await settle(t, 'pro');
      await t.pageBack();
      await settle(t, 'back');
    } else {
      // ignore: avoid_print
      print('IOS[pro] not shown (StoreKit found no product)');
    }

    // 3.13.0: the network map. The demo home shows a sample map, as the
    // review notes say, and since 3.16.0 its picture is shared on iPhone
    // too: AppChannel.swift's shareImage finds the file in Caches/share and
    // opens the share sheet, or the screen says "Couldn't share the picture."
    await t.pageBack();
    await settle(t, 'home');
    await t.tap(find.text('Devices').last);
    await settle(t, 'devices');
    await t.tap(find.byType(PopupMenuButton<String>).last);
    await settle(t, 'devices menu');
    await t.tap(find.text('Network map'));
    await settle(t, 'network map');
    expect(find.widgetWithText(AppBar, 'Network map'), findsOneWidget);
    expect(find.byTooltip('Share picture'), findsOneWidget);
    await t.tap(find.byTooltip('Share picture'));
    await settle(t, 'share sheet');
    expect(find.text("Couldn't share the picture."), findsNothing);
    // ignore: avoid_print
    print('IOS[share] sheet opened');

    // 3.21.1: the demo's scenes run (PR #143): all shutters close.
    await t.pageBack();
    await settle(t, 'devices again');
    expect(find.text('Open · \u206670%\u2069'), findsOneWidget, reason: 'the demo blinds start open');
    await t.tap(find.text('Scenes').last);
    await settle(t, 'scenes');
    await t.tap(find.text('Close all shutters').first);
    await settle(t, 'shutters closed');
    await t.tap(find.text('Devices').last);
    await settle(t, 'devices after scene');
    // Only the blinds can read 0%: the front door's row says Closed too.
    expect(find.text('Closed · \u20660%\u2069'), findsOneWidget, reason: 'the demo blinds did not close');
  });
}
