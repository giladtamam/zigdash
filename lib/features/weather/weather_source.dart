/// The weather card's source (docs/design/weather-card.md, "The source",
/// "Data", "The request"): MET Norway's Locationforecast 2.0 compact answer,
/// asked by the phone directly, parsed into the small shape kept on the
/// phone, and the pure answers to "what is shown now".
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// How many hourly entries are kept: a day and a half.
const weatherHoursKept = 36;

/// How many local dates get a highest temperature: today, tomorrow and the
/// day after, so "Tomorrow" survives one midnight between fetches.
const weatherDaysKept = 3;

/// An entry older than this is not shown as "now".
const weatherNowMaxAge = Duration(hours: 2);

/// The phone's offset from UTC at an instant. Passed in so tests fix the
/// zone; the app uses [localUtcOffset].
typedef UtcOffset = Duration Function(DateTime utc);

Duration localUtcOffset(DateTime utc) => utc.toLocal().timeZoneOffset;

/// One hour of the forecast: [time] in UTC, [temperature] in °C,
/// [humidity] in percent, [symbol] MET's code for the next hour, trimmed.
class WeatherHour {
  const WeatherHour({required this.time, required this.temperature, this.humidity, this.symbol});
  final DateTime time;
  final double temperature;
  final double? humidity;
  final String? symbol;

  Map<String, Object?> toJson() => {
        't': time.toUtc().toIso8601String(),
        'c': temperature,
        if (humidity != null) 'h': humidity,
        if (symbol != null) 's': symbol,
      };

  static WeatherHour? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = DateTime.tryParse('${j['t']}');
    final c = j['c'];
    if (t == null || c is! num) return null;
    final h = j['h'];
    final s = j['s'];
    return WeatherHour(
      time: t.toUtc(),
      temperature: c.toDouble(),
      humidity: h is num ? h.toDouble() : null,
      symbol: s is String ? s : null,
    );
  }
}

/// The kept shape: the hourly entries, oldest first, and the highest
/// temperature per local date ("2026-12-28").
class WeatherForecast {
  const WeatherForecast({required this.hours, required this.highs});
  final List<WeatherHour> hours;
  final Map<String, double> highs;

  Map<String, Object?> toJson() => {
        'hours': [for (final h in hours) h.toJson()],
        'highs': highs,
      };

  static WeatherForecast? fromJson(Object? j) {
    if (j is! Map || j['hours'] is! List || j['highs'] is! Map) return null;
    final hours = [
      for (final h in j['hours'] as List) ?WeatherHour.fromJson(h),
    ]..sort((a, b) => a.time.compareTo(b.time));
    return WeatherForecast(hours: hours, highs: {
      for (final e in (j['highs'] as Map).entries)
        if (e.value is num) '${e.key}': (e.value as num).toDouble(),
    });
  }
}

/// [utc]'s date in the phone's zone, as "2026-12-28".
String weatherLocalDate(DateTime utc, UtcOffset offset) {
  final u = utc.toUtc();
  final l = u.add(offset(u));
  return _date(l.year, l.month, l.day);
}

String _date(int y, int m, int d) {
  final n = DateTime.utc(y, m, d);
  return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// A compact answer's body as the kept shape: the first [weatherHoursKept]
/// entries that have a next hour, and the highest temperature of every entry
/// on each of the first [weatherDaysKept] local dates. Throws a
/// [FormatException] when the body isn't a forecast.
WeatherForecast parseCompact(String body, UtcOffset offset) {
  final json = jsonDecode(body);
  final series = (json is Map && json['properties'] is Map)
      ? (json['properties'] as Map)['timeseries']
      : null;
  if (series is! List) throw const FormatException('no timeseries');
  final hours = <WeatherHour>[];
  final highs = <String, double>{};
  for (final e in series) {
    if (e is! Map) continue;
    final time = DateTime.tryParse('${e['time']}')?.toUtc();
    final data = e['data'];
    if (time == null || data is! Map) continue;
    final details = _at(data, ['instant', 'details']);
    final temp = details is Map ? details['air_temperature'] : null;
    if (temp is! num) continue;
    final date = weatherLocalDate(time, offset);
    if (highs.containsKey(date) || highs.length < weatherDaysKept) {
      final high = highs[date];
      if (high == null || temp > high) highs[date] = temp.toDouble();
    }
    final symbol = _at(data, ['next_1_hours', 'summary', 'symbol_code']);
    if (symbol is! String || hours.length >= weatherHoursKept) continue;
    final humidity = details is Map ? details['relative_humidity'] : null;
    hours.add(WeatherHour(
      time: time,
      temperature: temp.toDouble(),
      humidity: humidity is num ? humidity.toDouble() : null,
      symbol: symbol.trim(),
    ));
  }
  if (hours.isEmpty) throw const FormatException('no hourly entries');
  hours.sort((a, b) => a.time.compareTo(b.time));
  return WeatherForecast(hours: hours, highs: highs);
}

Object? _at(Object? m, List<String> path) {
  for (final k in path) {
    if (m is! Map) return null;
    m = m[k];
  }
  return m;
}

// ---------------------------------------------------------------------------
// Symbols

/// The card's 8 kinds, and [unknown] for a code MET may add later (the
/// cloudy icon, no word).
enum WeatherKind { clear, partlyCloudy, cloudy, fog, rain, snow, sleet, thunder, unknown }

/// What the card draws for a symbol: its [kind] and whether it is the night
/// form, which only [WeatherKind.clear] and [WeatherKind.partlyCloudy] have.
class WeatherLook {
  const WeatherLook(this.kind, {this.night = false});
  final WeatherKind kind;
  final bool night;

  @override
  bool operator ==(Object other) => other is WeatherLook && other.kind == kind && other.night == night;
  @override
  int get hashCode => Object.hash(kind, night);
  @override
  String toString() => 'WeatherLook($kind${night ? ', night' : ''})';
}

/// Tested in this order: intensity is at the front of a code and thunder at
/// the end ("lightrainshowersandthunder"), and "partlycloudy" contains
/// "cloudy".
const _kinds = [
  ('thunder', WeatherKind.thunder),
  ('sleet', WeatherKind.sleet),
  ('snow', WeatherKind.snow),
  ('rain', WeatherKind.rain),
  ('fog', WeatherKind.fog),
  ('partlycloudy', WeatherKind.partlyCloudy),
  ('cloudy', WeatherKind.cloudy),
  ('fair', WeatherKind.partlyCloudy),
  ('clearsky', WeatherKind.clear),
];

/// MET's [code] ("partlycloudy_night", "lightssleetshowersandthunder ") as
/// the card's look. `_night` gives the night form, `_day` and
/// `_polartwilight` the day form.
WeatherLook weatherLook(String? code) {
  var c = (code ?? '').trim().toLowerCase();
  var night = false;
  for (final (ending, isNight) in const [('_day', false), ('_night', true), ('_polartwilight', false)]) {
    if (c.endsWith(ending)) {
      c = c.substring(0, c.length - ending.length);
      night = isNight;
      break;
    }
  }
  for (final (part, kind) in _kinds) {
    if (c.contains(part)) {
      final hasNight = kind == WeatherKind.clear || kind == WeatherKind.partlyCloudy;
      return WeatherLook(kind, night: night && hasNight);
    }
  }
  return const WeatherLook(WeatherKind.unknown);
}

// ---------------------------------------------------------------------------
// What is shown now

/// The entry shown at [now]: the latest one not after it, or null when no
/// entry lies within [weatherNowMaxAge] before it.
WeatherHour? weatherNow(WeatherForecast? f, DateTime now) {
  if (f == null) return null;
  final at = now.toUtc();
  WeatherHour? best;
  for (final h in f.hours) {
    if (h.time.isAfter(at)) break;
    best = h;
  }
  if (best == null || at.difference(best.time) > weatherNowMaxAge) return null;
  return best;
}

/// The look shown at [now] (day or night form), or null with no entry.
WeatherLook? weatherLookNow(WeatherForecast? f, DateTime now) {
  final h = weatherNow(f, now);
  return h == null ? null : weatherLook(h.symbol);
}

/// Tomorrow's highest temperature, "tomorrow" being the local date after
/// [now]'s; null when the forecast doesn't reach it.
double? weatherTomorrowHigh(WeatherForecast? f, DateTime now, UtcOffset offset) {
  if (f == null) return null;
  final u = now.toUtc();
  final l = u.add(offset(u));
  return f.highs[_date(l.year, l.month, l.day + 1)];
}

// ---------------------------------------------------------------------------
// The request

const weatherHost = 'api.met.no';
const weatherPath = '/weatherapi/locationforecast/2.0/compact';
const weatherContact = 'support@zigdash.app';

/// How long a fetch may take, connection and body together.
const weatherTimeout = Duration(seconds: 10);

/// After a 429: no fetch for this long.
const weatherHoldBusy = Duration(hours: 3);

/// After a 403: no fetch for this long.
const weatherHoldBlocked = Duration(hours: 24);

/// After a timeout, a 5xx or any other answer: not before this long.
const weatherRetryAfter = Duration(minutes: 30);

/// A coordinate with at most 2 decimals (MET allows 4; the bundled towns
/// have 2).
String weatherCoord(double v) {
  final r = (v * 100).round() / 100;
  return (r == 0 ? 0.0 : r).toStringAsFixed(2);
}

Uri weatherUri(double lat, double lon, {String host = weatherHost, int? port, String scheme = 'https'}) => Uri(
      scheme: scheme,
      host: host,
      port: port,
      path: weatherPath,
      queryParameters: {'lat': weatherCoord(lat), 'lon': weatherCoord(lon)},
    );

/// The app's name and contact, nothing of the user's.
String weatherUserAgent(String appVersion) => 'ZigDash/$appVersion $weatherContact';

/// The request's headers: [weatherUserAgent] and, when there is one, the
/// stored `Last-Modified` as `If-Modified-Since`, exactly as received.
Map<String, String> weatherHeaders(String appVersion, String? lastModified) => {
      HttpHeaders.userAgentHeader: weatherUserAgent(appVersion),
      if (lastModified != null && lastModified.isNotEmpty) HttpHeaders.ifModifiedSinceHeader: lastModified,
    };

/// What one fetch came to.
sealed class WeatherAnswer {
  const WeatherAnswer();
}

/// 200 or 203: a forecast to keep. [deprecated] on a 203 (MET retires this
/// version; counted so it is seen before cards go blank).
class WeatherData extends WeatherAnswer {
  const WeatherData(this.forecast, {this.lastModified, this.expires, this.deprecated = false});
  final WeatherForecast forecast;

  /// `Last-Modified` exactly as received, to send back unchanged.
  final String? lastModified;
  final DateTime? expires;
  final bool deprecated;
}

/// 304: keep the data, take the new [expires]. Counts as a fetch.
class WeatherNotModified extends WeatherAnswer {
  const WeatherNotModified({this.expires});
  final DateTime? expires;
}

/// 429 or 403: no fetch on this phone until [until]. [blocked] on a 403.
class WeatherHold extends WeatherAnswer {
  const WeatherHold(this.until, {this.blocked = false});
  final DateTime until;
  final bool blocked;
}

/// A timeout, a 5xx, a 3xx or anything else: try again, not before [notBefore].
class WeatherRetry extends WeatherAnswer {
  const WeatherRetry(this.notBefore);
  final DateTime notBefore;
}

DateTime? _httpDate(String? v) {
  if (v == null) return null;
  try {
    return HttpDate.parse(v);
  } catch (_) {
    return null;
  }
}

/// Asks MET for the forecast at [lat], [lon]. [now] is when it was asked,
/// for the holds; [uri] is for tests only.
Future<WeatherAnswer> fetchWeather({
  required HttpClient client,
  required double lat,
  required double lon,
  required String appVersion,
  required DateTime now,
  String? lastModified,
  UtcOffset offset = localUtcOffset,
  Duration timeout = weatherTimeout,
  Uri? uri,
}) async {
  final retry = WeatherRetry(now.add(weatherRetryAfter));
  HttpClientRequest? request;
  // Once the headers arrived, abort() no longer closes the socket: cancelling
  // the body does.
  StreamSubscription<List<int>>? body;
  var timedOut = false;
  try {
    return await () async {
      final req = request = await client.getUrl(uri ?? weatherUri(lat, lon));
      // Connected after the caller gave up: send nothing, or a 429 or 403
      // would come back to no one.
      if (timedOut) {
        req.abort();
        return retry;
      }
      // A followed redirect goes out with Dart's own User-Agent, which MET
      // blocks: a 3xx is "anything else".
      req.followRedirects = false;
      // Replaces HttpClient's own "Dart/…"; set as a string, so
      // If-Modified-Since goes out as stored, not reformatted.
      weatherHeaders(appVersion, lastModified).forEach(req.headers.set);
      final res = await req.close();
      final bytes = BytesBuilder(copy: false);
      final read = Completer<void>();
      body = res.listen(bytes.add, onDone: read.complete, onError: read.completeError, cancelOnError: true);
      if (timedOut) {
        await body?.cancel();
        return retry;
      }
      await read.future;
      final code = res.statusCode;
      if (code == HttpStatus.ok || code == HttpStatus.nonAuthoritativeInformation) {
        return WeatherData(
          parseCompact(utf8.decode(bytes.takeBytes()), offset),
          lastModified: res.headers.value(HttpHeaders.lastModifiedHeader),
          expires: _httpDate(res.headers.value(HttpHeaders.expiresHeader)),
          deprecated: code == HttpStatus.nonAuthoritativeInformation,
        );
      }
      return switch (code) {
        HttpStatus.notModified =>
          WeatherNotModified(expires: _httpDate(res.headers.value(HttpHeaders.expiresHeader))),
        HttpStatus.tooManyRequests => WeatherHold(now.add(weatherHoldBusy)),
        HttpStatus.forbidden => WeatherHold(now.add(weatherHoldBlocked), blocked: true),
        _ => retry,
      };
    }()
        .timeout(timeout);
  } on TimeoutException {
    timedOut = true;
    request?.abort();
    await body?.cancel();
    return retry;
  } catch (_) {
    return retry;
  }
}
