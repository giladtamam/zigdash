// The weather provider's fetch rules (docs/design/weather-card.md, "Data",
// "Tests: Fetch rules"). A fake fetcher stands in for MET: no test calls it.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/engine/automations_repo.dart' show Town;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/weather/weather_provider.dart';
import 'package:zigdash/features/weather/weather_source.dart';
import 'package:zigdash/features/weather/weather_store.dart';

final _forecast = parseCompact(
  File('test/features/weather/fixtures/met_compact.json').readAsStringSync(),
  (_) => Duration.zero,
);

const _london = Town(name: 'London, GB', lat: 51.5, lon: -0.12);
const _haifa = Town(name: 'Haifa, IL', lat: 32.79, lon: 34.99);
final _start = DateTime.utc(2026, 12, 27, 17, 30);

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

/// Always waits [wait] seconds on a tick.
class _Random implements Random {
  _Random(this.wait);
  final int wait;
  int? max;
  @override
  int nextInt(int max) {
    this.max = max;
    return wait;
  }

  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

/// Stands in for MET: records each ask, answers from [answers] (a
/// Completer's future holds the answer back) or with a fresh forecast.
class _Met {
  final asked = <(double, double, String?)>[];
  final answers = <FutureOr<WeatherAnswer> Function(DateTime now)>[];

  Future<WeatherAnswer> call({required double lat, required double lon, required DateTime now, String? lastModified}) async {
    asked.add((lat, lon, lastModified));
    if (answers.isNotEmpty) return answers.removeAt(0)(now);
    return WeatherData(_forecast, lastModified: 'Sun, 27 Dec 2026 17:24:03 GMT', expires: now.add(const Duration(minutes: 20)));
  }
}

/// A store whose cache write fails, as a full disk would.
class _BrokenStore extends WeatherStore {
  _BrokenStore(super.prefs);
  var writes = 0;

  @override
  Future<void> setCache(String connectionId, WeatherCache cache) async {
    writes++;
    throw const FileSystemException('disk full');
  }
}

const _order = [AppLifecycleState.resumed, AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];

/// Walks the app's lifecycle to [to] one step at a time, as a phone does.
void _life(AppLifecycleState to) {
  final b = WidgetsBinding.instance;
  var i = _order.indexOf(b.lifecycleState ?? AppLifecycleState.resumed);
  if (b.lifecycleState == null) b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final j = _order.indexOf(to);
  while (i != j) {
    i += i < j ? 1 : -1;
    b.handleAppLifecycleStateChanged(_order[i]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late WeatherStore store;
  late _Met met;
  late _Sink sink;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = WeatherStore(prefs);
    met = _Met();
    sink = _Sink();
    _life(AppLifecycleState.resumed);
  });

  Future<void> on(Town town) async {
    await store.setTown('c1', town);
    await store.setOn('c1', true);
  }

  WeatherCache cacheOf(Town town, {required Duration ago, Duration? expiresIn}) => WeatherCache(
        lat: town.lat,
        lon: town.lon,
        forecast: _forecast,
        fetchedAt: _start.subtract(ago),
        lastModified: 'Sun, 27 Dec 2026 14:00:00 GMT',
        expires: _start.add(expiresIn ?? -ago + const Duration(minutes: 20)),
      );

  ProviderContainer container(FakeAsync async, {_Random? random, Duration zone = Duration.zero, WeatherStore? weatherStore}) {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (weatherStore != null) weatherStoreProvider.overrideWithValue(weatherStore),
      weatherFetchProvider.overrideWithValue(met.call),
      weatherClockProvider.overrideWithValue(() => _start.add(async.elapsed)),
      weatherRandomProvider.overrideWithValue(random ?? _Random(0)),
      weatherOffsetProvider.overrideWithValue((_) => zone),
      analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  test('the state is there at once from the kept cache, before any fetch', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 1)));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      final v = sub.read();
      expect(v.on, isTrue);
      expect(v.town!.name, 'London, GB');
      expect(v.forecast!.hours, hasLength(36));
      expect(v.at, _start);
      async.elapse(Duration.zero);
      expect(met.asked, isEmpty, reason: 'fetched an hour ago: the 3 h floor holds');
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('first listen with no cache asks at once and keeps the answer', () async {
    await on(_london);
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      expect(sub.read().forecast, isNull);
      async.elapse(Duration.zero);
      expect(met.asked, [(51.5, -0.12, null)]);
      expect(sub.read().forecast!.hours, hasLength(36));
      expect(store.cache('c1')!.lastModified, 'Sun, 27 Dec 2026 17:24:03 GMT');
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('nothing is asked with the switch off or before a town is picked', () async {
    await store.setOn('c1', true); // on, but no town: cannot happen through the row
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(const Duration(hours: 4));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      sub.close();
      async.elapse(Duration.zero);
    });
    await store.setTown('c1', _london);
    await store.setOn('c1', false);
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(const Duration(hours: 4));
      sub.close();
      async.elapse(Duration.zero);
    });
    expect(met.asked, isEmpty);
  });

  test('resume asks at once; never while paused, not even on the tick', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 4)));
    _life(AppLifecycleState.paused);
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(const Duration(hours: 2));
      expect(met.asked, isEmpty, reason: 'the app is not in use');
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1), reason: 'at once, no wait');
      expect(met.asked.single.$3, 'Sun, 27 Dec 2026 14:00:00 GMT', reason: 'Last-Modified sent back');
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('a resume before the 3 h floor asks nothing', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 1)));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, isEmpty);
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('the 30-minute tick moves "now" and asks after its random wait, of at most 10 minutes', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 2, minutes: 50)));
    final random = _Random(300);
    fakeAsync((async) {
      final c = container(async, random: random);
      final seen = <DateTime>[];
      final sub = c.listen(weatherProvider('c1'), (_, v) => seen.add(v.at));
      async.elapse(Duration.zero);
      expect(met.asked, isEmpty, reason: '2 h 50 after the last fetch');
      async.elapse(const Duration(minutes: 30));
      expect(seen, contains(_start.add(const Duration(minutes: 30))));
      expect(random.max, 601, reason: '0 to 10 minutes, in seconds');
      async.elapse(const Duration(seconds: 299));
      expect(met.asked, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(met.asked, hasLength(1));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('a town change asks at once for the new town', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 1)));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, isEmpty);
      c.read(weatherSettingsProvider('c1').notifier).setTown(_haifa);
      async.elapse(Duration.zero);
      expect(met.asked, [(32.79, 34.99, null)], reason: "a changed town starts empty: no London's Last-Modified");
      expect(sub.read().town!.name, 'Haifa, IL');
      expect(sub.read().forecast, isNotNull);
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test("an answer for the town left behind, arriving after the new town's, is not kept as the new town's", () async {
    await on(_london);
    fakeAsync((async) {
      // Made in the fake zone, so its answer comes with async.elapse.
      final london = Completer<WeatherAnswer>();
      met.answers.add((_) => london.future);
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, [(51.5, -0.12, null)]);
      c.read(weatherSettingsProvider('c1').notifier).setTown(_haifa);
      async.elapse(Duration.zero);
      expect(met.asked.last, (32.79, 34.99, null), reason: "Haifa's own fetch, answered first");
      expect(WeatherCache.decode(prefs.getString(weatherCacheKey('c1')))!.isFor(_haifa), isTrue);
      london.complete(WeatherData(_forecast, lastModified: 'London', expires: _start));
      async.elapse(Duration.zero);
      final kept = WeatherCache.decode(prefs.getString(weatherCacheKey('c1')))!;
      expect(kept.isFor(_haifa), isTrue, reason: "London's late answer must not replace Haifa's");
      expect(kept.lastModified, 'Sun, 27 Dec 2026 17:24:03 GMT');
      expect(sub.read().town!.name, 'Haifa, IL');
      expect(sub.read().cache!.isFor(_haifa), isTrue);
      expect(met.asked, hasLength(2));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test("a 304 for the town left behind, arriving after the new town's answer, is not kept", () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 4)));
    fakeAsync((async) {
      // Made in the fake zone, so its answer comes with async.elapse.
      final london = Completer<WeatherAnswer>();
      met.answers.add((_) => london.future);
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, [(51.5, -0.12, 'Sun, 27 Dec 2026 14:00:00 GMT')]);
      c.read(weatherSettingsProvider('c1').notifier).setTown(_haifa);
      async.elapse(Duration.zero);
      expect(met.asked.last, (32.79, 34.99, null));
      london.complete(WeatherNotModified(expires: _start.add(const Duration(minutes: 15))));
      async.elapse(Duration.zero);
      final kept = WeatherCache.decode(prefs.getString(weatherCacheKey('c1')))!;
      expect(kept.isFor(_haifa), isTrue, reason: "London's late 304 must not bring London's data back");
      expect(sub.read().cache!.isFor(_haifa), isTrue);
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('a card that comes back while a fetch runs shows its answer; MET is asked once', () async {
    await on(_london);
    fakeAsync((async) {
      // Made in the fake zone, so its answer comes with async.elapse.
      final answer = Completer<WeatherAnswer>();
      met.answers.add((_) => answer.future);
      final c = container(async);
      final first = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      first.close();
      async.elapse(Duration.zero);
      expect(debugWeatherObservers, 0, reason: 'the first card is gone');
      final again = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(again.read().forecast, isNull);
      answer.complete(WeatherData(_forecast, lastModified: 'Sun, 27 Dec 2026 17:24:03 GMT', expires: _start));
      async.elapse(Duration.zero);
      expect(again.read().forecast!.hours, hasLength(36), reason: 'the answer is in the store: the new card shows it');
      expect(met.asked, hasLength(1));
      again.close();
      async.elapse(Duration.zero);
    });
  });

  test("a town change while a card that came back waits on the fetch: the new town is asked, the old answer shows nothing",
      () async {
    await on(_london);
    fakeAsync((async) {
      // Made in the fake zone, so their answers come with async.elapse.
      final london = Completer<WeatherAnswer>();
      final haifa = Completer<WeatherAnswer>();
      met.answers
        ..add((_) => london.future)
        ..add((_) => haifa.future);
      final c = container(async);
      final first = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      first.close();
      async.elapse(Duration.zero);
      final again = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1), reason: 'the second card waits on London');
      c.read(weatherSettingsProvider('c1').notifier).setTown(_haifa);
      async.elapse(Duration.zero);
      expect(met.asked, [(51.5, -0.12, null), (32.79, 34.99, null)], reason: 'Haifa gets its own fetch');
      london.complete(WeatherData(_forecast, lastModified: 'London', expires: _start));
      async.elapse(Duration.zero);
      expect(again.read().town!.name, 'Haifa, IL');
      expect(again.read().forecast, isNull, reason: "London's answer shows nothing under Haifa");
      expect(prefs.getString(weatherCacheKey('c1')), isNull, reason: "London's answer is not kept");
      haifa.complete(WeatherData(_forecast, lastModified: 'Haifa', expires: _start));
      async.elapse(Duration.zero);
      expect(again.read().cache!.isFor(_haifa), isTrue);
      expect(again.read().cache!.lastModified, 'Haifa');
      expect(met.asked, hasLength(2));
      again.close();
      async.elapse(Duration.zero);
    });
  });

  test('London, Haifa, London again while London is in flight: London is asked once, its answer shown', () async {
    await on(_london);
    fakeAsync((async) {
      // Made in the fake zone, so its answer comes with async.elapse.
      final london = Completer<WeatherAnswer>();
      met.answers.add((_) => london.future);
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      final settings = c.read(weatherSettingsProvider('c1').notifier);
      settings.setTown(_haifa);
      async.elapse(Duration.zero);
      settings.setTown(_london);
      async.elapse(Duration.zero);
      expect(met.asked, [(51.5, -0.12, null), (32.79, 34.99, null)], reason: 'London once, while its fetch runs');
      expect(sub.read().forecast, isNull, reason: "Haifa's answer is not London's");
      london.complete(WeatherData(_forecast, lastModified: 'London', expires: _start));
      async.elapse(Duration.zero);
      expect(sub.read().town!.name, 'London, GB');
      expect(sub.read().cache!.isFor(_london), isTrue);
      expect(sub.read().cache!.lastModified, 'London');
      expect(sub.read().forecast!.hours, hasLength(36));
      expect(met.asked, hasLength(2));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('a store write that fails: asked once, no error, not again before 30 minutes', () async {
    await on(_london);
    final broken = _BrokenStore(prefs);
    fakeAsync((async) {
      final c = container(async, weatherStore: broken);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      expect(broken.writes, 1);
      async.elapse(const Duration(minutes: 1));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1), reason: 'the next resume waits 30 minutes, as after a timeout');
      async.elapse(const Duration(minutes: 30));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(2));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('a 429 holds every trigger: a town change and a restart ask nothing', () async {
    await on(_london);
    met.answers.add((now) => WeatherHold(now.add(weatherHoldBusy)));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      c.read(weatherSettingsProvider('c1').notifier).setTown(_haifa);
      async.elapse(Duration.zero);
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(const Duration(hours: 2));
      sub.close();
      async.elapse(Duration.zero);
    });
    // A restart: a new process, the stored hold.
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(const Duration(hours: 2, minutes: 50));
      expect(met.asked, hasLength(1));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('after a timeout, not before 30 minutes, also on resume', () async {
    await on(_london);
    met.answers.add((now) => WeatherRetry(now.add(weatherRetryAfter)));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      async.elapse(const Duration(minutes: 20));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      async.elapse(const Duration(minutes: 11));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(2));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test('the observer and the tick exist only while something listens', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 1)));
    fakeAsync((async) {
      final c = container(async);
      expect(async.periodicTimerCount, 0);
      expect(debugWeatherObservers, 0);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(async.periodicTimerCount, 1);
      expect(debugWeatherObservers, 1);
      sub.close();
      async.elapse(Duration.zero);
      expect(async.periodicTimerCount, 0);
      expect(debugWeatherObservers, 0, reason: 'the lifecycle observer went with the listener');
      expect(async.pendingTimers, isEmpty);
      async.elapse(const Duration(hours: 5));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, isEmpty, reason: 'no one listens: no resume, no tick');
    });
  });

  test("the tick's random wait goes with the last listener: nothing is asked after", () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 2, minutes: 50)));
    fakeAsync((async) {
      final c = container(async, random: _Random(300));
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(const Duration(minutes: 30));
      expect(met.asked, isEmpty, reason: 'the tick waits 5 minutes');
      sub.close();
      async.elapse(Duration.zero);
      expect(async.pendingTimers, isEmpty, reason: 'the random wait was cancelled');
      async.elapse(const Duration(minutes: 10));
      expect(met.asked, isEmpty);
    });
  });

  test('a 203 and a 403 are counted once per process per local day, values only', () async {
    await on(_london);
    met.answers
      ..add((now) => WeatherData(_forecast, expires: now, deprecated: true))
      ..add((now) => WeatherData(_forecast, expires: now, deprecated: true))
      ..add((now) => WeatherHold(now.add(weatherHoldBlocked), blocked: true));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      async.elapse(const Duration(hours: 3, minutes: 1));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(2));
      async.elapse(const Duration(hours: 3, minutes: 1));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(3));
      sub.close();
      async.elapse(Duration.zero);
    });
    final weather = [for (final e in sink.sent) if (e.$1 == 'weather_source') e.$2];
    expect(weather, [
      {'issue': 'deprecated'},
      {'issue': 'blocked'},
    ]);
    expect(store.holdUntil(_start.add(const Duration(hours: 7))), isNotNull, reason: 'the 403 holds this phone');
  });

  test('a 304 keeps the data, takes the new Expires and counts for the floor', () async {
    await on(_london);
    await store.setCache('c1', cacheOf(_london, ago: const Duration(hours: 4)));
    met.answers.add((now) => WeatherNotModified(expires: now.add(const Duration(minutes: 15))));
    fakeAsync((async) {
      final c = container(async);
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      final kept = store.cache('c1')!;
      expect(kept.fetchedAt, _start);
      expect(kept.lastModified, 'Sun, 27 Dec 2026 14:00:00 GMT');
      expect(sub.read().forecast!.hours, hasLength(36));
      async.elapse(const Duration(hours: 1));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(1));
      sub.close();
      async.elapse(Duration.zero);
    });
  });

  test("a 203 is counted again on the next local day, in the phone's zone", () async {
    await on(_london);
    for (var i = 0; i < 3; i++) {
      met.answers.add((now) => WeatherData(_forecast, expires: now, deprecated: true));
    }
    // UTC+5: 17:30 UTC is 22:30 local; 20:31 UTC is 01:31 the next day.
    fakeAsync((async) {
      final c = container(async, zone: const Duration(hours: 5));
      final sub = c.listen(weatherProvider('c1'), (_, _) {});
      async.elapse(Duration.zero);
      async.elapse(const Duration(hours: 3, minutes: 1));
      _life(AppLifecycleState.paused);
      _life(AppLifecycleState.resumed);
      async.elapse(Duration.zero);
      expect(met.asked, hasLength(2));
      sub.close();
      async.elapse(Duration.zero);
    });
    final weather = [for (final e in sink.sent) if (e.$1 == 'weather_source') e.$2['issue']];
    expect(weather, ['deprecated', 'deprecated']);
  });
}
