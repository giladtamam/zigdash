import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../features/gates/fake_hub.dart';
import 'engine_view_connected_test.dart' show FakeHubManager, NoHomeRepo;

// docs/design/automation-reliability.md 1.6: the Engine's base topic waits
// for the Home's dashboards to load, never on a Home without any.

final _stamp = DateTime(2026, 12, 6);
final _home = Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.2',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: _stamp,
  updatedAt: _stamp,
);
Dashboard _dashboard(String prefix) => Dashboard(
  id: 'd1',
  connectionId: 'c1',
  name: 'My Home',
  topicPrefix: prefix,
  colorSeed: 0,
  iconCodepoint: 0,
  locked: false,
  sortOrder: 0,
  createdAt: _stamp,
  updatedAt: _stamp,
);

ProviderContainer _container(Stream<List<Dashboard>> dashboards) {
  final c = ProviderContainer(overrides: [
    connectionsStreamProvider.overrideWith((ref) => Stream.value([_home])),
    dashboardsForConnectionProvider.overrideWith((ref, _) => dashboards),
    mqttManagerProvider.overrideWith((ref, _) async => FakeHubManager(MqttStatus.connected)),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('loaded, no dashboards: zigbee2mqtt, without waiting', () async {
    final c = _container(Stream.value(const []));
    final sw = Stopwatch()..start();
    final installer = await c.read(engineInstallerProvider('c1').future);
    expect(installer.base, 'zigbee2mqtt');
    expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('dashboards still loading: their base, once they load', () async {
    final later = StreamController<List<Dashboard>>();
    addTearDown(later.close);
    final c = _container(later.stream);
    final installer = c.read(engineInstallerProvider('c1').future);
    await pumpEventQueue();
    later.add([_dashboard('myz2m')]);
    expect((await installer).base, 'myz2m');
  });

  test('the view follows a base that loads while it waits, with one set of '
      'subscriptions, all released', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final hub = FakeHub();
    final later = StreamController<List<Dashboard>>();
    addTearDown(later.close);
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      connectionRepoProvider.overrideWithValue(NoHomeRepo()),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([_home])),
      dashboardsForConnectionProvider.overrideWith((ref, _) => later.stream),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
    ]);
    final sub = c.listen(engineViewProvider('c1'), (_, __) {});
    await pumpEventQueue();
    later.add([_dashboard('myz2m')]);
    await pumpEventQueue();
    expect(c.read(engineViewProvider('c1')).valueOrNull?.phase, HubEnginePhase.checking);
    expect(hub.refs[EngineTopics.state], 1);
    expect(hub.refs.keys, contains('myz2m/bridge/info'));
    expect(hub.refs['zigbee2mqtt/bridge/info'] ?? 0, 0);
    sub.close();
    c.dispose();
    await pumpEventQueue();
    expect(hub.open, isEmpty);
  });
}
