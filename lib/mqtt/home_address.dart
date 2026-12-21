// Where a home is, as far as an address can say
// (docs/design/plus-all-z2m.md §3): whether an address is one only the
// home network reaches, where a TCP probe of the home goes, and whether
// the Home's key may be handed to the hub over the connection in use.
// No dart:io here: MqttManager is also built for the web.

import '../data/database/tables/connections.dart';
import 'broker_config.dart';
import 'endpoint.dart';
import 'ha_address.dart';

/// Whether [host] is an address only the home network reaches: a private,
/// loopback, link-local or carrier-shared IPv4 address (RFC 1918, 127/8,
/// 169.254/16, 100.64/10), `::1`, `fe80::/10`, `fc00::/7`, a name of one
/// label, or a name under [homeNameSuffixes]. Brackets, an IPv6 zone and a
/// trailing dot are dropped first, and `::ffff:a.b.c.d` is read as its
/// IPv4 address. Anything else may be reached from outside.
bool isHomeAddress(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('[')) {
    final end = h.indexOf(']');
    if (end < 0) return false;
    h = h.substring(1, end);
  }
  final zone = h.indexOf('%');
  if (zone >= 0) h = h.substring(0, zone);
  while (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  if (h.isEmpty) return false;
  if (h.contains(':')) {
    final List<int> b;
    try {
      b = Uri.parseIPv6Address(h);
    } catch (_) {
      return false;
    }
    final mapped =
        b.take(10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (mapped) return _homeV4(b.sublist(12));
    if (b.take(15).every((x) => x == 0) && b[15] == 1) return true; // ::1
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true; // fe80::/10
    return (b[0] & 0xfe) == 0xfc; // fc00::/7
  }
  final labels = h.split('.');
  // A name never ends in a number: this is an IPv4 address, or one
  // written another way (a single number, hex), which is not trusted.
  if (_numeric.hasMatch(labels.last)) {
    if (labels.length != 4) return false;
    final List<int> b;
    try {
      b = Uri.parseIPv4Address(h);
    } catch (_) {
      return false;
    }
    return _homeV4(b);
  }
  if (labels.length == 1) return true;
  return homeNameSuffixes.any(h.endsWith);
}

final _numeric = RegExp(r'^(0x[0-9a-f]*|\d+)$');

bool _homeV4(List<int> b) =>
    b[0] == 10 ||
    b[0] == 127 ||
    (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
    (b[0] == 192 && b[1] == 168) ||
    (b[0] == 169 && b[1] == 254) ||
    (b[0] == 100 && b[1] >= 64 && b[1] <= 127);

/// Where a TCP connect shows that [config]'s home answers at its own
/// address (the relay's race and the way back from the relay). A Home
/// Assistant home keeps a URL, read as the client reads it; null when it
/// doesn't parse, and then nothing is probed.
({String host, int port})? homeTcpAddress(BrokerConfig config) {
  if (!config.viaHomeAssistant) return (host: config.host, port: config.port);
  final base = haBaseUri(config.host);
  return base == null ? null : (host: base.host, port: base.port);
}

/// Whether the Home's key may be handed to ZigDash Engine over the
/// connection in use ([endpoint]): setting remote control up, a founder's
/// code, "Reconnect hub", and what "at home" means.
///
/// Never through the relay or with no connection. A home on its broker:
/// its local address only. Zigbee2MQTT's page: its own address, when that
/// is `wss` or a home address. Home Assistant: the address in use, read as
/// the client reads it, when that is `https` or a home address. A home
/// reached in clear from outside turns remote control on at home.
bool handOverAllowed(BrokerConfig config, MqttEndpoint? endpoint) {
  if (endpoint == null || endpoint == MqttEndpoint.relay) return false;
  switch (config.transport) {
    case ConnectionTransport.mqtt:
      return endpoint == MqttEndpoint.local;
    case ConnectionTransport.z2mPage:
      return endpoint == MqttEndpoint.local &&
          (config.protocol == MqttProtocol.wss || isHomeAddress(config.host));
    case ConnectionTransport.homeAssistant:
      final address = endpoint == MqttEndpoint.local
          ? config.host
          : config.remoteHost;
      final base = address == null ? null : haBaseUri(address);
      if (base == null) return false;
      return base.scheme == 'https' || isHomeAddress(base.host);
  }
}
