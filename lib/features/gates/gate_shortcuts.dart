/// What a native surface (Quick Settings tile, widget, Device Controls, NFC
/// tag, home-screen shortcut) or an own tile may do to a gate
/// (docs/design/gate-press.md §3.5). Every surface ends in
/// ShortcutEngine.toggle with an optional command (Device Controls'
/// `control` builds one with ShortcutCommander.switchTo or levelTo), so the
/// verdict is decided from that command, not from the method that was
/// called: for a gate, only "open" survives, and only as a hub-checked
/// press. A device with a gate is a gate on every gang: a plain toggle
/// presses only when it is the gate's own switch, or the shortcut was
/// picked as the gate (C8).
library;

import 'gate.dart';

enum GateShortcutVerdict {
  /// Not a gate: switch it as today.
  plainSwitch,

  /// Send a hub press with `expect: "closed"`: the hub opens the gate only
  /// if it is closed (or the gate has an OPEN input).
  pressExpectClosed,

  /// Nothing is sent; the surface says "Open ZigDash to press".
  refuse,

  /// Nothing is sent; presses are off until the Engine answers that it
  /// supports gates, or this app understands the gate's format.
  pressesOff,
}

/// The verdict for [command] on the device whose gate entry is [entry]
/// (null = not a gate). A null [command] is a plain toggle of the device's
/// first switch, whose key the caller passes as [toggleKey]
/// (`profile.switches.first.property`; null when it has none), or of the
/// gate's own switch when the shortcut was [pickedAsGate] (its picker
/// wrote that; the gate's current key, from [entry]). [suspect]
/// is the Home's cache state (HomeGates.suspect): every device may be a
/// gate. [topicTargetsGate] is GateMatcher's answer for the topic the
/// command goes to (an own tile, 3.8.7, publishes to a free topic).
/// [engineSupportsGates] is the last capability verdict this phone saw
/// (§4). [openUnconfirmed]: this phone treats the gate as step-by-step
/// (gateOpenUnconfirmed). All are required, so no caller can skip one.
GateShortcutVerdict gateShortcutVerdict(
  Map<String, Object?>? command,
  GateEntry? entry, {
  required String? toggleKey,
  required bool pickedAsGate,
  required bool suspect,
  required bool topicTargetsGate,
  required bool engineSupportsGates,
  required bool openUnconfirmed,
}) {
  final isGate = entry?.isGate ?? false;
  if (!suspect && !topicTargetsGate && !isGate) {
    return GateShortcutVerdict.plainSwitch;
  }
  final gate = isGate ? entry!.gate : null;
  final key = command == null
      ? ((pickedAsGate ? gate?.ownKey : null) ?? toggleKey ?? gate?.ownKey)
      : (command.length == 1 ? command.keys.single : null);
  final opens =
      key != null &&
      (gate == null ? _isSwitchKey(key) : gate.switchesGate(key)) &&
      (command == null || _isOn(key, command.values.single));
  if (!opens) return GateShortcutVerdict.refuse;
  if (gate == null ||
      entry!.status != GateStatus.active ||
      !engineSupportsGates) {
    return GateShortcutVerdict.pressesOff;
  }
  // A one-tap press expects a closed gate, which a step-by-step gate with
  // no sensor can never prove: the app only (a hold).
  if (gateAppOnly(gate, openUnconfirmed: openUnconfirmed)) {
    return GateShortcutVerdict.refuse;
  }
  return GateShortcutVerdict.pressExpectClosed;
}

/// A gate no shortcut can press: step-by-step (or an OPEN input this phone
/// treats as step-by-step, [openUnconfirmed]) with no door sensor, so the
/// hub can never see it closed. Pickers show it as "App only".
bool gateAppOnly(Gate gate, {bool openUnconfirmed = false}) =>
    gate.sensor == null && (gate.input == GateInput.step || openUnconfirmed);

bool _isSwitchKey(String key) =>
    key == 'state' || key.startsWith('state_') || key == 'trigger';

/// ON as switchTo writes it: `trigger: true` on a controller; on a state
/// key the expose's value_on (`ON`), or `true` when it has none.
bool _isOn(String key, Object? value) {
  if (key == 'trigger') return value == true;
  return value == true || (value is String && value.toUpperCase() == 'ON');
}
