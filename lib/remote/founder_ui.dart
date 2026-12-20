import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/analytics/analytics.dart' show ProFrom;
import '../core/l10n/l10n_ext.dart';
import '../features/pro/pro.dart';
import '../features/pro/pro_screen.dart' show openPro;
import '../l10n/app_localizations.dart';
import 'founder.dart';
import 'remote_home.dart';
import 'remote_setup.dart';

/// Whether this build takes a founder's code: the Google Play build (and a
/// test relay), whether or not Play billing is available on the phone.
final founderCodeOfferedProvider = Provider<bool>((ref) => proFlavor == 'play' || relayIsTest);

/// "Feb 14, 2027" ("14 févr. 2027"), as the phone's language writes it.
String founderDate(BuildContext context, DateTime t) =>
    DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(t.toLocal());

/// What an upgrade's answer says on screen. [plus]: the Home moves to a
/// Plus subscription (the Play build, for everyone but an owner of today's
/// Pro), so nothing names a Pro purchase.
String founderUpgradeText(AppLocalizations l10n, FounderUpgradeResult r, {bool plus = false}) => switch (r) {
      FounderUpgradeResult.done => plus ? l10n.plusHomeBack : l10n.founderUpgraded,
      FounderUpgradeResult.taken => plus ? l10n.plusHomeTaken : l10n.founderUpgradeTaken,
      FounderUpgradeResult.unreachable => l10n.remoteUnreachable,
      _ => plus ? l10n.plusHomeFailed : l10n.founderUpgradeFailed,
    };

/// Whether what this phone holds, or would buy, is Plus: the Play build,
/// for everyone but an owner of today's Pro.
bool plusWordsFor(WidgetRef ref) => ref.read(plusWordsProvider);

/// "Your founder's pass ends on `date`", naming what keeps the Home going:
/// Plus where that is what this phone holds or would buy ([plus]).
String founderEndsOnText(AppLocalizations l10n, String date, {required bool plus}) =>
    plus ? l10n.plusFounderEndsOn(date) : l10n.founderEndsOn(date);

/// Moves the Home to this phone's purchase (the person asked for it), then
/// says how it went.
Future<FounderUpgradeResult> runFounderUpgrade(WidgetRef ref, String connectionId, ScaffoldMessengerState messenger,
    AppLocalizations l10n) async {
  final plus = plusWordsFor(ref);
  final r = await ref.read(founderUpgraderProvider).run(connectionId);
  ref.invalidate(founderStatusProvider(connectionId));
  messenger.showSnackBar(SnackBar(content: Text(founderUpgradeText(l10n, r, plus: plus))));
  return r;
}

/// On opening the Remote or Chat screen: a purchase made from a founder
/// line whose upgrade didn't reach the relay is tried again. Nothing runs
/// without that earlier yes.
Future<void> resumeFounderUpgrade(WidgetRef ref, String connectionId, ScaffoldMessengerState messenger,
    AppLocalizations l10n) async {
  if (!ref.read(founderUpgraderProvider).wanted(connectionId)) return;
  if (ref.read(proStatusProvider) != ProStatus.unlocked) return;
  FounderStatus? status;
  try {
    status = await ref.read(remoteHomeStoreProvider).readFounder(connectionId);
  } catch (_) {}
  if (status == null || !status.timed || status.deleted) return;
  // A plus Home that runs has nothing to move: only an ended one, whose
  // owner now holds Plus or Pro (S3).
  if (status.plus && !status.endedAt(ref.read(founderNowProvider)())) return;
  await runFounderUpgrade(ref, connectionId, messenger, l10n);
}

/// The line a founder's Home shows near or after the end of its pass: what
/// happens, and the way on. Without Pro: Get Pro, remembered "for this
/// Home", so the purchase moves this Home when it succeeds. With Pro bought
/// elsewhere: "Use your Pro purchase for this Home?", and nothing happens
/// without a yes.
class FounderProLine extends ConsumerStatefulWidget {
  const FounderProLine({super.key, required this.connectionId, required this.text, required this.from});

  final String connectionId;
  final String text;
  final ProFrom from;

  @override
  ConsumerState<FounderProLine> createState() => _FounderProLineState();
}

class _FounderProLineState extends ConsumerState<FounderProLine> {
  bool _busy = false;

  String get _id => widget.connectionId;

  Future<void> _getPro() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final upgrader = ref.read(founderUpgraderProvider);
    await openPro(context, from: widget.from);
    // Back without buying: nothing is remembered, so a later purchase
    // elsewhere asks first.
    if (!mounted || ref.read(proStatusProvider) != ProStatus.unlocked) return;
    // Bought from this line: "for this Home", kept until the relay answers.
    await upgrader.remember(_id);
    setState(() => _busy = true);
    await runFounderUpgrade(ref, _id, messenger, l10n);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _usePro() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await confirmFounderUpgrade(context);
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    await runFounderUpgrade(ref, _id, messenger, l10n);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final owned = ref.watch(proStatusProvider) == ProStatus.unlocked;
    // The remote door's rule (pro-billing-fixes.md §7): Play hasn't
    // refused. A status other than unavailable means it hasn't.
    final buy = ref.watch(proStatusProvider) != ProStatus.unavailable ||
        ref.watch(proShownProvider);
    return Column(
      key: const Key('founder-pro-line'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.text, key: const Key('founder-line'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 8),
        if (owned)
          FilledButton(
            key: const Key('founder-use-pro'),
            onPressed: _busy ? null : _usePro,
            child: Text(ref.watch(plusWordsProvider) ? l10n.plusUse : l10n.founderUsePro),
          )
        else if (buy)
          FilledButton(
            key: const Key('founder-get-pro'),
            onPressed: _busy ? null : _getPro,
            // The Play build sells Plus, and that is what the door opens.
            child: Text(ref.watch(proPlusBuildProvider) ? l10n.plusGet : l10n.founderGetPro),
          ),
      ],
    );
  }
}

/// What a Home whose plan ended shows on Remote, Chat and People
/// (docs/design/pro-subscription.md): "Your plan ended. Everything is kept
/// until `date`" and one button, "Get Plus". The tap is the yes: with Plus
/// or Pro already on this phone the Home moves to it at once; otherwise the
/// Plus screen opens and the Home moves when the purchase succeeds. Kept
/// until the relay answers, so a lost connection is tried again on the
/// next visit ([resumeFounderUpgrade]).
class PlanEndedLine extends ConsumerStatefulWidget {
  const PlanEndedLine({super.key, required this.connectionId, required this.keptUntil, required this.from});

  final String connectionId;

  /// Until when the relay keeps the Home; null when it gave no end.
  final DateTime? keptUntil;
  final ProFrom from;

  @override
  ConsumerState<PlanEndedLine> createState() => _PlanEndedLineState();
}

class _PlanEndedLineState extends ConsumerState<PlanEndedLine> {
  bool _busy = false;

  Future<void> _getPlus() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final upgrader = ref.read(founderUpgraderProvider);
    if (ref.read(proStatusProvider) != ProStatus.unlocked) {
      await openPro(context, from: widget.from);
      // Back without buying: nothing is remembered.
      if (!mounted || ref.read(proStatusProvider) != ProStatus.unlocked) return;
    }
    await upgrader.remember(widget.connectionId);
    setState(() => _busy = true);
    await runFounderUpgrade(ref, widget.connectionId, messenger, l10n);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final until = widget.keptUntil;
    // Plus is sold in the Play build only: anywhere else this is a phone
    // that joined the Home, and it has nothing to buy here. Then the remote
    // door's rule: with nothing held, only where Play can sell.
    final can = ref.watch(proPlusBuildProvider) &&
        (ref.watch(proStatusProvider) != ProStatus.unavailable || ref.watch(proShownProvider));
    // An owner of today's Pro is never asked to get Plus: the Home moves to
    // the purchase they have.
    final owner = ref.watch(proKindProvider) == ProKind.owner;
    return Column(
      key: const Key('plan-ended-line'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          until == null ? l10n.plusEndedNoDate : l10n.plusEnded(founderDate(context, until)),
          key: const Key('plan-ended-text'),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 8),
        if (can)
          FilledButton(
            key: const Key('plan-get-plus'),
            onPressed: _busy ? null : _getPlus,
            child: Text(owner ? l10n.founderUsePro : l10n.plusGet),
          ),
      ],
    );
  }
}

/// The line of a Home whose pass or plan has ended: a plus Home's
/// [PlanEndedLine], or a founder's Home's [FounderProLine] as before.
Widget endedHomeLine(
  BuildContext context, {
  required Key key,
  required String connectionId,
  required FounderStatus? status,
  required ProFrom from,
}) {
  if (status != null && status.plus) {
    return PlanEndedLine(key: key, connectionId: connectionId, keptUntil: status.keptUntil, from: from);
  }
  final l10n = context.l10n;
  final date = status?.expiresAt == null ? null : founderDate(context, status!.expiresAt!);
  // Watched: Play names an owner a moment after the start.
  return Consumer(
    key: key,
    builder: (context, ref, _) {
      final plus = ref.watch(plusWordsProvider);
      return FounderProLine(
        connectionId: connectionId,
        text: date == null
            ? (plus ? l10n.plusFounderEndedNoDate : l10n.founderEndedNoDate)
            : plus
            ? l10n.plusFounderEnded(date)
            : l10n.founderEnded(date),
        from: from,
      );
    },
  );
}

/// "Use your Pro purchase for this Home?": true only on a yes. Where the
/// purchase is a Plus subscription, it says Plus.
Future<bool?> confirmFounderUpgrade(BuildContext context) {
  final l10n = context.l10n;
  final plus = ProviderScope.containerOf(context, listen: false).read(plusWordsProvider);
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(plus ? l10n.plusUseTitle : l10n.founderUseProTitle),
      content: Text(plus ? l10n.plusUseBody : l10n.founderUseProBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
        FilledButton(
          key: const Key('founder-use-pro-ok'),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(plus ? l10n.plusUse : l10n.founderUsePro),
        ),
      ],
    ),
  );
}
