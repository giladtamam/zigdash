import 'dart:async';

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

void main() {
  test('a home whose address changes while it is being read gets one manager, '
      'the new one', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final lastKnown = LastKnownDb.test(NativeDatabase.memory());
    addTearDown(lastKnown.close);
    final passwords = _SlowStore();
    final registry = _Registry();
    final c = ProviderContainer(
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
    final homes = c.read(connectionRepoProvider);
    final home = await homes.create(
      name: 'Cabin',
      host: 'demo.local',
      port: 1883,
      protocol: MqttProtocol.tcp,
    );

    c.listen(mqttManagerProvider(home), (_, _) {});
    await passwords.asked.future;
    // Nothing answers on port 1.
    await homes.update(
      id: home,
      name: 'Cabin',
      host: '127.0.0.1',
      port: 1,
      protocol: MqttProtocol.tcp,
    );
    c.invalidate(mqttManagerProvider(home));
    final manager = await c.read(mqttManagerProvider(home).future);
    passwords.answer.complete(null);
    await pumpEventQueue();

    expect(registry.live.map((m) => m.config.host), ['127.0.0.1']);
    expect(registry.live.single, same(manager));
    expect(registry.hasPretendHub(home), isFalse);
  });
}
