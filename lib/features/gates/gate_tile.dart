import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/signal_colors.dart';
import '../../core/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../panels/widgets/signal_tile.dart';
import 'gate_tile_view.dart';

/// How long the hold button must be held (gate-press.md §3.4).
const gateHoldDuration = Duration(seconds: 1);

/// A gate on the dashboard (docs/design/gate-press.md §3.4, the ZigGate
/// mockups): its name, a one-word chip, one action and, under a hold, one
/// warning line. [view] decides what is shown (gate_tile_view.dart); the
/// callbacks send nothing themselves.
class GateTile extends StatelessWidget {
  const GateTile({
    super.key,
    required this.name,
    required this.view,
    this.onPress,
    this.onHoldPress,
    this.onTurnOnEngine,
    this.onOpenDetails,
  });

  final String name;
  final GateTileView view;

  /// A one-tap press (Open gate, Try again): the hub opens only a closed gate.
  final VoidCallback? onPress;

  /// A press after a 1 s hold: may stop or close the gate.
  final VoidCallback? onHoldPress;
  final VoidCallback? onTurnOnEngine;

  /// The tile body (outside the action): the gate's details and settings.
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, l10n);
    return SignalTileCard(
      on: false,
      onTap: onOpenDetails,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              _GateChip(view.chip),
            ],
          ),
          if (view.action != GateAction.none) ...[
            const SizedBox(height: 14),
            _action(context, l10n, warning),
          ],
          if (warning != null) ...[
            const SizedBox(height: 8),
            Text(
              warning,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: SignalColors.of(context).onAttention,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _action(BuildContext context, AppLocalizations l10n, String? warning) {
    final roles = SignalColors.of(context);
    const size = Size.fromHeight(56);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(SignalRadii.button)),
    );
    switch (view.action) {
      case GateAction.tap:
      case GateAction.tryAgain:
        return FilledButton(
          onPressed: onPress,
          style: FilledButton.styleFrom(
            minimumSize: size,
            shape: shape,
            backgroundColor: roles.active,
            foregroundColor: roles.onActive,
          ),
          child: Text(
            view.action == GateAction.tap
                ? l10n.gateActionOpen
                : l10n.gateActionTryAgain,
          ),
        );
      case GateAction.hold:
        return GateHoldButton(
          label: l10n.gateActionHold,
          semanticLabel: l10n.gateHoldSemantics(warning ?? ''),
          onHeld: onHoldPress,
        );
      case GateAction.pressed:
        return FilledButton(
          onPressed: null,
          style: FilledButton.styleFrom(minimumSize: size, shape: shape),
          child: Text(l10n.gateActionPressed),
        );
      case GateAction.turnOnEngine:
        return OutlinedButton(
          onPressed: onTurnOnEngine,
          style: OutlinedButton.styleFrom(minimumSize: size, shape: shape),
          child: Text(l10n.gateActionTurnOnEngine),
        );
      case GateAction.none:
        return const SizedBox.shrink();
    }
  }
}

String gateWarningText(GateWarning w, AppLocalizations l10n) => switch (w) {
  GateWarning.mayClose => l10n.gateWarnMayClose,
  GateWarning.opensStopsCloses => l10n.gateWarnOpensStopsCloses,
  GateWarning.maybeOpen => l10n.gateWarnMaybeOpen,
};

String gateChipText(GateChip c, AppLocalizations l10n) => switch (c) {
  GateChip.closed => l10n.gateChipClosed,
  GateChip.open => l10n.gateChipOpen,
  GateChip.opening => l10n.gateChipOpening,
  GateChip.noSensor => l10n.gateChipNoSensor,
  GateChip.sensorSilent => l10n.gateChipSensorSilent,
  GateChip.notPressed => l10n.gateChipNotPressed,
  GateChip.cantReach => l10n.gateChipCantReach,
  GateChip.notResponding => l10n.gateChipNotResponding,
  GateChip.tooLate => l10n.gateChipTooLate,
  GateChip.pressedElsewhere => l10n.gateChipPressedElsewhere,
  GateChip.engineOff => l10n.gateChipEngineOff,
  GateChip.engineStopped => l10n.gateChipEngineStopped,
  GateChip.updateEngine => l10n.gateChipUpdateEngine,
  GateChip.updateApp => l10n.gateChipUpdateApp,
  GateChip.missingOnHub => l10n.gateChipMissingOnHub,
};

class _GateChip extends StatelessWidget {
  const _GateChip(this.chip);

  final GateChip chip;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    final (bg, fg) = switch (chip) {
      GateChip.closed => (roles.healthy, roles.onHealthy),
      GateChip.open ||
      GateChip.notPressed => (roles.attention, roles.onAttention),
      GateChip.opening => (
        roles.raised,
        Theme.of(context).colorScheme.onSurface,
      ),
      _ => (roles.stale, roles.onStale),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(SignalRadii.chip)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          gateChipText(chip, context.l10n),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg),
        ),
      ),
    );
  }
}

/// A button that presses only after being held for [gateHoldDuration],
/// filling as it is held; letting go early does nothing. Screen readers get
/// a long-press action with [semanticLabel].
class GateHoldButton extends StatefulWidget {
  const GateHoldButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    this.onHeld,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onHeld;

  @override
  State<GateHoldButton> createState() => _GateHoldButtonState();
}

class _GateHoldButtonState extends State<GateHoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: gateHoldDuration,
  )..addStatusListener(_onStatus);

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    widget.onHeld?.call();
    _fill.value = 0;
  }

  void _start() {
    if (widget.onHeld == null) return;
    _fill.forward(from: 0);
  }

  void _cancel() {
    if (_fill.isAnimating) _fill.value = 0;
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    final enabled = widget.onHeld != null;
    final color = enabled ? roles.onAttention : roles.offline;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      onLongPress: widget.onHeld,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _start(),
        onPointerUp: (_) => _cancel(),
        onPointerCancel: (_) => _cancel(),
        child: AnimatedBuilder(
          animation: _fill,
          builder: (context, _) => Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(
                Radius.circular(SignalRadii.button),
              ),
              border: Border.all(color: color, width: 2),
              // Fills from the start side, so right to left in Hebrew.
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  roles.attention,
                  roles.attention,
                  Colors.transparent,
                  Colors.transparent,
                ],
                stops: [0, _fill.value, _fill.value, 1],
              ),
            ),
            child: Text(
              widget.label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
