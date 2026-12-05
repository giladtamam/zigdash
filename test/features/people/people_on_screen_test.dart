import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart' show HomeGatesView;
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_on_screen.dart';
import 'package:zigdash/features/people/people_row.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';

import '../gates/fake_hub.dart';

final _key = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));
final _login = RemoteHome(
  homeId: '0123456789abcdef',
  url: 'wss://relay.example/mqtt',
  username: 'phone-0123-01',
  password: 'pw',
  key: _key,
);
const _servicePub = 'c2VydmljZXNlcnZpY2VzZXJ2aWNlc2VydmljZXNlcnY';
const _enginePub = 'ZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW4';
const _forged = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The verifier, as the screen uses it.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  PeopleSession? signedIn;
  PeopleCall owner = PeopleCall.ok;
  PeopleVerify verify = PeopleVerify.signedIn;
  PeopleCall drop = PeopleCall.ok;
  PeopleCall service = PeopleCall.ok;

  @override
  Future<PeopleSession?> session() async => signedIn;

  @override
  Future<void> forgetSession() async {
    calls.add('forget');
    signedIn = null;
  }

  @override
  Future<PeopleNotice?> notice() async {
    calls.add('notice');
    return const PeopleNotice(text: 'We keep your number.', version: '1');
  }

  @override
  Future<PeopleStart> startSignIn(String contact, PeopleNotice notice, {String lang = 'en', bool byNumber = false}) async {
    calls.add('start $contact ${notice.version} $lang${byNumber ? ' number' : ''}');
    return peopleEmail(contact) == null ? PeopleStart.badEmail : start;
  }

  /// What a start with an address comes to.
  PeopleStart start = PeopleStart.sent;

  @override
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    calls.add('verify $code');
    if (code != '123456') return PeopleVerify.wrongCode;
    if (verify != PeopleVerify.signedIn) return verify;
    signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: 'n***@g***.com');
    return PeopleVerify.signedIn;
  }

  @override
  Future<PeopleCall> claimOwner(RemoteHome login) async {
    calls.add('owner ${login.homeId}');
    return owner;
  }

  @override
  Future<(PeopleCall, String?)> newService(RemoteHome login) async {
    calls.add('service ${login.homeId}');
    return (service, service == PeopleCall.ok ? _servicePub : null);
  }

  @override
  Future<PeopleCall> registerEngine(RemoteHome login, String enginePub) async {
    calls.add('engine $enginePub');
    return PeopleCall.ok;
  }

  @override
  Future<PeopleCall> dropService(RemoteHome login) async {
    calls.add('drop ${login.homeId}');
    return drop;
  }

  /// The Homes `GET /v1/people/home` lists for this person.
  List<PeopleHome> homesList = const [];

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async => (PeopleCall.ok, homesList, 0);

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async => (PeopleCall.ok, const <PeopleMember>[]);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (PeopleCall.ok, const <PeopleInvite>[]);
}

Gate _gate(String ieee, String name, {GateInput input = GateInput.step, bool sensor = true}) => Gate(
      ieee: ieee,
      name: name,
      input: input,
      sensor: sensor ? const GateSensor(ieee: '0xd00r', property: 'contact', closedValue: true) : null,
    );

void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late _Verifier verifier;
  late bool? brokerOpen;

  /// What the hub took on zigdash/people/set: opened at home, plain away.
  late List<Map<String, Object?>> sets;

  /// How the Engine answers: its sealed key ([sealWith] null: none), and a plain one.
  Uint8List? sealWith;
  late List<String> autoClose;

  /// The hub's time in its seal; null: now.
  int? sealedAt;

  /// Whether the Engine answers People off.
  var engineUp = true;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      homeGatesKey('c1'): HomeGates({
        for (final g in [
          _gate('0xaaa', 'Front gate'),
          _gate('0xbbb', 'Side gate', input: GateInput.open),
          _gate('0xccc', 'Garage', sensor: false),
        ])
          g.ieee: GateEntry(ieee: g.ieee, status: GateStatus.active, rev: 1, gate: g),
      }).encode(),
    });
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    await RemoteHomeStore(const FlutterSecureStorage()).write('c1', _login);
    hub = FakeHub();
    verifier = _Verifier();
    brokerOpen = false;
    sets = [];
    sealWith = _key;
    autoClose = [];
    sealedAt = null;
    engineUp = true;
    hub.onPublish = (topic, body) {
      if (topic != PeopleTopics.set) return;
      final msg = hub.endpoint == MqttEndpoint.relay ? body : RemoteSeal.unseal(_key, base64.decode('${body['raw']}'));
      sets.add(msg!);
      if (msg['off'] == true) {
        if (engineUp) hub.send(PeopleTopics.state, {'v': 1, 'on': false}, retain: true);
        return;
      }
      if (msg['servicePub'] == null && msg['autoClose'] == null) return;
      if (msg['autoClose'] case {'gate': final String g}) autoClose.add(g);
      hub.send(
        PeopleTopics.state,
        {
          'v': 1,
          'on': true,
          'enginePub': _forged,
          if (sealWith != null)
            'sealed': base64.encode(RemoteSeal.seal(sealWith!, {'enginePub': _enginePub, 'at': sealedAt ?? DateTime.now().millisecondsSinceEpoch, 'dir': 's'})),
          'autoClose': autoClose,
          'phones': [
            {'id': 'a1', 'n': "Dana's Pixel"},
          ],
        },
        retain: true,
      );
    };
  });

  Widget app(Widget home) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
          peopleClientProvider.overrideWithValue(verifier),
          peopleBrokerCheckProvider.overrideWithValue((_, {pinnedIp}) async => brokerOpen),
          homeGatesProvider.overrideWith((ref, _) => const Stream<HomeGatesView>.empty()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  Future<void> open(WidgetTester tester) async {
    addTearDown(hub.dispose);
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<bool>(builder: (_) => const PeopleOnScreen(connectionId: 'c1')),
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester) async {
    expect(find.text('We keep your number.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-code')), '123456');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();
  }

  testWidgets('a broker that lets anyone in: stopped, with how to add a password', (tester) async {
    brokerOpen = true;
    await open(tester);
    expect(find.byKey(const Key('people-broker-open')), findsOneWidget);
    expect(find.textContaining('SMLIGHT'), findsOneWidget);
    expect(find.textContaining('Mosquitto'), findsOneWidget);
    expect(verifier.calls, isEmpty);
    expect(sets, isEmpty);
    // Kept, so the gate page warns without checking again.
    expect(prefs.getString('people.brokerCheck.c1'), endsWith(':1'));
  });

  testWidgets('away from home: not started', (tester) async {
    hub.endpoint = MqttEndpoint.relay;
    await open(tester);
    expect(find.text('Turn this on at home, connected to your broker.'), findsOneWidget);
    expect(verifier.calls, isEmpty);
  });

  testWidgets('no answer from the broker: said, and tried again', (tester) async {
    brokerOpen = null;
    await open(tester);
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    brokerOpen = false;
    await tester.tap(find.byKey(const Key('people-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-notice')), findsOneWidget);
    expect(prefs.getString('people.brokerCheck.c1'), endsWith(':0'));
  });

  testWidgets('sign-in, owner, keys, auto-close and everyone', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    // The email step: an address keyboard and autofill.
    final field = tester.widget<TextField>(find.byKey(const Key('people-email')));
    expect(field.keyboardType, TextInputType.emailAddress);
    expect(field.autofillHints, [AutofillHints.email]);
    expect(find.text('Code from the SMS'), findsNothing);
    // Not an address: said.
    await tester.enterText(find.byKey(const Key('people-email')), 'a..b@x.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an email address'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('people-email')), 'Noa@Gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-code')), '000000');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();
    expect(find.text('Wrong code.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('people-code')), '123456');
    await tester.tap(find.byKey(const Key('people-sign-in')));
    await tester.pumpAndSettle();

    // The service key reached the hub sealed with the Home key; the Engine's
    // key came from the seal, never the plain field.
    expect(sets.first, {'servicePub': _servicePub, 'at': isA<int>(), 'dir': 'c'});
    expect(verifier.calls, [
      'notice',
      'start a..b@x.com 1 en',
      'start Noa@Gmail.com 1 en',
      'verify 000000',
      'verify 123456',
      'owner ${_login.homeId}',
      'service ${_login.homeId}',
      'engine $_enginePub',
    ]);
    expect(prefs.getBool(peopleOnKey('c1')), isTrue);

    // Only the step-by-step gate with a sensor is asked about.
    expect(find.text('Does Front gate close by itself?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-auto-close-yes')));
    await tester.pumpAndSettle();
    expect(sets.last, {
      'autoClose': {'gate': '0xaaa', 'on': true},
      'at': isA<int>(),
      'dir': 'c',
    });
    expect(sets.last['at'] as int, greaterThan(sets.first['at'] as int));

    expect(find.byKey(const Key('people-everyone')), findsOneWidget);
    expect(find.text("Dana's Pixel"), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-everyone-yes')));
    await tester.pumpAndSettle();
    expect(find.byType(PeopleOnScreen), findsNothing);
    expect(hub.open, isEmpty);
  });

  testWidgets('"no" to auto-close tells the hub nothing', (tester) async {
    verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: '+97250****123');
    await open(tester);
    // Signed in already: as whom, before the owner claim.
    expect(find.text('Signed in as \u2066+97250****123\u2069'), findsOneWidget);
    expect(verifier.calls, isEmpty);
    await tester.tap(find.byKey(const Key('people-continue')));
    await tester.pumpAndSettle();
    expect(verifier.calls.first, 'owner ${_login.homeId}');
    await tester.tap(find.byKey(const Key('people-auto-close-no')));
    await tester.pumpAndSettle();
    expect(sets, hasLength(1));
    expect(find.byKey(const Key('people-everyone')), findsOneWidget);
  });

  testWidgets('signed in as someone else: "not you?" signs in again before any claim', (tester) async {
    verifier.signedIn = const PeopleSession(phone: '99887766aabbccdd', person: 'p9', contact: '+97252****999');
    await open(tester);
    expect(find.text('Signed in as \u2066+97252****999\u2069'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-not-you')));
    await tester.pumpAndSettle();
    expect(verifier.calls, ['forget', 'notice']);
    await signIn(tester);
    expect(verifier.calls.where((c) => c.startsWith('owner')), hasLength(1));
    expect(verifier.calls.indexOf('verify 123456'), lessThan(verifier.calls.indexOf('owner ${_login.homeId}')));
  });

  testWidgets('email off on the verifier: said, the address step stays', (tester) async {
    verifier.start = PeopleStart.sendDown;
    await open(tester);
    await tester.tap(find.byKey(const Key('people-agree')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
    await tester.tap(find.byKey(const Key('people-send-code')));
    await tester.pumpAndSettle();
    expect(find.text("Codes can't be sent right now. Try again later."), findsOneWidget);
    expect(find.byKey(const Key('people-email')), findsOneWidget);
    expect(find.byKey(const Key('people-code')), findsNothing);
  });

  testWidgets('an email session is kept: signed in as its masked address', (tester) async {
    verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: 'n***@g***.com');
    await open(tester);
    expect(find.text('Signed in as \u2066n***@g***.com\u2069'), findsOneWidget);
    expect(verifier.calls, isEmpty);
  });

  testWidgets('a session kept without its contact: signed in again', (tester) async {
    verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1');
    await open(tester);
    expect(verifier.calls, ['forget', 'notice']);
    expect(find.byKey(const Key('people-notice')), findsOneWidget);
  });

  testWidgets('People on again: a People off still waiting is forgotten, not sent later', (tester) async {
    await const FlutterSecureStorage().write(key: 'people_drop::c1', value: jsonEncode(_login.toJson()));
    await open(tester);
    await signIn(tester);
    expect(await verifier.dropWaiting('c1'), isFalse);
    await verifier.finishDrops();
    expect(verifier.calls.where((c) => c.startsWith('drop')), isEmpty);
  });

  testWidgets('People on refused at the service step: a People off still waiting is kept', (tester) async {
    await const FlutterSecureStorage().write(key: 'people_drop::c1', value: jsonEncode(_login.toJson()));
    verifier.owner = PeopleCall.owned;
    verifier.service = PeopleCall.notOwner;
    await open(tester);
    await signIn(tester);
    expect(find.text('This home already has an owner.'), findsOneWidget);
    expect(await verifier.dropWaiting('c1'), isTrue);
  });

  testWidgets('a home with another owner: said, and nothing reaches the hub', (tester) async {
    verifier.owner = PeopleCall.owned;
    verifier.service = PeopleCall.notOwner;
    await open(tester);
    await signIn(tester);
    expect(find.text('This home already has an owner.'), findsOneWidget);
    expect(sets, isEmpty);
    expect(verifier.calls.where((c) => c.startsWith('engine')), isEmpty);
  });

  testWidgets('the owner\'s phone not approved yet: said as such, not as another owner', (tester) async {
    verifier.owner = PeopleCall.pending;
    await open(tester);
    await signIn(tester);
    expect(find.text('This phone waits for approval.'), findsOneWidget);
    expect(find.text('This home already has an owner.'), findsNothing);
    expect(sets, isEmpty);
  });

  testWidgets('a revoked phone: said', (tester) async {
    verifier.verify = PeopleVerify.revoked;
    await open(tester);
    await signIn(tester);
    expect(find.text('This phone was removed from ZigGate.'), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('owner')), isEmpty);
  });

  testWidgets('an old sealed state sent again: not the answer', (tester) async {
    sealedAt = DateTime.now().millisecondsSinceEpoch - const Duration(hours: 1).inMilliseconds;
    await open(tester);
    await signIn(tester);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('engine')), isEmpty);
  });

  testWidgets('owned by this person already (People on again): goes through', (tester) async {
    verifier.owner = PeopleCall.owned;
    await open(tester);
    await signIn(tester);
    expect(verifier.calls.last, 'engine $_enginePub');
    expect(find.textContaining('close by itself'), findsOneWidget);
  });

  testWidgets('only a forged plain engine key: never taken', (tester) async {
    sealWith = Uint8List(32); // a seal with another key, beside the plain one
    await open(tester);
    await signIn(tester);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('engine')), isEmpty);
    expect(prefs.getBool(peopleOnKey('c1')), isNull);
    expect(hub.open, isEmpty);

    sealWith = _key;
    await tester.tap(find.byKey(const Key('people-retry')));
    await tester.pumpAndSettle();
    expect(verifier.calls.last, 'engine $_enginePub');
  });

  group('People off', () {
    Future<void> row(WidgetTester tester) async {
      await prefs.setBool(peopleOnKey('c1'), true);
      addTearDown(hub.dispose);
      await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('people-row'))).value, isTrue);
      await tester.tap(find.byKey(const Key('people-row')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
    }

    testWidgets('at home: sealed with the Home key, then the verifier drops the keys', (tester) async {
      await prefs.setString('people.brokerCheck.c1', '1:1');
      await row(tester);
      // An old answer would warn when People is on again.
      expect(prefs.getString('people.brokerCheck.c1'), isNull);
      expect(sets, [
        {'off': true, 'at': isA<int>(), 'dir': 'c'},
      ]);
      expect(hub.published.single.$2['raw'], isA<String>());
      expect(verifier.calls, ['drop ${_login.homeId}']);
      expect(prefs.getBool(peopleOnKey('c1')), isFalse);
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('people-row'))).value, isFalse);
    });

    testWidgets('away: through the relay, which seals it', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      await row(tester);
      expect(hub.published.single.$1, PeopleTopics.set);
      expect(hub.published.single.$2, {'off': true});
      expect(verifier.calls, ['drop ${_login.homeId}']);
      expect(prefs.getBool(peopleOnKey('c1')), isFalse);
    });

    testWidgets('at home, the Engine silent: said, and the verifier keeps its keys', (tester) async {
      engineUp = false;
      await row(tester);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
      expect(verifier.calls, isEmpty);
      expect(prefs.getBool(peopleOnKey('c1')), isTrue);
    });

    testWidgets('a phone that isn\'t the owner\'s: off at the hub, nothing more to say', (tester) async {
      verifier.drop = PeopleCall.notOwner;
      await row(tester);
      expect(sets.single['off'], isTrue);
      expect(find.byType(SnackBar), findsNothing);
      expect(prefs.getBool(peopleOnKey('c1')), isFalse);
    });

    testWidgets('the verifier not reached: said, kept, and sent at the next start', (tester) async {
      verifier.drop = PeopleCall.unreachable;
      await row(tester);
      expect(sets.single['off'], isTrue);
      expect(find.text("Couldn't reach the server; it will finish later"), findsOneWidget);
      expect(find.byKey(const Key('people-drop-later')), findsOneWidget);
      expect(await verifier.dropWaiting('c1'), isTrue);
      verifier.drop = PeopleCall.ok;
      await verifier.finishDrops();
      expect(verifier.calls, ['drop ${_login.homeId}', 'drop ${_login.homeId}']);
      expect(await verifier.dropWaiting('c1'), isFalse);
    });

    group('on the owner\'s phone', () {
      Future<void> owner(WidgetTester tester) async {
        await prefs.setBool(peopleOnKey('c1'), true);
        verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1');
        verifier.homesList = [PeopleHome(home: _login.homeId, role: 'owner', name: 'Beach house')];
        addTearDown(hub.dispose);
        await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
        await tester.pumpAndSettle();
      }

      testWidgets('the row opens the People screen', (tester) async {
        await owner(tester);
        await tester.tap(find.byKey(const Key('people-row')));
        await tester.pumpAndSettle();
        expect(find.byType(PeopleScreen), findsOneWidget);
        expect(find.text('Beach house'), findsOneWidget);
        expect(verifier.calls.where((c) => c.startsWith('drop')), isEmpty);
      });

      testWidgets('the switch still turns People off', (tester) async {
        await owner(tester);
        await tester.tap(find.byKey(const Key('people-switch')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Turn off'));
        await tester.pumpAndSettle();
        expect(verifier.calls, ['drop ${_login.homeId}']);
        expect(find.byType(PeopleScreen), findsNothing);
      });

      testWidgets('another person\'s Home: the row stays a switch', (tester) async {
        await prefs.setBool(peopleOnKey('c1'), true);
        verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1');
        verifier.homesList = [PeopleHome(home: _login.homeId)];
        addTearDown(hub.dispose);
        await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
        await tester.pumpAndSettle();
        expect(find.byType(SwitchListTile), findsOneWidget);
        expect(find.byKey(const Key('people-switch')), findsNothing);
      });
    });

    testWidgets('on opens the steps', (tester) async {
      addTearDown(hub.dispose);
      await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-row')));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsOneWidget);
    });
  });
}
