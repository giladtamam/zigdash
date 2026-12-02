import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/hub_clock.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/relay_mqtt_client.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';

final _home = RemoteHome(
  homeId: 'h1',
  url: 'wss://relay.test/mqtt',
  username: 'u',
  password: 'p',
  key: Uint8List.fromList(List.generate(32, (i) => i)),
);

/// The relay's MQTT-over-WebSocket connection, played by the test.
class _Transport extends mc.MqttClient {
  _Transport() : super.withPort('wss://relay.test', 'cid', 443);

  final _status = mc.MqttClientConnectionStatus();
  final _updates =
      StreamController<
        List<mc.MqttReceivedMessage<mc.MqttMessage>>
      >.broadcast();
  final sent = <(String, Uint8List)>[];

  /// What the phone sealed, opened with the Home's key.
  List<Map<String, Object?>> get opened => [
    for (final (_, bytes) in sent) RemoteSeal.unseal(_home.key, bytes)!,
  ];

  /// A sealed message from the hub on `homes/<id>/s/…`.
  void hubSays(Map<String, Object?> inner, {bool retain = false}) {
    final data = typed.Uint8Buffer()..addAll(RemoteSeal.seal(_home.key, inner));
    final message = mc.MqttPublishMessage()
        .toTopic('${_home.prefix}/s/abc')
        .publishData(data);
    if (retain) message.setRetain(state: true);
    _updates.add([mc.MqttReceivedMessage('${_home.prefix}/s/abc', message)]);
  }

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) async {
    _status.state = mc.MqttConnectionState.connected;
    return _status;
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      _updates.stream;

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  int publishMessage(
    String topic,
    mc.MqttQos qualityOfService,
    typed.Uint8Buffer data, {
    bool retain = false,
  }) {
    sent.add((topic, Uint8List.fromList(data.toList())));
    return 1;
  }

  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
}

/// The home broker, unreachable from away.
class _Unreachable extends mc.MqttClient {
  _Unreachable() : super.withPort('192.168.1.5', 'cid', 1883);

  final _status = mc.MqttClientConnectionStatus();

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) =>
      Future.error(Exception('connection refused'));

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  void disconnect() {}
}

typed.Uint8Buffer _bytes(String s) =>
    typed.Uint8Buffer()..addAll(utf8.encode(s));

void main() {
  group('the relay client', () {
    test("commands are sealed with dir 'c' and the seal time", () async {
      final transport = _Transport();
      final client = RelayMqttClient(
        _home,
        'cid',
        transport: (_, _) => transport,
      );
      await client.connect();
      client.publishMessage(
        'zigbee2mqtt/Lamp/set',
        mc.MqttQos.atLeastOnce,
        _bytes('{"state":"ON"}'),
      );
      client.sealTime = () => 42;
      client.publishMessage(
        'zigbee2mqtt/Lamp/set',
        mc.MqttQos.atLeastOnce,
        _bytes('{"state":"OFF"}'),
      );
      expect(
        transport.sent.map((s) => s.$1),
        everyElement('${_home.prefix}/c'),
      );
      final [first, second] = transport.opened;
      expect(first['dir'], 'c');
      expect(
        (first['at']! as int) - DateTime.now().millisecondsSinceEpoch,
        lessThan(5000),
        reason: "no hub time yet: the phone's clock",
      );
      expect(second, {
        'topic': 'zigbee2mqtt/Lamp/set',
        'payload': '{"state":"OFF"}',
        'at': 42,
        'dir': 'c',
      });
    });

    test("a hub seal saying 'c' is dropped; the retain flag is kept", () async {
      final transport = _Transport();
      final client = RelayMqttClient(
        _home,
        'cid',
        transport: (_, _) => transport,
      );
      await client.connect();
      final got = <mc.MqttReceivedMessage<mc.MqttMessage>>[];
      client.updates!.listen(got.addAll);
      Map<String, Object?> inner(String topic, [String? dir]) => {
        'topic': topic,
        'payload': '{}',
        'at': 1,
        'dir': ?dir,
      };
      transport.hubSays(inner('zigbee2mqtt/Lamp/set', 'c'));
      transport.hubSays(inner('zigbee2mqtt/Lamp', 's'), retain: true);
      transport.hubSays(inner('zigdash/gate/pong', 's'));
      transport.hubSays(inner('zigbee2mqtt/Old'));
      await Future<void>.delayed(Duration.zero);
      expect(
        [for (final m in got) m.topic],
        ['zigbee2mqtt/Lamp', 'zigdash/gate/pong', 'zigbee2mqtt/Old'],
      );
      expect(
        [
          for (final m in got)
            (m.payload as mc.MqttPublishMessage).header!.retain,
        ],
        [true, false, false],
      );
    });
  });

  group('through the manager', () {
    test('commands are sealed in hub time once the Engine answered; '
        'back in the foreground it is asked again', () {
      fakeAsync((async) {
        final phone = DateTime(2026, 11, 30, 12);
        const hubAt = 1764500000000; // the hub's clock, hours off the phone's
        final transport = _Transport();
        final mgr = MqttManager(
          config: BrokerConfig(
            id: 'c1',
            host: '192.168.1.5',
            port: 1883,
            protocol: MqttProtocol.tcp,
            relay: _home,
          ),
          password: '',
          now: () => phone.add(async.elapsed),
          elapsed: () => async.elapsed,
          clientFactory: (config, id, {host}) => host == relayCandidateHost
              ? RelayMqttClient(_home, id, transport: (_, _) => transport)
              : _Unreachable(),
        );
        mgr.connect();
        async.elapse(const Duration(milliseconds: 10));
        expect(mgr.activeEndpoint, MqttEndpoint.relay);
        expect(mgr.relayLink, isNotNull);

        mgr.setGates({'0x1'}, from: 'phone-a');
        async.elapse(Duration.zero);
        final ping = transport.opened.last;
        expect(ping['topic'], hubClockPingTopic);
        expect(ping['dir'], 'c');
        expect(ping['at'], phone.add(async.elapsed).millisecondsSinceEpoch);
        final id = (jsonDecode(ping['payload']! as String) as Map)['id'];

        transport.hubSays({
          'topic': hubClockPongTopic,
          'payload': jsonEncode({'id': id, 'hub': hubAt}),
          'at': hubAt,
          'dir': 's',
        });
        async.elapse(const Duration(milliseconds: 500));
        mgr.publish('zigbee2mqtt/Lamp/set', '{"state":"ON"}', '');
        expect(transport.opened.last['at'], hubAt + 500);

        final pings = transport.opened
            .where((m) => m['topic'] == hubClockPingTopic)
            .length;
        mgr.reconnectNow();
        async.elapse(const Duration(seconds: 2));
        expect(
          transport.opened.where((m) => m['topic'] == hubClockPingTopic),
          hasLength(pings + 1),
        );
        mgr.dispose();
        async.flushMicrotasks();
      });
    });
  });
}
