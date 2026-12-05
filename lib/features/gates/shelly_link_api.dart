/// What gate setup asks a Shelly over HTTP.
library;

/// The Shelly refused the password (or wants one that wasn't given).
class ShellyUnauthorized implements Exception {
  const ShellyUnauthorized();
}

/// The Shelly answered an RPC with an error (Shelly's CommonErrors).
class ShellyRpcError implements Exception {
  const ShellyRpcError(this.code, [this.message]);

  final int code;
  final String? message;

  @override
  String toString() => 'ShellyRpcError($code, $message)';
}

abstract interface class ShellyLink {
  /// `GET http://[host]/shelly`, decoded; no auth on any generation.
  /// Throws when nothing answers with JSON.
  Future<Object?> info(String host);

  /// `GET http://[host]/rpc/[method]`, decoded, answering Shelly's digest
  /// challenge with [password]; a challenge for another [realm] (not the
  /// device found) is no answer. With [params], a `POST /rpc` frame
  /// instead, and its `result`: [ShellyRpcError] on its `error`. Throws
  /// [ShellyUnauthorized] on a 401 it can't answer, anything else when
  /// nothing answers.
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  });
}
