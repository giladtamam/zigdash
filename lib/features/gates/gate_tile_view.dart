/// What a gate tile shows (docs/design/gate-press.md §3.4): a one-word chip,
/// one action, and at most one warning line. Decided here from the gate, its
/// sensor, the Engine and the last press, so the tile itself only draws.
/// The words are for the family: whatever the hub, its Engine or the
/// connection keeps from pressing reads "Can't reach the gate", and why
/// ([GateCause]) waits behind the gate page's gear.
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

  /// The sensor is silent, or has no value yet.
  unknown,

  /// Nothing went out to the relay: refused (it may be open), too late,
  /// or pressed on another phone just now.
  notPressed,

  /// The ON went out but the relay never confirmed: the gate may have
  /// moved.
  notResponding,

  /// The hub, its Engine or the connection keeps it from pressing (the
  /// cause, if any, is [GateTileView.cause]).
  cantReachGate,
  updateApp,

  /// Waiting to hear the Engine live before anything is pressed (§4): a
  /// neutral word, never an alarm on every app start.
  checking,

  /// Out of reach, and this phone can't reach the home from away (no
  /// remote login, no remote address): nothing to press until it's back.
  atHomeOnly,

  /// A Shelly gate the hub hears offline.
  offline,

  /// A Shelly gate the hub won't press: its settings aren't safe, or not
  /// read yet (why: [GateOutOfService], on the gate page).
  outOfService,

  /// The press went out and the Shelly went offline before confirming.
  unconfirmed,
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

  /// Nothing can be pressed from here.
  none,
}

/// The line under the action: one warning everywhere.
enum GateWarning {
  mayClose,

  /// A press wasn't confirmed: look at the gate before pressing again.
  checkGate,
}

/// Why a gate reads "Can't reach the gate", for the gate page's gear: only
/// the causes someone can act on (turn on, update, set up again). A lost
/// connection or a silent Engine has none: the chip says it all.
enum GateCause {
  /// The Engine stopped itself: Turn on.
  hubOff,

  /// The Engine runs without gates, or Zigbee2MQTT is too old: Update.
  hubOutdated,

  /// The Engine isn't set up (not installed, consent, the broker): Set up.
  hubNotSetUp,

  /// The hub doesn't have this gate as the phone has it: Gate setup.
  settingsMissing,
}

/// The Engine as the gate press needs it (gate-press.md §4, capability).
enum GateEngine {
  /// Says it handles gates and was heard live within 90 s.
  ready,

  /// Not set up on the hub: not installed, or waiting for consent or the
  /// broker's details.
  off,

  /// Stopped itself after repeated errors.
  stopped,

  /// Heard live without gate support, or Zigbee2MQTT too old for it.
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

  /// The press went out (or the hub answered not_pressed: its ON went out)
  /// and the relay never confirmed: the gate may have moved.
  noAnswer,

  /// Nothing went out to the relay: the hub's clock or the answer topic
  /// couldn't be had, the connection changed before sending, or the hub
  /// refused before pressing (not_ready, unsupported). Retrying may work.
  notSent,
  pressedElsewhere,

  /// Sent, waiting for the hub's answer.
  sending,

  /// The hub's Engine stopped itself: presses are refused until it runs.
  engineStopped,

  /// The hub doesn't have this gate as the phone has it (or refused the
  /// press for a reason this app doesn't know): retrying won't help.
  missingOnHub,

  /// The Shelly went offline before confirming the press: it may have
  /// moved (`unconfirmed`).
  unconfirmed,

  /// A Shelly gate out of service (a `shelly_*` answer): nothing went out.
  outOfService,
}

/// Why the hub keeps a Shelly gate out of service (its `shelly_*` answer):
/// its settings not read yet since the Engine started, a switch setting
/// that could leave it on, or another way to switch or reach it.
enum GateOutOfService {
  unchecked('shelly_unchecked'),
  autoOff('shelly_auto_off'),
  autoOffDelay('shelly_auto_off_delay'),
  initialState('shelly_initial_state'),
  inMode('shelly_in_mode'),
  cloud('shelly_cloud'),
  ble('shelly_ble'),
  matter('shelly_matter'),
  mqttControl('shelly_mqtt_control'),
  scripts('shelly_scripts'),
  schedules('shelly_schedules'),
  webhooks('shelly_webhooks');

  const GateOutOfService(this.why);

  /// The Engine's answer.
  final String why;

  static GateOutOfService? of(Object? why) =>
      values.where((v) => v.why == why).firstOrNull;
}

class GateTileView {
  const GateTileView(this.chip, this.action, [this.warning, this.cause]);

  final GateChip chip;
  final GateAction action;
  final GateWarning? warning;

  /// Why it can't press, when someone can act on it (the gate page's gear).
  final GateCause? cause;

  @override
  bool operator ==(Object other) =>
      other is GateTileView &&
      other.chip == chip &&
      other.action == action &&
      other.warning == warning &&
      other.cause == cause;

  @override
  int get hashCode => Object.hash(chip, action, warning, cause);

  @override
  String toString() => 'GateTileView($chip, $action, $warning, $cause)';
}

/// "Can't reach the gate", nothing to press, and why.
GateTileView _cantReach([GateCause? cause]) =>
    GateTileView(GateChip.cantReachGate, GateAction.none, null, cause);

/// The tile for [entry]. [sensorValue] is the sensor's last reported value
/// for its property (null: none yet), [sensorFresh] false when the phone
/// knows the sensor is silent (no default: only the caller knows; the hub
/// checks freshness itself on every one-tap press). Never returns a
/// plain switch: a gate whose presses are off still draws as a gate, with
/// nothing to press. A removed entry is never passed here (the caller draws
/// a plain switch for it); an unreadable or newer one shows "Update ZigDash".
/// [atHomeOnly]: this phone reaches the home only there ([gateAtHomeOnly]),
/// so out of reach says "At home only". [offline]: a Shelly gate the hub
/// hears offline, nothing to press.
GateTileView gateTileView(
  GateEntry entry, {
  required GateEngine engine,
  bool missingOnHub = false,
  bool atHomeOnly = false,
  Object? sensorValue,
  required bool sensorFresh,
  bool offline = false,
  GatePressResult last = GatePressResult.none,
  bool openUnconfirmed = false,
}) {
  final gate = entry.gate;
  if (entry.status != GateStatus.active || gate == null) {
    return const GateTileView(GateChip.updateApp, GateAction.none);
  }
  if (missingOnHub) return _cantReach(GateCause.settingsMissing);
  switch (engine) {
    case GateEngine.off:
      return _cantReach(GateCause.hubNotSetUp);
    case GateEngine.stopped:
      return _cantReach(GateCause.hubOff);
    case GateEngine.outdated:
      return _cantReach(GateCause.hubOutdated);
    case GateEngine.checking:
      return const GateTileView(GateChip.checking, GateAction.none);
    case GateEngine.notResponding:
      return _cantReach();
    case GateEngine.cantReach:
      return atHomeOnly
          ? const GateTileView(GateChip.atHomeOnly, GateAction.none)
          : _cantReach();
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

  if (offline && last != GatePressResult.sending) {
    return GateTileView(
      last == GatePressResult.unconfirmed
          ? GateChip.unconfirmed
          : GateChip.offline,
      GateAction.none,
      last == GatePressResult.unconfirmed ? GateWarning.checkGate : null,
    );
  }

  switch (last) {
    case GatePressResult.sending:
      return GateTileView(stateChip(), GateAction.pressing);
    case GatePressResult.outOfService:
      return const GateTileView(GateChip.outOfService, GateAction.none);
    case GatePressResult.unconfirmed:
      // Back online: it may have moved, so never one tap.
      return GateTileView(
        GateChip.unconfirmed,
        GateAction.hold,
        GateWarning.checkGate,
      );
    case GatePressResult.engineStopped:
      return _cantReach(GateCause.hubOff);
    case GatePressResult.missingOnHub:
      return _cantReach(GateCause.settingsMissing);
    case GatePressResult.pressed:
      return const GateTileView(GateChip.opening, GateAction.pressed);
    case GatePressResult.pressedHold:
      return const GateTileView(GateChip.pressed, GateAction.pressed);
    case GatePressResult.maybeOpen:
      return openInput
          ? const GateTileView(GateChip.notPressed, GateAction.tryAgain)
          : hold(GateChip.notPressed, GateWarning.mayClose);
    case GatePressResult.late:
    case GatePressResult.unreachable:
    case GatePressResult.noAnswer:
    case GatePressResult.notSent:
    case GatePressResult.pressedElsewhere:
      // Not pressed only where nothing went out to the relay; after a sent
      // ON (no answer, or the hub's not_pressed) the gate may have moved.
      final chip = switch (last) {
        GatePressResult.late ||
        GatePressResult.notSent ||
        GatePressResult.pressedElsewhere => GateChip.notPressed,
        GatePressResult.unreachable => GateChip.cantReachGate,
        _ => GateChip.notResponding,
      };
      if (tapSafe) return GateTileView(chip, GateAction.tryAgain);
      return hold(chip, GateWarning.mayClose);
    case GatePressResult.none:
      break;
  }

  if (openInput) {
    // A press can only open: the chip is the sensor's word, if any.
    return GateTileView(stateChip(), GateAction.tap);
  }
  if (sensor == null) return hold(GateChip.noSensor, GateWarning.mayClose);
  if (tapSafe) return const GateTileView(GateChip.closed, GateAction.tap);
  return hold(stateChip(), GateWarning.mayClose);
}

/// What [gate]'s sensor says, the tile's state word: Offline (a Shelly gate
/// the hub hears offline), No sensor, Unknown (silent, or no value yet),
/// Closed or Open. Nothing of the Engine, the connection or a press: the
/// Devices tab shows only this.
GateChip gateSensorChip(
  Gate gate, {
  Object? sensorValue,
  required bool sensorFresh,
  bool offline = false,
}) {
  if (offline) return GateChip.offline;
  final sensor = gate.sensor;
  if (sensor == null) return GateChip.noSensor;
  if (!sensorFresh || sensorValue == null) return GateChip.unknown;
  return sensorValue == sensor.closedValue ? GateChip.closed : GateChip.open;
}

/// A gate tile's "At home only": this phone has no way to the home from
/// away ([reachesFromAway]: a remote login, or the home's own remote
/// address), isn't connected, and is known to be away ([awayKnown]).
/// Unknown (a hub off at home looks the same as away) stays "Can't reach
/// the gate".
bool gateAtHomeOnly({
  required bool reachesFromAway,
  required bool connected,
  required bool awayKnown,
}) => !reachesFromAway && !connected && awayKnown;
