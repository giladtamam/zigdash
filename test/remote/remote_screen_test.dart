import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart' show homeGatesProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/founder_ui.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_phones.dart';
import 'package:zigdash/remote/remote_screen.dart';
import 'package:zigdash/remote/remote_setup.dart';
import 'package:zigdash/remote/z2m_seen.dart';

import '../features/pro/plus_words.dart';

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

Connection _home({
  ConnectionTransport transport = ConnectionTransport.mqtt,
  String? remoteHost,
}) => Connection(
  transport: transport,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.10',
  port: 1883,
  remoteHost: remoteHost,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// A page door that is there; nothing is sent through it here.
class _Door implements PageDoorLink {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The home's connection as "Turn off" asks it: through a page or not.
class _DoorMgr implements MqttManager {
  _DoorMgr(this.pageDoor);

  @override
  final PageDoorLink? pageDoor;

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = DateTime(2026, 11, 16, 12);
final _end = DateTime(2027, 2, 14, 12);

FounderStatus _pass({DateTime? ends, bool ended = false, bool deleted = false, String? kind = 'founder'}) =>
    FounderStatus(kind: kind, expiresAt: ends ?? _end, ended: ended, deleted: deleted, fetchedAt: _now);

/// The relay, as the page uses it: answers set by the test, calls recorded.
class _Relay extends RemoteSetup {
  _Relay() : super(RemoteHomeStore(const FlutterSecureStorage()), (_) => throw UnimplementedError());

  final calls = <String>[];
  RemoteHome? login;
  FounderStatus? founder;
  FounderRedeemResult redeemAnswer = FounderRedeemResult.ready;
  FounderUpgradeResult upgradeAnswer = FounderUpgradeResult.done;

  /// What the relay says to each setup in turn; the last one stays.
  List<RemoteSetupResult> setUpAnswers = [RemoteSetupResult.ready];

  /// The phone's store failing, when set.
  bool setUpThrows = false;

  /// The relay taking its time, when set: it answers once this completes.
  Completer<void>? setUpGate;

  @override
  Future<RemoteSetupResult> setUp(String connectionId, {bool startOver = false}) async {
    calls.add('setUp startOver=$startOver');
    if (setUpThrows) throw StateError('keystore');
    await setUpGate?.future;
    final r = setUpAnswers.length > 1 ? setUpAnswers.removeAt(0) : setUpAnswers.first;
    // Not reached: the relay and this phone have it all the same.
    if (r == RemoteSetupResult.ready || r == RemoteSetupResult.hubNotReached) login = _login;
    return r;
  }

  @override
  Future<(FounderRedeemResult, DateTime?)> redeem(String connectionId, String code) async {
    calls.add('redeem $code');
    if (setUpThrows) throw StateError('keystore');
    await setUpGate?.future;
    if (redeemAnswer != FounderRedeemResult.ready && redeemAnswer != FounderRedeemResult.hubNotReached) {
      return (redeemAnswer, null);
    }
    login = _login;
    founder = _pass();
    return (redeemAnswer, _end);
  }

  @override
  Future<FounderUpgradeResult> upgrade(String connectionId) async {
    calls.add('upgrade');
    if (upgradeAnswer == FounderUpgradeResult.done) founder = FounderStatus(fetchedAt: _now);
    return upgradeAnswer;
  }

  @override
  Future<bool> turnOff(String connectionId, {bool everywhere = true}) async {
    calls.add('turnOff everywhere=$everywhere');
    login = null;
    founder = null;
    return hubTold;
  }

  /// Whether the hub took the off.
  bool hubTold = true;

  /// What "Reconnect hub" comes to.
  RemoteSetupResult reconnectAnswer = RemoteSetupResult.ready;

  @override
  Future<RemoteSetupResult> reconnectHub(String connectionId) async {
    calls.add('reconnectHub');
    return reconnectAnswer;
  }
}

/// The verifier's People routes, as remote off uses them.
class _People extends PeopleClient {
  _People() : super(const FlutterSecureStorage());
  final calls = <String>[];
  PeopleCall drop = PeopleCall.ok;

  /// The verifier never answering, when set.
  Completer<PeopleCall>? hang;

  /// The People sign-in this phone keeps, when set (else secure storage's).
  PeopleSession? signedIn;

  @override
  Future<PeopleSession?> session() async => signedIn ?? await super.session();

  @override
  Future<PeopleCall> dropService(RemoteHome login) async {
    calls.add('drop ${login.homeId}');
    return hang?.future ?? drop;
  }
}

/// This phone's Pro, changed by a test as a purchase would.
final _pro = StateProvider<ProStatus>((ref) => ProStatus.locked);

final _login = RemoteHome(
  homeId: 'a1b2',
  url: 'wss://relay.example/mqtt',
  username: 'phone-a1b2-ff',
  password: 'x',
  key: Uint8List(32),
);

Future<_Sink> _page(
  WidgetTester tester, {
  Connection? home,
  ProStatus pro = ProStatus.locked,
  bool sold = true,
  bool connected = true,
  bool atHome = true,
  MqttEndpoint endpoint = MqttEndpoint.local,
  HubEnginePhase phase = HubEnginePhase.running,
  RemoteHome? login,
  String? price = '€7.99',
  ProOffer? offer,
  Map<String, Object> prefs = const {},
  RemoteFrom from = RemoteFrom.door,
  FounderStatus? founder,
  bool founderOffered = false,
  _Relay? relay,
  EngineReport? report,
  Map<String, String> secure = const {},
  _People? people,
  PeopleHubState? peopleState,
  List<Override> extra = const [],
}) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  FlutterSecureStorage.setMockInitialValues({...secure});
  final sink = _Sink();
  relay?.login ??= login;
  relay?.founder ??= founder;
  final router = GoRouter(
    initialLocation: '/remote',
    routes: [
      GoRoute(
        path: '/remote',
        builder: (_, _) => RemoteScreen(connectionId: 'c1', from: from),
      ),
      GoRoute(
        path: '/connections/:id/automations',
        builder: (_, _) => const Text('automations tab'),
      ),
      GoRoute(
        path: '/connections/:id/edit',
        builder: (_, _) => const Text('connection form'),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(p),
        analyticsAvailableProvider.overrideWithValue(true),
        analyticsSinkProvider.overrideWithValue(sink),
        _pro.overrideWith((ref) => pro),
        proStatusProvider.overrideWith((ref) => ref.watch(_pro)),
        proPurchaseProvider.overrideWithValue(() async => null),
        proPriceProvider.overrideWith((ref) async => price),
        proOfferProvider.overrideWith((ref) async => offer),
        remoteSoldProvider.overrideWithValue(sold),
        atHomeProvider.overrideWith((ref, _) => connected && atHome),
        remoteHomeProvider.overrideWith((ref, _) async => relay == null ? login : relay.login),
        founderStatusProvider.overrideWith((ref, _) async => relay == null ? founder : relay.founder),
        founderRefreshProvider.overrideWithValue((_) async {}),
        founderCodeOfferedProvider.overrideWithValue(founderOffered),
        founderNowProvider.overrideWithValue(() => _now),
        if (relay != null) ...[
          remoteSetupProvider.overrideWithValue(relay),
          founderUpgraderProvider.overrideWith((ref) => FounderUpgrader(relay, p, delay: (_) => Duration.zero)),
        ],
        remotePhonesProvider.overrideWith((ref, _) async => const []),
        peopleStateProvider.overrideWith((ref, _) => peopleState == null ? const Stream.empty() : Stream.value(peopleState)),
        peopleClientProvider.overrideWithValue(people ?? _People()),
        connectionByIdProvider.overrideWith(
          (ref, _) async => home ?? _home(),
        ),
        connectionStatusProvider.overrideWith(
          (ref, _) => Stream.value(
            connected ? MqttStatus.connected : MqttStatus.disconnected,
          ),
        ),
        connectionEndpointProvider.overrideWith(
          (ref, _) => Stream.value(connected ? endpoint : null),
        ),
        ...extra,
        engineViewProvider.overrideWith(
          (ref, _) => Stream.value(
            EngineView(
              phase: phase,
              hub: const HubInfo(version: '2.14.0', externalJsAllowed: true),
              report: report,
            ),
          ),
        ),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sink;
}

/// docs/design/ios-3.12.md §3: run with ZIGDASH_FLAVOR=appstore.
void _appStoreTests() {
  const apple = String.fromEnvironment('ZIGDASH_FLAVOR') == 'appstore';
  void namesNoOtherStore(WidgetTester tester) {
    final other = RegExp(r'Google|\bPlay\b|Android');
    var seen = 0;
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final text = t.data ?? t.textSpan?.toPlainText() ?? '';
      seen++;
      expect(other.hasMatch(text), isFalse, reason: text);
    }
    expect(seen, greaterThan(3));
  }

  group('the App Store build names no other store', () {
    testWidgets('the buy door, with the price', (tester) async {
      await _page(tester, pro: ProStatus.locked);
      expect(find.byKey(const Key('remote-see-pro')), findsOneWidget);
      expect(find.textContaining('€7.99'), findsWidgets);
      namesNoOtherStore(tester);
    });

    testWidgets('Pro owned, ready to turn on', (tester) async {
      await _page(tester, pro: ProStatus.unlocked);
      expect(find.byKey(const Key('remote-on')), findsOneWidget);
      namesNoOtherStore(tester);
    });

    testWidgets('already on for this home: Start over', (tester) async {
      await _page(
        tester,
        pro: ProStatus.unlocked,
        report: const EngineReport(
          version: '3.12.0',
          runningOn: 'hub',
          rulesLoaded: 0,
          rulesUnknown: [],
          stoppedSelf: false,
          at: null,
          remoteConnected: true,
        ),
      );
      expect(find.byKey(const Key('remote-already')), findsOneWidget);
      expect(find.byKey(const Key('remote-start-over')), findsOneWidget);
      namesNoOtherStore(tester);
    });

    testWidgets('where the device may not pay: no other store is named', (
      tester,
    ) async {
      await _page(tester, sold: false);
      expect(find.byKey(const Key('remote-play-only')), findsNothing);
      namesNoOtherStore(tester);
    });
  }, skip: !apple);
}

/// A Home on ZigDash Plus (docs/design/pro-subscription.md): the Play build.
void _plusTests() {
  List<Override> plus({ProKind kind = ProKind.none}) => [
        proPlusBuildProvider.overrideWithValue(true),
        proKindProvider.overrideWith((ref) => kind),
        plusOfferProvider.overrideWith((ref) async => null),
      ];
  const report = EngineReport(
      version: '3.7.1', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: [], stoppedSelf: false, at: null,
      remoteConnected: false, remoteError: 'refused');

  testWidgets('a plus Home that runs: remote is on, with no pass line and no "Use Pro"', (tester) async {
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus'), relay: _Relay(),
        extra: plus(kind: ProKind.plus));
    expect(find.text('Remote control is on'), findsOneWidget);
    expect(find.byKey(const Key('founder-pro-line')), findsNothing);
    expect(find.byKey(const Key('founder-use-pro')), findsNothing);
    expect(find.byKey(const Key('remote-pass-ended')), findsNothing);
    expect(find.byKey(const Key('remote-add-phone')), findsOneWidget);
  });

  testWidgets('its paid period passing on this phone\'s clock ends nothing: only the relay does', (tester) async {
    await _page(tester,
        login: _login, founder: _pass(kind: 'plus', ends: _now.subtract(const Duration(days: 40))), relay: _Relay(),
        extra: plus());
    expect(find.byKey(const Key('remote-pass-ended')), findsNothing);
    expect(find.text('Remote control is on'), findsOneWidget);
  });

  testWidgets('a plus Home in its last days shows no "ends soon"', (tester) async {
    await _page(tester,
        login: _login, founder: _pass(kind: 'plus', ends: _now.add(const Duration(days: 2))), relay: _Relay(),
        extra: plus());
    expect(find.byKey(const Key('founder-pro-line')), findsNothing);
    expect(find.byKey(const Key('founder-get-pro')), findsNothing);
  });

  testWidgets('ended: what is kept and until when, and one button, Get Plus', (tester) async {
    await _page(tester, login: _login, founder: _pass(kind: 'plus', ended: true), report: report, extra: plus());
    expect(find.text('Your plan ended. Everything is kept until May 15, 2027.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('plan-get-plus'))).onPressed, isNotNull);
    expect(find.descendant(of: find.byKey(const Key('plan-get-plus')), matching: find.text('Get Plus')), findsOneWidget);
    expect(find.byKey(const Key('founder-pro-line')), findsNothing);
    expect(find.textContaining("founder's pass"), findsNothing);
    expect(find.byKey(const Key('remote-reconnect-hub')), findsNothing);
    expect(find.byKey(const Key('remote-add-phone')), findsNothing);
    expect(find.text('Remote control is on'), findsNothing);
    expect(find.byKey(const Key('remote-off')), findsOneWidget);
  });

  testWidgets('ended, and the relay gave no end: no date is made up', (tester) async {
    await _page(tester,
        login: _login,
        founder: FounderStatus(kind: 'plus', ended: true, fetchedAt: _now),
        extra: plus());
    expect(find.text('Your plan ended. Everything is kept for now.'), findsOneWidget);
  });

  testWidgets('Get Plus, bought: the Home comes back, with nothing set up again', (tester) async {
    final relay = _Relay();
    await _page(tester, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay, extra: plus());
    await tester.tap(find.byKey(const Key('plan-get-plus')));
    await tester.pumpAndSettle();
    expect(find.text('ZigDash Plus'), findsWidgets);
    expect(find.text('ZigDash Pro'), findsNothing);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last));
    container.read(proKindProvider.notifier).state = ProKind.plus;
    container.read(_pro.notifier).state = ProStatus.unlocked;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(relay.calls, ['upgrade']);
    expect(find.text('This home is back on.'), findsOneWidget);
    expect(find.byKey(const Key('remote-pass-ended')), findsNothing);
  });

  testWidgets('Get Plus, then back without buying: nothing moves, and nothing is remembered', (tester) async {
    final relay = _Relay();
    await _page(tester, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay, extra: plus());
    await tester.tap(find.byKey(const Key('plan-get-plus')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(relay.calls, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(founderUpgradeKey('c1')), isNull);
  });

  testWidgets('with Plus already on this phone the tap is the yes: no screen, the Home moves', (tester) async {
    final relay = _Relay()..upgradeAnswer = FounderUpgradeResult.taken;
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay,
        extra: plus(kind: ProKind.plus));
    // Opening the page moves nothing by itself.
    expect(relay.calls, isEmpty);
    await tester.tap(find.byKey(const Key('plan-get-plus')));
    await tester.pumpAndSettle();
    expect(relay.calls, ['upgrade']);
    expect(find.text('Your Plus already runs another home.'), findsOneWidget);
    expect(find.byKey(const Key('remote-pass-ended')), findsOneWidget);
  });

  testWidgets('the relay refusing for any other reason: said, and the Home stays as it was', (tester) async {
    final relay = _Relay()..upgradeAnswer = FounderUpgradeResult.hasPlan;
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay,
        extra: plus(kind: ProKind.plus));
    await tester.tap(find.byKey(const Key('plan-get-plus')));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't bring this home back. Try again later."), findsOneWidget);
  });

  // Finding 1 of the Plus review: where Plus is sold, nothing sells Pro.
  group('the Play build without Plus says Plus, never Pro or "one payment"', () {
    testWidgets('the steps and the ways, before anything is bought', (tester) async {
      await _page(tester, extra: plus());
      expect(find.byKey(const Key('remote-steps')), findsOneWidget);
      expect(find.byKey(const Key('remote-way-own')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('remote-steps')), matching: find.text('ZigDash Plus')), findsOneWidget);
      expect(find.text('By the month or the year'), findsOneWidget);
      expect(find.textContaining('Part of Plus.'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('remote-see-pro')), matching: find.text('See Plus')), findsOneWidget);
      expectNoProWords(tester, atLeast: 8);
    });

    testWidgets('away from home', (tester) async {
      await _page(tester, connected: false, extra: plus());
      expect(find.byKey(const Key('remote-steps')), findsOneWidget);
      expectNoProWords(tester, atLeast: 6);
    });

    testWidgets('with the Engine missing', (tester) async {
      await _page(tester, phase: HubEnginePhase.notInstalled, extra: plus());
      expect(find.byKey(const Key('remote-steps')), findsOneWidget);
      expectNoProWords(tester, atLeast: 6);
    });

    testWidgets('a sale on the one-time Pro is never drawn there', (tester) async {
      await _page(tester,
          offer: ProOffer(
              price: '€4.79',
              priceMicros: 4790000,
              fullPriceMicros: 7990000,
              currency: 'EUR',
              percent: 40,
              ends: _now.add(const Duration(days: 400))),
          extra: plus());
      expect(find.text('By the month or the year'), findsOneWidget);
      expect(find.textContaining('€'), findsNothing);
      expectNoProWords(tester, atLeast: 8);
    });

    testWidgets('the setup refused for want of a purchase', (tester) async {
      final relay = _Relay()..setUpAnswers = [RemoteSetupResult.noPro];
      await _page(tester, pro: ProStatus.unlocked, relay: relay, extra: plus());
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(find.text('Remote control is part of Plus.'), findsOneWidget);
      expectNoProWords(tester, atLeast: 6);
    });

    testWidgets("a founder's pass in its last days: Plus keeps the Home", (tester) async {
      await _page(tester,
          login: _login, founder: _pass(ends: _now.add(const Duration(days: 3))), founderOffered: true, extra: plus());
      expect(find.textContaining('ZigDash Plus keeps remote control and Chat'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('founder-get-pro')), matching: find.text('Get Plus')), findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
    });

    testWidgets("a founder's pass that ended: Plus brings the Home back", (tester) async {
      await _page(tester,
          login: _login, founder: _pass(ends: _now.subtract(const Duration(days: 3)), ended: true), founderOffered: true,
          extra: plus());
      expect(find.textContaining('ZigDash Plus brings remote control and Chat back'), findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
    });

    testWidgets('Play names an owner a moment after the start: the ended line then says Pro, as its button does',
        (tester) async {
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, founder: _pass(ends: _now.subtract(const Duration(days: 3)), ended: true),
          founderOffered: true, relay: _Relay(), extra: plus());
      expect(find.textContaining('ZigDash Plus brings remote control and Chat back'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(RemoteScreen))).read(proKindProvider.notifier).state =
          ProKind.owner;
      await tester.pumpAndSettle();
      expect(find.textContaining('ZigDash Pro brings remote control and Chat back'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('founder-use-pro')), matching: find.text('Use Pro for this Home')),
          findsOneWidget);
    });

    testWidgets("a founder's pass that ended, with no date", (tester) async {
      await _page(tester,
          login: _login, founder: FounderStatus(kind: 'founder', ended: true, fetchedAt: _now), founderOffered: true,
          extra: plus());
      expect(find.text("Your founder's pass ended. ZigDash Plus brings remote control and Chat back, with nothing to set up again."),
          findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
    });

    testWidgets("a founder's Home that was removed: Set up with Plus", (tester) async {
      await _page(tester,
          login: _login, founder: _pass(ended: true, deleted: true), founderOffered: true, relay: _Relay(), extra: plus());
      expect(find.descendant(of: find.byKey(const Key('remote-set-up-with-pro')), matching: find.text('Set up with Plus')),
          findsOneWidget);
      expectNoProWords(tester, atLeast: 3);
    });

    testWidgets("with Plus on this phone, a founder's Home: Use Plus for this Home, and the question says Plus",
        (tester) async {
      final relay = _Relay();
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, founder: _pass(ends: _now.add(const Duration(days: 3))),
          founderOffered: true, relay: relay, extra: plus(kind: ProKind.plus));
      expect(find.descendant(of: find.byKey(const Key('founder-use-pro')), matching: find.text('Use Plus for this Home')),
          findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
      await tester.tap(find.byKey(const Key('founder-use-pro')));
      await tester.pumpAndSettle();
      expect(find.text('Use your Plus purchase for this Home?'), findsOneWidget);
      expect(find.textContaining('move to your Plus purchase'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('founder-use-pro-ok')), matching: find.text('Use Plus for this Home')),
          findsOneWidget);
      expectNoProWords(tester, atLeast: 6);
      await tester.tap(find.byKey(const Key('founder-use-pro-ok')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['upgrade']);
      expect(find.text('This home is back on.'), findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
    });

    testWidgets('the question alone, asked by the Play build without Plus', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: plus(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) =>
                TextButton(onPressed: () => confirmFounderUpgrade(context), child: const Text('ask')),
          ),
        ),
      ));
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Use your Plus purchase for this Home?'), findsOneWidget);
      expectNoProWords(tester, atLeast: 4);
    });

    testWidgets('an owner of Pro keeps reading Pro where it says what they own', (tester) async {
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, founder: _pass(ends: _now.add(const Duration(days: 3))),
          founderOffered: true, relay: _Relay(), extra: plus(kind: ProKind.owner));
      expect(find.textContaining('ZigDash Pro keeps remote control and Chat'), findsOneWidget);
      await tester.tap(find.byKey(const Key('founder-use-pro')));
      await tester.pumpAndSettle();
      expect(find.text('Use your Pro purchase for this Home?'), findsOneWidget);
    });

    // The mirror: a build that sells Pro (the App Store's, foss) is untouched.
    testWidgets('where Pro is sold, the steps and the ways say what they always said', (tester) async {
      await _page(tester, price: null);
      expectShown(tester, 'ZigDash Pro');
      expectShown(tester, 'One payment, no monthly fee');
      expectShown(tester, "Through ZigDash's encrypted relay. No VPN, nothing to open on your router. Part of Pro.");
      expectShown(tester, 'See Pro');
    });

    testWidgets("where Pro is sold, a founder's pass in its last days names Pro", (tester) async {
      await _page(tester,
          login: _login, founder: _pass(ends: _now.add(const Duration(days: 3))), founderOffered: true);
      expectShown(tester, 'ZigDash Pro keeps remote control and Chat, with nothing to set up again.');
      expectShown(tester, 'Get Pro');
    });

    testWidgets("where Pro is sold, a removed founder's Home says Set up with Pro", (tester) async {
      await _page(tester,
          login: _login, founder: _pass(ended: true, deleted: true), founderOffered: true, relay: _Relay());
      expectShown(tester, 'Set up with Pro');
    });

    testWidgets('where Pro is sold, an ended pass and the question name Pro', (tester) async {
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, founder: _pass(ends: _now.subtract(const Duration(days: 3)), ended: true),
          founderOffered: true, relay: _Relay());
      expectShown(tester, 'ZigDash Pro brings remote control and Chat back');
      await tester.tap(find.byKey(const Key('founder-use-pro')));
      await tester.pumpAndSettle();
      expectShown(tester, 'Use your Pro purchase for this Home?');
      expectShown(tester, 'A purchase covers one Home.');
      expectShown(tester, 'Use Pro for this Home');
    });
  });

  testWidgets("an owner of Pro is never asked to get Plus: the Home moves to the purchase they have", (tester) async {
    final relay = _Relay();
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay,
        extra: plus(kind: ProKind.owner));
    expect(find.text('Get Plus'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('plan-get-plus')), matching: find.text('Use Pro for this Home')),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-get-plus')));
    await tester.pumpAndSettle();
    expect(relay.calls, ['upgrade']);
    expect(find.text('This Home now runs on your Pro purchase.'), findsOneWidget);
  });

  testWidgets('a move that was asked for and lost is tried again on the next visit', (tester) async {
    final relay = _Relay();
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus', ended: true), relay: relay,
        prefs: {founderUpgradeKey('c1'): true},
        secure: {'remote_founder::c1': jsonEncode(_pass(kind: 'plus', ended: true).toJson())},
        extra: plus(kind: ProKind.plus));
    expect(relay.calls, ['upgrade']);
  });

  testWidgets('a plus Home that runs is never moved, even with a move remembered', (tester) async {
    final relay = _Relay();
    await _page(tester,
        pro: ProStatus.unlocked, login: _login, founder: _pass(kind: 'plus'), relay: relay,
        prefs: {founderUpgradeKey('c1'): true},
        secure: {'remote_founder::c1': jsonEncode(_pass(kind: 'plus').toJson())},
        extra: plus(kind: ProKind.plus));
    expect(relay.calls, isEmpty);
  });

  testWidgets('outside the Play build (a phone that joined the Home): the text, and nothing to buy', (tester) async {
    await _page(tester,
        login: _login,
        founder: _pass(kind: 'plus', ended: true),
        extra: [proPlusBuildProvider.overrideWithValue(false)]);
    expect(find.text('Your plan ended. Everything is kept until May 15, 2027.'), findsOneWidget);
    expect(find.byKey(const Key('plan-get-plus')), findsNothing);
    expect(find.byKey(const Key('founder-get-pro')), findsNothing);
  });
}

void main() {
  group('a Home on Plus', _plusTests);
  _appStoreTests();
  group('what the page shows', () {
    RemoteState of({
      bool fits = true,
      bool sold = true,
      bool on = false,
      bool pro = true,
      bool connected = true,
      bool atHome = true,
      RemoteEngineStep engine = RemoteEngineStep.installed,
      bool founder = false,
      bool passEnded = false,
      bool deleted = false,
      bool hubHasRemote = false,
      bool startOver = false,
    }) => remoteStateOf(
      hubHasRemote: hubHasRemote,
      startOver: startOver,
      fits: fits,
      sold: sold,
      on: on,
      pro: pro,
      connected: connected,
      atHome: atHome,
      engine: engine,
      founder: founder,
      passEnded: passEnded,
      deleted: deleted,
    );

    test("a founder's pass counts as Pro while it runs; ended and deleted Homes say so", () {
      expect(of(pro: false, founder: true), RemoteState.ready);
      expect(of(pro: false, founder: true, atHome: false), RemoteState.away);
      expect(of(on: true, pro: false, founder: true), RemoteState.on);
      expect(of(on: true, pro: false, passEnded: true), RemoteState.passEnded);
      // Pro bought elsewhere doesn't move the Home by itself.
      expect(of(on: true, passEnded: true), RemoteState.passEnded);
      expect(of(on: true, pro: false, passEnded: true, deleted: true), RemoteState.deleted);
      // Neither without a login here.
      expect(of(pro: false, passEnded: true, deleted: true), RemoteState.noPro);
      expect(of(fits: false, on: true, deleted: true), RemoteState.unfit);
      // Where Play billing isn't available, a founder's Home stays on.
      expect(of(on: true, sold: false, pro: false, founder: true), RemoteState.on);
    });

    test('one state for every case, decided before any tap', () {
      expect(of(), RemoteState.ready);
      expect(of(atHome: false), RemoteState.away);
      expect(of(engine: RemoteEngineStep.install), RemoteState.noEngine);
      expect(of(engine: RemoteEngineStep.tooOld), RemoteState.noEngine);
      expect(of(engine: RemoteEngineStep.checking), RemoteState.noEngine);
      expect(of(connected: false), RemoteState.proOffline);
      expect(of(pro: false), RemoteState.noPro);
      expect(of(pro: false, connected: false), RemoteState.noProOffline);
      expect(of(sold: false), RemoteState.notSold);
      expect(of(on: true, sold: false), RemoteState.on);
      // A home the relay can't serve is never offered remote control,
      // whatever else is true.
      expect(of(fits: false, on: true), RemoteState.unfit);
    });

    test('a hub that already has remote control, and no login here: asked before anything else', () {
      expect(of(hubHasRemote: true), RemoteState.already);
      // Before Pro and before where it is sold: adding a phone needs neither.
      expect(of(hubHasRemote: true, pro: false), RemoteState.already);
      expect(of(hubHasRemote: true, sold: false), RemoteState.already);
      // With a login here the page is on, whatever the hub says.
      expect(of(hubHasRemote: true, on: true), RemoteState.on);
      expect(of(hubHasRemote: true, fits: false), RemoteState.unfit);
      // Only a hub heard at home is believed.
      expect(of(hubHasRemote: true, atHome: false), RemoteState.away);
      // After "yes", the usual off page for this phone.
      expect(of(hubHasRemote: true, startOver: true), RemoteState.ready);
      expect(of(hubHasRemote: true, startOver: true, pro: false), RemoteState.noPro);
      expect(of(startOver: true), RemoteState.ready);
    });

    test('offline, the Engine step claims only what the phone kept', () {
      RemoteEngineStep step(bool connected, HubEnginePhase? phase, bool seen) =>
          remoteEngineStep(
            connected: connected,
            phase: phase,
            seenInstalled: seen,
          );
      expect(step(true, HubEnginePhase.running, false), RemoteEngineStep.installed);
      expect(step(true, HubEnginePhase.paused, false), RemoteEngineStep.installed);
      expect(step(true, HubEnginePhase.notInstalled, true), RemoteEngineStep.install);
      expect(step(true, HubEnginePhase.needsConsent, false), RemoteEngineStep.install);
      expect(step(true, HubEnginePhase.tooOld, false), RemoteEngineStep.tooOld);
      expect(step(true, HubEnginePhase.checking, true), RemoteEngineStep.checking);
      expect(step(true, null, false), RemoteEngineStep.checking);
      expect(step(false, HubEnginePhase.notInstalled, true), RemoteEngineStep.seenBefore);
      // "No" is also "too old" and "never looked": none of them is said.
      expect(step(false, HubEnginePhase.tooOld, false), RemoteEngineStep.unknown);
    });
  });

  testWidgets('no Pro: how the phone reaches home, both ways, the steps, '
      'then the price', (tester) async {
    final sink = await _page(tester);
    expect(
      find.text('At home, straight to your broker at 192.168.1.10:1883'),
      findsOneWidget,
    );
    expect(find.text('Zigbee2MQTT 2.14.0'), findsOneWidget);
    expect(find.text('Your own address'), findsOneWidget);
    expect(find.textContaining('Tailscale, a VPN or a forwarded port'), findsOneWidget);
    expect(find.text('ZigDash Engine on your hub (free)'), findsOneWidget);
    expect(find.text('One payment, no monthly fee'), findsOneWidget);
    // At home already: step 3 has nothing to add.
    expect(find.text("Turn it on when you're home"), findsNothing);
    expect(find.byKey(const Key('remote-on')), findsNothing);
    expect(find.text('See Pro · €7.99'), findsOneWidget);
    expect(sink.sent, ['remote {step: opened, pro: no, open: door/no_pro}']);

    await tester.tap(find.byKey(const Key('remote-see-pro')));
    await tester.pumpAndSettle();
    expect(find.text('ZigDash Pro'), findsWidgets);
    expect(sink.sent.sublist(1), [
      'remote {step: see_pro, pro: no, went: door}',
      'pro {step: screen_shown, from: remote_door, path: remote_door/screen_shown}',
    ]);
  });

  testWidgets('reached from People: opened and "See Pro" counted as people; Pro as remote control', (tester) async {
    final sink = await _page(tester, from: RemoteFrom.people);
    await tester.tap(find.byKey(const Key('remote-see-pro')));
    await tester.pumpAndSettle();
    expect(sink.sent, [
      'remote {step: opened, pro: no, open: people/no_pro}',
      'remote {step: see_pro, pro: no, went: people}',
      'pro {step: screen_shown, from: remote_settings, path: remote_settings/screen_shown}',
    ]);
  });

  testWidgets('"See Pro" is counted once per app start', (tester) async {
    final sink = await _page(tester, from: RemoteFrom.settings);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('remote-see-pro')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(
      sink.sent.where((e) => e.startsWith('remote')).toList(),
      [
        'remote {step: opened, pro: no, open: settings/no_pro}',
        'remote {step: see_pro, pro: no, went: settings}',
      ],
    );
    expect(
      sink.sent.where((e) => e.contains('remote_settings/screen_shown')),
      hasLength(2),
    );
  });

  testWidgets('away and cut off, no Pro: still a way on, and nothing '
      'claimed about the Engine', (tester) async {
    final sink = await _page(tester, connected: false);
    expect(find.text('Not connected to your home right now'), findsOneWidget);
    expect(find.text("Checked when you're home"), findsOneWidget);
    expect(find.textContaining('Install it under'), findsNothing);
    expect(find.text('See Pro · €7.99'), findsOneWidget);
    expect(find.text("Turn it on when you're home"), findsOneWidget);
    expect(sink.sent, [
      'remote {step: opened, pro: no, open: door/no_pro_offline}',
    ]);
  });

  testWidgets('cut off, and the Engine was there last time', (tester) async {
    await _page(
      tester,
      connected: false,
      prefs: {'engine.installed.c1': true},
    );
    expect(
      find.text('Installed when this phone last saw your hub'),
      findsOneWidget,
    );
  });

  testWidgets('a sale shows in step 2, in Play\'s own numbers', (tester) async {
    await _page(
      tester,
      price: '€4.79',
      offer: ProOffer(
        price: '€4.79',
        priceMicros: 4790000,
        fullPriceMicros: 7990000,
        currency: 'EUR',
        percent: 40,
        ends: DateTime.now().add(const Duration(days: 3)),
        offerId: 'november',
      ),
    );
    expect(find.textContaining('Sale: 40% off until'), findsOneWidget);
    expect(find.text('See Pro · €4.79'), findsOneWidget);
  });

  testWidgets('Pro, no Engine: step 1 leads to Automations', (tester) async {
    final sink = await _page(
      tester,
      pro: ProStatus.unlocked,
      phase: HubEnginePhase.notInstalled,
    );
    expect(find.text('Not installed yet. Install it under Automations.'), findsOneWidget);
    expect(find.byKey(const Key('remote-on')), findsNothing);
    expect(sink.sent, ['remote {step: opened, pro: yes, open: door/no_engine}']);
    await tester.tap(find.byKey(const Key('remote-engine')));
    await tester.pumpAndSettle();
    expect(find.text('automations tab'), findsOneWidget);
  });

  testWidgets('Pro, too old a Zigbee2MQTT: said, with nothing to install', (
    tester,
  ) async {
    await _page(tester, pro: ProStatus.unlocked, phase: HubEnginePhase.tooOld);
    expect(find.textContaining('too old for it'), findsOneWidget);
    expect(find.byKey(const Key('remote-engine')), findsNothing);
  });

  testWidgets('Pro, through the own remote address: "at home" is said '
      'before any tap', (tester) async {
    final sink = await _page(
      tester,
      pro: ProStatus.unlocked,
      atHome: false,
      endpoint: MqttEndpoint.remote,
      home: _home(remoteHost: 'home.example.net'),
    );
    expect(
      find.text('Away, through your own address home.example.net'),
      findsOneWidget,
    );
    expect(find.text('Free. Set to home.example.net.'), findsOneWidget);
    expect(find.byKey(const Key('remote-at-home-first')), findsOneWidget);
    expect(find.byKey(const Key('remote-on')), findsNothing);
    expect(sink.sent, ['remote {step: opened, pro: yes, open: door/away}']);
  });

  testWidgets('Pro, the hub has not answered yet: not counted as "no '
      'Engine"', (tester) async {
    final sink = await _page(
      tester,
      pro: ProStatus.unlocked,
      phase: HubEnginePhase.checking,
    );
    expect(find.text('Checking your hub…'), findsOneWidget);
    expect(sink.sent, isEmpty);
  });

  testWidgets('Pro, Engine, at home: turn it on', (tester) async {
    final sink = await _page(tester, pro: ProStatus.unlocked);
    expect(find.byKey(const Key('remote-on')), findsOneWidget);
    expect(find.byKey(const Key('remote-restore')), findsOneWidget);
    expect(find.byKey(const Key('remote-see-pro')), findsNothing);
    expect(sink.sent, ['remote {step: opened, pro: yes, open: door/ready}']);
  });

  testWidgets('on: the phones and the way off, no steps', (tester) async {
    final sink = await _page(tester, pro: ProStatus.unlocked, login: _login);
    expect(find.text('Remote control is on'), findsOneWidget);
    expect(find.byKey(const Key('remote-off')), findsOneWidget);
    expect(find.byKey(const Key('remote-steps')), findsNothing);
    expect(find.text('Your own address'), findsNothing);
    expect(sink.sent, ['remote {step: opened, pro: yes, open: door/on}']);
  });

  testWidgets('People: no row before remote control is on', (tester) async {
    await _page(tester, pro: ProStatus.unlocked);
    expect(find.byKey(const Key('people-row')), findsNothing);
  });

  testWidgets('People off: nothing here once remote control is on; turning on is on the gate\'s page', (tester) async {
    await _page(tester, pro: ProStatus.unlocked, login: _login);
    expect(find.byKey(const Key('people-row')), findsNothing);
    expect(find.text('People'), findsNothing);
  });

  testWidgets('remote off with People on: the verifier drops its keys first, the login still there', (tester) async {
    final relay = _Relay();
    final people = _People();
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people,
        prefs: {peopleOnKey('c1'): true, peopleSeenKey('c1'): true});
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pumpAndSettle();
    expect(people.calls, ['drop a1b2']);
    expect(relay.calls, ['turnOff everywhere=true']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(peopleOnKey('c1')), isNull);
    expect(prefs.getBool(peopleSeenKey('c1')), isNull);
  });

  testWidgets('remote off with People on, the server not reached: remote off goes on and keeps nothing', (tester) async {
    final relay = _Relay();
    final people = _People()..drop = PeopleCall.unreachable;
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people, prefs: {peopleOnKey('c1'): true});
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pumpAndSettle();
    expect(people.calls, ['drop a1b2']);
    // One try, then the relay login and the Home's login go as always.
    expect(relay.calls, ['turnOff everywhere=true']);
    expect(relay.login, isNull);
    expect(await people.dropWaiting('c1'), isFalse);
    expect(find.text("Couldn't reach the server; it will finish later"), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(peopleOnKey('c1')), isNull);
  });

  testWidgets('remote off with People on, the verifier never answering: given up after a few seconds', (tester) async {
    final relay = _Relay();
    final people = _People()..hang = Completer();
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people, prefs: {peopleOnKey('c1'): true});
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pump(const Duration(seconds: 3));
    expect(relay.calls, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(relay.calls, ['turnOff everywhere=true']);
    expect(relay.login, isNull);
    expect(await people.dropWaiting('c1'), isFalse);
  });

  testWidgets('remote off, a People off still waiting: tried once more, then forgotten with the login', (tester) async {
    final relay = _Relay();
    final people = _People()..drop = PeopleCall.unreachable;
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people,
        secure: {'people_drop::c1': jsonEncode(_login.toJson())});
    expect(await people.dropWaiting('c1'), isTrue);
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pumpAndSettle();
    expect(people.calls, ['drop a1b2']);
    expect(relay.calls, ['turnOff everywhere=true']);
    expect(await people.dropWaiting('c1'), isFalse);
  });

  testWidgets('remote off, People on here, a forged `on:false` on the broker: the keys are still dropped', (tester) async {
    final relay = _Relay();
    final people = _People();
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people,
        prefs: {peopleOnKey('c1'): true}, peopleState: const PeopleHubState(on: false));
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pumpAndSettle();
    expect(people.calls, ['drop a1b2']);
  });

  testWidgets('remote off with People off: the verifier is not asked', (tester) async {
    final relay = _Relay();
    final people = _People();
    await _page(tester, pro: ProStatus.unlocked, relay: relay, login: _login, people: people);
    await tester.tap(find.byKey(const Key('remote-off')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
    await tester.pumpAndSettle();
    expect(people.calls, isEmpty);
    expect(relay.calls, ['turnOff everywhere=true']);
  });

  testWidgets('People: on as this phone turned it on', (tester) async {
    await _page(tester, pro: ProStatus.unlocked, login: _login, prefs: {peopleOnKey('c1'): true});
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('people-row'))).value, isTrue);
  });

  group('People on: the switch only where the gate\'s page can\'t stop People', () {
    // The owner, signed in, keeps the Home with a gate; People on as this
    // phone turned it on. The gate's page offers People only where remote
    // control is sold for the Home (people_gate_row.dart, rule 1).
    final owner = <String, Object>{
      peopleOnKey('c1'): true,
      'people_homes': jsonEncode([const PeopleHome(home: 'a1b2', role: 'owner', name: 'Beach house').toJson()]),
      homeGatesKey('c1'): HomeGates({
        '0xaaa': GateEntry(ieee: '0xaaa', status: GateStatus.active, rev: 1, gate: const Gate(ieee: '0xaaa', name: 'Front')),
      }).encode(),
    };
    final gatesKept = <Override>[homeGatesProvider.overrideWith((ref, _) => const Stream.empty())];
    _People signedIn() => _People()..signedIn = const PeopleSession(phone: '00112233aabbccdd', person: 'p1');
    final row = find.byKey(const Key('people-row'));

    void switchOn(WidgetTester tester) {
      expect(find.text('Remote control is on'), findsOneWidget);
      final s = tester.widget<SwitchListTile>(row);
      expect(s.value, isTrue);
      expect(s.onChanged, isNotNull);
    }

    testWidgets('sold here: nothing, People is on the gate\'s page', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, login: _login, prefs: owner, people: signedIn(), extra: gatesKept);
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(row, findsNothing);
    });

    testWidgets('where Play can\'t sell Pro, remote control still on: no gate row, so the switch here', (tester) async {
      await _page(tester, sold: false, pro: ProStatus.unlocked, login: _login, prefs: owner, people: signedIn(), extra: gatesKept);
      switchOn(tester);
    });

    testWidgets('reached from People, which comes here only when it can\'t open People: the switch', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, login: _login, prefs: owner, people: signedIn(), extra: gatesKept, from: RemoteFrom.people);
      switchOn(tester);
    });
  });

  testWidgets('where Pro is not sold: said, with no price', (tester) async {
    await _page(tester, sold: false, pro: ProStatus.unlocked);
    expect(find.byKey(const Key('remote-play-only')), findsOneWidget);
    expect(find.byKey(const Key('remote-steps')), findsNothing);
    expect(find.byKey(const Key('remote-on')), findsNothing);
    // The free way is still shown.
    expect(find.text('Your own address'), findsOneWidget);
    // The App Store build has no "Play version" to name (_appStoreTests).
  }, skip: proFlavor == 'appstore');

  // 3.4.4: a home carried by Home Assistant could be sold remote control
  // and told it was on, though the relay is never used for it.
  testWidgets('a Home Assistant home is told plainly, and offered nothing', (
    tester,
  ) async {
    final sink = await _page(
      tester,
      pro: ProStatus.unlocked,
      home: _home(transport: ConnectionTransport.homeAssistant),
    );
    expect(find.textContaining('reached through Home Assistant'), findsOneWidget);
    expect(find.byKey(const Key('remote-on')), findsNothing);
    expect(find.byKey(const Key('remote-see-pro')), findsNothing);
    expect(find.byKey(const Key('remote-off')), findsNothing);
    expect(sink.sent, ['remote {step: opened, pro: yes, open: door/unfit}']);
  });

  // plus-all-z2m.md §3: remote control fits a page home.
  testWidgets('a Zigbee2MQTT-page home is offered remote control', (tester) async {
    await _page(tester, pro: ProStatus.unlocked, home: _home(transport: ConnectionTransport.z2mPage));
    expect(find.byKey(const Key('remote-unfit')), findsNothing);
    expect(find.byKey(const Key('remote-on')), findsOneWidget);
  });

  testWidgets('a home that got in before the fix keeps the way out', (
    tester,
  ) async {
    await _page(
      tester,
      home: _home(transport: ConnectionTransport.homeAssistant),
      login: _login,
    );
    expect(find.byKey(const Key('remote-unfit')), findsOneWidget);
    expect(find.byKey(const Key('remote-off')), findsOneWidget);
  });

  group('a second setup asks first (remote-setup-fix.md)', () {
    EngineReport hub({bool? remote}) => EngineReport(
        version: '3.12.0', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: const [], stoppedSelf: false, at: null,
        remoteConnected: remote);

    void nothingToTurnOn() {
      expect(find.byKey(const Key('remote-on')), findsNothing);
      expect(find.byKey(const Key('remote-see-pro')), findsNothing);
      expect(find.byKey(const Key('founder-code-ask')), findsNothing);
      expect(find.byKey(const Key('remote-steps')), findsNothing);
    }

    for (final pro in [ProStatus.unlocked, ProStatus.locked]) {
      for (final onRelay in [true, false]) {
        testWidgets('the hub has remote control (connected $onRelay), ${pro.name}: said, with nothing to turn on',
            (tester) async {
          final relay = _Relay();
          final sink = await _page(tester, pro: pro, founderOffered: true, relay: relay, report: hub(remote: onRelay));
          expect(
            tester.widget<Text>(find.byKey(const Key('remote-already'))).data,
            'This home already has remote control. On a phone that has it: Remote control → Add a phone.',
          );
          nothingToTurnOn();
          expect(find.byKey(const Key('remote-restore')), findsOneWidget);
          expect(find.byKey(const Key('remote-start-over')), findsOneWidget);
          expect(relay.calls, isEmpty);
          expect(sink.sent, ['remote {step: opened, pro: ${pro == ProStatus.unlocked ? 'yes' : 'no'}, open: door/already}']);
        });
      }
    }

    testWidgets('an Engine that stopped itself is still heard', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, phase: HubEnginePhase.stoppedSelf, report: hub(remote: true));
      expect(find.byKey(const Key('remote-already')), findsOneWidget);
      nothingToTurnOn();
    });

    testWidgets('through the own remote address the hub is not believed: at home first', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, atHome: false, endpoint: MqttEndpoint.remote, report: hub(remote: true));
      expect(find.byKey(const Key('remote-already')), findsNothing);
      expect(find.byKey(const Key('remote-at-home-first')), findsOneWidget);
    });

    test('a report kept from before the connection dropped says nothing', () {
      // The page's rule for "heard" needs the connection; the state needs
      // "at home", which is never true without it.
      expect(
        remoteStateOf(fits: true, sold: true, on: false, pro: true, connected: false, atHome: false,
            engine: RemoteEngineStep.seenBefore, hubHasRemote: true),
        RemoteState.proOffline,
      );
    });

    testWidgets('without Pro, away through the own address, the hub still checking: counted at once', (tester) async {
      final sink = await _page(tester, atHome: false, endpoint: MqttEndpoint.remote, phase: HubEnginePhase.checking);
      expect(sink.sent, ['remote {step: opened, pro: no, open: door/no_pro}']);
    });

    testWidgets('the same visit: on, off, and on again asks again', (tester) async {
      final relay = _Relay();
      await _page(tester, pro: ProStatus.unlocked, relay: relay, report: hub(remote: true));
      await tester.tap(find.byKey(const Key('remote-start-over')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-off')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
      await tester.pumpAndSettle();
      // The hub still reports remote control: the question is back.
      expect(find.byKey(const Key('remote-already')), findsOneWidget);
      nothingToTurnOn();
      expect(relay.calls.where((c) => c.startsWith('setUp')), ['setUp startOver=true']);
    });

    testWidgets('two taps before the page redraws: one setup', (tester) async {
      final relay = _Relay()..setUpGate = Completer();
      await _page(tester, pro: ProStatus.unlocked, relay: relay);
      // The second tap lands on the same frame, while the relay is asked.
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.tap(find.byKey(const Key('remote-on')), warnIfMissed: false);
      relay.setUpGate!.complete();
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=false']);
      expect(find.text('Remote control is on'), findsOneWidget);
    });

    testWidgets("a founder's code: two taps make one request", (tester) async {
      final relay = _Relay()..setUpGate = Completer();
      await _page(tester, founderOffered: true, relay: relay);
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      await tester.tap(find.byKey(const Key('founder-code-use')));
      await tester.tap(find.byKey(const Key('founder-code-use')), warnIfMissed: false);
      relay.setUpGate!.complete();
      await tester.pumpAndSettle();
      expect(relay.calls, ['redeem ZD-7K3M-Q9AB-X2']);
      expect(find.text('Remote control is on'), findsOneWidget);
    });

    testWidgets("a founder's code the phone cannot keep: said, and the button is back", (tester) async {
      final relay = _Relay()..setUpThrows = true;
      await _page(tester, founderOffered: true, relay: relay);
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      await tester.tap(find.byKey(const Key('founder-code-use')));
      await tester.pumpAndSettle();
      expect(find.text('The relay refused. Try again, or report a problem.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('founder-code-use'))).onPressed, isNotNull);
    });

    testWidgets("yes, then a founder's code, off, and a later Turn on asks again", (tester) async {
      final relay = _Relay();
      await _page(tester, founderOffered: true, relay: relay, report: hub(remote: true));
      await tester.tap(find.byKey(const Key('remote-start-over')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      await tester.tap(find.byKey(const Key('founder-code-use')));
      await tester.pumpAndSettle();
      expect(find.text('Remote control is on'), findsOneWidget);
      await tester.tap(find.byKey(const Key('remote-off')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remote-already')), findsOneWidget);
    });

    testWidgets('the phone cannot keep the login: said, and the button is back', (tester) async {
      final relay = _Relay()..setUpThrows = true;
      await _page(tester, pro: ProStatus.unlocked, relay: relay);
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(find.text('The relay refused. Try again, or report a problem.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('remote-on'))).onPressed, isNotNull);
    });

    testWidgets('the relay asks twice in a row: refused is said, not a third question', (tester) async {
      final relay = _Relay()..setUpAnswers = [RemoteSetupResult.homeInUse];
      await _page(tester, pro: ProStatus.unlocked, relay: relay);
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=false', 'setUp startOver=true']);
      expect(find.text('The relay refused. Try again, or report a problem.'), findsOneWidget);
      expect(find.byKey(const Key('remote-start-over-yes')), findsNothing);
    });

    testWidgets('a fresh report with no remote control: turn it on, as before', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, report: hub());
      expect(find.byKey(const Key('remote-already')), findsNothing);
      expect(find.byKey(const Key('remote-on')), findsOneWidget);
    });

    testWidgets('a silent hub is not asked to turn on: the way on is Automations', (tester) async {
      final relay = _Relay();
      // Its last report is old: it says nothing about now.
      await _page(tester, pro: ProStatus.unlocked, phase: HubEnginePhase.paused, relay: relay, report: hub(remote: true));
      expect(find.byKey(const Key('remote-already')), findsNothing);
      expect(find.byKey(const Key('remote-on')), findsNothing);
      await tester.tap(find.byKey(const Key('remote-engine')));
      await tester.pumpAndSettle();
      expect(find.text('automations tab'), findsOneWidget);
      expect(relay.calls, isEmpty);
    });

    testWidgets("a silent hub: a founder's code waits, with no hint", (tester) async {
      final relay = _Relay();
      await _page(tester, founderOffered: true, phase: HubEnginePhase.paused, relay: relay);
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      expect(find.byKey(const Key('founder-code-at-home')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const Key('founder-code-use'))).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(relay.calls, isEmpty);
    });

    testWidgets('without Pro, the hub has not answered yet: not counted as "no Pro"', (tester) async {
      final sink = await _page(tester, phase: HubEnginePhase.checking);
      expect(sink.sent, isEmpty);
    });

    testWidgets('Start over asks; "cancel" changes nothing', (tester) async {
      final relay = _Relay();
      final sink = await _page(tester, pro: ProStatus.unlocked, relay: relay, report: hub(remote: true));
      await tester.tap(find.byKey(const Key('remote-start-over')));
      await tester.pumpAndSettle();
      expect(find.text('Other phones lose remote control. People turns off.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remote-already')), findsOneWidget);
      nothingToTurnOn();
      expect(relay.calls, isEmpty);
      expect(sink.sent, hasLength(1));
    });

    testWidgets('Start over, yes: the off page, nothing sent yet; Turn on then says so to the relay', (tester) async {
      final relay = _Relay();
      final sink = await _page(tester, pro: ProStatus.unlocked, relay: relay, report: hub(remote: true));
      await tester.tap(find.byKey(const Key('remote-start-over')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remote-already')), findsNothing);
      expect(find.byKey(const Key('remote-on')), findsOneWidget);
      expect(relay.calls, isEmpty);
      expect(sink.sent.last, 'remote {step: start_over}');
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=true']);
      expect(find.text('Remote control is on'), findsOneWidget);
    });

    testWidgets('Start over, yes, without Pro: See Pro and the code', (tester) async {
      final relay = _Relay();
      await _page(tester, founderOffered: true, relay: relay, report: hub(remote: true));
      await tester.tap(find.byKey(const Key('remote-start-over')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remote-see-pro')), findsOneWidget);
      expect(find.byKey(const Key('founder-code-ask')), findsOneWidget);
      expect(relay.calls, isEmpty);
    });

    testWidgets('a plain Turn on does not start over', (tester) async {
      final relay = _Relay();
      await _page(tester, pro: ProStatus.unlocked, relay: relay);
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=false']);
      expect(find.text('Remote control is on'), findsOneWidget);
    });

    testWidgets('the relay knows a Home the hub did not report: the same question; "cancel" sends no more',
        (tester) async {
      final relay = _Relay()..setUpAnswers = [RemoteSetupResult.homeInUse, RemoteSetupResult.ready];
      await _page(tester, pro: ProStatus.unlocked, relay: relay);
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(find.text('Other phones lose remote control. People turns off.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=false']);
      expect(find.text('Remote control is on'), findsNothing);
      expect(find.text('The relay refused. Try again, or report a problem.'), findsNothing);
      // Still there to tap, and not spinning.
      expect(tester.widget<FilledButton>(find.byKey(const Key('remote-on'))).onPressed, isNotNull);
    });

    testWidgets('the relay asks, yes: set up again, started over', (tester) async {
      final relay = _Relay()..setUpAnswers = [RemoteSetupResult.homeInUse, RemoteSetupResult.ready];
      final sink = await _page(tester, pro: ProStatus.unlocked, relay: relay);
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remote-start-over-yes')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['setUp startOver=false', 'setUp startOver=true']);
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(sink.sent.sublist(1), ['remote {step: start_over}', 'remote {step: turned_on}']);
    });
  });

  group("founder's pass", () {
    Future<void> openCode(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
    }

    FilledButton use(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('founder-code-use')));

    testWidgets('where Play billing is unavailable the code field is still offered, and at home it turns remote on',
        (tester) async {
      final relay = _Relay();
      final sink = await _page(tester, sold: false, pro: ProStatus.unavailable, founderOffered: true, relay: relay);
      expect(find.byKey(const Key('remote-play-only')), findsNothing);
      expect(find.text("Have a founder's code?"), findsOneWidget);
      await openCode(tester);
      expect(use(tester).onPressed, isNull, reason: 'nothing typed yet');
      expect(find.byKey(const Key('founder-code-at-home')), findsNothing);
      await tester.enterText(find.byKey(const Key('founder-code')), 'zd-7k3m q9ab-x2');
      await tester.pump();
      await tester.tap(find.byKey(const Key('founder-code-use')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['redeem zd-7k3m q9ab-x2']);
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(find.text("Your founder's pass is on: remote control and Chat for this Home until Feb 14, 2027."),
          findsOneWidget);
      // No new analytics: the page counted what it showed first.
      expect(sink.sent, ['remote {step: opened, pro: no, open: door/not_sold}']);
    });

    testWidgets('without Pro: See Pro, and the code below it', (tester) async {
      await _page(tester, founderOffered: true);
      expect(find.byKey(const Key('remote-see-pro')), findsOneWidget);
      expect(find.byKey(const Key('founder-code-ask')), findsOneWidget);
    });

    testWidgets('outside the Play build, no code field', (tester) async {
      await _page(tester);
      expect(find.byKey(const Key('founder-code-ask')), findsNothing);
    });

    testWidgets('with Pro, no code field', (tester) async {
      await _page(tester, founderOffered: true, pro: ProStatus.unlocked);
      expect(find.byKey(const Key('founder-code-ask')), findsNothing);
    });

    testWidgets('away, the code waits for home', (tester) async {
      await _page(tester, founderOffered: true, atHome: false, endpoint: MqttEndpoint.remote, relay: _Relay());
      await openCode(tester);
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      expect(find.byKey(const Key('founder-code-at-home')), findsOneWidget);
      expect(use(tester).onPressed, isNull);
    });

    testWidgets('without the Engine, the code waits for it', (tester) async {
      await _page(tester, founderOffered: true, phase: HubEnginePhase.notInstalled, relay: _Relay());
      await openCode(tester);
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      expect(find.byKey(const Key('founder-code-at-home')), findsOneWidget);
      expect(use(tester).onPressed, isNull);
    });

    for (final (answer, text) in [
      (FounderRedeemResult.wrongCode, "That isn't a founder's code. Check it and try again."),
      (FounderRedeemResult.used, 'That code was already used. Each code works once.'),
      (FounderRedeemResult.deadline, 'The date to enter that code has passed. Ask for more time from Get help.'),
      (FounderRedeemResult.revoked, 'That code was withdrawn.'),
      (FounderRedeemResult.tooMany, 'Too many tries. Try again in an hour.'),
      (FounderRedeemResult.unreachable, "ZigDash's relay didn't answer. Try again later."),
    ]) {
      testWidgets('${answer.name}: said, and the code stays to try again', (tester) async {
        final relay = _Relay()..redeemAnswer = answer;
        await _page(tester, founderOffered: true, relay: relay);
        await openCode(tester);
        await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
        await tester.pump();
        await tester.tap(find.byKey(const Key('founder-code-use')));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text('Remote control is on'), findsNothing);
        expect(tester.widget<TextField>(find.byKey(const Key('founder-code'))).controller!.text, 'ZD-7K3M-Q9AB-X2');
        await tester.tap(find.byKey(const Key('founder-code-use')));
        await tester.pumpAndSettle();
        expect(relay.calls, hasLength(2));
      });
    }

    for (final (phase, connected, onRelay, text, reconnect) in [
      (HubEnginePhase.running, true, true, 'Your hub is connected to the relay', false),
      (HubEnginePhase.running, true, false, "Your hub isn't connected to the relay", true),
      // An old report: no claim, and no new login no one would take.
      (HubEnginePhase.paused, true, true, "Your hub isn't connected to the relay", false),
      (HubEnginePhase.paused, true, false, "Your hub isn't connected to the relay", false),
      (HubEnginePhase.notInstalled, true, true, "Your hub isn't connected to the relay", false),
      (HubEnginePhase.checking, true, true, null, false),
      // This phone isn't connected: it can't tell.
      (HubEnginePhase.running, false, true, null, false),
    ]) {
      testWidgets('the hub line: ${phase.name}, connected $connected, reported $onRelay', (tester) async {
        await _page(
          tester,
          login: _login,
          pro: ProStatus.unlocked,
          phase: phase,
          connected: connected,
          report: EngineReport(
              version: '3.12.0', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: const [], stoppedSelf: false, at: null,
              remoteConnected: onRelay),
        );
        final line = find.byKey(const Key('remote-hub-status'));
        expect(text == null ? line.evaluate().isEmpty : tester.widget<Text>(line).data == text, isTrue);
        expect(find.byKey(const Key('remote-reconnect-hub')), reconnect ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('ended: no Reconnect hub, no Phones; the date and Get Pro', (tester) async {
      final sink = await _page(
        tester,
        login: _login,
        founder: _pass(ended: true),
        report: const EngineReport(
            version: '3.7.1', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: [], stoppedSelf: false, at: null,
            remoteConnected: false, remoteError: 'refused'),
      );
      expect(
        find.text("Your founder's pass ended on Feb 14, 2027. ZigDash Pro brings remote control and Chat back, "
            'with nothing to set up again.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('founder-get-pro')), findsOneWidget);
      expect(find.byKey(const Key('remote-reconnect-hub')), findsNothing);
      expect(find.byKey(const Key('remote-add-phone')), findsNothing);
      expect(find.text('Remote control is on'), findsNothing);
      expect(find.byKey(const Key('remote-off')), findsOneWidget);
      expect(sink.sent, ['remote {step: opened, pro: no, open: door/on}']);
    });

    testWidgets('an end date that has passed reads as ended before the relay says so', (tester) async {
      await _page(tester, login: _login, founder: _pass(ends: _now.subtract(const Duration(hours: 1))));
      expect(find.byKey(const Key('remote-pass-ended')), findsOneWidget);
    });

    testWidgets('Get Pro from the line, bought: the Home moves to the purchase', (tester) async {
      final relay = _Relay();
      await _page(tester, login: _login, founder: _pass(ended: true), relay: relay);
      await tester.tap(find.byKey(const Key('founder-get-pro')));
      await tester.pumpAndSettle();
      expect(find.text('ZigDash Pro'), findsWidgets);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last));
      container.read(_pro.notifier).state = ProStatus.unlocked;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(relay.calls, ['upgrade']);
      expect(find.text('This Home now runs on your Pro purchase.'), findsOneWidget);
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(find.byKey(const Key('founder-pro-line')), findsNothing);
    });

    testWidgets('Get Pro, then back without buying: nothing moves, and nothing is remembered', (tester) async {
      final relay = _Relay();
      await _page(tester, login: _login, founder: _pass(ended: true), relay: relay);
      await tester.tap(find.byKey(const Key('founder-get-pro')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(relay.calls, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(founderUpgradeKey('c1')), isNull);
    });

    testWidgets('Pro bought elsewhere: asked first, and nothing happens without a yes', (tester) async {
      final relay = _Relay();
      await _page(tester, pro: ProStatus.unlocked, login: _login, founder: _pass(), relay: relay);
      expect(find.text("Your founder's pass is on: remote control and Chat for this Home until Feb 14, 2027."),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('founder-use-pro')));
      await tester.pumpAndSettle();
      expect(find.text('Use your Pro purchase for this Home?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(relay.calls, isEmpty);

      relay.upgradeAnswer = FounderUpgradeResult.taken;
      await tester.tap(find.byKey(const Key('founder-use-pro')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('founder-use-pro-ok')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['upgrade']);
      expect(find.text('That purchase already belongs to another Home.'), findsOneWidget);
    });

    testWidgets('the last 7 days: the date and Get Pro', (tester) async {
      await _page(tester, login: _login, founder: _pass(ends: _now.add(const Duration(days: 3))), relay: _Relay());
      expect(find.textContaining("Your founder's pass ends on Nov 19, 2026."), findsOneWidget);
      expect(find.byKey(const Key('founder-get-pro')), findsOneWidget);
      // Running, so the hub and the phones are still there.
      expect(find.byKey(const Key('remote-add-phone')), findsOneWidget);
    });

    testWidgets('earlier in the pass, without Pro: no line', (tester) async {
      await _page(tester, login: _login, founder: _pass());
      expect(find.byKey(const Key('founder-pro-line')), findsNothing);
      expect(find.text('Remote control is on'), findsOneWidget);
    });

    testWidgets('deleted: said, and Set up with Pro forgets the dead login first', (tester) async {
      final relay = _Relay();
      final sink = await _page(tester, login: _login, founder: _pass(ended: true, deleted: true), relay: relay);
      expect(find.text("This Home's founder's pass ended and its remote control was removed."), findsOneWidget);
      expect(find.byKey(const Key('remote-add-phone')), findsNothing);
      await tester.tap(find.byKey(const Key('remote-set-up-with-pro')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['turnOff everywhere=false']);
      // Without Pro, the Pro screen; behind it the usual steps.
      expect(sink.sent.last, 'pro {step: screen_shown, from: remote_door, path: remote_door/screen_shown}');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remote-steps')), findsOneWidget);
    });

    testWidgets('a Pro Home the relay deleted gets plain words', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, login: _login, founder: _pass(kind: null, deleted: true));
      expect(find.text("This Home's remote control was removed from the relay."), findsOneWidget);
    });

    testWidgets("the Engine says the relay refused the hub's login", (tester) async {
      await _page(
        tester,
        pro: ProStatus.unlocked,
        login: _login,
        report: const EngineReport(
            version: '3.7.1', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: [], stoppedSelf: false, at: null,
            remoteConnected: false, remoteError: 'refused'),
      );
      expect(find.text("The relay refused this hub's login"), findsOneWidget);
      expect(find.byKey(const Key('remote-reconnect-hub')), findsOneWidget);
    });

    testWidgets('a purchase from the line that never reached the relay moves the Home on the next visit',
        (tester) async {
      final relay = _Relay();
      await _page(
        tester,
        pro: ProStatus.unlocked,
        login: _login,
        founder: _pass(ended: true),
        relay: relay,
        prefs: {founderUpgradeKey('c1'): true},
        secure: {'remote_founder::c1': jsonEncode(_pass(ended: true).toJson())},
      );
      expect(relay.calls, ['upgrade']);
      expect(find.text('This Home now runs on your Pro purchase.'), findsOneWidget);
    });

    testWidgets('without that earlier yes, opening the page moves nothing', (tester) async {
      final relay = _Relay();
      await _page(
        tester,
        pro: ProStatus.unlocked,
        login: _login,
        founder: _pass(ended: true),
        relay: relay,
        secure: {'remote_founder::c1': jsonEncode(_pass(ended: true).toJson())},
      );
      expect(relay.calls, isEmpty);
      expect(find.byKey(const Key('founder-use-pro')), findsOneWidget);
    });
  });
  // docs/design/plus-all-z2m.md §1 (the ok wait) and §3 (the screen).
  group('page and Home Assistant homes', () {
    Connection page() => _home(transport: ConnectionTransport.z2mPage).copyWith(port: 8080);
    Connection ha() => _home(transport: ConnectionTransport.homeAssistant)
        .copyWith(host: 'http://192.168.1.20:8123', port: 8123);
    const seen = <String, Object>{haZ2mSeenKey: <String>['c1']};
    EngineReport hub({bool? remote = false}) => EngineReport(
        version: '4.0.0', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: const [], stoppedSelf: false, at: null,
        remoteConnected: remote);
    const notReached = "Couldn't reach the hub. Tap Reconnect hub.";

    testWidgets('a Home Assistant home with Zigbee2MQTT seen is offered remote control', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, home: ha(), prefs: seen);
      expect(find.byKey(const Key('remote-unfit')), findsNothing);
      expect(find.byKey(const Key('remote-on')), findsOneWidget);
    });

    testWidgets('a Home Assistant home with none seen is not, and says so', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, home: ha());
      expect(find.byKey(const Key('remote-unfit')), findsOneWidget);
      expect(find.byKey(const Key('remote-on')), findsNothing);
    });

    testWidgets('Turn on, and the hub did not answer: on, with the way to reach it', (tester) async {
      final relay = _Relay()..setUpAnswers = [RemoteSetupResult.hubNotReached];
      final sink = await _page(tester, pro: ProStatus.unlocked, home: page(), relay: relay, report: hub(remote: null));
      await tester.tap(find.byKey(const Key('remote-on')));
      await tester.pumpAndSettle();
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(find.text(notReached), findsOneWidget);
      expect(find.byKey(const Key('remote-on')), findsNothing);
      expect(find.byKey(const Key('remote-off')), findsOneWidget);
      expect(sink.sent.last, 'remote {step: turned_on}');
      // A second try can't run into "home in use": nothing asks again.
      expect(relay.calls, ['setUp startOver=false']);
    });

    testWidgets("a founder's code, and the hub did not answer: on, the field cleared and closed", (tester) async {
      final relay = _Relay()..redeemAnswer = FounderRedeemResult.hubNotReached;
      await _page(tester, home: page(), founderOffered: true, relay: relay, report: hub(remote: null));
      await tester.tap(find.byKey(const Key('founder-code-ask')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('founder-code')), 'ZD-7K3M-Q9AB-X2');
      await tester.pump();
      await tester.tap(find.byKey(const Key('founder-code-use')));
      await tester.pumpAndSettle();
      expect(relay.calls, ['redeem ZD-7K3M-Q9AB-X2']);
      expect(find.text('Remote control is on'), findsOneWidget);
      expect(find.text(notReached), findsOneWidget);
      expect(find.byKey(const Key('founder-code')), findsNothing);
      expect(find.byKey(const Key('founder-code-use')), findsNothing);
      expect(find.byKey(const Key('remote-notice')), findsOneWidget);
    });

    testWidgets('Reconnect hub, and the hub did not answer: said, and it can be tapped again', (tester) async {
      final relay = _Relay()..reconnectAnswer = RemoteSetupResult.hubNotReached;
      await _page(tester, pro: ProStatus.unlocked, home: page(), login: _login, relay: relay, report: hub());
      await tester.tap(find.byKey(const Key('remote-reconnect-hub')));
      await tester.pumpAndSettle();
      expect(find.text(notReached), findsOneWidget);
      relay.reconnectAnswer = RemoteSetupResult.ready;
      await tester.tap(find.byKey(const Key('remote-reconnect-hub')));
      await tester.pumpAndSettle();
      expect(find.text(notReached), findsNothing);
      expect(relay.calls, ['reconnectHub', 'reconnectHub']);
    });

    testWidgets('Reconnect hub follows "at home", not "not on the relay"', (tester) async {
      // A broker home on its own remote address: the key may not go there.
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, report: hub(), atHome: false, endpoint: MqttEndpoint.remote,
          home: _home(remoteHost: '100.64.0.1'));
      expect(find.byKey(const Key('remote-hub-status')), findsOneWidget);
      expect(find.byKey(const Key('remote-reconnect-hub')), findsNothing);
    });

    testWidgets('a Home Assistant home on its https address away: Reconnect hub is there', (tester) async {
      await _page(tester,
          pro: ProStatus.unlocked, login: _login, report: hub(), endpoint: MqttEndpoint.remote, prefs: seen,
          home: ha().copyWith(remoteHost: const Value('https://ha.example.com')));
      expect(find.byKey(const Key('remote-reconnect-hub')), findsOneWidget);
    });

    testWidgets('a Home Assistant home at home: through Home Assistant, its address as it is, '
        'with no second port and no word of a broker', (tester) async {
      await _page(tester, home: ha(), prefs: seen);
      expect(find.text('At home, through Home Assistant at http://192.168.1.20:8123'), findsOneWidget);
      expect(find.textContaining(':8123:'), findsNothing);
      expect(find.textContaining('straight to your broker'), findsNothing);
    });

    testWidgets("a page home at home: through Zigbee2MQTT's page, host and port, no word of a broker", (tester) async {
      await _page(tester, home: page());
      expect(find.text("At home, through Zigbee2MQTT's page at 192.168.1.10:8080"), findsOneWidget);
      expect(find.textContaining('straight to your broker'), findsNothing);
    });

    for (final (name, home, prefs) in [
      ('a page home', page(), const <String, Object>{}),
      ('a Home Assistant home', ha(), seen),
    ]) {
      testWidgets('$name has no "Your own address" row; the relay row stays', (tester) async {
        await _page(tester, home: home, prefs: prefs);
        expect(find.byKey(const Key('remote-way-own')), findsNothing);
        // One way left: the title that counts two is gone with the row.
        expect(find.text('Two ways to reach home from away'), findsNothing);
        expect(find.text('Remote control'), findsWidgets);
        expect(find.byKey(const Key('remote-steps')), findsOneWidget);
      });

      testWidgets('$name not at home: "Turn Remote on at home", with no broker named', (tester) async {
        await _page(tester, pro: ProStatus.unlocked, home: home, prefs: prefs, atHome: false);
        expect(
          tester.widget<Text>(find.byKey(const Key('remote-at-home-first'))).data,
          'Turn Remote on at home',
        );
        expect(find.byKey(const Key('remote-on')), findsNothing);
      });

      testWidgets('$name: Turn on refused as not at home says the same', (tester) async {
        final relay = _Relay()..setUpAnswers = [RemoteSetupResult.notAtHome];
        await _page(tester, pro: ProStatus.unlocked, home: home, prefs: prefs, relay: relay, report: hub(remote: null));
        await tester.tap(find.byKey(const Key('remote-on')));
        await tester.pumpAndSettle();
        expect(find.text('Turn Remote on at home'), findsOneWidget);
        expect(find.text('Remote control is on'), findsNothing);
      });
    }

    testWidgets('a home on its broker reads as before, away and in its own-address row', (tester) async {
      await _page(tester, pro: ProStatus.unlocked, atHome: false);
      expect(
        tester.widget<Text>(find.byKey(const Key('remote-at-home-first'))).data,
        'Turn this on at home, connected to your broker.',
      );
      expect(find.byKey(const Key('remote-way-own')), findsOneWidget);
    });

    Future<void> turnOff(WidgetTester tester, {required bool viaPage, required bool told, Connection? home}) async {
      final relay = _Relay()..hubTold = told;
      final mgr = _DoorMgr(viaPage ? _Door() : null);
      await _page(tester,
          pro: ProStatus.unlocked, home: home ?? page(), login: _login, relay: relay, report: hub(remote: true),
          extra: [mqttManagerProvider.overrideWith((ref, _) async => mgr)]);
      // The home's connection is there, as wherever the screen is open.
      final scope = ProviderScope.containerOf(tester.element(find.byType(RemoteScreen)));
      await scope.read(mqttManagerProvider('c1').future);
      await tester.tap(find.byKey(const Key('remote-off')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Turn off remote control'));
      await tester.pumpAndSettle();
      expect(relay.calls, contains('turnOff everywhere=true'));
    }

    testWidgets("Turn off on a page home whose Engine did not answer: \"The hub will stop by itself\"", (tester) async {
      await turnOff(tester, viaPage: true, told: false);
      expect(find.text('The hub will stop by itself'), findsOneWidget);
      expect(find.text('Remote control is on'), findsNothing);
    });

    testWidgets('Turn off on a page home whose Engine said ok: nothing more is said', (tester) async {
      await turnOff(tester, viaPage: true, told: true);
      expect(find.text('The hub will stop by itself'), findsNothing);
    });

    testWidgets('Turn off on a broker home that was not told reads as before', (tester) async {
      await turnOff(tester, viaPage: false, told: false, home: _home());
      expect(find.text('The hub will stop by itself'), findsNothing);
    });
  });
}
