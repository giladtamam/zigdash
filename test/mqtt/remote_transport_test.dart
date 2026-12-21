// The relay for page and Home Assistant homes, as MqttManager uses it
// (docs/design/plus-all-z2m.md §3): where the home is probed, and how a
// tap judges a page home's silence.

import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/net_switch.dart';
import 'package:zigdash/mqtt/relay_link.dart';
import 'package:zigdash/remote/remote_home.dart';

class _Client extends mc.MqttClient {
  _Client(this.host, {required this.ok, this.after = Duration.zero}) : super.withPort(host, 'id', 1883);

  final String host;
  final bool ok;

  /// How long the connect takes.
  final Duration after;
  final _status = mc.MqttClientConnectionStatus();
  bool disconnectCalled = false;

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    mc.MqttClientConnectionStatus answer() {
      if (!ok) throw Exception('connection refused');
      _status.state = mc.MqttConnectionState.connected;
      return _status;
    }

    return after == Duration.zero ? Future.sync(answer) : Future.delayed(after, answer);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      const Stream.empty();

  @override
  Stream<mc.MqttPublishMessage>? get published => const Stream.empty();

  @override
  int publishMessage(String topic, mc.MqttQos qos, typed.Uint8Buffer data, {bool retain = false}) => 1;

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  void disconnect() {
    disconnectCalled = true;
    _status.state = mc.MqttConnectionState.disconnected;
    onDisconnected?.call();
  }
}

class _RelayClient extends _Client implements RelayLink {
  _RelayClient(super.host) : super(ok: true);

  @override
  set sealTime(int Function()? now) {}

  @override
  bool? get hubOnline => true;

  @override
  Stream<bool> get hubOnline$ => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _login = RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));

BrokerConfig _cfg(
  ConnectionTransport transport,
  String host, {
  int port = 8080,
  MqttProtocol protocol = MqttProtocol.ws,
}) => BrokerConfig(
  id: 'conn-1',
  host: host,
  port: port,
  protocol: protocol,
  transport: transport,
  relay: _login,
);

/// Clients as they are asked for: the home's own address answers when
/// [home], the relay always.
class _Fleet {
  _Fleet({required this.home, this.homeTakes = Duration.zero});
  bool home;

  /// How long the home's own address takes to answer.
  final Duration homeTakes;
  final made = <_Client>[];

  mc.MqttClient call(BrokerConfig c, String id, {String? host}) {
    final h = host ?? c.host;
    final client = h == relayCandidateHost ? _RelayClient(h) : _Client(h, ok: home, after: homeTakes);
    made.add(client);
    return client;
  }
}

void main() {
  group('the home probe', () {
    test("a Home Assistant home is probed at its URL's host and port, in the race and from the relay", () {
      fakeAsync((async) {
        final probed = <String>[];
        final fleet = _Fleet(home: false);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.homeAssistant, 'http://192.168.1.20:8123', port: 80),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async {
            probed.add('$h:$p');
            return false;
          },
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.elapse(const Duration(seconds: 2));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        expect(probed, ['192.168.1.20:8123'], reason: "the race's TCP gate");
        async.elapse(const Duration(seconds: 60));
        expect(probed, ['192.168.1.20:8123', '192.168.1.20:8123'], reason: 'back home?');
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('home answers again: a Home Assistant home leaves the relay', () {
      fakeAsync((async) {
        var up = false;
        final fleet = _Fleet(home: false);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.homeAssistant, 'http://192.168.1.20:8123'),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => up,
        );
        m.connect();
        async.elapse(const Duration(seconds: 2));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        up = true;
        fleet.home = true;
        async.elapse(const Duration(seconds: 61));
        expect(m.activeEndpoint, MqttEndpoint.local);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a Home Assistant address that does not parse is never probed', () {
      fakeAsync((async) {
        var probes = 0;
        final fleet = _Fleet(home: false);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.homeAssistant, 'ftp://192.168.1.20'),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async {
            probes++;
            return true;
          },
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.elapse(const Duration(seconds: 2));
        expect(m.activeEndpoint, MqttEndpoint.relay, reason: 'the relay still joins at its gate');
        async.elapse(const Duration(minutes: 3));
        expect(probes, 0);
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a page home is probed at its own host and port', () {
      fakeAsync((async) {
        final probed = <String>[];
        final fleet = _Fleet(home: false);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.z2mPage, '192.168.1.10'),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async {
            probed.add('$h:$p');
            return false;
          },
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.elapse(const Duration(seconds: 2));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        expect(probed, ['192.168.1.10:8080']);
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  // An address that answers TCP from anywhere (Nabu Casa, a tunnel, a page
  // behind a public name) says nothing about being at home.
  group('a home whose own address answers from anywhere', () {
    for (final (name, config) in [
      ('Home Assistant over https', _cfg(ConnectionTransport.homeAssistant, 'https://ha.example.com')),
      ('a page over wss', _cfg(ConnectionTransport.z2mPage, 'z2m.example.com', protocol: MqttProtocol.wss)),
    ]) {
      test('$name, on mobile data: its slower sign-in is not raced by the relay', () {
        fakeAsync((async) {
          final fleet = _Fleet(home: true, homeTakes: const Duration(seconds: 3));
          final m = MqttManager(
            config: config,
            password: '',
            clientFactory: fleet.call,
            homeProbe: (h, p) async => true,
          );
          m.noteNetwork(NetworkKind.mobile);
          m.connect();
          async.elapse(const Duration(seconds: 4));
          expect(m.activeEndpoint, MqttEndpoint.local);
          expect([for (final c in fleet.made) c.host], [config.host]);
          m.dispose();
          async.flushMicrotasks();
        });
      });

      test('$name, refusing the sign-in: the relay after it, and no leaving the relay every minute', () {
        fakeAsync((async) {
          var probes = 0;
          final fleet = _Fleet(home: false);
          final m = MqttManager(
            config: config,
            password: '',
            clientFactory: fleet.call,
            homeProbe: (h, p) async {
              probes++;
              return true; // TCP answers, as it does from anywhere
            },
          );
          m.noteNetwork(NetworkKind.mobile);
          m.connect();
          async.elapse(const Duration(seconds: 2));
          expect(m.activeEndpoint, MqttEndpoint.relay);
          final made = fleet.made.length;
          final relay = fleet.made.last;
          probes = 0;
          async.elapse(const Duration(minutes: 5));
          expect(probes, 0);
          expect(relay.disconnectCalled, isFalse);
          expect(fleet.made, hasLength(made));
          expect(m.activeEndpoint, MqttEndpoint.relay);
          m.dispose();
          async.flushMicrotasks();
        });
      });
    }

    test('a Home Assistant home at a home address, on mobile data: the relay at once, as a broker home', () {
      fakeAsync((async) {
        final fleet = _Fleet(home: true, homeTakes: const Duration(seconds: 3));
        final m = MqttManager(
          config: _cfg(ConnectionTransport.homeAssistant, 'http://192.168.1.20:8123'),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        m.noteNetwork(NetworkKind.mobile);
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.dispose();
        async.elapse(const Duration(seconds: 4));
      });
    });

    test('a broker on a public name is raced and probed as it always was', () {
      fakeAsync((async) {
        var probes = 0;
        final fleet = _Fleet(home: true, homeTakes: const Duration(seconds: 3));
        final m = MqttManager(
          config: _cfg(ConnectionTransport.mqtt, 'mqtt.example.com', port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async {
            probes++;
            return false;
          },
        );
        m.noteNetwork(NetworkKind.mobile);
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.relay, reason: 'at once on mobile data');
        async.elapse(const Duration(seconds: 61));
        expect(probes, greaterThan(0), reason: 'asked whether home answers');
        m.dispose();
        async.elapse(const Duration(seconds: 4));
      });
    });
  });

  group("a tap and a page home's silence", () {
    test('on its page: silence says nothing, the connection is kept', () {
      fakeAsync((async) {
        var now = DateTime(2026, 12, 21, 12);
        final fleet = _Fleet(home: true);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.z2mPage, '192.168.1.10'),
          password: '',
          now: () => now,
          clientFactory: fleet.call,
        );
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.local);
        now = now.add(const Duration(minutes: 10));
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(fleet.made, hasLength(1));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('through the relay: checked like any other home, a silent one is replaced', () {
      fakeAsync((async) {
        var now = DateTime(2026, 12, 21, 12);
        final fleet = _Fleet(home: false);
        final m = MqttManager(
          config: _cfg(ConnectionTransport.z2mPage, '192.168.1.10'),
          password: '',
          now: () => now,
          clientFactory: fleet.call,
        );
        m.connect();
        async.elapse(const Duration(seconds: 2));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        expect(m.pageDoor, isNull, reason: 'no door through the relay');
        final before = fleet.made.length;
        final relay = fleet.made.last;

        // Quiet for less than the keep-alive rule: kept.
        now = now.add(const Duration(seconds: 30));
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(fleet.made, hasLength(before));

        // Silent for ten minutes: dead, as on a broker home.
        now = now.add(const Duration(minutes: 10));
        ok = null;
        m.readyForTap().then((v) => ok = v);
        async.elapse(const Duration(seconds: 2));
        expect(relay.disconnectCalled, isTrue);
        expect(fleet.made.length, greaterThan(before));
        expect(ok, isTrue);
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });
}
