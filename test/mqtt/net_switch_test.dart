import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/connection_failure.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/net_switch.dart';
import 'package:zigdash/remote/remote_home.dart';

/// How a fake candidate's connect goes: it answers after [after] (never when
/// null), connected when [ok], else with a refusal.
typedef _Spec = ({Duration? after, bool ok});

const _hang = (after: null, ok: false);
const _now = (after: Duration.zero, ok: true);
const _refuse = (after: Duration.zero, ok: false);
_Spec _okAfter(int ms) => (after: Duration(milliseconds: ms), ok: true);

class _Client extends mc.MqttClient {
  _Client(this.host, this.id, this.spec) : super.withPort(host, id, 1883);

  final String host;
  final String id;
  final _Spec spec;
  final _status = mc.MqttClientConnectionStatus();
  final _updates =
      StreamController<
        List<mc.MqttReceivedMessage<mc.MqttMessage>>
      >.broadcast();
  final _published = StreamController<mc.MqttPublishMessage>.broadcast();

  bool disconnectCalled = false;
  bool acks = true;
  final probes = <String>[];

  void emit(String topic, String payload) {
    final message = mc.MqttPublishMessage();
    message.payload.message.addAll(utf8.encode(payload));
    _updates.add([mc.MqttReceivedMessage(topic, message)]);
  }

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    final after = spec.after;
    if (after == null) {
      return Completer<mc.MqttClientConnectionStatus?>().future;
    }
    mc.MqttClientConnectionStatus answer() {
      if (!spec.ok) throw Exception('connection refused');
      _status.state = mc.MqttConnectionState.connected;
      return _status;
    }

    // At once means a microtask, as a refused socket does.
    if (after == Duration.zero) return Future.sync(answer);
    return Future.delayed(after, answer);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      _updates.stream;

  @override
  Stream<mc.MqttPublishMessage>? get published => _published.stream;

  @override
  int publishMessage(
    String topic,
    mc.MqttQos qos,
    typed.Uint8Buffer data, {
    bool retain = false,
  }) {
    probes.add(topic);
    if (acks) {
      scheduleMicrotask(
        () => _published.add(mc.MqttPublishMessage().toTopic(topic)),
      );
    }
    return 1;
  }

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  void disconnect() {
    disconnectCalled = true;
    _status.state = mc.MqttConnectionState.disconnected;
    onDisconnected?.call();
  }
}

const localHost = '192.168.1.50';
const remoteHost = '100.64.0.1';
final relay = RemoteHome(
  homeId: 'h',
  url: 'wss://r/mqtt',
  username: 'u',
  password: 'p',
  key: Uint8List(32),
);

BrokerConfig withRelay({
  String? remote,
  ConnectionTransport transport = ConnectionTransport.mqtt,
}) => BrokerConfig(
  id: 'conn-1',
  host: localHost,
  port: 1883,
  protocol: MqttProtocol.tcp,
  remoteHost: remote,
  transport: transport,
  relay: transport == ConnectionTransport.mqtt ? relay : null,
);

/// Hands out a client per candidate, the next spec for its host each time.
class _Fleet {
  _Fleet(this.specs);
  final Map<String, List<_Spec>> specs;
  final made = <_Client>[];

  List<String> get hosts => [for (final c in made) c.host];
  _Client last(String host) => made.lastWhere((c) => c.host == host);

  mc.MqttClient call(BrokerConfig c, String id, {String? host}) {
    final h = host ?? c.host;
    final list = specs[h]!;
    final client = _Client(
      h,
      id,
      list.length > 1 ? list.removeAt(0) : list.first,
    );
    made.add(client);
    return client;
  }
}

void main() {
  group('the race', () {
    test(
      'local TCP up in 300 ms: the relay never starts, a slow broker wins',
      () {
        fakeAsync((async) {
          final fleet = _Fleet({
            localHost: [_okAfter(2500)],
            relayCandidateHost: [_now],
          });
          final m = MqttManager(
            config: withRelay(),
            password: '',
            clientFactory: fleet.call,
            homeProbe: (h, p) =>
                Future.delayed(const Duration(milliseconds: 300), () => true),
          );
          m.connect();
          async.elapse(const Duration(seconds: 3));
          expect(fleet.hosts, [localHost]);
          expect(m.activeEndpoint, MqttEndpoint.local);
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('local TCP silent: the relay starts at 1.5 s and wins', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_hang],
          relayCandidateHost: [_okAfter(200)],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) => Completer<bool>().future,
        );
        m.connect();
        async.elapse(const Duration(milliseconds: 1499));
        expect(fleet.hosts, [localHost]);
        async.elapse(const Duration(milliseconds: 1));
        expect(fleet.hosts, [localHost, relayCandidateHost]);
        async.elapse(const Duration(milliseconds: 200));
        expect(m.status, MqttStatus.connected);
        expect(m.activeEndpoint, MqttEndpoint.relay);
        async.elapse(const Duration(seconds: 4));
        expect(
          fleet.last(localHost).disconnectCalled,
          isTrue,
          reason: 'the loser is closed when its connect ends',
        );
        expect(m.status, MqttStatus.connected);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('on mobile, local and the relay start together', () {
      fakeAsync((async) {
        var probes = 0;
        final fleet = _Fleet({
          localHost: [_hang],
          relayCandidateHost: [_okAfter(300)],
        });
        final m = MqttManager(
          config: withRelay(),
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
        expect(fleet.hosts, [localHost, relayCandidateHost]);
        async.elapse(const Duration(milliseconds: 300));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        expect(probes, 0, reason: 'no TCP gate on mobile');
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a loser that connects is closed and its messages never arrive', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_okAfter(3000)],
          relayCandidateHost: [_now],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        final got = <String>[];
        m.subscribe('z/lamp').listen((e) => got.add(e.payload));
        m.connect();
        async.elapse(const Duration(milliseconds: 1600));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        async.elapse(const Duration(seconds: 2));
        final local = fleet.last(localHost);
        expect(local.disconnectCalled, isTrue);
        local.emit('z/lamp', 'from the loser');
        fleet.last(relayCandidateHost).emit('z/lamp', 'from the winner');
        async.flushMicrotasks();
        expect(got, ['from the winner']);
        expect(
          m.status,
          MqttStatus.connected,
          reason: 'the loser\'s disconnect is not heard',
        );
        expect(m.connectionGeneration, 1);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('every candidate has its own client id; the winner\'s is kept', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_hang],
          relayCandidateHost: [_now],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        m.connect();
        async.elapse(const Duration(milliseconds: 1600));
        final ids = [for (final c in fleet.made) c.id];
        expect(ids, hasLength(2));
        expect(ids.first, isNot(ids.last));
        expect(ids.every((id) => id.startsWith('zd-conn1')), isTrue);
        expect(m.clientId, ids.last);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test(
      'the remote address is never raced with local: it starts when local fails',
      () {
        fakeAsync((async) {
          final fleet = _Fleet({
            localHost: [_hang],
            remoteHost: [_hang],
            relayCandidateHost: [_hang],
          });
          final m = MqttManager(
            config: withRelay(remote: remoteHost),
            password: '',
            clientFactory: fleet.call,
            homeProbe: (h, p) async => false,
          );
          m.connect();
          async.elapse(const Duration(milliseconds: 2999));
          expect(fleet.hosts, [localHost, relayCandidateHost]);
          async.elapse(const Duration(milliseconds: 1));
          expect(fleet.hosts, [
            localHost,
            relayCandidateHost,
            remoteHost,
          ], reason: 'after the 3 s local probe');
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('when all fail, the local failure is the one told', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_hang],
          relayCandidateHost: [_refuse],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 1600));
        expect(ok, isNull, reason: 'the relay failed, local is still trying');
        async.elapse(const Duration(seconds: 4));
        expect(ok, isFalse);
        expect(m.status, MqttStatus.error);
        expect(
          m.lastFailure,
          FailureKind.timedOut,
          reason: 'local timed out; the relay was refused',
        );
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  group('a network change', () {
    test(
      'abandons an attempt planned for the old network; the old one is never heard',
      () {
        fakeAsync((async) {
          final fleet = _Fleet({
            localHost: [_okAfter(2000), _hang],
            relayCandidateHost: [_okAfter(300)],
          });
          final start = DateTime(2026, 11, 30, 12);
          var now = start;
          final m = MqttManager(
            config: withRelay(),
            password: '',
            now: () => now,
            clientFactory: fleet.call,
            homeProbe: (h, p) async => true, // Wi-Fi said TCP was up
          );
          m.noteNetwork(NetworkKind.wifiOrEthernet);
          m.connect();
          async.elapse(const Duration(milliseconds: 600));
          now = start.add(const Duration(milliseconds: 600));
          m.networkChanged(
            NetworkKind.mobile,
            since: start.add(const Duration(milliseconds: 100)),
          );
          async.flushMicrotasks();
          expect(fleet.hosts, [
            localHost,
            localHost,
            relayCandidateHost,
          ], reason: 'a fresh attempt, local and the relay together');
          async.elapse(const Duration(milliseconds: 300));
          expect(m.activeEndpoint, MqttEndpoint.relay);
          async.elapse(const Duration(seconds: 2));
          expect(
            fleet.made.first.disconnectCalled,
            isTrue,
            reason: 'the old attempt connected late and was closed',
          );
          expect(m.activeEndpoint, MqttEndpoint.relay);
          expect(m.connectionGeneration, 1);
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('an attempt that started after the change is left to finish', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_hang],
          relayCandidateHost: [_okAfter(300)],
        });
        final start = DateTime(2026, 11, 30, 12);
        var now = start;
        final m = MqttManager(
          config: withRelay(),
          password: '',
          now: () => now,
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        now = start.add(const Duration(milliseconds: 200));
        m.connect(); // the socket loss, before the debounce ended
        async.elapse(const Duration(milliseconds: 400));
        now = start.add(const Duration(milliseconds: 600));
        m.networkChanged(NetworkKind.mobile, since: start);
        async.flushMicrotasks();
        expect(fleet.hosts, [localHost]);
        async.elapse(const Duration(milliseconds: 1400));
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a local broker that acknowledges the probe is kept', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_now],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 1883,
            protocol: MqttProtocol.tcp,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.flushMicrotasks();
        m.networkChanged(NetworkKind.unknown);
        async.elapse(const Duration(seconds: 3));
        final local = fleet.made.single;
        expect(local.probes, ['zigdash/probe/${m.clientId}']);
        expect(local.disconnectCalled, isFalse);
        expect(m.status, MqttStatus.connected);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a local broker silent on the probe for 2 s is replaced', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_now],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 1883,
            protocol: MqttProtocol.tcp,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        m.connect();
        async.flushMicrotasks();
        fleet.made.single.acks = false;
        m.networkChanged(NetworkKind.mobile);
        async.elapse(const Duration(milliseconds: 1999));
        expect(fleet.made, hasLength(1));
        async.elapse(const Duration(milliseconds: 1));
        expect(fleet.made.first.disconnectCalled, isTrue);
        expect(fleet.made, hasLength(2));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test(
      'Home Assistant and Zigbee2MQTT-page clients are checked by silence, not a probe',
      () {
        fakeAsync((async) {
          var now = DateTime(2026, 11, 30, 12);
          final fleet = _Fleet({
            localHost: [_now],
          });
          final m = MqttManager(
            config: withRelay(transport: ConnectionTransport.homeAssistant),
            password: '',
            now: () => now,
            clientFactory: fleet.call,
          );
          m.connect();
          async.flushMicrotasks();
          now = now.add(const Duration(seconds: 4));
          m.networkChanged(NetworkKind.mobile);
          async.flushMicrotasks();
          expect(fleet.made, hasLength(1), reason: 'spoke 4 s ago');
          now = now.add(const Duration(seconds: 2));
          m.networkChanged(NetworkKind.wifiOrEthernet);
          async.flushMicrotasks();
          expect(fleet.made.first.probes, isEmpty);
          expect(
            fleet.made.first.disconnectCalled,
            isTrue,
            reason: 'silent for 6 s',
          );
          expect(fleet.made, hasLength(2));
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('a relay connection reconnects at once', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_refuse],
          relayCandidateHost: [_now],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: fleet.call,
          homeProbe: (h, p) async => false,
        );
        m.noteNetwork(NetworkKind.mobile);
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.networkChanged(NetworkKind.unknown);
        async.flushMicrotasks();
        expect(
          fleet.made.first.disconnectCalled || fleet.made[1].disconnectCalled,
          isTrue,
        );
        expect(fleet.hosts, [
          localHost,
          relayCandidateHost,
          localHost,
          relayCandidateHost,
        ]);
        expect(m.activeEndpoint, MqttEndpoint.relay);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a remote connection reconnects at once, back to local at home', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_refuse, _now],
          remoteHost: [_now],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 1883,
            protocol: MqttProtocol.tcp,
            remoteHost: remoteHost,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.remote);
        m.networkChanged(NetworkKind.wifiOrEthernet);
        async.flushMicrotasks();
        expect(fleet.made[1].disconnectCalled, isTrue);
        expect(m.activeEndpoint, MqttEndpoint.local);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('relay to Wi-Fi: home is probed at 0.3, 2 and 5 s', () {
      fakeAsync((async) {
        var homeUp = false;
        final probedAt = <int>[];
        var changedAt = Duration.zero;
        final fleet = _Fleet({
          localHost: [_refuse],
          relayCandidateHost: [_now],
        });
        final m = MqttManager(
          config: withRelay(),
          password: '',
          clientFactory: (c, id, {host}) {
            // Home answers once it is up.
            if ((host ?? c.host) == localHost && homeUp) {
              fleet.specs[localHost] = [_now];
            }
            return fleet.call(c, id, host: host);
          },
          homeProbe: (h, p) async {
            probedAt.add((async.elapsed - changedAt).inMilliseconds);
            return homeUp;
          },
        );
        m.noteNetwork(NetworkKind.mobile);
        m.connect();
        async.flushMicrotasks();
        expect(m.activeEndpoint, MqttEndpoint.relay);
        changedAt = async.elapsed;
        m.networkChanged(NetworkKind.wifiOrEthernet);
        async.flushMicrotasks();
        expect(
          m.activeEndpoint,
          MqttEndpoint.relay,
          reason: 'DHCP not settled: local refused',
        );
        async.elapse(const Duration(seconds: 4));
        homeUp = true;
        async.elapse(const Duration(seconds: 1));
        expect(m.activeEndpoint, MqttEndpoint.local);
        // 0 and the second 5000: each new attempt's own TCP check.
        expect(probedAt, [0, 300, 2000, 5000, 5000]);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a pending backoff is skipped; none waits for the next event', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_refuse],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 1883,
            protocol: MqttProtocol.tcp,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        m.connect();
        async.elapse(const Duration(seconds: 4)); // 1 s, then 2 s backoff
        final before = fleet.made.length;
        m.networkChanged(NetworkKind.none);
        async.flushMicrotasks();
        expect(fleet.made, hasLength(before));
        m.networkChanged(NetworkKind.mobile);
        async.flushMicrotasks();
        expect(fleet.made, hasLength(before + 1));
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  group('taps', () {
    test(
      'every tap checks silence: 5 s for 30 s after a change, else the keep-alive',
      () {
        fakeAsync((async) {
          final start = DateTime(2026, 11, 30, 12);
          var now = start;
          final fleet = _Fleet({
            localHost: [_now],
          });
          final m = MqttManager(
            config: const BrokerConfig(
              id: 'conn-1',
              host: localHost,
              port: 1883,
              protocol: MqttProtocol.tcp,
            ),
            password: '',
            now: () => now,
            clientFactory: fleet.call,
          );
          m.noteNetwork(NetworkKind.wifiOrEthernet);
          m.connect();
          async.flushMicrotasks();
          expect(m.tapSilence, isNull);
          now = now.add(const Duration(seconds: 6));
          bool? ok;
          m.readyForTap().then((v) => ok = v);
          async.flushMicrotasks();
          expect(ok, isTrue);
          expect(fleet.made, hasLength(1), reason: 'a quiet home is fine');

          m.networkChanged(NetworkKind.unknown); // the probe is acknowledged
          async.elapse(const Duration(milliseconds: 10));
          expect(m.tapSilence, const Duration(seconds: 5));
          now = now.add(const Duration(seconds: 6));
          ok = null;
          m.readyForTap().then((v) => ok = v);
          async.flushMicrotasks();
          expect(
            ok,
            isTrue,
            reason: '6 s silent after a change: asked, it answered',
          );
          expect(fleet.made, hasLength(1));
          expect(fleet.made.single.probes, hasLength(2));

          fleet.made.single.acks = false;
          now = now.add(const Duration(seconds: 6));
          ok = null;
          m.readyForTap().then((v) => ok = v);
          async.elapse(const Duration(milliseconds: 999));
          expect(ok, isNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(
            fleet.made,
            hasLength(2),
            reason: 'no answer in 1 s: replaced',
          );
          expect(ok, isTrue);
          now = now.add(const Duration(seconds: 31));
          expect(m.tapSilence, isNull);
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('a tap waits for the reconnect, and gives up after 4 s', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_okAfter(1000), _hang],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 1883,
            protocol: MqttProtocol.tcp,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        m.connect();
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 999));
        expect(ok, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(ok, isTrue);

        fleet.made.single.disconnect(); // the socket died
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1)); // the retry, which hangs
        ok = null;
        m.readyForTap().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 3999));
        expect(ok, isNull);
        async.elapse(const Duration(milliseconds: 1));
        expect(ok, isFalse);
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  group('taps after review', () {
    BrokerConfig local({
      ConnectionTransport transport = ConnectionTransport.mqtt,
    }) => BrokerConfig(
      id: 'conn-1',
      host: localHost,
      port: 1883,
      protocol: MqttProtocol.tcp,
      transport: transport,
    );

    test('a resume on the same network keeps a quiet broker for taps', () {
      fakeAsync((async) {
        var now = DateTime(2026);
        final fleet = _Fleet({
          localHost: [_now, _okAfter(4500)],
        });
        final m = MqttManager(
          config: local(),
          password: '',
          clientFactory: fleet.call,
          now: () => now,
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.flushMicrotasks();
        now = now.add(const Duration(seconds: 20));
        m.reconnectNow(network: NetworkKind.wifiOrEthernet); // the shade
        async.flushMicrotasks();
        expect(
          fleet.made.single.probes,
          hasLength(1),
          reason: 'the broker is asked once on resume',
        );
        expect(m.tapSilence, isNull, reason: 'no change: no 5 s window');
        now = now.add(const Duration(seconds: 1));
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.elapse(const Duration(seconds: 4));
        expect(ok, isTrue);
        expect(fleet.made, hasLength(1));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a tap during the liveness check waits for it', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_now, _now],
        });
        final m = MqttManager(
          config: local(),
          password: '',
          clientFactory: fleet.call,
        );
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        m.connect();
        async.flushMicrotasks();
        fleet.made.single.acks = false;
        m.networkChanged(NetworkKind.mobile);
        async.elapse(const Duration(milliseconds: 500));
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 1000));
        expect(ok, isNull, reason: 'not true on the socket being checked');
        async.elapse(const Duration(milliseconds: 500));
        expect(fleet.made, hasLength(2));
        expect(ok, isTrue);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test(
      'a quiet Zigbee2MQTT page is kept: it has no keep-alive to judge by',
      () {
        fakeAsync((async) {
          var now = DateTime(2026);
          final fleet = _Fleet({
            localHost: [_now],
          });
          final m = MqttManager(
            config: local(transport: ConnectionTransport.z2mPage),
            password: '',
            clientFactory: fleet.call,
            now: () => now,
          );
          m.connect();
          async.flushMicrotasks();
          now = now.add(const Duration(minutes: 5));
          bool? ok;
          m.readyForTap().then((v) => ok = v);
          async.flushMicrotasks();
          expect(ok, isTrue);
          expect(fleet.made, hasLength(1));
          m.dispose();
          async.flushMicrotasks();
        });
      },
    );

    test('the demo (never asked to connect) never tries', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          'demo.local': [_refuse],
        });
        final m = MqttManager(
          config: const BrokerConfig(
            id: 'demo',
            host: 'demo.local',
            port: 1883,
            protocol: MqttProtocol.tcp,
          ),
          password: '',
          clientFactory: fleet.call,
        );
        bool? ok;
        m.readyForTap().then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse, reason: 'at once, not after 4 s');
        m.networkChanged(NetworkKind.mobile);
        m.checkConnection();
        m.reconnectNow(network: NetworkKind.wifiOrEthernet);
        m.noteNetwork(NetworkKind.unknown);
        async.elapse(const Duration(seconds: 70));
        expect(fleet.made, isEmpty);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('offline at launch: the first network heard retries at once', () {
      fakeAsync((async) {
        final fleet = _Fleet({
          localHost: [_refuse, _refuse, _refuse, _now],
        });
        final m = MqttManager(
          config: local(),
          password: '',
          clientFactory: fleet.call,
        );
        m.connect();
        async.elapse(const Duration(seconds: 4)); // backoff now at 4 s
        final before = fleet.made.length;
        m.noteNetwork(NetworkKind.wifiOrEthernet);
        async.flushMicrotasks();
        expect(fleet.made, hasLength(before + 1));
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  test('the old-mode flag restores today\'s behaviour', () {
    fakeAsync((async) {
      final fleet = _Fleet({
        localHost: [_hang],
        relayCandidateHost: [_now],
      });
      final m = MqttManager(
        config: withRelay(),
        password: '',
        clientFactory: fleet.call,
        homeProbe: (h, p) async => false,
        oldNetSwitch: true,
      );
      m.noteNetwork(NetworkKind.mobile);
      m.connect();
      async.elapse(const Duration(milliseconds: 4999));
      expect(fleet.hosts, [
        localHost,
      ], reason: 'one after another, even on mobile');
      bool? ok;
      m.readyForTap().then((v) => ok = v);
      async.flushMicrotasks();
      expect(ok, isFalse, reason: 'a tap refuses while connecting');
      async.elapse(const Duration(milliseconds: 1));
      expect(fleet.hosts, [localHost, relayCandidateHost]);
      expect(m.activeEndpoint, MqttEndpoint.relay);
      m.networkChanged(NetworkKind.wifiOrEthernet);
      async.elapse(const Duration(seconds: 6));
      expect(
        fleet.made,
        hasLength(2),
        reason: 'a network change is only logged',
      );
      m.dispose();
      async.flushMicrotasks();
    });
  });
}
