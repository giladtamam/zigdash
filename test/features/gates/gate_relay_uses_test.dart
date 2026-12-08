import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_matcher.dart';
import 'package:zigdash/features/gates/gate_relay_uses.dart';

const _relay = '0xA4C1380000000001';
const _lamp = '0xa4c1380000000002';

Automation _rule(
  String name,
  EngineCommand c, {
  ActionKind kind = ActionKind.device,
}) => Automation(
  id: name,
  name: name,
  enabled: true,
  trigger: const TimeTrigger(at: '07:00', days: [1]),
  action: AutomationAction(kind: kind, commands: [c]),
);

RelayUses _uses({
  Iterable<Automation> rules = const [],
  Iterable<({String name, String target})> autoCloses = const [],
  Iterable<({String name, String target})> schedules = const [],
  List<Z2mGroup> groups = const [],
  String base = 'zigbee2mqtt',
}) => relayUses(
  ieee: _relay,
  name: 'Gate',
  base: base,
  ieeeByName: {'Gate': _relay.toLowerCase(), 'Lamp': _lamp},
  groups: groups,
  rules: rules,
  autoCloses: autoCloses,
  schedules: schedules,
)!;

void main() {
  test('a rule that switches the relay by ieee, name or gang blocks it', () {
    final uses = _uses(
      rules: [
        _rule(
          'By ieee',
          const EngineCommand(ieee: _relay, payload: {'state': 'ON'}),
        ),
        _rule(
          'By name',
          const EngineCommand(
            topic: 'zigbee2mqtt/Gate/set',
            payload: {'state': 'ON'},
          ),
        ),
        _rule(
          'By gang',
          const EngineCommand(
            topic: 'zigbee2mqtt/Gate/l2/set',
            payload: {'state': 'ON'},
          ),
        ),
        _rule(
          'Lamp',
          const EngineCommand(ieee: _lamp, payload: {'state': 'ON'}),
        ),
        _rule(
          'Lamp topic',
          const EngineCommand(
            topic: 'zigbee2mqtt/Lamp/set',
            payload: {'state': 'ON'},
          ),
        ),
      ],
    );
    expect(uses.rules, ['By ieee', 'By name', 'By gang']);
    expect(uses.usedByRule, isTrue);
    expect(uses.inGroup, isFalse);
  });

  test('a rule that runs a scene with the relay blocks it too', () {
    // The hub keeps the scene's commands in the rule.
    final uses = _uses(
      rules: [
        _rule(
          'Scene',
          const EngineCommand(ieee: _relay, payload: {'state': 'ON'}),
          kind: ActionKind.scene,
        ),
        _rule(
          'Lamp scene',
          const EngineCommand(ieee: _lamp, payload: {'state': 'ON'}),
          kind: ActionKind.scene,
        ),
      ],
    );
    expect(uses.rules, ['Scene']);
  });

  test('a topic the Engine never sends does not block', () {
    final uses = _uses(
      rules: [
        _rule(
          'Not set',
          const EngineCommand(
            topic: 'zigbee2mqtt/Gate',
            payload: {'state': 'ON'},
          ),
        ),
        _rule(
          'Other base',
          const EngineCommand(
            topic: 'other/Gate/set',
            payload: {'state': 'ON'},
          ),
        ),
      ],
    );
    expect(uses.rules, isEmpty);
    expect(uses.usedByRule, isFalse);
  });

  test('an ieee field the Engine resolves as a name or group counts', () {
    final uses = _uses(
      groups: [
        Z2mGroup(
          id: 7,
          friendlyName: 'Outside',
          memberIeees: {_relay.toLowerCase()},
        ),
      ],
      rules: [
        _rule(
          'Name',
          const EngineCommand(ieee: 'Gate', payload: {'state': 'ON'}),
        ),
        _rule(
          'Group',
          const EngineCommand(ieee: 'Outside', payload: {'state': 'ON'}),
        ),
        _rule(
          'Lamp',
          const EngineCommand(ieee: 'Lamp', payload: {'state': 'ON'}),
        ),
      ],
    );
    expect(uses.rules, ['Name', 'Group']);
  });

  test('with no base known, every topic rule counts', () {
    final uses = _uses(
      base: '',
      rules: [
        _rule(
          'Topic',
          const EngineCommand(topic: 'z2m/Lamp/set', payload: {'state': 'ON'}),
        ),
      ],
    );
    expect(uses.rules, ['Topic']);
  });

  test('without the device or group list it can not be told', () {
    RelayUses? uses({Map<String, String>? byName, List<Z2mGroup>? groups}) =>
        relayUses(
          ieee: _relay,
          name: 'Gate',
          base: 'zigbee2mqtt',
          ieeeByName: byName,
          groups: groups,
        );
    expect(uses(groups: const []), isNull);
    expect(uses(byName: const {}), isNull);
    expect(uses(byName: const {}, groups: const []), isNotNull);
  });

  test('an auto-close or schedule that switches the relay blocks it', () {
    final uses = _uses(
      autoCloses: [
        (name: 'Gate close', target: 'zigbee2mqtt/Gate/set'),
        (name: 'Lamp close', target: 'zigbee2mqtt/Lamp/set'),
      ],
      schedules: [(name: 'Morning', target: 'zigbee2mqtt/$_relay/set')],
    );
    expect(uses.autoCloses, ['Gate close']);
    expect(uses.schedules, ['Morning']);
    expect(uses.usedByRule, isTrue);
  });

  test(
    'a group with the relay blocks it, by group name or id in a rule too',
    () {
      final groups = [
        Z2mGroup(
          id: 7,
          friendlyName: 'Outside',
          memberIeees: {_relay.toLowerCase(), _lamp},
        ),
        const Z2mGroup(id: 8, friendlyName: 'Lamps', memberIeees: {_lamp}),
      ];
      final uses = _uses(
        groups: groups,
        rules: [
          _rule(
            'Group',
            const EngineCommand(
              topic: 'zigbee2mqtt/Outside/set',
              payload: {'state': 'ON'},
            ),
          ),
          _rule(
            'Group id',
            const EngineCommand(
              topic: 'zigbee2mqtt/7/set',
              payload: {'state': 'ON'},
            ),
          ),
          _rule(
            'Lamps',
            const EngineCommand(
              topic: 'zigbee2mqtt/Lamps/set',
              payload: {'state': 'ON'},
            ),
          ),
        ],
      );
      expect(uses.groups, ['Outside']);
      expect(uses.inGroup, isTrue);
      expect(uses.rules, ['Group', 'Group id']);
    },
  );

  test('nothing uses a relay alone', () {
    final uses = _uses(
      rules: [
        _rule(
          'Lamp',
          const EngineCommand(ieee: _lamp, payload: {'state': 'ON'}),
        ),
      ],
    );
    expect(uses.usedByRule, isFalse);
    expect(uses.inGroup, isFalse);
  });

  test('parseAutomationConfig reads the name and target', () {
    expect(
      parseAutomationConfig('{"name":"Close","target":"zigbee2mqtt/Gate/set"}'),
      (name: 'Close', target: 'zigbee2mqtt/Gate/set'),
    );
    // No name: the target stands in.
    expect(parseAutomationConfig('{"target":"zigbee2mqtt/Gate/set"}'), (
      name: 'zigbee2mqtt/Gate/set',
      target: 'zigbee2mqtt/Gate/set',
    ));
    expect(parseAutomationConfig(''), isNull);
    expect(parseAutomationConfig('not json'), isNull);
    expect(parseAutomationConfig('{"name":"x"}'), isNull);
    expect(parseAutomationConfig('{"target":""}'), isNull);
  });

  test('reservedTopic is ZigDash and the bridge only', () {
    final m = GateMatcher(
      base: 'zigbee2mqtt',
      gates: HomeGates({
        _lamp: const GateEntry(
          ieee: _lamp,
          status: GateStatus.active,
          gate: Gate(ieee: _lamp, name: 'Lamp'),
        ),
      }),
    );
    expect(m.reservedTopic('zigdash/gates/0x1'), isTrue);
    expect(m.reservedTopic('zigbee2mqtt/bridge/request/permit_join'), isTrue);
    expect(m.reservedTopic('ZIGBEE2MQTT/Bridge/request/x'), isTrue);
    expect(m.reservedTopic('zigbee2mqtt/Lamp/set'), isFalse);
    expect(m.reservedTopic('other/thing'), isFalse);
  });
}
