/// A gate's own page (canvas board 5, ziggate-history.md §1), the family's
/// page: the gate's state and its one action as on its tile, Gate alerts
/// and History. A tap on the gate tile's header opens it. The gear opens a
/// small sheet: why the gate can't be reached (with Turn on / Update when
/// that helps), Gate setup and Door sensor.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../core/theme/signal_colors.dart';
import '../../core/theme/tokens.dart' show SignalRadii;
import '../../l10n/app_localizations.dart';
import '../devices/device_tiles.dart' show isIeeeName;
import '../devices/devices_providers.dart'
    show batteryLowProvider, batteryWatchProvider, homeBaseTopicProvider;
import '../devices/screens/device_page.dart';
import '../discovery/providers/discovery_provider.dart';
import '../discovery/models/z2m_device.dart';
import '../kiosk/kiosk.dart';
import '../panels/widgets/panel_reliability_frame.dart' show formatValueAge;
import '../people/people_account.dart' show peopleSessionProvider;
import '../people/people_gate_row.dart';
import '../people/people_hub.dart' show peopleBrokerOpenProvider, peopleOnProvider;
import '../people/people_on_screen.dart';
import '../panels/screens/add_tile_screen.dart' show showAddDeviceSheet;
import '../../remote/founder.dart'
    show
        FounderStore,
        founderNowProvider,
        founderRefreshProvider,
        founderStatusFor;
import '../../remote/remote_home.dart' show remoteHomeStoreProvider;
import '../../remote/remote_setup.dart' show atHomeProvider;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'gate.dart';
import 'gate_controls.dart';
import 'gate_history.dart' show gateOpensToday, gateRowPreview;
import 'gate_history_screen.dart' show gateTimeText;
import 'gate_page_rows.dart';
import 'gate_phones.dart';
import 'gate_setup_entry.dart';
import 'gate_setup_screen.dart' show GateSetupStart;
import 'gate_store.dart' show gateOpenUnconfirmed, gatesOneTap, setGateOneTap;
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
  // "Last seen 3 h ago" moves on by itself.
  late final Timer _tick;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(_askPeopleAgain());
  }

  /// An installer may have set the hub up since the relay was last asked:
  /// a kept status that says "no People", over an hour old, is asked for
  /// again, once (docs/design/people-prepared-hubs.md). Under an hour it
  /// stands; over a day the status is asked for anyway. A store that can't
  /// be read changes nothing.
  Future<void> _askPeopleAgain() async {
    final id = widget.connectionId;
    final store = ref.read(remoteHomeStoreProvider);
    final refresh = ref.read(founderRefreshProvider);
    final now = ref.read(founderNowProvider)();
    try {
      final kept = await store.readFounder(id);
      if (kept == null || kept.people || kept.deleted) return;
      final age = now.difference(kept.fetchedAt);
      if (age < const Duration(hours: 1) || age >= founderStatusFor) return;
      await refresh(id);
    } catch (_) {}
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
    final controls = gateControls(ref, widget.connectionId, widget.ieee);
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
    // The name the dashboard shows: its tile's, else the hub's copy unless
    // that is only the relay's address, else Zigbee2MQTT's (a relay never
    // named there reads "Smart switch 2f80").
    final device = _device(entry.ieee);
    final hubName = gate?.name;
    final named = hubName != null && !isIeeeName(hubName);
    final tiles = ref.watch(
      deviceTilesProvider((
        connectionId: widget.connectionId,
        ieee: widget.ieee,
      )),
    );
    // While the tiles load, no title rather than one that changes.
    final title = tiles.isLoading && !tiles.hasValue
        ? ''
        : tiles.valueOrNull?.firstOrNull?.$1.name ??
              (named ? hubName : null) ??
              device?.displayName ??
              hubName ??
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

    // The door sensor's last battery reading was low: its row goes first
    // (gate-polish.md §3), and opens its device page by the address the
    // flag is stored under, so that page marks the same flag seen.
    final lowSensor = _lowSensor(gate?.sensor);

    final rows = <Widget>[
      if (lowSensor != null)
        GateBatteryRow(
          key: const Key('gate-sensor-battery'),
          onTap: () => context.push(
            Routes.homeDevice(widget.connectionId, lowSensor),
          ),
        ),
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
      // This phone's choice, at home and away: a step-by-step gate with no
      // sensor only (docs/design/gate-one-tap.md).
      if (controls.oneTap case final oneTap?)
        SwitchListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 14),
          title: Text(context.l10n.gateOneTap),
          value: oneTap,
          onChanged: (on) => unawaited(_setOneTap(entry.ieee, on)),
        ),
      // People's one way in, right above History (people-navigation.md).
      if (ref.watch(peopleGateRowProvider(widget.connectionId)))
        _Row(
          key: const Key('gate-people'),
          icon: Icons.group_outlined,
          title: l10n.peopleTitle,
          onTap: () => unawaited(_openPeople()),
        ),
    ];
    // People on, and the broker lets anyone in again (checked once a day).
    final brokerOpen =
        ref.watch(peopleBrokerOpenProvider(widget.connectionId)).valueOrNull ??
        false;
    // Straight to the broker at home (not the relay, nor the home's remote
    // address): only there can the broker-login guide run. Watched, as a
    // cold read of it can say false at home.
    final brokerAtHome =
        brokerOpen && ref.watch(atHomeProvider(widget.connectionId));
    final cause = controls.view.cause;
    // Presses work, but the Engine keeps no gate log: History is hidden and
    // the gear says the hub needs an update (in Automations, as before).
    final logMissing = history.kind == GateHistoryKind.updateEngine;
    final sensor = settable?.sensor;
    // Watched here, for the gear's Door sensor.
    final sensorName = sensor == null ? null : _sensorName(sensor);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          // Also for Add to a dashboard alone, whenever the device is known.
          if (settable != null || cause != null || logMissing || device != null)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.gatePageSettings,
              onPressed: () => _openGear(
                entry,
                settable,
                cause,
                sensorName,
                logMissing: logMissing,
                device: device,
              ),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          // A pull asks the relay about the Home at once: People shows up
          // right after an installer set the hub up.
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(founderRefreshProvider)(widget.connectionId),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                // Why it can't be reached, said on the page (never the tile);
                // what to do about it is behind the gear.
                _Hero(
                  controls: controls,
                  status: cause != null
                      ? gateCauseText(cause, l10n)
                      : _status(controls),
                ),
                if (brokerOpen) ...[
                  const SizedBox(height: 12),
                  _Card(
                    children: [
                      ListTile(
                        key: const Key('gate-people-broker-open'),
                        leading: Icon(
                          Icons.warning_amber_rounded,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: Text(l10n.peopleBrokerWarning),
                        onTap: () => _openBrokerGuide(brokerAtHome),
                      ),
                    ],
                  ),
                ],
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
                // An Engine without the log: no row (why is behind the gear).
                if (history.kind == GateHistoryKind.history) ...[
                  const SizedBox(height: 12),
                  GateHistoryCard(
                    history,
                    today: _opensToday(entry.ieee, hasSensor: gate?.sensor != null),
                    now: ref.watch(gateNowProvider)(),
                    onOpen: () => context.push(
                      Routes.homeGateHistory(widget.connectionId, entry.ieee),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Last seen 3 h ago" under the chip: only while the sensor is silent
  /// (the chip says Unknown), the Engine is ready, and this app heard the
  /// sensor report live in this session (a kept or saved value says
  /// nothing of when).
  String? _status(GateControls controls) {
    final sensor = controls.sensor;
    final heard = sensor?.heardAt;
    if (controls.engine != GateEngine.ready ||
        controls.entry.gate?.sensor == null ||
        sensor == null ||
        !sensor.silent ||
        heard == null ||
        controls.view.action == GateAction.none) {
      return null;
    }
    final now = ref.watch(gateNowProvider)();
    return context.l10n.gateLastSeen(formatValueAge(context, heard, now));
  }

  /// People's address. Back from People, or from its steps, lands here, and
  /// what they may have changed is read again. (When the address gives way
  /// to Remote control, the push never returns; Remote control refreshes
  /// what it changes itself.)
  Future<void> _openPeople() async {
    await context.push(Routes.homePeople(widget.connectionId));
    if (!mounted) return;
    ref.invalidate(peopleOnProvider(widget.connectionId));
    ref.invalidate(peopleSessionProvider);
    ref.invalidate(peopleBrokerOpenProvider(widget.connectionId));
  }

  /// The broker warning's tap: at home the broker-login guide alone
  /// (People stays as it is); away, why it can't run here.
  void _openBrokerGuide(bool atHome) {
    if (!atHome) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.remoteNotAtHome)));
      return;
    }
    unawaited(
      Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PeopleOnScreen(
            connectionId: widget.connectionId,
            brokerOnly: true,
          ),
        ),
      ),
    );
  }

  /// The gear: why the gate can't be reached, and what fixes it; then Gate
  /// setup and Door sensor on a relay.
  /// - Hub is off / Hub needs setting up: Turn on / Set up, the setup's own
  ///   install (its blockers screen only) on a relay; Automations on a
  ///   controller, which has no setup.
  /// - Hub needs an update, or an Engine that presses but keeps no gate log
  ///   ([logMissing]): Update, always in Automations.
  /// - Gate settings missing on the hub: Gate setup is right under it.
  /// Automations is never offered in a kiosk.
  Future<void> _openGear(
    GateEntry entry,
    Gate? settable,
    GateCause? cause,
    String? sensorName, {
    required bool logMissing,
    Z2mDevice? device,
  }) async {
    final l10n = context.l10n;
    final sensor = settable?.sensor;
    const toAutomations = #automations;
    const toButtons = #buttons;
    const toDashboard = #dashboard;
    final automations = !ref.read(kioskProvider).on;
    final shown = cause ?? (logMissing ? GateCause.hubOutdated : null);
    final Object? fix = switch (shown) {
      null || GateCause.settingsMissing => null,
      GateCause.hubOutdated => automations ? toAutomations : null,
      GateCause.hubOff || GateCause.hubNotSetUp =>
        settable != null
            ? GateSetupStart.hub
            : (automations ? toAutomations : null),
    };
    final choice = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      // Scrolls: why, three setup rows and Add to a dashboard may not fit a
      // short screen or a large text size.
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shown != null)
                _CauseRow(
                  shown,
                  onFix: fix == null ? null : () => Navigator.pop(ctx, fix),
                ),
              if (settable != null) ...[
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: Text(l10n.gatePageSetup),
                  onTap: () => Navigator.pop(ctx, GateSetupStart.input),
                ),
                ListTile(
                  leading: const Icon(Icons.sensor_door_outlined),
                  title: Text(l10n.gateSetupSensorTitle),
                  subtitle: sensor == null
                      ? Text(l10n.gateChipNoSensor)
                      : sensorName == null
                      ? null
                      : Text(sensorName),
                  onTap: () => Navigator.pop(ctx, GateSetupStart.sensor),
                ),
                // B1: Zigbee buttons, a backup to the phone.
                ListTile(
                  leading: const Icon(Icons.radio_button_checked),
                  title: Text(l10n.gateButtonsTitle),
                  subtitle: Text(
                    (settable.buttons ?? const []).isEmpty
                        ? l10n.gateButtonsNone
                        : l10n.gateButtonsCount(
                            (settable.buttons ?? const []).length,
                          ),
                  ),
                  onTap: () => Navigator.pop(ctx, toButtons),
                ),
              ],
              // The Devices tab's long-press row, for the gate's relay
              // (people-invite-simple.md A5).
              if (device != null)
                ListTile(
                  leading: const Icon(Icons.add),
                  title: Text(l10n.deviceAddToDashboard),
                  onTap: () => Navigator.pop(ctx, toDashboard),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (choice == toDashboard && device != null) {
      await showAddDeviceSheet(
        context,
        connectionId: widget.connectionId,
        device: device,
      );
      return;
    }
    if (choice == toAutomations) {
      // Automations is a tab of the home's shell; this page is outside it.
      context.go(Routes.homeAutomations(widget.connectionId));
      return;
    }
    if (choice == toButtons && settable != null) {
      await openGateButtons(
        container: ProviderScope.containerOf(context, listen: false),
        navigator: Navigator.of(context, rootNavigator: true),
        messenger: ScaffoldMessenger.of(context),
        notSent: context.l10n.controlNotSent,
        connectionId: widget.connectionId,
        gate: settable,
      );
      return;
    }
    if (choice is! GateSetupStart || settable == null) return;
    await _openSetup(entry, settable, choice);
  }

  /// How many times the gate opened today (gate-polish.md §4); null when
  /// the log can't show all of today. The minute timer moves it past
  /// midnight.
  int? _opensToday(String ieee, {required bool hasSensor}) {
    final log = ref.watch(gateLogProvider(widget.connectionId)).valueOrNull;
    if (log == null) return null;
    return gateOpensToday(
      log,
      ieee,
      hasSensor: hasSensor,
      now: ref.watch(gateNowProvider)(),
    );
  }

  /// The door sensor's Zigbee2MQTT name, from the Home's device list.
  String? _sensorName(GateSensor sensor) => _device(sensor.ieee)?.friendlyName;

  /// [sensor]'s address as its battery flag stores it while its last
  /// reading was low, else null. The page keeps the battery watch on itself
  /// too: opened from a gate notice, no home shell is under it.
  String? _lowSensor(GateSensor? sensor) {
    final base = ref.watch(homeBaseTopicProvider(widget.connectionId));
    if (base != null) {
      ref.watch(
        batteryWatchProvider((connectionId: widget.connectionId, base: base)),
      );
    }
    if (sensor == null) return null;
    final low = ref.watch(batteryLowProvider(widget.connectionId)).valueOrNull;
    final ieee = normalizeIeee(sensor.ieee);
    return low?.where((i) => normalizeIeee(i) == ieee).firstOrNull;
  }

  /// "Press with one tap" for gate [ieee] on this phone.
  Future<void> _setOneTap(String ieee, bool on) async {
    // Read before the write: the page may close while it waits, and the
    // tile on the dashboard still has to hear of it.
    final container = ProviderScope.containerOf(context, listen: false);
    final analytics = ref.read(analyticsProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    // A second tap before the redraw changes nothing and counts nothing.
    if (gatesOneTap(prefs, widget.connectionId).contains(normalizeIeee(ieee)) ==
        on) {
      return;
    }
    await setGateOneTap(prefs, widget.connectionId, ieee, on: on);
    container.invalidate(gatesOneTapProvider(widget.connectionId));
    analytics.track(GateOneTapChanged(on: on));
  }

  /// The Home's device [ieee], from its Zigbee2MQTT device list.
  Z2mDevice? _device(String ieee) {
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
          (d) => d.ieeeAddress != null && normalizeIeee(d.ieeeAddress!) == ieee,
        )
        .firstOrNull;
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
        // Its own node, so a press's outcome is read alone, once, when it
        // comes (gate-polish.md §2); otherwise it merges into the card.
        Center(
          child: Semantics(
            container: true,
            liveRegion: view.outcome,
            child: GateChipLabel(view.chip, large: true),
          ),
        ),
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
          // Keyed: the "Last seen" line above and the warning below come and
          // go with the sensor, and an unkeyed button between them would be
          // built anew, its screen-reader node with it (gate-polish.md §2).
          GateActionButton(
            key: const Key('gate-page-press'),
            view: view,
            onPress: controls.onPress,
            onHoldPress: controls.onHoldPress,
            run: controls.run,
            pressSeconds: controls.pressSeconds,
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

/// A row that opens something: its title and a chevron, with an [icon]
/// before the title when given.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, required this.onTap, this.icon});

  final String title;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 60,
    contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 10),
    leading: icon == null ? null : Icon(icon),
    title: Text(title),
    trailing: Icon(
      Icons.chevron_right,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    onTap: onTap,
  );
}

/// The door sensor's battery is low: "Door sensor", the chip "Battery low"
/// and a chevron; a tap opens the sensor's page. Public for its fit test.
@visibleForTesting
class GateBatteryRow extends StatelessWidget {
  const GateBatteryRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 10),
      leading: Icon(Icons.battery_alert, color: roles.onAttention),
      title: _TitleAndChip(
        title: Text(l10n.gateSetupSensorTitle),
        chip: _RowChip(
          l10n.deviceBatteryLow,
          fill: roles.attention,
          ink: roles.onAttention,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

/// A row's title with its chip at the end of the same line, or under the
/// title when the two don't fit side by side (a long word, large text), so
/// no word is ever broken.
class _TitleAndChip extends StatelessWidget {
  const _TitleAndChip({required this.title, required this.chip});

  final Widget title;
  final Widget chip;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [title, chip],
  );
}

/// A row's short chip ("Battery low", "5 today"), drawn as the gate's
/// state chip is.
class _RowChip extends StatelessWidget {
  const _RowChip(this.text, {super.key, required this.fill, this.ink});

  final String text;
  final Color fill;
  final Color? ink;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fill,
      borderRadius: const BorderRadius.all(Radius.circular(SignalRadii.chip)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ink),
      ),
    ),
  );
}

/// Gate alerts: the switch, or "Set up alerts" when this phone has no
/// Alerts on the Home yet.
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

/// History with its newest row, and "5 today" when it is sure (§4 of
/// gate-polish.md). Public for its fit test.
@visibleForTesting
class GateHistoryCard extends StatelessWidget {
  const GateHistoryCard(
    this.row, {
    super.key,
    required this.now,
    required this.onOpen,
    this.today,
  });

  final GateHistoryRow row;
  final DateTime now;
  final VoidCallback onOpen;

  /// "5 today" on the title's line, when above 0.
  final int? today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final title = Text(
      l10n.historyTitle,
      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );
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
            child: const Icon(Icons.history),
          ),
          title: switch (today) {
            final n? when n > 0 => _TitleAndChip(
              title: title,
              chip: _RowChip(
                l10n.gateHistoryToday(n),
                key: const Key('gate-history-today'),
                fill: roles.raised,
              ),
            ),
            _ => title,
          },
          subtitle: row.newest == null
              ? null
              : Text(
                  gateRowPreview(
                    row.newest!,
                    l10n,
                    now,
                    time: (t) => gateTimeText(context, t),
                  ),
                ),
          trailing: Icon(
            Icons.chevron_right,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onTap: onOpen,
        ),
      ],
    );
  }
}

/// Why the gate can't be reached, in a few words: "Hub is off", "Hub needs
/// an update", "Hub needs setting up", "Gate settings missing on the hub".
String gateCauseText(GateCause cause, AppLocalizations l10n) => switch (cause) {
  GateCause.hubOff => l10n.gateCauseHubOff,
  GateCause.hubOutdated => l10n.gateCauseHubOutdated,
  GateCause.hubNotSetUp => l10n.gateCauseHubNotSetUp,
  GateCause.settingsMissing => l10n.gateCauseSettingsMissing,
};

/// Why the gate can't be reached, on the gear's sheet, with Turn on, Set
/// up or Update when [onFix] is given.
class _CauseRow extends StatelessWidget {
  const _CauseRow(this.cause, {this.onFix});

  final GateCause cause;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    return ListTile(
      leading: Icon(Icons.error_outline, color: roles.onAttention),
      title: Text(gateCauseText(cause, l10n)),
      trailing: onFix == null
          ? null
          : OutlinedButton(
              onPressed: onFix,
              child: Text(switch (cause) {
                GateCause.hubOutdated => l10n.gateEngineUpdate,
                GateCause.hubNotSetUp => l10n.gatePairSetUp,
                _ => l10n.gateEngineTurnOn,
              }),
            ),
    );
  }
}
