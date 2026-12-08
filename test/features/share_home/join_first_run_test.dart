import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/daos/connection_dao.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/onboarding/onboarding_provider.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/share_home/home_share.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

class _MemSecure implements SecureStore {
  final _m = <String, String>{};

  @override
  Future<void> writePassword(String id, String pw) async => _m[id] = pw;

  @override
  Future<String?> readPassword(String id) async => _m[id];

  @override
  Future<void> deletePassword(String id) async => _m.remove(id);
}

/// A secure store whose password write waits for [release]: the home is
/// being saved while the user leaves.
class _SlowSecure extends _MemSecure {
  final release = Completer<void>();

  @override
  Future<void> writePassword(String id, String pw) async {
    await release.future;
    await super.writePassword(id, pw);
  }
}

/// Saving the home fails.
class _FailingRepo extends ConnectionRepo {
  _FailingRepo(AppDatabase db) : super(ConnectionDao(db), _MemSecure());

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
  }) async => throw StateError('disk full');
}

/// A home broker that isn't connected; the shared dashboards come (or
/// fail) through [dashboards].
class _Broker extends MqttManager {
  _Broker(this.dashboards)
    : super(
        config: const BrokerConfig(
          id: 'x',
          host: 'h',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final Stream<MqttRxMessage> dashboards;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) =>
      pattern == invite.dashboardsTopic ? dashboards : super.subscribe(pattern);
}

const invite = HomeInvite(
  name: 'Home',
  host: '10.0.2.2',
  port: 18883,
  protocol: MqttProtocol.tcp,
  code: 'hotfix1234567890',
);

/// 3.9.1: a new phone joining a shared home through the real router ends
/// first run, so the home opens now and after a restart, not Welcome.
void main() {
  final joinLocation =
      '${Routes.joinHome}?c=${Uri.parse(invite.link()).queryParameters['c']}';

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  /// The dashboards never come: the code was hidden on the other phone.
  Stream<MqttRxMessage> none() => Stream.error(TimeoutException('none'));

  ProviderContainer container({
    Stream<MqttRxMessage> Function()? dashboards,
    SecureStore? secure,
    bool saveFails = false,
  }) => ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      secureStorageProvider.overrideWithValue(secure ?? _MemSecure()),
      if (saveFails)
        connectionRepoProvider.overrideWith((ref) => _FailingRepo(db)),
      mqttManagerProvider.overrideWith(
        (ref, _) async => _Broker((dashboards ?? none)()),
      ),
    ],
  );

  Widget app(ProviderContainer c) => UncontrolledProviderScope(
    container: c,
    child: MaterialApp.router(
      routerConfig: c.read(routerProvider),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  );

  String location(ProviderContainer c) =>
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<String> joinedHomeId() async =>
      (await db.select(db.connections).getSingle()).id;

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets('a fresh install joining a shared home opens it, and again '
      'after a restart', (tester) async {
    // No broker: the dashboards don't come, the home is added anyway.
    final c = container();
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c));
    await settle(tester);
    expect(find.text('Find my setup'), findsOneWidget, reason: 'Welcome');

    c.read(routerProvider).go(joinLocation);
    await settle(tester);
    await tester.tap(find.byKey(const Key('join-home-add')));
    await settle(tester);

    final id = await joinedHomeId();
    expect(prefs.getBool('onboarding_complete'), isTrue);
    expect(location(c), Routes.homeDashboards(id));
    expect(find.text('Find my setup'), findsNothing);
    await unmount(tester);

    // Restart: a new app on the same storage.
    final again = container();
    addTearDown(again.dispose);
    expect(again.read(onboardingProvider).needsOnboarding, isFalse);
    await tester.pumpWidget(app(again));
    await settle(tester);
    expect(location(again), Routes.homeDashboards(id));
    expect(find.text('Find my setup'), findsNothing);
    await unmount(tester);
  });

  testWidgets('leaving during the dashboards wait still ends first run '
      '(the 3.9.0 trap)', (tester) async {
    // The dashboards are slow: the screen waits for them.
    final dashboards = StreamController<MqttRxMessage>.broadcast();
    addTearDown(dashboards.close);
    final c = container(dashboards: () => dashboards.stream);
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c));
    await settle(tester);
    c.read(routerProvider).go(joinLocation);
    await settle(tester);
    await tester.tap(find.byKey(const Key('join-home-add')));
    await settle(tester);

    // Mid-join the screen doesn't turn into "already on this phone".
    expect(find.text('Open it'), findsNothing);
    expect(prefs.getBool('onboarding_complete'), isTrue);

    // The user leaves (Close) before the dashboards arrive.
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    final id = await joinedHomeId();
    expect(find.text('Find my setup'), findsNothing);
    expect(location(c), isNot(Routes.setup));

    dashboards.addError(TimeoutException('none'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(location(c), isNot(Routes.setup));
    await unmount(tester);

    final again = container();
    addTearDown(again.dispose);
    await tester.pumpWidget(app(again));
    await settle(tester);
    expect(location(again), Routes.homeDashboards(id));
    await unmount(tester);
  });

  testWidgets('"Open it" on a phone stuck by 3.9.0 ends first run', (
    tester,
  ) async {
    // The home saved, first run never ended: what 3.9.0 left behind.
    final now = DateTime.now();
    await db
        .into(db.connections)
        .insert(
          ConnectionsCompanion.insert(
            id: 'h1',
            name: 'Home',
            host: invite.host,
            port: invite.port,
            protocol: invite.protocol,
            createdAt: now,
            updatedAt: now,
          ),
        );
    final c = container();
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c));
    await settle(tester);
    c.read(routerProvider).go(joinLocation);
    await settle(tester);

    await tester.tap(find.text('Open it'));
    await settle(tester);
    expect(prefs.getBool('onboarding_complete'), isTrue);
    expect(location(c), Routes.homeDashboards('h1'));
    await unmount(tester);
  });

  testWidgets('leaving while the home is being saved still ends first run, '
      'without an error', (tester) async {
    const withLogin = HomeInvite(
      name: 'Home',
      host: '10.0.2.2',
      port: 18883,
      protocol: MqttProtocol.tcp,
      username: 'mqtt',
      password: 'secret',
      code: 'hotfix1234567890',
    );
    final slow = _SlowSecure();
    final c = container(secure: slow);
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c));
    await settle(tester);
    c.read(routerProvider).go(
      '${Routes.joinHome}?c='
      '${Uri.parse(withLogin.link()).queryParameters['c']}',
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('join-home-add')));
    await settle(tester);
    expect(prefs.getBool('onboarding_complete'), isNull, reason: 'saving');

    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    slow.release.complete();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(prefs.getBool('onboarding_complete'), isTrue);
    final id = await joinedHomeId();
    await unmount(tester);

    final again = container();
    addTearDown(again.dispose);
    await tester.pumpWidget(app(again));
    await settle(tester);
    expect(location(again), Routes.homeDashboards(id));
    await unmount(tester);
  });

  testWidgets('a join that fails to save gives the screen back and says so', (
    tester,
  ) async {
    final c = container(saveFails: true);
    addTearDown(c.dispose);
    await tester.pumpWidget(app(c));
    await settle(tester);
    c.read(routerProvider).go(joinLocation);
    await settle(tester);
    await tester.tap(find.byKey(const Key('join-home-add')));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.text("Couldn't save the connection. Please try again."),
      findsOneWidget,
    );
    final add = tester.widget<FilledButton>(
      find.byKey(const Key('join-home-add')),
    );
    expect(add.onPressed, isNotNull, reason: 'no spinner forever');
    expect(find.text('Add home'), findsOneWidget);
    expect(prefs.getBool('onboarding_complete'), isNull);
    await unmount(tester);
  });
}
