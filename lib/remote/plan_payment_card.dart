import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/l10n_ext.dart';
import '../features/pro/plus_screen.dart' show openPlusInPlay;
import '../features/pro/pro.dart';
import '../features/settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'founder.dart';
import 'plan_keeper.dart' show planLookSoon;
import 'remote_home.dart';
import 'remote_setup.dart' show remoteHomeProvider;

/// Whether this phone itself bound [connectionId]'s Home with a Plus token
/// (it keeps that token's hash): the phone whose owner can fix a payment.
/// Read again whenever the Home's remote login or its status changes:
/// remote control set up in this session writes the hash, then both.
final planMineProvider = FutureProvider.autoDispose.family<bool, String>((ref, connectionId) async {
  try {
    await ref.watch(remoteHomeProvider(connectionId).future);
  } catch (_) {}
  try {
    await ref.watch(founderStatusProvider(connectionId).future);
  } catch (_) {}
  try {
    return await ref.watch(remoteHomeStoreProvider).readPlanSent(connectionId) != null;
  } catch (_) {
    return false;
  }
});

/// Whether the payment card shows for a Home: the relay says the plus
/// Home's payment didn't go through (grace period or on hold) and it hasn't
/// ended (the ended screens speak then).
bool planPaymentShows(FounderStatus? status) =>
    status != null && status.plus && status.paymentIssue && !status.ended && !status.deleted;

/// "Your payment didn't go through." with one button, "Fix it in Google
/// Play" (docs/design/pro-subscription.md, F4): for a Home on the relay
/// whose plan this phone's subscription pays, while the relay answers
/// `payment_issue`. The app can't read a grace period from Play's purchase,
/// so the relay's word is what shows it. Only in the Play build, only to a
/// subscriber, and only on the phone that bound the Home: a phone that
/// joined by QR code has nothing to fix.
class PlanPaymentCard extends ConsumerWidget {
  const PlanPaymentCard({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Decided first and without touching storage: nothing is read for a
    // build without Plus, an owner, or someone who holds nothing.
    if (!ref.watch(proPlusBuildProvider)) return const SizedBox.shrink();
    if (ref.watch(proKindProvider) == ProKind.owner) return const SizedBox.shrink();
    if (ref.watch(planMineProvider(connectionId)).valueOrNull != true) return const SizedBox.shrink();
    final status = ref.watch(founderStatusProvider(connectionId)).valueOrNull;
    if (!planPaymentShows(status)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      key: const Key('plan-payment-card'),
      margin: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(l10n.plusPaymentFailed, style: theme.textTheme.titleMedium),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                key: const Key('plan-payment-fix'),
                onPressed: () {
                  // Back from Google Play, the Home is looked at at once.
                  try {
                    unawaited(planLookSoon(ref.read(sharedPreferencesProvider), connectionId));
                  } catch (_) {}
                  openPlusInPlay(ref);
                },
                child: Text(l10n.plusFixInPlay),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
