import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/last_known/last_known_db.dart';
import 'package:zigdash/data/last_known/last_known_store.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// A password store that lets its first reader wait for [answer].
class _SlowStore extends SecureStore {
  _SlowStore() : super(const FlutterSecureStorage());

  final asked = Completer<void>();
  final answer = Completer<String?>();

  @override
  Future<String?> readPassword(String connectionId) {
    if (asked.isCompleted) return Future.value();
    asked.complete();
    return answer.future;
  }
}

class _Registry extends MqttManagerRegistry {
  final live = <MqttManager>[];

  @override
  void register(MqttManager manager) {
    live.add(manager);
    super.register(manager);
  }

  @override
  void unregister(MqttManager manager) {
    live.remove(manager);
    super.unregister(manager);
  }
}

/// A broker that takes anyone; [connected] is how many clients it has now.
class _Broker {
  _Broker._(this._server) {
    _server.listen((socket) {
      var here = false;
      void gone() {
        if (here) connected--;
        here = false;
        socket.destroy();
      }

      socket.listen(
        (bytes) {
          if (here || bytes.first != 0x10) return;
          here = true;
          connected++;
          socket.add([0x20, 0x02, 0x00, 0x00]);
        },
        onDone: gone,
        onError: (_) => gone(),
      );
    });
  }

  static Future<_Broker> start() async =>
      _Broker._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _server;
  int get port => _server.port;
  int connected = 0;
  Future<void> close() => _server.close();
}

void main() {
  late _Broker broker;
  late _SlowStore passwords;
  late _Registry registry;
  late ProviderContainer c;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final lastKnown = LastKnownDb.test(NativeDatabase.memory());
    addTearDown(lastKnown.close);
    broker = await _Broker.start();
    addTearDown(broker.close);
    passwords = _SlowStore();
    registry = _Registry();
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        lastKnownStoreProvider.overrideWithValue(
          LastKnownStore(() => lastKnown),
        ),
        secureStorageProvider.overrideWithValue(passwords),
        mqttManagerRegistryProvider.overrideWithValue(registry),
      ],
    );
    addTearDown(c.dispose);
  });

  /// Changes a home at [host] into one at [broker] while the app still reads
  /// it, and returns its manager once that is connected.
  Future<MqttManager> changedWhileRead({required String host}) async {
    final homes = c.read(connectionRepoProvider);
    final home = await homes.create(
      name: 'Cabin',
      host: host,
      port: broker.port,
      protocol: MqttProtocol.tcp,
    );
    c.listen(mqttManagerProvider(home), (_, _) {});
    final waiting = c.read(mqttManagerProvider(home).future);
    await passwords.asked.future;
    await homes.update(
      id: home,
      name: 'Cabin',
      host: '127.0.0.1',
      port: broker.port,
      protocol: MqttProtocol.tcp,
      username: 'new',
    );
    c.invalidate(mqttManagerProvider(home));
    final manager = await c.read(mqttManagerProvider(home).future);
    passwords.answer.complete(null);
    expect(await waiting, same(manager), reason: 'asked for before the change');
    await manager.status$.firstWhere((s) => s == MqttStatus.connected);
    await pumpEventQueue();
    expect(c.read(mqttManagerProvider(home)).requireValue, same(manager));
    return manager;
  }

  test(
    'a home changed while it is being read connects once, as changed',
    () async {
      final manager = await changedWhileRead(host: '127.0.0.1');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(broker.connected, 1);
      expect(registry.live, [same(manager)]);
      expect(manager.config.username, 'new');
    },
  );

  test('the demo changed into a real home then stops pretending', () async {
    final manager = await changedWhileRead(host: 'demo.local');
    expect(registry.live, [same(manager)]);
    expect(registry.hasPretendHub(manager.config.id), isFalse);
  });
}
