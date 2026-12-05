import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart' show HomeGatesView;
import 'package:zigdash/features/gates/gate_setup_entry.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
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

/// The verifier: empty lists, and the Home's People gates as [gateList].
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  var gateList = const <PeopleGate>[];
  var asked = 0;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    asked++;
    return (PeopleCall.ok, [PeopleHome(home: _home, role: 'owner', gates: gateList)], 0);
  }

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async => (PeopleCall.ok, const <PeopleMember>[]);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (PeopleCall.ok, const <PeopleInvite>[]);

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async => (PeopleCall.ok, const <PeopleLink>[]);
}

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

HomeGatesView _view(List<GateEntry> gates, {bool suspect = false}) =>
    HomeGatesView(HomeGates({for (final g in gates) g.ieee: g}, suspect), const {});

/// The owner's People screen, first line (people-broker-login.md §2).
void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;
  late FakeHub hub;
  late List<Map<String, Object?>> sets;

  /// Whether the Engine answers a set at home.
  late bool engineUp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    await RemoteHomeStore(const FlutterSecureStorage()).write('c1', _login);
    verifier = _Verifier();
    hub = FakeHub();
    sets = [];
    engineUp = true;
    hub.onPublish = (topic, body) {
      if (topic != PeopleTopics.set) return;
      final msg = RemoteSeal.unseal(_key, base64.decode('${body['raw']}'))!;
      sets.add(msg);
      if (!engineUp) return;
      final auto = msg['autoClose'] as Map?;
      hub.send(PeopleTopics.state, {
        'v': 1,
        'on': true,
        'autoClose': [if (auto != null) auto['gate']],
        'sealed': base64.encode(RemoteSeal.seal(_key, {'enginePub': _enginePub, 'at': DateTime.now().millisecondsSinceEpoch, 'dir': 's'})),
      });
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

  Future<void> open(
    WidgetTester tester, {
    bool atHome = true,
    Stream<PeopleHubState>? state,
    Stream<HomeGatesView>? gates,
  }) async {
    setups.clear();
    addTearDown(hub.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        gateAtHomeProvider.overrideWith((ref, _) => atHome),
        peopleStateProvider.overrideWith((ref, _) => state ?? Stream.value(const PeopleHubState(on: true))),
        homeGatesProvider.overrideWith((ref, _) => gates ?? const Stream.empty()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PeopleScreen(home: _home, connectionId: 'c1', name: 'Beach house', openSetup: fakeSetup),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final ask = find.byKey(const Key('people-no-gate-ask'));
  final setUpRow = find.byKey(const Key('people-no-gate-setup'));
  final none = find.byKey(const Key('people-no-gate'));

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

  test('peopleCanTake follows the Engine', () {
    const on = PeopleHubState(on: true, autoClose: ['0x00124B0001AAAAAA']);
    expect(peopleCanTake(_gate(_front, input: GateInput.open).gate!, const PeopleHubState(on: true)), isTrue);
    expect(peopleCanTake(_gate(_front, sensor: true).gate!, on), isTrue, reason: 'ieees compare in any case');
    expect(peopleCanTake(_gate(_front, sensor: true).gate!, const PeopleHubState(on: true)), isFalse);
    expect(peopleCanTake(_gate(_front).gate!, on), isFalse, reason: 'no sensor');
  });
}
