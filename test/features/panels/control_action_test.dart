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
  late int published;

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
    published = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mqttManagerProvider('c1').overrideWith((ref) async => mgr)],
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
                      (_) => published++,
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
  }

  testWidgets('a tap while reconnecting waits for the connection, then sends', (
    tester,
  ) async {
    await pumpTapButton(tester);
    await tester.tap(find.text('tap'));
    await tester.pump(const Duration(seconds: 2));
    expect(published, 0);
    client.answer.complete();
    await tester.pump();
    await tester.pump();
    expect(published, 1);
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
    expect(published, 0);
    expect(find.text('Not connected — change not sent'), findsOneWidget);
    client.answer.complete(); // connected after all: no timer left behind
    await tester.pump(const Duration(seconds: 10));
    expect(published, 0, reason: 'a refused tap is not sent later');
  });

  testWidgets('a second tap while the first waits is dropped, not sent twice', (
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
    expect(published, 1);
    await tester.tap(find.text('tap'));
    await tester.pump();
    expect(published, 2, reason: 'connected: the next tap goes through');
  });
}
