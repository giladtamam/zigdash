import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_matcher.dart';

const _ieee = '0x00124b0012345678';

String _gate({
  int v = 1,
  int rev = 1,
  String input = 'step',
  String name = 'Gate',
}) => jsonEncode({
  'v': v,
  'rev': rev,
  'ieee': _ieee,
  'name': name,
  'input': input,
  'kind': 'relay',
  'sensor': {'ieee': '0xabc', 'property': 'contact', 'closedValue': true},
  'pressSeconds': 1,
});

void main() {
  group('GateTopics', () {
    test('reads the ieee of a gate topic only', () {
      expect(GateTopics.ieeeOf('zigdash/gates/$_ieee'), _ieee);
      expect(GateTopics.ieeeOf('zigdash/gates/'), isNull);
      expect(GateTopics.ieeeOf('zigdash/gates/a/b'), isNull);
      expect(GateTopics.ieeeOf('zigdash/gate/$_ieee/press'), isNull);
    });
  });

  group('GateEntry.parse', () {
    test('an active gate round-trips', () {
      final e = GateEntry.parse(_ieee, _gate())!;
      expect(e.status, GateStatus.active);
      expect(e.gate!.input, GateInput.step);
      expect(e.gate!.sensor!.property, 'contact');
      final back = GateEntry.fromJson(jsonDecode(jsonEncode(e.toJson())))!;
      expect(back.status, GateStatus.active);
      expect(back.gate!.name, 'Gate');
    });

    test('an unknown version is still a gate, presses off', () {
      final e = GateEntry.parse(_ieee, _gate(v: 2))!;
      expect(e.status, GateStatus.unknownVersion);
      expect(e.isGate, isTrue);
    });

    test('an unreadable payload is still a gate', () {
      final e = GateEntry.parse(_ieee, 'not json')!;
      expect(e.isGate, isTrue);
    });

    test('a tombstone is not a gate', () {
      final e = GateEntry.parse(
        _ieee,
        jsonEncode({'v': 1, 'rev': 3, 'removed': true}),
      )!;
      expect(e.status, GateStatus.removed);
      expect(e.isGate, isFalse);
    });

    test('an empty payload says nothing', () {
      expect(GateEntry.parse(_ieee, ''), isNull);
    });

    test('unknown input and kind fall to step-by-step relay', () {
      final raw = jsonDecode(_gate()) as Map<String, Object?>
        ..['input'] = 'sideways'
        ..['kind'] = 'laser';
      final g = GateEntry.parse(_ieee, jsonEncode(raw))!.gate!;
      expect(g.input, GateInput.step);
      expect(g.kind, GateKind.relay);
    });
  });

  group('HomeGates', () {
    test('the latest retained copy wins, whatever its rev', () {
      final gates = HomeGates();
      expect(gates.apply(GateTopics.gate(_ieee), _gate(rev: 999)), isTrue);
      expect(
        gates.apply(GateTopics.gate(_ieee), _gate(rev: 2, input: 'open')),
        isTrue,
      );
      expect(gates[_ieee]!.gate!.input, GateInput.open);
      expect(
        gates.apply(GateTopics.gate(_ieee), _gate(rev: 2, input: 'open')),
        isFalse,
      );
    });

    test('a tombstone after a gate makes it a plain switch', () {
      final gates = HomeGates()..apply(GateTopics.gate(_ieee), _gate());
      gates.apply(
        GateTopics.gate(_ieee),
        jsonEncode({'v': 1, 'rev': 2, 'removed': true}),
      );
      expect(gates.isGate(_ieee), isFalse);
      expect(gates.isEmpty, isTrue);
    });

    test('an empty retained payload keeps the cached gate', () {
      final gates = HomeGates()..apply(GateTopics.gate(_ieee), _gate());
      gates.apply(GateTopics.gate(_ieee), '');
      expect(gates.isGate(_ieee), isTrue);
    });

    test('encodes and decodes the cache', () {
      final gates = HomeGates()..apply(GateTopics.gate(_ieee), _gate());
      final back = HomeGates.decode(gates.encode());
      expect(back.isGate(_ieee), isTrue);
      expect(HomeGates.decode('garbage').isEmpty, isTrue);
    });
  });

  group('GateMatcher', () {
    final gates = HomeGates()
      ..apply(GateTopics.gate(_ieee), _gate(name: 'Front/Gate'));
    final groups = [
      const Z2mGroup(id: 7, friendlyName: 'Outside', memberIeees: {_ieee}),
      const Z2mGroup(id: 8, friendlyName: 'Lights', memberIeees: {'0x1'}),
    ];
    GateMatcher m({List<Z2mGroup>? g, Set<String>? devices}) => GateMatcher(
      base: 'zigbee2mqtt',
      gates: gates,
      groups: g,
      devices: devices,
    );

    test('by name, endpoint form, ieee form and set/attr form', () {
      final matcher = m(g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/l1/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/$_ieee/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set/state'), isTrue);
    });

    test('by group name or id when the group contains the gate', () {
      final matcher = m(g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Outside/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/7/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Lights/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/8/set'), isFalse);
    });

    test('other devices and non-set topics pass', () {
      final matcher = m(g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gateway/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate'), isFalse);
      expect(matcher.targetsGate('other/Front/Gate/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/bridge/request/x/set'), isFalse);
    });

    test('without the group list, unknown targets are refused', () {
      final matcher = m(devices: {'Lamp', 'Front/Gate'});
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/l2/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Outside/set'), isTrue);
      expect(m().targetsGate('zigbee2mqtt/Lamp/set'), isTrue);
    });

    test('a Home with no gates matches nothing', () {
      final none = GateMatcher(base: 'zigbee2mqtt', gates: HomeGates());
      expect(none.targetsGate('zigbee2mqtt/Front/Gate/set'), isFalse);
    });
  });
}
