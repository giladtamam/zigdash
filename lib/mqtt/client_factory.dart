// Platform-conditional MQTT client factory.
//
// mqtt_client ships two implementations:
//   - MqttServerClient — uses dart:io; supports raw TCP and WebSocket; mobile/desktop only.
//   - MqttBrowserClient — uses dart:html; WebSocket only; web only.
//
// Importing mqtt_server_client.dart in a web build pulls in dart:io's
// SecurityContext via a profile/sky entrypoint and crashes at construction
// with "Unsupported operation: default SecurityContext getter". Conditional
// import below keeps each platform on the right entrypoint.

import 'package:mqtt_client/mqtt_client.dart' as mc;

import '../data/database/tables/connections.dart';
import 'broker_config.dart';

import 'client_factory_io.dart'
    if (dart.library.html) 'client_factory_web.dart' as impl;

/// Builds the right MqttClient subclass for the current platform.
///
/// On web, protocol must be ws/wss — the browser cannot open raw TCP sockets.
/// Callers that pass TCP/TCP-SSL on web will get an [UnsupportedError].
mc.MqttClient buildMqttClient(BrokerConfig config, String clientId, {String? host}) {
  return impl.buildPlatformClient(config, clientId, host: host);
}

/// The shape of [watchBadCert], so tests can stand in for it.
typedef BadCertWatcher =
    void Function(mc.MqttClient client, BrokerConfig config, void Function() onBad);

/// Calls [onBad] when [client]'s TLS handshake meets a certificate the
/// phone doesn't trust (3.8.5), so a failed connect can say so instead of
/// "no answer". Never trusts it: the handshake still fails. Only a raw
/// MQTT client on a secure protocol is watched; on web, and for the relay,
/// Home Assistant and Zigbee2MQTT-page clients, it does nothing.
void watchBadCert(mc.MqttClient client, BrokerConfig config, void Function() onBad) =>
    impl.watchBadCert(client, config, onBad);

/// The IP address [client]'s live socket is connected to, or null: on
/// web, through WebSocket (dart:io's hides its socket), or not connected.
String? connectedAddress(mc.MqttClient client) => impl.connectedAddress(client);

/// See [impl.probeTcp].
Future<bool> probeHome(String host, int port) => impl.probeTcp(host, port);

bool isWebSocketProtocol(MqttProtocol p) =>
    p == MqttProtocol.ws || p == MqttProtocol.wss;

bool isSecureProtocol(MqttProtocol p) =>
    p == MqttProtocol.tcpSsl || p == MqttProtocol.wss;
