import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_trial.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/remote/remote_setup.dart';

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

const _channel = MethodChannel('zigdash/billing');

/// Play, as the test wants it: `status` answers [_status] (a function may
/// hold it back), `buy` [_buy], `settle` [_settle].
late Object? Function() _status;
late Future<Object?> Function() _buy;
late void Function() _settle;
late Map<String, int> _calls;
late _Sink _sink;

Future<ProviderContainer> _start({
  Map<String, Object> prefs = const {},
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      analyticsAvailableProvider.overrideWithValue(true),
      analyticsSinkProvider.overrideWithValue(_sink),
      proOfferProvider.overrideWith((ref) async => null),
      ...overrides,
    ],
  );
  addTearDown(c.dispose);
  c.read(proBillingProvider);
  return c;
}

/// Kotlin sending [method] to Dart unasked.
Future<void> _fromKotlin(String method, Object? value) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        'zigdash/billing',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, value)),
        (_) {},
      );
}

Future<void> _settled() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// The app going away and coming back.
void _resume() {
  final b = TestWidgetsFlutterBinding.instance;
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    b.handleAppLifecycleStateChanged(s);
  }
}

List<String> _steps(String step) => [
  for (final e in _sink.sent)
    if (e.contains('step: $step')) e,
];

// docs/design/pro-billing-fixes.md: one contract for every answer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _sink = _Sink();
    _calls = {};
    _status = () => 'locked';
    _buy = () async => 'cancelled';
    _settle = () {};
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          _calls[call.method] = (_calls[call.method] ?? 0) + 1;
          switch (call.method) {
            case 'status':
              final s = _status();
              return s is Future ? await s : s;
            case 'buy':
              return _buy();
            case 'settle':
              _settle();
              return null;
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  group('splitAnswer', () {
    test('splits at the first colon', () {
      expect(splitAnswer('error:network_error'), (
        word: 'error',
        code: 'network_error',
      ));
      expect(splitAnswer('unavailable:billing_unavailable'), (
        word: 'unavailable',
        code: 'billing_unavailable',
      ));
      expect(splitAnswer('unlocked_unacked'), (
        word: 'unlocked_unacked',
        code: null,
      ));
    });

    test('an unknown value, or none, is error', () {
      expect(splitAnswer('bought').word, 'error');
      expect(splitAnswer('bought:yes').word, 'error');
      expect(splitAnswer(null).word, 'error');
      expect(splitAnswer(3).word, 'error');
    });
  });

  group('status', () {
    test(
      'pending is a flag: Pro stays locked, then locked clears it',
      () async {
        _status = () => 'pending';
        final c = await _start(prefs: {proOwnedKey: '1'});
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.locked);
        expect(c.read(proPendingProvider), isTrue);
        final prefs = c.read(sharedPreferencesProvider);
        expect(prefs.getString(proOwnedKey), isNull);
        expect(prefs.getString(proOfferedKey), '1');

        _status = () => 'locked';
        await c.read(proBillingProvider.notifier).refresh();
        expect(c.read(proPendingProvider), isFalse);
      },
    );

    test('pending keeps History locked', () async {
      _status = () => 'pending';
      final c = await _start(
        overrides: [
          proStatusProvider.overrideWith(
            (ref) => ref.watch(proBillingProvider),
          ),
        ],
      );
      await _settled();
      expect(c.read(proAccessProvider), isFalse);
      expect(c.read(proLockedProvider), isTrue);
    });

    test(
      'an owner\'s unavailable keeps Pro (an updating Play Store)',
      () async {
        _status = () => 'unavailable:billing_unavailable';
        final c = await _start(prefs: {proOwnedKey: '1', proOfferedKey: '1'});
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        expect(c.read(proPlayRefusedProvider), isFalse);
        final prefs = c.read(sharedPreferencesProvider);
        expect(prefs.getString(proOfferedKey), '1');
        expect(prefs.getString(proOwnedKey), '1');
        expect(await c.read(proBillingProvider.notifier).refresh(), 'error');
      },
    );

    test(
      'an owner upgrading with offered "0" from an older ZigDash still sees Pro',
      () async {
        _status = () => 'unavailable:billing_unavailable';
        final c = await _start(prefs: {proOwnedKey: '1', proOfferedKey: '0'});
        expect(c.read(proPlayRefusedProvider), isFalse);
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        expect(c.read(proPlayRefusedProvider), isFalse);
      },
    );

    test(
      'unavailable without Pro: hidden, and Play counted as refusing',
      () async {
        _status = () => 'unavailable:item_unavailable';
        final c = await _start();
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.unavailable);
        expect(c.read(proPlayRefusedProvider), isTrue);
        expect(c.read(sharedPreferencesProvider).getString(proOfferedKey), '0');
      },
    );

    test('an unknown answer is error: nothing changes', () async {
      _status = () => 'bought';
      final c = await _start(prefs: {proOfferedKey: '1'});
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unavailable);
      expect(c.read(sharedPreferencesProvider).getString(proOfferedKey), '1');
    });

    test(
      'unlocked_unacked unlocks and keeps checking; plain unlocked stops',
      () async {
        _status = () => 'unlocked_unacked';
        final c = await _start();
        await _settled();
        final n = c.read(proBillingProvider.notifier);
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        expect(c.read(sharedPreferencesProvider).getString(proOwnedKey), '1');
        expect(n.ackChecksOn, isTrue);
        _status = () => 'unlocked';
        await n.refresh();
        expect(n.ackChecksOn, isFalse);
      },
    );

    test('a cold start from pro_owned with error keeps checking every 6 h', () {
      fakeAsync((async) {
        _status = () => 'error';
        late ProviderContainer c;
        _start(prefs: {proOwnedKey: '1'}).then((x) => c = x);
        async.flushMicrotasks();
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        async.elapse(const Duration(minutes: 5));
        final asked = _calls['status']!;
        // The 6 h check (then the usual retries after its error).
        async.elapse(proAckCheckEvery - const Duration(minutes: 5));
        expect(_calls['status'], asked + 1);
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        c.dispose();
      });
    });

    test('unlocked_unacked is asked again in 6 h; plain unlocked is not', () {
      fakeAsync((async) {
        _status = () => 'unlocked_unacked';
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        async.elapse(proAckCheckEvery);
        expect(_calls['status'], 2);
        _status = () => 'unlocked';
        async.elapse(proAckCheckEvery);
        expect(_calls['status'], 3);
        async.elapse(proAckCheckEvery * 3);
        expect(_calls['status'], 3);
        c.dispose();
      });
    });

    testWidgets('after a plain unlocked, coming back doesn\'t ask again', (
      tester,
    ) async {
      _status = () => 'unlocked';
      final c = await _start();
      await tester.pump();
      expect(_calls['status'], 1);
      _resume();
      await tester.pump();
      expect(_calls['status'], 1);
      c.dispose();
    });

    testWidgets('an owner from pro_owned is asked on every resume', (
      tester,
    ) async {
      _status = () => 'unlocked_unacked';
      final c = await _start(prefs: {proOwnedKey: '1'});
      await tester.pump();
      _resume();
      await tester.pump();
      expect(_calls['status'], 2);
      c.dispose();
    });
  });

  group('from Kotlin', () {
    test('statusChanged after a tap unlocks, counted once', () async {
      _buy = () async => 'cancelled';
      final c = await _start();
      await _settled();
      await c.read(proBillingProvider.notifier).buy();
      await _fromKotlin('statusChanged', 'unlocked');
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      await _fromKotlin('statusChanged', 'unlocked_unacked');
      await _settled();
      expect(_steps('unlocked'), hasLength(1));
      expect(c.read(sharedPreferencesProvider).getString(proOwnedKey), '1');
    });

    test('statusChanged is split, and only confirmed words count', () async {
      final c = await _start();
      await _settled();
      for (final v in [
        'cancelled',
        'error:network_error',
        'unavailable',
        'x',
      ]) {
        await _fromKotlin('statusChanged', v);
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.locked, reason: v);
      }
      await _fromKotlin('statusChanged', 'pending');
      await _settled();
      expect(c.read(proPendingProvider), isTrue);
    });

    test('ackFailed is counted with an allowed code only', () async {
      await _start();
      await _settled();
      await _fromKotlin('ackFailed', 'network_error');
      await _fromKotlin('ackFailed', 'something_new');
      await _settled();
      expect(_steps('ack_failed'), [
        'pro {step: ack_failed, code: network_error}',
        'pro {step: ack_failed, code: other}',
      ]);
    });
  });

  group('buying', () {
    test('every outcome clears buying and is counted', () async {
      for (final (raw, word, code) in [
        ('unlocked', 'unlocked', null),
        ('unlocked_unacked', 'unlocked_unacked', null),
        ('pending', 'pending', null),
        ('locked', 'locked', null),
        (
          'unavailable:billing_unavailable',
          'unavailable',
          'billing_unavailable',
        ),
        ('error:network_error', 'error', 'network_error'),
        ('error:secret_thing', 'error', 'other'),
        ('error', 'error', 'other'),
        ('cancelled', 'cancelled', null),
        ('changed', 'changed', null),
        ('busy', 'busy', null),
        ('surprise', 'error', 'other'),
      ]) {
        _sink = _Sink();
        _buy = () async => raw;
        final c = await _start();
        await _settled();
        final answer = await c.read(proBillingProvider.notifier).buy();
        expect(answer, word, reason: raw);
        expect(c.read(proBuyingProvider), isFalse, reason: raw);
        expect(_steps('buy_result'), [
          'pro {step: buy_result, sale: no, result: $word'
              '${code == null ? '' : ', code: $code'}}',
        ], reason: raw);
        c.dispose();
      }
    });

    test(
      'a locked or unavailable purchase answer changes as the table says',
      () async {
        _buy = () async => 'unavailable:item_unavailable';
        final c = await _start(prefs: {proOfferedKey: '1'});
        await _settled();
        await c.read(proBillingProvider.notifier).buy();
        expect(c.read(proBillingProvider), ProStatus.locked);
        expect(c.read(sharedPreferencesProvider).getString(proOfferedKey), '1');
        expect(c.read(proPlayRefusedProvider), isFalse);
      },
    );

    test('a double tap is one tap', () async {
      final answer = Completer<Object?>();
      _buy = () => answer.future;
      final c = await _start();
      await _settled();
      final n = c.read(proBillingProvider.notifier);
      final first = n.buy();
      expect(c.read(proBuyingProvider), isTrue);
      expect(c.read(proPurchaseProvider), isNull);
      expect(await n.buy(), 'busy');
      answer.complete('cancelled');
      expect(await first, 'cancelled');
      expect(_steps('unlock_tapped'), hasLength(1));
      expect(_calls['buy'], 1);
    });

    test('an answer after 25 s unlocks', () {
      fakeAsync((async) {
        _buy = () => Future<Object?>.delayed(
          const Duration(seconds: 25),
          () => 'unlocked',
        );
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        String? answer;
        c.read(proBillingProvider.notifier).buy().then((a) => answer = a);
        async.elapse(const Duration(seconds: 24));
        expect(answer, isNull);
        expect(c.read(proBuyingProvider), isTrue);
        async.elapse(const Duration(seconds: 1));
        expect(answer, 'unlocked');
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        c.dispose();
      });
    });

    test('an error from buy starts no status retries', () {
      fakeAsync((async) {
        _buy = () async => 'error:network_error';
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        c.read(proBillingProvider.notifier).buy();
        async.elapse(const Duration(minutes: 2));
        expect(_calls['status'], 1);
        c.dispose();
      });
    });

    testWidgets('back without an answer: 5 s later, settle', (tester) async {
      final answer = Completer<Object?>();
      _buy = () => answer.future;
      _settle = () => answer.complete('locked');
      final c = await _start();
      await tester.pump();
      String? got;
      unawaited(c.read(proBillingProvider.notifier).buy().then((a) => got = a));
      await tester.pump();
      _resume();
      await tester.pump(const Duration(seconds: 4));
      expect(_calls['settle'], isNull);
      // The resume while buying doesn't ask status.
      expect(_calls['status'], 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(_calls['settle'], 1);
      expect(got, 'locked');
      expect(c.read(proBuyingProvider), isFalse);
      c.dispose();
    });

    test('after 10 minutes: settle, stop waiting, and the next tap works', () {
      fakeAsync((async) {
        final never = Completer<Object?>();
        _buy = () => never.future;
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        var done = false;
        String? answer = 'x';
        c.read(proBillingProvider.notifier).buy().then((a) {
          done = true;
          answer = a;
        });
        async.elapse(proBuyCeiling - const Duration(seconds: 1));
        expect(done, isFalse);
        async.elapse(const Duration(seconds: 1));
        expect(done, isTrue);
        expect(answer, isNull);
        expect(_calls['settle'], 1);
        expect(c.read(proBuyingProvider), isFalse);
        expect(_steps('buy_result'), [
          'pro {step: buy_result, sale: no, result: error, code: timeout}',
        ]);
        _buy = () async => 'cancelled';
        c.read(proBillingProvider.notifier).buy();
        async.flushMicrotasks();
        expect(_calls['buy'], 2);
        // Kotlin's late answer to the first buy still counts, unseen.
        never.complete('unlocked');
        async.flushMicrotasks();
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        expect(_steps('buy_result'), hasLength(2));
        c.dispose();
      });
    });

    test('offer and token give up after 20 s with null', () {
      fakeAsync((async) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              _channel,
              (call) => Completer<Object?>().future,
            );
        Object? offer = 'x';
        Object? token = 'x';
        proAskPlay<Map<Object?, Object?>>('offer').then((v) => offer = v);
        proAskPlay<String>('token').then((v) => token = v);
        async.elapse(proAskLimit - const Duration(milliseconds: 1));
        expect(offer, 'x');
        async.elapse(const Duration(milliseconds: 1));
        expect(offer, isNull);
        expect(token, isNull);
      });
    });
  });

  group('restore', () {
    test('counted with what it found', () async {
      final c = await _start();
      await _settled();
      final n = c.read(proBillingProvider.notifier);
      for (final s in [
        'unlocked_unacked',
        'locked',
        'pending',
        'unavailable',
        'error:network_error',
      ]) {
        _status = () => s;
        await n.restore();
      }
      expect(
        _steps(
          'restore',
        ).map((e) => RegExp(r'result: (\w+)').firstMatch(e)![1]),
        ['unlocked', 'none', 'pending', 'unavailable', 'failed'],
      );
    });
  });

  group('where Pro shows (Settings row, remote door)', () {
    final sold = proSoldBuildProvider.overrideWithValue(true);

    test('a fresh install whose first answer is error shows them', () async {
      _status = () => 'error';
      final c = await _start(overrides: [sold]);
      await _settled();
      expect(c.read(proShownProvider), isTrue);
      expect(c.read(remoteSoldProvider), isTrue);
    });

    test(
      'Play refused last time: hidden from the start, until Play sells',
      () async {
        final answer = Completer<Object?>();
        _status = () => answer.future;
        final c = await _start(overrides: [sold], prefs: {proOfferedKey: '0'});
        expect(c.read(proShownProvider), isFalse);
        expect(c.read(remoteSoldProvider), isFalse);
        answer.complete('locked');
        await _settled();
        expect(c.read(proShownProvider), isTrue);
      },
    );

    test('an error leaves a refusal as it was', () async {
      _status = () => 'error';
      final c = await _start(overrides: [sold], prefs: {proOfferedKey: '0'});
      await _settled();
      expect(c.read(proShownProvider), isFalse);
    });
  });
}
