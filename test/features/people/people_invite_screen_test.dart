import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/core/router/first_run_redirect.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart' show Connection;
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/onboarding/setup/ha_link.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_code_again.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_invite_screen.dart';
import 'package:zigdash/features/people/people_wait_poll.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

/// The verifier, as the invite screen uses it.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  PeopleSession? signedIn;
  PeopleAccept accept = PeopleAccept.accepted;
  PeopleCall homesAnswer = PeopleCall.ok;

  @override
  Future<PeopleSession?> session() async => signedIn;

  PeopleVerify verify = PeopleVerify.signedIn;

  @override
  Future<PeopleCall> dropPush() async {
    calls.add('dropPush');
    return PeopleCall.ok;
  }

  @override
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async => calls.add('endSession');

  @override
  Future<void> forgetSession() async {
    calls.add('forgetSession');
    signedIn = null;
  }

  /// The language each notice was asked in.
  final noticeLangs = <String?>[];

  @override
  Future<PeopleNotice?> notice({String? lang}) async {
    noticeLangs.add(lang);
    calls.add('notice');
    return const PeopleNotice(text: 'We keep your number.', version: '1');
  }

  @override
  Future<PeopleStart> startSignIn(String contact, PeopleNotice notice,
      {String lang = 'en', bool byNumber = false, RemoteHome? login}) async {
    calls.add('start $contact $lang${login == null ? '' : ' login'}');
    return peopleEmail(contact) == null ? PeopleStart.badEmail : start;
  }

  /// What a start with an address comes to.
  PeopleStart start = PeopleStart.sent;

  @override
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    calls.add('verify $contact $code');
    if (verify != PeopleVerify.signedIn) return verify;
    signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com');
    return PeopleVerify.signedIn;
  }

  @override
  Future<(PeopleAccept, String?)> acceptInvite(String token) async {
    calls.add('accept $token');
    return (accept, accept == PeopleAccept.accepted ? '0123456789abcdef' : null);
  }

  /// Set: each ask for the Homes waits for its own completer in [holds],
  /// and answers with what is listed once it is let go.
  var holdHomes = false;
  final holds = <Completer<void>>[];

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    calls.add('homes');
    if (holdHomes) {
      final hold = Completer<void>();
      holds.add(hold);
      await hold.future;
    }
    if (homesAnswer != PeopleCall.ok) return (homesAnswer, const <PeopleHome>[], 0);
    return (PeopleCall.ok, has, waiting);
  }

  /// The Homes the verifier lists, and how many this phone waits in.
  List<PeopleHome> has = const [PeopleHome(home: '0123456789abcdef', gates: [PeopleGate(key: 'g1', name: 'Front')])];
  int waiting = 0;
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
  });

  /// [connections]: this phone's connections, none by default.
  Future<ProviderContainer> pump(WidgetTester tester, {String at = '/i/tok1', Stream<List<Connection>>? connections}) async {
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      peopleClientProvider.overrideWithValue(verifier),
      // No hub on this phone: the sign-in opens what it did before (people-polish.md, change 4).
      connectionsStreamProvider.overrideWith((ref) => connections ?? Stream.value(const [])),
    ]);
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: Routes.peopleInvite,
          redirect: (_, s) => Routes.peopleInviteRedirect(s.uri),
          builder: (_, s) => PeopleInviteScreen(token: s.pathParameters['token']!),
        ),
        GoRoute(path: Routes.peopleSignIn, builder: (_, _) => const PeopleInviteScreen()),
        GoRoute(path: Routes.start, builder: (_, _) => const Text('start')),
        GoRoute(path: '/people/:home', builder: (_, s) => Text('people ${s.pathParameters['home']}')),
      ],
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> accept(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('people-accept')));
    await tester.pumpAndSettle();
  }

  testWidgets('signed in: nothing until Accept, then the new Home opens', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    final container = await pump(tester);
    expect(verifier.calls, isEmpty, reason: 'a link alone never accepts');
    await accept(tester);
    expect(verifier.calls, ['accept tok1', 'homes']);
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
    expect(container.read(peopleHomesProvider).single.home, '0123456789abcdef');
  });

  testWidgets('signed in: says what it is, and back leaves without accepting', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    await pump(tester);
    expect(find.text("You're invited to open a gate"), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-invite-back')));
    await tester.pumpAndSettle();
    expect(find.text('start'), findsOneWidget);
    expect(verifier.calls, isEmpty);
  });

  testWidgets('someone else signed in on this phone: said, and signed out for the invited person', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'd***@g***.com');
    await pump(tester);
    expect(tester.widget<Text>(find.byKey(const Key('people-signed-in'))).data, contains('d***@g***.com'));
    await tester.tap(find.byKey(const Key('people-not-you')));
    await tester.pumpAndSettle();
    expect(verifier.calls, ['dropPush', 'endSession', 'forgetSession', 'notice']);
    expect(find.byKey(const Key('people-notice')), findsOneWidget);
  });

  testWidgets('a key someone else has: back to the address, for a new code', (tester) async {
    verifier.verify = PeopleVerify.deviceTaken;
    await pump(tester);
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    // Back from the code is the address, kept.
    await tester.tap(find.byKey(const Key('people-invite-back')));
    await tester.pumpAndSettle();
    expect(find.text('noa@gmail.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-code')), '123456');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('This phone needs a new code. Send it again.'), findsOneWidget);
    expect(find.byKey(const Key('people-send-code')), findsOneWidget);
  });

  group('Send a new code (people-polish.md, change 3)', () {
    Future<void> toCode(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
    }

    TextButton again(WidgetTester tester) => tester.widget<TextButton>(find.byKey(const Key('people-code-again')));
    String code(WidgetTester tester) => tester.widget<TextField>(find.byKey(const Key('people-code'))).controller!.text;

    testWidgets('starts again with the same address, off for 30 s from each send, and clears the code', (tester) async {
      await pump(tester);
      await toCode(tester);
      expect(again(tester).onPressed, isNull, reason: 'the code that opened the step was just sent');
      await tester.enterText(find.byKey(const Key('people-code')), '12');
      await tester.pump(peopleCodeAgainAfter - const Duration(seconds: 1));
      expect(again(tester).onPressed, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(again(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('people-code-again')));
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c.startsWith('start')), ['start noa@gmail.com en', 'start noa@gmail.com en']);
      expect(code(tester), isEmpty);
      expect(again(tester).onPressed, isNull, reason: 'off again after the new code');
      await tester.pump(peopleCodeAgainAfter);
      expect(again(tester).onPressed, isNotNull);
    });

    testWidgets('a new code refused: said, and the code typed stays', (tester) async {
      await pump(tester);
      await toCode(tester);
      await tester.enterText(find.byKey(const Key('people-code')), '12');
      await tester.pump(peopleCodeAgainAfter);
      verifier.start = PeopleStart.tooMany;
      await tester.tap(find.byKey(const Key('people-code-again')));
      await tester.pumpAndSettle();
      expect(find.text('Too many codes. Try again later.'), findsOneWidget);
      expect(code(tester), '12');
    });

    testWidgets('back to the address and a new code: off again for 30 s', (tester) async {
      await pump(tester);
      await toCode(tester);
      await tester.pump(peopleCodeAgainAfter);
      await tester.tap(find.byKey(const Key('people-invite-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
      expect(again(tester).onPressed, isNull);
    });

    testWidgets('the screen gone while the button waits: nothing left running', (tester) async {
      await pump(tester);
      await toCode(tester);
      await tester.tap(find.byKey(const Key('people-invite-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-invite-back')));
      await tester.pumpAndSettle();
      expect(find.text('start'), findsOneWidget);
      // A timer still pending here would fail the test as it ends.
    });
  });

  testWidgets('signed out: sign-in first, then the invite', (tester) async {
    final container = await pump(tester);
    expect(find.byKey(const Key('people-notice')), findsOneWidget);
    expect(verifier.calls, ['notice']);
    expect(verifier.noticeLangs, ['en'], reason: 'the app\'s language');
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('people-email'))).keyboardType, TextInputType.emailAddress);
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    expect(find.text('Code from the email'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('people-code')), '123456');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();
    expect(verifier.calls, ['notice', 'start noa@gmail.com en', 'verify noa@gmail.com 123456', 'accept tok1', 'homes']);
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
    expect(container.read(peopleHomesProvider), hasLength(1));
  });

  testWidgets('signed out: a bad address, then email off, said on the address step', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-email')), 'a.@x.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an email address'), findsOneWidget);
    verifier.start = PeopleStart.sendDown;
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    expect(find.text("Codes can't be sent right now. Try again later."), findsOneWidget);
    expect(find.byKey(const Key('people-email')), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('verify')), isEmpty);
  });

  testWidgets('accepted, the Homes not reached: the new Home opens all the same', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    verifier.homesAnswer = PeopleCall.unreachable;
    final container = await pump(tester);
    await accept(tester);
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
    expect(container.read(peopleHomesProvider).single.home, '0123456789abcdef');
  });

  testWidgets('410: one message, nothing joined', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    verifier.accept = PeopleAccept.gone;
    verifier.has = const [];
    final container = await pump(tester);
    await accept(tester);
    expect(find.text('This invite no longer works'), findsOneWidget);
    expect(verifier.calls, ['accept tok1', 'homes']);
    expect(container.read(peopleHomesProvider), isEmpty);
    await tester.tap(find.byKey(const Key('people-invite-continue')));
    await tester.pumpAndSettle();
    expect(find.text('start'), findsOneWidget);
  });

  Future<void> signIn(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-code')), '123456');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();
  }

  testWidgets('signed in with a used link: the gate they have opens', (tester) async {
    verifier.accept = PeopleAccept.gone;
    await pump(tester);
    await signIn(tester);
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
  });

  testWidgets('a used link on a new phone: waits for the owner, then opens', (tester) async {
    verifier
      ..accept = PeopleAccept.gone
      ..has = const []
      ..waiting = 1;
    await pump(tester);
    await signIn(tester);
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    expect(find.text('This invite no longer works'), findsNothing);
    expect(find.byKey(const Key('people-not-you')), findsOneWidget);

    // Not reached: said, still waiting, one button to try again.
    verifier.homesAnswer = PeopleCall.unreachable;
    await tester.tap(find.byKey(const Key('people-invite-check')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    expect(find.byKey(const Key('people-retry')), findsNothing);

    // Approved meanwhile: coming back to the app is enough.
    verifier
      ..homesAnswer = PeopleCall.ok
      ..has = const [PeopleHome(home: '0123456789abcdef')]
      ..waiting = 0;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
  });

  testWidgets('signed in before, with gates: a link that no longer works says so', (tester) async {
    await prefs.setString('people_homes', '[{"home":"0123456789abcdef","role":"member","gates":[]}]');
    verifier
      ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
      ..accept = PeopleAccept.gone;
    await pump(tester);
    await accept(tester);
    expect(find.text('This invite no longer works'), findsOneWidget);
    expect(find.byKey(const Key('people-not-you')), findsOneWidget);
  });

  testWidgets('without an invite: signs in and opens the gate, accepting nothing', (tester) async {
    verifier.has = const [
      PeopleHome(home: 'waits', pending: true),
      PeopleHome(home: 'opens'),
    ];
    await pump(tester, at: Routes.peopleSignIn);
    expect(find.text('Gate access'), findsOneWidget);
    await signIn(tester);
    expect(find.text('people opens'), findsOneWidget, reason: 'one it may open comes first');
    expect(verifier.calls.where((c) => c.startsWith('accept')), isEmpty);
  });

  testWidgets('an owner with an old link: not their own Home as a person', (tester) async {
    verifier
      ..accept = PeopleAccept.gone
      ..has = const [PeopleHome(home: 'mine', role: 'owner')];
    await pump(tester);
    await signIn(tester);
    expect(find.text('This invite no longer works'), findsOneWidget);
  });

  testWidgets("another person signs in: the last one's kept Homes are not theirs", (tester) async {
    await prefs.setString('people_homes', '[{"home":"theirs","role":"member","name":"Beach","gates":[]}]');
    verifier
      ..has = const []
      ..waiting = 1;
    final container = await pump(tester, at: Routes.peopleSignIn);
    await signIn(tester);
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    expect(container.read(peopleHomesProvider), isEmpty);
  });

  testWidgets('without an invite, signed in already: no second sign-in; waiting or nothing shared is said', (tester) async {
    verifier
      ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
      ..has = const []
      ..waiting = 1;
    await pump(tester, at: Routes.peopleSignIn);
    expect(verifier.calls, ['homes']);
    expect(find.text('Waiting for the owner to approve this phone'), findsOneWidget);
    verifier.waiting = 0;
    await tester.tap(find.byKey(const Key('people-invite-check')));
    await tester.pumpAndSettle();
    expect(find.text('No gate is shared with you here. If you have an invite, open its link.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-not-you')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-notice')), findsOneWidget);
  });

  group('the waiting step asks again by itself (people-invite-simple.md A1)', () {
    int homesAsked() => verifier.calls.where((c) => c == 'homes').length;

    testWidgets('every 15 s, silently; the Home opens once the owner approves', (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      await pump(tester, at: Routes.peopleSignIn);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      final first = homesAsked();
      await tester.pump(peopleWaitEvery);
      await tester.pumpAndSettle();
      expect(homesAsked(), first + 1);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const Key('people-invite-check'))).onPressed, isNotNull);
      verifier
        ..has = const [PeopleHome(home: '0123456789abcdef')]
        ..waiting = 0;
      await tester.pump(peopleWaitEvery);
      await tester.pumpAndSettle();
      expect(find.text('people 0123456789abcdef'), findsOneWidget);
    });

    testWidgets('an error showing stays; only a Home to open moves the screen on', (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      await pump(tester, at: Routes.peopleSignIn);
      verifier.homesAnswer = PeopleCall.unreachable;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-error')), findsOneWidget);
      final first = homesAsked();
      // Not reached again, then heard but still waiting: the error and the button stay as they are.
      await tester.pump(peopleWaitEvery);
      await tester.pumpAndSettle();
      verifier.homesAnswer = PeopleCall.ok;
      await tester.pump(peopleWaitEvery);
      await tester.pumpAndSettle();
      expect(homesAsked(), first + 2);
      expect(find.byKey(const Key('people-error')), findsOneWidget);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('people-invite-check'))).onPressed, isNotNull);
      // Nothing shared any more (removed meanwhile): said only on the button's ask.
      verifier.waiting = 0;
      await tester.pump(peopleWaitEvery);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-none')), findsOneWidget);
      // Past waiting: no more asks of its own.
      final asked = homesAsked();
      await tester.pump(peopleWaitEvery * 4);
      await tester.pumpAndSettle();
      expect(homesAsked(), asked);
    });

    testWidgets('while the button asks, none of its own', (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      await pump(tester, at: Routes.peopleSignIn);
      verifier.holdHomes = true;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pump();
      expect(verifier.holds, hasLength(1));
      await tester.pump(peopleWaitEvery);
      expect(verifier.holds, hasLength(1));
      verifier.holds.single.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
    });

    testWidgets("an answer of its own that comes after the button's changes nothing", (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      await pump(tester, at: Routes.peopleSignIn);
      verifier.holdHomes = true;
      // An ask of its own, then the button's, both held.
      await tester.pump(peopleWaitEvery);
      expect(verifier.holds, hasLength(1));
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pump();
      expect(verifier.holds, hasLength(2));
      // The button's answer: nothing shared any more.
      verifier.waiting = 0;
      verifier.holds[1].complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-none')), findsOneWidget);
      // Its own answer comes last and lists a Home: the screen stays as the button left it.
      verifier.has = const [PeopleHome(home: '0123456789abcdef')];
      verifier.holds[0].complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-none')), findsOneWidget);
      expect(find.text('people 0123456789abcdef'), findsNothing);
    });

    testWidgets("its own ask stands down when the button's starts while it reads this phone's hubs", (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      // This phone's connections never come: each ask waits its 2 s for them.
      await pump(tester, at: Routes.peopleSignIn, connections: StreamController<List<Connection>>().stream);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      // Its own ask hears a Home, then waits for the connections.
      verifier
        ..has = const [PeopleHome(home: '0123456789abcdef')]
        ..waiting = 0;
      await tester.pump(peopleWaitEvery);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget, reason: 'still reading them');
      // The button's ask starts meanwhile, and is held.
      verifier.holdHomes = true;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pump();
      expect(verifier.holds, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('people 0123456789abcdef'), findsNothing, reason: 'its own ask opens nothing while the button asks');
      // The button's answer: nothing shared any more.
      verifier
        ..has = const []
        ..waiting = 0;
      verifier.holds.single.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-none')), findsOneWidget);
      expect(find.text('people 0123456789abcdef'), findsNothing);
    });

    testWidgets('in the background: no asks of its own; back in the app: one at once', (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const []
        ..waiting = 1;
      await pump(tester, at: Routes.peopleSignIn);
      final first = homesAsked();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(peopleWaitEvery * 4);
      await tester.pumpAndSettle();
      expect(homesAsked(), first, reason: 'in the background');
      verifier
        ..has = const [PeopleHome(home: '0123456789abcdef')]
        ..waiting = 0;
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(homesAsked(), first + 1);
      expect(find.text('people 0123456789abcdef'), findsOneWidget);
    });
  });

  testWidgets('not reached: says so, and tries again', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    verifier.accept = PeopleAccept.unreachable;
    await pump(tester);
    await accept(tester);
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    verifier.accept = PeopleAccept.accepted;
    await tester.tap(find.byKey(const Key('people-retry')));
    await tester.pumpAndSettle();
    expect(find.text('people 0123456789abcdef'), findsOneWidget);
  });

  test('an invite opens from https://zigdash.app or the app itself only', () {
    expect(Routes.isPeopleInviteLink(Uri.parse('https://zigdash.app/i/tok1')), isTrue);
    expect(Routes.isPeopleInviteLink(Uri.parse('/i/tok1')), isTrue);
    for (final link in [
      'https://relay.zigdash.app/i/tok1',
      'https://evil.example/i/tok1',
      'https://zigdash.app.evil.example/i/tok1',
      'https://zigdash.app:8443/i/tok1',
      'http://zigdash.app/i/tok1',
      'zigdash://home/i/tok1',
      'zigdash://i/tok1',
    ]) {
      expect(Routes.isPeopleInviteLink(Uri.parse(link)), isFalse, reason: link);
    }
    expect(Routes.peopleInviteRedirect(Uri.parse('https://evil.example/i/tok1')), Routes.start);
  });

  testWidgets('an invite from https://zigdash.app opens; from another host, nothing', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    await pump(tester, at: 'https://zigdash.app/i/tok1');
    expect(find.byKey(const Key('people-accept')), findsOneWidget);
    await pump(tester, at: 'https://relay.zigdash.app/i/tok1');
    expect(find.byKey(const Key('people-accept')), findsNothing);
    expect(find.text('start'), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('accept')), isEmpty);
  });

  test('first run lets an invite through', () {
    expect(firstRunRedirect(needsSetup: true, location: '/i/tok1', startLocation: Routes.start), isNull);
    expect(firstRunRedirect(needsSetup: true, location: Routes.peopleSignIn, startLocation: Routes.start), isNull);
    expect(firstRunRedirect(needsSetup: true, location: '/i', startLocation: Routes.start), Routes.setup);
  });

  // people P16c: an invite through Google Play's install referrer.
  testWidgets('a referrer invite opens the invite screen on a first start, and accepts nothing', (tester) async {
    const channel = MethodChannel('zigdash/referrer');
    const token = 'Ab3_-xYz0123456789AbCd';
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => 'zigdash_invite=$token');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final links = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(links.dispose);
    final route = (await tester.runAsync(() => links.read(haLinksProvider).takeReferrer()))!;
    expect(firstRunRedirect(needsSetup: true, location: route, startLocation: Routes.start), isNull,
        reason: 'no Home of its own: the invite, never setup');
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
    await pump(tester, at: route);
    expect(find.byKey(const Key('people-accept')), findsOneWidget);
    expect(verifier.calls, isEmpty, reason: 'a referrer alone never accepts');
    await accept(tester);
    expect(verifier.calls, ['accept $token', 'homes']);
    expect(await tester.runAsync(() => links.read(haLinksProvider).takeReferrer()), isNull,
        reason: 'a second start opens nothing');
  });
}
