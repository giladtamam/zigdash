/// A gate's history (canvas board 6, ziggate-history.md §1): one list,
/// newest first, under day headers, with a thin timeline and one icon per
/// row; a bold first line, who and how under it, the time at the end. No
/// buttons. Opened from the gate page's History row and from a gate
/// notice.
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
  });

  final String connectionId;
  final String ieee;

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
        : gateRows(log, ieee, phones: phones);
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
        GateHistoryView.updateEngine => _Empty(
          Icons.system_update,
          l10n.gateChipUpdateEngine,
        ),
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

/// The rows under their day headers: a new header wherever the day
/// changes from the row before (the log's order, never sorted).
class _Timeline extends StatelessWidget {
  const _Timeline(this.rows);

  final List<GateRow> rows;

  @override
  Widget build(BuildContext context) {
    final days = <(DateTime, List<GateRow>)>[];
    for (final row in rows) {
      final day = DateTime(row.at.year, row.at.month, row.at.day);
      if (days.isEmpty || days.last.$1 != day) days.add((day, []));
      days.last.$2.add(row);
    }
    final locale = context.l10n.localeName;
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: days.length,
          itemBuilder: (context, i) {
            final (day, dayRows) = days[i];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 6 : 20, bottom: 10),
                  child: Text(
                    gateDayHeader(day, locale),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _Day(dayRows),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One day's rows on its thin timeline.
class _Day extends StatelessWidget {
  const _Day(this.rows);

  final List<GateRow> rows;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    return Stack(
      children: [
        PositionedDirectional(
          start: 15,
          top: 20,
          bottom: 20,
          width: 2,
          child: ColoredBox(color: roles.hairline),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              GateHistoryRowTile(row),
            ],
          ],
        ),
      ],
    );
  }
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
      GateRowKind.opened => (
        Icons.door_front_door,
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
      GateRowKind.leftOpen => roles.attention,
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
