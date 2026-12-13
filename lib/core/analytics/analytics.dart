import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:aptabase_flutter/aptabase_flutter.dart';
import 'package:aptabase_flutter/storage_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/settings/providers/settings_controller.dart';
import '../build/store_capture.dart';
import 'analytics_events.dart';

export 'analytics_events.dart';

/// The Aptabase app key, from `--dart-define=ZIGDASH_ANALYTICS_KEY`. Builds
/// without it (F-Droid, local) contain no analytics: the SDK is never
/// started and no consent is asked (ADR 0006).
const analyticsKey = String.fromEnvironment('ZIGDASH_ANALYTICS_KEY');

/// Where the events go, from `--dart-define=ZIGDASH_ANALYTICS_HOST`: the
/// origin of a self-hosted Aptabase (no trailing slash; the SDK appends
/// `/api/v0/events`). Required with a self-hosted key (`A-SH-…`), which the
/// SDK otherwise refuses; ignored with a cloud key.
const analyticsHost = String.fromEnvironment('ZIGDASH_ANALYTICS_HOST');

/// Whether this build can send usage data at all.
final analyticsAvailableProvider = Provider<bool>(
  (ref) =>
      analyticsKey.isNotEmpty && !storeCapture && !ref.watch(testDeviceProvider),
);

/// Whether this is one of Google's test devices (Play's pre-launch report):
/// they tap every button of every build, and were most of the events until
/// 3.1.2. Read once at start ([readTestDevice]); false otherwise.
final testDeviceProvider = Provider<bool>((ref) => false);

/// Asks Android whether this is a Google test device; false when it can't say.
Future<bool> readTestDevice() async {
  try {
    return await const MethodChannel('zigdash/app')
            .invokeMethod<bool>('isTestDevice')
            .timeout(const Duration(seconds: 2)) ??
        false;
  } catch (_) {
    return false;
  }
}

/// The privacy policy's section listing every event (opened by "What's
/// shared").
final usageDataPolicyUrl = Uri.parse(
    'https://github.com/giladtamam/zigdash/blob/main/store/PRIVACY.md#anonymous-usage-data');

enum AnalyticsConsent { unasked, granted, declined }

const _kConsent = 'analytics_consent';

/// The user's choice, stored as a bool; absent means never asked.
class AnalyticsConsentController extends Notifier<AnalyticsConsent> {
  @override
  AnalyticsConsent build() =>
      switch (ref.read(sharedPreferencesProvider).getBool(_kConsent)) {
        true => AnalyticsConsent.granted,
        false => AnalyticsConsent.declined,
        null => AnalyticsConsent.unasked,
      };

  Future<void> set(bool share) async {
    await ref.read(sharedPreferencesProvider).setBool(_kConsent, share);
    state = share ? AnalyticsConsent.granted : AnalyticsConsent.declined;
  }
}

final analyticsConsentProvider =
    NotifierProvider<AnalyticsConsentController, AnalyticsConsent>(
        AnalyticsConsentController.new);

/// Where events go. Swapped for a fake in tests.
abstract interface class AnalyticsSink {
  /// Starts sending; the first call starts the SDK.
  Future<void> start();

  /// Stops sending and deletes every unsent event.
  Future<void> stop();

  void send(String name, Map<String, String> props);
}

/// Aptabase, with a queue ZigDash owns: the SDK has no off switch once
/// started, so opting out empties the queue and refuses new events.
class AptabaseSink implements AnalyticsSink {
  AptabaseSink(this._key, {String host = ''}) : _host = host;

  final String _key;
  final String _host;
  final _queue = ConsentQueue();
  bool _initialized = false;

  @override
  Future<void> start() async {
    _queue.enabled = true;
    if (_initialized) return;
    _initialized = true;
    await Aptabase.init(
      _key,
      InitOptions(host: _host.isEmpty ? null : _host),
      _queue,
    );
  }

  @override
  Future<void> stop() async {
    _queue.enabled = false;
    await _queue.clear();
  }

  @override
  void send(String name, Map<String, String> props) {
    if (!_initialized || !_queue.enabled) return;
    Aptabase.instance.trackEvent(name, props);
  }
}

/// Aptabase's unsent events, kept only while the user shares usage data.
@visibleForTesting
class ConsentQueue extends StorageManager {
  static const _prefix = 'aptabase_';
  final _events = <String, String>{};
  bool enabled = false;

  @override
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      final value = prefs.get(key);
      if (value is String) _events[key] = value;
    }
  }

  @override
  Future<Iterable<MapEntry<String, String>>> getItems(int length) async =>
      enabled ? _events.entries.take(length).toList() : const [];

  @override
  Future<void> addEvent(String key, String event) async {
    if (!enabled) return;
    // Aptabase's key is the millisecond and the event's name: two setup
    // steps in one tap had the same one, and the second replaced the first.
    var own = key;
    for (var n = 2; _events.containsKey(own); n++) {
      own = '${key}_$n';
    }
    _events[own] = event;
    await (await SharedPreferences.getInstance()).setString(own, event);
  }

  @override
  Future<void> deleteEvents(Set<String> keys) async {
    _events.removeWhere((k, _) => keys.contains(k));
    final prefs = await SharedPreferences.getInstance();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  Future<void> clear() async {
    _events.clear();
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await prefs.remove(key);
    }
  }
}

final analyticsSinkProvider =
    Provider<AnalyticsSink>(
  (ref) => AptabaseSink(analyticsKey, host: analyticsHost),
);

/// Records [AnalyticsEvent]s when the build can send and the user opted in;
/// does nothing otherwise. Feature events are sent once per session; a
/// device page, once per kind of device (device-page-by-kind.md).
class Analytics {
  Analytics(this._sink, {required this.enabled});

  final AnalyticsSink _sink;
  final bool enabled;
  final _featuresSeen = <(Feature, Enum?)>{};

  void track(AnalyticsEvent event) {
    if (!enabled) return;
    if (event is FeatureUsed &&
        event.feature != Feature.tileAdded &&
        !_featuresSeen.add((
          event.feature,
          // Only a device page is told apart by its kind: controlling
          // carries a kind too and stays once per session.
          event.feature == Feature.devicePage ? event.tile : null,
        ))) {
      return;
    }
    _sink.send(event.name, event.props);
  }
}

final analyticsProvider = Provider<Analytics>((ref) {
  final sink = ref.watch(analyticsSinkProvider);
  // A build without a key never touches the SDK or its queue.
  if (!ref.watch(analyticsAvailableProvider)) {
    return Analytics(sink, enabled: false);
  }
  final on = ref.watch(analyticsConsentProvider) == AnalyticsConsent.granted;
  if (on) {
    sink.start();
  } else {
    sink.stop();
  }
  return Analytics(sink, enabled: on);
});
