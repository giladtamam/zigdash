import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/dashboards/wall_sensors.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_state_refresher.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../gates/fake_hub.dart';

/// Devices whose Zigbee2MQTT name has a "/" in it get their state in the
/// Devices list, scenes and the wall display (docs/design/slash-names.md).

const _base = 'zigbee2mqtt';
const _args = (connectionId: 'c1', base: _base);

/// [FakeHub] with the manager's starting replay: [stored] stands in for
/// this session's and last session's messages ([MqttManager.latestUnder]).
class _Hub extends FakeHub {
  final stored = <MqttRxMessage>[];

  @override
  List<MqttRxMessage> latestUnder(String prefix) => [
    for (final m in stored)
      if (m.topic.startsWith(prefix)) m,
  ];
}

/// The real refresher, whose requests read as sent 20 s ago: past the
/// 15 s after which an unanswered device reads "Not responding", with no
/// clock to move. It still asks only what the app asks (never a sensor).
class _AskedEarlier extends DeviceStateRefresher {
  _AskedEarlier(super.mgr) : super(spacing: Duration.zero);

  @override
  DateTime? askedAt(String stateTopic) =>
      super.askedAt(stateTopic)?.subtract(const Duration(seconds: 20));
}

Map<String, Object?> _relay(String name, String ieee) => {
  'friendly_name': name,
  'ieee_address': ieee,
  'type': 'Router',
  'supported': true,
  'definition': {
    'exposes': [
      {
        'type': 'switch',
        'features': [
          {
            'type': 'binary',
            'name': 'state',
            'property': 'state',
            'access': 7,
            'value_on': 'ON',
            'value_off': 'OFF',
          },
        ],
      },
    ],
  },
};

Map<String, Object?> _sensor(String name, String ieee) => {
  'friendly_name': name,
  'ieee_address': ieee,
  'type': 'EndDevice',
  'supported': true,
  'definition': {
    'exposes': [
      {
        'type': 'numeric',
        'name': 'temperature',
        'property': 'temperature',
        'access': 1,
        'unit': '°C',
      },
    ],
  },
};

final _devices = [
  _relay('Desk relay', '0x01'),
  _relay('kitchen/relay', '0x02'),
  _sensor('Hall sensor', '0x03'),
  _sensor('kitchen/sensor', '0x04'),
];

(_Hub, ProviderContainer) _start({
  bool availability = false,
  void Function(_Hub hub)? before,
}) {
  final hub = _Hub();
  hub.retained['$_base/bridge/devices'] = jsonEncode(_devices);
  if (availability) {
    hub.retained['$_base/bridge/info'] = jsonEncode({
      'config': {
        'availability': {'enabled': true},
      },
    });
  }
  before?.call(hub);
  final container = ProviderContainer(
    overrides: [
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      deviceStateRefresherProvider.overrideWith(
        (ref, _) async => _AskedEarlier(hub),
      ),
    ],
  );
  addTearDown(container.dispose);
  return (hub, container);
}

Map<String, DeviceHealth> _rows(ProviderContainer c) => {
  for (final h in c.read(deviceHealthProvider(_args)).valueOrNull ?? [])
    h.friendlyName: h,
};

/// Lets the fake broker's acks, its retained messages and the providers'
/// async steps run.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

/// Past the 16 s timers the list sets after asking, so none is left over.
Future<void> _end(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 17));

void main() {
  group('the Devices list', () {
    testWidgets('a "/" name gets its state, and its relay stops reading '
        'Not responding', (tester) async {
      final (hub, c) = _start();
      final sub = c.listen(deviceHealthProvider(_args), (_, _) {});
      addTearDown(sub.close);
      await _settle(tester);
      // Past the 15 s: the list looks again at who never answered.
      await tester.pump(const Duration(seconds: 17));

      // Only the relays were asked; a sensor reports by itself.
      expect(hub.published.map((p) => p.$1).toSet(), {
        '$_base/Desk relay/get',
        '$_base/kitchen/relay/get',
      });
      var rows = _rows(c);
      expect(rows.keys, hasLength(4));
      expect(rows['Desk relay']!.notResponding, isTrue);
      expect(rows['kitchen/relay']!.notResponding, isTrue);
      expect(rows['Hall sensor']!.notResponding, isFalse);
      expect(rows['kitchen/sensor']!.notResponding, isFalse);

      hub.send('$_base/Desk relay', {'state': 'ON'});
      hub.send('$_base/kitchen/relay', {'state': 'ON'});
      hub.send('$_base/Hall sensor', {'temperature': 21.5});
      hub.send('$_base/kitchen/sensor', {'temperature': 22.5});
      await _settle(tester);

      rows = _rows(c);
      expect(rows['Desk relay']!.state, {'state': 'ON'});
      expect(rows['kitchen/relay']!.state, {'state': 'ON'});
      expect(rows['kitchen/relay']!.notResponding, isFalse);
      expect(rows['Hall sensor']!.state, {'temperature': 21.5});
      expect(rows['kitchen/sensor']!.state, {'temperature': 22.5});
      for (final r in rows.values) {
        expect(r.notResponding, isFalse, reason: r.friendlyName);
        expect(r.stale, isFalse, reason: r.friendlyName);
      }

      // A cleared retained topic (empty payload) is no report.
      hub.send('$_base/kitchen/relay', '');
      await _settle(tester);
      expect(_rows(c)['kitchen/relay']!.state, {'state': 'ON'});
      await _end(tester);
    });

    testWidgets("a \"/\" name's availability still counts", (tester) async {
      final (hub, c) = _start(availability: true);
      final sub = c.listen(deviceHealthProvider(_args), (_, _) {});
      addTearDown(sub.close);
      await _settle(tester);

      hub.send('$_base/kitchen/relay/availability', {'state': 'offline'});
      hub.send('$_base/kitchen/relay', {'state': 'OFF'});
      await _settle(tester);

      final relay = _rows(c)['kitchen/relay']!;
      expect(relay.offline, isTrue);
      expect(relay.state, {'state': 'OFF'});
      expect(_rows(c)['Desk relay']!.online, isNull);
      await _end(tester);
    });

    testWidgets("a \"/\" name's saved state comes back, marked stale until "
        'it reports', (tester) async {
      final (hub, c) = _start(
        before: (hub) => hub.stored.addAll([
          // Saved in an earlier session (generation -1).
          MqttRxMessage(
            topic: '$_base/kitchen/sensor',
            payload: '{"temperature":19}',
            receivedAt: DateTime(2026, 12, 18),
            connectionGeneration: -1,
          ),
        ]),
      );
      final sub = c.listen(deviceHealthProvider(_args), (_, _) {});
      addTearDown(sub.close);
      await _settle(tester);

      var sensor = _rows(c)['kitchen/sensor']!;
      expect(sensor.state, {'temperature': 19});
      expect(sensor.stale, isTrue);

      hub.send('$_base/kitchen/sensor', {'temperature': 20});
      await _settle(tester);
      sensor = _rows(c)['kitchen/sensor']!;
      expect(sensor.state, {'temperature': 20});
      expect(sensor.stale, isFalse);
      await _end(tester);
    });
  });

  group('scenes', () {
    testWidgets('take a "/" name\'s state, never requests, availability or '
        'the bridge', (tester) async {
      final (hub, c) = _start();
      final sub = c.listen(deviceStatesProvider(_args), (_, _) {});
      addTearDown(sub.close);
      await _settle(tester);

      hub.send('$_base/kitchen/relay', {'state': 'ON'});
      hub.send('$_base/bridge_lamp', {'state': 'OFF'});
      hub.send('$_base/kitchen/relay/set', {'state': 'OFF'});
      hub.send('$_base/kitchen/relay/get', {'state': ''});
      hub.send('$_base/kitchen/relay/set/state', 'OFF');
      hub.send('$_base/kitchen/relay/availability', {'state': 'online'});
      hub.send('$_base/bridge/info', {'version': '2.14.4'});
      // attribute_and_json: the JSON, then each attribute on its own.
      hub.send('$_base/lamp', {'state': 'ON', 'brightness': 120});
      hub.send('$_base/lamp/state', 'ON');
      await _settle(tester);

      final states = c.read(deviceStatesProvider(_args)).valueOrNull!;
      expect(states['kitchen/relay'], '{"state":"ON"}');
      expect(states['bridge_lamp'], '{"state":"OFF"}');
      expect(states['lamp'], '{"state":"ON","brightness":120}');
      expect(states['lamp/state'], 'ON');
      // Nothing else: no request, availability or bridge topic.
      expect(states.keys.toSet(), {
        'kitchen/relay',
        'bridge_lamp',
        'lamp',
        'lamp/state',
      });
      await _end(tester);
    });
  });

  group('the wall display', () {
    testWidgets('hears a "/" motion sensor by its full name, and nothing '
        'that is not a report', (tester) async {
      final (hub, c) = _start();
      final heard = <WallStateEvent>[];
      final sub = c.listen(
        wallStateEventsProvider((connectionId: 'c1', base: _base)),
        (_, next) {
          final e = next.valueOrNull;
          if (e != null) heard.add(e);
        },
      );
      addTearDown(sub.close);
      await _settle(tester);

      hub.send('$_base/hall/motion', {'occupancy': true});
      hub.send('$_base/hall/motion/set', {'occupancy_timeout': 60});
      hub.send('$_base/hall/motion/availability', {'state': 'online'});
      hub.send('$_base/leak/water_leak', 'true');
      hub.send('$_base/bridge/info', {'version': '2.14.4'});
      hub.send('$_base/lamp/color', {'x': 0.3, 'y': 0.3});
      await _settle(tester);

      expect(heard.map((e) => e.name).toList(), ['hall/motion', 'lamp/color']);
      expect(wakesFor(heard.first.state), isTrue);
      expect(wakesFor(heard.last.state), isFalse);
      expect(alarmsIn(heard.last.state), isEmpty);
      await _end(tester);
    });
  });
}
