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
    final r = await _send(host, '/shelly');
    if (r.status != 200) throw HttpException('${r.status}');
    return r.json;
  }

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  }) async {
    final path = params == null ? '/rpc/$method' : '/rpc';
    final body = params == null
        ? null
        : jsonEncode({'id': 1, 'method': method, 'params': params});
    var r = await _send(host, path, body: body);
    if (r.status == 401) {
      final challenge = ShellyChallenge.parse(r.challenge);
      if (password == null || challenge == null) {
        throw const ShellyUnauthorized();
      }
      // Another device answers at this address now.
      if (realm != null && challenge.realm != realm) {
        throw StateError('realm ${challenge.realm}');
      }
      r = await _send(
        host,
        path,
        body: body,
        authorization: shellyAuthorization(
          challenge: challenge,
          password: password,
          uri: path,
          method: body == null ? 'GET' : 'POST',
        ),
      );
      if (r.status == 401) throw const ShellyUnauthorized();
    }
    // An RPC error may come as a non-200 `{code, message}` (GET) or a
    // frame's `error` (POST).
    final frame = r.json;
    final error = frame is! Map
        ? null
        : r.status != 200
        ? (body == null ? frame : frame['error'])
        : (body == null ? null : frame['error']);
    if (error is Map && error['code'] is int) {
      final code = error['code'];
      final message = error['message'];
      throw ShellyRpcError(code as int, message is String ? message : null);
    }
    if (r.status != 200) throw HttpException('${r.status}');
    if (body == null) return frame;
    if (frame is! Map) throw const FormatException('no RPC frame');
    return frame['result'];
  }

  /// `GET` [path], or `POST` [body] (JSON) to it.
  Future<({int status, String? challenge, Object? json})> _send(
    String host,
    String path, {
    String? body,
    String? authorization,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri(scheme: 'http', host: host, port: port, path: path);
      final request =
          await (body == null ? client.getUrl(uri) : client.postUrl(uri))
              .timeout(timeout);
      request.followRedirects = false;
      if (authorization != null) {
        request.headers.set(HttpHeaders.authorizationHeader, authorization);
      }
      if (body != null) {
        // Sized, not chunked: the Shelly's small HTTP server.
        final bytes = utf8.encode(body);
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decodeStream(response).timeout(timeout);
      return (
        status: response.statusCode,
        challenge: response.headers.value(HttpHeaders.wwwAuthenticateHeader),
        json: response.statusCode == 200 ? jsonDecode(text) : _tryJson(text),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// A non-200 body, when it is JSON (an RPC error).
  static Object? _tryJson(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}
