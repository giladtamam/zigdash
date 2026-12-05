import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_providers.dart' show EngineView;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_setup_entry.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/shelly.dart';
import 'package:flutter/material.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/engine_providers.dart' show engineViewProvider;
import 'package:zigdash/features/devices/devices_providers.dart'
    show baseTopicOverrideProvider;
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';
import 'fake_shelly_link.dart';

Map<String, Object?> _switch(String type, {String? ep}) => {
  'type': type,
  'features': [
    {
      'type': 'binary',
      'name': 'state',
      'property': ep == null ? 'state' : 'state_$ep',
      'access': 7,
      'value_on': 'ON',
      'value_off': 'OFF',
    },
  ],
};

void main() {
  group('which gangs can become a gate', () {
    test('a one-gang relay: the whole device', () {
      expect(gateRelayEndpoints(classifyExposes([_switch('switch')])), [null]);
    });

    test('a two-gang relay: none yet (its settings are per gang)', () {
      expect(
        gateRelayEndpoints(
          classifyExposes([
            _switch('switch', ep: 'l1'),
            _switch('switch', ep: 'l2'),
          ]),
        ),
        isEmpty,
      );
    });

    test('a light, or a garage controller (its own pulse): none', () {
      expect(gateRelayEndpoints(classifyExposes([_switch('light')])), isEmpty);
      expect(
        gateRelayEndpoints(
          classifyExposes([
            _switch('switch'),
            {
              'type': 'binary',
              'property': 'trigger',
              'access': 2,
              'value_on': true,
              'value_off': false,
            },
          ]),
        ),
        isEmpty,
      );
    });
  });

  group('the relay as setup opens it (gateRelayNow)', () {
    const ieee = '0x00124b0012345678';
    Z2mDevice relay(String name) =>
        Z2mDevice(friendlyName: name, type: 'Router', ieeeAddress: ieee);
    const lamp = Z2mDevice(
      friendlyName: 'Lamp',
      type: 'Router',
      ieeeAddress: '0x2',
    );

    ProviderContainer container(StreamController<List<Z2mDevice>> lists) {
      final c = ProviderContainer(
        overrides: [
          bridgeDevicesStreamProvider.overrideWith((ref, _) => lists.stream),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(lists.close);
      return c;
    }

    test('just renamed: waits for the list that shows the new name', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      Z2mDevice? got;
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee.toUpperCase(),
        expectName: 'Gate',
      ).then((d) => got = d);
      lists.add([relay(ieee), lamp]);
      await pumpEventQueue();
      expect(got, isNull, reason: 'the list from before the rename');
      lists.add([relay('Gate'), lamp]);
      await done;
      expect(got?.friendlyName, 'Gate');
    });

    test('the name never shows: the newest list\'s name', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee,
        expectName: 'Gate',
        wait: const Duration(milliseconds: 200),
      );
      lists
        ..add([relay(ieee)])
        ..add([relay('Front gate')]);
      expect((await done)?.friendlyName, 'Front gate');
    });

    test('not in the list: none', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee,
        expectName: 'Gate',
        wait: const Duration(milliseconds: 100),
      );
      lists.add([lamp]);
      expect(await done, isNull);
    });

    test('no name expected: the first list', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(c, 'c1', 'zigbee2mqtt', ieee);
      lists.add([relay('Old')]);
      expect((await done)?.friendlyName, 'Old');
    });
  });

  test('how setup ended is kept for this phone, at its gate copy', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124B0012345678';
    GateEntry copy({int rev = 3, String input = 'open'}) => GateEntry.parse(
      ieee,
      jsonEncode({'v': 1, 'rev': rev, 'name': 'Gate', 'input': input}),
    )!;

    expect(
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.leftOpenUnconfirmed,
        3,
      ),
      isTrue,
    );
    final kept = gatesOpenUnconfirmed(prefs, 'c1');
    expect(kept, {ieee.toLowerCase(): 3});
    expect(gatesOpenUnconfirmed(prefs, 'c2'), isEmpty);
    expect(gateOpenUnconfirmed(kept, copy()), isTrue);
    // Re-marked from another phone, still OPEN: still held here.
    expect(gateOpenUnconfirmed(kept, copy(rev: 4)), isTrue);
    // Set back to step-by-step: nothing to hold.
    expect(gateOpenUnconfirmed(kept, copy(input: 'step')), isFalse);

    // Leaving again without saving changes nothing.
    for (final r in [GateSetupResult.left, GateSetupResult.leftAsGate, null]) {
      expect(await rememberGateSetupResult(prefs, 'c1', ieee, r, 5), isFalse);
    }
    expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee.toLowerCase(): 3});

    expect(
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.saved,
        6,
      ),
      isTrue,
    );
    expect(gatesOpenUnconfirmed(prefs, 'c1'), isEmpty);
  });

  group('a hold ends only here, or when the gate stops being OPEN', () {
    const ieee = '0x00124b0012345678';
    GateEntry copy(int rev, {String input = 'open'}) => GateEntry.parse(
      ieee,
      jsonEncode({'v': 1, 'rev': rev, 'name': 'Gate', 'input': input}),
    )!;
    HomeGates home(String payload) =>
        HomeGates()..apply(GateTopics.gate(ieee), payload);

    test("another phone saves a sensor (OPEN, no check): this phone's hold "
        'stays', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      // Phone A: its check said step-by-step, the re-mark failed at rev 3.
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.leftOpenUnconfirmed,
        3,
      );
      // Phone B's Door sensor row re-marks OPEN with a sensor: rev 4.
      final afterB = HomeGates()
        ..apply(
          GateTopics.gate(ieee),
          jsonEncode({
            'v': 1,
            'rev': 4,
            'name': 'Gate',
            'input': 'open',
            'sensor': {
              'ieee': '0xd',
              'property': 'contact',
              'closedValue': true,
            },
          }),
        );
      expect(await releaseGateHolds(prefs, 'c1', afterB), isFalse);
      final kept = gatesOpenUnconfirmed(prefs, 'c1');
      expect(gateOpenUnconfirmed(kept, afterB[ieee]!), isTrue);
      // Phone A's tile still holds: no one tap on an OPEN input.
      final view = gateTileView(
        afterB[ieee]!,
        engine: GateEngine.ready,
        sensorValue: true,
        sensorFresh: true,
        openUnconfirmed: gateOpenUnconfirmed(kept, afterB[ieee]!),
      );
      expect(view.action, GateAction.hold);
    });

    test('a copy that is step-by-step or removed ends it for good', () async {
      for (final payload in [
        jsonEncode({'v': 1, 'rev': 5, 'name': 'Gate', 'input': 'step'}),
        jsonEncode({'v': 1, 'rev': 5, 'removed': true}),
      ]) {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        await setGateOpenUnconfirmed(prefs, 'c1', ieee, 3);
        expect(await releaseGateHolds(prefs, 'c1', home(payload)), isTrue);
        expect(gatesOpenUnconfirmed(prefs, 'c1'), isEmpty);
        // OPEN again later (another phone's checked setup): not held.
        expect(
          gateOpenUnconfirmed(gatesOpenUnconfirmed(prefs, 'c1'), copy(6)),
          isFalse,
        );
      }
    });

    test('an older step-by-step copy (the cache, or the copy before the '
        'OPEN mark) keeps it', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await setGateOpenUnconfirmed(prefs, 'c1', ieee, 3);
      for (final rev in [2, 3]) {
        expect(
          await releaseGateHolds(
            prefs,
            'c1',
            home(
              jsonEncode({'v': 1, 'rev': rev, 'name': 'G', 'input': 'step'}),
            ),
          ),
          isFalse,
        );
      }
      expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee: 3});
      // The OPEN copy it was kept at arrives: held.
      expect(
        gateOpenUnconfirmed(gatesOpenUnconfirmed(prefs, 'c1'), copy(3)),
        isTrue,
      );
    });

    test('a hold kept before any copy was heard ends only by setup saved '
        'here', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await setGateOpenUnconfirmed(prefs, 'c1', ieee, gateRevUnknown);
      for (final payload in [
        jsonEncode({'v': 1, 'rev': 1, 'name': 'G', 'input': 'step'}),
        jsonEncode({'v': 1, 'rev': 9, 'name': 'G', 'input': 'step'}),
        jsonEncode({'v': 1, 'rev': 9, 'removed': true}),
      ]) {
        expect(await releaseGateHolds(prefs, 'c1', home(payload)), isFalse);
      }
      expect(
        gateOpenUnconfirmed(gatesOpenUnconfirmed(prefs, 'c1'), copy(2)),
        isTrue,
      );
    });

    test('a gate not in the list, or in a newer format, keeps it', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await setGateOpenUnconfirmed(prefs, 'c1', ieee, 3);
      expect(await releaseGateHolds(prefs, 'c1', HomeGates()), isFalse);
      expect(
        await releaseGateHolds(
          prefs,
          'c1',
          home(jsonEncode({'v': 2, 'rev': 5, 'name': 'Gate'})),
        ),
        isFalse,
      );
      expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee: 3});
    });
  });

  testWidgets('run again on a gate: the port marks with its endpoint and '
      'press length', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124b0012345678';
    final relayExposes = [
      _switch('switch', ep: 'l1'),
      _switch('switch', ep: 'l2'),
    ];
    final hub = FakeHub()
      ..retained['zigbee2mqtt/bridge/devices'] = jsonEncode([
        {
          'friendly_name': 'Gate relay',
          'ieee_address': ieee,
          'type': 'Router',
          'supported': true,
          'definition': {'exposes': relayExposes},
        },
      ])
      ..retained['zigbee2mqtt/bridge/groups'] = '[]';
    addTearDown(hub.dispose);
    hub.onPublish = (topic, body) {
      if (topic == GateTopics.mark(ieee)) {
        hub.send(GateTopics.result(ieee), {'id': body['id'], 'ok': true});
      }
    };
    final gates = HomeGates()
      ..apply(
        GateTopics.gate(ieee),
        jsonEncode({
          'v': 1,
          'rev': 2,
          'name': 'Gate relay',
          'endpoint': 'l2',
          'input': 'step',
          'pressSeconds': 1.5,
        }),
      );
    final existing = gates[ieee]!.gate!;
    final results = <GateSetupResult?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
          connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
          baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          bridgeDevicesStreamProvider.overrideWith(
            (ref, _) => Stream.value([
              Z2mDevice(
                friendlyName: 'Gate relay',
                type: 'Router',
                ieeeAddress: ieee,
                rawExposes: relayExposes,
              ),
            ]),
          ),
          homeGateGuardProvider.overrideWith(
            (ref, _) async => HomeGateGuard.fixed(gates),
          ),
          engineViewProvider.overrideWith(
            (ref, _) => Stream.value(
              EngineView(
                phase: HubEnginePhase.running,
                report: EngineReport.decode('{"engine":"3.9.0","gates":1}'),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await openGateSetup(
                  container: ProviderScope.containerOf(context),
                  navigator: Navigator.of(context),
                  messenger: ScaffoldMessenger.of(context),
                  notSent: 'not sent',
                  connectionId: 'c1',
                  ieee: ieee,
                  // A caller's other gang never reaches the hub.
                  endpoint: 'l1',
                  existing: existing,
                  start: GateSetupStart.sensor,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    // Fake time for the port's waits, and a real turn now and then: a
    // stream's `first` completes on its cancel, a root-zone future.
    Future<void> run(int steps) async {
      for (var i = 0; i < steps; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
    }

    await tester.tap(find.text('open'));
    await run(40);
    // No sensor listed and none kept: No sensor is chosen, Done saves.
    expect(find.text('Door sensor'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await run(20);
    final marks = [
      for (final (t, b) in hub.published)
        if (t == GateTopics.mark(ieee)) b,
    ];
    final gate = marks.single['gate']! as Map;
    expect(gate['endpoint'], 'l2');
    expect(gate['pressSeconds'], 1.5);
    expect(gate['input'], 'step');
    expect(results, [GateSetupResult.leftAsGate]);
    // No direct relay command on a gate.
    expect(hub.published.where((p) => p.$1.endsWith('/set')), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a Shelly: its no-stick config and test press over the local '
      'network, then saved as kind shelly under its id', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final hub = FakeHub()
      ..retained['zigbee2mqtt/bridge/devices'] = '[]'
      ..retained['zigbee2mqtt/bridge/groups'] = '[]';
    addTearDown(hub.dispose);
    // The Engine stated itself on this connection.
    hub.send(EngineTopics.state, {'engine': '3.9.0', 'gates': 1});
    hub.onPublish = (topic, body) {
      if (topic == GateTopics.mark(shellyTestId)) {
        hub.send(GateTopics.result(shellyTestId), {
          'id': body['id'],
          'ok': true,
        });
      }
    };
    final link = FakeShellyLink(password: 'gate-pass');
    final results = <GateSetupResult?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
          connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
          baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          homeGateGuardProvider.overrideWith(
            (ref, _) async => HomeGateGuard.fixed(HomeGates()),
          ),
          engineViewProvider.overrideWith(
            (ref, _) => Stream.value(
              EngineView(
                phase: HubEnginePhase.running,
                report: EngineReport.decode('{"engine":"3.9.0","gates":1}'),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await openShellyGateSetupOn(
                  container: ProviderScope.containerOf(context),
                  navigator: Navigator.of(context),
                  messenger: ScaffoldMessenger.of(context),
                  notSent: 'not sent',
                  connectionId: 'c1',
                  link: link,
                  found: (
                    host: shellyTestHost,
                    info: const ShellyInfo(
                      id: shellyTestId,
                      model: 'S4SW-001X16EU',
                      gen: 4,
                      ver: '1.4.4',
                      authEn: true,
                      name: 'Front gate',
                    ),
                    password: 'gate-pass',
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> run(int steps) async {
      for (var i = 0; i < steps; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
    }

    await tester.tap(find.text('open'));
    await run(40);
    await tester.tap(find.text('Wire is off: Test'));
    await run(30);
    expect(link.config['switch'], containsPair('auto_off', true));
    expect(link.config['switch'], containsPair('auto_off_delay', 1));
    expect(link.config['switch'], containsPair('initial_state', 'off'));
    expect(link.config['switch'], containsPair('in_mode', 'detached'));
    final (method, params) = link.calls.firstWhere((c) => c.$1 == 'Switch.Set');
    expect(method, 'Switch.Set');
    expect(params, {'id': 0, 'on': true, 'toggle_after': 1});
    expect(find.textContaining('Works: off by itself'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await run(20);
    final marks = [
      for (final (t, b) in hub.published)
        if (t == GateTopics.mark(shellyTestId)) b,
    ];
    final gate = marks.single['gate']! as Map;
    expect(gate['kind'], 'shelly');
    expect(gate['ieee'], shellyTestId);
    expect(gate['name'], 'Front gate');
    expect(gate.containsKey('endpoint'), isFalse);
    // Then the existing steps: the input check.
    expect(find.text('Press twice'), findsOneWidget);
    // Never a Zigbee relay command.
    expect(hub.published.where((p) => p.$1.endsWith('/set')), isEmpty);
    await tester.tap(find.text('Back'));
    await run(5);
    expect(results, [GateSetupResult.leftAsGate]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  group('openShellyGateSetup', () {
    Future<List<GateSetupResult?>> open(
      WidgetTester tester,
      FakeShellyLink link, {
      required bool reachable,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final hub = FakeHub();
      addTearDown(hub.dispose);
      final results = <GateSetupResult?>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            mqttManagerProvider.overrideWith(
              (ref, _) async =>
                  reachable ? hub : throw StateError('unreachable'),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => results.add(
                    await openShellyGateSetup(
                      container: ProviderScope.containerOf(context),
                      navigator: Navigator.of(context),
                      messenger: ScaffoldMessenger.of(context),
                      notSent: 'not sent',
                      connectionId: 'c1',
                      link: link,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('the Shelly screens first; left there, nothing more', (
      tester,
    ) async {
      final link = FakeShellyLink();
      final results = await open(tester, link, reachable: true);
      expect(find.text('Find the Shelly'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(results, [null]);
      expect(find.text('Test the relay'), findsNothing);
      expect(link.calls, isEmpty);
    });

    testWidgets("the Home can't be reached: says so, opens nothing", (
      tester,
    ) async {
      final link = FakeShellyLink();
      final results = await open(tester, link, reachable: false);
      expect(results, [null]);
      expect(find.text('not sent'), findsOneWidget);
      expect(find.text('Find the Shelly'), findsNothing);
    });
  });

  test('left before any copy was heard: held until saved', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124b0012345678';
    await rememberGateSetupResult(
      prefs,
      'c1',
      ieee,
      GateSetupResult.leftOpenUnconfirmed,
      null,
    );
    final kept = gatesOpenUnconfirmed(prefs, 'c1');
    for (final rev in [0, 7]) {
      final copy = GateEntry.parse(
        ieee,
        jsonEncode({'v': 1, 'rev': rev, 'name': 'Gate', 'input': 'open'}),
      )!;
      expect(gateOpenUnconfirmed(kept, copy), isTrue);
    }
  });

  test("the Engine says it handles gates with gates: 1", () {
    expect(
      EngineReport.decode('{"engine":"3.9.0","gates":1}')!.supportsGates,
      isTrue,
    );
    expect(EngineReport.decode('{"engine":"3.8.0"}')!.supportsGates, isFalse);
  });

  group('engineSettled (the Engine as setup reads it)', () {
    const report = EngineReport(
      version: '3.9.0',
      runningOn: 'hub',
      rulesLoaded: 0,
      rulesUnknown: [],
      stoppedSelf: false,
      at: null,
      gates: 1,
    );
    test('the extension list before the report is not an answer yet', () {
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.paused)),
        isFalse,
      );
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.checking)),
        isFalse,
      );
    });
    test('a report, or a phase with no Engine, is', () {
      expect(
        engineSettled(
          const EngineView(phase: HubEnginePhase.running, report: report),
        ),
        isTrue,
      );
      expect(
        engineSettled(
          const EngineView(phase: HubEnginePhase.paused, report: report),
        ),
        isTrue,
      );
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.notInstalled)),
        isTrue,
      );
    });
  });
}
