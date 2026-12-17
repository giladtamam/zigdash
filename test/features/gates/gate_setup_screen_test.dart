import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

class _FakePort implements GateSetupPort {
  _FakePort({bool homeHasPin = false}) : _hasPin = homeHasPin;

  final bool _hasPin;

  @override
  bool get homeHasPin => _hasPin;
  Set<GateSetupBlocker> blocked = {};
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
  Object? sensorNow;
  final sensorFeed = StreamController<Object?>.broadcast();
  final marks = <Map<String, Object?>>[];
  final markErrors = <GateSetupError?>[];
  Completer<GateSetupError?>? markGate;

  bool storedAsGate = false;

  @override
  bool get isGate => storedAsGate;

  @override
  Future<Set<GateSetupBlocker>> blockers({bool hubOnly = false}) async {
    blockerCalls.add(hubOnly);
    return blocked;
  }

  /// Each blockers() call's hubOnly.
  final blockerCalls = <bool>[];

  /// What installEngine answers, and the blockers left after it.
  GateEngineInstall install = GateEngineInstall.installed;
  Set<GateSetupBlocker> blockedAfterInstall = {};
  var installs = 0;

  @override
  bool engineInstallable = true;

  @override
  Future<GateEngineInstall> installEngine() async {
    installs++;
    if (install == GateEngineInstall.installed) blocked = blockedAfterInstall;
    return install;
  }

  /// The Home's PIN is in a format only a newer ZigDash reads.
  bool pinNewer = false;

  @override
  Future<bool> checkPin(String pin) async {
    if (pinNewer) throw const GatePinFormatNewer();
    return pin == rightPin;
  }

  @override
  Future<Map<String, Object?>> writeRelaySettings(num pressSeconds) async =>
      state;

  var testPresses = 0;

  @override
  Future<({DateTime? onAt, DateTime? offAt})> testPress(num s) async {
    testPresses++;
    return test();
  }

  @override
  Future<GateSetupError?> mark({
    required GateInput input,
    required GateSensor? sensor,
    String? pin,
    List<String>? buttons,
  }) async {
    marks.add({
      'input': input,
      'sensor': sensor?.ieee,
      'closed': sensor?.closedValue,
      'pin': pin,
    });
    if (markGate != null) return markGate!.future;
    return markErrors.isEmpty ? null : markErrors.removeAt(0);
  }

  @override
  Future<bool> press() async {
    pressCount++;
    return presses.isEmpty ? true : presses.removeAt(0);
  }

  List<GateSensorChoice> sensorList = [
    (ieee: '0xs', name: 'Gate contact', property: 'contact'),
  ];

  @override
  List<GateSensorChoice> get sensors => sensorList;

  @override
  Object? sensorValueNow(GateSensorChoice sensor) => sensorNow;

  @override
  Stream<Object?> sensorReadings(GateSensorChoice sensor) => sensorFeed.stream;
}

var _clock = DateTime.utc(2026, 11, 29, 12);

Future<List<GateSetupResult?>> _open(
  WidgetTester tester,
  _FakePort port, {
  Locale locale = const Locale('en'),
  double textScale = 1,
  VoidCallback? onOpenAutomations,
  Gate? existing,
  GateSetupStart start = GateSetupStart.input,
  bool openUnconfirmed = false,
  GateBeforeMark? beforeMark,
}) async {
  _clock = DateTime.utc(2026, 11, 29, 12);
  final results = <GateSetupResult?>[];
  final view = tester.view;
  view.physicalSize = const Size(1170, 2532);
  view.devicePixelRatio = 3;
  addTearDown(view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(
            await Navigator.of(context).push<GateSetupResult>(
              MaterialPageRoute(
                builder: (_) => GateSetupScreen(
                  port: port,
                  now: () => _clock,
                  onOpenAutomations: onOpenAutomations,
                  existing: existing,
                  start: start,
                  openUnconfirmed: openUnconfirmed,
                  beforeMark: beforeMark,
                ),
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

/// Enters the Home's gate PIN on step 1 (a Home that has one).
Future<void> _enterPin(WidgetTester tester, [String pin = '2468']) async {
  await tester.enterText(find.byType(TextField), pin);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _throughTest(WidgetTester tester) async {
  await _tap(tester, 'Wire is off: Test');
  await _tap(tester, 'Next');
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  _clock = _clock.add(Duration(seconds: seconds));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pressTwice(WidgetTester tester) async {
  await _tap(tester, 'Press');
  await _wait(tester, 4);
  await _tap(tester, 'Press again');
}

VoidCallback? _mainButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

void main() {
  testWidgets('the whole setup: step-by-step gate with a sensor', (
    tester,
  ) async {
    final port = _FakePort();
    final results = await _open(tester, port);
    // No PIN on the Home: no PIN step, none chosen (v1, §3.4c). No step
    // counter: the screens before it would make any count wrong.
    expect(find.textContaining(RegExp(r'Step \d')), findsNothing);
    expect(find.text('Test the relay'), findsOneWidget);
    await _tap(tester, 'Wire is off: Test');
    expect(find.text('Works: off by itself after 1.0 s'), findsOneWidget);
    await _tap(tester, 'Next');
    // A step-by-step mark, with no PIN, before any guided press.
    expect(port.marks.single, {
      'input': GateInput.step,
      'sensor': null,
      'closed': null,
      'pin': null,
    });

    expect(find.text('Press twice'), findsOneWidget);
    await _tap(tester, 'Press');
    expect(find.text('Press again in 4 s'), findsOneWidget);
    await tester.tap(find.text('Press again in 4 s'));
    await tester.pump();
    expect(port.pressCount, 1);
    await _wait(tester, 4);
    await _tap(tester, 'Press again');
    expect(port.pressCount, 2);
    await _tap(tester, 'Stopped or turned back');
    expect(find.text('Step-by-step input'), findsOneWidget);
    await _tap(tester, 'Next');
    expect(port.marks, hasLength(1));

    expect(find.text('Door sensor'), findsOneWidget);
    port.sensorNow = true;
    await _tap(tester, "It's fully closed");
    expect(find.text('Waiting'), findsOneWidget);
    expect(_mainButton(tester), isNull); // "It's closed again" waits
    port.sensorFeed.add(false);
    await tester.pump();
    await tester.pump();
    await _tap(tester, "It's closed again");
    expect(find.text('Ready'), findsOneWidget);
    await _tap(tester, 'Done');
    expect(port.marks.last, {
      'input': GateInput.step,
      'sensor': '0xs',
      'closed': true,
      'pin': null,
    });
    expect(results, [GateSetupResult.saved]);
  });

  testWidgets('a gate left open after step 3 never learns open as closed', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    // The stored value still says "open" (false) though the installer has
    // closed it: a report was lost.
    port.sensorNow = false;
    await _tap(tester, "It's fully closed");
    port.sensorFeed.add(false); // opens: no change against the stale value
    await tester.pump();
    port.sensorFeed.add(true); // closes: a live reading, opposite
    await tester.pump();
    await tester.pump();
    port.sensorNow = true;
    await _tap(tester, "It's closed again");
    expect(
      find.text(
        'The sensor didn\'t match. Close the gate fully and start again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Done'), findsNothing);
    expect(port.marks, hasLength(1));
  });

  testWidgets('kept opening, a wait, stayed open: marked OPEN right away', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    expect(find.text('Press again in 10 s'), findsOneWidget);
    expect(_mainButton(tester), isNull);
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    expect(find.text('OPEN input: one tap opens'), findsOneWidget);
    await _tap(tester, 'Next');
    expect(port.marks.last['input'], GateInput.open);
    expect(find.text('Door sensor'), findsOneWidget);
    await _tap(tester, 'No sensor');
    expect(find.text('Every press needs a 1 s hold'), findsNothing);
    await _tap(tester, 'Done');
    expect(port.marks.last, {
      'input': GateInput.open,
      'sensor': null,
      'closed': null,
      'pin': null,
    });
  });

  testWidgets('OPEN refused as too late: press twice again', (tester) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    port.markErrors.add(GateSetupError.checkExpired);
    await _tap(tester, 'Next');
    expect(
      find.text('Too long since the presses: press twice again'),
      findsOneWidget,
    );
    expect(find.text('Press'), findsOneWidget);
    expect(find.text('Press twice'), findsOneWidget);
  });

  testWidgets('Back is off while the hub is saving', (tester) async {
    final port = _FakePort()..markGate = Completer();
    final results = await _open(tester, port);
    await _tap(tester, 'Wire is off: Test');
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Back'))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Test the relay'), findsOneWidget);
    port.markGate!.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Press twice'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('what blocks setup comes first; Check again', (tester) async {
    final port = _FakePort()
      ..blocked = {GateSetupBlocker.notHome, GateSetupBlocker.usedByRule};
    await _open(tester, port);
    expect(find.text('Before you start'), findsOneWidget);
    expect(find.text("Connect to the home's Wi-Fi"), findsOneWidget);
    expect(
      find.text(
        'Remove the rules, schedules and auto-close that use this relay',
      ),
      findsOneWidget,
    );
    port.blocked = {};
    await _tap(tester, 'Check again');
    expect(find.text('Test the relay'), findsOneWidget);
  });

  testWidgets('Engine off: Turn on installs it, then checks again', (
    tester,
  ) async {
    final port = _FakePort()..blocked = {GateSetupBlocker.engineOff};
    await _open(tester, port);
    expect(find.text('Turn on the ZigDash Engine'), findsOneWidget);
    await _tap(tester, 'Turn on');
    expect(port.installs, 1);
    expect(find.text('Test the relay'), findsOneWidget);
  });

  testWidgets('an outdated Engine: Update; what is left stays', (tester) async {
    final port = _FakePort()
      ..blocked = {GateSetupBlocker.engineOutdated}
      ..blockedAfterInstall = {GateSetupBlocker.usedByRule};
    await _open(tester, port);
    expect(find.text('Turn on'), findsNothing);
    await _tap(tester, 'Update');
    expect(port.installs, 1);
    expect(find.text('Hub needs an update'), findsNothing);
    expect(
      find.text(
        'Remove the rules, schedules and auto-close that use this relay',
      ),
      findsOneWidget,
    );
  });

  testWidgets('rules waiting, or not sent: the line stays, no check', (
    tester,
  ) async {
    for (final r in [GateEngineInstall.needsUser, GateEngineInstall.notSent]) {
      final port = _FakePort()
        ..blocked = {GateSetupBlocker.engineOff}
        ..install = r;
      await _open(tester, port);
      await _tap(tester, 'Turn on');
      expect(port.installs, 1);
      expect(find.text('Turn on the ZigDash Engine'), findsOneWidget);
      expect(find.text('Before you start'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('turned on from Automations: Open Automations leaves setup', (
    tester,
  ) async {
    var opened = 0;
    final port = _FakePort()
      ..blocked = {GateSetupBlocker.engineOff}
      ..engineInstallable = false;
    final results = await _open(
      tester,
      port,
      onOpenAutomations: () => opened++,
    );
    expect(find.text('Turn on'), findsNothing);
    await _tap(tester, 'Open Automations');
    expect(port.installs, 0);
    expect(opened, 1);
    expect(results, [GateSetupResult.left]);
  });

  testWidgets('Turn on not taken: Open Automations instead', (tester) async {
    for (final r in [GateEngineInstall.needsUser, GateEngineInstall.notSent]) {
      var opened = 0;
      final port = _FakePort()
        ..blocked = {GateSetupBlocker.engineOff}
        ..install = r;
      await _open(tester, port, onOpenAutomations: () => opened++);
      await _tap(tester, 'Turn on');
      expect(find.text('Turn on'), findsNothing);
      await _tap(tester, 'Open Automations');
      expect(opened, 1);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('no way to Automations (a kiosk): no button at all', (
    tester,
  ) async {
    final port = _FakePort()
      ..blocked = {GateSetupBlocker.engineOff}
      ..engineInstallable = false;
    await _open(tester, port);
    expect(find.text('Turn on'), findsNothing);
    expect(find.text('Open Automations'), findsNothing);
    expect(find.text('Turn on the ZigDash Engine'), findsOneWidget);
  });

  testWidgets('away: no Turn on (installing is at home only)', (tester) async {
    final port = _FakePort()
      ..blocked = {GateSetupBlocker.engineOff, GateSetupBlocker.notHome};
    await _open(tester, port);
    expect(find.text('Turn on the ZigDash Engine'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
  });

  testWidgets('a PIN in a newer format: update ZigDash', (tester) async {
    final port = _FakePort(homeHasPin: true)..pinNewer = true;
    await _open(tester, port);
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await _tap(tester, 'Next');
    expect(find.text('Update ZigDash'), findsOneWidget);
    expect(find.text('Enter the gate PIN'), findsOneWidget);
  });

  testWidgets('a second gate asks for the Home PIN and sets none', (
    tester,
  ) async {
    final port = _FakePort(homeHasPin: true);
    await _open(tester, port);
    // A PIN set earlier is still asked.
    expect(find.text('Enter the gate PIN'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.pump();
    await _tap(tester, 'Next');
    expect(find.text('Wrong PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await _tap(tester, 'Next');
    await _tap(tester, 'Wire is off: Test');
    await _tap(tester, 'Next');
    expect(port.marks.single['pin'], '2468');
  });

  testWidgets('a relay that does not end the press cannot go on', (
    tester,
  ) async {
    final port = _FakePort()
      ..test = () => (onAt: DateTime.utc(2026), offAt: null);
    await _open(tester, port);
    await _tap(tester, 'Wire is off: Test');
    expect(
      find.text("The relay didn't end the press by itself"),
      findsOneWidget,
    );
    expect(find.text('Next'), findsNothing);
    expect(find.text('Test again'), findsOneWidget);
    expect(port.marks, isEmpty);
  });

  testWidgets('power settings that did not stick stop the test', (
    tester,
  ) async {
    final port = _FakePort()..state = {'power_on_behavior': 'previous'};
    await _open(tester, port);
    await _tap(tester, 'Wire is off: Test');
    expect(
      find.text("The relay didn't keep its power settings"),
      findsOneWidget,
    );
    expect(find.text('Next'), findsNothing);
  });

  testWidgets("didn't move: press twice again, never the direct test", (
    tester,
  ) async {
    await _open(tester, _FakePort());
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, "Didn't move: check the wiring");
    expect(find.text('Press twice'), findsOneWidget);
    expect(
      find.text('Check the wiring, then press twice again.'),
      findsOneWidget,
    );
    expect(find.text('Wire is off: Test'), findsNothing);
    expect(find.text('Press'), findsOneWidget);
  });

  testWidgets('a press that did not come back says so', (tester) async {
    final port = _FakePort()..presses.add(false);
    await _open(tester, port);
    await _throughTest(tester);
    await _tap(tester, 'Press');
    expect(find.text('Not pressed'), findsOneWidget);
    expect(find.text('Press'), findsOneWidget);
  });

  testWidgets('step-by-step with no sensor: the hold is said; save fails', (
    tester,
  ) async {
    final port = _FakePort();
    final results = await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    await _tap(tester, 'No sensor');
    expect(find.text('Every press needs a 1 s hold'), findsOneWidget);
    port.markErrors.add(GateSetupError.noAnswer);
    await _tap(tester, 'Done');
    expect(find.text("The hub didn't answer"), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('no PIN: Back on the test leaves as left', (tester) async {
    final results = await _open(tester, _FakePort());
    expect(find.text('Test the relay'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(results, [GateSetupResult.left]);
  });

  testWidgets('a PIN: Back goes one step back; on step 1 it leaves', (
    tester,
  ) async {
    final results = await _open(tester, _FakePort(homeHasPin: true));
    await _enterPin(tester);
    await _tap(tester, 'Next');
    await _tap(tester, 'Back');
    expect(find.text('Enter the gate PIN'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(results, [GateSetupResult.left]);
  });

  testWidgets('leaving after the mark says it is a gate now', (tester) async {
    final port = _FakePort();
    final results = await _open(tester, port);
    await _throughTest(tester);
    expect(find.text('Press twice'), findsOneWidget);
    await _tap(tester, 'Back');
    expect(find.text('Test the relay'), findsNothing);
    expect(results, [GateSetupResult.leftAsGate]);
  });

  testWidgets('the hub has a PIN this phone missed: the mark asks for it', (
    tester,
  ) async {
    // Its hash not heard yet: the mark goes without one; the Engine says
    // the Home has one (pin_exists).
    final port = _FakePort()..markErrors.add(GateSetupError.pinExists);
    await _open(tester, port);
    expect(find.text('Test the relay'), findsOneWidget);
    await _tap(tester, 'Wire is off: Test');
    await _tap(tester, 'Next');
    expect(port.marks.single['pin'], isNull);
    expect(find.text('Enter the gate PIN'), findsOneWidget);
    expect(
      find.text('This home already has a gate PIN: enter it'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await _tap(tester, 'Next');
    await _tap(tester, 'Wire is off: Test');
    await _tap(tester, 'Next');
    expect(find.text('Press twice'), findsOneWidget);
    expect(port.marks.last['pin'], '2468');
    expect(port.marks, hasLength(2));
  });

  testWidgets('the hub refused for a rule the check cannot see', (
    tester,
  ) async {
    final port = _FakePort()..markErrors.add(GateSetupError.blocked);
    await _open(tester, port);
    await _throughTest(tester);
    expect(find.text('Before you start'), findsOneWidget);
    expect(
      find.text(
        'Remove the rules, schedules and auto-close that use this relay',
      ),
      findsOneWidget,
    );
    await _tap(tester, 'Check again');
    // Back to the step that was refused; not a gate yet, so the test is
    // still allowed.
    expect(find.text('Test the relay'), findsOneWidget);
  });

  testWidgets('no report coming: Start again', (tester) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    port.sensorNow = true;
    await _tap(tester, "It's fully closed");
    expect(find.text('Waiting'), findsOneWidget);
    await _tap(tester, 'Start again');
    expect(find.text("It's fully closed"), findsOneWidget);
    expect(find.text('Waiting'), findsNothing);
  });

  testWidgets('Hebrew at text size 2: every step lays out', (tester) async {
    final port = _FakePort();
    await _open(tester, port, locale: const Locale('he'), textScale: 2);
    await tester.tap(find.text('החוט מנותק: בדיקה'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('הבא'));
    await tester.pumpAndSettle();
    expect(find.text('שתי לחיצות'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the OPEN mark refused for the PIN: enter it, back to step 3', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    port.markErrors.add(GateSetupError.wrongPin);
    await _tap(tester, 'Next');
    expect(find.text('Enter the gate PIN'), findsOneWidget);
    // Sent without one: the Home has a PIN this phone didn't know of.
    expect(
      find.text('This home already has a gate PIN: enter it'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await _tap(tester, 'Next');
    expect(find.text('Press twice'), findsOneWidget);
  });

  testWidgets('OPEN, then a re-run says step-by-step: stored step again', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    await _tap(tester, 'Next');
    expect(port.marks.last['input'], GateInput.open);
    await _tap(tester, 'Back');
    expect(find.text('Press twice'), findsOneWidget);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    expect(port.marks.last['input'], GateInput.step);
    expect(find.text('Door sensor'), findsOneWidget);
  });

  testWidgets('a step answer after a step mark sends no extra mark', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    expect(port.marks, hasLength(1));
  });

  Future<void> markOpenRun(WidgetTester tester) async {
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    await _tap(tester, 'Next');
  }

  testWidgets('OPEN, then a re-run says OPEN again: no extra mark', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await markOpenRun(tester);
    expect(port.marks, hasLength(2));
    await _tap(tester, 'Back');
    await markOpenRun(tester);
    expect(port.marks, hasLength(2));
    expect(find.text('Door sensor'), findsOneWidget);
  });

  testWidgets('OPEN stored, a step re-mark refused: leaving says so', (
    tester,
  ) async {
    final port = _FakePort();
    final results = await _open(tester, port);
    await _throughTest(tester);
    await markOpenRun(tester);
    await _tap(tester, 'Back');
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    port.markErrors.add(GateSetupError.noAnswer);
    await _tap(tester, 'Next');
    expect(find.text("The hub didn't answer"), findsOneWidget);
    expect(find.text('Still saved as OPEN input: try again'), findsOneWidget);
    await _tap(tester, 'Back');
    expect(results, [GateSetupResult.leftOpenUnconfirmed]);
  });

  testWidgets('a double tap on Next sends one mark', (tester) async {
    final port = _FakePort()..markGate = Completer();
    await _open(tester, port);
    await _tap(tester, 'Wire is off: Test');
    await tester.tap(find.text('Next'));
    await tester.tap(find.text('Next'), warnIfMissed: false);
    await tester.pump();
    port.markGate!.complete(null);
    await tester.pumpAndSettle();
    expect(port.marks, hasLength(1));
  });

  testWidgets('a double tap on Press sends one press', (tester) async {
    final port = _SlowPressPort();
    await _open(tester, port);
    await _throughTest(tester);
    await tester.tap(find.text('Press'));
    await tester.tap(find.text('Press'), warnIfMissed: false);
    await tester.pump();
    port.release.complete(true);
    await tester.pumpAndSettle();
    expect(port.pressCount, 1);
  });

  testWidgets('the OPEN check expired at the last save: says why', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await markOpenRun(tester);
    await _tap(tester, 'No sensor');
    port.markErrors.add(GateSetupError.checkExpired);
    await _tap(tester, 'Done');
    expect(find.text('Press twice'), findsOneWidget);
    expect(
      find.text('Too long since the presses: press twice again'),
      findsOneWidget,
    );
  });

  testWidgets('double Next after a refused OPEN mark never reaches the test', (
    tester,
  ) async {
    final port = _FakePort();
    var tests = 0;
    final real = port.test;
    port.test = () {
      tests++;
      return real();
    };
    await _open(tester, port);
    await _throughTest(tester);
    expect(tests, 1);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    port.markErrors.add(GateSetupError.wrongPin);
    await _tap(tester, 'Next');
    await tester.enterText(find.byType(TextField), '2468');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.tap(find.text('Next'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Press twice'), findsOneWidget);
    expect(find.text('Wire is off: Test'), findsNothing);
    expect(tests, 1);
  });

  testWidgets('double Check again after a refusal never reaches the test', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Kept opening');
    await _wait(tester, 10);
    await _tap(tester, "It's fully open: Press");
    await _tap(tester, 'Stayed open');
    port.markErrors.add(GateSetupError.blocked);
    await _tap(tester, 'Next');
    expect(find.text('Before you start'), findsOneWidget);
    await tester.tap(find.text('Check again'));
    await tester.tap(find.text('Check again'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Press twice'), findsOneWidget);
    expect(find.text('Wire is off: Test'), findsNothing);
  });

  testWidgets('a mark stored but its answer lost still counts', (tester) async {
    final port = _FakePort()
      ..markErrors.add(GateSetupError.noAnswer)
      ..storedAsGate = true;
    final results = await _open(tester, port);
    await _throughTest(tester);
    expect(find.text('Press twice'), findsOneWidget);
    await _tap(tester, 'Back');
    expect(results, [GateSetupResult.leftAsGate]);
  });

  testWidgets('the sensor mark refused for a rule: blockers, back to step 4', (
    tester,
  ) async {
    final port = _FakePort();
    await _open(tester, port);
    await _throughTest(tester);
    await _pressTwice(tester);
    await _tap(tester, 'Stopped or turned back');
    await _tap(tester, 'Next');
    await _tap(tester, 'No sensor');
    port.markErrors.add(GateSetupError.blocked);
    await _tap(tester, 'Done');
    expect(find.text('Before you start'), findsOneWidget);
    await _tap(tester, 'Check again');
    expect(find.text('Door sensor'), findsOneWidget);
  });
  group('run again on a gate (the gate page)', () {
    const kept = GateSensor(
      ieee: '0xk',
      property: 'contact',
      closedValue: true,
    );
    Gate gate({GateInput input = GateInput.step, GateSensor? sensor = kept}) =>
        Gate(
          ieee: '0xgate',
          name: 'Gate',
          input: input,
          sensor: sensor,
          pressSeconds: 1.5,
        );
    _FakePort port({bool homeHasPin = false}) =>
        _FakePort(homeHasPin: homeHasPin)
          ..storedAsGate = true
          ..sensorList = [
            (ieee: '0xs', name: 'Gate contact', property: 'contact'),
            (ieee: '0xk', name: 'Kept contact', property: 'contact'),
          ];

    Future<void> learn(WidgetTester tester, _FakePort port) async {
      port.sensorNow = true;
      await _tap(tester, "It's fully closed");
      port.sensorFeed.add(false);
      await tester.pump();
      await tester.pump();
      await _tap(tester, "It's closed again");
      await _tap(tester, 'Done');
    }

    group("the gear's Turn on / Update (start: hub)", () {
      testWidgets('the install runs by itself once, then setup closes: no '
          'step, no mark, no press', (tester) async {
        for (final b in [
          GateSetupBlocker.engineOff,
          GateSetupBlocker.engineOutdated,
        ]) {
          final p = port()
            ..blocked = {b, GateSetupBlocker.usedByRule}
            ..blockedAfterInstall = {GateSetupBlocker.usedByRule};
          final results = await _open(
            tester,
            p,
            existing: gate(),
            start: GateSetupStart.hub,
          );
          expect(p.installs, 1, reason: '$b');
          expect(results, [GateSetupResult.leftAsGate], reason: '$b');
          // Asked as hub only: a missing device list doesn't fail it.
          expect(p.blockerCalls, everyElement(isTrue));
          expect(find.text('Press twice'), findsNothing);
          expect(p.marks, isEmpty);
          expect(p.pressCount, 0);
          expect(p.testPresses, 0);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('nothing in the way: closes at once, never a step, never '
          'the PIN', (tester) async {
        final p = port(homeHasPin: true)..blocked = {GateSetupBlocker.inGroup};
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.hub,
        );
        expect(p.installs, 0);
        expect(results, [GateSetupResult.leftAsGate]);
        expect(find.text('Press twice'), findsNothing);
        expect(find.text('Enter the gate PIN'), findsNothing);
      });

      testWidgets('away: no install, the line stays; Back leaves', (
        tester,
      ) async {
        final p = port()
          ..blocked = {GateSetupBlocker.engineOff, GateSetupBlocker.notHome};
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.hub,
        );
        expect(p.installs, 0);
        expect(find.text('Turn on the ZigDash Engine'), findsOneWidget);
        expect(find.text("Connect to the home's Wi-Fi"), findsOneWidget);
        await _tap(tester, 'Back');
        expect(results, [GateSetupResult.leftAsGate]);
      });

      testWidgets('not taken: once only, then Open Automations', (
        tester,
      ) async {
        var opened = 0;
        final p = port()
          ..blocked = {GateSetupBlocker.engineOutdated}
          ..install = GateEngineInstall.notSent;
        await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.hub,
          onOpenAutomations: () => opened++,
        );
        expect(p.installs, 1);
        expect(find.text('Hub needs an update'), findsOneWidget);
        await _tap(tester, 'Check again');
        expect(p.installs, 1, reason: 'never sent again by itself');
        await _tap(tester, 'Open Automations');
        expect(opened, 1);
      });

      testWidgets('not installable from here: no install, Open Automations', (
        tester,
      ) async {
        final p = port()
          ..blocked = {GateSetupBlocker.engineOff}
          ..engineInstallable = false;
        await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.hub,
          onOpenAutomations: () {},
        );
        expect(p.installs, 0);
        expect(find.text('Open Automations'), findsOneWidget);
      });
    });

    testWidgets('the gear: press twice with the wire kept on, no test press, '
        'the kept sensor first', (tester) async {
      final p = port();
      final results = await _open(tester, p, existing: gate());
      expect(find.text('Press twice'), findsOneWidget);
      expect(find.text('Gate closed, nobody near it.'), findsOneWidget);
      expect(find.textContaining('Connect the wire'), findsNothing);
      await _pressTwice(tester);
      await _tap(tester, 'Stopped or turned back');
      await _tap(tester, 'Next');
      // The input it had: nothing to mark.
      expect(p.marks, isEmpty);
      expect(find.text('Door sensor'), findsOneWidget);
      await learn(tester, p);
      expect(p.marks.single, {
        'input': GateInput.step,
        'sensor': '0xk',
        'closed': true,
        'pin': null,
      });
      expect(p.testPresses, 0);
      expect(results, [GateSetupResult.saved]);
    });

    testWidgets('the gear: a changed input keeps the sensor in its mark', (
      tester,
    ) async {
      final p = port();
      await _open(tester, p, existing: gate(input: GateInput.open));
      await _pressTwice(tester);
      await _tap(tester, 'Stopped or turned back');
      await _tap(tester, 'Next');
      expect(p.marks.single, {
        'input': GateInput.step,
        'sensor': '0xk',
        'closed': true,
        'pin': null,
      });
    });

    testWidgets('Door sensor: starts at the sensor, Back leaves', (
      tester,
    ) async {
      final p = port();
      final results = await _open(
        tester,
        p,
        existing: gate(),
        start: GateSetupStart.sensor,
      );
      expect(find.text('Door sensor'), findsOneWidget);
      await _tap(tester, 'Back');
      expect(results, [GateSetupResult.leftAsGate]);
      expect(p.marks, isEmpty);
      expect(p.testPresses, 0);
    });

    testWidgets('the gear: Back on press twice leaves', (tester) async {
      final p = port();
      final results = await _open(tester, p, existing: gate());
      await _tap(tester, 'Back');
      expect(results, [GateSetupResult.leftAsGate]);
    });

    testWidgets('Door sensor, no hold kept: saving the sensor only is not '
        '"saved"', (tester) async {
      final p = port();
      final results = await _open(
        tester,
        p,
        existing: gate(input: GateInput.open),
        start: GateSetupStart.sensor,
      );
      await learn(tester, p);
      expect(p.marks.single['input'], GateInput.open);
      expect(p.marks.single['sensor'], '0xk');
      // So rememberGateSetupResult leaves this phone's holds alone.
      expect(results, [GateSetupResult.leftAsGate]);
    });

    testWidgets('Door sensor on a gate this phone holds: press twice first', (
      tester,
    ) async {
      final p = port();
      await _open(
        tester,
        p,
        existing: gate(input: GateInput.open),
        start: GateSetupStart.sensor,
        openUnconfirmed: true,
      );
      expect(find.text('Press twice'), findsOneWidget);
      expect(find.text('Door sensor'), findsNothing);
    });

    for (final start in [GateSetupStart.input, GateSetupStart.sensor]) {
      testWidgets('a Home PIN is asked before ${start.name}, and the first '
          'mark carries it', (tester) async {
        final p = port(homeHasPin: true);
        await _open(tester, p, existing: gate(), start: start);
        expect(find.text('Enter the gate PIN'), findsOneWidget);
        await _enterPin(tester);
        await _tap(tester, 'Next');
        if (start == GateSetupStart.input) {
          expect(find.text('Press twice'), findsOneWidget);
          await _pressTwice(tester);
          await _tap(tester, 'Stopped or turned back');
          await _tap(tester, 'Next');
        }
        expect(find.text('Door sensor'), findsOneWidget);
        await learn(tester, p);
        expect(p.marks.single['pin'], '2468');
        expect(p.testPresses, 0);
      });
    }

    for (final listed in [
      <GateSensorChoice>[],
      [(ieee: '0xs', name: 'Gate contact', property: 'contact')],
    ]) {
      testWidgets('its sensor no longer listed (${listed.length} others): '
          'nothing chosen, no Done until a pick', (tester) async {
        final p = port()..sensorList = listed;
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
        );
        expect(find.text('Door sensor'), findsOneWidget);
        expect(find.text('Done'), findsNothing);
        expect(find.text("It's fully closed"), findsNothing);
        // Nothing chosen: no instructions for a sensor either.
        expect(find.textContaining('fully closed'), findsNothing);
        await _tap(tester, 'No sensor');
        await _tap(tester, 'Done');
        expect(p.marks.single['sensor'], isNull);
        expect(results, [GateSetupResult.leftAsGate]);
      });
    }

    testWidgets('OPEN expired at the sensor save: press twice again', (
      tester,
    ) async {
      final p = port();
      await _open(tester, p, existing: gate(), start: GateSetupStart.sensor);
      p.markErrors.add(GateSetupError.checkExpired);
      await learn(tester, p);
      expect(find.text('Press twice'), findsOneWidget);
      expect(p.testPresses, 0);
    });

    group('People (people-invite-simple.md A3)', () {
      /// Records what each mark asks the hook, answering with [go].
      GateBeforeMark hook(
        List<(GateMarkKind, GateInput, String?)> calls,
        GateMarkGo go,
      ) => (kind, {required input, required sensor, buttons}) {
        calls.add((kind, input, sensor?.ieee));
        return go;
      };

      const stopped = 'Gate no longer opens for People.';
      const willStop = 'Gate will stop opening for People.';

      testWidgets('the input check that takes a gate off People is sent '
          'first, then said over the next step', (tester) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        final p = port()..markGate = Completer();
        await _open(
          tester,
          p,
          existing: gate(input: GateInput.open),
          beforeMark: hook(calls, const GateMarkTellAfter('Gate')),
        );
        await _pressTwice(tester);
        await _tap(tester, 'Stopped or turned back');
        await tester.tap(find.text('Next'));
        await tester.pump();
        expect(calls, [(GateMarkKind.input, GateInput.step, '0xk')]);
        expect(p.marks.single['input'], GateInput.step);
        expect(find.text(stopped), findsNothing, reason: 'not stored yet');
        p.markGate!.complete(null);
        await tester.pumpAndSettle();
        expect(find.text(stopped), findsOneWidget);
        await _tap(tester, 'OK');
        expect(find.text(stopped), findsNothing);
        expect(find.text('Door sensor'), findsOneWidget);
        expect(p.marks, hasLength(1));
      });

      testWidgets('an input mark not stored says nothing about People', (
        tester,
      ) async {
        final p = port()..markErrors.add(GateSetupError.noAnswer);
        await _open(
          tester,
          p,
          existing: gate(input: GateInput.open),
          beforeMark: hook([], const GateMarkTellAfter('Gate')),
        );
        await _pressTwice(tester);
        await _tap(tester, 'Stopped or turned back');
        await _tap(tester, 'Next');
        expect(find.text(stopped), findsNothing);
        expect(find.text("The hub didn't answer"), findsOneWidget);
        expect(find.text('Door sensor'), findsNothing);
      });

      testWidgets('the sensor save asks first: Cancel sends nothing and the '
          'step stays as it was; Save anyway sends', (tester) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        final p = port();
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: hook(calls, const GateMarkAskFirst('Gate')),
        );
        await learn(tester, p);
        expect(find.text(willStop), findsOneWidget);
        // Asked with what the save would send, before anything is sent.
        expect(calls, [(GateMarkKind.sensor, GateInput.step, '0xk')]);
        expect(p.marks, isEmpty);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        await _tap(tester, 'Cancel');
        expect(p.marks, isEmpty);
        expect(find.text('Door sensor'), findsOneWidget);
        expect(find.text("Couldn't reach the hub. Try again."), findsNothing);
        expect(results, isEmpty);
        await _tap(tester, 'Done');
        expect(find.text(willStop), findsOneWidget);
        await _tap(tester, 'Save anyway');
        expect(p.marks.single['sensor'], '0xk');
        // Its sensor only (the Door sensor row): left as a gate.
        expect(results, [GateSetupResult.leftAsGate]);
      });

      testWidgets('the question dismissed is Cancel', (tester) async {
        final p = port();
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: hook([], const GateMarkAskFirst('Gate')),
        );
        await learn(tester, p);
        expect(find.text(willStop), findsOneWidget);
        await tester.tapAt(const Offset(8, 8));
        await tester.pumpAndSettle();
        expect(find.text(willStop), findsNothing);
        expect(p.marks, isEmpty);
        expect(find.text('Door sensor'), findsOneWidget);
        expect(results, isEmpty);
      });

      testWidgets('Save anyway, then the save sent back through the PIN '
          'step: not asked again', (tester) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        // The hub has a PIN this phone hadn't heard of.
        final p = port()..markErrors.add(GateSetupError.pinExists);
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: hook(calls, const GateMarkAskFirst('Gate')),
        );
        await learn(tester, p);
        await _tap(tester, 'Save anyway');
        expect(p.marks.single['pin'], isNull);
        expect(find.text('Enter the gate PIN'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '2468');
        await tester.pump();
        await _tap(tester, 'Next');
        expect(find.text('Door sensor'), findsOneWidget);
        await learn(tester, p);
        expect(find.text(willStop), findsNothing);
        expect(calls, hasLength(1));
        expect(p.marks, hasLength(2));
        expect(p.marks.last['pin'], '2468');
        expect(results, [GateSetupResult.leftAsGate]);
      });

      testWidgets('once the line was shown, the sensor save asks nothing '
          '(an Engine before 3.17.0 still lists the gate)', (tester) async {
        final calls = <GateMarkKind>[];
        final p = port();
        final results = await _open(
          tester,
          p,
          existing: gate(input: GateInput.open),
          beforeMark: (kind, {required input, required sensor, buttons}) {
            calls.add(kind);
            // What a stale People state would answer for the sensor save.
            return kind == GateMarkKind.input
                ? const GateMarkTellAfter('Gate')
                : const GateMarkAskFirst('Gate');
          },
        );
        await _pressTwice(tester);
        await _tap(tester, 'Stopped or turned back');
        await _tap(tester, 'Next');
        await _tap(tester, 'OK');
        await learn(tester, p);
        expect(find.text(willStop), findsNothing);
        expect(calls, [GateMarkKind.input]);
        expect(p.marks, hasLength(2));
        expect(results, [GateSetupResult.saved]);
      });

      testWidgets('two taps on Done ask once', (tester) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        final p = port();
        await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: hook(calls, const GateMarkAskFirst('Gate')),
        );
        p.sensorNow = true;
        await _tap(tester, "It's fully closed");
        p.sensorFeed.add(false);
        await tester.pump();
        await tester.pump();
        await _tap(tester, "It's closed again");
        await tester.tap(find.text('Done'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text(willStop), findsOneWidget);
        expect(calls, hasLength(1));
      });

      testWidgets('a question that fails leaves Done working', (tester) async {
        var first = true;
        final p = port();
        final results = await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: (kind, {required input, required sensor, buttons}) {
            if (first) {
              first = false;
              throw StateError('no People state');
            }
            return const GateMarkProceed();
          },
        );
        p.sensorNow = true;
        await _tap(tester, "It's fully closed");
        p.sensorFeed.add(false);
        await tester.pump();
        await tester.pump();
        await _tap(tester, "It's closed again");
        // The save's own Future fails: caught here, not by the test.
        Object? failed;
        await runZonedGuarded(
          () => tester.tap(find.text('Done')),
          (e, _) => failed ??= e,
        );
        await tester.pumpAndSettle();
        expect(failed, isA<StateError>());
        expect(p.marks, isEmpty);
        await _tap(tester, 'Done');
        expect(p.marks, hasLength(1));
        expect(results, [GateSetupResult.leftAsGate]);
      });

      testWidgets('Cancel tells nothing: the next Done asks again', (
        tester,
      ) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        final p = port();
        await _open(
          tester,
          p,
          existing: gate(),
          start: GateSetupStart.sensor,
          beforeMark: hook(calls, const GateMarkAskFirst('Gate')),
        );
        await learn(tester, p);
        await _tap(tester, 'Cancel');
        await _tap(tester, 'Done');
        expect(find.text(willStop), findsOneWidget);
        expect(calls, hasLength(2));
      });

      testWidgets('Proceed: no line, no question', (tester) async {
        final calls = <(GateMarkKind, GateInput, String?)>[];
        final p = port();
        final results = await _open(
          tester,
          p,
          existing: gate(input: GateInput.open),
          beforeMark: hook(calls, const GateMarkProceed()),
        );
        await _pressTwice(tester);
        await _tap(tester, 'Stopped or turned back');
        await _tap(tester, 'Next');
        await learn(tester, p);
        expect(find.byType(AlertDialog), findsNothing);
        expect(calls.map((c) => c.$1), [
          GateMarkKind.input,
          GateMarkKind.sensor,
        ]);
        expect(p.marks, hasLength(2));
        expect(results, [GateSetupResult.saved]);
      });
    });
  });
}

/// A hub press that answers only when released.
class _SlowPressPort extends _FakePort {
  final release = Completer<bool>();

  @override
  Future<bool> press() {
    pressCount++;
    return release.future;
  }
}
