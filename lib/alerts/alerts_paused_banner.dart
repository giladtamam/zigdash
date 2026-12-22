import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/l10n_ext.dart';
import '../core/router/routes.dart';
import 'alert_push.dart';
import 'alerts_providers.dart';
import 'alerts_service.dart';

/// On the dashboard when the Home has alerts but the hub's flow has gone
/// quiet (CONTEXT.md: Alerts paused): nothing can fire, so say so.
/// Dismissing hides it until the flow comes back and stops again.
class AlertsPausedBanner extends ConsumerStatefulWidget {
  const AlertsPausedBanner({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<AlertsPausedBanner> createState() => _AlertsPausedBannerState();
}

class _AlertsPausedBannerState extends ConsumerState<AlertsPausedBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    // No pushes on this phone (iPhone): nothing to pause, nothing to open.
    if (!AlertPush.available) return const SizedBox.shrink();
    final config = ref.watch(alertsConfigProvider(widget.connectionId)).valueOrNull;
    // Only a Home with alerts listens for the hub's heartbeat (listening
    // opens the connection).
    if (config == null) return const SizedBox.shrink();
    // Paused past the grace an Engine restart needs (null: not known yet).
    final paused = ref.watch(alertsPausedProvider(widget.connectionId));
    ref.listen(alertsPausedProvider(widget.connectionId), (_, next) {
      if (next == false && _dismissed) setState(() => _dismissed = false);
    });
    if (paused != true || _dismissed) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.pause_circle_outline, color: theme.colorScheme.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(l10n.alertsStatusPaused,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onErrorContainer)),
            ),
            TextButton(
              onPressed: () => context.push(Routes.homeAlerts(widget.connectionId)),
              child: Text(l10n.alertsTitle),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _dismissed = true),
            ),
          ],
        ),
      ),
    );
  }
}
