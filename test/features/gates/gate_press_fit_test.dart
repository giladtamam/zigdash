import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/panels/models/grid_layout.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'gate_fonts.dart';

/// The width the dashboard gives a small tile on a 360 dp phone
/// (panel_grid.dart): two columns below text scale 1.6.
double _tileWidth(double textScale) {
  const screen = 360.0;
  final columns = gridColumns(screen, textScale: textScale);
  return (screen - 16 - (columns - 1) * 8) / columns;
}

/// How much smaller than its style [text] is drawn (1 = full size).
double _drawnScale(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final drawn = paragraph.localToGlobal(Offset(paragraph.size.width, 0)).dx -
      paragraph.localToGlobal(Offset.zero).dx;
  return drawn.abs() / paragraph.size.width;
}

void main() {
  setUpAll(loadAppFonts);

  // gate-polish.md §2: from the tap to Pressed the button keeps its 56 dp,
  // so no tile moves, and a press's words are drawn whole on one line.
  for (final locale in AppLocalizations.supportedLocales) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('${locale.languageCode} at $scale: 56 dp, whole words', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final l10n = lookupAppLocalizations(locale);
        final width = _tileWidth(scale);
        for (final (view, word, press) in [
          (
            const GateTileView(GateChip.closed, GateAction.tap),
            l10n.gateActionOpen,
            false,
          ),
          (
            const GateTileView(GateChip.closed, GateAction.pressing),
            l10n.gateActionPressing,
            true,
          ),
          (
            const GateTileView(GateChip.opening, GateAction.pressed).asOutcome,
            l10n.gateActionPressed,
            true,
          ),
          (
            const GateTileView(
              GateChip.notPressed,
              GateAction.tryAgain,
            ).asOutcome,
            l10n.gateActionTryAgain,
            false,
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: GateTile(name: 'Gate', view: view, onPress: () {}),
                  ),
                ),
              ),
            ),
          );
          final what = '${view.action} "$word" in $width dp';
          expect(
            tester.getSize(find.byType(FilledButton)).height,
            56,
            reason: what,
          );
          expect(tester.takeException(), isNull, reason: what);
          if (!press) continue;
          // One line: the paragraph is one line high.
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(word),
          );
          final line = paragraph.text.style!.fontSize! * scale * 1.43;
          expect(paragraph.size.height, lessThan(line * 1.5), reason: what);
          expect(paragraph.didExceedMaxLines, isFalse, reason: what);
          // A long word in large text may be drawn a little smaller, but
          // never noticeably smaller than at the phone's normal text size
          // (French "Appui en cours…" is the longest: 98 %).
          expect(
            _drawnScale(tester, find.text(word)) * scale,
            greaterThanOrEqualTo(0.95),
            reason: '$what is drawn too small',
          );
          // From text size 1.6 the dashboard has one column: room for the
          // label at its full size.
          if (scale >= 1.6) {
            expect(
              _drawnScale(tester, find.text(word)),
              closeTo(1, 0.001),
              reason: '$what is drawn smaller in a one-column tile',
            );
          }
        }
      });
    }
  }
}
