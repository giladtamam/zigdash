/// The gate page's two rows that wait for gate history (ziggate-history.md
/// §1, §2.1–2.2, step H2): Gate notifications and History. Each is one
/// provider that says what the row shows; both say hidden until H2 builds
/// what they open and write, so the page never draws a control whose
/// action doesn't exist yet.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../engine/engine_status.dart' show EngineReport;

/// The Gate notifications row, for this phone and Home.
enum GateNoticeRow {
  /// Not shown: an iPhone (no gate notices), or before H2.
  hidden,

  /// This phone has no Alerts on the Home yet: "Set up notifications",
  /// which opens Alerts.
  setUp,

  /// The switch, off.
  off,

  /// The switch, on.
  on,
}

/// The Gate notifications row of Home [connectionId] (the phones map says
/// it per phone, not per gate). Hidden for now: H2 fills it from
/// `AlertPush.available`, `AlertPush.registration` and the hub's phones
/// map, and writes `zigdash/gate/phones/set`.
final gateNoticeRowProvider = Provider.autoDispose
    .family<GateNoticeRow, String>((ref, connectionId) => GateNoticeRow.hidden);

/// What the History card shows.
enum GateHistoryKind {
  hidden,

  /// The Engine keeps no gate log yet: "Update the Engine".
  updateEngine,

  /// History, with a preview of the newest row.
  history,
}

class GateHistoryRow {
  const GateHistoryRow(this.kind, [this.preview]);

  static const hidden = GateHistoryRow(GateHistoryKind.hidden);

  final GateHistoryKind kind;

  /// The newest row, already in words (H2); null shows the title alone.
  final String? preview;

  @override
  bool operator ==(Object other) =>
      other is GateHistoryRow && other.kind == kind && other.preview == preview;

  @override
  int get hashCode => Object.hash(kind, preview);

  @override
  String toString() => 'GateHistoryRow($kind, $preview)';
}

/// Whether the Engine keeps the gate log (`gates: 2` in its state,
/// ziggate-history.md §2.1). Kept here, not on [EngineReport], so the
/// Engine side owns that file.
bool gateLogSupported(EngineReport report) => report.gates >= 2;

/// The History card for the Engine's [report]: hidden until a report came
/// live on this connection ([reportLive]; a kept one may be an Engine since
/// updated); then History when it keeps the log, else "Update the Engine".
GateHistoryRow gateHistoryRowFor(
  EngineReport? report, {
  required bool reportLive,
}) {
  if (report == null || !reportLive) return GateHistoryRow.hidden;
  return gateLogSupported(report)
      ? const GateHistoryRow(GateHistoryKind.history)
      : const GateHistoryRow(GateHistoryKind.updateEngine);
}

/// The History card of gate [ieee] in Home [connectionId]. Hidden for now:
/// H2 returns [gateHistoryRowFor] with the log's newest row once the
/// history screen exists (shown before that, "Update the Engine" would
/// loop: the Engine this app installs still says `gates: 1`).
final gateHistoryRowProvider = Provider.autoDispose
    .family<GateHistoryRow, ({String connectionId, String ieee})>(
      (ref, key) => GateHistoryRow.hidden,
    );
