/// What a native surface (Quick Settings tile, widget, Device Controls, NFC
/// tag, home-screen shortcut) may do to a gate (docs/design/gate-press.md
/// §3.5). Every surface ends in ShortcutEngine.toggle with an optional
/// command (Device Controls' `control` builds one with
/// ShortcutCommander.switchTo or levelTo), so the verdict is decided from
/// that command, not from the method that was called: for a gate, only
/// "open" on the gate's own switch survives, and only as a hub-checked
/// press.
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
/// (`profile.switches.first.property`). [suspect] is the Home's cache state
/// (HomeGates.suspect): every device may be a gate. [engineSupportsGates]
/// is the last capability verdict this phone saw (§4). [topicTargetsGate]
/// is GateMatcher's answer for the topic the command goes to.
GateShortcutVerdict gateShortcutVerdict(
  Map<String, Object?>? command,
  GateEntry? entry, {
  required String? toggleKey,
  required bool engineSupportsGates,
  bool suspect = false,
  bool topicTargetsGate = false,
}) {
  // An own tile (3.8.7) publishes to a free topic: the caller asks
  // GateMatcher.targetsGate and passes the answer here, so such a tile
  // takes the gate path even without the device's entry.
  if (!suspect && !topicTargetsGate && (entry == null || !entry.isGate)) {
    return GateShortcutVerdict.plainSwitch;
  }
  final gate = entry?.gate;
  final key = command == null
      ? (toggleKey ?? gate?.ownKey)
      : (command.length == 1 ? command.keys.single : null);
  // Another gang of a multi-gang relay whose gate is one endpoint, named by
  // its own `state_<endpoint>` key (a plain `state` may reach the gate's).
  if (!suspect &&
      gate != null &&
      gate.kind == GateKind.relay &&
      gate.endpoint != null &&
      key != null &&
      key.startsWith('state_') &&
      !gate.switchesGate(key)) {
    return GateShortcutVerdict.plainSwitch;
  }
  final opens =
      key != null &&
      (gate == null || gate.switchesGate(key)) &&
      (command == null || _isOn(command.values.single));
  if (!opens) return GateShortcutVerdict.refuse;
  if (gate == null ||
      entry!.status != GateStatus.active ||
      !engineSupportsGates) {
    return GateShortcutVerdict.pressesOff;
  }
  return GateShortcutVerdict.pressExpectClosed;
}

/// ON as switchTo writes it: the expose's value_on (`ON`, or `true` for a
/// controller's `trigger`), or `true` when it has none.
bool _isOn(Object? value) =>
    value == true ||
    (value is String && (value.toUpperCase() == 'ON' || value == 'true'));
