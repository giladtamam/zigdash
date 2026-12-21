import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/chat/chat_api.dart';
import 'package:zigdash/features/pro/pro.dart' show proStore;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

/// The relay's founder routes (founders-pass.md, the wire contract), on a
/// loopback server.
typedef Answer = (int, Object?);

class _Mgr implements MqttManager {
  bool home = true;
  final published = <(String, String)>[];

  @override
  bool get isConnected => true;

  @override
  MqttEndpoint? get activeEndpoint => home ? MqttEndpoint.local : MqttEndpoint.relay;

  @override
  void publishRaw(String topic, String payload, {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) =>
      published.add((topic, payload));

  @override
  BrokerConfig get config =>
      const BrokerConfig(id: 'c1', host: '192.168.1.10', port: 1883, protocol: MqttProtocol.tcp);

  @override
  PageDoorLink? get pageDoor => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _login = RemoteHome(
  homeId: 'h0me1d',
  url: 'wss://relay.example/mqtt',
  username: 'phone-h0me1d-ff',
  password: 'pw',
  key: Uint8List(32),
);

final _now = DateTime.utc(2026, 11, 16, 12);
final _end = DateTime.utc(2027, 2, 14, 12);

Map<String, Object?> _admitted() => {
      'homeId': 'h0me1d',
      'hub': {'url': 'wss://relay.example/mqtt', 'username': 'hub-h0me1d', 'password': 'hubpw'},
      'phone': {'url': 'wss://relay.example/mqtt', 'username': 'phone-h0me1d-01', 'password': 'phonepw'},
      'kind': 'founder',
      'expires_at': _end.millisecondsSinceEpoch,
    };

void main() {
  late HttpServer server;
  late Map<String, List<Answer>> answers;
  late List<(String, String, Map<String, Object?>?)> seen;
  late RemoteHomeStore store;
  late _Mgr mgr;
  late String? purchase;
  late int nonces;
  late RemoteSetup setup;

  // A real loopback server: the test binding's fake HttpClient is set aside.
  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    answers = {};
    seen = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final text = await utf8.decoder.bind(req).join();
      final key = '${req.method} ${req.uri.path}';
      seen.add((key, req.headers.value('authorization') ?? '', text.isEmpty ? null : jsonDecode(text) as Map<String, Object?>));
      final queue = answers[key];
      final (status, json) = queue == null || queue.isEmpty ? (500, null) : (queue.length > 1 ? queue.removeAt(0) : queue.first);
      if (status == 0) {
        // A lost answer: the connection drops after the relay acted.
        await req.response.detachSocket().then((s) => s.destroy());
        return;
      }
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(json));
      await req.response.close();
    });
    FlutterSecureStorage.setMockInitialValues({});
    store = RemoteHomeStore(const FlutterSecureStorage());
    mgr = _Mgr();
    purchase = null;
    nonces = 0;
    setup = RemoteSetup(
      store,
      (_) async => mgr,
      api: 'http://127.0.0.1:${server.port}',
      purchaseToken: () async => purchase,
      nonce: () => 'nonce-${++nonces}-abcdefghijkl',
      now: () => _now,
    );
  });

  tearDown(() => server.close(force: true));

  test('the code is read as the relay hashes it: case, spaces and dashes ignored, I L O as 1 1 0', () {
    expect(normaliseFounderCode(' zd-7k3m-q9ab-x2 '), 'ZD7K3MQ9ABX2');
    expect(normaliseFounderCode('ZD 7K3M Q9AB X2'), 'ZD7K3MQ9ABX2');
    expect(normaliseFounderCode('zd-1lio-0000-oo'), 'ZD1110000000');
    expect(normaliseFounderCode('ZD–7K3M—Q9AB-X2'), 'ZD7K3MQ9ABX2');
    final n = newRedeemNonce();
    expect(n, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
    expect(newRedeemNonce(), isNot(n));
  });

  test('redeem: founder store, the code and a nonce; the hub gets its login, this phone keeps its own and the pass', () async {
    answers['POST /v1/homes'] = [(200, _admitted())];
    expect(await setup.redeem('c1', 'zd-7k3m-q9ab-x2'), (FounderRedeemResult.ready, _end.toLocal()));
    final (path, auth, body) = seen.single;
    expect(path, 'POST /v1/homes');
    expect(auth, isEmpty);
    expect(body, {'store': 'founder', 'purchaseToken': 'ZD7K3MQ9ABX2', 'redeem_nonce': 'nonce-1-abcdefghijkl'});
    final (topic, payload) = mgr.published.single;
    expect(topic, engineRemoteTopic);
    expect((jsonDecode(payload) as Map)..remove('key'),
        {'url': 'wss://relay.example/mqtt', 'homeId': 'h0me1d', 'username': 'hub-h0me1d', 'password': 'hubpw'});
    final login = (await store.read('c1'))!;
    expect([login.homeId, login.username, login.password], ['h0me1d', 'phone-h0me1d-01', 'phonepw']);
    final pass = (await store.readFounder('c1'))!;
    expect([pass.founder, pass.expiresAt, pass.ended], [true, _end.toLocal(), false]);
    expect(pass.activeAt(_now), isTrue);
    // The code itself is never kept, and the nonce goes with success.
    expect(await store.readRedeemNonce('c1'), isNull);
  });

  test('a lost answer: the retry sends the same nonce, a new redeem after success a new one', () async {
    answers['POST /v1/homes'] = [(0, null), (200, _admitted())];
    expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.unreachable);
    expect(await store.read('c1'), isNull);
    expect(mgr.published, isEmpty);
    expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.ready);
    expect([for (final s in seen) s.$3!['redeem_nonce']], ['nonce-1-abcdefghijkl', 'nonce-1-abcdefghijkl']);
    expect(nonces, 1);

    await store.delete('c1');
    answers['POST /v1/homes'] = [(409, {'error': 'code_used'})];
    await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2');
    expect(seen.last.$3!['redeem_nonce'], 'nonce-2-abcdefghijkl');
  });

  test('a refused code keeps the nonce until success', () async {
    answers['POST /v1/homes'] = [(402, {'error': 'no_pass'})];
    await setup.redeem('c1', 'ZD-7K3M-Q9AB-X3');
    expect(await store.readRedeemNonce('c1'), 'nonce-1-abcdefghijkl');
  });

  test('each refusal has its own answer, and nothing is written', () async {
    Future<FounderRedeemResult> with_(int status, [String? error]) async {
      answers['POST /v1/homes'] = [(status, {'error': ?error})];
      return (await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1;
    }

    expect(await with_(402, 'no_pass'), FounderRedeemResult.wrongCode);
    expect(await with_(402, 'deadline'), FounderRedeemResult.deadline);
    expect(await with_(402, 'revoked'), FounderRedeemResult.revoked);
    expect(await with_(409, 'code_used'), FounderRedeemResult.used);
    // The Home's phone limit: the code is fine, so not "already used".
    expect(await with_(409, 'phone limit reached'), FounderRedeemResult.refused);
    expect(await with_(409), FounderRedeemResult.refused);
    expect(await with_(429), FounderRedeemResult.tooMany);
    expect(await with_(400, 'bad_request'), FounderRedeemResult.refused);
    expect(await store.read('c1'), isNull);
    expect(await store.readFounder('c1'), isNull);
    expect(mgr.published, isEmpty);

    // Away: the hub's login travels over the home network only.
    mgr.home = false;
    final before = seen.length;
    expect((await setup.redeem('c1', 'ZD-7K3M-Q9AB-X2')).$1, FounderRedeemResult.notAtHome);
    expect(seen, hasLength(before));
  });

  test('the status: founder or not, its end, and 410 is a deleted Home', () async {
    expect(await setup.founderStatus('c1'), isNull, reason: 'no login, nothing asked');
    expect(seen, isEmpty);
    await store.write('c1', _login);

    answers['GET /v1/homes/h0me1d'] = [(200, {'kind': 'founder', 'expires_at': _end.millisecondsSinceEpoch, 'ended': false})];
    final s = (await setup.founderStatus('c1'))!;
    expect(seen.single.$2, 'Basic ${base64.encode(utf8.encode('phone-h0me1d-ff:pw'))}');
    expect([s.founder, s.expiresAt, s.endsSoonAt(_now)], [true, _end.toLocal(), false]);
    expect(s.endsSoonAt(_end.subtract(const Duration(days: 6))), isTrue);
    expect(s.activeAt(_end), isFalse);
    expect((await store.readFounder('c1'))!.fetchedAt, _now.toLocal());

    answers['GET /v1/homes/h0me1d'] = [(200, {'kind': 'founder', 'expires_at': _end.millisecondsSinceEpoch, 'ended': true})];
    expect((await setup.founderStatus('c1'))!.endedAt(_now), isTrue);

    answers['GET /v1/homes/h0me1d'] = [(200, {'kind': null, 'expires_at': null, 'ended': false})];
    final pro = (await setup.founderStatus('c1'))!;
    expect([pro.founder, pro.activeAt(_now), pro.endedAt(_now)], [false, false, false]);

    // No answer: the stored status stands.
    answers['GET /v1/homes/h0me1d'] = [(503, null)];
    expect(await setup.founderStatus('c1'), isNull);
    expect((await store.readFounder('c1'))!.founder, isFalse);

    answers['GET /v1/homes/h0me1d'] = [(410, {'error': 'deleted'})];
    expect((await setup.founderStatus('c1'))!.deleted, isTrue);
    expect((await store.readFounder('c1'))!.deleted, isTrue);

    // Turning remote control off forgets the status with the login.
    await setup.turnOff('c1', everywhere: false);
    expect(await store.readFounder('c1'), isNull);
  });

  test('402 pass_ended from the hub, phones or ticket routes is kept as the end', () async {
    await store.write('c1', _login);
    await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _end, fetchedAt: _now));
    answers['POST /v1/homes/h0me1d/hub'] = [(402, {'error': 'pass_ended'})];
    expect(await setup.reconnectHub('c1'), RemoteSetupResult.refused);
    expect((await store.readFounder('c1'))!.endedAt(_now), isTrue);

    await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _end, fetchedAt: _now));
    answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'pass_ended'})];
    expect(await setup.newPhone('c1'), isNull);
    expect((await store.readFounder('c1'))!.endedAt(_now), isTrue);

    answers['GET /v1/homes/h0me1d/phones'] = [(410, {'error': 'deleted'})];
    expect(await setup.phones('c1'), isNull);
    expect((await store.readFounder('c1'))!.deleted, isTrue);
  });

  test("a founder's Chat ticket uses the phone's login only; pass_ended reaches the app", () async {
    await store.write('c1', _login);
    await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _end, fetchedAt: _now));
    answers['POST /v1/homes/h0me1d/chat-ticket'] = [(200, {'ticket': 'tk'})];
    final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
    expect(await api.ticket('c1'), 'tk');
    expect(seen.single.$3, isEmpty, reason: 'no purchase token for a founder Home');
    expect(seen.single.$2, startsWith('Basic '));

    answers['POST /v1/homes/h0me1d/chat-ticket'] = [(402, {'error': 'pass_ended'})];
    await expectLater(api.ticket('c1', clientId: 'tg-a', requestTopic: 'r', answerTopic: 'a'),
        throwsA(isA<ChatException>().having((e) => e.why, 'why', ChatFail.passEnded)));
    expect((await store.readFounder('c1'))!.endedAt(_now), isTrue);
    expect(seen.last.$3, {'client_id': 'tg-a', 'request_topic': 'r', 'answer_topic': 'a'});

    // A Pro Home sends its purchase, and a 402 without pass_ended is the purchase.
    await store.writeFounder('c1', FounderStatus(fetchedAt: _now));
    purchase = 'play-token';
    answers['POST /v1/homes/h0me1d/chat-ticket'] = [(402, {'error': 'no_purchase'})];
    await expectLater(api.ticket('c1'), throwsA(isA<ChatException>().having((e) => e.why, 'why', ChatFail.purchase)));
    expect(seen.last.$3, {'purchase_token': 'play-token'});
  });

  test("a phone that never asked the relay asks before its first Chat ticket", () async {
    await store.write('c1', _login);
    answers['GET /v1/homes/h0me1d'] = [(200, {'kind': 'founder', 'expires_at': _end.millisecondsSinceEpoch, 'ended': false})];
    answers['POST /v1/homes/h0me1d/chat-ticket'] = [(200, {'ticket': 'tk'})];
    final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
    expect(await api.ticket('c1'), 'tk');
    expect([for (final s in seen) s.$1], ['GET /v1/homes/h0me1d', 'POST /v1/homes/h0me1d/chat-ticket']);
    expect(seen.last.$3, isEmpty);
  });

  test('pass_ended from the chat service on confirm is final', () async {
    answers['POST /v1/link/confirm'] = [(402, {'error': 'pass_ended'})];
    final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
    await expectLater(api.confirm(ticket: 't', codeBack: '4821'),
        throwsA(isA<ChatException>().having((e) => e.why, 'why', ChatFail.passEnded)));
  });

  group('People only on prepared hubs (people-prepared-hubs.md)', () {
    test('people goes round: kept, read back, and copied unless told otherwise', () {
      final s = FounderStatus(kind: 'plus', expiresAt: _end, people: true, fetchedAt: _now);
      final back = FounderStatus.fromJson(jsonDecode(jsonEncode(s.toJson())))!;
      expect([back.people, back.plus, back.fetchedAt], [true, true, _now.toLocal()]);
      expect(FounderStatus.fromJson(FounderStatus(fetchedAt: _now).toJson())!.people, isFalse);
      expect(s.copyWith(ended: true).people, isTrue, reason: 'an end does not wipe it');
      final off = s.copyWith(people: false);
      expect([off.people, off.fetchedAt, off.kind], [false, _now, 'plus']);
      expect(FounderStatus(fetchedAt: _now).copyWith(people: true).people, isTrue);
    });

    test('the relay\'s status carries it, and only `true` counts', () async {
      await store.write('c1', _login);
      answers['GET /v1/homes/h0me1d'] = [(200, {'kind': null, 'expires_at': null, 'ended': false, 'people': true})];
      expect((await setup.founderStatus('c1'))!.people, isTrue);
      expect((await store.readFounder('c1'))!.people, isTrue);
      for (final said in [false, null, 1, 'true']) {
        answers['GET /v1/homes/h0me1d'] = [(200, {'kind': null, 'people': said})];
        expect((await setup.founderStatus('c1'))!.people, isFalse, reason: '$said');
      }
      answers['GET /v1/homes/h0me1d'] = [(200, {'kind': null})];
      expect((await setup.founderStatus('c1'))!.people, isFalse, reason: 'a server from before the field');
      expect((await store.readFounder('c1'))!.people, isFalse);
    });

    test('a founder\'s code and a purchase\'s answer carry it too', () async {
      answers['POST /v1/homes'] = [(200, {..._admitted(), 'people': true})];
      expect((await setup.redeem('c1', 'ABCD-EFGH')).$1, FounderRedeemResult.ready);
      final s = (await store.readFounder('c1'))!;
      expect([s.founder, s.people], [true, true]);
    });

    test('a status kept by a build from before people counts as old, and still says what the Home is', () {
      final old = FounderStatus.fromJson({
        'kind': 'plus',
        'expires_at': _end.millisecondsSinceEpoch,
        'ended': true,
        'deleted': false,
        'payment_issue': false,
        'fetched_at': _now.millisecondsSinceEpoch,
      })!;
      expect([old.plus, old.ended, old.people], [true, true, false]);
      expect(founderStatusFresh(old, _now), isFalse);
      // Kept again, it has the key and its own date.
      expect(founderStatusFresh(FounderStatus.fromJson(old.copyWith(fetchedAt: _now).toJson())!, _now), isTrue);
    });

    test('a deleted Home is never kept as one People is offered for; an ended one keeps the mark', () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _end, people: true, fetchedAt: _now));
      answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'plan_ended'})];
      expect(await setup.newPhone('c1'), isNull);
      var s = (await store.readFounder('c1'))!;
      expect([s.ended, s.deleted, s.people], [true, false, true]);

      answers['GET /v1/homes/h0me1d'] = [(410, {'error': 'deleted'})];
      expect((await setup.founderStatus('c1'))!.people, isFalse);
      s = (await store.readFounder('c1'))!;
      expect([s.deleted, s.people], [true, false]);
    });

    group('the kept status and the relay', () {
      late DateTime clock;
      late ProviderContainer c;

      setUp(() async {
        clock = _now;
        await store.write('c1', _login);
        c = ProviderContainer(overrides: [
          remoteHomeStoreProvider.overrideWithValue(store),
          remoteSetupProvider.overrideWithValue(setup),
          founderNowProvider.overrideWithValue(() => clock),
        ]);
        addTearDown(c.dispose);
      });

      Future<FounderStatus?> shown() async {
        final sub = c.listen(founderStatusProvider('c1'), (_, _) {});
        addTearDown(sub.close);
        return c.read(founderStatusProvider('c1').future);
      }

      const marked = {'kind': null, 'expires_at': null, 'ended': false, 'people': true};

      test('under a day old it stands, and the relay is not asked', () async {
        await store.writeFounder('c1', FounderStatus(fetchedAt: _now.subtract(const Duration(hours: 23))));
        expect((await shown())!.people, isFalse);
        expect(seen, isEmpty);
      });

      test('dated after this phone\'s clock it counts as old: the relay is asked', () async {
        await store.writeFounder('c1', FounderStatus(fetchedAt: _now.add(const Duration(days: 400))));
        answers['GET /v1/homes/h0me1d'] = [(200, marked)];
        expect((await shown())!.people, isTrue);
        expect(seen, hasLength(1));
        expect((await store.readFounder('c1'))!.fetchedAt, _now.toLocal());
      });

      test('one kept before people is asked for again at the first chance', () async {
        await const FlutterSecureStorage().write(
          key: 'remote_founder::c1',
          value: jsonEncode({'kind': null, 'expires_at': null, 'ended': false, 'deleted': false, 'fetched_at': _now.millisecondsSinceEpoch}),
        );
        answers['GET /v1/homes/h0me1d'] = [(200, marked)];
        expect((await shown())!.people, isTrue);
        expect(seen, hasLength(1));
      });

      test('People is offered only on the relay\'s word', () async {
        final sub = c.listen(peopleOfferedProvider('c1'), (_, _) {});
        addTearDown(sub.close);
        expect(sub.read(), isFalse, reason: 'not while it loads');
        answers['GET /v1/homes/h0me1d'] = [(200, marked)];
        await c.read(founderStatusProvider('c1').future);
        expect(sub.read(), isTrue);
      });

      test('nothing kept and no answer: not offered', () async {
        final sub = c.listen(peopleOfferedProvider('c1'), (_, _) {});
        addTearDown(sub.close);
        answers['GET /v1/homes/h0me1d'] = [(503, null)];
        expect(await c.read(founderStatusProvider('c1').future), isNull);
        expect(sub.read(), isFalse);
      });

      test('asking now: an answer is shown at once', () async {
        await store.writeFounder('c1', FounderStatus(fetchedAt: _now));
        expect((await shown())!.people, isFalse);
        answers['GET /v1/homes/h0me1d'] = [(200, marked)];
        await c.read(founderRefreshProvider)('c1');
        expect((await c.read(founderStatusProvider('c1').future))!.people, isTrue);
        expect(seen, hasLength(1), reason: 'what was just kept is shown, not asked for twice');
      });

      test('asking now with no answer: one request, and what is shown is not read again', () async {
        // Old, so reading it again would ask the relay a second time.
        await store.writeFounder('c1', FounderStatus(fetchedAt: _now.subtract(const Duration(days: 2))));
        answers['GET /v1/homes/h0me1d'] = [(503, null)];
        expect((await shown())!.people, isFalse);
        expect(seen, hasLength(1));
        var reads = 0;
        c.listen(founderStatusProvider('c1'), (_, _) => reads++);
        await c.read(founderRefreshProvider)('c1');
        await c.pump();
        await c.read(founderStatusProvider('c1').future);
        expect(seen, hasLength(2), reason: 'the ask itself, and no other');
        expect(reads, 0);
      });

      test('asking now without a remote login asks nothing', () async {
        await store.delete('c1');
        await c.read(founderRefreshProvider)('c1');
        expect(seen, isEmpty);
      });
    });
  });

  group('upgrade', () {
    late SharedPreferences prefs;
    late FounderUpgrader upgrader;

    setUp(() async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _end, ended: true, fetchedAt: _now));
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      upgrader = FounderUpgrader(setup, prefs, delay: (_) => Duration.zero);
      purchase = 'play-token';
    });

    test('the purchase moves the Home: same login, no longer a pass', () async {
      await upgrader.remember('c1');
      answers['POST /v1/homes/h0me1d/upgrade'] = [(200, {'kind': null})];
      expect(await upgrader.run('c1'), FounderUpgradeResult.done);
      final (path, auth, body) = seen.single;
      expect(path, 'POST /v1/homes/h0me1d/upgrade');
      expect(auth, startsWith('Basic '));
      expect(body, {'purchaseToken': 'play-token', 'store': proStore});
      final s = (await store.readFounder('c1'))!;
      expect([s.founder, s.endedAt(_now)], [false, false]);
      expect((await store.read('c1'))!.username, _login.username);
      expect(upgrader.wanted('c1'), isFalse);
    });

    test('an answer that names no kind, with the relay silent after it: the kept People mark is carried', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _end, ended: true, people: true, fetchedAt: _now));
      answers['POST /v1/homes/h0me1d/upgrade'] = [(200, <String, Object?>{})];
      answers['GET /v1/homes/h0me1d'] = [(503, null)];
      expect(await upgrader.run('c1'), FounderUpgradeResult.done);
      final s = (await store.readFounder('c1'))!;
      expect([s.founder, s.endedAt(_now), s.people], [false, false, true]);
    });

    test('retried on network errors only, and still wanted after', () async {
      await upgrader.remember('c1');
      answers['POST /v1/homes/h0me1d/upgrade'] = [(0, null)];
      expect(await upgrader.run('c1'), FounderUpgradeResult.unreachable);
      expect(seen, hasLength(FounderUpgrader.attempts));
      expect(upgrader.wanted('c1'), isTrue);

      seen.clear();
      answers['POST /v1/homes/h0me1d/upgrade'] = [(503, null), (200, {'kind': null})];
      expect(await upgrader.run('c1'), FounderUpgradeResult.done);
      expect(seen, hasLength(2));
    });

    for (final (status, error, result) in [
      (409, 'purchase_has_home', FounderUpgradeResult.taken),
      (401, 'unauthorized', FounderUpgradeResult.login),
      (404, 'unknown', FounderUpgradeResult.notFound),
      (410, 'deleted', FounderUpgradeResult.deleted),
      (402, 'no_purchase', FounderUpgradeResult.noPurchase),
    ]) {
      test('$status stops at once', () async {
        await upgrader.remember('c1');
        answers['POST /v1/homes/h0me1d/upgrade'] = [(status, {'error': error})];
        expect(await upgrader.run('c1'), result);
        expect(seen, hasLength(1));
        expect(upgrader.wanted('c1'), isFalse);
        if (status == 410) expect((await store.readFounder('c1'))!.deleted, isTrue);
      });
    }

    test('without a purchase on this phone nothing is sent', () async {
      purchase = null;
      expect(await upgrader.run('c1'), FounderUpgradeResult.noPurchase);
      expect(seen, isEmpty);
    });
  });
}
