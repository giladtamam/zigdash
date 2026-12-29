import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/devices/switch_names.dart';
import 'package:zigdash/features/devices/widgets/device_names_dialog.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/panels/widgets/signal_tile.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../../stored_home.dart';
import '../gates/fake_hub.dart';

/// Names for the switches of a wall panel (light-names plan).

const _ieee = '0xc4d7fdbbfeba0000';
const _base = 'zigbee2mqtt';
const _key = 'switch_names.c1.zigbee2mqtt';

Map<String, Object?> _switch(String? ep) => {
  'type': 'switch',
  'endpoint': ?ep,
  'features': [
    {
      'type': 'binary',
      'name': 'state',
      'property': ep == null ? 'state' : 'state_$ep',
      'access': 3,
      'value_on': 'ON',
      'value_off': 'OFF',
    },
  ],
};

/// Zigbee2MQTT's four-gang Tuya panel: an unnumbered "all" switch first.
final _fourGang = [for (final ep in [null, 'l1', 'l2', 'l3', 'l4']) _switch(ep)];
final _twoGang = [_switch('l1'), _switch('l2')];

/// A shutter with two lights.
final _coverPanel = [
  {
    'type': 'cover',
    'features': [
      {'type': 'enum', 'name': 'state', 'property': 'state', 'access': 3, 'values': ['OPEN', 'CLOSE', 'STOP']},
    ],
  },
  _switch('l1'),
  _switch('l2'),
];
final _oneGang = [_switch(null)];

String _info(Object? devices) => jsonEncode({
  'config': {'devices': devices},
});

Panel _panel(
  List<Object?> exposes, {
  String? ieee = _ieee,
  PanelWidth width = PanelWidth.small,
}) => Panel(
  id: 'p1',
  dashboardId: 'd1',
  name: 'Kitchen',
  type: PanelType.device,
  topic: 'set',
  subscribeTopic: '',
  topicPrefixOverride: 'zigbee2mqtt/$_ieee',
  qos: 1,
  retain: false,
  width: width,
  sortOrder: 0,
  config: DeviceTileConfig(profile: classifyExposes(exposes)).encode(),
  mergeFlags: 0,
  createdAt: DateTime(2026, 12, 27),
  updatedAt: DateTime(2026, 12, 27),
  deviceIeee: ieee,
);

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Widget _tile(
  Panel panel,
  SharedPreferences prefs, {
  String? base,
  FakeHub? hub,
  double width = 159,
  double textScale = 1,
  Locale? locale,
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    homeBaseTopicProvider.overrideWith((ref, _) => base),
    homeGateGuardProvider.overrideWith(
      (ref, _) async => HomeGateGuard.fixed(HomeGates()),
    ),
    connectionStatusProvider.overrideWith(
      (ref, _) => Stream.value(MqttStatus.connected),
    ),
    if (hub != null) mqttManagerProvider.overrideWith((ref, _) async => hub),
    panelValueSnapshotProvider.overrideWith(
      (ref, _) => Stream.value(
        PanelValueSnapshot(
          value: '{"state_l1":"ON"}',
          receivedAt: DateTime(2026, 12, 27),
          connectionGeneration: 1,
          freshness: PanelFreshness.fresh,
        ),
      ),
    ),
    panelValueProvider.overrideWith(
      (ref, _) => Stream.value('{"state_l1":"ON"}'),
    ),
  ],
  child: MaterialApp(
    locale: locale,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: PanelTile(
            connectionId: 'c1',
            dashboardId: 'd1',
            topicPrefix: 'zigbee2mqtt',
            panel: panel,
            locked: true,
          ),
        ),
      ),
    ),
  ),
);

/// A 360 dp phone, where a small tile is 159 wide.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// How many rows the card's chips stand in.
int _chipRows(WidgetTester tester) {
  final chips = find.byType(QuickActionChip);
  final tops = {
    for (var i = 0; i < chips.evaluate().length; i++)
      tester.getTopLeft(chips.at(i)).dy.round(),
  };
  return tops.length;
}

final _panelDevice = Z2mDevice(
  friendlyName: 'Kitchen',
  type: 'Router',
  ieeeAddress: _ieee,
  rawExposes: _fourGang,
);
final _plug = Z2mDevice(
  friendlyName: 'Plug',
  type: 'Router',
  ieeeAddress: _ieee,
  rawExposes: _oneGang,
);

Widget _page(
  SharedPreferences prefs,
  FakeHub hub, {
  Z2mDevice? device,
  String? base = _base,
  List<Override> extra = const [],
}) {
  final db = AppDatabase.test(NativeDatabase.memory());
  final devices = [device ?? _panelDevice];
  return ProviderScope(
    overrides: [
      ...extra,
      storedHome(),
      sharedPreferencesProvider.overrideWithValue(prefs),
      homeBaseTopicProvider.overrideWith((ref, _) => base),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      connectionStatusProvider.overrideWith(
        (ref, _) => Stream.value(hub.status),
      ),
      homeGateGuardProvider.overrideWith(
        (ref, _) async => HomeGateGuard.fixed(HomeGates()),
      ),
      homeGatesProvider.overrideWith(
        (ref, _) => Stream.value(HomeGatesView(HomeGates(), const {})),
      ),
      appDatabaseProvider.overrideWith((ref) {
        ref.onDispose(db.close);
        return db;
      }),
      connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
      dashboardsForConnectionProvider.overrideWith(
        (ref, _) => Stream.value(const []),
      ),
      bridgeDevicesStreamProvider.overrideWith(
        (ref, _) => Stream.value(devices),
      ),
      deviceHealthProvider.overrideWith(
        (ref, _) => Stream.value(deviceHealthFrom(devices, states: const {})),
      ),
      availabilityConfigProvider.overrideWith(
        (ref, _) => Stream.value(AvailabilityConfig.unknown),
      ),
      deviceTilesProvider.overrideWith((ref, _) => Stream.value(const [])),
      unassignedDevicesProvider.overrideWith(
        (ref, _) => AsyncValue.data(devices),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const DevicePage(connectionId: 'c1', ieee: _ieee),
    ),
  );
}

/// The options requests the app sent.
List<Map<String, Object?>> _optionRequests(FakeHub hub) => [
  for (final (topic, body) in hub.published)
    if (topic == '$_base/bridge/request/device/options') body,
];

/// Zigbee2MQTT answering options and rename requests, [ok] or not.
void _answer(FakeHub hub, {bool ok = true}) {
  hub.onPublish = (topic, body) {
    if (!topic.startsWith('$_base/bridge/request/device/')) return;
    final what = topic.split('/').last;
    scheduleMicrotask(
      () => hub.send('$_base/bridge/response/device/$what', {
        'data': what == 'rename' ? {'from': body['from'], 'to': body['to']} : {},
        'status': ok ? 'ok' : 'error',
        if (!ok) 'error': 'refused',
        'transaction': ?body['transaction'],
      }),
    );
  };
}

void main() {
  group('parseSwitchNames', () {
    test('reads names by device and switch', () {
      expect(
        parseSwitchNames(
          _info({
            _ieee: {
              'friendly_name': 'Kitchen',
              'zigdash_names': {'state_l1': ' Ceiling ', 'state_l2': 'מטבח'},
            },
            '0x02': {'friendly_name': 'Plug'},
          }),
        ),
        {
          _ieee: {'state_l1': 'Ceiling', 'state_l2': 'מטבח'},
        },
      );
    });

    test('ignores what is not a name, and cuts a long one', () {
      final names = parseSwitchNames(
        _info({
          _ieee: {
            'zigdash_names': {
              'state_l1': 7,
              'state_l2': '   ',
              'state_l3': 'A very long name for a light',
              'state_l4': '12345678901👨‍👩‍👧tail',
            },
          },
          '0x02': {'zigdash_names': 'no'},
          '0x03': 'no',
        }),
      )!;
      expect(names.keys, [_ieee]);
      expect(names[_ieee], {
        'state_l3': 'A very long',
        'state_l4': '12345678901👨‍👩‍👧',
      });
    });

    test('unreadable is null, not "no names"', () {
      expect(parseSwitchNames('not json'), isNull);
      expect(parseSwitchNames('{"config": 1}'), isNull);
      expect(parseSwitchNames('{"config": {"devices": []}}'), isNull);
      expect(parseSwitchNames(_info({})), isEmpty);
    });

    test('a real-size bridge/info', () {
      final devices = {
        for (var i = 0; i < 150; i++)
          '0x${i.toRadixString(16).padLeft(16, '0')}': {
            'friendly_name': 'device $i',
            if (i % 50 == 0) 'zigdash_names': {'state_l1': 'Light $i'},
          },
      };
      final payload = jsonEncode({
        'config': {'devices': devices},
        'config_schema': {'filler': 'x' * 200000},
      });
      expect(parseSwitchNames(payload), hasLength(3));
    });
  });

  test('the request clears with null and carries a transaction', () {
    final r = switchNamesRequest(_base, _ieee, {
      'state_l1': 'Ceiling',
      'state_l2': null,
    }, 't1');
    expect(r.topic, 'zigbee2mqtt/bridge/request/device/options');
    expect(jsonDecode(r.payload), {
      'id': _ieee,
      'options': {
        'zigdash_names': {'state_l1': 'Ceiling', 'state_l2': null},
      },
      'transaction': 't1',
    });
  });

  group('switch labels', () {
    final four = classifyExposes(_fourGang);

    test('a name replaces the number; the "all" switch is never named', () {
      const names = {'state': 'All', 'state_l2': 'Counter', 'state_gone': 'x'};
      expect(four.switchLabel(0, names: names), isNull);
      expect(four.switchLabel(1, names: names), '1');
      expect(four.switchLabel(2, names: names), 'Counter');
      expect(four.switchNumber(2), '2');
      expect(four.effectiveSwitchNames(names), {'state_l2': 'Counter'});
      expect(four.effectiveSwitchNames(const {'state_gone': 'x'}), isEmpty);
    });

    test('a single switch has no name', () {
      final one = classifyExposes(_oneGang);
      expect(one.switchLabel(0, names: const {'state': 'Lamp'}), isNull);
      expect(namedSwitchesOf(one, const {'state': 'Lamp'}), isEmpty);
    });

    test('a panel with no endpoints is numbered by position', () {
      final plain = classifyExposes([
        for (final p in ['state_a', 'state_b'])
          {
            'type': 'switch',
            'features': [
              {'type': 'binary', 'name': 'state', 'property': p, 'access': 3, 'value_on': 'ON', 'value_off': 'OFF'},
            ],
          },
      ]);
      expect(plain.switchLabel(1, names: const {'state_b': 'Door'}), 'Door');
      expect(plain.switchLabel(0, names: const {'state_b': 'Door'}), '1');
    });

    test('the fields offered: numbered switches, at two or more', () {
      expect(namedSwitchesOf(four, const {'state_l1': 'Ceiling'}), [
        (property: 'state_l1', number: '1', name: 'Ceiling'),
        (property: 'state_l2', number: '2', name: null),
        (property: 'state_l3', number: '3', name: null),
        (property: 'state_l4', number: '4', name: null),
      ]);
    });
  });

  group('switchNamesProvider', () {
    const args = (connectionId: 'c1', base: _base);

    ProviderContainer container(SharedPreferences prefs, FakeHub hub) {
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('the kept copy first, then live; live is kept', () async {
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_l1': 'Old'},
        }),
      });
      final hub = FakeHub();
      final c = container(prefs, hub);
      final sub = c.listen(switchNamesProvider(args), (_, _) {});
      expect(sub.read(), {
        _ieee: {'state_l1': 'Old'},
      });
      await pumpEventQueue();
      hub.send(
        '$_base/bridge/info',
        _info({
          _ieee: {
            'zigdash_names': {'state_l1': 'Ceiling'},
          },
        }),
      );
      await pumpEventQueue();
      expect(sub.read(), {
        _ieee: {'state_l1': 'Ceiling'},
      });
      expect(jsonDecode(prefs.getString(_key)!), {
        _ieee: {'state_l1': 'Ceiling'},
      });
    });

    test('an unreadable message keeps the copy; a device gone is dropped; '
        'cleared names remove the copy', () async {
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_l1': 'Ceiling'},
          '0x02': {'state_l1': 'Gone'},
        }),
      });
      final hub = FakeHub();
      final c = container(prefs, hub);
      final sub = c.listen(switchNamesProvider(args), (_, _) {});
      await pumpEventQueue();
      hub.send('$_base/bridge/info', 'not json');
      await pumpEventQueue();
      expect(sub.read().keys, [_ieee, '0x02']);
      expect(prefs.getString(_key), isNotNull);

      hub.send(
        '$_base/bridge/info',
        _info({
          _ieee: {
            'zigdash_names': {'state_l1': 'Ceiling'},
          },
        }),
      );
      await pumpEventQueue();
      expect(sub.read().keys, [_ieee]);

      hub.send('$_base/bridge/info', _info({_ieee: {}}));
      await pumpEventQueue();
      expect(sub.read(), isEmpty);
      expect(prefs.getString(_key), isNull);
    });

    test('a device whose names did not change keeps its map', () async {
      final prefs = await _prefs();
      final hub = FakeHub();
      final c = container(prefs, hub);
      var kitchen = 0, hall = 0;
      c.listen(
        switchNamesProvider(args).select((m) => m[_ieee]),
        (_, _) => kitchen++,
      );
      c.listen(
        switchNamesProvider(args).select((m) => m['0x02']),
        (_, _) => hall++,
      );
      await pumpEventQueue();
      Map<String, Object?> devices(String hallName) => {
        _ieee: {
          'zigdash_names': {'state_l1': 'Ceiling'},
        },
        '0x02': {
          'zigdash_names': {'state_l1': hallName},
        },
      };
      hub.send('$_base/bridge/info', _info(devices('Hall')));
      await pumpEventQueue();
      expect((kitchen, hall), (1, 1));
      hub.send('$_base/bridge/info', _info(devices('Stairs')));
      await pumpEventQueue();
      expect((kitchen, hall), (1, 2));
    });

    test('a changed base topic leaves exactly one kept copy', () async {
      final prefs = await _prefs({
        'switch_names.c1.old': jsonEncode({
          _ieee: {'state_l1': 'Old'},
        }),
        'switch_names.c2.zigbee2mqtt': '{}',
      });
      final hub = FakeHub();
      final c = container(prefs, hub);
      c.listen(switchNamesProvider(args), (_, _) {});
      await pumpEventQueue();
      hub.send(
        '$_base/bridge/info',
        _info({
          _ieee: {
            'zigdash_names': {'state_l1': 'Ceiling'},
          },
        }),
      );
      await pumpEventQueue();
      expect(
        prefs.getKeys().where((k) => k.startsWith('switch_names.c1.')),
        [_key],
      );
      expect(prefs.getString('switch_names.c2.zigbee2mqtt'), isNotNull);

      await forgetSwitchNames(prefs, 'c1');
      expect(prefs.getKeys().where((k) => k.startsWith('switch_names.c1.')), isEmpty);
      expect(prefs.getString('switch_names.c2.zigbee2mqtt'), isNotNull);
    });

    test('a new manager (Remote turned on) is followed', () async {
      final prefs = await _prefs();
      final first = FakeHub();
      final second = FakeHub();
      var hub = first;
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
        ],
      );
      addTearDown(c.dispose);
      final sub = c.listen(switchNamesProvider(args), (_, _) {});
      await pumpEventQueue();
      expect(first.refs['$_base/bridge/info'], 1);
      hub = second;
      c.invalidate(mqttManagerProvider('c1'));
      await pumpEventQueue();
      expect(first.refs['$_base/bridge/info'] ?? 0, 0);
      expect(second.refs['$_base/bridge/info'], 1);
      second.send(
        '$_base/bridge/info',
        _info({
          _ieee: {
            'zigdash_names': {'state_l1': 'Ceiling'},
          },
        }),
      );
      await pumpEventQueue();
      expect(sub.read(), {
        _ieee: {'state_l1': 'Ceiling'},
      });
    });

    test('a base with no names still clears a copy kept under another',
        () async {
      final prefs = await _prefs({
        'switch_names.c1.old': jsonEncode({
          _ieee: {'state_l1': 'Old'},
        }),
      });
      final hub = FakeHub();
      final c = container(prefs, hub);
      c.listen(switchNamesProvider(args), (_, _) {});
      await pumpEventQueue();
      hub.send('$_base/bridge/info', _info({_ieee: {}}));
      await pumpEventQueue();
      expect(prefs.getKeys().where((k) => k.startsWith('switch_names.')), isEmpty);
    });

    test('releases its subscription', () async {
      final prefs = await _prefs();
      final hub = FakeHub();
      final c = container(prefs, hub);
      final sub = c.listen(switchNamesProvider(args), (_, _) {});
      await pumpEventQueue();
      expect(hub.refs['$_base/bridge/info'], 1);
      sub.close();
      await c.pump();
      await pumpEventQueue();
      expect(hub.refs['$_base/bridge/info'] ?? 0, 0);
    });
  });

  group('saveSwitchNames', () {
    test('one request; ok on its own transaction', () async {
      final hub = FakeHub();
      _answer(hub);
      expect(
        await saveSwitchNames(hub, _base, _ieee, {'state_l1': 'Ceiling'}),
        isNull,
      );
      expect(_optionRequests(hub), hasLength(1));
      expect(hub.refs['$_base/bridge/response/device/options'] ?? 0, 0);
    });

    test("an error is told; another phone's answer is not ours", () async {
      final hub = FakeHub();
      _answer(hub, ok: false);
      expect(
        await saveSwitchNames(hub, _base, _ieee, {'state_l1': 'Ceiling'}),
        'refused',
      );

      final other = FakeHub();
      other.onPublish = (topic, body) => scheduleMicrotask(
        () => other.send('$_base/bridge/response/device/options', {
          'data': {},
          'status': 'ok',
          'transaction': 'someone-else',
        }),
      );
      await runZonedGuarded(
        () async {
          final answer = saveSwitchNames(other, _base, _ieee, {
            'state_l1': 'Ceiling',
          });
          expect(
            await answer.timeout(
              const Duration(milliseconds: 50),
              onTimeout: () => 'still waiting',
            ),
            'still waiting',
          );
        },
        (_, _) {},
      );
    });
  });

  group('the card', () {
    testWidgets('no names: numbers, exactly as before', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_tile(_panel(_fourGang), await _prefs()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final n in ['1', '2', '3', '4']) {
        expect(find.text(n), findsOneWidget);
      }
      expect(_chipRows(tester), 3);
    });

    testWidgets('kept names are on the first frame, with the same chip rows',
        (tester) async {
      _phone(tester);
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {
            'state_l1': 'Ceiling',
            'state_l2': 'Counter top',
            'state_l4': 'תאורת חדר',
            'state_gone': 'x',
          },
        }),
      });
      await tester.pumpWidget(_tile(_panel(_fourGang), prefs));
      // One frame: no base topic yet, the kept copy answers.
      expect(find.text('Ceiling'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Counter top'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('תאורת חדר'), findsOneWidget);
      expect(find.byTooltip('Ceiling · Turn on or off'), findsOneWidget);
      expect(find.byTooltip('3 · Turn on or off'), findsOneWidget);
      expect(find.byTooltip('Turn on or off'), findsOneWidget);
      expect(_chipRows(tester), 3);
    });

    testWidgets('large text: still no overflow, same chip rows', (tester) async {
      _phone(tester);
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_l1': 'Ceiling lamp', 'state_l2': 'Counter top'},
        }),
      });
      await tester.pumpWidget(
        _tile(_panel(_fourGang), prefs, textScale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_chipRows(tester), 3);
    });

    testWidgets('a word a little too wide is made smaller, not broken in two',
        (tester) async {
      _phone(tester);
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {
            'state_l1': 'Hall',
            'state_l2': 'Porch',
            'state_l3': 'Dining table',
            'state_l4': 'Wohnzimmerbeleuchtung',
          },
        }),
      });
      await tester.pumpWidget(_tile(_panel(_fourGang), prefs));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      double font(String t) => tester.widget<Text>(find.text(t)).style!.fontSize!;
      double height(String t) => tester.getSize(find.text(t)).height;
      // The test font is 12 px a letter and the column 54: five letters are
      // a little too wide. One word, one line, in a smaller size (never
      // under 80%).
      expect(font('Porch'), lessThan(font('Hall')));
      expect(font('Porch'), greaterThanOrEqualTo(font('Hall') * 0.78));
      expect(height('Porch'), lessThanOrEqualTo(height('Hall')));
      // Two words that each fit keep the size and take two lines.
      expect(font('Dining table'), font('Hall'));
      expect(height('Dining table'), greaterThan(height('Hall')));
      // Far too long: left as it was.
      expect(font('Wohnzimmerbeleuchtung'), font('Hall'));
      expect(_chipRows(tester), 3);
    });

    testWidgets('two switches: beside the icon with no names, a named row '
        'with one', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_tile(_panel(_twoGang), await _prefs()));
      await tester.pumpAndSettle();
      expect(find.byType(QuickActionChip), findsNWidgets(2));
      expect(find.text('1'), findsNothing);

      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_l2': 'Reading'},
        }),
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_tile(_panel(_twoGang), prefs));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(QuickActionChip), findsNWidgets(2));
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
    });

    testWidgets('only stale names, or a tile with no address: as unnamed',
        (tester) async {
      _phone(tester);
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_gone': 'x', 'state_l1': 'Ceiling'},
        }),
      });
      await tester.pumpWidget(_tile(_panel(_twoGang, ieee: null), prefs));
      await tester.pumpAndSettle();
      expect(find.text('Ceiling'), findsNothing);
      expect(find.text('1'), findsNothing);
    });

    testWidgets('live names replace the numbers, and clearing brings them back',
        (tester) async {
      _phone(tester);
      final hub = FakeHub();
      await tester.pumpWidget(
        _tile(_panel(_fourGang), await _prefs(), base: _base, hub: hub),
      );
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      hub.send(
        '$_base/bridge/info',
        _info({
          _ieee: {
            'zigdash_names': {'state_l1': 'Ceiling'},
          },
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ceiling'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      hub.send('$_base/bridge/info', _info({_ieee: {}}));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('the card, full width', () {
    final names = jsonEncode({
      _ieee: {
        'state_l1': 'Ceiling lamp',
        'state_l2': 'Counter top',
        'state_l3': 'Island',
        'state_l4': 'Dining',
      },
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('five chips stand in as many rows named as unnamed, '
          'text x$scale', (tester) async {
        _phone(tester);
        final panel = _panel(_fourGang, width: PanelWidth.wide);
        await tester.pumpWidget(
          _tile(panel, await _prefs(), width: 328, textScale: scale),
        );
        await tester.pumpAndSettle();
        final unnamed = _chipRows(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _tile(
            panel,
            await _prefs({_key: names}),
            width: 328,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Island'), findsOneWidget);
        expect(_chipRows(tester), unnamed);
      });
    }

    testWidgets('in Hebrew, right to left', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _tile(
          _panel(_fourGang, width: PanelWidth.wide),
          await _prefs({
            _key: jsonEncode({
              _ieee: {'state_l1': 'תאורת חדר', 'state_l2': 'מטבח'},
            }),
          }),
          width: 328,
          locale: const Locale('he'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The first light stands at the right.
      expect(
        tester.getCenter(find.text('תאורת חדר')).dx,
        greaterThan(tester.getCenter(find.text('מטבח')).dx),
      );
    });

    testWidgets("a shutter's lights are named too", (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _tile(
          _panel(_coverPanel, width: PanelWidth.wide),
          await _prefs({
            _key: jsonEncode({
              _ieee: {'state_l1': 'Porch'},
            }),
          }),
          width: 328,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Porch'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets("the card's sheet lists the lights by name", (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _tile(
          _panel(_fourGang, width: PanelWidth.wide),
          await _prefs({
            _key: jsonEncode({
              _ieee: {'state_l1': 'Ceiling'},
            }),
          }),
          width: 328,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kitchen'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SwitchListTile, 'Ceiling'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, '2'), findsOneWidget);
    });
  });

  group('the dialog', () {
    Future<DeviceNamesResult?> open(
      WidgetTester tester, {
      List<NamedSwitch> switches = const [],
      List<String> stale = const [],
      required Future<void> Function() act,
    }) async {
      DeviceNamesResult? result;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showDialog(
                context: context,
                builder: (_) => DeviceNamesDialog(
                  deviceName: 'Kitchen',
                  switches: switches,
                  staleKeys: stale,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await act();
      await tester.pumpAndSettle();
      return result;
    }

    final fields = namedSwitchesOf(classifyExposes(_fourGang), const {
      'state_l1': 'Ceiling',
      'state_l2': 'Counter',
    });

    testWidgets('without switches it is the rename dialog', (tester) async {
      final result = await open(
        tester,
        act: () async {
          expect(find.text('Rename device'), findsOneWidget);
          expect(
            find.text('A name for the room or the device, like Bedroom'),
            findsOneWidget,
          );
          await tester.enterText(find.byType(TextField), ' Hall ');
          await tester.tap(find.text('Rename'));
        },
      );
      expect(result!.deviceName, 'Hall');
      expect(result.changedNames, isEmpty);
    });

    testWidgets('fields keep their number as a label; only changes are sent',
        (tester) async {
      final result = await open(
        tester,
        switches: fields,
        stale: ['state_gone'],
        act: () async {
          expect(find.text('Names'), findsOneWidget);
          expect(find.text('Name'), findsOneWidget);
          expect(find.byType(TextField), findsNWidgets(5));
          // The label is there although the field is filled.
          expect(find.text('1'), findsOneWidget);
          expect(find.text('Ceiling'), findsOneWidget);
          expect(
            find.text('A name for the room or the device, like Bedroom'),
            findsNothing,
          );
          await tester.enterText(
            find.byKey(const ValueKey('switch-name-state_l2')),
            '',
          );
          await tester.enterText(
            find.byKey(const ValueKey('switch-name-state_l3')),
            'A very long name here',
          );
          await tester.enterText(
            find.byKey(const ValueKey('switch-name-state_l4')),
            '4',
          );
          await tester.tap(find.text('Save'));
        },
      );
      expect(result!.deviceName, 'Kitchen');
      expect(result.changedNames, {
        'state_l2': null,
        'state_l3': 'A very long',
        'state_gone': null,
      });
    });

    testWidgets('nothing changed: stale names alone ask for nothing',
        (tester) async {
      final result = await open(
        tester,
        switches: fields,
        stale: ['state_gone'],
        act: () => tester.tap(find.text('Save')),
      );
      expect(result!.changedNames, isEmpty);
    });

    testWidgets('five fields scroll above the keyboard on a small phone',
        (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.reset);
      await open(
        tester,
        switches: fields,
        act: () async => expect(tester.takeException(), isNull),
      );
    });
  });

  group('the device page', () {
    testWidgets('names saved in one request, the rename first; no message '
        'for names alone', (tester) async {
      final hub = FakeHub();
      _answer(hub);
      final prefs = await _prefs();
      await tester.pumpWidget(_page(prefs, hub));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      expect(find.text('Names'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('switch-name-state_l1')),
        'Ceiling',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final requests = _optionRequests(hub);
      expect(requests, hasLength(1));
      expect(requests.single['id'], _ieee);
      expect(requests.single['options'], {
        'zigdash_names': {'state_l1': 'Ceiling'},
      });
      expect(
        hub.published.where((p) => p.$1.endsWith('/device/rename')),
        isEmpty,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('saved names are counted once, with nothing about them; '
        'refused names and a rename alone are not', (tester) async {
      final sink = _Sink();
      final counted = [
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
      ];
      List<String> saves() => [
        for (final s in sink.sent)
          if (s.startsWith('switch_names_saved')) s,
      ];
      Future<void> save(FakeHub hub, {String? device, String? light}) async {
        await tester.pumpWidget(_page(await _prefs(), hub, extra: counted));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Rename'));
        await tester.pumpAndSettle();
        if (device != null) {
          await tester.enterText(
            find.byKey(const ValueKey('device-name')),
            device,
          );
        }
        if (light != null) {
          await tester.enterText(
            find.byKey(const ValueKey('switch-name-state_l1')),
            light,
          );
        }
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }

      final renamed = FakeHub();
      _answer(renamed);
      await save(renamed, device: 'Hall');
      expect(
        renamed.published.where((p) => p.$1.endsWith('/device/rename')),
        hasLength(1),
      );
      expect(saves(), isEmpty);
      final refusing = FakeHub();
      _answer(refusing, ok: false);
      await save(refusing, light: 'Ceiling');
      expect(_optionRequests(refusing), hasLength(1));
      expect(saves(), isEmpty);
      final taking = FakeHub();
      _answer(taking);
      await save(taking, light: 'Ceiling');
      expect(saves(), ['switch_names_saved {}']);
    });

    testWidgets('the device name emptied: the names are still saved',
        (tester) async {
      final hub = FakeHub();
      _answer(hub);
      await tester.pumpWidget(_page(await _prefs(), hub));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('device-name')), '');
      await tester.enterText(
        find.byKey(const ValueKey('switch-name-state_l1')),
        'Ceiling',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(_optionRequests(hub), hasLength(1));
      expect(
        hub.published.where((p) => p.$1.endsWith('/device/rename')),
        isEmpty,
      );
    });

    testWidgets('a refused rename stops; refused names say so', (tester) async {
      final hub = FakeHub();
      _answer(hub, ok: false);
      await tester.pumpWidget(_page(await _prefs(), hub));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('device-name')), 'Hall');
      await tester.enterText(
        find.byKey(const ValueKey('switch-name-state_l1')),
        'Ceiling',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't rename: refused"), findsOneWidget);
      expect(_optionRequests(hub), isEmpty);

      ScaffoldMessenger.of(
        tester.element(find.byType(DevicePage)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('switch-name-state_l1')),
        'Ceiling',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the names. Try again."), findsOneWidget);
    });

    testWidgets('no answer in five seconds says so', (tester) async {
      final hub = FakeHub();
      await tester.pumpWidget(_page(await _prefs(), hub));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('switch-name-state_l1')),
        'Ceiling',
      );
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the names. Try again."), findsOneWidget);
    });

    testWidgets('through the relay there is no pencil', (tester) async {
      final hub = FakeHub()..endpoint = MqttEndpoint.relay;
      await tester.pumpWidget(_page(await _prefs(), hub));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rename'), findsNothing);
    });

    testWidgets('disconnected, without a base topic, or a single switch: '
        'the rename dialog', (tester) async {
      Future<void> expectPlain(Widget page) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(page);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Rename'));
        await tester.pumpAndSettle();
        expect(find.text('Rename device'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
      }

      final prefs = await _prefs();
      final down = FakeHub()..drop();
      await expectPlain(_page(prefs, down));
      await expectPlain(_page(prefs, FakeHub(), base: null));
      await expectPlain(_page(prefs, FakeHub(), device: _plug));
    });

    testWidgets("the sheet's rows carry the names", (tester) async {
      final hub = FakeHub();
      final prefs = await _prefs({
        _key: jsonEncode({
          _ieee: {'state_l1': 'Ceiling'},
        }),
      });
      await tester.pumpWidget(_page(prefs, hub));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SwitchListTile, 'Ceiling'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, '2'), findsOneWidget);
    });
  });
}

class _Sink implements AnalyticsSink {
  /// "name {props}", as sent.
  final sent = <String>[];

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}
