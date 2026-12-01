/// A gate's own page (canvas board 5, ziggate-history.md §1): the gate's
/// state and its one action as on its tile, then Gate notifications, Door
/// sensor and History. A tap on the gate tile's header opens it; the gear
/// and the Door sensor row run the gate setup again.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../core/theme/signal_colors.dart';
import '../devices/devices_providers.dart' show homeBaseTopicProvider;
import '../devices/screens/device_page.dart';
import '../discovery/providers/discovery_provider.dart';
import '../panels/widgets/panel_reliability_frame.dart' show formatValueAge;
import 'gate.dart';
import 'gate_controls.dart';
import 'gate_history.dart' show gateRowPreview;
import 'gate_history_screen.dart' show gateTimeText;
import 'gate_page_rows.dart';
import 'gate_phones.dart';
import 'gate_setup_entry.dart';
import 'gate_setup_screen.dart' show GateSetupStart;
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile.dart';
import 'gate_tile_view.dart';
import 'gates_providers.dart';

/// The page of gate [ieee] in Home [connectionId]. It presses only through
/// [gateControls], the tile's own path. A device that isn't a gate (or no
/// longer is) gets the plain device page instead.
class GatePage extends ConsumerStatefulWidget {
  const GatePage({
    super.key,
    required this.connectionId,
    required this.ieee,
    this.openSetup = openGateSetup,
  });

  final String connectionId;
  final String ieee;

  /// Runs the gate setup again (tests replace it).
  final GateSetupOpener openSetup;

  @override
  ConsumerState<GatePage> createState() => _GatePageState();
}

class _GatePageState extends ConsumerState<GatePage> {
  // "Sensor · 5 min ago" moves on by itself.
  late final Timer _tick;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  /// The gate setup on [gate], from [start]; one at a time.
  Future<void> _openSetup(
    GateEntry entry,
    Gate gate,
    GateSetupStart start,
  ) async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.openSetup(
        container: ProviderScope.containerOf(context, listen: false),
        navigator: Navigator.of(context, rootNavigator: true),
        messenger: ScaffoldMessenger.of(context),
        notSent: context.l10n.controlNotSent,
        connectionId: widget.connectionId,
        ieee: gate.ieee,
        endpoint: gate.endpoint,
        existing: gate,
        start: start,
        openUnconfirmed: gateOpenUnconfirmed(
          ref.read(gatesOpenUnconfirmedProvider(widget.connectionId)),
          entry,
        ),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controls = gateControls(
      ref,
      widget.connectionId,
      widget.ieee,
      // Automations is a tab of the home's shell; this page is outside it.
      navigate: (to) => context.go(to),
    );
    if (controls == null) {
      // Not in this phone's cached list: wait for the hub's before calling
      // it a plain device (a cold start straight to this page); a list that
      // can't be read gives the device page, not an endless wait.
      final gates = ref.watch(homeGatesProvider(widget.connectionId));
      if (!gates.hasValue && !gates.hasError) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      return DevicePage(connectionId: widget.connectionId, ieee: widget.ieee);
    }
    final entry = controls.entry;
    final gate = entry.gate;
    // Setup runs again on a relay only: a controller (`trigger`) can't be
    // marked again (gates.js), and an unreadable copy has no gate to keep.
    final settable = gate != null && gate.kind == GateKind.relay ? gate : null;
    final title =
        gate?.name ??
        ref
            .watch(
              deviceTilesProvider((
                connectionId: widget.connectionId,
                ieee: widget.ieee,
              )),
            )
            .valueOrNull
            ?.firstOrNull
            ?.$1
            .name ??
        widget.ieee;
    final notice = ref.watch(gateNoticeRowProvider(widget.connectionId));
    final atHome = ref.watch(gateAtHomeProvider(widget.connectionId));
    // A name renamed in Settings reaches this Home's phones map.
    ref.watch(gatePhoneNameSyncProvider(widget.connectionId));
    final history = ref.watch(
      gateHistoryRowProvider((
        connectionId: widget.connectionId,
        ieee: entry.ieee,
      )),
    );

    final rows = <Widget>[
      if (notice != GateNoticeRow.hidden)
        _NoticeRow(
          notice,
          onSetUp: () => context.push(Routes.homeAlerts(widget.connectionId)),
          // At home only: away the hub would answer not_home.
          onChanged: atHome
              ? (on) => unawaited(
                  ref
                      .read(
                        gateNoticeWantedProvider(widget.connectionId).notifier,
                      )
                      .set(on),
                )
              : null,
        ),
      if (settable != null)
        _Row(
          title: l10n.gateSetupSensorTitle,
          value: settable.sensor == null
              ? l10n.gateChipNoSensor
              : _sensorName(settable.sensor!) ?? '',
          onTap: () => _openSetup(entry, settable, GateSetupStart.sensor),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (settable != null)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.gatePageSetup,
              onPressed: () =>
                  _openSetup(entry, settable, GateSetupStart.input),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _Hero(controls: controls, status: _status(controls)),
              if (rows.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Card(
                  children: [
                    for (final (i, row) in rows.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      row,
                    ],
                  ],
                ),
              ],
              if (history.kind != GateHistoryKind.hidden) ...[
                const SizedBox(height: 12),
                _HistoryCard(
                  history,
                  now: ref.watch(gateNowProvider)(),
                  onUpdateEngine: () =>
                      context.go(Routes.homeAutomations(widget.connectionId)),
                  onOpen: () => context.push(
                    Routes.homeGateHistory(widget.connectionId, entry.ieee),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// "Sensor · 5 min ago" under the chip (board 5): only while the Engine
  /// is ready and the gate can be pressed, and only once the sensor has
  /// reported live on this connection (a kept value says nothing of when).
  String? _status(GateControls controls) {
    final heard = controls.sensor?.heardAt;
    if (controls.engine != GateEngine.ready ||
        controls.entry.gate?.sensor == null ||
        heard == null) {
      return null;
    }
    switch (controls.view.action) {
      case GateAction.tap:
      case GateAction.hold:
      case GateAction.tryAgain:
      case GateAction.pressing:
      case GateAction.pressed:
        final now = ref.watch(gateNowProvider)();
        return context.l10n.gateSensorAge(formatValueAge(context, heard, now));
      case GateAction.turnOnEngine:
      case GateAction.none:
        return null;
    }
  }

  /// The door sensor's Zigbee2MQTT name, from the Home's device list.
  String? _sensorName(GateSensor sensor) {
    final base = ref.watch(homeBaseTopicProvider(widget.connectionId));
    if (base == null) return null;
    final devices = ref
        .watch(
          bridgeDevicesStreamProvider((
            connectionId: widget.connectionId,
            base: base,
          )),
        )
        .valueOrNull;
    return devices
        ?.where(
          (d) =>
              d.ieeeAddress != null &&
              normalizeIeee(d.ieeeAddress!) == sensor.ieee,
        )
        .firstOrNull
        ?.friendlyName;
  }
}

/// The gate's state and its one action, as its tile draws them.
class _Hero extends StatelessWidget {
  const _Hero({required this.controls, this.status});

  final GateControls controls;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final view = controls.view;
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, context.l10n);
    final muted =
        view.action == GateAction.none ||
        !const {
          GateChip.closed,
          GateChip.open,
          GateChip.notPressed,
          GateChip.opening,
          GateChip.pressed,
        }.contains(view.chip);
    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: roles.raised,
              borderRadius: const BorderRadius.all(Radius.circular(24)),
            ),
            child: Icon(
              Icons.fence,
              size: 40,
              color: muted ? roles.offline : theme.colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(child: GateChipLabel(view.chip, large: true)),
        if (status != null) ...[
          const SizedBox(height: 8),
          Text(
            status!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (view.action != GateAction.none) ...[
          const SizedBox(height: 14),
          GateActionButton(
            view: view,
            onPress: controls.onPress,
            onHoldPress: controls.onHoldPress,
            onTurnOnEngine: controls.onTurnOnEngine,
          ),
        ],
        if (warning != null) ...[
          const SizedBox(height: 8),
          GateWarningLine(warning),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding = EdgeInsets.zero});

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    ),
  );
}

/// A row that opens something: its title, a value, a chevron.
class _Row extends StatelessWidget {
  const _Row({required this.title, this.value, required this.onTap});

  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 10),
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null && value!.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ),
          Icon(Icons.chevron_right, color: muted),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Gate notifications: the switch, or "Set up notifications" when this
/// phone has no Alerts on the Home yet.
class _NoticeRow extends StatelessWidget {
  const _NoticeRow(this.state, {required this.onSetUp, this.onChanged});

  final GateNoticeRow state;
  final VoidCallback onSetUp;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (state == GateNoticeRow.setUp) {
      return _Row(title: l10n.gateNotificationsSetUp, onTap: onSetUp);
    }
    return SwitchListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 14),
      title: Text(l10n.gateNotifications),
      value: state == GateNoticeRow.on,
      onChanged: onChanged,
    );
  }
}

/// History with its newest row, or "Update the Engine" while the Engine
/// keeps no gate log.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard(
    this.row, {
    required this.now,
    required this.onUpdateEngine,
    required this.onOpen,
  });

  final GateHistoryRow row;
  final DateTime now;
  final VoidCallback onUpdateEngine;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final update = row.kind == GateHistoryKind.updateEngine;
    return _Card(
      children: [
        ListTile(
          minTileHeight: 76,
          contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 10),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: roles.raised,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
            ),
            child: Icon(Icons.history, color: update ? muted : null),
          ),
          title: Text(
            update ? l10n.gateChipUpdateEngine : l10n.historyTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: update || row.newest == null
              ? null
              : Text(
                  gateRowPreview(
                    row.newest!,
                    l10n,
                    now,
                    time: (t) => gateTimeText(context, t),
                  ),
                ),
          trailing: Icon(Icons.chevron_right, color: muted),
          onTap: update ? onUpdateEngine : onOpen,
        ),
      ],
    );
  }
}
