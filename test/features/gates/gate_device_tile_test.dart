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
import 'package:zigdash/features/gates/gate_device_tile.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/panels/widgets/signal_tile.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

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

Panel _panel() => Panel(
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
  config: DeviceTileConfig(profile: classifyExposes(_relay)).encode(),
  mergeFlags: 0,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
  deviceIeee: _ieee,
);

HomeGates _gates({bool removed = false}) => HomeGates()
  ..apply(
    GateTopics.gate(_ieee),
    jsonEncode(
      removed
          ? {'v': 1, 'removed': true}
          : {
              'v': 1,
              'rev': 1,
              'ieee': _ieee,
              'name': 'Gate',
              'input': 'step',
              'kind': 'relay',
            },
    ),
  );

Widget _wrap({
  required Stream<HomeGatesView> gates,
  required SharedPreferences prefs,
  _Recorder? mgr,
  HubEnginePhase phase = HubEnginePhase.running,
}) => ProviderScope(
  overrides: [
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
          panel: _panel(),
          locked: true,
        ),
      ),
    ),
  ),
);

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('the Engine word: off, stopped, else presses off until C7', () {
    for (final p in [
      HubEnginePhase.tooOld,
      HubEnginePhase.notInstalled,
      HubEnginePhase.needsConsent,
      HubEnginePhase.needsBroker,
    ]) {
      expect(gateEngineOf(p), GateEngine.off, reason: '$p');
    }
    expect(gateEngineOf(HubEnginePhase.stoppedSelf), GateEngine.stopped);
    for (final p in [
      null,
      HubEnginePhase.checking,
      HubEnginePhase.running,
      HubEnginePhase.paused,
      HubEnginePhase.unreachable,
    ]) {
      expect(gateEngineOf(p), GateEngine.outdated, reason: '$p');
    }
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
    expect(find.text('Update the Engine'), findsOneWidget);
    expect(find.text('Open gate'), findsNothing);
    expect(find.text('Hold to press'), findsNothing);
    expect(mgr.sent, isEmpty);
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

  testWidgets('Engine off: the tile offers to turn it on', (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {})),
        prefs: prefs,
        phase: HubEnginePhase.notInstalled,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Engine off'), findsOneWidget);
    expect(find.text('Turn on the Engine'), findsOneWidget);
  });

  testWidgets('settings missing on the hub', (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {_ieee})),
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings missing'), findsOneWidget);
  });

  testWidgets("the gate's sheet has no switch", (tester) async {
    await tester.pumpWidget(
      _wrap(
        gates: Stream.value(HomeGatesView(_gates(), const {})),
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gate').first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
  });
}

const _gateJson = {
  'v': 1,
  'rev': 1,
  'ieee': _ieee,
  'name': 'Gate',
  'input': 'step',
  'kind': 'relay',
};
