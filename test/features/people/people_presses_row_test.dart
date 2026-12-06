import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart' show HomeGatesView;
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_presses_row.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

Gate _gate(String ieee, String name, {GateInput input = GateInput.step}) => Gate(ieee: ieee, name: name, input: input);

String _gates(List<Gate> gates) => HomeGates({
      for (final g in gates) g.ieee: GateEntry(ieee: g.ieee, status: GateStatus.active, rev: 1, gate: g),
    }).encode();

void main() {
  Future<List<String>> show(WidgetTester tester, {required List<Gate> gates, List<String> autoClose = const [], bool on = true}) async {
    SharedPreferences.setMockInitialValues({homeGatesKey('c1'): _gates(gates), peopleOnKey('c1'): on});
    final prefs = await SharedPreferences.getInstance();
    final opened = <String>[];
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: PeoplePressesRow(connectionId: 'c1'))),
      GoRoute(
        path: '/connections/:id/gates/:ieee/history',
        builder: (_, state) {
          opened.add(state.uri.toString());
          return const Scaffold(body: Text('history'));
        },
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        homeGatesProvider.overrideWith((ref, _) => const Stream<HomeGatesView>.empty()),
        peopleStateProvider.overrideWith((ref, _) => Stream.value(PeopleHubState(on: on, autoClose: autoClose))),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ));
    await tester.pumpAndSettle();
    return opened;
  }

  test("the gates People may take: OPEN inputs and the state's auto-close ones, in the Home's order", () {
    final gates = HomeGates.decode(_gates([
      _gate('0xaaa', 'Front', input: GateInput.open),
      _gate('0xbbb', 'Side'),
      _gate('0xccc', 'Garage'),
      _gate('0xddd', 'Back', input: GateInput.open),
    ]));
    expect(peoplePressGates(gates, ['0xCCC']).map((g) => g.name), ['Front', 'Garage', 'Back']);
    expect(peoplePressGates(gates, const []).map((g) => g.name), ['Front', 'Back']);
  });

  testWidgets("one gate: its history straight, People's rows only", (tester) async {
    final opened = await show(tester, gates: [_gate('0xaaa', 'Front', input: GateInput.open), _gate('0xbbb', 'Side')]);
    expect(find.text('Presses'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-presses-row')));
    await tester.pumpAndSettle();
    expect(opened, ['/connections/c1/gates/0xaaa/history?people=1']);
  });

  testWidgets('several: which gate first', (tester) async {
    final opened = await show(tester, gates: [_gate('0xaaa', 'Front', input: GateInput.open), _gate('0xbbb', 'Side')], autoClose: ['0xbbb']);
    await tester.tap(find.byKey(const Key('people-presses-row')));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('Front'), findsOneWidget);
    await tester.tap(find.text('Side'));
    await tester.pumpAndSettle();
    expect(opened, ['/connections/c1/gates/0xbbb/history?people=1']);
  });

  testWidgets('no gate People may take: no row', (tester) async {
    await show(tester, gates: [_gate('0xbbb', 'Side')]);
    expect(find.byKey(const Key('people-presses-row')), findsNothing);
  });

  testWidgets('People off: no row', (tester) async {
    await show(tester, gates: [_gate('0xaaa', 'Front', input: GateInput.open)], on: false);
    expect(find.byKey(const Key('people-presses-row')), findsNothing);
  });
}
