import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/signal_colors.dart';
import 'gate_pin.dart';
import 'gate_tile.dart';
import 'gate_tile_view.dart';

/// One gate on the ZigGate view.
typedef ZigGateEntry = ({String name, GateTileView view});

/// The ZigGate view (docs/design/gate-press.md §3.4b, the ZigGateView
/// mockup): each gate as one big round button with its state, whether the
/// home is reachable, and "More", nothing else. The button follows the
/// tile's states (gate_tile_view.dart) and uses the same callbacks, so the
/// view adds no new way to press. Leaving it goes through
/// [confirmLeaveZigGateView].
class ZigGateView extends StatelessWidget {
  const ZigGateView({
    super.key,
    required this.gates,
    required this.homeOnline,
    this.onPress,
    this.onHoldPress,
    this.onTurnOnEngine,
    this.onMore,
  });

  final List<ZigGateEntry> gates;
  final bool homeOnline;
  final void Function(int gate)? onPress;
  final void Function(int gate)? onHoldPress;
  final VoidCallback? onTurnOnEngine;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    final diameter = gates.length == 1 ? 240.0 : 180.0;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 0),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _Pill(
                  text: homeOnline
                      ? l10n.zigGateHomeOnline
                      : l10n.gateChipCantReach,
                  background: homeOnline ? roles.healthy : roles.stale,
                  foreground: homeOnline ? roles.onHealthy : roles.onStale,
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < gates.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 16,
                            ),
                            child: _BigGate(
                              entry: gates[i],
                              diameter: diameter,
                              onPress: onPress == null
                                  ? null
                                  : () => onPress!(i),
                              onHoldPress: onHoldPress == null
                                  ? null
                                  : () => onHoldPress!(i),
                              onTurnOnEngine: onTurnOnEngine,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextButton(
                onPressed: onMore,
                style: TextButton.styleFrom(
                  minimumSize: const Size(88, 48),
                  foregroundColor: roles.onStale,
                ),
                child: Text(l10n.zigGateMore),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigGate extends StatelessWidget {
  const _BigGate({
    required this.entry,
    required this.diameter,
    this.onPress,
    this.onHoldPress,
    this.onTurnOnEngine,
  });

  final ZigGateEntry entry;
  final double diameter;
  final VoidCallback? onPress;
  final VoidCallback? onHoldPress;
  final VoidCallback? onTurnOnEngine;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final view = entry.view;
    final warning = view.warning == null
        ? null
        : gateWarningText(view.warning!, l10n);
    final label = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final size = Size.square(diameter);
    const circle = CircleBorder();
    final Widget? button = switch (view.action) {
      GateAction.tap || GateAction.tryAgain => FilledButton(
        onPressed: onPress,
        style: FilledButton.styleFrom(
          fixedSize: size,
          shape: circle,
          backgroundColor: roles.active,
          foregroundColor: roles.onActive,
          textStyle: label,
        ),
        child: Text(
          view.action == GateAction.tap
              ? l10n.gateActionOpen
              : l10n.gateActionTryAgain,
          textAlign: TextAlign.center,
        ),
      ),
      GateAction.hold => GateHoldButton(
        diameter: diameter,
        label: l10n.gateActionHold,
        semanticLabel: l10n.gateHoldSemantics(warning ?? ''),
        onHeld: onHoldPress,
      ),
      GateAction.pressed || GateAction.pressing => FilledButton(
        onPressed: null,
        style: FilledButton.styleFrom(
          fixedSize: size,
          shape: circle,
          textStyle: label,
        ),
        child: Text(
          view.action == GateAction.pressed
              ? l10n.gateActionPressed
              : l10n.gateActionPressing,
          textAlign: TextAlign.center,
        ),
      ),
      // Only where the Engine's setup can be reached; the chip says why.
      GateAction.turnOnEngine =>
        onTurnOnEngine == null
            ? null
            : OutlinedButton(
                onPressed: onTurnOnEngine,
                style: OutlinedButton.styleFrom(fixedSize: size, shape: circle),
                child: Text(
                  l10n.gateActionTurnOnEngine,
                  textAlign: TextAlign.center,
                ),
              ),
      GateAction.none => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          entry.name,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        GateChipLabel(view.chip),
        if (button != null) ...[const SizedBox(height: 28), button],
        if (warning != null) ...[
          const SizedBox(height: 12),
          // Read once, inside the hold button's label.
          ExcludeSemantics(
            child: Text(
              warning,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: roles.onAttention,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: const BorderRadius.all(Radius.circular(12)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(color: foreground),
      ),
    ),
  );
}

/// What the phone knows of the Home's gate PIN (`zigdash/gate/pinhash`).
sealed class GatePinKnown {
  const GatePinKnown();

  /// From the retained message (cached per Home), or null if none has
  /// reached this phone yet.
  factory GatePinKnown.fromJson(Object? json) {
    if (GatePinHash.isNoPin(json)) return const GatePinNone();
    if (GatePinHash.isNewer(json)) return const GatePinUnreadable();
    final hash = GatePinHash.fromJson(json);
    return hash == null ? const GatePinUnknown() : GatePinSet(hash);
  }
}

/// A PIN: leaving asks for it.
class GatePinSet extends GatePinKnown {
  const GatePinSet(this.hash);
  final GatePinHash hash;
}

/// The hub says the Home has no PIN (none set yet, or reset on the hub):
/// a plain confirm.
class GatePinNone extends GatePinKnown {
  const GatePinNone();
}

/// Not heard yet, or garbled: every Home with a gate has a PIN, so the
/// view stays until the phone hears it (at home).
class GatePinUnknown extends GatePinKnown {
  const GatePinUnknown();
}

/// A newer format: this app can't check it, so the view stays until
/// ZigDash is updated.
class GatePinUnreadable extends GatePinKnown {
  const GatePinUnreadable();
}

/// Asks to leave the ZigGate view: the gate PIN where the Home has one, a
/// plain confirm where it has none. True when the person may leave.
Future<bool> confirmLeaveZigGateView(
  BuildContext context,
  GatePinKnown pin,
) async {
  final l10n = context.l10n;
  switch (pin) {
    case GatePinSet(:final hash):
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          // Off the UI thread (tens of milliseconds per check on a phone);
          // on the web compute runs it inline.
          builder: (_) =>
              GatePinScreen(check: (pin) => compute(_verifyPin, (hash, pin))),
        ),
      );
      return ok ?? false;
    case GatePinNone():
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.zigGateLeaveTitle),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.zigGateLeave),
            ),
          ],
        ),
      );
      return ok ?? false;
    case GatePinUnknown():
      await _tell(context, l10n.zigGatePinUnknown);
      return false;
    case GatePinUnreadable():
      await _tell(context, l10n.zigGateUpdateToLeave);
      return false;
  }
}

bool _verifyPin((GatePinHash, String) args) => args.$1.verify(args.$2);

Future<void> _tell(BuildContext context, String message) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(MaterialLocalizations.of(context).okButtonLabel),
      ),
    ],
  ),
);

/// The gate PIN pad (the ZigGatePin mockup): it checks itself once the
/// digits match, so there is no OK button; six digits that don't match
/// shake the dots, show "Wrong PIN" for 2 s and start again. Pops true
/// when the PIN matched, false on Cancel.
class GatePinScreen extends StatefulWidget {
  const GatePinScreen({super.key, required this.check});

  /// Whether [pin] is the Home's; asked at 4, 5 and 6 digits, in order.
  final Future<bool> Function(String pin) check;

  @override
  State<GatePinScreen> createState() => _GatePinScreenState();
}

class _GatePinScreenState extends State<GatePinScreen>
    with SingleTickerProviderStateMixin {
  var _pin = '';
  var _wrong = false;
  var _done = false;
  // Matched while another route covered this one: pops once it's back.
  var _matched = false;
  // Bumped when the digits start again, so older checks are dropped.
  var _round = 0;
  // Checks run one after another, so fast typing never skips one.
  Future<void> _checks = Future.value();
  Timer? _wrongTimer;
  // Its length comes from SignalMotion (didChangeDependencies).
  late final AnimationController _shake = AnimationController(vsync: this);

  void _digit(String d) {
    if (_done || _matched || _pin.length >= 6) return;
    setState(() => _pin += d);
    if (_pin.length < 4) return;
    final pin = _pin;
    final round = _round;
    _checks = _checks.then((_) => _check(pin, round)).catchError((_) {});
  }

  Future<void> _check(String pin, int round) async {
    bool current() =>
        mounted &&
        !_done &&
        !_matched &&
        round == _round &&
        _pin.startsWith(pin);
    if (!current()) return;
    bool ok;
    try {
      // A check that never answers mustn't hold up the next one.
      ok = await widget.check(pin).timeout(const Duration(seconds: 5));
    } catch (_) {
      ok = false; // a failed check counts as a wrong PIN, never blocks
    }
    if (!mounted || !current()) return;
    if (ok) {
      _matched = true;
      _popIfMatched();
      return;
    }
    if (pin.length < 6) return;
    setState(() {
      _pin = '';
      _round++;
      _wrong = true;
    });
    if (_shake.duration != Duration.zero) _shake.forward(from: 0);
    _wrongTimer?.cancel();
    _wrongTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _wrong = false);
    });
  }

  void _delete() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _popIfMatched() {
    if (!_matched || _done || !mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _done = true;
    Navigator.of(context).pop(true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shake.duration = SignalMotion.of(context, SignalMotion.standard);
    // Back on top after a dialog or another route: finish a match.
    if (_matched && !_done) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _popIfMatched());
    }
  }

  @override
  void dispose() {
    _wrongTimer?.cancel();
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final dots = math.max(4, _pin.length);
    final ink = theme.colorScheme.onSurface;
    Widget key(String d) => _PadKey(
      onTap: () => _digit(d),
      child: Text(d, style: theme.textTheme.headlineSmall),
    );
    // Back (button or gesture) ends it like Cancel: a late match then
    // pops nothing more.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _done = true;
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.gatePinTitle,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 28),
                  AnimatedBuilder(
                    animation: _shake,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                        math.sin(_shake.value * math.pi * 6) *
                            12 *
                            (1 - _shake.value),
                        0,
                      ),
                      child: child,
                    ),
                    child: Semantics(
                      label: l10n.gatePinDots(_pin.length),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < dots; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i < _pin.length ? ink : null,
                                    border: i < _pin.length
                                        ? null
                                        : Border.all(
                                            color: roles.onStale,
                                            width: 2,
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: Center(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _wrong ? l10n.gatePinWrong : '',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: roles.onAttention,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Digits stay in phone order in Hebrew too.
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SizedBox(
                      width: 300,
                      child: GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 92 / 64,
                        children: [
                          for (final d in '123456789'.split('')) key(d),
                          TextButton(
                            onPressed: () {
                              if (_done) return;
                              _done = true;
                              Navigator.of(context).pop(false);
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: roles.onStale,
                            ),
                            child: Text(l10n.cancel),
                          ),
                          key('0'),
                          IconButton(
                            onPressed: _delete,
                            tooltip: l10n.gatePinDelete,
                            icon: const Icon(Icons.backspace_outlined),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: Theme.of(context).cardTheme.color ?? SignalColors.of(context).idle,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(child: child),
      ),
    ),
  );
}
