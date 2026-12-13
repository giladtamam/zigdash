/// A gate's history (canvas board 6, ziggate-history.md §1): one list,
/// newest first, under day headers, with a thin timeline and one icon per
/// row; a bold first line, who under it, the time at the end. No
/// buttons. Opened from the gate page's History row and from a gate
/// notice. [GateHistoryScreen.peopleOnly] (`?people=1`) keeps only
/// People's presses; since People's Presses row went, nothing in the
/// app asks for it (people-navigation.md §4).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/signal_colors.dart';
import 'gate_history.dart';
import 'gate_page_rows.dart';
import 'gate_phones.dart';
import 'gates_providers.dart';

/// A row's time as the app writes times (as the Alerts screen does): the
/// phone's 12 or 24 hour setting.
String gateTimeText(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(t),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// What the screen shows of gate [ieee]'s history.
enum GateHistoryView { loading, atHomeOnly, updateEngine, empty, rows }

class GateHistoryScreen extends ConsumerWidget {
  const GateHistoryScreen({
    super.key,
    required this.connectionId,
    required this.ieee,
    this.peopleOnly = false,
  });

  final String connectionId;
  final String ieee;

  /// Only the rows with a People press (`?people=1`).
  final bool peopleOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final heard = ref.watch(gateEngineHeardProvider(connectionId)).valueOrNull;
    final log = ref.watch(gateLogProvider(connectionId)).valueOrNull;
    final phones =
        ref.watch(gatePhonesProvider(connectionId)).valueOrNull ?? const {};
    ref.watch(gatePhoneNameSyncProvider(connectionId));
    final rows = log == null
        ? const <GateRow>[]
        : [
            for (final r in gateRows(log, ieee, phones: phones))
              if (!peopleOnly || r.people) r,
          ];
    final row = gateHistoryRowFor(
      heard?.report,
      reportLive: heard?.reportLive ?? false,
    );
    final GateHistoryView view;
    if (row.kind == GateHistoryKind.updateEngine) {
      view = GateHistoryView.updateEngine;
    } else if (log != null) {
      view = rows.isEmpty ? GateHistoryView.empty : GateHistoryView.rows;
    } else if (ref.watch(gateAtHomeOnlyProvider(connectionId))) {
      view = GateHistoryView.atHomeOnly;
    } else {
      view = GateHistoryView.loading;
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.historyTitle)),
      body: switch (view) {
        GateHistoryView.loading => const Center(
          child: CircularProgressIndicator(),
        ),
        GateHistoryView.atHomeOnly => _Empty(
          Icons.cloud_off,
          l10n.gateChipAtHomeOnly,
        ),
        // An Engine without the log (a notice tap): nothing to show, and
        // no hub words here; why is behind the gate page's gear.
        GateHistoryView.updateEngine ||
        GateHistoryView.empty => _Empty(Icons.history, l10n.alertsRecentNone),
        GateHistoryView.rows => _Timeline(rows),
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: muted),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// The rows under their day headers, one lazy list (300 rows at most): a
/// new header wherever the day changes from the row before (the log's
/// order, never sorted). Each row draws its own piece of the day's thin
/// timeline.
class _Timeline extends StatelessWidget {
  const _Timeline(this.rows);

  final List<GateRow> rows;

  @override
  Widget build(BuildContext context) {
    // A header (its day) or a row, with where it sits in its day.
    final items = <({DateTime? day, GateRow? row, bool first, bool last})>[];
    DateTime? day;
    for (final (i, row) in rows.indexed) {
      final d = DateTime(row.at.year, row.at.month, row.at.day);
      final first = d != day;
      if (first) items.add((day: d, row: null, first: false, last: false));
      day = d;
      final next = i + 1 < rows.length ? rows[i + 1].at : null;
      final last =
          next == null || DateTime(next.year, next.month, next.day) != d;
      items.add((day: null, row: row, first: first, last: last));
    }
    final locale = context.l10n.localeName;
    final theme = Theme.of(context);
    final line = SignalColors.of(context).hairline;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final item = items[i];
            if (item.row == null) {
              return Padding(
                padding: EdgeInsets.only(top: i == 0 ? 6 : 20, bottom: 10),
                child: Text(
                  gateDayHeader(item.day!, locale),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }
            const gap = 8.0;
            return CustomPaint(
              painter: _Line(
                color: line,
                first: item.first,
                last: item.last,
                gap: item.last ? 0 : gap,
                rtl: Directionality.of(context) == TextDirection.rtl,
              ),
              child: Padding(
                padding: EdgeInsets.only(bottom: item.last ? 0 : gap),
                child: GateHistoryRowTile(item.row!),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A row's piece of the timeline, through the middle of its icon: from
/// the icon up unless it is its day's first, down through the gap below
/// unless it is its day's last.
class _Line extends CustomPainter {
  const _Line({
    required this.color,
    required this.first,
    required this.last,
    required this.gap,
    required this.rtl,
  });

  final Color color;
  final bool first;
  final bool last;
  final double gap;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (first && last) return;
    final x = rtl ? size.width - 16 : 16.0;
    final middle = (size.height - gap) / 2;
    canvas.drawLine(
      Offset(x, first ? middle : 0),
      Offset(x, last ? middle : size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Line old) =>
      old.color != color ||
      old.first != first ||
      old.last != last ||
      old.gap != gap ||
      old.rtl != rtl;
}

/// One row: its icon on the timeline, then a card with the bold first line,
/// the second line and the time.
class GateHistoryRowTile extends StatelessWidget {
  const GateHistoryRowTile(this.row, {super.key});

  final GateRow row;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final detail = gateRowDetail(row, l10n);
    final (icon, fill, onFill, outline) = switch (row.kind) {
      // An open door (the board's door_open, not in the font subset).
      GateRowKind.opened => (
        Icons.meeting_room,
        roles.active,
        roles.onActive,
        false,
      ),
      GateRowKind.closed => (
        Icons.fence,
        roles.healthy,
        roles.onHealthy,
        false,
      ),
      GateRowKind.leftOpen => (
        Icons.schedule,
        roles.attention,
        roles.onAttention,
        false,
      ),
      GateRowKind.pressed => (
        Icons.touch_app,
        roles.raised,
        theme.colorScheme.onSurface,
        true,
      ),
      GateRowKind.notResponding => (
        Icons.sensors_off,
        roles.raised,
        muted,
        true,
      ),
      GateRowKind.notPressed => (Icons.block, roles.raised, muted, true),
    };
    final titleColor = switch (row.kind) {
      GateRowKind.notResponding || GateRowKind.notPressed => muted,
      // The content role, never the chip's fill (it read as blank).
      GateRowKind.leftOpen => roles.onAttention,
      _ => null,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: outline ? Border.all(color: roles.hairline) : null,
          ),
          child: Icon(icon, size: 18, color: onFill),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 14, 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer,
              border: Border.all(color: roles.hairline),
              borderRadius: const BorderRadius.all(Radius.circular(16)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        gateRowTitle(row, l10n),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  gateTimeText(context, row.at),
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
