// ZigDash Plus in the Play build (docs/design/pro-subscription.md, "App"):
// how everything is held (owner, plus, none), the one-time migration, what
// is stored and when, and the re-check that locks a lapsed subscriber.
// The Play rules run behind proPlusBuildProvider, overridden to true here;
// the usual run is the foss build, and the last group pins that nothing of
// this reaches a build that doesn't sell Plus.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/remote/plan_keeper.dart' show planFixedProvider;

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

/// Play, as the test wants it.
late Object? Function() _status;
late Object? Function() _plan;
late Future<Object?> Function(Object? args) _buy;
late Object? Function() _offer;
late Map<String, int> _calls;
late List<String> _order;
late _Sink _sink;
late DateTime _now;

Future<ProviderContainer> _start({
  Map<String, Object> prefs = const {},
  bool plus = true,
}) async {
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      analyticsAvailableProvider.overrideWithValue(true),
      analyticsSinkProvider.overrideWithValue(_sink),
      proPlusBuildProvider.overrideWithValue(plus),
      proSoldBuildProvider.overrideWithValue(true),
      proStatusProvider.overrideWith((ref) => ref.watch(proBillingProvider)),
      proNowProvider.overrideWithValue(() => _now),
    ],
  );
  addTearDown(c.dispose);
  c.read(proBillingProvider);
  return c;
}

Future<void> _settled() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _fromKotlin(String method, Object? value) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        'zigdash/billing',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, value)),
        (_) {},
      );
}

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

SharedPreferences _prefs(ProviderContainer c) =>
    c.read(sharedPreferencesProvider);

int _ms(DateTime t) => t.millisecondsSinceEpoch;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _sink = _Sink();
    _calls = {};
    _order = [];
    _now = DateTime(2027, 1, 10, 12);
    _status = () => 'locked';
    _plan = () => 'none';
    _buy = (_) async => 'cancelled';
    _offer = () => null;
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          _calls[call.method] = (_calls[call.method] ?? 0) + 1;
          _order.add(call.method);
          switch (call.method) {
            case 'status':
              final s = _status();
              return s is Future ? await s : s;
            case 'plan':
              final p = _plan();
              return p is Future ? await p : p;
            case 'buy':
              return _buy(call.arguments);
            case 'offer':
              return _offer();
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  group('the one-time migration', () {
    test('an owned Pro from before Plus is an owner, before any billing '
        'call, and nobody is re-asked', () async {
      // Play never answers: the migration alone decides.
      _status = () => Completer<Object?>().future;
      final c = await _start(prefs: {proOwnedKey: '1'});
      // Synchronously, before the first microtask can ask Play.
      expect(_calls, isEmpty);
      expect(_prefs(c).getString(proKindKey), 'owner');
      expect(_prefs(c).getString(proKindMigratedKey), '1');
      expect(c.read(proKindProvider), ProKind.owner);
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(c.read(plusPurchaseProvider), isNull);
    });

    test('it runs once: a later pro_owned without a kind is not an owner',
        () async {
      SharedPreferences.setMockInitialValues({proKindMigratedKey: '1'});
      final p = await SharedPreferences.getInstance();
      await p.setString(proOwnedKey, '1');
      migrateProKind(p);
      expect(p.getString(proKindKey), isNull);
      expect(storedProKind(p), ProKind.none);
    });

    test('a fresh install is marked and holds nothing', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      migrateProKind(p);
      expect(p.getString(proKindMigratedKey), '1');
      expect(p.getString(proKindKey), isNull);
    });

    test('a kind already stored is never overwritten', () async {
      SharedPreferences.setMockInitialValues({
        proOwnedKey: '1',
        proKindKey: 'plus',
      });
      final p = await SharedPreferences.getInstance();
      migrateProKind(p);
      expect(p.getString(proKindKey), 'plus');
    });
  });

  group('what is stored, by what plan answers', () {
    test('unlocked + owner: kind owner and pro_owned, for good', () async {
      _status = () => 'unlocked';
      _plan = () => 'owner';
      final c = await _start(prefs: {plusSeenAtKey: 5});
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(c.read(proKindProvider), ProKind.owner);
      expect(_prefs(c).getString(proOwnedKey), '1');
      expect(_prefs(c).getString(proKindKey), 'owner');
      expect(_prefs(c).getInt(plusSeenAtKey), isNull);
      // `plan` is asked after `status`, never before.
      expect(_order.take(2), ['status', 'plan']);
    });

    test('unlocked + plus: kind plus and plus_seen_at; pro_owned is never '
        'written', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(c.read(proKindProvider), ProKind.plus);
      expect(_prefs(c).getString(proOwnedKey), isNull);
      expect(_prefs(c).getString(proKindKey), 'plus');
      expect(_prefs(c).getInt(plusSeenAtKey), _ms(_now));
    });

    for (final (name, plan) in <(String, Object? Function())>[
      ('failed', () => throw PlatformException(code: 'x')),
      ('answered error', () => 'error'),
      ('answered none', () => 'none'),
      ('answered something else', () => 'gold'),
    ]) {
      test('unlocked with plan $name opens the features for this run and '
          'stores nothing', () async {
        _status = () => 'unlocked';
        _plan = plan;
        final c = await _start();
        await _settled();
        expect(c.read(proBillingProvider), ProStatus.unlocked);
        expect(c.read(proKindProvider), ProKind.none);
        expect(_prefs(c).getString(proOwnedKey), isNull);
        expect(_prefs(c).getString(proKindKey), isNull);
        expect(_prefs(c).getInt(plusSeenAtKey), isNull);
        // Nobody unlocked is offered a plan.
        expect(c.read(plusPurchaseProvider), isNull);
      });
    }

    test('plan unanswered: open at once, nothing stored', () async {
      _status = () => 'unlocked';
      _plan = () => Completer<Object?>().future;
      final c = await _start();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_prefs(c).getString(proOwnedKey), isNull);
      expect(_prefs(c).getString(proKindKey), isNull);
    });

    test('a failed plan never takes a stored owner or subscriber down',
        () async {
      _status = () => 'unlocked';
      _plan = () => 'error';
      final owner = await _start(
        prefs: {proOwnedKey: '1', proKindKey: 'owner', proKindMigratedKey: '1'},
      );
      await _settled();
      expect(owner.read(proKindProvider), ProKind.owner);
      expect(_prefs(owner).getString(proOwnedKey), '1');
      owner.dispose();

      final sub = await _start(
        prefs: {
          proKindKey: 'plus',
          proKindMigratedKey: '1',
          plusSeenAtKey: _ms(_now.subtract(const Duration(days: 2))),
        },
      );
      await _settled();
      expect(sub.read(proKindProvider), ProKind.plus);
      expect(sub.read(proBillingProvider), ProStatus.unlocked);
      // Not refreshed either: only Play's `plus` moves the 7 days.
      expect(
        _prefs(sub).getInt(plusSeenAtKey),
        _ms(_now.subtract(const Duration(days: 2))),
      );
    });

    test('a failed plan is asked again soon', () {
      fakeAsync((async) {
        _status = () => 'unlocked';
        var plans = 0;
        _plan = () => ++plans == 1 ? 'error' : 'plus';
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        expect(c.read(proKindProvider), ProKind.none);
        async.elapse(proRetryDelays.first + const Duration(seconds: 1));
        expect(c.read(proKindProvider), ProKind.plus);
        c.dispose();
      });
    });

    test('statusChanged and a purchase ask plan too', () async {
      final c = await _start();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.locked);
      _plan = () => 'plus';
      await _fromKotlin('statusChanged', 'unlocked');
      await _settled();
      expect(c.read(proKindProvider), ProKind.plus);
      expect(_prefs(c).getString(proOwnedKey), isNull);

      c.dispose();
      final d = await _start();
      await _settled();
      _buy = (_) async => 'unlocked';
      _plan = () => 'plus';
      expect(await d.read(proBillingProvider.notifier).buy(plan: plusYear),
          'unlocked');
      await _settled();
      expect(d.read(proKindProvider), ProKind.plus);
      expect(_prefs(d).getInt(plusSeenAtKey), _ms(_now));
      expect(_prefs(d).getString(proOwnedKey), isNull);
    });

    test('locked forgets the kind, pro_owned and plus_seen_at', () async {
      _status = () => 'locked';
      final c = await _start(
        prefs: {
          proKindKey: 'plus',
          proKindMigratedKey: '1',
          plusSeenAtKey: _ms(_now),
        },
      );
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.locked);
      expect(c.read(proKindProvider), ProKind.none);
      expect(_prefs(c).getString(proKindKey), isNull);
      expect(_prefs(c).getInt(plusSeenAtKey), isNull);
      expect(_calls['plan'], isNull);
    });
  });

  group('a subscriber is asked again', () {
    test('on every resume, though Play said plain unlocked this run',
        () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      final before = _calls['status']!;
      _resume();
      await _settled();
      _resume();
      await _settled();
      expect(_calls['status'], before + 2);
      // A lapse found on resume locks the features.
      _status = () => 'locked';
      _resume();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.locked);
      expect(_steps('lapsed'), hasLength(1));
    });

    test('and every six hours while the app stays open', () {
      fakeAsync((async) {
        _status = () => 'unlocked';
        _plan = () => 'plus';
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        final before = _calls['status']!;
        async.elapse(proAckCheckEvery * 3 + const Duration(minutes: 1));
        expect(_calls['status'], before + 3);
        expect(c.read(proBillingProvider.notifier).ackChecksOn, isTrue);
        c.dispose();
      });
    });

    test('an owner Play confirmed this run is left alone', () {
      fakeAsync((async) {
        _status = () => 'unlocked';
        _plan = () => 'owner';
        late ProviderContainer c;
        _start().then((x) => c = x);
        async.flushMicrotasks();
        final before = _calls['status']!;
        _resume();
        async.flushMicrotasks();
        async.elapse(proAckCheckEvery * 2);
        expect(_calls['status'], before);
        expect(c.read(proBillingProvider.notifier).ackChecksOn, isFalse);
        c.dispose();
      });
    });

    test('someone whose plan Play could not tell is asked again on resume',
        () async {
      _status = () => 'unlocked';
      _plan = () => 'error';
      final c = await _start();
      await _settled();
      _plan = () => 'owner';
      _resume();
      await _settled();
      expect(c.read(proKindProvider), ProKind.owner);
      expect(_prefs(c).getString(proOwnedKey), '1');
    });
  });

  group('the 7 days without a store answer', () {
    Map<String, Object> sub(Duration ago) => {
      proKindKey: 'plus',
      proKindMigratedKey: '1',
      plusSeenAtKey: _ms(_now.subtract(ago)),
    };

    test('a start within 7 days opens from the cache', () async {
      _status = () => 'error';
      final c = await _start(prefs: sub(const Duration(days: 6, hours: 23)));
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
    });

    test('a start after 7 days reads locked until Play answers', () async {
      _status = () => 'error';
      final c = await _start(prefs: sub(const Duration(days: 7, minutes: 1)));
      expect(c.read(proBillingProvider), ProStatus.locked);
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.locked);
      // Nothing was forgotten: Play's next answer brings it back.
      expect(_prefs(c).getString(proKindKey), 'plus');
      _status = () => 'unlocked';
      _plan = () => 'plus';
      await c.read(proBillingProvider.notifier).refresh();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_prefs(c).getInt(plusSeenAtKey), _ms(_now));
    });

    test('a wall tablet left open and offline runs out too (the error '
        'branch)', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      // Offline from here on.
      _status = () => 'error:network_error';
      _now = _now.add(const Duration(days: 6));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      _now = _now.add(const Duration(days: 1, minutes: 1));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.locked);
    });

    test('an updating Play Store (unavailable) is no answer for a '
        'subscriber: the cache stands, and the 7 days still run', () async {
      _status = () => 'unavailable:billing_unavailable';
      final c = await _start(prefs: sub(const Duration(days: 1)));
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_prefs(c).getString(proKindKey), 'plus');
      expect(c.read(proPlayRefusedProvider), isFalse);
      _now = _now.add(const Duration(days: 7));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.locked);
    });

    test('a clock set back does not bring the 7 days back: the latest time '
        'seen stands, at every cold start', () async {
      _status = () => 'error';
      final seen = _now.subtract(const Duration(days: 8));
      final c = await _start(prefs: sub(const Duration(days: 8)));
      expect(c.read(proBillingProvider), ProStatus.locked);
      await _settled();
      expect(_prefs(c).getInt(plusClockMaxKey), _ms(_now));
      final max = _ms(_now);
      c.dispose();
      // The clock goes back to two days after Play's answer.
      _now = seen.add(const Duration(days: 2));
      final back = await _start(
        prefs: {...sub(Duration.zero), plusSeenAtKey: _ms(seen), plusClockMaxKey: max},
      );
      expect(back.read(proBillingProvider), ProStatus.locked);
      await _settled();
      expect(back.read(proBillingProvider), ProStatus.locked);
      expect(_prefs(back).getInt(plusClockMaxKey), max, reason: 'never lowered');
      // Without the mark the same clock would have opened everything.
      back.dispose();
      final plain = await _start(
        prefs: {...sub(Duration.zero), plusSeenAtKey: _ms(seen), plusClockMaxKey: _ms(seen)},
      );
      expect(plain.read(proBillingProvider), ProStatus.unlocked);
    });

    test('a clock set back while the app stays open: the six-hourly check '
        'still runs out', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      final seen = _now;
      expect(_prefs(c).getInt(plusClockMaxKey), _ms(seen));
      _status = () => 'error:network_error';
      _now = seen.add(const Duration(days: 6, hours: 20));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      // Back to day 1, then six more hours: 7 days by the latest time seen
      // have not passed, so it still holds; the mark is kept.
      _now = seen.add(const Duration(days: 1));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_prefs(c).getInt(plusClockMaxKey), _ms(seen.add(const Duration(days: 6, hours: 20))));
      // Forward past the mark and past day 7: locked.
      _now = seen.add(const Duration(days: 7, minutes: 1));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.locked);
      // And back again changes nothing.
      _now = seen.add(const Duration(days: 1));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.locked);
      expect(plusCacheHolds(_prefs(c), _now), isFalse);
    });

    test('a clock before Play\'s answer, with no time kept: does not hold', () async {
      SharedPreferences.setMockInitialValues({plusSeenAtKey: _ms(_now)});
      final p = await SharedPreferences.getInstance();
      expect(plusCacheHolds(p, _now.subtract(const Duration(days: 30))), isFalse);
      // The look itself kept that time: asked again, the answer is the same.
      expect(plusCacheHolds(p, _now.subtract(const Duration(days: 30))), isFalse);
      expect(plusCacheHolds(p, _now.subtract(const Duration(days: 29))), isFalse);
    });

    test('a clock that was wrongly ahead locks nobody once Play answers '
        'again', () async {
      // A look a year ahead left its mark.
      final c = await _start(
        prefs: {
          ...sub(const Duration(days: 1)),
          plusClockMaxKey: _ms(_now.add(const Duration(days: 365))),
        },
      );
      _status = () => 'unlocked';
      _plan = () => 'plus';
      await c.read(proBillingProvider.notifier).refresh();
      await _settled();
      expect(_prefs(c).getInt(plusSeenAtKey), _ms(_now));
      expect(_prefs(c).getInt(plusClockMaxKey), _ms(_now));
      expect(plusCacheHolds(_prefs(c), _now.add(const Duration(days: 3))), isTrue);
    });

    test('whose 7 days ran out can buy: locked, and the plan buttons are '
        'not dead', () async {
      _status = () => 'error';
      final c = await _start(prefs: sub(const Duration(days: 8)));
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.locked);
      expect(c.read(proKindProvider), ProKind.plus, reason: 'nothing stored is touched');
      expect(c.read(plusPurchaseProvider), isNotNull);
      expect(c.read(proBuyableProvider), isTrue);
    });

    test('an owner never runs out, whatever Play fails to say', () async {
      _status = () => 'error';
      final c = await _start(
        prefs: {proOwnedKey: '1', proKindKey: 'owner', proKindMigratedKey: '1'},
      );
      await _settled();
      _now = _now.add(const Duration(days: 400));
      await c.read(proBillingProvider.notifier).refresh();
      _status = () => 'unavailable';
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(c.read(proKindProvider), ProKind.owner);
      expect(_prefs(c).getString(proOwnedKey), '1');
    });

    test('an open run whose plan was never told is not locked by an error',
        () async {
      _status = () => 'unlocked';
      _plan = () => 'error';
      final c = await _start();
      await _settled();
      _status = () => 'error';
      _now = _now.add(const Duration(days: 30));
      await c.read(proBillingProvider.notifier).refresh();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
    });
  });

  group('Play\'s payment message', () {
    test('is asked for on resume for everyone who is not an owner', () async {
      _status = () => 'locked';
      await _start();
      await _settled();
      expect(_calls['messages'], isNull);
      _resume();
      await _settled();
      expect(_calls['messages'], 1);
    });

    test('a subscriber too', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      await _start();
      await _settled();
      _resume();
      await _settled();
      expect(_calls['messages'], 1);
    });

    test('never for an owner', () async {
      _status = () => 'unlocked';
      _plan = () => 'owner';
      await _start();
      await _settled();
      _resume();
      await _settled();
      expect(_calls['messages'], isNull);
    });
  });

  group('buying', () {
    test('buy sends the base plan; the events carry it and the store trial',
        () async {
      _offer = () => {
        'month': {'price': '€2.99', 'period': 'P1M', 'trialDays': 7},
        'year': {'price': '€24.99', 'period': 'P1Y'},
      };
      Object? sent;
      _buy = (args) async {
        sent = args;
        return 'unlocked';
      };
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      c.listen(plusOfferProvider, (_, _) {});
      await c.read(plusOfferProvider.future);
      final buy = c.read(plusPurchaseProvider)!;
      expect(await buy(plusMonth), 'unlocked');
      await _settled();
      expect(sent, {'plan': 'month'});
      expect(_steps('unlock_tapped').single, contains('plan: month'));
      expect(_steps('unlock_tapped').single, contains('trial: store'));
      expect(_steps('unlock_tapped').single, isNot(contains('sale')));
      expect(_steps('buy_result').single, contains('plan: month'));
      expect(_steps('unlocked').single, contains('plan: month'));
    });

    test('a year without a trial says trial none', () async {
      _offer = () => {
        'year': {'price': '€24.99', 'period': 'P1Y'},
      };
      final c = await _start();
      await _settled();
      c.listen(plusOfferProvider, (_, _) {});
      await c.read(plusOfferProvider.future);
      await c.read(plusPurchaseProvider)!(plusYear);
      expect(_steps('unlock_tapped').single, contains('plan: year'));
      expect(_steps('unlock_tapped').single, contains('trial: none'));
    });

    test('nothing but month or year is ever sent to Play', () async {
      final c = await _start();
      await _settled();
      final n = c.read(proBillingProvider.notifier);
      expect(await n.buy(), 'unavailable');
      expect(await n.buy(plan: 'week'), 'unavailable');
      expect(_calls['buy'], isNull);
      expect(c.read(proBuyingProvider), isFalse);
    });

    test('an owner, a subscriber and a waiting payment are never offered a '
        'plan; the one-time Pro is never sold', () async {
      _status = () => 'unlocked';
      _plan = () => 'owner';
      final owner = await _start();
      await _settled();
      expect(owner.read(plusPurchaseProvider), isNull);
      expect(owner.read(proPurchaseProvider), isNull);
      expect(owner.read(proBuyableProvider), isFalse);
      owner.dispose();

      _status = () => 'pending';
      final waits = await _start();
      await _settled();
      expect(waits.read(plusPurchaseProvider), isNull);
      waits.dispose();

      _status = () => 'locked';
      final free = await _start();
      await _settled();
      expect(free.read(plusPurchaseProvider), isNotNull);
      expect(free.read(proPurchaseProvider), isNull);
      expect(free.read(proBuyableProvider), isTrue);
      // No one-time offer or discount is asked for.
      expect(await free.read(proOfferProvider.future), isNull);
    });

    test('the offer: two plans, a missing one is null, junk is nothing', () {
      final both = PlusOffer.fromChannel({
        'month': {'price': '€2.99', 'period': 'P1M', 'trialDays': 7},
        'year': {'price': '€24.99', 'period': 'P1Y', 'trialDays': 0},
      })!;
      expect([both.month!.price, both.month!.period, both.month!.trialDays], [
        '€2.99',
        'P1M',
        7,
      ]);
      expect(both.year!.trialDays, isNull);
      expect(both.of(plusYear)!.price, '€24.99');
      expect(both.of('week'), isNull);
      final one = PlusOffer.fromChannel({
        'month': {'price': '€2.99', 'period': 'P1M'},
      })!;
      expect(one.year, isNull);
      expect(PlusOffer.fromChannel(null), isNull);
      expect(PlusOffer.fromChannel({}), isNull);
      // Today's one-time answer has no plan in it.
      expect(PlusOffer.fromChannel({'price': '€7.99'}), isNull);
    });
  });

  group('lapsed and fixed', () {
    test('each is counted once: lapsed when Play stops listing the plan, '
        'fixed when it is back', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      final n = c.read(proBillingProvider.notifier);
      _status = () => 'locked';
      await n.refresh();
      await n.refresh();
      expect(_steps('lapsed'), hasLength(1));
      expect(_prefs(c).getString(plusLapsedKey), '1');
      _status = () => 'unlocked';
      await n.refresh();
      await _settled();
      await n.refresh();
      await _settled();
      expect(_steps('fixed'), hasLength(1));
      expect(_prefs(c).getString(plusLapsedKey), isNull);
    });

    test('a lapse the relay sees too (a Home bound to this Plus): Play\'s '
        'answer and the relay\'s count one fixed between them', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      final n = c.read(proBillingProvider.notifier);
      _status = () => 'locked';
      await n.refresh();
      _status = () => 'unlocked';
      await n.refresh();
      await _settled();
      expect(_steps('fixed'), hasLength(1));
      // The plan keeper's post then finds the Home paid again.
      expect(c.read(planFixedProvider)(), isFalse);
      expect(_steps('fixed'), hasLength(1));
    });

    test('a payment fixed in the grace period: Play never stopped listing '
        'the plan, so only the relay sees it, and it is counted once', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      expect(_steps('fixed'), isEmpty);
      expect(c.read(planFixedProvider)(), isTrue);
      expect(c.read(planFixedProvider)(), isFalse);
      await c.read(proBillingProvider.notifier).refresh();
      await _settled();
      expect(_steps('fixed'), hasLength(1));
    });

    test('a later recovery is counted again', () async {
      final c = await _start();
      await _settled();
      expect(plusFixedCounts(_prefs(c), _now), isTrue);
      expect(plusFixedCounts(_prefs(c), _now.add(const Duration(hours: 23))), isFalse);
      expect(plusFixedCounts(_prefs(c), _now.add(const Duration(days: 2))), isTrue);
      // A clock set back never silences it for good.
      expect(plusFixedCounts(_prefs(c), _now.subtract(const Duration(days: 30))), isTrue);
    });

    test('someone who never subscribed is not lapsed', () async {
      await _start();
      await _settled();
      expect(_steps('lapsed'), isEmpty);
    });
  });

  group('what Play says unasked', () {
    test('statusChanged is passed on every time, changed here or not', () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start();
      await _settled();
      expect(c.read(proPlayWordProvider), 0);
      await _fromKotlin('statusChanged', 'unlocked');
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(c.read(proKindProvider), ProKind.plus);
      expect(c.read(proPlayWordProvider), 1);
      await _fromKotlin('statusChanged', 'unlocked');
      await _settled();
      expect(c.read(proPlayWordProvider), 2);
      // Not a confirmed word: nothing.
      await _fromKotlin('statusChanged', 'error:network_error');
      await _fromKotlin('ackFailed', 'error');
      await _settled();
      expect(c.read(proPlayWordProvider), 2);
    });
  });

  group("the channel's purchase answer", () {
    test('a token with its product', () {
      expect(proPurchaseFrom({'token': 'tok', 'product': 'zigdash_plus'}), (
        token: 'tok',
        product: 'zigdash_plus',
      ));
      expect(proPurchaseFrom({'token': 'tok', 'product': 'zigdash_pro'})!.product, 'zigdash_pro');
    });

    test('no product, an empty one or junk reads as none (the server takes '
        'that as Pro)', () {
      expect(proPurchaseFrom({'token': 'tok'}), (token: 'tok', product: null));
      expect(proPurchaseFrom({'token': 'tok', 'product': ''})!.product, isNull);
      expect(proPurchaseFrom({'token': 'tok', 'product': 7})!.product, isNull);
    });

    test('no token is no purchase', () {
      expect(proPurchaseFrom(null), isNull);
      expect(proPurchaseFrom({}), isNull);
      expect(proPurchaseFrom({'token': '', 'product': 'zigdash_plus'}), isNull);
      expect(proPurchaseFrom({'token': 7, 'product': 'zigdash_plus'}), isNull);
    });

    test('outside a store build nothing is asked of the channel', () async {
      // proFlavor is fixed when the app is built, and this run is the foss
      // build: the Play branch's channel call is covered by the parse above.
      if (proSold) return;
      expect(await proPurchase(), isNull);
      expect(_calls['purchase'], isNull);
    });
  });

  group('a build that does not sell Plus (foss, App Store)', () {
    test('keeps today\'s contract: no plan, no kind, pro_owned as before',
        () async {
      _status = () => 'unlocked';
      _plan = () => 'plus';
      final c = await _start(plus: false);
      await _settled();
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_calls['plan'], isNull);
      expect(_prefs(c).getString(proOwnedKey), '1');
      expect(_prefs(c).getString(proKindKey), isNull);
      expect(_prefs(c).getString(proKindMigratedKey), isNull);
      expect(_prefs(c).getInt(plusSeenAtKey), isNull);
      expect(c.read(proKindProvider), ProKind.none);
      expect(c.read(plusPurchaseProvider), isNull);
      // Acknowledged this run: resumes stop asking, as today.
      final before = _calls['status']!;
      _resume();
      await _settled();
      expect(_calls['status'], before);
      expect(_calls['messages'], isNull);
    });

    test('no migration, and a cold start from pro_owned opens as today',
        () async {
      _status = () => 'error';
      final c = await _start(plus: false, prefs: {proOwnedKey: '1'});
      expect(c.read(proBillingProvider), ProStatus.unlocked);
      expect(_prefs(c).getString(proKindKey), isNull);
      expect(_prefs(c).getString(proKindMigratedKey), isNull);
    });

    test('buy sends the one-time arguments, never a plan', () async {
      Object? sent;
      _buy = (args) async {
        sent = args;
        return 'cancelled';
      };
      final c = await _start(plus: false);
      await _settled();
      await c.read(proBillingProvider.notifier).buy();
      expect(sent, {'offerId': null, 'priceMicros': null});
      expect(_steps('unlock_tapped').single, isNot(contains('plan')));
      expect(_steps('unlock_tapped').single, contains('sale: no'));
    });

    test('the default build is not a Plus build', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(proPlusBuildProvider), proFlavor == 'play');
    });
  });
}
