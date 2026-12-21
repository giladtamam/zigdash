import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the Play build may not say where Plus is sold
/// (docs/design/pro-subscription.md): the one-time Pro and its terms.
final proWords = RegExp(r'\bPro\b|One payment|monthly fee|one-time|no subscription', caseSensitive: false);

/// Every text on screen: [Text] and [RichText] (buttons, tiles, dialogs,
/// snack bars), [SelectableText]'s field, tooltips and semantics labels.
List<String> shownTexts(WidgetTester tester) => [
  for (final t in tester.widgetList<RichText>(find.byType(RichText))) t.text.toPlainText(),
  for (final t in tester.widgetList<EditableText>(find.byType(EditableText))) t.controller.text,
  for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip))) t.message ?? '',
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics))) ...[
    s.properties.label ?? '',
    s.properties.value ?? '',
    s.properties.hint ?? '',
  ],
  for (final i in tester.widgetList<Icon>(find.byType(Icon))) i.semanticLabel ?? '',
].where((s) => s.isNotEmpty).toList();

/// Nothing on screen names Pro or its one-time terms; at least [atLeast]
/// texts were looked at, so an empty page never passes.
void expectNoProWords(WidgetTester tester, {int atLeast = 3}) {
  final texts = shownTexts(tester);
  expect(texts.length, greaterThanOrEqualTo(atLeast), reason: 'too little on screen to judge: $texts');
  for (final t in texts) {
    expect(proWords.hasMatch(t), isFalse, reason: 'the Play build says: "$t"');
  }
}

/// The opposite, for the builds that sell Pro: [text] is still on screen.
void expectShown(WidgetTester tester, String text) =>
    expect(shownTexts(tester).any((t) => t.contains(text)), isTrue, reason: '"$text" is gone: ${shownTexts(tester)}');
