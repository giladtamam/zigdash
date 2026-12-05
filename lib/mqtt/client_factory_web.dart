import 'package:mqtt_client/mqtt_browser_client.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;

import '../data/database/tables/connections.dart';
import 'broker_config.dart';
import 'client_factory.dart';

mc.MqttClient buildPlatformClient(
  BrokerConfig config,
  String clientId, {
  String? host,
}) {
  if (config.notBroker) {
    throw UnsupportedError(
      'Connecting through Home Assistant needs the Android app.',
    );
  }
  if (!isWebSocketProtocol(config.protocol)) {
    throw UnsupportedError(
      'Browsers cannot open raw TCP. Choose WS or WSS protocol for web targets. '
      'Got: ${config.protocol.name} on ${config.host}:${config.port}.',
    );
  }
  final scheme = config.protocol == MqttProtocol.wss ? 'wss' : 'ws';
  final client = MqttBrowserClient.withPort(
    '$scheme://${host ?? config.host}',
    clientId,
    config.port,
    // One CONNECT per try, as on Android (client_factory_io.dart).
    maxConnectionAttempts: 1,
  );
  client.websocketProtocols = ['mqtt'];
  return client;
}

/// A browser checks certificates itself and says nothing about why: no-op.
void watchBadCert(mc.MqttClient client, BrokerConfig config, void Function() onBad) {}

/// A browser can't open raw TCP: the relay never hands back to the LAN here.
Future<bool> probeTcp(String host, int port, {Duration timeout = const Duration(seconds: 2)}) async => false;

/// A browser never shows the address it connected to.
String? connectedAddress(mc.MqttClient client) => null;
