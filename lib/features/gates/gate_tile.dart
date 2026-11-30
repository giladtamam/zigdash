import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/motion.dart';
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

  /// A one-tap press (Open gate, Try again): the hub opens only a closed
  /// gate. Disabled while a press is on its way ("Pressing…").
  final VoidCallback? onPress;

  /// A press after a 1 s hold: may stop or close the gate.
  final VoidCallback? onHoldPress;
  final VoidCallback? onTurnOnEngine;

  /// The header (name and chip), the only part that opens the details.
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, l10n);
    // Only the header opens the details: the action sits outside any tile
    // tap target, so holding it never ripples the tile and a tap on a
    // disabled button (a double tap on Open gate) goes nowhere.
    return SignalTileCard(
      on: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: onOpenDetails != null,
            child: InkWell(
              onTap: onOpenDetails,
              borderRadius: const BorderRadius.all(
                Radius.circular(SignalRadii.chip),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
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
                    GateChipLabel(view.chip),
                  ],
                ),
              ),
            ),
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
      case GateAction.pressing:
        return FilledButton(
          onPressed: null,
          style: FilledButton.styleFrom(minimumSize: size, shape: shape),
          child: Text(
            view.action == GateAction.pressed
                ? l10n.gateActionPressed
                : l10n.gateActionPressing,
          ),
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
  GateChip.checking => l10n.gateChipChecking,
  GateChip.atHomeOnly => l10n.gateChipAtHomeOnly,
};

/// A gate's one-line state, coloured by what it means.
class GateChipLabel extends StatelessWidget {
  const GateChipLabel(this.chip, {super.key});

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
/// button's own tap recognizer just ends a short tap there. Keyboards and switch control hold Space or Enter for the same
/// time; screen readers get a long-press action with [semanticLabel].
class GateHoldButton extends StatefulWidget {
  const GateHoldButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    this.onHeld,
    this.diameter,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onHeld;

  /// A round button of this size (the ZigGate view); null: the tile's
  /// full-width 56 px one.
  final double? diameter;

  @override
  State<GateHoldButton> createState() => _GateHoldButtonState();
}

class _GateHoldButtonState extends State<GateHoldButton>
    with SingleTickerProviderStateMixin {
  // Drawing only: the press never waits on it. Its length comes from
  // SignalMotion (didChangeDependencies): with animations off it is zero
  // and the fill isn't drawn at all, while the hold still takes 1 s.
  late final AnimationController _fill = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fill.duration = SignalMotion.of(context, gateHoldDuration);
  }

  void _startFill() {
    if (_fill.duration != Duration.zero) _fill.forward(from: 0);
  }

  Timer? _keyHold;
  var _focused = false;

  // The hold in progress, if any: a touch or a key, never both, and it must
  // have started while enabled and not been cancelled since.
  _Hold _hold = _Hold.none;
  late final AppLifecycleListener _life = AppLifecycleListener(
    onInactive: _cancelAll,
    onHide: _cancelAll,
    onPause: _cancelAll,
  );

  bool get _enabled => widget.onHeld != null;

  @override
  void initState() {
    super.initState();
    _life; // listen from the start
  }

  void _onDown(LongPressDownDetails _) {
    if (!_enabled || _hold != _Hold.none) return;
    _hold = _Hold.touch;
    _startFill();
  }

  void _cancelTouch() {
    if (_hold != _Hold.touch) return;
    _hold = _Hold.none;
    _fill.value = 0;
  }

  void _touchHeld() {
    if (_hold != _Hold.touch) return;
    _hold = _Hold.none;
    _fill.value = 0;
    widget.onHeld?.call();
  }

  void _cancelAll() {
    _keyHold?.cancel();
    _keyHold = null;
    _hold = _Hold.none;
    _fill.value = 0;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.space &&
        key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.select) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && _hold == _Hold.none && _enabled) {
      _hold = _Hold.key;
      _startFill();
      _keyHold = Timer(gateHoldDuration, () {
        _keyHold = null;
        if (_hold != _Hold.key) return;
        _hold = _Hold.none;
        _fill.value = 0;
        widget.onHeld?.call();
      });
    } else if (event is KeyUpEvent && _hold == _Hold.key) {
      _cancelAll();
    }
    return KeyEventResult.handled;
  }

  @override
  void didUpdateWidget(GateHoldButton old) {
    super.didUpdateWidget(old);
    // Presses turned off mid-hold: drop the hold (it doesn't resume).
    if (!_enabled) _cancelAll();
  }

  @override
  void dispose() {
    _keyHold?.cancel();
    _life.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    final color = _enabled ? roles.onAttention : roles.offline;
    return Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      onLongPress: widget.onHeld,
      excludeSemantics: true,
      child: Focus(
        canRequestFocus: _enabled,
        onKeyEvent: _onKey,
        onFocusChange: (f) {
          // A key hold ends when focus leaves: its key-up goes elsewhere.
          if (!f) _cancelAll();
          setState(() => _focused = f);
        },
        // A round button takes touches only inside its circle.
        child: _clip(
          RawGestureDetector(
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
                        ..onLongPressCancel = _cancelTouch
                        ..onLongPress = _touchHeld
                        ..onLongPressUp = _cancelTouch;
                    },
                  ),
              // Ends a short tap here without a press.
              TapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    () => TapGestureRecognizer(debugOwner: this),
                    (r) => r..onTap = () {},
                  ),
            },
            child: AnimatedBuilder(
              animation: _fill,
              builder: (context, _) => Container(
                height: widget.diameter ?? 56,
                width: widget.diameter,
                alignment: Alignment.center,
                // Keeps wrapped text inside the circle.
                padding: widget.diameter == null
                    ? null
                    : EdgeInsets.all(widget.diameter! * 0.15),
                decoration: BoxDecoration(
                  shape: widget.diameter == null
                      ? BoxShape.rectangle
                      : BoxShape.circle,
                  borderRadius: widget.diameter == null
                      ? const BorderRadius.all(
                          Radius.circular(SignalRadii.button),
                        )
                      : null,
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
                  textAlign: TextAlign.center,
                  style:
                      (widget.diameter == null
                              ? Theme.of(context).textTheme.titleMedium
                              : Theme.of(context).textTheme.headlineSmall)
                          ?.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _clip(Widget child) =>
      widget.diameter == null ? child : ClipOval(child: child);
}

enum _Hold { none, touch, key }
