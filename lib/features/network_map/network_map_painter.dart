import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/signal_colors.dart';
import '../../core/theme/signal_icons.dart';
import '../../core/theme/tokens.dart';
import 'network_map_layout.dart';
import 'network_map_model.dart';

/// The colours a map is drawn in.
class NetMapLook {
  const NetMapLook({
    required this.ground,
    required this.ring,
    required this.amber,
    required this.onAmber,
    required this.tile,
    required this.raised,
    required this.edge,
    required this.link,
    required this.weak,
    required this.weakFill,
    required this.ink,
    required this.inkMuted,
  });

  final Color ground;
  final Color ring;
  final Color amber;
  final Color onAmber;
  final Color tile;
  final Color raised;

  /// The outline of an end device, and of a router that didn't answer.
  final Color edge;

  /// A link from a router to an end device.
  final Color link;
  final Color weak;
  final Color weakFill;
  final Color ink;
  final Color inkMuted;

  factory NetMapLook.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final signal = SignalColors.of(context);
    return NetMapLook(
      ground: scheme.surface,
      ring: signal.hairline,
      amber: signal.active,
      onAmber: signal.onActive,
      tile: signal.idle,
      raised: signal.raised,
      edge: signal.offline,
      link: scheme.onSurfaceVariant.withValues(alpha: 0.55),
      weak: signal.onAttention,
      weakFill: signal.attention,
      ink: scheme.onSurface,
      inkMuted: scheme.onSurfaceVariant,
    );
  }

  /// The dark look, whatever the phone's theme: the shared picture.
  static const dark = NetMapLook(
    ground: SignalPalette.groundDark,
    ring: SignalPalette.hairlineDark,
    amber: SignalPalette.amberDark,
    onAmber: SignalPalette.onAmber,
    tile: SignalPalette.tileDark,
    raised: SignalPalette.raisedDark,
    edge: Color(0xFF6B6352),
    link: Color(0xFF6B6352),
    weak: SignalPalette.onAttentionDark,
    weakFill: SignalPalette.attentionDark,
    ink: SignalPalette.inkDark,
    inkMuted: SignalPalette.inkVariantDark,
  );
}

const netHubRadius = 28.0;
const netRouterRadius = 20.0;
const netLeafRadius = 15.0;

double netRadiusOf(NetNodeKind kind) => switch (kind) {
  NetNodeKind.hub => netHubRadius,
  NetNodeKind.router => netRouterRadius,
  NetNodeKind.endDevice => netLeafRadius,
};

/// The direction a name reads in: right to left when its first letter is
/// Hebrew or Arabic.
TextDirection netTextDirection(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) || (r >= 0xFB1D && r <= 0xFEFC)) {
      return TextDirection.rtl;
    }
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || r >= 0xC0) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}

/// Draws the connected part of a map: rings, links, devices and their
/// names. Painted in the layout's own coordinates, moved so that
/// `layout.bounds` starts at the canvas origin.
class NetMapPainter extends CustomPainter {
  NetMapPainter({
    required this.map,
    required this.layout,
    required this.look,
    required this.hubLabel,
    this.selected,
    this.labelOf,
    this.labelScale = 1,
  });

  final NetMap map;
  final NetLayout layout;
  final NetMapLook look;
  final String hubLabel;

  /// The device whose sheet is open.
  final String? selected;

  /// The name under a device; null draws none. Left out: the app's name
  /// for every device.
  final String? Function(NetNode node)? labelOf;

  /// Makes the names larger (a picture drawn small).
  final double labelScale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(-layout.bounds.left, -layout.bounds.top);
    final at = layout.at;

    // Rings the routers sit on.
    final rings = <int>{};
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = look.ring;
    for (final n in map.nodes) {
      final p = at[n.ieee];
      if (p == null || n.kind != NetNodeKind.router) continue;
      if (rings.add(p.distance.round())) {
        canvas.drawCircle(Offset.zero, p.distance, ringPaint);
      }
    }

    // Links, weak ones last so they stay on top.
    final nodes = [for (final n in map.nodes) if (at[n.ieee] != null) n];
    for (final weak in [false, true]) {
      for (final n in nodes) {
        final parent = n.parent == null ? null : at[n.parent];
        if (parent == null || n.weak != weak) continue;
        final to = at[n.ieee]!;
        if (weak) {
          _dashed(
            canvas,
            parent,
            to,
            Paint()
              ..color = look.weak
              ..strokeWidth = 2.5
              ..strokeCap = StrokeCap.round,
          );
        } else {
          final trunk = n.kind == NetNodeKind.router && !n.failed;
          canvas.drawLine(
            parent,
            to,
            Paint()
              ..color = trunk ? look.amber.withValues(alpha: 0.75) : look.link
              ..strokeWidth = trunk ? 2 : 1.5
              ..strokeCap = StrokeCap.round,
          );
        }
      }
    }

    for (final n in nodes) {
      _node(canvas, n, at[n.ieee]!);
    }
    for (final n in nodes) {
      final text = n.kind == NetNodeKind.hub
          ? hubLabel
          : (labelOf == null ? n.name : labelOf!(n));
      if (text != null && text.isNotEmpty) _label(canvas, n, at[n.ieee]!, text);
    }
    canvas.restore();
  }

  void _node(Canvas canvas, NetNode n, Offset c) {
    final r = netRadiusOf(n.kind);
    if (n.ieee == selected) {
      canvas.drawCircle(
        c,
        r + 9,
        Paint()..color = (n.weak ? look.weak : look.amber).withValues(alpha: 0.18),
      );
      canvas.drawCircle(
        c,
        r + 9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = n.weak ? look.weak : look.amber,
      );
    }
    final Color fill, line, icon;
    var width = 1.5;
    switch (n.kind) {
      case NetNodeKind.hub:
        canvas.drawCircle(
          c,
          r + 8,
          Paint()..color = look.amber.withValues(alpha: 0.14),
        );
        fill = look.amber;
        line = look.amber;
        icon = look.onAmber;
      case NetNodeKind.router:
        fill = look.tile;
        line = n.failed ? look.edge : (n.weak ? look.weak : look.amber);
        icon = line;
      case NetNodeKind.endDevice:
        fill = n.weak ? look.weakFill : look.raised;
        line = n.weak ? look.weak : look.edge;
        icon = n.weak ? look.weak : look.inkMuted;
        width = n.weak ? 1.5 : 1;
    }
    canvas.drawCircle(c, r, Paint()..color = fill);
    canvas.drawCircle(
      c,
      r - width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = line,
    );
    final glyph = switch (n.kind) {
      NetNodeKind.hub => Symbols.sensors,
      NetNodeKind.router => Symbols.router,
      NetNodeKind.endDevice => Symbols.batteryStd,
    };
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(glyph.codePoint),
        style: TextStyle(
          fontFamily: glyph.fontFamily,
          package: glyph.fontPackage,
          fontSize: r * (n.kind == NetNodeKind.hub ? 1.0 : 1.05),
          color: icon,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  void _label(Canvas canvas, NetNode n, Offset c, String text) {
    final hub = n.kind == NetNodeKind.hub;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: hub ? SignalFonts.display : SignalFonts.body,
          fontFamilyFallback: SignalFonts.fallback,
          fontSize: (hub ? 12 : 11) * labelScale,
          fontWeight: hub
              ? FontWeight.w600
              : (n.kind == NetNodeKind.router
                    ? FontWeight.w500
                    : FontWeight.w400),
          color: n.kind == NetNodeKind.endDevice ? look.inkMuted : look.ink,
          height: 1.2,
        ),
      ),
      textDirection: netTextDirection(text),
      textAlign: TextAlign.center,
      // Two lines inside the device's own slot, so neighbours' names
      // don't run into each other.
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: netSlot - 8);
    final top = c.dy + netRadiusOf(n.kind) + (hub ? 13 : 4);
    final left = c.dx - tp.width / 2;
    canvas.drawRRect(
      RRect.fromLTRBR(
        left - 4,
        top,
        left + tp.width + 4,
        top + tp.height,
        const Radius.circular(4),
      ),
      Paint()..color = look.ground,
    );
    tp.paint(canvas, Offset(left, top));
    tp.dispose();
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 2.0, gap = 7.0;
    final length = (b - a).distance;
    if (length == 0) return;
    final unit = (b - a) / length;
    for (var d = 0.0; d < length; d += dash + gap) {
      canvas.drawLine(
        a + unit * d,
        a + unit * math.min(d + dash, length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(NetMapPainter old) =>
      old.map != map ||
      old.layout != layout ||
      old.selected != selected ||
      old.hubLabel != hubLabel ||
      old.labelScale != labelScale ||
      old.look != look;
}
