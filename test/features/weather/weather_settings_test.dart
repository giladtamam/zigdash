// Home settings' Weather row (docs/design/weather-card.md, "Switching it
// on", "Details that win"), driven by taps. A fake stands in for MET: no
// test calls it.
import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/core/theme/font_licenses.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/last_known/last_known_db.dart';
import 'package:zigdash/data/last_known/last_known_store.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/automations_repo.dart';
import 'package:zigdash/engine/town_picker.dart';
import 'package:zigdash/features/chat/chat_linker.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/home_settings_screen.dart';
import 'package:zigdash/features/weather/weather_provider.dart';
import 'package:zigdash/features/weather/weather_source.dart';
import 'package:zigdash/features/weather/weather_store.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_setup.dart';

Connection _home({String id = 'c1', String host = '192.168.1.10'}) => Connection(
      transport: ConnectionTransport.mqtt,
      id: id,
      name: 'Home',
      host: host,
      port: 1883,
      protocol: MqttProtocol.tcp,
      keepAliveSeconds: 60,
      autoConnect: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

/// Springfield is in the file eight times; the one this home's automations
/// use is the third by size, so a search by name alone lists it third.
final _towns = parseTowns([
  'Springfield\t\tUS\t37.22\t-93.3',
  'Springfield\t\tUS\t42.1\t-72.59',
  'Springfield\t\tUS\t39.92\t-83.81',
  'Haifa\t\tIL\t32.81\t35',
  'Misato\t\tJP\t35.83\t139.87',
].join('\n'));

const _springfield = Town(name: 'Springfield, US', lat: 39.92, lon: -83.81);

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

/// The Home's automations: counts every way to the hub's sunrise place.
class _Repo extends AutomationsRepo {
  _Repo(SharedPreferences prefs) : super((_) async => throw StateError('the broker was asked'), prefs);
  var setTowns = 0, metas = 0;

  @override
  Future<void> setTown(String connectionId, Town town) async {
    setTowns++;
    await super.setTown(connectionId, town);
  }

  @override
  Future<void> publishMeta(String connectionId, {MqttManager? mgr}) async {
    metas++;
    await super.publishMeta(connectionId, mgr: mgr);
  }
}

class _Met {
  final asked = <(double, double)>[];
  Future<WeatherAnswer> call({required double lat, required double lon, required DateTime now, String? lastModified}) async {
    asked.add((lat, lon));
    return WeatherRetry(now.add(weatherRetryAfter));
  }
}

/// A store whose switch write waits for [gate], so Home settings can close
/// in between.
class _SlowStore extends WeatherStore {
  _SlowStore(super.prefs);
  final gate = Completer<void>();

  @override
  Future<void> setOn(String connectionId, bool on) async {
    await gate.future;
    await super.setOn(connectionId, on);
  }
}

late SharedPreferences _prefs;
late _Sink _sink;
late _Met _met;
late _Repo _repo;

/// Opens Home settings for [home]; [card] mounts a listener of the weather
/// provider, as the card on the dashboard would be. Home settings closes
/// when [shown] turns false; [slow] gives the store a gated switch write.
Future<void> _open(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Connection? home,
  bool card = false,
  ValueNotifier<bool>? shown,
  void Function(_SlowStore store)? slow,
}) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  debugTowns = _towns;
  addTearDown(() => debugTowns = null);
  SharedPreferences.setMockInitialValues(prefs);
  _prefs = await SharedPreferences.getInstance();
  _sink = _Sink();
  _met = _Met();
  _repo = _Repo(_prefs);
  final h = home ?? _home();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([h])),
      homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
      remoteHomeProvider.overrideWith((ref, _) async => null),
      founderStatusProvider.overrideWith((ref, _) async => null),
      chatRowStateProvider.overrideWith((ref, _) => ChatRowState.noPro),
      analyticsProvider.overrideWithValue(Analytics(_sink, enabled: true)),
      automationsRepoProvider.overrideWithValue(_repo),
      weatherFetchProvider.overrideWithValue(_met.call),
      if (slow != null)
        weatherStoreProvider.overrideWith((ref) {
          final store = _SlowStore(ref.watch(sharedPreferencesProvider));
          slow(store);
          return store;
        }),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Column(children: [
        if (card) Consumer(builder: (_, ref, _) => Text('card ${ref.watch(weatherProvider(h.id)).on}')),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: shown ?? ValueNotifier(true),
            builder: (_, show, _) => show ? HomeSettingsScreen(connectionId: h.id) : const SizedBox(),
          ),
        ),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

final _row = find.byKey(const Key('home-weather'));
final _switch = find.byKey(const Key('home-weather-switch'));
final _search = find.byKey(const Key('town-search'));
final _unit = find.byKey(const Key('home-weather-unit'));
bool _fahrenheit(WidgetTester tester) => tester.widget<SegmentedButton<bool>>(_unit).selected.single;

bool _on(WidgetTester tester) => tester.widget<Switch>(_switch).value;
String _subtitle(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: _row, matching: find.byType(Text)).at(1)).data!;
String _searchText(WidgetTester tester) => tester.widget<TextField>(_search).controller!.text;
List<String> _weatherEvents() => [
      for (final e in _sink.sent)
        if (e.$1 == 'feature_used' && e.$2['feature'] == 'weather_card') e.$2['feature']!,
    ];

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  testWidgets('one Weather row, off by default, naming MET Norway', (tester) async {
    await _open(tester);
    expect(_row, findsOneWidget);
    expect(find.descendant(of: _row, matching: find.text('Weather')), findsOneWidget);
    expect(_subtitle(tester), 'MET Norway');
    expect(_on(tester), isFalse);
    await _close(tester);
  });

  testWidgets('not offered for the demo home', (tester) async {
    await _open(tester, home: _home(host: 'demo.local'));
    expect(find.text('Delete home'), findsOneWidget);
    expect(_row, findsNothing);
    await _close(tester);
  });

  testWidgets(
      'first switch-on opens the picker with the automations town typed in and that exact one first; '
      'picking turns the card on', (tester) async {
    await _open(tester, prefs: {'automations.town.c1': '{"name":"Springfield, US","lat":39.92,"lon":-83.81}'}, card: true);
    expect(find.text('card false'), findsOneWidget);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_search, findsOneWidget);
    expect(_searchText(tester), 'Springfield');
    expect(find.text('Sent to MET Norway to get the weather.'), findsOneWidget);
    expect(find.text('Used only for sunrise and sunset. Stored on your hub, never your location.'), findsNothing);
    expect(_met.asked, isEmpty, reason: 'nothing asked of MET before a pick');
    expect(_on(tester), isFalse);
    // The first result, as the user sees it.
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byType(ListTile)).first);
    await tester.pumpAndSettle();
    final town = Town.fromJson(jsonDecode(_prefs.getString('weather.town.c1')!))!;
    expect((town.name, town.lat, town.lon), (_springfield.name, _springfield.lat, _springfield.lon));
    expect(_on(tester), isTrue);
    expect(_prefs.getBool('weather.on.c1'), isTrue);
    expect(_subtitle(tester), '\u2068Springfield\u2069 · MET Norway');
    expect(find.text('card true'), findsOneWidget);
    expect(_met.asked, [(39.92, -83.81)], reason: 'asked once the town was picked');
    expect(_weatherEvents(), ['weather_card']);
    expect(_repo.setTowns + _repo.metas, 0);
    await _close(tester);
  });

  testWidgets('backing out of the first switch-on changes nothing', (tester) async {
    await _open(tester, card: true);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_searchText(tester), '', reason: 'this phone knows no automations town');
    await tester.tapAt(const Offset(10, 10)); // outside the sheet
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(_on(tester), isFalse);
    expect(_prefs.getKeys().where((k) => k.startsWith('weather.')), isEmpty);
    expect(_met.asked, isEmpty);
    expect(_weatherEvents(), isEmpty);
    await _close(tester);
  });

  testWidgets('a row tap with no town opens the same picker and never turns the card on', (tester) async {
    await _open(tester, prefs: {'automations.town.c1': '{"name":"Springfield, US","lat":39.92,"lon":-83.81}'});
    await tester.tap(find.descendant(of: _row, matching: find.text('Weather')));
    await tester.pumpAndSettle();
    expect(_searchText(tester), 'Springfield');
    expect(find.text('Sent to MET Norway to get the weather.'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.byType(ListTile)).first);
    await tester.pumpAndSettle();
    expect(Town.fromJson(jsonDecode(_prefs.getString('weather.town.c1')!))!.lat, 39.92);
    expect(_on(tester), isFalse);
    expect(_prefs.getBool('weather.on.c1'), isNull);
    expect(_subtitle(tester), '\u2068Springfield\u2069 · MET Norway');
    expect(_weatherEvents(), isEmpty);
    // Now the switch turns it on without a picker.
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(_on(tester), isTrue);
    expect(_weatherEvents(), ['weather_card']);
    await _close(tester);
  });

  testWidgets('with the card on, a row tap changes only the town; the switch turns it off and on', (tester) async {
    await _open(tester, prefs: {
      'weather.on.c1': true,
      'weather.town.c1': '{"name":"Haifa, IL","lat":32.81,"lon":35.0}',
      'automations.town.c1': '{"name":"Springfield, US","lat":39.92,"lon":-83.81}',
    });
    expect(_on(tester), isTrue);
    expect(_subtitle(tester), '\u2068Haifa\u2069 · MET Norway');
    await tester.tap(find.descendant(of: _row, matching: find.text('Weather')));
    await tester.pumpAndSettle();
    expect(_searchText(tester), '', reason: 'a town is chosen already: nothing typed for the user');
    await tester.enterText(_search, 'Misa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Misato'));
    await tester.pumpAndSettle();
    expect(_subtitle(tester), '\u2068Misato\u2069 · MET Norway');
    expect(_on(tester), isTrue);
    // Backing out of a change keeps the town.
    await tester.tap(find.descendant(of: _row, matching: find.text('Weather')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(_subtitle(tester), '\u2068Misato\u2069 · MET Norway');
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_on(tester), isFalse);
    expect(_prefs.getBool('weather.on.c1'), isFalse);
    expect(_subtitle(tester), '\u2068Misato\u2069 · MET Norway', reason: 'the town stays, on or off');
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_search, findsNothing, reason: 'not the first time: no picker');
    expect(_on(tester), isTrue);
    expect(_weatherEvents(), ['weather_card']);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_on(tester), isTrue);
    expect(_weatherEvents(), ['weather_card'], reason: 'once in a session');
    await _close(tester);
  });

  testWidgets('°C or °F: under the row only while the card is on, from the phone\'s region until one is picked',
      (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    await _open(tester, prefs: {'weather.town.c1': '{"name":"Haifa, IL","lat":32.81,"lon":35.0}'}, card: true);
    expect(_unit, findsNothing, reason: 'the card is off');
    final before = tester.element(_switch);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(tester.element(_switch), same(before), reason: 'the same switch: it slides, and keeps the focus');
    expect(_unit, findsOneWidget);
    // The test font is far wider than a phone's: room for the word and the
    // buttons on one line, as on a phone.
    tester.view.physicalSize = const Size(1500, 6000);
    await tester.pumpAndSettle();
    expect(tester.getRect(_unit).right, tester.getRect(_switch).right, reason: 'in line with the switch');
    tester.view.physicalSize = const Size(1080, 6000);
    await tester.pumpAndSettle();
    expect(find.text('Temperature'), findsOneWidget);
    expect(_fahrenheit(tester), isTrue, reason: 'a phone in US English');
    expect(_prefs.containsKey('weather.fahrenheit'), isFalse, reason: 'nothing picked yet');
    final asked = _met.asked.length;
    await tester.tap(find.text('°C'));
    await tester.pumpAndSettle();
    expect(_fahrenheit(tester), isFalse);
    expect(_prefs.getBool('weather.fahrenheit'), isFalse);
    expect(_search, findsNothing, reason: 'the unit never opens the town picker');
    expect(_met.asked.length, asked, reason: 'nothing is asked of MET');
    // The switch off and on keeps it.
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_unit, findsNothing);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(_fahrenheit(tester), isFalse);
    expect(_repo.setTowns + _repo.metas, 0);
    await _close(tester);
    // A new start of the app keeps it too; another Home has the same unit.
    await _open(tester, home: _home(id: 'c2'), prefs: {
      'weather.fahrenheit': false,
      'weather.on.c2': true,
      'weather.town.c2': '{"name":"Misato, JP","lat":35.83,"lon":139.87}',
    });
    expect(_fahrenheit(tester), isFalse);
    await _close(tester);
  });

  testWidgets('°C or °F on a small phone with large text, in Hebrew: all of it on screen, "°C" not turned around',
      (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('he', 'IL')];
    tester.platformDispatcher.localeTestValue = const Locale('he', 'IL');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _open(tester, prefs: {'weather.on.c1': true, 'weather.town.c1': '{"name":"Haifa, IL","lat":32.81,"lon":35.0}'});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_unit, 100);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_fahrenheit(tester), isFalse, reason: 'a phone in Israel');
    for (final f in [_unit, find.text('טמפרטורה')]) {
      final r = tester.getRect(f);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(320));
    }
    expect(tester.widget<Text>(find.text('°C')).textDirection, TextDirection.ltr);
    await tester.tap(find.text('°F'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_prefs.getBool('weather.fahrenheit'), isTrue);
    await _close(tester);
  });

  testWidgets('Home settings closing while the picker is open: the pick is saved, nothing breaks', (tester) async {
    final shown = ValueNotifier(true);
    await _open(tester, shown: shown);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.enterText(_search, 'Haifa');
    await tester.pumpAndSettle();
    shown.value = false;
    await tester.pump();
    expect(_row, findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'Haifa'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(Town.fromJson(jsonDecode(_prefs.getString('weather.town.c1')!))!.name, 'Haifa, IL');
    expect(_prefs.getBool('weather.on.c1'), isTrue);
    expect(_weatherEvents(), ['weather_card']);
    await _close(tester);
  });

  testWidgets('a small phone whose keyboard pushes the row out of the list: the pick is saved, the card on',
      (tester) async {
    await _open(tester, card: true);
    // 412 x 915, text 1.3 times, the row at the bottom edge.
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_row, 100);
    await Scrollable.ensureVisible(tester.element(_row), alignment: 1);
    await tester.pumpAndSettle();
    expect(tester.getRect(_row).bottom, moreOrLessEquals(tester.getRect(find.byType(ListView)).bottom, epsilon: 1));
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    // The picker's keyboard opens: the list shrinks and lets go of the row.
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(_row, findsNothing, reason: 'the row is out of the list while the picker is open');
    await tester.enterText(_search, 'Haifa');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Haifa'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(Town.fromJson(jsonDecode(_prefs.getString('weather.town.c1')!))!.name, 'Haifa, IL');
    expect(_prefs.getBool('weather.on.c1'), isTrue);
    expect(find.text('card true'), findsOneWidget);
    expect(_weatherEvents(), ['weather_card']);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_row, 100);
    expect(_on(tester), isTrue);
    await _close(tester);
  });

  testWidgets('Home settings closing while the switch is saved: the card is on and counted once', (tester) async {
    final shown = ValueNotifier(true);
    late _SlowStore store;
    await _open(
      tester,
      prefs: {'weather.town.c1': '{"name":"Haifa, IL","lat":32.81,"lon":35.0}'},
      shown: shown,
      slow: (s) => store = s,
    );
    await tester.tap(_switch);
    await tester.pump();
    shown.value = false;
    await tester.pump();
    expect(_row, findsNothing);
    store.gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_prefs.getBool('weather.on.c1'), isTrue);
    expect(_weatherEvents(), ['weather_card']);
    await _close(tester);
  });

  testWidgets("a second phone turning weather on leaves the home's place alone", (tester) async {
    // This phone has no automations town: another phone set the Home's
    // sunrise place on the hub. Turning weather on here must not touch it.
    await _open(tester, card: true);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.enterText(_search, 'Haifa');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Haifa'));
    await tester.pumpAndSettle();
    expect(_on(tester), isTrue);
    expect(_repo.setTowns, 0, reason: 'setTown is never called');
    expect(_repo.metas, 0, reason: 'nothing is published to the broker');
    expect(_prefs.containsKey('automations.town.c1'), isFalse);
    expect(_repo.town('c1'), isNull);
    await _close(tester);
  });

  testWidgets('the picker keeps the sunrise line for automations', (tester) async {
    debugTowns = _towns;
    addTearDown(() => debugTowns = null);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) => TextButton(onPressed: () => pickTown(context), child: const Text('pick'))),
    ));
    await tester.tap(find.text('pick'));
    await tester.pumpAndSettle();
    expect(find.text('Used only for sunrise and sunset. Stored on your hub, never your location.'), findsOneWidget);
    expect(find.text('Sent to MET Norway to get the weather.'), findsNothing);
  });

  test('pinTown: the exact town first, by name, country and coordinates', () {
    final results = searchTowns(_towns, 'Springfield');
    expect(results.map((t) => t.lat), [37.22, 42.1, 39.92]);
    expect(pinTown(_towns, results, _springfield, 'Springfield').map((t) => t.lat), [39.92, 37.22, 42.1]);
    // Another country or other coordinates: no pin.
    expect(pinTown(_towns, results, const Town(name: 'Springfield, GB', lat: 39.92, lon: -83.81), 'Springfield'), results);
    expect(pinTown(_towns, results, const Town(name: 'Springfield, US', lat: 1, lon: 1), 'Springfield'), results);
    // A query that no longer finds it: no pin.
    expect(pinTown(_towns, searchTowns(_towns, 'Hai'), _springfield, 'Hai').map((t) => t.name), ['Haifa']);
    expect(townShortName('Misato, Saitama, JP'), 'Misato, Saitama');
    expect(townShortName('Haifa'), 'Haifa');
  });

  testWidgets("removing a home removes its weather keys, and only its own", (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    late ProviderContainer c;
    late String id;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({'weather.hold_until': '2026-12-27T20:00:00.000Z'});
      FlutterSecureStorage.setMockInitialValues({});
      _prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.test(NativeDatabase.memory());
      final last = LastKnownDb.test(NativeDatabase.memory());
      c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        appDatabaseProvider.overrideWithValue(db),
        lastKnownStoreProvider.overrideWithValue(LastKnownStore(() => last)),
        remoteHomeProvider.overrideWith((ref, _) async => null),
        founderStatusProvider.overrideWith((ref, _) async => null),
        chatRowStateProvider.overrideWith((ref, _) => ChatRowState.noPro),
      ]);
      id = await c.read(connectionRepoProvider).create(name: 'Cabin', host: '127.0.0.1', port: 9, protocol: MqttProtocol.tcp);
      for (final home in [id, 'other']) {
        await _prefs.setBool('weather.on.$home', true);
        await _prefs.setString('weather.town.$home', '{"name":"Haifa, IL","lat":32.81,"lon":35.0}');
        await _prefs.setString('weather.cache.$home', '{}');
      }
    });
    Future<void> settle([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('START')),
          routes: [GoRoute(path: 'home', builder: (_, _) => HomeSettingsScreen(connectionId: id))],
        ),
      ],
      initialLocation: '/home',
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    await settle();
    expect(_row, findsOneWidget);
    await tester.tap(find.text('Delete home'));
    await settle(3);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    for (var i = 0; i < 40 && find.byType(HomeSettingsScreen).evaluate().isNotEmpty; i++) {
      await settle(1);
    }
    expect(find.byType(HomeSettingsScreen), findsNothing);
    // A town picked while the home was being removed lands now.
    await tester.runAsync(() async {
      await _prefs.setBool('weather.on.$id', true);
      await _prefs.setString('weather.town.$id', '{"name":"Haifa, IL","lat":32.81,"lon":35.0}');
    });
    await settle(40);
    expect(_prefs.getKeys().where((k) => k.startsWith('weather.') && k.endsWith('.$id')), isEmpty);
    expect(_prefs.getKeys().where((k) => k.endsWith('.other')), hasLength(3));
    expect(_prefs.containsKey('weather.hold_until'), isTrue, reason: "the hold is the phone's");
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async => c.dispose());
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('the licences name MET Norway', (tester) async {
    registerFontLicenses();
    final entries = <LicenseEntry>[];
    await tester.runAsync(() async {
      await for (final e in LicenseRegistry.licenses) {
        entries.add(e);
      }
    });
    final met = entries.where((e) => e.packages.contains('MET Norway'));
    expect(met, isNotEmpty);
    expect(met.first.paragraphs.map((p) => p.text).join(),
        'Weather data from MET Norway (NLOD 2.0 / CC BY 4.0), https://api.met.no/');
  });
}

