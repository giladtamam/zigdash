import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/onboarding/demo_service.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';

/// Devices and a provider scope for the device page's tests
/// (docs/design/device-page-by-kind.md).

const _switch = {
  'type': 'switch',
  'features': [
    {
      'type': 'binary',
      'name': 'state',
      'property': 'state',
      'access': 7,
      'value_on': 'ON',
      'value_off': 'OFF',
      'value_toggle': 'TOGGLE',
    },
  ],
};

Map<String, Object?> _number(String property, String unit, {int access = 5}) =>
    {
      'type': 'numeric',
      'name': property,
      'property': property,
      'access': access,
      'unit': unit,
    };

/// A plug with a power reading.
final heaterPlug = Z2mDevice(
  friendlyName: 'Heater plug',
  type: 'Router',
  ieeeAddress: '0x60',
  powerSource: 'Mains (single phase)',
  rawExposes: [_switch, _number('power', 'W')],
);

/// A second plug, the same kind.
final lampPlug = Z2mDevice(
  friendlyName: 'Lamp plug',
  type: 'Router',
  ieeeAddress: '0x61',
  powerSource: 'Mains (single phase)',
  rawExposes: [_switch, _number('power', 'W')],
);

/// A climate sensor.
final climateSensor = Z2mDevice(
  friendlyName: 'Bedroom climate',
  type: 'EndDevice',
  ieeeAddress: '0x70',
  powerSource: 'Battery',
  rawExposes: [
    _number('temperature', '°C', access: 1),
    _number('humidity', '%', access: 1),
    _number('battery', '%', access: 1),
  ],
);

/// A relay with nothing but its switch, as a gate's relay.
final plainRelay = Z2mDevice(
  friendlyName: 'Gate relay',
  type: 'Router',
  ieeeAddress: '0x04',
  powerSource: 'Mains (single phase)',
  rawExposes: const [_switch],
);

/// The Home's gates with [plainRelay] marked as a gate.
HomeGates relayIsAGate() => HomeGates({
  '0x04': GateEntry.parse(
    '0x04',
    '{"v":1,"rev":1,"name":"Gate","input":"step"}',
  )!,
});

/// A connection row for Home `c1`: a real one, or the demo's.
Connection homeRow({bool demo = false}) => Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'Home',
  host: demo ? demoHost : '192.168.1.2',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// Records what the app sends.
class RecordingSink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];

  /// The `feature_used` events for the device page, as their props.
  List<Map<String, String>> get devicePages => [
    for (final (name, props) in sent)
      if (name == 'feature_used' && props['feature'] == 'device_page') props,
  ];

  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

/// Preferences with usage data agreed to.
Future<SharedPreferences> consentingPrefs([
  Map<String, Object> more = const {},
]) async {
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...more});
  return SharedPreferences.getInstance();
}

/// What the device page and the Devices list read, for Home `c1` holding
/// [devices], none of which has reported yet. [home] is its connection row
/// (null: not found), or [homeOf] gives a row per Home id; [devicesLater]
/// replaces the device list when a test changes it later.
List<Override> devicePageOverrides({
  required SharedPreferences prefs,
  required AnalyticsSink sink,
  required List<Z2mDevice> devices,
  Stream<List<Z2mDevice>>? devicesLater,
  Connection? home,
  Connection? Function(String id)? homeOf,
  HomeGates? gates,
}) {
  final db = AppDatabase.test(NativeDatabase.memory());
  final homeGates = gates ?? HomeGates();
  return [
    sharedPreferencesProvider.overrideWithValue(prefs),
    analyticsAvailableProvider.overrideWithValue(true),
    analyticsSinkProvider.overrideWithValue(sink),
    appDatabaseProvider.overrideWith((ref) {
      ref.onDispose(db.close);
      return db;
    }),
    connectionsStreamProvider.overrideWith(
      (ref) => Stream.value([?home]),
    ),
    connectionByIdProvider.overrideWith(
      (ref, id) async => homeOf == null ? home : homeOf(id),
    ),
    homeBaseTopicProvider.overrideWith((ref, _) => null),
    homeGateGuardProvider.overrideWith(
      (ref, _) async => HomeGateGuard.fixed(homeGates),
    ),
    homeGatesProvider.overrideWith(
      (ref, _) => Stream.value(HomeGatesView(homeGates, const {})),
    ),
    dashboardsForConnectionProvider.overrideWith(
      (ref, _) => Stream.value(const <Dashboard>[]),
    ),
    sectionsForDashboardProvider.overrideWith(
      (ref, _) => Stream.value(const <Section>[]),
    ),
    panelsForDashboardProvider.overrideWith(
      (ref, _) => Stream.value(const <Panel>[]),
    ),
    bridgeDevicesStreamProvider.overrideWith(
      (ref, _) => devicesLater ?? Stream.value(devices),
    ),
    deviceHealthProvider.overrideWith(
      (ref, _) => Stream.value(deviceHealthFrom(devices, states: const {})),
    ),
    availabilityConfigProvider.overrideWith(
      (ref, _) => Stream.value(AvailabilityConfig.unknown),
    ),
    linkedIeeesProvider.overrideWith((ref, _) => Stream.value(const <String>{})),
    deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
    unassignedDevicesProvider.overrideWith(
      (ref, _) => const AsyncValue.data(<Z2mDevice>[]),
    ),
  ];
}
