import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gate_page.dart';
import 'package:zigdash/features/gates/gate_page_rows.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'gate_fonts.dart';

/// The gate page's cards on a 360 dp phone: the page keeps 16 dp at each
/// side (gate_page.dart).
const _cardWidth = 360.0 - 2 * 16;

const _battery = Key('battery');
const _history = Key('history');

final _now = DateTime(2026, 12, 18, 18, 30);

/// A paragraph laid out narrower than its longest word broke that word.
List<String> _brokenWords(WidgetTester tester, Key row) => [
  for (final e in find
      .descendant(of: find.byKey(row), matching: find.byType(RichText))
      .evaluate())
    if (e.renderObject case final RenderParagraph p
        when p.size.width + 0.5 < p.getMinIntrinsicWidth(double.infinity))
      p.text.toPlainText(),
];

Future<void> _pump(WidgetTester tester, Locale locale, double scale) async {
  tester.view.physicalSize = const Size(360, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: _cardWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: GateBatteryRow(key: _battery, onTap: () {}),
                ),
                GateHistoryCard(
                  GateHistoryRow(
                    GateHistoryKind.history,
                    GateRow(
                      GateRowKind.leftOpen,
                      DateTime(2026, 12, 18, 18, 20),
                    ),
                  ),
                  key: _history,
                  now: _now,
                  today: 12,
                  onOpen: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadAppFonts);

  // gate-polish.md §3, §4: "Battery low" and "12 today" never break a word
  // of their row, in any language or text size: a chip that doesn't fit
  // beside its title goes under it.
  for (final locale in AppLocalizations.supportedLocales) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('${locale.languageCode} at $scale: no word broken', (
        tester,
      ) async {
        await _pump(tester, locale, scale);
        expect(tester.takeException(), isNull);
        expect(_brokenWords(tester, _battery), isEmpty);
        expect(_brokenWords(tester, _history), isEmpty);
      });
    }
  }

  testWidgets('the chip sits at the end of its title line when both fit, '
      'and under the title when they do not', (tester) async {
    Rect at(String text) => tester.getRect(find.text(text));

    await _pump(tester, const Locale('en'), 1);
    expect(at('Battery low').top, lessThan(at('Door sensor').bottom));
    expect(at('Battery low').left, greaterThan(at('Door sensor').right));
    expect(at('12 today').top, lessThan(at('History').bottom));

    // Dutch: "Deursensor" beside "Batterij bijna leeg" would not fit.
    await _pump(tester, const Locale('nl'), 1);
    expect(
      at('Batterij bijna leeg').top,
      greaterThanOrEqualTo(at('Deursensor').bottom),
    );

    await _pump(tester, const Locale('en'), 2);
    expect(at('12 today').top, greaterThanOrEqualTo(at('History').bottom));
  });
}
