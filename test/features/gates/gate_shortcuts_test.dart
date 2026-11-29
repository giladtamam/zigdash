import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';

GateEntry _entry({
  String input = 'step',
  int v = 1,
  bool removed = false,
  String? endpoint,
  String kind = 'relay',
}) => GateEntry.parse(
  '0x1',
  jsonEncode(
    removed
        ? {'v': v, 'rev': 2, 'removed': true}
        : {
            'v': v,
            'rev': 1,
            'name': 'Gate',
            'input': input,
            'kind': kind,
            'endpoint': ?endpoint,
          },
  ),
)!;

GateShortcutVerdict _v(
  Map<String, Object?>? command,
  GateEntry? entry, {
  bool engine = true,
  bool suspect = false,
  String? toggleKey = 'state',
}) => gateShortcutVerdict(
  command,
  entry,
  toggleKey: toggleKey,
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

  group('a gate on one gang of a 2-gang relay', () {
    final entry = _entry(endpoint: 'l2');

    test('the other gang stays a plain switch', () {
      expect(
        _v(null, entry, toggleKey: 'state_l1'),
        GateShortcutVerdict.plainSwitch,
      );
      expect(_v({'state_l1': 'ON'}, entry), GateShortcutVerdict.plainSwitch);
      expect(_v({'state_l1': 'OFF'}, entry), GateShortcutVerdict.plainSwitch);
    });

    test("the gate's gang presses on ON and refuses OFF", () {
      expect(
        _v(null, entry, toggleKey: 'state_l2'),
        GateShortcutVerdict.pressExpectClosed,
      );
      expect(
        _v({'state_l2': 'ON'}, entry),
        GateShortcutVerdict.pressExpectClosed,
      );
      expect(_v({'state_l2': 'OFF'}, entry), GateShortcutVerdict.refuse);
    });

    test('a plain state on the device is refused', () {
      expect(_v({'state': 'ON'}, entry), GateShortcutVerdict.refuse);
    });
  });

  group('a trigger controller', () {
    final entry = _entry(kind: 'trigger');

    test('a toggle with no switch list, or trigger:true, presses', () {
      expect(
        _v(null, entry, toggleKey: null),
        GateShortcutVerdict.pressExpectClosed,
      );
      expect(
        _v({'trigger': true}, entry),
        GateShortcutVerdict.pressExpectClosed,
      );
    });

    test('a cover command or a state is refused', () {
      expect(_v({'state': 'OPEN'}, entry), GateShortcutVerdict.refuse);
      expect(_v({'state': 'ON'}, entry), GateShortcutVerdict.refuse);
      expect(_v({'trigger': false}, entry), GateShortcutVerdict.refuse);
    });
  });

  test('an own tile on a gate topic takes the gate path', () {
    expect(
      gateShortcutVerdict(
        {'state': 'OFF'},
        null,
        toggleKey: null,
        engineSupportsGates: true,
        topicTargetsGate: true,
      ),
      GateShortcutVerdict.refuse,
    );
    expect(
      gateShortcutVerdict(
        {'state': 'ON'},
        null,
        toggleKey: null,
        engineSupportsGates: true,
        topicTargetsGate: true,
      ),
      GateShortcutVerdict.pressesOff,
    );
  });
}
