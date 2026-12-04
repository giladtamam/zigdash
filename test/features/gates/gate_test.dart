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

    test('a Shelly gate keeps its kind, keyed by its Shelly id', () {
      const id = 'shelly1g4-a0b1c2d3e4f5';
      final g = GateEntry.parse(
        id,
        jsonEncode({
          'v': 1,
          'rev': 1,
          'ieee': id,
          'name': 'Gate',
          'input': 'step',
          'kind': 'shelly',
          'sensor': {'ieee': id, 'property': 'input:0', 'closedValue': false},
        }),
      )!.gate!;
      expect(g.kind, GateKind.shelly);
      expect(g.sensor!.property, shellyGateInput);
      final back = GateEntry.fromJson(
        jsonDecode(
          jsonEncode(
            GateEntry(ieee: id, status: GateStatus.active, gate: g).toJson(),
          ),
        ),
      )!;
      expect(back.gate!.kind, GateKind.shelly);
      expect(GateTopics.state(id), 'zigdash/gate/$id/state');
    });
  });

  group('ShellyGateState.parse', () {
    test('each value, or null until the hub heard it', () {
      final st = ShellyGateState.parse(
        jsonEncode({
          'v': 1,
          'output': true,
          'input': null,
          'online': false,
          'at': 1,
        }),
      )!;
      expect((st.output, st.input, st.online), (true, null, false));
      expect(
        ShellyGateState.parse(jsonEncode({'v': 2, 'online': false})),
        isNull,
      );
      expect(ShellyGateState.parse('false'), isNull);
      expect(ShellyGateState.parse(''), isNull);
      expect(
        ShellyGateState.parse(jsonEncode({'v': 1, 'online': 'false'}))!.online,
        isNull,
      );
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
      expect(HomeGates.decode('garbage').suspect, isTrue);
    });
  });

  group('HomeGates cache safety', () {
    test('a corrupt cache is suspect: every device may be a gate', () {
      for (final raw in ['garbage', '{}', '[{"no": "ieee"}]']) {
        final g = HomeGates.decode(raw);
        expect(g.suspect, isTrue, reason: raw);
        expect(g.isGate('0x0000000000000001'), isTrue);
        expect(g.isEmpty, isFalse);
      }
      final g = HomeGates.decode('garbage')..confirm();
      expect(g.isGate('0x0000000000000001'), isFalse);
    });

    test('a suspect cache stays suspect through encode and decode', () {
      final g = HomeGates.decode(
        jsonEncode({
          'suspect': false,
          'entries': [
            {'no': 'ieee'},
            GateEntry.parse(_ieee, _gate())!.toJson(),
          ],
        }),
      );
      expect(g.suspect, isTrue);
      final again = HomeGates.decode(g.encode());
      expect(again.suspect, isTrue);
      expect(again.isGate('0x0000000000000009'), isTrue);
      again.confirm();
      final trusted = HomeGates.decode(again.encode());
      expect(trusted.suspect, isFalse);
      expect(trusted.isGate(_ieee), isTrue);
      expect(trusted.isGate('0x0000000000000009'), isFalse);
    });

    test('an unknown status in the cache stays a gate', () {
      final g = HomeGates.decode(
        jsonEncode({
          'suspect': false,
          'entries': [
            {'ieee': _ieee, 'status': 'sideways', 'rev': 1},
          ],
        }),
      );
      expect(g.isGate(_ieee), isTrue);
      expect(g[_ieee]!.status, GateStatus.unknownVersion);
    });

    test('a cached tombstone stays a plain switch', () {
      final g = HomeGates()
        ..apply(GateTopics.gate(_ieee), jsonEncode({'v': 1, 'removed': true}));
      expect(HomeGates.decode(g.encode()).isGate(_ieee), isFalse);
    });

    test('the constructor normalises an entry built in mixed case', () {
      const e = GateEntry(ieee: '0xABC', status: GateStatus.active);
      expect(HomeGates({'0xabc': e}).isGate('0xABC'), isTrue);
      expect(HomeGates({'x': e}).isGate('0xabc'), isTrue);
    });

    test('a duplicate ieee in the cache is distrusted, gate side kept', () {
      final gate = GateEntry.parse(_ieee, _gate())!.toJson();
      final removed = {'ieee': _ieee.toUpperCase(), 'status': 'removed'};
      for (final entries in [
        [gate, removed],
        [removed, gate],
      ]) {
        final g = HomeGates.decode(
          jsonEncode({'suspect': false, 'entries': entries}),
        );
        expect(g.suspect, isTrue);
        g.confirm();
        expect(g.isGate(_ieee), isTrue);
      }
    });

    test('an empty string cache is distrusted; a missing one is not', () {
      expect(HomeGates.decode('').suspect, isTrue);
      expect(HomeGates.decode(null).suspect, isFalse);
    });

    test('two constructor entries for one ieee: the gate side wins', () {
      final gate = GateEntry.parse(_ieee, _gate())!;
      const removed = GateEntry(ieee: _ieee, status: GateStatus.removed);
      expect(HomeGates({'a': gate, 'b': removed}).isGate(_ieee), isTrue);
      expect(HomeGates({'a': removed, 'b': gate}).isGate(_ieee), isTrue);
    });

    test('the constructor keys entries by their own ieee', () {
      final e = GateEntry.parse(_ieee, _gate())!;
      expect(HomeGates({'0XWRONG': e}).isGate(_ieee), isTrue);
    });

    test('a later tombstone wins over a gate for the same ieee', () {
      final g = HomeGates()
        ..apply(GateTopics.gate(_ieee), _gate())
        ..apply(
          GateTopics.gate(_ieee),
          jsonEncode({'v': 1, 'rev': 2, 'removed': true}),
        );
      expect(HomeGates.decode(g.encode()).isGate(_ieee), isFalse);
    });

    test('asSuspect is a distrusted copy', () {
      final g = HomeGates()..apply(GateTopics.gate(_ieee), _gate());
      final copy = g.asSuspect();
      expect(copy.suspect, isTrue);
      expect(copy.isGate('0x0000000000000009'), isTrue);
      expect(g.suspect, isFalse);
    });

    test('ieees compare case-insensitively', () {
      final g = HomeGates()
        ..apply(GateTopics.gate(_ieee.toUpperCase()), _gate());
      expect(g.isGate(_ieee), isTrue);
      expect(g.isGate(_ieee.toUpperCase()), isTrue);
    });

    test('null and list JSON are gates with presses off', () {
      expect(GateEntry.parse(_ieee, 'null')!.isGate, isTrue);
      expect(GateEntry.parse(_ieee, '[]')!.isGate, isTrue);
    });

    test(
      'an endpoint that is not an expose suffix makes the entry unreadable',
      () {
        for (final ep in ['1', 'default', '', 'L1', 7]) {
          final raw = jsonDecode(_gate()) as Map<String, Object?>
            ..['endpoint'] = ep;
          final e = GateEntry.parse(_ieee, jsonEncode(raw))!;
          expect(e.status, GateStatus.unknownVersion, reason: '$ep');
          expect(e.isGate, isTrue);
        }
        final raw = jsonDecode(_gate()) as Map<String, Object?>
          ..['endpoint'] = 'l2';
        expect(GateEntry.parse(_ieee, jsonEncode(raw))!.gate!.endpoint, 'l2');
      },
    );

    test('a bare-list cache is distrusted', () {
      expect(HomeGates.decode('[]').suspect, isTrue);
    });

    test('pressSeconds is clamped to 0.5-3 s', () {
      final raw = jsonDecode(_gate()) as Map<String, Object?>
        ..['pressSeconds'] = 60;
      expect(GateEntry.parse(_ieee, jsonEncode(raw))!.gate!.pressSeconds, 3);
    });
  });

  group('parseBridgeGroups', () {
    test('reads ids, names and lower-cased members', () {
      final groups = parseBridgeGroups(
        jsonEncode([
          {
            'id': 7,
            'friendly_name': 'Outside',
            'members': [
              {'ieee_address': '0x00124B0012345678', 'endpoint': 1},
            ],
          },
        ]),
      )!;
      expect(groups, hasLength(1));
      expect(groups.single.memberIeees, {_ieee});
    });

    test('an unreadable payload, group or member is null (groups unknown)', () {
      expect(parseBridgeGroups('nope'), isNull);
      expect(parseBridgeGroups('{}'), isNull);
      for (final members in [
        null,
        'x',
        {'a': 1},
      ]) {
        expect(
          parseBridgeGroups(
            jsonEncode([
              {'id': 1, 'friendly_name': 'G', 'members': members},
            ]),
          ),
          isNull,
          reason: '$members',
        );
      }
      expect(
        parseBridgeGroups(
          jsonEncode([
            {'id': 1, 'friendly_name': 'G'},
          ]),
        ),
        isNull,
      );
      expect(
        parseBridgeGroups(
          jsonEncode([
            {'id': 1, 'friendly_name': 'G', 'members': []},
          ]),
        ),
        hasLength(1),
      );
      expect(
        parseBridgeGroups(
          jsonEncode([
            {'id': 'x'},
          ]),
        ),
        isNull,
      );
      expect(
        parseBridgeGroups(
          jsonEncode([
            {
              'id': 1,
              'friendly_name': 'G',
              'members': [
                {'ieee': 1},
              ],
            },
          ]),
        ),
        isNull,
      );
    });
  });

  group('GateMatcher', () {
    final gates = HomeGates()
      ..apply(GateTopics.gate(_ieee), _gate(name: 'Front/Gate'));
    const lamp = '0x0000000000000002';
    final devices = {
      'Front/Gate': _ieee,
      'Lamp': lamp,
      'Front': '0x0000000000000003',
    };
    final groups = [
      const Z2mGroup(id: 7, friendlyName: 'Outside', memberIeees: {_ieee}),
      const Z2mGroup(id: 8, friendlyName: 'Lights', memberIeees: {lamp}),
      const Z2mGroup(id: 9, friendlyName: 'Lamp/Outside', memberIeees: {_ieee}),
    ];
    GateMatcher m({
      Map<String, String>? byName,
      List<Z2mGroup>? g,
      String base = 'zigbee2mqtt',
      HomeGates? gatesIn,
    }) => GateMatcher(
      base: base,
      gates: gatesIn ?? gates,
      ieeeByName: byName,
      groups: g,
    );

    test('by name, endpoint form, ieee form and set/attr form', () {
      final matcher = m(byName: devices, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/l1/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/$_ieee/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/$_ieee/l1/set'), isTrue);
      expect(
        matcher.targetsGate('zigbee2mqtt/${_ieee.toUpperCase()}/set'),
        isTrue,
      );
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set/state'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set/'), isTrue);
    });

    test('by group name or id when the group contains the gate', () {
      final matcher = m(byName: devices, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Outside/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/7/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/Outside/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Lights/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/8/set'), isFalse);
    });

    test('a renamed gate is caught by its new name from bridge/devices', () {
      final matcher = m(byName: {'Driveway': _ieee, 'Lamp': lamp}, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Driveway/set'), isTrue);
    });

    test('other devices, prefixes and non-set topics pass', () {
      final matcher = m(
        byName: {...devices, 'Front/Gateway': '0x0000000000000004'},
        g: groups,
      );
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gateway/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Front/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/l2/set'), isFalse);
      // A state topic (no /set) is a forged state: refused.
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Door sensor'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/availability'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/get'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/get/state'), isFalse);
      // Another Zigbee2MQTT on the same broker: other names pass.
      expect(matcher.targetsGate('other/Lamp/set'), isFalse);
      expect(matcher.targetsGate('other/Front/Gate/state'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/bridgeX/Lamp/set'), isFalse);
    });

    test("a gate's command under another base is refused", () {
      final matcher = m(byName: devices, g: groups);
      // The gate's Zigbee2MQTT may not be the base of the Home's first
      // dashboard (two on one broker).
      expect(matcher.targetsGate('other/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('z2m_b/Front/Gate/l1/set'), isTrue);
      expect(matcher.targetsGate('z2m_b/Front/Gate/set/state'), isTrue);
      expect(matcher.targetsGate('z2m_b/${_ieee.toUpperCase()}/set'), isTrue);
    });

    test('an unknown target, or a missing list, is refused', () {
      expect(
        m(byName: devices, g: groups).targetsGate('zigbee2mqtt/Nope/set'),
        isTrue,
      );
      // No group list: an unknown target could be a group with the gate.
      expect(m(byName: devices).targetsGate('zigbee2mqtt/Outside/set'), isTrue);
      expect(m(byName: devices).targetsGate('zigbee2mqtt/Lamp/set'), isFalse);
      // No device list: only the gates' own names are known.
      expect(m().targetsGate('zigbee2mqtt/Lamp/set'), isTrue);
      expect(m().targetsGate('zigbee2mqtt/Front/Gate/set'), isTrue);
    });

    test('every endpoint form of a gate device is refused', () {
      final raw = jsonDecode(_gate(name: 'Relay')) as Map<String, Object?>
        ..['endpoint'] = 'l2';
      final g = HomeGates()..apply(GateTopics.gate(_ieee), jsonEncode(raw));
      final matcher = m(byName: {'Relay': _ieee}, g: const [], gatesIn: g);
      for (final t in [
        'Relay/l1/set',
        'Relay/l2/set',
        'Relay/2/set',
        'Relay/default/set',
        'Relay/l1/set/state_l2',
        'Relay/set',
      ]) {
        expect(matcher.targetsGate('zigbee2mqtt/$t'), isTrue, reason: t);
      }
    });

    test('the first /set splits the topic, as Zigbee2MQTT does', () {
      final matcher = m(byName: devices, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/set/set'), isFalse);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set/x/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/bridgeX/set'), isFalse);
    });

    test('base topics with slashes, or a trailing slash, are normalised', () {
      expect(
        m(
          base: 'zigbee2mqtt/',
          byName: devices,
          g: groups,
        ).targetsGate('zigbee2mqtt/Front/Gate/set'),
        isTrue,
      );
      expect(
        m(
          base: 'home/z2m',
          byName: devices,
          g: groups,
        ).targetsGate('home/z2m/Front/Gate/set'),
        isTrue,
      );
    });

    test('a suspect cache refuses every device', () {
      final matcher = m(
        byName: devices,
        g: groups,
        gatesIn: HomeGates.decode('garbage'),
      );
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/set'), isTrue);
    });

    test(
      'without the group list, a slashed group under a device is refused',
      () {
        expect(
          m(byName: devices).targetsGate('zigbee2mqtt/Lamp/x/set'),
          isTrue,
        );
      },
    );

    test('a non-gate group endpoint form is refused (deliberately)', () {
      expect(
        m(byName: devices, g: groups).targetsGate('zigbee2mqtt/Lights/l1/set'),
        isTrue,
      );
    });

    test('an empty base refuses everything in a Home with gates', () {
      expect(
        m(
          base: '',
          byName: devices,
          g: groups,
        ).targetsGate('zigbee2mqtt/Lamp/set'),
        isTrue,
      );
    });

    test('the ieee form wins over a device named like an ieee', () {
      final matcher = m(byName: {_ieee: lamp, 'Front/Gate': _ieee}, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/$_ieee/set'), isTrue);
    });

    test('pre-1.38 Zigbee2MQTT splits at the first /set anywhere', () {
      final matcher = m(byName: devices, g: groups);
      for (final t in [
        'Front/Gate/settings',
        'Front/Gate/setfoo',
        'Front/Gate/set_x',
        'Front/Gate/l2/settings',
      ]) {
        expect(matcher.targetsGate('zigbee2mqtt/$t'), isTrue, reason: t);
      }
      expect(matcher.targetsGate('zigbee2mqtt/Lamp/get'), isFalse);
    });

    test('a base with spaces is kept as is', () {
      expect(
        m(
          base: 'my z2m',
          byName: devices,
          g: groups,
        ).targetsGate('my z2m/Front/Gate/set'),
        isTrue,
      );
    });

    test("the Engine's gate name counts even if bridge/devices is stale", () {
      final matcher = m(byName: {'Old name': _ieee, 'Lamp': lamp}, g: groups);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Front/Gate/l1/set'), isTrue);
    });

    test('every bridge request is refused while there are gates', () {
      final matcher = m(byName: devices, g: groups);
      for (final t in [
        'zigbee2mqtt/bridge/request/action',
        'zigbee2mqtt/bridge/request/Action',
        'zigbee2mqtt/bridge/request/ACTION',
        'zigbee2mqtt/bridge/request/extension/save',
        'zigbee2mqtt/bridge/request/converter/save',
        'zigbee2mqtt/bridge/request/permit_join',
        'zigbee2mqtt/Lamp/zigbee2mqtt/bridge/request/action',
      ]) {
        expect(matcher.targetsGate(t), isTrue, reason: t);
      }
      // Zigbee2MQTT 1.x legacy API (on by default before 2.0).
      for (final t in [
        'zigbee2mqtt/bridge/bind/Remote',
        'zigbee2mqtt/bridge/unbind/Remote',
        'zigbee2mqtt/bridge/group/Lights/add',
        'zigbee2mqtt/bridge/config/rename',
        'zigbee2mqtt/bridge/config/device_options',
        'zigbee2mqtt/bridge/config/remove',
        'zigbee2mqtt/bridge/ota_update/update',
        'zigbee2mqtt/Lamp/zigbee2mqtt/bridge/config/rename',
      ]) {
        expect(matcher.targetsGate(t), isTrue, reason: t);
      }
      // Even a read-only bridge topic: no scene publishes there.
      expect(matcher.targetsGate('zigbee2mqtt/bridge/devices'), isTrue);
      final none = GateMatcher(base: 'zigbee2mqtt', gates: HomeGates());
      expect(none.targetsGate('zigbee2mqtt/bridge/request/action'), isFalse);
    });

    test("ZigDash's own topics are refused while there are gates", () {
      final matcher = m(byName: devices, g: groups);
      for (final t in [
        GateTopics.gate(_ieee),
        GateTopics.press(_ieee),
        GateTopics.mark(_ieee),
        GateTopics.pin,
        'zigdash/automations/rules/r1',
        'zigdash/remote/set',
      ]) {
        expect(matcher.targetsGate(t), isTrue, reason: t);
      }
      final none = GateMatcher(base: 'zigbee2mqtt', gates: HomeGates());
      expect(none.targetsGate(GateTopics.gate(_ieee)), isFalse);
    });

    test('state topics of devices named with /get or /set are refused', () {
      final matcher = m(
        byName: {
          ...devices,
          'hall/get/door': '0x0000000000000005',
          'Door': '0x0000000000000006',
          'Door/settings': '0x0000000000000007',
        },
        g: groups,
      );
      expect(matcher.targetsGate('zigbee2mqtt/hall/get/door'), isTrue);
      expect(matcher.targetsGate('zigbee2mqtt/Door/settings'), isTrue);
    });

    test('an upper-case ieee is a friendly name, as in Zigbee2MQTT', () {
      // A gate named like an upper-case ieee, and a lamp with that ieee.
      const shouty = '0X00124B0000000001';
      final g = HomeGates()..apply(GateTopics.gate(_ieee), _gate(name: shouty));
      final matcher = m(
        byName: {shouty: _ieee, 'Lamp': '0x00124b0000000001'},
        g: groups,
        gatesIn: g,
      );
      expect(matcher.targetsGate('zigbee2mqtt/$shouty/set'), isTrue);
      expect(
        matcher.targetsGate('zigbee2mqtt/0x00124b0000000001/set'),
        isFalse,
      );
    });

    test('a base that is not a valid pattern never crashes, refuses', () {
      final matcher = m(base: 'home(z2m', byName: devices, g: groups);
      expect(matcher.targetsGate('other/Lamp/set'), isTrue);
      expect(matcher.targetsGate('home(z2m/Front/Gate/set'), isTrue);
    });

    test('a base with regex characters matches as Zigbee2MQTT does', () {
      final matcher = m(base: 'home.z2m', byName: devices, g: groups);
      expect(matcher.targetsGate('homeXz2m/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('home.z2m/Front/Gate/set'), isTrue);
      expect(matcher.targetsGate('homeXz2m/Lamp/set'), isFalse);
    });

    test('a Home with no gates matches nothing', () {
      final none = GateMatcher(base: 'zigbee2mqtt', gates: HomeGates());
      expect(none.targetsGate('zigbee2mqtt/Front/Gate/set'), isFalse);
    });
  });
}
