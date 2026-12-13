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
    this.onOpenDetails,
  });

  final String name;
  final GateTileView view;

  /// A one-tap press (Open gate, Try again): the hub opens only a closed
  /// gate. Disabled while a press is on its way ("Pressing…").
  final VoidCallback? onPress;

  /// A press after a 1 s hold: may stop or close the gate.
  final VoidCallback? onHoldPress;

  /// The header (name and chip), the only part that opens the details.
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, l10n);
    // The chip goes under the name when both don't fit on one line (a
    // half-width tile, large text, a long translation), so the name keeps
    // its room. A Wrap, not a LayoutBuilder: the grid sizes its rows with
    // IntrinsicHeight.
    final header = Align(
      alignment: AlignmentDirectional.centerStart,
      // Full width, so a chip on the name's line sits at the end.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge,
            ),
            // A header that opens something says so with an arrow
            // (people-navigation.md, change 8), in one piece with the chip:
            // the name keeps the header's whole width, and the arrow never
            // ends up alone on a line.
            if (onOpenDetails == null)
              GateChipLabel(view.chip)
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A long state still wraps inside its pill.
                  Flexible(child: GateChipLabel(view.chip)),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Icon(
                      Icons.chevron_right,
                      key: const Key('gate-tile-opens'),
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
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
                child: header,
              ),
            ),
          ),
          if (view.action != GateAction.none) ...[
            const SizedBox(height: 14),
            GateActionButton(
              view: view,
              onPress: onPress,
              onHoldPress: onHoldPress,
              claimEarly: true,
            ),
          ],
          if (warning != null) ...[
            const SizedBox(height: 8),
            GateWarningLine(warning),
          ],
        ],
      ),
    );
  }
}

/// A gate's one action as [view] says (gate-press.md §3.4): Open gate, Try
/// again, the hold button, or Pressing… / Pressed. The tile and the gate's
/// page both draw it; the callbacks send nothing themselves.
class GateActionButton extends StatelessWidget {
  const GateActionButton({
    super.key,
    required this.view,
    this.onPress,
    this.onHoldPress,
    this.claimEarly = false,
  });

  final GateTileView view;
  final VoidCallback? onPress;
  final VoidCallback? onHoldPress;

  /// The hold button's [GateHoldButton.claimEarly]: on wherever a parent
  /// has its own long press (a dashboard tile), or that parent wins.
  final bool claimEarly;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, l10n);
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
      case GateAction.tapPress:
        // The hold's press on one tap: [onHoldPress], never [onPress]
        // (a tap's press expects a closed gate; the hub would refuse it).
        // Its own node, as the hold button is: on the gate's page it
        // would otherwise merge with the chip above it.
        return Semantics(
          container: true,
          button: true,
          enabled: onHoldPress != null,
          label: l10n.gatePressSemantics(warning ?? ''),
          excludeSemantics: true,
          onTap: onHoldPress,
          child: FilledButton(
            onPressed: onHoldPress,
            style: FilledButton.styleFrom(
              minimumSize: size,
              shape: shape,
              backgroundColor: roles.active,
              foregroundColor: roles.onActive,
            ),
            child: Text(l10n.gateActionPress),
          ),
        );
      case GateAction.hold:
        return GateHoldButton(
          label: l10n.gateActionHold,
          semanticLabel: l10n.gateHoldSemantics(warning ?? ''),
          onHeld: onHoldPress,
          claimEarly: claimEarly,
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
      case GateAction.none:
        return const SizedBox.shrink();
    }
  }
}

/// The line under a hold button ([gateWarningText]), read once inside the
/// button's own label.
class GateWarningLine extends StatelessWidget {
  const GateWarningLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: SignalColors.of(context).onAttention,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

String gateWarningText(GateWarning w, AppLocalizations l10n) => switch (w) {
  GateWarning.mayClose => l10n.gateWarnMayClose,
};

String gateChipText(GateChip c, AppLocalizations l10n) => switch (c) {
  GateChip.closed => l10n.gateChipClosed,
  GateChip.open => l10n.gateChipOpen,
  GateChip.opening => l10n.gateChipOpening,
  GateChip.pressed => l10n.gateActionPressed,
  GateChip.noSensor => l10n.gateChipNoSensor,
  GateChip.unknown => l10n.gateChipUnknown,
  GateChip.notPressed => l10n.gateChipNotPressed,
  GateChip.notResponding => l10n.gateChipNotResponding,
  GateChip.cantReachGate => l10n.gateChipCantReach,
  GateChip.updateApp => l10n.gateChipUpdateApp,
  GateChip.checking => l10n.gateChipChecking,
  GateChip.atHomeOnly => l10n.gateChipAtHomeOnly,
};

/// A gate's one-line state, coloured by what it means.
class GateChipLabel extends StatelessWidget {
  const GateChipLabel(this.chip, {super.key, this.large = false});

  final GateChip chip;

  /// The gate page's hero: a larger chip (board 5).
  final bool large;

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
        padding: large
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          gateChipText(chip, context.l10n),
          // A long state that wraps in a half-width tile stays centred in its pill.
          textAlign: TextAlign.center,
          style:
              (large
                      ? Theme.of(context).textTheme.titleMedium
                      : Theme.of(context).textTheme.labelLarge)
                  ?.copyWith(
                    color: fg,
                    fontWeight: large ? FontWeight.w600 : null,
                  ),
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
    this.claimEarly = false,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onHeld;

  /// Inside a dashboard tile, whose own long press (its options, 500 ms)
  /// would take the touch first: a still finger is the hold's at 400 ms.
  /// Elsewhere nothing competes, and a finger that rests and then drags
  /// still scrolls until the hold presses.
  final bool claimEarly;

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
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _GateHoldRecognizer:
                GestureRecognizerFactoryWithHandlers<_GateHoldRecognizer>(
                  () => _GateHoldRecognizer(
                    claimWhen: () => widget.claimEarly && _hold == _Hold.touch,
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

enum _Hold { none, touch, key }

/// The button's 1 s hold. With [claimWhen] (a dashboard tile), a still
/// finger is claimed at [claimAfter], before the tile's own long press at
/// 500 ms; a scroll that starts on the button moves past the slop before
/// that and still scrolls. A hold that loses the touch (a scroll won it)
/// is cancelled, so the fill doesn't stay full.
class _GateHoldRecognizer extends LongPressGestureRecognizer {
  _GateHoldRecognizer({required this.claimWhen, super.debugOwner})
    : super(duration: gateHoldDuration);

  static const claimAfter = Duration(milliseconds: 400);

  final bool Function() claimWhen;
  Timer? _claim;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    // A second finger doesn't move the first one's claim.
    if (event.pointer != primaryPointer) return;
    _claim?.cancel();
    final pointer = event.pointer;
    _claim = Timer(claimAfter, () {
      if (state == GestureRecognizerState.possible && claimWhen()) {
        resolvePointer(pointer, GestureDisposition.accepted);
      }
    });
  }

  @override
  void rejectGesture(int pointer) {
    // Losing the arena calls no callback of its own.
    if (pointer == primaryPointer && state == GestureRecognizerState.possible) {
      if (onLongPressCancel != null) {
        invokeCallback<void>('onLongPressCancel', onLongPressCancel!);
      }
    }
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _claim?.cancel();
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  void dispose() {
    _claim?.cancel();
    super.dispose();
  }
}
