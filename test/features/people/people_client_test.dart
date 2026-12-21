import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart' show PeopleHome;
import 'package:zigdash/remote/remote_home.dart';

// The vector, from Node's crypto as relay/verifier/people.mjs checks it:
//   const seed = Buffer.alloc(32); for (let i = 0; i < 32; i++) seed[i] = i + 1;
//   const priv = crypto.createPrivateKey({ key: Buffer.concat([Buffer.from(
//     '302e020100300506032b657004220420', 'hex'), seed]), format: 'der', type: 'pkcs8' });
//   crypto.createPublicKey(priv).export({ format: 'jwk' }).x
//     -> ebVWLo_mVPlAeLES6KmLp5AfhTrmlb7X4OORC60ElmQ
//   crypto.sign(null, Buffer.from(signedText('POST', '/v1/people/owner', '1700000000',
//     'abcdefghijklmnop0123', Buffer.from('{"home":"0123456789abcdef"}'))), priv).toString('base64url')
//     -> Rq70d1kBDMbfAhtKz24BK63gagBZeZkEOvbU8ZfSvaKKo9WKI1EvefCbiD9LlpzjUg1aTgI1VCEPtmJE8u_PAQ
//   the same for GET /v1/people/state?home=0123456789abcdef&gate=x with no body
//     -> Gsc0AaM30abdpZqWHSCR-fYS8JtV-xt4AR90ZAizzoGb93xhwbogtfJrxwEXNG8HAvRSsBItH3ElrLtiQIy0AA
const _pub = 'ebVWLo_mVPlAeLES6KmLp5AfhTrmlb7X4OORC60ElmQ';
const _ownerSig = 'Rq70d1kBDMbfAhtKz24BK63gagBZeZkEOvbU8ZfSvaKKo9WKI1EvefCbiD9LlpzjUg1aTgI1VCEPtmJE8u_PAQ';
const _stateSig = 'Gsc0AaM30abdpZqWHSCR-fYS8JtV-xt4AR90ZAizzoGb93xhwbogtfJrxwEXNG8HAvRSsBItH3ElrLtiQIy0AA';
const _nonce = 'abcdefghijklmnop0123';

final _seed = base64.encode(List<int>.generate(32, (i) => i + 1));

final _login = RemoteHome(
  homeId: '0123456789abcdef',
  url: 'wss://relay.example/mqtt',
  username: 'phone-0123-01',
  password: 'pw',
  key: Uint8List(32),
);

Future<bool> _verify(String pub, String text, String sig) => Ed25519().verify(
      utf8.encode(text),
      signature: Signature(
        base64Url.decode(base64Url.normalize(sig)),
        publicKey: SimplePublicKey(base64Url.decode(base64Url.normalize(pub)), type: KeyPairType.ed25519),
      ),
    );

/// Secure storage whose reads of the kept seeds fail.
class _Unreadable extends FlutterSecureStorage {
  const _Unreadable();

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      throw PlatformException(code: 'read');
}

void main() {
  group('signing, as the verifier checks it', () {
    late PeopleClient client;
    setUp(() {
      FlutterSecureStorage.setMockInitialValues({peopleSeedKey: _seed});
      client = PeopleClient(const FlutterSecureStorage(), now: () => 1700000000, nonce: () => _nonce);
    });

    test('the signed text: method, path with its query, time, nonce, sha256 of the body', () {
      expect(
        peopleSignedText('post', '/v1/people/owner', 1700000000, _nonce, utf8.encode('{"home":"0123456789abcdef"}')),
        'POST\n/v1/people/owner\n1700000000\nabcdefghijklmnop0123\n'
        '978b7b45ee3a9f1c7d74b36c752b8a0f8b76cfe65d91a414a68eef1a454b822b',
      );
    });

    test('a fixed key and time give Node\'s signature', () async {
      expect(await client.devicePub(), _pub);
      final owner = await client.signHeaders('00112233aabbccdd', 'POST', '/v1/people/owner', utf8.encode('{"home":"0123456789abcdef"}'));
      expect(owner, {
        'X-ZD-Phone': '00112233aabbccdd',
        'X-ZD-Time': '1700000000',
        'X-ZD-Nonce': _nonce,
        'X-ZD-Sig': _ownerSig,
      });
      final state = await client.signHeaders('00112233aabbccdd', 'GET', '/v1/people/state?home=0123456789abcdef&gate=x', const []);
      expect(state['X-ZD-Sig'], _stateSig);
    });

    test('each call signs a nonce of its own', () async {
      final client = PeopleClient(const FlutterSecureStorage());
      final h = [for (var i = 0; i < 2; i++) await client.signHeaders('00112233aabbccdd', 'GET', '/', const [])];
      expect(h[0]['X-ZD-Nonce'], matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
      expect(h[1]['X-ZD-Nonce'], isNot(h[0]['X-ZD-Nonce']));
    });

    test('signing makes no key: only a sign-in does', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      await expectLater(PeopleClient(storage).signHeaders('00112233aabbccdd', 'GET', '/v1/people/home', const []), throwsStateError);
      expect(await storage.readAll(), isEmpty);
    });
  });

  test('hasDeviceKey: this phone\'s own device key only, not the keys others left here; gone after forgetDevice (people-polish.md, D1 (a))', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await PeopleClient(const FlutterSecureStorage()).hasDeviceKey(), isFalse, reason: 'never signed in');
    FlutterSecureStorage.setMockInitialValues({peopleSeedsKey: jsonEncode({'salt': 'c2FsdA', 'someone': _seed})});
    expect(await PeopleClient(const FlutterSecureStorage()).hasDeviceKey(), isFalse, reason: 'only the keys of others who signed in here');
    FlutterSecureStorage.setMockInitialValues({peopleSeedKey: _seed});
    final client = PeopleClient(const FlutterSecureStorage());
    expect(await client.hasDeviceKey(), isTrue, reason: 'a key from before the map of keys, as after an upgrade');
    await client.forgetDevice();
    expect(await client.hasDeviceKey(), isFalse);
  });

  test('numbers: Israeli mobiles, a local 05… read as +9725…', () {
    expect(peopleNumber('050-123 4567'), '+972501234567');
    expect(peopleNumber('+972 0501234567'), '+972501234567');
    expect(peopleNumber('+972501234567'), '+972501234567');
    expect(peopleNumber('031234567'), isNull);
    expect(peopleNumber('+15551234567'), isNull);
  });

  group('on the wire', () {
    late HttpServer server;
    late Map<String, (int, Object?)> answers;
    late List<(String, Map<String, String>, String)> seen;
    late PeopleClient client;

    /// Set: the server takes the request and never answers.
    late bool silent;

    setUpAll(() => HttpOverrides.global = null);

    setUp(() async {
      answers = {};
      seen = [];
      silent = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final text = await utf8.decoder.bind(req).join();
        final headers = <String, String>{};
        req.headers.forEach((k, v) => headers[k] = v.join(','));
        seen.add(('${req.method} ${req.uri}', headers, text));
        if (silent) return;
        final (status, json) = answers['${req.method} ${req.uri.path}'] ?? (500, null);
        req.response.statusCode = status;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(json));
        await req.response.close();
      });
      FlutterSecureStorage.setMockInitialValues({peopleSeedKey: _seed});
      client = PeopleClient(const FlutterSecureStorage(), api: 'http://127.0.0.1:${server.port}', model: () => 'Pixel 9');
    });

    tearDown(() => server.close(force: true));

    test('a move cancel (P19): {home} with the phone login, unsigned; each answer', () async {
      answers['POST /v1/people/move/cancel'] = (200, {'cancelled': true, 'home': _login.homeId});
      expect(await client.cancelMove(_login), PeopleMoveCancel.cancelled);
      expect(jsonDecode(seen.single.$3), {'home': '0123456789abcdef'});
      expect(seen.single.$2['authorization'], 'Basic ${base64.encode(utf8.encode('phone-0123-01:pw'))}');
      expect(seen.single.$2.keys.where((k) => k.startsWith('x-zd-')), isEmpty);
      answers['POST /v1/people/move/cancel'] = (404, {'error': 'no move'});
      expect(await client.cancelMove(_login), PeopleMoveCancel.nothing);
      // The screen's move only: a newer one pending is nothing to cancel.
      answers['POST /v1/people/move/cancel'] = (409, {'error': 'changed'});
      expect(await client.cancelMove(_login, effective: 1765281600000), PeopleMoveCancel.nothing);
      expect(jsonDecode(seen.last.$3), {'home': '0123456789abcdef', 'effective': 1765281600000});
      answers['POST /v1/people/move/cancel'] = (401, {'error': 'not a phone of this home'});
      expect(await client.cancelMove(_login), PeopleMoveCancel.notPhone);
      answers['POST /v1/people/move/cancel'] = (400, {'error': 'home missing'});
      expect(await client.cancelMove(_login), PeopleMoveCancel.refused);
      await server.close(force: true);
      expect(await client.cancelMove(_login), PeopleMoveCancel.unreachable);
    });

    test('sign-in: the notice, the start with its version, the code; the session kept', () async {
      answers['GET /v1/people/notice'] = (200, {'text': 'We keep your address.', 'version': '2'});
      answers['POST /v1/people/signin/start'] = (200, {'ok': true});
      answers['POST /v1/people/signin/verify'] = (200, {'phone': '00112233aabbccdd', 'person': 'p1', 'pending': false});
      final notice = await client.notice(lang: 'he');
      expect(notice!.text, 'We keep your address.');
      expect(seen[0].$1, 'GET /v1/people/notice?lang=he', reason: 'the notice in the app\'s language');
      expect(await client.startSignIn(' Noa@Gmail.com ', notice, lang: 'he'), PeopleStart.sent);
      expect(jsonDecode(seen[1].$3),
          {'email': 'noa@gmail.com', 'devicePub': _pub, 'model': 'Pixel 9', 'notice': '2', 'lang': 'he'});
      expect(await client.verifySignIn('noa@gmail.com', ' 123456 '), PeopleVerify.signedIn);
      expect(jsonDecode(seen[2].$3), {'email': 'noa@gmail.com', 'code': '123456', 'devicePub': _pub});
      final s = await client.session();
      expect((s!.phone, s.person), ('00112233aabbccdd', 'p1'));
      // The address kept with it, masked: shown before the owner claim.
      expect(s.contact, 'n***@g***.com');
      expect(await const FlutterSecureStorage().read(key: 'people_session'), isNot(contains('noa@')));
    });

    test('sign-in by an owner turning People on: the Home and its relay login go with the start', () async {
      answers['POST /v1/people/signin/start'] = (200, {'ok': true});
      const notice = PeopleNotice(text: '', version: '2');
      expect(await client.startSignIn('noa@gmail.com', notice, login: _login), PeopleStart.sent);
      expect(jsonDecode(seen.single.$3)['home'], '0123456789abcdef');
      expect(seen.single.$2['authorization'], 'Basic ${base64.encode(utf8.encode('phone-0123-01:pw'))}');
      // Without one (an invite's sign-in): neither.
      expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.sent);
      expect(jsonDecode(seen.last.$3).containsKey('home'), isFalse);
      expect(seen.last.$2['authorization'], isNull);
    });

    group('a key for each person who signs in on this phone', () {
      const notice = PeopleNotice(text: '', version: '2');
      const storage = FlutterSecureStorage();

      /// The verifier's rule (signin.mjs): a key is one person's for good.
      late Map<String, String> keyOf;
      late Set<String> revoked;
      setUp(() {
        keyOf = {};
        revoked = {};
        answers['POST /v1/people/signin/start'] = (200, {'ok': true});
        FlutterSecureStorage.setMockInitialValues({});
      });

      Future<(PeopleVerify, String)> tryIn(String email) async {
        expect(await client.startSignIn(email, notice), PeopleStart.sent);
        final pub = jsonDecode(seen.last.$3)['devicePub'] as String;
        final who = email.trim().toLowerCase();
        answers['POST /v1/people/signin/verify'] = (keyOf[pub] ?? who) != who
            ? (409, {'error': 'device in use'})
            : revoked.contains(pub)
                ? (409, {'error': 'device revoked'})
                : (200, {'phone': 'aabbccdd00112233', 'person': who, 'pending': false});
        final r = await client.verifySignIn(email, '123456');
        expect(jsonDecode(seen.last.$3)['devicePub'], pub, reason: 'the code was for this key');
        if (r == PeopleVerify.signedIn) {
          keyOf[pub] = who;
          expect(await client.devicePub(), pub, reason: 'signed calls use it');
        }
        return (r, pub);
      }

      Future<String> signIn(String email) async {
        final (r, pub) = await tryIn(email);
        expect(r, PeopleVerify.signedIn);
        return pub;
      }

      test('another person after Sign out gets their own; each comes back to theirs', () async {
        final noa = await signIn('noa@gmail.com');
        await client.forgetSession();
        final dan = await signIn('dan@gmail.com');
        expect(dan, isNot(noa));
        await client.forgetSession();
        // After a restart too, and however the address is typed.
        client = PeopleClient(storage, api: 'http://127.0.0.1:${server.port}');
        expect(await signIn(' Noa@Gmail.com '), noa);
        await client.forgetSession();
        expect(await signIn('dan@gmail.com'), dan);
        expect(await storage.read(key: peopleSeedsKey), isNot(contains('gmail')), reason: 'no address kept');
      });

      test('a phone with a key from before: the next person gets in with a second code, its own person as before',
          () async {
        FlutterSecureStorage.setMockInitialValues({peopleSeedKey: _seed});
        keyOf[_pub] = 'noa@gmail.com';
        expect(await tryIn('dan@gmail.com'), (PeopleVerify.deviceTaken, _pub));
        final dan = await signIn('dan@gmail.com');
        expect(dan, isNot(_pub));
        await client.forgetSession();
        expect(await signIn('noa@gmail.com'), _pub, reason: 'still approved');
        await client.forgetSession();
        expect(await signIn('dan@gmail.com'), dan);
        await client.forgetSession();
        // The old key is Noa's now: a third person needs one code.
        await signIn('lea@gmail.com');
      });

      test('a removed phone stays removed for its person, not for another', () async {
        final noa = await signIn('noa@gmail.com');
        revoked.add(noa);
        await client.forgetSession();
        expect(await tryIn('noa@gmail.com'), (PeopleVerify.revoked, noa));
        await signIn('dan@gmail.com');
        await client.forgetSession();
        expect(await tryIn('noa@gmail.com'), (PeopleVerify.revoked, noa));
      });

      test('a mistyped address costs nobody their key, and leaves nothing', () async {
        final noa = await signIn('noa@gmail.com');
        await client.forgetSession();
        final kept = await storage.read(key: peopleSeedsKey);
        expect(await client.startSignIn('noah@gmail.com', notice), PeopleStart.sent);
        expect(jsonDecode(seen.last.$3)['devicePub'], isNot(noa));
        expect(await storage.read(key: peopleSeedsKey), kept);
        expect(await signIn('noa@gmail.com'), noa);
      });

      test('the answer to the code lost, the app restarted: the same key again', () async {
        expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.sent);
        final pub = jsonDecode(seen.last.$3)['devicePub'];
        answers['POST /v1/people/signin/verify'] = (500, null);
        expect(await client.verifySignIn('noa@gmail.com', '123456'), PeopleVerify.refused);
        client = PeopleClient(storage, api: 'http://127.0.0.1:${server.port}');
        expect(await signIn('noa@gmail.com'), pub);
      });

      test('a deleted account takes its own key only; the last one leaves nothing', () async {
        final noa = await signIn('noa@gmail.com');
        await client.forgetSession();
        final dan = await signIn('dan@gmail.com');
        await client.forgetDevice();
        expect(await signIn('noa@gmail.com'), noa);
        await client.forgetDevice();
        expect(await storage.read(key: peopleSeedsKey), isNull);
        expect(await storage.read(key: peopleSeedKey), isNull);
        expect(await signIn('dan@gmail.com'), isNot(dan));
      });

      test('signed in: a start for someone else changes no key', () async {
        final noa = await signIn('noa@gmail.com');
        await client.startSignIn('dan@gmail.com', notice);
        expect(await client.devicePub(), noa);
      });

      test('secure storage that fails to read: refused, and nobody\'s key is lost', () async {
        final noa = await signIn('noa@gmail.com');
        await client.forgetSession();
        final failing = PeopleClient(const _Unreadable(), api: 'http://127.0.0.1:${server.port}');
        final asked = seen.length;
        expect(await failing.startSignIn('dan@gmail.com', notice), PeopleStart.refused);
        expect(await failing.verifySignIn('dan@gmail.com', '123456'), PeopleVerify.refused);
        expect(seen, hasLength(asked));
        expect(await signIn('noa@gmail.com'), noa);
        // A deleted account leaves the phone all the same.
        await failing.forgetDevice();
        expect(await client.session(), isNull);
        expect(await storage.read(key: peopleSeedKey), isNull);
      });
    });

    test('sign-in: any language other than Hebrew asks for English', () async {
      answers['POST /v1/people/signin/start'] = (200, {'ok': true});
      const notice = PeopleNotice(text: '', version: '2');
      expect(await client.startSignIn('noa@gmail.com', notice, lang: 'de'), PeopleStart.sent);
      expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.sent);
      expect([for (final s in seen) jsonDecode(s.$3)['lang']], ['en', 'en']);
    });

    test('sign-in by number: kept in the client, unused', () async {
      answers['POST /v1/people/signin/start'] = (200, {'ok': true});
      answers['POST /v1/people/signin/verify'] = (200, {'phone': '00112233aabbccdd', 'person': 'p1', 'pending': false});
      const notice = PeopleNotice(text: '', version: '2');
      expect(await client.startSignIn('050-1234567', notice, byNumber: true), PeopleStart.sent);
      expect(jsonDecode(seen[0].$3), containsPair('number', '+972501234567'));
      expect(jsonDecode(seen[0].$3), isNot(contains('email')));
      expect(await client.verifySignIn('0501234567', '123456', byNumber: true), PeopleVerify.signedIn);
      expect((await client.session())!.contact, '+97250****567');
      expect(await client.startSignIn('12345', notice, byNumber: true), PeopleStart.badNumber);
    });

    test('sign-in refusals', () async {
      const notice = PeopleNotice(text: '', version: '2');
      for (final bad in ['a..b@x.com', '.a@x.com', 'a.@x.com', 'a@x..com', '0501234567']) {
        expect(await client.startSignIn(bad, notice), PeopleStart.badEmail, reason: bad);
      }
      // At the code step the address was taken already: one that doesn't read is refused.
      expect(await client.verifySignIn('noa', '123456'), PeopleVerify.refused);
      expect(seen, isEmpty);
      answers['POST /v1/people/signin/start'] = (400, {'error': 'email'});
      expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.badEmail);
      answers['POST /v1/people/signin/start'] = (400, {'error': 'contact'});
      expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.refused);
      answers['POST /v1/people/signin/start'] = (429, {'error': 'too many', 'retry_after': 60});
      expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.tooMany);
      for (final error in ['email is off', 'email busy', 'email failed', 'sms busy']) {
        answers['POST /v1/people/signin/start'] = (503, {'error': error});
        expect(await client.startSignIn('noa@gmail.com', notice), PeopleStart.sendDown, reason: error);
      }
      answers['POST /v1/people/signin/verify'] = (401, {'error': 'code'});
      expect(await client.verifySignIn('noa@gmail.com', '000000'), PeopleVerify.wrongCode);
      answers['POST /v1/people/signin/verify'] = (409, {'error': 'device in use'});
      expect(await client.verifySignIn('noa@gmail.com', '000000'), PeopleVerify.deviceTaken);
      expect(await client.session(), isNull);
    });

    test('signed calls carry a signature over what was sent, and the Home\'s phone login', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      answers['POST /v1/people/owner'] = (200, {'home': _login.homeId, 'role': 'owner'});
      answers['POST /v1/people/service'] = (200, {'servicePub': _pub});
      answers['POST /v1/people/engine'] = (200, {'home': _login.homeId});
      answers['DELETE /v1/people/service'] = (200, {'deleted': true});
      expect(await client.claimOwner(_login), PeopleCall.ok);
      expect(await client.newService(_login), (PeopleCall.ok, _pub));
      expect(await client.registerEngine(_login, _pub), PeopleCall.ok);
      expect(await client.dropService(_login), PeopleCall.ok);
      for (final (route, h, body) in seen) {
        final [method, path] = route.split(' ');
        final text = peopleSignedText(method, path, int.parse(h['x-zd-time']!), h['x-zd-nonce']!, utf8.encode(body));
        expect(await _verify(_pub, text, h['x-zd-sig']!), isTrue, reason: route);
        expect(h['x-zd-phone'], '00112233aabbccdd');
        expect(h['authorization'], 'Basic ${base64.encode(utf8.encode('phone-0123-01:pw'))}');
        expect(jsonDecode(body)['home'], _login.homeId);
      }
      expect(jsonDecode(seen[2].$3)['enginePub'], _pub);
      expect(seen.map((s) => s.$2['x-zd-nonce']).toSet(), hasLength(4));
    });

    test('owned, not the owner, and a dead session (forgotten)', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      answers['POST /v1/people/owner'] = (409, {'error': 'owned'});
      expect(await client.claimOwner(_login), PeopleCall.owned);
      answers['POST /v1/people/service'] = (403, {'error': 'not the owner'});
      expect(await client.newService(_login), (PeopleCall.notOwner, null));
      answers['POST /v1/people/owner'] = (401, {'error': 'no_session'});
      expect(await client.claimOwner(_login), PeopleCall.signedOut);
      expect(await client.session(), isNull);
      expect(await client.claimOwner(_login), PeopleCall.signedOut);
      expect(seen, hasLength(3));
    });

    test('409 people_not_offered: its own answer from the owner claim, the service key and the owner\'s sign-in start', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      const notice = PeopleNotice(text: 't', version: '1');
      answers['POST /v1/people/owner'] = (409, {'error': 'people_not_offered'});
      expect(await client.claimOwner(_login), PeopleCall.notOffered);
      answers['POST /v1/people/service'] = (409, {'error': 'people_not_offered'});
      expect(await client.newService(_login), (PeopleCall.notOffered, null));
      answers['POST /v1/people/signin/start'] = (409, {'error': 'people_not_offered'});
      expect(await client.startSignIn('noa@gmail.com', notice, login: _login), PeopleStart.notOffered);
      // The session stays: it is the Home that is refused, not the phone.
      expect(await client.session(), isNotNull);
      // Any other 409 is as it was.
      answers['POST /v1/people/owner'] = (409, {'error': 'owned'});
      expect(await client.claimOwner(_login), PeopleCall.owned);
      answers['POST /v1/people/owner'] = (409, {'error': 'something else'});
      expect(await client.claimOwner(_login), PeopleCall.refused);
      answers['POST /v1/people/signin/start'] = (409, {'error': 'something else'});
      expect(await client.startSignIn('noa@gmail.com', notice, login: _login), PeopleStart.refused);
    });

    test('People off not heard: kept, sent at the next start until it is', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      // The server down: as good as unreachable.
      answers['DELETE /v1/people/service'] = (503, {'error': 'busy'});
      expect(await client.dropServiceFor('c1', _login), PeopleCall.unreachable);
      expect(await client.dropWaiting('c1'), isTrue);
      await client.finishDrops();
      expect(await client.dropWaiting('c1'), isTrue);
      answers['DELETE /v1/people/service'] = (200, {'deleted': true});
      await client.finishDrops();
      expect(await client.dropWaiting('c1'), isFalse);
      expect(seen.map((s) => s.$1), List.filled(3, 'DELETE /v1/people/service'));
      // With the Home's login it was kept with.
      expect(seen.last.$2['authorization'], 'Basic ${base64.encode(utf8.encode('phone-0123-01:pw'))}');
      await client.finishDrops();
      expect(seen, hasLength(3));
    });

    test('remote off: one try, nothing kept, a waiting People off forgotten with its login', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      expect(await client.dropServiceFor('c1', _login), PeopleCall.unreachable); // 500
      expect(await client.dropWaiting('c1'), isTrue);
      await client.dropServiceOnce('c1', _login);
      expect(await client.dropWaiting('c1'), isFalse);
      expect((await const FlutterSecureStorage().readAll()).keys, isNot(contains(startsWith('people_drop::'))));
      await client.finishDrops();
      expect(seen.map((s) => s.$1), List.filled(2, 'DELETE /v1/people/service'));
    });

    test('remote off: a verifier that never answers is given up on', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      silent = true;
      final watch = Stopwatch()..start();
      await client.dropServiceOnce('c1', _login, within: const Duration(milliseconds: 200));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(seen, hasLength(1));
      expect(await client.dropWaiting('c1'), isFalse);
    });

    test('a server without People (503 people key missing): not tried again', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      answers['DELETE /v1/people/service'] = (503, {'error': 'people key missing'});
      expect(await client.dropServiceFor('c1', _login), PeopleCall.refused);
      expect(await client.dropWaiting('c1'), isFalse);
    });

    test('one retry at a time; People on waits for it', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      expect(await client.dropServiceFor('c1', _login), PeopleCall.unreachable);
      answers['DELETE /v1/people/service'] = (200, {'deleted': true});
      final a = client.finishDrops();
      expect(identical(client.finishDrops(), a), isTrue);
      var settled = false;
      final b = client.settleDrops().then((_) => settled = true);
      await a;
      await b;
      expect(settled, isTrue);
      expect(seen, hasLength(2));
    });

    test('a waiting People off ends on any answer, and with People on again', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      answers['DELETE /v1/people/service'] = (403, {'error': 'not the owner'});
      expect(await client.dropServiceFor('c1', _login), PeopleCall.notOwner);
      expect(await client.dropWaiting('c1'), isFalse);
      await server.close(force: true);
      expect(await client.dropServiceFor('c1', _login), PeopleCall.unreachable);
      expect(await client.dropWaiting('c1'), isTrue);
      await client.forgetDrop('c1');
      expect(await client.dropWaiting('c1'), isFalse);
    });

    test('a body that never ends: no answer, in time', () async {
      await server.close(force: true);
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"text": "We');
        await req.response.flush(); // and never closed
      });
      final client = PeopleClient(const FlutterSecureStorage(),
          api: 'http://127.0.0.1:${server.port}', timeout: const Duration(milliseconds: 300));
      final watch = Stopwatch()..start();
      expect(await client.notice(), isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    group('the person\'s side (P15)', () {
      setUp(() => FlutterSecureStorage.setMockInitialValues({
            peopleSeedKey: _seed,
            'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
          }));

      test('accept: the Home; every 410 is gone', () async {
        answers['POST /v1/people/invites/accept'] = (200, {'home': '0123456789abcdef', 'role': 'member'});
        expect(await client.acceptInvite('tok'), (PeopleAccept.accepted, '0123456789abcdef'));
        expect(jsonDecode(seen.single.$3), {'token': 'tok'});
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        answers['POST /v1/people/invites/accept'] = (410, {'error': 'gone'});
        expect(await client.acceptInvite('tok'), (PeopleAccept.gone, null));
      });

      test('homes: gates, pending and offline read; pending everywhere counted', () async {
        answers['GET /v1/people/home'] = (200, {
          'homes': [
            {'home': '0123456789abcdef', 'name': 'Beach house', 'role': 'member', 'gates': [{'key': 'g1', 'name': 'Front'}, {'key': 'g2', 'name': null}]},
            {'home': 'fedcba9876543210', 'role': 'member', 'gates': [], 'offline': true},
            {'home': '1111111111111111', 'role': 'member', 'gates': [], 'pending': true},
          ],
        });
        final (r, homes, pending) = await client.homes();
        expect(r, PeopleCall.ok);
        expect(pending, 0);
        expect([for (final h in homes) (h.home, h.gates.length, h.offline, h.pending)], [
          ('0123456789abcdef', 2, false, false),
          ('fedcba9876543210', 0, true, false),
          ('1111111111111111', 0, false, true),
        ]);
        expect(homes.first.gates.last.name, isNull);
        expect([for (final h in homes) h.name], ['Beach house', null, null], reason: 'no name: absent');
        answers['GET /v1/people/home'] = (200, {'homes': [], 'pending': 2});
        expect((await client.homes()).$3, 2);
      });

      test("a Home whose plan ended says so, instead of offline; kept on the phone as that", () async {
        answers['GET /v1/people/home'] = (200, {
          'homes': [
            {'home': '0123456789abcdef', 'role': 'member', 'gates': [{'key': 'g1', 'name': 'Front'}], 'plan_ended': true},
            {'home': 'fedcba9876543210', 'role': 'member', 'gates': []},
          ],
        });
        final (r, homes, _) = await client.homes();
        expect(r, PeopleCall.ok);
        expect([for (final h in homes) (h.planEnded, h.offline)], [(true, false), (false, false)]);
        final kept = PeopleHome.fromJson(jsonDecode(jsonEncode(homes.first.toJson())))!;
        expect(kept.planEnded, isTrue);
        expect(homes.last.toJson().containsKey('plan_ended'), isFalse);
      });

      test('plan_ended: a press, a new link and a new invite each say the plan ended', () async {
        answers['POST /v1/people/press'] = (200, {'ok': false, 'why': 'plan_ended'});
        expect(await client.press('0123456789abcdef', 'g1', 'id1'), PeoplePress.planEnded);
        answers['POST /v1/people/press'] = (402, {'error': 'plan_ended'});
        expect(await client.press('0123456789abcdef', 'g1', 'id2'), PeoplePress.planEnded);
        answers['POST /v1/people/links'] = (402, {'error': 'plan_ended'});
        expect(await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 1, presses: 1),
            (PeopleLinkMade.planEnded, null));
        answers['POST /v1/people/invites'] = (402, {'error': 'plan_ended'});
        expect(await client.invite('0123456789abcdef', 'Noa', 'noa@example.com'), PeopleInvited.planEnded);
        // Any other 402 is a refusal as before.
        answers['POST /v1/people/invites'] = (402, {'error': 'other'});
        expect(await client.invite('0123456789abcdef', 'Noa', 'noa@example.com'), PeopleInvited.refused);
      });

      test('home name: the owner puts it, signed', () async {
        answers['PUT /v1/people/homes/0123456789abcdef/name'] = (200, {'home': '0123456789abcdef', 'name': 'Beach house'});
        expect(await client.setHomeName('0123456789abcdef', 'Beach house'), PeopleCall.ok);
        expect(seen.single.$1, 'PUT /v1/people/homes/0123456789abcdef/name');
        expect(jsonDecode(seen.single.$3), {'name': 'Beach house'});
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        answers['PUT /v1/people/homes/0123456789abcdef/name'] = (400, {'error': 'name'});
        expect(await client.setHomeName('0123456789abcdef', ''), PeopleCall.refused);
        answers['PUT /v1/people/homes/0123456789abcdef/name'] = (403, {'error': 'not the owner'});
        expect(await client.setHomeName('0123456789abcdef', 'Mine'), PeopleCall.notOwner);
      });

      test('members and invites: read, phones waiting marked', () async {
        answers['GET /v1/people/members'] = (200, {
          'members': [
            {'person': 'p1', 'name': null, 'role': 'owner', 'phones': []},
            {
              'person': 'p2',
              'name': 'Dana',
              'role': 'member',
              'phones': [
                {'phone': 'a1', 'model': 'Pixel 8', 'signedInAt': 1700000000000, 'approved': true},
                {'phone': 'a2', 'model': null, 'signedInAt': null, 'approved': false},
              ],
            },
          ],
        });
        final (r, members) = await client.members('0123456789abcdef');
        expect(r, PeopleCall.ok);
        expect(seen.single.$1, 'GET /v1/people/members?home=0123456789abcdef');
        expect([for (final m in members) (m.person, m.name, m.owner)], [('p1', null, true), ('p2', 'Dana', false)]);
        expect([for (final p in members.last.phones) (p.phone, p.model, p.signedInAt?.millisecondsSinceEpoch, p.approved)],
            [('a1', 'Pixel 8', 1700000000000, true), ('a2', null, null, false)]);
        answers['GET /v1/people/members'] = (200, {
          'members': [
            {
              'person': 'p3',
              'role': 'member',
              'phones': [
                {'phone': 'b1', 'model': '\u202eYour bank\u200b\n ${'y' * 60}', 'approved': false},
                {'phone': 'b2', 'model': '\u2066\u200d', 'approved': false},
              ],
            },
          ],
        });
        final (_, hostile) = await client.members('0123456789abcdef');
        expect([for (final p in hostile.single.phones) p.model], ['Your bank ${'y' * 30}', null],
            reason: 'control, zero-width and bidi characters out, 40 at most');
        answers['GET /v1/people/invites'] = (200, {
          'invites': [
            {'id': '00112233aabbccdd', 'name': 'Noa', 'contact_masked': 'n***@g***.com', 'expires': 1700000000000},
            {'id': '00112233aabbccee', 'name': 'Dana', 'contact_masked': '+97250*****67', 'expires': 1700000000000},
            // A whole address is never kept, and the field before email invites not read.
            {'id': '00112233aabbcc11', 'name': 'Yael', 'contact_masked': 'yael@mail.com', 'expires': 1700000000000},
            {'id': '00112233aabbccff', 'name': 'Old', 'number_masked': '+97250*****68', 'expires': 1700000000000},
          ],
        });
        final (i, invites) = await client.invites('0123456789abcdef');
        expect(i, PeopleCall.ok);
        expect([for (final v in invites) (v.id, v.name, v.contact, v.expires.millisecondsSinceEpoch)], [
          ('00112233aabbccdd', 'Noa', 'n***@g***.com', 1700000000000),
          ('00112233aabbccee', 'Dana', '+97250*****67', 1700000000000),
          ('00112233aabbcc11', 'Yael', null, 1700000000000),
          ('00112233aabbccff', 'Old', null, 1700000000000),
        ]);
        answers['GET /v1/people/members'] = (403, {'error': 'not the owner'});
        final (no, none) = await client.members('0123456789abcdef');
        expect(no, PeopleCall.notOwner);
        expect(none, isEmpty);
      });

      test('owner changes: rename, remove, cancel, approve, reject', () async {
        answers['PATCH /v1/people/members'] = (200, {'person': 'p2', 'name': 'Dana R'});
        expect(await client.renameMember('0123456789abcdef', 'p2', 'Dana R'), PeopleCall.ok);
        expect(jsonDecode(seen.last.$3), {'home': '0123456789abcdef', 'person': 'p2', 'name': 'Dana R'});
        answers['DELETE /v1/people/members'] = (409, {'error': 'owner'});
        expect(await client.removeMember('0123456789abcdef', 'p1'), PeopleCall.refused);
        expect(jsonDecode(seen.last.$3), {'home': '0123456789abcdef', 'person': 'p1'});
        answers['DELETE /v1/people/invites/00112233aabbccdd'] = (200, {'deleted': true});
        expect(await client.cancelInvite('00112233aabbccdd'), PeopleCall.ok);
        answers['POST /v1/people/phones/a2/approve'] = (200, {'phone': 'a2', 'approved': true});
        expect(await client.decidePhone('0123456789abcdef', 'a2', approve: true), PeopleCall.ok);
        expect(jsonDecode(seen.last.$3), {'home': '0123456789abcdef'});
        answers['POST /v1/people/phones/a2/reject'] = (200, {'phone': 'a2', 'approved': false});
        expect(await client.decidePhone('0123456789abcdef', 'a2', approve: false), PeopleCall.ok);
        expect(seen.last.$1, 'POST /v1/people/phones/a2/reject');
        expect(seen.every((s) => s.$2['x-zd-sig'] != null), isTrue);
      });

      test('invite: by email, lower-cased; answers mapped', () async {
        answers['POST /v1/people/invites'] = (200, {'id': '00112233aabbccdd', 'expires': 1700000000000});
        expect(await client.invite('0123456789abcdef', 'Noa', ' Noa@Gmail.com '), PeopleInvited.sent);
        expect(jsonDecode(seen.single.$3), {'home': '0123456789abcdef', 'name': 'Noa', 'email': 'noa@gmail.com'});
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        const answersFor = {
          PeopleInvited.badName: (400, {'error': 'name'}),
          PeopleInvited.badEmail: (400, {'error': 'email'}),
          PeopleInvited.badNumber: (400, {'error': 'number'}),
          PeopleInvited.member: (409, {'error': 'member'}),
          PeopleInvited.tooMany: (429, {'error': 'daily', 'retry_after': 60}),
          PeopleInvited.wait: (429, {'error': 'too_many'}),
          PeopleInvited.sendDown: (503, {'error': 'email busy'}),
          PeopleInvited.refused: (400, {'error': 'contact'}),
        };
        for (final MapEntry(:key, :value) in answersFor.entries) {
          answers['POST /v1/people/invites'] = value;
          expect(await client.invite('0123456789abcdef', 'Noa', 'noa@gmail.com'), key, reason: '$value');
        }
        answers['POST /v1/people/invites'] = (429, {'error': 'too many', 'retry_after': 3600});
        expect(await client.invite('0123456789abcdef', 'Noa', 'noa@gmail.com'), PeopleInvited.later,
            reason: 'the contact\'s limits are not the day\'s invites, and an hour is no moment');
        answers['POST /v1/people/invites'] = (429, {'error': 'too many', 'retry_after': 30});
        expect(await client.invite('0123456789abcdef', 'Noa', 'noa@gmail.com'), PeopleInvited.wait);
        for (final error in ['email is off', 'email failed', 'sms is off']) {
          answers['POST /v1/people/invites'] = (503, {'error': error});
          expect(await client.invite('0123456789abcdef', 'Noa', 'noa@gmail.com'), PeopleInvited.sendDown, reason: error);
        }
        seen.clear();
        expect(await client.invite('0123456789abcdef', 'Noa', 'a..b@x.com'), PeopleInvited.badEmail);
        expect(await client.invite('0123456789abcdef', 'Noa', '0501234567'), PeopleInvited.badEmail);
        expect(seen, isEmpty, reason: 'not an address: not sent');
        await server.close(force: true);
        expect(await client.invite('0123456789abcdef', 'Noa', 'noa@gmail.com'), PeopleInvited.unreachable);
      });

      test('invite by number: kept in the client, unused', () async {
        answers['POST /v1/people/invites'] = (200, {'id': '00112233aabbccdd', 'expires': 1700000000000});
        expect(await client.invite('0123456789abcdef', 'Noa', '050-123 4567', byNumber: true), PeopleInvited.sent);
        expect(jsonDecode(seen.single.$3), {'home': '0123456789abcdef', 'name': 'Noa', 'number': '+972501234567'});
        expect(await client.invite('0123456789abcdef', 'Noa', '0721234567', byNumber: true), PeopleInvited.badNumber);
      });

      test('links: read, newest first; ended ones known', () async {
        answers['GET /v1/people/links'] = (200, {
          'links': [
            {'id': '00112233aabbccdd', 'gate': 'g1', 'label': 'Courier', 'expires': 1700000000000, 'pressesLeft': 1, 'revoked': false},
            {'id': '1122334455667788', 'gate': 'g1', 'label': 'Cleaner', 'expires': 1700000000000, 'pressesLeft': 0, 'revoked': false},
            {'id': '2233445566778899', 'gate': 'g2', 'label': 'Guest', 'expires': 1700000000000, 'pressesLeft': 3, 'revoked': true},
            {'id': 'bad'},
          ],
        });
        final (r, links) = await client.links('0123456789abcdef');
        expect(r, PeopleCall.ok);
        expect(seen.single.$1, 'GET /v1/people/links?home=0123456789abcdef');
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        expect([for (final l in links) (l.id, l.gate, l.label, l.pressesLeft, l.revoked)], [
          ('00112233aabbccdd', 'g1', 'Courier', 1, false),
          ('1122334455667788', 'g1', 'Cleaner', 0, false),
          ('2233445566778899', 'g2', 'Guest', 3, true),
        ]);
        final before = DateTime.fromMillisecondsSinceEpoch(1700000000000 - 1);
        expect([for (final l in links) l.endedAt(before)], [false, true, true], reason: 'used up, revoked');
        expect(links.first.endedAt(DateTime.fromMillisecondsSinceEpoch(1700000000000)), isTrue, reason: 'expired');
        answers['GET /v1/people/links'] = (403, {'error': 'not the owner'});
        final (no, none) = await client.links('0123456789abcdef');
        expect(no, PeopleCall.notOwner);
        expect(none, isEmpty);
      });

      test('make a link: the body, its URL; answers mapped', () async {
        answers['POST /v1/people/links'] = (200, {'id': '00112233aabbccdd', 'url': 'https://relay.zigdash.app/l/AbCdEfGhIjKlMnOpQrSt_-', 'expires': 1700000000000});
        expect(await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 2, presses: 3),
            (PeopleLinkMade.made, 'https://relay.zigdash.app/l/AbCdEfGhIjKlMnOpQrSt_-'));
        expect(jsonDecode(seen.single.$3), {'home': '0123456789abcdef', 'gate': 'g1', 'label': 'Courier', 'days': 2, 'presses': 3});
        // Only the verifier's own link page is shown and shared.
        for (final url in ['https://evil.example/l/AbCdEfGhIjKlMnOpQrSt_-', 'https://relay.zigdash.app/x/AbCdEfGhIjKlMnOpQrSt_-', 'http://relay.zigdash.app/l/AbCdEfGhIjKlMnOpQrSt_-']) {
          answers['POST /v1/people/links'] = (200, {'id': '00112233aabbccdd', 'url': url, 'expires': 1700000000000});
          expect((await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 2, presses: 3)).$2, isNull, reason: url);
        }
        expect(seen.first.$2['x-zd-sig'], isNotNull);
        const answersFor = {
          PeopleLinkMade.badLabel: (400, {'error': 'label'}),
          PeopleLinkMade.refused: (400, {'error': 'days'}),
          PeopleLinkMade.notPeopleGate: (403, {'error': 'not a gate for people'}),
          PeopleLinkMade.offline: (503, {'error': 'offline'}),
          PeopleLinkMade.tooManyLive: (409, {'error': 'too many'}),
          PeopleLinkMade.tooMany: (429, {'error': 'too many', 'retry_after': 600}),
          PeopleLinkMade.wait: (429, {'error': 'too_many'}),
        };
        for (final MapEntry(:key, :value) in answersFor.entries) {
          answers['POST /v1/people/links'] = value;
          expect((await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 1, presses: 1)).$1, key,
              reason: '$value');
        }
        answers['POST /v1/people/links'] = (403, {'error': 'not the owner'});
        expect((await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 1, presses: 1)).$1,
            PeopleLinkMade.refused);
        await server.close(force: true);
        expect((await client.makeLink('0123456789abcdef', gate: 'g1', label: 'Courier', days: 1, presses: 1)).$1,
            PeopleLinkMade.unreachable);
      });

      test('revoke a link', () async {
        answers['DELETE /v1/people/links/00112233aabbccdd'] = (200, {'revoked': true});
        expect(await client.revokeLink('00112233aabbccdd'), (PeopleCall.ok, false));
        expect(seen.single.$1, 'DELETE /v1/people/links/00112233aabbccdd');
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        answers['DELETE /v1/people/links/00112233aabbccdd'] = (404, {'error': 'no such link'});
        expect(await client.revokeLink('00112233aabbccdd'), (PeopleCall.refused, false));
        answers['DELETE /v1/people/links/00112233aabbccdd'] = (429, {'error': 'too many', 'retry_after': 600});
        expect(await client.revokeLink('00112233aabbccdd'), (PeopleCall.tooMany, true), reason: 'the hour\'s limit');
        answers['DELETE /v1/people/links/00112233aabbccdd'] = (429, {'error': 'too_many'});
        expect(await client.revokeLink('00112233aabbccdd'), (PeopleCall.tooMany, false), reason: 'the phone\'s limit');
      });

      test('link labels: 1 to 30 letters, digits and spaces', () {
        for (final ok in ['Courier', 'שליח 2', 'a' * 30]) {
          expect(peopleLinkLabel.hasMatch(ok), isTrue, reason: ok);
        }
        for (final bad in ['', 'a' * 31, 'Hi!', 'a-b']) {
          expect(peopleLinkLabel.hasMatch(bad), isFalse, reason: bad);
        }
      });

      test('press: the body with its id; answers mapped', () async {
        answers['POST /v1/people/press'] = (200, {'ok': true});
        expect(await client.press('0123456789abcdef', 'g1', 'id1'), PeoplePress.ok);
        expect(jsonDecode(seen.single.$3), {'home': '0123456789abcdef', 'gate': 'g1', 'id': 'id1'});
        const whys = {
          'busy': PeoplePress.busy,
          'may_be_open': PeoplePress.mayBeOpen,
          'late': PeoplePress.late,
          'limit': PeoplePress.limit,
          'not_people': PeoplePress.notPeople,
          'refused': PeoplePress.refused,
          'not_pressed': PeoplePress.notPressed,
          'offline': PeoplePress.offline,
          'something_new': PeoplePress.refused,
        };
        for (final MapEntry(:key, :value) in whys.entries) {
          answers['POST /v1/people/press'] = (200, {'why': key});
          expect(await client.press('0123456789abcdef', 'g1', 'id1'), value, reason: key);
        }
        answers['POST /v1/people/press'] = (429, {'error': 'too many', 'retry_after': 3});
        expect(await client.press('0123456789abcdef', 'g1', 'id1'), PeoplePress.tooMany);
        answers['POST /v1/people/press'] = (403, {'error': 'pending'});
        expect(await client.press('0123456789abcdef', 'g1', 'id1'), PeoplePress.pending);
        answers['POST /v1/people/press'] = (503, {'error': 'down'});
        expect(await client.press('0123456789abcdef', 'g1', 'id1'), PeoplePress.unreachable);
      });

      test('state: open, closed, unknown, unavailable; refusals are none', () async {
        answers['GET /v1/people/state'] = (200, {'state': 'open'});
        expect(await client.gateState('0123456789abcdef', 'g1'), 'open');
        expect(seen.single.$1, 'GET /v1/people/state?home=0123456789abcdef&gate=g1');
        answers['GET /v1/people/state'] = (200, {'state': 'unavailable'});
        expect(await client.gateState('0123456789abcdef', 'g1'), 'unavailable');
        answers['GET /v1/people/state'] = (429, {'error': 'too many', 'retry_after': 9});
        expect(await client.gateState('0123456789abcdef', 'g1'), isNull);
      });

      test('push: the key unsigned; the subscription signed; dropped', () async {
        answers['GET /v1/people/push/key'] = (200, {'publicKey': 'BPub'});
        expect(await client.pushKey(), 'BPub');
        expect(seen.single.$2['x-zd-sig'], isNull);
        answers['GET /v1/people/push/key'] = (503, {'error': 'push is off'});
        expect(await client.pushKey(), isNull);
        seen.clear();
        answers['POST /v1/people/push'] = (200, {'registered': true});
        expect(await client.registerPush(endpoint: 'https://fcm.googleapis.com/x', p256dh: 'pk', auth: 'au'), PeopleCall.ok);
        expect(jsonDecode(seen.single.$3), {'endpoint': 'https://fcm.googleapis.com/x', 'p256dh': 'pk', 'auth': 'au'});
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        answers['DELETE /v1/people/push'] = (200, {'deleted': true});
        expect(await client.dropPush(), PeopleCall.ok);
        expect(seen.last.$1, 'DELETE /v1/people/push');
      });

      test('sign-out ends the session on the verifier, signed; no answer or any changes nothing here', () async {
        answers['POST /v1/people/signout'] = (200, {'signed_out': true});
        await client.endSession();
        expect(seen.single.$1, 'POST /v1/people/signout');
        expect(seen.single.$2['x-zd-phone'], '00112233aabbccdd');
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        expect(await client.session(), isNotNull, reason: 'the caller forgets the sign-in');
        // A refusal that would forget the sign-in in a signed call: not here.
        answers['POST /v1/people/signout'] = (401, {'error': 'revoked'});
        await client.endSession();
        expect(await client.session(), isNotNull);
        // A server that never answers: at most [wait].
        silent = true;
        final watch = Stopwatch()..start();
        await client.endSession(wait: const Duration(milliseconds: 300));
        expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
        expect(seen.length, 3);
        // Signed out already: nothing sent.
        await client.forgetSession();
        await client.endSession();
        expect(seen.length, 3);
      });

      test('delete account: deleted (with the Homes that left People), pending, owner; the device key forgotten only by asking', () async {
        answers['DELETE /v1/people/me'] = (200, {'deleted': true, 'homes': ['0123456789abcdef', 7]});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.deleted, {'0123456789abcdef'}));
        expect(seen.single.$1, 'DELETE /v1/people/me?homes=off');
        expect(seen.single.$2['x-zd-sig'], isNotNull);
        answers['DELETE /v1/people/me'] = (403, {'error': 'pending'});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.pending, <String>{}));
        // A verifier before 3.12 doesn't know ?homes=off.
        answers['DELETE /v1/people/me'] = (409, {'error': 'owner'});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.owner, <String>{}));
        answers['DELETE /v1/people/me'] = (503, {'error': 'down'});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.unreachable, <String>{}));
        // The account already gone (a lost answer): unknown phone, and the hook told.
        final gone = <(String, Set<String>)>[];
        client.onAccountGone = (phone, homes) async => gone.add((phone, homes));
        answers['DELETE /v1/people/me'] = (401, {'error': 'unknown_phone'});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.signedOut, <String>{}));
        expect(gone.single.$1, '00112233aabbccdd');
        expect(gone.single.$2, isEmpty, reason: 'no delete of this phone waited');
        final pub = await client.devicePub();
        expect(pub, _pub);
        await client.forgetDevice();
        expect(await client.session(), isNull);
        expect(await const FlutterSecureStorage().read(key: peopleSeedKey), isNull);
        await expectLater(client.devicePub(), throwsStateError);
        answers['DELETE /v1/people/me'] = (200, {'deleted': true});
        expect(await client.deleteAccount(), _deleteIs(PeopleDelete.signedOut, <String>{}));
        expect(gone, hasLength(1), reason: 'not asked: nothing heard');
      });
    });
  });

  test('numbers masked for display', () {
    expect(peopleMaskNumber('+972501234123'), '+97250****123');
  });

  test('emails: lower-cased and trimmed, the verifier\'s regex, at most 254 characters', () {
    expect(peopleEmail(' Noa@Gmail.COM '), 'noa@gmail.com');
    expect(peopleEmail('noa.levi+gate@mail.example.co.il'), 'noa.levi+gate@mail.example.co.il');
    for (final bad in ['a..b@x.com', '.a@x.com', 'a.@x.com', 'a@x..com', 'a@x', 'a@-x.com', 'noa', '', 'a b@x.com']) {
      expect(peopleEmail(bad), isNull, reason: bad);
    }
    final long = '${'a' * 64}@${List.filled(4, 'b' * 61).join('.')}.com';
    expect(long.length, greaterThan(254));
    expect(peopleEmail(long), isNull);
  });

  test('one regex each with the verifier and the Engine', () {
    String js(String file, String name) =>
        RegExp('const $name = /(.+)/;').firstMatch(File(file).readAsStringSync())!.group(1)!;
    expect(peopleEmailRe.pattern, js('relay/verifier/people.mjs', 'EMAIL_RE'));
    expect(AlertEvent.maskedShape.pattern, js('hub/src/people.js', 'PEOPLE_MASKED_RE'));
  });

  test('emails masked for display, as the verifier masks them', () {
    expect(peopleMaskEmail('noa@gmail.com'), 'n***@g***.com');
    expect(peopleMaskEmail('_x@9mail.co.il'), '****@9***.il');
  });

  test('a session keeps its masked contact; one kept with a number still reads', () {
    const s = PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com');
    expect(PeopleSession.fromJson(jsonDecode(jsonEncode(s.toJson())))!.contact, 'n***@g***.com');
    expect(PeopleSession.fromJson({'phone': 'ph1', 'person': 'p1', 'number': '+97250****567'})!.contact, '+97250****567');
    expect(PeopleSession.fromJson({'phone': 'ph1', 'person': 'p1'})!.contact, isNull);
  });

  test('secrets on this phone only: no iCloud or iTunes backup, no move to a new phone', () {
    expect(peopleSecureStorage.iOptions.toMap()['accessibility'], 'first_unlock_this_device');
    expect(peopleSecureStorage.iOptions.toMap()['synchronizable'], 'false');
    expect(peopleSecureStorage.aOptions.toMap()['encryptedSharedPreferences'], 'true');
    // Android keeps FlutterSecureStorage.xml out of every backup and transfer.
    const exclude = '<exclude domain="sharedpref" path="FlutterSecureStorage.xml" />';
    final backup = File('android/app/src/main/res/xml/backup_rules.xml').readAsStringSync();
    expect(exclude.allMatches(backup), hasLength(1));
    final extraction = File('android/app/src/main/res/xml/data_extraction_rules.xml').readAsStringSync();
    for (final part in ['cloud-backup', 'device-transfer']) {
      final section = RegExp('<$part>(.*?)</$part>', dotAll: true).firstMatch(extraction)!.group(1)!;
      expect(section, contains(exclude), reason: part);
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
  });

  test('the invite filter is on zigdash.app /i/, verified, and none on relay.zigdash.app', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final filters = RegExp('<intent-filter([^>]*)>(.*?)</intent-filter>', dotAll: true).allMatches(manifest);
    final invite = filters.where((f) => f.group(2)!.contains('android:pathPrefix="/i/"')).toList();
    expect(invite, hasLength(1));
    expect(invite.single.group(1), contains('android:autoVerify="true"'));
    expect(invite.single.group(2), contains('<data android:scheme="https" android:host="zigdash.app" android:pathPrefix="/i/" />'));
    expect(manifest, isNot(contains('relay.zigdash.app')));
  });
}

/// A delete's answer: its result and the Homes that left People.
Matcher _deleteIs(PeopleDelete result, Set<String> homes) =>
    isA<(PeopleDelete, Set<String>)>().having((r) => r.$1, 'result', result).having((r) => r.$2, 'homes', homes);
