import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../data/repositories/backup_service.dart';
import '../../data/repositories/connection_repo.dart';
import '../../engine/engine_providers.dart' show engineViewProvider;
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../onboarding/first_run.dart';
import '../onboarding/onboarding_provider.dart';
import '../onboarding/setup/setup_completed_at.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../zha_move/zha_move.dart';
import 'home_share.dart';

/// The password saved for a home on this phone; null when it has none.
final savedPasswordProvider = FutureProvider.autoDispose
    .family<String?, String>(
      (ref, id) => ref.watch(connectionRepoProvider).readPassword(id),
    );

/// Opened by the camera app from another phone's "Share this home" code
/// (zigdash://home/join?c=…, 3.1.7): adds the Home with its login, then
/// takes the dashboards the other phone left on the home broker.
class JoinHomeScreen extends ConsumerStatefulWidget {
  const JoinHomeScreen({super.key, required this.code});

  final String? code;

  /// How long to wait for the shared dashboards.
  static const dashboardsWait = Duration(seconds: 15);

  @override
  ConsumerState<JoinHomeScreen> createState() => _JoinHomeScreenState();
}

class _JoinHomeScreenState extends ConsumerState<JoinHomeScreen> {
  var _joining = false;

  /// The login from the code on its way to a home already here.
  var _updating = false;

  Future<void> _join(HomeInvite invite) async {
    setState(() => _joining = true);
    // 3.9.1: everything is read before the first await. The screen can
    // close during any wait below (Close, the system back), and its ref
    // can't be used after that; the join goes on without it.
    final analytics = ref.read(analyticsProvider);
    final connections = ref.read(connectionRepoProvider);
    final firstRun = ref.read(firstRunProvider);
    final zhaMoving = ref.read(zhaMovingProvider.notifier);
    final prefs = ref.read(sharedPreferencesProvider);
    final backup = ref.read(backupServiceProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    var opened = false;
    try {
      final String id;
      try {
        id = await connections.create(
          name: invite.name,
          host: invite.host,
          port: invite.port,
          protocol: invite.protocol,
          username: invite.username,
          password: invite.password,
          remoteHost: invite.remoteHost,
        );
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.guidedSaveFailed)));
        return;
      }
      // First run ends as soon as the home is saved, before the wait for
      // dashboards. Done after the wait, it was lost whenever the screen
      // closed meanwhile, and a new phone stayed on Welcome with its home
      // saved.
      try {
        await firstRun.finish(id);
      } catch (_) {}
      analytics.track(const HomeShareEvent(HomeShareStep.joined));
      analytics.track(
        SetupStep(
          SetupStepKind.complete,
          via: SetupVia.shared,
          fromZha: fromZhaOrNull(() => prefs),
        ),
      );
      // 3.8: a finished setup ends a move from ZHA, joined homes included
      // (the read tells them apart by via=shared).
      await zhaMoving.end();
      // 3.4.8: the review prompt keeps quiet for a while after this.
      await markSetupCompleted(() => prefs);
      var imported = false;
      try {
        final mgr = await container.read(mqttManagerProvider(id).future);
        final topic = invite.dashboardsTopic;
        final msg = await mgr
            .subscribe(topic)
            .firstWhere((m) => m.payload.trim().isNotEmpty)
            .timeout(JoinHomeScreen.dashboardsWait);
        mgr.unsubscribe(topic);
        await backup.importToConnection(id, msg.payload);
        imported = true;
      } catch (_) {
        // No dashboards in time (the code was hidden, or the broker is
        // slow): the home is added; its devices are on the Devices tab.
      }
      analytics.track(
        HomeShareEvent(
          imported
              ? HomeShareStep.dashboardsImported
              : HomeShareStep.dashboardsMissing,
        ),
      );
      if (!imported) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.joinHomeNoDashboards)),
        );
      }
      if (mounted) {
        opened = true;
        context.go(Routes.homeDashboards(id));
      }
    } finally {
      // A join that didn't open the home gives the screen back: Add home
      // again, or Open it when the home was saved.
      if (!opened && mounted) setState(() => _joining = false);
    }
  }

  /// The home is on this phone already. 3.9.1: a phone still on first run
  /// with it (a join cut short before 3.9.1) ends first run here, so the
  /// home opens instead of Welcome.
  Future<void> _open(String id) async {
    if (ref.read(onboardingProvider).needsOnboarding) {
      try {
        await ref.read(firstRunProvider).finish(id);
      } catch (_) {}
    }
    if (mounted) context.go(Routes.homeDashboards(id));
  }

  /// The home is here with another login: the one in the code is saved
  /// and the home opens with it.
  Future<void> _update(String id, String username, String password) async {
    if (_updating) return;
    setState(() => _updating = true);
    // Read before the first await: the screen can close meanwhile, and
    // the home must still reconnect with the login saved.
    final connections = ref.read(connectionRepoProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await connections.setCredentials(
        id,
        username: username,
        password: password,
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.guidedSaveFailed)));
      if (mounted) setState(() => _updating = false);
      return;
    }
    container.invalidate(mqttManagerProvider(id));
    container.invalidate(engineViewProvider(id));
    if (!mounted) return;
    // _updating stays on: the password read before is old now, and Update
    // mustn't show again before the home opens.
    await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final invite = HomeInvite.fromCode(widget.code);
    final homes = ref.watch(connectionsStreamProvider).valueOrNull;
    // While joining, the home just saved is not "already on this phone".
    final existing = invite == null || homes == null || _joining
        ? null
        : sameHome(homes, invite);
    final saved = existing == null
        ? null
        : ref.watch(savedPasswordProvider(existing.id));
    final user = invite?.username ?? '';
    final pass = invite?.password ?? '';
    // A new login in the code: both given, and either one not what's saved.
    final newLogin =
        existing != null &&
        saved != null &&
        saved.hasValue &&
        user.isNotEmpty &&
        pass.isNotEmpty &&
        ((existing.username ?? '') != user || (saved.value ?? '') != pass);
    return Scaffold(
      appBar: AppBar(
        // Opened from the camera app, so there may be nothing to go back to.
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.start),
        ),
        title: Text(l10n.joinHomeTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (invite == null)
            Text(l10n.joinHomeInvalid, style: theme.textTheme.bodyLarge)
          else if (homes == null ||
              (saved != null && !saved.hasValue && !saved.hasError))
            const LinearProgressIndicator()
          else if (existing != null) ...[
            Text(
              l10n.joinHomeAlready(existing.name),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            if (newLogin || _updating)
              FilledButton(
                key: const Key('join-home-update'),
                onPressed: _updating
                    ? null
                    : () => _update(existing.id, user, pass),
                child: _updating
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.joinHomeUpdateLogin),
              )
            else
              FilledButton(
                key: const Key('join-home-open'),
                onPressed: () => _open(existing.id),
                child: Text(l10n.joinHomeOpen),
              ),
          ] else ...[
            Text(
              l10n.joinHomeAsk(invite.name),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(l10n.joinHomeBody, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('join-home-add'),
              onPressed: _joining ? null : () => _join(invite),
              child: _joining
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.joinHomeAdd),
            ),
          ],
        ],
      ),
    );
  }
}
