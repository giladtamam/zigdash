// Setting remote control up on a home reached through Zigbee2MQTT's page or
// Home Assistant (docs/design/plus-all-z2m.md §1 "the ok wait", §3): where
// the key may go, and what happens when the page's Engine doesn't answer.
// The relay is a server on 127.0.0.1; the page is test/mqtt's fake.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

import '../mqtt/fake_z2m_page.dart';

const _remoteSet = 'zigdash/remote/set';

/// A connection that is not a page: what was published, and where it is.
class _Mgr implements MqttManager {
  _Mgr(this.config, this.endpoint, {this.connected = true});

  @override
  final BrokerConfig config;
  MqttEndpoint? endpoint;
  bool connected;
  final published = <(String, String)>[];

  @override
  bool get isConnected => connected;

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  PageDoorLink? get pageDoor => null;

  @override
  void publishRaw(String topic, String payload, {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) =>
      published.add((topic, payload));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BrokerConfig _cfg(ConnectionTransport transport, String host, {MqttProtocol protocol = MqttProtocol.ws, String? remote}) =>
    BrokerConfig(id: 'c1', host: host, port: 8080, protocol: protocol, transport: transport, remoteHost: remote);

Map<String, Object?> _admitted() => {
  'homeId': 'h0me1d',
  'hub': {'url': 'mqtts://relay.example:8883', 'username': 'hub-h0me1d', 'password': 'hubpw'},
  'phone': {'url': 'wss://relay.example/mqtt', 'username': 'phone-h0me1d-01', 'password': 'phonepw'},
};

/// A page whose Engine has the door, and a manager connected to it at a
/// home address (the fake's own manager names a host outside).
Future<(FakeZ2mPage, MqttManager)> _pageHome({String host = '192.168.1.5', MqttProtocol protocol = MqttProtocol.ws}) async {
  final page = FakeZ2mPage();
  page.extensions[engineExtensionName] = doorEngineSource('4.0.0');
  page
    ..up = true
    ..engine = (FakeEngine(page, doorEngineSource('4.0.0'))..start())
    ..kept['bridge/extensions'] = [
      {'name': engineExtensionName, 'code': ''},
    ];
  final mgr = MqttManager(
    config: _cfg(ConnectionTransport.z2mPage, host, protocol: protocol),
    password: '',
    clientIdOverride: 'zd-test',
    clientFactory: (config, clientId, {host}) => Z2mFrontendClient(
      Uri(scheme: 'ws', host: 'hub.test', port: 8080, path: '/api'),
      clientId,
      connector: page.connect,
    ),
    watchCert: (mc.MqttClient _, BrokerConfig _, void Function() _) {},
  );
  addTearDown(mgr.dispose);
  unawaited(mgr.connect());
  await mgr.status$.firstWhere((s) => s == MqttStatus.connected);
  await mgr.doorState$.firstWhere((s) => s == PageDoorState.open);
  return (page, mgr);
}

void main() {
  late HttpServer server;
  late List<String> calls;
  late Map<String, (int, Object?)> answers;
  late RemoteHomeStore store;
  late MqttManager mgr;
  late RemoteSetup setup;

  /// Runs while the relay's HTTP call is being answered.
  void Function()? onCall;

  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    calls = [];
    onCall = null;
    answers = {
      'POST /v1/homes': (200, _admitted()),
      'POST /v1/homes/h0me1d/hub': (200, {'hub': {'url': 'mqtts://relay.example:8883', 'username': 'hub-h0me1d', 'password': 'hubpw2'}}),
      'DELETE /v1/homes/h0me1d/phones/phone-h0me1d-01': (200, {'ok': true}),
    };
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      final call = '${req.method} ${req.uri.path}';
      calls.add(call);
      onCall?.call();
      final (status, json) = answers[call] ?? (404, {'error': 'no such route'});
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(json));
      await req.response.close();
    });
    FlutterSecureStorage.setMockInitialValues({});
    store = RemoteHomeStore(const FlutterSecureStorage());
    setup = RemoteSetup(
      store,
      (_) async => mgr,
      api: 'http://127.0.0.1:${server.port}',
      purchaseToken: () async => 'tok',
      nonce: () => 'nonce-1-abcdefghijkl',
      now: () => DateTime.utc(2026, 12, 21),
    );
  });

  tearDown(() => server.close(force: true));

  Future<void> paired() => store.write(
    'c1',
    RemoteHome(
      homeId: 'h0me1d', url: 'wss://relay.example/mqtt', username: 'phone-h0me1d-01', password: 'phonepw',
      key: Uint8List.fromList(List.filled(32, 7)),
    ),
  );

  group('a page home, at home', () {
    test('setUp: the Engine takes its login through the door and says ok', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      final sent = jsonDecode(page.engine!.remoteSets.single) as Map;
      expect(sent['username'], 'hub-h0me1d');
      expect(sent['key'], base64.encode((await store.read('c1'))!.key));
      // Through the door only: never a publish, never on the broker.
      expect(page.received.map((f) => f.$1).toSet(), {'zigdash/in'});
      expect(page.broker.containsKey(_remoteSet), isFalse);
    });

    test('setUp with no ok: hubNotReached after 2 s, with everything stored first', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      page.engine!.answersOk = false;
      final sw = Stopwatch()..start();
      expect(await setup.setUp('c1'), RemoteSetupResult.hubNotReached);
      // The door's own 2 s; no upper bound, so a loaded machine can't fail it.
      expect(sw.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 1900)));
      // Nothing half-stored: this phone has its login and the key the hub
      // was sent, so "Reconnect hub" can send it again.
      final login = await store.read('c1');
      expect(login?.username, 'phone-h0me1d-01');
      expect((jsonDecode(page.engine!.remoteSets.single) as Map)['key'], base64.encode(login!.key));

      // Reconnect hub: the same key, a fresh hub login.
      page.engine!.answersOk = true;
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.ready);
      final again = jsonDecode(page.engine!.remoteSets.last) as Map;
      expect(again['key'], base64.encode(login.key));
      expect(again['password'], 'hubpw2');
    });

    test('setUp whose socket closes under the wait: hubNotReached at once', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      page.engine!.answersOk = false;
      final result = setup.setUp('c1');
      // The relay answered and the frame went out; then the page goes.
      while (page.engine!.remoteSets.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final sw = Stopwatch()..start();
      page.dropClients();
      expect(await result, RemoteSetupResult.hubNotReached);
      // Not the 2 s wait: the closed socket ended it.
      expect(sw.elapsed, lessThan(const Duration(milliseconds: 1900)));
      expect(await store.read('c1'), isNotNull);
    });

    test("a founder's code with no ok: hubNotReached, the pass and the login kept, the nonce gone", () async {
      final (page, m) = await _pageHome();
      mgr = m;
      page.engine!.answersOk = false;
      final ends = DateTime.utc(2027, 2, 14);
      answers['POST /v1/homes'] = (200, {..._admitted(), 'kind': 'founder', 'expires_at': ends.millisecondsSinceEpoch});
      final (r, until) = await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2');
      expect(r, FounderRedeemResult.hubNotReached);
      expect(until?.toUtc(), ends);
      expect(await store.read('c1'), isNotNull);
      expect((await store.readFounder('c1'))?.founder, isTrue);
      // A second try can't run into "code already used" with a stale nonce.
      expect(await store.readRedeemNonce('c1'), isNull);
    });

    test('reconnectHub with no ok: hubNotReached', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      await paired();
      page.engine!.answersOk = false;
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.hubNotReached);
      expect(calls, ['POST /v1/homes/h0me1d/hub']);
    });

    test('turnOff: the Engine says ok', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      await paired();
      expect(await setup.turnOff('c1'), isTrue);
      expect(page.engine!.remoteSets, ['{"off":true}']);
      expect(calls, ['DELETE /v1/homes/h0me1d/phones/phone-h0me1d-01']);
      expect(await store.read('c1'), isNull);
    });

    test('turnOff with no answer: the relay and this phone finish, and it says the hub was not told', () async {
      final (page, m) = await _pageHome();
      mgr = m;
      await paired();
      page.engine!.answersOk = false;
      expect(await setup.turnOff('c1'), isFalse);
      expect(calls, ['DELETE /v1/homes/h0me1d/phones/phone-h0me1d-01']);
      expect(await store.read('c1'), isNull);
    });

    test('a page in clear on a public address: not here, and the relay is never asked', () async {
      final (page, m) = await _pageHome(host: 'z2m.example.com');
      mgr = m;
      await paired();
      expect(await setup.setUp('c1'), RemoteSetupResult.notAtHome);
      expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.notAtHome);
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.notAtHome);
      expect(calls, isEmpty);
      expect(page.engine!.remoteSets, isEmpty);
    });

    test('a page over wss on a public address: here', () async {
      final (page, m) = await _pageHome(host: 'z2m.example.com', protocol: MqttProtocol.wss);
      mgr = m;
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(page.engine!.remoteSets, hasLength(1));
    });
  });

  group('a page home, away on the relay', () {
    test('turnOff tells the hub through the relay, with no door to wait for', () async {
      final relay = _Mgr(_cfg(ConnectionTransport.z2mPage, '192.168.1.5'), MqttEndpoint.relay);
      mgr = relay;
      await paired();
      expect(await setup.turnOff('c1'), isTrue);
      expect(relay.published, [(_remoteSet, '{"off":true}')]);
      expect(calls, ['DELETE /v1/homes/h0me1d/phones/phone-h0me1d-01']);
      expect(await store.read('c1'), isNull);
    });

    test('nothing is set up or reconnected from there', () async {
      final relay = _Mgr(_cfg(ConnectionTransport.z2mPage, '192.168.1.5'), MqttEndpoint.relay);
      mgr = relay;
      await paired();
      expect(await setup.setUp('c1'), RemoteSetupResult.notAtHome);
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.notAtHome);
      expect(calls, isEmpty);
      expect(relay.published, isEmpty);
    });
  });

  group('the connection moves to the relay while the relay is asked', () {
    for (final transport in [ConnectionTransport.z2mPage, ConnectionTransport.mqtt]) {
      _Mgr moving() {
        final m = _Mgr(_cfg(transport, '192.168.1.5', protocol: MqttProtocol.tcp), MqttEndpoint.local);
        onCall = () => m.endpoint = MqttEndpoint.relay;
        return m;
      }

      test('setUp ($transport): the login is not handed over, and it is not "ready"', () async {
        final m = moving();
        mgr = m;
        expect(await setup.setUp('c1'), RemoteSetupResult.hubNotReached);
        expect(calls, ['POST /v1/homes']);
        expect(m.published, isEmpty);
        // Kept, so "Reconnect the hub" at home sends it.
        expect(await store.read('c1'), isNotNull);
      });

      test('reconnectHub ($transport): the same', () async {
        final m = moving();
        mgr = m;
        await paired();
        expect(await setup.reconnectHub('c1'), RemoteSetupResult.hubNotReached);
        expect(calls, ['POST /v1/homes/h0me1d/hub']);
        expect(m.published, isEmpty);
      });

      test("a founder's code ($transport): the same", () async {
        final m = moving();
        mgr = m;
        answers['POST /v1/homes'] = (200, {..._admitted(), 'kind': 'founder', 'expires_at': DateTime.utc(2027, 2, 14).millisecondsSinceEpoch});
        final (r, _) = await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2');
        expect(r, FounderRedeemResult.hubNotReached);
        expect(m.published, isEmpty);
      });
    }

    test('a connection that dropped meanwhile: not "ready" either', () async {
      final m = _Mgr(_cfg(ConnectionTransport.z2mPage, '192.168.1.5'), MqttEndpoint.local);
      onCall = () => m.connected = false;
      mgr = m;
      await paired();
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.hubNotReached);
      expect(m.published, isEmpty);
    });

    test('turnOff is not held back: away, the hub is told through the relay', () async {
      final m = _Mgr(_cfg(ConnectionTransport.z2mPage, '192.168.1.5'), MqttEndpoint.local);
      onCall = () => m.endpoint = MqttEndpoint.relay;
      mgr = m;
      await paired();
      expect(await setup.turnOff('c1'), isTrue);
      expect(m.published, [(_remoteSet, '{"off":true}')]);
    });
  });

  group('a Home Assistant home', () {
    test('at home: the login goes to the hub over Home Assistant\'s MQTT', () async {
      final ha = _Mgr(_cfg(ConnectionTransport.homeAssistant, 'http://192.168.1.20:8123'), MqttEndpoint.local);
      mgr = ha;
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(ha.published.single.$1, _remoteSet);
      expect(await setup.reconnectHub('c1'), RemoteSetupResult.ready);
      expect(await setup.turnOff('c1'), isTrue);
      expect(ha.published.last, (_remoteSet, '{"off":true}'));
    });

    test('over https from outside: allowed', () async {
      mgr = _Mgr(_cfg(ConnectionTransport.homeAssistant, 'https://xyz.ui.nabu.casa'), MqttEndpoint.local);
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
    });

    test('in clear on a public address: turned on at home only', () async {
      final ha = _Mgr(_cfg(ConnectionTransport.homeAssistant, 'http://ha.example.com:8123'), MqttEndpoint.local);
      mgr = ha;
      expect(await setup.setUp('c1'), RemoteSetupResult.notAtHome);
      expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.notAtHome);
      expect(calls, isEmpty);
      expect(ha.published, isEmpty);
    });
  });

  group('a home on its broker', () {
    BrokerConfig broker() => _cfg(ConnectionTransport.mqtt, '192.168.1.10', protocol: MqttProtocol.tcp, remote: '100.64.0.1');

    test('at home: as before', () async {
      final m = _Mgr(broker(), MqttEndpoint.local);
      mgr = m;
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(m.published.single.$1, _remoteSet);
    });

    test('setUp no longer lets its remote address through', () async {
      final m = _Mgr(broker(), MqttEndpoint.remote);
      mgr = m;
      expect(await setup.setUp('c1'), RemoteSetupResult.notAtHome);
      expect(calls, isEmpty);
      expect(m.published, isEmpty);
    });

    test('turnOff while not connected: the relay and this phone finish; the hub was not told', () async {
      final m = _Mgr(broker(), null, connected: false);
      mgr = m;
      await paired();
      expect(await setup.turnOff('c1'), isFalse);
      expect(m.published, isEmpty);
      expect(calls, ['DELETE /v1/homes/h0me1d/phones/phone-h0me1d-01']);
      expect(await store.read('c1'), isNull);
    });

    test('turnOff on this phone only tells nobody, and says nothing was owed', () async {
      final m = _Mgr(broker(), MqttEndpoint.local);
      mgr = m;
      await paired();
      expect(await setup.turnOff('c1', everywhere: false), isTrue);
      expect(m.published, isEmpty);
      expect(await store.read('c1'), isNull);
    });
  });
}
