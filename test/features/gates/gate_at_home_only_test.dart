import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/lifecycle/network_watcher.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/net_switch.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

Connection _home(String id, {String? remoteHost}) => Connection(
  transport: ConnectionTransport.mqtt,
  id: id,
  name: 'Home',
  host: '192.168.68.64',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  remoteHost: remoteHost,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
);

/// Lets streams deliver.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A gate tile's "At home only" (gateAtHomeOnlyProvider), wired to the
/// Home's remote login, its connection and the network watcher.
void main() {
  group('At home only', () {
    Future<bool> atHomeOnly({
      RemoteHome? login,
      String? remoteHost,
      MqttStatus status = MqttStatus.error,
      NetworkKind? network = NetworkKind.mobile,
    }) async {
      final container = ProviderContainer(
        overrides: [
          remoteHomeProvider.overrideWith((ref, _) async => login),
          connectionsStreamProvider.overrideWith(
            (ref) => Stream.value([_home('c1', remoteHost: remoteHost)]),
          ),
          connectionStatusProvider.overrideWith(
            (ref, _) => Stream.value(status),
          ),
          // The network watcher's reading.
          networkKindProvider.overrideWith((ref) => Stream.value(network)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(gateAtHomeOnlyProvider('c1'), (_, __) {});
      await _settle();
      return container.read(gateAtHomeOnlyProvider('c1'));
    }

    test('on mobile data, without a remote login: At home only', () async {
      expect(await atHomeOnly(), isTrue);
    });

    test(
      "on Wi-Fi (maybe the home's, its hub off): Can't reach the gate",
      () async {
        expect(await atHomeOnly(network: NetworkKind.wifiOrEthernet), isFalse);
      },
    );

    test("a VPN, no network or not read yet: Can't reach the gate", () async {
      for (final n in [NetworkKind.unknown, NetworkKind.none, null]) {
        expect(await atHomeOnly(network: n), isFalse, reason: '$n');
      }
    });

    test('on mobile data but connected (a remote way in): not', () async {
      expect(await atHomeOnly(status: MqttStatus.connected), isFalse);
    });

    test('a remote login or the home\'s own remote address: not', () async {
      expect(
        await atHomeOnly(
          login: RemoteHome(
            homeId: 'h',
            url: 'wss://relay',
            username: 'u',
            password: 'p',
            key: Uint8List(32),
          ),
        ),
        isFalse,
      );
      expect(await atHomeOnly(remoteHost: 'home.example.com'), isFalse);
    });
  });
}
