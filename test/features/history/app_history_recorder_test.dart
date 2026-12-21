import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/history/app_history_recorder.dart';
import 'package:zigdash/features/history/history_config.dart';
import 'package:zigdash/features/history/history_service.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// A broker in memory: subscriptions by exact topic or `+` pattern.
class _Broker extends MqttManager {
  _Broker({ConnectionTransport transport = ConnectionTransport.mqtt})
    : super(
        config: BrokerConfig(
          id: 'c1',
          host: 'localhost',
          port: 1883,
          protocol: MqttProtocol.tcp,
          transport: transport,
        ),
        password: '',
      );

  /// Every pattern asked for.
  final subscribed = <String>[];

  final published = <String, String>{};
  final _streams = <String, StreamController<MqttRxMessage>>{};

  @override
  bool get isConnected => true;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    subscribed.add(pattern);
    return (_streams[pattern] ??= StreamController<MqttRxMessage>.broadcast())
        .stream;
  }

  @override
  void unsubscribe(String pattern) {}

  @override
  void publishRaw(
    String topic,
    String payload, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) => published[topic] = payload;

  void send(String topic, String payload) {
    for (final e in _streams.entries) {
      final p = e.key.split('/'), t = topic.split('/');
      final match =
          p.length == t.length &&
          [
            for (var i = 0; i < p.length; i++) p[i] == '+' || p[i] == t[i],
          ].every((x) => x);
      if (match) {
        e.value.add(
          MqttRxMessage(
            topic: topic,
            payload: payload,
            receivedAt: DateTime(2026),
            connectionGeneration: 0,
          ),
        );
      }
    }
  }
}

void main() {
  late _Broker broker;
  late DateTime now;

  final config = encodeHistoryConfig(
    home: 'Home',
    base: 'zigbee2mqtt',
    timeZone: 'UTC',
    readings: const [
      HistoryReading(
        ieee: '0xa1',
        path: 'temperature',
        topic: 'zigbee2mqtt/Living room',
        unit: '°C',
      ),
    ],
  );

  Future<void> pump(
    WidgetTester tester, {
    required bool on,
    ConnectionTransport transport = ConnectionTransport.mqtt,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (on) 'history_record_here_c1': true,
    });
    final prefs = await SharedPreferences.getInstance();
    broker = _Broker(transport: transport);
    now = DateTime(2026, 10, 17, 10, 1);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => broker),
          historyRetainedConfigProvider.overrideWith(
            (ref, _) => Stream.value(config),
          ),
          historyRecorderNowProvider.overrideWithValue(() => now),
        ],
        child: const AppHistoryRecorder(connectionId: 'c1'),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('off: records nothing and says nothing', (tester) async {
    await pump(tester, on: false);
    broker.send('zigbee2mqtt/Living room', '{"temperature": 21}');
    await tester.pump(const Duration(minutes: 20));
    expect(broker.published, isEmpty);
  });

  testWidgets("on, on a home through Zigbee2MQTT's page (a switch kept from "
      'before): nothing is said, asked or left running', (tester) async {
    await pump(tester, on: true, transport: ConnectionTransport.z2mPage);
    broker.send('zigbee2mqtt/Living room', '{"temperature": 21}');
    await tester.pump(const Duration(minutes: 20));
    expect(broker.published, isEmpty);
    expect(broker.subscribed, isEmpty);
    // No timer is left: the test would fail on one still pending.
  });

  testWidgets('on: the heartbeat, then day records as slots close', (
    tester,
  ) async {
    await pump(tester, on: true);
    expect(broker.published[historyBridgeTopic], 'online');

    broker.send('zigbee2mqtt/Living room', '{"temperature": 21}');
    now = DateTime(2026, 10, 17, 10, 7);
    broker.send('zigbee2mqtt/Living room', '{"temperature": 22}');
    await tester.pump();

    now = DateTime(2026, 10, 17, 10, 16);
    await tester.pump(const Duration(minutes: 1));
    final record =
        broker.published['zigdash/history/0xa1/temperature/2026-10-17'];
    expect(record, isNotNull);
    expect((jsonDecode(record!) as Map)['b'], [
      [40, 21.5, 21.0, 22.0],
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('switched off: the open slot is kept, the heartbeat says '
      'offline', (tester) async {
    await pump(tester, on: true);
    broker.send('zigbee2mqtt/Living room', '{"temperature": 20}');
    await tester.pump();
    now = DateTime(2026, 10, 17, 10, 16);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppHistoryRecorder)),
    );
    await container.read(historyRecordHereProvider('c1').notifier).set(false);
    await tester.pump();
    expect(broker.published[historyBridgeTopic], 'offline');
    expect(
      broker.published['zigdash/history/0xa1/temperature/2026-10-17'],
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
