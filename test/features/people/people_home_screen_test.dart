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
import 'package:zigdash/features/people/people_wait_poll.dart';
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
    // Signed out, and never the real plugin: the sign-in screen reads the
    // session when it opens, and on a slow runner that read landed inside the
    // test and threw MissingPluginException.
    FlutterSecureStorage.setMockInitialValues({});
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

    testWidgets("the plan ended: said plainly, with no gate to press and never \"offline\"", (tester) async {
      final (_, hold) = await joined(
          tester, (PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates, planEnded: true)], 0));
      await answer(tester, hold);
      expect(spinner, findsNothing);
      expect(find.byKey(const Key('people-home-plan-ended')), findsOneWidget);
      expect(find.text("This home's plan has ended. Tell the owner."), findsOneWidget);
      expect(find.text('Front'), findsNothing);
      expect(offline, findsNothing);
      expect(noGates, findsNothing);
      expect(find.byKey(const Key('people-home-check')), findsOneWidget);
      // Nothing to buy for an invited person.
      expect(find.byKey(const Key('plan-get-plus')), findsNothing);
      await end(tester);
    });

    testWidgets('the plan ended, and this person owns the home: not told to tell the owner', (tester) async {
      final (_, hold) = await joined(
          tester, (PeopleCall.ok, const [PeopleHome(home: _a, role: 'owner', planEnded: true)], 0));
      await answer(tester, hold);
      expect(find.text('Your plan ended. Everything is kept for now.'), findsOneWidget);
      expect(find.text("This home's plan has ended. Tell the owner."), findsNothing);
      await end(tester);
    });

    testWidgets('the plan back on: the gates return at the next ask', (tester) async {
      await start(const [PeopleHome(home: _a, gates: _gates, planEnded: true)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0));
      await pump(tester, verifier);
      expect(find.byKey(const Key('people-home-plan-ended')), findsNothing);
      expect(find.text('Front'), findsOneWidget);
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

  group('a screen that waits asks again by itself (people-invite-simple.md A1)', () {
    final spinner = find.byType(CircularProgressIndicator);
    final check = find.byKey(const Key('people-home-check'));
    final pendingLine = find.byKey(const Key('people-home-pending'));

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    bool enabled(WidgetTester tester) => tester.widget<FilledButton>(check).onPressed != null;

    testWidgets('pending: every 15 s, with no spinner, 40 times at most', (tester) async {
      const waits = (PeopleCall.ok, [PeopleHome(home: _a, pending: true)], 0);
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier(waits);
      await pump(tester, verifier);
      expect(pendingLine, findsOneWidget);
      expect(check, findsOneWidget);
      final first = verifier.asked;
      final hold = Completer<void>();
      verifier.held.add((hold, waits));
      await tester.pump(peopleWaitEvery);
      expect(verifier.asked, first + 1);
      // Silent: the line and the button stay as they are while it asks.
      expect(spinner, findsNothing);
      expect(pendingLine, findsOneWidget);
      expect(enabled(tester), isTrue);
      hold.complete();
      await settle(tester);
      for (var i = 1; i < peopleWaitPolls; i++) {
        await tester.pump(peopleWaitEvery);
        await settle(tester);
      }
      expect(verifier.asked, first + peopleWaitPolls);
      await tester.pump(peopleWaitEvery * 4);
      await settle(tester);
      expect(verifier.asked, first + peopleWaitPolls, reason: 'after 10 minutes, only the button or a pull');
      expect(pendingLine, findsOneWidget);
      await end(tester);
    });

    testWidgets('pending: Check again asks, and is off while it asks', (tester) async {
      const waits = (PeopleCall.ok, [PeopleHome(home: _a, pending: true)], 0);
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier(waits);
      await pump(tester, verifier);
      final first = verifier.asked;
      final hold = Completer<void>();
      verifier.held.add((hold, waits));
      await tester.tap(check);
      await tester.pump();
      expect(verifier.asked, first + 1);
      expect(pendingLine, findsOneWidget);
      expect(enabled(tester), isFalse);
      // No ask of its own on top of it.
      await tester.pump(peopleWaitEvery);
      expect(verifier.asked, first + 1);
      hold.complete();
      await settle(tester);
      expect(enabled(tester), isTrue);
      await end(tester);
    });

    testWidgets('pending: a Check again not heard says so under the line; an ask of its own never does', (tester) async {
      const waits = (PeopleCall.ok, [PeopleHome(home: _a, pending: true)], 0);
      final failedLine = find.byKey(const Key('people-home-failed'));
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier(waits);
      await pump(tester, verifier);
      verifier.answer = (PeopleCall.unreachable, const [], 0);
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(pendingLine, findsOneWidget);
      expect(failedLine, findsNothing);
      await tester.tap(check);
      await settle(tester);
      expect(pendingLine, findsOneWidget);
      expect(failedLine, findsOneWidget);
      expect(enabled(tester), isTrue);
      // Heard again, still waiting: the failure goes.
      verifier.answer = waits;
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(pendingLine, findsOneWidget);
      expect(failedLine, findsNothing);
      await end(tester);
    });

    testWidgets('no gate ready: asks again by itself, and stops once gates show', (tester) async {
      await start(const [PeopleHome(home: _a)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a)], 0));
      await pump(tester, verifier);
      expect(find.byKey(const Key('people-home-no-gates')), findsOneWidget);
      expect(check, findsOneWidget);
      final first = verifier.asked;
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(verifier.asked, first + 1);
      expect(find.byKey(const Key('people-home-no-gates')), findsOneWidget);
      // The owner readied the gate.
      verifier.answer = (PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0);
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(find.text('Front'), findsOneWidget);
      expect(check, findsNothing);
      final shown = verifier.asked;
      await tester.pump(peopleWaitEvery * 4);
      await settle(tester);
      expect(verifier.asked, shown, reason: 'gates show: no more asks');
      await end(tester);
    });

    testWidgets('approved: the pending line gives way to the gates by itself', (tester) async {
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, pending: true)], 0));
      await pump(tester, verifier);
      expect(pendingLine, findsOneWidget);
      verifier.answer = (PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0);
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(pendingLine, findsNothing);
      expect(find.text('Front'), findsOneWidget);
      await end(tester);
    });

    testWidgets('offline: never asks by itself; Check again does', (tester) async {
      await start(const [PeopleHome(home: _a)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, offline: true)], 0));
      await pump(tester, verifier);
      expect(find.byKey(const Key('people-home-offline')), findsOneWidget);
      final first = verifier.asked;
      await tester.pump(peopleWaitEvery * 4);
      await settle(tester);
      expect(verifier.asked, first);
      verifier.answer = (PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0);
      await tester.tap(check);
      await settle(tester);
      expect(verifier.asked, first + 1);
      expect(find.text('Front'), findsOneWidget);
      await end(tester);
    });

    testWidgets('not reached: Check again under the failure; a failed ask of its own changes nothing', (tester) async {
      await start(const [PeopleHome(home: _a)]);
      final verifier = _Verifier((PeopleCall.unreachable, const [], 0));
      await pump(tester, verifier);
      expect(find.byKey(const Key('people-home-failed')), findsOneWidget);
      final first = verifier.asked;
      await tester.pump(peopleWaitEvery * 4);
      await settle(tester);
      expect(verifier.asked, first, reason: 'a failure is not a line that waits');
      verifier.answer = (PeopleCall.ok, const [PeopleHome(home: _a)], 0);
      await tester.tap(check);
      await settle(tester);
      expect(find.byKey(const Key('people-home-no-gates')), findsOneWidget);
      // Waiting again: an ask of its own that isn't heard leaves the line as it is.
      verifier.answer = (PeopleCall.unreachable, const [], 0);
      await tester.pump(peopleWaitEvery);
      await settle(tester);
      expect(find.byKey(const Key('people-home-failed')), findsNothing);
      expect(find.byKey(const Key('people-home-no-gates')), findsOneWidget);
      await end(tester);
    });

    testWidgets('back in the app: asks at once; nothing while away', (tester) async {
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier((PeopleCall.ok, const [PeopleHome(home: _a, pending: true)], 0));
      await pump(tester, verifier);
      final first = verifier.asked;
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(peopleWaitEvery * 4);
      await settle(tester);
      expect(verifier.asked, first, reason: 'in the background');
      verifier.answer = (PeopleCall.ok, const [PeopleHome(home: _a, gates: _gates)], 0);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(tester);
      expect(verifier.asked, greaterThan(first));
      expect(spinner, findsNothing);
      expect(find.text('Front'), findsOneWidget);
      await end(tester);
    });

    testWidgets('an answer that comes after the screen is gone changes nothing', (tester) async {
      const waits = (PeopleCall.ok, [PeopleHome(home: _a, pending: true)], 0);
      await start(const [PeopleHome(home: _a, pending: true)]);
      final verifier = _Verifier(waits);
      await pump(tester, verifier);
      final hold = Completer<void>();
      verifier.held.add((hold, (PeopleCall.signedOut, const [], 0)));
      await tester.pump(peopleWaitEvery);
      final asked = verifier.asked;
      await end(tester);
      hold.complete();
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.pump(peopleWaitEvery * 4);
      expect(verifier.asked, asked, reason: 'gone: no more asks');
    });
  });
}
