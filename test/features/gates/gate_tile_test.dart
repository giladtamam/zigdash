import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/core/theme/signal_colors.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/l10n/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  GateTileView view, {
  VoidCallback? onPress,
  VoidCallback? onHoldPress,
  VoidCallback? onOpenDetails,
  Locale locale = const Locale('en'),
  bool animations = true,
  Widget Function(Widget tile)? wrap,
  GatePressRun? run,
  num? pressSeconds,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: !animations),
      child: child!,
    ),
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: (wrap ?? (t) => t)(
        SizedBox(
          width: 360,
          child: GateTile(
            name: 'Gate',
            view: view,
            onPress: onPress,
            onHoldPress: onHoldPress,
            onOpenDetails: onOpenDetails,
            run: run,
            pressSeconds: pressSeconds,
          ),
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

  testWidgets('one tap: Press sends the hold\'s press on a tap, never the '
      'tap\'s, with the warning under it and in its label', (tester) async {
    var pressed = 0;
    var held = 0;
    await _pump(
      tester,
      const GateTileView(
        GateChip.noSensor,
        GateAction.tapPress,
        GateWarning.mayClose,
      ),
      onPress: () => pressed++,
      onHoldPress: () => held++,
    );
    expect(find.text('No sensor'), findsOneWidget);
    expect(find.text('Hold to press'), findsNothing);
    expect(find.text('Open gate'), findsNothing);
    expect(find.text('May stop or close the gate'), findsOneWidget);
    final label = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Press the gate. May stop or close the gate',
      ),
    );
    expect((label.properties.button, label.properties.enabled), (true, true));
    expect(label.properties.onTap, isNotNull);
    await tester.tap(find.text('Press'));
    expect((pressed, held), (0, 1));
  });

  testWidgets('one tap: nothing to press until the press client is up', (
    tester,
  ) async {
    await _pump(
      tester,
      const GateTileView(
        GateChip.noSensor,
        GateAction.tapPress,
        GateWarning.mayClose,
      ),
    );
    await tester.tap(find.text('Press'), warnIfMissed: false);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  const pressView = GateTileView(
    GateChip.noSensor,
    GateAction.tapPress,
    GateWarning.mayClose,
  );

  testWidgets('one tap, in a dashboard tile: a tap presses once; a long '
      "hold is the tile's, as on Open gate, and presses nothing", (
    tester,
  ) async {
    var held = 0;
    var options = 0;
    // As panel_tile.dart wraps every dashboard tile: options at 500 ms.
    await _pump(
      tester,
      pressView,
      onHoldPress: () => held++,
      wrap: (tile) =>
          GestureDetector(onLongPress: () => options++, child: tile),
    );
    await tester.tap(find.text('Press'));
    await tester.pumpAndSettle();
    expect((held, options), (1, 0));
    await tester.longPress(find.text('Press'));
    await tester.pumpAndSettle();
    expect((held, options), (1, 1));
  });

  testWidgets('one tap: Enter and Space each press once', (tester) async {
    var held = 0;
    await _pump(tester, pressView, onHoldPress: () => held++);
    Focus.of(tester.element(find.text('Press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(held, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(held, 2);
  });

  testWidgets('one tap: the button is its own screen-reader node under a '
      "chip, as on the gate's page, and a semantic tap presses once", (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var held = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Card(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No sensor'),
                GateActionButton(view: pressView, onHoldPress: () => held++),
              ],
            ),
          ),
        ),
      ),
    );
    // The whole label and nothing of the chip: not merged with it.
    final node = find.bySemanticsLabel(
      'Press the gate. May stop or close the gate',
    );
    expect(node, findsOneWidget);
    expect(tester.getSemantics(node).rect.height, 56);
    tester.semantics.tap(
      find.semantics.byLabel('Press the gate. May stop or close the gate'),
    );
    await tester.pump();
    expect(held, 1);
    handle.dispose();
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
                'Long-press to press the gate. May stop or close the gate',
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

  testWidgets("presses off: Can't reach the gate, no button, whatever the "
      'cause', (tester) async {
    for (final cause in [null, ...GateCause.values]) {
      await _pump(
        tester,
        GateTileView(GateChip.cantReachGate, GateAction.none, null, cause),
      );
      expect(find.text("Can't reach the gate"), findsOneWidget);
      expect(find.byType(ButtonStyleButton), findsNothing);
      expect(find.byType(GateHoldButton), findsNothing);
      expect(find.textContaining('Engine'), findsNothing);
    }
  });

  testWidgets('every chip and the warning read without hub words', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final c in GateChip.values) {
      expect(gateChipText(c, l10n), isNot(contains('Engine')));
    }
    expect(
      gateWarningText(GateWarning.mayClose, l10n),
      'May stop or close the gate',
    );
    expect(gateChipText(GateChip.unknown, l10n), 'Unknown');
    expect(gateChipText(GateChip.notPressed, l10n), 'Not pressed');
    expect(gateChipText(GateChip.notResponding, l10n), 'Not responding');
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

  const openView = GateTileView(
    GateChip.open,
    GateAction.hold,
    GateWarning.mayClose,
  );

  testWidgets('"Remove animations" does not shorten the hold', (tester) async {
    var held = 0;
    await _pump(tester, openView, onHoldPress: () => held++, animations: false);
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(held, 0);
    await tester.pump(const Duration(milliseconds: 500));
    await g.up();
    expect(held, 1);
  });

  testWidgets('scrolling across the button does not press', (tester) async {
    var held = 0;
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) => ListView(children: [tile, const SizedBox(height: 2000)]),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    for (var i = 0; i < 11; i++) {
      await g.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(held, 0);
  });

  testWidgets('in a dashboard tile, a 1 s hold presses and never opens the '
      "tile's options", (tester) async {
    var held = 0;
    var options = 0;
    // As panel_tile.dart wraps every dashboard tile: options at 500 ms.
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) =>
          GestureDetector(onLongPress: () => options++, child: tile),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(options, 0);
    await tester.pump(const Duration(milliseconds: 500));
    await g.up();
    await tester.pumpAndSettle();
    expect(held, 1);
    expect(options, 0);
    // Off the button, the tile's long press still opens its options.
    await tester.longPress(find.text('Gate'));
    expect(options, 1);
    expect(held, 1);
  });

  testWidgets('a drag that starts on the button still scrolls the page', (
    tester,
  ) async {
    var held = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) => ListView(
        controller: scroll,
        children: [
          GestureDetector(onLongPress: () {}, child: tile),
          const SizedBox(height: 2000),
        ],
      ),
    );
    await tester.drag(find.text('Hold to press'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(held, 0);
  });

  testWidgets('in a tile, a finger that rests briefly and then drags still '
      'scrolls', (tester) async {
    var held = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) => ListView(
        controller: scroll,
        children: [
          GestureDetector(onLongPress: () {}, child: tile),
          const SizedBox(height: 2000),
        ],
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(held, 0);
  });

  testWidgets('in a tile, moving after the hold has the touch cancels it', (
    tester,
  ) async {
    var held = 0;
    var options = 0;
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) =>
          GestureDetector(onLongPress: () => options++, child: tile),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 450));
    await g.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 1100));
    await g.up();
    await tester.pumpAndSettle();
    expect(held, 0);
    expect(options, 0);
  });

  testWidgets("in a tile, a disabled hold button still opens the tile's "
      'options', (tester) async {
    var options = 0;
    await _pump(
      tester,
      openView,
      wrap: (tile) =>
          GestureDetector(onLongPress: () => options++, child: tile),
    );
    await tester.longPress(find.text('Hold to press'));
    expect(options, 1);
  });

  testWidgets("in a tile, a second finger doesn't let the tile's options "
      'take the hold', (tester) async {
    var held = 0;
    var options = 0;
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      wrap: (tile) =>
          GestureDetector(onLongPress: () => options++, child: tile),
    );
    final at = tester.getCenter(find.text('Hold to press'));
    final first = await tester.startGesture(at, pointer: 1);
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(at, pointer: 2);
    await tester.pump(const Duration(milliseconds: 1100));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(options, 0);
    expect(held, 1);
  });

  testWidgets('a scroll that takes the touch ends the hold, so a key hold '
      'still presses after it', (tester) async {
    var held = 0;
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      // Android's touch slop, smaller than the hold's own.
      wrap: (tile) => Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: const DeviceGestureSettings(touchSlop: 8),
          ),
          child: ListView(children: [tile, const SizedBox(height: 2000)]),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveBy(const Offset(0, -12));
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveBy(const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 1200));
    await g.up();
    await tester.pumpAndSettle();
    expect(held, 0);
    Focus.of(tester.element(find.text('Hold to press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 1001));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(held, 1);
  });

  testWidgets('on the gate page (no tile around it), a finger that rests and '
      'then drags still scrolls', (tester) async {
    var held = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              GateActionButton(view: openView, onHoldPress: () => held++),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(held, 0);
  });

  testWidgets('a tap or a hold on the button never opens the details', (
    tester,
  ) async {
    var held = 0;
    var details = 0;
    await _pump(
      tester,
      openView,
      onHoldPress: () => held++,
      onOpenDetails: () => details++,
    );
    expect(find.byKey(const Key('gate-tile-opens')), findsOneWidget);
    await tester.tap(find.text('Hold to press'));
    await tester.pump(const Duration(seconds: 1));
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 1100));
    await g.up();
    await tester.pumpAndSettle();
    expect(held, 1);
    expect(details, 0);
    await tester.tap(find.text('Gate'));
    expect(details, 1);
  });

  testWidgets('holding Space for 1 s presses; a short press does not', (
    tester,
  ) async {
    var held = 0;
    await _pump(tester, openView, onHoldPress: () => held++);
    Focus.of(tester.element(find.text('Hold to press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 1));
    expect(held, 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 1001));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(held, 1);
  });

  testWidgets('a key hold ends when focus leaves the button', (tester) async {
    var held = 0;
    await _pump(tester, openView, onHoldPress: () => held++);
    Focus.of(tester.element(find.text('Hold to press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 100));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(held, 0);
  });

  testWidgets('a tap on a disabled button does not open the details', (
    tester,
  ) async {
    var details = 0;
    await _pump(
      tester,
      const GateTileView(GateChip.opening, GateAction.pressed),
      onOpenDetails: () => details++,
    );
    await tester.tap(find.text('Pressed'));
    await tester.pump();
    expect(details, 0);
  });

  testWidgets('a touch hold and a key hold at once press only once', (
    tester,
  ) async {
    var held = 0;
    await _pump(tester, openView, onHoldPress: () => held++);
    Focus.of(tester.element(find.text('Hold to press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await g.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(held, 1);
  });

  testWidgets('holding the button never ripples the tile', (tester) async {
    await _pump(tester, openView, onHoldPress: () {}, onOpenDetails: () {});
    final g = await tester.startGesture(
      tester.getCenter(find.text('Hold to press')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // The ink of every Material above the button (the tile's Card).
    final ink = Material.of(tester.element(find.text('Hold to press')));
    final splashes = ((ink as dynamic).debugInkFeatures as List?)?.length ?? 0;
    expect(splashes, 0);
    await g.up();
  });

  testWidgets('the app going to the background cancels a hold', (tester) async {
    var held = 0;
    await _pump(tester, openView, onHoldPress: () => held++);
    Focus.of(tester.element(find.text('Hold to press'))).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 100));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 1200));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(held, 0);
  });

  testWidgets('a tap on the disabled Pressed button never ripples the tile', (
    tester,
  ) async {
    await _pump(
      tester,
      const GateTileView(GateChip.opening, GateAction.pressed),
      onOpenDetails: () {},
    );
    final g = await tester.startGesture(tester.getCenter(find.text('Pressed')));
    await tester.pump(const Duration(milliseconds: 300));
    final ink = Material.of(tester.element(find.byType(FilledButton)));
    final card = Material.of(tester.element(find.text('Gate')));
    for (final m in {ink, card}) {
      expect(((m as dynamic).debugInkFeatures as List?)?.length ?? 0, 0);
    }
    await g.up();
  });

  group('the header, in a dashboard grid row', () {
    // As panel_grid.dart's _GridRow: rows sized by IntrinsicHeight.
    Future<void> pumpAt(
      WidgetTester tester,
      double width, {
      String name = 'Front gate',
      GateTileView view = openView,
      double textScale = 1,
      Locale locale = const Locale('en'),
      // As on a dashboard, where every gate tile's header opens its page.
      bool opens = true,
    }) => tester.pumpWidget(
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
        home: Scaffold(
          body: SingleChildScrollView(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: width,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 118),
                      child: GateTile(
                        name: name,
                        view: view,
                        onHoldPress: () {},
                        onOpenDetails: opens ? () {} : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Rect card(WidgetTester tester) => tester.getRect(find.byType(GateTile));

    testWidgets('half a phone: the chip goes under the name, and the whole '
        'tile fits its row', (tester) async {
      await pumpAt(tester, 185);
      expect(tester.takeException(), isNull);
      final title = find.text('Front gate');
      final chip = find.text('Open');
      expect(
        tester.getTopLeft(chip).dy,
        greaterThan(tester.getBottomLeft(title).dy),
      );
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
      // The row is as tall as the tile asks: the warning line and the hold
      // button end inside it.
      final warning = find.text('May stop or close the gate');
      expect(
        tester.getBottomLeft(warning).dy,
        lessThanOrEqualTo(card(tester).bottom),
      );
      expect(
        tester.getRect(find.byType(GateHoldButton)).bottom,
        lessThanOrEqualTo(card(tester).bottom),
      );
    });

    testWidgets('a wide tile: name, chip and arrow on one row, the chip '
        'at the end before the arrow', (tester) async {
      await pumpAt(tester, 400, name: 'Gate');
      expect(tester.takeException(), isNull);
      final name = tester.getCenter(find.text('Gate')).dy;
      expect(
        tester.getCenter(find.text('Open')).dy,
        moreOrLessEquals(name, epsilon: 6),
      );
      final chip = tester.getRect(find.byType(GateChipLabel));
      final arrow = tester.getRect(find.byKey(const Key('gate-tile-opens')));
      expect(arrow.left - chip.right, inInclusiveRange(0, 12));
      expect(card(tester).right - arrow.right, lessThan(40));
      expect(arrow.center.dy, moreOrLessEquals(name, epsilon: 6));
    });

    testWidgets('a tile that opens nothing: the chip at the very end', (
      tester,
    ) async {
      await pumpAt(tester, 400, name: 'Gate', opens: false);
      expect(find.byKey(const Key('gate-tile-opens')), findsNothing);
      final chip = tester.getRect(find.byType(GateChipLabel));
      expect(card(tester).right - chip.right, lessThan(40));
    });

    testWidgets('Hebrew: the name at the right, the chip and then the arrow '
        'at the left end', (tester) async {
      await pumpAt(tester, 400, name: 'Gate', locale: const Locale('he'));
      expect(tester.takeException(), isNull);
      final chip = tester.getRect(find.byType(GateChipLabel));
      final arrow = tester.getRect(find.byKey(const Key('gate-tile-opens')));
      expect(chip.left - arrow.right, inInclusiveRange(0, 12));
      expect(arrow.left - card(tester).left, lessThan(40));
      expect(
        tester.getRect(find.text('Gate')).right,
        greaterThan(card(tester).center.dx),
      );
    });

    for (final scale in [1.0, 1.6]) {
      testWidgets('half a phone with a long chip (text $scale): it wraps '
          'inside its pill, centred, the arrow beside it', (tester) async {
        await pumpAt(
          tester,
          185,
          textScale: scale,
          view: const GateTileView(
            GateChip.cantReachGate,
            GateAction.none,
            null,
          ),
        );
        expect(tester.takeException(), isNull);
        final text = find.text("Can't reach the gate");
        expect(
          tester.renderObject<RenderParagraph>(text).textAlign,
          TextAlign.center,
        );
        final pill = tester.getRect(find.byType(GateChipLabel));
        expect(pill.right, lessThanOrEqualTo(card(tester).right));
        final arrow = tester.getRect(
          find.byKey(const Key('gate-tile-opens')),
        );
        expect(arrow.left - pill.right, inInclusiveRange(0, 12));
        expect(arrow.right, lessThanOrEqualTo(card(tester).right));
        expect(arrow.center.dy, moreOrLessEquals(pill.center.dy, epsilon: 2));
      });
    }

    testWidgets('Hebrew on half a phone: the chip under the name at the '
        'right, the arrow just left of it', (tester) async {
      await pumpAt(tester, 185, locale: const Locale('he'));
      expect(tester.takeException(), isNull);
      final name = tester.getRect(find.text('Front gate'));
      final chip = tester.getRect(find.byType(GateChipLabel));
      final arrow = tester.getRect(find.byKey(const Key('gate-tile-opens')));
      expect(chip.top, greaterThan(name.bottom));
      expect(chip.left - arrow.right, inInclusiveRange(0, 12));
      expect(arrow.center.dy, moreOrLessEquals(chip.center.dy, epsilon: 2));
      expect(card(tester).right - chip.right, lessThan(40));
    });

    testWidgets('large text with a long chip: the chip moves down, the name '
        'stays whole', (tester) async {
      await pumpAt(
        tester,
        400,
        name: 'Gate',
        textScale: 1.6,
        view: const GateTileView(GateChip.cantReachGate, GateAction.none, null),
      );
      expect(tester.takeException(), isNull);
      final title = find.text('Gate');
      expect(
        tester.getTopLeft(find.text("Can't reach the gate")).dy,
        greaterThan(tester.getBottomLeft(title).dy),
      );
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('half a phone with large text: the arrow stays with the '
        'chip, never alone on a line', (tester) async {
      await pumpAt(tester, 185, textScale: 1.6);
      expect(tester.takeException(), isNull);
      final name = tester.getRect(find.text('Front gate'));
      final chip = tester.getRect(find.byType(GateChipLabel));
      final arrow = tester.getRect(find.byKey(const Key('gate-tile-opens')));
      // The chip went under the name, the arrow right after it on its line.
      expect(chip.top, greaterThan(name.bottom));
      expect(arrow.left - chip.right, inInclusiveRange(0, 12));
      expect(arrow.center.dy, moreOrLessEquals(chip.center.dy, epsilon: 2));
      expect(arrow.right, lessThanOrEqualTo(card(tester).right));
      // The tile still fits its row.
      expect(
        tester.getRect(find.byType(GateHoldButton)).bottom,
        lessThanOrEqualTo(card(tester).bottom),
      );
    });

    testWidgets('the arrow takes no room from the name: the same width as '
        'with no arrow', (tester) async {
      double nameRoom() => tester
          .renderObject<RenderParagraph>(find.text('Front gate'))
          .constraints
          .maxWidth;
      await pumpAt(tester, 185, opens: false);
      final without = nameRoom();
      await pumpAt(tester, 185);
      expect(find.byKey(const Key('gate-tile-opens')), findsOneWidget);
      expect(nameRoom(), without);
    });
  });

  group('the arrow on the header (people-navigation.md, change 8)', () {
    const arrow = Key('gate-tile-opens');

    testWidgets('a header that opens something shows it, and a tap on it '
        'opens', (tester) async {
      var details = 0;
      await _pump(
        tester,
        openView,
        onHoldPress: () {},
        onOpenDetails: () => details++,
      );
      expect(find.byKey(arrow), findsOneWidget);
      await tester.tap(find.byKey(arrow));
      expect(details, 1);
    });

    testWidgets('nothing to open: no arrow', (tester) async {
      await _pump(tester, openView, onHoldPress: () {});
      expect(find.byKey(arrow), findsNothing);
    });

    testWidgets('Hebrew: at the left end, pointing left', (tester) async {
      await _pump(
        tester,
        openView,
        onHoldPress: () {},
        onOpenDetails: () {},
        locale: const Locale('he'),
      );
      final card = tester.getRect(find.byType(GateTile));
      final at = tester.getRect(find.byKey(arrow));
      expect(at.left - card.left, lessThan(40));
      expect(
        at.right,
        lessThanOrEqualTo(tester.getRect(find.byType(GateChipLabel)).left),
      );
      // The chevron flips with the text direction.
      expect(
        find.descendant(
          of: find.byKey(arrow),
          matching: find.byType(Transform),
        ),
        findsOneWidget,
      );
    });
  });

  group('the press you can see (gate-polish.md §2)', () {
    const pressing = GateTileView(GateChip.closed, GateAction.pressing);
    const pressed = GateTileView(GateChip.opening, GateAction.pressed);
    final line = find.byKey(const Key('gate-press-line'));
    final glow = find.byKey(const Key('gate-press-glow'));
    // The client's clock (GatePressClient.now), moved by hand.
    var clock = Duration.zero;
    GatePressRun runAt(Duration at, {bool late = false}) =>
        (at: at, now: () => clock, late: late);
    setUp(() => clock = Duration.zero);
    // An animation ends at the first frame after its time (a frame exactly
    // at its end still draws it), as on a phone, 16 ms later.
    const frame = Duration(milliseconds: 16);

    double lineDone(WidgetTester tester) =>
        tester.getSize(line).width /
        tester.getSize(find.byType(FilledButton)).width;
    double opacityOf(WidgetTester tester, Finder f) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: f, matching: find.byType(AnimatedOpacity)).first,
        )
        .opacity;
    // The glow fades by its shadow's own colour (no opacity over a blur).
    double glowAlpha(WidgetTester tester) =>
        (tester.widget<DecoratedBox>(glow).decoration as BoxDecoration)
            .boxShadow!
            .single
            .color
            .a;
    Material fill(WidgetTester tester) => tester.widget<Material>(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(Material),
      ),
    );

    testWidgets('Pressing… stays grey with no tick; on the ok the fill turns '
        'the action colour at once, with a tick, and the label follows', (
      tester,
    ) async {
      await _pump(tester, pressing);
      final roles = SignalColors.of(tester.element(find.byType(GateTile)));
      expect(find.text('Pressing…'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(fill(tester).color, isNot(roles.active));

      await _pump(tester, pressed);
      expect(find.text('Pressed'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(fill(tester).color, roles.active);
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        DefaultTextStyle.of(tester.element(find.text('Pressed'))).style.color,
        roles.onActive,
      );
      // No run (a press from another phone, or the page's): no line.
      expect(line, findsNothing);
      expect(glow, findsNothing);
    });

    testWidgets("a relay's press: a line along the bottom edge for its press "
        'time, then the line and the glow fade out', (tester) async {
      await _pump(tester, pressed, run: runAt(Duration.zero), pressSeconds: 1);
      expect(lineDone(tester), 0);
      expect(glowAlpha(tester), closeTo(0.4, 0.001));

      await tester.pump(const Duration(milliseconds: 500));
      expect(lineDone(tester), closeTo(0.5, 0.01));
      final button = tester.getRect(find.byType(FilledButton));
      final drawn = tester.getRect(line);
      expect(drawn.height, 3);
      expect(drawn.bottom, button.bottom);
      expect(drawn.left, button.left);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(frame);
      expect(lineDone(tester), 1);
      expect(opacityOf(tester, line), 0);

      // Half way through the fade the glow is half as strong.
      await tester.pump(const Duration(milliseconds: 150));
      expect(glowAlpha(tester), closeTo(0.2, 0.01));

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(frame);
      expect(line, findsNothing);
      expect(glow, findsNothing);
      expect(find.text('Pressed'), findsOneWidget);
    });

    testWidgets('built 0.4 s after the press (the page opened then): the line '
        'starts at 40 % and ends on time', (tester) async {
      clock = const Duration(milliseconds: 400);
      await _pump(tester, pressed, run: runAt(Duration.zero), pressSeconds: 1);
      expect(lineDone(tester), closeTo(0.4, 0.01));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(frame);
      expect(opacityOf(tester, line), 0);
    });

    testWidgets('the same press built again does not start the line again; '
        'a new press does', (tester) async {
      await _pump(tester, pressed, run: runAt(Duration.zero), pressSeconds: 1);
      await tester.pump(const Duration(milliseconds: 500));
      clock = const Duration(milliseconds: 500);
      await _pump(tester, pressed, run: runAt(Duration.zero), pressSeconds: 1);
      expect(lineDone(tester), closeTo(0.5, 0.01));

      await _pump(
        tester,
        pressed,
        run: runAt(const Duration(milliseconds: 500)),
        pressSeconds: 1,
      );
      expect(lineDone(tester), 0);
      expect(opacityOf(tester, line), 1);
    });

    testWidgets('under a page (tickers off) the line waits; back on, it is '
        'where the clock says, and it still ends on time', (tester) async {
      var tickers = false;
      Widget wrap(Widget tile) => TickerMode(enabled: tickers, child: tile);
      await _pump(
        tester,
        pressed,
        wrap: wrap,
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      await tester.pump(const Duration(milliseconds: 600));
      clock = const Duration(milliseconds: 600);
      tickers = true;
      await _pump(
        tester,
        pressed,
        wrap: wrap,
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      expect(lineDone(tester), closeTo(0.6, 0.01));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(frame);
      expect(opacityOf(tester, line), 0);
    });

    testWidgets('back after the line would have ended: no line, no glow, '
        'nothing fades', (tester) async {
      var tickers = false;
      Widget wrap(Widget tile) => TickerMode(enabled: tickers, child: tile);
      await _pump(
        tester,
        pressed,
        wrap: wrap,
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      await tester.pump(const Duration(milliseconds: 1500));
      clock = const Duration(milliseconds: 1500);
      tickers = true;
      await _pump(
        tester,
        pressed,
        wrap: wrap,
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      expect(line, findsNothing);
      expect(glow, findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      expect(line, findsNothing);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('an ok that came after "no answer": the tick, no line, no '
        'glow (the relay was done long ago)', (tester) async {
      await _pump(
        tester,
        pressed,
        run: runAt(Duration.zero, late: true),
        pressSeconds: 1,
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(line, findsNothing);
      expect(glow, findsNothing);
    });

    testWidgets('a controller (no press time): the tick, no line', (
      tester,
    ) async {
      await _pump(tester, pressed, run: runAt(Duration.zero));
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(line, findsNothing);
      expect(glow, findsNothing);
    });

    testWidgets('animations off: the tick and the colour, no line, no glow', (
      tester,
    ) async {
      await _pump(
        tester,
        pressed,
        animations: false,
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      final roles = SignalColors.of(tester.element(find.byType(GateTile)));
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(fill(tester).color, roles.active);
      expect(line, findsNothing);
      expect(glow, findsNothing);
    });

    testWidgets('Hebrew: the line runs from the right', (tester) async {
      await _pump(
        tester,
        pressed,
        locale: const Locale('he'),
        run: runAt(Duration.zero),
        pressSeconds: 1,
      );
      await tester.pump(const Duration(milliseconds: 500));
      final button = tester.getRect(find.byType(FilledButton));
      final drawn = tester.getRect(line);
      expect(drawn.right, button.right);
      expect(drawn.left, closeTo(button.center.dx, 1));
    });

    testWidgets("the header is read once when a press's outcome comes, not "
        'while it is on its way', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, pressing, onOpenDetails: () {});
      expect(
        tester.getSemantics(find.text('Gate')),
        isSemantics(isButton: true, isLiveRegion: false),
      );
      await _pump(tester, pressed.asOutcome, onOpenDetails: () {});
      expect(
        tester.getSemantics(find.text('Gate')),
        isSemantics(
          label: 'Gate\nOpening',
          isButton: true,
          isLiveRegion: true,
        ),
      );
      semantics.dispose();
    });

    // TalkBack keeps its focus on a node only while that node lives. One
    // that went with the tap's button sent the focus to the gate's name on
    // a phone, which read the outcome a second time.
    group('the button keeps one screen-reader node through a press', () {
      const mayClose = 'May stop or close the gate';

      // The node a phone's screen reader gets: a merged node goes to it as
      // the node it is merged into, with the label and actions under it.
      SemanticsFinder readerNode(String label) => find.semantics.byPredicate(
        (node) =>
            !node.isMergedIntoParent && node.getSemanticsData().label == label,
      );

      Future<int> nodeAfter(
        WidgetTester tester,
        GateTileView view,
        String label,
      ) async {
        await _pump(
          tester,
          view,
          onPress: () {},
          onHoldPress: () {},
          onOpenDetails: () {},
          run: view.action == GateAction.pressed ? runAt(Duration.zero) : null,
          pressSeconds: 1,
        );
        final nodes = readerNode(label).evaluate();
        expect(nodes, hasLength(1), reason: label);
        return nodes.single.id;
      }

      testWidgets('Open gate, Pressing…, Pressed (with its line), Open gate', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final id = await nodeAfter(
          tester,
          const GateTileView(GateChip.closed, GateAction.tap),
          'Open gate',
        );
        expect(await nodeAfter(tester, pressing, 'Pressing…'), id);
        expect(await nodeAfter(tester, pressed.asOutcome, 'Pressed'), id);
        expect(line, findsOneWidget);
        expect(
          await nodeAfter(
            tester,
            const GateTileView(GateChip.closed, GateAction.tap),
            'Open gate',
          ),
          id,
        );
        semantics.dispose();
      });

      testWidgets('Open gate, Pressing…, Try again', (tester) async {
        final semantics = tester.ensureSemantics();
        final id = await nodeAfter(
          tester,
          const GateTileView(GateChip.open, GateAction.tap),
          'Open gate',
        );
        expect(await nodeAfter(tester, pressing, 'Pressing…'), id);
        expect(
          await nodeAfter(
            tester,
            const GateTileView(
              GateChip.notPressed,
              GateAction.tryAgain,
            ).asOutcome,
            'Try again',
          ),
          id,
        );
        semantics.dispose();
      });

      testWidgets('one tap: Press, Pressing…, Pressed, Press', (tester) async {
        final semantics = tester.ensureSemantics();
        const press = 'Press the gate. $mayClose';
        final id = await nodeAfter(tester, pressView, press);
        expect(await nodeAfter(tester, pressing, 'Pressing…'), id);
        expect(
          await nodeAfter(
            tester,
            const GateTileView(GateChip.pressed, GateAction.pressed).asOutcome,
            'Pressed',
          ),
          id,
        );
        expect(await nodeAfter(tester, pressView, press), id);
        semantics.dispose();
      });

      testWidgets('the hold: Hold, Pressing…, Pressed, Hold', (tester) async {
        final semantics = tester.ensureSemantics();
        const hold = 'Long-press to press the gate. $mayClose';
        const holdView = GateTileView(
          GateChip.noSensor,
          GateAction.hold,
          GateWarning.mayClose,
        );
        final id = await nodeAfter(tester, holdView, hold);
        expect(await nodeAfter(tester, pressing, 'Pressing…'), id);
        expect(
          await nodeAfter(
            tester,
            const GateTileView(GateChip.pressed, GateAction.pressed).asOutcome,
            'Pressed',
          ),
          id,
        );
        expect(await nodeAfter(tester, holdView, hold), id);
        semantics.dispose();
      });

      testWidgets('the one node still presses: an enabled button on Open '
          'gate, Try again and Press (a tap) and on the hold (a long press); '
          "a disabled one on Pressing… and Pressed", (tester) async {
        final semantics = tester.ensureSemantics();
        var taps = 0;
        var held = 0;
        Future<void> pump(GateTileView view) => _pump(
          tester,
          view,
          onPress: () => taps++,
          onHoldPress: () => held++,
        );
        Matcher enabledButton({bool tap = false, bool longPress = false}) =>
            isSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: tap,
              hasLongPressAction: longPress,
            );

        await pump(const GateTileView(GateChip.closed, GateAction.tap));
        expect(
          readerNode('Open gate').evaluate().single,
          enabledButton(tap: true),
        );
        tester.semantics.tap(readerNode('Open gate'));
        expect(taps, 1);

        await pump(
          const GateTileView(GateChip.notPressed, GateAction.tryAgain),
        );
        expect(
          readerNode('Try again').evaluate().single,
          enabledButton(tap: true),
        );
        tester.semantics.tap(readerNode('Try again'));
        expect(taps, 2);

        await pump(pressView);
        const press = 'Press the gate. $mayClose';
        expect(readerNode(press).evaluate().single, enabledButton(tap: true));
        tester.semantics.tap(readerNode(press));
        expect(held, 1);

        await pump(
          const GateTileView(
            GateChip.noSensor,
            GateAction.hold,
            GateWarning.mayClose,
          ),
        );
        const hold = 'Long-press to press the gate. $mayClose';
        expect(
          readerNode(hold).evaluate().single,
          enabledButton(longPress: true),
        );
        tester.semantics.longPress(readerNode(hold));
        expect(held, 2);
        expect(taps, 2);

        for (final (view, label) in [
          (pressing, 'Pressing…'),
          (pressed, 'Pressed'),
        ]) {
          await pump(view);
          expect(
            readerNode(label).evaluate().single,
            isSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: false,
              hasTapAction: false,
              hasLongPressAction: false,
            ),
          );
        }
        semantics.dispose();
      });
    });
  });
}
