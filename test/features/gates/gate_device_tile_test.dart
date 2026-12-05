import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show baseTopicOverrideProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_press_client.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/panels/widgets/signal_tile.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';

class _Recorder extends MqttManager {
  _Recorder()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'localhost',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  final sent = <String>[];

  @override
  bool get isConnected => true;

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    if (topic.endsWith('/get')) return;
    sent.add(topic);
  }
}

/// Kiosk mode on this phone.
class _Kiosk extends KioskController {
  @override
  KioskState build() => const KioskState(connectionId: 'c1', dashboardId: 'd1');
}

const _relay = [
  {
    'type': 'switch',
    'features': [
      {
        'type': 'binary',
        'name': 'state',
        'property': 'state',
        'access': 7,
        'value_on': 'ON',
        'value_off': 'OFF',
        'value_toggle': 'TOGGLE',
      },
    ],
  },
];

Panel _panel([List<Object?> exposes = _relay, String ieee = _ieee]) => Panel(
  id: 'p1',
  dashboardId: 'd1',
  name: 'Gate',
  type: PanelType.device,
  topic: 'set',
  subscribeTopic: '',
  topicPrefixOverride: 'zigbee2mqtt/Gate',
  qos: 1,
  retain: false,
  width: PanelWidth.wide,
  sortOrder: 0,
  config: DeviceTileConfig(profile: classifyExposes(exposes)).encode(),
  mergeFlags: 0,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
  deviceIeee: ieee,
);

const _door = '0x00124b00dddddddd';

HomeGates _gates({bool removed = false, bool sensor = false, int rev = 1}) =>
    HomeGates()..apply(
      GateTopics.gate(_ieee),
      jsonEncode(
        removed
            ? {'v': 1, 'removed': true}
            : {
                'v': 1,
                'rev': rev,
                'ieee': _ieee,
                'name': 'Gate',
                'input': 'step',
                'kind': 'relay',
                if (sensor)
                  'sensor': {
                    'ieee': _door,
                    'property': 'contact',
                    'closedValue': true,
                  },
              },
      ),
    );

Widget _wrap({
  required Stream<HomeGatesView> gates,
  required SharedPreferences prefs,
  _Recorder? mgr,
  HubEnginePhase phase = HubEnginePhase.running,
  bool kiosk = false,
  List<Object?> exposes = _relay,
  FakeHub? hub,
  DateTime Function()? now,
  List<Override> extra = const [],
  String ieee = _ieee,
}) => ProviderScope(
  overrides: [
    ...extra,
    if (kiosk) kioskProvider.overrideWith(_Kiosk.new),
    if (now != null) gateNowProvider.overrideWithValue(now),
    if (hub != null) ...[
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      connectionsStreamProvider.overrideWith((ref) => Stream.value([])),
      baseTopicOverrideProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
      bridgeDevicesStreamProvider.overrideWith(
        (ref, _) => Stream.value([
          Z2mDevice(
            friendlyName: 'Gate relay',
            type: 'Router',
            ieeeAddress: _ieee,
            rawExposes: exposes,
          ),
          Z2mDevice(
            friendlyName: 'Gate door',
            type: 'EndDevice',
            ieeeAddress: _door,
            rawExposes: const [],
          ),
        ]),
      ),
    ],
    homeGatesProvider.overrideWith((ref, _) => gates),
    homeGateGuardProvider.overrideWith(
      (ref, _) async => HomeGateGuard.fixed(_gates()),
    ),
    engineViewProvider.overrideWith(
      (ref, _) => Stream.value(EngineView(phase: phase)),
    ),
    sharedPreferencesProvider.overrideWithValue(prefs),
    connectionStatusProvider.overrideWith(
      (ref, _) => Stream.value(MqttStatus.connected),
    ),
    if (mgr != null) mqttManagerProvider.overrideWith((ref, _) async => mgr),
    panelValueSnapshotProvider.overrideWith(
      (ref, _) => Stream.value(
        PanelValueSnapshot(
          value: '{"state":"OFF"}',
          receivedAt: DateTime(2026, 11, 30),
          connectionGeneration: 1,
          freshness: PanelFreshness.fresh,
        ),
      ),
    ),
    panelValueProvider.overrideWith(
      (ref, _) => Stream.value('{"state":"OFF"}'),
    ),
  ],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 380,
        child: PanelTile(
          connectionId: 'c1',
          dashboardId: 'd1',
          topicPrefix: 'zigbee2mqtt',
          panel: _panel(exposes, ieee),
          locked: true,
        ),
      ),
    ),
  ),
);

/// Takes the tile down and lets the subscriptions it released go (the
/// manager keeps each for its grace time).
Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('a relay turns into a gate tile when its gate copy arrives', (
    tester,
  ) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    final gates = StreamController<HomeGatesView>();
    addTearDown(gates.close);
    final live = HomeGates();
    await tester.pumpWidget(_wrap(gates: gates.stream, prefs: prefs, mgr: mgr));
    gates.add(HomeGatesView(live, const {}));
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionChip), findsOneWidget);
    expect(find.byType(GateTile), findsNothing);

    // The same live list, changed in place: the new view still rebuilds.
    live.apply(GateTopics.gate(_ieee), jsonEncode(_gateJson));
    gates.add(HomeGatesView(live, const {}));
    await tester.pumpAndSettle();
    expect(find.byType(GateTile), findsOneWidget);
    expect(find.byType(QuickActionChip), findsNothing);
    // Nothing heard of the Engine yet: nothing to press.
    expect(find.text('Checking…'), findsOneWidget);
    expect(find.text('Open gate'), findsNothing);
    expect(find.text('Hold to press'), findsNothing);
    expect(mgr.sent, isEmpty);
    await _done(tester);
  });

  testWidgets('a removed gate is a plain switch again', (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(removed: true), const {})),
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GateTile), findsNothing);
    expect(find.byType(QuickActionChip), findsOneWidget);
  });

  group('a plain relay watches nothing of the gate press', () {
    late List<String> built;
    List<Override> recording() => [
      gateEngineHeardProvider.overrideWith((ref, _) {
        built.add('heard');
        return const Stream.empty();
      }),
      gateEngineProvider.overrideWith((ref, _) {
        built.add('engine');
        return GateEngine.checking;
      }),
      gatePressClientProvider.overrideWith((ref, _) {
        built.add('press');
        return Completer<GatePressClient>().future;
      }),
      gatePressChangesProvider.overrideWith((ref, _) {
        built.add('changes');
        return const Stream.empty();
      }),
      gateAtHomeOnlyProvider.overrideWith((ref, _) {
        built.add('atHome');
        return false;
      }),
    ];
    setUp(() => built = []);

    for (final (what, gates) in [
      ('no gates', HomeGates.new),
      ('unmarked', () => _gates(removed: true)),
    ]) {
      testWidgets(what, (tester) async {
        await tester.pumpWidget(
          _wrap(
            gates: Stream.value(HomeGatesView(gates(), const {})),
            prefs: prefs,
            extra: recording(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(QuickActionChip), findsOneWidget);
        expect(built, isEmpty);
      });
    }

    testWidgets('while the same overrides follow a gate', (tester) async {
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(HomeGatesView(_gates(), const {})),
          prefs: prefs,
          extra: recording(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GateTile), findsOneWidget);
      expect(built, containsAll(['heard', 'engine', 'press', 'changes']));
    });
  });

  testWidgets("Engine off: Can't reach the gate, nothing to press", (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {})),
        prefs: prefs,
        phase: HubEnginePhase.notInstalled,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Can't reach the gate"), findsOneWidget);
    expect(find.textContaining('Engine'), findsNothing);
    expect(find.byType(ButtonStyleButton), findsNothing);
  });

  testWidgets('settings missing on the hub', (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {_ieee})),
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Can't reach the gate"), findsOneWidget);
    expect(find.byType(ButtonStyleButton), findsNothing);
  });

  testWidgets("in a kiosk the header opens the gate's sheet, with no "
      'switch', (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {})),
        prefs: prefs,
        kiosk: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gate').first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('This relay opens a gate'), findsNothing);
  });

  group('This relay opens a gate', () {
    Future<void> openSheet(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gate').first);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    }

    testWidgets("in a relay's sheet; with no hub it says so", (tester) async {
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(HomeGatesView(HomeGates(), const {})),
          prefs: prefs,
        ),
      );
      await openSheet(tester);
      await tester.tap(find.text('This relay opens a gate'));
      // The opener gives up on a hub it can't reach.
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Change not sent, try again'), findsOneWidget);
    });

    testWidgets('not on a two-gang relay yet', (tester) async {
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(HomeGatesView(HomeGates(), const {})),
          prefs: prefs,
          exposes: _twoGang,
        ),
      );
      await openSheet(tester);
      expect(find.textContaining('This relay opens a gate'), findsNothing);
    });

    testWidgets('opens the setup at once, and closing it lets go of the hub', (
      tester,
    ) async {
      final hub = FakeHub()
        ..retained['zigbee2mqtt/bridge/devices'] = '[]'
        ..retained['zigbee2mqtt/bridge/groups'] = '[]';
      addTearDown(hub.dispose);
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(HomeGatesView(HomeGates(), const {})),
          prefs: prefs,
          hub: hub,
        ),
      );
      await openSheet(tester);
      await tester.tap(find.text('This relay opens a gate'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(GateSetupScreen), findsOneWidget);
      // The relay's own copy is followed under its ieee.
      expect(hub.open, contains(GateTopics.gate(_ieee)));

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.byType(GateSetupScreen), findsNothing);
      expect(find.text('Change not sent, try again'), findsNothing);
      expect(hub.open, isEmpty);
    });

    testWidgets('not in a kiosk', (tester) async {
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(HomeGatesView(HomeGates(), const {})),
          prefs: prefs,
          kiosk: true,
        ),
      );
      await openSheet(tester);
      expect(find.text('This relay opens a gate'), findsNothing);
    });
  });

  testWidgets('left with OPEN unconfirmed: kept at its gate copy', (
    tester,
  ) async {
    await setGateOpenUnconfirmed(prefs, 'c1', _ieee, 3);
    late WidgetRef seen;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: Consumer(
          builder: (context, ref, _) {
            seen = ref;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen.read(gatesOpenUnconfirmedProvider('c1')), {_ieee: 3});
  });

  group('presses through the Engine (C7)', () {
    late DateTime now;
    late FakeHub hub;
    final state = jsonEncode({'engine': '3.9.0', 'gates': 1});

    setUp(() {
      now = DateTime.now();
      hub = FakeHub(now: () => now);
    });

    // The device list, the sensor's subscription and its kept value, the
    // Engine's report: a few rounds of microtasks and zero timers.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
    }

    Future<void> show(WidgetTester tester, {HomeGates? gates}) async {
      addTearDown(hub.dispose);
      await tester.pumpWidget(
        _wrap(
          gates: Stream.value(
            HomeGatesView(gates ?? _gates(sensor: true), const {}),
          ),
          prefs: prefs,
          hub: hub,
          now: () => now,
        ),
      );
      await settle(tester);
    }

    Future<void> later(WidgetTester tester, Duration d) async {
      now = now.add(d);
      await tester.pump(d);
    }

    List<Map<String, Object?>> presses() => [
      for (final (t, b) in hub.published)
        if (t == GateTopics.press(_ieee)) b,
    ];

    testWidgets('a retained report alone: Checking…, nothing to press', (
      tester,
    ) async {
      hub.retained[EngineTopics.state] = state;
      hub.retained['zigbee2mqtt/Gate door'] = jsonEncode({'contact': true});
      await show(tester);
      expect(find.text('Checking…'), findsOneWidget);
      expect(find.text('Open gate'), findsNothing);
      expect(find.text('Hold to press'), findsNothing);
      await _done(tester);
    });

    testWidgets("a live report: one tap from the sensor's kept closed value", (
      tester,
    ) async {
      hub.retained['zigbee2mqtt/Gate door'] = jsonEncode({'contact': true});
      await show(tester);
      hub.send(EngineTopics.state, state, at: now);
      await settle(tester);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Open gate'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('a pong makes the Engine live at once; Pressing… while the '
        'press waits, taps ignored; with no report it leaves ready at 90 s', (
      tester,
    ) async {
      hub.retained[EngineTopics.state] = state;
      hub.retained['zigbee2mqtt/Gate door'] = jsonEncode({'contact': true});
      hub.answerPings(() => now.millisecondsSinceEpoch);
      await show(tester);
      expect(find.text('Checking…'), findsOneWidget);
      // The Home's guard hands the manager its gates: it pings.
      hub.setGates({_ieee}, from: 'phone-a');
      await settle(tester);
      expect(find.text('Open gate'), findsOneWidget);

      await tester.tap(find.text('Open gate'));
      await settle(tester);
      expect(find.text('Pressing…'), findsOneWidget);
      expect(presses(), hasLength(1));
      expect(presses().single['expect'], 'closed');
      await tester.tap(find.text('Pressing…'), warnIfMissed: false);
      await settle(tester);
      expect(presses(), hasLength(1));

      hub.send(GateTopics.result(_ieee), {
        'id': presses().single['id'],
        'ok': true,
        'hub': now.millisecondsSinceEpoch,
      });
      await settle(tester);
      expect(find.text('Pressed'), findsOneWidget);
      expect(find.text('Opening'), findsOneWidget);
      await later(tester, const Duration(seconds: 3));
      expect(find.text('Open gate'), findsOneWidget);
      await later(tester, const Duration(seconds: 86));
      expect(find.text('Open gate'), findsOneWidget);
      await later(tester, const Duration(seconds: 1));
      expect(find.text('Checking…'), findsOneWidget);
      expect(find.text('Open gate'), findsNothing);
      await _done(tester);
    });

    testWidgets('a hold presses expecting any state', (tester) async {
      hub.answerPings(() => now.millisecondsSinceEpoch);
      await show(tester, gates: _gates());
      hub.setGates({_ieee}, from: 'phone-a');
      hub.send(EngineTopics.state, state, at: now);
      await settle(tester);
      final hold = await tester.startGesture(
        tester.getCenter(find.text('Hold to press')),
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await hold.up();
      await settle(tester);
      expect(presses().single['expect'], 'any');
      await _done(tester);
    });

    testWidgets('Engine stopped stays until the report changes', (
      tester,
    ) async {
      hub.answerPings(() => now.millisecondsSinceEpoch);
      hub.onPublish = (topic, body) {
        if (topic != GateTopics.press(_ieee)) return;
        hub.send(GateTopics.result(_ieee), {
          'id': body['id'],
          'why': 'stopped',
        });
      };
      await show(tester, gates: _gates());
      hub.setGates({_ieee}, from: 'phone-a');
      hub.send(EngineTopics.state, state, at: now);
      await settle(tester);
      final hold = await tester.startGesture(
        tester.getCenter(find.text('Hold to press')),
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await hold.up();
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsOneWidget);
      // Not the 10 s rule: still there with the same report 30 s later.
      await later(tester, const Duration(seconds: 30));
      hub.send(EngineTopics.state, state, at: now);
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsOneWidget);
      hub.send(
        EngineTopics.state,
        jsonEncode({'engine': '3.9.1', 'gates': 1}),
        at: now,
      );
      await settle(tester);
      expect(find.text("Can't reach the gate"), findsNothing);
      expect(find.text('Hold to press'), findsOneWidget);
      await _done(tester);
    });

    group("a Shelly gate: its state from the Engine's /state", () {
      const shelly = 'shelly1g4-a0b1c2d3e4f5';
      final gates = HomeGates()
        ..apply(
          GateTopics.gate(shelly),
          jsonEncode({
            'v': 1,
            'rev': 1,
            'ieee': shelly,
            'name': 'Gate',
            'input': 'step',
            'kind': 'shelly',
            'sensor': {
              'ieee': shelly,
              'property': shellyGateInput,
              'closedValue': false,
            },
            'pressSeconds': 1,
          }),
        );
      Map<String, Object?> st({bool? input, bool? online = true}) => {
        'v': 1,
        'output': false,
        'input': input,
        'online': online,
        'at': 1,
      };

      Future<void> showShelly(WidgetTester tester) async {
        addTearDown(hub.dispose);
        await tester.pumpWidget(
          _wrap(
            gates: Stream.value(HomeGatesView(gates, const {})),
            prefs: prefs,
            hub: hub,
            now: () => now,
            ieee: shelly,
          ),
        );
        await settle(tester);
        hub.send(EngineTopics.state, state, at: now);
        await settle(tester);
      }

      testWidgets('closed, open and offline', (tester) async {
        hub.retained[GateTopics.state(shelly)] = jsonEncode(st(input: false));
        await showShelly(tester);
        expect(find.text('Closed'), findsOneWidget);
        expect(find.text('Open gate'), findsOneWidget);

        hub.send(GateTopics.state(shelly), st(input: true), retain: true);
        await settle(tester);
        expect(find.text('Open'), findsOneWidget);
        expect(find.text('Hold to press'), findsOneWidget);

        hub.send(
          GateTopics.state(shelly),
          st(input: true, online: false),
          retain: true,
        );
        await settle(tester);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Hold to press'), findsNothing);
        expect(find.text('Open gate'), findsNothing);

        hub.send(GateTopics.state(shelly), st(input: false), retain: true);
        await settle(tester);
        expect(find.text('Open gate'), findsOneWidget);
        await _done(tester);
      });

      testWidgets('input not heard yet: Unknown, never one tap', (
        tester,
      ) async {
        hub.retained[GateTopics.state(shelly)] = jsonEncode(st());
        await showShelly(tester);
        expect(find.text('Unknown'), findsOneWidget);
        expect(find.text('Open gate'), findsNothing);
        await _done(tester);
      });

      testWidgets("a press the Shelly couldn't confirm: Check the gate", (
        tester,
      ) async {
        hub.answerPings(() => now.millisecondsSinceEpoch);
        hub.retained[GateTopics.state(shelly)] = jsonEncode(st(input: false));
        hub.onPublish = (topic, body) {
          if (topic != GateTopics.press(shelly)) return;
          hub.send(GateTopics.state(shelly), st(input: false, online: false));
          hub.send(GateTopics.result(shelly), {
            'id': body['id'],
            'why': 'unconfirmed',
            'hub': now.millisecondsSinceEpoch,
          });
        };
        await showShelly(tester);
        hub.setGates({shelly}, from: 'phone-a');
        await settle(tester);
        await tester.tap(find.text('Open gate'));
        await settle(tester);
        expect(find.text("Couldn't confirm"), findsOneWidget);
        expect(find.text('Check the gate'), findsOneWidget);
        expect(find.text('Open gate'), findsNothing);
        await _done(tester);
      });
    });

    testWidgets("away with the hub off the relay: Can't reach the gate", (
      tester,
    ) async {
      hub
        ..endpoint = MqttEndpoint.relay
        ..relay = FakeRelayLink(hubOnline: false);
      hub.retained[EngineTopics.state] = state;
      await show(tester);
      expect(find.text("Can't reach the gate"), findsOneWidget);
      expect(find.text('Open gate'), findsNothing);
      await _done(tester);
    });
  });
}

List<Object?> _gang(String ep) => [
  {
    'type': 'switch',
    'endpoint': ep,
    'features': [
      {
        'type': 'binary',
        'name': 'state',
        'property': 'state_$ep',
        'endpoint': ep,
        'access': 7,
        'value_on': 'ON',
        'value_off': 'OFF',
      },
    ],
  },
];

final _twoGang = [..._gang('l1'), ..._gang('l2')];

const _gateJson = {
  'v': 1,
  'rev': 1,
  'ieee': _ieee,
  'name': 'Gate',
  'input': 'step',
  'kind': 'relay',
};
