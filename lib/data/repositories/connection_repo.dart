import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/secure_storage.dart';
import '../../mqtt/ha_address.dart';
import '../../core/utils/uuid.dart';
import '../database/fit_name.dart';
import '../database/daos/connection_dao.dart';
import '../database/database.dart';
import '../database/tables/connections.dart';

class ConnectionRepo {
  ConnectionRepo(this._dao, this._secure);
  final ConnectionDao _dao;
  final SecureStore _secure;

  Stream<List<Connection>> watchAll() => _dao.watchAll();
  Future<Connection?> getById(String id) => _dao.getById(id);
  Future<String?> readPassword(String id) => _secure.readPassword(id);

  /// Inserts a new connection and stores its password (if any) in secure storage.
  /// Returns the generated ID.
  Future<String> create({
    required String name,
    required String host,
    required int port,
    required MqttProtocol protocol,
    String? username,
    String? password,
    int keepAliveSeconds = 60,
    bool autoConnect = false,
    String? remoteHost,
    ConnectionTransport? transport,
  }) async {
    final id = newId();
    final now = DateTime.now();
    await _dao.insertRow(
      ConnectionsCompanion.insert(
        id: id,
        name: fitName(name),
        host: host,
        port: port,
        protocol: protocol,
        username: Value(username),
        keepAliveSeconds: Value(keepAliveSeconds),
        autoConnect: Value(autoConnect),
        remoteHost: Value(remoteHost),
        transport: Value(transport ?? ConnectionTransport.mqtt),
        createdAt: now,
        updatedAt: now,
      ),
    );
    if (password != null && password.isNotEmpty) {
      await _secure.writePassword(id, password);
    }
    return id;
  }

  /// Updates an existing connection. Pass [password] = null to keep existing,
  /// or empty string to clear it.
  Future<void> update({
    required String id,
    required String name,
    required String host,
    required int port,
    required MqttProtocol protocol,
    String? username,
    String? password,
    int keepAliveSeconds = 60,
    bool autoConnect = false,
    String? remoteHost,
    ConnectionTransport? transport,
  }) async {
    await _dao.updateById(
      id,
      ConnectionsCompanion(
        name: Value(name),
        host: Value(host),
        port: Value(port),
        protocol: Value(protocol),
        username: Value(username),
        keepAliveSeconds: Value(keepAliveSeconds),
        autoConnect: Value(autoConnect),
        remoteHost: Value(remoteHost),
        // Not passed: the home keeps how it connects (an MQTT form never
        // turns a Home Assistant home back into a broker one).
        transport: Value.absentIfNull(transport),
        updatedAt: Value(DateTime.now()),
      ),
    );
    if (password != null) {
      if (password.isEmpty) {
        await _secure.deletePassword(id);
      } else {
        await _secure.writePassword(id, password);
      }
    }
  }

  /// A home connected through Home Assistant signed in again (2.10.1):
  /// the address it uses and the stored sign-in, nothing else.
  Future<void> setHomeAssistantSignIn(
    String id, {
    required Uri address,
    required String signIn,
  }) async {
    await _dao.updateById(
      id,
      ConnectionsCompanion(
        host: Value(haAddressText(address)),
        port: Value(
          address.hasPort
              ? address.port
              : (address.scheme == 'https' ? 443 : 80),
        ),
        protocol: Value(
          address.scheme == 'https' ? MqttProtocol.wss : MqttProtocol.ws,
        ),
        transport: const Value(ConnectionTransport.homeAssistant),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _secure.writePassword(id, signIn);
  }

  /// The broker login only (People's broker-login guide): the username and
  /// the stored password, nothing else of the home.
  Future<void> setCredentials(
    String id, {
    required String username,
    required String password,
  }) async {
    await _dao.updateById(
      id,
      ConnectionsCompanion(
        username: Value(username),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _secure.writePassword(id, password);
  }

  Future<void> rename(String id, String name) => _dao.updateById(
    id,
    ConnectionsCompanion(name: Value(name), updatedAt: Value(DateTime.now())),
  );

  /// Sets the home's Zigbee2MQTT base topic; null or blank clears it, which
  /// brings back the derivation from its dashboards.
  Future<void> setBaseTopic(String id, String? topic) {
    final t = topic?.trim();
    return _dao.updateById(
      id,
      ConnectionsCompanion(
        z2mBaseTopic: Value(t == null || t.isEmpty ? null : t),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) async {
    await _dao.deleteById(id);
    await _secure.deletePassword(id);
  }
}

final connectionRepoProvider = Provider<ConnectionRepo>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final secure = ref.watch(secureStorageProvider);
  return ConnectionRepo(ConnectionDao(db), secure);
});

final connectionsStreamProvider = StreamProvider<List<Connection>>((ref) {
  return ref.watch(connectionRepoProvider).watchAll();
});

/// One stored home, following the stored homes: an edited home (its address,
/// or broker instead of Zigbee2MQTT's page) used to stay as it was first read
/// until ZigDash restarted, and so did everything that follows its connection
/// type, the remote door among them. Only this home's own row is watched, so
/// another home's change rebuilds nothing here; before the list has it (or
/// where a test's list never comes) the row is read once.
final connectionByIdProvider = FutureProvider.family<Connection?, String>((
  ref,
  id,
) {
  final listed = ref.watch(
    connectionsStreamProvider.select((all) {
      for (final c in all.valueOrNull ?? const <Connection>[]) {
        if (c.id == id) return c;
      }
      return null;
    }),
  );
  if (listed != null) return listed;
  return ref.watch(connectionRepoProvider).getById(id);
});
