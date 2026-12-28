import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/core/theme/signal_colors.dart';
import 'package:zigdash/core/theme/signal_icons.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/panel_tile.dart';
import 'package:zigdash/features/panels/widgets/signal_tile.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

class _Recorder extends MqttManager {
  _Recorder()
      : super(
          config: const BrokerConfig(
              id: 'c1', host: 'localhost', port: 1883, protocol: MqttProtocol.tcp),
          password: '',
        );

  final sent = <(String, Map<String, Object?>)>[];

  /// When set, taps wait for it, as during a reconnect.
  Completer<bool>? reconnect;

  @override
  Future<bool> readyForTap() async => await reconnect?.future ?? true;

  @override
  bool get isConnected => true;

  @override
  void publishRaw(String topic, String payload,
      {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) {
    // State requests (once per connection) are not commands.
    if (topic.endsWith('/get')) return;
    sent.add((topic, json.decode(payload) as Map<String, Object?>));
  }
}

const _bulb = [
  {
    'type': 'light',
    'features': [
      {'type': 'binary', 'name': 'state', 'property': 'state', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF', 'value_toggle': 'TOGGLE'},
      {'type': 'numeric', 'name': 'brightness', 'property': 'brightness', 'access': 7, 'value_min': 0, 'value_max': 254},
      {'type': 'numeric', 'name': 'color_temp', 'property': 'color_temp', 'access': 7, 'value_min': 142, 'value_max': 500},
      {'type': 'composite', 'name': 'color_xy', 'property': 'color', 'access': 7},
    ],
  },
];

/// A wall panel: a shutter and four lights (no TOGGLE, like Tuya's).
final _shutterPanel = <Object?>[
  {
    'type': 'cover',
    'features': [
      {'type': 'enum', 'name': 'state', 'property': 'state', 'access': 3, 'values': ['OPEN', 'CLOSE', 'STOP']},
    ],
  },
  for (final ep in ['l1', 'l2', 'l3', 'l4'])
    {
      'type': 'switch',
      'endpoint': ep,
      'features': [
        {'type': 'binary', 'name': 'state', 'property': 'state_$ep', 'endpoint': ep, 'access': 3, 'value_on': 'ON', 'value_off': 'OFF'},
      ],
    },
];

Panel _device(List<Object?> exposes, {String name = 'Living room bulb', PanelWidth width = PanelWidth.wide}) => Panel(
      id: 'p1',
      dashboardId: 'd1',
      name: name,
      type: PanelType.device,
      topic: 'set',
      subscribeTopic: '',
      topicPrefixOverride: 'zigbee2mqtt/0xc4d7fdbbfeba0000',
      qos: 1,
      retain: false,
      width: width,
      sortOrder: 0,
      config: DeviceTileConfig(profile: classifyExposes(exposes)).encode(),
      mergeFlags: 0,
      createdAt: DateTime(2026, 9, 26),
      updatedAt: DateTime(2026, 9, 26),
      deviceIeee: '0xc4d7fdbbfeba0000',
    );

Widget _wrap(Panel panel,
        {Object? state, _Recorder? mgr, bool animations = true, double width = 380}) =>
    ProviderScope(
      overrides: [
        // No gates in these Homes; the cached list is read from prefs.
        sharedPreferencesProvider.overrideWithValue(_gatePrefs),
        // No database here: no base topic, so no names for its switches.
        homeBaseTopicProvider.overrideWith((ref, _) => null),
        // No gates in these Homes.
        homeGateGuardProvider.overrideWith(
          (ref, _) async => HomeGateGuard.fixed(HomeGates()),
        ),
        connectionStatusProvider
            .overrideWith((ref, _) => Stream.value(MqttStatus.connected)),
        if (mgr != null) mqttManagerProvider.overrideWith((ref, _) async => mgr),
        panelValueSnapshotProvider.overrideWith((ref, _) => Stream.value(
              PanelValueSnapshot(
                value: state == null ? null : json.encode(state),
                receivedAt: DateTime(2026, 9, 26),
                connectionGeneration: 1,
                freshness: PanelFreshness.fresh,
              ),
            )),
        panelValueProvider.overrideWith((ref, _) =>
            state == null ? const Stream.empty() : Stream.value(json.encode(state))),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: !animations),
          child: child!,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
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
    );

/// Finds text ignoring the left-to-right isolates wrapped around values.
Finder _text(String s) => find.byWidgetPredicate((w) =>
    w is Text && w.data?.replaceAll(RegExp('[\u2066-\u2069]'), '') == s);

late SharedPreferences _gatePrefs;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _gatePrefs = await SharedPreferences.getInstance();
  });
  testWidgets('color light shows state, brightness and kelvin; icon toggles',
      (tester) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(_device(_bulb), mgr: mgr, state: {
      'state': 'ON',
      'brightness': 254,
      'color_mode': 'color_temp',
      'color_temp': 500,
    }));
    await tester.pumpAndSettle();

    expect(find.text('Living room bulb'), findsOneWidget);
    expect(_text('On · 100% · 2000 K'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.lightbulb));
    await tester.pumpAndSettle();
    expect(mgr.sent.single.$1, 'zigbee2mqtt/0xc4d7fdbbfeba0000/set');
    expect(mgr.sent.single.$2, {'state': 'OFF'});
  });

  testWidgets('before the first report the tile says so and still toggles',
      (tester) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(_device(_bulb), mgr: mgr));
    await tester.pumpAndSettle();

    expect(find.text('Waiting for first report'), findsOneWidget);
    await tester.tap(find.byIcon(Symbols.lightbulb));
    await tester.pumpAndSettle();
    expect(mgr.sent.single.$2, {'state': 'ON'});
  });

  testWidgets('a device that ignores its state request reads Not responding',
      (tester) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(_device(_bulb), mgr: mgr));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for first report'), findsOneWidget);

    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.text('Not responding'), findsOneWidget);
  });

  testWidgets('the color sheet sends a preset as hex', (tester) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(_device(_bulb), mgr: mgr,
        state: {'state': 'ON', 'brightness': 100, 'color_mode': 'color_temp', 'color_temp': 300}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Living room bulb'));
    await tester.pumpAndSettle();
    expect(find.text('Brightness'), findsWidgets);
    expect(find.text('White'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('#ff6060'));
    await tester.pumpAndSettle();

    expect(mgr.sent.last.$2, {
      'color': {'hex': '#ff6060'},
    });
  });

  Panel leak() => _device([
        {'type': 'binary', 'name': 'water_leak', 'property': 'water_leak', 'access': 1, 'value_on': true, 'value_off': false},
        {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
      ], name: 'Laundry leak');

  testWidgets('a leak alarm fills the tile with the attention colour',
      (tester) async {
    // Animations off: the fill holds steady, so the tile settles.
    await tester.pumpWidget(_wrap(leak(),
        state: {'water_leak': true, 'battery': 15}, animations: false));
    await tester.pumpAndSettle();

    expect(_text('Leak detected · 15%'), findsOneWidget);
    final card = tester.widget<Card>(find.byType(Card));
    expect(card.color,
        SignalColors.of(tester.element(find.byType(Card))).attention);
  });

  testWidgets('a leak alarm pulses slowly (signal-2.0.md §6)', (tester) async {
    await tester.pumpWidget(
        _wrap(leak(), state: {'water_leak': true, 'battery': 15}));
    await tester.pump(); // the alarm arrives; the pulse starts now
    final roles = SignalColors.of(tester.element(find.byType(Card)));
    Matcher near(Color c) => predicate<Color?>(
        (f) => f != null &&
            (f.r - c.r).abs() + (f.g - c.g).abs() + (f.b - c.b).abs() < 0.01,
        'close to $c');
    Color? fill() => tester.widget<Card>(find.byType(Card)).color;

    // A second in, the fill reaches the far end of the pulse...
    await tester.pump(const Duration(seconds: 1));
    expect(fill(), near(roles.attentionPulse));
    // ...and a second later it is back at the attention fill.
    await tester.pump(const Duration(seconds: 1));
    expect(fill(), near(roles.attention));
    expect(tester.hasRunningAnimations, isTrue, reason: 'it keeps pulsing');
  });

  testWidgets('a dry leak sensor does not pulse', (tester) async {
    await tester.pumpWidget(
        _wrap(leak(), state: {'water_leak': false, 'battery': 80}));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('climate leads with the temperature', (tester) async {
    await tester.pumpWidget(_wrap(
      _device([
        {'type': 'numeric', 'name': 'temperature', 'property': 'temperature', 'access': 1, 'unit': '°C'},
        {'type': 'numeric', 'name': 'humidity', 'property': 'humidity', 'access': 1, 'unit': '%'},
      ], name: 'Living room'),
      state: {'temperature': 21.43, 'humidity': 48},
    ));
    await tester.pumpAndSettle();
    expect(_text('21.4°C'), findsOneWidget);
    expect(_text('48%'), findsOneWidget);
  });

  testWidgets('a sensor tile offers its graph; a door and a bulb do not (3.1.2)',
      (tester) async {
    await tester.pumpWidget(_wrap(
      _device([
        {'type': 'numeric', 'name': 'temperature', 'property': 'temperature', 'access': 1, 'unit': '°C'},
      ], name: 'Living room'),
      state: {'temperature': 21.43},
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tile-history')), findsOneWidget);
    expect(find.byTooltip('History'), findsOneWidget);

    await tester.pumpWidget(_wrap(
      _device([
        {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1, 'value_on': true, 'value_off': false},
      ], name: 'Front door'),
      state: {'contact': true},
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tile-history')), findsNothing);
  });

  testWidgets('contact true reads Closed', (tester) async {
    await tester.pumpWidget(_wrap(
      _device([
        {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1, 'value_on': true, 'value_off': false},
      ], name: 'Front door'),
      state: {'contact': true},
    ));
    await tester.pumpAndSettle();
    expect(_text('Closed'), findsOneWidget);
  });

  testWidgets('a two-gang switch shows both endpoints and toggles each',
      (tester) async {
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(
      _device([
        for (final ep in ['l1', 'l2'])
          {
            'type': 'switch',
            'endpoint': ep,
            'features': [
              {'type': 'binary', 'name': 'state', 'property': 'state_$ep', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF'},
            ],
          },
      ], name: 'Garden relay'),
      mgr: mgr,
      state: {'state_l1': 'ON', 'state_l2': 'OFF'},
    ));
    await tester.pumpAndSettle();

    expect(_text('1 on · 1 off'), findsOneWidget);
    await tester.tap(find.byIcon(Symbols.powerSettingsNew).last);
    await tester.pumpAndSettle();
    expect(mgr.sent.single.$2, {'state_l2': 'ON'});
  });

  testWidgets('a shutter panel shows its four lights on the card',
      (tester) async {
    final mgr = _Recorder();
    await tester.pumpWidget(_wrap(
      _device(_shutterPanel, name: 'Nisko panel'),
      state: {'state': 'STOP', 'state_l1': 'ON', 'state_l2': 'OFF'},
      mgr: mgr,
    ));
    await tester.pumpAndSettle();

    final chips = find.byType(QuickActionChip);
    expect(chips, findsNWidgets(4));
    for (final n in ['1', '2', '3', '4']) {
      expect(find.text(n), findsOneWidget);
    }
    expect([for (final c in tester.widgetList<QuickActionChip>(chips)) c.on],
        [true, false, null, null]);

    // Each chip switches its own light; an unknown one goes on. The shutter
    // still works from the same card.
    for (var i = 0; i < 4; i++) {
      await tester.tap(chips.at(i));
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pump();
    expect([for (final (_, c) in mgr.sent) c], [
      {'state_l1': 'OFF'},
      {'state_l2': 'ON'},
      {'state_l3': 'ON'},
      {'state_l4': 'ON'},
      {'state': 'OPEN'},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('taps on several lights while reconnecting are all sent',
      (tester) async {
    final mgr = _Recorder()..reconnect = Completer<bool>();
    await tester.pumpWidget(_wrap(
      _device(_shutterPanel),
      state: {'state_l1': 'ON'},
      mgr: mgr,
    ));
    await tester.pumpAndSettle();
    final chips = find.byType(QuickActionChip);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.tap(chips.at(0));
    await tester.tap(chips.at(1));
    await tester.tap(chips.at(2));
    // The same light again, and Stop after Open: one command each.
    await tester.tap(chips.at(1));
    await tester.tap(find.byIcon(Icons.stop));
    await tester.pump();
    expect(mgr.sent, isEmpty);
    mgr.reconnect!.complete(true);
    await tester.pumpAndSettle();
    expect([for (final (_, c) in mgr.sent) c], [
      {'state': 'STOP'},
      {'state_l1': 'OFF'},
      {'state_l2': 'ON'},
      {'state_l3': 'ON'},
    ]);
  });

  testWidgets('several lights tapped offline say so once', (tester) async {
    final mgr = _Recorder()..reconnect = Completer<bool>();
    await tester.pumpWidget(_wrap(_device(_shutterPanel), mgr: mgr));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byType(QuickActionChip).at(i));
    }
    mgr.reconnect!.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(mgr.sent, isEmpty);
  });

  testWidgets('a shutter alone has no light chips', (tester) async {
    await tester.pumpWidget(_wrap(_device([_shutterPanel.first]),
        state: {'state': 'OPEN'}));
    await tester.pumpAndSettle();
    expect(find.byType(QuickActionChip), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
  });

  // Zigbee2MQTT's own TS0601_4gang_7ytnacie: an unnumbered switch for all
  // of them, and a TOGGLE it lists and refuses.
  final fourGang = [
    for (final ep in [null, 'l1', 'l2', 'l3', 'l4'])
      {
        'type': 'switch',
        'endpoint': ?ep,
        'features': [
          {'type': 'binary', 'name': 'state', 'property': ep == null ? 'state' : 'state_$ep', 'access': 3, 'value_on': 'ON', 'value_off': 'OFF', 'value_toggle': 'TOGGLE'},
        ],
      },
  ];

  testWidgets('a four-gang panel has every switch on its card, also a narrow one',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final mgr = _Recorder();
    // A small tile on a 360 dp phone.
    await tester.pumpWidget(_wrap(
      _device(fourGang, name: 'Hall lights', width: PanelWidth.small),
      state: {'state': 'ON', 'state_l1': 'ON', 'state_l2': 'OFF'},
      mgr: mgr,
      width: 159,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final chips = find.byType(QuickActionChip);
    expect(chips, findsNWidgets(5));
    for (final n in ['1', '2', '3', '4']) {
      expect(find.text(n), findsOneWidget);
      expect(find.byTooltip('$n · Turn on or off'), findsOneWidget);
    }
    expect(find.byTooltip('Turn on or off'), findsOneWidget);
    expect(
      tester.getSemantics(find.byTooltip('1 · Turn on or off')),
      isSemantics(tooltip: '1 · Turn on or off', isToggled: true, hasTapAction: true),
    );
    for (var i = 1; i < 5; i++) {
      await tester.tap(chips.at(i));
      await tester.pump();
    }
    expect([for (final (_, c) in mgr.sent) c], [
      {'state_l1': 'OFF'},
      {'state_l2': 'ON'},
      {'state_l3': 'ON'},
      {'state_l4': 'ON'},
    ]);
    semantics.dispose();
  });

  testWidgets('its sheet numbers the four and not the one for all',
      (tester) async {
    await tester.pumpWidget(_wrap(_device(fourGang, name: 'Hall lights'),
        state: {'state_l1': 'ON'}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hall lights'));
    await tester.pumpAndSettle();
    final titles = [
      for (final t in tester.widgetList<SwitchListTile>(find.byType(SwitchListTile)))
        (t.title! as Text).data,
    ];
    expect(titles, ['Turn on or off', '1', '2', '3', '4']);
  });

  testWidgets('a shutter panel fits a narrow card', (tester) async {
    await tester.pumpWidget(_wrap(
      _device(_shutterPanel, width: PanelWidth.small),
      state: {'state': 'OPEN', 'state_l1': 'ON'},
      width: 159,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(QuickActionChip), findsNWidgets(4));
  });

  // 3.8.7 (own-switch-look-387.md §1): written before signal_tile.dart was
  // extracted and unchanged after it: the chip and card keep their
  // semantics.
  testWidgets('a switch tile: the chip toggles, the card opens controls',
      (tester) async {
    final handle = tester.ensureSemantics();
    final mgr = _Recorder();
    addTearDown(mgr.dispose);
    await tester.pumpWidget(_wrap(
      _device([
        {
          'type': 'switch',
          'features': [
            {'type': 'binary', 'name': 'state', 'property': 'state', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF'},
          ],
        },
      ], name: 'Hall plug'),
      mgr: mgr,
      state: {'state': 'ON'},
    ));
    await tester.pumpAndSettle();

    final chip = tester.getSemantics(find.byIcon(Symbols.powerSettingsNew));
    expect(
        chip,
        matchesSemantics(
          hasToggledState: true,
          isToggled: true,
          tooltip: 'Turn on or off',
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ));
    final card = tester.getSemantics(find.text('Hall plug'));
    expect(
        card.getSemanticsData().customSemanticsActionIds,
        isNotEmpty,
        reason: 'the Controls action');
    expect(card.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(card.label, contains('Hall plug'));
    handle.dispose();
  });
}
