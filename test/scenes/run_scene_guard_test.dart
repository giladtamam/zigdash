import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/scenes/models/scene.dart';
import 'package:zigdash/features/scenes/scenes_providers.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

class _NoSink implements AnalyticsSink {
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) {}
}

/// Connects when [answer] is completed.
class _SlowClient extends mc.MqttClient {
  _SlowClient() : super.withPort('x', 'cid', 1883);

  final answer = Completer<void>();
  final _status = mc.MqttClientConnectionStatus();

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) async {
    await answer.future;
    _status.state = mc.MqttConnectionState.connected;
    return _status;
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
}

class _Recording extends MqttManager {
  _Recording(_SlowClient client)
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (c, id, {host}) => client,
      );

  final published = <String>[];

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) => published.add(topic);
}

final _scene = Scene(
  id: 's1',
  connectionId: 'c1',
  name: 'Evening',
  iconCodepoint: Icons.auto_awesome.codePoint,
  colorSeed: 0xFF3B82F6,
  actions: SceneAction.encodeList(const [
    SceneAction(
      setTopic: 'zigbee2mqtt/lamp/set',
      payload: '{"state":"TOGGLE"}',
    ),
  ]),
  sortOrder: 0,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  testWidgets('a scene tapped twice while reconnecting runs once', (
    tester,
  ) async {
    final client = _SlowClient();
    final mgr = _Recording(client);
    addTearDown(mgr.dispose);
    mgr.connect();
    final results = <SceneRun?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mqttManagerProvider.overrideWith((ref, _) async => mgr),
          homeGateGuardProvider.overrideWith(
            (ref, _) async => HomeGateGuard.fixed(HomeGates(), mgr: mgr),
          ),
          analyticsProvider.overrideWithValue(
            Analytics(_NoSink(), enabled: false),
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () async =>
                  results.add(await runScene(ref, 'c1', _scene)),
              child: const Text('Run'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Run'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Run'));
    await tester.pump(const Duration(seconds: 1));
    expect(results, [null], reason: 'the second tap is dropped at once');
    client.answer.complete();
    await tester.pump();
    await tester.pump();
    expect(results, [null, (sent: 1, skipped: 0)]);
    expect(mgr.published, ['zigbee2mqtt/lamp/set']);
  });
}
