import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/pro/pro.dart' show proStore;
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

/// Setting remote control up with a purchase (remote-setup-fix.md): what
/// goes to the relay, and the order of what follows its answer.
class _Mgr implements MqttManager {
  _Mgr(this.log);
  final List<String> log;
  final published = <(String, String)>[];

  @override
  bool get isConnected => true;

  @override
  MqttEndpoint? get activeEndpoint => MqttEndpoint.local;

  @override
  void publishRaw(String topic, String payload, {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) {
    log.add('hub');
    published.add((topic, payload));
  }

  @override
  BrokerConfig get config =>
      const BrokerConfig(id: 'c1', host: '192.168.1.10', port: 1883, protocol: MqttProtocol.tcp);

  @override
  PageDoorLink? get pageDoor => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The phone's store, saying when each thing is kept.
class _Store extends RemoteHomeStore {
  _Store(this.log) : super(const FlutterSecureStorage());
  final List<String> log;

  @override
  Future<void> write(String connectionId, RemoteHome home) async {
    await super.write(connectionId, home);
    log.add('login');
  }

  @override
  Future<void> writeFounderJson(String connectionId, Map<String, Object?> status) async {
    await super.writeFounderJson(connectionId, status);
    log.add('pass');
  }
}

Map<String, Object?> _admitted() => {
      'homeId': 'h0me1d',
      'hub': {'url': 'mqtts://relay.example:8883', 'username': 'hub-h0me1d', 'password': 'hubpw'},
      'phone': {'url': 'wss://relay.example/mqtt', 'username': 'phone-h0me1d-01', 'password': 'phonepw'},
    };

void main() {
  late HttpServer server;
  late List<(int, Object?)> answers;
  late List<Map<String, Object?>> seen;
  late List<String> log;
  late _Store store;
  late _Mgr mgr;
  late RemoteSetup setup;

  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    answers = [];
    seen = [];
    log = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final text = await utf8.decoder.bind(req).join();
      expect('${req.method} ${req.uri.path}', 'POST /v1/homes');
      seen.add(jsonDecode(text) as Map<String, Object?>);
      final (status, json) = answers.length > 1 ? answers.removeAt(0) : answers.first;
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(json));
      await req.response.close();
    });
    FlutterSecureStorage.setMockInitialValues({});
    store = _Store(log);
    mgr = _Mgr(log);
    setup = RemoteSetup(
      store,
      (_) async => mgr,
      api: 'http://127.0.0.1:${server.port}',
      purchaseToken: () async => 'tok',
      nonce: () => 'nonce-1-abcdefghijkl',
      now: () => DateTime.utc(2026, 12, 8),
    );
  });

  tearDown(() => server.close(force: true));

  test('a plain setup says it does not start over, as a real boolean', () async {
    answers = [(200, _admitted())];
    expect(await setup.setUp('c1'), RemoteSetupResult.ready);
    expect(seen.single, {'purchaseToken': 'tok', 'store': proStore, 'start_over': false});
  });

  test('after the yes, it says so', () async {
    answers = [(200, _admitted())];
    expect(await setup.setUp('c1', startOver: true), RemoteSetupResult.ready);
    expect(seen.single, {'purchaseToken': 'tok', 'store': proStore, 'start_over': true});
  });

  // The verifier reads a missing store as Play and would refuse Apple's
  // receipt (docs/design/ios-3.12.md): run with ZIGDASH_FLAVOR=appstore too.
  test('the purchase names its store', () async {
    const flavor = String.fromEnvironment('ZIGDASH_FLAVOR');
    expect(proStore, flavor == 'appstore' ? 'apple' : 'play');
    answers = [(200, _admitted())];
    await setup.setUp('c1', startOver: true);
    expect(seen.single['store'], proStore);
    expect(seen.single['start_over'], isTrue);
  });

  test('home_in_use: its own answer, and nothing reaches the hub or the phone', () async {
    answers = [(409, {'error': 'home_in_use'})];
    expect(await setup.setUp('c1'), RemoteSetupResult.homeInUse);
    expect(mgr.published, isEmpty);
    expect(await store.read('c1'), isNull);
    expect(log, isEmpty);
  });

  test('any other 409 is a refusal, not the question', () async {
    answers = [(409, {'error': 'phone limit reached'})];
    expect(await setup.setUp('c1', startOver: true), RemoteSetupResult.refused);
    answers = [(409, null)];
    expect(await setup.setUp('c1'), RemoteSetupResult.refused);
    expect(log, isEmpty);
  });

  test('the login is kept on the phone before the hub is told, with the same key', () async {
    answers = [(200, _admitted())];
    await setup.setUp('c1');
    expect(log, ['login', 'hub']);
    final sent = jsonDecode(mgr.published.single.$2) as Map;
    expect(sent['key'], base64.encode((await store.read('c1'))!.key));
  });

  test("a founder's code: the login and the pass are kept before the hub is told", () async {
    answers = [(200, {..._admitted(), 'kind': 'founder', 'expires_at': DateTime.utc(2027, 2, 14).millisecondsSinceEpoch})];
    expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.ready);
    expect(log, ['login', 'pass', 'hub']);
    expect(seen.single.containsKey('start_over'), isFalse);
    expect(await store.readRedeemNonce('c1'), isNull);
  });
}
