/// ZigGate people: this phone talking to the verifier as a person
/// (relay/verifier/people.mjs, signin.mjs, svc.mjs). A person signs in with
/// their mobile number; every later request is signed with this phone's
/// Ed25519 device key, made once and kept in secure storage.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../remote/remote_home.dart';
import '../../remote/remote_setup.dart' show relayApi;
import '../gates/gate_phone.dart' show gatePhoneModelKey;

/// The device key's seed (32 bytes, base64) in secure storage.
const peopleSeedKey = 'people_device_seed';
const _sessionKey = 'people_session';

/// The text a request's signature covers, as people.mjs's `signedText`:
/// METHOD, PATH (with its query), TIME, NONCE and the body's sha256 in hex,
/// one per line.
String peopleSignedText(String method, String path, int time, String nonce, List<int> body) =>
    '${method.toUpperCase()}\n$path\n$time\n$nonce\n${hash.sha256.convert(body)}';

/// Base64url without padding, as the verifier reads keys and signatures.
String peopleB64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// [number] as +9725XXXXXXXX, or null when it isn't an Israeli mobile
/// (signin.mjs's `normaliseNumber`): a local 05… is read as that.
String? peopleNumber(String number) {
  final n = number
      .replaceAll(RegExp(r'[\s-]'), '')
      .replaceFirst(RegExp(r'^0(?=5)'), '+972')
      .replaceFirst(RegExp(r'^\+9720(?=5)'), '+972');
  return RegExp(r'^\+9725[0-9]{8}$').hasMatch(n) ? n : null;
}

/// This phone as the verifier knows it after sign-in.
class PeopleSession {
  const PeopleSession({required this.phone, required this.person});
  final String phone;
  final String person;

  Map<String, Object?> toJson() => {'phone': phone, 'person': person};

  static PeopleSession? fromJson(Object? j) {
    if (j is! Map) return null;
    final phone = j['phone'], person = j['person'];
    if (phone is! String || person is! String) return null;
    return PeopleSession(phone: phone, person: person);
  }
}

/// What the verifier shows before sign-in; [version] goes back with the start.
class PeopleNotice {
  const PeopleNotice({required this.text, required this.version});
  final String text;
  final String version;
}

enum PeopleStart { sent, badNumber, tooMany, smsDown, unreachable, refused }

enum PeopleVerify { signedIn, wrongCode, deviceTaken, revoked, unreachable, refused }

/// What a signed call came to.
enum PeopleCall {
  ok,

  /// 409 owned: the Home has an owner.
  owned,

  /// 403: not the Home's owner.
  notOwner,

  /// 401 or 403 pending: this phone waits for approval.
  pending,

  /// 401 for this phone or its session: sign in again.
  signedOut,
  unreachable,
  refused,
}

/// The verifier's people routes, signed with this phone's device key.
class PeopleClient {
  PeopleClient(
    this._storage, {
    HttpClient? http,
    String api = relayApi,
    String Function()? model,
    int Function()? now,
    String Function()? nonce,
  })  : _http = http ?? HttpClient(),
        _api = api,
        _model = model ?? (() => ''),
        _now = now ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
        _nonce = nonce ?? _newNonce;

  final FlutterSecureStorage _storage;
  final HttpClient _http;
  final String _api;
  final String Function() _model;
  final int Function() _now;
  final String Function() _nonce;
  static final _ed = Ed25519();
  static final _random = Random.secure();
  SimpleKeyPair? _pair;

  static String _newNonce() => peopleB64(List<int>.generate(18, (_) => _random.nextInt(256)));

  /// This phone's device key pair: made once, its seed kept in secure storage.
  Future<SimpleKeyPair> _keyPair() async {
    if (_pair != null) return _pair!;
    var seed = await _storage.read(key: peopleSeedKey);
    if (seed == null) {
      seed = base64.encode(List<int>.generate(32, (_) => _random.nextInt(256)));
      await _storage.write(key: peopleSeedKey, value: seed);
    }
    return _pair = await _ed.newKeyPairFromSeed(base64.decode(seed));
  }

  /// This phone's device key (raw 32 bytes, base64url).
  Future<String> devicePub() async => peopleB64((await (await _keyPair()).extractPublicKey()).bytes);

  /// The X-ZD-* headers for one request.
  Future<Map<String, String>> signHeaders(String phone, String method, String path, List<int> body) async {
    final time = _now();
    final nonce = _nonce();
    final text = utf8.encode(peopleSignedText(method, path, time, nonce, body));
    final sig = await _ed.sign(text, keyPair: await _keyPair());
    return {
      'X-ZD-Phone': phone,
      'X-ZD-Time': '$time',
      'X-ZD-Nonce': nonce,
      'X-ZD-Sig': peopleB64(sig.bytes),
    };
  }

  /// This phone's sign-in, or null.
  Future<PeopleSession?> session() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null) return null;
    try {
      return PeopleSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> forgetSession() => _storage.delete(key: _sessionKey);

  Future<(int, Map<String, Object?>?)> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
    PeopleSession? signed,
    RemoteHome? login,
  }) async {
    try {
      final bytes = body == null ? const <int>[] : utf8.encode(jsonEncode(body));
      final req = await _http.openUrl(method, Uri.parse('$_api$path')).timeout(const Duration(seconds: 15));
      req.headers.contentType = ContentType.json;
      if (signed != null) {
        (await signHeaders(signed.phone, method, path, bytes)).forEach(req.headers.set);
      }
      if (login != null) {
        req.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode('${login.username}:${login.password}'))}');
      }
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      Map<String, Object?>? json;
      try {
        final d = jsonDecode(text);
        if (d is Map<String, Object?>) json = d;
      } catch (_) {}
      return (res.statusCode, json);
    } catch (_) {
      return (0, null);
    }
  }

  /// `GET /v1/people/notice`, or null when the verifier can't be reached.
  Future<PeopleNotice?> notice() async {
    final (status, body) = await _call('GET', '/v1/people/notice');
    final text = body?['text'], version = body?['version'];
    if (status != 200 || text is! String || version is! String) return null;
    return PeopleNotice(text: text, version: version);
  }

  /// `POST /v1/people/signin/start`: a code by SMS to [number].
  Future<PeopleStart> startSignIn(String number, PeopleNotice notice) async {
    final n = peopleNumber(number);
    if (n == null) return PeopleStart.badNumber;
    final (status, body) = await _call('POST', '/v1/people/signin/start', body: {
      'number': n,
      'devicePub': await devicePub(),
      'model': _model(),
      'notice': notice.version,
    });
    return switch (status) {
      200 => PeopleStart.sent,
      0 => PeopleStart.unreachable,
      400 when body?['error'] == 'number' => PeopleStart.badNumber,
      429 => PeopleStart.tooMany,
      503 => PeopleStart.smsDown,
      _ => PeopleStart.refused,
    };
  }

  /// `POST /v1/people/signin/verify`: keeps {phone, person} on a right code.
  Future<PeopleVerify> verifySignIn(String number, String code) async {
    final n = peopleNumber(number);
    if (n == null) return PeopleVerify.wrongCode;
    final (status, body) = await _call('POST', '/v1/people/signin/verify', body: {
      'number': n,
      'code': code.trim(),
      'devicePub': await devicePub(),
    });
    if (status == 200) {
      final session = PeopleSession.fromJson(body);
      if (session == null) return PeopleVerify.refused;
      await _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));
      return PeopleVerify.signedIn;
    }
    return switch (status) {
      0 => PeopleVerify.unreachable,
      401 => PeopleVerify.wrongCode,
      409 when body?['error'] == 'device revoked' => PeopleVerify.revoked,
      409 => PeopleVerify.deviceTaken,
      _ => PeopleVerify.refused,
    };
  }

  /// A signed call, with the Home's relay phone login when [login] is
  /// given. A 401 for this phone or its session forgets the sign-in.
  Future<(PeopleCall, Map<String, Object?>?)> signedCall(
    String method,
    String path, {
    Map<String, Object?>? body,
    RemoteHome? login,
  }) async {
    final s = await session();
    if (s == null) return (PeopleCall.signedOut, null);
    final (status, json) = await _call(method, path, body: body, signed: s, login: login);
    final error = json?['error'];
    if (status == 401 && const {'unknown_phone', 'no_session', 'expired', 'revoked'}.contains(error)) {
      await forgetSession();
      return (PeopleCall.signedOut, json);
    }
    return (
      switch (status) {
        200 => PeopleCall.ok,
        0 => PeopleCall.unreachable,
        409 when error == 'owned' => PeopleCall.owned,
        401 || 403 when error == 'pending' => PeopleCall.pending,
        403 => PeopleCall.notOwner,
        _ => PeopleCall.refused,
      },
      json,
    );
  }

  /// `POST /v1/people/owner`: this person becomes [login]'s Home's owner.
  Future<PeopleCall> claimOwner(RemoteHome login) async =>
      (await signedCall('POST', '/v1/people/owner', body: {'home': login.homeId}, login: login)).$1;

  /// `POST /v1/people/service`: a new service key for the Home; its public half.
  Future<(PeopleCall, String?)> newService(RemoteHome login) async {
    final (r, json) = await signedCall('POST', '/v1/people/service', body: {'home': login.homeId}, login: login);
    final pub = json?['servicePub'];
    if (r == PeopleCall.ok && (pub is! String || !peopleKeyPattern.hasMatch(pub))) return (PeopleCall.refused, null);
    return (r, r == PeopleCall.ok ? pub as String : null);
  }

  /// `POST /v1/people/engine`: the Engine's key, as the hub sealed it.
  Future<PeopleCall> registerEngine(RemoteHome login, String enginePub) async =>
      (await signedCall('POST', '/v1/people/engine', body: {'home': login.homeId, 'enginePub': enginePub}, login: login)).$1;

  /// `DELETE /v1/people/service`: People off on the verifier.
  Future<PeopleCall> dropService(RemoteHome login) async =>
      (await signedCall('DELETE', '/v1/people/service', body: {'home': login.homeId}, login: login)).$1;
}

/// A raw Ed25519 public key in base64url (32 bytes).
final peopleKeyPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

final peopleClientProvider = Provider<PeopleClient>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return PeopleClient(
    const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true)),
    model: () => prefs.getString(gatePhoneModelKey) ?? '',
  );
});
