/// ZigGate people: this phone talking to the verifier as a person
/// (relay/verifier/people.mjs, signin.mjs, svc.mjs). A person signs in with
/// a code sent to their contact (an email address; a mobile number while the
/// verifier has SMS on); every later request is signed with this phone's
/// Ed25519 device key, made once and kept in secure storage.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../alerts/alert_event.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../remote/relay_wire.dart';
import '../../remote/remote_home.dart';
import '../../remote/remote_setup.dart' show relayApi;
import '../gates/gate_phone.dart' show gatePhoneModelKey;
import 'people_homes.dart' show PeopleHome;

/// The device key's seed (32 bytes, base64) in secure storage.
const peopleSeedKey = 'people_device_seed';

/// The seeds of everyone who signed in on this phone, as JSON: each by its
/// contact's salted hash, `salt`, and `old`, a seed from before this map
/// whose person isn't known yet.
const peopleSeedsKey = 'people_device_seeds';
const _sessionKey = 'people_session';

/// {phone, homes}: this phone asked to delete the account and its answer
/// may be lost; [homes] the Homes it owned, to hear People is off.
const peoplePendingOffKey = 'people.pendingOff';

/// A People off the verifier hasn't heard yet, by connection id: the
/// Home's relay login, to send it again.
const _dropPrefix = 'people_drop::';

/// Where People keeps its secrets: this phone only, never in a backup or
/// a move to a new phone (iOS: this-device-only keychain items; Android:
/// FlutterSecureStorage.xml is excluded in backup_rules.xml and
/// data_extraction_rules.xml).
const peopleSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
);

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

/// [number] (+9725XXXXXXXX) as shown: +97250****123.
String peopleMaskNumber(String number) =>
    number.length < 10 ? number : '${number.substring(0, 6)}****${number.substring(number.length - 3)}';

/// An email address as the verifier takes it (people.mjs's EMAIL_RE): checked
/// after lower-casing and trimming, at most 254 characters.
final peopleEmailRe = RegExp(
    r'^(?!\.)(?!.*\.\.)[a-z0-9._%+-]{1,64}(?<!\.)@[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$');

/// [email] lower-cased and trimmed, or null when it isn't an address.
String? peopleEmail(String email) {
  final e = email.trim().toLowerCase();
  return e.length <= 254 && peopleEmailRe.hasMatch(e) ? e : null;
}

/// [email] (as [peopleEmail] gives it) as shown, as people.mjs's
/// maskContact: noa@gmail.com is n***@g***.com.
String peopleMaskEmail(String email) {
  final at = email.lastIndexOf('@');
  final local = email.substring(0, at), domain = email.substring(at + 1);
  String first(String s) => RegExp(r'^[a-z0-9]').hasMatch(s) ? s[0] : '*';
  return '${first(local)}***@${first(domain)}***.${domain.split('.').last}';
}

/// This phone as the verifier knows it after sign-in.
class PeopleSession {
  const PeopleSession({required this.phone, required this.person, this.contact});
  final String phone;
  final String person;

  /// The contact signed in with, masked: an email address
  /// ([peopleMaskEmail]) or a number ([peopleMaskNumber]).
  final String? contact;

  Map<String, Object?> toJson() => {'phone': phone, 'person': person, 'contact': ?contact};

  static PeopleSession? fromJson(Object? j) {
    if (j is! Map) return null;
    // 'number': a session kept before email sign-in.
    final phone = j['phone'], person = j['person'], contact = j['contact'] ?? j['number'];
    if (phone is! String || person is! String) return null;
    return PeopleSession(phone: phone, person: person, contact: contact is String ? contact : null);
  }
}

/// What the verifier shows before sign-in; [version] goes back with the start.
class PeopleNotice {
  const PeopleNotice({required this.text, required this.version});
  final String text;
  final String version;
}

/// The verifier's 409 for a turn-on on a Home People isn't offered for.
const peopleNotOfferedError = 'people_not_offered';

enum PeopleStart {
  sent,
  badEmail,
  badNumber,
  tooMany,
  sendDown,
  unreachable,
  refused,

  /// 409 people_not_offered: People isn't offered for the Home whose login
  /// came with the sign-in (docs/design/people-prepared-hubs.md).
  notOffered,
}

enum PeopleVerify { signedIn, wrongCode, deviceTaken, revoked, unreachable, refused }

/// [PeopleClient.cancelMove]'s outcome.
enum PeopleMoveCancel { cancelled, nothing, notPhone, unreachable, refused }

/// What a signed call came to.
enum PeopleCall {
  ok,

  /// 409 owned: the Home has an owner.
  owned,

  /// 409 people_not_offered: People isn't offered for the Home.
  notOffered,

  /// 403: not the Home's owner.
  notOwner,

  /// 401 or 403 pending: this phone waits for approval.
  pending,

  /// 401 for this phone or its session: sign in again.
  signedOut,

  /// 410: an invite that no longer works.
  gone,

  /// 429: too many asks; wait a moment.
  tooMany,
  unreachable,
  refused,
}

/// What a person's press came to (press.mjs): the Engine's answer, the
/// verifier's, or none ([unreachable]: send again with the same id).
enum PeoplePress {
  ok,
  busy,
  mayBeOpen,
  late,
  limit,
  notPeople,
  refused,

  /// The press may have gone out unconfirmed: "Couldn't confirm, check the gate".
  notPressed,
  offline,

  /// `why: plan_ended`: the Home's plan has ended; only its owner can
  /// bring it back.
  planEnded,

  /// 429: one press per 3 s, 30 an hour.
  tooMany,

  /// This phone waits for the owner's approval.
  pending,
  unreachable,
}

/// What accepting an invite came to.
enum PeopleAccept { accepted, gone, signedOut, unreachable, refused }

/// What an invite came to (`POST /v1/people/invites`).
enum PeopleInvited {
  sent,

  /// 400 name.
  badName,

  /// 400 email, or not an address before asking.
  badEmail,

  /// 400 number, or not an Israeli mobile before asking (SMS invites).
  badNumber,

  /// 409 member: already in the Home.
  member,

  /// 429 daily: the Home's (or the owner's) invites for today are used up.
  tooMany,

  /// Another 429 with a short wait (a minute at most; too many asks from
  /// this phone): wait a moment.
  wait,

  /// Another 429 with a long wait (the contact's or this address's invite
  /// limits, up to a day): try again later.
  later,

  /// 503: the invite can't be sent now (email or SMS off, busy or failed).
  sendDown,

  /// 402 `plan_ended`: the Home's plan has ended; no new invites.
  planEnded,
  unreachable,
  refused,
}

/// What deleting this person's account came to (`DELETE /v1/people/me`).
enum PeopleDelete {
  deleted,

  /// 403 pending: this phone isn't approved in every Home of theirs.
  pending,

  /// 409 owner: they own a Home and the call didn't say their People may
  /// turn off (a verifier or app before 3.12).
  owner,
  signedOut,
  unreachable,
  refused,
}

/// A phone of a person in a Home, as its owner sees it (invites.mjs).
class PeopleMemberPhone {
  const PeopleMemberPhone({required this.phone, this.model, this.signedInAt, required this.approved});
  final String phone;
  final String? model;
  final DateTime? signedInAt;

  /// False: waits for the owner's approval for the Home.
  final bool approved;

  /// Control, zero-width and bidi characters: never shown in a model.
  static final _hidden = RegExp(r'[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]', unicode: true);

  /// What the phone said it is, as the verifier cleans it (cleanModel,
  /// people.mjs): plain text, at most 40 characters; null when none.
  static String? cleanModel(Object? model) {
    if (model is! String) return null;
    final clean = model.replaceAll(_hidden, '').trim().runes.take(40);
    final text = String.fromCharCodes(clean).trim();
    return text.isEmpty ? null : text;
  }

  static PeopleMemberPhone? fromJson(Object? j) {
    if (j is! Map) return null;
    final phone = j['phone'], at = j['signedInAt'];
    if (phone is! String) return null;
    return PeopleMemberPhone(
      phone: phone,
      model: cleanModel(j['model']),
      signedInAt: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      approved: j['approved'] == true,
    );
  }
}

/// A person in a Home: the owner's name for them, their role, their phones.
class PeopleMember {
  const PeopleMember({required this.person, this.name, this.role = 'member', this.phones = const []});
  final String person;
  final String? name;
  final String role;
  final List<PeopleMemberPhone> phones;

  bool get owner => role == 'owner';

  static PeopleMember? fromJson(Object? j) {
    if (j is! Map) return null;
    final person = j['person'], name = j['name'], role = j['role'], phones = j['phones'];
    if (person is! String) return null;
    return PeopleMember(
      person: person,
      name: name is String && name.isNotEmpty ? name : null,
      role: role is String ? role : 'member',
      phones: [
        if (phones is List)
          for (final p in phones)
            if (PeopleMemberPhone.fromJson(p) case final phone?) phone,
      ],
    );
  }
}

/// An open invite to a Home: the name given, the contact masked.
class PeopleInvite {
  const PeopleInvite({required this.id, required this.name, this.contact, required this.expires});
  final String id;
  final String name;

  /// The email address (n***@g***.com) or number (+97250*****67) it went
  /// to; null when not in a masked shape ([AlertEvent.maskedShape]), so
  /// never a whole address.
  final String? contact;
  final DateTime expires;

  static PeopleInvite? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'], contact = j['contact_masked'], expires = j['expires'];
    if (id is! String || name is! String || expires is! int) return null;
    return PeopleInvite(
      id: id,
      name: name,
      contact: contact is String && AlertEvent.maskedShape.hasMatch(contact) ? contact : null,
      expires: DateTime.fromMillisecondsSinceEpoch(expires),
    );
  }
}

/// A one-time link to a gate, as its owner sees it (links.mjs).
/// A link's id as the verifier makes it, and the only URL shown and shared
/// (the verifier's link page, relay/verifier/links.mjs's LINK_BASE + token).
final _linkIdRe = RegExp(r'^[0-9a-f]{16}$');
final _linkUrlRe = RegExp(r'^https://relay\.zigdash\.app/l/[A-Za-z0-9_-]{22}$');

class PeopleLink {
  const PeopleLink({
    required this.id,
    required this.gate,
    required this.label,
    required this.expires,
    required this.pressesLeft,
    this.revoked = false,
  });
  final String id;

  /// The gate's key on the hub.
  final String gate;
  final String label;
  final DateTime expires;
  final int pressesLeft;
  final bool revoked;

  /// Revoked, expired or used up at [now]: it no longer opens anything.
  bool endedAt(DateTime now) => revoked || pressesLeft <= 0 || !expires.isAfter(now);

  static PeopleLink? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], gate = j['gate'], label = j['label'], expires = j['expires'], left = j['pressesLeft'];
    if (id is! String || gate is! String || label is! String || expires is! int || left is! int) return null;
    // The id goes into a DELETE path: the verifier's own shape only.
    if (!_linkIdRe.hasMatch(id)) return null;
    return PeopleLink(
      id: id,
      gate: gate,
      label: label,
      expires: DateTime.fromMillisecondsSinceEpoch(expires),
      pressesLeft: left,
      revoked: j['revoked'] == true,
    );
  }
}

/// What making a link came to (`POST /v1/people/links`).
enum PeopleLinkMade {
  made,

  /// 400 label: 1 to 30 letters, digits and spaces.
  badLabel,

  /// 403 not a gate for people.
  notPeopleGate,

  /// 503 offline: the hub can't be heard.
  offline,

  /// 402 `plan_ended`: the Home's plan has ended; no new links.
  planEnded,

  /// 409 too many: the Home has 20 live links.
  tooManyLive,

  /// 429 too many: too many links made and revoked this hour.
  tooMany,

  /// 429 too_many: too many asks from this phone; wait a moment.
  wait,
  signedOut,
  unreachable,
  refused,
}

/// A label the verifier takes for a link: 1 to 30 letters, digits and spaces.
final peopleLinkLabel = RegExp(r'^[\p{L}\p{N} ]{1,30}$', unicode: true);

/// The verifier's people routes, signed with this phone's device key.
class PeopleClient {
  PeopleClient(
    this._storage, {
    HttpClient? http,
    String api = relayApi,
    String Function()? model,
    int Function()? now,
    String Function()? nonce,
    Duration timeout = const Duration(seconds: 15),
  })  : _http = http ?? HttpClient(),
        _timeout = timeout,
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

  /// For each of connecting, the answer's headers and its body.
  final Duration _timeout;
  static final _ed = Ed25519();
  static final _random = Random.secure();
  (String, SimpleKeyPair)? _pair;

  static String _newNonce() => peopleB64(List<int>.generate(18, (_) => _random.nextInt(256)));

  /// The signed-in person's device key pair on this phone, its seed in
  /// secure storage. Cached with its seed: a sign-in may have changed it.
  Future<SimpleKeyPair> _keyPair() async {
    final seed = await _storage.read(key: peopleSeedKey);
    // Only a sign-in makes one: a late call after the account went signs nothing.
    if (seed == null) throw StateError('no device key');
    if (_pair case (final of, final pair) when of == seed) return pair;
    final pair = await _ed.newKeyPairFromSeed(base64.decode(seed));
    _pair = (seed, pair);
    return pair;
  }

  static String _newSeed() => base64.encode(List<int>.generate(32, (_) => _random.nextInt(256)));

  /// The public key of [seed], base64url.
  static Future<String> _pubOf(String seed) async =>
      peopleB64((await (await _ed.newKeyPairFromSeed(base64.decode(seed))).extractPublicKey()).bytes);

  static const _salt = 'salt';
  static const _old = 'old';

  /// [peopleSeedsKey]. A failed read throws: a map built on it would lose
  /// everyone's keys when written.
  Future<Map<String, String>> _seeds() async {
    final raw = await _storage.read(key: peopleSeedsKey);
    var seeds = <String, String>{};
    try {
      if (raw != null) seeds = Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {}
    seeds[_salt] ??= _newSeed();
    final now = await _storage.read(key: peopleSeedKey);
    if (now != null && !seeds.containsValue(now)) seeds[_old] = now;
    return seeds;
  }

  Future<void> _writeSeeds(Map<String, String> seeds) => _storage.write(key: peopleSeedsKey, value: jsonEncode(seeds));

  static String _idOf(Map<String, String> seeds, (String, String) c) =>
      '${hash.sha256.convert(utf8.encode('${seeds[_salt]}:${c.$1}:${c.$2}'))}';

  /// A new key for a contact a code was asked for, until the code is typed:
  /// a mistyped address leaves nothing behind.
  ((String, String), String)? _asked;

  /// The seed [c] signs in with: theirs on this phone, else the old one, else
  /// a new one. The verifier ties a key to one person for good, and keeps it
  /// approved, or revoked, when they come back.
  String _seedOf(Map<String, String> seeds, (String, String) c) {
    final kept = seeds[_idOf(seeds, c)] ?? seeds[_old];
    if (kept != null) return kept;
    if (_asked case (final of, final seed) when of == c) return seed;
    final seed = _newSeed();
    _asked = (c, seed);
    return seed;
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

  /// Whether this phone keeps its People device key: only a sign-in
  /// writes it, only [forgetDevice] removes it (people-polish.md, D1 (a)).
  Future<bool> hasDeviceKey() async => await _storage.read(key: peopleSeedKey) != null;

  /// The sign-in gone from this phone, and with it any off waiting for a
  /// delete's lost answer (only a sign-in can find out the account went).
  Future<void> forgetSession() async {
    await _storage.delete(key: _sessionKey);
    await clearPendingOff();
  }

  /// Ends this phone's session on the verifier (POST /v1/people/signout),
  /// best effort: waits at most [wait], and no answer or any answer
  /// changes nothing here. The caller forgets the sign-in after it.
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async {
    final s = await session();
    if (s == null) return;
    try {
      await _call('POST', '/v1/people/signout', signed: s).timeout(wait);
    } catch (_) {}
  }

  /// The sign-in and the device key, gone from this phone (an account
  /// deleted): a later sign-in is a new phone. Waiting People offs stay:
  /// they are the Home's, not the person's. So do the keys of others who
  /// signed in here.
  Future<void> forgetDevice() async {
    await forgetSession();
    try {
      final now = await _storage.read(key: peopleSeedKey);
      final seeds = await _seeds()
        ..removeWhere((_, seed) => seed == now);
      if (seeds.length == 1) {
        await _storage.delete(key: peopleSeedsKey); // the salt alone
      } else {
        await _writeSeeds(seeds);
      }
    } catch (_) {} // the verifier knows the key no more: the rest still goes
    await _storage.delete(key: peopleSeedKey);
    _pair = null;
    _asked = null;
  }

  Future<(int, Map<String, Object?>?)> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
    PeopleSession? signed,
    RemoteHome? login,
  }) async {
    try {
      final bytes = body == null ? const <int>[] : utf8.encode(jsonEncode(body));
      final req = await _http.openUrl(method, Uri.parse('$_api$path')).timeout(_timeout);
      req.headers.contentType = ContentType.json;
      if (signed != null) {
        (await signHeaders(signed.phone, method, path, bytes)).forEach(req.headers.set);
      }
      if (login != null) {
        req.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode('${login.username}:${login.password}'))}');
      }
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(_timeout);
      // A body that never ends counts as no answer.
      final text = await res.transform(utf8.decoder).join().timeout(_timeout);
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

  /// `GET /v1/people/notice` in [lang] (he; English otherwise), or null when
  /// the verifier can't be reached.
  Future<PeopleNotice?> notice({String? lang}) async {
    final (status, body) = await _call('GET', lang == null ? '/v1/people/notice' : '/v1/people/notice?lang=${Uri.encodeQueryComponent(lang)}');
    final text = body?['text'], version = body?['version'];
    if (status != 200 || text is! String || version is! String) return null;
    return PeopleNotice(text: text, version: version);
  }

  /// The contact body field for [text]: {email} by default, {number} with
  /// [byNumber] (SMS sign-in, off on the verifier for now); null when
  /// [text] isn't one.
  static (String, String)? _contact(String text, bool byNumber) {
    final value = byNumber ? peopleNumber(text) : peopleEmail(text);
    return value == null ? null : (byNumber ? 'number' : 'email', value);
  }

  /// `POST /v1/people/signin/start`: a code sent to [contact], an email
  /// address (or a number with [byNumber]). [lang] (he or en) is the code
  /// email's language. [login]: the Home's relay phone login, for an owner
  /// turning People on (the verifier sends codes only to contacts it
  /// expects: a person's, an invite's, or with a Home's login).
  Future<PeopleStart> startSignIn(String contact, PeopleNotice notice,
      {String lang = 'en', bool byNumber = false, RemoteHome? login}) async {
    final c = _contact(contact, byNumber);
    if (c == null) return byNumber ? PeopleStart.badNumber : PeopleStart.badEmail;
    final String pub;
    try {
      pub = await _pubOf(_seedOf(await _seeds(), c));
    } catch (_) {
      return PeopleStart.refused; // secure storage didn't answer
    }
    final (status, body) = await _call('POST', '/v1/people/signin/start', body: {
      c.$1: c.$2,
      'devicePub': pub,
      'model': _model(),
      'notice': notice.version,
      'lang': lang == 'he' ? 'he' : 'en',
      if (login != null) 'home': login.homeId,
    }, login: login);
    return switch (status) {
      200 => PeopleStart.sent,
      0 => PeopleStart.unreachable,
      400 when body?['error'] == 'email' => PeopleStart.badEmail,
      400 when body?['error'] == 'number' => PeopleStart.badNumber,
      409 when body?['error'] == peopleNotOfferedError => PeopleStart.notOffered,
      429 => PeopleStart.tooMany,
      // 503 email is off | email busy | email failed (or sms …).
      503 => PeopleStart.sendDown,
      _ => PeopleStart.refused,
    };
  }

  /// `POST /v1/people/signin/verify`: keeps {phone, person} on a right
  /// code, with [contact] masked.
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    final c = _contact(contact, byNumber);
    if (c == null) return PeopleVerify.refused;
    final Map<String, String> seeds;
    final String seed, pub;
    try {
      seeds = await _seeds();
      seed = _seedOf(seeds, c);
      pub = await _pubOf(seed);
      // Kept before it is sent: the answer may be lost, and the key is theirs by then.
      if (seed != seeds[_old]) seeds[_idOf(seeds, c)] = seed;
      await _writeSeeds(seeds);
    } catch (_) {
      return PeopleVerify.refused; // secure storage didn't answer
    }
    final (status, body) = await _call('POST', '/v1/people/signin/verify', body: {
      c.$1: c.$2,
      'code': code.trim(),
      'devicePub': pub,
    });
    if (status == 409 && body?['error'] == 'device in use') {
      // An old key, someone else's: the next code is for a key of their own.
      try {
        await _writeSeeds({...seeds, _idOf(seeds, c): _newSeed()});
      } catch (_) {}
    }
    if (status == 200) {
      final got = PeopleSession.fromJson(body);
      if (got == null) return PeopleVerify.refused;
      final masked = byNumber ? peopleMaskNumber(c.$2) : peopleMaskEmail(c.$2);
      final session = PeopleSession(phone: got.phone, person: got.person, contact: masked);
      // A new sign-in: nothing a former one left waits any more.
      await clearPendingOff();
      if (seeds[_old] == seed) {
        await _writeSeeds({...seeds, _idOf(seeds, c): seed}..remove(_old));
      }
      await _storage.write(key: peopleSeedKey, value: seed);
      _asked = null;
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

  /// Run when a signed call hears 401 unknown_phone (the verifier knows
  /// [phone] no more: the account is gone), before the sign-in is
  /// forgotten: [homes] the Homes a delete from this phone left waiting for
  /// People off (its answer lost), else none. PeopleAccount wires it.
  Future<void> Function(String phone, Set<String> homes)? onAccountGone;

  Future<void> _gone = Future<void>.value();

  /// [phone] is unknown to the verifier: its waiting offs taken (once, so
  /// two calls hearing it at once send them once); while it is still this
  /// phone's sign-in, [onAccountGone] run, then the sign-in forgotten. A
  /// late answer for a phone signed out since touches nothing of the new
  /// sign-in. One at a time.
  Future<void> heardGone(String phone) {
    final run = _gone.then((_) async {
      final pending = await readPendingOff();
      final homes = pending != null && pending.$1 == phone ? pending.$2 : const <String>{};
      await _clearPendingOffOf(phone);
      if ((await session())?.phone != phone) return;
      try {
        await onAccountGone?.call(phone, homes);
      } catch (_) {}
      // A sign-in made meanwhile (while the hubs were told) stays.
      if ((await session())?.phone == phone) await forgetSession();
    });
    _gone = run.catchError((Object _) {});
    return run;
  }

  /// Bumped by [keepPendingOff]: an answer to a call sent before it says
  /// nothing about the delete after it.
  int _pendingGen = 0;

  /// A signed call, with the Home's relay phone login when [login] is
  /// given. A 401 for this phone or its session forgets the sign-in (and
  /// any off waiting for a delete's lost answer: only unknown_phone says
  /// the account went); an answer that shows the phone is still known (a
  /// 200, or 401 signature, pending or replay) says no delete happened, so
  /// nothing waits. Only for the phone the call was made as, and only if
  /// no delete was asked since it was sent.
  Future<(PeopleCall, Map<String, Object?>?)> signedCall(
    String method,
    String path, {
    Map<String, Object?>? body,
    RemoteHome? login,
  }) async {
    final s = await session();
    if (s == null) return (PeopleCall.signedOut, null);
    final gen = _pendingGen;
    final (status, json) = await _call(method, path, body: body, signed: s, login: login);
    final error = json?['error'];
    if (status == 401 && error == 'unknown_phone') {
      await heardGone(s.phone);
      return (PeopleCall.signedOut, json);
    }
    if (status == 401 && const {'no_session', 'expired', 'revoked'}.contains(error)) {
      // A late answer for a phone signed out since: the new sign-in stays.
      if ((await session())?.phone == s.phone) await forgetSession();
      return (PeopleCall.signedOut, json);
    }
    // A delete's own 200 is the one answer that keeps them: PeopleAccount sends them.
    final known = (status == 200 && !(method == 'DELETE' && path.startsWith('/v1/people/me'))) ||
        (status == 401 && const {'signature', 'pending', 'replay'}.contains(error));
    if (known && gen == _pendingGen) await _clearPendingOffOf(s.phone);
    return (
      switch (status) {
        200 => PeopleCall.ok,
        // No answer, or the server down for now: worth trying again (not
        // a server set up without People).
        0 => PeopleCall.unreachable,
        >= 500 when error != 'people key missing' => PeopleCall.unreachable,
        409 when error == 'owned' => PeopleCall.owned,
        409 when error == peopleNotOfferedError => PeopleCall.notOffered,
        401 || 403 when error == 'pending' => PeopleCall.pending,
        403 => PeopleCall.notOwner,
        410 => PeopleCall.gone,
        429 => PeopleCall.tooMany,
        _ => PeopleCall.refused,
      },
      json,
    );
  }

  /// Before a delete: the owned [homes] kept for this phone's sign-in, so
  /// a lost answer still turns their People off (none: nothing kept).
  Future<void> keepPendingOff(Set<String> homes) async {
    _pendingGen++;
    final s = await session();
    if (s == null || homes.isEmpty) return clearPendingOff();
    await _storage.write(key: peoplePendingOffKey, value: jsonEncode({'phone': s.phone, 'homes': homes.toList()}));
  }

  /// The phone that asked to delete and its owned Homes, while its answer may be lost.
  Future<(String, Set<String>)?> readPendingOff() async {
    try {
      final j = jsonDecode(await _storage.read(key: peoplePendingOffKey) ?? 'null');
      final phone = j is Map ? j['phone'] : null, homes = j is Map ? j['homes'] : null;
      if (phone is! String || homes is! List) return null;
      return (phone, {for (final h in homes) if (h is String) h});
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingOff() => _storage.delete(key: peoplePendingOffKey);

  Future<void> _clearPendingOffOf(String phone) async {
    if ((await readPendingOff())?.$1 == phone) await clearPendingOff();
  }

  /// `POST /v1/people/invites/accept`: this person joins the invite's
  /// Home, given back. Every 410 (wrong number, expired, used, revoked) is
  /// [PeopleAccept.gone].
  Future<(PeopleAccept, String?)> acceptInvite(String token) async {
    final (r, json) = await signedCall('POST', '/v1/people/invites/accept', body: {'token': token});
    final home = json?['home'];
    return switch (r) {
      PeopleCall.ok when home is String => (PeopleAccept.accepted, home),
      PeopleCall.gone => (PeopleAccept.gone, null),
      PeopleCall.signedOut => (PeopleAccept.signedOut, null),
      PeopleCall.unreachable => (PeopleAccept.unreachable, null),
      _ => (PeopleAccept.refused, null),
    };
  }

  /// `GET /v1/people/home`: the Homes this person may open gates in. A
  /// phone approved for none hears only how many wait (`pending`).
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    final (r, json) = await signedCall('GET', '/v1/people/home');
    if (r != PeopleCall.ok) return (r, const <PeopleHome>[], 0);
    final list = json?['homes'];
    final pending = json?['pending'];
    return (
      r,
      [
        if (list is List)
          for (final h in list)
            if (PeopleHome.fromJson(h) case final home?) home,
      ],
      pending is int ? pending : 0,
    );
  }

  /// `POST /v1/people/invites`: one email with an invite link to
  /// [contact] (or an SMS to a number, a local 05… being fine, with
  /// [byNumber]), for [name] in [home].
  Future<PeopleInvited> invite(String home, String name, String contact, {bool byNumber = false}) async {
    final c = _contact(contact, byNumber);
    if (c == null) return byNumber ? PeopleInvited.badNumber : PeopleInvited.badEmail;
    final (r, json) = await signedCall('POST', '/v1/people/invites', body: {'home': home, 'name': name, c.$1: c.$2});
    final error = json?['error'];
    return switch (r) {
      PeopleCall.ok => PeopleInvited.sent,
      PeopleCall.tooMany when error == 'daily' => PeopleInvited.tooMany,
      PeopleCall.tooMany when (json?['retry_after'] is num ? json!['retry_after'] as num : 0) > 60 => PeopleInvited.later,
      PeopleCall.tooMany => PeopleInvited.wait,
      // 503 email is off | email busy | email failed (or sms …).
      PeopleCall.unreachable when error is String && (error.startsWith('email') || error.startsWith('sms')) =>
        PeopleInvited.sendDown,
      PeopleCall.unreachable => PeopleInvited.unreachable,
      PeopleCall.refused when error == RelayError.planEnded => PeopleInvited.planEnded,
      PeopleCall.refused when error == 'name' => PeopleInvited.badName,
      PeopleCall.refused when error == 'email' => PeopleInvited.badEmail,
      PeopleCall.refused when error == 'number' => PeopleInvited.badNumber,
      PeopleCall.refused when error == 'member' => PeopleInvited.member,
      _ => PeopleInvited.refused,
    };
  }

  /// `PUT /v1/people/homes/<home>/name`: the owner names [home] (1 to 40
  /// characters once the verifier strips control, zero-width and bidi ones).
  Future<PeopleCall> setHomeName(String home, String name) async =>
      (await signedCall('PUT', '/v1/people/homes/$home/name', body: {'name': name})).$1;

  /// `GET /v1/people/members`: the people in [home] and their phones (the
  /// owner's).
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async {
    final path = Uri(path: '/v1/people/members', queryParameters: {'home': home}).toString();
    final (r, json) = await signedCall('GET', path);
    final list = json?['members'];
    return (
      r,
      [
        if (r == PeopleCall.ok && list is List)
          for (final m in list)
            if (PeopleMember.fromJson(m) case final member?) member,
      ],
    );
  }

  /// `GET /v1/people/invites`: [home]'s open invites (the owner's).
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async {
    final path = Uri(path: '/v1/people/invites', queryParameters: {'home': home}).toString();
    final (r, json) = await signedCall('GET', path);
    final list = json?['invites'];
    return (
      r,
      [
        if (r == PeopleCall.ok && list is List)
          for (final i in list)
            if (PeopleInvite.fromJson(i) case final invite?) invite,
      ],
    );
  }

  /// `PATCH /v1/people/members`: the owner's name for [person] in [home].
  Future<PeopleCall> renameMember(String home, String person, String name) async =>
      (await signedCall('PATCH', '/v1/people/members', body: {'home': home, 'person': person, 'name': name})).$1;

  /// `DELETE /v1/people/members`: [person] out of [home] (never its owner).
  Future<PeopleCall> removeMember(String home, String person) async =>
      (await signedCall('DELETE', '/v1/people/members', body: {'home': home, 'person': person})).$1;

  /// `DELETE /v1/people/invites/<id>`: an open invite no longer works.
  Future<PeopleCall> cancelInvite(String id) async => (await signedCall('DELETE', '/v1/people/invites/$id')).$1;

  /// `POST /v1/people/phones/<id>/approve|reject`: a waiting [phone] let into
  /// [home], or kept out of it.
  Future<PeopleCall> decidePhone(String home, String phone, {required bool approve}) async =>
      (await signedCall('POST', '/v1/people/phones/$phone/${approve ? 'approve' : 'reject'}', body: {'home': home})).$1;

  /// `GET /v1/people/links`: [home]'s links, newest first: the live ones and
  /// those ended in the last 30 days (the owner's).
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async {
    final path = Uri(path: '/v1/people/links', queryParameters: {'home': home}).toString();
    final (r, json) = await signedCall('GET', path);
    final list = json?['links'];
    return (
      r,
      [
        if (r == PeopleCall.ok && list is List)
          for (final l in list)
            if (PeopleLink.fromJson(l) case final link?) link,
      ],
    );
  }

  /// `POST /v1/people/links`: a link to [gate] of [home] for [days] (1 to 7)
  /// and [presses] (1 to 10); its URL when made.
  Future<(PeopleLinkMade, String?)> makeLink(
    String home, {
    required String gate,
    required String label,
    required int days,
    required int presses,
  }) async {
    final (r, json) = await signedCall('POST', '/v1/people/links',
        body: {'home': home, 'gate': gate, 'label': label, 'days': days, 'presses': presses});
    final error = json?['error'];
    final url = json?['url'];
    return switch (r) {
      PeopleCall.ok when url is String && _linkUrlRe.hasMatch(url) => (PeopleLinkMade.made, url),
      PeopleCall.notOwner when error == 'not a gate for people' => (PeopleLinkMade.notPeopleGate, null),
      PeopleCall.unreachable when error == 'offline' => (PeopleLinkMade.offline, null),
      PeopleCall.refused when error == RelayError.planEnded => (PeopleLinkMade.planEnded, null),
      PeopleCall.unreachable => (PeopleLinkMade.unreachable, null),
      PeopleCall.refused when error == 'too many' => (PeopleLinkMade.tooManyLive, null),
      PeopleCall.refused when error == 'label' => (PeopleLinkMade.badLabel, null),
      PeopleCall.tooMany when error == 'too many' => (PeopleLinkMade.tooMany, null),
      PeopleCall.tooMany => (PeopleLinkMade.wait, null),
      PeopleCall.signedOut => (PeopleLinkMade.signedOut, null),
      _ => (PeopleLinkMade.refused, null),
    };
  }

  /// `DELETE /v1/people/links/<id>`: the link no longer works, at once. True
  /// with it when refused for too many links made and revoked this hour
  /// (429 too many, not the per-phone too_many).
  Future<(PeopleCall, bool)> revokeLink(String id) async {
    final (r, json) = await signedCall('DELETE', '/v1/people/links/$id');
    return (r, r == PeopleCall.tooMany && json?['error'] == 'too many');
  }

  /// `POST /v1/people/press`: one press of [gate]. [id] is new for each
  /// tap and the same on a retry, so a retry never presses twice.
  Future<PeoplePress> press(String home, String gate, String id) async {
    final (r, json) = await signedCall('POST', '/v1/people/press', body: {'home': home, 'gate': gate, 'id': id});
    if (r == PeopleCall.ok) {
      if (json?['ok'] == true) return PeoplePress.ok;
      return switch (json?['why']) {
        'busy' => PeoplePress.busy,
        'may_be_open' => PeoplePress.mayBeOpen,
        'late' => PeoplePress.late,
        'limit' => PeoplePress.limit,
        'not_people' => PeoplePress.notPeople,
        'not_pressed' => PeoplePress.notPressed,
        'offline' => PeoplePress.offline,
        RelayError.planEnded => PeoplePress.planEnded,
        _ => PeoplePress.refused,
      };
    }
    return switch (r) {
      PeopleCall.tooMany => PeoplePress.tooMany,
      PeopleCall.pending => PeoplePress.pending,
      PeopleCall.unreachable => PeoplePress.unreachable,
      PeopleCall.notOwner when json?['error'] == 'not a gate for people' => PeoplePress.notPeople,
      PeopleCall.refused when json?['error'] == RelayError.planEnded => PeoplePress.planEnded,
      _ => PeoplePress.refused,
    };
  }

  /// `GET /v1/people/state`: open, closed, unknown or unavailable; null
  /// when not to be had now (too soon, not reached), never an error to show.
  Future<String?> gateState(String home, String gate) async {
    final path = Uri(path: '/v1/people/state', queryParameters: {'home': home, 'gate': gate}).toString();
    final (r, json) = await signedCall('GET', path);
    final state = json?['state'];
    return r == PeopleCall.ok && const {'open', 'closed', 'unknown', 'unavailable'}.contains(state) ? state as String : null;
  }

  /// `DELETE /v1/people/me?homes=off`: this person, their phones and
  /// memberships, deleted on the verifier; the Homes they owned leave
  /// People with them, given back (the ids the hubs are told `off` in).
  Future<(PeopleDelete, Set<String>)> deleteAccount() async {
    final (r, json) = await signedCall('DELETE', '/v1/people/me?homes=off');
    final homes = json?['homes'];
    final result = switch (r) {
      PeopleCall.ok when json?['deleted'] == true => PeopleDelete.deleted,
      PeopleCall.pending => PeopleDelete.pending,
      PeopleCall.refused when json?['error'] == 'owner' => PeopleDelete.owner,
      PeopleCall.signedOut => PeopleDelete.signedOut,
      PeopleCall.unreachable => PeopleDelete.unreachable,
      _ => PeopleDelete.refused,
    };
    return (
      result,
      result == PeopleDelete.deleted && homes is List ? {for (final h in homes) if (h is String) h} : const <String>{},
    );
  }

  /// `GET /v1/people/push/key`: the verifier's VAPID public key, or null
  /// (push off, or not reached).
  Future<String?> pushKey() async {
    final (status, body) = await _call('GET', '/v1/people/push/key');
    final key = body?['publicKey'];
    return status == 200 && key is String && key.isNotEmpty ? key : null;
  }

  /// `POST /v1/people/push`: this phone's one subscription for notices,
  /// replacing any earlier.
  Future<PeopleCall> registerPush({required String endpoint, required String p256dh, required String auth}) async =>
      (await signedCall('POST', '/v1/people/push', body: {'endpoint': endpoint, 'p256dh': p256dh, 'auth': auth})).$1;

  /// `DELETE /v1/people/push`: no more notices to this phone.
  Future<PeopleCall> dropPush() async => (await signedCall('DELETE', '/v1/people/push')).$1;

  /// `POST /v1/people/move/cancel {home, effective}` (people P19): any
  /// full-home phone cancels the Home's pending ownership move with its
  /// relay phone login, unsigned (no sign-in: the safe direction). Only the
  /// move of [effective] (ms): a newer one is 409 changed, nothing to cancel.
  Future<PeopleMoveCancel> cancelMove(RemoteHome login, {int? effective}) async {
    final (status, json) = await _call('POST', '/v1/people/move/cancel',
        body: {'home': login.homeId, if (effective != null) 'effective': effective}, login: login);
    return switch (status) {
      200 when json?['cancelled'] == true => PeopleMoveCancel.cancelled,
      404 || 409 => PeopleMoveCancel.nothing,
      401 => PeopleMoveCancel.notPhone,
      0 => PeopleMoveCancel.unreachable,
      _ => PeopleMoveCancel.refused,
    };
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

  /// [dropService] for a Home; when the server can't be reached, kept with
  /// [login] to send again at the next start ([finishDrops]).
  Future<PeopleCall> dropServiceFor(String connectionId, RemoteHome login) async {
    final r = await dropService(login);
    if (r == PeopleCall.unreachable) {
      await _storage.write(key: '$_dropPrefix$connectionId', value: jsonEncode(login.toJson()));
    } else {
      await forgetDrop(connectionId);
    }
    return r;
  }

  /// [dropService] once, for remote off: given up after [within], nothing
  /// kept to send again (the hub turns People off with remote control, so
  /// a key the server still holds presses nothing). A People off still
  /// waiting for the Home is forgotten with its login.
  Future<void> dropServiceOnce(
    String connectionId,
    RemoteHome login, {
    Duration within = const Duration(seconds: 4),
  }) async {
    await dropService(login).timeout(within, onTimeout: () => PeopleCall.unreachable);
    await forgetDrop(connectionId);
  }

  /// Whether a People off for a Home still waits for the server.
  Future<bool> dropWaiting(String connectionId) async =>
      await _storage.read(key: '$_dropPrefix$connectionId') != null;

  /// Forgets a waiting People off: People on again made a new service key,
  /// or remote off. After [settleDrops], so a retry already on its way
  /// can't drop a new key.
  Future<void> forgetDrop(String connectionId) => _storage.delete(key: '$_dropPrefix$connectionId');

  Future<void>? _finishing;

  /// Sends every waiting People off again; each is kept until the server
  /// answers. One run at a time.
  Future<void> finishDrops() => _finishing ??= _finishDrops().whenComplete(() => _finishing = null);

  /// Waits for a [finishDrops] on its way.
  Future<void> settleDrops() => _finishing ?? Future<void>.value();

  Future<void> _finishDrops() async {
    final Map<String, String> all;
    try {
      all = await _storage.readAll();
    } catch (_) {
      return; // the next start tries again
    }
    for (final e in [...all.entries]) {
      if (!e.key.startsWith(_dropPrefix)) continue;
      RemoteHome? login;
      try {
        login = RemoteHome.fromJson(jsonDecode(e.value));
      } catch (_) {}
      if (login != null && await dropService(login) == PeopleCall.unreachable) continue;
      await _storage.delete(key: e.key);
    }
  }
}

/// A raw Ed25519 public key in base64url (32 bytes).
final peopleKeyPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

final peopleClientProvider = Provider<PeopleClient>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return PeopleClient(
    peopleSecureStorage,
    model: () => prefs.getString(gatePhoneModelKey) ?? '',
  );
});
