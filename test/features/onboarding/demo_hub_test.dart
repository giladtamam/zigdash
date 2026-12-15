import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/device_state.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/onboarding/demo_home.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/device_sheet.dart'
    show deviceColorPresets;
import 'package:zigdash/features/scenes/scene_capture.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';

// The demo home's devices answering in memory
// (docs/design/demo-home-taps.md, The pretend home).

const _lamp = '$demoBase/Desk lamp';
const _bulb = '$demoBase/Living room bulb';
const _plug = '$demoBase/Kitchen plug';
const _blinds = '$demoBase/Bedroom blinds';

final _at = DateTime(2026, 12, 15, 12);

final List<Z2mDevice> _devices = parseBridgeDevices(
  demoValues(
    _at,
  ).singleWhere((m) => m.topic == '$demoBase/bridge/devices').payload,
);

extension on DemoHub {
  /// Sends [command] (text, or an object as JSON) to [device]'s `/set` and
  /// returns the state it answers with.
  Map<String, Object?> set(String device, Object command) => _stateIn(
    answer('$device/set', command is String ? command : json.encode(command), _at),
  );

  Map<String, Object?> get(String device) =>
      _stateIn(answer('$device/get', '{"state":""}', _at));
}

Map<String, Object?> _stateIn(List<MqttRxMessage> answer) =>
    json.decode(answer.first.payload) as Map<String, Object?>;

/// The colour the app shows for the lamp in [state], as its tile reads it.
int? _shown(Map<String, Object?> state) => DeviceState(
  classifyExposes(
    _devices.singleWhere((d) => d.friendlyName == 'Living room bulb').rawExposes,
  ),
  state,
).lightColor;

void main() {
  group('a lamp', () {
    test('switches on, off and over, in any case', () {
      final hub = DemoHub();
      expect(hub.set(_lamp, {'state': 'OFF'})['state'], 'OFF');
      expect(hub.set(_lamp, {'state': 'ON'})['state'], 'ON');
      expect(hub.set(_lamp, {'state': 'TOGGLE'})['state'], 'OFF');
      expect(hub.set(_lamp, {'state': 'TOGGLE'})['state'], 'ON');
      expect(hub.set(_lamp, 'off')['state'], 'OFF');
      expect(hub.set(_lamp, 'Toggle')['state'], 'ON');
    });

    test('brightness turns it on; 0 turns it off and keeps the last one', () {
      final hub = DemoHub();
      hub.set(_lamp, {'state': 'OFF'});
      expect(hub.set(_lamp, {'brightness': 90}), {
        'state': 'ON',
        'brightness': 90,
      });
      expect(hub.set(_lamp, {'brightness': 0}), {
        'state': 'OFF',
        'brightness': 90,
      });
      expect(hub.set(_lamp, {'state': 'ON'}), {
        'state': 'ON',
        'brightness': 90,
      });
    });

    test('beside a brightness only OFF counts more', () {
      final hub = DemoHub();
      expect(hub.set(_lamp, {'state': 'OFF', 'brightness': 100}), {
        'state': 'OFF',
        'brightness': 100,
      }, reason: 'off, and 100 waits for the next ON');
      expect(hub.set(_lamp, {'state': 'TOGGLE', 'brightness': 0}), {
        'state': 'OFF',
        'brightness': 100,
      });
      expect(hub.set(_lamp, {'state': 'ON', 'brightness': 0})['state'], 'OFF');
      expect(hub.set(_lamp, {'state': 'ON', 'brightness': 7}), {
        'state': 'ON',
        'brightness': 7,
      });
    });

    test('a number outside its range goes to the nearest end', () {
      final hub = DemoHub();
      expect(hub.set(_lamp, {'brightness': 9999})['brightness'], 254);
      expect(hub.set(_lamp, {'brightness': -5})['state'], 'OFF');
      expect(hub.set(_bulb, {'color_temp': 1})['color_temp'], 142);
      expect(hub.set(_bulb, {'color_temp': 9999})['color_temp'], 500);
      expect(hub.set(_blinds, {'position': 130})['position'], 100);
      expect(hub.set(_blinds, {'position': -5}), {
        'state': 'CLOSE',
        'position': 0,
      });
      expect(
        hub.set(_bulb, {
          'color': {'hue': 400, 'saturation': -5},
        })['color'],
        {'hue': 360, 'saturation': 0},
      );
    });

    test('one without colour takes no colour', () {
      final hub = DemoHub();
      final before = hub.get(_lamp);
      expect(
        hub.set(_lamp, {
          'color': {'hex': '#ff6060'},
          'color_temp': 300,
        }),
        before,
      );
    });
  });

  group('the colour lamp', () {
    test('a colour button shows as the one chosen', () {
      final hub = DemoHub();
      for (final rgb in deviceColorPresets) {
        final shown = _shown(hub.set(_bulb, DeviceCommand.color(rgb)));
        // Hue and saturation hold no brightness: a colour without a channel
        // at full, as the green button's, comes back at its brightest.
        final full = [rgb >> 16, rgb >> 8, rgb].any((c) => c & 0xFF == 0xFF);
        expect(
          shown,
          full ? rgb : 0x8DFF9E,
          reason: '#${rgb.toRadixString(16)}',
        );
      }
    });

    test('every step of the hue slider shows as sent', () {
      final hub = DemoHub();
      for (var hue = 0; hue < 360; hue++) {
        final rgb = hsToRgb(hue, 100);
        final state = hub.set(_bulb, DeviceCommand.color(rgb));
        expect(_shown(state), rgb, reason: 'hue $hue');
        // Where the slider stands: it was sent rounded to a colour.
        expect((state['color'] as Map)['hue'], closeTo(hue, 0.2));
      }
    });

    test('white and black have no hue, and are still numbers', () {
      final hub = DemoHub();
      for (final rgb in [0xFFFFFF, 0x000000, 0x808080]) {
        expect(hub.set(_bulb, DeviceCommand.color(rgb))['color'], {
          'hue': 0,
          'saturation': 0,
        });
      }
    });

    test('white and colour replace each other', () {
      final hub = DemoHub();
      final colour = hub.set(_bulb, DeviceCommand.color(0xFF6060));
      expect(colour['color_mode'], 'hs');
      expect(colour, isNot(contains('color_temp')));
      final white = hub.set(_bulb, {'color_temp': 250});
      expect(white['color_mode'], 'color_temp');
      expect(white['color_temp'], 250);
      expect(white, isNot(contains('color')));
      final both = hub.set(_bulb, {
        ...DeviceCommand.color(0xFF6060),
        'color_temp': 250,
      });
      expect(both, colour, reason: 'in one command the colour wins');
    });

    test('neither turns it on', () {
      final hub = DemoHub();
      hub.set(_bulb, {'state': 'OFF'});
      expect(hub.set(_bulb, {'color_temp': 250})['state'], 'OFF');
      expect(hub.set(_bulb, DeviceCommand.color(0xFF6060))['state'], 'OFF');
      // With brightness 0, the colour still changes for the next ON.
      expect(
        _shown(
          hub.set(_bulb, {'brightness': 0, ...DeviceCommand.color(0x9EC5FF)}),
        ),
        0x9EC5FF,
      );
      expect(hub.get(_bulb)['state'], 'OFF');
    });
  });

  test('the plug uses power only while on', () {
    final hub = DemoHub();
    expect(hub.set(_plug, {'state': 'OFF'}), {'state': 'OFF', 'power': 0});
    expect(hub.set(_plug, {'state': 'TOGGLE'}), {'state': 'ON', 'power': 42});
  });

  test('the blinds open, close, and go to a position', () {
    final hub = DemoHub();
    expect(hub.set(_blinds, {'state': 'OPEN'}), {
      'state': 'OPEN',
      'position': 100,
    });
    expect(hub.set(_blinds, 'close'), {'state': 'CLOSE', 'position': 0});
    expect(hub.set(_blinds, {'position': 35}), {
      'state': 'OPEN',
      'position': 35,
    });
    expect(hub.set(_blinds, {'state': 'STOP'}), {
      'state': 'OPEN',
      'position': 35,
    }, reason: 'nothing is moving, and STOP is no state');
    expect(hub.set(_blinds, {'state': 'OPEN', 'position': 0}), {
      'state': 'CLOSE',
      'position': 0,
    }, reason: 'a position beside it decides');
  });

  test('a sensor takes nothing, and says what it reads when asked', () {
    final hub = DemoHub();
    const door = '$demoBase/Front door';
    expect(hub.get(door), {'contact': true, 'battery': 15});
    expect(hub.set(door, {'state': 'ON', 'contact': false, 'battery': 100}), {
      'contact': true,
      'battery': 15,
    });
  });

  test('one property at a time, with numbers as text', () {
    final hub = DemoHub();
    Map<String, Object?> set(String topic, String payload) =>
        _stateIn(hub.answer(topic, payload, _at));
    expect(set('$_lamp/set/brightness', '120')['brightness'], 120);
    expect(set('$_lamp/set/brightness', '"60"')['brightness'], 60);
    expect(set('$_lamp/set/state', 'off')['state'], 'OFF');
    expect(set('$_blinds/set/position', '20')['position'], 20);
    expect(
      _shown(set('$_bulb/set/color', '{"hex":"#FF6060"}')),
      0xFF6060,
    );
  });

  test('anything it cannot read changes nothing', () {
    final hub = DemoHub();
    for (final device in [_lamp, _bulb, _plug, _blinds]) {
      final before = hub.get(device);
      for (final payload in [
        '',
        'nonsense',
        '{',
        '[1,2]',
        '42',
        'null',
        'true',
        '{}',
        '{"state":null,"brightness":null,"position":"far","color":7}',
        '{"brightness":"NaN","position":"NaN","color_temp":"NaN"}',
        '{"color":{"hex":"#12"}}',
        '{"color":{"hex":"-12345"}}',
        '{"color":{"hue":20}}',
        '{"color":{"x":0.4,"y":0.4}}',
        '{"effect":"blink"}',
      ]) {
        expect(hub.set(device, payload), before, reason: '$device $payload');
      }
    }
  });

  test('both names of a device, in commands and in answers', () {
    // Demo homes made before 2.0 know the lamp as desk_lamp.
    final hub = DemoHub();
    for (final topic in [_lamp, '$demoBase/desk_lamp']) {
      final answer = hub.answer('$topic/set', '{"state":"TOGGLE"}', _at);
      expect(answer.map((m) => m.topic), [_lamp, '$demoBase/desk_lamp']);
      expect(answer.first.payload, answer.last.payload);
    }
    expect(hub.get(_lamp)['state'], 'ON', reason: 'toggled twice');
  });

  test('an answer is current, never a value from before', () {
    final hub = DemoHub();
    for (final m in [
      ...hub.answer('$_lamp/set', 'OFF', _at),
      ...hub.answer('$_lamp/get', '', _at),
      ...hub.answer('home/my own topic', 'hello', _at),
    ]) {
      expect(m.receivedAt, _at);
      expect(m.connectionGeneration, demoGeneration);
      expect(m.retained, isFalse);
      final snapshot = PanelValueSnapshot.fromMessage(
        message: m,
        value: m.payload,
        status: MqttStatus.disconnected,
        currentGeneration: 0,
      );
      expect(snapshot.freshness, PanelFreshness.fresh, reason: m.topic);
    }
  });

  test('nobody pairs, renames or plays the Engine', () {
    final hub = DemoHub();
    for (final topic in [
      '$demoBase/bridge/request/permit_join',
      '$demoBase/bridge/request/device/rename',
      // Someone who changed the demo's base topic.
      'z2m/bridge/request/permit_join',
      'zigdash/engine/ping',
      'zigdash/gate/press/set',
    ]) {
      expect(hub.answer(topic, '{}', _at), isEmpty, reason: topic);
    }
  });

  test('any other topic comes back as it went, as from a broker', () {
    final hub = DemoHub();
    for (final (topic, payload) in [
      ('home/garage/light', 'ON'),
      ('home/garage/light/set', '{"state":"ON"}'),
      ('$demoBase/No such lamp/set', 'ON'),
    ]) {
      final answer = hub.answer(topic, payload, _at).single;
      expect((answer.topic, answer.payload), (topic, payload));
    }
  });

  test('each hub starts with the home as it is shown, and shares nothing', () {
    final one = DemoHub();
    for (final d in _devices) {
      one.set('$demoBase/${d.friendlyName}', {
        'state': 'OFF',
        'position': 0,
        'brightness': 3,
      });
    }
    one.set(_bulb, DeviceCommand.color(0x4A90FF));
    final another = DemoHub();
    final shown = {for (final m in demoValues(_at)) m.topic: m.payload};
    for (final d in _devices) {
      final topic = '$demoBase/${d.friendlyName}';
      expect(another.get(topic), json.decode(shown[topic]!), reason: topic);
    }
  });

  group('sent its own earlier state, a device is in that state again', () {
    // What a person can have left each device at.
    final earlier = <String, List<Object>>{
      _lamp: [
        {'brightness': 33},
        {'state': 'OFF'},
      ],
      _bulb: [
        {'brightness': 33, 'color_temp': 200},
        {'color_temp': 200, 'state': 'OFF'},
        DeviceCommand.color(0x9EC5FF),
        {...DeviceCommand.color(0xFFA040), 'state': 'OFF'},
      ],
      _plug: [
        {'state': 'ON'},
        {'state': 'OFF'},
      ],
      _blinds: [
        {'position': 35},
        {'state': 'OPEN'},
        {'state': 'CLOSE'},
      ],
    };
    // And what changes before the state is sent back.
    final since = <Map<String, Object?>>[
      {'state': 'OFF', 'position': 0},
      {'brightness': 254, 'position': 100, 'state': 'ON'},
      {'brightness': 90, 'color_temp': 490, 'position': 60},
      {'brightness': 12, ...DeviceCommand.color(0x4A90FF)},
    ];

    void check(
      String what,
      Map<String, Object?> Function(Z2mDevice, Map<String, Object?>) capture, {
      required bool everything,
    }) => test(what, () {
      for (final MapEntry(key: topic, value: commands) in earlier.entries) {
        final device = _devices.singleWhere(
          (d) => '$demoBase/${d.friendlyName}' == topic,
        );
        for (final command in commands) {
          for (final change in since) {
            final hub = DemoHub();
            final state = hub.set(topic, command);
            final captured = capture(device, state);
            expect(captured, isNotEmpty);
            hub.set(topic, change);
            final after = hub.set(topic, captured);
            final reason = '$topic: $command, then $change';
            if (everything) {
              expect(after, state, reason: reason);
            } else {
              for (final MapEntry(:key, :value) in captured.entries) {
                expect(after[key], value, reason: '$reason: $key');
              }
            }
          }
        }
      }
    });

    check(
      'everything that can be set',
      captureSettableState,
      everything: true,
    );
    check(
      'what the scene form sends, for the values it holds',
      initialSceneEdits,
      everything: false,
    );
  });
}
