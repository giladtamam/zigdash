/// The gate page's two rows from the gate history (ziggate-history.md §1,
/// §2.1–2.2): Gate notifications and History. Each is one provider that
/// says what the row shows, so the page never draws a control whose action
/// doesn't exist (an Engine without the log, a phone without Alerts).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/alert_push.dart';
import '../../alerts/alerts_service.dart' show alertsConfigProvider;
import '../../engine/engine_status.dart' show EngineReport;
import '../settings/providers/settings_controller.dart';
import 'gate_history.dart';
import 'gate_store.dart' show gatePhoneId;
import 'gates_providers.dart';
import 'gate_phones.dart';

/// The Gate notifications row, for this phone and Home.
enum GateNoticeRow {
  /// Not shown: an iPhone (no gate notices), an Engine without them, or
  /// not known yet.
  hidden,

  /// This phone has no Alerts on the Home yet: "Set up notifications",
  /// which opens Alerts.
  setUp,

  /// The switch, off.
  off,

  /// The switch, on.
  on,
}

/// Whether this phone can get gate notices at all: Android only, as
/// Alerts' push (tests replace it).
final gateNoticesAvailableProvider = Provider<bool>(
  (ref) => AlertPush.available,
);

/// The Gate notifications row for [report] (the Engine's), this phone's
/// Alerts registration on the Home ([inAlerts]: its id is in the Home's
/// config; null while that is read) and its phones map entry ([mine]);
/// [wanted] is the switch's own word while its write is on its way.
GateNoticeRow gateNoticeRowFor({
  required bool available,
  required EngineReport? report,
  required bool? inAlerts,
  required GatePhone? mine,
  required String? alertsId,
  bool? wanted,
}) {
  if (!available || report == null || !gateLogSupported(report)) {
    return GateNoticeRow.hidden;
  }
  if (inAlerts == null) return GateNoticeRow.hidden;
  if (!inAlerts) return GateNoticeRow.setUp;
  final on =
      wanted ??
      (mine != null &&
          mine.notify &&
          mine.alerts != null &&
          mine.alerts == alertsId);
  return on ? GateNoticeRow.on : GateNoticeRow.off;
}

/// The Gate notifications row of Home [connectionId] (the phones map says
/// it per phone, not per gate).
final gateNoticeRowProvider = Provider.autoDispose
    .family<GateNoticeRow, String>((ref, connectionId) {
      final available = ref.watch(gateNoticesAvailableProvider);
      final report = ref
          .watch(gateEngineHeardProvider(connectionId))
          .valueOrNull
          ?.report;
      // Nothing more is read for a row that can't show (no Alerts config
      // is opened for an iPhone or an old Engine).
      if (!available || report == null || !gateLogSupported(report)) {
        return GateNoticeRow.hidden;
      }
      final prefs = ref.watch(sharedPreferencesProvider);
      final alertsId = AlertPush.knownPhoneId(prefs);
      final config = ref.watch(alertsConfigProvider(connectionId));
      return gateNoticeRowFor(
        available: available,
        report: report,
        inAlerts: !config.hasValue
            ? null
            : config.value != null &&
                  alertsId != null &&
                  config.value!.phones.any((p) => p.id == alertsId),
        mine: ref
            .watch(gatePhonesProvider(connectionId))
            .valueOrNull?[gatePhoneId(prefs)],
        alertsId: alertsId,
        wanted: ref.watch(gateNoticeWantedProvider(connectionId)),
      );
    });

/// What the History card shows.
enum GateHistoryKind {
  hidden,

  /// The Engine keeps no gate log yet: "Update the Engine".
  updateEngine,

  /// History, with a preview of the newest row.
  history,
}

@immutable
class GateHistoryRow {
  const GateHistoryRow(this.kind, [this.newest]);

  static const hidden = GateHistoryRow(GateHistoryKind.hidden);

  final GateHistoryKind kind;

  /// The gate's newest history row ("Closed · 18:21" under the title);
  /// null shows the title alone.
  final GateRow? newest;

  @override
  bool operator ==(Object other) =>
      other is GateHistoryRow && other.kind == kind && other.newest == newest;

  @override
  int get hashCode => Object.hash(kind, newest);

  @override
  String toString() => 'GateHistoryRow($kind, $newest)';
}

/// Whether the Engine keeps the gate log (`gates: 2` in its state,
/// ziggate-history.md §2.1). Kept here, not on [EngineReport], so the
/// Engine side owns that file.
bool gateLogSupported(EngineReport report) => report.gates >= 2;

/// The History card for the Engine's [report]: History on any report that
/// keeps the log (a kept one too: the log comes retained, also away);
/// "Update the Engine" only on a report that came live on this connection
/// ([reportLive]) without it, since a kept one may be an Engine since
/// updated; else hidden.
GateHistoryRow gateHistoryRowFor(
  EngineReport? report, {
  required bool reportLive,
}) {
  if (report == null) return GateHistoryRow.hidden;
  if (gateLogSupported(report)) {
    return const GateHistoryRow(GateHistoryKind.history);
  }
  return reportLive
      ? const GateHistoryRow(GateHistoryKind.updateEngine)
      : GateHistoryRow.hidden;
}

/// The History card of gate [ieee] in Home [connectionId]: [gateHistoryRowFor]
/// with the gate's newest row from the log.
final gateHistoryRowProvider = Provider.autoDispose
    .family<GateHistoryRow, ({String connectionId, String ieee})>((ref, key) {
      final heard = ref
          .watch(gateEngineHeardProvider(key.connectionId))
          .valueOrNull;
      final row = gateHistoryRowFor(
        heard?.report,
        reportLive: heard?.reportLive ?? false,
      );
      if (row.kind != GateHistoryKind.history) return row;
      final log = ref.watch(gateLogProvider(key.connectionId)).valueOrNull;
      final phones =
          ref.watch(gatePhonesProvider(key.connectionId)).valueOrNull ??
          const {};
      final rows = log == null
          ? const <GateRow>[]
          : gateRows(log, key.ieee, phones: phones);
      return GateHistoryRow(GateHistoryKind.history, rows.firstOrNull);
    });
