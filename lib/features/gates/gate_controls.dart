/// A gate on the dashboard and on its page (docs/design/gate-press.md §3.4):
/// a device marked as a gate draws as a gate, never as a plain switch, and
/// presses through the hub's Engine (gate_press_client.dart). One function
/// wires both, so the page can't press any other way than the tile.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import 'gate.dart';
import 'gate_live.dart';
import 'gate_shortcuts.dart' show gateAppOnly;
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile_view.dart';
import 'gates_providers.dart';

/// What a gate's tile and page draw, and how they press. [onPress] and
/// [onHoldPress] are null until the Home's press client is up. [oneTap] is
/// this phone's "Press with one tap" for the gate, null where it doesn't
/// apply (anything but a step-by-step gate with no sensor,
/// docs/design/gate-one-tap.md): the gate's page shows its switch only
/// when it isn't null. [run] is the accepted press while it shows Pressed
/// and [pressSeconds] how long the relay holds it, null for a controller:
/// the line on the button (gate-polish.md §2).
typedef GateControls = ({
  GateEntry entry,
  GateTileView view,
  GateEngine engine,
  GateSensorState? sensor,
  VoidCallback? onPress,
  VoidCallback? onHoldPress,
  bool? oneTap,
  GatePressRun? run,
  num? pressSeconds,
});

/// The light tap a gate's press gives when the hub says the relay clicked
/// (gate-polish.md §2): once, from the press that was touched, never from
/// a redraw, so a page over the dashboard's tile can't give two.
void gateClicked(GatePressResult? result) {
  if (result == GatePressResult.pressed ||
      result == GatePressResult.pressedHold) {
    unawaited(HapticFeedback.lightImpact());
  }
}

/// [GateControls] for device [ieee] of Home [connectionId], watched from a
/// build; null when it isn't a gate (no ieee, not in the Home's gates, or
/// unmarked). That check comes first: a plain device watches nothing of
/// the gate press.
GateControls? gateControls(WidgetRef ref, String connectionId, String? ieee) {
  final gates = homeGatesNow(ref, connectionId);
  final entry = gates.gateOf(ieee);
  if (entry == null) return null;
  final openUnconfirmed = gateOpenUnconfirmed(
    ref.watch(gatesOpenUnconfirmedProvider(connectionId)),
    entry,
  );
  final live = gateTileLive(ref, connectionId, entry);
  final gate = entry.gate;
  final bool? oneTap =
      entry.status == GateStatus.active &&
          gate != null &&
          gateAppOnly(gate) &&
          !openUnconfirmed
      ? ref
            .watch(gatesOneTapProvider(connectionId))
            .contains(normalizeIeee(entry.ieee))
      : null;
  final press = live.press;
  final analytics = ref.read(analyticsProvider);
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
      oneTap: oneTap ?? false,
    ),
    engine: live.engine,
    sensor: live.sensor,
    onPress: press == null
        ? null
        : () => unawaited(() async {
            gateClicked(await press(hold: false));
          }()),
    // The hold's press, and the one-tap button's (gate_tile.dart): the
    // same `hold: true` on the wire. Counted only where the switch
    // applies, once the hub took the press; never the gate or the Home.
    onHoldPress: press == null
        ? null
        : () => unawaited(() async {
            final result = await press(hold: true);
            gateClicked(result);
            if (oneTap != null && result == GatePressResult.pressedHold) {
              analytics.track(GateAppPress(oneTap: oneTap));
            }
          }()),
    oneTap: oneTap,
    run: live.run,
    pressSeconds: gate == null || gate.kind == GateKind.trigger
        ? null
        : gate.pressSeconds,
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
