import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/panels/widgets/control_action.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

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
        overrides: [mqttManagerProvider('c1').overrideWith((ref) async => mgr)],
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
}
