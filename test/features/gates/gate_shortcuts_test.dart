import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';

GateEntry _entry({String input = 'step', int v = 1}) => GateEntry.parse(
  '0x1',
  jsonEncode({'v': v, 'rev': 1, 'name': 'Gate', 'input': input}),
)!;

void main() {
  for (final input in ['step', 'open']) {
    group('$input-input gate', () {
      final entry = _entry(input: input);

      test('toggle and set on become a hub press expecting closed', () {
        for (final m in [ShortcutMethod.toggle, ShortcutMethod.setOn]) {
          expect(
            gateShortcutVerdict(m, entry, engineSupportsGates: true),
            GateShortcutVerdict.pressExpectClosed,
          );
        }
      });

      test('set off, level, cover and position are refused', () {
        for (final m in [
          ShortcutMethod.setOff,
          ShortcutMethod.level,
          ShortcutMethod.cover,
          ShortcutMethod.position,
        ]) {
          expect(
            gateShortcutVerdict(m, entry, engineSupportsGates: true),
            GateShortcutVerdict.refuse,
          );
        }
      });

      test('without the Engine capability nothing is pressed', () {
        expect(
          gateShortcutVerdict(
            ShortcutMethod.toggle,
            entry,
            engineSupportsGates: false,
          ),
          GateShortcutVerdict.pressesOff,
        );
      });
    });
  }

  test('a gate of an unknown version is never pressed', () {
    expect(
      gateShortcutVerdict(
        ShortcutMethod.toggle,
        _entry(v: 2),
        engineSupportsGates: true,
      ),
      GateShortcutVerdict.pressesOff,
    );
  });
}
