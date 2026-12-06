import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'engine_view_connected_test.dart' show FakeHubManager;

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
}
