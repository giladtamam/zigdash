// The App Store build (docs/design/ios-3.12.md): run with
//   --dart-define=ZIGDASH_FLAVOR=appstore --dart-define=ZIGDASH_PRO_LIVE=true
// The usual run skips all of it. The channel here answers as
// ios/Runner/ProBilling.swift does.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/remote_setup.dart' show remoteSoldProvider;

const _apple = proFlavor == 'appstore' && proLive;
const _channel = MethodChannel('zigdash/billing');

/// The phone as StoreKit sees it.
class _Store {
  bool owned = false;
  bool canPay = true;
  bool productLoads = true;

  /// What Apple's sheet ends with: `success`, `pending`, `cancelled`, `throws`.
  String sheet = 'success';
  final asked = <String>[];

  String status() {
    if (owned) return 'unlocked';
    if (!canPay) return 'unavailable';
    if (!productLoads) return 'error';
    return 'locked';
  }

  Object? answer(MethodCall call) {
    asked.add(call.method);
    switch (call.method) {
      case 'status' || 'restore':
        return status();
      case 'buy':
        if (!canPay) return 'unavailable';
        if (!productLoads) return 'error';
        switch (sheet) {
          case 'success':
            owned = true;
            return 'unlocked';
          case 'pending':
            return 'pending';
          case 'cancelled':
            return 'cancelled';
          default:
            return 'error';
        }
      case 'settle':
        return null;
      case 'offer':
        return productLoads
            ? {'price': '€7.99', 'priceMicros': 7990000, 'currency': 'EUR'}
            : null;
      case 'token':
        return owned ? 'jws.of.the.transaction' : null;
    }
    throw MissingPluginException();
  }
}

late _Store _store;

Future<ProviderContainer> _container([
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(p)],
  );
  addTearDown(c.dispose);
  c.listen(proBillingProvider, (_, _) {});
  await _settle();
  return c;
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Every text on the screen: none may name another store.
void _namesNoOtherStore(WidgetTester tester) {
  final other = RegExp(r'Google|\bPlay\b');
  var seen = 0;
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    final s = t.data ?? t.textSpan?.toPlainText() ?? '';
    seen++;
    expect(other.hasMatch(s), isFalse, reason: s);
  }
  expect(seen, greaterThan(3));
}

Future<void> _screen(
  WidgetTester tester, [
  Map<String, Object> prefs = const {},
]) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(p),
        // No database here; and the remote lines are shown, so read too.
        proRemoteLineProvider.overrideWithValue(true),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _store = _Store();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async => _store.answer(call));
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  group('the App Store build sells Pro', () {
    test('a locked phone is locked, and Pro and remote control are offered',
        () async {
      final c = await _container();
      expect(c.read(proStatusProvider), ProStatus.locked);
      expect(c.read(proSoldBuildProvider), isTrue);
      expect(c.read(proShownProvider), isTrue);
      expect(c.read(remoteSoldProvider), isTrue);
      expect(c.read(proPurchaseProvider), isNotNull);
      expect((await c.read(proOfferProvider.future))?.price, '€7.99');
    });

    test('the purchase for the relay comes from the channel, as Apple\'s',
        () async {
      expect(proStore, 'apple');
      expect(await proPurchaseToken(), isNull);
      _store.owned = true;
      expect(await proPurchaseToken(), 'jws.of.the.transaction');
    });

    test('buy: unlocked', () async {
      final c = await _container();
      expect(await c.read(proPurchaseProvider)!(), 'unlocked');
      expect(c.read(proStatusProvider), ProStatus.unlocked);
      expect(c.read(sharedPreferencesProvider).getString(proOwnedKey), '1');
    });

    test('buy cancelled: still locked, still offered', () async {
      _store.sheet = 'cancelled';
      final c = await _container();
      expect(await c.read(proPurchaseProvider)!(), 'cancelled');
      expect(c.read(proStatusProvider), ProStatus.locked);
      expect(c.read(proShownProvider), isTrue);
      expect(c.read(proPurchaseProvider), isNotNull);
    });

    test('buy pending (Ask to Buy): locked, and pending is shown', () async {
      _store.sheet = 'pending';
      final c = await _container();
      expect(await c.read(proPurchaseProvider)!(), 'pending');
      expect(c.read(proStatusProvider), ProStatus.locked);
      expect(c.read(proPendingProvider), isTrue);
      // StoreKit answers `locked` while it waits: the line stays.
      expect(await c.read(proBillingProvider.notifier).refresh(), 'pending');
      expect(c.read(proPendingProvider), isTrue);
    });

    test('a waiting purchase is still shown after a restart, for a day',
        () async {
      final soon = DateTime.now().add(const Duration(hours: 1));
      final c = await _container({
        proApplePendingKey: soon.millisecondsSinceEpoch,
      });
      expect(c.read(proStatusProvider), ProStatus.locked);
      expect(c.read(proPendingProvider), isTrue);
      final past = DateTime.now().subtract(const Duration(minutes: 1));
      final d = await _container({
        proApplePendingKey: past.millisecondsSinceEpoch,
      });
      expect(d.read(proPendingProvider), isFalse);
      expect(d.read(proPurchaseProvider), isNotNull);
    });

    test('declined or taken back: Apple says locked, and Get Pro returns',
        () async {
      _store.sheet = 'pending';
      final c = await _container();
      await c.read(proPurchaseProvider)!();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'zigdash/billing',
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('statusChanged', 'locked'),
            ),
            (_) {},
          );
      await _settle();
      expect(c.read(proPendingProvider), isFalse);
      expect(await c.read(proBillingProvider.notifier).refresh(), 'locked');
    });

    test('approved later: Swift says so unasked, and Pro unlocks', () async {
      _store.sheet = 'pending';
      final c = await _container();
      await c.read(proPurchaseProvider)!();
      _store.owned = true;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'zigdash/billing',
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('statusChanged', 'unlocked'),
            ),
            (_) {},
          );
      await _settle();
      expect(c.read(proStatusProvider), ProStatus.unlocked);
      expect(c.read(proPendingProvider), isFalse);
    });

    test('Restore syncs with Apple (the channel\'s restore), then unlocks',
        () async {
      final c = await _container();
      _store.asked.clear();
      _store.owned = true;
      expect(await c.read(proBillingProvider.notifier).restore(), 'unlocked');
      expect(_store.asked, ['restore']);
      expect(c.read(proStatusProvider), ProStatus.unlocked);
    });

    test('the product did not load (offline): Pro and remote stay offered',
        () async {
      _store.productLoads = false;
      final c = await _container();
      expect(c.read(proPlayRefusedProvider), isFalse);
      expect(c.read(proShownProvider), isTrue);
      expect(c.read(remoteSoldProvider), isTrue);
      expect(
        c.read(sharedPreferencesProvider).getString(proOfferedKey),
        isNull,
      );
      // And the store answering later is heard.
      _store.productLoads = true;
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proStatusProvider), ProStatus.locked);
    });

    test('a device that may not pay: Pro is not offered', () async {
      _store.canPay = false;
      final c = await _container();
      expect(c.read(proShownProvider), isFalse);
      expect(c.read(remoteSoldProvider), isFalse);
    });

    test('an owner offline keeps Pro', () async {
      _store.productLoads = false;
      final c = await _container({proOwnedKey: '1'});
      expect(c.read(proStatusProvider), ProStatus.unlocked);
    });
  }, skip: !_apple);

  group('the Pro screen names no other store', () {
    testWidgets('locked, with the price', (tester) async {
      await _screen(tester);
      expect(find.byKey(const Key('pro-buy')), findsOneWidget);
      expect(find.textContaining('€7.99'), findsOneWidget);
      expect(find.textContaining('Apple'), findsWidgets);
      _namesNoOtherStore(tester);
    });

    testWidgets('unlocked', (tester) async {
      _store.owned = true;
      await _screen(tester);
      expect(find.byKey(const Key('pro-buy')), findsNothing);
      _namesNoOtherStore(tester);
    });

    testWidgets('the store unreachable', (tester) async {
      _store.productLoads = false;
      await _screen(tester);
      expect(find.byKey(const Key('pro-unavailable')), findsOneWidget);
      expect(find.text("Couldn't reach the App Store."), findsOneWidget);
      _namesNoOtherStore(tester);
    });

    testWidgets('the device may not pay', (tester) async {
      _store.canPay = false;
      await _screen(tester);
      expect(
        find.text("The App Store can't sell Pro on this device right now."),
        findsOneWidget,
      );
      _namesNoOtherStore(tester);
    });

    testWidgets('pending after the sheet', (tester) async {
      _store.sheet = 'pending';
      await _screen(tester);
      tester.widget<FilledButton>(find.byKey(const Key('pro-buy'))).onPressed!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('pro-pending')), findsOneWidget);
      expect(find.textContaining('waiting for approval'), findsOneWidget);
      _namesNoOtherStore(tester);
    });

    for (final (set, says) in <(void Function(), String)>[
      (() => _store.owned = true, 'Pro is unlocked'),
      (() {}, 'Apple'),
      (() => _store.productLoads = false, "Couldn't reach the App Store."),
      (() => _store.canPay = false, "The App Store can't sell Pro"),
    ]) {
      testWidgets('Restore says: $says', (tester) async {
        await _screen(tester);
        set();
        tester
            .widget<TextButton>(find.byKey(const Key('pro-restore')))
            .onPressed!();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining(says),
          ),
          findsOneWidget,
        );
        _namesNoOtherStore(tester);
      });
    }

    for (final (set, says) in <(void Function(), String)>[
      (() => _store.sheet = 'throws', "Couldn't reach the App Store."),
      (() => _store.canPay = false, "The App Store can't sell Pro"),
    ]) {
      testWidgets('a purchase that fails says: $says', (tester) async {
        await _screen(tester);
        set();
        tester
            .widget<FilledButton>(find.byKey(const Key('pro-buy')))
            .onPressed!();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining(says),
          ),
          findsOneWidget,
        );
        _namesNoOtherStore(tester);
      });
    }
  }, skip: !_apple);
}
