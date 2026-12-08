// The help chat fixes (docs/design/help-chat-fixes.md): A1 Retry after any
// failure, A3 truncated note, A4 handoff size and what is shown, A7 the
// policy link.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics_events.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/features/support/assistant_client.dart';
import 'package:zigdash/features/support/assistant_panel.dart';
import 'package:zigdash/features/support/get_help_screen.dart';
import 'package:zigdash/features/support/support_facts.dart';
import 'package:zigdash/features/support/support_log.dart';
import 'package:zigdash/features/support/support_sender.dart';
import 'package:zigdash/l10n/app_localizations.dart';

late SharedPreferences _prefs;

/// A caller that answers from [replies] in order, recording each request.
AssistantCaller _script(
  List<AssistantReply> replies,
  List<AssistantRequest> seen,
) => (request) {
  seen.add(request);
  return AssistantCall(Future.value(replies[seen.length - 1]));
};

Widget _app(
  Widget child, {
  required AssistantCaller assistant,
  SupportSender? sender,
  List<Uri>? launched,
}) => ProviderScope(
  overrides: [
    platformFactsProvider.overrideWith(
      (ref) async => (
        appVersion: '3.10.3',
        build: '146',
        os: 'Android 15',
        phone: 'Google Pixel 8',
      ),
    ),
    supportLogProvider.overrideWithValue(
      SupportLog(read: () async => null, write: (_) async {}),
    ),
    if (sender != null) supportSenderProvider.overrideWithValue(sender),
    assistantCallerProvider.overrideWithValue(assistant),
    sharedPreferencesProvider.overrideWithValue(_prefs),
    assistantLaunchProvider.overrideWithValue((uri) async {
      launched?.add(uri);
      return true;
    }),
  ],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  ),
);

Future<void> _show(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    return;
  }
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
}

Future<void> _reply(WidgetTester tester, String text) async {
  await _show(tester, find.byKey(const Key('assistant-reply')));
  await tester.enterText(find.byKey(const Key('assistant-reply')), text);
  await tester.pump();
  await tester.ensureVisible(find.byKey(const Key('assistant-send')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('assistant-send')));
  await tester.pumpAndSettle();
}

const _answered = AssistantReply(AssistantOutcome.answered, text: 'Check 1.');
const _failed = AssistantReply(AssistantOutcome.failed);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('A1 Retry', () {
    testWidgets('a failed follow-up shows Retry, and Retry answers it', (
      tester,
    ) async {
      final seen = <AssistantRequest>[];
      await tester.pumpWidget(
        _app(
          const GetHelpScreen(from: HelpFrom.noConnection),
          assistant: _script([
            _answered,
            _failed,
            const AssistantReply(AssistantOutcome.answered, text: 'Then this.'),
          ], seen),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-retry')), findsNothing);
      await _reply(tester, 'Same Wi-Fi');
      expect(find.byKey(const Key('assistant-retry')), findsOneWidget);
      await tester.tap(find.byKey(const Key('assistant-retry')));
      await tester.pumpAndSettle();
      expect(find.text('Then this.'), findsOneWidget);
      expect(find.byKey(const Key('assistant-retry')), findsNothing);
      // Retry asked the same turns again: no duplicate, no orphan.
      expect(seen[2].turns.map((t) => t.text), ['Check 1.', 'Same Wi-Fi']);
    });

    testWidgets('resting closes the reply field; a person stays', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const GetHelpScreen(from: HelpFrom.noConnection),
          assistant: _script([
            _answered,
            const AssistantReply(AssistantOutcome.resting),
          ], []),
        ),
      );
      await tester.pumpAndSettle();
      await _reply(tester, 'Still nothing');
      final field = tester.widget<TextField>(
        find.byKey(const Key('assistant-reply')),
      );
      expect(field.enabled, isFalse);
      expect(find.byKey(const Key('assistant-retry')), findsNothing);
      expect(find.byKey(const Key('assistant-person')), findsOneWidget);
    });

    testWidgets('a failure on the last allowed turn still offers Retry', (
      tester,
    ) async {
      // Setup allows 12 turns: the first answer, then 5 rounds, then one
      // more message (turn 12) that fails.
      final replies = [
        for (var i = 0; i < 6; i++)
          AssistantReply(AssistantOutcome.answered, text: 'A$i'),
        _failed,
      ];
      await tester.pumpWidget(
        _app(
          const GetHelpScreen(from: HelpFrom.noConnection),
          assistant: _script(replies, []),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await _reply(tester, 'Q$i');
      }
      expect(find.byKey(const Key('assistant-retry')), findsOneWidget);
    });
  });

  testWidgets('A3: a truncated answer says so', (tester) async {
    await tester.pumpWidget(
      _app(
        const GetHelpScreen(from: HelpFrom.noConnection),
        assistant: _script([
          const AssistantReply(
            AssistantOutcome.answered,
            text: 'Long…',
            truncated: true,
          ),
        ], []),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-truncated')), findsOneWidget);
    expect(find.text('Answer cut short. Ask me to go on.'), findsOneWidget);
  });

  testWidgets('A7: the notice links the policy\'s assistant section', (
    tester,
  ) async {
    final launched = <Uri>[];
    await tester.pumpWidget(
      _app(
        const GetHelpScreen(from: HelpFrom.noConnection),
        assistant: _script([_answered], []),
        launched: launched,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-privacy')));
    await tester.pump();
    expect(
      launched.single.toString(),
      endsWith(
        'store/PRIVACY.md#the-assistant-on-get-help-and-the-help-bubble-from-351',
      ),
    );
  });

  group('A4 handoff', () {
    final hebrewAnswer = 'ש' * 6000; // far past 2,048 tokens of Hebrew
    final hebrewMessage = 'א' * 2000;
    final details = 'ZigDash 3.10.3 (146) · Android 15\n${'x' * 1900}';

    int bodyBytes(String withHandoff) => utf8
        .encode(
          jsonEncode(
            SupportMessage(
              text: hebrewMessage,
              details: withHandoff,
              appVersion: '3.10.3',
              build: '146',
              locale: 'he',
              email: 'someone@example.com',
            ).toJson(),
          ),
        )
        .length;

    test('two long Hebrew answers, no flagged one: under 16 KB', () {
      final h = AssistantHandoff(lastAnswers: [hebrewAnswer, hebrewAnswer]);
      final out = detailsWithHandoff(details, h);
      expect(bodyBytes(out), lessThan(16 * 1024));
      expect(out, contains('Assistant: ${'ש' * (kHandoffAnswerChars - 1)}…'));
    });

    test('a long Hebrew flagged answer: under 16 KB', () {
      final h = AssistantHandoff(
        lastAnswers: [hebrewAnswer, hebrewAnswer],
        flagged: hebrewAnswer,
      );
      final out = detailsWithHandoff(details, h);
      expect(bodyBytes(out), lessThan(16 * 1024));
      expect(
        out,
        contains('Flagged answer:\n${'ש' * (kHandoffAnswerChars - 1)}…'),
      );
      expect(out, isNot(contains('Assistant: ')));
    });

    test('clipping never splits an emoji', () {
      final clipped = clipChars('😀' * 1300, kHandoffAnswerChars);
      expect(clipped.runes.length, kHandoffAnswerChars);
      expect(clipped.endsWith('…'), isTrue);
      expect(() => utf8.encode(clipped), returnsNormally);
      expect(clipChars('short', 10), 'short');
    });

    testWidgets('What\'s included shows exactly what is sent', (tester) async {
      SupportMessage? sent;
      await tester.pumpWidget(
        _app(
          const GetHelpScreen(from: HelpFrom.noConnection),
          assistant: _script([
            AssistantReply(AssistantOutcome.answered, text: 'Z' * 3000),
          ], []),
          sender: (m) async {
            sent = m;
            return SupportPostResult.ok;
          },
        ),
      );
      await tester.pumpAndSettle();
      await _show(tester, find.byKey(const Key('assistant-person')));
      await tester.tap(find.byKey(const Key('assistant-person')));
      await tester.pumpAndSettle();
      await _show(tester, find.byKey(const Key('get-help-message')));
      await tester.enterText(find.byKey(const Key('get-help-message')), 'Help');
      await tester.pump();
      await _show(tester, find.byKey(const Key('get-help-send')));
      await tester.tap(find.byKey(const Key('get-help-send')));
      await tester.pumpAndSettle();
      final included = find.text('What\'s included');
      await _show(tester, included);
      await tester.tap(included);
      await tester.pumpAndSettle();
      final shown = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((t) => t.data)
          .whereType<String>()
          .where((t) => t.startsWith('ZigDash 3.10.3 (146)'));
      expect(shown.single, sent!.details);
      expect(sent!.details, contains('— Assistant —'));
      expect(sent!.details, isNot(contains('Z' * 1200)));
    });

    testWidgets('too large: no Retry, Share stays; editing re-enables Send', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const GetHelpScreen(from: HelpFrom.settings),
          assistant: _script([], []),
          sender: (_) async => SupportPostResult.tooLarge,
        ),
      );
      await tester.pumpAndSettle();
      await _show(tester, find.byKey(const Key('get-help-message')));
      await tester.enterText(find.byKey(const Key('get-help-message')), 'Long');
      await tester.pump();
      await _show(tester, find.byKey(const Key('get-help-send')));
      await tester.tap(find.byKey(const Key('get-help-send')));
      await tester.pumpAndSettle();
      expect(find.text('Too long to send. Share instead.'), findsOneWidget);
      expect(find.byKey(const Key('get-help-retry')), findsNothing);
      expect(find.byKey(const Key('get-help-share-instead')), findsOneWidget);
      expect(find.byKey(const Key('get-help-send')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('get-help-message')),
        'Short',
      );
      await tester.pump();
      await _show(tester, find.byKey(const Key('get-help-send')));
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('get-help-send')))
            .onPressed,
        isNotNull,
      );
    });

    group('postSupportMessage against a local server', () {
      late HttpServer server;
      var status = 413;
      setUpAll(() => HttpOverrides.global = null);
      setUp(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((req) async {
          await req.drain<void>();
          req.response.statusCode = status;
          await req.response.close();
        });
      });
      tearDown(() => server.close(force: true));

      const message = SupportMessage(
        text: 'x',
        details: 'ZigDash 3.10.3 (146)',
        appVersion: '3.10.3',
        build: '146',
        locale: 'en',
      );

      test('413 is tooLarge, 200 ok, 503 failed', () async {
        final url = Uri.parse('http://127.0.0.1:${server.port}/v1/message');
        status = 413;
        expect(
          await postSupportMessage(message, url: url),
          SupportPostResult.tooLarge,
        );
        status = 200;
        expect(
          await postSupportMessage(message, url: url),
          SupportPostResult.ok,
        );
        status = 503;
        expect(
          await postSupportMessage(message, url: url),
          SupportPostResult.failed,
        );
      });
    });
  });
}
