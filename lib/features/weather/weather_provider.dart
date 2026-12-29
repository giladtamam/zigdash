/// The weather card's state per Home (docs/design/weather-card.md, "Data",
/// "Switching it on"): the switch and the town on this phone, and the kept
/// forecast, fetched only while the app is in use and the rules of
/// [weatherMayFetch] allow.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../engine/automations_repo.dart' show Town;
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import '../settings/screens/settings_screen.dart' show appVersionProvider;
import 'weather_source.dart';
import 'weather_store.dart';

/// How often the card looks at the clock again, and may fetch.
const weatherTick = Duration(minutes: 30);

/// A tick's fetch waits a random part of this, so tablets don't ask at once.
const weatherJitter = Duration(minutes: 10);

final weatherStoreProvider = Provider<WeatherStore>((ref) => WeatherStore(ref.watch(sharedPreferencesProvider)));

/// The clock the weather rules read. Swapped in tests.
final weatherClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The phone's zone, for "today" in the source events. Swapped in tests.
final weatherOffsetProvider = Provider<UtcOffset>((ref) => localUtcOffset);

/// How many lifecycle observers the weather providers hold now: one per
/// listened Home, none when nothing listens.
@visibleForTesting
int get debugWeatherObservers => _observers;
var _observers = 0;

/// The tick's wait. Swapped in tests.
final weatherRandomProvider = Provider<Random>((ref) => Random());

/// Asks MET for a town's forecast. Swapped in tests: they never call MET.
typedef WeatherFetch = Future<WeatherAnswer> Function({
  required double lat,
  required double lon,
  required DateTime now,
  String? lastModified,
});

final weatherFetchProvider = Provider<WeatherFetch>((ref) => ({required lat, required lon, required now, lastModified}) async {
      var version = '0';
      try {
        version = await ref.read(appVersionProvider.future);
      } catch (_) {}
      final client = HttpClient()..connectionTimeout = weatherTimeout;
      try {
        return await fetchWeather(
          client: client,
          lat: lat,
          lon: lon,
          appVersion: version,
          now: now,
          lastModified: lastModified,
        );
      } finally {
        client.close(force: true);
      }
    });

/// A Home's switch and town for weather on this phone.
class WeatherSettings {
  const WeatherSettings({required this.on, this.town});
  final bool on;

  /// Null until one is picked for weather ("first time").
  final Town? town;
}

class WeatherSettingsNotifier extends FamilyNotifier<WeatherSettings, String> {
  WeatherStore get _store => ref.read(weatherStoreProvider);

  @override
  WeatherSettings build(String connectionId) {
    final store = ref.watch(weatherStoreProvider);
    return WeatherSettings(on: store.isOn(connectionId), town: store.town(connectionId));
  }

  /// Turns the card on or off. On needs a town: without one this does
  /// nothing (the settings row opens the picker first).
  Future<void> setOn(bool on) async {
    if (on && state.town == null) return;
    await _store.setOn(arg, on);
    state = WeatherSettings(on: on, town: state.town);
  }

  /// The town for weather, on this phone only: never the Home's
  /// automations town, never published.
  Future<void> setTown(Town town, {bool turnOn = false}) async {
    await _store.setTown(arg, town);
    if (turnOn) await _store.setOn(arg, true);
    state = WeatherSettings(on: turnOn || state.on, town: town);
  }
}

final weatherSettingsProvider =
    NotifierProvider.family<WeatherSettingsNotifier, WeatherSettings, String>(WeatherSettingsNotifier.new);

/// Platform countries that read °F (the platform locale's, not the app
/// language's, which may have no country).
const weatherFahrenheitCountries = {'US', 'BS', 'BZ', 'KY', 'PW', 'LR'};

/// Whether this phone reads °F, by its platform locale's country.
bool weatherRegionFahrenheit() =>
    weatherFahrenheitCountries.contains(WidgetsBinding.instance.platformDispatcher.locale.countryCode?.toUpperCase());

/// The unit picked on this phone, for every Home's card: true for °F, false
/// for °C, null until one is picked ([weatherRegionFahrenheit] decides).
class WeatherFahrenheitNotifier extends Notifier<bool?> {
  @override
  bool? build() => ref.watch(weatherStoreProvider).fahrenheit;

  Future<void> pick(bool fahrenheit) async {
    state = fahrenheit;
    await ref.read(weatherStoreProvider).setFahrenheit(fahrenheit);
  }
}

final weatherFahrenheitProvider = NotifierProvider<WeatherFahrenheitNotifier, bool?>(WeatherFahrenheitNotifier.new);

/// What the card draws from: the switch, the town, the kept forecast (null
/// when none for this town) and the time "now" is chosen at.
class WeatherView {
  const WeatherView({required this.on, required this.at, this.town, this.cache});
  final bool on;
  final DateTime at;
  final Town? town;
  final WeatherCache? cache;

  WeatherForecast? get forecast => cache?.forecast;
}

/// Kept for the process, across the card coming and going: fetches in
/// flight, the 30 minutes after a failed one, and the source events sent
/// today.
class _WeatherRun {
  /// A fetch in flight per Home and town, so a card that comes back while it
  /// runs waits for its answer instead of asking again.
  final busy = <String, Future<void>>{};
  final retry = <String, DateTime>{};
  final reported = <String>{};
}

final _weatherRunProvider = Provider<_WeatherRun>((ref) => _WeatherRun());

/// The resume observer, counted in [debugWeatherObservers] for as long as
/// it is registered.
class _Observer {
  _Observer(void Function() onResume) : _life = AppLifecycleListener(onResume: onResume) {
    _observers++;
  }
  final AppLifecycleListener _life;

  void dispose() {
    _life.dispose();
    _observers--;
  }
}

/// Whether the app is in use: fetches happen only then. No state yet counts
/// as in use: the provider is listened only while the card is on screen.
bool _inUse() {
  final s = WidgetsBinding.instance.lifecycleState;
  return s == null || s == AppLifecycleState.resumed;
}

class WeatherNotifier extends AutoDisposeFamilyNotifier<WeatherView, String> {
  var _alive = false;

  @override
  WeatherView build(String connectionId) {
    final settings = ref.watch(weatherSettingsProvider(connectionId));
    _alive = true;
    // Only while something listens: the observer and the tick go with it.
    final life = _Observer(_now);
    Timer? jitter;
    final tick = Timer.periodic(weatherTick, (_) {
      if (!_alive) return;
      state = _view();
      jitter?.cancel();
      final wait = ref.read(weatherRandomProvider).nextInt(weatherJitter.inSeconds + 1);
      jitter = Timer(Duration(seconds: wait), _fetch);
    });
    ref.onDispose(() {
      _alive = false;
      life.dispose();
      tick.cancel();
      jitter?.cancel();
    });
    // First listen, a town change, the switch turned on: at once.
    scheduleMicrotask(_fetch);
    return _view(settings);
  }

  WeatherView _view([WeatherSettings? s]) {
    final WeatherSettings settings = s ?? ref.read(weatherSettingsProvider(arg));
    return WeatherView(
      on: settings.on,
      town: settings.town,
      cache: settings.town == null ? null : ref.read(weatherStoreProvider).cache(arg),
      at: ref.read(weatherClockProvider)(),
    );
  }

  void _now() {
    if (!_alive) return;
    state = _view();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!_alive || !_inUse()) return;
    final id = arg;
    final settings = ref.read(weatherSettingsProvider(id));
    final town = settings.town;
    if (!settings.on || town == null) return;
    final store = ref.read(weatherStoreProvider);
    final run = ref.read(_weatherRunProvider);
    final clock = ref.read(weatherClockProvider);
    final analytics = ref.read(analyticsProvider);
    final offset = ref.read(weatherOffsetProvider);
    final fetch = ref.read(weatherFetchProvider);
    final now = clock();
    final key = '$id ${weatherCoord(town.lat)},${weatherCoord(town.lon)}';
    final pending = run.busy[key];
    if (pending != null) {
      // The answer lands in the store; this card may be a newer one than the
      // card that asked, so it reads the store once the answer is in.
      try {
        await pending;
      } catch (_) {}
      if (_alive) state = _view();
      return;
    }
    final cache = store.cache(id);
    if (!weatherMayFetch(now: now, cache: cache, holdUntil: store.holdUntil(now), retryNotBefore: run.retry[key])) {
      return;
    }
    Future<void> receive() async {
      final answer = await fetch(lat: town.lat, lon: town.lon, now: now, lastModified: cache?.lastModified);
      // The town may have changed meanwhile: an answer for the old one is
      // not kept as the new one's.
      final current = store.town(id);
      bool still(WeatherCache c) => current != null && c.isFor(current);
      switch (answer) {
        case WeatherData():
          run.retry.remove(key);
          final fresh = WeatherCache(
            lat: town.lat,
            lon: town.lon,
            forecast: answer.forecast,
            fetchedAt: now,
            lastModified: answer.lastModified,
            expires: answer.expires,
          );
          if (still(fresh)) await store.setCache(id, fresh);
          if (answer.deprecated) _report(run, analytics, offset, WeatherSourceIssue.deprecated, now);
        case WeatherNotModified():
          run.retry.remove(key);
          if (cache != null && still(cache)) await store.setCache(id, cache.notModified(answer.expires, now));
        case WeatherHold():
          await store.hold(answer.until, now: now);
          if (answer.blocked) _report(run, analytics, offset, WeatherSourceIssue.blocked, now);
        case WeatherRetry():
          run.retry[key] = answer.notBefore;
      }
    }

    Future<void> ask() async {
      try {
        await receive();
      } catch (_) {
        // Its own code failed (a store write): not before 30 minutes, as
        // after a timeout.
        run.retry[key] = now.add(weatherRetryAfter);
      }
    }

    final job = ask();
    run.busy[key] = job;
    try {
      await job;
    } finally {
      run.busy.remove(key);
    }
    if (_alive) state = _view();
  }

  /// Once per process per local day.
  void _report(_WeatherRun run, Analytics analytics, UtcOffset offset, WeatherSourceIssue issue, DateTime now) {
    if (run.reported.add('${issue.name} ${weatherLocalDate(now, offset)}')) {
      analytics.track(WeatherSource(issue));
    }
  }
}

final weatherProvider =
    NotifierProvider.autoDispose.family<WeatherNotifier, WeatherView, String>(WeatherNotifier.new);
