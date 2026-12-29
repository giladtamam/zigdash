import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/weather/weather_card.dart';
import 'package:zigdash/features/weather/weather_settings_row.dart';
import 'package:zigdash/features/weather/weather_source.dart';

import 'golden_harness.dart';

// weather-card.md, "Tests: Goldens": the card with values, with "—", with
// one chip (tomorrow's highest missing) and at a large text scale; light
// and dark, left to right and Hebrew. The card as the dashboard draws it,
// on a phone, in °C.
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

// Home settings' row with the card on, so °C and °F under it; the last two on
// a small phone, where the buttons go under the word.
const _row = Size(412, 144);

const _rows = [
  GoldenVariant(name: 'row light en', size: _row),
  GoldenVariant(name: 'row dark en', size: _row, brightness: Brightness.dark),
  GoldenVariant(name: 'row light he', size: _row, locale: Locale('he')),
  GoldenVariant(name: 'row dark he', size: _row, brightness: Brightness.dark, locale: Locale('he')),
  GoldenVariant(name: 'row light en 2x', size: Size(320, 240), textScale: 2),
  GoldenVariant(name: 'row dark he 2x', size: Size(320, 240), brightness: Brightness.dark, locale: Locale('he'), textScale: 2),
];

Widget _screen(WeatherCardView card) => Scaffold(
      body: Column(children: [card]),
    );

void main() {
  late SharedPreferences prefs;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'weather.on.c1': true,
      'weather.town.c1': '{"name":"Haifa, IL","lat":32.81,"lon":35.0}',
      // Picked, so the picture never follows the region of the computer.
      'weather.fahrenheit': false,
    });
    prefs = await SharedPreferences.getInstance();
  });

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

  goldenTest(
    'the weather row in Home settings, with °C and °F',
    fileName: 'weather_settings_row',
    builder: () => goldenMatrix(
      variants: _rows,
      overrides: () => [sharedPreferencesProvider.overrideWithValue(prefs)],
      screen: () => const Scaffold(body: Column(children: [WeatherSettingsRow(connectionId: 'c1')])),
    ),
  );
}
