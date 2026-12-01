import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_phone.dart';
import 'package:zigdash/features/gates/gate_phone_name_row.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

Connection _home(String id) => Connection(
  id: id,
  name: id,
  host: 'h',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 30,
  autoConnect: true,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
);

String _withGate() =>
    (HomeGates()..apply(
          GateTopics.gate('0xg'),
          jsonEncode({
            'v': 1,
            'rev': 1,
            'ieee': '0xg',
            'name': 'Gate',
            'input': 'step',
            'kind': 'relay',
            'pressSeconds': 1,
          }),
        ))
        .encode();

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  /// [hubs]: the Homes whose manager this app already has.
  Future<ProviderContainer> show(
    WidgetTester tester,
    List<Connection> homes, {
    Map<String, FakeHub> hubs = const {},
  }) async {
    final opened = <String>[];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, id) async {
          opened.add(id);
          return hubs[id]!;
        }),
      ],
    );
    addTearDown(container.dispose);
    // The app follows these Homes already.
    for (final id in hubs.keys) {
      await container.read(mqttManagerProvider(id).future);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: GatePhoneNameRow(homes: homes)),
        ),
      ),
    );
    return container;
  }

  testWidgets('no Home with a gate: no row', (tester) async {
    await show(tester, [_home('c1')]);
    expect(find.text("This phone's name"), findsNothing);
  });

  testWidgets("a Home with a gate: the row, the phone's model until a name "
      'is typed', (tester) async {
    await prefs.setString(homeGatesKey('c1'), _withGate());
    await prefs.setString(gatePhoneModelKey, 'Pixel 8');
    await show(tester, [_home('c1')]);
    expect(find.text("This phone's name"), findsOneWidget);
    expect(find.text('Pixel 8'), findsOneWidget);
  });

  testWidgets('a new name is kept and sent to each Home reached at home; '
      'none through the relay, no connection opened', (tester) async {
    await prefs.setString(homeGatesKey('c1'), _withGate());
    await prefs.setString(gatePhoneModelKey, 'Pixel 8');
    final home = FakeHub();
    final away = FakeHub()..endpoint = MqttEndpoint.relay;
    addTearDown(home.dispose);
    addTearDown(away.dispose);
    final container = await show(
      tester,
      [_home('c1'), _home('c2'), _home('c3')],
      hubs: {'c1': home, 'c2': away},
    );
    await tester.tap(find.text("This phone's name"));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Dana  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(gatePhoneName(prefs), 'Dana');
    expect(find.text('Dana'), findsOneWidget);
    List<Map<String, Object?>> sets(FakeHub h) => [
      for (final (t, b) in h.published)
        if (t == GateTopics.phonesSet) b,
    ];
    expect(sets(home).single['n'], 'Dana');
    expect(sets(home).single['from'], gatePhoneId(prefs));
    expect(sets(home).single.keys, unorderedEquals(['id', 'from', 'n']));
    expect(sets(away), isEmpty);
    expect(container.exists(mqttManagerProvider('c3')), isFalse);
    // Let the unanswered write end.
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('at most 24 characters', (tester) async {
    await prefs.setString(homeGatesKey('c1'), _withGate());
    await show(tester, [_home('c1')]);
    await tester.tap(find.text("This phone's name"));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'x' * 40);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(gatePhoneName(prefs), 'x' * gatePhoneNameMax);
  });
}
