/// A Wi-Fi gate (`shelly`): what setup reads from a Shelly on the local
/// network before anything is written to it. `GET /shelly` to find it,
/// Shelly's digest auth when it has a password, and `Wifi.GetStatus` for
/// the signal at the gate.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// The Shelly models a gate can use, by the `model` in `/shelly`, with the
/// oldest firmware (`ver`) each is accepted on. More are added after the
/// bench.
const shellyGateModels = <String, (int, int, int)>{
  // Shelly 1 Gen4.
  'S4SW-001X16EU': (1, 4, 0),
};

/// Why a device at the address can't be a gate.
enum ShellyRefusal {
  /// No answer, or not a Shelly.
  notShelly,

  /// Gen1: no RPC, no digest auth.
  gen1,

  /// A Gen2+ Shelly not in [shellyGateModels].
  model,

  /// An allowed model on firmware older than its minimum.
  firmware,
}

/// What `/shelly` says about a Gen2+ device.
class ShellyInfo {
  const ShellyInfo({
    required this.id,
    required this.model,
    required this.gen,
    required this.ver,
    required this.authEn,
    this.name,
  });

  /// `shelly1g4-<mac>`; the digest realm, and the MQTT client id later.
  final String id;
  final String model;
  final int gen;
  final String ver;

  /// The device has a password: every RPC needs the digest.
  final bool authEn;

  /// The name the owner gave it in Shelly's app, if any.
  final String? name;
}

/// [ShellyInfo] for an allowed Shelly, or why the device is refused.
typedef ShellyFind = ({ShellyInfo? info, ShellyRefusal? refusal});

/// Reads a decoded `GET /shelly` answer. Gen1 has no `gen` field.
ShellyFind shellyFromInfo(Object? json) {
  ShellyFind refuse(ShellyRefusal r) => (info: null, refusal: r);
  if (json is! Map) return refuse(ShellyRefusal.notShelly);
  final gen = json['gen'];
  if (gen == null) {
    // Gen1 answers with `type` and `mac`; anything else isn't a Shelly.
    return refuse(
      json['type'] is String && json['mac'] is String
          ? ShellyRefusal.gen1
          : ShellyRefusal.notShelly,
    );
  }
  if (gen is! int) return refuse(ShellyRefusal.notShelly);
  if (gen < 2) return refuse(ShellyRefusal.gen1);
  final id = json['id'];
  final model = json['model'];
  final ver = json['ver'];
  if (id is! String || id.isEmpty || model is! String || ver is! String) {
    return refuse(ShellyRefusal.notShelly);
  }
  final minimum = shellyGateModels[model];
  if (minimum == null) return refuse(ShellyRefusal.model);
  final v = shellyVersion(ver);
  if (v == null || _below(v, minimum)) return refuse(ShellyRefusal.firmware);
  final name = json['name'];
  return (
    info: ShellyInfo(
      id: id,
      model: model,
      gen: gen,
      ver: ver,
      authEn: json['auth_en'] == true,
      name: name is String && name.isNotEmpty ? name : null,
    ),
    refusal: null,
  );
}

/// `1.4.4` → (1, 4, 4); null for anything else, a beta (`1.5.0-beta1`)
/// too: a gate runs release firmware.
(int, int, int)? shellyVersion(String ver) {
  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(ver.trim());
  if (m == null) return null;
  return (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

bool _below((int, int, int) v, (int, int, int) min) => v.$1 != min.$1
    ? v.$1 < min.$1
    : (v.$2 != min.$2 ? v.$2 < min.$2 : v.$3 < min.$3);

/// The host in what the installer typed (an IP or a name, with or without
/// `http://` and a path); null when there is none.
String? shellyHost(String typed) {
  final t = typed.trim();
  if (t.isEmpty) return null;
  final host = Uri.tryParse(t.contains('://') ? t : 'http://$t')?.host;
  return host == null || host.isEmpty ? null : host;
}

// Digest auth ----------------------------------------------------------------

/// Shelly's only user.
const shellyUser = 'admin';

String _sha256(String s) => sha256.convert(utf8.encode(s)).toString();

/// `HA1 = SHA256(admin:realm:password)`; the realm is the device id.
String shellyHa1(String realm, String password) =>
    _sha256('$shellyUser:$realm:$password');

/// The digest `response` (RFC 7616, SHA-256, `qop=auth`):
/// `SHA256(HA1:nonce:nc:cnonce:auth:SHA256(method:uri))`.
String digestResponse({
  required String ha1,
  required String nonce,
  required String nc,
  required String cnonce,
  required String method,
  required String uri,
}) => _sha256(
  [ha1, nonce, nc, cnonce, 'auth', _sha256('$method:$uri')].join(':'),
);

/// A `WWW-Authenticate: Digest …` challenge.
class ShellyChallenge {
  const ShellyChallenge({required this.realm, required this.nonce});

  final String realm;
  final String nonce;

  /// Null unless it is a digest challenge Shelly's auth answers: SHA-256
  /// with `qop=auth`.
  static ShellyChallenge? parse(String? header) {
    if (header == null) return null;
    final h = header.trim();
    if (!h.toLowerCase().startsWith('digest ')) return null;
    final params = <String, String>{
      for (final m in RegExp(
        r'(\w+)\s*=\s*(?:"([^"]*)"|([^\s,]+))',
      ).allMatches(h.substring(7)))
        m[1]!.toLowerCase(): m[2] ?? m[3]!,
    };
    final realm = params['realm'];
    final nonce = params['nonce'];
    final qop = (params['qop'] ?? '').split(',').map((q) => q.trim());
    if (realm == null || nonce == null || !qop.contains('auth')) return null;
    if (params['algorithm']?.toUpperCase() != 'SHA-256') return null;
    return ShellyChallenge(realm: realm, nonce: nonce);
  }
}

/// The `Authorization` header answering [challenge] for `GET`/[method] on
/// [uri], with the first nonce count.
String shellyAuthorization({
  required ShellyChallenge challenge,
  required String password,
  required String uri,
  String method = 'GET',
  String? cnonce,
}) {
  const nc = '00000001';
  final cn = cnonce ?? shellyCnonce();
  final response = digestResponse(
    ha1: shellyHa1(challenge.realm, password),
    nonce: challenge.nonce,
    nc: nc,
    cnonce: cn,
    method: method,
    uri: uri,
  );
  return 'Digest username="$shellyUser", realm="${challenge.realm}", '
      'nonce="${challenge.nonce}", uri="$uri", algorithm=SHA-256, '
      'response="$response", qop=auth, nc=$nc, cnonce="$cn"';
}

/// A fresh client nonce.
String shellyCnonce([Random? random]) {
  final r = random ?? Random.secure();
  return [
    for (var i = 0; i < 8; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

// Wi-Fi ----------------------------------------------------------------------

/// Below this (dBm) the Wi-Fi at the gate is too weak for a press to be
/// trusted.
const shellyWeakRssi = -70;

enum ShellyWifi {
  good,
  weak,

  /// Not on a Wi-Fi network as a client (no `rssi`).
  notConnected,
}

/// Judges a decoded `Wifi.GetStatus` answer.
ShellyWifi shellyWifi(Object? status) {
  final rssi = status is Map ? status['rssi'] : null;
  if (rssi is! num) return ShellyWifi.notConnected;
  return rssi < shellyWeakRssi ? ShellyWifi.weak : ShellyWifi.good;
}
