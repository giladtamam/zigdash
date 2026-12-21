// Where the Home's key may be handed to the hub
// (docs/design/plus-all-z2m.md §3, "Handing over the key").

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/home_address.dart';
import 'package:zigdash/remote/remote_home.dart';

BrokerConfig _cfg(
  ConnectionTransport transport,
  String host, {
  MqttProtocol protocol = MqttProtocol.ws,
  String? remote,
  int port = 8080,
}) => BrokerConfig(
  id: 'c1',
  host: host,
  port: port,
  protocol: protocol,
  remoteHost: remote,
  transport: transport,
);

void main() {
  group('a home address', () {
    const home = [
      '10.0.0.5',
      '172.16.0.1',
      '172.31.255.254',
      '192.168.1.20',
      '127.0.0.1',
      '169.254.10.1',
      '100.64.0.1',
      '100.127.255.255',
      '::1',
      '[::1]',
      'fe80::1',
      '[fe80::1%wlan0]',
      'fe80::1%25wlan0',
      'febf::1',
      'fd12:3456::1',
      'fc00::1',
      '[fd00::2]',
      '::ffff:192.168.1.20',
      '[::ffff:10.0.0.1]',
      'homeassistant',
      'zigbee2mqtt',
      'homeassistant.local',
      'HomeAssistant.LOCAL',
      'hub.local.',
      'hub.lan',
      'hub.home',
      'hub.internal',
      'hub.home.arpa',
      ' 192.168.1.20 ',
    ];
    const outside = [
      '',
      '8.8.8.8',
      '172.15.0.1',
      '172.32.0.1',
      '192.169.1.1',
      '100.63.255.255',
      '100.128.0.1',
      '169.255.0.1',
      '11.0.0.1',
      '2001:db8::1',
      '[2001:db8::1]',
      'fec0::1',
      '::ffff:8.8.8.8',
      '::',
      'example.com',
      'my.duckdns.org',
      'xyz.ui.nabu.casa',
      'local.example.com',
      'hub.local.example.com',
      'notlocal',
      // A number is an address written another way, never a name.
      '3232235777',
      '0xc0a80101',
      '192.168.1',
      '192.168.1.256',
      '192.168.1.20.5',
      '[fe80::1',
      'fe80::zz',
    ];
    for (final h in home) {
      test('"$h" is one', () => expect(isHomeAddress(h), isTrue));
    }
    for (final h in outside.where((h) => h != 'notlocal')) {
      test('"$h" is not', () => expect(isHomeAddress(h), isFalse));
    }
    test('a name of one label is one, whatever it says', () {
      expect(isHomeAddress('notlocal'), isTrue);
    });
  });

  group('the key may go', () {
    const local = MqttEndpoint.local;
    const remote = MqttEndpoint.remote;
    const relay = MqttEndpoint.relay;
    const mqtt = ConnectionTransport.mqtt;
    const page = ConnectionTransport.z2mPage;
    const ha = ConnectionTransport.homeAssistant;

    // The plan's table, a row per line: config, endpoint, allowed.
    final table = <(String, BrokerConfig, MqttEndpoint?, bool)>[
      ('broker, local', _cfg(mqtt, '192.168.1.10'), local, true),
      ('broker on a public name, local', _cfg(mqtt, 'mqtt.example.com'), local, true),
      ('broker, its remote address', _cfg(mqtt, '192.168.1.10', remote: '100.64.0.1'), remote, false),
      ('broker, the relay', _cfg(mqtt, '192.168.1.10'), relay, false),
      ('broker, not connected', _cfg(mqtt, '192.168.1.10'), null, false),

      ('page, ws at home', _cfg(page, '192.168.1.10'), local, true),
      ('page, ws on a home name', _cfg(page, 'hub.local'), local, true),
      ('page, ws on a bracketed IPv6 home address', _cfg(page, '[fe80::1%wlan0]'), local, true),
      ('page, ws on IPv6 loopback', _cfg(page, '[::1]'), local, true),
      ('page, ws on a public address', _cfg(page, 'z2m.example.com'), local, false),
      ('page, ws on a public IPv4', _cfg(page, '8.8.8.8'), local, false),
      ('page, ws on a bracketed public IPv6', _cfg(page, '[2001:db8::1]'), local, false),
      ('page, wss on a public address', _cfg(page, 'z2m.example.com', protocol: MqttProtocol.wss), local, true),
      ('page, not its own address', _cfg(page, '192.168.1.10', remote: '192.168.1.11'), remote, false),
      ('page, the relay', _cfg(page, '192.168.1.10'), relay, false),
      ('page, not connected', _cfg(page, '192.168.1.10'), null, false),

      ('Home Assistant, http at home', _cfg(ha, 'http://192.168.1.20:8123'), local, true),
      ('Home Assistant, a bare home address', _cfg(ha, '192.168.1.20'), local, true),
      ('Home Assistant, a home name', _cfg(ha, 'homeassistant.local:8123'), local, true),
      ('Home Assistant, a bracketed IPv6 home address', _cfg(ha, 'http://[fd00::2]:8123'), local, true),
      ('Home Assistant, a bare bracketed IPv6 home address', _cfg(ha, '[fe80::1]:8123'), local, true),
      ('Home Assistant, a bracketed public IPv6 in clear', _cfg(ha, 'http://[2001:db8::1]:8123'), local, false),
      ('Home Assistant, https outside', _cfg(ha, 'https://xyz.ui.nabu.casa'), local, true),
      // Dialled as https, the way the client itself reads it.
      ('Home Assistant, a bare remote name', _cfg(ha, 'ha.example.com'), local, true),
      ('Home Assistant, a remote name given as http', _cfg(ha, 'http://ha.example.com'), local, true),
      ('Home Assistant, http outside on a typed port', _cfg(ha, 'http://ha.example.com:8123'), local, false),
      ('Home Assistant, http on a public IPv4', _cfg(ha, 'http://8.8.8.8:8123'), local, false),
      ('Home Assistant, its remote address over https', _cfg(ha, 'http://192.168.1.20:8123', remote: 'https://ha.example.com'), remote, true),
      ('Home Assistant, its remote address in clear', _cfg(ha, 'http://192.168.1.20:8123', remote: 'http://ha.example.com:8123'), remote, false),
      ('Home Assistant, remote in use and none stored', _cfg(ha, 'http://192.168.1.20:8123'), remote, false),
      ('Home Assistant, an address that does not parse', _cfg(ha, 'ftp://192.168.1.20'), local, false),
      ('Home Assistant, the relay', _cfg(ha, 'http://192.168.1.20:8123'), relay, false),
      ('Home Assistant, not connected', _cfg(ha, 'http://192.168.1.20:8123'), null, false),
    ];
    for (final (name, config, endpoint, allowed) in table) {
      test('$name: ${allowed ? 'yes' : 'no'}', () {
        expect(handOverAllowed(config, endpoint), allowed);
      });
    }
  });

  group('where the home is probed', () {
    test('a broker and a page: the stored host and port, as before', () {
      expect(homeTcpAddress(_cfg(ConnectionTransport.mqtt, '192.168.1.10', port: 1883)), (host: '192.168.1.10', port: 1883));
      expect(homeTcpAddress(_cfg(ConnectionTransport.z2mPage, '192.168.1.10')), (host: '192.168.1.10', port: 8080));
    });

    test('Home Assistant: the host and port of its URL', () {
      const ha = ConnectionTransport.homeAssistant;
      expect(homeTcpAddress(_cfg(ha, 'http://192.168.1.20:8123', port: 80)), (host: '192.168.1.20', port: 8123));
      expect(homeTcpAddress(_cfg(ha, 'https://xyz.ui.nabu.casa')), (host: 'xyz.ui.nabu.casa', port: 443));
      expect(homeTcpAddress(_cfg(ha, 'http://[fd00::2]:8123')), (host: 'fd00::2', port: 8123));
      expect(homeTcpAddress(_cfg(ha, '192.168.1.20')), (host: '192.168.1.20', port: 8123));
    });

    test('a Home Assistant address that does not parse: none', () {
      const ha = ConnectionTransport.homeAssistant;
      expect(homeTcpAddress(_cfg(ha, 'ftp://192.168.1.20')), isNull);
      expect(homeTcpAddress(_cfg(ha, '')), isNull);
    });
  });

  group('the relay joins every home with a relay login', () {
    final login = RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));
    BrokerConfig cfg(ConnectionTransport t, {bool paired = true, String? remote}) => BrokerConfig(
      id: 'c1',
      host: t == ConnectionTransport.homeAssistant ? 'http://192.168.1.20:8123' : '192.168.1.10',
      port: 8080,
      protocol: MqttProtocol.ws,
      transport: t,
      remoteHost: remote,
      relay: paired ? login : null,
    );
    List<MqttEndpoint> kinds(BrokerConfig c) => [for (final e in endpointCandidates(c)) e.kind];

    for (final t in ConnectionTransport.values) {
      test('${t.name}: its own address first, the relay after', () {
        expect(kinds(cfg(t)), [MqttEndpoint.local, MqttEndpoint.relay]);
        expect(endpointCandidates(cfg(t)).last.host, relayCandidateHost);
      });
      test('${t.name}: no relay without a login', () {
        expect(kinds(cfg(t, paired: false)), [MqttEndpoint.local]);
      });
    }

    test('a Home Assistant home keeps its long budget before the relay', () {
      final c = endpointCandidates(cfg(ConnectionTransport.homeAssistant));
      expect(c.first.timeoutMs, homeAssistantConnectTimeoutMs);
      expect(c.last.timeoutMs, relayConnectTimeoutMs);
    });

    test('with a remote address too: local, remote, relay', () {
      expect(
        kinds(cfg(ConnectionTransport.homeAssistant, remote: 'https://ha.example.com')),
        [MqttEndpoint.local, MqttEndpoint.remote, MqttEndpoint.relay],
      );
    });
  });
}
