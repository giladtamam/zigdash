import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/chat/chat_api.dart';
import 'package:zigdash/features/pro/pro.dart' show ProKind, proStore;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/plan_keeper.dart';
import 'package:zigdash/remote/relay_wire.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

/// A Home on ZigDash Plus against the relay's wire contract
/// (docs/design/pro-subscription.md, Server), on a loopback server.
typedef Answer = (int, Object?);

class _Mgr implements MqttManager {
  final published = <(String, String)>[];

  @override
  bool get isConnected => true;

  @override
  MqttEndpoint? get activeEndpoint => MqttEndpoint.local;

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

final _t0 = DateTime.utc(2026, 12, 20, 12);
final _paidTo = DateTime.utc(2027, 1, 20, 12);

Map<String, Object?> _admitted({Object? kind = 'plus', bool withKind = true}) => {
      'homeId': 'h0me1d',
      'hub': {'url': 'wss://relay.example/mqtt', 'username': 'hub-h0me1d', 'password': 'hubpw'},
      'phone': {'url': 'wss://relay.example/mqtt', 'username': 'phone-h0me1d-01', 'password': 'phonepw'},
      if (withKind) 'kind': kind,
      if (withKind) 'expires_at': kind == null ? null : _paidTo.millisecondsSinceEpoch,
    };

Map<String, Object?> _plus({bool ended = false, bool issue = false}) =>
    {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch, 'ended': ended, 'payment_issue': issue};

const _get = 'GET /v1/homes/h0me1d';
const _plan = 'POST /v1/homes/h0me1d/plan';
const _upgrade = 'POST /v1/homes/h0me1d/upgrade';
const _ticket = 'POST /v1/homes/h0me1d/chat-ticket';

void main() {
  late HttpServer server;
  late Map<String, List<Answer>> answers;
  late List<(String, String, Map<String, Object?>?)> seen;
  late RemoteHomeStore store;
  late _Mgr mgr;
  late String? purchase;
  late String? purchaseProduct;
  late DateTime now;
  late RemoteSetup setup;

  List<String> paths() => [for (final s in seen) s.$1];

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
    purchase = 'sub-token-1';
    purchaseProduct = RelayProduct.plus;
    now = _t0;
    setup = RemoteSetup(
      store,
      (_) async => mgr,
      api: 'http://127.0.0.1:${server.port}',
      purchase: () async => purchase == null ? null : (token: purchase!, product: purchaseProduct),
      nonce: () => 'nonce-1-abcdefghijkl',
      now: () => now,
    );
  });

  tearDown(() => server.close(force: true));

  group('what a plus Home is', () {
    test('its own kind: not a pass, and a paired phone needs no purchase', () {
      final s = FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0);
      expect([s.plus, s.founder, s.timed], [true, false, true]);
      expect(s.activeAt(_t0), isTrue);
    });

    test("this phone's clock never ends it: only the relay's word does", () {
      final s = FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0);
      final later = _paidTo.add(const Duration(days: 400));
      expect(s.endedAt(later), isFalse);
      expect(s.activeAt(later), isTrue);
      expect(s.copyWith(ended: true).endedAt(_t0), isTrue);
      expect(s.copyWith(deleted: true).endedAt(_t0), isTrue);
      // A pass still ends by its date.
      final pass = FounderStatus(kind: 'founder', expiresAt: _paidTo, fetchedAt: _t0);
      expect(pass.endedAt(later), isTrue);
    });

    test('it never "ends soon": it renews', () {
      final s = FounderStatus(kind: 'plus', expiresAt: _t0.add(const Duration(days: 2)), fetchedAt: _t0);
      expect(s.endsSoonAt(_t0), isFalse);
      expect(FounderStatus(kind: 'founder', expiresAt: _t0.add(const Duration(days: 2)), fetchedAt: _t0).endsSoonAt(_t0),
          isTrue);
    });

    test('kept for 90 days after its end; a pass and a Pro Home have no such date', () {
      final s = FounderStatus(kind: 'plus', expiresAt: _paidTo, ended: true, fetchedAt: _t0);
      expect(s.keptUntil, _paidTo.add(const Duration(days: 90)));
      expect(relayKeptFor, const Duration(days: 90));
      expect(FounderStatus(kind: 'plus', ended: true, fetchedAt: _t0).keptUntil, isNull);
      expect(FounderStatus(kind: 'founder', expiresAt: _paidTo, fetchedAt: _t0).keptUntil, isNull);
      expect(FounderStatus(fetchedAt: _t0).keptUntil, isNull);
    });

    test('read from the relay and kept on the phone with its payment issue', () {
      final s = FounderStatus.fromRelay(_plus(issue: true), _t0);
      expect([s.plus, s.paymentIssue, s.ended, s.expiresAt], [true, true, false, _paidTo.toLocal()]);
      final back = FounderStatus.fromJson(jsonDecode(jsonEncode(s.toJson())))!;
      expect([back.plus, back.paymentIssue, back.ended, back.expiresAt], [true, true, false, _paidTo.toLocal()]);
      // A status kept before Plus reads as it did.
      final old = FounderStatus.fromJson({'kind': 'founder', 'expires_at': 5, 'ended': true, 'deleted': false, 'fetched_at': 1})!;
      expect([old.founder, old.paymentIssue, old.ended], [true, false, true]);
      // A kind this app doesn't know is no kind.
      expect(FounderStatus.fromRelay({'kind': 'gold'}, _t0).kind, isNull);
    });
  });

  group('setting remote up', () {
    test('the relay says what the Home is, and that is kept: plus', () async {
      answers['POST /v1/homes'] = [(200, _admitted())];
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(seen.single.$3, {
        'purchaseToken': 'sub-token-1',
        'store': proStore,
        'product': RelayProduct.plus,
        'start_over': false,
      });
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.expiresAt, s.ended], [true, _paidTo.toLocal(), false]);
      // This phone bound it: the token is remembered by its hash only.
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-1'));
      expect(await store.readPlanSent('c1'), isNot(contains('sub-token-1')));
    });

    test("an owner's Home: kind null, and nothing marks it for the automatic post", () async {
      purchaseProduct = RelayProduct.pro;
      answers['POST /v1/homes'] = [(200, _admitted(kind: null))];
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(seen.single.$3, {
        'purchaseToken': 'sub-token-1',
        'store': proStore,
        'product': RelayProduct.pro,
        'start_over': false,
      });
      final s = (await store.readFounder('c1'))!;
      expect([s.kind, s.timed], [null, false]);
      expect(await store.readPlanSent('c1'), isNull);
    });

    test('a server from before Plus names no kind: nothing is guessed', () async {
      answers['POST /v1/homes'] = [(200, _admitted(withKind: false))];
      expect(await setup.setUp('c1'), RemoteSetupResult.ready);
      expect(await store.readFounder('c1'), isNull);
      expect(await store.readPlanSent('c1'), isNull);
    });

    test('503 is "try again later", never "you have no Plus"', () async {
      answers['POST /v1/homes'] = [(503, {'error': 'try_later'})];
      expect(await setup.setUp('c1'), RemoteSetupResult.unreachable);
      expect(await store.read('c1'), isNull);
      expect(RelayStatus.tryLater, 503);
    });

    test('turning remote off forgets which token bound the Home', () async {
      answers['POST /v1/homes'] = [(200, _admitted())];
      await setup.setUp('c1');
      await store.delete('c1');
      expect(await store.readPlanSent('c1'), isNull);
    });
  });

  group('402 plan_ended', () {
    test('from a phone route is kept as the end of a plus Home', () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0));
      answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'plan_ended'})];
      expect(await setup.newPhone('c1'), isNull);
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.ended, s.endedAt(_t0)], [true, true, true]);
    });

    test('a phone that kept nothing asks the relay what the Home is, and never assumes a pass', () async {
      await store.write('c1', _login);
      answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'plan_ended'})];
      answers[_get] = [(200, _plus(ended: true))];
      expect(await setup.newPhone('c1'), isNull);
      expect(paths(), ['POST /v1/homes/h0me1d/phones', _get]);
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.founder, s.ended], [true, false, true]);
    });

    test('the route said ended a moment before the status did: the route wins', () async {
      await store.write('c1', _login);
      answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'plan_ended'})];
      answers[_get] = [(200, _plus())];
      await setup.newPhone('c1');
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.ended], [true, true]);
    });

    test("when the relay can't say what the Home is, nothing is kept", () async {
      await store.write('c1', _login);
      answers['POST /v1/homes/h0me1d/phones'] = [(402, {'error': 'pass_ended'})];
      answers[_get] = [(500, null)];
      await setup.newPhone('c1');
      expect(await store.readFounder('c1'), isNull);
    });
  });

  group('Chat', () {
    test('a plus Home sends no purchase token: a second phone of the Home gets its ticket', () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0));
      purchase = null; // joined by QR code: holds nothing itself
      answers[_ticket] = [(200, {'ticket': 'tk'})];
      final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
      expect(await api.ticket('c1'), 'tk');
      expect(seen.single.$3, isEmpty);
      expect(seen.single.$2, startsWith('Basic '));
    });

    test("even the subscriber's own phone sends none for a plus Home", () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0));
      answers[_ticket] = [(200, {'ticket': 'tk'})];
      expect((await setup.chatTicket('c1')).$2, 'tk');
      expect(seen.single.$3, isEmpty);
    });

    test('plan_ended on the ticket reaches the app as the ended plan and is kept', () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0));
      answers[_ticket] = [(402, {'error': 'plan_ended'})];
      final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
      await expectLater(api.ticket('c1'), throwsA(isA<ChatException>().having((e) => e.why, 'why', ChatFail.passEnded)));
      expect((await store.readFounder('c1'))!.ended, isTrue);
    });

    test('plan_ended from the chat service on confirm is final', () async {
      answers['POST /v1/link/confirm'] = [(402, {'error': 'plan_ended'})];
      final api = HttpChatApi(setup, base: 'http://127.0.0.1:${server.port}');
      await expectLater(api.confirm(ticket: 't', codeBack: '4821'),
          throwsA(isA<ChatException>().having((e) => e.why, 'why', ChatFail.passEnded)));
    });
  });

  group('moving a Home to this purchase, after the yes', () {
    setUp(() => store.write('c1', _login));

    test('an ended plus Home goes through /plan, and what the relay answers is kept', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      expect(seen.single.$1, _plan);
      expect(seen.single.$3, {
        'purchaseToken': 'sub-token-1',
        'store': proStore,
        'product': RelayProduct.plus,
        'upgrade': true,
      });
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.ended, s.expiresAt], [true, false, _paidTo.toLocal()]);
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-1'));
    });

    test("a founder's Home stays on /upgrade, and a Plus answer is no longer read as Pro", () async {
      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_upgrade] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      expect(seen.single.$1, _upgrade);
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.founder, s.ended], [true, false, false]);
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-1'));
    });

    test("an owner's purchase: kind null, and no token is marked for the automatic post", () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      await store.writePlanSent('c1', planTokenHash('old-sub'));
      purchase = 'pro-token';
      answers[_plan] = [(200, {'kind': null, 'expires_at': null})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      expect((await store.readFounder('c1'))!.kind, isNull);
      expect(await store.readPlanSent('c1'), isNull);
    });

    test('an answer without a kind asks the relay; only when that fails too is it a Pro Home', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_upgrade] = [(200, {'ok': true})];
      answers[_get] = [(200, _plus())];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      expect(paths(), [_upgrade, _get]);
      expect((await store.readFounder('c1'))!.plus, isTrue);

      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_get] = [(500, null)];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      final s = (await store.readFounder('c1'))!;
      expect([s.kind, s.endedAt(_t0)], [null, false]);
    });

    test('409 home_is_owner: already a Home of Pro, nothing to move and nothing lost', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(409, {'error': 'home_is_owner'})];
      answers[_get] = [(200, {'kind': null, 'expires_at': null, 'ended': false})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.done);
      final s = (await store.readFounder('c1'))!;
      expect([s.kind, s.endedAt(_t0)], [null, false]);
    });

    test('409 purchase_has_home has its own answer', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(409, {'error': 'purchase_has_home'})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.taken);
      expect((await store.readFounder('c1'))!.ended, isTrue, reason: 'a refusal changes nothing');
      expect(paths(), [_plan]);
    });

    test('409 home_has_plan: the Home runs on another plan, and what the relay says now is kept', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(409, {'error': 'home_has_plan'})];
      answers[_get] = [(200, _plus())];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.hasPlan);
      expect(paths(), [_plan, _get]);
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.ended, s.endedAt(_t0)], [true, false, false], reason: 'no longer the ended plan this phone kept');
    });

    test('409 home_has_plan with a relay that cannot say: the answer stands, what was kept stays', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(409, {'error': 'home_has_plan'})];
      answers[_get] = [(500, null)];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.hasPlan);
      expect((await store.readFounder('c1'))!.ended, isTrue);
    });

    test('503 is unreachable: asked again later, never a refusal', () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(503, {'error': 'try_later'})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.unreachable);
    });

    test("429, the relay's hourly limit, is unreachable too", () async {
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _t0, ended: true, fetchedAt: _t0));
      answers[_plan] = [(429, {'error': 'too many attempts'})];
      expect(await setup.upgrade('c1'), FounderUpgradeResult.unreachable);
    });
  });

  group('POST /plan', () {
    setUp(() async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, fetchedAt: _t0));
    });

    test("with the phone's login, the Play store and the token", () async {
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await setup.postPlan('c1', 'sub-token-2'), PlanPostResult.done);
      final (path, auth, body) = seen.single;
      expect(path, _plan);
      expect(auth, 'Basic ${base64.encode(utf8.encode('${_login.username}:${_login.password}'))}');
      expect(body, {'store': 'play', 'purchaseToken': 'sub-token-2', 'product': RelayProduct.plus});
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-2'));
    });

    final refusals = <(int, String?), PlanPostResult>{
      (402, 'no_plan'): PlanPostResult.noPurchase,
      (402, 'no_purchase'): PlanPostResult.noPurchase,
      (409, 'home_is_owner'): PlanPostResult.homeIsOwner,
      (409, 'home_is_founder'): PlanPostResult.homeIsFounder,
      (409, 'home_has_plan'): PlanPostResult.homeHasPlan,
      (409, 'purchase_has_home'): PlanPostResult.purchaseHasHome,
      (409, 'other'): PlanPostResult.refused,
      (401, null): PlanPostResult.gone,
      (404, null): PlanPostResult.gone,
      (410, 'deleted'): PlanPostResult.gone,
      (503, null): PlanPostResult.tryLater,
      (429, 'too many attempts'): PlanPostResult.tryLater,
      (500, null): PlanPostResult.tryLater,
      (0, null): PlanPostResult.tryLater,
      (400, null): PlanPostResult.refused,
    };
    for (final e in refusals.entries) {
      test('${e.key.$1} ${e.key.$2 ?? ''} is ${e.value.name}, and the kept plan is untouched', () async {
        answers[_plan] = [(e.key.$1, e.key.$2 == null ? null : {'error': e.key.$2})];
        expect(await setup.postPlan('c1', 'sub-token-2'), e.value);
        final s = (await store.readFounder('c1'))!;
        expect(s.plus, isTrue);
        expect(s.ended, isFalse, reason: 'a failed post never ends a plan');
        expect(s.deleted, e.key.$1 == 410);
        expect(await store.readPlanSent('c1'), isNull);
      });
    }
  });

  group('the automatic post', () {
    late SharedPreferences prefs;
    late ProKind kind;
    late bool unlocked;
    late List<String> changed;
    late int fixed;
    late PlanKeeper keeper;

    Future<void> bound({String token = 'sub-token-1', bool ended = false, bool issue = false}) async {
      await store.write('c1', _login);
      await store.writeFounder(
          'c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, ended: ended, paymentIssue: issue, fetchedAt: _t0));
      await store.writePlanSent('c1', planTokenHash(token));
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      kind = ProKind.plus;
      unlocked = true;
      changed = [];
      fixed = 0;
      keeper = PlanKeeper(
        store: store,
        setup: setup,
        prefs: prefs,
        kind: () => kind,
        unlocked: () => unlocked,
        token: () async => purchase,
        homes: () async => ['c1'],
        now: () => now,
        changed: changed.add,
        fixed: () {
          fixed++;
          return true;
        },
      );
    });

    test('a phone that joined by QR code never posts, whatever it holds', () async {
      await store.write('c1', _login);
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: _paidTo, ended: true, fetchedAt: _t0));
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      expect(seen, isEmpty);
    });

    test("an owner's token is never posted: a plus Home is not made Pro without a yes", () async {
      await bound(ended: true);
      kind = ProKind.owner;
      purchase = 'pro-token';
      expect(await keeper.run(), isEmpty);
      expect(seen, isEmpty);
    });

    test('a phone that holds nothing now, or whose check has not answered, posts nothing', () async {
      await bound(ended: true);
      kind = ProKind.none;
      expect(await keeper.run(), isEmpty);
      kind = ProKind.plus;
      unlocked = false;
      expect(await keeper.run(), isEmpty);
      unlocked = true;
      purchase = null;
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      expect(seen, isEmpty);
    });

    test("a Home of Pro or of a founder's pass is never posted for", () async {
      await bound();
      await store.writeFounder('c1', FounderStatus(fetchedAt: _t0));
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      await store.writeFounder('c1', FounderStatus(kind: 'founder', expiresAt: _paidTo, ended: true, fetchedAt: _t0));
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      expect(seen, isEmpty);
    });

    test('a new token (month to year, a resubscribe) is posted at once, and only once', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(paths(), [_plan]);
      expect(seen.single.$3, {'store': 'play', 'purchaseToken': 'sub-token-1', 'product': RelayProduct.plus});
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-1'));
      expect(changed, ['c1']);
      // The next resume: same token, looked at a moment ago.
      expect(await keeper.run(), {'c1': PlanKept.waited});
      expect(paths(), [_plan]);
    });

    test('the same token and a Home that is fine: the relay is asked, nothing is posted, then not for an hour', () async {
      await bound();
      answers[_get] = [(200, _plus())];
      expect(await keeper.run(), {'c1': PlanKept.fine});
      expect(paths(), [_get]);
      now = _t0.add(const Duration(minutes: 59));
      expect(await keeper.run(), {'c1': PlanKept.waited});
      expect(paths(), [_get]);
      now = _t0.add(const Duration(minutes: 61));
      expect(await keeper.run(), {'c1': PlanKept.fine});
      expect(paths(), [_get, _get]);
      expect(fixed, 0);
    });

    for (final (name, ended, issue) in [('ended', true, false), ('payment_issue', false, true)]) {
      test('the same token and the relay says $name: posted, since nothing else would tell the server', () async {
        await bound();
        answers[_get] = [(200, _plus(ended: ended, issue: issue)), (200, _plus())];
        answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
        expect(await keeper.run(), {'c1': PlanKept.posted});
        // The post's answer doesn't say whether it is paid: the status does.
        expect(paths(), [_get, _plan, _get]);
        final s = (await store.readFounder('c1'))!;
        expect([s.ended, s.paymentIssue], [false, false]);
        expect(fixed, 1, reason: 'the fixed step is counted once');
        expect(changed, ['c1', 'c1']);
        // Once per pass, and nothing more within the hour.
        expect(await keeper.run(), {'c1': PlanKept.waited});
        expect(paths(), [_get, _plan, _get]);
      });
    }

    test('still not paid after the post: tried again a minute on, not at every resume', () async {
      await bound();
      answers[_get] = [(200, _plus(issue: true))];
      // In a grace period the token is still valid, so the post succeeds.
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(fixed, 0);
      expect((await store.readFounder('c1'))!.paymentIssue, isTrue, reason: 'the card stays until it is paid');
      // Not at every resume: a minute apart.
      now = _t0.add(const Duration(seconds: 50));
      expect(await keeper.run(), {'c1': PlanKept.waited});
      expect(paths(), [_get, _plan, _get]);
      now = _t0.add(const Duration(minutes: 2));
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(paths(), [_get, _plan, _get, _get, _plan, _get]);
    });

    test('a grace period with the phone opened every two minutes: three quick looks, then every 15 minutes', () async {
      await bound();
      answers[_get] = [(200, _plus(issue: true))];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      var posts = 0;
      for (var m = 0; m <= 60; m += 2) {
        now = _t0.add(Duration(minutes: m));
        if ((await keeper.run())['c1'] == PlanKept.posted) posts++;
      }
      // Minutes 0, 2, 4 quick; then 20, 36, 52: under the relay's ten an hour.
      expect(posts, 6);
      // Play says the card was fixed: no wait, and the quick looks start over.
      answers[_get] = [(200, _plus(issue: true)), (200, _plus())];
      now = _t0.add(const Duration(minutes: 61));
      expect(await keeper.run(playSpoke: true), {'c1': PlanKept.posted});
      expect(fixed, 1);
      // Paid again: the count is gone at once, so the next failed payment
      // gets its quick looks.
      expect(prefs.getInt(planRetriesKey('c1')), isNull);
    });

    test('Fix it in Google Play was tapped: back two minutes later, the Home is looked at whatever the waits were', () async {
      await bound();
      answers[_get] = [(200, _plus(issue: true))];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      for (var m = 0; m <= 20; m += 2) {
        now = _t0.add(Duration(minutes: m));
        await keeper.run();
      }
      now = _t0.add(const Duration(minutes: 22));
      expect(await keeper.run(), {'c1': PlanKept.waited});
      await planLookSoon(prefs, 'c1');
      answers[_get] = [(200, _plus(issue: true)), (200, _plus())];
      now = _t0.add(const Duration(minutes: 24));
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(fixed, 1);
    });

    test('a token the relay refused, then bound from the Remote screen: the old answer is forgotten', () async {
      await bound(token: 'sub-token-1');
      await prefs.setString(planTriedKey('c1'), '${PlanPostResult.noPurchase.name}:${planTokenHash(purchase!)}');
      await store.writePlanSent('c1', planTokenHash(purchase!));
      answers[_get] = [(200, _plus())];
      expect(await keeper.run(), {'c1': PlanKept.fine});
      expect(prefs.getString(planTriedKey('c1')), isNull);
      expect(prefs.getInt(planRetriesKey('c1')), isNull);
    });

    for (final (name, ended, issue) in [('ended', true, false), ('payment_issue', false, true)]) {
      test('$name, the card fixed in Google Play, back two minutes later: the Home is back, not an hour on', () async {
        await bound(ended: ended, issue: issue);
        // The first look: Play hasn't taken the payment yet.
        answers[_get] = [(200, _plus(ended: ended, issue: issue))];
        answers[_plan] = [(ended ? 402 : 200, ended ? {'error': 'no_plan'} : {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
        expect(await keeper.run(), {'c1': ended ? PlanKept.refused : PlanKept.posted});
        expect(fixed, 0);
        final before = seen.length;
        // The subscriber fixes the card and comes back.
        now = _t0.add(const Duration(minutes: 2));
        answers[_get] = [(200, _plus(ended: ended, issue: issue)), (200, _plus())];
        answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
        expect(await keeper.run(), {'c1': PlanKept.posted});
        expect(paths().sublist(before), [_get, _plan, _get]);
        final s = (await store.readFounder('c1'))!;
        expect([s.ended, s.paymentIssue], [false, false]);
        expect(fixed, 1);
        // Fine again: the hourly look is back.
        now = _t0.add(const Duration(minutes: 30));
        expect(await keeper.run(), {'c1': PlanKept.waited});
      });
    }

    test('Play itself reports a status a moment after the resume: the relay is asked at once, cooldown or not', () async {
      await bound(issue: true);
      answers[_get] = [(200, _plus(issue: true))];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      // The resume's own pass: not paid yet.
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(fixed, 0);
      final before = seen.length;
      // Five seconds on the card is fixed in Play's message, and Play says so.
      now = _t0.add(const Duration(seconds: 5));
      expect(await keeper.run(), {'c1': PlanKept.waited}, reason: 'a plain pass waits');
      answers[_get] = [(200, _plus(issue: true)), (200, _plus())];
      expect(await keeper.run(playSpoke: true), {'c1': PlanKept.posted});
      expect(paths().sublist(before), [_get, _plan, _get]);
      expect(fixed, 1);
      expect((await store.readFounder('c1'))!.paymentIssue, isFalse);
    });

    test('Play speaks to a Home that is fine and was just looked at: asked, nothing posted', () async {
      await bound();
      answers[_get] = [(200, _plus())];
      expect(await keeper.run(), {'c1': PlanKept.fine});
      expect(await keeper.run(playSpoke: true), {'c1': PlanKept.fine});
      expect(paths(), [_get, _get]);
    });

    test('Play speaks while a pass is under way: one more pass follows it', () async {
      await bound(issue: true);
      answers[_get] = [(200, _plus(issue: true)), (200, _plus(issue: true)), (200, _plus(issue: true)), (200, _plus())];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      final first = keeper.run();
      expect(await keeper.run(playSpoke: true), isEmpty);
      expect(await first, {'c1': PlanKept.posted});
      expect(paths(), [_get, _plan, _get, _get, _plan, _get]);
      expect(fixed, 1);
    });

    test('posted, and then the relay cannot say: nothing is counted as fixed', () async {
      await bound();
      answers[_get] = [(200, _plus(issue: true)), (500, null)];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(fixed, 0);
    });

    test('a refused token is not posted again at every resume', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(402, {'error': 'no_purchase'})];
      expect(await keeper.run(), {'c1': PlanKept.refused});
      expect(await store.readPlanSent('c1'), planTokenHash('old-token'));
      expect(await keeper.run(), {'c1': PlanKept.waited});
      now = _t0.add(const Duration(seconds: 50));
      expect(await keeper.run(), {'c1': PlanKept.waited});
      expect(paths(), [_plan]);
      // A minute on the Home is looked at again (not an hour on): it is
      // fine, so the refused token is not posted a second time.
      now = _t0.add(const Duration(minutes: 2));
      answers[_get] = [(200, _plus())];
      expect(await keeper.run(), {'c1': PlanKept.fine});
      expect(paths(), [_plan, _get]);
      // Once the Home needs it (its old plan ended), the token is offered again.
      now = _t0.add(const Duration(minutes: 4));
      answers[_get] = [(200, _plus(ended: true)), (200, _plus())];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(paths(), [_plan, _get, _get, _plan, _get]);
      expect(await store.readPlanSent('c1'), planTokenHash('sub-token-1'));
    });

    test('purchase_has_home: that token is never posted for this Home again', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(409, {'error': 'purchase_has_home'})];
      answers[_get] = [(200, _plus(ended: true))];
      expect(await keeper.run(), {'c1': PlanKept.refused});
      now = _t0.add(const Duration(hours: 2));
      expect(await keeper.run(), {'c1': PlanKept.refused});
      now = _t0.add(const Duration(hours: 4));
      expect(await keeper.run(), {'c1': PlanKept.refused});
      expect(paths(), [_plan, _get, _get]);
    });

    test('purchase_has_home once, then the Home was bound to that very token: it is posted when the plan ends', () async {
      await bound(token: purchase!, ended: true);
      await prefs.setString(planTriedKey('c1'), '${PlanPostResult.purchaseHasHome.name}:${planTokenHash(purchase!)}');
      answers[_get] = [(200, _plus(ended: true)), (200, _plus())];
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      expect(await keeper.run(), {'c1': PlanKept.posted});
      expect(fixed, 1);
    });

    test("the Home's own token now runs another Home: one post, then this Home is no longer this phone's", () async {
      await bound(token: purchase!, issue: true);
      answers[_get] = [(200, _plus(issue: true))];
      answers[_plan] = [(409, {'error': 'purchase_has_home'})];
      expect(await keeper.run(), {'c1': PlanKept.refused});
      expect(await store.readPlanSent('c1'), isNull);
      for (var m = 2; m <= 60; m += 2) {
        now = _t0.add(Duration(minutes: m));
        expect(await keeper.run(), {'c1': PlanKept.notMine});
      }
      expect(paths(), [_get, _plan]);
    });

    test('on the way to Google Play every wait is forgotten', () async {
      await prefs.setInt(planCheckedKey('c1'), 1);
      await prefs.setInt(planRetriesKey('c2'), 4);
      await prefs.setString(planLaterKey('c3'), 'x');
      await prefs.setString(planTriedKey('c1'), 'done:x');
      await planLookSoonAll(prefs);
      expect(prefs.getKeys(), {planTriedKey('c1')});
    });

    test('home_is_owner: the stored kind follows the relay, and this phone never posts for it again', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(409, {'error': 'home_is_owner'})];
      answers[_get] = [(200, {'kind': null, 'expires_at': null, 'ended': false})];
      expect(await keeper.run(), {'c1': PlanKept.refused});
      expect((await store.readFounder('c1'))!.kind, isNull);
      now = _t0.add(const Duration(hours: 2));
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      expect(paths(), [_plan, _get]);
    });

    test('home_is_founder: the stored kind follows the relay, and this phone never posts for it again', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(409, {'error': 'home_is_founder'})];
      answers[_get] = [(200, {'kind': 'founder', 'expires_at': _paidTo.millisecondsSinceEpoch, 'ended': false})];
      expect(await keeper.run(), {'c1': PlanKept.refused});
      expect((await store.readFounder('c1'))!.founder, isTrue);
      now = _t0.add(const Duration(hours: 2));
      expect(await keeper.run(), {'c1': PlanKept.notMine});
      expect(paths(), [_plan, _get]);
    });

    test('503 or 429 for a new token records no answer: tried again with the waits, never at every resume', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(503, null), (429, {'error': 'too many attempts'})];
      var posts = 0;
      for (var m = 0; m <= 60; m += 2) {
        now = _t0.add(Duration(minutes: m));
        if ((await keeper.run())['c1'] == PlanKept.tryLater) posts++;
      }
      // Minutes 0, 2, 4 quick; then 20, 36, 52: under the relay's ten an hour.
      expect(posts, 6);
      expect(paths(), List.filled(6, _plan));
      // Play speaks: no wait.
      now = _t0.add(const Duration(minutes: 61));
      expect(await keeper.run(playSpoke: true), {'c1': PlanKept.tryLater});
      final s = (await store.readFounder('c1'))!;
      expect([s.plus, s.ended], [true, false]);
      expect(prefs.getString(planTriedKey('c1')), isNull);
    });

    test("a relay that doesn't answer the question changes nothing and is asked at the next resume", () async {
      await bound();
      answers[_get] = [(500, null)];
      expect(await keeper.run(), {'c1': PlanKept.unreachable});
      expect(await keeper.run(), {'c1': PlanKept.unreachable});
      expect(paths(), [_get, _get]);
    });

    test('a pass under way is never joined by a second one', () async {
      await bound(token: 'old-token');
      answers[_plan] = [(200, {'kind': 'plus', 'expires_at': _paidTo.millisecondsSinceEpoch})];
      final both = await Future.wait([keeper.run(), keeper.run()]);
      expect(both.where((m) => m.isNotEmpty), hasLength(1));
      expect(paths(), [_plan]);
    });

    test('a clock set back does not stop the hourly look', () async {
      await bound();
      answers[_get] = [(200, _plus())];
      await keeper.run();
      now = _t0.subtract(const Duration(days: 3));
      expect(await keeper.run(), {'c1': PlanKept.fine});
    });
  });
}
