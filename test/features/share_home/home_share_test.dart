import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/gates/ziggate_setting.dart';
import 'package:zigdash/features/onboarding/first_run.dart';
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/share_home/home_share.dart';
import 'package:zigdash/features/share_home/join_home_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../gates/fake_hub.dart';

void main() {
  const invite = HomeInvite(
    name: 'בית',
    host: '192.168.68.64',
    port: 1883,
    protocol: MqttProtocol.tcp,
    username: 'mqtt',
    password: 'p@ss w{value}rd',
    code: 'abcdefghjk234567',
  );

  test('a link carries the home and its login, and reads back', () {
    final link = invite.link();
    expect(link, startsWith('zigdash://home/join?c='));
    final back = HomeInvite.fromCode(Uri.parse(link).queryParameters['c'])!;
    expect(back.name, 'בית');
    expect(back.host, '192.168.68.64');
    expect(back.port, 1883);
    expect(back.protocol, MqttProtocol.tcp);
    expect(back.username, 'mqtt');
    expect(back.password, 'p@ss w{value}rd');
    expect(back.code, 'abcdefghjk234567');
    expect(back.dashboardsTopic, 'zigdash/share/abcdefghjk234567');
  });

  test('a broken or foreign code is refused', () {
    expect(HomeInvite.fromCode(null), isNull);
    expect(HomeInvite.fromCode('not-base64!'), isNull);
    expect(HomeInvite.fromCode('eyJ2IjoyfQ'), isNull, reason: 'another version');
  });

  test('codes are fresh and unguessable in length', () {
    final a = newShareCode(), b = newShareCode();
    expect(a, hasLength(16));
    expect(a, isNot(b));
  });

  testWidgets('a damaged code says so, and nothing is added', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [connectionsStreamProvider.overrideWith((ref) => Stream.value(const []))],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: JoinHomeScreen(code: 'broken'),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining("isn't a ZigDash home invitation"), findsOneWidget);
    expect(find.byKey(const Key('join-home-add')), findsNothing);
  });

  testWidgets('a valid code asks before adding', (tester) async {
    final c = Uri.parse(invite.link()).queryParameters['c'];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [connectionsStreamProvider.overrideWith((ref) => Stream.value(const []))],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: JoinHomeScreen(code: c),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Add בית to this phone?'), findsOneWidget);
    expect(find.byKey(const Key('join-home-add')), findsOneWidget);
  });

  group('ZigGate view in the invite', () {
    HomeInvite withView(bool on) => HomeInvite(
      name: 'Home',
      host: '192.168.68.64',
      port: 1883,
      protocol: MqttProtocol.tcp,
      code: 'abcdefghjk234567',
      zigGateView: on,
    );
    Map<String, Object?> payload(HomeInvite i) {
      final c = Uri.parse(i.link()).queryParameters['c']!;
      return jsonDecode(
            utf8.decode(
              base64Url.decode(c.padRight((c.length + 3) ~/ 4 * 4, '=')),
            ),
          )
          as Map<String, Object?>;
    }

    String code(Map<String, Object?> j) =>
        base64Url.encode(utf8.encode(jsonEncode(j))).replaceAll('=', '');

    test('zg: 1 only when the chip is on, and it reads back', () {
      expect(payload(withView(true))['zg'], 1);
      expect(payload(withView(false)).containsKey('zg'), isFalse);
      expect(
        HomeInvite.fromCode(
          Uri.parse(withView(true).link()).queryParameters['c'],
        )!.zigGateView,
        isTrue,
      );
      expect(
        HomeInvite.fromCode(code(payload(withView(false))))!.zigGateView,
        isFalse,
      );
      // Only exactly 1.
      for (final other in [true, '1', 2]) {
        expect(
          HomeInvite.fromCode(
            code({...payload(withView(false)), 'zg': other}),
          )!.zigGateView,
          isFalse,
          reason: '$other',
        );
      }
    });

    test('taken only by a phone with no Home of its own', () {
      final zg = withView(true);
      expect(takesSharedZigGateView(zg, const []), isTrue);
      expect(
        takesSharedZigGateView(zg, [_home('d', host: demoHost)]),
        isTrue,
        reason: 'the demo is not a Home of its own',
      );
      expect(
        takesSharedZigGateView(zg, [_home('c1')]),
        isFalse,
        reason: 'a phone with its own Home ignores zg',
      );
      // Joining a Home it already has, its only one: taken.
      expect(takesSharedZigGateView(zg, [_home('c1')], joined: 'c1'), isTrue);
      expect(
        takesSharedZigGateView(zg, [_home('c1'), _home('c2')], joined: 'c1'),
        isFalse,
      );
      expect(takesSharedZigGateView(withView(false), const []), isFalse);
    });

    Future<SharedPreferences> openExisting(
      WidgetTester tester,
      List<Connection> homes,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = Uri.parse(withView(true).link()).queryParameters['c'];
      final router = GoRouter(
        initialLocation: '/join',
        routes: [
          GoRoute(
            path: '/join',
            builder: (_, __) => JoinHomeScreen(code: c),
          ),
          GoRoute(
            path: '/connections/:id/dashboards',
            builder: (_, s) => Text('dashboards ${s.pathParameters['id']}'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            connectionsStreamProvider.overrideWith(
              (ref) => Stream.value(homes),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open it'));
      await tester.pumpAndSettle();
      expect(find.text('dashboards c1'), findsOneWidget);
      return prefs;
    }

    testWidgets('joining the only Home it has: the view waits for its gates', (
      tester,
    ) async {
      final prefs = await openExisting(tester, [_home('c1')]);
      expect(prefs.getString(zigGateViewKey), 'c1');
      expect(prefs.getBool('ziggate_view_waiting'), isTrue);
    });

    Future<SharedPreferences> join(
      WidgetTester tester,
      List<Connection> homes,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final hub = FakeHub();
      addTearDown(hub.dispose);
      final c = Uri.parse(withView(true).link()).queryParameters['c'];
      final router = GoRouter(
        initialLocation: '/join',
        routes: [
          GoRoute(
            path: '/join',
            builder: (_, __) => JoinHomeScreen(code: c),
          ),
          GoRoute(
            path: '/connections/:id/dashboards',
            builder: (_, s) => Text('dashboards ${s.pathParameters['id']}'),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            connectionsStreamProvider.overrideWith(
              (ref) => Stream.value(homes),
            ),
            connectionRepoProvider.overrideWithValue(_Repo()),
            mqttManagerProvider.overrideWith((ref, _) async => hub),
            firstRunProvider.overrideWith(_FirstRun.new),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('join-home-add')));
      // No dashboards come: the wait runs out.
      await tester.pump(
        JoinHomeScreen.dashboardsWait + const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('dashboards new'), findsOneWidget);
      return prefs;
    }

    testWidgets('a fresh phone joining: the view waits for its gates', (
      tester,
    ) async {
      final prefs = await join(tester, const []);
      expect(prefs.getString(zigGateViewKey), 'new');
      expect(prefs.getBool('ziggate_view_waiting'), isTrue);
    });

    testWidgets('a phone with its own Home joining another: ignored', (
      tester,
    ) async {
      final prefs = await join(tester, [_home('c2', host: '10.0.0.2')]);
      expect(prefs.getString(zigGateViewKey), isNull);
    });

    testWidgets('a phone with another Home ignores it', (tester) async {
      final prefs = await openExisting(tester, [
        _home('c1'),
        _home('c2', host: '10.0.0.2'),
      ]);
      expect(prefs.getString(zigGateViewKey), isNull);
    });
  });
}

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

/// Adds the Home as `new`, nothing stored.
class _Repo implements ConnectionRepo {
  @override
  Future<String> create({
    required String name,
    required String host,
    required int port,
    required MqttProtocol protocol,
    String? username,
    String? password,
    int keepAliveSeconds = 60,
    bool autoConnect = false,
    String? remoteHost,
    ConnectionTransport? transport,
  }) async => 'new';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FirstRun extends FirstRun {
  _FirstRun(super.ref);

  @override
  Future<void> finish(String connectionId) async {}
}
