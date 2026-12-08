import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_push.dart' show PushRegistration;
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/last_dashboard_store.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/people/people_account.dart';
import 'package:zigdash/features/people/people_account_screen.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_state.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';

import '../gates/fake_hub.dart';

const _a = '0123456789abcdef';
const _home = PeopleHome(home: _a, gates: [PeopleGate(key: 'g1', name: 'Front')]);

/// No push on this phone; what was asked of it.
class _Channel extends PeoplePushChannel {
  var unregistered = false;

  @override
  Future<bool> get usable async => false;

  @override
  Future<void> unregister() async => unregistered = true;

  @override
  Stream<PushRegistration> get endpoints => const Stream.empty();
}

/// The verifier and this phone's secure storage, as Gate access uses them.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  PeopleSession? signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: '+97250****567');
  PeopleDelete answer = PeopleDelete.deleted;
  PeopleCall homesAnswer = PeopleCall.ok;
  List<PeopleHome> list = const [_home];
  var deviceForgotten = false;
  var deletes = 0;
  var pushDropped = false;
  /// Each sign-out's end of session: (still signed in, notices dropped already).
  final ended = <(bool, bool)>[];

  @override
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async => ended.add((signedIn != null, pushDropped));

  @override
  Future<PeopleSession?> session() async => signedIn;

  @override
  Future<void> forgetSession() async {
    signedIn = null;
    await clearPendingOff();
  }

  @override
  Future<void> forgetDevice() async {
    signedIn = null;
    deviceForgotten = true;
  }

  @override
  Future<PeopleCall> dropPush() async {
    pushDropped = true;
    return PeopleCall.ok;
  }

  /// The Homes a delete says left People.
  Set<String> deletedHomes = const {};

  /// The account deleted on the verifier (an answer lost): the next call hears 401 unknown_phone.
  var goneOnServer = false;

  @override
  Future<(PeopleDelete, Set<String>)> deleteAccount() async {
    deletes++;
    if (answer == PeopleDelete.signedOut) signedIn = null;
    if (answer == PeopleDelete.unreachable && lostAnswer) goneOnServer = true;
    return (answer, answer == PeopleDelete.deleted ? deletedHomes : const <String>{});
  }

  /// A delete that went through, its answer lost on the way back.
  var lostAnswer = false;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    if (goneOnServer && signedIn != null) {
      // As signedCall does on 401 unknown_phone.
      await heardGone(signedIn!.phone);
      return (PeopleCall.signedOut, const <PeopleHome>[], 0);
    }
    if (signedIn == null) return (PeopleCall.signedOut, const <PeopleHome>[], 0);
    if (homesAnswer == PeopleCall.signedOut) {
      // Another 401 (the sign-in ended): as signedCall does.
      await forgetSession();
      return (PeopleCall.signedOut, const <PeopleHome>[], 0);
    }
    return (homesAnswer, homesAnswer == PeopleCall.ok ? list : const <PeopleHome>[], 0);
  }

  @override
  Future<String?> gateState(String home, String gate) async => null;
}

void main() {
  late SharedPreferences prefs;
  late AppDatabase db;
  late _Verifier verifier;
  late _Channel channel;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'people_homes': jsonEncode([_home.toJson()])});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
    verifier = _Verifier();
    channel = _Channel();
  });
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> pump(WidgetTester tester, {Future<MqttManager> Function(String id)? hubs}) async {
    final c = ProviderContainer(overrides: [
      if (hubs != null) mqttManagerProvider.overrideWith((ref, id) => hubs(id)),
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      peopleClientProvider.overrideWithValue(verifier),
      peoplePushChannelProvider.overrideWithValue(channel),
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
    await settle(tester);
    return c;
  }

  /// Unmounts and lets the state poller's 10 s wait run out.
  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(peopleStateGap);
  }

  String location(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  Future<void> openGateAccess(WidgetTester tester, ProviderContainer c) async {
    c.read(routerProvider).push(Routes.settings);
    await settle(tester);
    await tester.tap(find.byKey(const Key('settings-gate-access')));
    await settle(tester);
  }

  Future<void> delete(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('people-delete')));
    await settle(tester);
    expect(find.text('Delete your gate account?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-delete-yes')));
    await settle(tester);
  }

  testWidgets('Settings: no Gate access when not signed in as a person', (tester) async {
    verifier.signedIn = null;
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final c = await pump(tester);
    c.read(routerProvider).go(Routes.settings);
    await settle(tester);
    expect(find.byKey(const Key('settings-gate-access')), findsNothing);
    await end(tester);
  });

  testWidgets('Gate access: the masked number; sign out drops the people Homes', (tester) async {
    final c = await pump(tester);
    expect(location(c), Routes.peopleHome(_a));
    await openGateAccess(tester, c);
    expect(find.byType(PeopleAccountScreen), findsOneWidget);
    expect(find.text('\u2066+97250****567\u2069'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-sign-out')));
    await settle(tester);
    expect(verifier.signedIn, isNull);
    expect(verifier.deviceForgotten, isFalse);
    // The verifier ends the session: once, after the notices are dropped, before the sign-in is forgotten.
    expect(verifier.ended, [(true, true)]);
    // No more notices: the verifier told, the registration gone.
    expect(verifier.pushDropped, isTrue);
    expect(channel.unregistered, isTrue);
    expect(c.read(peopleHomesProvider), isEmpty);
    expect(prefs.getString('people_homes'), isNull);
    expect(c.read(lastDashboardStoreProvider).lastConnectionId, isNull);
    // No Home left at all: first run again.
    expect(location(c), Routes.setup);
    await end(tester);
  });

  testWidgets('Gate access: the masked email address', (tester) async {
    verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1', contact: 'n***@g***.com');
    final c = await pump(tester);
    await openGateAccess(tester, c);
    expect(find.text('\u2066n***@g***.com\u2069'), findsOneWidget);
    expect(find.byIcon(Icons.email_outlined), findsOneWidget);
    await end(tester);
  });

  testWidgets('delete: confirmed, then everything People kept on the phone is gone', (tester) async {
    final c = await pump(tester);
    await openGateAccess(tester, c);
    // Not confirmed: nothing sent.
    await tester.tap(find.byKey(const Key('people-delete')));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(verifier.deletes, 0);
    await delete(tester);
    expect(verifier.deletes, 1);
    expect(verifier.deviceForgotten, isTrue);
    // The verifier deleted the subscription with the account.
    expect(verifier.pushDropped, isFalse);
    expect(channel.unregistered, isTrue);
    expect(c.read(peopleHomesProvider), isEmpty);
    expect(prefs.getString('people_homes'), isNull);
    expect(c.read(lastDashboardStoreProvider).lastConnectionId, isNull);
    expect(location(c), Routes.setup);
    await end(tester);
  });

  for (final (answer, text) in [
    (PeopleDelete.pending, 'Approve this phone first'),
    (PeopleDelete.owner, 'You own a home; move it first'),
    (PeopleDelete.unreachable, "ZigDash can't be reached. Try again."),
  ]) {
    testWidgets('delete refused ($answer): says why, keeps everything', (tester) async {
      verifier.answer = answer;
      final c = await pump(tester);
      await openGateAccess(tester, c);
      await delete(tester);
      expect(find.text(text), findsOneWidget);
      expect(verifier.signedIn, isNotNull);
      expect(verifier.deviceForgotten, isFalse);
      expect(c.read(peopleHomesProvider), isNotEmpty);
      expect(find.byType(PeopleAccountScreen), findsOneWidget);
      await end(tester);
    });
  }

  testWidgets('delete with the sign-in gone on the server: signed out here, the device key kept', (tester) async {
    verifier.answer = PeopleDelete.signedOut;
    final c = await pump(tester);
    await openGateAccess(tester, c);
    await delete(tester);
    expect(find.text('Signed out. Sign in again first'), findsOneWidget);
    expect(verifier.deviceForgotten, isFalse);
    expect(c.read(peopleHomesProvider), isEmpty);
    expect(verifier.pushDropped, isFalse);
    expect(find.byType(PeopleAccountScreen), findsNothing);
    expect(location(c), Routes.setup);
    await end(tester);
  });

  testWidgets('delete: the Homes asked again first; not reached, no confirm', (tester) async {
    final c = await pump(tester);
    await openGateAccess(tester, c);
    verifier.homesAnswer = PeopleCall.unreachable;
    await tester.tap(find.byKey(const Key('people-delete')));
    await settle(tester);
    expect(find.text('Delete your gate account?'), findsNothing);
    expect(find.text("ZigDash can't be reached. Try again."), findsOneWidget);
    expect(verifier.deletes, 0);
    expect(c.read(peopleHomesProvider), isNotEmpty);
    await end(tester);
  });

  testWidgets('delete: signed out on the server before the confirm, signed out here', (tester) async {
    final c = await pump(tester);
    await openGateAccess(tester, c);
    verifier.homesAnswer = PeopleCall.signedOut;
    await tester.tap(find.byKey(const Key('people-delete')));
    await settle(tester);
    expect(find.text('Delete your gate account?'), findsNothing);
    expect(find.text('Signed out. Sign in again first'), findsOneWidget);
    expect(verifier.deletes, 0);
    expect(verifier.signedIn, isNull);
    expect(verifier.deviceForgotten, isFalse);
    expect(c.read(peopleHomesProvider), isEmpty);
    expect(c.read(lastDashboardStoreProvider).lastConnectionId, isNull);
    expect(location(c), Routes.setup);
    await end(tester);
  });

  testWidgets('delete: a member sees no owner line', (tester) async {
    final c = await pump(tester);
    await openGateAccess(tester, c);
    await tester.tap(find.byKey(const Key('people-delete')));
    await settle(tester);
    expect(find.text('Delete your gate account?'), findsOneWidget);
    expect(find.byKey(const Key('people-delete-owner')), findsNothing);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await end(tester);
  });

  testWidgets('delete: a member\'s delete drops an older waiting list (it may name a Home no longer theirs)', (tester) async {
    await verifier.keepPendingOff({'fedcba9876543210'});
    verifier.answer = PeopleDelete.refused;
    final c = await pump(tester);
    await openGateAccess(tester, c);
    await delete(tester);
    expect(verifier.deletes, 1);
    expect(await verifier.readPendingOff(), isNull);
    await end(tester);
  });

  group('an owner', () {
    final key = Uint8List.fromList(List<int>.generate(32, (i) => i));
    const other = 'fedcba9876543210';
    late FakeHub hub, otherHub;
    late List<(String, Map<String, Object?>)> sent, otherSent;
    var conn = '', otherConn = '';

    /// This phone's connection to the owned Home and one to a Home it doesn't own, People on for both.
    Future<ProviderContainer> owner(
      WidgetTester tester, {
      MqttEndpoint endpoint = MqttEndpoint.relay,
      bool reachable = true,
    }) async {
      hub = FakeHub()..endpoint = endpoint;
      otherHub = FakeHub()..endpoint = MqttEndpoint.relay;
      addTearDown(hub.dispose);
      addTearDown(otherHub.dispose);
      sent = [];
      otherSent = [];
      hub.onPublish = (topic, body) {
        if (endpoint == MqttEndpoint.relay) return sent.add((topic, body));
        // At home: sealed with the Home key; the Engine answers with its state, off.
        sent.add((topic, RemoteSeal.unseal(key, base64.decode('${body['raw']}'))!));
        hub.send(PeopleTopics.state, {'v': 1, 'on': false});
      };
      otherHub.onPublish = (topic, body) => otherSent.add((topic, body));
      // Kept on the phone as a member's; the verifier now says owner.
      verifier.list = const [PeopleHome(home: _a, role: 'owner', gates: [PeopleGate(key: 'g1', name: 'Front')])];
      verifier.deletedHomes = {_a};
      final c = await pump(
        tester,
        hubs: (id) async {
          if (id != conn && id != otherConn) throw StateError('not made yet');
          if (id == otherConn) return otherHub;
          if (!reachable) throw StateError('no hub');
          return hub;
        },
      );
      // Each in a real-async turn of its own, the app settling in between.
      Future<String> add(String name, String home) async {
        final id = (await tester.runAsync(
          () => c.read(connectionRepoProvider).create(name: name, host: '192.168.1.5', port: 1883, protocol: MqttProtocol.tcp),
        ))!;
        await tester.runAsync(() async {
          await RemoteHomeStore(const FlutterSecureStorage()).write(
            id,
            RemoteHome(homeId: home, url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: key),
          );
          await prefs.setBool(peopleOnKey(id), true);
          await peopleKeepBrokerCheck(prefs, id, false, DateTime.now());
        });
        await settle(tester);
        return id;
      }

      conn = await add('Home', _a);
      otherConn = await add('Parents', other);
      await openGateAccess(tester, c);
      return c;
    }

    void otherUntouched() {
      expect(otherSent, isEmpty);
      expect(prefs.getBool(peopleOnKey(otherConn)), isTrue);
      expect(prefs.getString('people.brokerCheck.$otherConn'), isNotNull);
    }

    Future<void> offAndForgotten() async {
      expect(sent.single.$1, PeopleTopics.set);
      expect(sent.single.$2['off'], isTrue);
      expect(prefs.getBool(peopleOnKey(conn)), isNull);
      expect(prefs.getString('people.brokerCheck.$conn'), isNull);
      expect(await verifier.readPendingOff(), isNull);
    }

    testWidgets('sees the owner line after the refresh; deleted, then the hub is told People is off', (tester) async {
      final c = await owner(tester);
      await tester.tap(find.byKey(const Key('people-delete')));
      await settle(tester);
      expect(find.text("Your homes' People turn off and everyone you invited loses access."), findsOneWidget);
      expect(sent, isEmpty);
      await tester.tap(find.byKey(const Key('people-delete-yes')));
      await settle(tester);
      expect(verifier.deletes, 1);
      await offAndForgotten();
      otherUntouched();
      expect(verifier.deviceForgotten, isTrue);
      expect(c.read(peopleHomesProvider), isEmpty);
      await end(tester);
    });

    testWidgets('at home: off sealed with the Home key', (tester) async {
      await owner(tester, endpoint: MqttEndpoint.local);
      await delete(tester);
      expect(sent.single.$2['off'], isTrue, reason: 'unsealed with the Home key');
      await offAndForgotten();
      otherUntouched();
      await end(tester);
    });

    testWidgets('a hub not reached: People forgotten on the phone all the same', (tester) async {
      await owner(tester, reachable: false);
      await delete(tester);
      expect(verifier.deletes, 1);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isNull);
      expect(prefs.getString('people.brokerCheck.$conn'), isNull);
      expect(await verifier.readPendingOff(), isNull);
      otherUntouched();
      await end(tester);
    });

    testWidgets('the verifier\'s answer decides: a Home it says they no longer owned stays on', (tester) async {
      await owner(tester);
      verifier.deletedHomes = const {};
      await delete(tester);
      expect(verifier.deletes, 1);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isTrue);
      expect(await verifier.readPendingOff(), isNull);
      await end(tester);
    });

    testWidgets('a failed delete leaves People on', (tester) async {
      verifier.answer = PeopleDelete.refused;
      final c = await owner(tester);
      await delete(tester);
      expect(find.byKey(const Key('people-delete-owner')), findsNothing);
      expect(find.text("That didn't work. Try again."), findsOneWidget);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isTrue);
      expect(prefs.getString('people.brokerCheck.$conn'), isNotNull);
      expect(await verifier.readPendingOff(), isNull);
      expect(verifier.signedIn, isNotNull);
      expect(c.read(peopleHomesProvider).single.role, 'owner');
      otherUntouched();
      await end(tester);
    });

    testWidgets('the answer lost: kept waiting; the next try finds the account gone and tells the hub', (tester) async {
      verifier.answer = PeopleDelete.unreachable;
      verifier.lostAnswer = true;
      await owner(tester);
      await delete(tester);
      expect(find.text("ZigDash can't be reached. Try again."), findsOneWidget);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isTrue);
      expect((await verifier.readPendingOff())?.$2, {_a});
      // Again: the Homes asked first hear 401 unknown_phone.
      await tester.tap(find.byKey(const Key('people-delete')));
      await settle(tester);
      expect(find.text('Delete your gate account?'), findsNothing);
      expect(verifier.deletes, 1);
      await offAndForgotten();
      expect(verifier.deviceForgotten, isTrue);
      otherUntouched();
      expect(find.byType(PeopleAccountScreen), findsNothing);
      await end(tester);
    });

    testWidgets('the answer lost, then any other call hears the account is gone: the hub told, the device key forgotten', (tester) async {
      verifier.answer = PeopleDelete.unreachable;
      verifier.lostAnswer = true;
      final c = await owner(tester);
      await delete(tester);
      expect((await verifier.readPendingOff())?.$2, {_a});
      // Not Gate access: the Homes asked again somewhere else in the app.
      await tester.runAsync(() => c.read(peopleHomesProvider.notifier).refresh());
      await settle(tester);
      await offAndForgotten();
      otherUntouched();
      expect(verifier.deviceForgotten, isTrue);
      await end(tester);
    });

    testWidgets('the answer lost, then the app starts again: the verifier asked, the hub told', (tester) async {
      verifier.answer = PeopleDelete.unreachable;
      verifier.lostAnswer = true;
      final c = await owner(tester);
      await delete(tester);
      await tester.runAsync(() => c.read(peopleAccountProvider).finishAtStart());
      await settle(tester);
      await offAndForgotten();
      expect(verifier.deviceForgotten, isTrue);
      await end(tester);
    });

    testWidgets('signing out is not deleting: no Home waits for off after it', (tester) async {
      verifier.answer = PeopleDelete.unreachable;
      await owner(tester);
      await delete(tester);
      expect((await verifier.readPendingOff())?.$2, {_a});
      await tester.tap(find.byKey(const Key('people-sign-out')));
      await settle(tester);
      expect(await verifier.readPendingOff(), isNull);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isTrue);
      await end(tester);
    });

    testWidgets('signed out but not deleted (the sign-in ended): the waiting Homes stay on', (tester) async {
      verifier.answer = PeopleDelete.unreachable;
      await owner(tester);
      await delete(tester);
      expect((await verifier.readPendingOff())?.$2, {_a});
      verifier.homesAnswer = PeopleCall.signedOut;
      await tester.tap(find.byKey(const Key('people-delete')));
      await settle(tester);
      expect(sent, isEmpty);
      expect(prefs.getBool(peopleOnKey(conn)), isTrue);
      expect(await verifier.readPendingOff(), isNull);
      await end(tester);
    });
  });
}
