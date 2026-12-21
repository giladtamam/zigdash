// Home settings' Remote control row where Plus is sold
// (docs/design/pro-subscription.md): it names Plus, never Pro.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/chat/chat_linker.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/settings/screens/home_settings_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/founder.dart';
import 'package:zigdash/remote/remote_setup.dart';

import '../pro/plus_words.dart';

final _home = Connection(
  transport: ConnectionTransport.mqtt,
  id: 'c1',
  name: 'Home',
  host: '192.168.1.10',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Future<void> _open(WidgetTester tester, {bool? plus, ProKind kind = ProKind.none}) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final p = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([_home])),
      homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
      remoteHomeProvider.overrideWith((ref, _) async => null),
      founderStatusProvider.overrideWith((ref, _) async => null),
      chatRowStateProvider.overrideWith((ref, _) => ChatRowState.noPro),
      if (plus != null) proPlusBuildProvider.overrideWithValue(plus),
      proKindProvider.overrideWith((ref) => kind),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: HomeSettingsScreen(connectionId: 'c1'),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final remote = find.byKey(const Key('home-remote'));
  final chat = find.byKey(const Key('home-chat'));

  testWidgets('the Play build without Plus: Remote control and Chat name Plus, and nothing on the page names Pro',
      (tester) async {
    await _open(tester, plus: true);
    expect(find.descendant(of: remote, matching: find.text('Control this home from anywhere, with Plus')), findsOneWidget);
    expect(find.descendant(of: chat, matching: find.text('Part of ZigDash Plus')), findsOneWidget);
    expectNoProWords(tester, atLeast: 10);
  });

  testWidgets('an owner of Pro keeps reading "with Pro": that is what they own', (tester) async {
    await _open(tester, plus: true, kind: ProKind.owner);
    expect(find.descendant(of: remote, matching: find.text('Control this home from anywhere, with Pro')), findsOneWidget);
  });

  testWidgets('where Pro is sold the row says what it always said', (tester) async {
    await _open(tester);
    expect(find.descendant(of: remote, matching: find.text('Control this home from anywhere, with Pro')), findsOneWidget);
    expectShown(tester, 'Part of ZigDash Pro (not included in the trial)');
  });
}
