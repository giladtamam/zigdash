/// What a native surface (Quick Settings tile, widget, Device Controls, NFC
/// tag, home-screen shortcut) may do to a gate (docs/design/gate-press.md
/// §3.5). Every surface ends in ShortcutEngine.toggle with an optional
/// command (Device Controls' `control` builds one with
/// ShortcutCommander.switchTo or levelTo), so the verdict is decided from
/// that command, not from the method that was called: for a gate, only
/// "open" survives, and only as a hub-checked press.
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

/// The verdict for [command] (null = a plain toggle) on the device whose
/// gate entry is [entry] (null = not a gate). [suspect] is the Home's cache
/// state (HomeGates.suspect): every device may be a gate. [engineSupportsGates]
/// is the last capability verdict this phone saw (§4).
GateShortcutVerdict gateShortcutVerdict(
  Map<String, Object?>? command,
  GateEntry? entry, {
  required bool engineSupportsGates,
  bool suspect = false,
}) {
  if (!suspect && (entry == null || !entry.isGate)) {
    return GateShortcutVerdict.plainSwitch;
  }
  if (!_opens(command)) return GateShortcutVerdict.refuse;
  if (entry == null ||
      entry.status != GateStatus.active ||
      !engineSupportsGates) {
    return GateShortcutVerdict.pressesOff;
  }
  return GateShortcutVerdict.pressExpectClosed;
}

/// A plain toggle, or a command whose only key is an on/off state
/// (`state`, `state_<endpoint>`) set to ON (or `true`). Off, TOGGLE, levels, cover
/// actions and anything else are not "open".
bool _opens(Map<String, Object?>? command) {
  if (command == null) return true;
  if (command.length != 1) return false;
  final MapEntry(:key, :value) = command.entries.single;
  if (key != 'state' && !key.startsWith('state_')) return false;
  // switchTo writes the expose's value_on, or `true` when it has none.
  return value == true || (value is String && value.toUpperCase() == 'ON');
}
