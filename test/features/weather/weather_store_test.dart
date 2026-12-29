import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/automations_repo.dart' show Town;
import 'package:zigdash/features/weather/weather_source.dart';
import 'package:zigdash/features/weather/weather_store.dart';

final _forecast = parseCompact(
  File('test/features/weather/fixtures/met_compact.json').readAsStringSync(),
  (_) => Duration.zero,
);

const _london = Town(name: 'London, GB', lat: 51.5, lon: -0.12);
const _haifa = Town(name: 'Haifa, IL', lat: 32.79, lon: 34.99);

DateTime _t(String iso) => DateTime.parse(iso);
final _now = _t('2026-12-27T17:30:00Z');

WeatherCache _cacheOf(Town town, {required String fetched, String? expires}) => WeatherCache(
      lat: town.lat,
      lon: town.lon,
      forecast: _forecast,
      fetchedAt: _t(fetched),
      lastModified: 'Sun, 27 Dec 2026 17:24:03 GMT',
      expires: expires == null ? null : _t(expires),
    );

void main() {
  late SharedPreferences prefs;
  late WeatherStore store;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = WeatherStore(prefs);
  });

  test('off by default, no town; on and town per Home under their keys', () async {
    expect(store.isOn('c1'), isFalse);
    expect(store.town('c1'), isNull);
    await store.setOn('c1', true);
    await store.setTown('c1', _london);
    expect(prefs.getBool('weather.on.c1'), isTrue);
    expect(prefs.getString('weather.town.c1'), contains('London, GB'));
    expect(store.isOn('c2'), isFalse);
    final t = WeatherStore(prefs).town('c1')!;
    expect((t.name, t.lat, t.lon), ('London, GB', 51.5, -0.12));
  });

  test('the cache reads back, Last-Modified exactly as received', () async {
    await store.setTown('c1', _london);
    await store.setCache('c1', _cacheOf(_london, fetched: '2026-12-27T17:30:00Z', expires: '2026-12-27T17:58:12Z'));
    expect(prefs.containsKey('weather.cache.c1'), isTrue);
    final c = WeatherStore(prefs).cache('c1')!;
    expect(c.lastModified, 'Sun, 27 Dec 2026 17:24:03 GMT');
    expect(c.expires, _t('2026-12-27T17:58:12Z'));
    expect(c.fetchedAt, _t('2026-12-27T17:30:00Z'));
    expect(c.forecast.hours, hasLength(36));
    expect(c.forecast.highs, _forecast.highs);
    expect(weatherNow(c.forecast, _t('2026-12-27T19:20:00Z'))!.temperature, 10.0);
  });

  test('a changed town reads an empty cache', () async {
    await store.setTown('c1', _london);
    await store.setCache('c1', _cacheOf(_london, fetched: '2026-12-27T17:30:00Z'));
    await store.setTown('c1', _haifa);
    expect(store.cache('c1'), isNull);
    expect(weatherMayFetch(now: _t('2026-12-27T17:31:00Z'), cache: store.cache('c1')), isTrue);
    // The same coordinates under another name are the same town.
    await store.setTown('c1', const Town(name: 'London', lat: 51.5, lon: -0.12));
    expect(store.cache('c1'), isNotNull);
  });

  test('a hold outlasts a town change and a new store object', () async {
    await store.setTown('c1', _london);
    await store.hold(_t('2026-12-27T20:30:00Z'), now: _now);
    await store.setTown('c1', _haifa);
    final again = WeatherStore(prefs);
    expect(again.holdUntil(_now), _t('2026-12-27T20:30:00Z'));
    final at18 = _t('2026-12-27T18:00:00Z'), at2030 = _t('2026-12-27T20:30:00Z');
    expect(weatherMayFetch(now: at18, cache: again.cache('c1'), holdUntil: again.holdUntil(at18)), isFalse);
    expect(weatherMayFetch(now: at2030, cache: again.cache('c1'), holdUntil: again.holdUntil(at2030)), isTrue);
  });

  test('a shorter hold does not shorten a longer one', () async {
    await store.hold(_t('2026-12-28T17:30:00Z'), now: _now);
    await store.hold(_t('2026-12-27T20:30:00Z'), now: _now);
    expect(store.holdUntil(_now), _t('2026-12-28T17:30:00Z'));
  });

  test('a hold more than 24 hours ahead (a wrong clock) is none, and a new hold replaces it', () async {
    await prefs.setString('weather.hold_until', '2027-12-27T17:30:00.000Z');
    expect(store.holdUntil(_now), isNull);
    expect(weatherMayFetch(now: _now, holdUntil: _t('2027-12-27T17:30:00Z')), isTrue);
    // Exactly 24 hours, a 403's hold, still holds.
    expect(weatherMayFetch(now: _now, holdUntil: _now.add(weatherHoldBlocked)), isFalse);
    await store.hold(_t('2026-12-27T20:30:00Z'), now: _now);
    expect(store.holdUntil(_now), _t('2026-12-27T20:30:00Z'));
  });

  test('a non-finite stored coordinate reads as no town and no cache', () async {
    await prefs.setString('weather.town.c1', '{"name":"X","lat":1e999,"lon":0.0}');
    expect(store.town('c1'), isNull);
    await store.setTown('c1', _london);
    await prefs.setString('weather.cache.c1',
        _cacheOf(_london, fetched: '2026-12-27T17:30:00Z').encode().replaceFirst('"lat":51.5', '"lat":-1e999'));
    expect(WeatherCache.decode(prefs.getString('weather.cache.c1')), isNull);
    expect(store.cache('c1'), isNull);
  });

  test('removing a Home removes its three keys and keeps the phone\'s hold and other Homes', () async {
    for (final id in ['c1', 'c2']) {
      await store.setOn(id, true);
      await store.setTown(id, _london);
      await store.setCache(id, _cacheOf(_london, fetched: '2026-12-27T17:30:00Z'));
    }
    await store.hold(_t('2026-12-27T20:30:00Z'), now: _now);
    await store.setFahrenheit(false);
    await forgetHomeWeather(prefs, 'c1');
    expect(store.fahrenheit, isFalse, reason: 'the unit is the phone\'s');
    expect(prefs.getKeys().where((k) => k.endsWith('.c1')), isEmpty);
    expect(prefs.getKeys(), containsAll(['weather.on.c2', 'weather.town.c2', 'weather.cache.c2', 'weather.hold_until']));
  });

  test('a corrupt town or cache reads as none', () async {
    await prefs.setString('weather.town.c1', '{not json');
    expect(store.town('c1'), isNull);
    await store.setTown('c1', _london);
    await prefs.setString('weather.cache.c1', '{"lat":51.5,"lon":-0.12}');
    expect(store.cache('c1'), isNull);
    await prefs.setString('weather.hold_until', 'soon');
    expect(store.holdUntil(_now), isNull);
  });

  group('may a fetch start', () {
    final cache = _cacheOf(_london, fetched: '2026-12-27T17:30:00Z', expires: '2026-12-27T17:58:00Z');

    test('at once with no cache', () {
      expect(weatherMayFetch(now: _t('2026-12-27T17:30:00Z')), isTrue);
    });

    test('only when past Expires AND 3 hours since the last fetch', () {
      // Past Expires, under 3 h.
      expect(weatherMayFetch(now: _t('2026-12-27T20:29:59Z'), cache: cache), isFalse);
      expect(weatherMayFetch(now: _t('2026-12-27T20:30:00Z'), cache: cache), isTrue);
      // 3 h passed, Expires not yet.
      final later = _cacheOf(_london, fetched: '2026-12-27T17:30:00Z', expires: '2026-12-27T21:00:00Z');
      expect(weatherMayFetch(now: _t('2026-12-27T20:45:00Z'), cache: later), isFalse);
      expect(weatherMayFetch(now: _t('2026-12-27T21:00:00Z'), cache: later), isTrue);
    });

    test('a 304 counts as a fetch', () {
      final after304 = cache.notModified(_t('2026-12-27T20:50:00Z'), _t('2026-12-27T20:30:00Z'));
      expect(after304.lastModified, cache.lastModified);
      expect(after304.forecast, same(cache.forecast));
      expect(weatherMayFetch(now: _t('2026-12-27T21:00:00Z'), cache: after304), isFalse);
      expect(weatherMayFetch(now: _t('2026-12-27T23:30:00Z'), cache: after304), isTrue);
    });

    test('never during a hold, even with no cache', () {
      expect(weatherMayFetch(now: _t('2026-12-27T18:00:00Z'), holdUntil: _t('2026-12-28T17:30:00Z')), isFalse);
    });

    test('a fetch after now (a wrong clock) does not hold the next one back', () {
      final ahead = _cacheOf(_london, fetched: '2027-06-01T12:00:00Z', expires: '2026-12-27T17:58:00Z');
      expect(weatherMayFetch(now: _t('2026-12-27T18:00:00Z'), cache: ahead), isTrue);
      // Expires still counts.
      expect(weatherMayFetch(now: _t('2026-12-27T17:40:00Z'), cache: ahead), isFalse);
    });

    test('not within 30 minutes of a timeout or a 5xx', () {
      final retry = WeatherRetry(_t('2026-12-27T17:30:00Z').add(weatherRetryAfter)).notBefore;
      expect(weatherMayFetch(now: _t('2026-12-27T17:59:59Z'), retryNotBefore: retry), isFalse);
      expect(weatherMayFetch(now: _t('2026-12-27T18:00:00Z'), retryNotBefore: retry), isTrue);
    });

    test('a retry set by a clock that ran ahead does not hold the next fetch back', () {
      // Set while the phone thought it was a day later; the clock was then put right.
      final retry = _t('2026-12-28T18:30:00Z');
      expect(weatherMayFetch(now: _t('2026-12-27T18:00:00Z'), retryNotBefore: retry), isTrue);
      // Exactly the wait ahead is a real retry.
      expect(
        weatherMayFetch(now: _t('2026-12-27T18:00:00Z'), retryNotBefore: _t('2026-12-27T18:30:00Z')),
        isFalse,
      );
    });
  });
}
