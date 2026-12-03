import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'shelly.dart';
import 'shelly_link_api.dart';

ShellyLink createShellyLink() => IoShellyLink();

class IoShellyLink implements ShellyLink {
  IoShellyLink({this.timeout = const Duration(seconds: 4), this.port});

  final Duration timeout;

  /// Tests only: a local server's port instead of 80.
  final int? port;

  @override
  Future<Object?> info(String host) async {
    final r = await _get(host, '/shelly');
    if (r.status != 200) throw HttpException('${r.status}');
    return r.json;
  }

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
  }) async {
    final path = '/rpc/$method';
    var r = await _get(host, path);
    if (r.status == 401) {
      final challenge = ShellyChallenge.parse(r.challenge);
      if (password == null || challenge == null) {
        throw const ShellyUnauthorized();
      }
      // Another device answers at this address now.
      if (realm != null && challenge.realm != realm) {
        throw StateError('realm ${challenge.realm}');
      }
      r = await _get(
        host,
        path,
        authorization: shellyAuthorization(
          challenge: challenge,
          password: password,
          uri: path,
        ),
      );
      if (r.status == 401) throw const ShellyUnauthorized();
    }
    if (r.status != 200) throw HttpException('${r.status}');
    return r.json;
  }

  Future<({int status, String? challenge, Object? json})> _get(
    String host,
    String path, {
    String? authorization,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client
          .getUrl(Uri(scheme: 'http', host: host, port: port, path: path))
          .timeout(timeout);
      request.followRedirects = false;
      if (authorization != null) {
        request.headers.set(HttpHeaders.authorizationHeader, authorization);
      }
      final response = await request.close().timeout(timeout);
      final body = await utf8.decodeStream(response).timeout(timeout);
      return (
        status: response.statusCode,
        challenge: response.headers.value(HttpHeaders.wwwAuthenticateHeader),
        json: response.statusCode == 200 ? jsonDecode(body) : null,
      );
    } finally {
      client.close(force: true);
    }
  }
}
