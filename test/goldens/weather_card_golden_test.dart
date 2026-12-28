import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/weather/weather_card.dart';
import 'package:zigdash/features/weather/weather_source.dart';

import 'golden_harness.dart';

// weather-card.md, "Tests: Goldens": the card with values, with "—", with
// one chip (tomorrow's highest missing) and at a large text scale; light
// and dark, left to right and Hebrew. The card as the dashboard draws it,
// on a phone; °C (the platform locale is set to Great Britain).
const _strip = Size(412, 120);

const _variants = [
  GoldenVariant(name: 'light en', size: _strip),
  GoldenVariant(name: 'dark en', size: _strip, brightness: Brightness.dark),
  GoldenVariant(name: 'light he', size: _strip, locale: Locale('he')),
  GoldenVariant(name: 'dark he', size: _strip, brightness: Brightness.dark, locale: Locale('he')),
];

const _large = [
  GoldenVariant(name: 'light en 2x', size: Size(412, 170), textScale: 2),
  GoldenVariant(name: 'dark en 2x', size: Size(412, 170), brightness: Brightness.dark, textScale: 2),
  GoldenVariant(name: 'light he 2x', size: Size(412, 170), locale: Locale('he'), textScale: 2),
  GoldenVariant(
    name: 'dark he 2x',
    size: Size(412, 170),
    brightness: Brightness.dark,
    locale: Locale('he'),
    textScale: 2,
  ),
];

Widget _screen(WeatherCardView card) => Scaffold(
      body: Column(children: [card]),
    );

void main() {
  setUp(() => TestWidgetsFlutterBinding.instance.platformDispatcher.localeTestValue = const Locale('en', 'GB'));
  tearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearLocaleTestValue);

  const values = WeatherCardView(
    town: 'Haifa, IL',
    look: WeatherLook(WeatherKind.partlyCloudy),
    temperature: 17.2,
    humidity: 63,
    tomorrow: 19.4,
  );

  goldenTest(
    'weather card with values',
    fileName: 'weather_card_values',
    builder: () => goldenMatrix(variants: _variants, overrides: () => [], screen: () => _screen(values)),
  );

  goldenTest(
    'weather card with no value',
    fileName: 'weather_card_no_value',
    builder: () => goldenMatrix(
      variants: _variants,
      overrides: () => [],
      screen: () => _screen(const WeatherCardView(town: 'Haifa, IL')),
    ),
  );

  goldenTest(
    'weather card with one chip',
    fileName: 'weather_card_one_chip',
    builder: () => goldenMatrix(
      variants: _variants,
      overrides: () => [],
      screen: () => _screen(const WeatherCardView(
        town: 'Haifa, IL',
        look: WeatherLook(WeatherKind.rain),
        temperature: -3.4,
        humidity: 91,
      )),
    ),
  );

  goldenTest(
    'weather card at a large text scale',
    fileName: 'weather_card_large_text',
    builder: () => goldenMatrix(variants: _large, overrides: () => [], screen: () => _screen(values)),
  );
}
