import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart' show Connection;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/connections/discovery/hub_probe.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show baseTopicOverrideProvider;
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart' show HomeGatesView;
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/people/people_broker_login.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_code_again.dart';
import 'package:zigdash/features/people/people_flow.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_on_screen.dart';
import 'package:zigdash/features/people/people_row.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/connection_failure.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart' show remoteFitsProvider, remoteSoldProvider;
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

/// Zigbee2MQTT's `bridge/info`, logged in as [user].
Map<String, Object?> _z2mInfo(String? user) => {
      'version': '2.6.0',
      'config': {
        'mqtt': {'server': 'mqtt://localhost:1883', 'user': ?user},
      },
    };

/// The verifier, as the screen uses it.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  PeopleSession? signedIn;
  PeopleCall owner = PeopleCall.ok;
  PeopleVerify verify = PeopleVerify.signedIn;
  PeopleCall drop = PeopleCall.ok;
  PeopleCall service = PeopleCall.ok;

  /// Set: reading the sign-in waits for it.
  Completer<void>? sessionHold;

  /// Set: the sign-in can't be read.
  Object? sessionError;

  @override
  Future<PeopleSession?> session() async {
    await sessionHold?.future;
    if (sessionError case final e?) throw e;
    return signedIn;
  }

  @override
  Future<PeopleCall> dropPush() async {
    calls.add('dropPush');
    return PeopleCall.ok;
  }

  @override
  Future<void> endSession({Duration wait = const Duration(seconds: 3)}) async => calls.add('endSession');

  @override
  Future<void> forgetSession() async {
    calls.add('forget');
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
    // The owner's start carries the Home's relay login (the verifier expects the contact by it).
    calls.add('start $contact ${notice.version} $lang${byNumber ? ' number' : ''}${login == null ? '' : ' ${login.homeId}'}');
    return peopleEmail(contact) == null ? PeopleStart.badEmail : start;
  }

  /// What a start with an address comes to.
  PeopleStart start = PeopleStart.sent;

  /// Set: a code's check waits for it.
  Completer<void>? verifyHold;

  @override
  Future<PeopleVerify> verifySignIn(String contact, String code, {bool byNumber = false}) async {
    calls.add('verify $code');
    await verifyHold?.future;
    if (code != '123456') return PeopleVerify.wrongCode;
    if (verify != PeopleVerify.signedIn) return verify;
    signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: 'n***@g***.com');
    return PeopleVerify.signedIn;
  }

  /// Set: the owner claim waits for it.
  Completer<void>? ownerHold;

  @override
  Future<PeopleCall> claimOwner(RemoteHome login) async {
    calls.add('owner ${login.homeId}');
    await ownerHold?.future;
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

/// The Home's row and its password, as the screen reads and writes them.
class _Repo implements ConnectionRepo {
  _Repo({String? username, this.password}) : conn = _home(username);

  Connection conn;
  String? password;

  /// Logins written with [setCredentials].
  final saved = <(String, String)>[];

  /// [setCredentials] throws, as a full disk or a locked keystore would.
  bool failSave = false;

  static Connection _home(String? username) => Connection(
        transport: ConnectionTransport.mqtt,
        id: 'c1',
        name: 'Home',
        host: 'smhub.local',
        port: 1883,
        protocol: MqttProtocol.tcp,
        username: username,
        keepAliveSeconds: 60,
        autoConnect: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  @override
  Future<Connection?> getById(String id) async => id == 'c1' ? conn : null;

  @override
  Future<String?> readPassword(String id) async => password;

  @override
  Future<void> setCredentials(String id, {required String username, required String password}) async {
    if (failSave) throw StateError('disk full');
    saved.add((username, password));
    conn = _home(username);
    this.password = password;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A hub's web pages: an SMLIGHT hub on port 80 when [smlight].
class _Prober implements HubProber {
  _Prober(this.smlight, this.hosts);
  final bool smlight;

  /// Every host probed.
  final Set<String> hosts;

  @override
  Future<HubKind?> probe(String host, int port) async {
    hosts.add(host);
    return smlight && port == 80 ? HubKind.smlight : null;
  }
}

/// The Home's broker connection: the address it reached ([ip]), and the
/// local-only reconnect ([localOk]; [failure] when it fails).
class _Hub extends FakeHub {
  String? ip = '192.168.1.64';
  var localOk = true;
  FailureKind? failure;
  int localCalls = 0;

  /// Runs on each successful local reconnect (a test's moment to cut in).
  void Function()? onLocal;

  @override
  String? get connectedIp => connected ? ip : null;

  @override
  FailureKind? get lastFailure => failure;

  @override
  Future<bool> reconnectLocal(Duration timeout) async {
    localCalls++;
    if (!localOk) return false;
    failure = null;
    reconnect();
    onLocal?.call();
    return true;
  }
}

Gate _gate(String ieee, String name, {GateInput input = GateInput.step, bool sensor = true}) => Gate(
      ieee: ieee,
      name: name,
      input: input,
      sensor: sensor ? const GateSensor(ieee: '0xd00r', property: 'contact', closedValue: true) : null,
    );

void main() {
  late SharedPreferences prefs;
  late _Hub hub;

  /// Remote control sold for the Home, and able to work for it (the gate
  /// row's first rule); no connection to the hub to be had, when set.
  late bool sold;
  late bool fits;
  late Object? managerError;
  late _Verifier verifier;
  late bool? brokerOpen;

  /// The broker check's answers in turn, then [brokerOpen]; and the
  /// address each check was given.
  late List<bool?> checks;
  late List<String?> checkPins;

  /// The login probe's answer, and its calls (user, password, pinned address).
  late BrokerLogin loginAnswer;
  late List<(String, String, String?)> logins;
  late _Repo repo;
  late bool smlight;
  late Set<String> probed;

  /// Zigbee2MQTT on the hub: its user ([z2mUser]), online, how it answers
  /// the options, whether it keeps the login and comes back after the
  /// restart; the options it was sent.
  String? z2mUser;
  late bool z2mOnline;
  late bool z2mInfo;
  late String z2mAnswer;
  late bool z2mKeeps;
  late bool z2mBack;
  late List<Map<String, Object?>> z2mOptions;
  late int z2mRestarts;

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
    hub = _Hub();
    sold = true;
    fits = true;
    managerError = null;
    verifier = _Verifier();
    brokerOpen = false;
    checks = [];
    checkPins = [];
    loginAnswer = BrokerLogin.ok;
    logins = [];
    repo = _Repo();
    smlight = true;
    probed = {};
    z2mUser = null;
    z2mOnline = true;
    z2mInfo = true;
    z2mAnswer = 'ok';
    z2mKeeps = true;
    z2mBack = true;
    z2mOptions = [];
    z2mRestarts = 0;
    sets = [];
    sealWith = _key;
    autoClose = [];
    sealedAt = null;
    engineUp = true;
    hub.onPublish = (topic, body) {
      if (topic == 'zigbee2mqtt/bridge/request/options') {
        z2mOptions.add(body);
        hub.send('zigbee2mqtt/bridge/response/options', {'status': z2mAnswer, 'transaction': body['transaction']});
        if (z2mAnswer == 'ok' && z2mKeeps) {
          z2mUser = ((body['options'] as Map)['mqtt'] as Map)['user'] as String?;
        }
        return;
      }
      if (topic == 'zigbee2mqtt/bridge/request/restart') {
        z2mRestarts++;
        hub.send('zigbee2mqtt/bridge/state', {'state': 'offline'}, retain: true);
        if (!z2mBack) return;
        hub.send('zigbee2mqtt/bridge/state', {'state': 'online'}, retain: true);
        hub.send('zigbee2mqtt/bridge/info', _z2mInfo(z2mUser), retain: true);
        return;
      }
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
          mqttManagerProvider.overrideWith((ref, _) async => managerError == null ? hub : throw managerError!),
          peopleClientProvider.overrideWithValue(verifier),
          remoteSoldProvider.overrideWith((ref) => sold),
          remoteFitsProvider.overrideWith((ref, _) => fits),
          peopleBrokerCheckProvider.overrideWithValue((_, {pinnedIp}) async {
            checkPins.add(pinnedIp);
            return checks.isEmpty ? brokerOpen : checks.removeAt(0);
          }),
          peopleBrokerLoginProvider.overrideWithValue((_, user, pass, {pinnedIp}) async {
            logins.add((user, pass, pinnedIp));
            return loginAnswer;
          }),
          connectionRepoProvider.overrideWithValue(repo),
          hubProberProvider.overrideWithValue(_Prober(smlight, probed)),
          peopleBrokerWaitsProvider.overrideWithValue(const PeopleBrokerWaits(
            local: Duration(seconds: 1),
            again: Duration(seconds: 1),
            bridge: Duration(seconds: 1),
            restart: Duration(seconds: 2),
          )),
          connectionsStreamProvider.overrideWith((ref) => Stream.value(const <Connection>[])),
          baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          homeGatesProvider.overrideWith((ref, _) => const Stream<HomeGatesView>.empty()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  /// Zigbee2MQTT's retained state and info, as it runs on the hub.
  void z2mRunning() {
    hub.send('zigbee2mqtt/bridge/state', {'state': z2mOnline ? 'online' : 'offline'}, retain: true);
    if (z2mInfo) hub.send('zigbee2mqtt/bridge/info', _z2mInfo(z2mUser), retain: true);
  }

  Future<void> open(WidgetTester tester, {bool brokerOnly = false}) async {
    addTearDown(hub.dispose);
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<bool>(builder: (_) => PeopleOnScreen(connectionId: 'c1', brokerOnly: brokerOnly)),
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

  group('the broker-login guide', () {
    const noAnswer = "Your broker didn't answer. Try again at home.";
    const loginFailed = "That login didn't work.";
    final user = find.byKey(const Key('people-broker-user'));
    final pass = find.byKey(const Key('people-broker-pass'));
    final saveButton = find.byKey(const Key('people-broker-save'));
    final screen2 = find.byKey(const Key('people-broker-anon'));
    final checkAgain = find.byKey(const Key('people-broker-check-again'));

    /// Screen 1's fields, then Save.
    Future<void> save(WidgetTester tester, {String name = 'zigdash', String password = 'pw'}) async {
      await tester.enterText(user, name);
      await tester.enterText(pass, password);
      await tester.pump();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
    }

    /// Exactly one button on screen, no separate retry, and [line] (none:
    /// no line) under it.
    void oneButton(WidgetTester tester, [String? line]) {
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byKey(const Key('people-retry')), findsNothing);
      if (line == null) {
        expect(find.byKey(const Key('people-error')), findsNothing);
      } else {
        expect(find.text(line), findsOneWidget);
        // Under the button.
        expect(tester.getTopLeft(find.text(line)).dy, greaterThan(tester.getTopLeft(find.byType(FilledButton)).dy));
      }
    }

    /// Screen 1, with [line] under Save.
    void onScreen1(WidgetTester tester, [String? line]) {
      expect(find.byKey(const Key('people-broker-open')), findsOneWidget);
      expect(saveButton, findsOneWidget);
      oneButton(tester, line);
    }

    bool saveEnabled(WidgetTester tester) => tester.widget<FilledButton>(saveButton).onPressed != null;

    testWidgets('a broker that lets anyone in: screen 1, with the SMLIGHT line on an SMLIGHT hub', (tester) async {
      brokerOpen = true;
      await open(tester);
      onScreen1(tester);
      expect(find.text('Your hub lets anyone in. Add a user and password on your hub, then type them here.'), findsOneWidget);
      expect(find.text('SMLIGHT: Settings › MQTT › MQTT User Settings, then Save'), findsOneWidget);
      // Asked at the address the broker connection reached, not the name.
      expect(probed, {'192.168.1.64'});
      // Home Assistant's broker already refuses anonymous logins: no line for it.
      expect(find.textContaining('Mosquitto'), findsNothing);
      expect(verifier.calls, isEmpty);
      expect(sets, isEmpty);
      expect(checkPins, ['192.168.1.64']);
      // Kept, so the gate page warns without checking again.
      expect(prefs.getString('people.brokerCheck.c1'), endsWith(':1'));
    });

    testWidgets('another hub: no hub line', (tester) async {
      brokerOpen = true;
      smlight = false;
      await open(tester);
      onScreen1(tester);
      expect(find.byKey(const Key('people-broker-smlight')), findsNothing);
    });

    testWidgets('Save is disabled while a field is empty', (tester) async {
      brokerOpen = true;
      await open(tester);
      expect(saveEnabled(tester), isFalse);
      await tester.enterText(user, 'zigdash');
      await tester.pump();
      expect(saveEnabled(tester), isFalse);
      await tester.enterText(user, '   ');
      await tester.enterText(pass, 'pw');
      await tester.pump();
      expect(saveEnabled(tester), isFalse, reason: 'a username of spaces');
      await tester.enterText(user, ' zigdash ');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);
      await tester.enterText(pass, '');
      await tester.pump();
      expect(saveEnabled(tester), isFalse);
    });

    testWidgets('Save proves and keeps the login, reconnects locally, gives it to Zigbee2MQTT; then Check again',
        (tester) async {
      brokerOpen = true;
      z2mRunning();
      await open(tester);
      await save(tester, name: ' zigdash ', password: ' p{value} ');
      // The trimmed username; the password as typed.
      expect(logins, [('zigdash', ' p{value} ', '192.168.1.64')]);
      expect(repo.saved, [('zigdash', ' p{value} ')]);
      expect(hub.localCalls, 1);
      expect(z2mOptions.single['options'], {
        'mqtt': {'user': 'zigdash', 'password': ' p{value} '},
      });
      expect(z2mOptions.single['transaction'], isA<String>());
      expect(z2mRestarts, 1);

      // Anonymous still on: screen 2.
      expect(screen2, findsOneWidget);
      expect(find.text('Now turn off Allow Anonymous on your hub.'), findsOneWidget);
      expect(find.text('SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker'), findsOneWidget);
      oneButton(tester);

      brokerOpen = false;
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      expect(hub.localCalls, 2);
      expect(find.byKey(const Key('people-notice')), findsOneWidget);
      // The kept answer is false: the gate page won't warn from the old one.
      expect(prefs.getString('people.brokerCheck.c1'), endsWith(':0'));
      await prefs.setBool(peopleOnKey('c1'), true);
      brokerOpen = true; // a new check would say open: the kept answer is used
      final c = ProviderScope.containerOf(tester.element(find.byType(PeopleOnScreen)));
      expect(await c.read(peopleBrokerOpenProvider('c1').future), isFalse);
    });

    testWidgets('Zigbee2MQTT logged in as another user, online: left alone', (tester) async {
      brokerOpen = true;
      z2mUser = 'homeassistant';
      z2mRunning();
      await open(tester);
      await save(tester);
      expect(z2mOptions, isEmpty);
      expect(z2mRestarts, 0);
      expect(screen2, findsOneWidget);
    });

    testWidgets('Zigbee2MQTT with the same user: the login is written again', (tester) async {
      brokerOpen = true;
      z2mUser = 'zigdash';
      z2mRunning();
      await open(tester);
      await save(tester, password: 'new');
      expect(z2mOptions.single['options'], {
        'mqtt': {'user': 'zigdash', 'password': 'new'},
      });
      expect(z2mRestarts, 1);
      expect(screen2, findsOneWidget);
    });

    testWidgets('another user, but offline: not reached, nothing sent', (tester) async {
      brokerOpen = true;
      z2mUser = 'homeassistant';
      z2mOnline = false;
      z2mRunning();
      await open(tester);
      await save(tester);
      onScreen1(tester, "Couldn't reach Zigbee2MQTT.");
      expect(z2mOptions, isEmpty);
    });

    testWidgets('each failure is one line under Save, on screen 1; Save again is the retry', (tester) async {
      brokerOpen = true;
      z2mRunning();
      await open(tester);
      Future<void> fails(String line) async {
        await save(tester);
        onScreen1(tester, line);
        expect(screen2, findsNothing);
      }

      loginAnswer = BrokerLogin.notChecked;
      await fails("Your hub doesn't check passwords yet. Save the user on the hub first.");
      loginAnswer = BrokerLogin.refused;
      await fails(loginFailed);
      loginAnswer = BrokerLogin.noAnswer;
      await fails(noAnswer);
      expect(repo.saved, isEmpty, reason: 'nothing kept before the login is proven');
      expect(hub.localCalls, 0);

      loginAnswer = BrokerLogin.ok;
      hub.localOk = false;
      await fails(noAnswer);
      expect(repo.saved, hasLength(1), reason: 'proven: kept');
      hub.localOk = true;

      z2mOnline = false;
      z2mRunning();
      await fails("Couldn't reach Zigbee2MQTT.");
      z2mOnline = true;
      z2mInfo = false;
      hub.forget('zigbee2mqtt/bridge/info');
      z2mRunning();
      await fails("Couldn't reach Zigbee2MQTT.");
      z2mInfo = true;
      z2mRunning();

      z2mAnswer = 'error';
      await fails("Zigbee2MQTT didn't take the login.");
      expect(z2mRestarts, 0, reason: 'no restart before the options are ok');
      z2mAnswer = 'ok';

      z2mBack = false;
      await fails("Zigbee2MQTT didn't come back. In Zigbee2MQTT › Settings › MQTT, check the user.");
      z2mBack = true;

      z2mKeeps = false;
      z2mUser = null;
      z2mRunning();
      await fails("Zigbee2MQTT didn't keep the login. Set it in Zigbee2MQTT › Settings › MQTT.");
      z2mKeeps = true;

      await save(tester);
      expect(screen2, findsOneWidget);
      expect(verifier.calls, isEmpty);
    });

    testWidgets('a login that cannot be kept: said under Save, and Save works again', (tester) async {
      brokerOpen = true;
      z2mRunning();
      await open(tester);
      loginAnswer = BrokerLogin.ok;
      repo.failSave = true;
      await save(tester);
      onScreen1(tester, "Couldn't save the connection. Please try again.");
      expect(screen2, findsNothing);
      expect(saveEnabled(tester), isTrue, reason: 'not left busy');
      expect(hub.localCalls, 0, reason: 'no reconnect without the saved login');

      repo.failSave = false;
      await save(tester);
      expect(repo.saved, hasLength(1));
      expect(screen2, findsOneWidget);
    });

    testWidgets('screen 2 is skipped when anonymous is already off', (tester) async {
      checks = [true, false];
      z2mRunning();
      await open(tester);
      await save(tester);
      expect(screen2, findsNothing);
      expect(find.byKey(const Key('people-notice')), findsOneWidget);
      expect(prefs.getString('people.brokerCheck.c1'), endsWith(':0'));
    });

    testWidgets('screen 1 is skipped when the saved login passes', (tester) async {
      repo = _Repo(username: 'zigdash', password: 'pw');
      brokerOpen = true;
      z2mUser = 'zigdash';
      z2mRunning();
      await open(tester);
      expect(screen2, findsOneWidget);
      expect(saveButton, findsNothing);
      expect(logins.single, ('zigdash', 'pw', '192.168.1.64'));
      expect(hub.localCalls, 1);
    });

    testWidgets('a saved login that fails: screen 1, filled in', (tester) async {
      repo = _Repo(username: 'zigdash', password: 'old');
      brokerOpen = true;
      loginAnswer = BrokerLogin.refused;
      await open(tester);
      onScreen1(tester);
      expect(tester.widget<TextField>(user).controller!.text, 'zigdash');
      expect(tester.widget<TextField>(pass).controller!.text, 'old');
      expect(repo.saved, isEmpty);
    });

    testWidgets('a lost connectedIp: the pinned address is used', (tester) async {
      brokerOpen = true;
      z2mRunning();
      // The broker restarted: the live connection no longer says where it went.
      hub.onLocal = () => hub.ip = null;
      await open(tester);
      await save(tester);
      expect(logins.single.$3, '192.168.1.64');
      expect(screen2, findsOneWidget);
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      expect(checkPins, ['192.168.1.64', '192.168.1.64', '192.168.1.64']);
    });

    testWidgets('screen 2: no local connection stays; still open says so; a refused login goes back to screen 1',
        (tester) async {
      brokerOpen = true;
      z2mRunning();
      await open(tester);
      await save(tester);
      expect(screen2, findsOneWidget);

      hub.localOk = false;
      hub.failure = FailureKind.timedOut;
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      expect(screen2, findsOneWidget);
      oneButton(tester, noAnswer);

      hub.localOk = true;
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      expect(screen2, findsOneWidget);
      oneButton(tester, 'Still lets anyone in.');

      hub.localOk = false;
      hub.failure = FailureKind.loginRejected;
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      onScreen1(tester, loginFailed);
      expect(tester.widget<TextField>(user).controller!.text, 'zigdash');
      expect(tester.widget<TextField>(pass).controller!.text, 'pw');
    });

    testWidgets('brokerOnly: back to the gate page, with no sign-in or key call; the kept answer is false',
        (tester) async {
      // No Home login: the guide alone doesn't need it.
      FlutterSecureStorage.setMockInitialValues({});
      await prefs.setBool(peopleOnKey('c1'), true);
      checks = [true, true];
      z2mRunning();
      await open(tester, brokerOnly: true);
      onScreen1(tester);
      await save(tester);
      expect(screen2, findsOneWidget);
      brokerOpen = false;
      await tester.tap(checkAgain);
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(verifier.calls, isEmpty);
      expect(sets, isEmpty);
      expect(prefs.getString('people.brokerCheck.c1'), endsWith(':0'));
      brokerOpen = true; // a new check would say open: the kept answer is used
      final c = ProviderScope.containerOf(tester.element(find.text('open')));
      expect(await c.read(peopleBrokerOpenProvider('c1').future), isFalse);
    });

    testWidgets('brokerOnly, the broker closed already: straight back', (tester) async {
      await open(tester, brokerOnly: true);
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect(verifier.calls, isEmpty);
      expect(prefs.getString('people.brokerCheck.c1'), endsWith(':0'));
    });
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
    expect(verifier.noticeLangs, ['en'], reason: 'the app\'s language');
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
      'start a..b@x.com 1 en ${_login.homeId}',
      'start Noa@Gmail.com 1 en ${_login.homeId}',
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

  group('the code step (people-polish.md, change 3)', () {
    Future<void> toCode(WidgetTester tester, {String email = 'noa@gmail.com'}) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-email')), email);
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
    }

    TextButton again(WidgetTester tester) => tester.widget<TextButton>(find.byKey(const Key('people-code-again')));
    String code(WidgetTester tester) => tester.widget<TextField>(find.byKey(const Key('people-code'))).controller!.text;
    List<String> starts() => verifier.calls.where((c) => c.startsWith('start')).toList();

    testWidgets('Send a new code: the same address and Home login, off for 30 s from each send, the code cleared', (tester) async {
      await toCode(tester);
      expect(again(tester).onPressed, isNull, reason: 'the code that opened the step was just sent');
      await tester.enterText(find.byKey(const Key('people-code')), '12');
      await tester.pump(peopleCodeAgainAfter - const Duration(seconds: 1));
      expect(again(tester).onPressed, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(again(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('people-code-again')));
      await tester.pumpAndSettle();
      expect(starts(), hasLength(2));
      expect(starts().last, starts().first, reason: 'the same address, notice and Home login');
      expect(code(tester), isEmpty);
      expect(again(tester).onPressed, isNull, reason: 'off again after the new code');
      await tester.pump(peopleCodeAgainAfter);
      expect(again(tester).onPressed, isNotNull);
      await tester.enterText(find.byKey(const Key('people-code')), '123456');
      await tester.tap(find.byKey(const Key('people-sign-in')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('verify 123456'));
    });

    testWidgets('a new code refused: said, and the code typed stays', (tester) async {
      await toCode(tester);
      await tester.enterText(find.byKey(const Key('people-code')), '12');
      await tester.pump(peopleCodeAgainAfter);
      verifier.start = PeopleStart.tooMany;
      await tester.tap(find.byKey(const Key('people-code-again')));
      await tester.pumpAndSettle();
      expect(find.text('Too many codes. Try again later.'), findsOneWidget);
      expect(code(tester), '12');
    });

    testWidgets('back: the address again, kept, to change it; the new address gets the code', (tester) async {
      await toCode(tester, email: 'noa@gmial.com');
      await tester.enterText(find.byKey(const Key('people-code')), '12');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-code')), findsNothing);
      expect(find.text('noa@gmial.com'), findsOneWidget);
      expect(find.text('open'), findsNothing, reason: 'still on the sign-in');
      await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
      expect(starts().last, startsWith('start noa@gmail.com '));
      expect(code(tester), isEmpty);
      expect(again(tester).onPressed, isNull, reason: 'a code was just sent');
    });

    testWidgets('back while the code is checked: nothing', (tester) async {
      await toCode(tester);
      verifier.verifyHold = Completer<void>();
      await tester.enterText(find.byKey(const Key('people-code')), '000000');
      await tester.tap(find.byKey(const Key('people-sign-in')));
      await tester.pump();
      await tester.pageBack();
      await tester.pump();
      expect(find.byKey(const Key('people-code')), findsOneWidget);
      verifier.verifyHold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Wrong code.'), findsOneWidget);
      expect(find.byKey(const Key('people-code')), findsOneWidget);
    });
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

  group('at "That\'s everyone", with somewhere to go (People easy to find)', () {
    const owner = PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: '+97250****123');

    Future<void> push(WidgetTester tester, Widget page) async {
      addTearDown(hub.dispose);
      await tester.pumpWidget(app(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => page)),
            child: const Text('open'),
          ),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    /// Signed in already: on to the keys, "no" to auto-close, then the last step.
    Future<void> toEveryone(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('people-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-auto-close-no')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-everyone')), findsOneWidget);
    }

    testWidgets('the Home this phone now owns is handed over, from the refreshed list', (tester) async {
      verifier.signedIn = owner;
      verifier.homesList = [PeopleHome(home: _login.homeId, role: 'owner', name: 'Beach house')];
      PeopleHome? done;
      await push(tester, PeopleOnScreen(connectionId: 'c1', onDone: (h) => done = h));
      await toEveryone(tester);
      await tester.tap(find.byKey(const Key('people-everyone-yes')));
      await tester.pumpAndSettle();
      expect(done?.home, _login.homeId);
      expect(done?.name, 'Beach house');
      expect(find.byType(PeopleOnScreen), findsOneWidget, reason: 'the caller shows People; nothing popped');
    });

    testWidgets('no Home owned found (pending, or none): back, as before', (tester) async {
      verifier.signedIn = owner;
      verifier.homesList = [PeopleHome(home: _login.homeId, role: 'owner', pending: true)];
      PeopleHome? done;
      await push(tester, PeopleOnScreen(connectionId: 'c1', onDone: (h) => done = h));
      await toEveryone(tester);
      await tester.tap(find.byKey(const Key('people-everyone-yes')));
      await tester.pumpAndSettle();
      expect(done, isNull);
      expect(find.byType(PeopleOnScreen), findsNothing);
    });

    testWidgets('the People list is kept right once the keys are in: a Back before the last step leaves it so', (tester) async {
      verifier.signedIn = owner;
      verifier.homesList = [PeopleHome(home: _login.homeId, role: 'owner')];
      await push(tester, const PeopleOnScreen(connectionId: 'c1'));
      await tester.tap(find.byKey(const Key('people-continue')));
      await tester.pumpAndSettle();
      expect(find.text('Does Front gate close by itself?'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(PeopleOnScreen)));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(c.read(peopleHomesProvider).map((h) => (h.home, h.role)), [(_login.homeId, 'owner')]);
    });

    testWidgets('PeopleFlow: the steps, then People in their place; Back leaves both', (tester) async {
      verifier.signedIn = owner;
      verifier.homesList = [PeopleHome(home: _login.homeId, role: 'owner', name: 'Beach house')];
      await push(tester, const PeopleFlow(connectionId: 'c1'));
      expect(find.byType(PeopleOnScreen), findsOneWidget);
      await toEveryone(tester);
      await tester.tap(find.byKey(const Key('people-everyone-yes')));
      await tester.pumpAndSettle();
      expect(find.byType(PeopleOnScreen), findsNothing);
      final people = tester.widget<PeopleScreen>(find.byType(PeopleScreen));
      expect((people.home, people.connectionId, people.name), (_login.homeId, 'c1', 'Beach house'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(PeopleScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });
  });

  testWidgets('signed in as someone else: "not you?" signs in again before any claim', (tester) async {
    verifier.signedIn = const PeopleSession(phone: '99887766aabbccdd', person: 'p9', contact: '+97252****999');
    await open(tester);
    expect(find.text('Signed in as \u2066+97252****999\u2069'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-not-you')));
    await tester.pumpAndSettle();
    expect(verifier.calls, ['dropPush', 'endSession', 'forget', 'notice'], reason: 'a full sign-out');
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
    expect(verifier.calls, ['dropPush', 'endSession', 'forget', 'notice']);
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

  // docs/design/people-prepared-hubs.md: the server's 409 people_not_offered.
  group('a home People isn\'t offered for: one line, and only Back', () {
    const line = 'People is set up by an installer for now.';

    /// The dead end: the line, nothing to type or tap, nothing at the hub.
    Future<void> deadEnd(WidgetTester tester) async {
      expect(find.byKey(const Key('people-not-offered')), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byKey(const Key('people-error')), findsNothing);
      expect(find.byKey(const Key('people-retry')), findsNothing);
      expect(find.byKey(const Key('people-busy')), findsNothing);
      expect(find.text('This home already has an owner.'), findsNothing);
      expect(sets, isEmpty);
      expect(verifier.calls.where((c) => c.startsWith('engine')), isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(find.byType(PeopleOnScreen), findsNothing);
    }

    testWidgets('refused at the owner claim', (tester) async {
      verifier.owner = PeopleCall.notOffered;
      await open(tester);
      await signIn(tester);
      expect(verifier.calls.where((c) => c.startsWith('service')), isEmpty);
      await deadEnd(tester);
    });

    testWidgets('refused at the service key', (tester) async {
      verifier.service = PeopleCall.notOffered;
      await open(tester);
      await signIn(tester);
      await deadEnd(tester);
    });

    testWidgets('refused before a code is sent', (tester) async {
      verifier.start = PeopleStart.notOffered;
      await open(tester);
      await tester.tap(find.byKey(const Key('people-agree')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-email')), 'noa@gmail.com');
      await tester.tap(find.byKey(const Key('people-send-code')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-code')), findsNothing);
      expect(verifier.calls.where((c) => c.startsWith('verify') || c.startsWith('owner')), isEmpty);
      await deadEnd(tester);
    });

    testWidgets('signed in already, refused at Continue', (tester) async {
      verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: 'n***@g***.com');
      verifier.owner = PeopleCall.notOffered;
      await open(tester);
      await tester.tap(find.byKey(const Key('people-continue')));
      await tester.pumpAndSettle();
      await deadEnd(tester);
    });

    testWidgets('a kept status that said People is offered is corrected, its date left, and shown at once', (tester) async {
      final fetched = DateTime.now().subtract(const Duration(minutes: 5));
      final store = RemoteHomeStore(const FlutterSecureStorage());
      await store.writeFounder('c1', FounderStatus(kind: 'plus', expiresAt: DateTime(2027, 6), people: true, fetchedAt: fetched));
      verifier.owner = PeopleCall.notOffered;
      await open(tester);
      // The gate page under the steps shows its row by this.
      final c = ProviderScope.containerOf(tester.element(find.byType(PeopleOnScreen)));
      final offered = c.listen(peopleOfferedProvider('c1'), (_, _) {});
      addTearDown(offered.close);
      await tester.pumpAndSettle();
      expect(offered.read(), isTrue);
      await signIn(tester);
      expect(find.text(line), findsOneWidget);
      final kept = (await store.readFounder('c1'))!;
      expect([kept.people, kept.plus, kept.expiresAt], [false, true, DateTime(2027, 6)]);
      expect(kept.fetchedAt.millisecondsSinceEpoch, fetched.millisecondsSinceEpoch);
      expect(offered.read(), isFalse);
    });

    testWidgets('the screen left while the claim is on its way: the refusal still corrects the kept status', (tester) async {
      final store = RemoteHomeStore(const FlutterSecureStorage());
      await store.writeFounder('c1', FounderStatus(people: true, fetchedAt: DateTime.now().subtract(const Duration(minutes: 5))));
      verifier.signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: 'n***@g***.com');
      verifier.owner = PeopleCall.notOffered;
      verifier.ownerHold = Completer<void>();
      await open(tester);
      final c = ProviderScope.containerOf(tester.element(find.byType(PeopleOnScreen)));
      final offered = c.listen(peopleOfferedProvider('c1'), (_, _) {});
      addTearDown(offered.close);
      await tester.pump();
      await tester.pump();
      expect(offered.read(), isTrue);
      await tester.tap(find.byKey(const Key('people-continue')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(verifier.calls.last, 'owner ${_login.homeId}');
      // Back while the server is asked.
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PeopleOnScreen), findsNothing);
      expect((await store.readFounder('c1'))!.people, isTrue);
      verifier.ownerHold!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect((await store.readFounder('c1'))!.people, isFalse);
      expect(offered.read(), isFalse, reason: 'the gate page hears of it');
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('with no status kept, none is made up', (tester) async {
      verifier.service = PeopleCall.notOffered;
      await open(tester);
      await signIn(tester);
      expect(find.text(line), findsOneWidget);
      expect(await RemoteHomeStore(const FlutterSecureStorage()).readFounder('c1'), isNull);
      expect(await const FlutterSecureStorage().read(key: 'remote_founder::c1'), isNull);
    });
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
    expect(find.text('This phone was removed.'), findsOneWidget);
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
      expect(find.byKey(const Key('people-row')), findsNothing, reason: 'People off: nothing on Remote control');
    });

    testWidgets('away: through the relay, which seals it', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      await row(tester);
      expect(hub.published.single.$1, PeopleTopics.set);
      expect(hub.published.single.$2, {'off': true});
      expect(verifier.calls, ['drop ${_login.homeId}']);
      expect(prefs.getBool(peopleOnKey('c1')), isFalse);
    });

    testWidgets('away, People last heard on at home: off at once, and nothing kept says on', (tester) async {
      hub.endpoint = MqttEndpoint.relay;
      await prefs.setBool(peopleSeenKey('c1'), true);
      await row(tester);
      expect(hub.published.single.$2, {'off': true});
      expect(prefs.getBool(peopleOnKey('c1')), isFalse);
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
      expect(find.byKey(const Key('people-row')), findsNothing);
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

    group('who gets the switch: only a phone that can\'t stop People from People', () {
      const me = PeopleSession(phone: '00112233aabbccdd', person: 'p1');
      final owned = [PeopleHome(home: _login.homeId, role: 'owner', name: 'Beach house')];

      /// People on, as this phone turned it on; [kept]: the Homes this phone
      /// keeps; [gate]: the Home has a gate, so a gate page.
      Future<void> show(WidgetTester tester, {PeopleSession? session, List<PeopleHome> kept = const [], bool gate = true, bool fromPeople = false}) async {
        await prefs.setBool(peopleOnKey('c1'), true);
        if (kept.isNotEmpty) await prefs.setString('people_homes', jsonEncode([for (final h in kept) h.toJson()]));
        if (gate) {
          await prefs.setString(
            homeGatesKey('c1'),
            HomeGates({
              '0xaaa': GateEntry(ieee: '0xaaa', status: GateStatus.active, rev: 1, gate: const Gate(ieee: '0xaaa', name: 'Front')),
            }).encode(),
          );
        } else {
          await prefs.remove(homeGatesKey('c1'));
        }
        verifier.signedIn = session;
        addTearDown(hub.dispose);
        await tester.pumpWidget(app(Scaffold(body: PeopleRow(connectionId: 'c1', fromPeople: fromPeople))));
        await tester.pumpAndSettle();
      }

      final row = find.byKey(const Key('people-row'));

      testWidgets('the owner, signed in, with a gate page: nothing here, and nothing asked of the People server', (tester) async {
        await show(tester, session: me, kept: owned);
        expect(row, findsNothing);
        expect(find.byType(SwitchListTile), findsNothing);
        expect(verifier.calls, isEmpty);
      });

      testWidgets('the owner with no gate left: the switch, which turns People off', (tester) async {
        await show(tester, session: me, kept: owned, gate: false);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('Turn People off?'), findsOneWidget);
        await tester.tap(find.text('Turn off'));
        await tester.pumpAndSettle();
        expect(verifier.calls, ['drop ${_login.homeId}']);
        expect(row, findsNothing);
      });

      testWidgets('remote control not sold here (Play can\'t sell Pro), so no gate row: the switch', (tester) async {
        sold = false;
        await show(tester, session: me, kept: owned);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('a Home remote control can\'t work for, so no gate row: the switch', (tester) async {
        fits = false;
        await show(tester, session: me, kept: owned);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('reached from People, which comes here only when it can\'t open People: the switch, gate page or not', (tester) async {
        await show(tester, session: me, kept: owned, fromPeople: true);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('no connection to the hub to be had: said, and the switch still there to try again', (tester) async {
        managerError = StateError('no manager');
        await show(tester, session: me, kept: owned, gate: false);
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Turn off'));
        await tester.pumpAndSettle();
        expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
        final s = tester.widget<SwitchListTile>(row);
        expect((s.value, s.onChanged != null), (true, true));
      });

      testWidgets('signed out: the switch', (tester) async {
        await show(tester, kept: owned);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('a sign-in that can\'t be read: the switch', (tester) async {
        verifier.sessionError = StateError('keystore');
        await show(tester, session: me, kept: owned);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('another person\'s Home: the switch', (tester) async {
        await show(tester, session: me, kept: [PeopleHome(home: _login.homeId)]);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('an owner still waiting for approval: the switch', (tester) async {
        await show(tester, session: me, kept: [PeopleHome(home: _login.homeId, role: 'owner', pending: true)]);
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
      });

      testWidgets('the sign-in not read yet: nothing, until it is', (tester) async {
        verifier.sessionHold = Completer<void>();
        await show(tester, kept: [PeopleHome(home: _login.homeId)]);
        expect(row, findsNothing);
        verifier.sessionHold!.complete();
        await tester.pumpAndSettle();
        expect(row, findsOneWidget);
      });

      testWidgets('a family phone away that saw People on at home: the switch, off through the relay', (tester) async {
        hub.endpoint = MqttEndpoint.relay;
        await prefs.setBool(peopleSeenKey('c1'), true);
        await prefs.setString('people_homes', jsonEncode([PeopleHome(home: _login.homeId).toJson()]));
        verifier.signedIn = me;
        addTearDown(hub.dispose);
        await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(row).value, isTrue);
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Turn off'));
        await tester.pumpAndSettle();
        expect(hub.published.single.$1, PeopleTopics.set);
        expect(hub.published.single.$2, {'off': true});
        expect(prefs.getBool(peopleSeenKey('c1')), isNull);
        expect(row, findsNothing);
      });
    });

    testWidgets('People off: nothing here, since turning on starts from the gate\'s page', (tester) async {
      addTearDown(hub.dispose);
      await tester.pumpWidget(app(const Scaffold(body: PeopleRow(connectionId: 'c1'))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-row')), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byKey(const Key('people-drop-later')), findsNothing);
    });
  });
}
