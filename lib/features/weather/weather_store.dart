/// The weather card's keys on the phone (docs/design/weather-card.md,
/// "Switching it on", "Data"): three per Home, never written to the hub,
/// and one hold and one unit per phone. Plus the rule for when a fetch may start.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../engine/automations_repo.dart' show Town;
import 'weather_source.dart';

String weatherOnKey(String connectionId) => 'weather.on.$connectionId';
String weatherTownKey(String connectionId) => 'weather.town.$connectionId';
String weatherCacheKey(String connectionId) => 'weather.cache.$connectionId';

/// One per phone: after a 429 or 403 no Home fetches until then, whatever
/// the trigger (a town change, a restart).
const weatherHoldKey = 'weather.hold_until';

/// One per phone, for every Home's card: true for °F, false for °C. Not
/// there until the user picks one: then the phone's region decides.
const weatherFahrenheitKey = 'weather.fahrenheit';

/// No two fetches of a town closer than this, a 304 counting as a fetch
/// (MET's `Expires` is only 10–30 minutes ahead).
const weatherFloor = Duration(hours: 3);

/// A Home's kept forecast, for the town at [lat], [lon].
class WeatherCache {
  const WeatherCache({
    required this.lat,
    required this.lon,
    required this.forecast,
    required this.fetchedAt,
    this.lastModified,
    this.expires,
  });

  final double lat;
  final double lon;
  final WeatherForecast forecast;

  /// When it was last fetched, a 304 included.
  final DateTime fetchedAt;

  /// `Last-Modified` exactly as received.
  final String? lastModified;
  final DateTime? expires;

  /// A 304's update: same data, new [expires], fetched again at [at].
  WeatherCache notModified(DateTime? expires, DateTime at) => WeatherCache(
        lat: lat,
        lon: lon,
        forecast: forecast,
        fetchedAt: at,
        lastModified: lastModified,
        expires: expires ?? this.expires,
      );

  /// Whether this cache is [town]'s: same coordinates, as sent.
  bool isFor(Town town) => weatherCoord(town.lat) == weatherCoord(lat) && weatherCoord(town.lon) == weatherCoord(lon);

  String encode() => jsonEncode({
        'lat': lat,
        'lon': lon,
        'fetched': fetchedAt.toUtc().toIso8601String(),
        if (lastModified != null) 'lastModified': lastModified,
        if (expires != null) 'expires': expires!.toUtc().toIso8601String(),
        ...forecast.toJson(),
      });

  static WeatherCache? decode(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final forecast = WeatherForecast.fromJson(j);
      final fetched = DateTime.tryParse('${j['fetched']}');
      final lat = j['lat'], lon = j['lon'];
      if (forecast == null || fetched == null || lat is! num || lon is! num) return null;
      if (!lat.isFinite || !lon.isFinite) return null;
      final lm = j['lastModified'];
      return WeatherCache(
        lat: lat.toDouble(),
        lon: lon.toDouble(),
        forecast: forecast,
        fetchedAt: fetched.toUtc(),
        lastModified: lm is String ? lm : null,
        expires: j['expires'] == null ? null : DateTime.tryParse('${j['expires']}')?.toUtc(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Reads and writes the weather keys.
class WeatherStore {
  WeatherStore(this._prefs);
  final SharedPreferences _prefs;

  bool isOn(String connectionId) => _prefs.getBool(weatherOnKey(connectionId)) ?? false;
  Future<void> setOn(String connectionId, bool on) => _prefs.setBool(weatherOnKey(connectionId), on);

  /// The Home's town for weather; null until one is picked ("first time").
  Town? town(String connectionId) {
    final raw = _prefs.getString(weatherTownKey(connectionId));
    if (raw == null) return null;
    try {
      final town = Town.fromJson(jsonDecode(raw));
      return town != null && town.lat.isFinite && town.lon.isFinite ? town : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> setTown(String connectionId, Town town) =>
      _prefs.setString(weatherTownKey(connectionId), jsonEncode(town.toJson()));

  /// The Home's cache, or null when there is none or it is another town's:
  /// a changed town reads as empty.
  WeatherCache? cache(String connectionId) {
    final town = this.town(connectionId);
    final cache = WeatherCache.decode(_prefs.getString(weatherCacheKey(connectionId)));
    if (town == null || cache == null || !cache.isFor(town)) return null;
    return cache;
  }

  Future<void> setCache(String connectionId, WeatherCache cache) =>
      _prefs.setString(weatherCacheKey(connectionId), cache.encode());

  /// The unit picked on this phone; null until one is.
  bool? get fahrenheit => _prefs.getBool(weatherFahrenheitKey);
  Future<void> setFahrenheit(bool on) => _prefs.setBool(weatherFahrenheitKey, on);

  /// The stored hold, or null when there is none or it is more than 24
  /// hours after [now] (stored while the phone's clock was wrong).
  DateTime? holdUntil(DateTime now) {
    final raw = _prefs.getString(weatherHoldKey);
    return weatherHoldAt(raw == null ? null : DateTime.tryParse(raw)?.toUtc(), now);
  }

  /// Holds every fetch on this phone until [until], or the later hold
  /// already stored.
  Future<void> hold(DateTime until, {required DateTime now}) async {
    final known = holdUntil(now);
    if (known != null && !until.isAfter(known)) return;
    await _prefs.setString(weatherHoldKey, until.toUtc().toIso8601String());
  }
}

/// Removes a deleted Home's three weather keys. The hold and the unit are
/// the phone's and stay.
Future<void> forgetHomeWeather(SharedPreferences prefs, String connectionId) async {
  for (final k in [weatherOnKey(connectionId), weatherTownKey(connectionId), weatherCacheKey(connectionId)]) {
    if (prefs.containsKey(k)) await prefs.remove(k);
  }
}

/// [hold] unless it lies further after [now] than any hold MET gives (24
/// hours): the phone's clock was wrong when it was stored.
DateTime? weatherHoldAt(DateTime? hold, DateTime now) =>
    hold == null || hold.isAfter(now.add(weatherHoldBlocked)) ? null : hold;

/// Whether a fetch may start at [now]: never before [holdUntil] (429/403)
/// or [retryNotBefore] (the 30 minutes after a timeout or a 5xx, kept by the
/// caller in memory: it holds across a resume, not an app restart); then
/// at once with no [cache], else only when it is past its `Expires` AND
/// [weatherFloor] has passed since it was fetched. A hold more than 24
/// hours ahead, a retry more than [weatherRetryAfter] ahead, or a fetch
/// after [now], is the phone's clock having been wrong, and counts as none.
bool weatherMayFetch({
  required DateTime now,
  WeatherCache? cache,
  DateTime? holdUntil,
  DateTime? retryNotBefore,
}) {
  final hold = weatherHoldAt(holdUntil, now);
  if (hold != null && now.isBefore(hold)) return false;
  // A retry further ahead than the wait itself was set by a wrong clock.
  if (retryNotBefore != null &&
      now.isBefore(retryNotBefore) &&
      !retryNotBefore.isAfter(now.add(weatherRetryAfter))) {
    return false;
  }
  if (cache == null) return true;
  final expires = cache.expires;
  if (expires != null && now.isBefore(expires)) return false;
  if (cache.fetchedAt.isAfter(now)) return true;
  return now.difference(cache.fetchedAt) >= weatherFloor;
}
