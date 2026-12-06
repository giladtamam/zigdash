import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../shortcuts/shortcut_service.dart';
import '../onboarding/setup/setup_error_guidance.dart';
import 'assistant_client.dart';
import 'assistant_panel.dart';
import 'help_tips.dart';
import 'support_details.dart';
import 'support_facts.dart';
import 'support_sender.dart';

/// Where Support requests went until 3.4.7, and still the address shown
/// when nothing else works (docs/design/support.md §1). One address for
/// support and privacy, as the policy and zigdash.app give it.
const supportEmail = 'support@zigdash.app';

/// A new email to [supportEmail]: [subject], a [prompt] to answer, and the
/// Support details [details] at the bottom, where the user can read or
/// delete any line before sending. Kept for the share sheet's mail apps and
/// for tests; the screen itself sends in-app since 3.4.8.
Uri supportMailUrl({
  required String subject,
  required String prompt,
  required String details,
}) => Uri(
  scheme: 'mailto',
  path: supportEmail,
  // Uri's queryParameters encode spaces as '+', which mail apps show.
  query:
      'subject=${Uri.encodeComponent(subject)}'
      '&body=${Uri.encodeComponent('$prompt\n\n\n— Support details —\n$details')}',
);

/// Opens a mailto URL; replaced in tests.
@visibleForTesting
Future<bool> Function(Uri url) openMailApp = (url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Opens Android's share sheet with [text]; false where there is none.
/// Replaced in tests.
@visibleForTesting
Future<bool> Function(String text, String title) shareText =
    (text, title) async =>
        await appChannel.invokeMethod<bool>('shareText', {
          'text': text,
          'title': title,
        }) ??
        false;

/// What Send is doing or did. [tooLarge]: the receiver said 413, so only a
/// shorter message or Share helps (no Try again).
enum _SendState { idle, sending, sent, failed, tooLarge }

/// Each assistant answer attached to Send or Share is clipped to this many
/// characters (help-chat-fixes.md A4), so a handoff always fits the
/// receiver's 16 KB.
const kHandoffAnswerChars = 1200;

/// [text] cut to [max] characters (Unicode code points, never half a
/// surrogate pair), ending in "…" when cut.
@visibleForTesting
String clipChars(String text, int max) {
  final runes = text.runes;
  if (runes.length <= max) return text;
  return '${String.fromCharCodes(runes.take(max - 1))}…';
}

/// The one screen every help link opens (CONTEXT.md: Get help). Since 3.4.8
/// (help-and-review-2026-11.md) it is built around sending: the promise, a
/// message field, Send, then Share details and the Telegram group, with the
/// tips last. Opened from the empty scan's warm button it first asks whether
/// Zigbee2MQTT runs at all, since most empty scans are people without a hub,
/// and a message from them is one nobody can answer.
class GetHelpScreen extends ConsumerStatefulWidget {
  const GetHelpScreen({
    super.key,
    required this.from,
    this.connectionId,
    this.error,
    this.platform,
    this.initialHandoff,
  });

  final HelpFrom from;

  /// The bubble's conversation, when Talk to a person brought the user
  /// here (3.5.0): attached to Send after the details, as on Get help.
  final AssistantHandoff? initialHandoff;

  /// The setup platform answer (a [SetupPlatform] name), when setup passed
  /// it along; the assistant's triage reads it (3.5.0).
  final String? platform;

  /// Where the assistant shows (assistant-in-app-2026-11.md): setup
  /// origins only. Settings and the demo ask things a prompt scoped to
  /// connecting Zigbee2MQTT would refuse.
  bool get setupOrigin => switch (from) {
    HelpFrom.scanEmpty ||
    HelpFrom.haConnect ||
    HelpFrom.noConnection ||
    HelpFrom.setupError ||
    HelpFrom.manualConnect ||
    HelpFrom.manualForm => true,
    _ => false,
  };

  /// The home it was opened for, if any; adds its connection and
  /// Zigbee2MQTT facts to Support details.
  final String? connectionId;

  /// The setup error the user saw, when [from] is a setup error.
  final SetupErrorKind? error;

  @override
  ConsumerState<GetHelpScreen> createState() => _GetHelpScreenState();
}

class _GetHelpScreenState extends ConsumerState<GetHelpScreen> {
  final _ticked = <int>{};
  final _message = TextEditingController();
  final _email = TextEditingController();
  var _send = _SendState.idle;

  /// The triage answer on the empty-scan path: null until answered.
  Z2mRunning? _running;

  /// What the assistant hands to Send: the last answers, and the flagged
  /// one when "Did this help? No" brought the user here.
  AssistantHandoff? _handoff;
  final _formKey = GlobalKey();
  final _messageFocus = FocusNode();

  SupportQuery get _query => (
    openedFrom: openedFromLabel(widget.from, widget.error),
    connectionId: widget.connectionId,
  );

  bool get _asksFirst => widget.from == HelpFrom.scanEmpty && _running == null;

  @override
  void initState() {
    super.initState();
    _handoff = widget.initialHandoff;
    ref.read(analyticsProvider).track(HelpOpened(widget.from));
    _message.addListener(() {
      setState(() {
        // Too long: editing the message makes Send possible again.
        if (_send == _SendState.tooLarge && _message.text != _tooLargeText) {
          _send = _SendState.idle;
        }
      });
    });
  }

  /// The message text that was too large, so a change can be told apart
  /// from a cursor move.
  String? _tooLargeText;

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  /// Talk to a person, or a report: the Send form takes over, with the
  /// assistant's answers attached after the details.
  void _toForm(AssistantHandoff handoff) {
    setState(() {
      _handoff = handoff;
      _send = _SendState.idle;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _formKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          alignment: 0.1,
        );
      }
      _messageFocus.requestFocus();
    });
  }

  /// The details plus, when the assistant was involved, its last answers,
  /// after the details so clipping on the developer's side never loses
  /// the details or the user's words. Each answer is clipped to
  /// [kHandoffAnswerChars]. Send, Share details and "What's included" all
  /// use this, so what is shown is what goes.
  String _detailsWith(SupportDetails details) =>
      detailsWithHandoff(details.format(), _handoff);

  void _answer(Z2mRunning answer) {
    ref
        .read(analyticsProvider)
        .track(
          SetupStep(
            SetupStepKind.z2mRunning,
            result: answer,
            addressFrom: HelpFrom.scanEmpty,
          ),
        );
    if (answer == Z2mRunning.notYet) {
      // Nothing to fix: what a hub is and where to get one.
      context.pushReplacement(Routes.setupNoHubFrom(NoHubFrom.guide.name));
      return;
    }
    setState(() => _running = answer);
  }

  SupportMessage _messageFor(SupportDetails details) => SupportMessage(
    text: _message.text.trim(),
    email: _email.text.trim(),
    details: _detailsWith(details),
    appVersion: details.appVersion,
    build: details.build,
    locale: Localizations.localeOf(context).toLanguageTag(),
    kind: _handoff?.flagged != null ? 'ai_report' : 'support',
  );

  Future<void> _sendMessage(SupportDetails details) async {
    if (_message.text.trim().isEmpty || _send == _SendState.sending) return;
    setState(() => _send = _SendState.sending);
    final message = _messageFor(details);
    final result = await ref.read(supportSenderProvider)(message);
    if (!mounted) return;
    final ok = result == SupportPostResult.ok;
    ref
        .read(analyticsProvider)
        .track(
          SupportSent(
            widget.from,
            ok ? SupportSendResult.sent : SupportSendResult.failed,
          ),
        );
    setState(() {
      _send = switch (result) {
        SupportPostResult.ok => _SendState.sent,
        SupportPostResult.tooLarge => _SendState.tooLarge,
        SupportPostResult.failed => _SendState.failed,
      };
      _tooLargeText = result == SupportPostResult.tooLarge
          ? _message.text
          : null;
    });
  }

  /// Share instead, after a failed Send: the same message, the user's way.
  Future<void> _shareAfterFailure(SupportDetails details) async {
    final shared = await _share(_messageFor(details).asText());
    if (!mounted) return;
    if (shared) {
      ref
          .read(analyticsProvider)
          .track(
            SupportSent(widget.from, SupportSendResult.sharedAfterFailure),
          );
    }
  }

  /// Share details on their own, with no message: the share sheet, or the
  /// clipboard where there is none.
  Future<void> _shareDetails(String text) async {
    final shared = await _share(text);
    ref
        .read(analyticsProvider)
        .track(
          SupportContact(
            widget.from,
            shared ? ContactVia.share : ContactVia.copy,
          ),
        );
  }

  Future<bool> _share(String text) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    var shared = false;
    try {
      shared = await shareText(text, l10n.getHelpShare);
    } catch (_) {}
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(SnackBar(content: Text(l10n.getHelpCopied)));
    }
    return shared;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tips = tipsFor(l10n, widget.from, widget.error);
    final loaded = ref.watch(supportDetailsProvider(_query));
    // If gathering fails, still let the user reach support with the basics.
    final details = loaded.hasError
        ? SupportDetails(
            appVersion: '?',
            build: '?',
            openedFrom: _query.openedFrom,
          )
        : loaded.valueOrNull;
    final text = details == null ? null : _detailsWith(details);
    final canSend =
        details != null &&
        _message.text.trim().isNotEmpty &&
        _send != _SendState.sending &&
        _send != _SendState.sent;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.getHelpTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_asksFirst)
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.getHelpAskRunning,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: const Key('get-help-running-yes'),
                          onPressed: () => _answer(Z2mRunning.yes),
                          child: Text(l10n.setupRunningYes),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('get-help-running-not-yet'),
                          onPressed: () => _answer(Z2mRunning.notYet),
                          child: Text(l10n.setupRunningNotYet),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('get-help-running-not-sure'),
                          onPressed: () => _answer(Z2mRunning.notSure),
                          child: Text(l10n.setupRunningNotSure),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 12),
                  child: Text(
                    l10n.getHelpPromise,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (_running == Z2mRunning.notSure)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(
                      l10n.setupRunningNotSureNote(l10n.setupRunningYes),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                // 3.5.0: the assistant, on setup origins, once the details
                // are known; the form below is its "Talk to a person".
                if (widget.setupOrigin && details != null) ...[
                  AssistantPanel(
                    from: widget.from,
                    details: details,
                    triage: AssistantTriage(
                      running: switch (_running) {
                        Z2mRunning.yes => 'yes',
                        Z2mRunning.notSure => 'not_sure',
                        _ => null,
                      },
                      platform: widget.platform,
                    ),
                    onTalkToPerson: _toForm,
                    onReport: _toForm,
                  ),
                  const SizedBox(height: 16),
                ],
                KeyedSubtree(key: _formKey, child: const SizedBox.shrink()),
                if (_send == _SendState.sent)
                  Card(
                    key: const Key('get-help-sent'),
                    margin: EdgeInsets.zero,
                    color: scheme.primaryContainer,
                    child: ListTile(
                      leading: Icon(
                        Icons.check_circle_outline,
                        color: scheme.onPrimaryContainer,
                      ),
                      title: Text(
                        l10n.getHelpSent,
                        style: TextStyle(color: scheme.onPrimaryContainer),
                      ),
                    ),
                  )
                else ...[
                  TextField(
                    key: const Key('get-help-message'),
                    controller: _message,
                    focusNode: _messageFocus,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: _handoff?.flagged != null
                          ? l10n.getHelpReportPrompt
                          : l10n.getHelpEmailPrompt,
                      hintMaxLines: 2,
                      border: const OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('get-help-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: l10n.getHelpEmailHint,
                      prefixIcon: const Icon(Icons.alternate_email),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_send == _SendState.failed ||
                      _send == _SendState.tooLarge) ...[
                    Text(
                      _send == _SendState.tooLarge
                          ? l10n.getHelpTooLarge
                          : l10n.getHelpSendFailedNote,
                      key: const Key('get-help-failed-note'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('get-help-share-instead'),
                      onPressed: details == null
                          ? null
                          : () => _shareAfterFailure(details),
                      icon: const Icon(Icons.ios_share),
                      label: Text(l10n.getHelpSendFailed),
                    ),
                    if (_send == _SendState.failed) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        key: const Key('get-help-retry'),
                        onPressed: details == null
                            ? null
                            : () => _sendMessage(details),
                        child: Text(l10n.getHelpRetry),
                      ),
                    ],
                  ] else
                    FilledButton.icon(
                      key: const Key('get-help-send'),
                      onPressed: canSend ? () => _sendMessage(details) : null,
                      icon: _send == _SendState.sending
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_outlined),
                      label: Text(
                        _send == _SendState.sending
                            ? l10n.getHelpSending
                            : l10n.getHelpSend,
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('get-help-share'),
                  onPressed: text == null ? null : () => _shareDetails(text),
                  icon: const Icon(Icons.ios_share),
                  label: Text(l10n.getHelpShare),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: ExpansionTile(
                    key: const Key('get-help-tips'),
                    title: Text(l10n.getHelpTryFirst),
                    shape: const Border(),
                    initiallyExpanded: _running == Z2mRunning.notSure,
                    children: [
                      for (var i = 0; i < tips.length; i++)
                        CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _ticked.contains(i),
                          onChanged: (on) => setState(
                            () =>
                                on == true ? _ticked.add(i) : _ticked.remove(i),
                          ),
                          title: Text(tips[i].title),
                          subtitle: Text(tips[i].body),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: ExpansionTile(
                    title: Text(l10n.getHelpIncluded),
                    shape: const Border(),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedAlignment: Alignment.centerLeft,
                    children: [
                      if (text == null)
                        const LinearProgressIndicator()
                      else
                        Directionality(
                          // English, whatever the app language.
                          textDirection: TextDirection.ltr,
                          child: SelectableText(
                            text,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Still stuck? Get help", the quiet link under a failure's main button.
class GetHelpLink extends StatelessWidget {
  const GetHelpLink({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: onPressed, child: Text(context.l10n.getHelpLink));
}

/// The warm way in on the empty scan (3.4.8): a button that promises help
/// rather than a quiet link, opening Get help from the scan_empty origin.
class GetHelpWarmButton extends StatelessWidget {
  const GetHelpWarmButton({super.key, this.platform});

  /// The setup platform answer as its wire name (`pi_or_docker`,
  /// `home_assistant`, `smlight`, `zha`, `not_sure`), if given; the
  /// assistant's triage reads it.
  final String? platform;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    key: const Key('get-help-warm'),
    onPressed: () => context.push(
      Routes.getHelpFrom(HelpFrom.scanEmpty.name, platform: platform),
    ),
    icon: const Icon(Icons.favorite_outline),
    label: Text(context.l10n.getHelpWarm),
  );
}

/// The Support details with the assistant's part: the flagged answer, or
/// the last answers, each clipped to [kHandoffAnswerChars].
@visibleForTesting
String detailsWithHandoff(String base, AssistantHandoff? h) {
  if (h == null) return base;
  final lines = <String>[base, '', '— Assistant —'];
  if (h.flagged != null) {
    lines.add('Flagged answer:');
    lines.add(clipChars(h.flagged!, kHandoffAnswerChars));
  } else {
    for (final a in h.lastAnswers) {
      lines.add('Assistant: ${clipChars(a, kHandoffAnswerChars)}');
    }
  }
  return lines.join('\n');
}
