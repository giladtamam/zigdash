/// A gate on the dashboard and on its page (docs/design/gate-press.md §3.4):
/// a device marked as a gate draws as a gate, never as a plain switch, and
/// presses through the hub's Engine (gate_press_client.dart). One function
/// wires both, so the page can't press any other way than the tile.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/routes.dart';
import '../kiosk/kiosk.dart';
import 'gate.dart';
import 'gate_live.dart';
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile_view.dart';
import 'gates_providers.dart';

/// What a gate's tile and page draw, and how they press. [onPress] and
/// [onHoldPress] are null until the Home's press client is up.
typedef GateControls = ({
  GateEntry entry,
  GateTileView view,
  GateEngine engine,
  GateSensorState? sensor,
  VoidCallback? onPress,
  VoidCallback? onHoldPress,
  VoidCallback? onTurnOnEngine,
});

/// [GateControls] for device [ieee] of Home [connectionId], watched from a
/// build; null when it isn't a gate (no ieee, not in the Home's gates, or
/// unmarked). That check comes first: a plain device watches nothing of
/// the gate press. [navigate] opens the Automations tab for "Turn on the
/// Engine" (outside a kiosk): a push from a dashboard tile, a go from a
/// page outside the home's shell.
GateControls? gateControls(
  WidgetRef ref,
  String connectionId,
  String? ieee, {
  required void Function(String location) navigate,
}) {
  final gates = homeGatesNow(ref, connectionId);
  final entry = gates.gateOf(ieee);
  if (entry == null) return null;
  final kiosk = ref.watch(kioskProvider).on;
  final openUnconfirmed = gateOpenUnconfirmed(
    ref.watch(gatesOpenUnconfirmedProvider(connectionId)),
    entry,
  );
  final live = gateTileLive(ref, connectionId, entry);
  return (
    entry: entry,
    view: gateTileView(
      entry,
      engine: live.engine,
      missingOnHub: gates.missingOnHub.contains(entry.ieee),
      atHomeOnly:
          live.engine == GateEngine.cantReach &&
          ref.watch(gateAtHomeOnlyProvider(connectionId)),
      sensorValue: live.sensor?.value,
      sensorFresh: !(live.sensor?.silent ?? false),
      last: live.last,
      openUnconfirmed: openUnconfirmed,
    ),
    engine: live.engine,
    sensor: live.sensor,
    onPress: live.press == null ? null : () => live.press!(hold: false),
    onHoldPress: live.press == null ? null : () => live.press!(hold: true),
    // The Engine's setup lives on the Automations tab, outside a kiosk.
    onTurnOnEngine: kiosk
        ? null
        : () => navigate(Routes.homeAutomations(connectionId)),
  );
}

/// The word a gate shows in a device list (the Devices tab, its device
/// page): only what its sensor says ([gateSensorChip], the tile's own rule),
/// never the Engine's or the connection's state, so a healthy relay never
/// reads as a dead one. Watches the gate list and its sensor only: no press
/// client, no press. A gate copy this app can't read says "Update ZigDash",
/// as its tile does. Null when [ieee] isn't a gate; the list then shows the
/// relay's own health line.
GateChip? gateListWord(WidgetRef ref, String connectionId, String? ieee) {
  final entry = homeGatesNow(ref, connectionId).gateOf(ieee);
  if (entry == null) return null;
  final gate = entry.gate;
  if (entry.status != GateStatus.active || gate == null) {
    return GateChip.updateApp;
  }
  final sensor = gate.sensor;
  final state = sensor == null
      ? null
      : ref
            .watch(
              gateSensorProvider((
                connectionId: connectionId,
                ieee: sensor.ieee,
                property: sensor.property,
              )),
            )
            .valueOrNull;
  return gateSensorChip(
    gate,
    sensorValue: state?.value,
    sensorFresh: !(state?.silent ?? false),
  );
}
