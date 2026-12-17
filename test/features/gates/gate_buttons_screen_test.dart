import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_buttons_screen.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'dart:convert';
import 'dart:io';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'fake_hub.dart';

const _gateIeee = '0x00124b0000000a01';
const _btn = '0x00124b0000000b01';
const _gate = Gate(ieee: _gateIeee, name: 'Gate relay');

/// Records marks; answers them with [answers] first, then [answer].
class _Port implements GateSetupPort {
  final marks = <List<String>?>[];
  final pins = <String?>[];
  final answers = <GateSetupError?>[];
  GateSetupError? answer;
  bool hasPin = false;

  @override
  bool get homeHasPin => hasPin;

  @override
  Future<GateSetupError?> mark({
    required GateInput input,
    required GateSensor? sensor,
    String? pin,
    List<String>? buttons,
  }) async {
    marks.add(buttons);
    pins.add(pin);
    return answers.isNotEmpty ? answers.removeAt(0) : answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(
  _Port port,
  FakeHub hub, {
  Gate gate = _gate,
  List<Z2mDevice>? devices,
  HomeGates? gates,
  GateBeforeMark? beforeMark,
}) => ProviderScope(
  overrides: [
    homeGatesProvider.overrideWith(
      (ref, _) => Stream.value(HomeGatesView(gates ?? HomeGates(), const {})),
    ),
    bridgeDevicesStreamProvider.overrideWith(
      (ref, _) => Stream.value(
        devices ??
            const [
              Z2mDevice(
                friendlyName: 'Gate relay',
                type: 'Router',
                ieeeAddress: _gateIeee,
                rawExposes: [],
              ),
              Z2mDevice(
                friendlyName: 'Car button',
                type: 'EndDevice',
                ieeeAddress: _btn,
                model: 'SNZB-01P',
                rawExposes: [],
              ),
              Z2mDevice(
                friendlyName: 'Other remote',
                type: 'EndDevice',
                ieeeAddress: '0x00124b0000000b09',
                model: 'WXKG01LM',
                rawExposes: [],
              ),
            ],
      ),
    ),
  ],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: GateButtonsScreen(
      port: port,
      mgr: hub,
      connectionId: 'c1',
      base: 'zigbee2mqtt',
      gate: gate,
      beforeMark: beforeMark,
    ),
  ),
);

void main() {
  testWidgets(
    'add: pick an approved button, press it once, three presses from where it is used, saved at the end',
    (tester) async {
      final port = _Port();
      final hub = FakeHub();
      await tester.pumpWidget(_app(port, hub));
      await tester.pumpAndSettle();
      expect(find.text('None'), findsOneWidget);
      await tester.tap(find.text('Add a button'));
      await tester.pumpAndSettle();
      expect(find.text('Car button'), findsOneWidget);
      expect(
        find.text('Other remote'),
        findsNothing,
        reason: 'approved models only',
      );
      await tester.tap(find.text('Car button'));
      await tester.pumpAndSettle();
      expect(find.text('Press the button once'), findsOneWidget);
      // An old, kept message isn't the press just made.
      hub.send('zigbee2mqtt/Car button', {
        'action': 'single',
      }, handedOver: true);
      await tester.pumpAndSettle();
      expect(port.marks, isEmpty);
      hub.send('zigbee2mqtt/Car button', {'action': 'single'});
      await tester.pumpAndSettle();
      expect(find.text('0 of 3'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        hub.send('zigbee2mqtt/Car button', {'action': 'single'});
        await tester.pumpAndSettle();
      }
      expect(find.text('Works from there'), findsOneWidget);
      expect(
        port.marks,
        isEmpty,
        reason: 'not a gate button yet: the test presses move no gate',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(port.marks, [
        [_btn],
      ]);
      expect(find.text('Car button'), findsOneWidget);
    },
  );

  testWidgets("another gate's button is not offered: its clicks would press "
      'that gate', (tester) async {
    const other = '0x00124b0000000a02';
    final gates = HomeGates()
      ..apply(
        GateTopics.gate(other),
        jsonEncode({
          'v': 1,
          'rev': 1,
          'ieee': other,
          'name': 'Yard gate',
          'input': 'step',
          'kind': 'relay',
          'sensor': null,
          'pressSeconds': 1,
          'buttons': [_btn],
        }),
      );
    expect(gates.gates.single.gate?.buttons, [_btn]);
    await tester.pumpWidget(_app(_Port(), FakeHub(), gates: gates));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a button'));
    await tester.pumpAndSettle();
    expect(find.text('Car button'), findsNothing);
    expect(find.text('Pair a SONOFF SNZB-01P button first.'), findsOneWidget);
  });

  testWidgets('remove sends the list without it', (tester) async {
    final port = _Port();
    await tester.pumpWidget(
      _app(
        port,
        FakeHub(),
        gate: const Gate(ieee: _gateIeee, name: 'Gate relay', buttons: [_btn]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(port.marks, [<String>[]]);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('away from home: said so, nothing changes', (tester) async {
    final port = _Port()..answer = GateSetupError.notHome;
    await tester.pumpWidget(
      _app(
        port,
        FakeHub(),
        gate: const Gate(ieee: _gateIeee, name: 'Gate relay', buttons: [_btn]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(
      find.text('Buttons are set at home, on the home Wi-Fi.'),
      findsOneWidget,
    );
    expect(find.text('Car button'), findsOneWidget);
  });

  testWidgets('no approved button paired: pair one first', (tester) async {
    await tester.pumpWidget(_app(_Port(), FakeHub(), devices: const []));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a button'));
    await tester.pumpAndSettle();
    expect(find.text('Pair a SONOFF SNZB-01P button first.'), findsOneWidget);
  });

  test(
    'a gate copy\'s buttons: ieees only; a mark without them keeps the hub\'s',
    () {
      final g = Gate.fromJson(_gateIeee, {
        'name': 'Gate',
        'buttons': [_btn, 'nope', 7],
      })!;
      expect(g.buttons, [_btn]);
      expect(
        const Gate(
          ieee: _gateIeee,
          name: 'Gate',
        ).toJson().containsKey('buttons'),
        isFalse,
      );
      expect(
        const Gate(
          ieee: _gateIeee,
          name: 'Gate',
          buttons: [],
        ).toJson()['buttons'],
        <String>[],
      );
    },
  );

  testWidgets('history: a refused button press says why', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            l10n = AppLocalizations.of(c);
            return const SizedBox();
          },
        ),
      ),
    );
    String title(String? why) => gateRowTitle(
      GateRow(
        GateRowKind.notPressed,
        DateTime(2026),
        who: 'Car button',
        how: 'button',
        why: why,
      ),
      l10n,
    );
    expect(title('busy'), 'Not pressed: pressed a moment ago');
    expect(title('too_many'), 'Not pressed: too many presses this hour');
    expect(title('blocked'), 'Not pressed');
    GateRow row(String? how) => GateRow(
      GateRowKind.notPressed,
      DateTime(2026),
      who: 'Car button',
      how: how,
      why: 'blocked',
    );
    expect(
      gateRowDetail(row('button'), l10n),
      'Car button',
      reason:
          'never "Gate may be open": a button presses whatever the sensor says',
    );
    expect(gateRowDetail(row('tap'), l10n), endsWith('Gate may be open'));
  });

  testWidgets('a press made before Add is never taken for the one in hand', (
    tester,
  ) async {
    final port = _Port();
    final hub = FakeHub();
    await tester.pumpWidget(_app(port, hub));
    await tester.pumpAndSettle();
    hub.send('zigbee2mqtt/Car button', {
      'action': 'single',
    }, at: DateTime.now().subtract(const Duration(seconds: 30)));
    await tester.tap(find.text('Add a button'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Car button'));
    await tester.pumpAndSettle();
    expect(port.marks, isEmpty);
    expect(find.text('Press the button once'), findsOneWidget);
  });

  testWidgets('a Home with a gate PIN: asked once, sent with the mark', (
    tester,
  ) async {
    final port = _Port()..hasPin = true;
    await tester.pumpWidget(
      _app(
        port,
        FakeHub(),
        gate: const Gate(ieee: _gateIeee, name: 'Gate relay', buttons: [_btn]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(port.pins, ['2468']);
    expect(port.marks, [<String>[]]);
  });

  testWidgets(
    'Later skips the range test and saves; a failed save: back to the list with the error, nothing stuck',
    (tester) async {
      final port = _Port()..answer = GateSetupError.blocked;
      final hub = FakeHub();
      await tester.pumpWidget(_app(port, hub));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a button'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car button'));
      await tester.pumpAndSettle();
      hub.send('zigbee2mqtt/Car button', {'action': 'single'});
      await tester.pumpAndSettle();
      expect(port.marks, isEmpty);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(port.marks, [
        [_btn],
      ]);
      expect(find.text('Not saved. Try again.'), findsOneWidget);
      expect(find.text('Add a button'), findsOneWidget);
    },
  );

  testWidgets(
    'the real SNZB-01P (hub/test/z2m fixtures from Zigbee2MQTT 2.13.0): offered, '
    'and only its clicks count in the range test',
    (tester) async {
      Map<String, dynamic> fixture(String name) =>
          jsonDecode(File('test/fixtures/z2m/$name').readAsStringSync())
              as Map<String, dynamic>;
      final entry = fixture('snzb01p_bridge_device.json')['device'] as Map;
      final seen = fixture('snzb01p_messages.json');
      final ieee = entry['ieee_address'] as String;
      final name = entry['friendly_name'] as String;
      final port = _Port();
      final hub = FakeHub();
      await tester.pumpWidget(
        _app(port, hub, devices: parseBridgeDevices(jsonEncode([entry]))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a button'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(find.text('Press the button once'), findsOneWidget);
      // What Zigbee2MQTT published for: click, double, long, battery, click.
      final messages = (seen['messages'] as List).cast<Map>();
      expect(seen['gestures'], [
        'single',
        'double',
        'long',
        'battery',
        'single',
      ]);
      hub.send(seen['topic'] as String, messages[0]);
      await tester.pumpAndSettle();
      expect(find.text('0 of 3'), findsOneWidget);
      for (final m in messages.sublist(1)) {
        hub.send(seen['topic'] as String, m);
        await tester.pumpAndSettle();
      }
      expect(
        find.text('1 of 3'),
        findsOneWidget,
        reason: 'double, long and a battery report are not clicks',
      );
      for (var i = 0; i < 2; i++) {
        hub.send(seen['topic'] as String, messages[0]);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(port.marks, [
        [ieee],
      ]);
    },
  );

  group('People (people-invite-simple.md A3)', () {
    const sensor = GateSensor(
      ieee: '0x00124b0000000d01',
      property: 'contact',
      closedValue: true,
    );
    const shared = Gate(
      ieee: _gateIeee,
      name: 'Gate relay',
      sensor: sensor,
      buttons: [_btn],
    );
    const willStop = 'Gate relay will stop opening for People.';

    /// Records each ask; answers [go].
    GateBeforeMark hook(
      List<(GateMarkKind, GateInput, GateSensor?, List<String>?)> calls, [
      GateMarkGo go = const GateMarkAskFirst('Gate relay'),
    ]) => (kind, {required input, required sensor, buttons}) {
      calls.add((kind, input, sensor, buttons));
      return go;
    };

    testWidgets('Remove asks first: Cancel sends nothing, Save anyway sends', (
      tester,
    ) async {
      final calls = <(GateMarkKind, GateInput, GateSensor?, List<String>?)>[];
      final port = _Port();
      await tester.pumpWidget(
        _app(port, FakeHub(), gate: shared, beforeMark: hook(calls)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text(willStop), findsOneWidget);
      // Asked with what the save would send: the gate's input and sensor,
      // and the list without the button.
      final (kind, input, asked, buttons) = calls.single;
      expect(kind, GateMarkKind.buttons);
      expect(input, GateInput.step);
      expect(asked, same(sensor));
      expect(buttons, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.marks, isEmpty);
      expect(find.text('Car button'), findsOneWidget);
      expect(find.text('Not saved. Try again.'), findsNothing);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      expect(port.marks, [<String>[]]);
      expect(find.text('None'), findsOneWidget);
    });

    testWidgets('a Home with a PIN: asked before the PIN, and Cancel asks '
        'for no PIN', (tester) async {
      final port = _Port()..hasPin = true;
      await tester.pumpWidget(
        _app(port, FakeHub(), gate: shared, beforeMark: hook([])),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text(willStop), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(port.marks, isEmpty);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2468');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(port.pins, ['2468']);
      expect(port.marks, [<String>[]]);
    });

    testWidgets("a PIN this phone hadn't heard of: the retry asks nothing "
        'twice', (tester) async {
      final calls = <(GateMarkKind, GateInput, GateSensor?, List<String>?)>[];
      final port = _Port()..answers.add(GateSetupError.pinExists);
      await tester.pumpWidget(
        _app(port, FakeHub(), gate: shared, beforeMark: hook(calls)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      // Sent without a PIN; the hub has one: asked for it, sent again.
      await tester.enterText(find.byType(TextField), '2468');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text(willStop), findsNothing);
      expect(calls, hasLength(1));
      expect(port.pins, [null, '2468']);
      expect(find.text('None'), findsOneWidget);
    });

    testWidgets('Add: Cancel goes back to the list, no button added', (
      tester,
    ) async {
      final port = _Port();
      final hub = FakeHub();
      await tester.pumpWidget(
        _app(
          port,
          hub,
          gate: const Gate(ieee: _gateIeee, name: 'Gate relay', sensor: sensor),
          beforeMark: hook([]),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a button'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car button'));
      await tester.pumpAndSettle();
      hub.send('zigbee2mqtt/Car button', {'action': 'single'});
      await tester.pumpAndSettle();
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text(willStop), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(port.marks, isEmpty);
      expect(find.text('None'), findsOneWidget);
      expect(find.text('Add a button'), findsOneWidget);
      expect(find.text('Not saved. Try again.'), findsNothing);
    });

    testWidgets('Save anyway once: this screen asks no more (an Engine '
        'before 3.17.0 still lists the gate in its People state)', (
      tester,
    ) async {
      const second = '0x00124b0000000b02';
      final calls = <(GateMarkKind, GateInput, GateSensor?, List<String>?)>[];
      final port = _Port();
      await tester.pumpWidget(
        _app(
          port,
          FakeHub(),
          gate: const Gate(
            ieee: _gateIeee,
            name: 'Gate relay',
            sensor: sensor,
            buttons: [_btn, second],
          ),
          beforeMark: hook(calls),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      expect(port.marks, [
        [second],
      ]);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text(willStop), findsNothing);
      expect(calls, hasLength(1));
      expect(port.marks, [
        [second],
        <String>[],
      ]);
    });

    testWidgets('Proceed: saved with no question', (tester) async {
      final port = _Port();
      await tester.pumpWidget(
        _app(
          port,
          FakeHub(),
          gate: shared,
          beforeMark: hook([], const GateMarkProceed()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(port.marks, [<String>[]]);
    });
  });
}
