// Settings › Gate access for a signed-out owner (docs/design/people-polish.md,
// change 4, D1 (a)): the row on a phone that keeps a People device key, and
// its sign-in in back mode, which returns to Settings on a phone with a hub.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/last_dashboard_store.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/people/people_account.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_invite_screen.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/settings_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';

final _stamp = DateTime(2026, 12, 14);

Connection _connection(String id, String host) => Connection(
      transport: ConnectionTransport.mqtt,
      id: id,
      name: id == 'demo' ? 'Demo' : 'My Home',
      host: host,
      port: 1883,
      protocol: MqttProtocol.tcp,
      keepAliveSeconds: 60,
      autoConnect: true,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

final _hub = _connection('c1', '192.168.1.64');
final _demo = _connection('demo', demoHost);

const _own = PeopleHome(home: 'mine', role: 'owner');
const _shared = PeopleHome(home: 'theirs');
const _session = PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com');

class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  PeopleSession? signedIn;

  /// Set: reading the sign-in waits for it; [sessionError]: it fails.
  Completer<void>? sessionHold;
  Object? sessionError;

  /// The device key, as secure storage keeps it; [keyError]: unreadable.
  var deviceKey = true;
  Object? keyError;

  List<PeopleHome> has = const [];
  int waiting = 0;

  @override
  Future<PeopleSession?> session() async {
    await sessionHold?.future;
    if (sessionError case final e?) throw e;
    return signedIn;
  }

  @override
  Future<bool> hasDeviceKey() async {
    if (keyError case final e?) throw e;
    return deviceKey;
  }

  @override
  Future<PeopleNotice?> notice({String? lang}) async => const PeopleNotice(text: 'We keep your address.', version: '3');

  @override
  Future<PeopleStart> startSignIn(String contact, PeopleNotice notice, {String lang = 'en', bool byNumber = false, RemoteHome? login}) async =>
      PeopleStart.sent;

  @override
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    signedIn = _session;
    deviceKey = true;
    return PeopleVerify.signedIn;
  }

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async => (PeopleCall.ok, has, waiting);

  @override
  Future<PeopleCall> dropPush() async => PeopleCall.ok;

  @override
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async {}

  @override
  Future<void> forgetSession() async => signedIn = null;

  @override
  Future<void> forgetDevice() async {
    signedIn = null;
    deviceKey = false;
  }

  @override
  Future<(PeopleDelete, Set<String>)> deleteAccount() async => (PeopleDelete.deleted, const <String>{});
}

class _Push extends PeoplePush {
  _Push(super.ref);
  final syncs = <bool>[];

  @override
  Future<void> sync({bool again = false}) async => syncs.add(again);

  @override
  Future<void> forget({bool tell = false, bool all = false, Duration within = const Duration(seconds: 4)}) async {}
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;
  late _Push push;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'last_dashboard_connection': 'c1'});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
  });

  /// Settings on a phone with [connections], the sign-in and the other
  /// screens it may lead to as plain pages.
  Future<ProviderContainer> open(WidgetTester tester, {List<Connection>? connections}) async {
    final homes = connections ?? [_hub];
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      peopleClientProvider.overrideWithValue(verifier),
      peoplePushProvider.overrideWith((ref) => push = _Push(ref)),
      connectionsStreamProvider.overrideWith((ref) => Stream.value(homes)),
      connectionStatusProvider.overrideWith((ref, _) => Stream.value(MqttStatus.connected)),
      connectionEndpointProvider.overrideWith((ref, _) => Stream.value(MqttEndpoint.local)),
      appVersionProvider.overrideWith((ref) async => '3.16.0 (160)'),
    ]);
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: Routes.settings,
      routes: [
        GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
        GoRoute(path: Routes.peopleSignIn, builder: (_, s) => PeopleInviteScreen.signIn(s.uri)),
        GoRoute(path: Routes.settingsGateAccess, builder: (_, _) => const Text('account')),
        GoRoute(path: Routes.peopleHomePattern, builder: (_, s) => Text('people ${s.pathParameters['home']}')),
        GoRoute(path: Routes.start, builder: (_, _) => const Text('start')),
        GoRoute(path: Routes.setup, builder: (_, _) => const Text('setup')),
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

  final signInRow = find.byKey(const Key('settings-gate-sign-in'));
  final accountRow = find.byKey(const Key('settings-gate-access'));

  Future<void> tapRow(WidgetTester tester) async {
    await tester.scrollUntilVisible(signInRow, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(signInRow);
    await tester.pumpAndSettle();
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

  group('the row', () {
    testWidgets('signed out, with a device key: Gate access, to sign in again', (tester) async {
      await open(tester);
      expect(signInRow, findsOneWidget);
      expect(accountRow, findsNothing);
      expect(find.descendant(of: signInRow, matching: find.text('Gate access')), findsOneWidget);
    });

    testWidgets('signed in: the account row, as before', (tester) async {
      verifier.signedIn = _session;
      await open(tester);
      expect(accountRow, findsOneWidget);
      expect(signInRow, findsNothing);
    });

    testWidgets('no device key (never signed in, or someone else\'s only): hidden', (tester) async {
      verifier.deviceKey = false;
      await open(tester);
      expect(signInRow, findsNothing);
      expect(accountRow, findsNothing);
    });

    testWidgets('the key unreadable: hidden', (tester) async {
      verifier.keyError = PlatformExceptionLike();
      await open(tester);
      expect(signInRow, findsNothing);
    });

    testWidgets('while the sign-in is read, or when it can\'t be: hidden', (tester) async {
      verifier.sessionHold = Completer<void>();
      await open(tester);
      expect(signInRow, findsNothing);
      verifier.sessionHold!.complete();
      await tester.pumpAndSettle();
      expect(signInRow, findsOneWidget, reason: 'settled empty now');
    });

    testWidgets('a sign-in that can\'t be read: hidden', (tester) async {
      verifier.sessionError = StateError('keychain');
      await open(tester);
      expect(signInRow, findsNothing);
    });

    testWidgets('the account found gone while Settings is open: the row hides at once', (tester) async {
      final container = await open(tester);
      expect(signInRow, findsOneWidget);
      await container.read(peopleAccountProvider).accountGone('ph1', const {});
      await tester.pumpAndSettle();
      expect(signInRow, findsNothing);
    });

    testWidgets('after Delete my account: hidden', (tester) async {
      verifier.signedIn = _session;
      final container = await open(tester);
      expect(accountRow, findsOneWidget);
      await container.read(peopleAccountProvider).delete();
      await tester.pumpAndSettle();
      expect(accountRow, findsNothing);
      expect(signInRow, findsNothing);
    });

    testWidgets('signed out after signing in on an older version (the key, nothing else): shown', (tester) async {
      verifier.signedIn = _session;
      final container = await open(tester);
      expect(accountRow, findsOneWidget);
      await container.read(peopleAccountProvider).signOut();
      await tester.pumpAndSettle();
      expect(signInRow, findsOneWidget);
    });
  });

  group('its sign-in (back mode)', () {
    testWidgets('a hub, a shared Home too: back to Settings, the Homes listed, no start screen changed', (tester) async {
      verifier.has = const [_own, _shared];
      final container = await open(tester);
      final start = container.read(lastDashboardStoreProvider).startLocation;
      await tapRow(tester);
      expect(find.text('Gate access'), findsOneWidget, reason: 'the sign-in\'s title');
      await signIn(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.textContaining('people '), findsNothing);
      expect(container.read(peopleHomesProvider).map((h) => h.home), ['mine', 'theirs']);
      expect(container.read(lastDashboardStoreProvider).startLocation, start);
      expect(accountRow, findsOneWidget, reason: 'signed in now');
    });

    testWidgets('a hub, own Homes only: back to Settings', (tester) async {
      verifier.has = const [_own];
      await open(tester);
      await tapRow(tester);
      await signIn(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.textContaining('people '), findsNothing);
    });

    testWidgets('no Home: waiting, then nothing shared; back returns to Settings', (tester) async {
      verifier
        ..has = const []
        ..waiting = 1;
      await open(tester);
      await tapRow(tester);
      await signIn(tester);
      expect(find.byKey(const Key('people-invite-waiting')), findsOneWidget);
      verifier.waiting = 0;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-invite-none')), findsOneWidget);
      await tester.tap(find.byKey(const Key('people-invite-back')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('a wait that ends going back: push registers again', (tester) async {
      verifier
        ..has = const []
        ..waiting = 1;
      await open(tester);
      await tapRow(tester);
      await signIn(tester);
      verifier
        ..has = const [_own]
        ..waiting = 0;
      await tester.tap(find.byKey(const Key('people-invite-check')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(push.syncs, contains(true));
    });

    testWidgets('no hub (only the demo home): the Home opens, as the plain sign-in does', (tester) async {
      verifier.has = const [_own];
      await open(tester, connections: [_demo]);
      await tapRow(tester);
      await signIn(tester);
      expect(find.text('people mine'), findsOneWidget);
    });

    testWidgets('the email field has no invite hint; the plain sign-in keeps it', (tester) async {
      await open(tester);
      await tapRow(tester);
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      expect(find.text('The address your invite was sent to'), findsNothing);
      expect(tester.widget<TextField>(find.byKey(const Key('people-email'))).decoration?.helperText, isNull);

      final plain = PeopleInviteScreen.signIn(Uri.parse(Routes.peopleSignIn));
      expect(plain.back, isFalse);
      expect(PeopleInviteScreen.signIn(Uri.parse(Routes.peopleSignInBack)).back, isTrue);
    });
  });
}

/// An unreadable keychain, as the plugin reports it.
class PlatformExceptionLike implements Exception {}
