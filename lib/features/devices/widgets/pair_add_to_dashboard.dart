import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import 'pairing_look.dart';

/// Add to dashboard on a Ready card of the pairing screen (3.9,
/// add-menu-device-pages.md §3): Added once its sheet made a tile, On a
/// dashboard when the device has a tile already (no button, whatever the
/// number), else the button when [onAdd] is given (the device has
/// exposes). Without one the card reads Ready and offers nothing.
PairCardAction pairAddToDashboard({
  required bool added,
  required bool onDashboard,
  VoidCallback? onAdd,
}) {
  if (added) return (beside: const _Added(), below: null);
  if (onDashboard) return (beside: const _OnDashboard(), below: null);
  if (onAdd == null) return (beside: null, below: null);
  return (beside: null, below: _AddButton(onPressed: onAdd));
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The ⊕ amber: primaryContainer is amber in both themes.
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        minimumSize: const Size.fromHeight(44),
      ),
      onPressed: onPressed,
      child: Text(context.l10n.pairAddToDashboard),
    );
  }
}

class _Added extends StatelessWidget {
  const _Added();

  @override
  Widget build(BuildContext context) {
    final color = SignalColors.of(context).onHealthy;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SignalIcon(Symbols.check, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          context.l10n.pairAdded,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
        ),
      ],
    );
  }
}

class _OnDashboard extends StatelessWidget {
  const _OnDashboard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      context.l10n.pairOnDashboard,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
