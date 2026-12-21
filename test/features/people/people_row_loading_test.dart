// The People row before the stored home is read: nothing of People is
// subscribed until it is known that People can work for the home
// (docs/design/plus-all-z2m.md, Scope).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_off.dart';
import 'package:zigdash/features/people/people_row.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

Connection _home(ConnectionTransport transport) => Connection(
  transport: transport,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.5',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  Future<int Function()> pump(WidgetTester tester, Future<Connection?> home) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var asked = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionByIdProvider.overrideWith((ref, _) => home),
          peopleStateProvider.overrideWith((ref, _) {
            asked++;
            return const Stream.empty();
          }),
          peopleDropWaitingProvider.overrideWith((ref, _) async => false),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: PeopleRow(connectionId: 'c1')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return () => asked;
  }

  testWidgets('while the home is being read: People is not asked about', (tester) async {
    final home = Completer<Connection?>();
    final asked = await pump(tester, home.future);
    expect(asked(), 0);
    // Known, and a home on its broker: now it is.
    home.complete(_home(ConnectionTransport.mqtt));
    await tester.pump();
    await tester.pump();
    expect(asked(), 1);
  });

  testWidgets("a home through Zigbee2MQTT's page: never asked about", (tester) async {
    final home = Completer<Connection?>();
    final asked = await pump(tester, home.future);
    home.complete(_home(ConnectionTransport.z2mPage));
    await tester.pump();
    await tester.pump();
    expect(asked(), 0);
  });
}
