// The kept "Zigbee2MQTT seen" flag of a Home Assistant home
// (docs/design/plus-all-z2m.md §3): what widens remote control to it.

import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/daos/connection_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/last_known/last_known_db.dart';
import 'package:zigdash/data/last_known/last_known_store.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/onboarding/setup/setup_creator.dart';
import 'package:zigdash/features/onboarding/setup/setup_providers.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_screen.dart';
import 'package:zigdash/features/pro/sale_card.dart';
import 'package:zigdash/core/review/review_prompt_controller.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/home_settings_screen.dart';
import 'package:zigdash/features/support/support_log.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_setup.dart';
import 'package:zigdash/remote/z2m_seen.dart';

import '../mqtt/fake_z2m_page.dart';

class _MemSecure implements SecureStore {
  final m = <String, String>{};
  @override
  Future<void> writePassword(String id, String pw) async => m[id] = pw;
  @override
  Future<String?> readPassword(String id) async => m[id];
  @override
  Future<void> deletePassword(String id) async => m.remove(id);
}

Connection _home(String id, {ConnectionTransport transport = ConnectionTransport.homeAssistant, String? host}) => Connection(
  transport: transport,
  id: id,
  name: 'Home',
  host: host ?? (transport == ConnectionTransport.homeAssistant ? 'http://192.168.1.20:8123' : '192.168.1.10'),
  port: 8123,
  protocol: MqttProtocol.ws,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// A connection as [watchForZ2m] sees it.
class _Mgr implements MqttManager {
  final statuses = StreamController<MqttStatus>.broadcast(sync: true);
  final topics = <String, StreamController<MqttRxMessage>>{};
  final subscribed = <String>[];
  final unsubscribed = <String>[];
  MqttEndpoint? endpoint;

  @override
  Stream<MqttStatus> get status$ => statuses.stream;

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    subscribed.add(pattern);
    return (topics[pattern] ??= StreamController<MqttRxMessage>.broadcast(sync: true)).stream;
  }

  @override
  void unsubscribe(String pattern) => unsubscribed.add(pattern);

  void connected(MqttEndpoint at) {
    endpoint = at;
    statuses.add(MqttStatus.connected);
  }

  void say(String topic, String payload, {int generation = 1}) => topics[topic]!.add(
    MqttRxMessage(topic: topic, payload: payload, receivedAt: DateTime(2026), connectionGeneration: generation),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _info = '{"version":"2.14.4","config":{"advanced":{}}}';

void main() {
  group('the flag', () {
    test('is kept: set once, there at the next start, gone with the home', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      ProviderContainer start() {
        final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
        addTearDown(c.dispose);
        return c;
      }

      final a = start();
      expect(a.read(haZ2mSeenProvider), isEmpty);
      await a.read(haZ2mSeenProvider.notifier).add('ha1');
      await a.read(haZ2mSeenProvider.notifier).add('ha1');
      await a.read(haZ2mSeenProvider.notifier).add('ha2');
      expect(prefs.getStringList(haZ2mSeenKey), ['ha1', 'ha2']);

      final b = start();
      expect(b.read(haZ2mSeenProvider), {'ha1', 'ha2'});
      expect(b.read(haZ2mSeenProvider.notifier).has('ha1'), isTrue);
      await b.read(haZ2mSeenProvider.notifier).remove('ha1');
      expect(prefs.getStringList(haZ2mSeenKey), ['ha2']);
      expect(start().read(haZ2mSeenProvider), {'ha2'});
    });

    test('without preferences nothing is kept, and nothing throws', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(haZ2mSeenProvider), isEmpty);
      await c.read(haZ2mSeenProvider.notifier).add('ha1');
      expect(c.read(haZ2mSeenProvider), {'ha1'});
    });

    test('everything that asks whether remote control fits follows it the moment it is set', () async {
      SharedPreferences.setMockInitialValues({ReviewPromptController.kSessions: 30});
      final prefs = await SharedPreferences.getInstance();
      final homes = [_home('ha1')];
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionsStreamProvider.overrideWith((ref) => Stream.value(homes)),
          connectionByIdProvider.overrideWith((ref, id) async => homes.firstWhere((h) => h.id == id)),
          proPlusBuildProvider.overrideWithValue(false),
          proStatusProvider.overrideWith((ref) => ProStatus.locked),
          proPendingProvider.overrideWith((ref) => false),
          remoteHomeProvider.overrideWith((ref, _) async => null),
        ],
      );
      addTearDown(c.dispose);
      final fits = <bool>[];
      c.listen(remoteFitsProvider('ha1'), (_, v) => fits.add(v), fireImmediately: true);
      c.listen(proRemoteLineProvider, (_, _) {});
      c.listen(saleCardLineProvider('ha1'), (_, _) {});
      c.listen(peopleFitsProvider('ha1'), (_, _) {});
      c.listen(proPeopleLineProvider, (_, _) {});
      await pumpEventQueue();
      expect(c.read(remoteFitsProvider('ha1')), isFalse);
      expect(c.read(proRemoteLineProvider), isFalse);
      // A ZHA-only home keeps its Home Assistant line.
      expect(c.read(saleCardLineProvider('ha1')), SaleCardLine.homeAssistant);

      await c.read(haZ2mSeenProvider.notifier).add('ha1');
      await pumpEventQueue();
      expect(fits, [false, true]);
      expect(c.read(proRemoteLineProvider), isTrue);
      expect(c.read(saleCardLineProvider('ha1')), SaleCardLine.remote);
      // People and Chat stay with homes on their broker.
      expect(c.read(peopleFitsProvider('ha1')), isFalse);
      expect(c.read(proPeopleLineProvider), isFalse);
    });

    test('the Plus screen promises Chat only where a home is on its broker', () async {
      Future<(bool, bool)> lines(List<Connection> homes) async {
        final c = ProviderContainer(
          overrides: [connectionsStreamProvider.overrideWith((ref) => Stream.value(homes))],
        );
        addTearDown(c.dispose);
        c.listen(proRemoteLineProvider, (_, _) {});
        c.listen(proPeopleLineProvider, (_, _) {});
        await pumpEventQueue();
        return (c.read(proRemoteLineProvider), c.read(proPeopleLineProvider));
      }

      expect(await lines([]), (true, true));
      expect(await lines([_home('d', transport: ConnectionTransport.mqtt, host: demoHost)]), (true, true));
      expect(await lines([_home('b', transport: ConnectionTransport.mqtt)]), (true, true));
      expect(await lines([_home('p', transport: ConnectionTransport.z2mPage)]), (true, false));
      expect(await lines([_home('ha')]), (false, false));
      expect(
        await lines([_home('ha'), _home('p', transport: ConnectionTransport.z2mPage), _home('b', transport: ConnectionTransport.mqtt)]),
        (true, true),
      );
    });
  });

  group('seeding at the first connect', () {
    late _Mgr mgr;
    late int seen;
    late void Function() stop;

    void watch({String? base}) {
      mgr = _Mgr();
      seen = 0;
      stop = watchForZ2m(mgr, base: () async => base, onSeen: () => seen++);
    }

    const topic = 'zigbee2mqtt/bridge/info';

    test("Zigbee2MQTT's info sets it, once, and the subscribe is dropped", () async {
      watch();
      expect(mgr.subscribed, isEmpty, reason: 'nothing before a connection');
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      expect(mgr.subscribed, [topic]);
      mgr.say(topic, _info);
      expect(seen, 1);
      expect(mgr.unsubscribed, [topic]);
      expect(mgr.topics[topic]!.hasListener, isFalse);
      // A reconnect asks nothing again.
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      expect(mgr.subscribed, [topic]);
      expect(seen, 1);
    });

    test('asked once: a reconnect before the answer does not subscribe again', () async {
      watch();
      mgr.connected(MqttEndpoint.local);
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      mgr.connected(MqttEndpoint.remote);
      await pumpEventQueue();
      expect(mgr.subscribed, [topic]);
      mgr.say(topic, _info);
      expect(seen, 1);
    });

    test('an older home keeps its custom base topic', () async {
      watch(base: 'z2m/attic');
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      expect(mgr.subscribed, ['z2m/attic/bridge/info']);
    });

    test('what is not Zigbee2MQTT\'s info does not count: cleared, no version, not JSON, saved earlier', () async {
      watch();
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      mgr.say(topic, '');
      mgr.say(topic, '{}');
      mgr.say(topic, 'online');
      mgr.say(topic, '[]');
      mgr.say(topic, _info, generation: -1);
      expect(seen, 0);
      expect(mgr.unsubscribed, isEmpty);
      mgr.say(topic, _info);
      expect(seen, 1);
    });

    test('skipped on the relay; asked on the first connection at the home', () async {
      watch();
      mgr.connected(MqttEndpoint.relay);
      await pumpEventQueue();
      expect(mgr.subscribed, isEmpty);
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      expect(mgr.subscribed, [topic]);
      // Back on the relay before the answer: what arrives there is not taken.
      mgr.endpoint = MqttEndpoint.relay;
      mgr.say(topic, _info);
      expect(seen, 0);
      mgr.endpoint = MqttEndpoint.local;
      mgr.say(topic, _info);
      expect(seen, 1);
    });

    test('dropped with the manager: nothing is set afterwards', () async {
      watch();
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      stop();
      expect(mgr.topics[topic]!.hasListener, isFalse);
      expect(mgr.statuses.hasListener, isFalse);
      expect(seen, 0);
    });

    test('stopped before an answer, and again after one: the topic is given back once', () async {
      watch();
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      stop();
      stop();
      expect(mgr.unsubscribed, [topic]);

      watch();
      mgr.connected(MqttEndpoint.local);
      await pumpEventQueue();
      mgr.say(topic, _info);
      stop();
      expect(seen, 1);
      expect(mgr.unsubscribed, [topic]);
    });

    test('stopped before it ever connected: nothing to give back', () async {
      watch();
      stop();
      expect(mgr.subscribed, isEmpty);
      expect(mgr.unsubscribed, isEmpty);
    });

    // The manager counts who holds a topic: giving this one back must not
    // take Zigbee2MQTT's info from the home's other listeners.
    test("on a real connection: the home's other listeners keep the topic after it is given back", () async {
      final page = FakeZ2mPage();
      final real = page.manager(id: 'ha1');
      addTearDown(real.dispose);
      final got = <String>[];
      final other = real.subscribe(topic).listen((m) => got.add(m.payload));
      addTearDown(other.cancel);
      var hits = 0;
      final end = watchForZ2m(real, base: () async => null, onSeen: () => hits++);
      await real.connect();
      await pumpEventQueue();
      expect(hits, 1, reason: "the page's own bridge/info");
      end();
      got.clear();
      page.publish('bridge/info', {'version': '2.14.5', 'config': <String, Object?>{}});
      await pumpEventQueue();
      expect(got, hasLength(1));
      expect(got.single, contains('2.14.5'));
      expect(hits, 1);
    });

    test('stopped while the base topic is still being read: never subscribes', () async {
      mgr = _Mgr();
      final base = Completer<String?>();
      stop = watchForZ2m(mgr, base: () => base.future, onSeen: () => fail('not seen'));
      mgr.connected(MqttEndpoint.local);
      stop();
      base.complete('zigbee2mqtt');
      await pumpEventQueue();
      expect(mgr.subscribed, isEmpty);
    });
  });

  // A watch of the flag would rebuild the manager, and reconnect, the
  // moment it is set.
  test("setting the flag does not rebuild the home's connection", () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);
    final secure = _MemSecure();
    final repo = ConnectionRepo(ConnectionDao(db), secure);
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        secureStorageProvider.overrideWithValue(secure),
        connectionRepoProvider.overrideWithValue(repo),
        lastKnownStoreProvider.overrideWithValue(LastKnownStore(() => throw StateError('no disk'))),
        supportLogProvider.overrideWithValue(SupportLog(read: () async => null, write: (_) async {})),
      ],
    );
    addTearDown(c.dispose);
    // Nothing listens on this port: the home never connects here.
    final id = await repo.create(
      name: 'Home', host: 'http://127.0.0.1:1', port: 1,
      protocol: MqttProtocol.ws, transport: ConnectionTransport.homeAssistant,
    );
    final before = await c.read(mqttManagerProvider(id).future);
    expect(before.config.viaHomeAssistant, isTrue);
    var rebuilt = 0;
    c.listen(mqttManagerProvider(id), (_, _) => rebuilt++);
    final fits = c.listen(remoteFitsProvider(id), (_, _) {});
    await c.read(connectionByIdProvider(id).future);
    await pumpEventQueue();
    expect(fits.read(), isFalse);

    await c.read(haZ2mSeenProvider.notifier).add(id);
    await pumpEventQueue();
    expect(fits.read(), isTrue);
    expect(identical(await c.read(mqttManagerProvider(id).future), before), isTrue);
    expect(rebuilt, 0);
  });

  // Setup only gets through Home Assistant when Zigbee2MQTT answered
  // there, so the flag is there from the start; a home on its broker
  // never gets one.
  group('at setup', () {
    for (final transport in [ConnectionTransport.homeAssistant, ConnectionTransport.mqtt, ConnectionTransport.z2mPage]) {
      test('a new ${transport.name} home: ${transport == ConnectionTransport.homeAssistant ? 'set' : 'not set'}', () async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase.test(NativeDatabase.memory());
        addTearDown(db.close);
        final secure = _MemSecure();
        final repo = ConnectionRepo(ConnectionDao(db), secure);
        final c = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            secureStorageProvider.overrideWithValue(secure),
            connectionRepoProvider.overrideWithValue(repo),
            supportLogProvider.overrideWithValue(SupportLog(read: () async => null, write: (_) async {})),
          ],
        );
        addTearDown(c.dispose);
        final id = await repo.create(
          name: 'Home',
          host: transport == ConnectionTransport.homeAssistant ? 'http://127.0.0.1:1' : '127.0.0.1',
          port: 1,
          protocol: MqttProtocol.ws,
          transport: transport,
        );
        // The app's own coordinator: what it does once the home is saved.
        final coordinator = c.listen(setupCoordinatorProvider, (_, _) {});
        await coordinator.read().onCreated!(SetupResult(connectionId: id, dashboardId: 'd1', panelCount: 0));
        final set = transport == ConnectionTransport.homeAssistant;
        expect(c.read(haZ2mSeenProvider), set ? {id} : isEmpty);
        expect(prefs.getStringList(haZ2mSeenKey) ?? const <String>[], set ? [id] : isEmpty);
        if (set) expect(remoteFits((await repo.getById(id))!, c.read(haZ2mSeenProvider)), isTrue);
      });
    }
  });

  testWidgets('"Delete home" takes the flag with the home, and leaves another home\'s', (tester) async {
    SharedPreferences.setMockInitialValues({
      haZ2mSeenKey: <String>['ha1', 'ha2'],
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = _DeleteRepo();
    final lastKnown = LastKnownDb.test(NativeDatabase.memory());
    addTearDown(lastKnown.close);
    final homes = StreamController<List<Connection>>.broadcast();
    addTearDown(homes.close);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('back')),
          routes: [GoRoute(path: 'home', builder: (_, _) => const HomeSettingsScreen(connectionId: 'ha1'))],
        ),
        GoRoute(path: Routes.start, builder: (_, _) => const Scaffold(body: Text('start'))),
      ],
    );
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionRepoProvider.overrideWithValue(repo),
          connectionsStreamProvider.overrideWith((ref) async* {
            yield [_home('ha1'), _home('ha2')];
            yield* homes.stream;
          }),
          connectionByIdProvider.overrideWith((ref, id) => _home(id)),
          lastKnownStoreProvider.overrideWithValue(LastKnownStore(() => lastKnown)),
          homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          remoteHomeProvider.overrideWith((ref, _) async => null),
          founderStatusProvider.overrideWith((ref, _) async => null),
          proStatusProvider.overrideWith((ref) => ProStatus.locked),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context, listen: false);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    expect(container.read(haZ2mSeenProvider), {'ha1', 'ha2'});
    await tester.tap(find.text('Delete home'));
    await settle();
    await tester.tap(find.text('Delete'));
    await settle();
    await tester.pump(const Duration(seconds: 2));
    await settle();
    expect(repo.deleted, ['ha1']);
    expect(container.read(haZ2mSeenProvider), {'ha2'});
    expect(prefs.getStringList(haZ2mSeenKey), ['ha2']);
    expect(find.text('back'), findsOneWidget);
  });
}

/// The stored homes, as far as "Delete home" asks.
class _DeleteRepo implements ConnectionRepo {
  final deleted = <String>[];

  @override
  Future<String?> readPassword(String id) async => null;

  @override
  Future<void> delete(String id) async => deleted.add(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
