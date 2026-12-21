import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../data/repositories/connection_repo.dart';
import '../../l10n/app_localizations.dart';
import '../../remote/remote_setup.dart' show peopleFits, remoteFits;
import '../../remote/z2m_seen.dart';
import '../onboarding/demo_service.dart' show isDemoConnection;
import 'plus_screen.dart';
import 'pro.dart';
import 'pro_trial.dart';
import 'pro_trial_card.dart' show proTrialDaysLeftText;

/// Opens the Pro screen. Settings and every Unlock lead here first, so
/// nobody meets Play's purchase sheet before knowing what Pro adds and what
/// stays free (2.9.6).
/// Completes when the Pro screen is closed.
Future<void> openPro(BuildContext context, {required ProFrom from}) {
  // Kept for the purchase events: a tap on the price says where it began.
  final scope = ProviderScope.containerOf(context, listen: false);
  scope.read(proFromProvider.notifier).state = from;
  // "The sale has ended" belongs to the visit in which the tap found it
  // gone, not to every later one.
  scope.read(proSaleEndedProvider.notifier).state = false;
  // The Play build sells ZigDash Plus (docs/design/pro-subscription.md):
  // every door that led to the Pro screen leads to the Plus screen there.
  final plus = scope.read(proPlusBuildProvider);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => plus ? PlusScreen(from: from) : ProScreen(from: from),
    ),
  );
}

/// Whether the Pro screen may promise remote control on this phone (3.4.4):
/// not when every real home here is one it can't work for ([remoteFits]:
/// a Home Assistant home with no Zigbee2MQTT seen). No home yet counts as
/// yes.
final proRemoteLineProvider = Provider.autoDispose<bool>((ref) {
  final homes = ref.watch(connectionsStreamProvider).valueOrNull;
  if (homes == null) return true;
  final real = homes.where((h) => !isDemoConnection(h.host));
  final seen = ref.watch(haZ2mSeenProvider);
  return real.isEmpty || real.any((h) => remoteFits(h, seen));
});

/// Whether the Plus screen may promise Chat on this phone: as
/// [proRemoteLineProvider], by People's rule ([peopleFits]), since Chat
/// stays with homes on their own broker.
final proPeopleLineProvider = Provider.autoDispose<bool>((ref) {
  final homes = ref.watch(connectionsStreamProvider).valueOrNull;
  if (homes == null) return true;
  final real = homes.where((h) => !isDemoConnection(h.host));
  return real.isEmpty || real.any(peopleFits);
});

/// What Pro adds, what stays free, and why it exists: ZigDash is open
/// source, and Pro keeps it going. No donation link: in the Play build the
/// purchase is the only way to support it.
class ProScreen extends ConsumerStatefulWidget {
  const ProScreen({super.key, this.from});

  /// The view that opened it, for the usage events.
  final ProFrom? from;

  @override
  ConsumerState<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends ConsumerState<ProScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref
        .read(analyticsProvider)
        .track(
          ProEvent(
            ProStep.screenShown,
            from: widget.from,
            trial: proTrialProp(
              ref.read(proTrialOfferedProvider),
              ref.read(proTrialProvider),
              DateTime.now(),
            ),
          ),
        );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in front: a sale may have ended while the app was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(proOfferProvider);
  }

  bool _restoring = false;
  bool _retrying = false;

  /// The App Store build names its own store in every text.
  static const _ios = proFlavor == 'appstore';

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _restore() async {
    setState(() => _restoring = true);
    final answer = await ref.read(proBillingProvider.notifier).restore();
    if (!mounted) return;
    setState(() => _restoring = false);
    final l10n = context.l10n;
    _say(switch (splitAnswer(answer).word) {
      'unlocked' || 'unlocked_unacked' => l10n.proRestored,
      'pending' => _ios ? l10n.proPendingIos : l10n.proPending,
      'locked' => _ios ? l10n.proRestoreNoneIos : l10n.proRestoreNone,
      'unavailable' => _ios ? l10n.proPlayCantSellIos : l10n.proPlayCantSell,
      _ => _ios ? l10n.proRestoreFailedIos : l10n.proRestoreFailed,
    });
  }

  /// Get Pro: Play's sheet, then the message the contract gives its answer.
  Future<void> _buy(Future<String?> Function() buy) async {
    final answer = await buy();
    if (!mounted) return;
    final l10n = context.l10n;
    final text = switch (answer) {
      'unavailable' => _ios ? l10n.proPlayCantSellIos : l10n.proPlayCantSell,
      'error' => _ios ? l10n.proRestoreFailedIos : l10n.proRestoreFailed,
      _ => null,
    };
    if (text != null) _say(text);
  }

  /// Try again, where Play didn't answer or refused.
  Future<void> _retry() async {
    setState(() => _retrying = true);
    ref.invalidate(proOfferProvider);
    await ref.read(proBillingProvider.notifier).refresh();
    if (mounted) setState(() => _retrying = false);
  }

  /// Play can't sell Pro or didn't answer: one line and Try again. Before
  /// Play's first answer of this run, only a spinner.
  Widget _unavailable(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final answered =
        !ref.watch(proSoldBuildProvider) || ref.watch(proAnsweredProvider);
    if (!answered) {
      return const Center(
        key: Key('pro-waiting'),
        child: CircularProgressIndicator(),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ref.watch(proPlayRefusedProvider)
              ? (_ios ? l10n.proPlayCantSellIos : l10n.proPlayCantSell)
              : (_ios ? l10n.proPlayUnreachableIos : l10n.proPlayUnreachable),
          key: const Key('pro-unavailable'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('pro-try-again'),
          onPressed: _retrying ? null : _retry,
          child: _retrying
              ? SizedBox.square(
                  dimension: 20,
                  // The button's own text colour: the default (primary) is
                  // the button's background, so it couldn't be seen.
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onPrimary,
                  ),
                )
              : Text(l10n.setupTryAgain),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = ref.watch(proStatusProvider);
    final unlocked = status == ProStatus.unlocked;
    final pending = !unlocked && ref.watch(proPendingProvider);
    final buy = ref.watch(proPurchaseProvider);
    final buying = ref.watch(proBuyingProvider);
    final price = ref.watch(proPriceProvider).valueOrNull;
    final offer = ref.watch(proOfferProvider).valueOrNull;
    final onSale = !unlocked && offer != null && offer.onSale(DateTime.now());
    final fullPrice = onSale
        ? offer.fullPrice(Localizations.localeOf(context).toLanguageTag())
        : null;
    final saleEnded = !onSale && ref.watch(proSaleEndedProvider);
    final remote = proSold && ref.watch(proRemoteLineProvider);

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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.proTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.proScreenIntro, style: theme.textTheme.bodyLarge),
            // 3.6: the trial, while it runs or once it ended.
            if (!unlocked && proTrialDaysLeftText(ref, l10n) != null) ...[
              const SizedBox(height: 12),
              Text(
                proTrialDaysLeftText(ref, l10n)!,
                key: const Key('pro-trial-left'),
                style: theme.textTheme.titleSmall,
              ),
            ] else if (!unlocked &&
                ref.watch(proTrialOfferedProvider) &&
                ref
                    .watch(proTrialProvider)
                    .endedAt(ref.read(proTrialNowProvider)())) ...[
              const SizedBox(height: 12),
              Text(
                l10n.proTrialEnded,
                key: const Key('pro-trial-ended'),
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 24),
            Text(l10n.proWhatYouGet, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            // Remote control first (3.1.11): it is what people ask for.
            if (remote) item(Icons.public, l10n.proGetRemote),
            item(Icons.bolt_outlined, l10n.proGetAutomations),
            item(Icons.show_chart, l10n.proGetHistory),
            item(Icons.tablet_outlined, l10n.proGetWall),
            item(Icons.auto_awesome_outlined, l10n.proGetFuture),
            if (remote) ...[
              const SizedBox(height: 4),
              Text(l10n.proRemoteFair, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 24),
            Text(l10n.proFreeTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              _ios ? l10n.proFreeBodyIos : l10n.proFreeBody,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 32),
            if (unlocked)
              Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    Icon(Icons.favorite, color: theme.colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.proUnlocked,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              )
            else if (pending)
              // A payment waits in Play: only that, nothing to tap.
              Semantics(
                liveRegion: true,
                child: Text(
                  _ios ? l10n.proPendingIos : l10n.proPending,
                  key: const Key('pro-pending'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              )
            else if (status == ProStatus.unavailable)
              _unavailable(context)
            else ...[
              // The sale, in Play's own numbers: what it is, until when,
              // and the price it replaces. No countdown.
              if (onSale) ...[
                Text(
                  proSaleLine(context, l10n, offer),
                  key: const Key('pro-sale'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (fullPrice != null)
                  Text(
                    fullPrice,
                    key: const Key('pro-full-price'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      decoration: TextDecoration.lineThrough,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              if (saleEnded) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.proSaleEnded,
                    key: const Key('pro-sale-ended'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(
                key: const Key('pro-buy'),
                onPressed: buy == null ? null : () => _buy(buy),
                child: buying
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : Text(
                        price == null ? l10n.proBuy : l10n.proBuyPrice(price),
                      ),
              ),
              const SizedBox(height: 8),
              Text(
                _ios ? l10n.proOnceIos : l10n.proOnce,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              // Bought before (a reinstall, a new phone): Play is asked again.
              TextButton(
                key: const Key('pro-restore'),
                onPressed: _restoring ? null : _restore,
                child: Text(l10n.proRestore),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Sale: 40% off until 30 November", from what Play says about the offer.
String proSaleLine(
  BuildContext context,
  AppLocalizations l10n,
  ProOffer offer,
) {
  final ends = offer.ends;
  final percent = offer.percent ?? 0;
  if (ends == null) return l10n.proSaleNoEnd(percent);
  return l10n.proSale(
    percent,
    MaterialLocalizations.of(context).formatMediumDate(ends),
  );
}
