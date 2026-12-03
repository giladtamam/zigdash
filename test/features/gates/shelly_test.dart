import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/shelly.dart';

Map<String, Object?> _gen4({
  String model = 'S4SW-001X16EU',
  String ver = '1.4.4',
  bool auth = false,
}) => {
  'name': 'Gate',
  'id': 'shelly1g4-a0b1c2d3e4f5',
  'mac': 'A0B1C2D3E4F5',
  'slot': 1,
  'model': model,
  'gen': 4,
  'fw_id': '20241011-114455/$ver-g6d2a586',
  'ver': ver,
  'app': 'S1G4',
  'auth_en': auth,
  'auth_domain': auth ? 'shelly1g4-a0b1c2d3e4f5' : null,
};

void main() {
  group('/shelly', () {
    test('Shelly 1 Gen4: found', () {
      final f = shellyFromInfo(_gen4(auth: true));
      expect(f.refusal, isNull);
      expect(f.info!.id, 'shelly1g4-a0b1c2d3e4f5');
      expect(f.info!.model, 'S4SW-001X16EU');
      expect(f.info!.gen, 4);
      expect(f.info!.authEn, isTrue);
      expect(f.info!.name, 'Gate');
    });

    test('no password', () {
      expect(shellyFromInfo(_gen4()).info!.authEn, isFalse);
    });

    test('Gen1 (no gen field): refused', () {
      final f = shellyFromInfo({
        'type': 'SHSW-1',
        'mac': 'A0B1C2D3E4F5',
        'auth': false,
        'fw': '20230913-112003/v1.14.0-gcb84623',
      });
      expect(f.info, isNull);
      expect(f.refusal, ShellyRefusal.gen1);
    });

    test('gen below 2: refused as Gen1', () {
      expect(
        shellyFromInfo({..._gen4(), 'gen': 1}).refusal,
        ShellyRefusal.gen1,
      );
    });

    test('Gen2+ model not allowed: refused', () {
      // Shelly Plus 1 (Gen2).
      final f = shellyFromInfo({..._gen4(model: 'SNSW-001X16EU'), 'gen': 2});
      expect(f.refusal, ShellyRefusal.model);
    });

    test('firmware below the minimum, or a beta: refused', () {
      expect(
        shellyFromInfo(_gen4(ver: '1.3.9')).refusal,
        ShellyRefusal.firmware,
      );
      expect(
        shellyFromInfo(_gen4(ver: '1.5.0-beta1')).refusal,
        ShellyRefusal.firmware,
      );
      expect(shellyFromInfo(_gen4(ver: '1.4.0')).refusal, isNull);
      expect(shellyFromInfo(_gen4(ver: '2.0.0')).refusal, isNull);
    });

    test('not a Shelly', () {
      expect(shellyFromInfo(null).refusal, ShellyRefusal.notShelly);
      expect(shellyFromInfo('<html>').refusal, ShellyRefusal.notShelly);
      expect(shellyFromInfo({'hello': 1}).refusal, ShellyRefusal.notShelly);
      expect(
        shellyFromInfo({..._gen4(), 'gen': '4'}).refusal,
        ShellyRefusal.notShelly,
      );
      expect(
        shellyFromInfo({..._gen4()}..remove('id')).refusal,
        ShellyRefusal.notShelly,
      );
    });
  });

  test('shellyHost', () {
    expect(shellyHost(' 192.168.1.40 '), '192.168.1.40');
    expect(shellyHost('http://192.168.1.40/'), '192.168.1.40');
    expect(shellyHost('shelly1g4-a0b1.local'), 'shelly1g4-a0b1.local');
    expect(shellyHost(''), isNull);
    expect(shellyHost('   '), isNull);
  });

  group('digest auth', () {
    // Expected values computed with Python's hashlib from Shelly's
    // published algorithm, not with this code.
    test('HA1 = SHA256(admin:realm:password)', () {
      expect(
        shellyHa1('shelly1g4-a0b1c2d3e4f5', 'gate-pass'),
        'f3f0785a579fa4bee96faa298ae8cceeb3e600a9cb8c9cb13e6ea9f75ecabcc3',
      );
      expect(
        shellyHa1('shellypro4pm-f008d1d8b8b8', ''),
        'd261c4e1ffbb99d67e718e84949c77e1b73e8327beecec1dfc3fa5422a306325',
      );
    });

    test('response for Wifi.GetStatus', () {
      expect(
        digestResponse(
          ha1: shellyHa1('shelly1g4-a0b1c2d3e4f5', 'gate-pass'),
          nonce: '1733265000',
          nc: '00000001',
          cnonce: '0a1b2c3d4e5f6071',
          method: 'GET',
          uri: '/rpc/Wifi.GetStatus',
        ),
        '11189d4530456b93d8c1009fb94d8946da7b67e88fd8ea0fc5ba4f276f933c2c',
      );
    });

    test('RFC 7616 §3.9.1 SHA-256 example', () {
      // HA1 for user Mufasa (Shelly's user is always admin).
      expect(
        digestResponse(
          ha1:
              '7987c64c30e25f1b74be53f966b49b90f2808aa92faf9a00262392d7b4794232',
          nonce: '7ypf/xlj9XXwfDPEoM4URrv/xwf94BcCAzFZH4GiTo0v',
          nc: '00000001',
          cnonce: 'f2/wE4q74E6zIJEtWaHKaf5wv/H5QzzpXusqGemxURZJ',
          method: 'GET',
          uri: '/dir/index.html',
        ),
        '753927fa0e85d155564e2e272a28d1802ca10daf4496794697cf8db5856cb6c1',
      );
    });

    test('challenge: Shelly SHA-256 only', () {
      final c = ShellyChallenge.parse(
        'Digest qop="auth", realm="shelly1g4-a0b1c2d3e4f5", '
        'nonce="1733265000", algorithm=SHA-256',
      );
      expect(c!.realm, 'shelly1g4-a0b1c2d3e4f5');
      expect(c.nonce, '1733265000');
      expect(
        ShellyChallenge.parse(
          'Digest qop="auth", realm="r", nonce="n", algorithm=MD5',
        ),
        isNull,
      );
      expect(ShellyChallenge.parse('Basic realm="r"'), isNull);
      expect(ShellyChallenge.parse(null), isNull);
    });

    test('Authorization header', () {
      final h = shellyAuthorization(
        challenge: const ShellyChallenge(
          realm: 'shelly1g4-a0b1c2d3e4f5',
          nonce: '1733265000',
        ),
        password: 'gate-pass',
        uri: '/rpc/Wifi.GetStatus',
        cnonce: '0a1b2c3d4e5f6071',
      );
      expect(h, startsWith('Digest username="admin", '));
      expect(h, contains('realm="shelly1g4-a0b1c2d3e4f5"'));
      expect(h, contains('uri="/rpc/Wifi.GetStatus"'));
      expect(h, contains('algorithm=SHA-256'));
      expect(h, contains('qop=auth, nc=00000001, cnonce="0a1b2c3d4e5f6071"'));
      expect(
        h,
        contains(
          'response="11189d4530456b93d8c1009fb94d8946'
          'da7b67e88fd8ea0fc5ba4f276f933c2c"',
        ),
      );
    });
  });

  group('Wi-Fi', () {
    test('−70 dBm and up: good; below: weak', () {
      expect(shellyWifi({'status': 'got ip', 'rssi': -58}), ShellyWifi.good);
      expect(shellyWifi({'status': 'got ip', 'rssi': -70}), ShellyWifi.good);
      expect(shellyWifi({'status': 'got ip', 'rssi': -71}), ShellyWifi.weak);
      expect(shellyWifi({'status': 'got ip', 'rssi': -70.5}), ShellyWifi.weak);
    });

    test('no rssi: not on Wi-Fi', () {
      expect(
        shellyWifi({'status': 'disconnected', 'rssi': null}),
        ShellyWifi.notConnected,
      );
      expect(shellyWifi(null), ShellyWifi.notConnected);
    });
  });
}
