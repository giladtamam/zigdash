import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/people/people_client.dart';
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

    test('the key is made once and kept', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final pub = await PeopleClient(storage).devicePub();
      expect(pub, matches(peopleKeyPattern));
      expect(await PeopleClient(storage).devicePub(), pub);
      final nonce = await PeopleClient(storage).signHeaders('00112233aabbccdd', 'GET', '/', const []);
      expect(nonce['X-ZD-Nonce'], matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
    });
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

    setUpAll(() => HttpOverrides.global = null);

    setUp(() async {
      answers = {};
      seen = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final text = await utf8.decoder.bind(req).join();
        final headers = <String, String>{};
        req.headers.forEach((k, v) => headers[k] = v.join(','));
        seen.add(('${req.method} ${req.uri}', headers, text));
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

    test('sign-in: the notice, the start with its version, the code; the session kept', () async {
      answers['GET /v1/people/notice'] = (200, {'text': 'We keep your number.', 'version': '1'});
      answers['POST /v1/people/signin/start'] = (200, {'ok': true});
      answers['POST /v1/people/signin/verify'] = (200, {'phone': '00112233aabbccdd', 'person': 'p1', 'pending': false});
      final notice = await client.notice();
      expect(notice!.text, 'We keep your number.');
      expect(await client.startSignIn('050-1234567', notice), PeopleStart.sent);
      expect(jsonDecode(seen[1].$3), {'number': '+972501234567', 'devicePub': _pub, 'model': 'Pixel 9', 'notice': '1'});
      expect(await client.verifySignIn('0501234567', ' 123456 '), PeopleVerify.signedIn);
      expect(jsonDecode(seen[2].$3), {'number': '+972501234567', 'code': '123456', 'devicePub': _pub});
      final s = await client.session();
      expect((s!.phone, s.person), ('00112233aabbccdd', 'p1'));
      // The number kept with it, masked: shown before the owner claim.
      expect(s.number, '+97250****567');
      expect(await const FlutterSecureStorage().read(key: 'people_session'), isNot(contains('1234567')));
    });

    test('sign-in refusals', () async {
      const notice = PeopleNotice(text: '', version: '1');
      expect(await client.startSignIn('12345', notice), PeopleStart.badNumber);
      expect(seen, isEmpty);
      answers['POST /v1/people/signin/start'] = (429, {'error': 'too many', 'retry_after': 60});
      expect(await client.startSignIn('0501234567', notice), PeopleStart.tooMany);
      answers['POST /v1/people/signin/start'] = (503, {'error': 'sms busy'});
      expect(await client.startSignIn('0501234567', notice), PeopleStart.smsDown);
      answers['POST /v1/people/signin/verify'] = (401, {'error': 'code'});
      expect(await client.verifySignIn('0501234567', '000000'), PeopleVerify.wrongCode);
      answers['POST /v1/people/signin/verify'] = (409, {'error': 'device in use'});
      expect(await client.verifySignIn('0501234567', '000000'), PeopleVerify.deviceTaken);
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

    test('after remote off: the retry drops the keys, then removes the relay login it was sent with', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      expect(await client.dropServiceFor('c1', _login, leave: true), PeopleCall.unreachable); // 500
      answers['DELETE /v1/people/service'] = (200, {'deleted': true});
      // Dropped; the relay not reached: only the removal is sent next time.
      await client.finishDrops();
      expect(await client.dropWaiting('c1'), isFalse);
      answers['DELETE /v1/homes/${_login.homeId}/phones/${_login.username}'] = (200, {'ok': true});
      await client.finishDrops();
      await client.finishDrops();
      expect(seen.map((s) => s.$1), [
        'DELETE /v1/people/service',
        'DELETE /v1/people/service',
        'DELETE /v1/homes/${_login.homeId}/phones/${_login.username}',
        'DELETE /v1/homes/${_login.homeId}/phones/${_login.username}',
      ]);
      expect(seen.last.$2['authorization'], 'Basic ${base64.encode(utf8.encode('phone-0123-01:pw'))}');
    });

    test('People on again after remote off: the keys stay, the old relay login still goes', () async {
      FlutterSecureStorage.setMockInitialValues({
        peopleSeedKey: _seed,
        'people_session': jsonEncode({'phone': '00112233aabbccdd', 'person': 'p1'}),
      });
      expect(await client.dropServiceFor('c1', _login, leave: true), PeopleCall.unreachable);
      await client.forgetDrop('c1');
      expect(await client.dropWaiting('c1'), isFalse);
      answers['DELETE /v1/homes/${_login.homeId}/phones/${_login.username}'] = (200, {'ok': true});
      await client.finishDrops();
      expect(seen.map((s) => s.$1), [
        'DELETE /v1/people/service',
        'DELETE /v1/homes/${_login.homeId}/phones/${_login.username}',
      ]);
      await client.finishDrops();
      expect(seen, hasLength(2));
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
  });

  test('numbers masked for display', () {
    expect(peopleMaskNumber('+972501234123'), '+97250****123');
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
}
