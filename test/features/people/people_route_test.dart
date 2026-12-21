import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart' show Connection;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/people/people_account.dart' show peopleSessionProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_flow.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_on_screen.dart';
import 'package:zigdash/features/people/people_route.dart';
import 'package:zigdash/features/people/people_row.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

import '../gates/fake_hub.dart';

const _homeId = 'h1';
final _now = DateTime(2026, 12, 13, 12);

final _login = RemoteHome(
  homeId: _homeId,
  url: 'https://relay.example',
  username: 'u',
  password: 'p',
  key: Uint8List(32),
);

Connection _connection({String host = '192.168.1.10'}) => Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'Home',
  host: host,
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  /// The sign-in this phone keeps (none unless set), or [sessionError].
  PeopleSession? signedIn;
  Object? sessionError;

  /// What asking for the Homes comes to. [homesFailOnce]: the first ask
  /// fails on this phone (as a write of what it heard can), later ones don't.
  (PeopleCall, List<PeopleHome>) served = (PeopleCall.ok, const [PeopleHome(home: _homeId, role: 'owner', name: 'Beach house')]);
  Object? homesFailOnce;

  @override
  Future<PeopleSession?> session() async {
    if (sessionError case final e?) throw e;
    return signedIn;
  }

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    if (homesFailOnce case final e?) {
      homesFailOnce = null;
      throw e;
    }
    return (served.$1, served.$2, 0);
  }

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async => (PeopleCall.ok, const <PeopleMember>[]);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (PeopleCall.ok, const <PeopleInvite>[]);

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async => (PeopleCall.ok, const <PeopleLink>[]);

  @override
  Future<PeopleCall> dropService(RemoteHome login) async => PeopleCall.ok;
}

/// A store whose kept founder status can't be read; the login can.
class _FounderUnreadable extends RemoteHomeStore {
  _FounderUnreadable() : super(const FlutterSecureStorage());

  @override
  Future<Map<String, Object?>?> readFounderJson(String connectionId) => Future.error(StateError('keystore'));
}

/// A store whose secure storage can't be read.
class _BrokenStore extends RemoteHomeStore {
  _BrokenStore() : super(const FlutterSecureStorage());

  @override
  Future<RemoteHome?> read(String connectionId) => Future.error(StateError('keystore'));

  @override
  Future<Map<String, Object?>?> readFounderJson(String connectionId) => Future.error(StateError('keystore'));
}

const _owned = PeopleHome(home: _homeId, role: 'owner', name: 'Beach house');

/// The relay's word that People can be turned on for the Home.
final _offered = FounderStatus(people: true, fetchedAt: _now);

/// The relay, for the real status provider: what it [says] (nothing: no
/// answer), kept as the real one keeps it, and how often it was [asked].
class _Relay extends RemoteSetup {
  _Relay(this._kept) : super(_kept, (_) => throw StateError('no hub in this test'));

  final RemoteHomeStore _kept;
  FounderStatus? says;
  var asked = 0;

  /// Set: the relay's answer waits for it (never completed: no answer).
  Completer<void>? hold;

  @override
  Future<FounderStatus?> founderStatus(String connectionId) async {
    asked++;
    await hold?.future;
    final s = says;
    if (s != null) await _kept.writeFounder(connectionId, s);
    return s;
  }
}

/// The People address (docs/design/people-navigation.md, change 2): opened
/// from a gate page, it decides once what to show.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late int relayAsks;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    hub = FakeHub();
    relayAsks = 0;
  });

  void hubSays(bool on) => hub.send(PeopleTopics.state, {'v': 1, 'on': on}, retain: true);

  /// The gate page with a People row, over the route; Remote control and the
  /// start page as plain pages saying how they were reached.
  Future<ProviderContainer> open(
    WidgetTester tester, {
    Connection? home,
    bool known = true,
    bool sold = true,
    RemoteHome? login,
    bool noLogin = false,
    FounderStatus? founder,
    bool brokenStore = false,
    Future<PeopleHome?> Function()? owned,
    void Function(ProviderContainer c)? before,
    bool tap = true,
    List<Override> extra = const [],
    PeopleClient? client,
    bool realOwner = false,
    bool remoteRow = false,
    FounderStatus? relayFounder,
    FounderStatus? Function()? relayFounderNow,
    Future<FounderStatus?> Function()? relayFounderRead,
    _Relay? relay,
  }) async {
    addTearDown(hub.dispose);
    FlutterSecureStorage.setMockInitialValues({
      if (!noLogin) 'remote_home::c1': jsonEncode((login ?? _login).toJson()),
      if (founder != null) 'remote_founder::c1': jsonEncode(founder.toJson()),
    });
    final router = GoRouter(
      initialLocation: '/gate',
      routes: [
        GoRoute(path: Routes.start, builder: (_, _) => const Scaffold(body: Text('start page'))),
        GoRoute(
          path: '/gate',
          builder: (context, _) => Scaffold(
            appBar: AppBar(title: const Text('Front gate')),
            body: TextButton(
              onPressed: () => context.push(Routes.homePeople('c1')),
              child: const Text('People row'),
            ),
          ),
        ),
        GoRoute(
          path: '/connections/:id/people',
          builder: (_, s) => PeopleRoutePage(connectionId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/settings/home/:id/remote',
          builder: (_, s) => Scaffold(
            appBar: AppBar(title: Text('remote page from=${s.uri.queryParameters['from']}')),
            // Remote control's People part, when a test asks for it, told how
            // the page was reached as RemoteScreen tells it.
            body: remoteRow
                ? PeopleRow(connectionId: s.pathParameters['id']!, fromPeople: s.uri.queryParameters['from'] == 'people')
                : null,
          ),
        ),
      ],
    );
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      connectionByIdProvider.overrideWith((ref, id) async => known && id == 'c1' ? home ?? _connection() : null),
      if (brokenStore) remoteHomeStoreProvider.overrideWithValue(_BrokenStore()),
      remoteSoldProvider.overrideWith((ref) => sold),
      founderNowProvider.overrideWithValue(() => _now),
      // With [relay], the real status: the kept one, or the relay's.
      if (relay != null)
        remoteSetupProvider.overrideWithValue(relay)
      else
        founderStatusProvider.overrideWith((ref, _) async {
          relayAsks++;
          if (relayFounderRead != null) return relayFounderRead();
          return relayFounderNow != null ? relayFounderNow() : relayFounder;
        }),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      if (!realOwner) peopleOwnedHomeProvider.overrideWith((ref, _) => owned == null ? Future.value(null) : owned()),
      peopleClientProvider.overrideWithValue(client ?? _Verifier()),
      // The turn-on steps stop at their first check, quietly.
      peopleBrokerCheckProvider.overrideWithValue((_, {pinnedIp}) async => null),
      homeGatesProvider.overrideWith((ref, _) => const Stream.empty()),
      ...extra,
    ]);
    addTearDown(c.dispose);
    before?.call(c);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ));
    await tester.pumpAndSettle();
    if (tap) {
      await tester.tap(find.text('People row'));
      await tester.pump();
    }
    return c;
  }

  final deciding = find.byKey(const Key('people-route-deciding'));
  final notOffered = find.byKey(const Key('people-route-not-offered'));
  final remoteButton = find.byKey(const Key('people-route-remote'));
  final remoteFromPeople = find.text('remote page from=people');

  /// Back from where the route went: the gate page, never the route again.
  Future<void> backToGate(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('People row'), findsOneWidget);
    expect(find.byType(PeopleRoutePage), findsNothing);
  }

  group('its rows, in order', () {
    testWidgets('1. no such connection on this phone: the start page', (tester) async {
      await open(tester, known: false);
      await tester.pumpAndSettle();
      expect(find.text('start page'), findsOneWidget);
    });

    testWidgets('2. remote control not sold: a People page with one "Turn on remote control" button, which replaces it', (tester) async {
      await open(tester, sold: false);
      await tester.pumpAndSettle();
      expect(find.text('People'), findsOneWidget);
      expect(find.byIcon(Icons.group_outlined), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.text('Turn on remote control'), findsOneWidget);
      await tester.tap(remoteButton);
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
      await backToGate(tester);
    });

    testWidgets('2. no remote login on this phone: the installer line and Back, with no way into Remote control', (tester) async {
      await open(tester, noLogin: true, relayFounder: _offered);
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
      expect(find.text('People is set up by an installer for now.'), findsOneWidget);
      expect(remoteButton, findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(relayAsks, 0);
      await backToGate(tester);
    });

    testWidgets('2. no remote login where remote control isn\'t sold, or can\'t work: the installer line all the same', (tester) async {
      await open(tester, noLogin: true, sold: false, home: _connection(host: demoHost));
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
      expect(remoteButton, findsNothing);
    });

    testWidgets('2. a home remote control can\'t work for (the demo)', (tester) async {
      await open(tester, home: _connection(host: demoHost));
      await tester.pumpAndSettle();
      expect(remoteButton, findsOneWidget);
    });

    testWidgets('2. a deleted home that isn\'t a founder\'s', (tester) async {
      await open(tester, founder: FounderStatus(deleted: true, fetchedAt: _now));
      await tester.pumpAndSettle();
      expect(remoteButton, findsOneWidget);
    });

    testWidgets('2. a founder\'s pass that ended', (tester) async {
      await open(tester, sold: false, founder: FounderStatus(kind: 'founder', expiresAt: _now.subtract(const Duration(days: 1)), fetchedAt: _now));
      await tester.pumpAndSettle();
      expect(remoteButton, findsOneWidget);
    });

    testWidgets('2. a plus Home whose plan ended: said here, with Get Plus in the Play build', (tester) async {
      final paidTo = _now.subtract(const Duration(days: 1));
      await open(tester,
          sold: false,
          founder: FounderStatus(kind: 'plus', expiresAt: paidTo, ended: true, fetchedAt: _now),
          extra: [
            proPlusBuildProvider.overrideWithValue(true),
            proKindProvider.overrideWith((ref) => ProKind.none),
            proStatusProvider.overrideWithValue(ProStatus.locked),
          ]);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-route-plan-ended')), findsOneWidget);
      expect(find.textContaining('Your plan ended. Everything is kept until'), findsOneWidget);
      expect(find.byKey(const Key('plan-get-plus')), findsOneWidget);
      expect(remoteButton, findsNothing);
      expect(find.byType(PeopleScreen), findsNothing);
    });

    testWidgets('2. "Get Plus" brought the Home back: the page decides again, and People opens', (tester) async {
      prefs.setBool(peopleOnKey('c1'), true);
      hub.endpoint = MqttEndpoint.relay;
      final paidTo = _now.subtract(const Duration(days: 1));
      final ended = FounderStatus(kind: 'plus', expiresAt: paidTo, ended: true, fetchedAt: _now);
      var relay = ended;
      final c = await open(tester,
          sold: false,
          owned: () async => _owned,
          founder: ended,
          relayFounderNow: () => relay,
          extra: [
            proPlusBuildProvider.overrideWithValue(true),
            proKindProvider.overrideWith((ref) => ProKind.plus),
            proStatusProvider.overrideWithValue(ProStatus.unlocked),
          ]);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-route-plan-ended')), findsOneWidget);
      // The relay still says ended (a look that changes nothing): the line stays.
      c.invalidate(founderStatusProvider('c1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-route-plan-ended')), findsOneWidget);
      // The upgrade's answer is kept, and the status is read again (runFounderUpgrade).
      relay = FounderStatus(kind: 'plus', expiresAt: _now.add(const Duration(days: 30)), fetchedAt: _now);
      await const FlutterSecureStorage().write(key: 'remote_founder::c1', value: jsonEncode(relay.toJson()));
      c.invalidate(founderStatusProvider('c1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-route-plan-ended')), findsNothing);
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets("a plus Home that runs goes on past row 2 without a purchase on this phone, whatever its clock says",
        (tester) async {
      prefs.setBool(peopleOnKey('c1'), true);
      hub.endpoint = MqttEndpoint.relay;
      await open(tester,
          sold: false,
          owned: () async => _owned,
          founder: FounderStatus(kind: 'plus', expiresAt: _now.subtract(const Duration(days: 30)), fetchedAt: _now));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
      expect(find.byKey(const Key('people-route-plan-ended')), findsNothing);
    });

    testWidgets('2. unreadable secure storage: the People page, with no endless spinner', (tester) async {
      // It counts as no login, as before: so now the installer line.
      await open(tester, brokenStore: true);
      await tester.pumpAndSettle();
      expect(deciding, findsNothing);
      expect(notOffered, findsOneWidget);
      expect(remoteButton, findsNothing);
    });

    testWidgets('a founder\'s home where Pro isn\'t sold goes on past row 2, and the relay is never asked', (tester) async {
      prefs.setBool(peopleOnKey('c1'), true);
      hub.endpoint = MqttEndpoint.relay;
      await open(tester, sold: false, owned: () async => _owned, founder: FounderStatus(kind: 'founder', expiresAt: _now.add(const Duration(days: 30)), fetchedAt: _now));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
      expect(relayAsks, 0);
    });

    testWidgets('3. at home, the hub says off, and the relay offers People: the steps that turn People on', (tester) async {
      hubSays(false);
      await open(tester, owned: () async => _owned, relayFounder: _offered);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleFlow), findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(relayAsks, 1);
    });

    testWidgets('3. at home, the hub says off, and the relay doesn\'t offer People: the installer line and Back', (tester) async {
      hubSays(false);
      await open(tester, owned: () async => _owned, relayFounder: FounderStatus(fetchedAt: _now));
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
      expect(find.text('People is set up by an installer for now.'), findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(remoteButton, findsNothing);
      await backToGate(tester);
    });

    testWidgets('through the home\'s remote address, the hub\'s "off" wins over the kept list: Remote control, not People', (tester) async {
      hub.endpoint = MqttEndpoint.remote;
      prefs.setBool(peopleOnKey('c1'), true);
      hubSays(false);
      await open(tester, owned: () async => _owned);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(find.byType(PeopleScreen), findsNothing);
      expect(remoteFromPeople, findsOneWidget);
    });

    testWidgets('4. at home, the hub says on, and this phone owns the home: People', (tester) async {
      hubSays(true);
      await open(tester, owned: () async => _owned);
      await tester.pumpAndSettle();
      final people = tester.widget<PeopleScreen>(find.byType(PeopleScreen));
      expect((people.home, people.connectionId, people.name), (_homeId, 'c1', 'Beach house'));
      await backToGate(tester);
    });

    testWidgets('4. away, this phone turned People on: People', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      prefs.setBool(peopleOnKey('c1'), true);
      await open(tester, owned: () async => _owned);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('4. away, the owner\'s other phone (never turned People on itself): People', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      await open(tester, owned: () async => _owned);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('a home turned off (offline, and people.on false) goes on to row 5', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      prefs.setBool(peopleOnKey('c1'), false);
      await open(tester, owned: () async => const PeopleHome(home: _homeId, role: 'owner', offline: true));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsNothing);
      expect(remoteFromPeople, findsOneWidget);
    });

    testWidgets('5. the sign-in is read again for the page under it, since Back from a replace never reaches it', (tester) async {
      var reads = 0;
      hubSays(true);
      await open(
        tester,
        extra: [
          peopleSessionProvider.overrideWith((ref) {
            reads++;
            return Future.value(null);
          }),
        ],
        // The gate page under the route watches the sign-in.
        before: (c) => c.listen(peopleSessionProvider, (_, _) {}),
      );
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
      expect(reads, 2);
    });

    testWidgets('5. a phone that doesn\'t own the home: Remote control, in the route\'s place', (tester) async {
      hubSays(true);
      await open(tester);
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
      expect(hub.open, isEmpty, reason: 'the wait\'s watcher is closed');
      await backToGate(tester);
    });
  });

  // docs/design/people-prepared-hubs.md: only starting People asks the
  // relay; every other row is as it was.
  group('People is turned on only where the relay offers it', () {
    final plusExtra = [
      proPlusBuildProvider.overrideWithValue(true),
      proKindProvider.overrideWith((ref) => ProKind.none),
      proStatusProvider.overrideWithValue(ProStatus.locked),
    ];

    _Relay relayThat(FounderStatus? says) => _Relay(RemoteHomeStore(const FlutterSecureStorage()))..says = says;

    testWidgets('nothing kept on this phone (paired by QR): the relay is asked once, and its yes starts the steps', (tester) async {
      hubSays(false);
      final relay = relayThat(_offered);
      await open(tester, relay: relay);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(relay.asked, 1);
    });

    testWidgets('nothing kept, and the relay says no: the installer line', (tester) async {
      hubSays(false);
      final relay = relayThat(FounderStatus(fetchedAt: _now));
      await open(tester, relay: relay);
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(relay.asked, 1);
    });

    testWidgets('a kept yes from today stands: the steps, and the relay is not asked', (tester) async {
      hubSays(false);
      final relay = relayThat(null);
      await open(tester, relay: relay, founder: FounderStatus(people: true, fetchedAt: _now.subtract(const Duration(hours: 5))));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(relay.asked, 0);
    });

    testWidgets('a kept no from today stands: the installer line, and the relay is not asked', (tester) async {
      hubSays(false);
      final relay = relayThat(_offered);
      await open(tester, relay: relay, founder: FounderStatus(fetchedAt: _now.subtract(const Duration(hours: 5))));
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
      expect(relay.asked, 0);
    });

    testWidgets('a status kept by a build from before People was asked about: the relay is asked', (tester) async {
      hubSays(false);
      final relay = relayThat(_offered);
      await open(tester, relay: relay, before: (_) {
        FlutterSecureStorage.setMockInitialValues({
          'remote_home::c1': jsonEncode(_login.toJson()),
          'remote_founder::c1': jsonEncode({
            'kind': null,
            'expires_at': null,
            'ended': false,
            'deleted': false,
            'payment_issue': false,
            'fetched_at': _now.millisecondsSinceEpoch,
          }),
        });
      });
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(relay.asked, 1);
    });

    testWidgets('a yes that takes a few seconds: a spinner, then the steps', (tester) async {
      hubSays(false);
      final answer = Completer<FounderStatus?>();
      await open(tester, relayFounderRead: () => answer.future);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(relayAsks, 1);
      expect(deciding, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
      answer.complete(_offered);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
    });

    testWidgets('a relay that never answers, and nothing kept on this phone: 8 s, then the installer line (it fails closed)', (tester) async {
      hubSays(false);
      // No `founder:`, so no kept status to fall back on.
      await open(tester, relayFounderRead: () => Completer<FounderStatus?>().future);
      // The hub's state comes in over a few frames; then the relay is asked.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(relayAsks, 1);
      await tester.pump(const Duration(milliseconds: 7300));
      expect(deciding, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(notOffered, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
    });

    /// The hub's state in, the relay asked, and 8 s gone with no answer.
    Future<void> noAnswerFor8s(WidgetTester tester, _Relay relay) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(relay.asked, 1);
      await tester.pump(const Duration(milliseconds: 7300));
      expect(deciding, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
      await tester.pump(const Duration(milliseconds: 800));
      // The kept status is read, then the page shows.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('a kept yes over a day old, and a relay that never answers: after 8 s the steps, not the installer line', (tester) async {
      hubSays(false);
      final relay = relayThat(null)..hold = Completer<void>();
      await open(tester, relay: relay, founder: FounderStatus(people: true, fetchedAt: _now.subtract(const Duration(days: 2))));
      await noAnswerFor8s(tester, relay);
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(notOffered, findsNothing);
    });

    testWidgets('a kept status over a day old without People, and no answer: after 8 s the installer line', (tester) async {
      hubSays(false);
      final relay = relayThat(_offered)..hold = Completer<void>();
      await open(tester, relay: relay, founder: FounderStatus(fetchedAt: _now.subtract(const Duration(days: 2))));
      await noAnswerFor8s(tester, relay);
      expect(notOffered, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
    });

    testWidgets('an answer after the 8 s changes nothing on the page, and throws nothing', (tester) async {
      hubSays(false);
      // A late no, after a kept yes started the steps.
      final relay = relayThat(FounderStatus(fetchedAt: _now))..hold = Completer<void>();
      await open(tester, relay: relay, founder: FounderStatus(people: true, fetchedAt: _now.subtract(const Duration(days: 2))));
      await noAnswerFor8s(tester, relay);
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      relay.hold!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(notOffered, findsNothing);
    });

    testWidgets('a late yes after the installer line: the line stays', (tester) async {
      hubSays(false);
      final relay = relayThat(_offered)..hold = Completer<void>();
      await open(tester, relay: relay, founder: FounderStatus(fetchedAt: _now.subtract(const Duration(days: 2))));
      await noAnswerFor8s(tester, relay);
      expect(notOffered, findsOneWidget);
      relay.hold!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(notOffered, findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
    });

    testWidgets('a status that can\'t be read counts as none: the installer line', (tester) async {
      hubSays(false);
      await open(tester, relayFounderRead: () => Future.error(StateError('keystore')));
      await tester.pumpAndSettle();
      expect(notOffered, findsOneWidget);
    });

    testWidgets('Back while the relay is asked: the wait ends with the page, no timer left', (tester) async {
      hubSays(false);
      final answer = Completer<FounderStatus?>();
      await open(tester, relayFounderRead: () => answer.future);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(relayAsks, 1);
      expect(deciding, findsOneWidget);
      await backToGate(tester);
      answer.complete(_offered);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(find.text('People row'), findsOneWidget);
    });

    group('what the relay says now is judged for "ended" and "deleted" before People is read', () {
      final paidTo = DateTime(2026, 12, 1);

      testWidgets('nothing kept, a plus Home whose plan ended (People offered): the plan-ended line, with its date', (tester) async {
        hubSays(false);
        final relay = relayThat(FounderStatus(kind: 'plus', expiresAt: paidTo, ended: true, people: true, fetchedAt: _now));
        await open(tester, relay: relay, extra: plusExtra);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('people-route-plan-ended')), findsOneWidget);
        // Kept for 90 days after the end the relay gave.
        expect(find.text('Your plan ended. Everything is kept until Mar 1, 2027.'), findsOneWidget);
        expect(find.byType(PeopleOnScreen), findsNothing);
        expect(notOffered, findsNothing);
        expect(remoteButton, findsNothing);
      });

      testWidgets('a kept status over a day old said the plan runs, the relay says it ended: the plan-ended line', (tester) async {
        hubSays(false);
        final relay = relayThat(FounderStatus(kind: 'plus', expiresAt: paidTo, ended: true, people: true, fetchedAt: _now));
        await open(tester,
            relay: relay,
            founder: FounderStatus(kind: 'plus', expiresAt: paidTo, people: true, fetchedAt: _now.subtract(const Duration(days: 2))),
            extra: plusExtra);
        await tester.pumpAndSettle();
        expect(relay.asked, 1);
        expect(find.byKey(const Key('people-route-plan-ended')), findsOneWidget);
        expect(find.textContaining('Mar 1, 2027'), findsOneWidget);
        expect(find.byType(PeopleOnScreen), findsNothing);
      });

      testWidgets('nothing kept, a founder\'s pass that ended (People offered): the way to Remote control, as today', (tester) async {
        hubSays(false);
        final relay = relayThat(
            FounderStatus(kind: 'founder', expiresAt: _now.subtract(const Duration(days: 1)), ended: true, people: true, fetchedAt: _now));
        await open(tester, relay: relay);
        await tester.pumpAndSettle();
        expect(remoteButton, findsOneWidget);
        expect(find.byType(PeopleOnScreen), findsNothing);
        expect(notOffered, findsNothing);
        await tester.tap(remoteButton);
        await tester.pumpAndSettle();
        expect(remoteFromPeople, findsOneWidget);
      });

      testWidgets('nothing kept, a pass past its end by this phone\'s clock: the way to Remote control', (tester) async {
        hubSays(false);
        final relay =
            relayThat(FounderStatus(kind: 'founder', expiresAt: _now.subtract(const Duration(hours: 1)), people: true, fetchedAt: _now));
        await open(tester, relay: relay);
        await tester.pumpAndSettle();
        expect(remoteButton, findsOneWidget);
      });

      testWidgets('nothing kept, and the relay deleted the Home: the way to Remote control', (tester) async {
        hubSays(false);
        final relay = relayThat(FounderStatus(deleted: true, fetchedAt: _now));
        await open(tester, relay: relay);
        await tester.pumpAndSettle();
        expect(remoteButton, findsOneWidget);
        expect(find.byType(PeopleOnScreen), findsNothing);
        expect(notOffered, findsNothing);
      });

      testWidgets('a deleted plus Home: the way to Remote control, not the plan-ended line', (tester) async {
        hubSays(false);
        final relay =
            relayThat(FounderStatus(kind: 'plus', expiresAt: paidTo, ended: true, deleted: true, people: true, fetchedAt: _now));
        await open(tester, relay: relay, extra: plusExtra);
        await tester.pumpAndSettle();
        expect(remoteButton, findsOneWidget);
        expect(find.byKey(const Key('people-route-plan-ended')), findsNothing);
      });
    });

    group('the rows that don\'t start People never ask the relay', () {
      testWidgets('People on at home, this phone owns the home', (tester) async {
        hubSays(true);
        await open(tester, owned: () async => _owned);
        await tester.pumpAndSettle();
        expect(find.byType(PeopleScreen), findsOneWidget);
        expect(relayAsks, 0);
      });

      testWidgets('People on at home on a home the relay doesn\'t offer People for: People all the same', (tester) async {
        hubSays(true);
        final relay = relayThat(FounderStatus(fetchedAt: _now));
        await open(tester, owned: () async => _owned, relay: relay, founder: FounderStatus(fetchedAt: _now));
        await tester.pumpAndSettle();
        expect(find.byType(PeopleScreen), findsOneWidget);
        expect(relay.asked, 0);
      });

      testWidgets('a phone that doesn\'t own the home: Remote control, with its Turn off', (tester) async {
        hubSays(true);
        await open(tester);
        await tester.pumpAndSettle();
        expect(remoteFromPeople, findsOneWidget);
        expect(relayAsks, 0);
      });

      testWidgets('away from home: never the steps, never the installer line', (tester) async {
        hub.endpoint = MqttEndpoint.relay;
        await open(tester);
        await tester.pumpAndSettle();
        expect(remoteFromPeople, findsOneWidget);
        expect(notOffered, findsNothing);
        expect(relayAsks, 0);
      });

      testWidgets('remote control not sold, a deleted home, an ended pass', (tester) async {
        await open(tester, sold: false);
        await tester.pumpAndSettle();
        expect(remoteButton, findsOneWidget);
        expect(relayAsks, 0);
      });
    });
  });

  group('wherever the route ends, People on leaves a Turn off within reach', () {
    // People on at home; this phone keeps the Home as its owner's, signed
    // in, with a gate. Remote control offers its switch only to a phone that
    // can't stop People from People, so each way the owner lookup ends must
    // land where a Turn off is: People's ⋯ menu, or that switch. The lookup
    // is the real one; Remote control shows its real People part.
    late _Verifier verifier;

    setUp(() => verifier = _Verifier()..signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1'));

    Future<void> go(WidgetTester tester, {bool sold = true, FounderStatus? relayFounder, List<Override> extra = const []}) async {
      await prefs.setString('people_homes', jsonEncode([_owned.toJson()]));
      await prefs.setString(
        homeGatesKey('c1'),
        HomeGates({
          '0xaaa': GateEntry(ieee: '0xaaa', status: GateStatus.active, rev: 1, gate: const Gate(ieee: '0xaaa', name: 'Front')),
        }).encode(),
      );
      hubSays(true);
      await open(tester, client: verifier, realOwner: true, remoteRow: true, sold: sold, relayFounder: relayFounder, extra: extra);
      await tester.pumpAndSettle();
    }

    /// People, with Turn off in its ⋯ menu.
    Future<void> offInPeople(WidgetTester tester) async {
      expect(find.byType(PeopleScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('people-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-menu-off')), findsOneWidget);
    }

    /// Remote control in the route's place, with People's switch, on.
    void offOnRemote(WidgetTester tester) {
      expect(remoteFromPeople, findsOneWidget);
      final s = tester.widget<SwitchListTile>(find.byKey(const Key('people-row')));
      expect(s.value, isTrue);
      expect(s.onChanged, isNotNull);
    }

    testWidgets('the server lists this phone as the owner: People', (tester) async {
      await go(tester);
      await offInPeople(tester);
    });

    testWidgets('the server not reached: the kept list says owner, so People', (tester) async {
      verifier.served = (PeopleCall.unreachable, const []);
      await go(tester);
      await offInPeople(tester);
    });

    testWidgets('asking again fails on this phone: the kept list, so People, not a Remote control with no switch', (tester) async {
      verifier.homesFailOnce = StateError('keystore write');
      await go(tester);
      await offInPeople(tester);
    });

    testWidgets('the server ended the sign-in: Remote control, with the switch', (tester) async {
      verifier.served = (PeopleCall.signedOut, const []);
      await go(tester);
      offOnRemote(tester);
    });

    testWidgets('the server lists the Home as another person\'s: Remote control, with the switch', (tester) async {
      verifier.served = (PeopleCall.ok, const [PeopleHome(home: _homeId)]);
      await go(tester);
      offOnRemote(tester);
    });

    testWidgets('signed out on this phone: Remote control, with the switch', (tester) async {
      verifier.signedIn = null;
      await go(tester);
      offOnRemote(tester);
    });

    testWidgets('a sign-in that can\'t be read: Remote control, with the switch', (tester) async {
      verifier.sessionError = StateError('keystore');
      await go(tester);
      offOnRemote(tester);
    });

    testWidgets('remote control not sold here: the People page, then Remote control, with the switch', (tester) async {
      await go(tester, sold: false);
      await tester.tap(remoteButton);
      await tester.pumpAndSettle();
      offOnRemote(tester);
    });

    testWidgets('the kept founder\'s pass can\'t be read, where Play can\'t sell Pro, while the relay says founder (the gate row shows): '
        'the People page, then Remote control, with the switch', (tester) async {
      await go(
        tester,
        sold: false,
        relayFounder: FounderStatus(kind: 'founder', expiresAt: _now.add(const Duration(days: 30)), fetchedAt: _now),
        extra: [remoteHomeStoreProvider.overrideWithValue(_FounderUnreadable())],
      );
      await tester.tap(remoteButton);
      await tester.pumpAndSettle();
      offOnRemote(tester);
    });
  });

  group('deciding', () {
    testWidgets('a spinner while the owner is looked up, and no early fallback', (tester) async {
      hubSays(true);
      final answer = Completer<PeopleHome?>();
      await open(tester, owned: () => answer.future);
      await tester.pump(const Duration(seconds: 10));
      expect(deciding, findsOneWidget);
      expect(remoteFromPeople, findsNothing);
      answer.complete(_owned);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('the owner lookup fails: not owned, so row 5', (tester) async {
      hubSays(true);
      await open(tester, owned: () => Future.error(StateError('keystore')));
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
    });

    testWidgets('at home with no state from the hub: 5 s, then on to the next rows', (tester) async {
      prefs.setBool(peopleOnKey('c1'), true);
      await open(tester, owned: () async => _owned);
      await tester.pump(const Duration(milliseconds: 4900));
      expect(deciding, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('the wait keeps its watcher past the 3 s release grace: a state at 4 s counts', (tester) async {
      await open(tester, owned: () async => _owned, relayFounder: _offered);
      await tester.pump(const Duration(seconds: 4));
      expect(hub.refs[PeopleTopics.state], greaterThan(0));
      hubSays(false);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
    });

    testWidgets('a cold start with no connection yet, which lands on the relay: no 5 s wait', (tester) async {
      hub.endpoint = null;
      prefs.setBool(peopleOnKey('c1'), true);
      await open(tester, owned: () async => _owned);
      await tester.pump(const Duration(seconds: 1));
      expect(deciding, findsOneWidget);
      hub.endpoint = MqttEndpoint.relay;
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('a cold start that lands on the home\'s broker: the hub\'s state is read', (tester) async {
      hub.endpoint = null;
      hubSays(false);
      await open(tester, owned: () async => _owned, relayFounder: _offered);
      await tester.pump(const Duration(seconds: 1));
      expect(relayAsks, 0, reason: 'the status is asked for only once a turn-on would start');
      hub.endpoint = MqttEndpoint.local;
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(relayAsks, 1);
    });

    testWidgets('a state carried over a rebuild doesn\'t end the wait: the new connection\'s does', (tester) async {
      hubSays(true);
      final c = await open(tester, owned: () async => _owned, tap: false, relayFounder: _offered);
      // The gate page listens to the state already.
      c.listen(peopleStateProvider('c1'), (_, _) {});
      await tester.pumpAndSettle();
      expect(peopleHeard(c.read(peopleStateProvider('c1')))?.on, isTrue);
      // People goes off on the hub while the phone reconnects; the old "on"
      // is carried by the rebuild until the new connection's state comes.
      hub.retained[PeopleTopics.state] = jsonEncode({'v': 1, 'on': false});
      hub.ackDelay = const Duration(seconds: 2);
      hub.drop();
      hub.reconnect();
      await tester.pump();
      expect(c.read(peopleStateProvider('c1')).isReloading, isTrue, reason: 'the case under test');
      await tester.tap(find.text('People row'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(deciding, findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
    });

    testWidgets('no state within 5 s, not owned: on to row 5, and the wait\'s watcher is closed', (tester) async {
      await open(tester);
      await tester.pump(const Duration(milliseconds: 4900));
      expect(deciding, findsOneWidget);
      expect(hub.open, isNotEmpty, reason: 'still waiting');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
      expect(hub.open, isEmpty);
    });

    testWidgets('a state that fails counts as none: no 5 s wait, and its listener is closed', (tester) async {
      final states = StreamController<PeopleHubState?>();
      addTearDown(states.close);
      await open(tester, extra: [peopleStateProvider.overrideWith((ref, _) => states.stream)]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(deciding, findsOneWidget);
      expect(states.hasListener, isTrue);
      states.addError(StateError('broker'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(remoteFromPeople, findsOneWidget);
      expect(states.hasListener, isFalse);
    });

    testWidgets('a state stream that ends with nothing: the wait ends at 5 s', (tester) async {
      prefs.setBool(peopleOnKey('c1'), true);
      await open(tester, owned: () async => _owned, extra: [
        peopleStateProvider.overrideWith((ref, _) => const Stream<PeopleHubState?>.empty()),
      ]);
      await tester.pump(const Duration(milliseconds: 4900));
      expect(deciding, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
    });

    testWidgets('Back while it waits for the hub: the wait ends with the page, no timer left', (tester) async {
      await open(tester, owned: () async => _owned);
      await tester.pump(const Duration(seconds: 1));
      expect(deciding, findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('People row'), findsOneWidget);
      expect(hub.open, isEmpty);
      // A timer left running would fail the test as it ends.
    });

    testWidgets('Back while the owner is looked up: nothing more happens', (tester) async {
      hubSays(true);
      final answer = Completer<PeopleHome?>();
      await open(tester, owned: () => answer.future);
      await tester.pump(const Duration(seconds: 1));
      expect(deciding, findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      answer.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('People row'), findsOneWidget);
      expect(remoteFromPeople, findsNothing);
    });

    testWidgets('turning off from People inside it closes it cleanly: the gate page, with no steps or Remote control on the way', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      prefs.setBool(peopleOnKey('c1'), true);
      await open(tester, owned: () async => _owned);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('people-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-menu-off')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Turn off'));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(PeopleOnScreen), findsNothing);
        expect(remoteFromPeople, findsNothing);
        expect(remoteButton, findsNothing);
      }
      await tester.pumpAndSettle();
      expect(find.text('People row'), findsOneWidget);
      expect(find.byType(PeopleRoutePage), findsNothing);
      expect(hub.published.single.$2, {'off': true});
    });

    testWidgets('it decides once: the hub saying "on" during the steps doesn\'t take them away', (tester) async {
      hubSays(false);
      await open(tester, owned: () async => _owned, relayFounder: _offered);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      hubSays(true);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      expect(find.byType(PeopleScreen), findsNothing);
    });
  });

  test('a kiosk never reaches it: the address goes back to the pinned dashboards', () {
    const kiosk = KioskState(connectionId: 'c1', dashboardId: 'd1');
    final home = kioskHome(kiosk);
    expect(home, isNotNull);
    expect(kioskRedirect(kiosk: kiosk, location: Routes.homePeople('c1')), home);
  });
}
