import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate_pin.dart';

// Vectors from Node: crypto.pbkdf2Sync(pin, salt, 20000, 32, 'sha256').
const _salt = 'AAECAwQFBgcICQoLDA0ODw==';

Map<String, Object?> _msg(String hash, {int iter = 20000}) => {
  'v': 1,
  'salt': _salt,
  'iter': iter,
  'hash': hash,
};

void main() {
  test('matches the Engine (Node) hash', () {
    final h = GatePinHash.fromJson(
      _msg('h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU='),
    )!;
    expect(h.verify('2468'), isTrue);
    expect(h.verify('2469'), isFalse);
    expect(h.verify('24680'), isFalse);
    final six = GatePinHash.fromJson(
      _msg('HeWVzVDpBdVP0na31E/kAn11BnZttIW0AVJSyL+3iPk='),
    )!;
    expect(six.verify('135790'), isTrue);
  });

  test('only 4–6 digits are PINs', () {
    expect(isValidGatePin('123'), isFalse);
    expect(isValidGatePin('1234'), isTrue);
    expect(isValidGatePin('123456'), isTrue);
    expect(isValidGatePin('1234567'), isFalse);
    expect(isValidGatePin('12a4'), isFalse);
  });

  test('no PIN and unreadable messages', () {
    expect(GatePinHash.isNoPin({'v': 1, 'none': true}), isTrue);
    expect(GatePinHash.fromJson({'v': 1, 'none': true}), isNull);
    expect(GatePinHash.fromJson({'v': 2, 'salt': _salt}), isNull);
    expect(GatePinHash.fromJson(_msg('short')), isNull);
    expect(
      GatePinHash.fromJson(
        _msg('h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=', iter: 0),
      ),
      isNull,
    );
    expect(GatePinHash.fromJson('nonsense'), isNull);
    expect(GatePinHash.isNoPin('nonsense'), isFalse);
  });
}
