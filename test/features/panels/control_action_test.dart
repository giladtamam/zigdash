import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/widgets/control_action.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

const _gateIeee = '0x00124b0012345678';
const _lampIeee = '0x00124b00aaaaaaaa';

/// A broker that reads as connected and replays the Home's retained lists.
class _Broker extends MqttManager {
  _Broker({this.connected = true, this.lists = const {}})
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final bool connected;
  final Map<String, String> lists;

  @override
  bool get isConnected => connected;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final payload = lists[pattern];
    if (payload == null) return const Stream.empty();
    return Stream.value(
      MqttRxMessage(
        topic: pattern,
        payload: payload,
        receivedAt: DateTime(2026, 11, 30),
        connectionGeneration: 1,
      ),
    );
  }

  @override
  void unsubscribe(String pattern) {}
}

HomeGates _withGate() => HomeGates()
  ..apply(
    GateTopics.gate(_gateIeee),
    jsonEncode({
      'v': 1,
      'rev': 1,
      'ieee': _gateIeee,
      'name': 'Gate',
      'input': 'step',
      'kind': 'relay',
    }),
  );

final _lists = {
  'zigbee2mqtt/bridge/devices': jsonEncode([
    {'friendly_name': 'Lamp', 'ieee_address': _lampIeee, 'type': 'Router'},
    {'friendly_name': 'Gate', 'ieee_address': _gateIeee, 'type': 'Router'},
  ]),
  'zigbee2mqtt/bridge/groups': jsonEncode([]),
};

Future<void> _tap(
  WidgetTester tester, {
  required MqttManager mgr,
  required HomeGates gates,
  required String topic,
  required VoidCallback onPublish,
  bool guardFails = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mqttManagerProvider('c1').overrideWith((ref) async => mgr),
        homeGateGuardProvider.overrideWith(
          (ref, _) async => guardFails
              ? throw StateError('prefs')
              : HomeGateGuard.fixed(gates, mgr: mgr),
        ),
        connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
        baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) {
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => runControlAction(
                    context,
                    ref,
                    'c1',
                    topic,
                    (_) => onPublish(),
                  ),
                  child: const Text('tap'),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('tap'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'disconnected control action shows snackbar and does not publish',
    (tester) async {
      final mgr = _Broker(connected: false);
      addTearDown(mgr.dispose);
      var published = false;
      await _tap(
        tester,
        mgr: mgr,
        gates: HomeGates(),
        topic: 'zigbee2mqtt/Lamp/set',
        onPublish: () => published = true,
      );
      expect(published, isFalse);
      expect(find.text('Not connected — change not sent'), findsOneWidget);
    },
  );

  testWidgets('a Home with no gates publishes as before', (tester) async {
    final mgr = _Broker();
    addTearDown(mgr.dispose);
    var published = false;
    await _tap(
      tester,
      mgr: mgr,
      gates: HomeGates(),
      topic: 'zigbee2mqtt/Gate/set',
      onPublish: () => published = true,
    );
    expect(published, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final topic in [
    'zigbee2mqtt/Gate/set',
    'zigbee2mqtt/$_gateIeee/set',
    'zigbee2mqtt/Gate/l2/set',
  ]) {
    testWidgets('a command to the gate is refused: $topic', (tester) async {
      final mgr = _Broker(lists: _lists);
      addTearDown(mgr.dispose);
      var published = false;
      await _tap(
        tester,
        mgr: mgr,
        gates: _withGate(),
        topic: topic,
        onPublish: () => published = true,
      );
      expect(published, isFalse);
      expect(find.text('Gates open from their gate tile'), findsOneWidget);
    });
  }

  testWidgets('a lamp in a gate Home still switches', (tester) async {
    final mgr = _Broker(lists: _lists);
    addTearDown(mgr.dispose);
    var published = false;
    await _tap(
      tester,
      mgr: mgr,
      gates: _withGate(),
      topic: 'zigbee2mqtt/Lamp/set',
      onPublish: () => published = true,
    );
    expect(published, isTrue);
  });

  testWidgets("an own tile's free topic is not a gate", (tester) async {
    final mgr = _Broker(lists: _lists);
    addTearDown(mgr.dispose);
    var published = false;
    await _tap(
      tester,
      mgr: mgr,
      gates: _withGate(),
      topic: 'shellies/porch/relay/0/command',
      onPublish: () => published = true,
    );
    expect(published, isTrue);
  });

  testWidgets("no guard: nothing is sent, and it says so", (tester) async {
    final mgr = _Broker(lists: _lists);
    addTearDown(mgr.dispose);
    var published = false;
    await _tap(
      tester,
      mgr: mgr,
      gates: HomeGates(),
      topic: 'zigbee2mqtt/Lamp/set',
      onPublish: () => published = true,
      guardFails: true,
    );
    expect(published, isFalse);
    expect(find.text('Change not sent, try again'), findsOneWidget);
  });

  testWidgets('disconnected in a gate Home: "Not connected" at once', (
    tester,
  ) async {
    final mgr = _Broker(connected: false);
    addTearDown(mgr.dispose);
    await _tap(
      tester,
      mgr: mgr,
      gates: _withGate(),
      topic: 'zigbee2mqtt/Lamp/set',
      onPublish: () {},
    );
    expect(find.text('Not connected — change not sent'), findsOneWidget);
  });

  testWidgets('a gate Home with no device list refuses an unknown target', (
    tester,
  ) async {
    final mgr = _Broker();
    addTearDown(mgr.dispose);
    var published = false;
    await tester.runAsync(
      () => _tap(
        tester,
        mgr: mgr,
        gates: _withGate(),
        topic: 'zigbee2mqtt/Lamp/set',
        onPublish: () => published = true,
      ),
    );
    await tester.pumpAndSettle();
    expect(published, isFalse);
  });
}
