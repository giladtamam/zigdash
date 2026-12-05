import 'shelly_link_api.dart';

ShellyLink createShellyLink() => const _NoShellyLink();

class _NoShellyLink implements ShellyLink {
  const _NoShellyLink();

  @override
  Future<Object?> info(String host) async => throw UnsupportedError('web');

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  }) async => throw UnsupportedError('web');
}
