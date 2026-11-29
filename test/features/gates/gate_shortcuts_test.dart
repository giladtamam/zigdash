import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';

GateEntry _entry({String input = 'step', int v = 1, bool removed = false}) =>
    GateEntry.parse(
      '0x1',
      jsonEncode(
        removed
            ? {'v': v, 'rev': 2, 'removed': true}
            : {'v': v, 'rev': 1, 'name': 'Gate', 'input': input},
      ),
    )!;

GateShortcutVerdict _v(
  Map<String, Object?>? command,
  GateEntry? entry, {
  bool engine = true,
  bool suspect = false,
}) => gateShortcutVerdict(
  command,
  entry,
  engineSupportsGates: engine,
  suspect: suspect,
);

void main() {
  for (final input in ['step', 'open']) {
    group('$input-input gate', () {
      final entry = _entry(input: input);

      test('a plain toggle and an ON become a hub press expecting closed', () {
        for (final c in <Map<String, Object?>?>[
          null,
          {'state': 'ON'},
          {'state': 'on'},
          {'state_l1': 'ON'},
          {'state': true},
        ]) {
          expect(
            _v(c, entry),
            GateShortcutVerdict.pressExpectClosed,
            reason: '$c',
          );
        }
      });

      test('off, TOGGLE, levels, cover and position are refused', () {
        for (final c in <Map<String, Object?>>[
          {'state': 'OFF'},
          {'state': false},
          {'state': 'TOGGLE'},
          {'state': 'OPEN'},
          {'state': 'CLOSE'},
          {'state': 'STOP'},
          {'position': 100},
          {'brightness': 254},
          {'state': 'ON', 'brightness': 254},
          {'on_time': 1},
        ]) {
          expect(_v(c, entry), GateShortcutVerdict.refuse, reason: '$c');
        }
      });

      test('without the Engine capability nothing is pressed', () {
        expect(_v(null, entry, engine: false), GateShortcutVerdict.pressesOff);
      });
    });
  }

  test('a gate of an unknown version is never pressed', () {
    expect(_v(null, _entry(v: 2)), GateShortcutVerdict.pressesOff);
  });

  test('not a gate, or unmarked: a plain switch', () {
    expect(_v({'state': 'OFF'}, null), GateShortcutVerdict.plainSwitch);
    expect(
      _v({'state': 'OFF'}, _entry(removed: true)),
      GateShortcutVerdict.plainSwitch,
    );
  });

  test('a suspect cache treats every device as a gate', () {
    expect(
      _v({'state': 'OFF'}, null, suspect: true),
      GateShortcutVerdict.refuse,
    );
    expect(_v(null, null, suspect: true), GateShortcutVerdict.pressesOff);
  });
}
