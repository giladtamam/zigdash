import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart' show Connection;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/features/people/people_broker_login.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';

import '../gates/fake_hub.dart';

final _key = Uint8List.fromList(List<int>.generate(32, (i) => i));
const _real = 'ebVWLo_mVPlAeLES6KmLp5AfhTrmlb7X4OORC60ElmQ';
const _forged = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

String _state({Object? sealed, String? plain = _forged, bool on = true}) => jsonEncode({
      'v': 1,
      'on': on,
      'enginePub': ?plain,
      'sealed': ?sealed,
      'autoClose': ['0xabc'],
      'phones': [
        {'id': 'a1', 'n': 'Dana'},
        {'id': 'b2'},
      ],
    });

String _seal(Uint8List key, Map<String, Object?> m) => base64.encode(RemoteSeal.seal(key, m));

void main() {
  test('the broker check dials the address the live connection reached; by name over TLS and plain WebSocket', () {
    expect(peopleCheckHost('broker.local', MqttProtocol.tcp, '192.168.1.20'), '192.168.1.20');
    expect(peopleCheckHost('broker.local', MqttProtocol.tcp, null), isNull);
    expect(peopleCheckHost('192.168.1.20', MqttProtocol.tcp, null), '192.168.1.20');
    expect(peopleCheckHost('broker.local', MqttProtocol.ws, null), 'broker.local');
    expect(peopleCheckHost('broker.local', MqttProtocol.tcpSsl, '192.168.1.20'), 'broker.local');
    expect(peopleCheckHost('broker.local', MqttProtocol.wss, null), 'broker.local');
  });

  test('the check dials what the live connection reached, never the name', () async {
    final hub = _Reached('192.168.1.20');
    addTearDown(hub.dispose);
    Connection home(MqttProtocol protocol) => Connection(
          transport: ConnectionTransport.mqtt,
          id: 'c1',
          name: 'Home',
          host: 'broker.local',
          port: 1883,
          protocol: protocol,
          keepAliveSeconds: 60,
          autoConnect: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
    final dialed = <String>[];
    Future<bool?> dial(BrokerConfig c) async {
      dialed.add('${c.host}:${c.port}');
      return false;
    }

    expect(await peopleBrokerCheck(home(MqttProtocol.tcp), hub, dial: dial), isFalse);
    hub.ip = null;
    expect(await peopleBrokerCheck(home(MqttProtocol.tcp), hub, dial: dial), isNull);
    expect(dialed, ['192.168.1.20:1883']);
    // A broker restart cleared the live address: the pinned one is dialed.
    expect(await peopleBrokerCheck(home(MqttProtocol.tcp), hub, pinnedIp: '192.168.1.20', dial: dial), isFalse);
    expect(dialed, ['192.168.1.20:1883', '192.168.1.20:1883']);
  });

  test('the Zigbee2MQTT user rule: another user online is skipped; the same user, none or offline is written', () {
    Z2mBridge bridge(Object? user, {bool online = true}) => (
          online: online,
          info: {
            'config': {
              'mqtt': {'server': 'mqtt://localhost:1883', 'user': ?user},
            },
          },
        );
    expect(z2mKeepsOwnLogin(bridge('homeassistant'), 'zigdash'), isTrue);
    expect(z2mKeepsOwnLogin(bridge('zigdash'), 'zigdash'), isFalse);
    expect(z2mKeepsOwnLogin(bridge(null), 'zigdash'), isFalse);
    expect(z2mKeepsOwnLogin(bridge(''), 'zigdash'), isFalse);
    expect(z2mKeepsOwnLogin(bridge(7), 'zigdash'), isFalse);
    expect(z2mKeepsOwnLogin(bridge('homeassistant', online: false), 'zigdash'), isFalse);
  });

  test('peopleBrokerCheck: a home not on MQTT returns null, never dialing', () async {
    final hub = _Reached('192.168.1.20');
    addTearDown(hub.dispose);
    var dialed = 0;
    for (final t in [ConnectionTransport.homeAssistant, ConnectionTransport.z2mPage]) {
      final conn = Connection(
        transport: t,
        id: 'c1',
        name: 'Home',
        host: '192.168.1.20',
        port: 1883,
        protocol: MqttProtocol.tcp,
        keepAliveSeconds: 60,
        autoConnect: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(
          await peopleBrokerCheck(conn, hub, dial: (_) async {
            dialed++;
            return true;
          }),
          isNull,
          reason: t.name);
    }
    expect(dialed, 0);
  });

  group('brokerLogin against a broker on a socket', () {
    Connection home(int port, {String host = '127.0.0.1'}) => Connection(
          transport: ConnectionTransport.mqtt,
          id: 'c1',
          name: 'Home',
          host: host,
          port: port,
          protocol: MqttProtocol.tcp,
          keepAliveSeconds: 60,
          autoConnect: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );

    /// A broker on 127.0.0.1 that answers each CONNECT by its username
    /// ([answer]: a return code, or null for no answer); every CONNECT it
    /// read is in [seen].
    Future<int> broker(int? Function(String? user) answer, List<_Connect> seen) async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      addTearDown(() async {
        for (final s in sockets) {
          s.destroy();
        }
        await server.close();
      });
      server.listen((socket) {
        sockets.add(socket);
        unawaited(socket.done.catchError((_) {}));
        final buf = <int>[];
        socket.listen((data) {
          buf.addAll(data);
          while (true) {
            final c = _Connect.take(buf);
            if (c == null) return;
            seen.add(c);
            final code = answer(c.user);
            if (code != null) socket.add([0x20, 0x02, 0x00, code]);
          }
        }, onError: (_) {});
      });
      return server.port;
    }

    test('an empty user or password is refused without dialing', () async {
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      var dialed = 0;
      Future<int?> dial(BrokerConfig c, String? u, String? p) async {
        dialed++;
        return 0;
      }

      expect(await brokerLogin(home(1883), hub, '', 'pw', dial: dial), BrokerLogin.refused);
      expect(await brokerLogin(home(1883), hub, 'zigdash', '', dial: dial), BrokerLogin.refused);
      expect(dialed, 0);
    });

    test('a Home that is not an MQTT broker: no answer, without dialing', () async {
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      var dialed = 0;
      Future<int?> dial(BrokerConfig c, String? u, String? p) async {
        dialed++;
        return 0;
      }

      for (final t in [ConnectionTransport.homeAssistant, ConnectionTransport.z2mPage]) {
        final conn = home(1883).copyWith(transport: Value(t));
        expect(await brokerLogin(conn, hub, 'zigdash', 'pw', dial: dial), BrokerLogin.noAnswer, reason: '$t');
      }
      expect(dialed, 0);
    });

    test('a random login taken: the broker checks no passwords yet', () async {
      final seen = <_Connect>[];
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      final port = await broker((_) => 0, seen);
      expect(await brokerLogin(home(port), hub, 'zigdash', 'pw'), BrokerLogin.notChecked);
      expect(seen.map((c) => c.user), everyElement(isNot('zigdash')));
      expect(seen.first.user, startsWith('zd-'));
      expect(seen.first.pass, isNotEmpty);
    });

    test('random refused, then the owner\'s login taken: ok, as MQTT 3.1', () async {
      final seen = <_Connect>[];
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      final port = await broker((u) => u == 'zigdash' ? 0 : 5, seen);
      expect(await brokerLogin(home(port), hub, 'zigdash', r'p{value}w'), BrokerLogin.ok);
      expect(seen.last.user, 'zigdash');
      expect(seen.last.pass, r'p{value}w');
      for (final c in seen) {
        expect(c.protocol, 'MQIsdp');
        expect(c.version, 3);
      }
    });

    test('random refused, then the owner\'s refused: the login didn\'t work', () async {
      final seen = <_Connect>[];
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      final port = await broker((u) => u == 'zigdash' ? 4 : 5, seen);
      expect(await brokerLogin(home(port), hub, 'zigdash', 'pw'), BrokerLogin.refused);
      expect(seen.map((c) => c.user), contains('zigdash'));
    });

    test('random gets no answer: stops before the owner\'s login', () async {
      final seen = <_Connect>[];
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      final port = await broker((_) => null, seen);
      expect(await brokerLogin(home(port), hub, 'zigdash', 'pw'), BrokerLogin.noAnswer);
      expect(seen, isNotEmpty);
      expect(seen.map((c) => c.user), everyElement(isNot('zigdash')));
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('a refusal with 1–3: no answer', () async {
      for (final code in [1, 2, 3]) {
        final seen = <_Connect>[];
        final hub = _Reached('127.0.0.1');
        addTearDown(hub.dispose);
        final port = await broker((_) => code, seen);
        expect(await brokerLogin(home(port), hub, 'zigdash', 'pw'), BrokerLogin.noAnswer, reason: 'code $code');
        expect(seen.map((c) => c.user), everyElement(isNot('zigdash')), reason: 'code $code');
      }
      // ... and the owner's login refused with 1–3 too.
      final seen = <_Connect>[];
      final hub = _Reached('127.0.0.1');
      addTearDown(hub.dispose);
      final port = await broker((u) => u == 'zigdash' ? 3 : 5, seen);
      expect(await brokerLogin(home(port), hub, 'zigdash', 'pw'), BrokerLogin.noAnswer);
    });

    test('a lost live address: the pinned one is dialed', () async {
      final hub = _Reached(null);
      addTearDown(hub.dispose);
      final hosts = <String>[];
      Future<int?> dial(BrokerConfig c, String? u, String? p) async {
        hosts.add(c.host);
        return u == 'zigdash' ? 0 : 5;
      }

      expect(await brokerLogin(home(1883, host: 'hub.local'), hub, 'zigdash', 'pw', dial: dial), BrokerLogin.noAnswer);
      expect(hosts, isEmpty);
      expect(
          await brokerLogin(home(1883, host: 'hub.local'), hub, 'zigdash', 'pw', pinnedIp: '192.168.1.64', dial: dial),
          BrokerLogin.ok);
      expect(hosts, ['192.168.1.64', '192.168.1.64']);
    });
  });

  group('the state', () {
    test('the engine key only from `sealed`, opened with the Home key', () {
      final s = PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'at': 1, 'dir': 's'})), _key)!;
      expect(s.on, isTrue);
      expect(s.enginePub, _real);
      expect(s.autoClose, ['0xabc']);
      expect(s.phones.map((p) => (p.id, p.name)), [('a1', 'Dana'), ('b2', null)]);
    });

    test('a forged plain key is ignored: alone, beside another key\'s seal, or a seal saying "c"', () {
      expect(PeopleHubState.parse(_state(), _key)!.enginePub, isNull);
      final other = Uint8List.fromList(List<int>.filled(32, 7));
      expect(PeopleHubState.parse(_state(sealed: _seal(other, {'enginePub': _real, 'dir': 's'})), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'dir': 'c'})), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: 'not base64!'), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'dir': 's'})), null)!.enginePub, isNull);
    });

    test('off, and what isn\'t a state', () {
      expect(PeopleHubState.parse('{"v":1,"on":false}', _key)!.on, isFalse);
      expect(PeopleHubState.parse('{"v":2,"on":true}', _key), isNull);
      expect(PeopleHubState.parse('nope', _key), isNull);
    });
  });

  test('off after a delete waits for a connection still starting, then sends; prefs forgotten either way', () async {
    SharedPreferences.setMockInitialValues({peopleOnKey('c1'): true});
    final prefs = await SharedPreferences.getInstance();
    final hub = FakeHub()..endpoint = MqttEndpoint.relay;
    addTearDown(hub.dispose);
    hub.drop();
    final sent = <Map<String, Object?>>[];
    hub.onPublish = (topic, body) => sent.add(body);
    final login = RemoteHome(homeId: '0123456789abcdef', url: 'wss://x/mqtt', username: 'u', password: 'p', key: Uint8List(32));
    final off = peopleOffAfterDelete(mgr: hub, login: login, prefs: prefs, connectionId: 'c1', timeout: const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(sent, isEmpty, reason: 'not connected yet');
    hub.reconnect();
    expect(await off, isTrue);
    expect(sent, [
      {'off': true},
    ]);
    expect(prefs.getBool(peopleOnKey('c1')), isNull);
    // Never connected within the wait: not sent, forgotten all the same.
    await prefs.setBool(peopleOnKey('c1'), true);
    hub.drop();
    sent.clear();
    expect(await peopleOffAfterDelete(mgr: hub, login: login, prefs: prefs, connectionId: 'c1', timeout: const Duration(milliseconds: 100)), isFalse);
    expect(sent, isEmpty);
    expect(prefs.getBool(peopleOnKey('c1')), isNull);
  });

  test('a set goes out as it is: a `{value}` in it is never replaced', () {
    final hub = FakeHub()..endpoint = MqttEndpoint.relay;
    addTearDown(hub.dispose);
    expect(peoplePublishSet(hub, _key, {'name': 'a {value} b'}), isTrue);
    expect(hub.published.single.$2, {'name': 'a {value} b'});
  });

  test('a set at home: the body sealed with `at` (always later) and dir "c"', () {
    final a = RemoteSeal.unseal(_key, base64.decode(peopleSetPayload(_key, {'servicePub': _real}, now: () => 5000)))!;
    expect(a, {'servicePub': _real, 'at': 5000, 'dir': 'c'});
    final b = RemoteSeal.unseal(_key, base64.decode(peopleSetPayload(_key, {'off': true}, now: () => 5000)))!;
    expect(b['at'], 5001);
  });

  group('brokerLetsAnyoneIn against a broker on a socket', () {
    /// A broker on 127.0.0.1 that answers a CONNECT once with [connack] (a
    /// return code), or with nothing when null.
    Future<int> broker(int? connack, {bool hangUp = false}) async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      addTearDown(() async {
        for (final s in sockets) {
          s.destroy();
        }
        await server.close();
      });
      server.listen((socket) {
        sockets.add(socket);
        unawaited(socket.done.catchError((_) {}));
        var answered = false;
        socket.listen((_) {
          if (connack == null || answered) return;
          answered = true;
          socket.add([0x20, 0x02, 0x00, connack]);
          if (hangUp) unawaited(socket.flush().then((_) => socket.destroy(), onError: (_) {}));
        }, onError: (_) {});
      });
      return server.port;
    }

    BrokerConfig at(int port) => BrokerConfig(id: 'c', host: '127.0.0.1', port: port, protocol: MqttProtocol.tcp);

    test('a broker that lets an anonymous login in: true', () async {
      expect(await brokerLetsAnyoneIn(at(await broker(0))), isTrue);
    });

    test('a broker that lets it in, then hangs up: true', () async {
      expect(await brokerLetsAnyoneIn(at(await broker(0, hangUp: true))), isTrue);
    });

    test('a broker that refuses it: false', () async {
      expect(await brokerLetsAnyoneIn(at(await broker(5))), isFalse);
      expect(await brokerLetsAnyoneIn(at(await broker(4))), isFalse);
    });

    test('a broker that refuses for another reason: null', () async {
      for (final code in [1, 2, 3]) {
        expect(await brokerLetsAnyoneIn(at(await broker(code))), isNull, reason: 'code $code');
      }
    });

    test('nothing on the port: null', () async {
      final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = free.port;
      await free.close();
      expect(await brokerLetsAnyoneIn(at(port)), isNull);
    });

    test('a broker that never answers: null', () async {
      expect(await brokerLetsAnyoneIn(at(await broker(null))), isNull);
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  group('the gate page\'s broker check', () {
    late SharedPreferences prefs;
    late DateTime now;
    late int checks;
    late bool? answer;
    late FakeHub hub;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      now = DateTime(2026, 12, 4, 9);
      checks = 0;
      answer = true;
      hub = FakeHub();
      addTearDown(hub.dispose);
    });

    /// [on]: this phone turned People on; [hubOn]: what the state says.
    ProviderContainer container({bool on = true, bool? hubOn}) {
      if (on) prefs.setBool(peopleOnKey('c1'), true);
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        peopleStateProvider.overrideWith((ref, _) => Stream.value(PeopleHubState(on: hubOn ?? on))),
        peopleCheckNowProvider.overrideWithValue(() => now),
        peopleBrokerCheckProvider.overrideWithValue((_, {pinnedIp}) async {
          checks++;
          return answer;
        }),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<bool> read(ProviderContainer c) async {
      final sub = c.listen(peopleOnProvider('c1'), (_, _) {});
      await c.read(peopleStateProvider('c1').future);
      final r = await c.read(peopleBrokerOpenProvider('c1').future);
      sub.close();
      return r;
    }

    test('an answer the People screen kept: used, not checked again', () async {
      await peopleKeepBrokerCheck(prefs, 'c1', false, now);
      expect(await read(container()), isFalse);
      expect(checks, 0);
    });

    test('People off: never checked', () async {
      expect(await read(container(on: false)), isFalse);
      expect(checks, 0);
    });

    test('a forged `on:false` on the broker: still checked, still warned', () async {
      expect(await read(container(hubOn: false)), isTrue);
      expect(checks, 1);
    });

    test('a forged `on:true` where this phone never turned People on: not checked', () async {
      expect(await read(container(on: false, hubOn: true)), isFalse);
      expect(checks, 0);
    });

    test('People seen on at home, not turned on by this phone: not checked', () async {
      await prefs.setBool(peopleSeenKey('c1'), true);
      expect(await read(container(on: false, hubOn: true)), isFalse);
      expect(checks, 0);
    });

    test('at most once a day, the answer kept in between', () async {
      expect(await read(container()), isTrue);
      answer = false;
      now = now.add(const Duration(hours: 23));
      expect(await read(container()), isTrue);
      expect(checks, 1);
      now = now.add(const Duration(hours: 2));
      expect(await read(container()), isFalse);
      expect(checks, 2);
      // No answer (away): the last one stands.
      answer = null;
      now = now.add(const Duration(days: 1));
      expect(await read(container()), isFalse);
    });

    test('away: not checked; no answer: checked again next time', () async {
      hub.endpoint = MqttEndpoint.relay;
      expect(await read(container()), isFalse);
      expect(checks, 0);
      hub.endpoint = MqttEndpoint.local;
      answer = null;
      expect(await read(container()), isFalse);
      expect(checks, 1);
      answer = true;
      expect(await read(container()), isTrue);
      expect(checks, 2);
    });
  });
}

/// An MQTT CONNECT as a broker reads it.
class _Connect {
  _Connect(this.protocol, this.version, this.user, this.pass);
  final String protocol;
  final int version;
  final String? user;
  final String? pass;

  /// Takes the first whole packet off [buf]: a CONNECT, or null when none
  /// is whole yet (any other packet is dropped).
  static _Connect? take(List<int> buf) {
    while (buf.length >= 2) {
      var len = 0;
      var mul = 1;
      var i = 1;
      while (true) {
        if (i >= buf.length) return null;
        final b = buf[i++];
        len += (b & 0x7f) * mul;
        mul *= 128;
        if (b & 0x80 == 0) break;
      }
      if (buf.length < i + len) return null;
      final type = buf[0] >> 4;
      final body = buf.sublist(i, i + len);
      buf.removeRange(0, i + len);
      if (type != 1) continue;
      var at = 0;
      String str() {
        final n = (body[at] << 8) | body[at + 1];
        final s = utf8.decode(body.sublist(at + 2, at + 2 + n));
        at += 2 + n;
        return s;
      }

      final protocol = str();
      final version = body[at++];
      final flags = body[at++];
      at += 2; // keep-alive
      str(); // client id
      if (flags & 0x04 != 0) {
        str(); // will topic
        str(); // will message
      }
      final user = flags & 0x80 != 0 ? str() : null;
      final pass = flags & 0x40 != 0 ? str() : null;
      return _Connect(protocol, version, user, pass);
    }
    return null;
  }
}

/// A live connection that reached [ip].
class _Reached extends FakeHub {
  _Reached(this.ip);
  String? ip;

  @override
  String? get connectedIp => ip;
}
