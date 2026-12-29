// The weather card (docs/design/weather-card.md, "What the user sees",
// "Where it shows", "Measuring", "Tests: Card"). A fake fetcher stands in
// for MET: no test calls it.
import 'dart:async';
import 'dart:math';

import 'package:alchemist/alchemist.dart' show loadFonts;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/core/theme/symbols.g.dart';
import 'package:zigdash/core/utils/window_class.dart';
import 'package:zigdash/engine/automations_repo.dart' show Town;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/weather/weather_card.dart';
import 'package:zigdash/features/weather/weather_provider.dart';
import 'package:zigdash/features/weather/weather_settings_row.dart';
import 'package:zigdash/features/weather/weather_source.dart';
import 'package:zigdash/features/weather/weather_store.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _haifa = Town(name: 'Haifa, IL', lat: 32.79, lon: 34.99);

/// 06:30 UTC; the zone is UTC, so "tomorrow" is 2026-12-29.
final _start = DateTime.utc(2026, 12, 28, 6, 30);

WeatherForecast _forecast({String symbol = 'cloudy', double? humidity = 63, double? tomorrow = 19.2, double temperature = 17.2}) => WeatherForecast(
      hours: [
        for (var h = 0; h < 36; h++)
          WeatherHour(
            time: DateTime.utc(2026, 12, 28, 6).add(Duration(hours: h)),
            temperature: h == 0 ? temperature : 15,
            humidity: humidity,
            symbol: symbol,
          ),
      ],
      highs: {'2026-12-28': 18, '2026-12-29': ?tomorrow},
    );

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
  List<Map<String, String>> shown() => [for (final e in sent) if (e.$1 == 'weather_shown') e.$2];
}

class _NoWait implements Random {
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

/// Stands in for MET: each ask waits for [answer] when set, else gets a
/// forecast at once.
class _Met {
  var asked = 0;
  Completer<WeatherAnswer>? answer;
  Future<WeatherAnswer> call({required double lat, required double lon, required DateTime now, String? lastModified}) {
    asked++;
    final a = answer;
    if (a != null) return a.future;
    return Future.value(WeatherData(_forecast(), expires: now.add(const Duration(minutes: 20))));
  }
}

String _plain(String s) => s.replaceAll('\u2068', '').replaceAll('\u2069', '');

void main() {
  late SharedPreferences prefs;
  late WeatherStore store;
  late _Met met;
  late _Sink sink;
  late DateTime now;

  // The app's own fonts, so chips are measured as on a phone (the test
  // font draws every letter one em wide).
  setUpAll(loadFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = WeatherStore(prefs);
    met = _Met();
    sink = _Sink();
    now = _start;
  });

  /// Switched on for [town], with a fresh cache of [forecast] unless null.
  Future<void> on({Town town = _haifa, WeatherForecast? forecast, bool cached = true}) async {
    await store.setTown('c1', town);
    await store.setOn('c1', true);
    if (cached) {
      await store.setCache(
        'c1',
        WeatherCache(
          lat: town.lat,
          lon: town.lon,
          forecast: forecast ?? _forecast(),
          fetchedAt: _start.subtract(const Duration(minutes: 30)),
          expires: _start.add(const Duration(minutes: 10)),
        ),
      );
    }
  }

  Widget app({Locale locale = const Locale('en'), Brightness brightness = Brightness.light, Widget? child}) =>
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          weatherFetchProvider.overrideWithValue(met.call),
          weatherClockProvider.overrideWithValue(() => now),
          weatherOffsetProvider.overrideWithValue((_) => Duration.zero),
          weatherRandomProvider.overrideWithValue(_NoWait()),
          analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
        ],
        child: MaterialApp(
          theme: brightness == Brightness.light ? AppTheme.light() : AppTheme.dark(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Column(children: [child ?? const WeatherCard(connectionId: 'c1'), const Spacer()])),
        ),
      );

  /// A window of [size] at text [scale], the platform's locale [platform].
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(412, 915),
    double scale = 1,
    Locale locale = const Locale('en'),
    Locale platform = const Locale('en', 'GB'),
    bool settle = true,
    Widget? child,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    tester.platformDispatcher.localeTestValue = platform;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(app(locale: locale, child: child));
    if (settle) await tester.pump();
  }

  Finder card() => find.byKey(const Key('weather-card'));
  String line(WidgetTester tester) => _plain(tester.widget<Text>(find.byKey(const Key('weather-line'))).data!);
  String temperature(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('weather-temperature'))).data!;
  IconData? icon(WidgetTester tester) => tester.widget<Icon>(find.byKey(const Key('weather-icon'))).icon;

  /// Takes the card away and back, so its provider ends and starts again.
  Future<void> away(WidgetTester tester) async {
    await tester.pumpWidget(app(child: const SizedBox.shrink()));
    await tester.pump();
  }

  /// Lets an answer pass through the provider and the store.
  Future<void> answered(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  group('what it shows', () {
    testWidgets('the icon, the temperature now, the line and both chips', (tester) async {
      await on();
      await pump(tester);
      expect(icon(tester), Symbols.cloud);
      expect(temperature(tester), '17°');
      expect(line(tester), 'Cloudy · Haifa');
      expect(find.text('Humidity 63%'), findsOneWidget);
      expect(find.text('Tomorrow 19°'), findsOneWidget);
      expect(met.asked, 0, reason: 'the kept answer is fresh');
    });

    testWidgets('the town is bidi-isolated, one line with an ellipsis', (tester) async {
      await on(town: const Town(name: 'Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch, GB', lat: 53.22, lon: -4.2));
      await pump(tester, size: const Size(320, 800));
      final t = tester.widget<Text>(find.byKey(const Key('weather-line')));
      expect(t.data, 'Cloudy · \u2068Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch\u2069');
      expect(t.maxLines, 1);
      expect(t.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a town name with commas is cut at its last ", " only', (tester) async {
      await on(town: const Town(name: 'Misato, Saitama, JP', lat: 35.83, lon: 139.87));
      await pump(tester);
      expect(line(tester), 'Cloudy · Misato, Saitama');
      expect(find.bySemanticsLabel(RegExp('^Weather in \u2068Misato, Saitama\u2069:')), findsOneWidget);
    });

    testWidgets('°F when the platform locale is in the US, whatever the app language', (tester) async {
      await on();
      await pump(tester, platform: const Locale('en', 'US'));
      expect(temperature(tester), '63°'); // 17.2 °C
      expect(find.text('Tomorrow 67°'), findsOneWidget); // 19.2 °C
      expect(find.bySemanticsLabel(RegExp('63 degrees.*tomorrow 67')), findsOneWidget);
    });

    testWidgets('°F for every listed country, °C elsewhere and with no country', (tester) async {
      await on();
      for (final (platform, want) in [
        (const Locale('en', 'BS'), '63°'),
        (const Locale('en', 'BZ'), '63°'),
        (const Locale('en', 'KY'), '63°'),
        (const Locale('en', 'PW'), '63°'),
        (const Locale('en', 'LR'), '63°'),
        (const Locale('en', 'CA'), '17°'),
        (const Locale('he', 'IL'), '17°'),
        (const Locale('en'), '17°'),
      ]) {
        await pump(tester, platform: platform);
        expect(temperature(tester), want, reason: '$platform');
      }
    });

    testWidgets('°C on an English app language with a German platform', (tester) async {
      await on();
      await pump(tester, locale: const Locale('en'), platform: const Locale('de', 'DE'));
      expect(temperature(tester), '17°');
    });

    testWidgets('the unit picked on the phone wins over its region, both ways, in every value', (tester) async {
      await on();
      await store.setFahrenheit(false);
      await pump(tester, platform: const Locale('en', 'US'));
      expect(temperature(tester), '17°');
      expect(find.text('Tomorrow 19°'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('17 degrees.*tomorrow 19')), findsOneWidget);
      // A new start of the app.
      await tester.pumpWidget(const SizedBox());
      await store.setFahrenheit(true);
      await pump(tester, platform: const Locale('he', 'IL'));
      expect(temperature(tester), '63°');
      expect(find.text('Tomorrow 67°'), findsOneWidget);
      expect(met.asked, 0, reason: 'the unit is no reason to ask MET');
    });

    testWidgets('a tap on °C or °F in Home settings changes the card on screen at once', (tester) async {
      await on();
      await pump(
        tester,
        platform: const Locale('en', 'US'),
        child: const Column(children: [WeatherCard(connectionId: 'c1'), WeatherSettingsRow(connectionId: 'c1')]),
      );
      expect(temperature(tester), '63°');
      await tester.tap(find.text('°C'));
      await tester.pumpAndSettle();
      expect(temperature(tester), '17°');
      expect(find.text('Tomorrow 19°'), findsOneWidget);
      await tester.tap(find.text('°F'));
      await tester.pumpAndSettle();
      expect(temperature(tester), '63°');
    });

    testWidgets('one merged screen-reader label', (tester) async {
      final semantics = tester.ensureSemantics();
      await on();
      await pump(tester);
      expect(
        find.bySemanticsLabel('Weather in \u2068Haifa\u2069: Cloudy, 17 degrees, humidity 63 percent, tomorrow 19'),
        findsOneWidget,
      );
      // The parts are not read one by one.
      expect(find.bySemanticsLabel('17°'), findsNothing);
      expect(find.bySemanticsLabel('Humidity 63%'), findsNothing);
      semantics.dispose();
    });

    testWidgets('below zero the screen reader keeps the word form of the number', (tester) async {
      final semantics = tester.ensureSemantics();
      await on(forecast: _forecast(temperature: -1.2));
      await pump(tester, locale: const Locale('ru'));
      expect(find.bySemanticsLabel(RegExp(r'-1 градус,')), findsOneWidget);
      semantics.dispose();
    });

    test('every language says the number in every form, so a minus sign has something to stand before', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        for (final n in [0, 1, 2, 5, 11, 21]) {
          expect(l10n.weatherA11yDegrees(n), contains('$n'), reason: '$locale $n');
        }
      }
    });

    testWidgets('below zero, a number that takes the "many" form', (tester) async {
      final semantics = tester.ensureSemantics();
      await on(forecast: _forecast(temperature: -8.0));
      await pump(tester, locale: const Locale('ru'));
      expect(find.bySemanticsLabel(RegExp(r'-8 градусов,')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a temperature no weather has is no value', (tester) async {
      await on(forecast: _forecast(temperature: 1e308));
      await pump(tester, platform: const Locale('en', 'US'));
      expect(tester.takeException(), isNull);
      expect(temperature(tester), '—');
    });

    testWidgets('the icon follows the look now, night forms included', (tester) async {
      await on(forecast: _forecast(symbol: 'clearsky_night'));
      await pump(tester);
      expect(icon(tester), Symbols.nightlight);
      expect(line(tester), 'Clear · Haifa');
    });

    testWidgets('an unknown code: the cloud and no condition word', (tester) async {
      final semantics = tester.ensureSemantics();
      await on(forecast: _forecast(symbol: 'meteorshower_day'));
      await pump(tester);
      expect(icon(tester), Symbols.cloud);
      expect(line(tester), 'Haifa');
      expect(temperature(tester), '17°');
      expect(find.bySemanticsLabel('Weather in \u2068Haifa\u2069: 17 degrees, humidity 63 percent, tomorrow 19'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('percent through the locale\'s number format', (tester) async {
      await on();
      await pump(tester, locale: const Locale('de'), size: const Size(800, 900));
      expect(find.text('Luftfeuchtigkeit 63\u00a0%'), findsOneWidget);
      expect(find.text('Morgen 19°'), findsOneWidget);
    });
  });

  group('no value', () {
    testWidgets('before the first answer: "—", no chips, the line is the town', (tester) async {
      final semantics = tester.ensureSemantics();
      met.answer = Completer();
      await on(cached: false);
      await pump(tester);
      expect(met.asked, 1);
      expect(temperature(tester), '—');
      expect(line(tester), 'Haifa');
      expect(find.textContaining('Humidity'), findsNothing);
      expect(find.textContaining('Tomorrow'), findsNothing);
      expect(icon(tester), Symbols.cloud);
      expect(find.bySemanticsLabel('Weather in \u2068Haifa\u2069'), findsOneWidget);
      semantics.dispose();
      met.answer!.complete(WeatherData(_forecast()));
      await answered(tester);
      expect(temperature(tester), '17°');
    });

    testWidgets('more than 2 hours past the last entry: "—"', (tester) async {
      await on();
      now = DateTime.utc(2026, 12, 29, 17, 1).add(const Duration(hours: 2));
      await pump(tester);
      expect(temperature(tester), '—');
      expect(find.textContaining('Humidity'), findsNothing);
      expect(line(tester), 'Haifa');
    });

    testWidgets('the view with no temperature draws no chips and no word, whatever else it gets', (tester) async {
      await pump(
        tester,
        child: const WeatherCardView(town: 'Haifa, IL', look: WeatherLook(WeatherKind.rain), humidity: 63, tomorrow: 19),
      );
      expect(temperature(tester), '—');
      expect(line(tester), 'Haifa');
      expect(find.textContaining('Humidity'), findsNothing);
      expect(find.textContaining('Tomorrow'), findsNothing);
      expect(icon(tester), Symbols.cloud);
    });

    testWidgets('a temperature that is not a number is no value, not a crash', (tester) async {
      await pump(
        tester,
        child: const WeatherCardView(town: 'Haifa, IL', temperature: double.infinity, humidity: double.nan, tomorrow: 19),
      );
      expect(tester.takeException(), isNull);
      expect(temperature(tester), '—');
      await pump(tester, child: const WeatherCardView(town: 'Haifa, IL', temperature: 17, humidity: double.nan, tomorrow: double.infinity));
      expect(tester.takeException(), isNull);
      expect(temperature(tester), '17°');
      expect(find.textContaining('Humidity'), findsNothing);
      expect(find.textContaining('Tomorrow'), findsNothing);
    });

    testWidgets('tomorrow missing while now has a value: only that chip goes', (tester) async {
      final semantics = tester.ensureSemantics();
      await on(forecast: _forecast(tomorrow: null));
      await pump(tester);
      expect(temperature(tester), '17°');
      expect(find.text('Humidity 63%'), findsOneWidget);
      expect(find.textContaining('Tomorrow'), findsNothing);
      expect(find.bySemanticsLabel('Weather in \u2068Haifa\u2069: Cloudy, 17 degrees, humidity 63 percent'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('humidity missing: only that chip goes', (tester) async {
      await on(forecast: _forecast(humidity: null));
      await pump(tester);
      expect(find.textContaining('Humidity'), findsNothing);
      expect(find.text('Tomorrow 19°'), findsOneWidget);
    });

    testWidgets('a card that leaves and comes back during a fetch shows the answer', (tester) async {
      met.answer = Completer();
      await on(cached: false);
      await pump(tester);
      await away(tester);
      await pump(tester);
      expect(temperature(tester), '—');
      met.answer!.complete(WeatherData(_forecast()));
      await answered(tester);
      expect(temperature(tester), '17°');
      expect(met.asked, 1, reason: 'it waits for the fetch in flight');
    });
  });

  group('a wrong phone clock', () {
    for (final (name, at) in [
      ('years behind', DateTime.utc(1970, 1, 1)),
      ('years ahead', DateTime.utc(2200, 6, 1)),
    ]) {
      testWidgets('$name: "—", no crash', (tester) async {
        await on();
        now = at;
        await pump(tester);
        expect(temperature(tester), '—');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('jumping back and forth over ticks: no crash, no loop', (tester) async {
      await on();
      await pump(tester);
      final jumps = [
        DateTime.utc(1999, 1, 1),
        DateTime.utc(2026, 12, 28, 7),
        DateTime.utc(2300, 1, 1),
        DateTime.utc(2026, 12, 28, 7, 30),
        DateTime.utc(1999, 1, 1),
      ];
      for (final j in jumps) {
        now = j;
        await tester.pump(weatherTick);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(met.asked, lessThanOrEqualTo(jumps.length), reason: 'at most one fetch a tick');
      // One per distinct local day, never more.
      expect(sink.shown(), hasLength(3));
      await away(tester);
    });
  });

  group('height', () {
    double height(WidgetTester tester) => tester.getSize(card()).height;

    testWidgets('88 / 104 / 120 dp by window class at scale 1', (tester) async {
      await on();
      for (final (width, want) in [(412.0, 88.0), (700.0, 104.0), (1000.0, 120.0)]) {
        await pump(tester, size: Size(width, 900));
        expect(height(tester), want, reason: '$width dp wide');
      }
    });

    testWidgets('times the text scale clamped to 1.0–1.6', (tester) async {
      await on();
      for (final (scale, want) in [(0.8, 88.0), (1.3, 88.0 * 1.3), (1.6, 88.0 * 1.6), (2.0, 88.0 * 1.6)]) {
        await pump(tester, scale: scale);
        expect(height(tester), closeTo(want, 0.01), reason: 'scale $scale');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('the same with values, with "—" and before the first answer', (tester) async {
      for (final size in [const Size(412, 900), const Size(1000, 800)]) {
        await on();
        await pump(tester, size: size);
        final withValues = height(tester);
        now = _start.add(const Duration(days: 3));
        await away(tester);
        await pump(tester, size: size);
        expect(temperature(tester), '—');
        expect(height(tester), withValues);
        now = _start;
        await prefs.remove(weatherCacheKey('c1'));
        met.answer = Completer();
        await away(tester);
        await pump(tester, size: size);
        expect(temperature(tester), '—');
        expect(height(tester), withValues);
        met.answer!.complete(WeatherData(_forecast()));
        await answered(tester);
        expect(temperature(tester), '17°');
        expect(height(tester), withValues);
        met.answer = null;
      }
    });

    testWidgets('there on the first frame when switched on', (tester) async {
      met.answer = Completer();
      await on(cached: false);
      await pump(tester, settle: false);
      expect(height(tester), 88);
      met.answer!.complete(WeatherData(_forecast()));
      await tester.pump();
    });

    testWidgets('text inside the card stops growing at scale 1.6', (tester) async {
      await on();
      await pump(tester, scale: 1.6);
      final at16 = tester.getSize(find.byKey(const Key('weather-temperature'))).height;
      final line16 = tester.getSize(find.byKey(const Key('weather-line'))).height;
      await pump(tester, scale: 2.0);
      expect(tester.getSize(find.byKey(const Key('weather-temperature'))).height, at16);
      expect(tester.getSize(find.byKey(const Key('weather-line'))).height, line16);
      await pump(tester, scale: 1.3);
      expect(tester.getSize(find.byKey(const Key('weather-temperature'))).height, lessThan(at16));
    });
  });

  group('chips', () {
    testWidgets('at 320 dp "Tomorrow" is dropped, "Humidity" stays', (tester) async {
      await on();
      await pump(tester, size: const Size(320, 800));
      expect(find.text('Humidity 63%'), findsOneWidget);
      expect(find.text('Tomorrow 19°'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('none at text scale 1.6 and up, even with room', (tester) async {
      await on();
      await pump(tester, size: const Size(1000, 800), scale: 1.5);
      expect(find.text('Humidity 63%'), findsOneWidget, reason: 'under 1.6 they show where they fit');
      for (final scale in [1.6, 2.0]) {
        await pump(tester, size: const Size(1000, 800), scale: scale);
        expect(find.textContaining('Humidity'), findsNothing, reason: 'scale $scale');
        expect(find.textContaining('Tomorrow'), findsNothing, reason: 'scale $scale');
        expect(temperature(tester), '17°');
      }
    });

    testWidgets('they sit on one line with the temperature', (tester) async {
      await on();
      await pump(tester);
      final t = tester.getCenter(find.byKey(const Key('weather-temperature')));
      expect(tester.getCenter(find.text('Humidity 63%')).dy, closeTo(t.dy, 6));
      expect(tester.getCenter(find.text('Tomorrow 19°')).dy, closeTo(t.dy, 6));
    });
  });

  group('languages', () {
    for (final (lang, town) in [
      ('de', 'Garmisch-Partenkirchen, Bayern, DE'),
      ('ru', 'Санкт-Петербург, Ленинградская область, RU'),
      ('he', 'קריית שמונה, IL'),
    ]) {
      testWidgets('$lang at text scale 2.0 without overflow', (tester) async {
        await on(town: Town(name: town, lat: 50, lon: 10), forecast: _forecast(symbol: 'partlycloudy_day'));
        for (final size in [const Size(320, 700), const Size(412, 915), const Size(1000, 800)]) {
          await pump(tester, size: size, scale: 2.0, locale: Locale(lang));
          expect(tester.takeException(), isNull, reason: '$lang at $size');
          expect(tester.getSize(card()).height, closeTo(WeatherCardHeight.at(size.width) * 1.6, 0.01));
        }
        // And at 1.0, where the chips are, at the narrowest phone.
        await pump(tester, size: const Size(320, 700), locale: Locale(lang));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('right to left: the icon on the right, the chips on the left', (tester) async {
      await on();
      await pump(tester, locale: const Locale('he'));
      final iconX = tester.getCenter(find.byKey(const Key('weather-icon'))).dx;
      final tempX = tester.getCenter(find.byKey(const Key('weather-temperature'))).dx;
      final chipX = tester.getCenter(find.text('לחות 63%')).dx;
      expect(iconX, greaterThan(tempX));
      expect(chipX, lessThan(iconX));
      expect(line(tester), 'מעונן · Haifa');
      expect(tester.takeException(), isNull);
    });
  });

  group('hidden', () {
    testWidgets('when switched off: nothing, and nothing is asked', (tester) async {
      await on(cached: false);
      await store.setOn('c1', false);
      await pump(tester);
      expect(card(), findsNothing);
      expect(met.asked, 0);
    });

    testWidgets('when the window is 480 dp high or less', (tester) async {
      await on(cached: false);
      await pump(tester, size: const Size(915, 480));
      expect(card(), findsNothing);
      expect(met.asked, 0, reason: 'a hidden card does not fetch');
      await pump(tester, size: const Size(915, 481));
      expect(card(), findsOneWidget);
    });
  });

  group('weather_shown', () {
    testWidgets('once per local day, with the form', (tester) async {
      await on();
      await pump(tester);
      expect(sink.shown(), [
        {'form': 'phone'},
      ]);
      await away(tester);
      await pump(tester);
      await tester.pump(weatherTick);
      expect(sink.shown(), hasLength(1), reason: 'the same day, the card back, a tick later');
      await away(tester);
    });

    testWidgets('form: tablet by the shortest side', (tester) async {
      await on();
      await pump(tester, size: const Size(1280, 800));
      expect(sink.shown(), [
        {'form': 'tablet'},
      ]);
    });

    testWidgets('a tablet left on past midnight is counted again on the tick', (tester) async {
      await on();
      now = DateTime.utc(2026, 12, 28, 23, 45);
      await pump(tester, size: const Size(1280, 800));
      expect(sink.shown(), hasLength(1));
      now = now.add(weatherTick);
      await tester.pump(weatherTick);
      await tester.pump();
      expect(sink.shown(), [
        {'form': 'tablet'},
        {'form': 'tablet'},
      ]);
      await away(tester);
    });

    testWidgets('not sent while another route covers the card; sent when it is uncovered', (tester) async {
      await on();
      await pump(tester, child: const TickerMode(enabled: false, child: WeatherCard(connectionId: 'c1')));
      expect(card(), findsOneWidget);
      expect(sink.shown(), isEmpty);
      await tester.pumpWidget(app(child: const TickerMode(enabled: true, child: WeatherCard(connectionId: 'c1'))));
      await tester.pump();
      expect(sink.shown(), hasLength(1));
    });

    testWidgets('not sent when the card is hidden', (tester) async {
      await on();
      await pump(tester, size: const Size(915, 400));
      expect(sink.shown(), isEmpty);
    });
  });

  test('every kind has its icon, day and night; an unknown code gets the cloud', () {
    final want = {
      const WeatherLook(WeatherKind.clear): Symbols.wbSunny,
      const WeatherLook(WeatherKind.clear, night: true): Symbols.nightlight,
      const WeatherLook(WeatherKind.partlyCloudy): Symbols.partlyCloudyDay,
      const WeatherLook(WeatherKind.partlyCloudy, night: true): Symbols.partlyCloudyNight,
      const WeatherLook(WeatherKind.cloudy): Symbols.cloud,
      const WeatherLook(WeatherKind.fog): Symbols.foggy,
      const WeatherLook(WeatherKind.rain): Symbols.rainy,
      const WeatherLook(WeatherKind.snow): Symbols.weatherSnowy,
      const WeatherLook(WeatherKind.sleet): Symbols.weatherMix,
      const WeatherLook(WeatherKind.thunder): Symbols.thunderstorm,
      const WeatherLook(WeatherKind.unknown): Symbols.cloud,
    };
    for (final e in want.entries) {
      expect(weatherIcon(e.key), e.value, reason: '${e.key}');
    }
    // Through MET's codes, day and night.
    for (final (code, icon) in [
      ('clearsky_day', Symbols.wbSunny),
      ('clearsky_night', Symbols.nightlight),
      ('clearsky_polartwilight', Symbols.wbSunny),
      ('fair_day', Symbols.partlyCloudyDay),
      ('fair_night', Symbols.partlyCloudyNight),
      ('partlycloudy_night', Symbols.partlyCloudyNight),
      ('cloudy', Symbols.cloud),
      ('fog', Symbols.foggy),
      ('lightrainshowers_night', Symbols.rainy),
      ('heavysnow', Symbols.weatherSnowy),
      ('sleetshowers_day', Symbols.weatherMix),
      ('lightrainshowersandthunder_night', Symbols.thunderstorm),
      ('somethingnew_day', Symbols.cloud),
    ]) {
      expect(weatherIcon(weatherLook(code)), icon, reason: code);
    }
    expect(weatherIcon(null), Symbols.cloud);
  });

  test('weather_shown carries only the form', () {
    expect(const WeatherShown(FormFactor.phone).name, 'weather_shown');
    expect(const WeatherShown(FormFactor.tablet).props, {'form': 'tablet'});
  });
}

/// The card's height at scale 1 for a window [width] wide.
abstract final class WeatherCardHeight {
  static double at(double width) => weatherCardHeights[WindowClass.forWidth(width).index];
}
