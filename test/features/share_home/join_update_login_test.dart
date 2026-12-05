import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/core/storage/secure_storage.dart';
import 'package:zigdash/data/database/daos/connection_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/share_home/home_share.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

class _MemSecure implements SecureStore {
  final m = <String, String>{};

  /// Set: a read waits for it.
  Completer<void>? holdRead;

  @override
  Future<void> writePassword(String id, String pw) async => m[id] = pw;

  @override
  Future<String?> readPassword(String id) async {
    await holdRead?.future;
    return m[id];
  }

  @override
  Future<void> deletePassword(String id) async => m.remove(id);
}

/// Saving the login fails.
class _FailingRepo extends ConnectionRepo {
  _FailingRepo(AppDatabase db, SecureStore secure)
    : super(ConnectionDao(db), secure);

  @override
  Future<void> setCredentials(
    String id, {
    required String username,
    required String password,
  }) async => throw StateError('disk full');
}

/// A home broker that isn't connected.
class _Broker extends MqttManager {
  _Broker()
    : super(
        config: const BrokerConfig(
          id: 'x',
          host: 'h',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );
}

HomeInvite invite({String? username, String? password}) => HomeInvite(
  name: 'Home',
  host: '10.0.2.2',
  port: 18883,
  protocol: MqttProtocol.tcp,
  username: username,
  password: password,
  code: 'hotfix1234567890',
);

/// The plan (people-broker-login.md): a phone that already has the home
/// takes the new login from a Share this home code.
void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late _MemSecure secure;
  late int managers;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.test(NativeDatabase.memory());
    secure = _MemSecure();
    managers = 0;
  });
  tearDown(() => db.close());

  /// The home on this phone, with [username] and [password].
  Future<void> saved({String? username, String? password}) async {
    final now = DateTime.now();
    await db
        .into(db.connections)
        .insert(
          ConnectionsCompanion.insert(
            id: 'h1',
            name: 'Home',
            host: '10.0.2.2',
            port: 18883,
            protocol: MqttProtocol.tcp,
            username: Value(username),
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (password != null) secure.m['h1'] = password;
  }

  ProviderContainer container({bool saveFails = false}) => ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
      secureStorageProvider.overrideWithValue(secure),
      if (saveFails)
        connectionRepoProvider.overrideWith((ref) => _FailingRepo(db, secure)),
      mqttManagerProvider.overrideWith((ref, _) async {
        managers++;
        return _Broker();
      }),
    ],
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> open(
    WidgetTester tester,
    HomeInvite code, {
    bool saveFails = false,
  }) async {
    final c = container(saveFails: saveFails);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          routerConfig: c.read(routerProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await settle(tester);
    c
        .read(routerProvider)
        .go(
          '${Routes.joinHome}?c='
          '${Uri.parse(code.link()).queryParameters['c']}',
        );
    await settle(tester);
    return c;
  }

  String location(ProviderContainer c) =>
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  final update = find.byKey(const Key('join-home-update'));
  final openIt = find.byKey(const Key('join-home-open'));

  testWidgets('the same username with a new password: updated, then the '
      'home opens', (tester) async {
    await saved(username: 'mqtt', password: 'old');
    final c = await open(tester, invite(username: 'mqtt', password: 'new'));
    expect(find.text('Update the login'), findsOneWidget);
    expect(openIt, findsNothing, reason: 'one button');
    // The home's manager, built with the old login.
    await tester.runAsync(() => c.read(mqttManagerProvider('h1').future));
    expect(managers, 1);

    await tester.tap(update);
    await settle(tester);

    expect(secure.m['h1'], 'new');
    final row = await db.select(db.connections).getSingle();
    expect(row.username, 'mqtt');
    expect(row.host, '10.0.2.2', reason: 'only the login changes');
    expect(location(c), Routes.homeDashboards('h1'));
    expect(managers, 2, reason: 'a new manager, with the new login');
    await unmount(tester);
  });

  testWidgets('a new username: updated', (tester) async {
    await saved(username: 'old', password: 'secret');
    await open(tester, invite(username: 'zigdash', password: 'secret'));
    await tester.tap(update);
    await settle(tester);
    expect((await db.select(db.connections).getSingle()).username, 'zigdash');
    expect(secure.m['h1'], 'secret');
    await unmount(tester);
  });

  testWidgets('a home saved with no login takes the one in the code', (
    tester,
  ) async {
    await saved();
    await open(tester, invite(username: 'mqtt', password: 'secret'));
    expect(update, findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the same login: unchanged, Open it', (tester) async {
    await saved(username: 'mqtt', password: 'secret');
    await open(tester, invite(username: 'mqtt', password: 'secret'));
    expect(update, findsNothing);
    expect(find.text('Open it'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets("a username alone doesn't show Update", (tester) async {
    await saved(username: 'old', password: 'secret');
    await open(tester, invite(username: 'mqtt'));
    expect(update, findsNothing);
    expect(openIt, findsOneWidget);
    await unmount(tester);
  });

  testWidgets('no flash of Open while the password is read', (tester) async {
    await saved(username: 'mqtt', password: 'old');
    secure.holdRead = Completer<void>();
    await open(tester, invite(username: 'mqtt', password: 'new'));
    expect(openIt, findsNothing);
    expect(update, findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    secure.holdRead!.complete();
    await settle(tester);
    expect(update, findsOneWidget);
    expect(openIt, findsNothing);
    await unmount(tester);
  });

  testWidgets('a save error says so and gives the button back', (
    tester,
  ) async {
    await saved(username: 'mqtt', password: 'old');
    final c = await open(
      tester,
      invite(username: 'mqtt', password: 'new'),
      saveFails: true,
    );
    await tester.tap(update);
    await settle(tester);
    expect(
      find.text("Couldn't save the connection. Please try again."),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(update).onPressed, isNotNull);
    expect(secure.m['h1'], 'old');
    expect(location(c), Routes.joinHome);
    await unmount(tester);
  });
}
