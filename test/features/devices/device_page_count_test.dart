import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics_tracker.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/features/devices/screens/device_page.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/home/list_detail.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'device_page_fixtures.dart';

/// Opening a device page is counted by the page itself, with the kind of
/// device (docs/design/device-page-by-kind.md, step 1): a pushed page and
/// the tablet's pane change no address the router's listener could see.
void main() {
  late SharedPreferences prefs;
  late RecordingSink sink;

  setUp(() async {
    prefs = await consentingPrefs({'onboarding_complete': true});
    sink = RecordingSink();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// The page for [ieee] of a Home with [devices], on its own.
  Widget page(
    String ieee, {
    required List<Z2mDevice> devices,
    Connection? home,
    HomeGates? gates,
  }) => ProviderScope(
    overrides: devicePageOverrides(
      prefs: prefs,
      sink: sink,
      devices: devices,
      home: home,
      gates: gates,
    ),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DevicePage(connectionId: 'c1', ieee: ieee),
    ),
  );

  const plug = {'feature': 'device_page', 'tile': 'switch_plug'};
  const climate = {'feature': 'device_page', 'tile': 'climate'};
  const generic = {'feature': 'device_page', 'tile': 'generic'};

  testWidgets('phone: a device page pushed through the real router is '
      'counted once, with its kind', (tester) async {
    final c = ProviderContainer(
      overrides: [
        ...devicePageOverrides(
          prefs: prefs,
          sink: sink,
          devices: [meteringPlug],
          home: homeRow(),
        ),
        // No broker in this test.
        mqttManagerProvider.overrideWith((ref, _) => Completer<Never>().future),
      ],
    );
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: AnalyticsTracker(
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      ),
    );
    await tester.pump();

    router.go(Routes.homeDevices('c1'));
    await settle(tester);
    expect(
      sink.sent.any((e) => e.$2['feature'] == 'devices_tab'),
      isTrue,
      reason: "the router's listener is running",
    );
    expect(sink.devicePages, isEmpty, reason: 'the list is not a page');

    router.go(Routes.homeNetworkMap('c1'));
    await settle(tester);
    expect(
      sink.devicePages,
      isEmpty,
      reason: 'the network map sits below /devices and is not a device page',
    );
    router.go(Routes.homeDevices('c1'));
    await settle(tester);

    // As a Devices row, a tile's sheet and the network map open it.
    unawaited(router.push(Routes.homeDevice('c1', '0x60')));
    await settle(tester);
    expect(find.byType(DevicePage), findsOneWidget);
    expect(sink.devicePages, [plug]);

    await close(tester);
  });

  testWidgets('tablet: a device selected beside the list is counted, once '
      'per kind of device', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: devicePageOverrides(
          prefs: prefs,
          sink: sink,
          devices: [meteringPlug, secondPlug, climateSensor],
          home: homeRow(),
        ),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DevicesDestination(connectionId: 'c1')),
        ),
      ),
    );
    await settle(tester);
    expect(find.byType(DevicePage), findsNothing, reason: 'nothing selected');
    expect(sink.devicePages, isEmpty);

    await tester.tap(find.text('Heater plug'));
    await settle(tester);
    expect(find.byType(DevicePage), findsOneWidget);
    expect(sink.devicePages, [plug]);

    await tester.tap(find.text('Lamp plug'));
    await settle(tester);
    expect(sink.devicePages, [plug], reason: 'a second plug, same session');

    await tester.tap(find.text('Bedroom climate'));
    await settle(tester);
    expect(sink.devicePages, [plug, climate]);

    await close(tester);
  });

  testWidgets('the same page shown for another device counts that one', (
    tester,
  ) async {
    var ieee = '0x60';
    late StateSetter change;
    await tester.pumpWidget(
      ProviderScope(
        overrides: devicePageOverrides(
          prefs: prefs,
          sink: sink,
          devices: [meteringPlug, climateSensor],
          home: homeRow(),
        ),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              return DevicePage(connectionId: 'c1', ieee: ieee);
            },
          ),
        ),
      ),
    );
    await settle(tester);
    expect(sink.devicePages, [plug]);

    change(() => ieee = '0x70');
    await settle(tester);
    expect(sink.devicePages, [plug, climate]);

    await close(tester);
  });

  testWidgets('the same page shown for another Home counts for that Home', (
    tester,
  ) async {
    var home = 'demo';
    late StateSetter change;
    await tester.pumpWidget(
      ProviderScope(
        overrides: devicePageOverrides(
          prefs: prefs,
          sink: sink,
          devices: [meteringPlug],
          homeOf: (id) => homeRow(demo: id == 'demo'),
        ),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              return DevicePage(connectionId: home, ieee: '0x60');
            },
          ),
        ),
      ),
    );
    await settle(tester);
    expect(sink.devicePages, isEmpty, reason: 'the Demo home is not counted');

    change(() => home = 'c1');
    await settle(tester);
    expect(sink.devicePages, [plug]);

    await close(tester);
  });

  testWidgets('a page counts once, with the kind it first drew', (
    tester,
  ) async {
    // A device still being interviewed lists nothing it can do yet.
    final joining = Z2mDevice(
      friendlyName: '0x60',
      type: 'Router',
      ieeeAddress: '0x60',
      powerSource: 'Mains (single phase)',
    );
    final devices = StreamController<List<Z2mDevice>>();
    addTearDown(devices.close);
    devices.add([joining]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: devicePageOverrides(
          prefs: prefs,
          sink: sink,
          devices: [joining],
          devicesLater: devices.stream,
          home: homeRow(),
        ),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DevicePage(connectionId: 'c1', ieee: '0x60'),
        ),
      ),
    );
    await settle(tester);
    expect(sink.devicePages, [generic]);

    devices.add([meteringPlug]);
    await settle(tester);
    expect(find.text('Heater plug'), findsOneWidget, reason: 'the page has it');
    expect(sink.devicePages, [generic], reason: 'one page, one count');

    await close(tester);
  });

  group('counts nothing', () {
    testWidgets("for the Demo home's devices", (tester) async {
      await tester.pumpWidget(
        page('0x60', devices: [meteringPlug], home: homeRow(demo: true)),
      );
      await settle(tester);
      expect(find.text('Heater plug'), findsOneWidget);
      expect(sink.devicePages, isEmpty);
      await close(tester);
    });

    testWidgets('for a relay that is a gate (its page is the gate page)', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          '0x04',
          devices: [plainRelay],
          home: homeRow(),
          gates: relayIsAGate(),
        ),
      );
      await settle(tester);
      expect(find.text('Gate relay'), findsOneWidget);
      expect(sink.devicePages, isEmpty);
      await close(tester);

      // The same relay, not a gate: a switch or plug.
      await tester.pumpWidget(
        page('0x04', devices: [plainRelay], home: homeRow()),
      );
      await settle(tester);
      expect(sink.devicePages, [plug]);
      await close(tester);
    });

    testWidgets('while the Home is not known', (tester) async {
      await tester.pumpWidget(page('0x60', devices: [meteringPlug]));
      await settle(tester);
      expect(find.text('Heater plug'), findsOneWidget);
      expect(sink.devicePages, isEmpty);
      await close(tester);
    });

    testWidgets('for a device no longer in Zigbee2MQTT', (tester) async {
      await tester.pumpWidget(
        page('0xgone', devices: [meteringPlug], home: homeRow()),
      );
      await settle(tester);
      expect(sink.devicePages, isEmpty);
      await close(tester);
    });
  });
}
