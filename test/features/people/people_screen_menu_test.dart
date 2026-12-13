import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gates_providers.dart' show gateAtHomeProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_limits_screen.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';

import '../gates/fake_hub.dart';

const _home = 'h1';

final _login = RemoteHome(homeId: _home, url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: Uint8List(32));

/// The People server: the owner's lists, and a drop answered with [drop].
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  PeopleCall list = PeopleCall.ok;
  PeopleCall drop = PeopleCall.ok;

  /// Set: a drop waits for it.
  Completer<void>? holdDrop;

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async =>
      (list, list == PeopleCall.ok ? const [PeopleMember(person: 'p1', name: 'Gil', role: 'owner')] : const <PeopleMember>[]);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (list, const <PeopleInvite>[]);

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async => (list, const <PeopleLink>[]);

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async =>
      (list, list == PeopleCall.ok ? const [PeopleHome(home: _home, role: 'owner')] : const <PeopleHome>[], 0);

  @override
  Future<PeopleCall> dropService(RemoteHome login) async {
    calls.add('drop ${login.homeId}');
    await holdDrop?.future;
    return drop;
  }
}

/// People's ⋯ menu (people-navigation.md, change 4): Limits, and Turn off,
/// which closes People once the hub was told.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late _Verifier verifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({peopleOnKey('c1'): true});
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({'remote_home::c1': jsonEncode(_login.toJson())});
    // Away: the off goes through the relay.
    hub = FakeHub()..endpoint = MqttEndpoint.relay;
    verifier = _Verifier();
  });

  /// People, opened from a page under it, as the gate's page opens it.
  Future<void> open(WidgetTester tester) async {
    addTearDown(hub.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        gateAtHomeProvider.overrideWith((ref, _) => false),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const PeopleScreen(home: _home, connectionId: 'c1', name: 'Beach house'),
              )),
              child: const Text('gate page'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('gate page'));
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsOneWidget);
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.byKey(const Key('people-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(item)));
    await tester.pumpAndSettle();
  }

  final off = find.widgetWithText(FilledButton, 'Turn off');

  testWidgets('the ⋯ menu: Limits and Turn off; + stays the main action', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('people-menu')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('people-menu-limits')), matching: find.text('Limits')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('people-menu-off')), matching: find.text('Turn off')), findsOneWidget);
    expect(find.byKey(const Key('people-add')), findsOneWidget);
  });

  testWidgets('Limits opens, also while the People server can\'t be reached', (tester) async {
    verifier.list = PeopleCall.unreachable;
    await open(tester);
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    await choose(tester, 'people-menu-limits');
    expect(find.byType(PeopleLimitsScreen), findsOneWidget);
  });

  testWidgets('Turn off asks, turns People off through the hub, and closes', (tester) async {
    await open(tester);
    await choose(tester, 'people-menu-off');
    expect(find.text('Turn People off?'), findsOneWidget);
    await tester.tap(off);
    await tester.pumpAndSettle();
    expect(hub.published.single.$1, PeopleTopics.set);
    expect(hub.published.single.$2, {'off': true});
    expect(verifier.calls, ['drop $_home']);
    expect(prefs.getBool(peopleOnKey('c1')), isFalse);
    expect(find.byType(PeopleScreen), findsNothing);
    expect(find.text('gate page'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Cancel: nothing sent, People stays', (tester) async {
    await open(tester);
    await choose(tester, 'people-menu-off');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(hub.published, isEmpty);
    expect(find.byType(PeopleScreen), findsOneWidget);
  });

  testWidgets('the server not reached: off at the hub, People closes saying it will finish later', (tester) async {
    verifier.drop = PeopleCall.unreachable;
    await open(tester);
    await choose(tester, 'people-menu-off');
    await tester.tap(off);
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsNothing);
    expect(find.text("Couldn't reach the server; it will finish later"), findsOneWidget);
  });

  testWidgets('the hub not answering: People stays, with the line, and still on', (tester) async {
    await open(tester);
    hub.drop();
    await choose(tester, 'people-menu-off');
    await tester.tap(off);
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsOneWidget);
    expect(find.text("The hub didn't answer. Try again."), findsOneWidget);
    expect(verifier.calls, isEmpty);
    expect(prefs.getBool(peopleOnKey('c1')), isTrue);
  });

  testWidgets('while it runs, the screen\'s other actions wait', (tester) async {
    verifier.holdDrop = Completer<void>();
    await open(tester);
    await choose(tester, 'people-menu-off');
    await tester.tap(off);
    await tester.pumpAndSettle();
    expect((tester.widget(find.byKey(const Key('people-menu'))) as PopupMenuButton).enabled, isFalse);
    await tester.tap(find.byKey(const Key('people-home-name')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-name-field')), findsNothing, reason: 'no rename while it runs');
    verifier.holdDrop!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsNothing);
  });
}
