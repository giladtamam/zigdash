import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../core/theme/motion.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import '../../../core/theme/tokens.dart';
import '../../discovery/models/z2m_device.dart';
import '../device_tiles.dart' show deviceModelLabel;

/// The pairing's look from 3.9 (add-menu-device-pages.md §3, the canvas's
/// Add device screen): a radar with Searching… and Stop, and a card per
/// device that joins. The pairing logic stays in pairing_sheet.dart.

/// What a pairing session showed so far, for the `pair` event: a device
/// Ready, one failed, the time ran out.
typedef PairingProgress = ({bool ready, bool failed, bool ended});

/// What a Ready card shows [beside] its name (Added, On a dashboard) or
/// [below] it (Add to dashboard).
typedef PairCardAction = ({Widget? beside, Widget? below});

/// What the pairing screen offers on a Ready card, for [device] as the
/// device list or its interview shows it (null: neither has it).
typedef PairReadyAction =
    PairCardAction Function(BuildContext context, Z2mDevice? device);

/// The second line of a Ready card: vendor and model.
String? pairModelLine(Z2mDevice? device) =>
    device == null ? null : deviceModelLabel(device);

/// The radar above the cards. Until the broker took permit_join:
/// Connecting…, still, and Stop. While it searches: rings, "Press the
/// device's button" until a device joins, Searching… (no countdown: the
/// time is Zigbee2MQTT's) and Stop. When the time ran out: Nothing joined
/// (if nothing did) and [onTryAgain].
class PairingRadar extends StatefulWidget {
  const PairingRadar({
    super.key,
    required this.secondsLeft,
    required this.joined,
    required this.onStop,
    this.onTryAgain,
    this.connecting = false,
    this.connectingLine,
    this.searching = true,
  });

  /// 0 when the time ran out.
  final int secondsLeft;

  /// A device joined: its card says the rest.
  final bool joined;

  /// permit_join has not gone out yet (the broker is not there).
  final bool connecting;

  /// Said instead of Connecting… while [connecting] (why it waits).
  final String? connectingLine;

  /// False: open, but nothing to ask for (no instruction, no rings).
  final bool searching;
  final VoidCallback onStop;

  /// Shown when the time ran out; null hides it.
  final VoidCallback? onTryAgain;

  @override
  State<PairingRadar> createState() => _PairingRadarState();
}

/// The radar's size, and how far its largest ring reaches past it.
const _radar = 160.0;
const _ringFrom = 0.55;
const _ringTo = 1.55;
const _ringReach = _radar * (_ringTo - 1) / 2;

/// Above the radar: with the 16 dp the pairing sets above it, room for
/// the largest ring under the app bar, uncut.
@visibleForTesting
const pairRadarTop = _ringReach - 16;

class _PairingRadarState extends State<PairingRadar>
    with SingleTickerProviderStateMixin {
  // One ring's pulse; the rings follow each other through it.
  late final _pulse = AnimationController(
    vsync: this,
    duration: SignalMotion.of(context, SignalMotion.radarPulse),
  );

  bool get _open => widget.secondsLeft > 0;

  bool get _pulsing => _open && widget.searching && !widget.connecting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(PairingRadar old) {
    super.didUpdateWidget(old);
    _animate();
  }

  /// Rings only while it searches, and never with animations off.
  void _animate() {
    final period = SignalMotion.of(context, SignalMotion.radarPulse);
    if (_pulsing && period > Duration.zero) {
      if (!_pulse.isAnimating) _pulse.repeat(period: period);
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roles = SignalColors.of(context);
    final muted = scheme.onSurfaceVariant;
    final rings = widget.joined ? 2 : 3;

    Widget circle(double inset) => Positioned.fill(
      left: inset,
      top: inset,
      right: inset,
      bottom: inset,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: roles.hairline),
        ),
      ),
    );

    final radar = SizedBox.square(
      dimension: _radar,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (_pulse.isAnimating)
            for (var i = 0; i < rings; i++)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, child) {
                    final t = (_pulse.value + i / rings) % 1;
                    return Opacity(
                      opacity: 0.85 * (1 - t),
                      child: Transform.scale(
                        scale: _ringFrom + (_ringTo - _ringFrom) * t,
                        child: child,
                      ),
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: roles.active.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
          circle(0),
          circle(30),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: roles.idle,
              border: Border.all(color: roles.hairline),
            ),
            child: SignalIcon(
              _open ? Symbols.sensors : Symbols.sensorsOff,
              size: 36,
              color: _pulsing ? roles.active : muted,
            ),
          ),
        ],
      ),
    );

    final tryAgain = widget.onTryAgain;
    return SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          const SizedBox(height: pairRadarTop),
          radar,
          const SizedBox(height: 14),
          if (_open) ...[
            if (widget.searching && !widget.connecting && !widget.joined) ...[
              Text(
                l10n.pairPressButton,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
            ],
            Text(
              widget.connecting
                  ? widget.connectingLine ?? l10n.connectionConnecting
                  : l10n.pairSearching,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onSurface,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 22),
              ),
              onPressed: widget.onStop,
              child: Text(l10n.devicesPairingStop),
            ),
          ] else ...[
            if (!widget.joined) ...[
              Text(
                l10n.pairNothingJoined,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
            ],
            if (tryAgain != null) PairTryAgainButton(onPressed: tryAgain),
          ],
        ],
      ),
    );
  }
}

/// A button's label while its action works: a small spinner in the
/// label's colour, then [label] (Setting up…).
class PairBusyLabel extends StatelessWidget {
  const PairBusyLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = DefaultTextStyle.of(context).style.color;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 10,
      children: [
        SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        ),
        Text(label),
      ],
    );
  }
}

/// Try again in the accent colour, outlined: amber in the dark theme.
class PairTryAgainButton extends StatelessWidget {
  const PairTryAgainButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary,
        side: BorderSide(color: scheme.primary),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
      onPressed: onPressed,
      child: Text(context.l10n.setupTryAgain),
    );
  }
}

/// One device on the pairing screen, laid out like a list tile: [leading]
/// icon, [title], [subtitle], [trailing]; [below] spans the card under
/// them (Add to dashboard, Try again).
class PairCard extends StatelessWidget {
  const PairCard({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.below,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roles = SignalColors.of(context);
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    final below = this.below;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsets.fromLTRB(14, 12, 14, below == null ? 12 : 14),
      decoration: ShapeDecoration(
        color: roles.idle,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(SignalRadii.button),
          side: BorderSide(color: roles.hairline),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Read as one: its state and name.
              Expanded(
                child: MergeSemantics(
                  child: Row(
                    children: [
                      leading,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: theme.textTheme.titleMedium),
                            if (subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color:
                                      subtitleColor ??
                                      theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing],
            ],
          ),
          if (below != null) ...[const SizedBox(height: 12), below],
        ],
      ),
    );
  }
}
