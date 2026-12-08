import 'gate.dart';

/// The rules of "This relay opens a gate" (docs/design/gate-press.md §3.2,
/// the Setup mockups), apart from the screens and from MQTT, so each can be
/// tested alone.

/// Layer 1: what the app writes to the relay before the test press. The
/// relay ends every press itself (`inching_mode` OFF is the state it
/// returns to, H0 bench 2026-11-29), and a power cut never leaves the
/// contact closed.
Map<String, Object?> gateRelaySettings(num pressSeconds) => {
  'inching_control_set': {
    'inching_control': 'ENABLE',
    'inching_time': pressSeconds,
    'inching_mode': 'OFF',
  },
  'power_on_behavior': 'off',
  'delayed_power_on_state': false,
};

/// Whether the relay's reported state shows the two settings that can be
/// read back (inching is set-only in Zigbee2MQTT, so the test press checks
/// it). A relay that doesn't report `delayed_power_on_state` is judged on
/// `power_on_behavior` alone.
bool gateRelaySettingsReadBack(Map<String, Object?> state) =>
    state['power_on_behavior'] == 'off' &&
    (!state.containsKey('delayed_power_on_state') ||
        state['delayed_power_on_state'] == false);

/// How the layer-1 test press went.
enum GateTestResult {
  /// The relay reported OFF by itself within `pressSeconds + 1 s`.
  works,

  /// Still ON at the deadline (the app then switches it off): it can't be a
  /// gate.
  didNotEnd,

  /// It never reported ON: no answer from the relay.
  noAnswer,
}

/// Judges a test press from when the relay reported ON and OFF, measured
/// from the same clock. [offAt] null means no OFF before the deadline.
GateTestResult judgeTestPress({
  required DateTime? onAt,
  required DateTime? offAt,
  required num pressSeconds,
}) {
  if (onAt == null) return GateTestResult.noAnswer;
  if (offAt == null || offAt.isBefore(onAt)) return GateTestResult.didNotEnd;
  final limit = Duration(milliseconds: ((pressSeconds + 1) * 1000).round());
  return offAt.difference(onAt) <= limit
      ? GateTestResult.works
      : GateTestResult.didNotEnd;
}

/// Where the press-twice check is.
enum GateInputStage {
  /// Waiting for the first press to come back Pressed.
  firstPress,

  /// The first press came back; the second waits [GateInputCheck.gap].
  secondPress,

  /// Both came back: what did the gate do after the second?
  answer,

  /// "Kept opening": one more press once the gate is fully open.
  fullyOpenPress,

  /// After that press: did it stay open or close?
  fullyOpenAnswer,

  /// Decided: [GateInputCheck.input].
  done,

  /// "Didn't move": check the wiring, then test again.
  rewire,
}

/// What the gate did after the second press.
enum GateMoveAnswer { stoppedOrTurnedBack, keptOpening, didNotMove }

/// What the fully open gate did after one more press.
enum GateOpenAnswer { stayedOpen, closed }

/// Step 3, "Press twice" (§3.2 item 0): press, and while it moves press
/// again. Stopping or turning back means step-by-step. Kept opening needs
/// one more press on the fully open gate: only "stayed open" makes it an
/// OPEN input; "closed" is step-by-step (a board that ignores presses while
/// opening). Immutable: each event returns the next state.
class GateInputCheck {
  const GateInputCheck._(
    this.stage,
    this.firstPressedAt,
    this.input, [
    this.secondPressedAt,
  ]);

  const GateInputCheck.start() : this._(GateInputStage.firstPress, null, null);

  /// The second press waits this long after the first came back, so the
  /// hub's 3 s gap between presses doesn't drop it (§3.2).
  static const gap = Duration(seconds: 4);

  /// The press on the fully open gate waits at least this long after the
  /// second: pressed while still opening, a board that ignores presses
  /// while opening would look like an OPEN input.
  static const fullyOpenWait = Duration(seconds: 10);

  final GateInputStage stage;
  final DateTime? firstPressedAt;
  final DateTime? secondPressedAt;

  /// Set once [stage] is [GateInputStage.done].
  final GateInput? input;

  /// When the second press may be sent; null before the first came back.
  DateTime? get secondPressFrom => firstPressedAt?.add(gap);

  /// When the press on the fully open gate may be sent.
  DateTime? get fullyOpenPressFrom => secondPressedAt?.add(fullyOpenWait);

  /// A press came back Pressed at [at]. Ignored where no press is expected.
  GateInputCheck pressed(DateTime at) => switch (stage) {
    GateInputStage.firstPress => GateInputCheck._(
      GateInputStage.secondPress,
      at,
      null,
    ),
    GateInputStage.secondPress when !at.isBefore(secondPressFrom!) =>
      GateInputCheck._(GateInputStage.answer, firstPressedAt, null, at),
    GateInputStage.fullyOpenPress when !at.isBefore(fullyOpenPressFrom!) =>
      GateInputCheck._(
        GateInputStage.fullyOpenAnswer,
        firstPressedAt,
        null,
        secondPressedAt,
      ),
    _ => this,
  };

  GateInputCheck answered(GateMoveAnswer answer) {
    if (stage != GateInputStage.answer) return this;
    return switch (answer) {
      GateMoveAnswer.stoppedOrTurnedBack => GateInputCheck._(
        GateInputStage.done,
        firstPressedAt,
        GateInput.step,
      ),
      GateMoveAnswer.keptOpening => GateInputCheck._(
        GateInputStage.fullyOpenPress,
        firstPressedAt,
        null,
        secondPressedAt,
      ),
      GateMoveAnswer.didNotMove => GateInputCheck._(
        GateInputStage.rewire,
        firstPressedAt,
        null,
      ),
    };
  }

  GateInputCheck answeredOpen(GateOpenAnswer answer) {
    if (stage != GateInputStage.fullyOpenAnswer) return this;
    return GateInputCheck._(
      GateInputStage.done,
      firstPressedAt,
      answer == GateOpenAnswer.stayedOpen ? GateInput.open : GateInput.step,
    );
  }
}

/// Where learning the door sensor's closed value is.
enum GateSensorStage {
  /// Waiting for "It's fully closed".
  idle,

  /// Took the closed candidate; waiting for a live opposite reading (the
  /// gate opening).
  waitingOpen,

  /// Saw it open; waiting for "It's closed again".
  sawOpen,

  /// Learnt: [GateSensorLearner.closedValue].
  learnt,

  /// The end didn't match the start (a stale reading, or the gate wasn't
  /// fully closed): start again.
  mismatch,

  /// "It's fully closed" with no reading from the sensor yet.
  noReading,
}

/// Step 4 (§3.2 item 0): the closed value is learnt, not assumed (some
/// reeds are inverted), and never from a reading the phone merely
/// replayed. The installer says "It's fully closed" (the current value is
/// the candidate), opens and closes the gate with its own remote (a live
/// opposite reading must arrive in between), and says "It's closed again":
/// only if the current value is then the candidate again is it learnt. A
/// stale candidate (a lost report) ends in [GateSensorStage.mismatch], not
/// in an inverted value. Only boolean readings count.
class GateSensorLearner {
  const GateSensorLearner._(this.stage, this.closedValue);

  const GateSensorLearner.start() : this._(GateSensorStage.idle, null);

  final GateSensorStage stage;

  /// The candidate, then (at [GateSensorStage.learnt]) the closed value.
  final bool? closedValue;

  /// "It's fully closed", with the sensor's current value.
  GateSensorLearner closed(Object? current) => current is bool
      ? GateSensorLearner._(GateSensorStage.waitingOpen, current)
      : const GateSensorLearner._(GateSensorStage.noReading, null);

  /// A live reading (a new report, not a replay of the stored state).
  GateSensorLearner live(Object? value) =>
      stage == GateSensorStage.waitingOpen &&
          value is bool &&
          value != closedValue
      ? GateSensorLearner._(GateSensorStage.sawOpen, closedValue)
      : this;

  /// "It's closed again", with the sensor's current value.
  GateSensorLearner closedAgain(Object? current) {
    if (stage != GateSensorStage.sawOpen) return this;
    return current == closedValue
        ? GateSensorLearner._(GateSensorStage.learnt, closedValue)
        : const GateSensorLearner._(GateSensorStage.mismatch, null);
  }
}
