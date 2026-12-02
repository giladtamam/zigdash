import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/theme/dashboard_accent.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../../data/database/database.dart';
import '../../../data/database/tables/panels.dart';
import '../../../data/repositories/dashboard_repo.dart';
import '../../../data/repositories/panel_repo.dart';
import '../../../data/repositories/section_repo.dart';
import '../../../l10n/app_localizations.dart';
import '../../devices/device_profile.dart';
import '../../devices/device_registry.dart';
import '../../devices/device_tiles.dart';
import '../../devices/devices_providers.dart';
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../../gates/gates_providers.dart' show homeGatesNow;
import '../widgets/device_tile_panel.dart' show deviceClassIcon;

/// Add tile, device-first (docs/design/dashboard-1.12.md §8): devices not on
/// any dashboard first, then all devices; Reading and Custom MQTT tile at
/// the bottom, under Other.
class AddTileScreen extends ConsumerStatefulWidget {
  const AddTileScreen({
    super.key,
    required this.connectionId,
    required this.dashboardId,
    required this.onCustomTile,
  });

  final String connectionId;
  final String dashboardId;

  /// Opens the Custom MQTT tile type list (today's panel picker).
  final void Function(BuildContext context) onCustomTile;

  @override
  ConsumerState<AddTileScreen> createState() => _AddTileScreenState();
}

class _AddTileScreenState extends ConsumerState<AddTileScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dashboard = ref.watch(dashboardByIdProvider(widget.dashboardId));
    final d = dashboard.valueOrNull;
    final devicesAsync = d == null
        ? const AsyncValue<List<Z2mDevice>>.loading()
        : ref.watch(
            bridgeDevicesStreamProvider((
              connectionId: widget.connectionId,
              base: z2mBase(
                d.topicPrefix,
                homeBase: ref.watch(
                  baseTopicOverrideProvider(widget.connectionId),
                ),
              ),
            )),
          );
    final linked =
        ref.watch(linkedIeeesProvider(widget.connectionId)).valueOrNull ??
        const <String>{};

    final q = _query.text.trim().toLowerCase();
    bool matches(Z2mDevice d) =>
        q.isEmpty ||
        d.friendlyName.toLowerCase().contains(q) ||
        (deviceModelLabel(d)?.toLowerCase().contains(q) ?? false);
    final devices = [
      for (final d in devicesAsync.valueOrNull ?? const <Z2mDevice>[])
        if (d.ieeeAddress != null && d.usable && matches(d)) d,
    ];
    final unassigned = [
      for (final d in devices)
        if (!linked.contains(d.ieeeAddress)) d,
    ];
    final gates = homeGatesNow(ref, widget.connectionId);
    Widget row(Z2mDevice d) =>
        _row(d, gate: gates.gateOf(d.ieeeAddress) != null);

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: SearchBar(
          controller: _query,
          hintText: l10n.addTileSearch,
          leading: const Icon(Icons.search),
          onChanged: (_) => setState(() {}),
        ),
      ),
    ];
    void section(String title) => children.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
      ),
    );

    if (devicesAsync.isLoading && devices.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (devices.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.addTileNoDevices),
        ),
      );
    } else {
      if (unassigned.isNotEmpty) {
        section(l10n.addTileNotOnDashboard);
        children.addAll(unassigned.map(row));
      }
      section(l10n.addTileAllDevices);
      children.addAll(devices.map(row));
    }

    // Devices first; Reading and Custom MQTT tile under Other at the bottom
    // (the owner's call in 3.9, reversing 3.7.0's top placement).
    section(l10n.sectionOther);
    children.addAll([
      ListTile(
        key: const Key('add-tile-reading'),
        leading: const Icon(Icons.speed),
        title: Text(l10n.addTileReading),
        subtitle: Text(l10n.addTileReadingSubtitle),
        onTap: () => context.pushReplacement(
          '/connections/${widget.connectionId}/dashboards/'
          '${widget.dashboardId}/panels/new?type=reading',
        ),
      ),
      ListTile(
        key: const Key('add-tile-custom'),
        leading: const Icon(Icons.settings_ethernet),
        title: Text(l10n.addTileCustom),
        subtitle: Text(l10n.addTileCustomSubtitle),
        onTap: () => widget.onCustomTile(context),
      ),
    ]);

    children.add(const SizedBox(height: 24));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.dashAddTile)),
      // Keep the last rows clear of the system navigation bar.
      body: SafeArea(top: false, child: ListView(children: children)),
    );
  }

  /// A device to add; a [gate] says so, not "Switch or plug".
  Widget _row(Z2mDevice d, {required bool gate}) {
    final l10n = context.l10n;
    final cls = classifyExposes(d.rawExposes).deviceClass;
    return ListTile(
      leading: Icon(gate ? Icons.fence : deviceClassIcon(cls)),
      title: Text(d.friendlyName),
      subtitle: Text(
        [
          gate ? l10n.pairChipGate : deviceClassLabel(cls, l10n),
          ?deviceModelLabel(d),
        ].join(' · '),
      ),
      onTap: () => _confirm(d),
    );
  }

  Future<void> _confirm(Z2mDevice device) async {
    final added = await showAddDeviceSheet(
      context,
      connectionId: widget.connectionId,
      dashboardId: widget.dashboardId,
      device: device,
    );
    if (added && mounted) Navigator.pop(context);
  }
}

String deviceClassLabel(DeviceClass c, AppLocalizations l10n) => switch (c) {
  DeviceClass.colorLight => l10n.deviceClassColorLight,
  DeviceClass.light => l10n.deviceClassLight,
  DeviceClass.switchPlug => l10n.deviceClassSwitch,
  DeviceClass.cover => l10n.deviceClassCover,
  DeviceClass.leakSmoke => l10n.deviceClassLeak,
  DeviceClass.contact => l10n.deviceClassContact,
  DeviceClass.motion => l10n.deviceClassMotion,
  DeviceClass.climate => l10n.deviceClassClimate,
  DeviceClass.generic => l10n.deviceClassGeneric,
};

/// The recommended tile for a device — name, size, section — editable
/// before it is added. Shared by Add tile and the Devices tab; without a
/// [dashboardId] it also asks which dashboard (when the home has several).
class AddDeviceSheet extends ConsumerStatefulWidget {
  const AddDeviceSheet({
    super.key,
    required this.connectionId,
    this.dashboardId,
    required this.device,
    required this.deviceClass,
  });

  final String connectionId;
  final String? dashboardId;
  final Z2mDevice device;
  final DeviceClass deviceClass;

  @override
  ConsumerState<AddDeviceSheet> createState() => _AddDeviceSheetState();
}

/// Opens [AddDeviceSheet]; true when a tile was added.
Future<bool> showAddDeviceSheet(
  BuildContext context, {
  required String connectionId,
  String? dashboardId,
  required Z2mDevice device,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AddDeviceSheet(
        connectionId: connectionId,
        dashboardId: dashboardId,
        device: device,
        deviceClass: classifyExposes(device.rawExposes).deviceClass,
      ),
    ) ==
    true;

class _AddDeviceSheetState extends ConsumerState<AddDeviceSheet> {
  late final _name = TextEditingController(
    // An IEEE address is not a name: ask for one.
    text: isIeeeName(widget.device.friendlyName)
        ? ''
        : widget.device.friendlyName,
  );
  late PanelWidth _size = defaultTileSize(widget.deviceClass);
  String? _sectionId;
  bool _sectionChosen = false;
  late String? _dashboardId = widget.dashboardId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Adds the tile to [dashboard], or, when the home has no dashboard yet
  /// (a home set up by hand starts empty), to a new one created here, so
  /// "Add to a dashboard" is never a dead end.
  Future<void> _add(Dashboard? dashboard, int sortOrder) async {
    setState(() => _saving = true);
    final name = _name.text.trim();
    final dashboardId =
        dashboard?.id ??
        await ref
            .read(dashboardRepoProvider)
            .create(
              connectionId: widget.connectionId,
              name: context.l10n.dashDefaultName,
              colorSeed: defaultDashboardSeed,
              iconCodepoint: Icons.home.codePoint,
            );
    await createDeviceTile(
      ref.read(panelRepoProvider),
      dashboardId: dashboardId,
      base: z2mBase(
        dashboard?.topicPrefix,
        homeBase: ref.read(baseTopicOverrideProvider(widget.connectionId)),
      ),
      device: widget.device,
      name: name.isEmpty ? widget.device.displayName : name,
      size: _size,
      sectionId: _sectionId,
      sortOrder: sortOrder,
    );
    ref
        .read(analyticsProvider)
        .track(FeatureUsed(Feature.tileAdded, tile: widget.deviceClass));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final loaded = ref
        .watch(dashboardsForConnectionProvider(widget.connectionId))
        .valueOrNull;
    final dashboards = loaded ?? const <Dashboard>[];
    final noDashboards = loaded != null && loaded.isEmpty;
    _dashboardId ??= dashboards.firstOrNull?.id;
    final dashboardId = _dashboardId;
    final dashboard = dashboards.where((d) => d.id == dashboardId).firstOrNull;
    final sections = dashboardId == null
        ? const <Section>[]
        : ref.watch(sectionsForDashboardProvider(dashboardId)).valueOrNull ??
              const <Section>[];
    final tiles = dashboardId == null
        ? const <Panel>[]
        : ref.watch(panelsForDashboardProvider(dashboardId)).valueOrNull ??
              const <Panel>[];
    if (!_sectionChosen) {
      // Default to the section named after the class's group, if any.
      final group = _groupName(widget.deviceClass, l10n);
      _sectionId = sections.where((s) => s.name == group).firstOrNull?.id;
    }
    final sortOrder =
        tiles.fold<int>(-1, (m, p) => p.sortOrder > m ? p.sortOrder : m) + 1;
    // A gate's tile draws the gate (gate-press.md §3.4): say so here too.
    final gate =
        homeGatesNow(
          ref,
          widget.connectionId,
        ).gateOf(widget.device.ieeeAddress) !=
        null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              gate ? Icons.fence : deviceClassIcon(widget.deviceClass),
              size: 32,
            ),
            title: Text(
              gate
                  ? l10n.pairChipGate
                  : deviceClassLabel(widget.deviceClass, l10n),
              style: theme.textTheme.titleMedium,
            ),
            subtitle: Text(
              [
                widget.device.friendlyName,
                ?deviceModelLabel(widget.device),
              ].join(' · '),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            autofocus: isIeeeName(widget.device.friendlyName),
            decoration: InputDecoration(
              labelText: l10n.addTileName,
              hintText: deviceModelLabel(widget.device) == null
                  ? null
                  : l10n.addTileNameHint(deviceModelLabel(widget.device)!),
            ),
          ),
          const SizedBox(height: 16),
          Text(l10n.addTileSize, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<PanelWidth>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: PanelWidth.small,
                label: Text(l10n.tileSizeSmall),
              ),
              ButtonSegment(
                value: PanelWidth.wide,
                label: Text(l10n.tileSizeWide),
              ),
              ButtonSegment(
                value: PanelWidth.full,
                label: Text(l10n.tileSizeFull),
              ),
            ],
            selected: {_size},
            onSelectionChanged: (s) => setState(() => _size = s.first),
          ),
          if (widget.dashboardId == null && dashboards.length > 1) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: dashboardId,
              decoration: InputDecoration(labelText: l10n.navDashboards),
              items: [
                for (final d in dashboards)
                  DropdownMenuItem(value: d.id, child: Text(d.name)),
              ],
              onChanged: (v) => setState(() {
                _dashboardId = v;
                _sectionChosen = false;
              }),
            ),
          ],
          if (sections.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: ValueKey(dashboardId),
              initialValue: _sectionId,
              decoration: InputDecoration(labelText: l10n.addTileSection),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.addTileNoSection),
                ),
                for (final s in sections)
                  DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: (v) => setState(() {
                _sectionChosen = true;
                _sectionId = v;
              }),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            // Disabled only while the home's dashboards are still loading.
            onPressed: _saving || (dashboard == null && !noDashboards)
                ? null
                : () => _add(dashboard, sortOrder),
            child: Text(l10n.addTileAdd),
          ),
        ],
      ),
    );
  }

  static String _groupName(DeviceClass c, AppLocalizations l10n) => switch (c) {
    DeviceClass.colorLight || DeviceClass.light => l10n.sectionLights,
    DeviceClass.switchPlug || DeviceClass.cover => l10n.sectionSwitchesCovers,
    DeviceClass.generic => l10n.sectionOther,
    _ => l10n.sectionSensors,
  };
}
