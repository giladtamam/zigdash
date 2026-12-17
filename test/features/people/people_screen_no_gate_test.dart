import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/people/people_add_screen.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';

import '../gates/fake_hub.dart';

const _home = '0123456789abcdef';
final _key = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));
final _login = RemoteHome(
  homeId: _home,
  url: 'wss://relay.example/mqtt',
  username: 'phone-0123-01',
  password: 'pw',
  key: _key,
);
const _enginePub = 'ZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW4';
const _front = '0x00124b0001aaaaaa';
const _back = '0x00124b0001bbbbbb';

/// The real guard's quiet time and SUBACK cap in these tests.
const _quiet = Duration(milliseconds: 50);
const _cap = Duration(milliseconds: 300);

/// The verifier: empty lists, and the Home's People gates as [gateList].
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  var gateList = const <PeopleGate>[];
  var asked = 0;

  /// How the Homes come back; [offline]: this Home's hub not heard.
  var homesCall = PeopleCall.ok;
  var offline = false;

  /// While set and not completed, the Homes aren't answered.
  Completer<void>? hold;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    asked++;
    await hold?.future;
    if (homesCall != PeopleCall.ok) return (homesCall, const <PeopleHome>[], 0);
    return (PeopleCall.ok, [PeopleHome(home: _home, role: 'owner', gates: gateList, offline: offline)], 0);
  }

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async => (PeopleCall.ok, const <PeopleMember>[]);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (PeopleCall.ok, const <PeopleInvite>[]);

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async => (PeopleCall.ok, const <PeopleLink>[]);

  /// The Home's names sent.
  final names = <String>[];

  @override
  Future<PeopleCall> setHomeName(String home, String name) async {
    names.add(name);
    return PeopleCall.ok;
  }
}

final _stamp = DateTime(2026, 12, 13);

GateEntry _gate(
  String ieee, {
  String name = 'Front',
  GateInput input = GateInput.step,
  GateKind kind = GateKind.relay,
  bool sensor = false,
}) =>
    GateEntry(
      ieee: ieee,
      status: GateStatus.active,
      rev: 3,
      gate: Gate(
        ieee: ieee,
        name: name,
        input: input,
        kind: kind,
        sensor: sensor ? const GateSensor(ieee: '0xsensor', property: 'contact', closedValue: true) : null,
      ),
    );

/// The hub's whole list, unless [complete] says otherwise; [missing]: kept
/// by the phone, not sent by the hub.
HomeGatesView _view(
  List<GateEntry> gates, {
  bool suspect = false,
  bool complete = true,
  Set<String> missing = const {},
}) =>
    HomeGatesView(HomeGates({for (final g in gates) g.ieee: g}, suspect), missing, complete: complete);

/// A gate copy as the hub keeps it.
String _copy(String ieee, {String name = 'Front', String input = 'step', int rev = 1}) =>
    jsonEncode({'v': gateWireVersion, 'rev': rev, 'ieee': ieee, 'name': name, 'input': input, 'kind': 'relay'});

/// The owner's People screen: the first line when no gate can be shared
/// (people-broker-login.md §2), and Invite stopping on the same answer: at
/// home, on the hub's whole gate list, and only when nothing is in doubt
/// (3.14.2).
void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;
  late FakeHub hub;
  late List<Map<String, Object?>> sets;

  /// Whether the Engine answers a set at home.
  late bool engineUp;

  /// The hub's teardown is registered (once a test, however often it opens).
  late bool torn;

  /// The Engine's answer to [set]: its state, live.
  void hubSays(Map<String, Object?> set) {
    final auto = set['autoClose'] as Map?;
    hub.send(PeopleTopics.state, {
      'v': 1,
      'on': true,
      'autoClose': [if (auto != null) auto['gate']],
      'sealed': base64.encode(RemoteSeal.seal(_key, {'enginePub': _enginePub, 'at': DateTime.now().millisecondsSinceEpoch, 'dir': 's'})),
    });
  }

  /// The app's navigator: a new one each time a test opens the screen.
  late GlobalKey<NavigatorState> nav;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    await RemoteHomeStore(const FlutterSecureStorage()).write('c1', _login);
    verifier = _Verifier();
    hub = FakeHub();
    sets = [];
    engineUp = true;
    torn = false;
    hub.onPublish = (topic, body) {
      if (topic != PeopleTopics.set) return;
      final msg = RemoteSeal.unseal(_key, base64.decode('${body['raw']}'))!;
      sets.add(msg);
      if (engineUp) hubSays(msg);
    };
  });

  /// Gate setups opened, by ieee.
  final setups = <String>[];

  Future<GateSetupResult?> fakeSetup({
    required ProviderContainer container,
    required NavigatorState navigator,
    required ScaffoldMessengerState messenger,
    required String notSent,
    required String connectionId,
    required String ieee,
    String? endpoint,
    String? expectName,
    Gate? existing,
    GateSetupStart start = GateSetupStart.input,
    bool openUnconfirmed = false,
  }) async {
    setups.add('$connectionId $ieee ${existing?.name} ${start.name}');
    return GateSetupResult.values.first;
  }

  /// [realGuard]: the gates come from a guard opened on [hub] (its kept
  /// copy, its SUBACK, its quiet time), not from [gates].
  Future<void> open(
    WidgetTester tester, {
    bool atHome = true,
    Stream<PeopleHubState>? state,
    Stream<HomeGatesView>? gates,
    bool realGuard = false,
    String? name = 'Beach house',
  }) async {
    setups.clear();
    nav = GlobalKey<NavigatorState>();
    if (!torn) addTearDown(hub.dispose);
    torn = true;
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        gateAtHomeProvider.overrideWith((ref, _) => atHome),
        connectionsStreamProvider.overrideWith(
          (ref) => Stream.value([
            Connection(
              transport: ConnectionTransport.mqtt,
              id: 'c1',
              name: 'Beach house',
              host: 'h',
              port: 1883,
              protocol: MqttProtocol.tcp,
              keepAliveSeconds: 60,
              autoConnect: true,
              createdAt: _stamp,
              updatedAt: _stamp,
            ),
          ]),
        ),
        peopleStateProvider.overrideWith((ref, _) => state ?? Stream.value(const PeopleHubState(on: true))),
        if (realGuard)
          // The provider's own body also runs the shortcut sync and the
          // Engine watch: only the guard is wanted here.
          homeGateGuardProvider.overrideWith((ref, id) async {
            final guard = await HomeGateGuard.open(prefs: prefs, connectionId: id, mgr: hub, quiet: _quiet, cap: _cap);
            ref.onDispose(() => unawaited(guard.dispose()));
            return guard;
          })
        else
          homeGatesProvider.overrideWith((ref, _) => gates ?? const Stream.empty()),
      ],
      child: MaterialApp(
        navigatorKey: nav,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PeopleScreen(home: _home, connectionId: 'c1', name: name, openSetup: fakeSetup),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final ask = find.byKey(const Key('people-no-gate-ask'));
  final setUpRow = find.byKey(const Key('people-no-gate-setup'));
  final none = find.byKey(const Key('people-no-gate'));

  final invite = find.byKey(const Key('people-add'));
  final stop = find.byKey(const Key('people-invite-no-gate'));
  final fix = find.byKey(const Key('people-invite-no-gate-fix'));
  final cancel = find.byKey(const Key('people-invite-no-gate-cancel'));
  final ok = find.byKey(const Key('people-invite-no-gate-ok'));
  final working = find.byKey(const Key('people-add-working'));
  final form = find.byType(PeopleAddScreen);
  Finder said(String text) => find.descendant(of: stop, matching: find.text(text));

  Future<void> tapInvite(WidgetTester tester) async {
    await tester.tap(invite);
    await tester.pumpAndSettle();
  }

  /// The form, and no stop.
  Future<void> expectForm(WidgetTester tester) async {
    await tapInvite(tester);
    expect(stop, findsNothing);
    expect(form, findsOneWidget);
  }

  bool lineShown() => ask.evaluate().isNotEmpty || setUpRow.evaluate().isNotEmpty || none.evaluate().isNotEmpty;

  Future<void> expectNoRow() async {
    expect(ask, findsNothing);
    expect(setUpRow, findsNothing);
    expect(none, findsNothing);
  }

  group('each row of the table', () {
    testWidgets('a step gate with a sensor: asked if it closes by itself, with Yes', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      expect(find.text('Does Front close by itself?'), findsOneWidget);
      expect(find.byKey(const Key('people-no-gate-yes')), findsOneWidget);
      expect(tester.getTopLeft(ask).dy, lessThan(tester.getTopLeft(find.byKey(const Key('people-home-name'))).dy),
          reason: 'the first item');
    });

    testWidgets('one relay gate with no Open input and no sensor: its setup', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)])));
      expect(find.text('No gate can be shared yet. Set up Front.'), findsOneWidget);
    });

    testWidgets('several such gates: the plain line, nothing to tap', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front), _gate(_back, name: 'Back')])));
      expect(find.text('No gate can be shared yet.'), findsOneWidget);
      expect(tester.widget<ListTile>(none).onTap, isNull);
    });

    testWidgets('no gates: the plain line', (tester) async {
      await open(tester, gates: Stream.value(_view([])));
      expect(none, findsOneWidget);
    });

    testWidgets('only triggers: the plain line', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, kind: GateKind.trigger)])));
      expect(none, findsOneWidget);
      expect(setUpRow, findsNothing);
    });

    testWidgets('a gate with an Open input: no line', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, input: GateInput.open), _gate(_back)])));
      await expectNoRow();
    });

    testWidgets('a sensor gate said to close by itself: no line', (tester) async {
      await open(
        tester,
        state: Stream.value(const PeopleHubState(on: true, autoClose: [_front])),
        gates: Stream.value(_view([_gate(_front, sensor: true)])),
      );
      await expectNoRow();
    });

    testWidgets('away: no line', (tester) async {
      await open(tester, atHome: false, gates: Stream.value(_view([_gate(_front)])));
      await expectNoRow();
    });

    testWidgets('People off: no line', (tester) async {
      await open(tester, state: Stream.value(const PeopleHubState(on: false)), gates: Stream.value(_view([_gate(_front)])));
      await expectNoRow();
    });
  });

  group('no flash', () {
    testWidgets('before the state arrives', (tester) async {
      await open(tester, state: const Stream.empty(), gates: Stream.value(_view([_gate(_front)])));
      await expectNoRow();
    });

    testWidgets('before the gates arrive', (tester) async {
      await open(tester);
      await expectNoRow();
    });

    testWidgets('while the gates are suspect', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)], suspect: true)));
      await expectNoRow();
    });

    testWidgets("while the hub's list is not known whole", (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)], complete: false)));
      await expectNoRow();
    });
  });

  group('Yes', () {
    testWidgets('tells the hub; New link appears after a refresh, then one retry after 2 s', (tester) async {
      final states = StreamController<PeopleHubState>();
      addTearDown(states.close);
      await open(
        tester,
        state: Stream.multi((c) {
          c.add(const PeopleHubState(on: true));
          states.stream.listen(c.add);
        }),
        gates: Stream.value(_view([_gate(_front, sensor: true)])),
      );
      final before = verifier.asked;
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pumpAndSettle();
      expect(sets.single['autoClose'], {'gate': _front, 'on': true});
      expect(verifier.asked, before + 1, reason: 'asked again at once');
      expect(find.byKey(const Key('people-link-new')), findsNothing, reason: 'not listed yet');

      // The verifier hears of it a moment later.
      verifier.gateList = const [PeopleGate(key: _front, name: 'Front')];
      await tester.pump(PeopleScreen.gatesRetry);
      await tester.pumpAndSettle();
      expect(verifier.asked, before + 2, reason: 'one more after 2 s');
      expect(find.byKey(const Key('people-link-new')), findsOneWidget);

      // The hub's state says it now: the line goes.
      states.add(const PeopleHubState(on: true, autoClose: [_front]));
      await tester.pumpAndSettle();
      await expectNoRow();
    });

    testWidgets('listed at once: no retry', (tester) async {
      verifier.gateList = const [];
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      verifier.gateList = const [PeopleGate(key: _front, name: 'Front')];
      final before = verifier.asked;
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pumpAndSettle();
      await tester.pump(PeopleScreen.gatesRetry * 2);
      expect(verifier.asked, before + 1);
      expect(find.byKey(const Key('people-link-new')), findsOneWidget);
    });

    testWidgets('no answer from the hub: said in a SnackBar', (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      final before = verifier.asked;
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(const Key('people-no-gate-yes'))).onPressed, isNull,
          reason: 'one at a time');
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
      expect(verifier.asked, before, reason: 'nothing to ask again');
      await tester.pumpAndSettle();
    });

    testWidgets("no remote login: refused, nothing sent", (tester) async {
      await RemoteHomeStore(const FlutterSecureStorage()).delete('c1');
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pumpAndSettle();
      expect(find.text("That didn't work. Try again."), findsOneWidget);
      expect(sets, isEmpty);
    });
  });

  testWidgets('Set up opens the gate setup, then asks for the gates again', (tester) async {
    await open(tester, gates: Stream.value(_view([_gate(_front)])));
    final before = verifier.asked;
    await tester.tap(setUpRow);
    await tester.pumpAndSettle();
    expect(setups, ['c1 $_front Front input']);
    expect(verifier.asked, before + 1);
    await tester.pump(PeopleScreen.gatesRetry);
    await tester.pumpAndSettle();
    expect(verifier.asked, before + 2, reason: 'not listed: one more after 2 s');
  });

  testWidgets('a sensor added in setup leads to the question', (tester) async {
    final gates = StreamController<HomeGatesView>();
    addTearDown(gates.close);
    gates.add(_view([_gate(_front)]));
    await open(tester, gates: gates.stream);
    await tester.tap(setUpRow);
    await tester.pumpAndSettle();
    // The hub's copy after setup: the gate has its door sensor now.
    gates.add(_view([_gate(_front, sensor: true)]));
    await tester.pump(PeopleScreen.gatesRetry);
    await tester.pumpAndSettle();
    expect(setUpRow, findsNothing);
    expect(find.text('Does Front close by itself?'), findsOneWidget);
  });

  group('Invite stops when no gate can be shared', () {
    testWidgets('a sensor gate not confirmed: the question, with Cancel and Yes', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      expect(said('Does Front close by itself?'), findsOneWidget);
      expect(find.descendant(of: fix, matching: find.text('Yes')), findsOneWidget);
      expect(find.descendant(of: cancel, matching: find.text('Cancel')), findsOneWidget);
      expect(ok, findsNothing);
      expect(form, findsNothing);
      expect(sets, isEmpty, reason: 'nothing is sent by opening it');
    });

    testWidgets('one relay gate with no Open input and no sensor: Cancel and Set up', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)])));
      await tapInvite(tester);
      expect(said('No gate can be shared yet. Set up Front.'), findsOneWidget);
      expect(find.descendant(of: fix, matching: find.text('Set up')), findsOneWidget);
      expect(cancel, findsOneWidget);
      expect(form, findsNothing);
    });

    for (final (name, gates) in [
      ('several such gates', [_gate(_front), _gate(_back, name: 'Back')]),
      ('no gates', <GateEntry>[]),
      ('only triggers', [_gate(_front, kind: GateKind.trigger)]),
    ]) {
      testWidgets('$name: said, with OK alone', (tester) async {
        await open(tester, gates: Stream.value(_view(gates)));
        await tapInvite(tester);
        expect(said('No gate can be shared yet.'), findsOneWidget);
        expect(ok, findsOneWidget);
        expect(fix, findsNothing);
        expect(cancel, findsNothing);
        expect(form, findsNothing);
        await tester.tap(ok);
        await tester.pumpAndSettle();
        expect(stop, findsNothing);
        expect(form, findsNothing);
      });
    }
  });

  group('Invite asks the verifier at the tap (people-invite-simple.md A2)', () {
    const listed = [PeopleGate(key: _front, name: 'Front')];

    Future<void> tapAndWait(WidgetTester tester) async {
      await tester.tap(invite);
      await tester.pump();
      await tester.pump(peopleInviteAskAgain);
      await tester.pumpAndSettle();
    }

    testWidgets('away, the verifier lists no gate: "No gate can be shared yet", asked once', (tester) async {
      await open(tester, atHome: false, gates: Stream.value(_view([_gate(_front, input: GateInput.open)])));
      final before = verifier.asked;
      await tapAndWait(tester);
      expect(said('No gate can be shared yet.'), findsOneWidget);
      expect(ok, findsOneWidget);
      expect(form, findsNothing);
      expect(verifier.asked, before + 1, reason: 'the phone not saying Can: no second ask');
    });

    testWidgets('away, the verifier lists a gate: the form', (tester) async {
      verifier.gateList = listed;
      await open(tester, atHome: false);
      await expectForm(tester);
    });

    testWidgets('the hub says Can, the verifier lists none: asked again after 2 s, then the stop', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, input: GateInput.open)])));
      final before = verifier.asked;
      await tester.tap(invite);
      await tester.pump();
      expect(verifier.asked, before + 1);
      expect(working, findsOneWidget, reason: '+ busy while it asks');
      expect(stop, findsNothing);
      await tester.pump(peopleInviteAskAgain);
      await tester.pumpAndSettle();
      expect(verifier.asked, before + 2);
      expect(said('No gate can be shared yet.'), findsOneWidget);
      expect(form, findsNothing);
      expect(working, findsNothing);
    });

    testWidgets("the hub says Can, the verifier's second answer lists it: the form", (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, input: GateInput.open)])));
      await tester.tap(invite);
      await tester.pump();
      verifier.gateList = listed; // the hub's push came within the 2 s
      await tester.pump(peopleInviteAskAgain);
      await tester.pumpAndSettle();
      expect(stop, findsNothing);
      expect(form, findsOneWidget);
    });

    testWidgets("the hub's own None stops at once: the verifier isn't asked", (tester) async {
      verifier.gateList = listed;
      await open(tester, gates: Stream.value(_view([_gate(_front)])));
      final before = verifier.asked;
      await tapInvite(tester);
      expect(said('No gate can be shared yet. Set up Front.'), findsOneWidget);
      expect(verifier.asked, before);
    });

    for (final (name, call, offline) in [
      ('not reached', PeopleCall.unreachable, false),
      ('signed out', PeopleCall.signedOut, false),
      ("the home's hub offline", PeopleCall.ok, true),
    ]) {
      testWidgets('$name: the hub\'s list decides, and away the form opens', (tester) async {
        verifier
          ..homesCall = call
          ..offline = offline;
        await open(tester, gates: Stream.value(_view([_gate(_front, input: GateInput.open)])));
        await expectForm(tester);
        Navigator.of(tester.element(form)).pop();
        await tester.pumpAndSettle();
        await open(tester, atHome: false);
        await expectForm(tester);
      });
    }

    testWidgets('8 s with no answer: the hub\'s list decides', (tester) async {
      verifier.hold = Completer<void>();
      await open(tester, atHome: false);
      verifier.hold = Completer<void>(); // the tap's ask is held
      await tester.tap(invite);
      await tester.pump();
      expect(working, findsOneWidget);
      await tester.tap(invite, warnIfMissed: false);
      await tester.pump();
      await tester.pump(peopleInviteCheckCap - const Duration(milliseconds: 1));
      expect(form, findsNothing, reason: 'still asking');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      verifier.hold!.complete();
      await tester.pumpAndSettle();
      expect(stop, findsNothing, reason: 'a late empty answer changes nothing');
    });

    for (final (name, gates) in [('a gate listed', listed), ('none listed', <PeopleGate>[])]) {
      testWidgets('$name, another screen over People while it asks: nothing opens over it', (tester) async {
        verifier.gateList = gates;
        await open(tester, atHome: false);
        verifier.hold = Completer<void>();
        await tester.tap(invite);
        await tester.pump();
        expect(working, findsOneWidget);
        unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere')))));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        verifier.hold!.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('elsewhere'), findsOneWidget);
        expect(find.byType(PeopleAddScreen, skipOffstage: false), findsNothing);
        expect(find.byKey(const Key('people-invite-no-gate'), skipOffstage: false), findsNothing);
        nav.currentState!.pop();
        await tester.pumpAndSettle();
        expect(form, findsNothing);
        expect(stop, findsNothing);
        expect(working, findsNothing);
      });
    }

    testWidgets('People left while it asks: nothing opens', (tester) async {
      verifier.gateList = listed;
      await open(tester, atHome: false);
      verifier.hold = Completer<void>();
      await tester.tap(invite);
      await tester.pump();
      unawaited(nav.currentState!.pushReplacement(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere')))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PeopleScreen, skipOffstage: false), findsNothing);
      verifier.hold!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PeopleAddScreen, skipOffstage: false), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list kept on the phone never decides', (tester) async {
      // Kept: this Home with a gate. The verifier now: none.
      await prefs.setString('people_homes', jsonEncode([const PeopleHome(home: _home, role: 'owner', gates: listed).toJson()]));
      await open(tester, atHome: false);
      await tapAndWait(tester);
      expect(said('No gate can be shared yet.'), findsOneWidget);
      // Kept: none. The verifier not reached: the form, as before.
      await tester.tap(ok);
      await tester.pumpAndSettle();
      await prefs.setString('people_homes', jsonEncode([const PeopleHome(home: _home, role: 'owner').toJson()]));
      verifier.homesCall = PeopleCall.unreachable;
      await expectForm(tester);
    });
  });

  group('Invite opens the form, as before', () {
    // The verifier lists a gate for People: only the hub's own list can stop Invite here (people-invite-simple.md, step A2).
    setUp(() => verifier.gateList = const [PeopleGate(key: _front, name: 'Front')]);

    testWidgets('a gate with an Open input', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, input: GateInput.open), _gate(_back)])));
      await expectForm(tester);
    });

    testWidgets('a sensor gate said to close by itself', (tester) async {
      await open(
        tester,
        state: Stream.value(const PeopleHubState(on: true, autoClose: [_front])),
        gates: Stream.value(_view([_gate(_front, sensor: true)])),
      );
      await expectForm(tester);
    });

    testWidgets("the hub's People state hasn't arrived", (tester) async {
      await open(tester, state: const Stream.empty(), gates: Stream.value(_view([_gate(_front)])));
      await expectForm(tester);
    });

    testWidgets('the hub says People is off', (tester) async {
      await open(tester, state: Stream.value(const PeopleHubState(on: false)), gates: Stream.value(_view([_gate(_front)])));
      await expectForm(tester);
    });

    testWidgets('away from home, whatever the phone holds', (tester) async {
      await open(tester, atHome: false, gates: Stream.value(_view([_gate(_front)])));
      await expectForm(tester);
    });

    testWidgets('the gates have not arrived', (tester) async {
      await open(tester);
      await expectForm(tester);
    });

    testWidgets('the kept gates could not be read', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)], suspect: true)));
      await expectForm(tester);
    });

    testWidgets("the hub's list is not known whole", (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)], complete: false)));
      await expectForm(tester);
    });

    testWidgets("the home's only gate is one this app can't read", (tester) async {
      const newer = GateEntry(ieee: _front, status: GateStatus.unknownVersion, rev: 9);
      await open(tester, gates: Stream.value(_view([newer])));
      await expectNoRow();
      await expectForm(tester);
    });
  });

  group("the hub's own gates decide", () {
    // The verifier lists a gate for People: only the hub's own list can stop Invite here (people-invite-simple.md, step A2).
    setUp(() => verifier.gateList = const [PeopleGate(key: _front, name: 'Front')]);

    testWidgets('a removed gate next to one bare relay gate: Set up', (tester) async {
      const gone = GateEntry(ieee: _back, status: GateStatus.removed, rev: 4);
      await open(tester, gates: Stream.value(_view([gone, _gate(_front)])));
      expect(setUpRow, findsOneWidget);
      await tapInvite(tester);
      expect(said('No gate can be shared yet. Set up Front.'), findsOneWidget);
    });

    testWidgets("a gate the phone has that the hub didn't send: not known, the form", (tester) async {
      // No gate here can be shared, counted or not: the one the hub didn't
      // send may still be a copy that came before the SUBACK.
      await open(tester, gates: Stream.value(_view([_gate(_front), _gate(_back)], missing: {_front})));
      await expectNoRow();
      await expectForm(tester);
    });
  });

  group("the stop's buttons", () {
    testWidgets("Yes: told to the hub; the form opens on the hub's answer, not the verifier's", (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      // The verifier doesn't answer the gates asked again.
      verifier.hold = Completer<void>();
      final before = verifier.asked;
      await tester.tap(fix);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(stop, findsNothing, reason: 'the dialog is closed');
      expect(sets.single['autoClose'], {'gate': _front, 'on': true});
      expect(working, findsOneWidget, reason: 'Invite shows the wait');
      expect(tester.widget<FloatingActionButton>(invite).onPressed, isNull, reason: 'and is off');
      expect(form, findsNothing, reason: 'not before the hub answers');

      // A tap on Invite meanwhile does nothing.
      await tester.tap(invite);
      await tester.pump(const Duration(milliseconds: 400));
      expect(stop, findsNothing);
      expect(form, findsNothing);
      expect(sets, hasLength(1));

      hubSays(sets.single);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(form, findsOneWidget);
      expect(verifier.asked, before + 1, reason: 'the gates are asked again alongside');
      expect(verifier.hold!.isCompleted, isFalse, reason: 'and the form did not wait for them');

      verifier.hold!.complete();
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(working, findsNothing, reason: 'the plus is back');
      expect(find.descendant(of: invite, matching: find.byIcon(Icons.add)), findsOneWidget);
    });

    testWidgets("Yes on a Home with no name: the name asked as at Invite, then the form (people-navigation.md, change 5)", (tester) async {
      await open(tester, name: null, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      await tester.tap(fix);
      await tester.pumpAndSettle();
      expect(sets.single['autoClose'], {'gate': _front, 'on': true});
      expect(form, findsNothing, reason: 'the name first');
      expect(tester.widget<TextField>(find.byKey(const Key('people-name-field'))).controller!.text, 'Beach house');
      await tester.tap(find.byKey(const Key('people-name-save')));
      await tester.pumpAndSettle();
      expect(verifier.names, ['Beach house']);
      expect(form, findsOneWidget);
    });

    testWidgets('Yes with no answer from the hub: said, and no form', (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      final before = verifier.asked;
      await tester.tap(fix);
      await tester.pump();
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
      expect(form, findsNothing);
      expect(working, findsNothing);
      expect(verifier.asked, before, reason: 'nothing to ask again');
      await tester.pumpAndSettle();
      expect(form, findsNothing);
    });

    testWidgets('Yes, then another screen covers People: no form over it', (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      await tester.tap(fix);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere')))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      hubSays(sets.single);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('elsewhere'), findsOneWidget);
      expect(find.byType(PeopleAddScreen, skipOffstage: false), findsNothing);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(form, findsNothing);
    });

    testWidgets('Yes, then People is left: nothing opens', (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      await tester.tap(fix);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      unawaited(nav.currentState!.pushReplacement(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere')))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PeopleScreen, skipOffstage: false), findsNothing);
      hubSays(sets.single);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PeopleAddScreen, skipOffstage: false), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final (name, dismiss) in [
      ('a tap outside it', (WidgetTester t) => t.tapAt(const Offset(20, 20))),
      ("the phone's back", (WidgetTester t) => t.binding.handlePopRoute()),
    ]) {
      testWidgets('dismissed by $name: nothing is sent, nothing opens', (tester) async {
        await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
        await tapInvite(tester);
        expect(stop, findsOneWidget);
        await dismiss(tester);
        await tester.pumpAndSettle();
        expect(stop, findsNothing);
        expect(sets, isEmpty, reason: 'not a Yes');
        expect(form, findsNothing);
        expect(find.byType(PeopleScreen), findsOneWidget, reason: 'still on People');

        await open(tester, gates: Stream.value(_view([_gate(_front)])));
        await tapInvite(tester);
        await dismiss(tester);
        await tester.pumpAndSettle();
        expect(setups, isEmpty, reason: 'not a Set up');
        expect(form, findsNothing);
      });
    }

    testWidgets("Invite does nothing while the line's Yes waits for the hub", (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pump();
      await tester.tap(invite);
      await tester.pump(const Duration(milliseconds: 400));
      expect(sets, hasLength(1), reason: 'the Yes was sent, its answer is awaited');
      expect(stop, findsNothing, reason: 'not asked a second time');
      expect(form, findsNothing);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(stop, findsNothing, reason: 'nor once the wait is over');
      expect(form, findsNothing);
      expect(sets, hasLength(1));
    });

    testWidgets('Cancel: nothing is sent, nothing opens', (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tapInvite(tester);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(stop, findsNothing);
      expect(sets, isEmpty);
      expect(form, findsNothing);

      // And from the Set up form.
      await open(tester, gates: Stream.value(_view([_gate(_front)])));
      await tapInvite(tester);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(setups, isEmpty);
      expect(form, findsNothing);
    });

    testWidgets("Set up opens the gate's setup; no form after it", (tester) async {
      await open(tester, gates: Stream.value(_view([_gate(_front)])));
      final before = verifier.asked;
      await tapInvite(tester);
      await tester.tap(fix);
      await tester.pumpAndSettle();
      expect(setups, ['c1 $_front Front input']);
      expect(stop, findsNothing);
      expect(form, findsNothing);
      expect(verifier.asked, before + 1, reason: 'the gates asked again, as after the line');
      await tester.pump(PeopleScreen.gatesRetry);
      await tester.pumpAndSettle();
      expect(form, findsNothing);
    });

    testWidgets("the line's own Yes leaves Invite as it is", (tester) async {
      engineUp = false;
      await open(tester, gates: Stream.value(_view([_gate(_front, sensor: true)])));
      await tester.tap(find.byKey(const Key('people-no-gate-yes')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(sets, hasLength(1));
      expect(working, findsNothing);
      expect(find.descendant(of: invite, matching: find.byIcon(Icons.add)), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('the line shows exactly when Invite stops', (tester) async {
    // The verifier lists a gate: only the hub's own list stops Invite here.
    verifier.gateList = const [PeopleGate(key: _front, name: 'Front')];
    const newer = GateEntry(ieee: _back, status: GateStatus.unknownVersion, rev: 9);
    const gone = GateEntry(ieee: _back, status: GateStatus.removed, rev: 4);
    const on = PeopleHubState(on: true);
    final states = <(String, bool, PeopleHubState?, HomeGatesView?, bool)>[
      ('a sensor gate', true, on, _view([_gate(_front, sensor: true)]), true),
      ('one bare gate', true, on, _view([_gate(_front)]), true),
      ('no gates', true, on, _view([]), true),
      ('a removed gate alone', true, on, _view([gone]), true),
      ('a gate not sent', true, on, _view([_gate(_front), _gate(_back)], missing: {_front}), false),
      ('an Open input', true, on, _view([_gate(_front, input: GateInput.open)]), false),
      ('confirmed', true, const PeopleHubState(on: true, autoClose: [_front]), _view([_gate(_front, sensor: true)]), false),
      ('away', false, on, _view([_gate(_front)]), false),
      ('no state', true, null, _view([_gate(_front)]), false),
      ('People off', true, const PeopleHubState(on: false), _view([_gate(_front)]), false),
      ('no gates yet', true, on, null, false),
      ('suspect', true, on, _view([_gate(_front)], suspect: true), false),
      ('not complete', true, on, _view([_gate(_front)], complete: false), false),
      ('not complete and empty', true, on, _view([], complete: false), false),
      ("a gate it can't read", true, on, _view([newer, _gate(_front)]), false),
    ];
    for (final (name, atHome, state, view, stops) in states) {
      await open(
        tester,
        atHome: atHome,
        state: state == null ? const Stream.empty() : Stream.value(state),
        gates: view == null ? null : Stream.value(view),
      );
      expect(lineShown(), stops, reason: '$name: the line');
      await tapInvite(tester);
      expect(stop.evaluate().isNotEmpty, stops, reason: '$name: the stop');
      expect(form.evaluate().isNotEmpty, !stops, reason: '$name: the form');
    }
  });

  // The gates from a guard on the hub: what the phone kept, the SUBACK, the
  // quiet time. Nobody asks the guard for its list here: it starts each
  // connection's wait itself.
  group('with a real guard', () {
    // The verifier lists a gate for People: only the hub's own list can stop Invite here (people-invite-simple.md, step A2).
    setUp(() => verifier.gateList = const [PeopleGate(key: _front, name: 'Front')]);

    Future<void> keep(String copy) => prefs.setString(
          homeGatesKey('c1'),
          (HomeGates()..apply(GateTopics.gate(_front), copy)).encode(),
        );

    /// Past the SUBACK cap and the quiet time.
    Future<void> listWait(WidgetTester tester) async {
      await tester.pump(_cap + _quiet * 4);
      await tester.pump();
    }

    // The hub is ended in the test's body: a gate Home asks the hub's
    // clock, and those waits must not outlive the test.
    setUp(() => torn = true);
    Future<void> end(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      unawaited(hub.dispose());
      await tester.pump(const Duration(minutes: 1));
    }

    testWidgets('the SUBACK is later than the cap: the kept copy stops nothing', (tester) async {
      await keep(_copy(_front));
      hub.ackDelays[GateTopics.gatesFilter] = const Duration(seconds: 5);
      await open(tester, realGuard: true);
      await listWait(tester);
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets('no kept copy and no list yet: an empty list stops nothing', (tester) async {
      hub.ackDelays[GateTopics.gatesFilter] = const Duration(seconds: 5);
      await open(tester, realGuard: true);
      await listWait(tester);
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets("the kept copy says none, the hub's list says one can: the form, before and after", (tester) async {
      await keep(_copy(_front));
      hub.retained[GateTopics.gate(_front)] = _copy(_front, input: 'open', rev: 2);
      hub.ackDelays[GateTopics.gatesFilter] = const Duration(milliseconds: 150);
      await open(tester, realGuard: true);
      // Before the SUBACK: only the kept copy, which says "Set up Front".
      await expectNoRow();
      await expectForm(tester);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      await listWait(tester);
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets("the kept copy says one can, the hub's copy of it says it can't: stopped", (tester) async {
      await keep(_copy(_front, input: 'open'));
      hub.retained[GateTopics.gate(_front)] = _copy(_front, rev: 2);
      await open(tester, realGuard: true);
      await listWait(tester);
      expect(setUpRow, findsOneWidget);
      await tapInvite(tester);
      expect(said('No gate can be shared yet. Set up Front.'), findsOneWidget);
      expect(form, findsNothing);
      await end(tester);
    });

    testWidgets("a kept gate the hub's whole list doesn't have: not known, the form", (tester) async {
      await keep(_copy(_front));
      hub.retained[GateTopics.gate(_back)] = _copy(_back, name: 'Back', rev: 2);
      await open(tester, realGuard: true);
      await listWait(tester);
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets('a copy handed over before the SUBACK, not after it: not known, the form', (tester) async {
      // MQTT lets a broker do this. The list's wait starts at the SUBACK and
      // forgets what came before it, so the hub's one gate, which can be
      // shared, reads as not sent.
      var handed = false;
      hub.ackDelays[GateTopics.gatesFilter] = _cap ~/ 2;
      hub.onSubscribedOn = (pattern) {
        if (pattern != GateTopics.gatesFilter || handed) return;
        handed = true;
        hub.send(GateTopics.gate(_front), _copy(_front, input: 'open'), handedOver: true);
      };
      await open(tester, realGuard: true);
      await listWait(tester);
      expect(handed, isTrue);
      final view = ProviderScope.containerOf(tester.element(find.byType(PeopleScreen)))
          .read(homeGatesProvider('c1'))
          .requireValue;
      expect(view.complete, isTrue, reason: 'the SUBACK came before the cap, then a full quiet time');
      expect([for (final e in view.gates.gates) e.ieee], [_front]);
      expect(view.missingOnHub, {_front}, reason: 'the copy came before the SUBACK');
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets("the hub's whole list says none: stopped; then a gate that can be shared arrives", (tester) async {
      hub.retained[GateTopics.gate(_front)] = _copy(_front);
      await open(tester, realGuard: true);
      await listWait(tester);
      expect(setUpRow, findsOneWidget);
      await tapInvite(tester);
      expect(said('No gate can be shared yet. Set up Front.'), findsOneWidget);
      await tester.tap(cancel);
      await tester.pumpAndSettle();

      hub.send(GateTopics.gate(_front), _copy(_front, input: 'open', rev: 2), retain: true);
      await tester.pump();
      await tester.pump();
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });

    testWidgets("the hub's only gate is one this app can't read: the form", (tester) async {
      hub.retained[GateTopics.gate(_front)] = jsonEncode({'v': gateWireVersion + 1, 'rev': 5, 'name': 'Front'});
      await open(tester, realGuard: true);
      await listWait(tester);
      await expectNoRow();
      await expectForm(tester);
      await end(tester);
    });
  });

  group('peopleShare', () {
    const on = PeopleHubState(on: true);
    PeopleShare share({bool atHome = true, PeopleHubState? state = on, HomeGatesView? gates}) =>
        peopleShare(atHome: atHome, state: state, gates: gates);
    final bare = _view([_gate(_front)]);

    test('each reason not to know, by itself', () {
      expect(share(gates: bare), isA<PeopleShareNone>(), reason: 'known, to start from');
      expect(share(atHome: false, gates: bare), isA<PeopleShareNotKnown>());
      expect(share(state: null, gates: bare), isA<PeopleShareNotKnown>());
      expect(share(state: const PeopleHubState(on: false), gates: bare), isA<PeopleShareNotKnown>());
      expect(share(), isA<PeopleShareNotKnown>(), reason: 'no gates yet');
      expect(share(gates: _view([_gate(_front)], complete: false)), isA<PeopleShareNotKnown>());
      expect(share(gates: _view([], complete: false)), isA<PeopleShareNotKnown>());
      expect(share(gates: _view([_gate(_front)], suspect: true)), isA<PeopleShareNotKnown>());
      const newer = GateEntry(ieee: _back, status: GateStatus.unknownVersion, rev: 9);
      expect(share(gates: _view([newer])), isA<PeopleShareNotKnown>(), reason: 'the only gate');
      expect(share(gates: _view([newer, _gate(_front)])), isA<PeopleShareNotKnown>());
    });

    test('a gate can be shared', () {
      expect(share(gates: _view([_gate(_front), _gate(_back, input: GateInput.open)])), isA<PeopleShareCan>());
      expect(
        share(state: const PeopleHubState(on: true, autoClose: [_front]), gates: _view([_gate(_front, sensor: true)])),
        isA<PeopleShareCan>(),
      );
    });

    test('none, with what to say', () {
      PeopleNoGate form(HomeGatesView v) => (share(gates: v) as PeopleShareNone).form;
      expect(form(_view([_gate(_front, sensor: true), _gate(_back)])), isA<PeopleNoGateAsk>());
      expect((form(bare) as PeopleNoGateSetUp).gate.ieee, _front);
      expect(form(_view([_gate(_front), _gate(_back)])), isA<PeopleNoGateNone>());
      expect(form(_view([])), isA<PeopleNoGateNone>());
      expect(form(_view([_gate(_front, kind: GateKind.trigger)])), isA<PeopleNoGateNone>());
    });

    test('a removed gate is no gate', () {
      PeopleNoGate form(HomeGatesView v) => (share(gates: v) as PeopleShareNone).form;
      const gone = GateEntry(ieee: _back, status: GateStatus.removed, rev: 4);
      expect(form(_view([gone, _gate(_front)])), isA<PeopleNoGateSetUp>());
      expect(form(_view([gone])), isA<PeopleNoGateNone>());
    });

    test("a gate the phone has that the hub didn't send: not known", () {
      // Whatever the gates the hub did send say.
      expect(share(gates: _view([_gate(_front, input: GateInput.open)], missing: {_front})), isA<PeopleShareNotKnown>());
      expect(share(gates: _view([_gate(_back), _gate(_front)], missing: {_back})), isA<PeopleShareNotKnown>());
      expect(
        share(gates: _view([_gate(_back), _gate(_front, input: GateInput.open)], missing: {_back})),
        isA<PeopleShareNotKnown>(),
      );
      // Its own copy of the list, when nothing is missing.
      expect(share(gates: _view([_gate(_back), _gate(_front)])), isA<PeopleShareNone>());
    });
  });

  test('peopleCanTake follows the Engine', () {
    const on = PeopleHubState(on: true, autoClose: ['0x00124B0001AAAAAA']);
    expect(peopleCanTake(_gate(_front, input: GateInput.open).gate!, const PeopleHubState(on: true)), isTrue);
    expect(peopleCanTake(_gate(_front, sensor: true).gate!, on), isTrue, reason: 'ieees compare in any case');
    expect(peopleCanTake(_gate(_front, sensor: true).gate!, const PeopleHubState(on: true)), isFalse);
    expect(peopleCanTake(_gate(_front).gate!, on), isFalse, reason: 'no sensor');
  });
}
