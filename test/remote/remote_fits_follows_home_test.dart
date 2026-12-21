import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/daos/connection_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/remote/remote_setup.dart';

class _MemSecure implements SecureStore {
  final _m = <String, String>{};
  @override
  Future<void> writePassword(String id, String pw) async => _m[id] = pw;
  @override
  Future<String?> readPassword(String id) async => _m[id];
  @override
  Future<void> deletePassword(String id) async => _m.remove(id);
}

// Found on a test phone, 2026-12-21: a home moved from Zigbee2MQTT's page to
// its broker showed no remote door until ZigDash was closed and opened. The
// stored home was read once and kept.

void main() {
  test('a home edited from the page to its broker fits remote control without a restart', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ConnectionRepo(ConnectionDao(db), _MemSecure());
    final c = ProviderContainer(overrides: [connectionRepoProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);

    final id = await repo.create(
      name: 'My Home', host: '192.168.1.5', port: 8080,
      protocol: MqttProtocol.tcp, transport: ConnectionTransport.z2mPage,
    );
    // Held for the whole test, as the dashboard holds it.
    final fits = <bool>[];
    c.listen(remoteFitsProvider(id), (_, v) => fits.add(v), fireImmediately: true);
    await c.read(connectionByIdProvider(id).future);
    await pumpEventQueue();
    expect(c.read(remoteFitsProvider(id)), isFalse);

    await repo.update(
      id: id, name: 'My Home', host: '192.168.1.5', port: 1883,
      protocol: MqttProtocol.tcp, transport: ConnectionTransport.mqtt,
    );
    await pumpEventQueue();
    await c.read(connectionByIdProvider(id).future);
    await pumpEventQueue();
    expect(c.read(remoteFitsProvider(id)), isTrue);
    // Never back to "does not fit" while it re-reads.
    expect(fits.last, isTrue);
  });

  test('a home asked for before it is stored is found once it is', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ConnectionRepo(ConnectionDao(db), _MemSecure());
    final c = ProviderContainer(overrides: [connectionRepoProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final t = DateTime(2026, 12, 21);
    c.listen(connectionByIdProvider('later'), (_, __) {});
    expect(await c.read(connectionByIdProvider('later').future), isNull);
    await db.into(db.connections).insert(ConnectionsCompanion.insert(
        id: 'later', name: 'Home', host: '192.168.1.5', port: 1883,
        protocol: MqttProtocol.tcp, createdAt: t, updatedAt: t));
    await pumpEventQueue();
    expect((await c.read(connectionByIdProvider('later').future))?.id, 'later');
  });
}
