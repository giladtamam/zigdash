import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/theme/signal_icons.dart';
import '../../../core/theme/signal_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics_events.dart' show HelpFrom;
import '../../../core/l10n/l10n_ext.dart';
import '../../../core/router/last_dashboard_store.dart';
import '../../../core/router/routes.dart';
import '../../../data/database/tables/connections.dart';
import '../../../data/repositories/connection_repo.dart'
    show connectionRepoProvider, connectionsStreamProvider;
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../../gates/gate.dart' show normalizeIeee;
import '../../gates/gate_controls.dart' show gateListWord;
import '../../gates/gate_tile.dart' show gateChipText;
import '../../gates/gate_tile_view.dart' show GateChip, gateSensorChip;
import '../../gates/gates_providers.dart'
    show gateSensorProvider, homeGatesNow;
import '../../home/home_shell.dart';
import '../../kiosk/kiosk.dart';
import '../../support/get_help_screen.dart' show GetHelpLink;
import '../../panels/screens/add_tile_screen.dart' show showAddDeviceSheet;
import '../../pro/sale_card.dart';
import '../../panels/widgets/device_tile_panel.dart'
    show deviceClassIcon, deviceStateLine, ltr;
import '../../panels/widgets/panel_reliability_frame.dart'
    show formatValueAge;
import '../device_health.dart';
import '../device_profile.dart';
import '../device_registry.dart';
import '../device_state.dart';
import '../devices_providers.dart';
import '../z2m_bridge.dart';
import 'pairing_screen.dart' show openPairingScreen;

/// Which devices the list shows.
enum DeviceFilter { all, attention, unassigned }

/// The Devices tab (devices-tablet-1.13.md §3): the current home's devices
/// with their health, attention first. Tapping a row opens its device page,
/// or, when [onSelect] is given (the list pane of list-detail), selects it.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({
    super.key,
    required this.connectionId,
    this.onSelect,
    this.selectedIeee,
  });

  final String connectionId;
  final ValueChanged<String>? onSelect;
  final String? selectedIeee;

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  var _filter = DeviceFilter.all;
  String? _query;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _base =>
      ref.read(homeBaseTopicProvider(widget.connectionId)) ?? 'zigbee2mqtt';

  void _refresh() {
    final args = (connectionId: widget.connectionId, base: _base);
    ref.invalidate(deviceHealthProvider(args));
  }

  /// Add device; its Add to dashboard adds to the dashboard used last.
  void _openPairing() => openPairingScreen(context, widget.connectionId,
      dashboardId: ref
          .read(lastDashboardStoreProvider)
          .lastDashboardOf(widget.connectionId));

  void _open(Z2mDevice d) {
    final ieee = d.ieeeAddress;
    if (ieee == null) return;
    // A gate opens its gate page, as its tile's header does, also beside
    // the list; a kiosk keeps the device page (gate pages are outside it).
    if (homeGatesNow(ref, widget.connectionId, listen: false).gateOf(ieee) !=
            null &&
        !ref.read(kioskProvider).on) {
      context.push(Routes.homeGate(widget.connectionId, ieee));
      return;
    }
    final select = widget.onSelect;
    if (select != null) {
      select(ieee);
    } else {
      context.push(Routes.homeDevice(widget.connectionId, ieee));
    }
  }

  Future<void> _menu(Z2mDevice d, {required bool isNew}) async {
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(l10n.deviceAddToDashboard),
              onTap: () => Navigator.pop(ctx, 'add'),
            ),
            if (isNew)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: Text(l10n.deviceDismiss),
                onTap: () => Navigator.pop(ctx, 'dismiss'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'add':
        await showAddDeviceSheet(context,
            connectionId: widget.connectionId, device: d);
      case 'dismiss':
        await dismissDevices(ref, widget.connectionId, [d]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final base = ref.watch(homeBaseTopicProvider(widget.connectionId)) ??
        'zigbee2mqtt';
    final args = (connectionId: widget.connectionId, base: base);
    final hasBroker = transportOf(
          ref
              .watch(connectionsStreamProvider)
              .valueOrNull
              ?.where((c) => c.id == widget.connectionId)
              .firstOrNull
              ?.transport,
        ) !=
        ConnectionTransport.z2mPage;
    final healthAsync = ref.watch(deviceHealthProvider(args));
    final availability =
        ref.watch(availabilityConfigProvider(args)).valueOrNull ??
            AvailabilityConfig.unknown;
    final linked =
        ref.watch(linkedIeeesProvider(widget.connectionId)).valueOrNull ??
            const <String>{};
    final newIeees = {
      for (final d
          in ref.watch(unassignedDevicesProvider(widget.connectionId)).valueOrNull ??
              const <Z2mDevice>[])
        d.ieeeAddress,
    };
    final all = healthAsync.valueOrNull ?? const <DeviceHealth>[];
    final searchable = all.length >= 8;
    final gates = homeGatesNow(ref, widget.connectionId);
    // A gate's door sensor belongs to its gate: the gate's row says its
    // word (Closed, Open), and the sensor's own row leaves the list. It is
    // back while it has a problem (offline, not responding, battery low),
    // while the gate can't say its word (Unknown: silent, or no reading),
    // when it never reported, or when a search names it.
    final gateSensors = <String>{};
    final unknownSensors = <String>{};
    for (final e in gates.gates.gates) {
      final gate = e.gate;
      final sensor = gate?.sensor;
      if (gate == null || sensor == null) continue;
      final key = normalizeIeee(sensor.ieee);
      gateSensors.add(key);
      final state = ref
          .watch(gateSensorProvider((
            connectionId: widget.connectionId,
            ieee: sensor.ieee,
            property: sensor.property,
          )))
          .valueOrNull;
      if (gateSensorChip(gate,
              sensorValue: state?.value,
              sensorFresh: !(state?.silent ?? false)) ==
          GateChip.unknown) {
        unknownSensors.add(key);
      }
    }
    bool gateSensor(DeviceHealth h) =>
        h.device.ieeeAddress != null &&
        gateSensors.contains(normalizeIeee(h.device.ieeeAddress!));
    bool folded(DeviceHealth h) =>
        gateSensor(h) &&
        !h.needsAttention &&
        h.state != null &&
        !unknownSensors.contains(normalizeIeee(h.device.ieeeAddress!));

    return Scaffold(
      appBar: AppBar(
        title: _query != null
            ? TextField(
                controller: _search,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.addTileSearch,
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : HomeTitle(connectionId: widget.connectionId),
        actions: [
          if (_query != null)
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close),
              onPressed: () => setState(() {
                _query = null;
                _search.clear();
              }),
            )
          else if (searchable)
            IconButton(
              tooltip: l10n.addTileSearch,
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _query = ''),
            ),
          const SettingsAction(),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'map'
                ? context.push(Routes.homeNetworkMap(widget.connectionId))
                : _refresh(),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'refresh', child: Text(l10n.a11yRefresh)),
              // Not for a home read from Zigbee2MQTT's page: no broker to ask.
              if (hasBroker)
                PopupMenuItem(value: 'map', child: Text(l10n.networkMapTitle)),
            ],
          ),
        ],
      ),
      body: healthAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.discoverFailed, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _refresh, child: Text(l10n.retry)),
              ],
            ),
          ),
        ),
        data: (rows) {
          if (rows.isEmpty) return _NoDevices(args: args);
          bool unassigned(DeviceHealth h) =>
              h.device.ieeeAddress != null &&
              !linked.contains(h.device.ieeeAddress);
          final attention = rows.where((h) => h.needsAttention).length;
          final notOn =
              rows.where((h) => unassigned(h) && !folded(h)).length;
          final filter = switch (_filter) {
            DeviceFilter.attention when attention == 0 => DeviceFilter.all,
            DeviceFilter.unassigned when notOn == 0 => DeviceFilter.all,
            final f => f,
          };
          Widget row(DeviceHealth h, {bool gate = false, GateChip? word}) =>
              DeviceHealthRow(
                health: h,
                gate: gate,
                gateWord: word,
                gateSensor: gateSensor(h),
                onDashboard: !unassigned(h),
                selected: h.device.ieeeAddress != null &&
                    h.device.ieeeAddress == widget.selectedIeee,
                onTap: () => _open(h.device),
                onLongPress: () => _menu(h.device,
                    isNew: newIeees.contains(h.device.ieeeAddress)),
              );
          final q = _query?.trim().toLowerCase() ?? '';
          final shown = [
            for (final h in rows)
              if ((q.isNotEmpty || !folded(h)) &&
                  (filter == DeviceFilter.all ||
                      (filter == DeviceFilter.attention && h.needsAttention) ||
                      (filter == DeviceFilter.unassigned && unassigned(h))) &&
                  (q.isEmpty || h.friendlyName.toLowerCase().contains(q)))
                h,
          ]..sort(compareHealth);
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
            children: [
              if (_query == null) SaleCard(connectionId: widget.connectionId),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l10n.devicesFilterAll),
                      selected: filter == DeviceFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = DeviceFilter.all),
                    ),
                    if (attention > 0)
                      ChoiceChip(
                        label: Text(l10n.devicesFilterAttention(attention)),
                        selected: filter == DeviceFilter.attention,
                        onSelected: (_) =>
                            setState(() => _filter = DeviceFilter.attention),
                      ),
                    if (notOn > 0)
                      ChoiceChip(
                        label: Text(l10n.devicesFilterUnassigned(notOn)),
                        selected: filter == DeviceFilter.unassigned,
                        onSelected: (_) =>
                            setState(() => _filter = DeviceFilter.unassigned),
                      ),
                  ],
                ),
              ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.devicesNoMatch, textAlign: TextAlign.center),
                ),
              for (final h in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: gates.gateOf(h.device.ieeeAddress) == null
                      ? row(h)
                      // A gate shows its sensor's word, watched by a
                      // Consumer of its own; the row takes only that word,
                      // never a press.
                      : Consumer(
                          builder: (context, ref, _) => row(
                            h,
                            gate: true,
                            word: gateListWord(
                                ref, widget.connectionId, h.device.ieeeAddress),
                          ),
                        ),
                ),
              if (!availability.any)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                  child: _AvailabilityNote(
                    onHelp: () => context.push(Routes.help),
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openPairing,
        icon: const Icon(Icons.add),
        label: Text(l10n.devicesAddButton),
      ),
    );
  }
}

/// One device in the Devices list: class icon, name, one line (the reason
/// it needs attention, else its state), and a health signal only when it
/// matters. A gate (gate-press.md §3.4) is never a plain switch here
/// either: the gate's icon and its sensor's word, and no control at all.
class DeviceHealthRow extends StatelessWidget {
  const DeviceHealthRow({
    super.key,
    required this.health,
    required this.onDashboard,
    this.gate = false,
    this.gateWord,
    this.gateSensor = false,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });

  final DeviceHealth health;
  final bool onDashboard;

  /// This device is a gate: the gate's icon, never "on".
  final bool gate;

  /// What a [gate] says in a list ([gateListWord]: its sensor's word, or
  /// Update ZigDash for a copy this app can't read); null: the relay's own
  /// line.
  final GateChip? gateWord;

  /// A gate's door sensor (shown while it has a problem): its battery says
  /// "Battery 15%", never a bare "15%".
  final bool gateSensor;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = classifyExposes(health.device.rawExposes);
    final state = DeviceState(profile, health.state ?? const {});
    final word = gateWord;
    final on = !gate && profile.switches.any((f) => state.isOn(f) == true);
    final line = deviceHealthLine(
      context,
      health,
      state,
      gate: word == null ? null : gateChipText(word, l10n),
      batteryWord: gateSensor,
    );
    final signal = _signal(context);

    return Material(
      color: selected
          ? scheme.secondaryContainer
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                SignalIcon(
                    gate
                        ? Icons.fence
                        : deviceClassIcon(profile.deviceClass,
                            alarm: state.alarm),
                    active: on,
                    color: on ? SignalColors.of(context).active : null),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(health.friendlyName,
                          style: theme.textTheme.titleSmall),
                      Text(line,
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: health.needsAttention
                                  ? scheme.error
                                  : scheme.onSurfaceVariant)),
                      if (!onDashboard)
                        Text(l10n.addTileNotOnDashboard,
                            style: theme.textTheme.labelMedium
                                ?.copyWith(color: scheme.primary)),
                    ],
                  ),
                ),
                if (signal != null) ...[const SizedBox(width: 8), signal],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget? _signal(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    Widget chip(IconData icon, String text, Color bg, Color fg) => Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
              color: bg, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 4),
            Text(text,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: fg)),
          ]),
        );
    if (health.lowBattery) {
      final b = health.battery;
      return chip(
          Icons.battery_alert,
          b == null
              ? l10n.deviceBatteryLow
              : gateSensor
                  ? l10n.deviceBattery(b)
                  : ltr('$b%'),
          scheme.errorContainer,
          scheme.onErrorContainer);
    }
    if (health.notResponding || health.offline) {
      return Icon(Icons.cloud_off, size: 20, color: scheme.error);
    }
    if (health.weakLink) {
      return chip(Symbols.signalCellularAlt1Bar, l10n.deviceLinkWeak,
          scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    }
    return null;
  }
}

/// The line under a device's name: why it needs attention, else its state
/// with the age when the value is not fresh; a gate's sensor word
/// ([gate], from [gateListWord]) in place of its relay's state.
/// [batteryWord]: the battery as "Battery 100%" (a gate's door sensor).
String deviceHealthLine(
    BuildContext context, DeviceHealth health, DeviceState state,
    {String? gate, bool batteryWord = false}) {
  final l10n = context.l10n;
  if (health.unsupported) return l10n.deviceUnsupported;
  if (health.device.interviewFailed) return l10n.deviceInterviewFailed;
  if (health.offline) return l10n.devicesOffline;
  if (health.notResponding) return l10n.deviceNotResponding;
  if (gate != null) return gate;
  if (!state.hasReported) return l10n.deviceNoReport;
  final line = deviceStateLine(state, l10n, batteryWord: batteryWord);
  final at = health.lastHeard;
  if (!health.stale || at == null) return line;
  return '$line · ${formatValueAge(context, at, DateTime.now())}';
}

/// The empty list. When Zigbee2MQTT never sent its device list (a broker
/// restart drops it), says so and offers to restart Zigbee2MQTT instead of
/// claiming there are no devices.
class _NoDevices extends ConsumerStatefulWidget {
  const _NoDevices({required this.args});

  final DiscoveryArgs args;

  @override
  ConsumerState<_NoDevices> createState() => _NoDevicesState();
}

class _NoDevicesState extends ConsumerState<_NoDevices> {
  bool _restarting = false;

  Future<void> _restart() async {
    setState(() => _restarting = true);
    await restartZigbee2mqtt(ref, widget.args.connectionId, widget.args.base);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final missing =
        ref.watch(bridgeDevicesMissingProvider(widget.args)).valueOrNull ??
            false;
    // Asked alongside, so both answers land together (8 s, not 16).
    final presence = ref.watch(z2mPresenceProvider(widget.args));
    if (!missing) return Center(child: Text(l10n.devicesNone));
    if (presence.isLoading) return const Center(child: CircularProgressIndicator());
    final p = presence.valueOrNull;
    if (p != null && !p.here) return _NoZ2m(args: widget.args, otherBases: p.otherBases);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.devicesListMissing, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (_restarting)
              Text(l10n.devicesRestartingZ2m, textAlign: TextAlign.center)
            else
              FilledButton(
                onPressed: _restart,
                child: Text(l10n.devicesRestartZ2m),
              ),
            GetHelpLink(
                onPressed: () => context.push(Routes.getHelpFrom(
                    HelpFrom.deviceListMissing.name,
                    home: widget.args.connectionId))),
          ],
        ),
      ),
    );
  }
}

/// The Home's broker has no Zigbee2MQTT under its base topic (3.2.2): a Home
/// saved before 3.2.1 checked for it. Offers the base topic Zigbee2MQTT was
/// seen under, else the connection settings.
class _NoZ2m extends ConsumerWidget {
  const _NoZ2m({required this.args, required this.otherBases});

  final DiscoveryArgs args;
  final List<String> otherBases;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final found = otherBases.isEmpty ? null : otherBases.first;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          key: const Key('devices-no-z2m'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (found == null) ...[
              Text(l10n.setupErrNotZ2mTitle,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
            ],
            Text(
              found == null
                  ? l10n.guidedNoZ2mBody
                  : l10n.devicesOtherBaseBody(found, args.base),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (found != null)
              FilledButton(
                key: const Key('devices-use-base'),
                onPressed: () => ref
                    .read(connectionRepoProvider)
                    .setBaseTopic(args.connectionId, found),
                child: Text(l10n.devicesUseBase(found)),
              )
            else
              FilledButton(
                key: const Key('devices-edit-connection'),
                onPressed: () =>
                    context.push('/connections/${args.connectionId}/edit'),
                child: Text(l10n.devicesChangeConnection),
              ),
            GetHelpLink(
                onPressed: () => context.push(Routes.getHelpFrom(
                    HelpFrom.deviceListMissing.name,
                    home: args.connectionId))),
          ],
        ),
      ),
    );
  }
}

class _AvailabilityNote extends StatelessWidget {
  const _AvailabilityNote({required this.onHelp});

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline,
            size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.devicesAvailabilityOff,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              TextButton(
                style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 40),
                    alignment: AlignmentDirectional.centerStart),
                onPressed: onHelp,
                child: Text(l10n.devicesAvailabilityHow),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
