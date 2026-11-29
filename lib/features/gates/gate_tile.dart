import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
            // Read once, inside the hold button's label.
            ExcludeSemantics(
              child: Text(
                warning,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SignalColors.of(context).onAttention,
                  fontWeight: FontWeight.w600,
                ),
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
  GateChip.pressed => l10n.gateActionPressed,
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
      GateChip.opening || GateChip.pressed => (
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
/// filling as it is held; letting go early, or moving off it (a scroll),
/// does nothing. The press is timed by a long-press recognizer's deadline,
/// not by the fill animation, so "Remove animations" can't shorten it; the
/// button's own tap recognizer keeps a short tap from reaching the tile
/// under it. Keyboards and switch control hold Space or Enter for the same
/// time; screen readers get a long-press action with [semanticLabel].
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
  // Drawing only: the press never waits on it.
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: gateHoldDuration,
    animationBehavior: AnimationBehavior.preserve,
  );
  Timer? _keyHold;
  var _focused = false;

  bool get _enabled => widget.onHeld != null;

  void _down() {
    if (_enabled) _fill.forward(from: 0);
  }

  void _onDown(LongPressDownDetails _) => _down();

  void _cancel() {
    _fill.value = 0;
  }

  void _held() {
    _fill.value = 0;
    widget.onHeld?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.space &&
        key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.select) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && _keyHold == null && _enabled) {
      _down();
      _keyHold = Timer(gateHoldDuration, () {
        _keyHold = null;
        _held();
      });
    } else if (event is KeyUpEvent && _keyHold != null) {
      _keyHold!.cancel();
      _keyHold = null;
      _cancel();
    }
    return KeyEventResult.handled;
  }

  @override
  void didUpdateWidget(GateHoldButton old) {
    super.didUpdateWidget(old);
    // Presses turned off mid-hold: drop the hold.
    if (!_enabled) {
      _keyHold?.cancel();
      _keyHold = null;
      _cancel();
    }
  }

  @override
  void dispose() {
    _keyHold?.cancel();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    final color = _enabled ? roles.onAttention : roles.offline;
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      onLongPress: widget.onHeld,
      excludeSemantics: true,
      child: Focus(
        canRequestFocus: _enabled,
        onKeyEvent: _onKey,
        onFocusChange: (f) => setState(() => _focused = f),
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            LongPressGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer
                >(
                  () => LongPressGestureRecognizer(
                    duration: gateHoldDuration,
                    debugOwner: this,
                  ),
                  (r) {
                    r
                      ..onLongPressDown = _onDown
                      ..onLongPressCancel = _cancel
                      ..onLongPress = _held
                      ..onLongPressUp = _cancel;
                  },
                ),
            // Wins a short tap here, so the tile underneath doesn't open.
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  () => TapGestureRecognizer(debugOwner: this),
                  (r) => r..onTap = () {},
                ),
          },
          child: AnimatedBuilder(
            animation: _fill,
            builder: (context, _) => Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(
                  Radius.circular(SignalRadii.button),
                ),
                border: Border.all(color: color, width: _focused ? 4 : 2),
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
      ),
    );
  }
}
