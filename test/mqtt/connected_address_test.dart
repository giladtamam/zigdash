import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/client_factory.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';

void main() {
  test('the address a live connection reached: the peer of its socket', () async {
    // A broker that takes anyone: a CONNACK for the CONNECT.
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((s) => s.listen((_) => s.add([0x20, 0x02, 0x00, 0x00]), onError: (_) {}));
    final client = buildMqttClient(
      BrokerConfig(id: 'c1', host: '127.0.0.1', port: server.port, protocol: MqttProtocol.tcp),
      'zd-test',
    )..logging(on: false);
    expect(connectedAddress(client), isNull);
    await MqttManager.connectAsV31(client, null, null);
    expect(client.connectionStatus?.state, mc.MqttConnectionState.connected);
    expect(connectedAddress(client), '127.0.0.1');
    client.disconnect();
  });
}
