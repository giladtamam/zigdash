import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_store.dart' show homeGatesKey;
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/screens/panel_form_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

void main() {
  group('deviceTopics (Pick a device)', () {
    test('dashboard prefix zigbee2mqtt → the friendly name', () {
      expect(
          deviceTopics(
              deviceTopic: 'zigbee2mqtt/Porch light',
              prefix: 'zigbee2mqtt',
              base: 'zigbee2mqtt'),
          (state: 'Porch light', prefixOverride: null));
    });
    test('no prefix → the whole device topic', () {
      expect(
          deviceTopics(
              deviceTopic: 'zigbee2mqtt/Porch light',
              prefix: '',
              base: 'zigbee2mqtt'),
          (state: 'zigbee2mqtt/Porch light', prefixOverride: null));
    });
    test('an unrelated prefix → a prefix override of the base topic', () {
      expect(
          deviceTopics(
              deviceTopic: 'zigbee2mqtt/Porch light',
              prefix: 'home/sensors',
              base: 'zigbee2mqtt'),
          (state: 'Porch light', prefixOverride: 'zigbee2mqtt'));
    });
    test('the prefix is the device topic → empty state, command "set"', () {
      final t = deviceTopics(
          deviceTopic: 'zigbee2mqtt/lamp',
          prefix: 'zigbee2mqtt/lamp',
          base: 'zigbee2mqtt');
      expect(t.state, '');
      expect(commandFor(t.state), 'set');
    });
  });

  group('the form', () {
    final stamp = DateTime(2026);
    Panel panel({String? prefixOverride, int qos = 1}) => Panel(
          id: 'p1',
          dashboardId: 'd1',
          name: 'Lamp',
          type: PanelType.toggle,
          topic: 'lamp/set',
          subscribeTopic: 'lamp',
          topicPrefixOverride: prefixOverride,
          qos: qos,
          retain: false,
          width: PanelWidth.small,
          sortOrder: 0,
          config: const ToggleConfig().encode(),
          mergeFlags: 0,
          createdAt: stamp,
          updatedAt: stamp,
        );
    final dashboard = Dashboard(
      id: 'd1',
      connectionId: 'c1',
      name: 'Home',
      topicPrefix: 'zigbee2mqtt',
      colorSeed: 0,
      iconCodepoint: 0,
      locked: false,
      sortOrder: 0,
      createdAt: stamp,
      updatedAt: stamp,
    );

    Widget app(Panel p,
            {_Panels? panels,
            List<Override> extra = const [],
            MqttManager? mgr}) =>
        ProviderScope(
          overrides: [
            ...extra,
            panelRepoProvider.overrideWithValue(panels ?? _Panels(p)),
            dashboardRepoProvider.overrideWithValue(_Dashboards(dashboard)),
            connectionsStreamProvider
                .overrideWith((ref) => Stream.value(const <Connection>[])),
            dashboardsForConnectionProvider
                .overrideWith((ref, _) => Stream.value([dashboard])),
            mqttManagerProvider.overrideWith((ref, _) =>
                mgr == null ? Completer<Never>().future : Future.value(mgr)),
            bridgeDevicesStreamProvider.overrideWith((ref, _) => Stream.value(const [
                  Z2mDevice(
                      friendlyName: 'Porch light',
                      type: 'Router',
                      ieeeAddress: '0x01'),
                  Z2mDevice(
                      friendlyName: 'Gate', type: 'Router', ieeeAddress: '0x02'),
                ])),
          ],
          // The form pops through go_router after a save.
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: GoRouter(initialLocation: '/form', routes: [
              GoRoute(
                path: '/',
                builder: (_, __) => const Text('Dashboard'),
                routes: [
                  GoRoute(
                    path: 'form',
                    builder: (_, __) => PanelFormScreen(
                        connectionId: 'c1', dashboardId: 'd1', panelId: p.id),
                  ),
                ],
              ),
            ]),
          ),
        );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('an existing tile opens with its topics, Advanced folded',
        (tester) async {
      await tester.pumpWidget(app(panel()));
      await settle(tester);
      expect(find.text('State topic'), findsOneWidget);
      expect(_field('lamp'), findsOneWidget);
      expect(_field('lamp/set'), findsOneWidget);
      expect(find.text('Pick a device'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Advanced'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Topic prefix override (optional)'), findsNothing,
          reason: 'Advanced stays folded when unused');
    });

    group('in a Home with a gate', () {
      late SharedPreferences prefs;
      final gates = HomeGates({
        '0x02': const GateEntry(
          ieee: '0x02',
          status: GateStatus.active,
          gate: Gate(ieee: '0x02', name: 'Gate'),
        ),
      });
      setUp(() async {
        SharedPreferences.setMockInitialValues(
            {homeGatesKey('c1'): gates.encode()});
        prefs = await SharedPreferences.getInstance();
      });
      List<Override> gateHome(
              {HomeGates? home, MqttManager? mgr, bool guardFails = false}) =>
          [
            sharedPreferencesProvider.overrideWithValue(prefs),
            homeGateGuardProvider.overrideWith((ref, _) async => guardFails
                ? throw StateError('prefs')
                : HomeGateGuard.fixed(home ?? gates, mgr: mgr)),
          ];
      Panel tile(PanelType type, String topic, {String? prefixOverride}) =>
          panel(prefixOverride: prefixOverride).copyWith(
            type: type,
            topic: topic,
            config: switch (type) {
              PanelType.schedule => const ScheduleConfig().encode(),
              PanelType.autoClose => AutoCloseConfig().encode(),
              _ => const ToggleConfig().encode(),
            },
          );
      Future<_Panels> save(WidgetTester tester, Panel p,
          {List<Override>? home, MqttManager? mgr}) async {
        final panels = _Panels(p);
        await tester.pumpWidget(
            app(p, panels: panels, extra: home ?? gateHome(), mgr: mgr));
        await settle(tester);
        await tester.tap(find.text('Save'));
        await settle(tester);
        return panels;
      }

      testWidgets('Pick a device offers no gate', (tester) async {
        await tester.pumpWidget(app(panel(), extra: gateHome()));
        await settle(tester);
        await tester.tap(find.text('Pick a device'));
        await settle(tester);
        expect(find.text('Porch light'), findsOneWidget);
        expect(find.text('Gate'), findsNothing);
      });

      testWidgets('a tile that sends to the bridge is not saved',
          (tester) async {
        final panels =
            await save(tester, tile(PanelType.button, 'bridge/request/permit_join'));
        expect(find.text('This topic can switch a gate'), findsOneWidget);
        expect(panels.saved, isEmpty);
      });

      testWidgets('a schedule that switches the gate is not saved',
          (tester) async {
        final panels = await save(tester, tile(PanelType.schedule, 'Gate/set'));
        expect(find.text('This topic can switch a gate'), findsOneWidget);
        expect(panels.saved, isEmpty);
      });

      testWidgets('a tile that sends to ZigDash topics is not saved',
          (tester) async {
        final panels = await save(tester,
            tile(PanelType.button, 'gates/0x02', prefixOverride: 'zigdash'));
        expect(find.text('This topic can switch a gate'), findsOneWidget);
        expect(panels.saved, isEmpty);
      });

      testWidgets('an auto-close that would close the gate is not saved',
          (tester) async {
        // Its topic is the state it watches; it closes through `<topic>/set`.
        final panels = await save(tester, tile(PanelType.autoClose, 'Gate'));
        expect(find.text('This topic can switch a gate'), findsOneWidget);
        expect(panels.saved, isEmpty);
      });

      testWidgets('a schedule the gate check can not clear is not saved',
          (tester) async {
        final panels = await save(tester, tile(PanelType.schedule, 'Lamp/set'),
            home: gateHome(guardFails: true));
        expect(find.text('Change not sent, try again'), findsOneWidget);
        expect(panels.saved, isEmpty);
      });

      testWidgets('a lamp schedule is saved and sent', (tester) async {
        final mgr = _Broker();
        addTearDown(mgr.dispose);
        final panels = await save(tester, tile(PanelType.schedule, 'Lamp/set'),
            home: gateHome(mgr: mgr), mgr: mgr);
        expect(panels.saved, contains(#update));
        expect(mgr.published, ['zigdash/automation/schedule/p1/config']);
        expect(find.text('Dashboard'), findsOneWidget);
      });

      testWidgets('in a Home without gates, a schedule is saved and sent',
          (tester) async {
        final mgr = _Broker();
        addTearDown(mgr.dispose);
        final panels = await save(tester, tile(PanelType.schedule, 'Gate/set'),
            home: gateHome(home: HomeGates(), mgr: mgr), mgr: mgr);
        expect(panels.saved, contains(#update));
        expect(mgr.published, ['zigdash/automation/schedule/p1/config']);
      });

      testWidgets('a lamp toggle is saved', (tester) async {
        final panels = await save(tester, tile(PanelType.toggle, 'lamp/set'));
        expect(find.text('Dashboard'), findsOneWidget, reason: 'saved and closed');
        expect(find.text('This topic can switch a gate'), findsNothing);
        expect(panels.saved, contains(#update));
      });
    });

    testWidgets('a tile using a prefix override opens Advanced',
        (tester) async {
      await tester.pumpWidget(app(panel(prefixOverride: 'z2m', qos: 0)));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Retain'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(_field('z2m'), findsOneWidget);
    });
  });
}

Finder _field(String text) => find.byWidgetPredicate(
    (w) => w is EditableText && w.controller.text == text);

class _Panels implements PanelRepo {
  _Panels(this.panel);
  final Panel panel;
  final saved = <Symbol>[];
  @override
  Future<Panel?> getById(String id) async => panel;
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #update || i.memberName == #setDevice) {
      saved.add(i.memberName);
      return Future<void>.value();
    }
    return super.noSuchMethod(i);
  }
}

class _Dashboards implements DashboardRepo {
  _Dashboards(this.dashboard);
  final Dashboard dashboard;
  @override
  Future<Dashboard?> getById(String id) async => dashboard;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Connected; replays the Home's retained lists; records publishes.
class _Broker extends MqttManager {
  _Broker()
      : super(
          config: const BrokerConfig(
              id: 'c1', host: 'x', port: 1883, protocol: MqttProtocol.tcp),
          password: '',
        );

  final published = <String>[];

  static final _lists = {
    'zigbee2mqtt/bridge/devices': jsonEncode([
      {'friendly_name': 'Lamp', 'ieee_address': '0x01', 'type': 'Router'},
      {'friendly_name': 'Gate', 'ieee_address': '0x02', 'type': 'Router'},
    ]),
    'zigbee2mqtt/bridge/groups': jsonEncode([]),
  };

  @override
  bool get isConnected => true;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final payload = _lists[pattern];
    if (payload == null) return const Stream.empty();
    return Stream.value(MqttRxMessage(
        topic: pattern,
        payload: payload,
        receivedAt: DateTime(2026, 11, 30),
        connectionGeneration: 1));
  }

  @override
  void unsubscribe(String pattern) {}

  @override
  void publish(String topic, String template, Object value,
          {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) =>
      published.add(topic);
}
