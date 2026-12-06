import '../data/repositories/connection_repo.dart';
import '../data/database/tables/connections.dart';
import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';

import '../features/devices/devices_providers.dart' show homeBaseTopicProvider;
import '../features/settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import '../mqtt/endpoint.dart';
import '../mqtt/mqtt_manager.dart';
import '../mqtt/mqtt_status.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import '../features/gates/gate_store.dart' show saveGateEngine;
import 'engine_installer.dart';
import 'engine_status.dart';

/// [HubLink] over a Home's live broker connection.
class MqttHubLink implements HubLink {
  MqttHubLink(this._mgr);
  final MqttManager _mgr;

  @override
  Stream<String> listen(String topic) {
    final controller = StreamController<String>();
    final sub = _mgr.subscribe(topic).listen((m) => controller.add(m.payload));
    controller.onCancel = () async {
      await sub.cancel();
      _mgr.unsubscribe(topic);
    };
    return controller.stream;
  }

  @override
  void publish(String topic, String payload, {bool retain = false}) =>
      _mgr.publishRaw(topic, payload, qos: mc.MqttQos.atLeastOnce, retain: retain);

  @override
  bool get connected => _mgr.isConnected;

  /// How long [ready] waits for the SUBACK.
  static const readyWithin = Duration(seconds: 3);

  @override
  Future<bool> ready(String topic) async {
    try {
      await _mgr.subscribedOn(topic).timeout(readyWithin);
      return true;
    } catch (_) {
      return false; // refused, or no SUBACK in time
    }
  }
}

/// The Engine shipped inside this app (`hub/zigdash-engine.js`).
final engineSourceProvider =
    FutureProvider<String>((ref) => rootBundle.loadString(engineAsset));
const engineAsset = 'hub/zigdash-engine.js';

/// The Engine's source as this release ships it (3.10.2), never `main`: what
/// someone reads before installing is what ZigDash installs. Move the tag
/// to the release that ships a changed `hub/zigdash-engine.js`.
final engineSourceUrl =
    Uri.parse('https://github.com/giladtamam/zigdash/blob/v3.10.2/hub/zigdash-engine.js');

/// Everything the Automations screen and the dashboard banner show about a
/// Home's Engine.
class EngineView {
  const EngineView({
    required this.phase,
    this.hub,
    this.report,
    this.clockOff = false,
    this.declined = false,
    this.away = false,
    this.heardExtensions = false,
    this.connected = false,
  });

  /// Reached through the relay (3.1.7): installing, reinstalling and
  /// consent wait until the phone is home.
  final bool away;

  final HubEnginePhase phase;
  final HubInfo? hub;
  final EngineReport? report;

  /// The hub's clock is more than five minutes off the phone's.
  final bool clockOff;

  /// The user said "Not now" to the consent screen on this phone.
  final bool declined;

  /// `bridge/extensions` arrived (3.6.2): with [hub], tells a hub check
  /// that timed out apart (no info, or info but no extensions).
  final bool heardExtensions;

  /// 3.8.8: the Home's broker connection is up. A hub check that timed out
  /// without it never reached Zigbee2MQTT at all (no connection, not no
  /// info).
  final bool connected;

  bool get installed =>
      phase == HubEnginePhase.running ||
      phase == HubEnginePhase.paused ||
      phase == HubEnginePhase.stoppedSelf;
}

/// Watches `bridge/info`, `bridge/extensions` and the Engine's state for a
/// Home and re-decides the phase every 15 s, so silence turns into
/// "paused" without a new message. Silently re-saves an older Engine.
final engineViewProvider =
    StreamProvider.autoDispose.family<EngineView, String>((ref, connectionId) async* {
  // 3.2: through Zigbee2MQTT's page there is no broker for the Engine's
  // topics (Automations, Alerts, history): ask for it before anything.
  final home = await ref.read(connectionRepoProvider).getById(connectionId);
  if (transportOf(home?.transport) == ConnectionTransport.z2mPage) {
    yield const EngineView(phase: HubEnginePhase.needsBroker);
    return;
  }
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final base = ref.read(homeBaseTopicProvider(connectionId)) ?? 'zigbee2mqtt';
  final prefs = ref.read(sharedPreferencesProvider);
  final link = MqttHubLink(mgr);

  HubInfo? hub;
  List<String>? extensions;
  EngineReport? report;
  DateTime? heardAt;
  var clockOff = false;
  var updateTried = false;
  var connected = mgr.status == MqttStatus.connected;
  final startedAt = DateTime.now();
  bool viaRelay() => mgr.activeEndpoint == MqttEndpoint.relay;

  /// How long to wait for the Engine's word through the relay (3.1.7).
  const relayWait = Duration(seconds: 15);

  final out = StreamController<EngineView>();
  EngineView view() {
    final now = DateTime.now();
    final away = viaRelay();
    return EngineView(
      phase: EngineHealth.phase(
          hub: hub,
          extensions: extensions,
          report: report,
          lastHeardAt: heardAt,
          now: now,
          viaRelay: away,
          gaveUp: now.difference(startedAt) > relayWait),
      hub: hub,
      report: report,
      clockOff: clockOff,
      declined: engineDeclined(prefs, connectionId),
      away: away,
      heardExtensions: extensions != null,
      connected: connected,
    );
  }
  void emit() {
    if (out.isClosed) return;
    final v = view();
    out.add(v);
    rememberEngine(prefs, connectionId, v);
    // A silent update needs Zigbee2MQTT's bridge, which the relay never
    // carries: it waits until the phone is home.
    if (!updateTried && v.phase == HubEnginePhase.running && !v.away) {
      updateTried = true;
      unawaited(_updateIfOutdated(ref, link, base, report));
    }
  }

  final subs = <StreamSubscription<String>>[
    link.listen('$base/bridge/info').listen((raw) {
      hub = HubInfo.decode(raw) ?? hub;
      emit();
    }),
    link.listen('$base/bridge/extensions').listen((raw) {
      extensions = decodeExtensionNames(raw);
      emit();
    }),
    link.listen(EngineTopics.state).listen((raw) {
      report = EngineReport.decode(raw);
      final now = DateTime.now();
      heardAt = report == null ? null : now;
      clockOff = EngineHealth.clockOff(report, now);
      emit();
    }),
  ];
  // 3.8.8: whether the broker is connected, emitted only when it flips (a
  // retrying connection doesn't re-save the Engine's state each time).
  final statusSub = mgr.status$.listen((s) {
    if ((s == MqttStatus.connected) == connected) return;
    connected = s == MqttStatus.connected;
    emit();
  });
  final ticker = Timer.periodic(const Duration(seconds: 15), (_) => emit());
  // Through the relay, the wait for the Engine ends on time, not on a tick.
  final gaveUpTimer = Timer(relayWait + const Duration(milliseconds: 100), emit);
  ref.onDispose(() {
    ticker.cancel();
    gaveUpTimer.cancel();
    unawaited(statusSub.cancel());
    for (final s in subs) {
      unawaited(s.cancel());
    }
    unawaited(out.close());
  });
  emit();
  yield* out.stream;
});

Future<void> _updateIfOutdated(Ref ref, HubLink link, String base, EngineReport? report) async {
  try {
    final source = await ref.read(engineSourceProvider.future);
    if (EngineHealth.outdated(report, bundledEngineVersion(source))) {
      await EngineInstaller(link, base: base).install(source);
    }
  } catch (_) {
    // A failed silent update leaves the running Engine in place.
  }
}

/// The installer for a Home, over its live broker connection.
final engineInstallerProvider =
    FutureProvider.autoDispose.family<EngineInstaller, String>((ref, connectionId) async {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final base = ref.read(homeBaseTopicProvider(connectionId)) ?? 'zigbee2mqtt';
  return EngineInstaller(MqttHubLink(mgr), base: base);
});

String _installedKey(String connectionId) => 'engine.installed.$connectionId';

/// This phone has seen the Engine installed on the Home's hub.
bool engineKnownInstalled(SharedPreferences prefs, String connectionId) =>
    prefs.getBool(_installedKey(connectionId)) ?? false;

/// Keeps what the dashboard needs before any broker answers: whether this
/// phone has seen the Engine on the Home's hub, and (3.4.1) how many
/// Automations it last reported, for `app_started`; and (C8) that an
/// Engine that is gone presses no gates (the headless shortcut engine reads
/// it; a live report says it does, rememberGateEngine).
void rememberEngine(SharedPreferences prefs, String connectionId, EngineView v) {
  if (v.installed) {
    unawaited(prefs.setBool(_installedKey(connectionId), true));
    final rules = v.report?.rulesLoaded;
    if (rules != null && prefs.getInt(_rulesKey(connectionId)) != rules) {
      unawaited(prefs.setInt(_rulesKey(connectionId), rules));
    }
  } else if (v.phase == HubEnginePhase.notInstalled || v.phase == HubEnginePhase.needsConsent) {
    unawaited(prefs.remove(_installedKey(connectionId)));
    unawaited(prefs.remove(_rulesKey(connectionId)));
    unawaited(saveGateEngine(prefs, connectionId, false));
  } else if (v.phase == HubEnginePhase.tooOld) {
    unawaited(saveGateEngine(prefs, connectionId, false));
  }
}

String _rulesKey(String connectionId) => 'engine.rules.$connectionId';

/// How many Automations the Home's Engine last reported to this phone; 0
/// where this phone never saw an Engine there. A floor: it is as old as the
/// last time the dashboard or the Automations tab heard the Engine.
int engineKnownRules(SharedPreferences prefs, String connectionId) =>
    engineKnownInstalled(prefs, connectionId) ? prefs.getInt(_rulesKey(connectionId)) ?? 0 : 0;

String _declinedKey(String connectionId) => 'engine.declined.$connectionId';

bool engineDeclined(SharedPreferences prefs, String connectionId) =>
    prefs.getBool(_declinedKey(connectionId)) ?? false;

Future<void> setEngineDeclined(SharedPreferences prefs, String connectionId, bool declined) =>
    declined ? prefs.setBool(_declinedKey(connectionId), true) : prefs.remove(_declinedKey(connectionId));
