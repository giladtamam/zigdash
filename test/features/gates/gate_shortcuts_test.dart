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
  bool topic = false,
  String? toggleKey = 'state',
}) => gateShortcutVerdict(
  command,
  entry,
  toggleKey: toggleKey,
  suspect: suspect,
  topicTargetsGate: topic,
  engineSupportsGates: engine,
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

    test("only the gate's own gang presses, on ON", () {
      expect(
        _v({'state_l2': 'ON'}, entry),
        GateShortcutVerdict.pressExpectClosed,
      );
      expect(
        _v(null, entry, toggleKey: 'state_l2'),
        GateShortcutVerdict.pressExpectClosed,
      );
      expect(_v({'state_l2': 'OFF'}, entry), GateShortcutVerdict.refuse);
    });

    test('the other gangs and a plain state are refused, never plain', () {
      for (final k in ['state_l1', 'state', 'state_default']) {
        expect(_v({k: 'ON'}, entry), GateShortcutVerdict.refuse, reason: k);
        expect(_v({k: 'OFF'}, entry), GateShortcutVerdict.refuse, reason: k);
      }
      expect(
        _v(null, entry, toggleKey: 'state_l1'),
        GateShortcutVerdict.refuse,
      );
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
    expect(_v({'state': 'OFF'}, null, topic: true), GateShortcutVerdict.refuse);
    expect(
      _v({'state': 'ON'}, null, topic: true),
      GateShortcutVerdict.pressesOff,
    );
    expect(
      _v({'brightness': 9}, null, topic: true),
      GateShortcutVerdict.refuse,
    );
  });

  test('a gate topic with an active entry presses on ON', () {
    expect(
      _v({'state': 'ON'}, _entry(), topic: true),
      GateShortcutVerdict.pressExpectClosed,
    );
  });

  test("only switchTo's own on values count", () {
    final controller = _entry(kind: 'trigger');
    expect(_v({'trigger': 'ON'}, controller), GateShortcutVerdict.refuse);
    expect(_v({'trigger': 'true'}, controller), GateShortcutVerdict.refuse);
    expect(_v({'state': 'true'}, _entry()), GateShortcutVerdict.refuse);
  });
}
