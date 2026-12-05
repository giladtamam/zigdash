import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/daos/connection_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';

/// In-memory SecureStore stub (no platform channel in unit tests).
class _MemSecure implements SecureStore {
  final m = <String, String>{};
  @override
  Future<void> writePassword(String id, String pw) async => m[id] = pw;
  @override
  Future<String?> readPassword(String id) async => m[id];
  @override
  Future<void> deletePassword(String id) async => m.remove(id);
}

void main() {
  test(
    'setCredentials writes the username and password, nothing else',
    () async {
      final db = AppDatabase.test(NativeDatabase.memory());
      addTearDown(db.close);
      final secure = _MemSecure();
      final repo = ConnectionRepo(ConnectionDao(db), secure);
      final id = await repo.create(
        name: 'home',
        host: '192.168.1.64',
        port: 1883,
        protocol: MqttProtocol.tcp,
        remoteHost: 'hub.example',
        keepAliveSeconds: 30,
      );

      await repo.setCredentials(
        id,
        username: 'zigdash',
        password: ' p{value} ',
      );

      final row = (await repo.getById(id))!;
      expect(row.username, 'zigdash');
      expect(await repo.readPassword(id), ' p{value} ');
      expect(row.name, 'home');
      expect(row.host, '192.168.1.64');
      expect(row.remoteHost, 'hub.example');
      expect(row.keepAliveSeconds, 30);
      expect(row.protocol, MqttProtocol.tcp);
    },
  );
}
