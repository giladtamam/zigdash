import 'package:drift/native.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/daos/dashboard_dao.dart';
import 'package:zigdash/data/database/daos/panel_dao.dart';
import 'package:zigdash/data/database/daos/section_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/data/repositories/section_repo.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/devices_providers.dart'
    show renameAnswerWait;
import 'package:zigdash/features/devices/screens/pairing_sheet.dart';
import 'package:zigdash/features/devices/widgets/pair_add_to_dashboard.dart';
import 'package:zigdash/features/devices/widgets/pairing_look.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_pairing.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/kiosk/kiosk.dart';
import 'package:zigdash/features/onboarding/demo_service.dart' show demoHost;
import 'package:zigdash/features/panels/models/panel_config.dart';
import 'package:zigdash/features/panels/providers/panel_value_provider.dart';
import 'package:zigdash/features/panels/widgets/device_sheet.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../gates/fake_hub.dart';
import '../../stored_home.dart';

const _relay = '0x00124b0012345678';
const _relay2 = '0x00124b0087654321';
const _door = '0x00124b00dddddddd';
const _event = 'zigbee2mqtt/bridge/event';
const _permitJoin = 'zigbee2mqtt/bridge/request/permit_join';
const _rename = 'zigbee2mqtt/bridge/request/device/rename';

const _relayExposes = [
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
      },
    ],
  },
];
const _doorExposes = [
  {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1},
];

Map<String, Object?> _interview(
  String ieee, {
  String status = 'successful',
  List<Object?> exposes = _relayExposes,
}) => {
  'type': 'device_interview',
  'data': {
    'friendly_name': ieee,
    'ieee_address': ieee,
    'status': status,
    if (status == 'successful')
      'definition': {
        'model': 'ZBMINI-L2',
        'vendor': 'SONOFF',
        'description': 'Zigbee smart switch',
        'exposes': exposes,
      },
  },
};

Map<String, Object?> _joined(String ieee, {String? name}) => {
  'type': 'device_joined',
  'data': {'friendly_name': name ?? ieee, 'ieee_address': ieee},
};

Z2mDevice _listed(String name, String ieee, {List<Object?>? exposes}) =>
    Z2mDevice(
      friendlyName: name,
      type: 'Router',
      vendor: 'SONOFF',
      model: 'ZBMINI-L2',
      ieeeAddress: ieee,
      rawExposes: exposes ?? _relayExposes,
      interviewState: 'SUCCESSFUL',
    );

class _KioskOn extends KioskController {
  @override
  KioskState build() => const KioskState(connectionId: 'c1', dashboardId: 'd1');
}

typedef _Opened = ({String ieee, String? expectName, bool sheetGone});

class _Sheet {
  _Sheet(this.hub, this.db, this.devices);
  final FakeHub hub;
  final AppDatabase db;
  final opened = <_Opened>[];

  /// The Home's device list as Zigbee2MQTT republishes it.
  List<Z2mDevice> devices;
  final _lists = StreamController<List<Z2mDevice>>.broadcast();
  void list(List<Z2mDevice> now) => _lists.add(devices = now);

  /// Where in [FakeHub.published] the first [topic] message is.
  int first(String topic, {bool? value}) => hub.published.indexWhere(
    (m) => m.$1 == topic && (value == null || m.$2['value'] == value),
  );

  int permits(bool enable) => [
    for (final (t, b) in hub.published)
      if (t == _permitJoin && b['value'] == enable) b,
  ].length;

  List<String> renames() => [
    for (final (t, b) in hub.published)
      if (t == _rename) '${b['from']}>${b['to']}',
  ];
}

late SharedPreferences _prefs;

String _renamed(String to) => 'ok';

Future<_Sheet> _open(
  WidgetTester tester, {
  List<Z2mDevice> devices = const [],
  HomeGates? gates,
  ConnectionTransport transport = ConnectionTransport.mqtt,
  bool kiosk = false,
  MqttEndpoint endpoint = MqttEndpoint.local,
  bool dashboard = true,
  String Function(String to) renameAnswer = _renamed,
  Completer<FakeHub>? slowBroker,
  PairReadyAction? readyAction,
  void Function(FakeHub hub)? before,
  String host = 'h',
}) async {
  final hub = FakeHub()..endpoint = endpoint;
  hub.onPublish = (topic, body) {
    if (topic != _rename) return;
    final status = renameAnswer(body['to'] as String);
    hub.send('zigbee2mqtt/bridge/response/device/rename', {
      'status': status,
      'data': status == 'ok' ? {'from': body['from'], 'to': body['to']} : {},
      if (status != 'ok') 'error': 'friendly_name is in use',
    });
  };
  final db = AppDatabase.test(NativeDatabase.memory());
  final now = DateTime(2026, 11, 30);
  await db
      .into(db.connections)
      .insert(
        ConnectionsCompanion.insert(
          id: 'c1',
          name: 'Home',
          host: host,
          port: 1883,
          protocol: MqttProtocol.tcp,
          createdAt: now,
          updatedAt: now,
        ),
      );
  if (dashboard) {
    final repo = DashboardRepo(DashboardDao(db));
    final id = await repo.create(
      connectionId: 'c1',
      name: 'Home',
      topicPrefix: 'zigbee2mqtt',
      colorSeed: 0,
      iconCodepoint: 0,
    );
    await SectionRepo(
      SectionDao(db),
    ).create(dashboardId: id, name: 'Switches and covers');
  }
  final s = _Sheet(hub, db, devices);
  Future<GateSetupResult?> opener({
    required ProviderContainer container,
    required NavigatorState navigator,
    required ScaffoldMessengerState messenger,
    required String notSent,
    required String connectionId,
    required String ieee,
    String? endpoint,
    String? expectName,
    Gate? existing,
    GateSetupStart start = GateSetupStart.input,
    bool openUnconfirmed = false,
  }) async {
    s.opened.add((
      ieee: ieee,
      expectName: expectName,
      // The sheet's route is gone before setup opens.
      sheetGone: !navigator.canPop(),
    ));
    return null;
  }

  final home = Connection(
    transport: transport,
    id: 'c1',
    name: 'Home',
    host: host,
    port: 1883,
    protocol: MqttProtocol.tcp,
    keepAliveSeconds: 60,
    autoConnect: true,
    createdAt: now,
    updatedAt: now,
  );
  before?.call(hub);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(_prefs),
        if (kiosk) kioskProvider.overrideWith(_KioskOn.new),
        mqttManagerProvider.overrideWith(
          (ref, _) => slowBroker?.future ?? Future.value(hub),
        ),
        connectionsStreamProvider.overrideWith((ref) => Stream.value([home])),
        bridgeDevicesStreamProvider.overrideWith(
          (ref, _) => Stream.multi((c) {
            c.add(s.devices);
            final sub = s._lists.stream.listen(c.add);
            c.onCancel = sub.cancel;
          }),
        ),
        homeGatesProvider.overrideWith(
          (ref, _) => Stream.value(HomeGatesView(gates ?? HomeGates(), {})),
        ),
        homeGateGuardProvider.overrideWith(
          (ref, _) async => HomeGateGuard.fixed(gates ?? HomeGates()),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                // Scrolls, as on the pairing screen: the radar and four
                // cards are taller than the test's window.
                builder: (_) => SingleChildScrollView(
                  child: PairingSheet(
                    connectionId: 'c1',
                    base: 'zigbee2mqtt',
                    openSetup: opener,
                    readyAction: readyAction,
                  ),
                ),
              ),
              child: const Text('pair'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('pair'));
  await _settle(tester);
  return s;
}

Future<void> _send(WidgetTester tester, FakeHub hub, Object event) async {
  hub.send(_event, event);
  await _settle(tester);
}

/// The Gate chip's card for a relay to set up.
final _gateCard = find.descendant(
  of: find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('gate-pair-'),
  ),
  matching: find.byType(PairCard),
);

Future<void> _gateChip(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(ChoiceChip, 'Gate'));
  await _settle(tester);
}

/// The sheet spins while it waits: pumpAndSettle never ends.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Leaves the sheet and the app, and lets the hub and the database go.
Future<void> _close(WidgetTester tester, _Sheet s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  await s.db.close();
  await s._lists.close();
  s.hub.dispose();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('which devices are ready', () {
    testWidgets('a successful interview; a bare announce is ignored', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(s.permits(true), 1);
      await _send(tester, s.hub, {
        'type': 'device_announce',
        'data': {'friendly_name': 'Lamp', 'ieee_address': '0x0a'},
      });
      expect(find.byType(PairCard), findsNothing);
      // No countdown: Zigbee2MQTT's time still ends it.
      expect(find.text('Searching…'), findsOneWidget);

      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      // Never the raw address while it joins.
      expect(find.textContaining('0x'), findsNothing);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('an event from before the screen opened is no join', (
      tester,
    ) async {
      final s = await _open(
        tester,
        before: (hub) {
          // A dashboard's `zigbee2mqtt/#` watcher kept the session's last
          // event: the manager replays it to the screen's subscription.
          hub.subscribe(_event).listen((_) {});
          hub.send(
            _event,
            _interview(_relay),
            at: DateTime.now().subtract(const Duration(minutes: 3)),
          );
        },
      );
      await _gateChip(tester);
      expect(find.byType(PairCard), findsNothing);
      expect(find.text('Set up'), findsNothing);
      // What joins while it is open still comes.
      await _send(tester, s.hub, _interview(_relay2));
      expect(_gateCard, findsOneWidget);
      expect(find.text('Set up'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('opened before the connection is up: Connecting…, then '
        'pairing opens once it is', (tester) async {
      final s = await _open(tester, before: (hub) => hub.drop());
      expect(s.permits(true), 0);
      expect(find.text('Connecting…'), findsOneWidget);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(true), 1);
      expect(find.text('Connecting…'), findsNothing);
      await _close(tester, s);
    });

    testWidgets('the broker away: waits for the manager\'s own reconnects, '
        'says it can\'t reach it, opens when it is back', (tester) async {
      final s = await _open(tester, before: (hub) => hub.drop());
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      // Never asked as a tap while down: that skips the reconnect backoff.
      expect(s.hub.tapKicks, 0);
      expect(s.permits(true), 0);
      expect(find.text("Can't reach your broker"), findsOneWidget);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(true), 1);
      expect(find.text("Can't reach your broker"), findsNothing);
      expect(find.textContaining('Searching'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('the demo, which never connects, counts down as before', (
      tester,
    ) async {
      final s = await _open(
        tester,
        host: demoHost,
        before: (hub) => hub.drop(),
      );
      // Known for the demo once the homes have loaded (a second at most).
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(find.text('Connecting…'), findsNothing);
      expect(find.textContaining('Searching'), findsOneWidget);
      await _close(tester, s);
      // Leaving asks for a connection to stop pairing: none comes.
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a known relay joining again is ready with no interview', (
      tester,
    ) async {
      final s = await _open(
        tester,
        devices: [
          _listed('Front gate', _relay),
          // In the list, still being interviewed: not ready.
          Z2mDevice(
            friendlyName: _relay2,
            type: 'Router',
            ieeeAddress: _relay2,
            interviewState: 'IN_PROGRESS',
          ),
        ],
      );
      await _send(tester, s.hub, _joined(_relay, name: 'Front gate'));
      expect(find.text('Ready: Front gate'), findsOneWidget);
      await _send(tester, s.hub, _joined(_relay2));
      expect(find.text('Joining…'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a reset relay back in the list after its join is ready', (
      tester,
    ) async {
      // It left: Zigbee2MQTT dropped it from the list; the join comes first.
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      s.list([_listed('Front gate', _relay)]);
      await _settle(tester);
      expect(find.text('Ready: Front gate'), findsOneWidget);
      // Known, so Set up keeps its name.
      await _gateChip(tester);
      await tester.tap(find.text('Set up'));
      await _settle(tester);
      expect(s.renames(), isEmpty);
      expect(s.opened.single.expectName, 'Front gate');
      await _close(tester, s);
    });

    testWidgets('a rename is followed: one row, by its new name', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      // Renamed in Zigbee2MQTT: the list has it under its new name.
      s.list([_listed('Hall light', _relay)]);
      await _settle(tester);
      expect(find.text('Ready: Hall light'), findsOneWidget);
      // Its events now carry the new name, and the IEEE in any case.
      await _send(
        tester,
        s.hub,
        _joined(_relay.toUpperCase(), name: 'Hall light'),
      );
      expect(find.byType(PairCard), findsOneWidget);
      expect(find.text('Ready: Hall light'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a device that leaves goes; joining again starts over', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _send(tester, s.hub, {
        'type': 'device_leave',
        'data': {'friendly_name': _relay, 'ieee_address': _relay},
      });
      expect(find.byType(PairCard), findsNothing);
      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      // Being interviewed: the list's entry doesn't make it ready.
      await _send(tester, s.hub, {
        'type': 'device_interview',
        'data': {
          'friendly_name': _relay,
          'ieee_address': _relay,
          'status': 'started',
        },
      });
      s.list([_listed(_relay, _relay)]);
      await _settle(tester);
      expect(find.text('Joining…'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('nothing joined when the time runs out: Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(find.text('Nothing joined'), findsNothing);
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsOneWidget);
      expect(find.text('Searching…'), findsNothing);
      expect(find.text('Stop'), findsNothing);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Nothing joined'), findsNothing);
      expect(find.text('Searching…'), findsOneWidget);
      // The new time runs out again on Zigbee2MQTT's 254 s.
      await tester.pump(const Duration(seconds: 240));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsNothing);
      await tester.pump(const Duration(seconds: 14));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('time ran out after a device joined: Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Try again'), findsNothing);
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Nothing joined'), findsNothing);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('a failed interview: Pairing failed, Try again', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      expect(find.text('Pairing failed'), findsOneWidget);
      expect(s.permits(true), 1);
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      expect(find.text('Pairing failed'), findsNothing);
      await _close(tester, s);
    });

    testWidgets('failed, then the time ran out: one Try again, on the card', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _joined(_relay));
      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      await tester.pump(const Duration(seconds: 254));
      await _settle(tester);
      expect(find.text('Try again'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PairCard),
          matching: find.text('Try again'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(s.permits(true), 2, reason: 'pairing opens again');
      await _close(tester, s);
    });
  });

  group('the Gate chip', () {
    testWidgets('a relay as a gate: Joining…, Pairing failed + Try again, '
        'then a card like the others with Set up under its name', (
      tester,
    ) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _joined(_relay));
      expect(find.text('Joining…'), findsOneWidget);
      expect(find.byType(PairCard), findsOneWidget);
      expect(find.text('Set up'), findsNothing);

      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      expect(find.text('Pairing failed'), findsOneWidget);
      final again = find.widgetWithText(OutlinedButton, 'Try again');
      expect(again, findsOneWidget);
      expect(tester.widget<OutlinedButton>(again).onPressed, isNotNull);
      await tester.tap(again);
      await _settle(tester);
      expect(s.permits(true), 2);
      expect(find.text('Pairing failed'), findsNothing);

      await _send(tester, s.hub, _interview(_relay));
      final card = _gateCard;
      expect(card, findsOneWidget);
      final pairCard = tester.widget<PairCard>(card);
      // The name it will get, no model line.
      expect(pairCard.title, 'Gate');
      expect(pairCard.subtitle, isNull);
      // Set up under the name, never in the trailing slot.
      expect(pairCard.trailing, isNull);
      final setUp = find.descendant(
        of: card,
        matching: find.widgetWithText(FilledButton, 'Set up'),
      );
      expect(setUp, findsOneWidget);
      expect(
        tester.getTopLeft(setUp).dy,
        greaterThan(
          tester
              .getBottomLeft(
                find.descendant(of: card, matching: find.text('Gate')),
              )
              .dy,
        ),
      );
      expect(
        find.descendant(of: card, matching: find.byIcon(Icons.fence)),
        findsOneWidget,
      );
      expect(s.opened, isEmpty, reason: 'never taken without a tap');
      expect(s.renames(), isEmpty);
      await _close(tester, s);
    });

    testWidgets('while Set up works: Set up and a failed card\'s Try again '
        'wait', (tester) async {
      final s = await _open(tester);
      // The rename is never answered: Set up stays busy for a while.
      s.hub.onPublish = (_, _) {};
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay2, status: 'failed'));
      await _send(tester, s.hub, _interview(_relay));
      await _send(tester, s.hub, _interview(_door));
      await tester.tap(find.text('Set up').first);
      await tester.pump();
      // At once: the button says so, and nothing can be tapped again.
      final working = find.widgetWithText(FilledButton, 'Setting up…');
      expect(working, findsOneWidget);
      expect(
        find.descendant(
          of: working,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(working).onPressed, isNull);
      // The other relay's card waits.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Set up'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Try again'),
            )
            .onPressed,
        isNull,
      );
      // Still searching meanwhile.
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Searching…'), findsOneWidget);
      // Busy until the rename's answer times out and the device list had
      // its time to show the name.
      await tester.pump(renameAnswerWait + lateRenameWait);
      await _settle(tester);
      expect(s.opened.single.ieee, _relay);
      await _close(tester, s);
    });

    testWidgets('a relay: its card; a gate; a sensor; two relays', (
      tester,
    ) async {
      final s = await _open(
        tester,
        devices: [_listed('Old gate', _door, exposes: _relayExposes)],
        gates: HomeGates({
          _door: GateEntry.parse(
            _door,
            '{"v":1,"rev":1,"name":"Old gate","input":"step"}',
          )!,
        }),
      );
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Set up'), findsOneWidget);
      expect(find.text('Gate'), findsWidgets);
      expect(find.text('Zigbee smart switch 5678'), findsNothing);
      expect(find.text('SONOFF ZBMINI-L2'), findsNothing);

      await _send(tester, s.hub, _joined(_door, name: 'Old gate'));
      expect(find.text('Already a gate'), findsOneWidget);

      await _send(tester, s.hub, _interview('0x0b', exposes: _doorExposes));
      expect(find.text('Not a gate switch'), findsOneWidget);

      await _send(tester, s.hub, _interview(_relay2));
      expect(find.text('Set up'), findsNWidgets(2));
      // Each the name it will get, in order.
      expect(
        [for (final c in tester.widgetList<PairCard>(_gateCard)) c.title],
        ['Gate', 'Gate 2'],
      );
      expect(s.opened, isEmpty, reason: 'never taken without a tap');
      await _close(tester, s);
    });

    testWidgets('Set up on the second card names it as its card did (Gate '
        '2), not by the order it was set up in', (tester) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await _send(tester, s.hub, _interview(_relay2));
      expect(
        [for (final c in tester.widgetList<PairCard>(_gateCard)) c.title],
        ['Gate', 'Gate 2'],
      );
      await tester.tap(find.text('Set up').last);
      await _settle(tester);
      expect(s.renames(), ['$_relay2>Gate 2']);
      await _close(tester, s);
    });

    testWidgets('the chosen chip is filled in the text colour', (tester) async {
      final s = await _open(tester);
      final scheme = Theme.of(
        tester.element(find.byType(PairingSheet)),
      ).colorScheme;
      ChoiceChip chip(String label) =>
          tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));
      void chosen(String on, String off) {
        expect(chip(on).selected, isTrue);
        expect(chip(on).selectedColor, scheme.onSurface);
        expect(chip(on).labelStyle?.color, scheme.surface);
        expect(chip(on).checkmarkColor, scheme.surface);
        expect(chip(off).selected, isFalse);
        expect(chip(off).labelStyle?.color, scheme.onSurfaceVariant);
      }

      chosen('Device', 'Gate');
      await _gateChip(tester);
      chosen('Gate', 'Device');
      await _close(tester, s);
    });

    testWidgets('switching chips sorts again without a new permit_join', (
      tester,
    ) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview('0x0b', exposes: _doorExposes));
      await _send(tester, s.hub, _interview(_relay));
      final tiles = find.byType(PairCard);
      expect(tiles, findsNWidgets(2));
      expect(find.text('Set up'), findsNothing);

      await _gateChip(tester);
      expect(find.text('Set up'), findsOneWidget);
      // The relay's card comes first.
      expect(
        tester.getTopLeft(_gateCard).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('paired-0x0b'))).dy,
        ),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Device'));
      await _settle(tester);
      expect(_gateCard, findsNothing);
      expect(find.text('Set up'), findsNothing);
      expect(s.permits(true), 1);
      await _close(tester, s);
    });

    testWidgets('away at the broker\'s own remote address: at home only, '
        'nothing offered; devices still pair', (tester) async {
      final s = await _open(tester, endpoint: MqttEndpoint.remote);
      expect(s.permits(true), 1);
      await _gateChip(tester);
      expect(find.text('At home only'), findsOneWidget);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Set up'), findsNothing);
      expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Device'));
      await _settle(tester);
      expect(find.widgetWithText(OutlinedButton, 'Gate'), findsNothing);
      await _close(tester, s);
    });

    testWidgets('through the relay: no pairing (the Engine passes on no '
        'Zigbee2MQTT command), At home only; it opens once home', (
      tester,
    ) async {
      final s = await _open(tester, endpoint: MqttEndpoint.relay);
      expect(s.permits(true), 0);
      expect(find.text('At home only'), findsOneWidget);
      expect(find.textContaining('Searching'), findsNothing);
      await _gateChip(tester);
      expect(find.text('At home only'), findsOneWidget, reason: 'said once');
      s.hub.endpoint = MqttEndpoint.local;
      await _settle(tester);
      expect(s.permits(true), 1);
      expect(find.text('At home only'), findsNothing);
      expect(find.textContaining('Searching'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets("a failed card's Try again on the relay: At home only, "
        'still, no Searching…; it opens again once home', (tester) async {
      final s = await _open(tester);
      expect(s.permits(true), 1);
      await _send(tester, s.hub, _interview(_relay, status: 'failed'));
      s.hub.endpoint = MqttEndpoint.relay;
      await _settle(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Try again'));
      await _settle(tester);
      expect(s.permits(true), 1, reason: 'nothing over the relay');
      expect(find.text('At home only'), findsOneWidget);
      expect(find.text('Searching…'), findsNothing);
      expect(find.text("Press the device's button"), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      s.hub.endpoint = MqttEndpoint.local;
      await _settle(tester);
      expect(s.permits(true), 2);
      expect(find.text('At home only'), findsNothing);
      expect(find.text('Searching…'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets("every wait starts quiet: an earlier wait's Can't reach is "
        'not the next one\'s', (tester) async {
      final s = await _open(
        tester,
        endpoint: MqttEndpoint.relay,
        before: (hub) => hub.drop(),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      // Back, through the relay: no pairing, At home only.
      s.hub.reconnect();
      await _settle(tester);
      expect(find.text('At home only'), findsOneWidget);
      // Home, the broker not there yet: a new wait, Connecting…
      s.hub.drop();
      s.hub.endpoint = MqttEndpoint.local;
      await _settle(tester);
      expect(find.text('Connecting…'), findsOneWidget);
      expect(find.text("Can't reach your broker"), findsNothing);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text("Can't reach your broker"), findsOneWidget);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(true), 1);
      await _close(tester, s);
    });

    testWidgets('moved to the relay while open: leaving sends no stop that '
        'would vanish', (tester) async {
      final s = await _open(tester);
      expect(s.permits(true), 1);
      s.hub.endpoint = MqttEndpoint.relay;
      await _settle(tester);
      await tester.tapAt(const Offset(20, 20));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 0);
      await _close(tester, s);
    });

    testWidgets('a reconnect blip at home keeps the card, says nothing', (
      tester,
    ) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      expect(find.text('Set up'), findsOneWidget);
      s.hub.endpoint = null;
      await _send(tester, s.hub, _interview('0x0b', exposes: _doorExposes));
      expect(find.text('At home only'), findsNothing);
      expect(find.text('Set up'), findsOneWidget);
      // Down for longer: nothing offered until it's back.
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(find.text('Set up'), findsNothing);
      expect(find.text('At home only'), findsNothing);
      s.hub.endpoint = MqttEndpoint.local;
      await _settle(tester);
      expect(find.text('Set up'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('no Gate chip through the Zigbee2MQTT page, nor in a kiosk', (
      tester,
    ) async {
      for (final page in [true, false]) {
        final s = await _open(
          tester,
          transport: page
              ? ConnectionTransport.z2mPage
              : ConnectionTransport.mqtt,
          kiosk: !page,
        );
        expect(find.byType(ChoiceChip), findsNothing);
        await _send(tester, s.hub, _interview(_relay));
        expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Gate'), findsNothing);
        await _close(tester, s);
      }
    });

    testWidgets('Device mode: a ready relay has a Gate action', (tester) async {
      final s = await _open(tester);
      await _send(tester, s.hub, _interview('0x0b', exposes: _doorExposes));
      await _send(tester, s.hub, _interview(_relay));
      expect(find.widgetWithText(OutlinedButton, 'Gate'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Gate'));
      await tester.pump();
      // At once, in place of the action.
      expect(
        find.widgetWithText(OutlinedButton, 'Setting up…'),
        findsOneWidget,
      );
      await _settle(tester);
      expect(s.opened.single.ieee, _relay);
      expect(s.opened.single.expectName, 'Gate');
      await _close(tester, s);
    });
  });

  testWidgets('a ready relay in Device mode: Add to dashboard and, beside '
      'it under the name, the Gate action', (tester) async {
    var adds = 0;
    final s = await _open(
      tester,
      readyAction: (_, device) => pairAddToDashboard(
        added: false,
        onDashboard: false,
        onAdd: () => adds++,
      ),
    );
    await _send(tester, s.hub, _interview(_relay));
    expect(find.text('Ready: Zigbee smart switch 5678'), findsOneWidget);
    final card = find.byType(PairCard);
    final add = find.descendant(
      of: card,
      matching: find.text('Add to dashboard'),
    );
    final gate = find.descendant(
      of: card,
      matching: find.widgetWithText(OutlinedButton, 'Gate'),
    );
    expect(add, findsOneWidget);
    expect(gate, findsOneWidget);
    // Both in the card's lower row, never in its trailing slot.
    expect(tester.widget<PairCard>(card).trailing, isNull);
    expect(tester.getCenter(add).dy, closeTo(tester.getCenter(gate).dy, 1));
    expect(
      tester.getTopLeft(gate).dy,
      greaterThan(tester.getBottomLeft(find.text('SONOFF ZBMINI-L2')).dy),
    );
    await tester.tap(add);
    await _settle(tester);
    expect(adds, 1);
    expect(s.opened, isEmpty);
    await tester.tap(gate);
    await _settle(tester);
    expect(s.opened.single.ieee, _relay);
    await _close(tester, s);
  });

  group('Set up', () {
    Future<void> setUp(WidgetTester tester) async {
      await tester.tap(find.text('Set up'));
      await _settle(tester);
    }

    testWidgets('a new relay: pairing stops, named Gate, a tile, setup opens', (
      tester,
    ) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await setUp(tester);
      expect(s.renames(), ['$_relay>Gate']);
      // Once: the screen's close sends no second one.
      expect(s.permits(false), 1);
      final stopped = s.first(_permitJoin, value: false);
      expect(stopped, isNot(-1));
      expect(
        stopped,
        lessThan(s.first(_rename)),
        reason: 'pairing stops before the relay is renamed',
      );
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.opened, [(ieee: _relay, expectName: 'Gate', sheetGone: true)]);

      final dashboards = await DashboardRepo(
        DashboardDao(s.db),
      ).getByConnection('c1');
      final tiles = await PanelRepo(
        PanelDao(s.db),
      ).getByDashboard(dashboards.single.id);
      final tile = tiles.single;
      expect(tile.name, 'Gate');
      expect(tile.deviceIeee, _relay);
      expect(tile.topicPrefixOverride, 'zigbee2mqtt/Gate');
      final sections = await SectionRepo(
        SectionDao(s.db),
      ).getByDashboard(dashboards.single.id);
      expect(tile.sectionId, sections.single.id);
      await _close(tester, s);
    });

    testWidgets('the connection being replaced: Set up waits for it, then '
        'pairing off once and the rename', (tester) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      // Just back in the app: the socket is replaced. A publish now is lost.
      s.hub.drop();
      await tester.tap(find.text('Set up'));
      await tester.pump(const Duration(seconds: 1));
      expect(s.permits(false), 0);
      expect(s.renames(), isEmpty);
      expect(s.opened, isEmpty);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(false), 1);
      expect(s.renames(), ['$_relay>Gate']);
      expect(s.first(_permitJoin, value: false), lessThan(s.first(_rename)));
      expect(s.opened, [(ieee: _relay, expectName: 'Gate', sheetGone: true)]);
      await _close(tester, s);
      expect(s.permits(false), 1);
    });

    testWidgets('no connection: nothing sent, the screen stays, Set up again', (
      tester,
    ) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      s.hub.drop();
      await tester.tap(find.text('Set up'));
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(s.permits(false), 0);
      expect(s.renames(), isEmpty);
      expect(s.opened, isEmpty);
      expect(find.text('Change not sent, try again'), findsOneWidget);
      expect(find.byType(PairingSheet), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Set up'))
            .onPressed,
        isNotNull,
      );
      // Back: this time it goes, once.
      s.hub.reconnect();
      await setUp(tester);
      expect(s.permits(false), 1);
      expect(s.renames(), ['$_relay>Gate']);
      expect(s.opened.single.ieee, _relay);
      await _close(tester, s);
    });

    testWidgets('Gate and gate 2 are taken: Gate 3, avoiding every name', (
      tester,
    ) async {
      final s = await _open(
        tester,
        devices: [
          _listed('Gate', '0x01', exposes: _doorExposes),
          _listed('gate 2', '0x02', exposes: _doorExposes),
        ],
      );
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await setUp(tester);
      expect(s.renames(), ['$_relay>Gate 3']);
      expect(s.opened.single.expectName, 'Gate 3');
      await _close(tester, s);
    });

    testWidgets('a known relay keeps its name; its tile is not doubled', (
      tester,
    ) async {
      final s = await _open(tester, devices: [_listed('Front gate', _relay)]);
      final dashboard = (await DashboardRepo(
        DashboardDao(s.db),
      ).getByConnection('c1')).single;
      await PanelRepo(PanelDao(s.db)).create(
        dashboardId: dashboard.id,
        name: 'Front gate',
        type: PanelType.device,
        topic: 'set',
        subscribeTopic: '',
        topicPrefixOverride: 'zigbee2mqtt/Front gate',
        width: PanelWidth.small,
        sortOrder: 0,
        deviceIeee: _relay.toUpperCase(),
        config: DeviceTileConfig(profile: classifyExposes(_relayExposes)),
      );
      await _gateChip(tester);
      await _send(tester, s.hub, _joined(_relay, name: 'Front gate'));
      await setUp(tester);
      expect(s.renames(), isEmpty);
      expect(s.opened.single.expectName, 'Front gate');
      expect(
        await PanelRepo(PanelDao(s.db)).getByDashboard(dashboard.id),
        hasLength(1),
      );
      await _close(tester, s);
    });

    testWidgets('a refused rename keeps the old name; no dashboard, no tile', (
      tester,
    ) async {
      final s = await _open(
        tester,
        renameAnswer: (_) => 'error',
        dashboard: false,
      );
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await setUp(tester);
      expect(s.renames(), ['$_relay>Gate', '$_relay>Gate 2']);
      expect(s.opened.single.expectName, _relay);
      expect(
        await DashboardRepo(DashboardDao(s.db)).getByConnection('c1'),
        isEmpty,
        reason: 'no dashboard is made for it',
      );
      await _close(tester, s);
    });

    testWidgets('Gate refused (a group has it): Gate 2', (tester) async {
      final s = await _open(
        tester,
        renameAnswer: (to) => to == 'Gate' ? 'error' : 'ok',
      );
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await setUp(tester);
      expect(s.renames(), ['$_relay>Gate', '$_relay>Gate 2']);
      expect(s.opened.single.expectName, 'Gate 2');
      await _close(tester, s);
    });

    testWidgets('a rename with no answer: the name the list shows', (
      tester,
    ) async {
      final s = await _open(tester);
      // Renamed, but the answer was lost.
      s.hub.onPublish = (topic, body) {
        if (topic == _rename) s.list([_listed('Gate', _relay)]);
      };
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await tester.tap(find.text('Set up'));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(s.opened.single.expectName, 'Gate');
      final dashboard = (await DashboardRepo(
        DashboardDao(s.db),
      ).getByConnection('c1')).single;
      final tile = (await PanelRepo(
        PanelDao(s.db),
      ).getByDashboard(dashboard.id)).single;
      expect(tile.topicPrefixOverride, 'zigbee2mqtt/Gate');
      await _close(tester, s);
    });

    testWidgets('left mid-setup: its tile still offers the gate setup', (
      tester,
    ) async {
      final s = await _open(tester);
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await setUp(tester);
      // The setup was left at once: the relay is no gate.
      final dashboard = (await DashboardRepo(
        DashboardDao(s.db),
      ).getByConnection('c1')).single;
      final tile = (await PanelRepo(
        PanelDao(s.db),
      ).getByDashboard(dashboard.id)).single;
      final config = PanelConfig.decode(tile.type, tile.config);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storedHome(),
            sharedPreferencesProvider.overrideWithValue(_prefs),
            homeGatesProvider.overrideWith(
              (ref, _) => Stream.value(HomeGatesView(HomeGates(), {})),
            ),
            panelValueProvider.overrideWith(
              (ref, _) => Stream.value('{"state":"OFF"}'),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: DeviceSheet(
                connectionId: 'c1',
                publishTopic: 'zigbee2mqtt/Gate/set',
                subscribeTopic: 'zigbee2mqtt/Gate',
                panel: tile,
                config: config as DeviceTileConfig,
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('This relay opens a gate'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('Set up raced by Back: pairing closes once, no setup', (
      tester,
    ) async {
      final s = await _open(tester);
      // The rename is never answered: Set up is still at work.
      s.hub.onPublish = (_, _) {};
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_relay));
      await tester.tap(find.text('Set up'));
      await tester.pump(const Duration(milliseconds: 100));
      // Back (the sheet fills the window: no outside to tap).
      Navigator.of(tester.element(find.byType(PairingSheet))).pop();
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      await tester.pump(renameAnswerWait + lateRenameWait);
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 1);
      expect(s.opened, isEmpty);
      await _close(tester, s);
    });

    testWidgets('Stop while Connecting…, then the connection returns: '
        'pairing never opens, no stop', (tester) async {
      final s = await _open(tester, before: (hub) => hub.drop());
      await tester.tap(find.text('Stop'));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(true), 0);
      expect(s.permits(false), 0);
      await _close(tester, s);
    });

    testWidgets('time ran out, Try again while the connection is down: '
        'Connecting…, then one permit_join', (tester) async {
      final s = await _open(tester);
      await tester.pump(const Duration(seconds: 255));
      await _settle(tester);
      s.hub.drop();
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Connecting…'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      s.hub.reconnect();
      await _settle(tester);
      expect(s.permits(true), 2);
      expect(find.textContaining('Searching'), findsOneWidget);
      await _close(tester, s);
    });

    testWidgets('Add to dashboard waits while a Set up works', (tester) async {
      var adds = 0;
      final s = await _open(
        tester,
        readyAction: (_, device) => pairAddToDashboard(
          added: false,
          onDashboard: false,
          onAdd: () => adds++,
        ),
      );
      s.hub.onPublish = (_, _) {};
      await _gateChip(tester);
      await _send(tester, s.hub, _interview(_door, exposes: _doorExposes));
      await _send(tester, s.hub, _interview(_relay));
      await tester.tap(find.text('Set up'));
      await tester.pump();
      await tester.tap(find.text('Add to dashboard'), warnIfMissed: false);
      await tester.pump();
      expect(adds, 0);
      // Never read out as a button that works.
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel('Add to dashboard'), findsNothing);
      semantics.dispose();
      await tester.pump(renameAnswerWait + lateRenameWait);
      await _settle(tester);
      await _close(tester, s);
    });

    testWidgets('dismissed outside: pairing closes once, from dispose', (
      tester,
    ) async {
      final s = await _open(tester);
      expect(s.permits(false), 0);
      await tester.tapAt(const Offset(20, 20));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 1);
      await _close(tester, s);
    });

    testWidgets('dismissed before the broker was there: never opened', (
      tester,
    ) async {
      final broker = Completer<FakeHub>();
      final s = await _open(tester, slowBroker: broker);
      await tester.tapAt(const Offset(20, 20));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      broker.complete(s.hub);
      await _settle(tester);
      expect(s.permits(true), 0);
      await _close(tester, s);
    });

    testWidgets('leaving the sheet closes pairing', (tester) async {
      final s = await _open(tester);
      await tester.tap(find.text('Stop'));
      await _settle(tester);
      expect(find.byType(PairingSheet), findsNothing);
      expect(s.permits(false), 1);
      expect(s.opened, isEmpty);
      await _close(tester, s);
    });
  });

  test('gate names and offers', () {
    expect(nextGateName('Gate', const []), 'Gate');
    expect(nextGateName('Gate', const ['Lamp', 'GATE']), 'Gate 2');
    expect(nextGateName('Tor', const ['Tor', 'Tor 2', 'Tor 4']), 'Tor 3');
    expect(
      gatePairOffer(_listed('x', _relay), isGate: false),
      GatePairOffer.setUp,
    );
    expect(
      gatePairOffer(_listed('x', _relay), isGate: true),
      GatePairOffer.alreadyGate,
    );
    expect(
      gatePairOffer(_listed('x', _door, exposes: _doorExposes), isGate: false),
      GatePairOffer.notRelay,
    );
    expect(pairedBefore(_listed('x', _relay)), isTrue);
    expect(
      pairedBefore(
        const Z2mDevice(
          friendlyName: 'x',
          type: 'Router',
          interviewState: 'FAILED',
        ),
      ),
      isFalse,
    );
  });
}
