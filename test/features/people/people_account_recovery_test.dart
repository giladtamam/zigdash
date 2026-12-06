// A delete whose answer is lost, settled by the next signed call: the real
// PeopleClient.signedCall against a fake verifier on loopback, and the
// account provider's hook turning People off on the owned Homes' hubs.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_push.dart' show PushRegistration;
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/people/people_account.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';

import '../gates/fake_hub.dart';

const _a = '0123456789abcdef';
final _seed = base64.encode(List<int>.generate(32, (i) => i + 1));

class _Channel extends PeoplePushChannel {
  @override
  Future<bool> get usable async => false;

  @override
  Future<void> unregister() async {}

  @override
  Stream<PushRegistration> get endpoints => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HttpOverrides.global = null);

  late HttpServer server;
  late Map<String, (int, Object?)> answers;
  late List<String> seen;
  late PeopleClient client;
  late ProviderContainer c;
  late PeopleAccount account;
  late FakeHub hub;
  late List<Map<String, Object?>> offs;
  late SharedPreferences prefs;
  late AppDatabase db;
  late String conn;
  const storage = FlutterSecureStorage();

  setUp(() async {
    answers = {};
    seen = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      seen.add('${req.method} ${req.uri}');
      final (status, json) = answers['${req.method} ${req.uri.path}'] ?? (500, null);
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(json));
      await req.response.close();
    });
    FlutterSecureStorage.setMockInitialValues({
      peopleSeedKey: _seed,
      'people_session': jsonEncode({'phone': 'ph1', 'person': 'p1'}),
    });
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
    client = PeopleClient(storage, api: 'http://127.0.0.1:${server.port}');
    hub = FakeHub()..endpoint = MqttEndpoint.relay;
    offs = [];
    hub.onPublish = (topic, body) {
      if (topic == PeopleTopics.set) offs.add(body);
    };
    c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      peopleClientProvider.overrideWithValue(client),
      peoplePushChannelProvider.overrideWithValue(_Channel()),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
    ]);
    account = c.read(peopleAccountProvider);
    conn = await c.read(connectionRepoProvider).create(name: 'Home', host: '192.168.1.5', port: 1883, protocol: MqttProtocol.tcp);
    await RemoteHomeStore(storage).write(
      conn,
      RemoteHome(homeId: _a, url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: Uint8List(32)),
    );
    await prefs.setBool(peopleOnKey(conn), true);
    await c.read(peopleHomesProvider.notifier).added(_a);
  });

  tearDown(() async {
    c.dispose();
    hub.dispose();
    await db.close();
    await server.close(force: true);
  });

  /// A delete sent, its answer not heard (the server may have deleted).
  Future<void> lostDelete({Set<String> owned = const {_a}}) async {
    answers['DELETE /v1/people/me'] = (503, {'error': 'down'});
    expect(await account.delete(owned: owned), PeopleDelete.unreachable);
    expect((await client.readPendingOff())?.$2, owned.isEmpty ? null : owned);
  }

  Future<bool> deviceForgotten() async => await storage.read(key: peopleSeedKey) == null;

  test('the account still there (a 200 later): nothing waits, no off', () async {
    await lostDelete();
    answers['GET /v1/people/home'] = (200, {'homes': <Object>[]});
    expect((await client.homes()).$1, PeopleCall.ok);
    expect(await client.readPendingOff(), isNull);
    expect(offs, isEmpty);
    expect(prefs.getBool(peopleOnKey(conn)), isTrue);
  });

  test('another 401 (revoked): nothing waits, no off, the device key kept', () async {
    await lostDelete();
    answers['GET /v1/people/home'] = (401, {'error': 'revoked'});
    expect((await client.homes()).$1, PeopleCall.signedOut);
    expect(await client.readPendingOff(), isNull);
    expect(offs, isEmpty);
    expect(await deviceForgotten(), isFalse);
  });

  test('a new sign-in, then unknown_phone: the old list never turns anything off', () async {
    await lostDelete();
    answers['POST /v1/people/signin/verify'] = (200, {'phone': 'ph2', 'person': 'p2'});
    expect(await client.verifySignIn('noa@gmail.com', '123456'), PeopleVerify.signedIn);
    expect(await client.readPendingOff(), isNull);
    answers['GET /v1/people/home'] = (401, {'error': 'unknown_phone'});
    await client.homes();
    expect(offs, isEmpty);
    expect(prefs.getBool(peopleOnKey(conn)), isTrue);
    expect(await deviceForgotten(), isTrue, reason: 'unknown to the verifier all the same');
  });

  test('the answer lost, then the app starts: off sent once, the device key forgotten', () async {
    await lostDelete();
    answers['GET /v1/people/home'] = (401, {'error': 'unknown_phone'});
    await account.finishAtStart();
    expect(seen.last, 'GET /v1/people/home');
    expect(offs, [
      {'off': true},
    ]);
    expect(prefs.getBool(peopleOnKey(conn)), isNull);
    expect(await client.readPendingOff(), isNull);
    expect(await deviceForgotten(), isTrue);
    expect(await client.session(), isNull);
    // Started again: nothing left to settle, nothing asked.
    final asked = seen.length;
    await account.finishAtStart();
    expect(seen.length, asked);
    expect(offs, hasLength(1));
  });

  test('the start check and another call hear unknown_phone at once: off sent exactly once', () async {
    await lostDelete();
    answers['GET /v1/people/home'] = (401, {'error': 'unknown_phone'});
    await Future.wait([
      account.finishAtStart(),
      c.read(peopleHomesProvider.notifier).refresh(),
      account.finishAtStart(),
    ]);
    expect(offs, hasLength(1));
    expect(await client.readPendingOff(), isNull);
    expect(await deviceForgotten(), isTrue);
  });

  test('a member\'s answer lost, then unknown_phone: no off, the device key and Homes forgotten', () async {
    await lostDelete(owned: const {});
    answers['GET /v1/people/home'] = (401, {'error': 'unknown_phone'});
    await c.read(peopleHomesProvider.notifier).refresh();
    expect(offs, isEmpty);
    expect(await deviceForgotten(), isTrue);
    expect(c.read(peopleHomesProvider), isEmpty);
  });

  test('not signed in at start: nothing asked, nothing waits', () async {
    await lostDelete();
    await storage.delete(key: 'people_session');
    await account.finishAtStart();
    expect(seen.where((s) => s.startsWith('GET')), isEmpty);
    expect(await client.readPendingOff(), isNull);
    expect(offs, isEmpty);
  });
}
