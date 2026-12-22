import '../data/repositories/connection_repo.dart';
import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/analytics/analytics.dart';
import '../features/devices/devices_providers.dart' show homeBaseTopicProvider;
import '../features/onboarding/demo_service.dart' show isDemoConnection;
import '../features/scenes/scenes_providers.dart' show homeBaseTopicFrom;
import '../features/settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import '../mqtt/endpoint.dart';
import '../mqtt/mqtt_manager.dart';
import '../mqtt/mqtt_status.dart';
import '../mqtt/page_door.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import '../features/gates/gate_store.dart' show saveGateEngine;
import 'engine_installer.dart';
import 'engine_setup.dart' show installWhy;
import 'engine_status.dart';

/// [HubLink] over a Home's live broker connection.
class MqttHubLink implements HubLink, PageHubLink {
  MqttHubLink(this._mgr);
  final MqttManager _mgr;

  @override
  PageDoorLink? get pageDoor => _mgr.pageDoor;

  @override
  int get generation => _mgr.connectionGeneration;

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

  /// [payload] goes out exactly as given ([MqttManager.publishRaw]): no
  /// `{value}` in it (the Engine's code, a password) is ever replaced.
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

/// The Engine's source as this release ships it (3.21.0), never `main`: what
/// someone reads before installing is what ZigDash installs. Move the tag
/// to the release that ships a changed `hub/zigdash-engine.js`.
final engineSourceUrl =
    Uri.parse('https://github.com/giladtamam/zigdash/blob/v3.21.0/hub/zigdash-engine.js');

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
    this.pausedWhy,
    this.graceOver = false,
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

  /// Why [phase] is paused (automation-reliability.md 1.7), for
  /// `seen_paused`; null otherwise.
  final PausedWhy? pausedWhy;

  /// The Engine is listed and the grace for its report has run
  /// (automation-reliability.md 1.3): a paused with no report is an answer.
  final bool graceOver;

  bool get installed =>
      phase == HubEnginePhase.running ||
      phase == HubEnginePhase.paused ||
      phase == HubEnginePhase.stoppedSelf;

  /// This view as it was, with the link's state now.
  EngineView withLink({required bool connected, required bool away}) => EngineView(
        phase: phase,
        hub: hub,
        report: report,
        clockOff: clockOff,
        declined: declined,
        away: away,
        heardExtensions: heardExtensions,
        connected: connected,
        pausedWhy: pausedWhy,
        graceOver: graceOver,
      );
}

/// The Homes whose Engine this app run saved (installed or updated), for
/// a page home with no door (docs/design/plus-all-z2m.md §2): before an
/// update from here it reads "Update", after one "needs your MQTT
/// broker". Kept for the app's run, never auto-disposed.
final engineUpdatedHereProvider = StateProvider<Set<String>>((ref) => const {});

void _markUpdatedHere(Ref ref, String connectionId) {
  final notifier = ref.read(engineUpdatedHereProvider.notifier);
  if (!notifier.state.contains(connectionId)) notifier.state = {...notifier.state, connectionId};
}

/// How long the hub's kept Engine report may take after the Engine is
/// listed or its state's SUBSCRIBE went out (automation-reliability.md 1.3).
const engineReportGrace = Duration(seconds: 10);

/// Watches `bridge/info`, `bridge/extensions` and the Engine's state for a
/// Home and re-decides the phase every 15 s, so silence turns into
/// "paused" without a new message. Silently re-saves an older Engine.
///
/// docs/design/automation-reliability.md 1.3, one state machine: the raw
/// phase comes from [EngineHealth.judge] with one grace deadline; the last
/// view is emitted instead while not connected (or the state's SUBSCRIBE
/// isn't out), inside the reconnect hold, or (for silence only) inside the
/// late-tick hold; one deadline timer is re-armed on every emit.
final engineViewProvider =
    StreamProvider.autoDispose.family<EngineView, String>((ref, connectionId) async* {
  // A build superseded while it waited (the base topic loaded, a new
  // manager) starts nothing: the new build does.
  var superseded = false;
  ref.onDispose(() => superseded = true);
  final home = await ref.read(connectionRepoProvider).getById(connectionId);
  // 1.5: the Demo home never connects; there is no hub to check.
  if (isDemoConnection(home?.host)) {
    yield const EngineView(phase: HubEnginePhase.demo);
    return;
  }
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final base = await engineBaseTopic(ref, connectionId);
  if (superseded) return;
  final prefs = ref.read(sharedPreferencesProvider);
  final link = MqttHubLink(mgr);

  HubInfo? hub;
  List<String>? extensions;
  MqttRxMessage? stateMsg;
  EngineReport? report;
  var clockOff = false;
  var updateTried = false;
  var connected = mgr.status == MqttStatus.connected;
  final startedAt = mgr.now();
  bool viaRelay() => mgr.activeEndpoint == MqttEndpoint.relay;

  // Through Zigbee2MQTT's page the Engine answers on the page door
  // (docs/design/plus-all-z2m.md §2); null for every other Home, and
  // through the relay, where a page home has no door.
  final viaPage = mgr.config.viaZ2mPage;
  PageDoorState? door() => viaPage && !viaRelay() ? mgr.doorState : null;
  bool updatedHere() => ref.read(engineUpdatedHereProvider).contains(connectionId);

  /// When the Engine was first listed, or its state was cleared while
  /// listed; null while not listed.
  DateTime? engineListedAt;

  /// The start of this provider's first grace: only it is capped.
  DateTime? firstGraceStart;

  /// This provider heard a live heartbeat with the hub's clock off: a kept
  /// report that looks stale may just be that clock.
  var knownSlowClock = false;

  /// The first reconnect since the last judgement: the reconnect hold
  /// counts from it.
  DateTime? reconnectAt;
  var everConnected = connected;

  /// When a running Engine's state was cleared (every update stops it):
  /// the last view is held through that grace, as for a reconnect, so the
  /// list doesn't vanish behind a spinner for the restart.
  DateTime? clearedAt;

  /// Emissions: the last view, when, and the late-tick hold's end.
  EngineView? last;
  DateTime? lastEmitAt;
  DateTime? lateHoldUntil;

  /// How long to wait for the Engine's word through the relay (3.1.7).
  const relayWait = Duration(seconds: 15);
  const reconnectHoldDirect = Duration(seconds: 10);
  const reconnectHoldRelay = Duration(seconds: 15);

  /// A late emission (the app was frozen) and how long it holds silence:
  /// one heartbeat period (hub/src/engine.js).
  const lateAfter = Duration(seconds: 30);
  const lateHold = Duration(seconds: 35);

  /// A first grace ends by this much of the provider's life, but lasts at
  /// least [firstGraceFloor].
  const firstGraceCap = Duration(seconds: 19);
  const firstGraceFloor = Duration(seconds: 3);

  /// A kept message older than this from before the state's SUBSCRIBE is
  /// one the broker's copy replaces (direct only).
  const replayedTooOld = Duration(seconds: 90);

  final out = StreamController<EngineView>();
  Timer? deadline;

  /// The state message counts for health: this connection's, and on a
  /// direct connection not an old one from before the latest SUBSCRIBE.
  bool counts(MqttRxMessage m, DateTime now) {
    if (m.connectionGeneration < 0 || m.connectionGeneration != mgr.connectionGeneration) return false;
    if (viaRelay()) return true;
    final sent = mgr.subscribeSentAt(EngineTopics.state);
    return !(sent != null && m.receivedAt.isBefore(sent) && now.difference(m.receivedAt) > replayedTooOld);
  }

  DateTime later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  DateTime earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  /// When the grace for the Engine's report ends: 10 s from the later of
  /// the listing and the state's SUBSCRIBE; the first one capped.
  DateTime? graceEnd() {
    final listed = engineListedAt;
    final sent = mgr.subscribeSentAt(EngineTopics.state);
    if (listed == null || sent == null) return null;
    final start = later(listed, sent);
    firstGraceStart ??= start;
    final end = start.add(engineReportGrace);
    if (start != firstGraceStart) return end;
    return earlier(end, later(startedAt.add(firstGraceCap), start.add(firstGraceFloor)));
  }

  DateTime relayGaveUpAt() {
    final at = mgr.connectedAt;
    return (at == null ? startedAt : later(startedAt, at)).add(relayWait);
  }

  /// A kept report that looks stale on a hub whose clock is known slow:
  /// the next heartbeat (≤30 s) says, until then it isn't judged.
  DateTime? slowClockWaitUntil(DateTime now) {
    final m = stateMsg, r = report, at = report?.at;
    if (!knownSlowClock || m == null || r == null || at == null || !m.retained) return null;
    if (now.difference(at) <= EngineHealth.staleReport) return null;
    return m.receivedAt.add(lateHold);
  }

  /// The reconnect (or cleared-state) hold's end, when one is on.
  DateTime? reconnectHoldUntil(DateTime now) {
    final at = reconnectAt;
    final cleared = clearedAt?.add(engineReportGrace);
    if (at == null) return cleared;
    var end = at.add(viaRelay() ? reconnectHoldRelay : reconnectHoldDirect);
    if (cleared != null && cleared.isAfter(end)) end = cleared;
    final slow = slowClockWaitUntil(now);
    return slow != null && slow.isAfter(end) ? slow : end;
  }

  /// The view, and whether it is the last one held (not judged).
  (EngineView, bool) view(DateTime now) {
    final away = viaRelay();
    final sent = mgr.subscribeSentAt(EngineTopics.state);
    // Not connected: hold, don't judge. A page socket that just closed
    // has said "no door" before the status moved: never judged either.
    if (!connected || sent == null || (viaPage && !mgr.isConnected)) {
      final held = last;
      if (held != null) return (held.withLink(connected: connected, away: away), true);
      return (
        EngineView(
          phase: HubEnginePhase.checking,
          hub: hub,
          declined: engineDeclined(prefs, connectionId),
          away: away,
          heardExtensions: extensions != null,
          connected: connected,
        ),
        true,
      );
    }
    final m = stateMsg;
    final fresh = m != null && report != null && counts(m, now);
    final end = graceEnd();
    final graceOver = end != null && !now.isBefore(end);
    final slowWait = slowClockWaitUntil(now);
    final judged = EngineHealth.judge(
      hub: hub,
      extensions: extensions,
      report: fresh ? report : null,
      lastHeardAt: fresh ? m.receivedAt : null,
      now: now,
      viaRelay: away,
      gaveUp: !now.isBefore(relayGaveUpAt()),
      retained: m?.retained ?? true,
      inGrace: end != null && now.isBefore(end),
      door: door(),
      updatedHere: updatedHere(),
    );
    var phase = judged.phase;
    // A known slow hub clock: a stale-looking kept report waits for the
    // next heartbeat instead of reading paused.
    if (fresh && judged.why == PausedWhy.stale && slowWait != null && now.isBefore(slowWait)) {
      phase = HubEnginePhase.checking;
    }
    final v = EngineView(
      phase: phase,
      hub: hub,
      report: report,
      clockOff: clockOff,
      declined: engineDeclined(prefs, connectionId),
      away: away,
      heardExtensions: extensions != null,
      connected: connected,
      pausedWhy: phase == HubEnginePhase.paused ? judged.why : null,
      graceOver: graceOver,
    );
    final held = last;
    if (held != null && held.phase != HubEnginePhase.checking) {
      // Reconnect hold: the broker's copy is on its way; no spinner.
      final holdEnd = reconnectHoldUntil(now);
      if (phase == HubEnginePhase.checking && holdEnd != null && now.isBefore(holdEnd)) {
        return (held.withLink(connected: connected, away: away), true);
      }
      // Late-tick hold: silence measured across a freeze isn't silence.
      final late = lateHoldUntil;
      if (v.pausedWhy == PausedWhy.silent &&
          held.phase == HubEnginePhase.running &&
          late != null &&
          now.isBefore(late)) {
        return (held.withLink(connected: connected, away: away), true);
      }
    }
    return (v, false);
  }

  /// [fromTimer]: a tick or a deadline, which can come late after the app
  /// was frozen; a message or a status change is news, never late.
  late void Function({bool fromTimer}) emit;

  /// One timer for whichever deadline comes next.
  void arm(DateTime now) {
    deadline?.cancel();
    final candidates = <DateTime?>[
      graceEnd(),
      if (viaRelay()) relayGaveUpAt(),
      reconnectHoldUntil(now),
      lateHoldUntil,
      slowClockWaitUntil(now),
    ];
    DateTime? next;
    for (final c in candidates) {
      if (c == null || !c.isAfter(now)) continue;
      if (next == null || c.isBefore(next)) next = c;
    }
    if (next == null) return;
    deadline = Timer(next.difference(now) + const Duration(milliseconds: 100), () => emit(fromTimer: true));
  }

  emit = ({bool fromTimer = false}) {
    if (out.isClosed) return;
    final now = mgr.now();
    final previous = lastEmitAt;
    if (fromTimer && previous != null && now.difference(previous) > lateAfter) {
      lateHoldUntil = now.add(lateHold);
    }
    final late = lateHoldUntil;
    if (late != null && !now.isBefore(late)) lateHoldUntil = null;
    lastEmitAt = now;
    final (v, held) = view(now);
    last = v;
    out.add(v);
    if (!held) {
      if (v.phase != HubEnginePhase.checking) {
        reconnectAt = null;
        clearedAt = null;
      }
      rememberEngine(prefs, connectionId, v);
      // A silent update needs Zigbee2MQTT's bridge, which the relay never
      // carries: it waits until the phone is home.
      if (!updateTried && v.phase == HubEnginePhase.running && !v.away) {
        updateTried = true;
        unawaited(_updateIfOutdated(ref, link, base, report, connectionId, z2m: hub?.version));
      }
    }
    arm(now);
  };

  final subs = <StreamSubscription<Object?>>[
    link.listen('$base/bridge/info').listen((raw) {
      hub = HubInfo.decode(raw) ?? hub;
      emit();
    }),
    link.listen('$base/bridge/extensions').listen((raw) {
      extensions = decodeExtensionNames(raw);
      if (!extensions!.contains(engineExtensionName)) {
        engineListedAt = null;
      } else {
        engineListedAt ??= mgr.now();
      }
      emit();
    }),
    mgr.subscribe(EngineTopics.state).listen((m) {
      final r = EngineReport.decode(m.payload);
      stateMsg = m;
      report = r;
      clockOff = EngineHealth.clockOff(r, m.receivedAt);
      if (r == null &&
          m.connectionGeneration >= 0 &&
          m.connectionGeneration == mgr.connectionGeneration &&
          (extensions?.contains(engineExtensionName) ?? false)) {
        // Cleared (every update stops the Engine): a new grace, held on
        // the last view when the Engine was running.
        engineListedAt = m.receivedAt;
        if (last?.phase == HubEnginePhase.running) clearedAt ??= m.receivedAt;
      }
      if (r != null && clockOff && !m.retained && counts(m, mgr.now())) knownSlowClock = true;
      lateHoldUntil = null;
      emit();
    }),
  ];
  // 3.8.8: whether the broker is connected, emitted only when it flips (a
  // retrying connection doesn't re-save the Engine's state each time).
  final statusSub = mgr.status$.listen((s) {
    if ((s == MqttStatus.connected) == connected) return;
    connected = s == MqttStatus.connected;
    if (connected) {
      if (everConnected) reconnectAt ??= mgr.now();
      everConnected = true;
    }
    lateHoldUntil = null;
    emit();
  });
  // The door's every turn. Open: the snapshot crosses another stream and
  // may land a moment later, so the report's grace starts again. Waiting
  // after it was open (the hello after an update): held on the last view
  // like a cleared state, so a silent update shows no spinner.
  final doorSub = !viaPage
      ? null
      : mgr.doorState$.listen((s) {
          if (s == PageDoorState.open && engineListedAt != null) engineListedAt = mgr.now();
          if (s == PageDoorState.waiting && last?.phase == HubEnginePhase.running) clearedAt ??= mgr.now();
          emit();
        });
  ref.listen(engineUpdatedHereProvider, (_, _) => emit());
  final ticker = Timer.periodic(const Duration(seconds: 15), (_) => emit(fromTimer: true));
  ref.onDispose(() {
    ticker.cancel();
    deadline?.cancel();
    unawaited(doorSub?.cancel());
    unawaited(statusSub.cancel());
    for (final s in subs) {
      unawaited(s.cancel());
    }
    mgr.unsubscribe(EngineTopics.state);
    unawaited(out.close());
  });
  emit();
  yield* out.stream;
});

/// The Home's base topic for the Engine (automation-reliability.md 1.6):
/// watched, so the view follows it once the dashboards load; while unknown,
/// waits only as long as the connections or the Home's dashboards are
/// loading, then `zigbee2mqtt` (a Home with no dashboards).
Future<String> engineBaseTopic(Ref ref, String connectionId) async =>
    ref.watch(homeBaseTopicProvider(connectionId)) ??
    await homeBaseTopicFrom(ref.read, connectionId) ??
    'zigbee2mqtt';

Future<void> _updateIfOutdated(Ref ref, HubLink link, String base, EngineReport? report, String connectionId,
    {String? z2m}) async {
  // Taken before the first await: after a 30 s save the provider can be
  // gone (automation-reliability.md 1.7).
  final analytics = ref.read(analyticsProvider);
  try {
    final source = await ref.read(engineSourceProvider.future);
    if (!EngineHealth.outdated(report, bundledEngineVersion(source))) return;
    final updated = ref.read(engineUpdatedHereProvider.notifier);
    final (answer, _) = await EngineInstaller(link, base: base, onInstalled: () {
      if (!updated.state.contains(connectionId)) updated.state = {...updated.state, connectionId};
    }).install(source);
    analytics.track(EngineEvent(answer == HubAnswer.ok ? EngineStep.updated : EngineStep.failed,
        z2m: z2m, from: EngineFrom.update, why: answer == HubAnswer.ok ? null : installWhy(answer)));
  } catch (_) {
    // A failed silent update leaves the running Engine in place.
    analytics.track(EngineEvent(EngineStep.failed, z2m: z2m, from: EngineFrom.update, why: EngineWhy.other));
  }
}

/// The installer for a Home, over its live broker connection.
final engineInstallerProvider =
    FutureProvider.autoDispose.family<EngineInstaller, String>((ref, connectionId) async {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final base = await engineBaseTopic(ref, connectionId);
  return EngineInstaller(MqttHubLink(mgr), base: base, onInstalled: () => _markUpdatedHere(ref, connectionId));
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
