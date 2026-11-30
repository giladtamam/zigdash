import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/services/auto_close_config_publisher.dart';
import 'package:zigdash/features/panels/services/automation_config_publisher.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

// Auto-close and schedule tiles are run by Node-RED on the hub, with no tap
// to check: their config never reaches the hub when it could switch a gate
// (docs/design/gate-press.md §3.3).

const _gateIeee = '0x00124b0012345678';
const _lampIeee = '0x00124b00aaaaaaaa';

/// Connected; replays the Home's retained lists; records publishes.
class _Broker extends MqttManager {
  _Broker()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final published = <String>[];

  static final _lists = {
    'zigbee2mqtt/bridge/devices': jsonEncode([
      {'friendly_name': 'Lamp', 'ieee_address': _lampIeee, 'type': 'Router'},
      {'friendly_name': 'Gate', 'ieee_address': _gateIeee, 'type': 'Router'},
    ]),
    'zigbee2mqtt/bridge/groups': jsonEncode([]),
  };

  @override
  bool get isConnected => true;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final payload = _lists[pattern];
    if (payload == null) return const Stream.empty();
    return Stream.value(
      MqttRxMessage(
        topic: pattern,
        payload: payload,
        receivedAt: DateTime(2026, 11, 30),
        connectionGeneration: 1,
      ),
    );
  }

  @override
  void unsubscribe(String pattern) {}

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) => published.add(topic);
}

HomeGates _withGate() => HomeGates()
  ..apply(
    GateTopics.gate(_gateIeee),
    jsonEncode({
      'v': 1,
      'rev': 1,
      'ieee': _gateIeee,
      'name': 'Gate',
      'input': 'step',
      'kind': 'relay',
    }),
  );

({ProviderContainer c, _Broker mgr}) _home({
  HomeGates? gates,
  bool guardFails = false,
}) {
  final mgr = _Broker();
  final c = ProviderContainer(
    overrides: [
      mqttManagerProvider('c1').overrideWith((ref) async => mgr),
      homeGateGuardProvider.overrideWith(
        (ref, _) async => guardFails
            ? throw StateError('prefs')
            : HomeGateGuard.fixed(gates ?? HomeGates(), mgr: mgr),
      ),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
      baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
    ],
  );
  addTearDown(c.dispose);
  addTearDown(mgr.dispose);
  return (c: c, mgr: mgr);
}

Future<HubConfigPublish> _schedule(
  ProviderContainer c,
  String target, {
  bool enabled = true,
}) => c
    .read(automationConfigPublisherProvider)
    .publishConfig(
      connectionId: 'c1',
      panelId: 'p1',
      name: 'Morning',
      target: target,
      config: ScheduleConfig(enabled: enabled),
    );

Future<HubConfigPublish> _autoClose(ProviderContainer c, String target) => c
    .read(autoCloseConfigPublisherProvider)
    .publishConfig(
      connectionId: 'c1',
      panelId: 'p2',
      name: 'Close',
      triggerTopic: 'zigbee2mqtt/Contact',
      target: target,
      config: AutoCloseConfig(),
    );

void main() {
  test('a Home with no gates sends as before', () async {
    final h = _home();
    expect(await _schedule(h.c, 'zigbee2mqtt/Gate/set'), HubConfigPublish.sent);
    expect(
      await _autoClose(h.c, 'zigbee2mqtt/Gate/set'),
      HubConfigPublish.sent,
    );
    expect(h.mgr.published, hasLength(2));
  });

  test('a schedule or auto-close that switches a gate is not sent', () async {
    final h = _home(gates: _withGate());
    expect(
      await _schedule(h.c, 'zigbee2mqtt/Gate/set'),
      HubConfigPublish.reachesGate,
    );
    expect(
      await _autoClose(h.c, 'zigbee2mqtt/Gate/set'),
      HubConfigPublish.reachesGate,
    );
    expect(h.mgr.published, isEmpty);
  });

  test('a lamp schedule in a gate Home is sent', () async {
    final h = _home(gates: _withGate());
    expect(await _schedule(h.c, 'zigbee2mqtt/Lamp/set'), HubConfigPublish.sent);
    expect(h.mgr.published, [AutomationConfigPublisher.configTopic('p1')]);
  });

  test('turning a gate schedule off always goes: it stops the hub', () async {
    final h = _home(gates: _withGate());
    expect(
      await _schedule(h.c, 'zigbee2mqtt/Gate/set', enabled: false),
      HubConfigPublish.sent,
    );
  });

  test('when the gate check can not run, nothing is sent', () async {
    final h = _home(guardFails: true);
    expect(
      await _schedule(h.c, 'zigbee2mqtt/Lamp/set'),
      HubConfigPublish.notChecked,
    );
    expect(h.mgr.published, isEmpty);
  });
}
