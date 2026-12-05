import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/shelly_link_api.dart';
import 'package:zigdash/features/gates/shelly_link_io.dart';

String _h(String s) => sha256.convert(utf8.encode(s)).toString();

/// The RPC frames POSTed to the last [_shelly], once let in, with their
/// headers.
final posted = <Map<Object?, Object?>>[];
final postedHeaders = <HttpHeaders>[];

/// A Shelly on localhost: `/shelly` open, RPC behind digest auth when it
/// has a [password], checked the way the device does.
Future<HttpServer> _shelly({
  String? password,
  String realm = 'shelly1g4-a0b1c2d3e4f5',
  bool html = false,
}) async {
  const nonce = '1733265000';
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final res = req.response;
    if (req.uri.path == '/shelly' && html) {
      res.write('<html>router</html>');
    } else if (req.uri.path == '/shelly') {
      res.write(
        jsonEncode({'id': realm, 'gen': 4, 'auth_en': password != null}),
      );
    } else if (req.uri.path == '/rpc/Wifi.GetStatus' ||
        (req.uri.path == '/rpc' && req.method == 'POST')) {
      var ok = password == null;
      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (!ok && auth != null) {
        final p = {
          for (final m in RegExp(r'(\w+)="?([^",]*)"?').allMatches(auth))
            m[1]!: m[2]!,
        };
        final ha1 = _h('admin:$realm:$password');
        final ha2 = _h('${req.method}:${p['uri']}');
        ok =
            p['username'] == 'admin' &&
            p['response'] ==
                _h('$ha1:$nonce:${p['nc']}:${p['cnonce']}:auth:$ha2');
      }
      if (ok && req.method == 'POST') {
        final frame = jsonDecode(await utf8.decodeStream(req)) as Map;
        posted.add(frame);
        postedHeaders.add(req.headers);
        res.write(
          jsonEncode(
            frame['method'] == 'Matter.SetConfig'
                ? {
                    'id': frame['id'],
                    'error': {'code': -103, 'message': 'Invalid argument'},
                  }
                : {
                    'id': frame['id'],
                    'src': realm,
                    'result': {'restart_required': true},
                  },
          ),
        );
      } else if (ok) {
        res.write(jsonEncode({'status': 'got ip', 'rssi': -61}));
      } else {
        res.statusCode = 401;
        res.headers.set(
          HttpHeaders.wwwAuthenticateHeader,
          'Digest qop="auth", realm="$realm", nonce="$nonce", '
          'algorithm=SHA-256',
        );
      }
    } else if (req.uri.path == '/rpc/Matter.GetConfig') {
      // GET's RPC error: a non-200 status with the error as the body.
      res.statusCode = 500;
      res.write(jsonEncode({'code': -114, 'message': 'Method not found'}));
    } else {
      res.statusCode = 404;
    }
    await res.close();
  });
  return server;
}

void main() {
  // flutter_test answers every HttpClient with 400 otherwise.
  setUp(() {
    HttpOverrides.global = null;
    posted.clear();
    postedHeaders.clear();
  });

  test('reads /shelly and an open RPC', () async {
    final server = await _shelly();
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    expect((await link.info('127.0.0.1') as Map)['gen'], 4);
    expect((await link.rpc('127.0.0.1', 'Wifi.GetStatus') as Map)['rssi'], -61);
  });

  test('answers the digest challenge with the right password', () async {
    final server = await _shelly(password: 'gate-pass');
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    final status = await link.rpc(
      '127.0.0.1',
      'Wifi.GetStatus',
      password: 'gate-pass',
    );
    expect((status as Map)['rssi'], -61);
  });

  test('wrong or missing password: unauthorized', () async {
    final server = await _shelly(password: 'gate-pass');
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    await expectLater(
      link.rpc('127.0.0.1', 'Wifi.GetStatus', password: 'nope'),
      throwsA(isA<ShellyUnauthorized>()),
    );
    await expectLater(
      link.rpc('127.0.0.1', 'Wifi.GetStatus'),
      throwsA(isA<ShellyUnauthorized>()),
    );
  });

  test('params: a POST /rpc frame behind the digest, its result', () async {
    final server = await _shelly(password: 'gate-pass');
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    final result = await link.rpc(
      '127.0.0.1',
      'BLE.SetConfig',
      password: 'gate-pass',
      params: {
        'config': {
          'rpc': {'enable': false},
        },
      },
    );
    expect(result, {'restart_required': true});
    // Sized, never chunked.
    expect(postedHeaders.single.contentLength, greaterThan(0));
    expect(postedHeaders.single.chunkedTransferEncoding, isFalse);
    expect(posted.single['method'], 'BLE.SetConfig');
    expect(posted.single['params'], {
      'config': {
        'rpc': {'enable': false},
      },
    });
  });

  test('params: an error frame throws its code', () async {
    final server = await _shelly();
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    await expectLater(
      link.rpc(
        '127.0.0.1',
        'Matter.SetConfig',
        params: {
          'config': {'enable': false},
        },
      ),
      throwsA(isA<ShellyRpcError>().having((e) => e.code, 'code', -103)),
    );
  });

  test('a GET answered with an error status: its code', () async {
    final server = await _shelly();
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    await expectLater(
      link.rpc('127.0.0.1', 'Matter.GetConfig'),
      throwsA(isA<ShellyRpcError>().having((e) => e.code, 'code', -114)),
    );
  });

  test('a challenge from another device: no answer', () async {
    final server = await _shelly(password: 'gate-pass', realm: 'shelly-other');
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    await expectLater(
      link.rpc(
        '127.0.0.1',
        'Wifi.GetStatus',
        password: 'gate-pass',
        realm: 'shelly1g4-a0b1c2d3e4f5',
      ),
      throwsA(isNot(isA<ShellyUnauthorized>())),
    );
  });

  test('a web page, not JSON: throws', () async {
    final server = await _shelly(html: true);
    addTearDown(server.close);
    final link = IoShellyLink(port: server.port);
    await expectLater(link.info('127.0.0.1'), throwsFormatException);
  });

  test('nothing there: throws', () async {
    final server = await _shelly();
    final port = server.port;
    await server.close();
    final link = IoShellyLink(
      port: port,
      timeout: const Duration(milliseconds: 500),
    );
    await expectLater(link.info('127.0.0.1'), throwsA(anything));
  });
}
