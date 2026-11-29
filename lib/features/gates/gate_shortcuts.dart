/// What a native surface (Quick Settings tile, widget, Device Controls, NFC
/// tag, home-screen shortcut) may do to a gate (docs/design/gate-press.md
/// §3.5). Every surface reaches ShortcutEngine through one of a few methods;
/// for a gate, only "open" survives, and only as a hub-checked press.
library;

import 'gate.dart';

/// The ShortcutEngine methods a native surface calls.
enum ShortcutMethod { toggle, setOn, setOff, level, cover, position }

enum GateShortcutVerdict {
  /// Send a hub press with `expect: "closed"`: the hub opens the gate only
  /// if it is closed (or the gate has an OPEN input).
  pressExpectClosed,

  /// Nothing is sent; the surface says "Open ZigDash to press".
  refuse,

  /// Nothing is sent; presses are off until the Engine answers that it
  /// supports gates, or this app understands the gate's format.
  pressesOff,
}

/// The verdict for [method] on [entry]. [engineSupportsGates] is the last
/// capability verdict this phone saw (§4): without it nothing is pressed.
GateShortcutVerdict gateShortcutVerdict(
  ShortcutMethod method,
  GateEntry entry, {
  required bool engineSupportsGates,
}) {
  final opens =
      method == ShortcutMethod.toggle || method == ShortcutMethod.setOn;
  if (!opens) return GateShortcutVerdict.refuse;
  if (entry.status != GateStatus.active || !engineSupportsGates) {
    return GateShortcutVerdict.pressesOff;
  }
  return GateShortcutVerdict.pressExpectClosed;
}
