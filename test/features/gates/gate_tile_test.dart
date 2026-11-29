import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/l10n/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  GateTileView view, {
  VoidCallback? onPress,
  VoidCallback? onHoldPress,
  VoidCallback? onTurnOnEngine,
  Locale locale = const Locale('en'),
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 360,
        child: GateTile(
          name: 'Gate',
          view: view,
          onPress: onPress,
          onHoldPress: onHoldPress,
          onTurnOnEngine: onTurnOnEngine,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('closed: Open gate presses on one tap', (tester) async {
    var pressed = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.closed, GateAction.tap),
      onPress: () => pressed++,
    );
    expect(find.text('Closed'), findsOneWidget);
    await tester.tap(find.text('Open gate'));
    expect(pressed, 1);
  });

  testWidgets('open: a short press does nothing, a 1 s hold presses once', (
    tester,
  ) async {
    var held = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.open, GateAction.hold, GateWarning.mayClose),
      onHoldPress: () => held++,
    );
    expect(find.text('May stop or close the gate'), findsOneWidget);

    final short = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await short.up();
    await tester.pump(const Duration(seconds: 1));
    expect(held, 0);

    final long = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(); // the fill starts on the next frame
    await tester.pump(const Duration(milliseconds: 1001));
    await long.up();
    await tester.pump();
    expect(held, 1);
  });

  testWidgets('the hold button has a screen-reader label and long press', (
    tester,
  ) async {
    var held = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.open, GateAction.hold, GateWarning.mayClose),
      onHoldPress: () => held++,
    );
    final semantics = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label ==
                'Hold for 1 second to press. May stop or close the gate',
      ),
    );
    expect(semantics.properties.button, isTrue);
    semantics.properties.onLongPress!();
    expect(held, 1);
  });

  testWidgets('just pressed: the button is disabled', (tester) async {
    var pressed = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.opening, GateAction.pressed),
      onPress: () => pressed++,
    );
    await tester.tap(find.text('Pressed'));
    expect(pressed, 0);
    expect(find.text('Opening'), findsOneWidget);
  });

  testWidgets('presses off: only the chip, no button', (tester) async {
    await _pump(
      tester,
      const GateTileView(GateChip.updateEngine, GateAction.none),
    );
    expect(find.text('Update the Engine'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(GateHoldButton), findsNothing);
  });

  testWidgets('Engine off: Turn on the Engine', (tester) async {
    var turnedOn = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.engineOff, GateAction.turnOnEngine),
      onTurnOnEngine: () => turnedOn++,
    );
    await tester.tap(find.text('Turn on the Engine'));
    expect(turnedOn, 1);
  });

  testWidgets('Hebrew: the strings exist and lay out right to left', (
    tester,
  ) async {
    await _pump(
      tester,
      const GateTileView(GateChip.open, GateAction.hold, GateWarning.mayClose),
      locale: const Locale('he'),
    );
    expect(find.text('החזיקו ללחיצה'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(GateHoldButton))),
      TextDirection.rtl,
    );
  });

  test('every chip and warning has text in every locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      for (final c in GateChip.values) {
        expect(gateChipText(c, l10n), isNotEmpty, reason: '$locale $c');
      }
      for (final w in GateWarning.values) {
        expect(gateWarningText(w, l10n), isNotEmpty, reason: '$locale $w');
      }
    }
  });
}
