import 'dart:convert';

import 'package:flutter/painting.dart' show Color, HSVColor;

import '../../data/database/tables/panels.dart';
import '../../data/repositories/panel_repo.dart';
import '../../data/repositories/section_repo.dart';
import '../../l10n/app_localizations.dart';
import '../../mqtt/mqtt_manager.dart';
import '../devices/device_tiles.dart';
import '../discovery/models/z2m_device.dart';
import '../panels/models/panel_config.dart';

/// The demo home's devices (docs/design/dashboard-1.12.md §9): one of each
/// class, in the sections setup would make, with values that look like a
/// lived-in home. The demo never connects; [DemoHub] answers its taps.
const demoBase = 'zigbee2mqtt';

/// Messages carrying this generation are demo values: shown as current,
/// never as last known.
const demoGeneration = -2;

Map<String, Object?> _binary(String p, {int access = 1, Object on = true, Object off = false}) =>
    {'type': 'binary', 'name': p, 'property': p, 'access': access, 'value_on': on, 'value_off': off};
Map<String, Object?> _numeric(String p, String unit, {String? category}) =>
    {'type': 'numeric', 'name': p, 'property': p, 'access': 1, 'unit': unit, 'category': ?category};
Map<String, Object?> _light({bool color = false}) => {
      'type': 'light',
      'features': [
        {..._binary('state', access: 7, on: 'ON', off: 'OFF'), 'value_toggle': 'TOGGLE'},
        {'type': 'numeric', 'name': 'brightness', 'property': 'brightness', 'access': 7, 'value_min': 0, 'value_max': 254},
        if (color) ...[
          {'type': 'numeric', 'name': 'color_temp', 'property': 'color_temp', 'access': 7, 'value_min': 142, 'value_max': 500},
          {'type': 'composite', 'name': 'color_xy', 'property': 'color', 'access': 7},
        ],
      ],
    };
final _battery = _numeric('battery', '%', category: 'diagnostic');

typedef _DemoDevice = ({
  String name,
  int group, // 0 lights, 1 switches and covers, 2 sensors
  List<Object?> exposes,
  Map<String, Object?> state,
});

final List<_DemoDevice> _devices = [
  (name: 'Desk lamp', group: 0, exposes: [_light()], state: {'state': 'ON', 'brightness': 178}),
  (
    name: 'Living room bulb',
    group: 0,
    exposes: [_light(color: true)],
    state: {'state': 'ON', 'brightness': 254, 'color_mode': 'color_temp', 'color_temp': 454},
  ),
  (
    name: 'Kitchen plug',
    group: 1,
    exposes: [
      {'type': 'switch', 'features': [_binary('state', access: 7, on: 'ON', off: 'OFF')]},
      _numeric('power', 'W'),
    ],
    state: {'state': 'ON', 'power': 42},
  ),
  (
    name: 'Bedroom blinds',
    group: 1,
    exposes: [
      {
        'type': 'cover',
        'features': [
          {'type': 'enum', 'name': 'state', 'property': 'state', 'access': 3},
          {'type': 'numeric', 'name': 'position', 'property': 'position', 'access': 7},
        ],
      },
    ],
    state: {'state': 'OPEN', 'position': 70},
  ),
  (
    name: 'Living room',
    group: 2,
    exposes: [_numeric('temperature', '°C'), _numeric('humidity', '%'), _battery],
    state: {'temperature': 21.4, 'humidity': 48, 'battery': 87},
  ),
  (name: 'Front door', group: 2, exposes: [_binary('contact', on: false, off: true), _battery], state: {'contact': true, 'battery': 15}),
  (name: 'Hallway motion', group: 2, exposes: [_binary('occupancy'), _battery], state: {'occupancy': false, 'battery': 64}),
  (name: 'Laundry leak', group: 2, exposes: [_binary('water_leak'), _battery], state: {'water_leak': false, 'battery': 78}),
];

/// A demo device's topic. Zigbee2MQTT friendly names may hold spaces, and
/// the demo uses them, so the Devices tab reads "Front door".
String _topic(String name) => '$demoBase/$name';

/// The topic demo homes made before 2.0 used ("front_door"). Their tiles
/// still subscribe to it, so the demo keeps publishing values there too.
String _legacyTopic(String name) =>
    '$demoBase/${name.toLowerCase().replaceAll(' ', '_')}';

String _ieee(int order) => '0xdemo${order.toString().padLeft(12, '0')}';

/// Creates the demo dashboard's sections and device tiles.
Future<void> seedDemoDashboard({
  required String dashboardId,
  required SectionRepo sections,
  required PanelRepo panels,
  required AppLocalizations l10n,
}) async {
  final sectionIds = [
    await sections.create(dashboardId: dashboardId, name: l10n.sectionLights),
    await sections.create(
        dashboardId: dashboardId, name: l10n.sectionSwitchesCovers, sortOrder: 1),
    await sections.create(
        dashboardId: dashboardId, name: l10n.sectionSensors, sortOrder: 2),
  ];
  var order = 0;
  for (final d in _devices) {
    final friendly = _topic(d.name).substring(demoBase.length + 1);
    await createDeviceTile(
      panels,
      dashboardId: dashboardId,
      base: demoBase,
      device: Z2mDevice(
        friendlyName: friendly,
        type: 'EndDevice',
        ieeeAddress: _ieee(order),
        rawExposes: d.exposes,
      ),
      name: d.name,
      sectionId: sectionIds[d.group],
      sortOrder: order++,
    );
  }
  await panels.create(
    dashboardId: dashboardId,
    name: 'Kitchen plug power',
    type: PanelType.reading,
    topic: '',
    subscribeTopic: '',
    topicPrefixOverride: _topic('Kitchen plug'),
    sortOrder: order,
    sectionId: sectionIds[2],
    config: const ReadingConfig(jsonPath: 'power', unit: 'W'),
  );
  // A gauge on the climate sensor's humidity, so the demo shows one.
  await panels.create(
    dashboardId: dashboardId,
    name: 'Living room humidity',
    type: PanelType.reading,
    topic: '',
    subscribeTopic: '',
    topicPrefixOverride: _topic('Living room'),
    sortOrder: order + 1,
    sectionId: sectionIds[2],
    config: const ReadingConfig(
      jsonPath: 'humidity',
      unit: '%',
      style: ReadingStyle.gauge,
      min: 0,
      max: 100,
      bands: [GaugeBand(from: 30, to: 60, tone: GaugeTone.good)],
    ),
  );
}

/// The demo's device states, as current values for its tiles, and the
/// bridge's device list, so the Devices tab and device pages have the demo
/// devices too.
List<MqttRxMessage> demoValues(DateTime now) {
  MqttRxMessage message(String topic, Object payload) =>
      _message(topic, json.encode(payload), now);
  return [
    for (final d in _devices) ...[
      message(_topic(d.name), d.state),
      message(_legacyTopic(d.name), d.state),
      message('${_topic(d.name)}/availability', {'state': 'online'}),
    ],
    // Availability on, so the Devices tab shows every device online.
    message('$demoBase/bridge/info', {
      'config': {
        'availability': {'enabled': true},
      },
    }),
    message('$demoBase/bridge/devices', [
      for (final (i, d) in _devices.indexed)
        {
          'friendly_name': _topic(d.name).substring(demoBase.length + 1),
          'ieee_address': _ieee(i),
          'type': d.group == 2 ? 'EndDevice' : 'Router',
          'supported': true,
          'interview_completed': true,
          'power_source': d.group == 2 ? 'Battery' : 'Mains (single phase)',
          'definition': {'exposes': d.exposes},
        },
    ]),
  ];
}

MqttRxMessage _message(String topic, String payload, DateTime now) =>
    MqttRxMessage(
      topic: topic,
      payload: payload,
      receivedAt: now,
      connectionGeneration: demoGeneration,
    );

/// The demo home's hub, in memory: a command changes the device's state, and
/// the state comes back as Zigbee2MQTT would send it
/// (docs/design/demo-home-taps.md). Starts from [demoValues]' states and
/// lasts as long as the demo's manager, so the next app start begins with
/// the same home again.
class DemoHub {
  /// Each device's state by name: copies, so two hubs share nothing.
  final _states = {
    for (final d in _devices) d.name: {...d.state},
  };

  static final _byTopic = {
    for (final d in _devices) ...{_topic(d.name): d, _legacyTopic(d.name): d},
  };

  /// `<device>/set`, `<device>/get` and their `/<property>` forms.
  static final _command = RegExp(r'^(.+?)/(set|get)(?:/(.+))?$');

  /// What comes back for [payload] sent to [topic]: the demo's pretend hub.
  List<MqttRxMessage> answer(String topic, String payload, DateTime now) {
    // Nobody here pairs or renames, and nothing plays the Engine: gates,
    // alerts, history, People and Chat all talk under zigdash/.
    if (topic.contains('/bridge/') || topic.startsWith('zigdash/')) {
      return const [];
    }
    final command = _command.firstMatch(topic);
    final device = _byTopic[command?[1]];
    // No demo device's: a broker hands it to whoever listens.
    if (command == null || device == null) {
      return [_message(topic, payload, now)];
    }
    final state = _states[device.name]!;
    if (command[2] == 'set') _set(device, state, _wanted(command[3], payload));
    final report = json.encode(state);
    return [
      _message(_topic(device.name), report, now),
      _message(_legacyTopic(device.name), report, now),
    ];
  }

  /// [payload] as Zigbee2MQTT reads it: an object, one [property]'s value,
  /// or a plain word for the state.
  static Map<String, Object?> _wanted(String? property, String payload) {
    Object? value;
    try {
      value = json.decode(payload);
    } on FormatException {
      value = payload;
    }
    if (property != null) return {property: value};
    return switch (value) {
      final Map<String, Object?> all => all,
      final String word => {'state': word},
      _ => const {},
    };
  }

  /// A device takes only what its kind can do; a sensor takes nothing.
  static void _set(
    _DemoDevice device,
    Map<String, Object?> state,
    Map<String, Object?> wanted,
  ) {
    final word = '${wanted['state']}'.trim().toUpperCase();
    final on = switch (word) {
      'ON' => true,
      'OFF' => false,
      'TOGGLE' => state['state'] != 'ON',
      _ => state['state'] == 'ON',
    };
    switch ((device.exposes.first as Map)['type']) {
      case 'light':
        // Brightness turns a lamp on, and 0 turns it off; the last one
        // above 0 stays for the next ON. An OFF beside it always wins.
        final brightness = _number(wanted['brightness'], 0, 254);
        if (brightness != null && brightness > 0) {
          state['brightness'] = brightness;
        }
        final lit = word == 'OFF' || brightness == null ? on : brightness > 0;
        state['state'] = lit ? 'ON' : 'OFF';
        // White and colour replace each other; neither turns a lamp on.
        if (!state.containsKey('color_mode')) return;
        final white = _number(wanted['color_temp'], 142, 500);
        if (white != null) {
          state
            ..remove('color')
            ..addAll({'color_mode': 'color_temp', 'color_temp': white});
        }
        final color = _hueAndSaturation(wanted['color']);
        if (color != null) {
          state
            ..remove('color_temp')
            ..addAll({'color_mode': 'hs', 'color': color});
        }
      case 'switch':
        state['state'] = on ? 'ON' : 'OFF';
        state['power'] = on ? device.state['power'] : 0;
      case 'cover':
        final position =
            _number(wanted['position'], 0, 100) ??
            switch (word) {
              'OPEN' => 100,
              'CLOSE' => 0,
              _ => null, // STOP, too: nothing is moving
            };
        if (position == null) return;
        state['position'] = position;
        state['state'] = position > 0 ? 'OPEN' : 'CLOSE';
    }
  }

  /// [value], a number or a number as text, at most at the end of its
  /// range; null for anything else.
  static int? _number(Object? value, int min, int max) {
    final n = value is num ? value : num.tryParse('$value');
    return n == null || n.isNaN ? null : n.clamp(min, max).round();
  }

  static final _hex = RegExp(r'^#?([0-9a-f]{6})$', caseSensitive: false);

  /// A colour as the app sends it (`{"hex": "#ff6060"}`) or as the lamp
  /// itself reports it, not rounded: the app's colour buttons light up only
  /// on an exact match.
  static Map<String, Object?>? _hueAndSaturation(Object? color) {
    if (color is! Map) return null;
    if ((color['hue'], color['saturation']) case (
      final num hue,
      final num saturation,
    )) {
      return {
        'hue': hue.clamp(0, 360),
        'saturation': saturation.clamp(0, 100),
      };
    }
    final hex = _hex.firstMatch('${color['hex']}')?[1];
    if (hex == null) return null;
    final hsv = HSVColor.fromColor(Color(int.parse('ff$hex', radix: 16)));
    return {'hue': hsv.hue, 'saturation': hsv.saturation * 100};
  }
}
