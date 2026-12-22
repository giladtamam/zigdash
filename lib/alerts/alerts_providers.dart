import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shortcuts/shortcut_service.dart' show appChannel;

import '../engine/engine_providers.dart' show EngineView, engineViewProvider;
import '../engine/engine_status.dart' show EngineHealth, HubEnginePhase;
import '../mqtt/providers/mqtt_manager_provider.dart';
import 'alert_event.dart';
import 'alert_push.dart';
import 'alerts_config.dart';

/// Hub readiness for editing alerts, and specifically for v2 alerts (`co` and
/// `limit`, docs/design/alert-limits.md §4.4).
enum AlertsHubReadiness {
  ready,
  checking,
  away,
  offline,
  needsHubUpdate,
  nodeRedRunning,
  paused,
  hubNotReady,
}

/// Evaluates whether the hub can save and run v2 alerts (`co`, `limit`) right
/// now. Evaluated top-to-bottom per docs/design/alert-limits.md §4.4.
AlertsHubReadiness judgeAlertsHub(EngineView? view, bool? online) {
  if (view == null || view.phase == HubEnginePhase.checking) {
    return AlertsHubReadiness.checking;
  }
  if (view.phase == HubEnginePhase.needsBroker ||
      view.phase == HubEnginePhase.demo) {
    return AlertsHubReadiness.hubNotReady;
  }
  if (view.away) return AlertsHubReadiness.away;
  if (!view.connected) return AlertsHubReadiness.offline;
  final report = view.report;
  if (view.phase == HubEnginePhase.running ||
      view.phase == HubEnginePhase.stoppedSelf) {
    if (report == null) return AlertsHubReadiness.checking;
    if (report.alertsRunner == 'node_red') {
      return AlertsHubReadiness.nodeRedRunning;
    }
    if (report.supportsAlertLimits) return AlertsHubReadiness.ready;
    return AlertsHubReadiness.needsHubUpdate;
  }
  if ((view.phase == HubEnginePhase.notInstalled ||
          view.phase == HubEnginePhase.needsConsent ||
          view.phase == HubEnginePhase.tooOld) &&
      online == true) {
    return AlertsHubReadiness.nodeRedRunning;
  }
  if (view.phase == HubEnginePhase.paused) return AlertsHubReadiness.paused;
  return AlertsHubReadiness.hubNotReady;
}

/// Whether a Home's alerts are paused (CONTEXT.md: Alerts paused), with the
/// same grace as Automations paused: an Engine restart sends `offline` on the
/// alerts heartbeat and beats again only about a minute later, which is not a
/// pause. Null: not known yet, or within the grace.
/// [offlineGraceOver]: the heartbeat has said `offline` for
/// [EngineHealth.pausedAfter] on this phone.
bool? judgeAlertsPaused(
  EngineView? view,
  bool? online, {
  required bool offlineGraceOver,
}) {
  // Away: the relay carries no alerts heartbeat; demo and no broker: no hub.
  if (view != null &&
      (view.away ||
          view.phase == HubEnginePhase.demo ||
          view.phase == HubEnginePhase.needsBroker)) {
    return null;
  }
  final report = view?.report;
  if (view != null && view.installed && report != null) {
    final runner = report.alertsRunner;
    final engineHolds =
        runner == 'engine' ||
        runner == 'starting' ||
        (runner == null && report.flows['alerts'] == 'active');
    // The Engine runs the alerts: paused when the Engine is (its own grace).
    // Stopped by itself still runs alerts (only rules and gates stop).
    if (engineHolds) return view.phase == HubEnginePhase.paused;
    // A Node-RED alerts flow: its heartbeat is the only sign.
    if (runner == 'node_red') return online == null ? null : !online;
  }
  // No Engine report to go by: the heartbeat, once it has stayed offline.
  if (online == true) return false;
  if (online == false && offlineGraceOver) return true;
  return null;
}

/// [judgeAlertsPaused] for a Home, kept up to date. Listens (never watches):
/// the Engine's view comes again every 15 s and must not restart the
/// heartbeat's grace.
class AlertsPausedNotifier extends AutoDisposeFamilyNotifier<bool?, String> {
  @override
  bool? build(String arg) {
    EngineView? view;
    bool? online;
    var offlineGraceOver = false;
    Timer? timer;

    bool? judge() =>
        judgeAlertsPaused(view, online, offlineGraceOver: offlineGraceOver);

    void heartbeat(bool? next) {
      online = next;
      if (next == false) {
        if (timer == null && !offlineGraceOver) {
          timer = Timer(EngineHealth.pausedAfter, () {
            timer = null;
            offlineGraceOver = true;
            state = judge();
          });
        }
      } else if (next == true) {
        timer?.cancel();
        timer = null;
        offlineGraceOver = false;
      }
    }

    ref.listen(engineViewProvider(arg), (_, next) {
      view = next.valueOrNull ?? view;
      state = judge();
    });
    ref.listen(alertsBridgeOnlineProvider(arg), (_, next) {
      heartbeat(next.valueOrNull);
      state = judge();
    });
    ref.onDispose(() => timer?.cancel());
    // What is there already (a retained offline heard before this existed
    // still starts the grace).
    view = ref.read(engineViewProvider(arg)).valueOrNull;
    heartbeat(ref.read(alertsBridgeOnlineProvider(arg)).valueOrNull);
    return judge();
  }
}

final alertsPausedProvider = NotifierProvider.autoDispose
    .family<AlertsPausedNotifier, bool?, String>(AlertsPausedNotifier.new);

/// Whether the hub's alerts flow is running (CONTEXT.md: Alerts paused):
/// its retained heartbeat on `zigdash/alerts/bridge/state`.
final alertsBridgeOnlineProvider =
    StreamProvider.autoDispose.family<bool, String>((ref, connectionId) async* {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  const topic = AlertsConfig.bridgeStateTopic;
  final stream = mgr.subscribe(topic);
  ref.onDispose(() => mgr.unsubscribe(topic));
  await for (final m in stream) {
    yield m.payload.trim() == 'online';
  }
});

/// The last alerts that fired, kept by the hub (CONTEXT.md: Recent alerts).
final recentAlertsProvider = StreamProvider.autoDispose
    .family<List<AlertEvent>, String>((ref, connectionId) async* {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  const topic = AlertsConfig.recentTopic;
  final stream = mgr.subscribe(topic);
  ref.onDispose(() => mgr.unsubscribe(topic));
  await for (final m in stream) {
    if (m.payload.trim().isEmpty) {
      yield const [];
      continue;
    }
    try {
      final list = jsonDecode(m.payload) as List;
      yield [
        for (final e in list)
          if (e is Map) ...[?AlertEvent.decode(jsonEncode(e))],
      ];
    } catch (_) {
      yield const [];
    }
  }
});

/// Phones the hub could no longer reach (their push registration is gone).
final deadPhonesProvider = StreamProvider.autoDispose
    .family<Set<String>, String>((ref, connectionId) async* {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  const topic = AlertsConfig.stateTopic;
  final stream = mgr.subscribe(topic);
  ref.onDispose(() => mgr.unsubscribe(topic));
  await for (final m in stream) {
    try {
      final dead = (jsonDecode(m.payload) as Map)['dead'] as Map? ?? const {};
      yield {for (final e in dead.entries) if (e.value == true) '${e.key}'};
    } catch (_) {
      yield const {};
    }
  }
});

/// Whether Android holds ZigDash back in the background, which would stop
/// pushes from arriving (alerts-2.3.md, "Kept alive").
final backgroundRestrictedProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await appChannel.invokeMethod<bool>('isBackgroundRestricted') ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
});

/// Whether this phone can get pushes (Google services present).
final pushAvailabilityProvider =
    FutureProvider<PushAvailability>((ref) => AlertPush.availability());
