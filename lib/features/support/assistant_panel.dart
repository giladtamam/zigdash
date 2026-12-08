import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../l10n/app_localizations.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'assistant_client.dart';
import 'support_details.dart';

/// When the assistant last answered, as epoch milliseconds in
/// SharedPreferences (3.5.0): a setup that completes within 24 hours of it
/// reports `help_seen: yes`, the only join between the two that needs no
/// identifier. Set on an answer, never on a card that failed or rested.
const kAssistantAnsweredAtMs = 'assistant_answered_at_ms';

/// Whether the assistant answered within the last 24 hours.
bool assistantHelpedRecently(SharedPreferences prefs, {DateTime? now}) {
  final at = prefs.getInt(kAssistantAnsweredAtMs);
  if (at == null) return false;
  final then = DateTime.fromMillisecondsSinceEpoch(at);
  final t = now ?? DateTime.now();
  return t.isAfter(then) && t.difference(then) < const Duration(hours: 24);
}

/// The policy's assistant section (help-chat-fixes.md A7, K5): the anchor
/// is GitHub's slug of that section's heading, which stays as it is.
final assistantPolicyUrl = Uri.parse(
  'https://github.com/giladtamam/zigdash/blob/main/store/PRIVACY.md'
  '#the-assistant-on-get-help-and-the-help-bubble-from-351',
);

/// Opens a link outside the app; replaced in tests.
final assistantLaunchProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  },
);

/// A quick first message on the home bubble: [label] is shown and sent,
/// [tag] is what analytics records (never the text).
class AssistantChip {
  const AssistantChip(this.label, this.tag, this.sent);

  /// Shown, in the person's language.
  final String label;

  /// What analytics records.
  final String tag;

  /// What is sent: the English wording, one text in every language.
  final String sent;
}

/// What the panel hands to Send when the user wants a person, in the order
/// that survives clipping on the developer's side: details first, the
/// user's words, then the last two answers.
class AssistantHandoff {
  const AssistantHandoff({required this.lastAnswers, this.flagged});

  /// The last two assistant answers, oldest first.
  final List<String> lastAnswers;

  /// The answer "Did this help? No" was tapped on, when that is why.
  final String? flagged;
}

/// The assistant inside Get help (3.5.0, assistant-in-app-2026-11.md): a
/// template line from the Support details, the model's first answer
/// fetched once when the panel opens, then a conversation of at most twelve
/// turns. "Did this help?" under each answer; No hands the answer to Send,
/// which is also the way to report a bad answer. Talk to a person is the
/// screen's own Send button, below the panel.
class AssistantPanel extends ConsumerStatefulWidget {
  const AssistantPanel({
    super.key,
    required this.from,
    required this.details,
    required this.triage,
    required this.onTalkToPerson,
    required this.onReport,
    this.mode = AssistantMode.setup,
    this.opening,
    this.chips = const [],
    this.framed = true,
    this.shownState,
    this.sheetScroll,
  });

  final HelpFrom from;
  final SupportDetails details;
  final AssistantTriage triage;

  /// Setup: the first answer is fetched when the panel opens. Home (the
  /// bubble, revision 5): nothing is sent until the person taps a chip or
  /// writes; the reply field is open from the start, and no `help_seen`
  /// stamp is written, so that stays a setup signal.
  final AssistantMode mode;

  /// The opening line, when the caller knows better than the scan facts
  /// (the bubble: the home's name, state and device count).
  final String? opening;

  /// Quick first messages, shown until the first one is sent. Each is sent
  /// as the person's words; [AssistantChip.tag] goes to analytics.
  final List<AssistantChip> chips;

  /// In a Card with its own padding (Get help), or bare (the bubble's sheet
  /// supplies both).
  final bool framed;

  /// The bubble state that was tapped (`pill` or `dot`), on the shown event.
  final String? shownState;

  /// The sheet's own scroll controller (home mode): the conversation is a
  /// plain column that scrolls with the sheet, so a drag anywhere moves the
  /// sheet, and new answers scroll the sheet to its end.
  final ScrollController? sheetScroll;

  /// Talk to a person: opens the Send form with the handoff attached.
  final ValueChanged<AssistantHandoff> onTalkToPerson;

  /// "Did this help? No": opens the Send form with the answer attached.
  final ValueChanged<AssistantHandoff> onReport;

  @override
  ConsumerState<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends ConsumerState<AssistantPanel> {
  final _turns = <AssistantTurn>[];
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  AssistantOutcome? _last;
  bool _busy = false;
  int _asked = 0;

  /// The call in flight, cancelled if the panel goes away first.
  AssistantCall? _call;

  /// Turn indexes of answers the model cut short (`truncated`).
  final _truncated = <int>{};

  /// Per answer index: true = helped, false = did not, null = not asked.
  final _helped = <int, bool>{};

  bool get _home => widget.mode == AssistantMode.home;

  @override
  void initState() {
    super.initState();
    _reply.addListener(() => setState(() {}));
    ref
        .read(analyticsProvider)
        .track(
          AssistantEvent(
            AssistantStep.shown,
            widget.from,
            state: widget.shownState,
          ),
        );
    if (!_home) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ask();
      });
    }
  }

  @override
  void dispose() {
    _call?.cancel();
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  AssistantRequest _request() => AssistantRequest(
    mode: widget.mode,
    details: widget.details.format(),
    triage: widget.triage,
    locale: Localizations.localeOf(context).toLanguageTag(),
    appVersion: widget.details.appVersion,
    build: widget.details.build,
    turns: List.unmodifiable(_turns),
  );

  /// Asks with the turns as they are: the first answer, an answer to the
  /// person's last message, or Retry after any failure (the unanswered
  /// message stays and is asked again, help-chat-fixes.md A1).
  Future<void> _ask() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _last = null;
    });
    final call = _call = ref.read(assistantCallerProvider)(_request());
    final reply = await call.reply;
    if (identical(_call, call)) _call = null;
    if (!mounted) return;
    final analytics = ref.read(analyticsProvider);
    switch (reply.outcome) {
      case AssistantOutcome.answered:
        if (reply.truncated) _truncated.add(_turns.length);
        _turns.add(AssistantTurn.assistant(reply.text!));
        analytics.track(AssistantEvent(AssistantStep.answered, widget.from));
        // Best effort: the stamp is bookkeeping for help_seen, never a
        // reason to fail the answer. Setup only: an answer in the bubble
        // says nothing about a setup that follows.
        if (!_home) {
          try {
            await ref
                .read(sharedPreferencesProvider)
                .setInt(
                  kAssistantAnsweredAtMs,
                  DateTime.now().millisecondsSinceEpoch,
                );
          } catch (_) {}
        }
      case AssistantOutcome.resting:
        analytics.track(AssistantEvent(AssistantStep.resting, widget.from));
      case AssistantOutcome.refused:
        analytics.track(AssistantEvent(AssistantStep.refused, widget.from));
      case AssistantOutcome.failed:
        analytics.track(AssistantEvent(AssistantStep.failed, widget.from));
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _last = reply.outcome;
    });
    // The first answer is read from its top; later ones follow the user's
    // own reply, so the list moves to the end.
    if (_turns.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final scroll = widget.sheetScroll ?? _scroll;
        if (scroll.hasClients) {
          scroll.animateTo(
            scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _busy) return;
    _reply.clear();
    await _say(text, chip: 'typed');
  }

  /// A chip is the person's first message, in their words' place.
  Future<void> _chip(AssistantChip chip) =>
      _say(chip.sent, chip: chip.tag, display: chip.label);

  int get _limit => assistantTurnLimit(widget.mode);

  Future<void> _say(
    String text, {
    required String chip,
    String? display,
  }) async {
    if (_busy || _turns.length >= _limit) return;
    setState(() => _turns.add(AssistantTurn.user(text, display: display)));
    _asked += 1;
    ref
        .read(analyticsProvider)
        .track(
          AssistantEvent(
            AssistantStep.asked,
            widget.from,
            nth: _asked,
            // Which door opened a home conversation; setup records none.
            chip: _home && _asked == 1 ? chip : null,
          ),
        );
    await _ask();
  }

  List<String> get _lastAnswers => [
    for (final t in _turns.where((t) => !t.fromUser)) t.text,
  ].reversed.take(2).toList().reversed.toList();

  void _helpedTap(int index, bool yes) {
    setState(() => _helped[index] = yes);
    ref
        .read(analyticsProvider)
        .track(
          AssistantEvent(
            yes ? AssistantStep.helpedYes : AssistantStep.helpedNo,
            widget.from,
          ),
        );
    if (!yes) {
      widget.onReport(
        AssistantHandoff(
          lastAnswers: _lastAnswers,
          flagged: _turns[index].text,
        ),
      );
    }
  }

  void _person() {
    ref
        .read(analyticsProvider)
        .track(AssistantEvent(AssistantStep.escalated, widget.from));
    widget.onTalkToPerson(AssistantHandoff(lastAnswers: _lastAnswers));
  }

  /// The template line: what the app already knows, in the user's words'
  /// place, so the first answer does not start from nothing.
  String _opening(AppLocalizations l10n) {
    if (widget.opening != null) return widget.opening!;
    final d = widget.details;
    final scan = d.lastScan;
    final parts = <String>[];
    if (scan != null) {
      // Positional as the string names them: network, hosts, brokers.
      parts.add(
        l10n.assistantOpeningScan(
          scan.network ?? 'Wi-Fi',
          scan.hostsTried,
          scan.brokersFound,
        ),
      );
    }
    if (widget.triage.running == 'yes') {
      parts.add(l10n.assistantOpeningRunningYes);
    } else if (widget.triage.running == 'not_sure') {
      parts.add(l10n.assistantOpeningRunningNotSure);
    }
    if (parts.isEmpty) return l10n.assistantOpeningGeneric;
    return parts.join(' ');
  }

  List<Widget> _conversation(
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme scheme,
  ) => [
    for (var i = 0; i < _turns.length; i++)
      _Bubble(
        turn: _turns[i],
        helped: _helped[i],
        onHelped: _turns[i].fromUser ? null : (yes) => _helpedTap(i, yes),
        truncated: _truncated.contains(i),
      ),
    if (_busy)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            _TypingText(),
          ],
        ),
      ),
    if (!_busy && _last != null && _last != AssistantOutcome.answered)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          switch (_last!) {
            AssistantOutcome.resting => l10n.assistantResting,
            AssistantOutcome.refused => l10n.assistantRefused,
            _ => l10n.assistantFailed,
          },
          key: const Key('assistant-status'),
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final answers = _turns.where((t) => !t.fromUser).length;
    // Resting or refused: asking again gets the same answer, so the field
    // closes and Talk to a person stays (help-chat-fixes.md A1).
    final closed =
        _last == AssistantOutcome.resting || _last == AssistantOutcome.refused;
    final canReply =
        (answers > 0 || _home) && !_busy && !closed && _turns.length < _limit;
    final showChips = _home && widget.chips.isNotEmpty && _turns.isEmpty;

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome, color: scheme.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.assistantTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          l10n.assistantNotice,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('assistant-privacy'),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () =>
                ref.read(assistantLaunchProvider)(assistantPolicyUrl),
            child: Text(l10n.assistantPrivacy),
          ),
        ),
        const SizedBox(height: 12),
        Text(_opening(l10n), style: theme.textTheme.bodyMedium),
        if (showChips) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in widget.chips)
                ActionChip(
                  key: Key('assistant-chip-${c.tag}'),
                  label: Text(c.label),
                  onPressed: _busy ? null : () => _chip(c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        // Home mode: a plain column, the sheet scrolls. Get help: a list of
        // its own, so the card stays a card inside the screen's list.
        if (_home)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _conversation(l10n, theme, scheme),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView(
              controller: _scroll,
              shrinkWrap: true,
              children: _conversation(l10n, theme, scheme),
            ),
          ),
        if (!_busy && _last == AssistantOutcome.failed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('assistant-retry'),
              onPressed: _ask,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.assistantRetry),
            ),
          ),
        if (answers > 0 || _home) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('assistant-reply'),
                  controller: _reply,
                  enabled: canReply,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: assistantMaxTurnChars,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: _turns.length >= _limit
                        ? l10n.assistantTurnsUsed
                        : l10n.assistantReplyHint,
                    border: const OutlineInputBorder(),
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('assistant-send'),
                onPressed: canReply && _reply.text.trim().isNotEmpty
                    ? _send
                    : null,
                icon: const Icon(Icons.arrow_upward),
                tooltip: l10n.getHelpSend,
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('assistant-person'),
            onPressed: _person,
            icon: const Icon(Icons.support_agent),
            label: Text(l10n.assistantTalkToPerson),
          ),
        ),
      ],
    );
    if (!widget.framed) return column;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(16), child: column),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.turn,
    this.helped,
    this.onHelped,
    this.truncated = false,
  });
  final AssistantTurn turn;
  final bool? helped;
  final ValueChanged<bool>? onHelped;

  /// The model hit its output limit: a short line says so (A3).
  final bool truncated;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = turn.fromUser;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: mine
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText.rich(
              lightMarkdown(
                turn.shown,
                theme.textTheme.bodyMedium?.copyWith(
                  color: mine ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
            ),
          ),
          if (!mine && truncated)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                l10n.assistantTruncated,
                key: const Key('assistant-truncated'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (!mine && onHelped != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  Text(
                    l10n.assistantHelped,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    key: const Key('assistant-helped-yes'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    isSelected: helped == true,
                    onPressed: helped == null ? () => onHelped!(true) : null,
                    icon: const Icon(Icons.thumb_up_outlined),
                    selectedIcon: const Icon(Icons.thumb_up),
                    tooltip: l10n.assistantHelpedYes,
                  ),
                  IconButton(
                    key: const Key('assistant-helped-no'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    isSelected: helped == false,
                    onPressed: helped == null ? () => onHelped!(false) : null,
                    icon: const Icon(Icons.thumb_down_outlined),
                    selectedIcon: const Icon(Icons.thumb_down),
                    tooltip: l10n.assistantHelpedNo,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TypingText extends StatelessWidget {
  const _TypingText();
  @override
  Widget build(BuildContext context) => Text(
    context.l10n.assistantThinking,
    style: Theme.of(context).textTheme.bodySmall,
  );
}

/// The light markdown the assistant is allowed: `**bold**` becomes bold,
/// everything else stays as written (numbered lines read fine as text).
TextSpan lightMarkdown(String text, TextStyle? style) {
  final parts = text.split('**');
  if (parts.length < 3) return TextSpan(text: text, style: style);
  final bold =
      style?.copyWith(fontWeight: FontWeight.w600) ??
      const TextStyle(fontWeight: FontWeight.w600);
  return TextSpan(
    style: style,
    children: [
      for (var i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty)
          TextSpan(text: parts[i], style: i.isOdd ? bold : null),
    ],
  );
}
