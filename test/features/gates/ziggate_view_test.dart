import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_pin.dart';
import 'package:zigdash/features/gates/gate_press_client.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/gates/ziggate_view.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'fake_hub.dart';

// Node: crypto.pbkdf2Sync('2468', salt, 20000, 32, 'sha256').
final _pinHash = GatePinHash.fromJson({
  'v': 1,
  'salt': 'AAECAwQFBgcICQoLDA0ODw==',
  'iter': 20000,
  'hash': 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=',
})!;

Widget _app(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
  theme: AppTheme.light(),
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

const _closed = GateTileView(GateChip.closed, GateAction.tap);
const _open = GateTileView(
  GateChip.open,
  GateAction.hold,
  GateWarning.mayClose,
);

/// A page with a button that asks to leave and records the answer.
class _Leaver extends StatefulWidget {
  const _Leaver(this.pin);
  final GatePinKnown pin;
  @override
  State<_Leaver> createState() => _LeaverState();
}

class _LeaverState extends State<_Leaver> {
  bool? left;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          final ok = await confirmLeaveZigGateView(context, widget.pin);
          setState(() => left = ok);
        },
        child: Text('leave ${left ?? '-'}'),
      ),
    ),
  );
}

Future<void> _tapDigits(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
}

/// Lets the real PIN checks (in an isolate) finish.
Future<void> _settleChecks(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
  }
}

void main() {
  // A phone screen (390 × 844 points).
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1170, 2532);
    view.devicePixelRatio = 3;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('one closed gate: a big Open gate presses that gate', (
    tester,
  ) async {
    int? pressed;
    await tester.pumpWidget(
      _app(
        ZigGateView(
          gates: const [(name: 'Gate', view: _closed)],
          homeOnline: true,
          onPress: (i) => pressed = i,
        ),
      ),
    );
    expect(find.text('Home online'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);
    expect(tester.getSize(find.byType(FilledButton)), const Size(240, 240));
    await tester.tap(find.text('Open gate'));
    expect(pressed, 0);
  });

  testWidgets('two gates: the second one holds, round, with its warning', (
    tester,
  ) async {
    int? held;
    await tester.pumpWidget(
      _app(
        ZigGateView(
          gates: const [
            (name: 'Main gate', view: _closed),
            (name: 'Pedestrian gate', view: _open),
          ],
          homeOnline: false,
          onHoldPress: (i) => held = i,
        ),
      ),
    );
    expect(find.text("Can't reach home"), findsOneWidget);
    expect(find.text('May stop or close the gate'), findsOneWidget);
    expect(tester.getSize(find.byType(GateHoldButton)), const Size(180, 180));
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await g.up();
    expect(held, 1);
  });

  testWidgets('More is the only other thing on the screen', (tester) async {
    var more = 0;
    await tester.pumpWidget(
      _app(
        ZigGateView(
          gates: const [(name: 'Gate', view: _closed)],
          homeOnline: true,
          onMore: () => more++,
        ),
      ),
    );
    await tester.tap(find.text('More'));
    expect(more, 1);
    expect(find.byType(AppBar), findsNothing);
  });

  testWidgets('the right PIN leaves the view at its 4th digit', (tester) async {
    await tester.pumpWidget(_app(_Leaver(GatePinSet(_pinHash))));
    await tester.tap(find.text('leave -'));
    await tester.pumpAndSettle();
    expect(find.text('Gate PIN'), findsOneWidget);
    await _tapDigits(tester, '2468');
    await _settleChecks(tester);
    await tester.pumpAndSettle();
    expect(find.text('leave true'), findsOneWidget);
  });

  testWidgets('a wrong PIN says so for 2 s and starts again; Cancel stays', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_Leaver(GatePinSet(_pinHash))));
    await tester.tap(find.text('leave -'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '123456');
    await _settleChecks(tester);
    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(find.bySemanticsLabel('0 digits entered'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Wrong PIN'), findsNothing);
    await _tapDigits(tester, '24');
    await tester.tap(find.byTooltip('Delete digit'));
    await tester.pump();
    expect(find.bySemanticsLabel('1 digit entered'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('leave false'), findsOneWidget);
  });

  testWidgets('no PIN on the Home: a plain confirm', (tester) async {
    await tester.pumpWidget(_app(const _Leaver(GatePinNone())));
    await tester.tap(find.text('leave -'));
    await tester.pumpAndSettle();
    expect(find.text('Leave the gate view?'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('leave true'), findsOneWidget);
  });

  testWidgets('a PIN this app cannot read keeps the view', (tester) async {
    await tester.pumpWidget(_app(const _Leaver(GatePinUnreadable())));
    await tester.tap(find.text('leave -'));
    await tester.pumpAndSettle();
    expect(find.text('Update ZigDash to leave this view'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('leave false'), findsOneWidget);
  });

  test('what the phone knows of the PIN', () {
    expect(GatePinKnown.fromJson(null), isA<GatePinUnknown>());
    expect(GatePinKnown.fromJson({'v': 1, 'none': true}), isA<GatePinNone>());
    expect(GatePinKnown.fromJson({'v': 1, 'iter': 'x'}), isA<GatePinUnknown>());
    expect(GatePinKnown.fromJson({'v': 2, 'x': 1}), isA<GatePinUnreadable>());
    expect(
      GatePinKnown.fromJson({
        'v': 1,
        'salt': 'AAECAwQFBgcICQoLDA0ODw==',
        'iter': 20000,
        'hash': 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=',
      }),
      isA<GatePinSet>(),
    );
  });

  testWidgets('Hebrew: the keypad keeps phone order', (tester) async {
    await tester.pumpWidget(
      _app(
        GatePinScreen(check: (_) async => false),
        locale: const Locale('he'),
      ),
    );
    expect(find.text('קוד השער'), findsOneWidget);
    expect(
      tester.getCenter(find.text('1')).dx,
      lessThan(tester.getCenter(find.text('3')).dx),
    );
  });

  testWidgets('a PIN not heard yet keeps the view', (tester) async {
    await tester.pumpWidget(_app(const _Leaver(GatePinUnknown())));
    await tester.tap(find.text('leave -'));
    await tester.pumpAndSettle();
    expect(
      find.text("Can't check the gate PIN yet. Try again at home."),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('leave false'), findsOneWidget);
  });

  testWidgets('fast typing during slow checks loses no digit', (tester) async {
    bool? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => GatePinScreen(
                    check: (pin) => Future.delayed(
                      const Duration(milliseconds: 300),
                      () => pin == '135790',
                    ),
                  ),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '135790');
    expect(find.bySemanticsLabel('6 digits entered'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('the round button ignores touches outside its circle', (
    tester,
  ) async {
    int? held;
    await tester.pumpWidget(
      _app(
        ZigGateView(
          gates: const [(name: 'Gate', view: _open)],
          homeOnline: true,
          onHoldPress: (i) => held = i,
        ),
      ),
    );
    final corner =
        tester.getTopLeft(find.byType(GateHoldButton)) + const Offset(6, 6);
    final g = await tester.startGesture(corner);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await g.up();
    expect(held, isNull);
  });

  testWidgets('a check that fails counts as wrong and never blocks', (
    tester,
  ) async {
    bool? result;
    var calls = 0;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => GatePinScreen(
                    check: (pin) async {
                      if (calls++ == 0) throw UnsupportedError('no isolate');
                      return pin == '12345';
                    },
                  ),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '12345');
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('Cancel during a correct check closes only the PIN screen', (
    tester,
  ) async {
    final results = <bool?>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              results.add(
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => GatePinScreen(
                      check: (pin) => Future.delayed(
                        const Duration(milliseconds: 300),
                        () => pin == '2468',
                      ),
                    ),
                  ),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '2468');
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(find.text('go'), findsOneWidget);
  });

  testWidgets('Back during a correct check closes only the PIN screen', (
    tester,
  ) async {
    final results = <bool?>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              results.add(
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => GatePinScreen(
                      check: (pin) => Future.delayed(
                        const Duration(milliseconds: 100),
                        () => pin == '2468',
                      ),
                    ),
                  ),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '2468');
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(results, [null]);
    expect(find.text('go'), findsOneWidget);
  });

  testWidgets('a check that never answers times out as wrong', (tester) async {
    bool? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => GatePinScreen(
                    check: (pin) => pin == '1234'
                        ? Completer<bool>().future
                        : Future.value(pin == '12345'),
                  ),
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '12345');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('a match while covered pops once the PIN screen is back', (
    tester,
  ) async {
    bool? result;
    late BuildContext pinContext;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (c) {
                    pinContext = c;
                    return GatePinScreen(
                      check: (pin) => Future.delayed(
                        const Duration(milliseconds: 300),
                        () => pin == '2468',
                      ),
                    );
                  },
                ),
              );
            },
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await _tapDigits(tester, '2468');
    showDialog<void>(
      context: pinContext,
      builder: (_) => const AlertDialog(title: Text('covering')),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('covering'), findsOneWidget);
    Navigator.of(pinContext).pop();
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  test('the real check runs through compute', () async {
    expect(await compute(_verifyForTest, '2468'), isTrue);
  });

  testWidgets('its buttons press through the Home\'s press client (C7)', (
    tester,
  ) async {
    final hub = FakeHub()
      ..answerPings(() => DateTime.now().millisecondsSinceEpoch);
    final client = GatePressClient(mgr: hub, phoneId: 'phone-a');
    addTearDown(() {
      client.dispose();
      hub.dispose();
    });
    const gates = [
      Gate(ieee: '0x01', name: 'Front'),
      Gate(ieee: '0x02', name: 'Back'),
    ];
    await tester.pumpWidget(
      _app(
        ZigGateView(
          gates: const [
            (name: 'Front', view: _closed),
            (name: 'Back', view: _open),
          ],
          homeOnline: true,
          onPress: (i) => client.press(gates[i], hold: false),
          onHoldPress: (i) => client.press(gates[i], hold: true),
        ),
      ),
    );
    await tester.tap(find.text('Open gate'));
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 1100));
    await hold.up();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(
      {for (final (t, b) in hub.published) t: b['expect']},
      {GateTopics.press('0x01'): 'closed', GateTopics.press('0x02'): 'any'},
    );
    // Nothing answers: the waits and the shown results end first.
    await tester.pump(const Duration(seconds: 20));
  });
}

bool _verifyForTest(String pin) => _pinHash.verify(pin);
