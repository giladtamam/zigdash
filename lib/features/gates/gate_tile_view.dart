/// What a gate tile shows (docs/design/gate-press.md §3.4): a one-word chip,
/// one action, and at most one warning line. Decided here from the gate, its
/// sensor, the Engine and the last press, so the tile itself only draws.
library;

import 'gate.dart';

/// The tile's chip.
enum GateChip {
  closed,
  open,
  opening,

  /// Just pressed after a hold: it may be opening, stopping or closing.
  pressed,
  noSensor,
  sensorSilent,
  notPressed,
  cantReach,
  notResponding,
  tooLate,
  pressedElsewhere,
  engineOff,
  engineStopped,
  updateEngine,
  updateApp,
  missingOnHub,

  /// Waiting to hear the Engine live before anything is pressed (§4).
  checking,

  /// Out of reach, and this phone can't reach the home from away (no
  /// remote login, no remote address): nothing to press until it's back.
  atHomeOnly,
}

/// The tile's one action.
enum GateAction {
  /// One tap sends a hub press expecting closed.
  tap,

  /// A 1 s hold sends a press that may stop or close the gate.
  hold,

  /// Just pressed: nothing to do for the 3 s gap.
  pressed,

  /// A press on its way, waiting for the hub's answer: "Pressing…".
  pressing,

  /// The press didn't arrive or wasn't answered: tap again (a checked press).
  tryAgain,

  /// The Engine is turned off on the hub.
  turnOnEngine,

  /// Nothing can be pressed from here.
  none,
}

/// The line under a hold button.
enum GateWarning { mayClose, opensStopsCloses, maybeOpen }

/// The Engine as the gate press needs it (gate-press.md §4, capability).
enum GateEngine {
  /// Says it handles gates and was heard live within 90 s.
  ready,
  off,
  stopped,

  /// Heard live without gate support.
  outdated,

  /// Waiting for the Engine's first word on this connection.
  checking,

  /// Silent for over 90 s: its report is old and no pong came.
  notResponding,

  /// The connection is lost, or away and the hub isn't on the relay.
  cantReach,
}

/// The last press's outcome, shown until the next one (or until it is old).
enum GatePressResult {
  none,

  /// A one-tap press (expecting closed) accepted within the last 3 s.
  pressed,

  /// A hold press accepted within the last 3 s: it may stop or close.
  pressedHold,

  /// The hub saw the gate open, or its sensor silent: nothing moved.
  maybeOpen,
  late,
  unreachable,
  noAnswer,
  pressedElsewhere,

  /// Sent, waiting for the hub's answer.
  sending,

  /// The hub's Engine stopped itself: presses are refused until it runs.
  engineStopped,

  /// The hub doesn't have this gate as the phone has it (or refused the
  /// press for a reason this app doesn't know): retrying won't help.
  missingOnHub,
}

class GateTileView {
  const GateTileView(this.chip, this.action, [this.warning]);

  final GateChip chip;
  final GateAction action;
  final GateWarning? warning;

  @override
  bool operator ==(Object other) =>
      other is GateTileView &&
      other.chip == chip &&
      other.action == action &&
      other.warning == warning;

  @override
  int get hashCode => Object.hash(chip, action, warning);

  @override
  String toString() => 'GateTileView($chip, $action, $warning)';
}

/// The tile for [entry]. [sensorValue] is the sensor's last reported value
/// for its property (null: none yet), [sensorFresh] false when the phone
/// knows the sensor is silent (no default: only the caller knows; the hub
/// checks freshness itself on every one-tap press). Never returns a
/// plain switch: a gate whose presses are off still draws as a gate, with
/// nothing to press. A removed entry is never passed here (the caller draws
/// a plain switch for it); an unreadable or newer one shows "Update ZigDash".
/// [atHomeOnly]: this phone reaches the home only there ([gateAtHomeOnly]),
/// so out of reach says "At home only".
GateTileView gateTileView(
  GateEntry entry, {
  required GateEngine engine,
  bool missingOnHub = false,
  bool atHomeOnly = false,
  Object? sensorValue,
  required bool sensorFresh,
  GatePressResult last = GatePressResult.none,
  bool openUnconfirmed = false,
}) {
  final gate = entry.gate;
  if (entry.status != GateStatus.active || gate == null) {
    return const GateTileView(GateChip.updateApp, GateAction.none);
  }
  if (missingOnHub) {
    return const GateTileView(GateChip.missingOnHub, GateAction.none);
  }
  switch (engine) {
    case GateEngine.off:
      return const GateTileView(GateChip.engineOff, GateAction.turnOnEngine);
    case GateEngine.stopped:
      return const GateTileView(GateChip.engineStopped, GateAction.none);
    case GateEngine.outdated:
      return const GateTileView(GateChip.updateEngine, GateAction.none);
    case GateEngine.checking:
      return const GateTileView(GateChip.checking, GateAction.none);
    case GateEngine.notResponding:
      return const GateTileView(GateChip.notResponding, GateAction.none);
    case GateEngine.cantReach:
      return GateTileView(
        atHomeOnly ? GateChip.atHomeOnly : GateChip.cantReach,
        GateAction.none,
      );
    case GateEngine.ready:
      break;
  }

  final sensor = gate.sensor;
  // [openUnconfirmed]: setup was left while the hub keeps an OPEN input the
  // latest check didn't confirm, so this phone treats it as step-by-step
  // and never offers one tap until setup is saved again.
  final openInput = gate.input == GateInput.open && !openUnconfirmed;
  final bool? closed = sensor == null || sensorValue == null
      ? null
      : sensorValue == sensor.closedValue;
  // What one tap may do: on an OPEN input always; on a step-by-step gate
  // only when the sensor says closed and is fresh.
  final tapSafe =
      !openUnconfirmed && (openInput || (closed == true && sensorFresh));

  GateChip stateChip() =>
      gateSensorChip(gate, sensorValue: sensorValue, sensorFresh: sensorFresh);

  GateTileView hold(GateChip chip, GateWarning warning) =>
      GateTileView(chip, GateAction.hold, warning);

  switch (last) {
    case GatePressResult.sending:
      return GateTileView(stateChip(), GateAction.pressing);
    case GatePressResult.engineStopped:
      return const GateTileView(GateChip.engineStopped, GateAction.none);
    case GatePressResult.missingOnHub:
      return const GateTileView(GateChip.missingOnHub, GateAction.none);
    case GatePressResult.pressed:
      return const GateTileView(GateChip.opening, GateAction.pressed);
    case GatePressResult.pressedHold:
      return const GateTileView(GateChip.pressed, GateAction.pressed);
    case GatePressResult.maybeOpen:
      return openInput
          ? const GateTileView(GateChip.notPressed, GateAction.tryAgain)
          : hold(GateChip.notPressed, GateWarning.maybeOpen);
    case GatePressResult.late:
    case GatePressResult.unreachable:
    case GatePressResult.noAnswer:
    case GatePressResult.pressedElsewhere:
      final chip = switch (last) {
        GatePressResult.late => GateChip.tooLate,
        GatePressResult.unreachable => GateChip.cantReach,
        GatePressResult.pressedElsewhere => GateChip.pressedElsewhere,
        _ => GateChip.notResponding,
      };
      if (tapSafe) return GateTileView(chip, GateAction.tryAgain);
      return hold(
        chip,
        sensor == null ? GateWarning.opensStopsCloses : GateWarning.mayClose,
      );
    case GatePressResult.none:
      break;
  }

  if (openInput) {
    // A press can only open: the chip is the sensor's word, if any.
    return GateTileView(stateChip(), GateAction.tap);
  }
  if (sensor == null) {
    return hold(GateChip.noSensor, GateWarning.opensStopsCloses);
  }
  if (tapSafe) return const GateTileView(GateChip.closed, GateAction.tap);
  return hold(stateChip(), GateWarning.mayClose);
}

/// What [gate]'s sensor says, the tile's state word: No sensor, Sensor
/// silent (silent, or no value yet), Closed or Open. Nothing of the Engine,
/// the connection or a press: the Devices tab shows only this.
GateChip gateSensorChip(
  Gate gate, {
  Object? sensorValue,
  required bool sensorFresh,
}) {
  final sensor = gate.sensor;
  if (sensor == null) return GateChip.noSensor;
  if (!sensorFresh || sensorValue == null) return GateChip.sensorSilent;
  return sensorValue == sensor.closedValue ? GateChip.closed : GateChip.open;
}

/// A gate tile's "At home only": this phone has no way to the home from
/// away ([reachesFromAway]: a remote login, or the home's own remote
/// address), isn't connected, and is known to be away ([awayKnown]).
/// Unknown (a hub off at home looks the same as away) stays "Can't reach
/// home".
bool gateAtHomeOnly({
  required bool reachesFromAway,
  required bool connected,
  required bool awayKnown,
}) => !reachesFromAway && !connected && awayKnown;
