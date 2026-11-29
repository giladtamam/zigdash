import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

class _FakePort implements GateSetupPort {
  _FakePort({this.homeHasPin = false});

  @override
  final bool homeHasPin;
  String rightPin = '2468';
  Map<String, Object?> state = {
    'power_on_behavior': 'off',
    'delayed_power_on_state': false,
  };
  ({DateTime? onAt, DateTime? offAt}) Function() test = () {
    final on = DateTime.utc(2026);
    return (onAt: on, offAt: on.add(const Duration(milliseconds: 1000)));
  };
  final presses = <bool>[];
  var pressCount = 0;
  final sensorFeed = StreamController<Object?>.broadcast();
  bool saveOk = true;
  Map<String, Object?>? saved;

  @override
  Future<bool> checkPin(String pin) async => pin == rightPin;

  @override
  Future<Map<String, Object?>> writeRelaySettings(num pressSeconds) async =>
      state;

  @override
  Future<({DateTime? onAt, DateTime? offAt})> testPress(num s) async => test();

  @override
  Future<bool> press() async {
    pressCount++;
    return presses.isEmpty ? true : presses.removeAt(0);
  }

  @override
  List<GateSensorChoice> get sensors => [
    (ieee: '0xs', name: 'Gate contact', property: 'contact'),
  ];

  @override
  Stream<Object?> sensorValues(GateSensorChoice sensor) => sensorFeed.stream;

  @override
  Future<bool> save({
    required GateInput input,
    required GateSensor? sensor,
    required String pin,
    required bool newPin,
  }) async {
    saved = {
      'input': input,
      'sensor': sensor?.ieee,
      'closed': sensor?.closedValue,
      'pin': pin,
      'newPin': newPin,
    };
    return saveOk;
  }
}

var _clock = DateTime.utc(2026, 11, 29, 12);

Future<List<bool?>> _open(WidgetTester tester, _FakePort port) async {
  _clock = DateTime.utc(2026, 11, 29, 12);
  final results = <bool?>[];
  final view = tester.view;
  view.physicalSize = const Size(1170, 2532);
  view.devicePixelRatio = 3;
  addTearDown(view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(
            await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => GateSetupScreen(port: port, now: () => _clock),
              ),
            ),
          ),
          child: const Text('setup'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('setup'));
  await tester.pumpAndSettle();
  return results;
}

Future<void> _enterPin(WidgetTester tester, {String again = '2468'}) async {
  await tester.enterText(find.byType(TextField).at(0), '2468');
  await tester.enterText(find.byType(TextField).at(1), again);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _throughTest(WidgetTester tester) async {
  await _enterPin(tester);
  await _tap(tester, 'Next');
  await _tap(tester, 'Wire is off: Test');
  await _tap(tester, 'Next');
}

Future<void> _pressTwice(WidgetTester tester) async {
  await _tap(tester, 'Press');
  _clock = _clock.add(const Duration(seconds: 4));
  await tester.pump(const Duration(milliseconds: 300));
  await _tap(tester, 'Press again');
}

void main() {
  testWidgets('the whole setup: step-by-step gate with a sensor', (
    tester,
  ) async {
    final port = _FakePort();
    final results = await _open(tester, port);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Choose a gate PIN'), findsOneWidget);
    await _enterPin(tester);
    await _tap(tester, 'Next');

    expect(find.text('Test the relay'), findsOneWidget);
    await _tap(tester, 'Wire is off: Test');
    expect(find.text('Works: off by itself after 1.0 s'), findsOneWidget);
    await _tap(tester, 'Next');

    expect(find.text('Press twice'), findsOneWidget);
    await _tap(tester, 'Press');
    expect(find.text('Press again in 4 s'), findsOneWidget);
    await tester.tap(find.text('Press again in 4 s'));
    await tester.pump();
    expect(port.pressCount, 1);
    _clock = _clock.add(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await _tap(tester, 'Press again');
    expect(port.pressCount, 2);
    await _tap(tester, 'Stopped or turned back');
    expect(find.text('Step-by-step input'), findsOneWidget);
    await _tap(tester, 'Next');

    expect(find.text('Door sensor'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    for (final v in [true, false, true]) {
      port.sensorFeed.add(v);
      await tester.pump();
    }
    await tester.pump();
    expect(find.text('Ready'), findsOneWidget);
    await _tap(tester, 'Done');
    expect(port.saved, {
      'input': GateInput.step,
      'sensor': '0xs',
      'closed': true,
      'pin': '2468',
      'newPin': true,
    });
    expect(results, [true]);
  });

  testWidgets('PINs that differ keep Next off', (tester) async {
    await _open(tester, _FakePort());
    await _enterPin(tester, again: '2469');
    expect(find.text('The PINs differ'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('a second gate asks for the Home PIN', (tester) async {
    final port = _FakePort(homeHasPin: true);
    await _open(tester, port);
    expect(find.text('Enter the gate PIN'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.pump();
    await _tap(tester, 'Next');
    expect(find.text('Wrong PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await _tap(tester, 'Next');
    expect(find.text('Test the relay'), findsOneWidget);
  });

  testWidgets('a relay that does not end the press cannot go on', (
    tester,
  ) async {
    final port = _FakePort()
      ..test = () => (onAt: DateTime.utc(2026), offAt: null);
    await _open(tester, port);
    await _enterPin(tester);
    await _tap(tester, 'Next');
    await _tap(tester, 'Wire is off: Test');
    expect(
      find.text("The relay didn't end the press by itself"),
      findsOneWidget,
    );
    expect(find.text('Next'), findsNothing);
    expect(find.text('Test again'), findsOneWidget);
  });

  testWidgets('power settings that did not stick stop the test', (
    tester,
  ) async {
    final port = _FakePort()..state = {'power_on_behavior': 'previous'};
    await _open(tester, port);
    await _enterPin(tester);
    await _tap(tester, 'Next');
    await _tap(tester, 'Wire is off: Test');
    expect(
      find.text("The relay didn't keep its power settings"),
      findsOneWidget,
    );
    expect(find.text('Next'), findsNothing);
  });

  testWidgets('kept opening, stayed open when fully open: OPEN input', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    expect(
      find.text("Wait until it's fully open, then press once more."),
      findsOneWidget,
    );
    await _tap(tester, 'Press');
    await _tap(tester, 'Stayed open');
    expect(find.text('OPEN input: one tap opens'), findsOneWidget);
    await _tap(tester, 'Next');
    await _tap(tester, 'No sensor');
    expect(find.text('Every press needs a 1 s hold'), findsNothing);
    await _tap(tester, 'Done');
    expect(port.saved!['input'], GateInput.open);
    expect(port.saved!['sensor'], isNull);
  });

  testWidgets("didn't move goes back to the relay test", (tester) async {
    await _open(tester, _FakePort());
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, "Didn't move: check the wiring");
    expect(find.text('Test the relay'), findsOneWidget);
  });

  testWidgets('a press that did not come back says so', (tester) async {
    final port = _FakePort()..presses.add(false);
    await _open(tester, port);
    await _throughTest(tester);
    await _tap(tester, 'Press');
    expect(find.text('Not pressed'), findsOneWidget);
    expect(find.text('Press'), findsOneWidget);
  });

  testWidgets('step-by-step with no sensor: the hold is said, save fails', (
    tester,
  ) async {
    final port = _FakePort()..saveOk = false;
    final results = await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    await _tap(tester, 'No sensor');
    expect(find.text('Every press needs a 1 s hold'), findsOneWidget);
    await _tap(tester, 'Done');
    expect(find.text("Couldn't save on the hub"), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('Back goes one step back; on step 1 it leaves', (tester) async {
    final results = await _open(tester, _FakePort());
    await _enterPin(tester);
    await _tap(tester, 'Next');
    await _tap(tester, 'Back');
    expect(find.text('Choose a gate PIN'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(results, [null]);
  });
}
