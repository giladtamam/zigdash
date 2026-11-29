import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The Home's gate PIN as the Engine publishes it at `zigdash/gate/pinhash`
/// (docs/design/gate-press.md §3.4b): PBKDF2-HMAC-SHA256 of the PIN's
/// digits, the Engine's salt and iteration count, 32 bytes, base64 —
/// Node's `crypto.pbkdf2Sync(pin, salt, iter, 32, 'sha256')`. It guards
/// against accidents, not attacks (anyone with the broker login can try
/// every PIN), so the phone only checks it to leave the ZigGate view and to
/// open gate settings; the Engine checks it again on every `/mark`.
class GatePinHash {
  const GatePinHash({
    required this.salt,
    required this.iterations,
    required this.hash,
  });

  final Uint8List salt;
  final int iterations;
  final Uint8List hash;

  // The Engine uses 20,000; anything far above would freeze the check.
  static const _maxIterations = 100000;

  /// The retained message, or null for `{v: 1, none: true}` (no PIN yet,
  /// or reset on the hub) and for anything unreadable. Callers tell those
  /// apart with [isNoPin] and [isNewer].
  static GatePinHash? fromJson(Object? json) {
    if (json is! Map || json['v'] != 1 || json['none'] == true) return null;
    final iter = json['iter'];
    if (iter is! int || iter < 1 || iter > _maxIterations) return null;
    try {
      final salt = base64.decode(json['salt'] as String);
      final hash = base64.decode(json['hash'] as String);
      if (salt.length < 8 || hash.length != 32) return null;
      return GatePinHash(salt: salt, iterations: iter, hash: hash);
    } catch (_) {
      return null;
    }
  }

  /// A format newer than this app (`v` above 1): only an update reads it.
  static bool isNewer(Object? json) =>
      json is Map && json['v'] is int && (json['v'] as int) > 1;

  /// `{v: 1, none: true}`: the Home has no gate PIN.
  static bool isNoPin(Object? json) =>
      json is Map && json['v'] == 1 && json['none'] == true;

  bool verify(String pin) {
    if (!isValidGatePin(pin)) return false;
    final got = pbkdf2Sha256(utf8.encode(pin), salt, iterations, 32);
    var diff = 0;
    for (var i = 0; i < hash.length; i++) {
      diff |= got[i] ^ hash[i];
    }
    return diff == 0;
  }
}

/// 4–6 digits.
bool isValidGatePin(String pin) => RegExp(r'^[0-9]{4,6}$').hasMatch(pin);

/// PBKDF2 (RFC 8018) with HMAC-SHA256.
Uint8List pbkdf2Sha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int length,
) {
  final hmac = Hmac(sha256, password);
  final out = Uint8List(length);
  var offset = 0;
  for (var block = 1; offset < length; block++) {
    final first = [
      ...salt,
      (block >> 24) & 0xff,
      (block >> 16) & 0xff,
      (block >> 8) & 0xff,
      block & 0xff,
    ];
    var u = hmac.convert(first).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    final n = (length - offset).clamp(0, t.length);
    out.setRange(offset, offset + n, t);
    offset += n;
  }
  return out;
}
