import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../l10n/app_localizations.dart';
import '../../remote/plan_keeper.dart' show planLookSoonAll;
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import '../settings/screens/settings_screen.dart' show privacyPolicyUrl;
import 'pro.dart';
import 'pro_screen.dart' show proPeopleLineProvider, proRemoteLineProvider;
import 'pro_trial.dart';
import 'pro_trial_card.dart' show proTrialDaysLeftText;

/// Opens a link outside the app (Google Play's subscription centre);
/// replaced in tests.
final plusLinkOpenerProvider = Provider<Future<void> Function(Uri)>(
  (_) => (uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  },
);

/// Opens Google Play's subscription centre for Plus.
Future<void> openPlusInPlay(WidgetRef ref) {
  // On the way to Google Play to change or fix a plan: back in ZigDash,
  // every Home is looked at at once, whatever the waits were.
  try {
    unawaited(planLookSoonAll(ref.read(sharedPreferencesProvider)));
  } catch (_) {}
  return ref.read(plusLinkOpenerProvider)(Uri.parse(plusManageUrl));
}

/// The Play build's screen for ZigDash Plus (docs/design/pro-subscription.md):
/// what you get, and one thing to do, by what this phone holds:
///  - nothing: the two plans Play sells (a month, a year), each with its
///    price and period and Play's free trial when this account may take it;
///  - Plus: that it is on, and the way to Google Play's subscription centre;
///  - today's one-time Pro: "You have everything, for good." and no buttons.
class PlusScreen extends ConsumerStatefulWidget {
  const PlusScreen({super.key, this.from});

  /// The view that opened it, for the usage events.
  final ProFrom? from;

  @override
  ConsumerState<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends ConsumerState<PlusScreen>
    with WidgetsBindingObserver {
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final trial = proTrialWire(ref.read(proTrialProvider), DateTime.now());
    ref
        .read(analyticsProvider)
        .track(
          ProEvent(
            ProStep.screenShown,
            from: widget.from,
            trial: trial,
            plan: ref.read(proKindProvider) == ProKind.owner ? 'owner' : null,
          ),
        );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in front (from Google Play, perhaps): the plans and the trial's
  /// eligibility are asked again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(plusOfferProvider);
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _buy(Future<String?> Function(String) buy, String plan) async {
    final answer = await buy(plan);
    if (!mounted) return;
    final l10n = context.l10n;
    final text = switch (answer) {
      'unavailable' => l10n.plusCantSell,
      'error' => l10n.proRestoreFailed,
      _ => null,
    };
    if (text != null) _say(text);
  }

  Future<void> _retry() async {
    setState(() => _retrying = true);
    ref.invalidate(plusOfferProvider);
    await ref.read(proBillingProvider.notifier).refresh();
    if (mounted) setState(() => _retrying = false);
  }

  /// One line and Try again: Play can't sell Plus here, or didn't answer.
  Widget _tryAgain(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text,
          key: const Key('plus-unavailable'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('plus-try-again'),
          onPressed: _retrying ? null : _retry,
          child: _retrying
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onPrimary,
                  ),
                )
              : Text(context.l10n.setupTryAgain),
        ),
      ],
    );
  }

  Widget _manage(AppLocalizations l10n, ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        key: const Key('plus-manage'),
        onPressed: () => openPlusInPlay(ref),
        child: Text(l10n.plusManage),
      ),
      Text(
        l10n.plusAfterChange,
        key: const Key('plus-after-change'),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall,
      ),
    ],
  );

  Widget _legalLinks(AppLocalizations l10n) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    children: [
      TextButton(
        key: const Key('plus-terms'),
        onPressed: () => ref.read(plusLinkOpenerProvider)(Uri.parse(plusTermsUrl)),
        child: Text(l10n.plusTerms),
      ),
      TextButton(
        key: const Key('plus-privacy'),
        onPressed: () => ref.read(plusLinkOpenerProvider)(privacyPolicyUrl),
        child: Text(l10n.settingsPrivacy),
      ),
    ],
  );

  /// The two plans, as Play sells them to this account.
  List<Widget> _plans(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final offer = ref.watch(plusOfferProvider);
    final buy = ref.watch(plusPurchaseProvider);
    final buying = ref.watch(proBuyingProvider);
    if (offer.isLoading && !offer.hasValue) {
      return const [
        Center(key: Key('plus-waiting'), child: CircularProgressIndicator()),
      ];
    }
    final plans = offer.valueOrNull;
    if (plans == null) {
      return [_tryAgain(context, l10n.proPlayUnreachable)];
    }
    Widget plan(String id, PlusPlan p) {
      final days = p.trialDays;
      final label = switch ((id, days)) {
        (plusMonth, null) => l10n.plusMonthPrice(p.price),
        (plusMonth, final d?) => l10n.plusTrialThenMonth(d, p.price),
        (_, null) => l10n.plusYearPrice(p.price),
        (_, final d?) => l10n.plusTrialThenYear(d, p.price),
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FilledButton(
          key: Key('plus-buy-$id'),
          onPressed: buy == null ? null : () => _buy(buy, id),
          child: buying
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onPrimary,
                  ),
                )
              : Text(label, textAlign: TextAlign.center),
        ),
      );
    }

    return [
      if (plans.month != null) plan(plusMonth, plans.month!),
      if (plans.year != null) plan(plusYear, plans.year!),
      Text(
        l10n.plusRenews,
        key: const Key('plus-renews'),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium,
      ),
      _manage(l10n, theme),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = ref.watch(proStatusProvider);
    final kind = ref.watch(proKindProvider);
    final unlocked = status == ProStatus.unlocked;
    final owner = unlocked && kind == ProKind.owner;
    final pending = !unlocked && ref.watch(proPendingProvider);
    final remote = ref.watch(proRemoteLineProvider);
    final trialLeft = unlocked ? null : proTrialDaysLeftText(ref, l10n);

    Widget item(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );

    Widget held(String text, Key key) => Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(Icons.favorite, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, key: key, style: theme.textTheme.titleMedium),
          ),
        ],
      ),
    );

    return Scaffold(
      // An owner keeps seeing "Pro": that is what they bought.
      appBar: AppBar(title: Text(owner ? l10n.proTitle : l10n.plusTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.plusIntro, style: theme.textTheme.bodyLarge),
            // A local trial started before Plus, while it still runs.
            if (trialLeft != null) ...[
              const SizedBox(height: 12),
              Text(
                trialLeft,
                key: const Key('pro-trial-left'),
                style: theme.textTheme.titleSmall,
              ),
            ],
            const SizedBox(height: 24),
            Text(l10n.proWhatYouGet, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            if (remote) item(Icons.public, l10n.plusGetRemote),
            if (ref.watch(proPeopleLineProvider))
              item(Icons.chat_bubble_outline, l10n.plusGetChat),
            item(Icons.bolt_outlined, l10n.proGetAutomations),
            item(Icons.show_chart, l10n.proGetHistory),
            item(Icons.tablet_outlined, l10n.proGetWall),
            const SizedBox(height: 32),
            if (owner)
              held(l10n.plusOwner, const Key('plus-owner'))
            else if (unlocked) ...[
              held(l10n.plusOn, const Key('plus-on')),
              // Only for a subscription Play named: someone whose plan
              // Play couldn't tell this run is shown nothing to manage.
              if (kind == ProKind.plus) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.plusRenews,
                  key: const Key('plus-renews'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                _manage(l10n, theme),
              ],
            ] else if (pending)
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.plusPending,
                  key: const Key('plus-pending'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              )
            else if (status == ProStatus.unavailable)
              // Before Play's first answer of this run, only a spinner.
              (!ref.watch(proSoldBuildProvider) ||
                      ref.watch(proAnsweredProvider))
                  ? _tryAgain(
                      context,
                      ref.watch(proPlayRefusedProvider)
                          ? l10n.plusCantSell
                          : l10n.proPlayUnreachable,
                    )
                  : const Center(
                      key: Key('plus-waiting'),
                      child: CircularProgressIndicator(),
                    )
            else
              ..._plans(context),
            if (!owner) ...[
              const SizedBox(height: 8),
              _legalLinks(l10n),
            ],
          ],
        ),
      ),
    );
  }
}
