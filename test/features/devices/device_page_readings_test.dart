import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/devices/device_health.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/history/history_config.dart';
import 'package:zigdash/features/history/history_sheet.dart';
import 'package:zigdash/features/panels/widgets/device_tile_panel.dart'
    show ltr;
import 'package:zigdash/l10n/app_localizations.dart';

import 'device_page_fixtures.dart';

/// The device page's numbers (docs/design/device-page-by-kind.md, step 1):
/// a mains device's voltage is a reading, and the History card opens on
/// the reading the recorder keeps.
void main() {
  late SharedPreferences prefs;

  setUp(() async => prefs = await consentingPrefs());

  const plugState =
      '{"state":"ON","energy":12.5,"current":0.2,"voltage":231,"power":45,'
      '"energy_yesterday":1.1,"energy_today":0.42,"energy_month":7.3}';
  const plugStateNoVoltage =
      '{"state":"ON","energy":12.5,"current":0.2,"power":45,'
      '"energy_yesterday":1.1,"energy_today":0.42,"energy_month":7.3}';

  /// The page of [device], every card built, reporting [state].
  Future<void> open(
    WidgetTester tester,
    Z2mDevice device, {
    String? state,
    Stream<List<DeviceHealth>>? health,
  }) async {
    // A tall view keeps the History card built under the others.
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: devicePageOverrides(
          prefs: prefs,
          sink: RecordingSink(),
          devices: [device],
          states: {if (state != null) device.friendlyName: state},
          health: health,
          home: homeRow(),
        ),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DevicePage(connectionId: 'c1', ieee: device.ieeeAddress!),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// The History card's chips, in order.
  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
      (chip.label as Text).data!,
  ];

  /// The reading the History card shows.
  String shown(WidgetTester tester) =>
      tester.widget<HistorySheet>(find.byType(HistorySheet)).path;

  Finder chip(String label) =>
      find.widgetWithText(ChoiceChip, label, skipOffstage: false);

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text).first).dy;

  group('voltage', () {
    testWidgets('of a mains device is a reading', (tester) async {
      await open(tester, meteringPlug, state: plugState);
      expect(find.text(ltr('231 V')), findsOneWidget);
      expect(chip('Voltage'), findsOneWidget);
      await close(tester);
    });

    testWidgets('has no row while the device has not reported it', (
      tester,
    ) async {
      await open(tester, meteringPlug, state: plugStateNoVoltage);
      expect(find.text(ltr('45 W')), findsWidgets, reason: 'the page is up');
      expect(
        find.text('Voltage'),
        findsOneWidget,
        reason: 'the History chip only, no empty row in Readings',
      );
      expect(chip('Voltage'), findsOneWidget);
      await close(tester);
    });

    testWidgets('is the only reading whose row waits for a value', (
      tester,
    ) async {
      await open(tester, meteringPlug, state: '{"state":"ON","voltage":231}');
      expect(find.text(ltr('231 V')), findsOneWidget);
      for (final label in ['Current', 'Energy today', 'Energy month']) {
        expect(
          find.text(label),
          findsNWidgets(2),
          reason: '$label keeps its row, beside its History chip',
        );
      }
      await close(tester);
    });

    testWidgets('reported later gets its row; the chosen History reading '
        'stays', (tester) async {
      final health = StreamController<List<DeviceHealth>>();
      addTearDown(health.close);
      health.add(
        healthOf([meteringPlug], {'Heater plug': plugStateNoVoltage}),
      );
      await open(tester, meteringPlug, health: health.stream);
      await tester.tap(chip('Current'));
      await tester.pump();
      expect(shown(tester), 'current');

      health.add(healthOf([meteringPlug], {'Heater plug': plugState}));
      await tester.pump();
      await tester.pump();
      expect(find.text(ltr('231 V')), findsOneWidget);
      expect(shown(tester), 'current');
      await close(tester);
    });

    testWidgets("of a battery stays out: millivolts beside a battery", (
      tester,
    ) async {
      await open(
        tester,
        climateSensor,
        state:
            '{"humidity":40,"temperature":21.5,"battery":90,"voltage":3005}',
      );
      expect(find.text(ltr('21.5°C')), findsWidgets, reason: 'the page is up');
      expect(find.text('Voltage'), findsNothing);
      await close(tester);
    });

    testWidgets('in millivolts stays out, whatever powers the device', (
      tester,
    ) async {
      const device = Z2mDevice(
        friendlyName: 'Old plug',
        type: 'Router',
        ieeeAddress: '0x92',
        powerSource: 'Mains (single phase)',
        rawExposes: [
          {'type': 'numeric', 'name': 'power', 'property': 'power', 'access': 1, 'unit': 'W'},
          {'type': 'numeric', 'name': 'voltage', 'property': 'voltage', 'access': 1, 'unit': 'mV'},
        ],
      );
      await open(tester, device, state: '{"power":12,"voltage":3300}');
      expect(find.text(ltr('12 W')), findsWidgets, reason: 'the page is up');
      expect(find.text('Voltage'), findsNothing);
      await close(tester);
    });

    testWidgets('of a battery stays out: volts, with a battery reading', (
      tester,
    ) async {
      const device = Z2mDevice(
        friendlyName: 'Valve',
        type: 'EndDevice',
        ieeeAddress: '0x90',
        rawExposes: [
          {'type': 'numeric', 'name': 'temperature', 'property': 'temperature', 'access': 1, 'unit': '°C'},
          {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%'},
          {'type': 'numeric', 'name': 'voltage', 'property': 'voltage', 'access': 1, 'unit': 'V'},
        ],
      );
      await open(
        tester,
        device,
        state: '{"temperature":20,"battery":80,"voltage":2.9}',
      );
      expect(find.text(ltr('20°C')), findsWidgets, reason: 'the page is up');
      expect(find.text('Voltage'), findsNothing);
      await close(tester);
    });

    testWidgets('of a battery stays out: volts, on battery power', (
      tester,
    ) async {
      const device = Z2mDevice(
        friendlyName: 'Probe',
        type: 'EndDevice',
        ieeeAddress: '0x91',
        powerSource: 'Battery',
        rawExposes: [
          {'type': 'numeric', 'name': 'temperature', 'property': 'temperature', 'access': 1, 'unit': '°C'},
          {'type': 'numeric', 'name': 'voltage', 'property': 'voltage', 'access': 1, 'unit': 'V'},
        ],
      );
      await open(tester, device, state: '{"temperature":20,"voltage":2.9}');
      expect(find.text(ltr('20°C')), findsWidgets, reason: 'the page is up');
      expect(find.text('Voltage'), findsNothing);
      await close(tester);
    });
  });

  group('the History card', () {
    testWidgets("opens on a plug's power, the reading its tile records", (
      tester,
    ) async {
      await open(tester, meteringPlug, state: plugState);
      final recorded = historyShownOnDeviceTile(
        classifyExposes(meteringPlug.rawExposes),
      ).first.property;
      expect(recorded, 'power');
      expect(shown(tester), recorded);
      expect(chips(tester), [
        'Power',
        'Energy',
        'Voltage',
        'Current',
        'Energy yesterday',
        'Energy today',
        'Energy month',
      ]);
      await close(tester);
    });

    testWidgets("opens on a climate sensor's temperature", (tester) async {
      await open(
        tester,
        climateSensor,
        state:
            '{"humidity":40,"temperature":21.5,"battery":90,"voltage":3005}',
      );
      final recorded = historyShownOnDeviceTile(
        classifyExposes(climateSensor.rawExposes),
      ).first.property;
      expect(recorded, 'temperature');
      expect(shown(tester), recorded);
      expect(chips(tester), ['Temperature', 'Humidity']);
      await close(tester);
    });
  });

  group('the Readings card keeps the order the device lists', () {
    testWidgets('a plug', (tester) async {
      await open(tester, meteringPlug, state: plugState);
      final rows = [
        for (final value in ['12.5 kWh', '0.2 A', '45 W', '1.1 kWh'])
          top(tester, ltr(value)),
      ];
      expect(rows, [...rows]..sort());
      await close(tester);
    });

    testWidgets("a motion sensor's motion above its light level", (
      tester,
    ) async {
      await open(
        tester,
        motionSensor,
        state: '{"occupancy":true,"illuminance":12,"battery":70}',
      );
      expect(
        top(tester, 'Occupancy'),
        lessThan(top(tester, 'Illuminance')),
      );
      await close(tester);
    });
  });
}
