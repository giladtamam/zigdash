import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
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

/// Connects when [answer] is completed; never on its own.
class _SlowClient extends mc.MqttClient {
  _SlowClient() : super.withPort('x', 'cid', 1883);

  final answer = Completer<void>();
  final _status = mc.MqttClientConnectionStatus();

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) async {
    await answer.future;
    _status.state = mc.MqttConnectionState.connected;
    return _status;
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;

  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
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

  group('waiting for the connection', () {
    late _SlowClient client;
    late MqttManager mgr;
    late List<String> sent;

    Future<void> pumpTapButton(WidgetTester tester) async {
      client = _SlowClient();
      mgr = MqttManager(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (c, id, {host}) => client,
      );
      addTearDown(mgr.dispose);
      mgr.connect(); // as the provider does
      sent = [];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mqttManagerProvider('c1').overrideWith((ref) async => mgr),
            homeGateGuardProvider.overrideWith(
              (ref, _) async => HomeGateGuard.fixed(HomeGates(), mgr: mgr),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Consumer(
              builder: (context, ref, _) {
                // One context for every button, as a cover panel's Open,
                // Stop and Close share their State's.
                Widget button(String label) => ElevatedButton(
                  onPressed: () => runControlAction(
                    context,
                    ref,
                    'c1',
                    'zigbee2mqtt/Lamp/set',
                    (_) => sent.add(label),
                  ),
                  child: Text(label),
                );
                return Scaffold(
                  body: Column(
                    children: [button('tap'), button('Open'), button('Stop')],
                  ),
                );
              },
            ),
          ),
        ),
      );
    }

    testWidgets('a tap while reconnecting waits for the connection, then sends', (
      tester,
    ) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('tap'));
      await tester.pump(const Duration(seconds: 2));
      expect(sent, isEmpty);
      client.answer.complete();
      await tester.pump();
      await tester.pump();
      expect(sent, ['tap']);
      expect(find.text('Not connected — change not sent'), findsNothing);
    });

    testWidgets('no connection within 4 s: snackbar and no publish', (
      tester,
    ) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('tap'));
      await tester.pump(const Duration(milliseconds: 3900));
      expect(find.text('Not connected — change not sent'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(sent, isEmpty);
      expect(find.text('Not connected — change not sent'), findsOneWidget);
      client.answer.complete(); // connected after all: no timer left behind
      await tester.pump(const Duration(seconds: 10));
      expect(sent, isEmpty, reason: 'a refused tap is not sent later');
    });

    testWidgets('the same command tapped twice while waiting is sent once', (
      tester,
    ) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('tap'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('tap'));
      await tester.pump(const Duration(seconds: 1));
      client.answer.complete();
      await tester.pump();
      await tester.pump();
      expect(sent, ['tap'], reason: 'two TOGGLEs would cancel out');
      await tester.tap(find.text('tap'));
      await tester.pump();
      expect(sent, [
        'tap',
        'tap',
      ], reason: 'connected: the next tap goes through');
    });

    testWidgets('Open then Stop while waiting: only Stop is sent', (
      tester,
    ) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('Open'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Stop'));
      await tester.pump(const Duration(seconds: 1));
      client.answer.complete();
      await tester.pump();
      await tester.pump();
      expect(sent, ['Stop']);
      expect(find.text('Not connected — change not sent'), findsNothing);
    });

    testWidgets('option A then B while waiting: only B is sent', (tester) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('Stop'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Open'));
      await tester.pump(const Duration(milliseconds: 300));
      client.answer.complete();
      await tester.pump();
      await tester.pump();
      expect(sent, ['Open']);
    });

    testWidgets('a replaced tap says nothing; the latest gets the refusal', (
      tester,
    ) async {
      await pumpTapButton(tester);
      await tester.tap(find.text('Open'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Stop'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 200));
      expect(sent, isEmpty);
      expect(find.text('Not connected — change not sent'), findsOneWidget);
      client.answer.complete();
      await tester.pump(const Duration(seconds: 10));
      expect(sent, isEmpty);
    });
  });
}
