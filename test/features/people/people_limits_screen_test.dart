import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gates_providers.dart' show gateAtHomeProvider;
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_limits_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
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
const _enginePub = 'ZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW5naW5lZW4';

void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late List<Map<String, Object?>> sets;

  /// Whether the Engine answers a caps set at home.
  late bool engineUp;
  late StreamController<PeopleHubState> states;

  setUp(() async {
    SharedPreferences.setMockInitialValues({peopleOnKey('c1'): true});
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    await RemoteHomeStore(const FlutterSecureStorage()).write('c1', _login);
    hub = FakeHub();
    sets = [];
    engineUp = true;
    states = StreamController<PeopleHubState>.broadcast();
    hub.onPublish = (topic, body) {
      if (topic != PeopleTopics.set) return;
      final msg = hub.endpoint == MqttEndpoint.relay ? body : RemoteSeal.unseal(_key, base64.decode('${body['raw']}'));
      sets.add(msg!);
      if (!engineUp || hub.endpoint == MqttEndpoint.relay) return;
      hub.send(PeopleTopics.state, {
        'v': 1,
        'on': true,
        'caps': msg['caps'],
        'sealed': base64.encode(RemoteSeal.seal(_key, {'enginePub': _enginePub, 'at': DateTime.now().millisecondsSinceEpoch, 'dir': 's'})),
      });
    };
  });

  tearDown(() => states.close());

  Future<void> open(WidgetTester tester, {PeopleCaps? caps, bool atHome = true}) async {
    addTearDown(hub.dispose);
    if (!atHome) hub.endpoint = MqttEndpoint.relay;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        gateAtHomeProvider.overrideWith((ref, _) => atHome),
        peopleStateProvider.overrideWith((ref, _) async* {
          yield PeopleHubState(on: true, caps: caps);
          yield* states.stream;
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const PeopleLimitsScreen(connectionId: 'c1', wait: Duration(milliseconds: 300))),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  ChoiceChip chip(WidgetTester tester, int hour, int day) => tester.widget<ChoiceChip>(find.byKey(Key('people-cap-$hour-$day')));

  Map<String, (bool, bool)> chips(WidgetTester tester) => {
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          (c.key! as ValueKey<String>).value.replaceFirst('people-cap-', ''): (c.selected, c.onSelected != null),
      };

  testWidgets('at home: every chip, the current one selected', (tester) async {
    await open(tester, caps: const PeopleCaps(6, 30));
    expect(chips(tester), {
      '1-5': (false, true),
      '3-15': (false, true),
      '6-30': (true, true),
      '12-60': (false, true),
      '30-250': (false, true),
      '60-500': (false, true),
    });
  });

  testWidgets('no caps in the state: the Engine\'s own 12/60', (tester) async {
    await open(tester);
    expect(chip(tester, 12, 60).selected, isTrue);
  });

  testWidgets('caps with no chip: an extra selected chip with their values', (tester) async {
    await open(tester, caps: const PeopleCaps(4, 40));
    expect(find.text('4/40'), findsOneWidget);
    expect(chip(tester, 4, 40).selected, isTrue);
    expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).where((c) => c.selected), hasLength(1));
  });

  testWidgets('away: only chips at or below the current caps, both values', (tester) async {
    await open(tester, caps: const PeopleCaps(4, 40), atHome: false);
    expect(chips(tester), {
      '1-5': (false, true),
      '3-15': (false, true),
      '6-30': (false, false),
      '12-60': (false, false),
      '30-250': (false, false),
      '60-500': (false, false),
      '4-40': (true, true),
    });
  });

  testWidgets('at home: sealed caps, saved when the state matches, then back', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('people-cap-3-15')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(sets, hasLength(1));
    expect(sets.single['caps'], {'hour': 3, 'day': 15});
    expect(sets.single['dir'], 'c');
    expect(sets.single['at'], isA<int>());
    expect(find.text('Saved'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(PeopleLimitsScreen), findsNothing);
    expect(hub.open, isEmpty);
  });

  testWidgets('at home: no matching state in time, not saved, and stays', (tester) async {
    engineUp = false;
    await open(tester);
    await tester.tap(find.byKey(const Key('people-cap-30-250')));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(sets.single['caps'], {'hour': 30, 'day': 250});
    expect(find.text('Not saved'), findsOneWidget);
    expect(find.byType(PeopleLimitsScreen), findsOneWidget);
    expect(chip(tester, 12, 60).selected, isTrue);
  });

  testWidgets('away: through the relay, plain for it to seal; sent, then back', (tester) async {
    await open(tester, atHome: false);
    await tester.tap(find.byKey(const Key('people-cap-1-5')));
    await tester.pump();
    await tester.pump();
    expect(sets, [
      {
        'caps': {'hour': 1, 'day': 5},
      },
    ]);
    expect(find.text('Sent'), findsOneWidget);
    expect(chip(tester, 1, 5).selected, isTrue);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byType(PeopleLimitsScreen), findsNothing);
    expect(peopleKeptCaps(prefs, 'c1'), const PeopleCaps(1, 5));
  });

  testWidgets('the chips think home but the phone went through the relay: a higher one isn\'t sent', (tester) async {
    await open(tester, caps: const PeopleCaps(6, 30));
    hub.endpoint = MqttEndpoint.relay;
    await tester.tap(find.byKey(const Key('people-cap-30-250')));
    await tester.pumpAndSettle();
    expect(sets, isEmpty, reason: 'the Engine drops a higher one from away: never "Sent"');
    expect(find.text('Sent'), findsNothing);
    expect(peopleKeptCaps(prefs, 'c1'), isNull);
  });

  testWidgets('away, no caps in reach: the ones last seen or sent', (tester) async {
    await peopleKeepCaps(prefs, 'c1', const PeopleCaps(60, 500));
    await open(tester, atHome: false);
    expect(chip(tester, 60, 500).selected, isTrue);
    expect(chip(tester, 30, 250).onSelected, isNotNull);
  });

  testWidgets('away, kept caps with no chip: the extra chip, and only lower ones', (tester) async {
    await peopleKeepCaps(prefs, 'c1', const PeopleCaps(4, 40));
    await open(tester, atHome: false);
    expect(chip(tester, 4, 40).selected, isTrue);
    expect(chip(tester, 3, 15).onSelected, isNotNull);
    expect(chip(tester, 6, 30).onSelected, isNull);
  });

  Future<void> row(WidgetTester tester, {required bool on}) async {
    await prefs.setBool(peopleOnKey('c1'), on);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleStateProvider.overrideWith((ref, _) => Stream.value(PeopleHubState(on: on))),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: PeopleLimitsRow(connectionId: 'c1')),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the Limits row: while People is on', (tester) async {
    await row(tester, on: true);
    expect(find.text('Limits'), findsOneWidget);
  });

  testWidgets('the Limits row: none while People is off', (tester) async {
    await row(tester, on: false);
    expect(find.byKey(const Key('people-limits-row')), findsNothing);
  });

  test('the state reads caps', () {
    final s = PeopleHubState.parse(jsonEncode({'v': 1, 'on': true, 'caps': {'hour': 3, 'day': 15}}), null)!;
    expect(s.caps, const PeopleCaps(3, 15));
    expect(PeopleHubState.parse(jsonEncode({'v': 1, 'on': true, 'caps': {'hour': '3'}}), null)!.caps, isNull);
    expect(PeopleHubState.parse(jsonEncode({'v': 1, 'on': false}), null)!.caps, isNull);
  });
}
