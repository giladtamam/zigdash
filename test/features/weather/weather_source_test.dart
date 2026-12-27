import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/weather/weather_source.dart';

const _fixtures = 'test/features/weather/fixtures';
final _compact = File('$_fixtures/met_compact.json').readAsStringSync();

Duration _utc(DateTime _) => Duration.zero;
Duration _plus2(DateTime _) => const Duration(hours: 2);
Duration _minus5(DateTime _) => const Duration(hours: -5);

DateTime _t(String iso) => DateTime.parse(iso);

/// The kind of every code in MET's legend, as the legend spells it.
const _legendKinds = {
  'clearsky': WeatherKind.clear,
  'fair': WeatherKind.partlyCloudy,
  'partlycloudy': WeatherKind.partlyCloudy,
  'cloudy': WeatherKind.cloudy,
  'lightrainshowers': WeatherKind.rain,
  'rainshowers': WeatherKind.rain,
  'heavyrainshowers': WeatherKind.rain,
  'lightrainshowersandthunder': WeatherKind.thunder,
  'rainshowersandthunder': WeatherKind.thunder,
  'heavyrainshowersandthunder': WeatherKind.thunder,
  'lightsleetshowers': WeatherKind.sleet,
  'sleetshowers': WeatherKind.sleet,
  'heavysleetshowers': WeatherKind.sleet,
  'lightssleetshowersandthunder ': WeatherKind.thunder,
  'sleetshowersandthunder': WeatherKind.thunder,
  'heavysleetshowersandthunder': WeatherKind.thunder,
  'lightsnowshowers': WeatherKind.snow,
  'snowshowers': WeatherKind.snow,
  'heavysnowshowers': WeatherKind.snow,
  'lightssnowshowersandthunder': WeatherKind.thunder,
  'snowshowersandthunder': WeatherKind.thunder,
  'heavysnowshowersandthunder': WeatherKind.thunder,
  'lightrain': WeatherKind.rain,
  'rain': WeatherKind.rain,
  'heavyrain': WeatherKind.rain,
  'lightrainandthunder': WeatherKind.thunder,
  'rainandthunder': WeatherKind.thunder,
  'heavyrainandthunder': WeatherKind.thunder,
  'lightsleet': WeatherKind.sleet,
  'sleet': WeatherKind.sleet,
  'heavysleet': WeatherKind.sleet,
  'lightsleetandthunder': WeatherKind.thunder,
  'sleetandthunder': WeatherKind.thunder,
  'heavysleetandthunder': WeatherKind.thunder,
  'lightsnow': WeatherKind.snow,
  'snow': WeatherKind.snow,
  'heavysnow': WeatherKind.snow,
  'lightsnowandthunder': WeatherKind.thunder,
  'snowandthunder': WeatherKind.thunder,
  'heavysnowandthunder': WeatherKind.thunder,
  'fog': WeatherKind.fog,
};

/// (code as in the legend, has day/night variants)
List<(String, bool)> _legend() {
  final lines = File('$_fixtures/met_legend.csv').readAsLinesSync();
  return [
    for (final l in lines.skip(1))
      if (l.trim().isNotEmpty) (l.split(',').first, l.split(',').last.trim() == '1'),
  ];
}

/// A local stand-in for api.met.no: answers each request with [handle] and
/// keeps the requests' headers.
class _FakeMet {
  _FakeMet._(this._server);
  final HttpServer _server;
  final requests = <HttpHeaders>[];
  final uris = <Uri>[];
  Future<void> Function(HttpRequest r) handle = (r) async => r.response.close();

  static Future<_FakeMet> start() async {
    final s = _FakeMet._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s._server.listen((r) async {
      s.requests.add(r.headers);
      s.uris.add(r.uri);
      await s.handle(r);
    });
    return s;
  }

  Uri get uri => weatherUri(51.5, -0.12, host: '127.0.0.1', port: _server.port, scheme: 'http');
  Future<void> close() => _server.close(force: true);
}

/// A client whose connection opens only after [delay].
class _SlowClient implements HttpClient {
  _SlowClient(this.delay);
  final Duration delay;
  final request = _Request();
  @override
  Future<HttpClientRequest> getUrl(Uri url) => Future.delayed(delay, () => request);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Headers implements HttpHeaders {
  final sent = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) => sent[name] = value;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Request implements HttpClientRequest {
  var aborted = false;
  var closed = false;
  @override
  _Headers get headers => _headers;
  final _headers = _Headers();
  @override
  void abort([Object? exception, StackTrace? stackTrace]) => aborted = true;
  @override
  Future<HttpClientResponse> close() {
    closed = true;
    return Completer<HttpClientResponse>().future;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _answer(HttpRequest r, int code, {String body = '', Map<String, String> headers = const {}}) async {
  r.response.statusCode = code;
  headers.forEach(r.response.headers.set);
  r.response.write(body);
  await r.response.close();
}

void main() {
  group('parse', () {
    test('keeps 36 hourly entries with time, temperature, humidity and the next hour\'s symbol', () {
      final f = parseCompact(_compact, _utc);
      expect(f.hours, hasLength(36));
      expect(f.hours.first.time, _t('2026-12-27T17:00:00Z'));
      expect(f.hours.first.temperature, 9.6);
      expect(f.hours.first.humidity, 84.1);
      // next_1_hours, not next_6_hours ("partlycloudy_night") or next_12_hours.
      expect(f.hours.first.symbol, 'cloudy');
      expect(f.hours.last.time, _t('2026-12-29T04:00:00Z'));
      expect(f.hours.last.symbol, 'clearsky_night');
    });

    test('keeps the highest temperature of 3 local dates, in the zone passed in', () {
      expect(parseCompact(_compact, _utc).highs,
          {'2026-12-27': 11.3, '2026-12-28': 11.2, '2026-12-29': 11.3});
      expect(parseCompact(_compact, _plus2).highs,
          {'2026-12-27': 11.0, '2026-12-28': 11.3, '2026-12-29': 11.3});
      expect(parseCompact(_compact, _minus5).highs,
          {'2026-12-27': 11.3, '2026-12-28': 10.2, '2026-12-29': 11.3});
    });

    test('the next hour\'s symbol is kept trimmed', () {
      const body = '{"properties":{"timeseries":[{"time":"2026-12-27T17:00:00Z","data":{'
          '"instant":{"details":{"air_temperature":9.6}},'
          '"next_1_hours":{"summary":{"symbol_code":" lightssleetshowersandthunder \\n"}}}}]}}';
      expect(parseCompact(body, _utc).hours.single.symbol, 'lightssleetshowersandthunder');
    });

    test('a body that is not a forecast throws', () {
      expect(() => parseCompact('{"type":"Feature"}', _utc), throwsFormatException);
      expect(() => parseCompact('<html>', _utc), throwsFormatException);
    });

    test('the kept shape reads back the same', () {
      final f = parseCompact(_compact, _utc);
      final back = WeatherForecast.fromJson(f.toJson())!;
      expect(back.hours.length, 36);
      expect(back.hours[5].toJson(), f.hours[5].toJson());
      expect(back.highs, f.highs);
    });
  });

  group('symbols', () {
    test('every code in MET\'s legend, as spelt there, maps to its kind', () {
      final legend = _legend();
      expect(legend.map((e) => e.$1).toSet(), _legendKinds.keys.toSet(),
          reason: 'the legend and this list name the same codes');
      expect(legend.length, 41);
      for (final (code, variants) in legend) {
        final kind = _legendKinds[code]!;
        final hasNight = kind == WeatherKind.clear || kind == WeatherKind.partlyCloudy;
        expect(weatherLook(code), WeatherLook(kind), reason: code);
        if (!variants) continue;
        expect(weatherLook('${code}_day'), WeatherLook(kind), reason: '${code}_day');
        expect(weatherLook('${code}_polartwilight'), WeatherLook(kind), reason: '${code}_polartwilight');
        expect(weatherLook('${code}_night'), WeatherLook(kind, night: hasNight), reason: '${code}_night');
      }
    });

    test('codes are trimmed: the legend\'s one with a trailing space, with its ending', () {
      expect(weatherLook('lightssleetshowersandthunder _night'), const WeatherLook(WeatherKind.thunder));
      expect(weatherLook(' lightssleetshowersandthunder_night '), const WeatherLook(WeatherKind.thunder));
      expect(weatherLook('clearsky_night\n'), const WeatherLook(WeatherKind.clear, night: true));
    });

    test('an unknown code, and none, is "unknown"', () {
      expect(weatherLook('meteorshower_night'), const WeatherLook(WeatherKind.unknown));
      expect(weatherLook(''), const WeatherLook(WeatherKind.unknown));
      expect(weatherLook(null), const WeatherLook(WeatherKind.unknown));
    });
  });

  group('now', () {
    final f = parseCompact(_compact, _utc);

    test('the hour rolls over from the cache', () {
      expect(weatherNow(f, _t('2026-12-27T17:59:59Z'))!.temperature, 9.6);
      expect(weatherNow(f, _t('2026-12-27T19:00:00Z'))!.temperature, 10.0);
      expect(weatherNow(f, _t('2026-12-27T19:00:00Z'))!.humidity, 87.3);
      expect(weatherNow(f, _t('2026-12-28T11:30:00Z'))!.temperature, 9.9);
    });

    test('no value before the first entry or after 2 hours without one', () {
      expect(weatherNow(f, _t('2026-12-27T16:59:00Z')), isNull);
      expect(weatherNow(f, _t('2026-12-29T06:00:00Z'))!.time, _t('2026-12-29T04:00:00Z'));
      expect(weatherNow(f, _t('2026-12-29T06:00:01Z')), isNull);
      expect(weatherNow(null, _t('2026-12-28T00:00:00Z')), isNull);
    });

    test('day or night form follows the hour', () {
      expect(weatherLookNow(f, _t('2026-12-28T11:10:00Z')), const WeatherLook(WeatherKind.clear));
      expect(weatherLookNow(f, _t('2026-12-28T08:10:00Z')), const WeatherLook(WeatherKind.partlyCloudy));
      expect(weatherLookNow(f, _t('2026-12-28T05:10:00Z')), const WeatherLook(WeatherKind.partlyCloudy, night: true));
      expect(weatherLookNow(f, _t('2026-12-29T04:10:00Z')), const WeatherLook(WeatherKind.clear, night: true));
      expect(weatherLookNow(f, _t('2026-12-28T07:10:00Z')), const WeatherLook(WeatherKind.cloudy));
      expect(weatherLookNow(f, _t('2026-12-30T07:10:00Z')), isNull);
    });

    test('midnight moves "tomorrow", in the phone\'s zone', () {
      expect(weatherTomorrowHigh(f, _t('2026-12-27T23:59:00Z'), _utc), 11.2);
      expect(weatherTomorrowHigh(f, _t('2026-12-28T00:01:00Z'), _utc), 11.3);
      expect(weatherTomorrowHigh(f, _t('2026-12-29T00:01:00Z'), _utc), isNull);

      final west = parseCompact(_compact, _minus5);
      expect(weatherTomorrowHigh(west, _t('2026-12-28T04:59:00Z'), _minus5), 10.2);
      expect(weatherTomorrowHigh(west, _t('2026-12-28T05:01:00Z'), _minus5), 11.3);
    });
  });

  group('request', () {
    test('the URL has at most 2 decimals', () {
      final u = weatherUri(32.794044, 34.989571);
      expect(u.toString(), 'https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=32.79&lon=34.99');
      expect(weatherUri(51.5, -0.12).query, 'lat=51.50&lon=-0.12');
      expect(weatherUri(-0.001, 0.004).query, 'lat=0.00&lon=0.00');
    });

    test('headers: the app\'s User-Agent, If-Modified-Since only with a Last-Modified', () {
      expect(weatherHeaders('3.22.2', null), {
        'user-agent': 'ZigDash/3.22.2 support@zigdash.app',
      });
      expect(weatherHeaders('3.22.2', 'Sun, 27 Dec 2026 17:24:03 GMT')['if-modified-since'],
          'Sun, 27 Dec 2026 17:24:03 GMT');
    });
  });

  group('fetch', () {
    late _FakeMet met;
    late HttpClient client;
    final now = _t('2026-12-27T17:30:00Z');
    // flutter_test answers every HttpClient request with 400; this group
    // lifts that for a real client that connects to 127.0.0.1 only, so a
    // forgotten `uri:` fails instead of asking MET.
    HttpOverrides? flutterTests;
    setUpAll(() {
      flutterTests = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDownAll(() => HttpOverrides.global = flutterTests);
    setUp(() async {
      met = await _FakeMet.start();
      client = HttpClient()
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          if (uri.host != '127.0.0.1') throw StateError('tests talk to the local stand-in only, not ${uri.host}');
          return Socket.startConnect(uri.host, uri.port);
        };
    });
    tearDown(() async {
      client.close(force: true);
      await met.close();
    });

    Future<WeatherAnswer> fetch({String? lastModified, Duration timeout = weatherTimeout}) => fetchWeather(
          client: client,
          lat: 51.5,
          lon: -0.12,
          appVersion: '3.22.2',
          now: now,
          lastModified: lastModified,
          offset: _utc,
          timeout: timeout,
          uri: met.uri,
        );

    test('200: the data, Last-Modified as received, Expires; the app\'s User-Agent in place of Dart\'s', () async {
      met.handle = (r) => _answer(r, 200, body: _compact, headers: {
            'last-modified': 'Sun, 27 Dec 2026 17:24:03 GMT',
            'expires': 'Sun, 27 Dec 2026 17:58:12 GMT',
          });
      final a = await fetch();
      expect(a, isA<WeatherData>());
      a as WeatherData;
      expect(a.forecast.hours, hasLength(36));
      expect(a.deprecated, isFalse);
      expect(a.lastModified, 'Sun, 27 Dec 2026 17:24:03 GMT');
      expect(a.expires, _t('2026-12-27T17:58:12Z'));
      final sent = met.requests.single;
      expect(sent[HttpHeaders.userAgentHeader], ['ZigDash/3.22.2 support@zigdash.app']);
      expect(sent.value(HttpHeaders.ifModifiedSinceHeader), isNull);
      expect(met.uris.single.queryParameters, {'lat': '51.50', 'lon': '-0.12'});
    });

    test('Last-Modified goes back unchanged as If-Modified-Since', () async {
      // An RFC 850 date: Dart's typed setter would rewrite it as RFC 1123.
      const stored = 'Sunday, 27-Dec-26 17:24:03 GMT';
      met.handle = (r) => _answer(r, 304);
      await fetch(lastModified: stored);
      expect(met.requests.single[HttpHeaders.ifModifiedSinceHeader], [stored]);
    });

    test('203: the data, marked deprecated', () async {
      met.handle = (r) => _answer(r, 203, body: _compact);
      final a = await fetch();
      expect(a, isA<WeatherData>().having((d) => d.deprecated, 'deprecated', isTrue));
    });

    test('304: not modified, with the new Expires', () async {
      met.handle = (r) => _answer(r, 304, headers: {'expires': 'Sun, 27 Dec 2026 18:10:00 GMT'});
      final a = await fetch(lastModified: 'Sun, 27 Dec 2026 17:24:03 GMT');
      expect(a, isA<WeatherNotModified>().having((d) => d.expires, 'expires', _t('2026-12-27T18:10:00Z')));
    });

    test('429: hold 3 hours', () async {
      met.handle = (r) => _answer(r, 429);
      final a = await fetch();
      expect(a, isA<WeatherHold>().having((h) => h.until, 'until', now.add(const Duration(hours: 3))));
      expect((a as WeatherHold).blocked, isFalse);
    });

    test('403: hold 24 hours, marked blocked', () async {
      met.handle = (r) => _answer(r, 403);
      final a = await fetch();
      expect(a, isA<WeatherHold>().having((h) => h.until, 'until', now.add(const Duration(hours: 24))));
      expect((a as WeatherHold).blocked, isTrue);
    });

    test('500: retry not before 30 minutes', () async {
      met.handle = (r) => _answer(r, 500);
      final a = await fetch();
      expect(a, isA<WeatherRetry>().having((h) => h.notBefore, 'notBefore', now.add(const Duration(minutes: 30))));
    });

    test('anything else (404, a 200 that is not a forecast): retry not before 30 minutes', () async {
      met.handle = (r) => _answer(r, 404);
      expect(await fetch(), isA<WeatherRetry>());
      met.handle = (r) => _answer(r, 200, body: '<html>');
      expect(await fetch(), isA<WeatherRetry>());
    });

    test('a redirect is not followed: retry not before 30 minutes, one request', () async {
      met.handle = (r) => _answer(r, 301, headers: {'location': met.uri.toString()});
      final a = await fetch();
      expect(a, isA<WeatherRetry>().having((h) => h.notBefore, 'notBefore', now.add(const Duration(minutes: 30))));
      expect(met.requests, hasLength(1));
    });

    test('the test client cannot reach MET', () async {
      await expectLater(() async => client.getUrl(weatherUri(51.5, -0.12)), throwsStateError);
      final a = await fetchWeather(client: client, lat: 51.5, lon: -0.12, appVersion: '3.22.2', now: now);
      expect(a, isA<WeatherRetry>());
      expect(met.requests, isEmpty);
    });

    test('a timeout: retry not before 30 minutes', () async {
      final never = Completer<void>();
      met.handle = (r) => never.future;
      final a = await fetch(timeout: const Duration(milliseconds: 200));
      expect(a, isA<WeatherRetry>().having((h) => h.notBefore, 'notBefore', now.add(const Duration(minutes: 30))));
    });

    test('a timeout while the body is read closes the connection', () async {
      // A raw socket, so the stand-in sees when the phone hangs up.
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final hungUp = Completer<void>();
      server.listen((s) {
        s.listen((_) {
          s.write('HTTP/1.1 200 OK\r\ncontent-type: application/json\r\ncontent-length: 100000\r\n\r\n{"type"');
        }, onDone: () {
          if (!hungUp.isCompleted) hungUp.complete();
          s.destroy();
        }, onError: (_) {});
      });
      addTearDown(server.close);
      final a = await fetchWeather(
        client: client,
        lat: 51.5,
        lon: -0.12,
        appVersion: '3.22.2',
        now: now,
        offset: _utc,
        timeout: const Duration(milliseconds: 300),
        uri: weatherUri(51.5, -0.12, host: '127.0.0.1', port: server.port, scheme: 'http'),
      );
      expect(a, isA<WeatherRetry>());
      await expectLater(hungUp.future.timeout(const Duration(seconds: 3)), completes);
    });

    test('a timeout while connecting (10 s by default) sends nothing once connected', () {
      fakeAsync((async) {
        final slow = _SlowClient(const Duration(seconds: 15));
        WeatherAnswer? a;
        fetchWeather(client: slow, lat: 51.5, lon: -0.12, appVersion: '3.22.2', now: now)
            .then((r) => a = r);
        async.elapse(const Duration(milliseconds: 9999));
        expect(a, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(a, isA<WeatherRetry>());
        async.elapse(const Duration(seconds: 10));
        expect(slow.request.aborted, isTrue);
        expect(slow.request.closed, isFalse);
        expect(slow.request.headers.sent, isEmpty);
      });
    });
  });
}
