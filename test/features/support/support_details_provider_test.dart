// supportDetailsProvider's connection line with the relay (help-chat-fixes.md
// A6): the live endpoint says `relay`; a configured relay comes from the
// manager's config, or from the remote-home store when there is no manager.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show homeBaseTopicProvider;
import 'package:zigdash/features/support/support_facts.dart';
import 'package:zigdash/features/support/support_log.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';

final _relay = RemoteHome(
  homeId: 'h1',
  url: 'wss://relay.example/mqtt',
  username: 'u',
  password: 'p',
  key: Uint8List(32),
);

Connection _home() => Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.20',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Repo implements ConnectionRepo {
  @override
  Future<Connection?> getById(String id) async => _home();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Only what the provider reads; not connected, so no Zigbee2MQTT facts.
class _Mgr implements MqttManager {
  _Mgr(this.activeEndpoint, {RemoteHome? relay})
    : config = BrokerConfig(
        id: 'c1',
        host: '192.168.1.20',
        port: 1883,
        protocol: MqttProtocol.tcp,
        relay: relay,
      );

  @override
  final MqttEndpoint? activeEndpoint;

  @override
  final BrokerConfig config;

  @override
  bool get isConnected => false;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Store implements RemoteHomeStore {
  _Store(this.home);
  final RemoteHome? home;
  int reads = 0;

  @override
  Future<RemoteHome?> read(String connectionId) async {
    reads++;
    return home;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<String> _connectionLine({
  required Future<MqttManager> Function() mgr,
  required _Store store,
}) async {
  final c = ProviderContainer(
    overrides: [
      platformFactsProvider.overrideWith(
        (ref) async => (
          appVersion: '3.10.3',
          build: '146',
          os: 'Android 15',
          phone: 'Pixel 8',
        ),
      ),
      supportLogProvider.overrideWithValue(
        SupportLog(read: () async => null, write: (_) async {}),
      ),
      connectionRepoProvider.overrideWithValue(_Repo()),
      mqttManagerProvider.overrideWith((ref, _) => mgr()),
      remoteHomeStoreProvider.overrideWithValue(store),
      homeBaseTopicProvider.overrideWith((ref, _) => null),
    ],
  );
  addTearDown(c.dispose);
  final d = await c.read(
    supportDetailsProvider((
      openedFrom: 'Dashboard',
      connectionId: 'c1',
    )).future,
  );
  return d.format().split('\n').firstWhere((l) => l.startsWith('Connection:'));
}

void main() {
  test('connected through the relay: relay', () async {
    final store = _Store(_relay);
    final line = await _connectionLine(
      mgr: () async => _Mgr(MqttEndpoint.relay, relay: _relay),
      store: store,
    );
    expect(line, 'Connection: relay');
    expect(store.reads, 0);
  });

  test('on the LAN with a relay set up: local line + relay configured', () async {
    final store = _Store(null);
    final line = await _connectionLine(
      mgr: () async => _Mgr(MqttEndpoint.local, relay: _relay),
      store: store,
    );
    expect(
      line,
      'Connection: local · TCP · port 1883 · private address in 192.168.x · relay configured',
    );
    expect(store.reads, 0, reason: "the manager's config decides");
  });

  test(
    'no manager: the remote-home store says the relay is configured',
    () async {
      final store = _Store(_relay);
      final line = await _connectionLine(
        mgr: () async => throw StateError('no manager'),
        store: store,
      );
      expect(line, endsWith('· relay configured'));
      expect(line, isNot(contains('Connection: relay')));
      expect(store.reads, 1);
    },
  );

  test('no manager and no relay stored: no relay words', () async {
    final line = await _connectionLine(
      mgr: () async => throw StateError('no manager'),
      store: _Store(null),
    );
    expect(line, isNot(contains('relay')));
  });
}
