import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_state.dart';
import 'package:zigdash/features/people/people_home_screen.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _a = '0123456789abcdef';
const _b = 'fedcba9876543210';

/// The verifier's Homes for this person.
class _Verifier extends PeopleClient {
  _Verifier(this.answer) : super(const FlutterSecureStorage());

  (PeopleCall, List<PeopleHome>, int) answer;

  /// How many times the Homes were asked for.
  var asked = 0;

  /// Answers held back, first asked first: each waits for its completer,
  /// then gives its own answer.
  final held = <(Completer<void>, (PeopleCall, List<PeopleHome>, int))>[];

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    asked++;
    if (held.isEmpty) return answer;
    final (wait, got) = held.removeAt(0);
    await wait.future;
    return got;
  }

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
    // 3.12: from there, someone with gate access already signs in.
    final link = find.byKey(const Key('setup-gate-sign-in'));
    await tester.scrollUntilVisible(link, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(link);
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Gate access'), findsOneWidget);
    await end(tester);
  });

  test('a gate called by its address has no name', () {
    expect(PeopleGate.fromJson({'key': 'g', 'name': '0x6ce4a4fffe6d2f80'})!.name, isNull);
    expect(PeopleGate.fromJson({'key': 'g', 'name': 'Front'})!.name, 'Front');
  });

  testWidgets('a new phone waiting: the app opens on that, until it is over', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'people_session': '{"phone":"ph1","person":"p1","contact":"n***@g***.com"}',
    });
    SharedPreferences.setMockInitialValues({'people_waiting': true});
    prefs = await SharedPreferences.getInstance();
    final c = await pump(tester, _Verifier((PeopleCall.ok, const [], 1)));
    expect(location(c), Routes.peopleSignIn);
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    await c.read(peopleHomesProvider.notifier).refresh();
    expect(c.read(peopleHomesProvider.notifier).waiting, isTrue);
    // Back is the way to a setup of one's own, not a loop.
    await tester.tap(find.byKey(const Key('people-invite-back')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(location(c), Routes.setup);
    await c.read(peopleHomesProvider.notifier).clear(); // signed out
    expect(prefs.containsKey('people_waiting'), isFalse);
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

  group('empty pages (people-broker-login.md §2)', () {
    final spinner = find.byType(CircularProgressIndicator);
    final failed = find.byKey(const Key('people-home-failed'));
    final offline = find.byKey(const Key('people-home-offline'));
    final noGates = find.byKey(const Key('people-home-no-gates'));

    /// A Home just joined: in the list with no gates, the verifier held.
    Future<(_Verifier, Completer<void>)> joined(WidgetTester tester, (PeopleCall, List<PeopleHome>, int) then) async {
      await start(const [PeopleHome(home: _a)]);
      final hold = Completer<void>();
      final verifier = _Verifier(then)..held.add((hold, then));
      await pump(tester, verifier);
      expect(spinner, findsOneWidget, reason: 'asking: no line yet');
      expect(failed, findsNothing);
      expect(offline, findsNothing);
      expect(noGates, findsNothing);
      return (verifier, hold);
    }

    Future<void> answer(WidgetTester tester, Completer<void> hold) async {
      hold.complete();
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('spinner, then the failure line', (tester) async {
      final (_, hold) = await joined(tester, (PeopleCall.unreachable, const [], 0));
      await answer(tester, hold);
      expect(spinner, findsNothing);
      expect(find.text("ZigDash can't be reached. Try again."), findsOneWidget);
      expect(noGates, findsNothing, reason: 'never "no gate shared" when not heard');
      await end(tester);
    });

    testWidgets('spinner, then the offline line', (tester) async {
      final (_, hold) = await joined(tester, (PeopleCall.ok, const [PeopleHome(home: _a, offline: true)], 0));
      await answer(tester, hold);
      expect(spinner, findsNothing);
      expect(find.text('The home is offline.'), findsOneWidget);
      await end(tester);
    });

    testWidgets('spinner, then the no-gates line: the gate is not ready, ask the owner', (tester) async {
      final (_, hold) = await joined(tester, (PeopleCall.ok, const [PeopleHome(home: _a)], 0));
      await answer(tester, hold);
      expect(spinner, findsNothing);
      expect(find.text("No gate is ready yet. Ask the home's owner."), findsOneWidget);
      expect(noGates, findsOneWidget);
      await end(tester);
    });

    testWidgets('an owner is not told to ask the owner', (tester) async {
      final (_, hold) = await joined(tester, (PeopleCall.ok, const [PeopleHome(home: _a, role: 'owner')], 0));
      await answer(tester, hold);
      expect(find.text('No gate can be shared yet.'), findsOneWidget);
      expect(find.text("No gate is ready yet. Ask the home's owner."), findsNothing);
      expect(noGates, findsOneWidget);
      await end(tester);
    });

    testWidgets('known gates stay during a refresh', (tester) async {
      await start(const [PeopleHome(home: _a, gates: _gates)]);
      final hold = Completer<void>();
      const then = (PeopleCall.ok, [PeopleHome(home: _a, gates: _gates)], 0);
      await pump(tester, _Verifier(then)..held.add((hold, then)));
      expect(find.text('Front'), findsOneWidget);
      expect(find.byKey(const Key('people-home-no-gates')), findsNothing);
      await answer(tester, hold);
      expect(find.text('Front'), findsOneWidget);
      await end(tester);
    });

    testWidgets('a pending Home keeps its line during a refresh', (tester) async {
      await start(const [PeopleHome(home: _a, pending: true)]);
      final hold = Completer<void>();
      const then = (PeopleCall.ok, [PeopleHome(home: _a, pending: true)], 0);
      await pump(tester, _Verifier(then)..held.add((hold, then)));
      expect(find.byKey(const Key('people-home-pending')), findsOneWidget);
      await answer(tester, hold);
      expect(find.byKey(const Key('people-home-pending')), findsOneWidget);
      await end(tester);
    });

    testWidgets('pull to refresh works when the page is empty', (tester) async {
      await start(const [PeopleHome(home: _a)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a)], 0));
      await pump(tester, verifier);
      expect(noGates, findsOneWidget);
      final before = verifier.asked;
      await tester.fling(noGates, const Offset(0, 400), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(verifier.asked, greaterThan(before));
      expect(noGates, findsOneWidget);
      await end(tester);
    });

    testWidgets('switching homes refreshes again, and an older refresh is ignored', (tester) async {
      await start(const [PeopleHome(home: _a), PeopleHome(home: _b)]);
      final first = Completer<void>(), second = Completer<void>();
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a), PeopleHome(home: _b)], 0))
        ..held.addAll([
          // Home A's refresh: not reached, answered last.
          (first, (PeopleCall.unreachable, const [], 0)),
          // Home B's: heard, with no gates.
          (second, (PeopleCall.ok, const [PeopleHome(home: _a), PeopleHome(home: _b)], 0)),
        ]);
      final which = ValueNotifier(_a);
      addTearDown(which.dispose);
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ValueListenableBuilder<String>(
            valueListenable: which,
            builder: (_, home, _) => PeopleHomeScreen(home: home),
          ),
        ),
      ]);
      addTearDown(router.dispose);
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        peopleClientProvider.overrideWithValue(verifier),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));
      await tester.pump();
      expect(verifier.asked, 1);
      expect(spinner, findsOneWidget);

      which.value = _b;
      await tester.pump();
      expect(verifier.asked, 2, reason: 'the new Home asks again');
      expect(spinner, findsOneWidget);

      await answer(tester, second);
      expect(noGates, findsOneWidget);
      await answer(tester, first);
      expect(failed, findsNothing, reason: "the older refresh's answer is dropped");
      expect(noGates, findsOneWidget);
      await end(tester);
    });
  });
}
