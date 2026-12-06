// The device read's connect budget: the retained-message window for a
// broker, the longer Home Assistant budget for a home connected through
// Home Assistant (a token exchange, TLS, the sign-in and a probe).

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/onboarding/setup/z2m_probe.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';

/// Connects after [delay], then says nothing.
class _SlowClient extends mc.MqttClient {
  _SlowClient(this.delay) : super('x', 'x');
  final Duration delay;
  final _status = mc.MqttClientConnectionStatus();
  final _updates =
      StreamController<List<mc.MqttReceivedMessage<mc.MqttMessage>>>();
  int? budgetSeen;

  void say(String topic, String text) {
    final payload = (mc.MqttClientPayloadBuilder()..addString(text)).payload!;
    _updates.add([
      mc.MqttReceivedMessage(topic, mc.MqttPublishMessage()..toTopic(topic)..publishData(payload)),
    ]);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      _updates.stream;

  @override
  void logging({required bool on, bool logPayloads = true}) {}

  @override
  Future<mc.MqttClientConnectionStatus?> connect([
    String? username,
    String? password,
  ]) async {
    budgetSeen = connectTimeoutPeriod;
    await Future<void>.delayed(delay);
    _status.state = mc.MqttConnectionState.connected;
    return _status;
  }

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
}

void main() {
  BrokerConfig config(ConnectionTransport transport, {String? username}) => BrokerConfig(
    username: username,
    id: 'c',
    host: 'h',
    port: 1,
    protocol: MqttProtocol.tcp,
    transport: transport,
  );

  test('a broker connect is bounded by the window', () async {
    late _SlowClient client;
    final fetcher = Z2mProbeFetcher(
      window: const Duration(milliseconds: 1200),
      clientFactory: (c, id, {host}) =>
          client = _SlowClient(const Duration(milliseconds: 1500)),
    );
    final result = await fetcher.fetch(
      config(ConnectionTransport.mqtt),
      '',
      'z',
    );
    expect(result.detected, isFalse);
    expect(result.noConnection, isTrue);
    // mqtt_client clamps periods under a second, hence a window over it.
    expect(client.budgetSeen, 1200);
  });

  test('a login gets the time a slow broker needs', () async {
    late _SlowClient client;
    final fetcher = Z2mProbeFetcher(
      window: const Duration(milliseconds: 1200),
      clientFactory: (c, id, {host}) =>
          client = _SlowClient(const Duration(milliseconds: 1500)),
    );
    final result = await fetcher.fetch(config(ConnectionTransport.mqtt, username: 'u'), 'p', 'z');
    expect(client.budgetSeen, loginConnectTimeoutMs);
    expect(result.noConnection, isFalse);
  });

  test('another base topic as long as ours is not ours', () async {
    late _SlowClient client;
    final fetcher = Z2mProbeFetcher(
      window: const Duration(milliseconds: 1200),
      clientFactory: (c, id, {host}) => client = _SlowClient(Duration.zero),
    );
    final result = fetcher.fetch(config(ConnectionTransport.mqtt), '', 'zigbee2mqtt');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    client.say('home/zigbee/bridge/state', 'online');
    final r = await result;
    expect(r.detected, isFalse);
    expect(r.otherBases, ['home/zigbee']);
  });

  for (final (why, said, bases) in [
    (
      "ZigDash's own heartbeats are no Zigbee2MQTT",
      {
        'zigdash/alerts/bridge/state': 'online',
        'zigdash/history/bridge/state': 'online',
      },
      <String>[],
    ),
    (
      'one that runs goes before one that is offline',
      {'a/bridge/state': '{"state":"offline"}', 'b/bridge/state': '{"state":"online"}'},
      ['b'],
    ),
    (
      'ours is there: an offline one is nothing to try',
      {'z/bridge/state': '{"state":"offline"}', 'a/bridge/state': '{"state":"offline"}'},
      <String>[],
    ),
    (
      'something else on such a topic is no Zigbee2MQTT',
      {'a/bridge/state': 'connected', 'b/bridge/state': '{"status":"ok"}', 'c/bridge/state': ''},
      <String>[],
    ),
    (
      'nothing else: the offline one',
      {'a/bridge/state': '{"state":"offline"}'},
      ['a'],
    ),
  ]) {
    test('other base topics: $why', () async {
      late _SlowClient client;
      final fetcher = Z2mProbeFetcher(
        window: const Duration(milliseconds: 1200),
        clientFactory: (c, id, {host}) => client = _SlowClient(Duration.zero),
      );
      final result = fetcher.fetch(config(ConnectionTransport.mqtt), '', 'z');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      said.forEach(client.say);
      expect((await result).otherBases, bases);
    });
  }

  for (final (said, offline) in [
    (['{"state":"offline"}'], true),
    (['offline'], true),
    (['{"state":"online"}'], false),
    // It came back during the check.
    (['{"state":"offline"}', '{"state":"online"}'], false),
  ]) {
    test('bridge/state $said: offline $offline', () async {
      late _SlowClient client;
      final fetcher = Z2mProbeFetcher(
        window: const Duration(milliseconds: 1200),
        clientFactory: (c, id, {host}) => client = _SlowClient(Duration.zero),
      );
      final result = fetcher.fetch(config(ConnectionTransport.mqtt), '', 'z');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final s in said) {
        client.say('z/bridge/state', s);
      }
      final r = await result;
      expect((r.detected, r.offline), (true, offline));
    });
  }

  test(
    'through Home Assistant the connect gets its own, longer budget',
    () async {
      late _SlowClient client;
      final fetcher = Z2mProbeFetcher(
        window: const Duration(milliseconds: 1200),
        clientFactory: (c, id, {host}) =>
            client = _SlowClient(const Duration(milliseconds: 1500)),
      );
      final result = await fetcher.fetch(
        config(ConnectionTransport.homeAssistant),
        'refresh:x',
        'z',
      );
      // Connected (after 1.5 s, within 12 s), then the window passed with
      // nothing retained: not detected, but not a connect failure.
      expect(client.budgetSeen, homeAssistantConnectTimeoutMs);
      expect(
        client.connectionStatus?.state,
        mc.MqttConnectionState.disconnected,
      );
      expect(result.detected, isFalse);
    },
  );
}
