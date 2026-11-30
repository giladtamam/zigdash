import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_live.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/gates/ziggate_screen.dart';
import 'package:zigdash/features/gates/ziggate_setting.dart';
import 'package:zigdash/features/gates/ziggate_view.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/share_home/share_home_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/pair_phone_screen.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_pairing.dart';
import 'package:zigdash/shortcuts/shortcut_app_bridge.dart';
import 'package:zigdash/shortcuts/shortcut_service.dart';

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';

// Node: crypto.pbkdf2Sync('2468', salt, 20000, 32, 'sha256').
final _pinSet = GatePinKnown.fromJson({
  'v': 1,
  'salt': 'AAECAwQFBgcICQoLDA0ODw==',
  'iter': 20000,
  'hash': 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=',
});

HomeGates _gates({bool removed = false, String name = 'Gate'}) =>
    HomeGates()..apply(
      GateTopics.gate(_ieee),
      jsonEncode(
        removed
            ? {'v': 1, 'removed': true}
            : {'v': 1, 'rev': 1, 'name': name, 'input': 'step'},
      ),
    );

HomeGates _two() => _gates(name: 'Yard')
  ..apply(
    GateTopics.gate('0x00124b00aaaaaaaa'),
    jsonEncode({'v': 1, 'rev': 1, 'name': 'Driveway', 'input': 'step'}),
  );

Connection _home(String id, {String host = '192.168.68.64'}) => Connection(
  transport: ConnectionTransport.mqtt,
  id: id,
  name: 'Home $id',
  host: host,
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
);

final _engine = StateProvider<GateEngine>((ref) => GateEngine.ready);
final _atHomeOnly = StateProvider<bool>((ref) => false);

/// The app's routes that matter here, with the app's own redirect and
/// refresh (app_router.dart).
final _router = Provider<GoRouter>((ref) {
  Widget page(String text) => Scaffold(body: Text(text));
  return GoRouter(
    initialLocation: Routes.homeDashboards('c1'),
    refreshListenable: zigGateRefresh(ref),
    redirect: (_, state) => appRedirect(ref, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/home/:id/ziggate',
        builder: (_, s) => ZigGateScreen(connectionId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/connections/:id/dashboards',
        builder: (_, s) => page('dashboards ${s.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/connections/:id/devices/:ieee',
        builder: (_, s) => page('device ${s.pathParameters['ieee']}'),
      ),
      GoRoute(path: '/settings', builder: (_, __) => page('settings')),
      GoRoute(path: '/join', builder: (_, __) => page('join')),
      GoRoute(
        path: '/pair-phone',
        builder: (_, s) => PairPhoneScreen(code: s.uri.queryParameters['c']),
      ),
    ],
  );
});

class _Rig {
  _Rig(this.prefs, this.container, this.hub);
  final SharedPreferences prefs;
  final ProviderContainer container;
  final FakeHub hub;
  final gates = StreamController<HomeGatesView>.broadcast();
  final pin = StreamController<GatePinKnown>.broadcast();
  final calls = <String>[];

  GoRouter get router => container.read(routerProvider);
  String get location =>
      router.routerDelegate.currentConfiguration.uri.toString();
  String get path => router.routerDelegate.currentConfiguration.uri.path;
  set engine(GateEngine e) => container.read(_engine.notifier).state = e;
  set atHomeOnly(bool on) => container.read(_atHomeOnly.notifier).state = on;
}

Future<_Rig> _pump(
  WidgetTester tester, {
  HomeGates? gates,
  GatePinKnown? pin,
  List<Connection>? homes,
  Map<String, Object> prefs = const {},
  bool realRoutes = false,
  AppDatabase? bridge,
}) async {
  SharedPreferences.setMockInitialValues({
    'onboarding_complete': true,
    zigGateViewKey: 'c1',
    homeGatesKey('c1'): (gates ?? _gates()).encode(),
    ...prefs,
  });
  final p = await SharedPreferences.getInstance();
  final hub = FakeHub();
  addTearDown(hub.dispose);
  late _Rig rig;
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      connectionsStreamProvider.overrideWith(
        (ref) => Stream.value(homes ?? [_home('c1')]),
      ),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      homeGatesProvider.overrideWith((ref, _) => rig.gates.stream),
      gatePinKnownProvider.overrideWith((ref, _) async* {
        if (pin != null) yield pin;
        yield* rig.pin.stream;
      }),
      gateEngineProvider.overrideWith((ref, _) => ref.watch(_engine)),
      gateEngineHeardProvider.overrideWith(
        (ref, _) => Stream.value(const GateEngineHeard()),
      ),
      gateAtHomeOnlyProvider.overrideWith((ref, _) => ref.watch(_atHomeOnly)),
      if (!realRoutes) routerProvider.overrideWith((ref) => ref.watch(_router)),
      // The app's shortcut bridge, on a database of its own.
      if (bridge != null) ...[
        appDatabaseProvider.overrideWithValue(bridge),
        shortcutServiceProvider.overrideWithValue(_Shortcuts()),
      ],
    ],
  );
  addTearDown(container.dispose);
  rig = _Rig(p, container, hub);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(appChannel, (
    call,
  ) async {
    rig.calls.add(call.method);
    return true;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      appChannel,
      null,
    ),
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: container.read(routerProvider),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: bridge == null
            ? null
            : (_, child) => ShortcutAppBridge(child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return rig;
}

/// Shortcuts with no native side.
class _Shortcuts implements ShortcutService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

/// [action] from the native side, as a launcher shortcut, a Device
/// Controls card or another app's share sheet sends it.
Future<void> _fromAndroid(Map<String, Object?> action) async {
  final binding = TestDefaultBinaryMessengerBinding.instance;
  await binding.defaultBinaryMessenger.handlePlatformMessage(
    appChannel.name,
    appChannel.codec.encodeMethodCall(MethodCall('action', action)),
    (_) {},
  );
}

Future<void> _digits(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
}

/// Lets the real PIN checks (off the UI thread) finish.
Future<void> _settleChecks(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
  }
}

/// Takes the app down and lets released subscriptions go.
Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  group('the view, mounted', () {
    testWidgets('every address leads to the view', (tester) async {
      final rig = await _pump(tester, pin: _pinSet);
      expect(rig.location, '/home/c1/ziggate');
      expect(find.byType(ZigGateView), findsOneWidget);
      for (final location in [
        '/settings',
        Routes.homeDevice('c1', '0x1'),
        '/join?c=x',
      ]) {
        rig.router.go(location);
        await tester.pumpAndSettle();
        expect(rig.location, '/home/c1/ziggate', reason: location);
      }
      await _done(tester);
    });

    testWidgets('its gates in name order, pressed like the tile', (
      tester,
    ) async {
      final rig = await _pump(tester, gates: _two(), pin: _pinSet);
      final names = tester
          .widget<ZigGateView>(find.byType(ZigGateView))
          .gates
          .map((g) => g.name);
      expect(names, ['Driveway', 'Yard']);
      expect(find.text('Hold to press'), findsNWidgets(2));
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });

    testWidgets('home online is the buttons\' own word', (tester) async {
      final rig = await _pump(tester, pin: _pinSet);
      expect(find.text('Home online'), findsOneWidget);
      rig.engine = GateEngine.checking;
      await tester.pumpAndSettle();
      expect(find.text('Home online'), findsOneWidget);
      rig.engine = GateEngine.cantReach;
      await tester.pumpAndSettle();
      expect(find.text('Home online'), findsNothing);
      // The pill and the chip.
      expect(find.text("Can't reach home"), findsNWidgets(2));
      expect(find.text('Hold to press'), findsNothing);
      await _done(tester);
    });

    testWidgets('away without a way in from away: At home only', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: _pinSet);
      rig
        ..engine = GateEngine.cantReach
        ..atHomeOnly = true;
      await tester.pumpAndSettle();
      expect(find.text('At home only'), findsOneWidget);
      expect(find.text("Can't reach home"), findsOneWidget, reason: 'pill');
      expect(find.text('Hold to press'), findsNothing);
      // Reachable again: the button, whatever the phone thought.
      rig.engine = GateEngine.ready;
      await tester.pumpAndSettle();
      expect(find.text('At home only'), findsNothing);
      expect(find.text('Hold to press'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('Engine off: no Turn on the Engine in the view', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: _pinSet);
      rig.engine = GateEngine.off;
      await tester.pumpAndSettle();
      expect(find.text('Engine off'), findsOneWidget);
      expect(find.text('Turn on the Engine'), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      await _done(tester);
    });

    testWidgets('Back sends ZigDash to the background; the view stays', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: _pinSet);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(rig.calls, ['moveTaskToBack']);
      expect(rig.location, '/home/c1/ziggate');
      expect(find.byType(ZigGateView), findsOneWidget);
      await _done(tester);
    });
  });

  group('leaving', () {
    testWidgets('the right gate PIN: off, and the dashboards', (tester) async {
      final rig = await _pump(tester, pin: _pinSet);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Gate PIN'), findsOneWidget);
      await _digits(tester, '2468');
      await _settleChecks(tester);
      await tester.pumpAndSettle();
      expect(rig.location, Routes.homeDashboards('c1'));
      expect(find.text('dashboards c1'), findsOneWidget);
      expect(rig.prefs.getString(zigGateViewKey), isNull);
      await _done(tester);
    });

    testWidgets('a Home without a gate PIN (v1): a plain confirm', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: const GatePinNone());
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Gate PIN'), findsNothing);
      expect(find.text('Leave the gate view?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(rig.location, Routes.homeDashboards('c1'));
      expect(rig.prefs.getString(zigGateViewKey), isNull);
      await _done(tester);
    });

    testWidgets('a wrong one: the view stays', (tester) async {
      final rig = await _pump(tester, pin: _pinSet);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await _digits(tester, '135791');
      await _settleChecks(tester);
      expect(find.text('Wrong PIN'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      expect(find.byType(ZigGateView), findsOneWidget);
      expect(rig.prefs.getString(zigGateViewKey), 'c1');
      await _done(tester);
    });

    testWidgets('no gate and no PIN known: a plain confirm', (tester) async {
      // A cache that can't be read keeps the view, with nothing in it.
      final rig = await _pump(tester, gates: HomeGates.decode('garbled'));
      expect(rig.location, '/home/c1/ziggate');
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Leave the gate view?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(rig.location, Routes.homeDashboards('c1'));
      expect(rig.prefs.getString(zigGateViewKey), isNull);
      await _done(tester);
    });

    testWidgets('gates but no PIN heard: it stays until heard', (tester) async {
      final rig = await _pump(tester);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(
        find.text("Can't check the gate PIN yet. Try again at home."),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });
  });

  group('the router follows', () {
    testWidgets('0 gates: the dashboards; a gate back: the view', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: _pinSet);
      rig.gates.add(HomeGatesView(_gates(removed: true), const {}));
      await tester.pumpAndSettle();
      expect(rig.location, Routes.homeDashboards('c1'));
      expect(rig.prefs.getString(zigGateViewKey), 'c1');
      rig.router.go('/settings');
      await tester.pumpAndSettle();
      expect(rig.location, '/settings', reason: 'suspended, not locked');
      rig.gates.add(HomeGatesView(_gates(), const {}));
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });

    testWidgets('the setting turned off and on', (tester) async {
      final rig = await _pump(tester, pin: _pinSet);
      final setting = rig.container.read(zigGateViewProvider.notifier);
      await setting.turnOff();
      await tester.pumpAndSettle();
      expect(rig.location, Routes.homeDashboards('c1'));
      await setting.turnOn('c1');
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });

    testWidgets('a shared view turns on once its PIN is heard', (tester) async {
      final rig = await _pump(tester, prefs: {'ziggate_view_waiting': true});
      expect(rig.location, Routes.homeDashboards('c1'));
      rig.pin.add(_pinSet);
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      expect(rig.prefs.getBool('ziggate_view_waiting'), isNull);
      await _done(tester);
    });

    testWidgets('shortcuts and taps open in place of the view, not over it', (
      tester,
    ) async {
      final rig = await _pump(tester, pin: _pinSet);
      zigGateOpen(rig.router, Routes.homeDevice('c1', '0x1'), on: true);
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      expect(rig.router.canPop(), isFalse, reason: 'no second view stacked');
      // Off: over the current screen, as before.
      await rig.container.read(zigGateViewProvider.notifier).turnOff();
      await tester.pumpAndSettle();
      zigGateOpen(rig.router, Routes.homeDevice('c1', '0x1'), on: false);
      await tester.pumpAndSettle();
      expect(find.text('device 0x1'), findsOneWidget);
      expect(rig.router.canPop(), isTrue);
      await _done(tester);
    });

    testWidgets("another phone's Add a phone code: only the view's Home", (
      tester,
    ) async {
      final rig = await _pump(
        tester,
        pin: _pinSet,
        homes: [
          _home('c1'),
          _home('c2', host: '10.0.0.2'),
        ],
      );
      final link = RemotePairing.link(
        RemoteHome(
          homeId: 'h1',
          url: 'wss://relay.zigdash.app/mqtt',
          username: 'u',
          password: 'p',
          key: Uint8List(32),
        ),
      );
      rig.router.go('/pair-phone?c=${Uri.parse(link).queryParameters['c']}');
      await tester.pumpAndSettle();
      expect(rig.location, startsWith('/pair-phone'));
      expect(find.byKey(const Key('pair-home-c1')), findsOneWidget);
      expect(find.byKey(const Key('pair-home-c2')), findsNothing);
      // Closing it: back to the view.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });
  });

  group('Home settings switch', () {
    Future<SharedPreferences> row(
      WidgetTester tester, {
      HomeGates? gates,
      GatePinKnown? pin,
    }) async {
      SharedPreferences.setMockInitialValues({
        if (gates != null) homeGatesKey('c1'): gates.encode(),
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          // A new scope for each case.
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            homeGatesProvider.overrideWith(
              (ref, _) =>
                  Stream.value(HomeGatesView(gates ?? HomeGates(), const {})),
            ),
            gatePinKnownProvider.overrideWith(
              (ref, _) =>
                  pin == null ? const Stream.empty() : Stream.value(pin),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ZigGateViewSettingRow(connectionId: 'c1')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return prefs;
    }

    SwitchListTile tile(WidgetTester tester) =>
        tester.widget(find.byKey(const Key('home-ziggate-view')));

    testWidgets('only for a Home with a gate', (tester) async {
      await row(tester);
      expect(find.byKey(const Key('home-ziggate-view')), findsNothing);
      await row(tester, gates: _gates(removed: true), pin: _pinSet);
      expect(find.byKey(const Key('home-ziggate-view')), findsNothing);
      await row(tester, gates: _gates(), pin: _pinSet);
      expect(find.text('ZigGate view'), findsOneWidget);
    });

    testWidgets('a gate heard while Settings is open shows the row', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final live = StreamController<HomeGatesView>.broadcast();
      addTearDown(live.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          homeGatesProvider.overrideWith((ref, _) => live.stream),
          gatePinKnownProvider.overrideWith(
            (ref, _) => Stream.value(const GatePinNone()),
          ),
        ],
      );
      addTearDown(container.dispose);
      // The dashboard follows the Home's gates this session.
      container.listen(homeGatesProvider('c1'), (_, __) {});
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ZigGateViewSettingRow(connectionId: 'c1')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-ziggate-view')), findsNothing);
      // The hub's copy arrives (and the cache is written behind it).
      await prefs.setString(homeGatesKey('c1'), _gates().encode());
      live.add(HomeGatesView(_gates(), const {}));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-ziggate-view')), findsOneWidget);
    });

    testWidgets('Settings first, the dashboard\'s live list after: the row '
        'appears', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final live = StreamController<HomeGatesView>.broadcast();
      addTearDown(live.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          homeGatesProvider.overrideWith((ref, _) => live.stream),
          gatePinKnownProvider.overrideWith(
            (ref, _) => Stream.value(const GatePinNone()),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ZigGateViewSettingRow(connectionId: 'c1')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-ziggate-view')), findsNothing);
      expect(container.exists(homeGatesProvider('c1')), isFalse);

      // The dashboard opens: the Home's gates are followed, and the hub's
      // copy is written to this phone's cache.
      final messages = StreamController<MqttRxMessage>();
      final follower = HomeGatesFollower(
        prefs: prefs,
        connectionId: 'c1',
        initial: HomeGates(),
        messages: messages.stream,
        quiet: const Duration(milliseconds: 10),
      );
      container.listen(homeGatesProvider('c1'), (_, __) {});
      messages.add(
        MqttRxMessage(
          topic: GateTopics.gate(_ieee),
          payload: jsonEncode({
            'v': 1,
            'rev': 1,
            'name': 'Gate',
            'input': 'step',
          }),
          receivedAt: DateTime(2026, 11, 30),
          connectionGeneration: 1,
          retained: true,
        ),
      );
      live.add(HomeGatesView(_gates(), const {}));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(prefs.getString(homeGatesKey('c1')), isNotNull);
      expect(find.byKey(const Key('home-ziggate-view')), findsOneWidget);
      await tester.runAsync(() async {
        await follower.dispose();
        await messages.close();
      });
    });

    testWidgets('turns on only once the gate PIN is heard', (tester) async {
      await row(tester, gates: _gates());
      expect(tile(tester).value, isFalse);
      expect(tile(tester).onChanged, isNull);
      await row(tester, gates: _gates(), pin: const GatePinUnknown());
      expect(tile(tester).onChanged, isNull);
      final prefs = await row(
        tester,
        gates: _gates(),
        pin: const GatePinNone(),
      );
      expect(tile(tester).onChanged, isNotNull);
      await tester.tap(find.byKey(const Key('home-ziggate-view')));
      await tester.pumpAndSettle();
      expect(prefs.getString(zigGateViewKey), 'c1');
      expect(tile(tester).value, isTrue);
    });
  });

  group('Share this home chip', () {
    Future<void> share(WidgetTester tester, {bool gates = true}) async {
      SharedPreferences.setMockInitialValues({
        if (gates) homeGatesKey('c1'): _gates().encode(),
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          // A new scope for each case.
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            connectionsStreamProvider.overrideWith(
              (ref) => Stream.value([_home('c1')]),
            ),
            homeGatesProvider.overrideWith(
              (ref, _) => Stream.value(
                HomeGatesView(gates ? _gates() : HomeGates(), const {}),
              ),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ShareHomeScreen(connectionId: 'c1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    FilterChip chip(WidgetTester tester) =>
        tester.widget(find.byKey(const Key('share-home-ziggate')));

    testWidgets('off by default; the installer turns it on with one tap', (
      tester,
    ) async {
      await share(tester);
      expect(chip(tester).selected, isFalse);
      await tester.tap(find.byKey(const Key('share-home-ziggate')));
      await tester.pumpAndSettle();
      expect(chip(tester).selected, isTrue);
    });

    testWidgets('none for a Home without gates', (tester) async {
      await share(tester, gates: false);
      expect(find.byKey(const Key('share-home-ziggate')), findsNothing);
      expect(find.byKey(const Key('share-home-show')), findsOneWidget);
    });
  });

  group('the app\'s own routes', () {
    testWidgets('every address leads to the view', (tester) async {
      final rig = await _pump(tester, pin: _pinSet, realRoutes: true);
      expect(rig.location, '/home/c1/ziggate');
      for (final location in [
        Routes.homeDashboards('c1'),
        Routes.homeDevices('c1'),
        Routes.homeDevice('c1', '0x1'),
        Routes.homeScenes('c1'),
        Routes.homeAutomations('c1'),
        Routes.settings,
        Routes.settingsHome('c1'),
        Routes.homeRemote('c1'),
        Routes.homeShare('c1'),
        Routes.setup,
        Routes.start,
        Routes.getHelp,
        Routes.shortcutTile(1),
        '/join?c=x',
        '/home/c2/ziggate',
      ]) {
        rig.router.go(location);
        await tester.pumpAndSettle();
        expect(rig.location, '/home/c1/ziggate', reason: location);
        expect(find.byType(ZigGateView), findsOneWidget, reason: location);
      }
      await _done(tester);
    });

    testWidgets('a ZigDash connect link goes to the view too', (tester) async {
      final rig = await _pump(tester, pin: _pinSet, realRoutes: true);
      rig.router.go('${Routes.haLink}#ha=http://192.168.68.58:8123');
      await tester.pumpAndSettle();
      expect(rig.path, '/home/c1/ziggate');
      await _done(tester);
    });

    testWidgets("/pair-phone?c=…: allowed, only the view's Home", (
      tester,
    ) async {
      final rig = await _pump(
        tester,
        pin: _pinSet,
        realRoutes: true,
        homes: [
          _home('c1'),
          _home('c2', host: '10.0.0.2'),
        ],
      );
      final link = RemotePairing.link(
        RemoteHome(
          homeId: 'h1',
          url: 'wss://relay.zigdash.app/mqtt',
          username: 'u',
          password: 'p',
          key: Uint8List(32),
        ),
      );
      rig.router.go('/pair-phone?c=${Uri.parse(link).queryParameters['c']}');
      await tester.pumpAndSettle();
      expect(rig.path, '/pair-phone');
      expect(find.byKey(const Key('pair-home-c1')), findsOneWidget);
      expect(find.byKey(const Key('pair-home-c2')), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(rig.location, '/home/c1/ziggate');
      await _done(tester);
    });
  });

  group('the shortcut bridge', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
    tearDown(() => db.close());

    // Not Android: no notifications plugin and no share target to set up.
    Future<_Rig> pump(
      WidgetTester tester, {
      GatePinKnown? pin,
      Map<String, Object> prefs = const {},
    }) {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      return _pump(tester, pin: pin, prefs: prefs, bridge: db);
    }

    testWidgets('a Device Controls card in the view: in its place', (
      tester,
    ) async {
      try {
        final rig = await pump(tester, pin: _pinSet);
        expect(rig.location, '/home/c1/ziggate');
        await _fromAndroid({
          'action': 'openDevice',
          'connectionId': 'c1',
          'ieee': '0x1',
        });
        await tester.pumpAndSettle();
        expect(rig.location, '/home/c1/ziggate');
        expect(rig.router.canPop(), isFalse, reason: 'no second view');
        // Shared text never reaches setup from the view.
        await _fromAndroid({
          'action': 'shareText',
          'text': 'http://192.168.68.58:8123',
        });
        await tester.pumpAndSettle();
        expect(rig.location, '/home/c1/ziggate');
        expect(rig.router.canPop(), isFalse);
        // Nor does an empty Quick Settings tile's picker.
        await _fromAndroid({'action': 'assignTile', 'slot': 1});
        await tester.pumpAndSettle();
        expect(rig.location, '/home/c1/ziggate');
        expect(rig.router.canPop(), isFalse);
        await _done(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('the setting waiting, the view not shown: over the screen', (
      tester,
    ) async {
      try {
        // A shared view, its gate PIN not heard yet.
        final rig = await pump(tester, prefs: {'ziggate_view_waiting': true});
        expect(rig.location, Routes.homeDashboards('c1'));
        await _fromAndroid({
          'action': 'openDevice',
          'connectionId': 'c1',
          'ieee': '0x1',
        });
        await tester.pumpAndSettle();
        expect(find.text('device 0x1'), findsOneWidget);
        expect(rig.router.canPop(), isTrue);
        await _done(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
