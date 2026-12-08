import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../../core/router/routes.dart';
import '../../../data/repositories/connection_repo.dart'
    show connectionsStreamProvider;
import '../../../data/repositories/dashboard_repo.dart';
import '../../discovery/models/z2m_device.dart';
import '../../gates/gate_setup_entry.dart' show GateSetupOpener, openGateSetup;
import '../../panels/screens/add_tile_screen.dart' show showAddDeviceSheet;
import '../device_registry.dart' show linkedIeeesProvider;
import '../devices_providers.dart' show homeBaseTopicProvider;
import '../widgets/pair_add_to_dashboard.dart';
import '../widgets/pairing_look.dart';
// Only the widget: on the gate branch the IEEE helpers live elsewhere.
import 'pairing_sheet.dart' show PairingSheet;

/// Opens the add-tile sheet for [device] ([showAddDeviceSheet]); true when
/// a tile was added.
typedef AddDeviceSheetOpener =
    Future<bool> Function(
      BuildContext context, {
      required String connectionId,
      String? dashboardId,
      required Z2mDevice device,
    });

/// An IEEE address as a key: Zigbee2MQTT may send it in either case.
String _key(String ieee) => ieee.toLowerCase();

/// Routers with a pairing screen open or on its way: a double tap on Add
/// device pushes one.
final _pairingOpen = Expando<bool>();

/// Opens Add device for [connectionId]; Add to dashboard adds to
/// [dashboardId]. A second tap before it closes does nothing.
Future<void> openPairingScreen(
  BuildContext context,
  String connectionId, {
  String? dashboardId,
}) async {
  final router = GoRouter.of(context);
  if (_pairingOpen[router] ?? false) return;
  _pairingOpen[router] = true;
  try {
    await router.push(Routes.homePair(connectionId, dashboardId: dashboardId));
  } finally {
    _pairingOpen[router] = null;
  }
}

/// Add device as a full screen (3.9, add-menu-device-pages.md §3): the
/// pairing, with Add to dashboard on each device that is Ready. Opened
/// from ⊕ Add device and the Devices tab; leaving it closes pairing.
class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({
    super.key,
    required this.connectionId,
    this.dashboardId,
    this.openAddSheet = showAddDeviceSheet,
    this.openSetup = openGateSetup,
  });

  final String connectionId;

  /// Where Add to dashboard adds: the dashboard on screen when ⊕ was
  /// tapped, or the last one from the Devices tab. None, or one deleted
  /// since: the sheet's own choice (it makes one when the home has none).
  final String? dashboardId;
  final AddDeviceSheetOpener openAddSheet;

  /// The Gate chip's Set up: the gate setup, as from a gate tile.
  final GateSetupOpener openSetup;

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  /// The home's base topic, kept for the session. Null until it is known: a
  /// home made a moment ago is still loading, and pairing on the wrong topic
  /// would never open the network.
  String? _base;

  // Its push may never complete (left with go): the guard ends here too.
  GoRouter? _router;

  // Kept for dispose, where ref can't be read.
  late final Analytics _analytics;

  /// Devices given a tile here by Add to dashboard, by IEEE. A gate's Set
  /// up makes its tile itself (prepareGateRelay): not counted, so the
  /// `pair` event's added stays what PRIVACY.md says, Add to dashboard
  /// used.
  final _added = <String>{};
  var _adding = false;

  // What the session showed, for the `pair` event.
  var _ready = false;
  var _failed = false;
  var _ended = false;

  @override
  void initState() {
    super.initState();
    _analytics = ref.read(analyticsProvider);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _router = GoRouter.maybeOf(context);
  }

  /// Stop, the back arrow and the system Back: back where it was opened,
  /// or, opened by a link with nothing under it, the Home's dashboards.
  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.homeDashboards(widget.connectionId));
    }
  }

  @override
  void dispose() {
    final router = _router;
    if (router != null) _pairingOpen[router] = null;
    // Once per screen: a device Ready wins, then a failure, then the time
    // running out; else it was left early.
    final outcome = _ready
        ? PairOutcome.joined
        : _failed
        ? PairOutcome.failed
        : _ended
        ? PairOutcome.nothing
        : PairOutcome.stopped;
    _analytics.track(PairEvent(outcome: outcome, added: _added.isNotEmpty));
    super.dispose();
  }

  /// From the pairing, after its frame: kept, never rebuilt from.
  void _progress(PairingProgress p) {
    _ready |= p.ready;
    _failed |= p.failed;
    _ended |= p.ended;
  }

  Future<void> _add(Z2mDevice device) async {
    if (_adding) return;
    _adding = true;
    try {
      // A dashboard deleted since would make the sheet create a new one.
      final dashboards = await ref.read(
        dashboardsForConnectionProvider(widget.connectionId).future,
      );
      if (!mounted) return;
      final target = widget.dashboardId;
      final added = await widget.openAddSheet(
        context,
        connectionId: widget.connectionId,
        dashboardId: dashboards.any((d) => d.id == target) ? target : null,
        device: device,
      );
      final ieee = device.ieeeAddress;
      if (added && ieee != null && mounted) {
        setState(() => _added.add(_key(ieee)));
      }
    } finally {
      _adding = false;
    }
  }

  /// The base topic once the home and its dashboards have loaded; the usual
  /// one for a home that has none.
  String? _watchBase() {
    final base = ref.watch(homeBaseTopicProvider(widget.connectionId));
    if (base != null) return base;
    final homes = ref.watch(connectionsStreamProvider);
    final dashboards = ref.watch(
      dashboardsForConnectionProvider(widget.connectionId),
    );
    final loaded =
        (homes.hasValue || homes.hasError) &&
        (dashboards.hasValue || dashboards.hasError);
    return loaded ? 'zigbee2mqtt' : null;
  }

  @override
  Widget build(BuildContext context) {
    final base = _base ??= _watchBase();
    final linked = {
      for (final ieee
          in ref.watch(linkedIeeesProvider(widget.connectionId)).valueOrNull ??
              const <String>{})
        _key(ieee),
    };
    // Android's Back too: as Stop, never a bare pop (opened by a link,
    // there is nothing under it to pop to).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _close),
          title: Text(context.l10n.devicesAddButton),
        ),
        body: base == null
            ? const SizedBox.shrink()
            : SingleChildScrollView(
                child: PairingSheet(
                  connectionId: widget.connectionId,
                  base: base,
                  onProgress: _progress,
                  onClose: _close,
                  openSetup: widget.openSetup,
                  readyAction: (context, device) {
                    final ieee = device?.ieeeAddress;
                    final key = ieee == null ? null : _key(ieee);
                    return pairAddToDashboard(
                      added: _added.contains(key),
                      onDashboard: linked.contains(key),
                      // Without exposes there is no tile to make.
                      onAdd: device != null && device.rawExposes.isNotEmpty
                          ? () => _add(device)
                          : null,
                    );
                  },
                ),
              ),
      ),
    );
  }
}
