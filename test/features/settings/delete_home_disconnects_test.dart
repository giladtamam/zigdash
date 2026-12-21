import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/last_known/last_known_db.dart';
import 'package:zigdash/data/last_known/last_known_store.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/home_settings_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

void main() {
  testWidgets('Delete home closes its broker connection at once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    var open = 0, connects = 0;
    late ServerSocket server;
    late ProviderContainer c;
    late String home;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.test(NativeDatabase.memory());
      final last = LastKnownDb.test(NativeDatabase.memory());
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((s) {
        open++;
        s.listen(
          (b) {
            if (b.first == 0x10) {
              connects++;
              s.add([0x20, 2, 0, 0]);
            }
            if (b.first == 0xC0) s.add([0xD0, 0]);
          },
          onDone: () {
            open--;
            s.destroy();
          },
          onError: (_) {},
        );
      });
      c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          lastKnownStoreProvider.overrideWithValue(LastKnownStore(() => last)),
        ],
      );
      home = await c
          .read(connectionRepoProvider)
          .create(
            name: 'Cabin',
            host: '127.0.0.1',
            port: server.port,
            protocol: MqttProtocol.tcp,
          );
      final m = await c.read(mqttManagerProvider(home).future);
      await m.status$.firstWhere((s) => s == MqttStatus.connected);
    });
    final manager = c.read(mqttManagerProvider(home)).requireValue;
    Future<void> settle([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('START')),
          routes: [
            GoRoute(
              path: 'home',
              builder: (_, _) => HomeSettingsScreen(connectionId: home),
            ),
          ],
        ),
      ],
      initialLocation: '/home',
      errorBuilder: (_, s) => Scaffold(body: Text('ELSEWHERE ${s.uri}')),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await settle();
    expect(manager.isConnected, isTrue);
    expect(open, 1);
    await tester.tap(find.text('Delete home'));
    await settle(3);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(100);
    final left = await tester.runAsync(
      () => c.read(connectionRepoProvider).getById(home),
    );
    expect(left, isNull);
    expect(find.byType(HomeSettingsScreen), findsNothing);
    expect(manager.isConnected, isFalse);
    expect(open, 0, reason: 'the broker socket is closed');
    expect(connects, 1, reason: 'and nothing connects again');
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      c.dispose();
      await server.close();
    });
    await tester.pump(const Duration(seconds: 20));
  });
}
