import 'package:flutter/material.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../../core/router/last_dashboard_store.dart';
import '../../../core/router/routes.dart';
import '../../../data/database/daos/device_registry_dao.dart';
import '../../../data/database/database.dart';
import '../../../data/database/tables/panels.dart';
import '../../../data/repositories/connection_repo.dart';
import '../../../data/repositories/dashboard_repo.dart';
import '../../../data/repositories/panel_repo.dart';
import '../../../data/repositories/section_repo.dart';
import '../../dashboards/section_placement.dart';
import '../../../l10n/app_localizations.dart';
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../../panels/screens/add_tile_screen.dart'
    show deviceClassLabel, showAddDeviceSheet;
import '../../panels/widgets/device_sheet.dart'
    show DeviceControls, humanizeProperty;
import '../../panels/widgets/device_tile_panel.dart'
    show deviceClassIcon, formatReading, ltr;
import '../../panels/widgets/panel_reliability_frame.dart' show formatValueAge;
import '../device_health.dart';
import '../../gates/gate_controls.dart' show gateListWord;
import '../../gates/gate_setup_entry.dart';
import '../../gates/gate_tile.dart' show gateChipText;
import '../../gates/gates_providers.dart';
import '../../kiosk/kiosk.dart';
import '../../../mqtt/providers/not_page_provider.dart';
import '../../onboarding/demo_service.dart' show isDemoConnection;
import '../../../alerts/alert_editor_screen.dart' show alertKindFor;
import '../../../alerts/alert_push.dart' show AlertPush;
import '../../../alerts/alerts_service.dart' show alertsServiceProvider;
import '../device_profile.dart';
import '../device_registry.dart';
import '../device_state.dart';
import '../device_tiles.dart';
import '../devices_providers.dart';
import '../switch_names.dart';
import '../widgets/device_names_dialog.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../z2m_bridge.dart';
import '../../panels/models/panel_config.dart';
import '../../history/history_sheet.dart';
import '../../../shortcuts/add_tile_button.dart';
import 'devices_screen.dart' show deviceHealthLine;

/// Tiles of a home that show one device, with dashboard and section.
final deviceTilesProvider = StreamProvider.autoDispose
    .family<
      List<(Panel, Dashboard, Section?)>,
      ({String connectionId, String ieee})
    >(
      (ref, key) => DeviceRegistryDao(
        ref.watch(appDatabaseProvider),
      ).watchTilesOfDevice(key.connectionId, key.ieee),
    );

/// The page for one device (devices-tablet-1.13.md §4): its controls,
/// readings, health, and the dashboards it is on. Addressed by IEEE so it
/// follows renames. [embedded] drops the app bar for the detail pane.
class DevicePage extends ConsumerStatefulWidget {
  const DevicePage({
    super.key,
    required this.connectionId,
    required this.ieee,
    this.embedded = false,
  });

  final String connectionId;
  final String ieee;
  final bool embedded;

  @override
  ConsumerState<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends ConsumerState<DevicePage> {
  /// Whether this page's device has had its turn to be counted.
  bool _counted = false;

  @override
  void initState() {
    super.initState();
    _acknowledge();
  }

  @override
  void didUpdateWidget(DevicePage old) {
    super.didUpdateWidget(old);
    if (old.ieee != widget.ieee) _acknowledge();
    if (old.ieee != widget.ieee || old.connectionId != widget.connectionId) {
      _counted = false;
    }
  }

  /// Counts the page (device-page-by-kind.md), from build, once the device
  /// and its Home are known: `feature_used` `device_page` with the kind of
  /// device. Only the page can: a pushed page and the tablet's pane change
  /// no address for the router's listener (analytics_tracker.dart).
  ///
  /// Never the Demo home's devices, and never a gate's relay, whose page
  /// is the gate page. The gates are the ones the page draws by, so a gate
  /// this phone has not heard of yet still counts as a switch.
  void _count(Z2mDevice? device) {
    if (_counted || device == null) return;
    final home = ref
        .watch(connectionByIdProvider(widget.connectionId))
        .valueOrNull;
    if (home == null) return;
    _counted = true;
    if (isDemoConnection(home.host)) return;
    if (homeGatesNow(ref, widget.connectionId).gateOf(widget.ieee) != null) {
      return;
    }
    final kind = classifyExposes(device.rawExposes).deviceClass;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(analyticsProvider)
          .track(FeatureUsed(Feature.devicePage, tile: kind));
    });
  }

  /// The pencil: the device's name (Zigbee2MQTT renames it; tiles follow
  /// through the device registry) and, for a device with several switches,
  /// a name for each (light-names plan). One dialog, one button, at most
  /// one message after it.
  Future<void> _rename(
    BuildContext context,
    Z2mDevice device, {
    required bool reachable,
  }) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // Taken now, like the manager below: after the answers the page may be gone.
    final analytics = ref.read(analyticsProvider);
    final connectionId = widget.connectionId;
    final current = device.friendlyName;
    // The home's own base topic, never the guessed default: names are only
    // offered when Zigbee2MQTT can be asked now.
    final rawBase = ref.read(homeBaseTopicProvider(connectionId));
    final canName = rawBase != null && reachable;
    final profile = classifyExposes(device.rawExposes);
    final stored = canName
        ? ref.read(
            switchNamesProvider((connectionId: connectionId, base: rawBase)),
          )[widget.ieee]
        : null;
    final switches = canName
        ? namedSwitchesOf(profile, stored)
        : const <NamedSwitch>[];
    final result = await showDialog<DeviceNamesResult>(
      context: context,
      builder: (_) => DeviceNamesDialog(
        deviceName: current,
        switches: switches,
        staleKeys: switches.isEmpty || stored == null
            ? const []
            : [
                for (final key in stored.keys)
                  if (!switches.any((s) => s.property == key)) key,
              ],
      ),
    );
    if (result == null) return;
    final to = result.deviceName;
    final base = rawBase ?? 'zigbee2mqtt';
    final rename = to.isNotEmpty && to != current;
    if (!rename && result.changedNames.isEmpty) return;
    // The manager is taken now: after the answers the page may be gone.
    final MqttManager mgr;
    try {
      mgr = await ref.read(mqttManagerProvider(connectionId).future);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            rename
                ? l10n.deviceRenameFailed(l10n.deviceRenameNoAnswer)
                : l10n.deviceNamesFailed,
          ),
        ),
      );
      return;
    }
    if (rename) {
      final error = await renameDeviceOn(mgr, base, from: current, to: to);
      if (error != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              l10n.deviceRenameFailed(
                error.isEmpty ? l10n.deviceRenameNoAnswer : error,
              ),
            ),
          ),
        );
        return;
      }
    }
    if (result.changedNames.isNotEmpty) {
      final error = await saveSwitchNames(
        mgr,
        base,
        widget.ieee,
        result.changedNames,
      );
      if (error != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.deviceNamesFailed)),
        );
        return;
      }
      analytics.track(const SwitchNamesSaved());
    }
    // Saved names show by themselves; only a rename says so.
    if (rename) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.deviceRenamed(to))));
    }
  }

  /// Opening the page is seeing the device: its low battery stops lighting
  /// the Devices dot.
  void _acknowledge() => DeviceRegistryDao(
    ref.read(appDatabaseProvider),
  ).acknowledgeBattery(widget.connectionId, widget.ieee).ignore();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final base =
        ref.watch(homeBaseTopicProvider(widget.connectionId)) ?? 'zigbee2mqtt';
    final args = (connectionId: widget.connectionId, base: base);
    final devices = ref.watch(bridgeDevicesStreamProvider(args));
    final device = devices.valueOrNull
        ?.where((d) => d.ieeeAddress == widget.ieee)
        .firstOrNull;
    final health = ref
        .watch(deviceHealthProvider(args))
        .valueOrNull
        ?.where((h) => h.device.ieeeAddress == widget.ieee)
        .firstOrNull;
    final tiles =
        ref
            .watch(
              deviceTilesProvider((
                connectionId: widget.connectionId,
                ieee: widget.ieee,
              )),
            )
            .valueOrNull ??
        const [];
    final title =
        device?.friendlyName ?? tiles.firstOrNull?.$1.name ?? widget.ieee;
    _count(device);

    final Widget body;
    if (device == null) {
      body = devices.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l10n.deviceGone),
                ),
                _DashboardsCard(
                  connectionId: widget.connectionId,
                  device: null,
                  tiles: tiles,
                ),
              ],
            );
    } else {
      body = _DeviceBody(
        connectionId: widget.connectionId,
        base: base,
        device: device,
        health: health ?? DeviceHealth(device: device),
        tiles: tiles,
      );
    }

    // A device shown on a dashboard can be a home-screen widget; one with a
    // switch or a cover can also be a Quick Settings tile, which switches it
    // like the dashboard tile's quick action.
    final onDashboard = tiles.any((t) => t.$1.type == PanelType.device);
    final tileable = tiles.any((t) {
      if (t.$1.type != PanelType.device) return false;
      final c = PanelConfig.decode(t.$1.type, t.$1.config);
      return c is DeviceTileConfig &&
          (c.profile.switches.isNotEmpty ||
              c.profile.deviceClass == DeviceClass.cover);
    });
    final addTile = AddShortcutButton.available && onDashboard
        ? AddShortcutButton(
            connectionId: widget.connectionId,
            ieee: widget.ieee,
            name: title,
            canTile: tileable,
          )
        : null;
    // Notify me… (alerts-2.3.md): a device that reports a leak, smoke, a
    // contact or a battery can have an alert.
    final alertKind = device == null
        ? null
        : alertKindFor(classifyExposes(device.rawExposes));
    // Not on a page home: Alerts stay with homes on their broker.
    final notifyMe =
        alertKind == null ||
            !AddShortcutButton.available ||
            !AlertPush.available ||
            !notPage(ref, widget.connectionId)
        ? null
        : IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: l10n.alertsNotifyMe,
            onPressed: () async {
              final to = await ref
                  .read(alertsServiceProvider)
                  .notifyMeLocation(widget.connectionId, alertKind, widget.ieee);
              if (context.mounted) await context.push(to);
            },
          );
    // Away through the relay the hub refuses every bridge request: no
    // pencil there (it could only end in "didn't answer").
    // Watched here, so it is warm when the pencil is tapped.
    final reachable = ref.watch(bridgeReachableProvider(widget.connectionId));
    final rename =
        device == null || ref.watch(throughRelayProvider(widget.connectionId))
        ? null
        : IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: l10n.deviceRename,
            onPressed: () => _rename(context, device, reachable: reachable),
          );

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    semanticsLabel: title,
                  ),
                ),
                ?rename,
                ?notifyMe,
                ?addTile,
              ],
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [?rename, ?notifyMe, ?addTile],
      ),
      body: body,
    );
  }
}

class _DeviceBody extends ConsumerWidget {
  const _DeviceBody({
    required this.connectionId,
    required this.base,
    required this.device,
    required this.health,
    required this.tiles,
  });

  final String connectionId;
  final String base;
  final Z2mDevice device;
  final DeviceHealth health;
  final List<(Panel, Dashboard, Section?)> tiles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = classifyExposes(device.rawExposes);
    final state = DeviceState(profile, health.state ?? const {});
    final on = profile.switches.any((f) => state.isOn(f) == true);
    // A gate's switches would only be refused (gate-press.md §3.3).
    final gate = homeGatesNow(ref, connectionId).gateOf(device.ieeeAddress);
    final controls = !health.unsupported &&
        gate == null &&
        DeviceControls.hasControls(profile);
    final readings = _readings(profile);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Row(
            children: [
              // Signal: amber and a filled icon when on, as on the tiles.
              CircleAvatar(
                radius: 28,
                backgroundColor: on
                    ? SignalColors.of(context).active
                    : scheme.surfaceContainerHighest,
                foregroundColor: on
                    ? SignalColors.of(context).onActive
                    : scheme.onSurface,
                child: SignalIcon(
                  deviceClassIcon(profile.deviceClass, alarm: state.alarm),
                  active: on,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // A gate's sensor word, never its relay's Off.
                      deviceHealthLine(
                        context,
                        health,
                        state,
                        gate: switch (gateListWord(
                          ref,
                          connectionId,
                          device.ieeeAddress,
                        )) {
                          final word? => gateChipText(word, l10n),
                          null => null,
                        },
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: health.needsAttention ? scheme.error : null,
                      ),
                    ),
                    Text(
                      [
                        ?deviceModelLabel(device),
                        deviceClassLabel(profile.deviceClass, l10n),
                      ].join(' · '),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // "This relay opens a gate" (gate-press.md §3.1), as in its tile's
        // sheet: a relay that is not a gate, outside a kiosk.
        // Nor on a page home: gates stay with homes on their broker.
        if (device.ieeeAddress != null &&
            gate == null &&
            !ref.watch(kioskProvider).on &&
            gateRelayEndpoints(profile).isNotEmpty &&
            notPage(ref, connectionId))
          for (final endpoint in gateRelayEndpoints(profile))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.fence),
                label: Text([l10n.gateSetupEntry, ?endpoint].join(' · ')),
                onPressed: () => openGateSetup(
                  container: ProviderScope.containerOf(context, listen: false),
                  navigator: Navigator.of(context, rootNavigator: true),
                  messenger: ScaffoldMessenger.of(context),
                  notSent: l10n.controlNotSent,
                  connectionId: connectionId,
                  ieee: device.ieeeAddress!,
                  endpoint: endpoint,
                ),
              ),
            ),
        if (health.unsupported)
          _Card(
            title: l10n.deviceControlTitle,
            children: [Text(l10n.deviceUnsupportedBody)],
          )
        else if (controls)
          _Card(
            title: l10n.deviceControlTitle,
            children: [
              DeviceControls(
                connectionId: connectionId,
                publishTopic: '$base/${device.friendlyName}/set',
                profile: profile,
                state: state,
                names: profile.switches.length < 2
                    ? null
                    : watchSwitchNames(
                        ref,
                        connectionId,
                        device.ieeeAddress,
                      ),
                readings: false,
              ),
            ],
          ),
        if (readings.isNotEmpty)
          _Card(
            title: l10n.deviceReadingsTitle,
            children: [
              for (final f in readings)
                _ReadingRow(
                  label: humanizeProperty(f.property),
                  value: _value(l10n, state.values[f.property], f),
                  large: !controls,
                  onAdd: f.type == 'numeric'
                      ? () => _addReading(context, ref, f)
                      : null,
                ),
            ],
          ),
        // 2.7: the history of the device's numbers, one at a time.
        if (device.ieeeAddress != null &&
            readings.any((f) => f.type == 'numeric'))
          _Card(
            title: l10n.historyTitle,
            children: [
              _DeviceHistory(
                connectionId: connectionId,
                ieee: device.ieeeAddress!,
                topic: '$base/${device.friendlyName}',
                readings: [
                  for (final f in readings)
                    if (f.type == 'numeric') f,
                ],
              ),
            ],
          ),
        _HealthCard(connectionId: connectionId, base: base, health: health),
        _DashboardsCard(
          connectionId: connectionId,
          device: device,
          tiles: tiles,
        ),
      ],
    );
  }

  /// Values to list: every readable, normal expose that the controls do not
  /// already show, minus battery and link quality (in the health card).
  List<DeviceFeature> _readings(DeviceProfile profile) {
    final shown = {
      ...profile.switches,
      ?profile.brightness,
      ?profile.colorTemp,
      ?profile.position,
      ...DeviceControls.genericControls(profile),
    };
    const health = {'battery', 'battery_low', 'linkquality', 'voltage'};
    return [
      for (final f in profile.normal)
        if (f.readable &&
            f.type != 'composite' &&
            f.type != 'list' &&
            f.parent != 'light' &&
            f.parent != 'cover' &&
            !shown.contains(f) &&
            !health.contains(f.property))
          f,
    ];
  }

  String _value(AppLocalizations l10n, Object? v, DeviceFeature f) {
    if (v == null) return '—';
    if (v is num) return formatReading(v, f.unit);
    if (f.type == 'binary') {
      final on = v == (f.valueOn ?? true);
      return switch (f.property) {
        // Zigbee2MQTT: contact true means closed, whatever value_on says.
        'contact' => v == true ? l10n.deviceClosed : l10n.deviceOpen,
        'occupancy' || 'presence' => on ? l10n.deviceMotion : l10n.deviceClear,
        _ => on ? l10n.deviceOn : l10n.deviceOff,
      };
    }
    return humanizeProperty('$v');
  }

  Future<void> _addReading(
    BuildContext context,
    WidgetRef ref,
    DeviceFeature f,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final dashboards = await ref
        .read(dashboardRepoProvider)
        .getByConnection(connectionId);
    if (dashboards.isEmpty || !context.mounted) return;
    final target = dashboards.length == 1
        ? dashboards.single
        : await showDialog<Dashboard>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text(l10n.deviceAddReadingTo),
              children: [
                for (final d in dashboards)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, d),
                    child: Text(d.name),
                  ),
              ],
            ),
          );
    if (target == null || !context.mounted) return;
    final panels = ref.read(panelRepoProvider);
    // Next to the device's own tile, or in the last section (2.4.1).
    final place = await placeAddedTile(
      panels,
      ref.read(sectionRepoProvider),
      target.id,
      deviceIeee: device.ieeeAddress,
    );
    if (!context.mounted) return;
    final wide = MediaQuery.sizeOf(context).width >= 840;
    await createReadingTile(
      panels,
      dashboardId: target.id,
      base: base,
      device: device,
      feature: f,
      name:
          '${device.friendlyName} ${humanizeProperty(f.property).toLowerCase()}',
      size: wide ? PanelWidth.wide : PanelWidth.small,
      sortOrder: place.sortOrder,
      sectionId: place.sectionId,
    );
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.deviceAddedTo(target.name))),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.children,
    this.alert = false,
  });

  final String title;
  final List<Widget> children;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card.filled(
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: alert ? BorderSide(color: scheme.error) : BorderSide.none,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// The device page's History card: chips pick the reading, the graph is
/// the history sheet's, without its margins.
class _DeviceHistory extends StatefulWidget {
  const _DeviceHistory({
    required this.connectionId,
    required this.ieee,
    required this.topic,
    required this.readings,
  });

  final String connectionId;
  final String ieee;
  final String topic;
  final List<DeviceFeature> readings;

  @override
  State<_DeviceHistory> createState() => _DeviceHistoryState();
}

class _DeviceHistoryState extends State<_DeviceHistory> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final i = _i < widget.readings.length ? _i : 0;
    final f = widget.readings[i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.readings.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (var j = 0; j < widget.readings.length; j++)
                ChoiceChip(
                  label: Text(humanizeProperty(widget.readings[j].property)),
                  selected: j == i,
                  onSelected: (_) => setState(() => _i = j),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        HistorySheet(
          key: ValueKey(f.property),
          connectionId: widget.connectionId,
          ieee: widget.ieee,
          path: f.property,
          title: humanizeProperty(f.property),
          unit: f.unit,
          topic: widget.topic,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}

class _ReadingRow extends StatelessWidget {
  const _ReadingRow({
    required this.label,
    required this.value,
    this.large = false,
    this.onAdd,
  });

  final String label;
  final String value;
  final bool large;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: theme.textTheme.headlineMedium),
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: Text(label)),
                      Text(value, style: theme.textTheme.titleMedium),
                    ],
                  ),
          ),
          if (onAdd != null)
            IconButton(
              tooltip: l10n.deviceAddReadingTile,
              icon: const Icon(Icons.add_chart),
              onPressed: onAdd,
            ),
        ],
      ),
    );
  }
}

class _HealthCard extends ConsumerWidget {
  const _HealthCard({
    required this.connectionId,
    required this.base,
    required this.health,
  });

  final String connectionId;
  final String base;
  final DeviceHealth health;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final config =
        ref
            .watch(
              availabilityConfigProvider((
                connectionId: connectionId,
                base: base,
              )),
            )
            .valueOrNull ??
        AvailabilityConfig.unknown;
    final b = health.battery;
    final lq = health.linkQuality;
    final at = health.lastHeard;
    final source = health.device.powerSource;
    Widget row(String k, String v, {Color? color, IconData? icon}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
          ],
          Expanded(child: Text(k)),
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                v,
                textAlign: TextAlign.end,
                style: TextStyle(color: color ?? scheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      ),
    );
    return _Card(
      title: l10n.deviceHealthTitle,
      alert: health.needsAttention,
      children: [
        if (b != null || health.lowBattery)
          row(
            l10n.devicesBattery,
            health.lowBattery
                ? [if (b != null) ltr('$b%'), l10n.deviceBatteryLow].join(' · ')
                : ltr('$b%'),
            color: health.lowBattery ? scheme.error : null,
            icon: health.lowBattery ? Icons.battery_alert : null,
          ),
        if (lq != null)
          row(
            l10n.deviceLinkQuality,
            '${health.weakLink ? l10n.deviceLinkWeak : l10n.deviceLinkGood} · ${ltr('$lq')}',
          ),
        if (source != null)
          row(
            l10n.devicePowerSource,
            source.toLowerCase().startsWith('battery')
                ? l10n.devicePowerBattery
                : l10n.devicePowerMains,
          ),
        row(
          l10n.deviceLastHeard,
          at == null
              ? l10n.deviceNoReport
              : formatValueAge(context, at, DateTime.now()),
        ),
        row(
          l10n.deviceAvailability,
          !config.tracks(health.device.ieeeAddress)
              ? l10n.deviceAvailabilityOff
              : health.online == null
              ? '—'
              : health.online!
              ? l10n.devicesOnline
              : l10n.devicesOffline,
          color: health.offline ? scheme.error : null,
        ),
      ],
    );
  }
}

class _DashboardsCard extends ConsumerWidget {
  const _DashboardsCard({
    required this.connectionId,
    required this.device,
    required this.tiles,
  });

  final String connectionId;
  final Z2mDevice? device;
  final List<(Panel, Dashboard, Section?)> tiles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final d = device;
    final isNew =
        d != null &&
        (ref.watch(unassignedDevicesProvider(connectionId)).valueOrNull ??
                const <Z2mDevice>[])
            .any((x) => x.ieeeAddress == d.ieeeAddress);
    return _Card(
      title: l10n.deviceOnDashboards,
      children: [
        if (tiles.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(l10n.addTileNotOnDashboard),
          ),
        for (final (panel, dashboard, section) in tiles)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dashboard_outlined),
            title: Text([dashboard.name, ?section?.name].join(' › ')),
            subtitle:
                panel.name == d?.friendlyName || panel.name == d?.displayName
                ? null
                : Text(panel.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await ref
                  .read(lastDashboardStoreProvider)
                  .rememberDashboard(connectionId, dashboard.id);
              if (context.mounted) {
                context.go(Routes.homeDashboards(connectionId));
              }
            },
          ),
        if (d != null)
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                icon: const Icon(Icons.add),
                label: Text(l10n.deviceAddToDashboard),
                onPressed: () => showAddDeviceSheet(
                  context,
                  connectionId: connectionId,
                  device: d,
                ),
              ),
              if (isNew)
                TextButton(
                  onPressed: () => dismissDevices(ref, connectionId, [d]),
                  child: Text(l10n.deviceDismiss),
                ),
            ],
          ),
      ],
    );
  }
}
