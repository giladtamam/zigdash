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
    this.run,
    this.pressSeconds,
  });

  final String name;
  final GateTileView view;

  /// The accepted press and the relay's hold, for the line on the button
  /// ([GateActionButton.run], [GateActionButton.pressSeconds]).
  final GatePressRun? run;
  final num? pressSeconds;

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
          // The name and the chip are one node: read once, with the name,
          // when a press's outcome comes (gate-polish.md §2).
          Semantics(
            button: onOpenDetails != null,
            liveRegion: view.outcome,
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
              run: run,
              pressSeconds: pressSeconds,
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
///
/// Pressed shows the press (gate-polish.md §2): the action colour and a
/// tick and, for a relay ([pressSeconds]), a line along the bottom edge and
/// a glow behind it while the relay holds, counted from [run] on its clock.
/// The line is where that clock says, also after its tickers were off
/// under a page: never behind it, and never run twice.
class GateActionButton extends StatefulWidget {
  const GateActionButton({
    super.key,
    required this.view,
    this.onPress,
    this.onHoldPress,
    this.claimEarly = false,
    this.run,
    this.pressSeconds,
  });

  final GateTileView view;
  final VoidCallback? onPress;
  final VoidCallback? onHoldPress;

  /// The hold button's [GateHoldButton.claimEarly]: on wherever a parent
  /// has its own long press (a dashboard tile), or that parent wins.
  final bool claimEarly;

  /// The accepted press while the button shows Pressed.
  final GatePressRun? run;

  /// How long the relay holds a press (0.5–3 s): the line's length. Null
  /// draws no line (a controller).
  final num? pressSeconds;

  @override
  State<GateActionButton> createState() => _GateActionButtonState();
}

/// The press's line and glow: not drawn, running, or fading at the end.
enum _Line { none, running, fading }

class _GateActionButtonState extends State<GateActionButton>
    with SingleTickerProviderStateMixin {
  // Drawing only, as the hold's fill: its length goes through SignalMotion
  // (zero with animations off, and then no line at all).
  late final AnimationController _line = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_onStatus);

  var _phase = _Line.none;

  // The run being drawn, and whether its tickers were on when last seen.
  Duration? _at;
  var _tickers = false;
  var _started = false;

  Duration? get _length {
    final s = widget.pressSeconds;
    return s == null ? null : Duration(milliseconds: (s * 1000).round());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _line.duration = SignalMotion.of(context, _length ?? Duration.zero);
    // Off under a page that covers the dashboard: back on, the line is set
    // again from the clock, so it never runs behind it.
    final on = TickerMode.valuesOf(context).enabled;
    final back = on && !_tickers;
    _tickers = on;
    if (!_started || back) {
      _started = true;
      _sync();
    }
  }

  @override
  void didUpdateWidget(GateActionButton old) {
    super.didUpdateWidget(old);
    if (widget.pressSeconds != old.pressSeconds) {
      _line.duration = SignalMotion.of(context, _length ?? Duration.zero);
    }
    if (widget.run?.at != _at ||
        widget.view.action != old.view.action ||
        widget.pressSeconds != old.pressSeconds) {
      _sync();
    }
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  /// The line from the run's clock: where it is now, then the rest of it.
  /// At or past its end, late, with no length or no motion: nothing shows,
  /// and nothing fades.
  void _sync() {
    final run = widget.run;
    final length = _length;
    _at = run?.at;
    _line.stop();
    final ran = run == null ? null : run.now() - run.at;
    if (run == null ||
        ran == null ||
        run.late ||
        length == null ||
        length <= Duration.zero ||
        widget.view.action != GateAction.pressed ||
        _line.duration == Duration.zero ||
        ran >= length) {
      _phase = _Line.none;
      _line.value = 0;
      return;
    }
    _phase = _Line.running;
    _line.value = ran.isNegative
        ? 0
        : ran.inMicroseconds / length.inMicroseconds;
    unawaited(_line.forward());
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _phase == _Line.running &&
        mounted) {
      setState(() => _phase = _Line.fading);
    }
  }

  void _faded() {
    if (mounted && _phase == _Line.fading) {
      setState(() => _phase = _Line.none);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.view.action == GateAction.none) return const SizedBox.shrink();
    // One screen-reader node in every state with a button (gate-polish.md
    // §2; `none` has neither). A press
    // swaps the widgets under it: the tap's button, Pressing… and Pressed
    // with their line, the hold's button, and back. A node that went with
    // them would send TalkBack's focus to the gate's name, read again.
    return MergeSemantics(child: _button(context));
  }

  Widget _button(BuildContext context) {
    final view = widget.view;
    final onPress = widget.onPress;
    final onHoldPress = widget.onHoldPress;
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
          claimEarly: widget.claimEarly,
        );
      case GateAction.pressed:
      case GateAction.pressing:
        // One button for both, so Pressing… turns into Pressed in place:
        // the fill at once, with the click; the label's colour follows.
        final pressed = view.action == GateAction.pressed;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: _glow(roles)),
            FilledButton(
              onPressed: null,
              style: FilledButton.styleFrom(
                minimumSize: size,
                shape: shape,
                // Both labels stay on one line, so the button keeps its
                // 56 dp from tap to Pressed and no tile moves: less room
                // at the sides, and a long word in large text is drawn a
                // little smaller rather than broken or cut (a half-width
                // tile leaves the words about 84 dp).
                padding: const EdgeInsets.symmetric(horizontal: 12),
                disabledBackgroundColor: pressed ? roles.active : null,
                disabledForegroundColor: pressed ? roles.onActive : null,
                animationDuration: SignalMotion.of(
                  context,
                  SignalMotion.stateChange,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: pressed
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check, size: 18),
                          const SizedBox(width: 6),
                          Text(l10n.gateActionPressed),
                        ],
                      )
                    : Text(l10n.gateActionPressing),
              ),
            ),
            Positioned.fill(child: _pressLine(roles)),
          ],
        );
      case GateAction.none:
        return const SizedBox.shrink();
    }
  }

  /// The glow behind the button while the relay holds: a 10 dp blur, inside
  /// the cards' 14 dp edge, so nothing clips it. It fades by its own colour,
  /// never under an opacity: Impeller draws a blurred shadow under one at
  /// full strength, so it would stay bright and then vanish.
  Widget _glow(SignalColors roles) {
    if (_phase == _Line.none) return const SizedBox.shrink();
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _phase == _Line.running ? 0.4 : 0),
        duration: SignalMotion.of(context, SignalMotion.standard),
        builder: (context, alpha, _) => DecoratedBox(
          key: const Key('gate-press-glow'),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(
              Radius.circular(SignalRadii.button),
            ),
            boxShadow: [
              BoxShadow(
                color: roles.active.withValues(alpha: alpha),
                blurRadius: 10,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The 3 dp line along the bottom edge, inside the rounded corners, from
  /// the start side (the right in Hebrew).
  Widget _pressLine(SignalColors roles) {
    if (_phase == _Line.none) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _phase == _Line.running ? 1 : 0,
        duration: SignalMotion.of(context, SignalMotion.standard),
        onEnd: _faded,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(
            Radius.circular(SignalRadii.button),
          ),
          child: Align(
            alignment: AlignmentDirectional.bottomStart,
            child: AnimatedBuilder(
              animation: _line,
              builder: (context, _) => FractionallySizedBox(
                key: const Key('gate-press-line'),
                widthFactor: _phase == _Line.fading ? 1 : _line.value,
                child: SizedBox(
                  height: 3,
                  child: ColoredBox(
                    color: roles.onActive.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
