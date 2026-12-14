// Where the People sign-in without an invite ends (docs/design/people-polish.md,
// change 4): one test per cell of the plan's table, the hub check (the demo
// home and a slow read count as no hub), and the sign-in opened from Setup.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_invite_screen.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/remote_home.dart';

final _stamp = DateTime(2026, 12, 14);

Connection _connection(String id, String host) => Connection(
      transport: ConnectionTransport.mqtt,
      id: id,
      name: id,
      host: host,
      port: 1883,
      protocol: MqttProtocol.tcp,
      keepAliveSeconds: 60,
      autoConnect: true,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

final _hub = _connection('hub', '192.168.1.64');
final _demo = _connection('demo', demoHost);

const _own = PeopleHome(home: 'mine', role: 'owner');
const _shared = PeopleHome(home: 'theirs');

/// The verifier, as the sign-in uses it.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  PeopleSession? signedIn;

  @override
  Future<PeopleSession?> session() async => signedIn;

  @override
  Future<PeopleNotice?> notice({String? lang}) async => const PeopleNotice(text: 'We keep your address.', version: '3');

  @override
  Future<PeopleStart> startSignIn(String contact, PeopleNotice notice, {String lang = 'en', bool byNumber = false, RemoteHome? login}) async =>
      PeopleStart.sent;

  @override
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com');
    return PeopleVerify.signedIn;
  }

  @override
  Future<PeopleCall> dropPush() async => PeopleCall.ok;

  @override
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async {}

  @override
  Future<void> forgetSession() async => signedIn = null;

  /// The Homes the verifier lists, and how many this phone waits in.
  List<PeopleHome> has = const [];
  int waiting = 0;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    calls.add('homes');
    return (PeopleCall.ok, has, waiting);
  }
}

/// Push as the sign-in asks it: each sync recorded, nothing sent.
class _Push extends PeoplePush {
  _Push(super.ref);
  final syncs = <bool>[];

  @override
  Future<void> sync({bool again = false}) async => syncs.add(again);
}

void main() {
  group('peopleSignInEnd: the plan\'s table', () {
    PeopleSignInEnd end({bool invite = false, bool back = false, required bool hub, List<PeopleHome> homes = const [], bool waiting = false}) =>
        peopleSignInEnd(invite: invite, back: back, hub: hub, homes: homes, waiting: waiting);

    Matcher opens(String home) => isA<PeopleSignInOpens>().having((e) => e.home, 'home', home);
    Matcher stays(PeopleSignInWhy why) => isA<PeopleSignInStays>().having((e) => e.why, 'why', why);
    final back = isA<PeopleSignInBack>();

    test('from Setup or the first screen, no hub: the shared Home; else the first own; else waiting or nothing shared', () {
      expect(end(hub: false, homes: const [_own, _shared]), opens('theirs'));
      expect(end(hub: false, homes: const [_own, PeopleHome(home: 'mine2', role: 'owner')]), opens('mine'));
      expect(end(hub: false, waiting: true), stays(PeopleSignInWhy.waiting));
      expect(end(hub: false), stays(PeopleSignInWhy.none));
    });

    test('from Setup, a hub: the shared Home; own Homes only stop on nothing shared', () {
      expect(end(hub: true, homes: const [_own, _shared]), opens('theirs'));
      expect(end(hub: true, homes: const [_own]), stays(PeopleSignInWhy.none));
      expect(end(hub: true, homes: const [PeopleHome(home: 'mine', role: 'owner', pending: true)]), stays(PeopleSignInWhy.none));
      expect(end(hub: true, waiting: true), stays(PeopleSignInWhy.waiting));
      expect(end(hub: true), stays(PeopleSignInWhy.none));
    });

    test('Settings › Gate access, a hub: back to Settings with any Home, its own or shared', () {
      expect(end(back: true, hub: true, homes: const [_shared]), back);
      expect(end(back: true, hub: true, homes: const [_own]), back);
      expect(end(back: true, hub: true, waiting: true), stays(PeopleSignInWhy.waiting));
      expect(end(back: true, hub: true), stays(PeopleSignInWhy.none));
    });

    test('Settings › Gate access, no hub: as from Setup with no hub', () {
      expect(end(back: true, hub: false, homes: const [_own, _shared]), opens('theirs'));
      expect(end(back: true, hub: false, homes: const [_own]), opens('mine'));
      expect(end(back: true, hub: false, waiting: true), stays(PeopleSignInWhy.waiting));
      expect(end(back: true, hub: false), stays(PeopleSignInWhy.none));
    });

    test('an invite: only a shared Home opens, the one it may open first; else waiting or the invite gone', () {
      expect(end(invite: true, hub: false, homes: const [PeopleHome(home: 'waits', pending: true), _shared]), opens('theirs'));
      expect(end(invite: true, hub: false, homes: const [PeopleHome(home: 'waits', pending: true)]), opens('waits'));
      expect(end(invite: true, hub: false, homes: const [_own]), stays(PeopleSignInWhy.gone));
      expect(end(invite: true, hub: false, waiting: true), stays(PeopleSignInWhy.waiting));
      expect(end(invite: true, hub: false), stays(PeopleSignInWhy.gone));
    });
  });

  group('peopleHasHub', () {
    test('a connection other than the demo home is a hub', () async {
      expect(await peopleHasHub(Future.value([_hub])), isTrue);
      expect(await peopleHasHub(Future.value([_demo, _hub])), isTrue);
    });

    test('only the demo home, none, an error or no answer in time: no hub', () async {
      expect(await peopleHasHub(Future.value([_demo])), isFalse);
      expect(await peopleHasHub(Future.value(const <Connection>[])), isFalse);
      expect(await peopleHasHub(Future.error(StateError('no database'))), isFalse);
      expect(await peopleHasHub(Completer<List<Connection>>().future, within: const Duration(milliseconds: 10)), isFalse);
    });
  });

  group('the sign-in from Setup', () {
    late SharedPreferences prefs;
    late _Verifier verifier;
    late _Push push;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      verifier = _Verifier();
    });

    /// Setup, as a hub phone or a first-run phone has it, with the sign-in pushed over it.
    Future<ProviderContainer> open(WidgetTester tester, {Stream<List<Connection>>? connections}) async {
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        peoplePushProvider.overrideWith((ref) => push = _Push(ref)),
        connectionsStreamProvider.overrideWith((ref) => connections ?? Stream.value(const [])),
      ]);
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: '/setup',
        routes: [
          GoRoute(
            path: '/setup',
            builder: (context, _) => Scaffold(
              body: TextButton(onPressed: () => context.push(Routes.peopleSignIn), child: const Text('setup')),
            ),
          ),
          GoRoute(path: Routes.peopleSignIn, builder: (_, _) => const PeopleInviteScreen()),
          GoRoute(path: Routes.start, builder: (_, _) => const Text('start')),
          GoRoute(path: Routes.peopleHomePattern, builder: (_, s) => Text('people ${s.pathParameters['home']}')),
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
      await tester.tap(find.text('setup'));
      await tester.pumpAndSettle();
      return container;
    }

    Future<void> signIn(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-email')), 'noa@example.com');
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-code')), '123456');
      await tester.tap(find.byKey(const Key('people-sign-in')));
      await tester.pumpAndSettle();
    }

    final none = find.byKey(const Key('people-invite-none'));

    testWidgets('a hub, own Homes only: stops on nothing shared; back returns to Setup, no Home opened', (tester) async {
      verifier.has = const [_own];
      await open(tester, connections: Stream.value([_hub]));
      await signIn(tester);
      expect(none, findsOneWidget);
      expect(find.text('No gate is shared with you here. If you have an invite, open its link.'), findsOneWidget);
      expect(find.byKey(const Key('people-signed-in')), findsOneWidget, reason: 'who is signed in is shown');
      expect(find.textContaining('people '), findsNothing);
      await tester.tap(find.byKey(const Key('people-invite-back')));
      await tester.pumpAndSettle();
      expect(find.text('setup'), findsOneWidget);
      expect(find.textContaining('people '), findsNothing);
    });

    testWidgets('a hub, own Homes only, signed in already: the same stop, and the screen stays open', (tester) async {
      verifier
        ..signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com')
        ..has = const [_own];
      await open(tester, connections: Stream.value([_hub]));
      expect(none, findsOneWidget);
      expect(find.text('setup'), findsNothing);
    });

    testWidgets('a hub and a shared Home: it opens', (tester) async {
      verifier.has = const [_own, _shared];
      await open(tester, connections: Stream.value([_hub]));
      await signIn(tester);
      expect(find.text('people theirs'), findsOneWidget);
    });

    testWidgets('no hub, own Homes only: the own Home opens, as before', (tester) async {
      verifier.has = const [_own];
      await open(tester);
      await signIn(tester);
      expect(find.text('people mine'), findsOneWidget);
    });

    testWidgets('only the demo home: no hub, so the own Home opens', (tester) async {
      verifier.has = const [_own];
      await open(tester, connections: Stream.value([_demo]));
      await signIn(tester);
      expect(find.text('people mine'), findsOneWidget);
    });

    testWidgets('the connections not read in 2 s: no hub, so the own Home opens', (tester) async {
      verifier.has = const [_own];
      final never = StreamController<List<Connection>>();
      addTearDown(never.close);
      await open(tester, connections: never.stream);
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-email')), 'noa@example.com');
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-code')), '123456');
      await tester.tap(find.byKey(const Key('people-sign-in')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text('people mine'), findsNothing, reason: 'still reading');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('people mine'), findsOneWidget);
    });

    testWidgets('no Home: waiting when the phone waits, else nothing shared', (tester) async {
      verifier
        ..has = const []
        ..waiting = 1;
      await open(tester, connections: Stream.value([_hub]));
      await signIn(tester);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      verifier.waiting = 0;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(none, findsOneWidget);
    });

    testWidgets('no hub, waiting, then approved: the own Home opens', (tester) async {
      verifier
        ..has = const []
        ..waiting = 1;
      await open(tester);
      await signIn(tester);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      verifier
        ..has = const [_own]
        ..waiting = 0;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(find.text('people mine'), findsOneWidget);
      expect(push.syncs, contains(true), reason: 'approved after a wait: push registers again');
    });

    testWidgets('a hub, waiting, then approved for own Homes only: stops on nothing shared', (tester) async {
      verifier
        ..has = const []
        ..waiting = 1;
      await open(tester, connections: Stream.value([_hub]));
      await signIn(tester);
      verifier
        ..has = const [_own]
        ..waiting = 0;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(none, findsOneWidget);
      expect(find.textContaining('people '), findsNothing);
      expect(push.syncs, contains(true), reason: 'the wait ended: push registers again though nothing opens');
    });
  });
}
