import 'dart:convert';

import '../mqtt/page_door.dart';

/// The ZigDash Engine (CONTEXT.md: Engine; docs/design/zigdash-3.0.md §2):
/// what the hub says about it, and what the app should show.

/// The extension's file name in Zigbee2MQTT (`bridge/extensions`).
const engineExtensionName = 'zigdash-engine.js';

/// The oldest Zigbee2MQTT the Engine supports (zigdash-3.0.md §2).
const engineMinZ2m = (2, 4);

/// Topics of the rules contract (zigdash-3.0.md §3), at the broker root.
abstract final class EngineTopics {
  static const state = 'zigdash/automations/state';
  static const recent = 'zigdash/automations/recent';
  static const meta = 'zigdash/automations/meta';
  static const control = 'zigdash/automations/control';
  static String rule(String id) => 'zigdash/automations/rules/$id';
}

/// What the Engine last reported on `zigdash/automations/state`.
class EngineReport {
  const EngineReport({
    required this.version,
    required this.runningOn,
    required this.rulesLoaded,
    required this.rulesUnknown,
    required this.stoppedSelf,
    required this.at,
    this.flows = const {},
    this.remoteConnected,
    this.remoteError,
    this.gates = 0,
    this.alerts = 0,
    this.alertsRunner,
  });

  final String version;
  final String runningOn;
  final int rulesLoaded;
  final List<String> rulesUnknown;
  final bool stoppedSelf;

  /// Alerts and history in the Engine: "active", or "passive" while a
  /// Node-RED copy still runs them.
  final Map<String, String> flows;

  /// Whether the Engine is connected to the ZigDash relay (3.1); null when
  /// remote control isn't set up on the hub.
  final bool? remoteConnected;

  /// Why the Engine isn't connected to the relay, when it says (3.7):
  /// "refused" when the relay turned its login down (a founder's pass that
  /// ended, a login replaced); null otherwise.
  final String? remoteError;

  /// The relay refused the hub's login.
  bool get remoteRefused => remoteError == 'refused';

  /// The gate format the Engine handles (`gates: 1` in its state,
  /// docs/design/gate-press.md §4); 0 before gate support.
  final int gates;

  /// The Engine owns gates: marking, the gate PIN and hub presses.
  bool get supportsGates => gates >= 1;

  /// The alerts format the Engine handles (`alerts: 2` adds CO and reading-limit
  /// rules on `zigdash/alerts/rules`, docs/design/alert-limits.md); 0 before v2.
  final int alerts;

  /// Who currently runs alerts on the hub: `'engine'`, `'starting'` (40 s
  /// observe window), `'node_red'` (legacy Node-RED tab active), or null on
  /// older Engines.
  final String? alertsRunner;

  /// The Engine understands v2 alerts (CO and reading limits) and is not held
  /// passive by a legacy Node-RED alerts tab.
  bool get supportsAlertLimits => alerts >= 2 && alertsRunner != 'node_red';

  /// The hub's clock when it reported.
  final DateTime? at;

  /// Null for an empty (cleared) or unreadable payload.
  static EngineReport? decode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final j = jsonDecode(raw) as Map;
      return EngineReport(
        version: '${j['engine'] ?? ''}',
        runningOn: '${j['running_on'] ?? 'hub'}',
        rulesLoaded: (j['rules_loaded'] as num?)?.toInt() ?? 0,
        rulesUnknown: [for (final r in (j['rules_unknown'] as List? ?? const [])) '$r'],
        stoppedSelf: j['stopped_self'] == true,
        at: DateTime.tryParse('${j['at'] ?? ''}'),
        flows: {for (final e in ((j['flows'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        remoteConnected: (j['remote'] as Map?)?['connected'] as bool?,
        remoteError: switch ((j['remote'] as Map?)?['error']) {
          final String e when e.isNotEmpty => e,
          _ => null,
        },
        gates: (j['gates'] as num?)?.toInt() ?? 0,
        alerts: (j['alerts'] as num?)?.toInt() ?? 0,
        alertsRunner: switch (j['alerts_runner']) {
          final String r when r.isNotEmpty => r,
          _ => null,
        },
      );
    } catch (_) {
      return null;
    }
  }
}

/// What the app needs from Zigbee2MQTT's retained `bridge/info`.
class HubInfo {
  const HubInfo({required this.version, required this.externalJsAllowed});

  /// e.g. "2.8.0"; empty when not reported.
  final String version;

  /// `advanced.enable_external_js`: false on fresh installs of 2.11 and
  /// later; absent (allowed) before 2.11.
  final bool externalJsAllowed;

  static HubInfo? decode(String raw) {
    try {
      final j = jsonDecode(raw) as Map;
      final advanced = ((j['config'] as Map?)?['advanced'] as Map?) ?? const {};
      return HubInfo(
        version: '${j['version'] ?? ''}',
        externalJsAllowed: advanced['enable_external_js'] != false,
      );
    } catch (_) {
      return null;
    }
  }

  /// True when the version is at least [engineMinZ2m]; true for an unknown
  /// version (don't block on what we can't read).
  bool get versionSupported {
    final v = parseVersion(version);
    if (v == null) return true;
    return compareVersions(v, [engineMinZ2m.$1, engineMinZ2m.$2, 0]) >= 0;
  }
}

/// Extension names from `bridge/extensions`.
List<String> decodeExtensionNames(String raw) {
  try {
    return [
      for (final e in jsonDecode(raw) as List)
        if (e is Map && e['name'] != null) '${e['name']}',
    ];
  } catch (_) {
    return const [];
  }
}

/// "2.10.3" → [2, 10, 3]; null when unreadable.
List<int>? parseVersion(String v) {
  final m = RegExp(r'^(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(v.trim());
  if (m == null) return null;
  return [int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3] ?? '0')];
}

int compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    final d = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// The Engine's version inside the bundled `hub/zigdash-engine.js`.
String? bundledEngineVersion(String source) =>
    RegExp(r"const ENGINE_VERSION = '([^']+)'").firstMatch(source)?[1];

/// What the app shows for a Home's Engine.
enum HubEnginePhase {
  /// Waiting for `bridge/info` or `bridge/extensions`.
  checking,

  /// Zigbee2MQTT older than 2.4: "update Zigbee2MQTT".
  tooOld,

  /// Not installed, and Zigbee2MQTT allows extensions: offer Install.
  notInstalled,

  /// The Home is connected through the Zigbee2MQTT page and the Engine
  /// can't be reached there even after an update from this app run
  /// (docs/design/plus-all-z2m.md §2): its broker's details come first.
  needsBroker,

  /// A page home whose Engine is installed but doesn't answer on the page:
  /// one from before the page door. "Update".
  needsUpdate,

  /// Not installed, and Zigbee2MQTT blocks extensions: the consent screen.
  needsConsent,

  /// Installed and reporting.
  running,

  /// Installed but silent for over [EngineHealth.pausedAfter]
  /// (CONTEXT.md: Automations paused).
  paused,

  /// The Engine stopped itself after repeated errors.
  stoppedSelf,

  /// Away, through the relay, and no word from the Engine (3.1.7): the hub
  /// isn't connected to the relay, or its internet is down. Automations
  /// still run on the hub.
  unreachable,

  /// The Demo home, which has no hub (automation-reliability.md 1.5).
  demo,
}

/// Why the phase is [HubEnginePhase.paused] (automation-reliability.md 1.7):
/// listed by Zigbee2MQTT with no report after the grace, a kept report
/// older than [EngineHealth.staleReport] by the hub's clock, or no word for
/// [EngineHealth.pausedAfter].
enum PausedWhy { noReport, stale, silent }

/// Decides the phase from what the hub reported. Pure, so it is tested
/// without a broker.
abstract final class EngineHealth {
  /// Same threshold as Alerts paused.
  static const pausedAfter = Duration(seconds: 90);

  /// A retained report older than this by the hub's clock is stale on arrival
  /// (the Engine stopped long ago), whatever the phone's receive time says.
  static const staleReport = Duration(minutes: 10);

  static HubEnginePhase phase({
    required HubInfo? hub,
    required List<String>? extensions,
    required EngineReport? report,
    required DateTime? lastHeardAt,
    required DateTime now,
    bool viaRelay = false,
    bool gaveUp = false,
    bool retained = true,
    bool inGrace = false,
    PageDoorState? door,
    bool updatedHere = false,
  }) =>
      judge(
        hub: hub,
        extensions: extensions,
        report: report,
        lastHeardAt: lastHeardAt,
        now: now,
        viaRelay: viaRelay,
        gaveUp: gaveUp,
        retained: retained,
        inGrace: inGrace,
        door: door,
        updatedHere: updatedHere,
      ).phase;

  /// The phase, and why when it is paused. [retained]: the report was
  /// handed over as kept; only then is an old hub time stale (a live
  /// heartbeat with an old hub time is a slow hub clock, not a stopped
  /// Engine). [inGrace]: the Engine is listed and its report may still be
  /// on its way (automation-reliability.md 1.3): checking, not paused.
  /// [door]: the page door of a Home connected through Zigbee2MQTT's page
  /// right now, null for every other Home; [updatedHere]: this app run
  /// saved the Engine on it (docs/design/plus-all-z2m.md §2).
  static ({HubEnginePhase phase, PausedWhy? why}) judge({
    required HubInfo? hub,
    required List<String>? extensions,
    required EngineReport? report,
    required DateTime? lastHeardAt,
    required DateTime now,
    bool viaRelay = false,
    bool gaveUp = false,
    bool retained = true,
    bool inGrace = false,
    PageDoorState? door,
    bool updatedHere = false,
  }) {
    ({HubEnginePhase phase, PausedWhy? why}) of(HubEnginePhase p, [PausedWhy? why]) =>
        (phase: p, why: why);
    ({HubEnginePhase phase, PausedWhy? why}) reported(EngineReport report, DateTime lastHeardAt) {
      final at = report.at;
      if (retained && at != null && now.difference(at) > staleReport) {
        return of(HubEnginePhase.paused, PausedWhy.stale);
      }
      if (now.difference(lastHeardAt) > pausedAfter) return of(HubEnginePhase.paused, PausedWhy.silent);
      // It still reports every 30 s: one that went quiet is paused, above.
      return of(report.stoppedSelf ? HubEnginePhase.stoppedSelf : HubEnginePhase.running);
    }

    // 3.1.7: through the relay Zigbee2MQTT's bridge topics never arrive;
    // the Engine's own report, forwarded by the Engine, is all there is.
    if (viaRelay) {
      if (report == null || lastHeardAt == null) {
        return of(gaveUp ? HubEnginePhase.unreachable : HubEnginePhase.checking);
      }
      return reported(report, lastHeardAt);
    }
    if (hub == null) return of(HubEnginePhase.checking);
    if (!hub.versionSupported) return of(HubEnginePhase.tooOld);
    // 3.8.8: with external JS off, Zigbee2MQTT never loads its extensions,
    // so `bridge/extensions` never comes and the Engine never runs, whatever
    // a retained, older extensions list says: the consent screen, not a wait.
    if (!hub.externalJsAllowed) return of(HubEnginePhase.needsConsent);
    if (extensions == null) return of(HubEnginePhase.checking);
    if (!extensions.contains(engineExtensionName)) return of(HubEnginePhase.notInstalled);
    // The door comes after everything bridge/info and bridge/extensions
    // say alone, so a hub that is too old or needs consent says so on the
    // first frame instead of waiting for a hello.
    switch (door) {
      case PageDoorState.waiting:
        return of(HubEnginePhase.checking);
      case PageDoorState.noDoor:
        return of(updatedHere ? HubEnginePhase.needsBroker : HubEnginePhase.needsUpdate);
      case PageDoorState.open || null:
        break;
    }
    if (report == null || lastHeardAt == null) {
      return inGrace ? of(HubEnginePhase.checking) : of(HubEnginePhase.paused, PausedWhy.noReport);
    }
    return reported(report, lastHeardAt);
  }

  /// True when the hub runs an older Engine than the one bundled.
  static bool outdated(EngineReport? report, String? bundled) {
    if (report == null || bundled == null) return false;
    final have = parseVersion(report.version), want = parseVersion(bundled);
    if (have == null || want == null) return false;
    return compareVersions(have, want) < 0;
  }

  /// The hub's clock differs from the phone's by more than five minutes
  /// (zigdash-3.0.md §3): time triggers would fire at the wrong time.
  static bool clockOff(EngineReport? report, DateTime receivedAt) {
    final at = report?.at;
    if (at == null) return false;
    return receivedAt.difference(at).abs() > const Duration(minutes: 5);
  }
}
