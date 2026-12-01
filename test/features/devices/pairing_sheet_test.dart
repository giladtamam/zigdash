import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/devices/screens/pairing_sheet.dart';
import 'package:zigdash/features/devices/widgets/pairing_look.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

const _relay = '0x00124b0012345678';
const _relay2 = '0x00124b0087654321';
const _event = 'zigbee2mqtt/bridge/event';
const _permitJoin = 'zigbee2mqtt/bridge/request/permit_join';

const _relayExposes = [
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
];

/// A broker that records what is published and hands [send] to the
/// subscribers of its topic.
class _Hub extends MqttManager {
  _Hub()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final published = <(String, Map<String, Object?>)>[];
  final _topics = <String, StreamController<MqttRxMessage>>{};

  void send(String topic, Object payload) => _topics[topic]?.add(
    MqttRxMessage(
      topic: topic,
      payload: jsonEncode(payload),
      receivedAt: DateTime.now(),
      connectionGeneration: 1,
    ),
  );

  @override
  Stream<MqttRxMessage> subscribe(String pattern) =>
      _topics.putIfAbsent(pattern, StreamController.broadcast).stream;

  @override
  void unsubscribe(String pattern) {}

  @override
  bool get isConnected => true;

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    published.add((
      topic,
      Map<String, Object?>.from(jsonDecode(template) as Map),
    ));
  }
}

Map<String, Object?> _interview(String ieee, {String status = 'successful'}) =>
    {
      'type': 'device_interview',
      'data': {
        'friendly_name': ieee,
        'ieee_address': ieee,
        'status': status,
        if (status == 'successful')
          'definition': {
            'model': 'ZBMINI-L2',
            'vendor': 'SONOFF',
            'description': 'Zigbee smart switch',
            'exposes': _relayExposes,
          },
      },
    };

Map<String, Object?> _joined(String ieee, {String? name}) => {
  'type': 'device_joined',
  'data': {'friendly_name': name ?? ieee, 'ieee_address': ieee},
};

Z2mDevice _listed(String name, String ieee) => Z2mDevice(
  friendlyName: name,
  type: 'Router',
  vendor: 'SONOFF',
  model: 'ZBMINI-L2',
  ieeeAddress: ieee,
  rawExposes: _relayExposes,
  interviewState: 'SUCCESSFUL',
);

class _Sheet {
  _Sheet(this.hub, this.devices);
  final _Hub hub;

  /// The Home's device list as Zigbee2MQTT republishes it.
  List<Z2mDevice> devices;
  final _lists = StreamController<List<Z2mDevice>>.broadcast();
  void list(List<Z2mDevice> now) => _lists.add(devices = now);

  int permits(bool enable) => [
    for (final (t, b) in hub.published)
      if (t == _permitJoin && b['value'] == enable) b,
  ].length;
}

Future<_Sheet> _open(
  WidgetTester tester, {
  List<Z2mDevice> devices = const [],
  Completer<_Hub>? slowBroker,
}) async {
  final hub = _Hub();
  final s = _Sheet(hub, devices);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mqttManagerProvider.overrideWith(
          (ref, _) => slowBroker?.future ?? Future.value(hub),
        ),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.multi((c) {
            c.add(s.devices);
            final sub = s._lists.stream.listen(c.add);
            c.onCancel = sub.cancel;
          }),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPairingSheet(
                context,
                connectionId: 'c1',
                base: 'zigbee2mqtt',
              ),
              child: const Text('pair'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('pair'));
  await _settle(tester);
  return s;
}

Future<void> _send(WidgetTester tester, _Hub hub, Object event) async {
  hub.send(_event, event);
  await _settle(tester);
}

/// The sheet spins while it waits: pumpAndSettle never ends.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Leaves the sheet and the app, and lets the hub go.
Future<void> _close(WidgetTester tester, _Sheet s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  await s._lists.close();
}

void main() {
  group('which devices are ready', () {
    testWidgets('a successful interview; a bare announce is ignored', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(s.permits(true), 1);
      await _send(tester, s.hub, {
        'type': 'device_announce',
        'data': {'friendly_name': 'Lamp', 'ieee_address': '0x0a'},
      });
      expect(find.byType(PairCard), findsNothing);
      expect(find.textContaining('Searching for new devices'), findsOneWidget);

      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a known relay joining again is ready with no interview', (
      tester,
    ) async {
      final s = await _open(
        tester,
        devices: [
          _listed('Hall light', _relay),
          // In the list, still being interviewed: not ready.
          Z2mDevice(
            friendlyName: _relay2,
            type: 'Router',
            ieeeAddress: _relay2,
            interviewState: 'IN_PROGRESS',
          ),
        ],
      );
      await _send(tester, s.hub, _joined(_relay, name: 'Hall light'));
      expect(find.text('Ready: Hall light'), findsOneWidget);
      await _send(tester, s.hub, _joined(_relay2));
      expect(find.text('Joining…'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a reset relay back in the list after its join is ready', (
      tester,
    ) async {
      // It left: Zigbee2MQTT dropped it from the list; the join comes first.
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      s.list([_listed('Hall light', _relay)]);
      await _settle(tester);
      expect(find.text('Ready: Hall light'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a device that leaves goes; joining again starts over', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _send(tester, s.hub, {
        'type': 'device_leave',
        'data': {'friendly_name': _relay, 'ieee_address': _relay},
      });
      expect(find.byType(PairCard), findsNothing);
      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      // Being interviewed: the list's entry doesn't make it ready.
      await _send(tester, s.hub, {
        'type': 'device_interview',
        'data': {
          'friendly_name': _relay,
          'ieee_address': _relay,
          'status': 'started',
        },
      });
      s.list([_listed(_relay, _relay)]);
      await _settle(tester);
      expect(find.text('Joining…'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a rename is followed: one row, by its new name', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      // Renamed in Zigbee2MQTT: the list has it under its new name.
      s.list([_listed('Hall light', _relay)]);
      await _settle(tester);
      expect(find.text('Ready: Hall light'), findsOneWidget);
      // Its events now carry the new name, and the IEEE in any case.
      await _send(
        tester,
        s.hub,
        _joined(_relay.toUpperCase(), name: 'Hall light'),
      );
      expect(find.byType(PairCard), findsOneWidget);
      expect(find.text('Ready: Hall light'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('nothing joined when the time runs out: Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(find.text('Nothing joined'), findsNothing);
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsOneWidget);
      expect(find.textContaining('Searching for new devices'), findsNothing);
      expect(find.text('Stop'), findsNothing);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Nothing joined'), findsNothing);
      expect(find.text('Searching for new devices… 253s'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('time ran out after a device joined: Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Try again'), findsNothing);
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsNothing);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a failed interview: Pairing failed, Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      expect(find.text('Pairing failed'), findsOneWidget);
      expect(s.permits(true), 1);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Pairing failed'), findsNothing);
      await _close(tester, s);
    });

    testWidgets('failed, then the time ran out: one Try again, on the card', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PairCard),
          matching: find.text('Try again'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      await _close(tester, s);
    });
  });

  group('closing pairing', () {
    testWidgets('dismissed outside: pairing closes once, from dispose', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(s.permits(false), 0);
      await tester.tapAt(const Offset(20, 20));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 1);
      await _close(tester, s);
    });

    testWidgets('dismissed before the broker was there: never opened', (
      tester,
    ) async {
      final broker = Completer<_Hub>();
      final s = await _open(tester, slowBroker: broker);
      await tester.tapAt(const Offset(20, 20));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      broker.complete(s.hub);
      await _settle(tester);
      expect(s.permits(true), 0);
      await _close(tester, s);
    });

    testWidgets('leaving the sheet closes pairing', (tester) async {
      final s = await _open(tester);
      await tester.tap(find.text('Stop'));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 1);
      await _close(tester, s);
    });
  });

  test('paired before: interviewed, or a definition from an old bridge', () {
    expect(pairedBefore(_listed('x', _relay)), isTrue);
    expect(
      pairedBefore(
        const Z2mDevice(
          friendlyName: 'x',
          type: 'Router',
          interviewState: 'FAILED',
        ),
      ),
      isFalse,
    );
    expect(
      pairedBefore(
        const Z2mDevice(friendlyName: 'x', type: 'Router', model: 'ZBMINI-L2'),
      ),
      isTrue,
    );
  });
}
