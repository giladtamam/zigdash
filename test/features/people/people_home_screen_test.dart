import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_state.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _a = '0123456789abcdef';
const _b = 'fedcba9876543210';

/// The verifier's Homes for this person.
class _Verifier extends PeopleClient {
  _Verifier(this.answer) : super(const FlutterSecureStorage());

  (PeopleCall, List<PeopleHome>, int) answer;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async => answer;

  @override
  Future<String?> gateState(String home, String gate) async => null;
}

const _gates = [PeopleGate(key: 'g1', name: 'Front'), PeopleGate(key: 'g2')];

void main() {
  late SharedPreferences prefs;
  late AppDatabase db;
  /// Unmounts and lets the state poller's 10 s wait run out.
  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(peopleStateGap);
  }

  Future<void> start(List<PeopleHome> kept) async {
    SharedPreferences.setMockInitialValues({
      if (kept.isNotEmpty) 'people_homes': jsonEncode([for (final h in kept) h.toJson()]),
    });
    prefs = await SharedPreferences.getInstance();
  }

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<ProviderContainer> pump(WidgetTester tester, _Verifier verifier) async {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      peopleClientProvider.overrideWithValue(verifier),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        routerConfig: c.read(routerProvider),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
    return c;
  }

  String location(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  testWidgets('a phone with only people Homes opens on them, never the Zigbee setup', (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    final c = await pump(tester, _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0)));
    expect(location(c), Routes.peopleHome(_a));
    // Only its gates: the gate's name, or "Gate" for one without.
    expect(find.text('Front'), findsOneWidget);
    expect(find.text('Gate'), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing);
    await end(tester);
  });

  testWidgets('without people Homes, first run still goes to setup', (tester) async {
    await start(const []);
    final c = await pump(tester, _Verifier((PeopleCall.signedOut, const [], 0)));
    expect(location(c), Routes.setup);
    await end(tester);
  });

  testWidgets('pending: waits for the owner, no gates', (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    await pump(tester, _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, pending: true)], 0)));
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    expect(find.text('Front'), findsNothing);
    await end(tester);
  });

  testWidgets('approved for none: the kept Homes all wait', (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    final c = await pump(tester, _Verifier((PeopleCall.ok, const [], 1)));
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    expect(c.read(peopleHomesProvider).single.pending, isTrue);
    await end(tester);
  });

  testWidgets("offline: the tile's offline state", (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    await pump(tester, _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates, offline: true)], 0)));
    expect(find.text('Front'), findsOneWidget);
    expect(find.text("Can't reach the gate"), findsNWidgets(2));
    await end(tester);
  });

  testWidgets('not reached: the kept Homes stay', (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    final c = await pump(tester, _Verifier((PeopleCall.unreachable, const [], 0)));
    expect(location(c), Routes.peopleHome(_a));
    expect(find.text('Front'), findsOneWidget);
    await end(tester);
  });

  testWidgets('signed out: the people Homes go, and with them the way past setup', (tester) async {
    await start(const [PeopleHome(home: _a, gates: _gates)]);
    final c = await pump(tester, _Verifier((PeopleCall.signedOut, const [], 0)));
    expect(c.read(peopleHomesProvider), isEmpty);
    expect(location(c), Routes.setup);
    await end(tester);
  });

  testWidgets('two people Homes: both in the switcher, named by the Home', (tester) async {
    const homes = [
      PeopleHome(home: _a, name: 'Building', gates: _gates),
      PeopleHome(home: _b, gates: [PeopleGate(key: 'g3', name: 'Garage')]),
    ];
    await start(homes);
    final c = await pump(tester, _Verifier((PeopleCall.ok, homes, 0)));
    expect(find.text('Building'), findsOneWidget);
    await tester.tap(find.text('Building'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gate').last);
    await tester.pumpAndSettle();
    expect(location(c), Routes.peopleHome(_b));
    expect(find.text('Garage'), findsOneWidget);
    await end(tester);
  });
}
