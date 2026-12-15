import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../core/theme/signal_colors.dart';
import '../../core/theme/signal_icons.dart';
import '../../l10n/app_localizations.dart';
import '../panels/widgets/panel_reliability_frame.dart' show formatValueAge;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'network_map_layout.dart';
import 'network_map_model.dart';
import 'network_map_painter.dart';
import 'network_map_providers.dart';
import 'network_map_share.dart';

/// The Zigbee network map (docs/design/network-map.md): who talks through
/// whom, from Zigbee2MQTT's own scan. Devices › ⋯ › Network map.
class NetworkMapScreen extends ConsumerStatefulWidget {
  const NetworkMapScreen({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<NetworkMapScreen> createState() => _NetworkMapScreenState();
}

class _NetworkMapScreenState extends ConsumerState<NetworkMapScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      if (mounted) {
        ref.read(networkMapProvider(widget.connectionId).notifier).open();
      }
    });
  }

  void _scan() =>
      ref.read(networkMapProvider(widget.connectionId).notifier).scan();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The star ask (4.8): the share sheet opened from here, the app left the
  // front and came back. Once per install, never in the demo home.
  var _starWaits = false;
  var _leftFront = false;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _starBar;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_starWaits) return;
    if (state != AppLifecycleState.resumed) {
      _leftFront = true;
      return;
    }
    if (!_leftFront || !mounted) return;
    _starWaits = false;
    // Another screen is on top of the map: not there.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool(starAskedKey) ?? false) return;
    prefs.setBool(starAskedKey, true);
    final analytics = ref.read(analyticsProvider);
    analytics.track(const NetworkMapEvent(NetworkMapStep.starShown));
    final l10n = context.l10n;
    final bar = _starBar = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        // With a button it would stay until dismissed.
        persist: false,
        content: Text(l10n.networkMapStarAsk),
        action: SnackBarAction(
          label: l10n.networkMapStar,
          onPressed: () {
            analytics.track(const NetworkMapEvent(NetworkMapStep.starOpened));
            openStarPage().catchError((_) {});
          },
        ),
      ),
    );
    // Gone by itself or by a tap: nothing left to close when leaving.
    bar.closed.whenComplete(() {
      if (identical(_starBar, bar)) _starBar = null;
    });
  }

  // The star line goes with the screen. Done here, not in dispose: the
  // messenger rebuilds, which a tree being torn down does not allow.
  @override
  void deactivate() {
    final bar = _starBar;
    _starBar = null;
    if (bar != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          bar.close();
        } catch (_) {} // already gone, or another message is in front
      });
    }
    super.deactivate();
  }

  var _sharing = false;

  /// Makes the picture of [map] and opens the share sheet with it.
  Future<void> _share(NetMap map, {required bool demo}) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final analytics = ref.read(analyticsProvider);
    final starMay =
        !demo &&
        starAfterShare() &&
        !(ref.read(sharedPreferencesProvider).getBool(starAskedKey) ?? false);
    var ok = false;
    try {
      final model = buildSharePicture(map, l10n, demo: demo);
      final icon = await loadShareIcon();
      final Uint8List png;
      try {
        png = await renderSharePicture(model, icon: icon);
      } finally {
        icon?.dispose();
      }
      // Armed before the sheet opens, so leaving the front is never missed.
      if (starMay) {
        _starWaits = true;
        _leftFront = false;
      }
      ok = await shareNetworkPicture(
        png,
        l10n.networkMapShareText(sharePictureLink),
      );
    } catch (_) {}
    analytics.track(
      NetworkMapEvent(NetworkMapStep.shared, result: ok ? 'opened' : 'failed'),
    );
    if (!ok) _starWaits = false;
    if (!ok && mounted) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.networkMapShareFailed)));
    }
    if (mounted) setState(() => _sharing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = widget.connectionId;
    // Kept alive while the map is open: the names and the device count.
    ref.watch(networkMapDevicesProvider(id));
    final s = ref.watch(networkMapProvider(id));
    final map = s.map;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.networkMapTitle),
        actions: [
          if (map != null && canShareNetworkPicture())
            IconButton(
              tooltip: l10n.networkMapShare,
              icon: const Icon(Symbols.share),
              onPressed: _sharing ? null : () => _share(map, demo: s.demo),
            ),
        ],
      ),
      body: SafeArea(
        child: !s.loaded
            ? const SizedBox.shrink()
            : map != null
            ? _MapView(connectionId: id, state: s, map: map, onRefresh: _scan)
            : s.scanning
            ? const _Reading()
            : s.away
            ? _Note(text: l10n.networkMapAway)
            : s.problem != null
            ? _Note(
                text: l10n.networkMapFailed,
                action: l10n.a11yRefresh,
                onAction: _scan,
              )
            // Still finding out how the home is reached.
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

/// One line in the middle, with at most one button under it.
class _Note extends StatelessWidget {
  const _Note({required this.text, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Symbols.refresh),
              label: Text(action!),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The first scan: nothing to show yet.
class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final signal = SignalColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 220,
                height: 220,
                child: CustomPaint(
                  painter: _RingsPainter(signal.active),
                  child: Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: signal.active,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Symbols.sensors,
                        color: signal.onActive,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              l10n.networkMapReading,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            Text(
              l10n.networkMapReadingHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: const LinearProgressIndicator(minHeight: 6),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (final (r, a) in [(52.0, 0.55), (80.0, 0.3), (108.0, 0.14)]) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

class _MapView extends StatefulWidget {
  const _MapView({
    required this.connectionId,
    required this.state,
    required this.map,
    required this.onRefresh,
  });

  final String connectionId;
  final NetworkMapState state;
  final NetMap map;
  final VoidCallback onRefresh;

  @override
  State<_MapView> createState() => _MapViewState();
}

class _MapViewState extends State<_MapView> {
  final _view = TransformationController();
  late NetLayout _layout = layoutNetworkMap(widget.map);
  String? _selected;

  /// What the view was last fitted to: a map and a width. A change of
  /// height alone (a line appearing above the map) keeps the user's zoom.
  (NetMap, double)? _fitted;
  double _minScale = 0.2;

  /// Names are drawn larger when the whole map is shown small, so they
  /// can be read without zooming in.
  double _labelScale = 1;

  @override
  void didUpdateWidget(_MapView old) {
    super.didUpdateWidget(old);
    if (old.map != widget.map) _layout = layoutNetworkMap(widget.map);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Shows the whole map in [box]; a small network is drawn up to one and
  /// a half times its size so it fills the screen.
  void _fit(Size box) {
    if (_fitted == (widget.map, box.width)) return;
    _fitted = (widget.map, box.width);
    final b = _layout.bounds.size;
    if (b.isEmpty || box.isEmpty) return;
    final scale = math.min(1.5, math.min(box.width / b.width, box.height / b.height));
    _minScale = math.min(scale, 1.0) * 0.8;
    _labelScale = (1 / scale).clamp(1.0, 1.6);
    _view.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(
        (box.width - b.width * scale) / 2,
        (box.height - b.height * scale) / 2,
        0,
      );
  }

  Future<void> _show(NetNode node) async {
    setState(() => _selected = node.ieee);
    final open = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (_) => _NodeSheet(node: node, map: widget.map),
    );
    if (!mounted) return;
    setState(() => _selected = null);
    if (open == true) {
      context.push(Routes.homeDevice(widget.connectionId, node.ieee));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final signal = SignalColors.of(context);
    final s = widget.state;
    final map = widget.map;
    final at = _layout.at;
    final bounds = _layout.bounds;
    final unconnected = map.unconnected.toList();
    final anyWeak = map.nodes.any((n) => n.weak);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 3,
          child: s.scanning ? const LinearProgressIndicator(minHeight: 3) : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.networkMapDevices(map.nodes.length - 1),
                      style: theme.textTheme.titleMedium,
                    ),
                    if (!s.demo)
                      Text(
                        formatValueAge(context, map.takenAt, DateTime.now()),
                        style: muted,
                      ),
                  ],
                ),
              ),
              if (!s.demo)
                FilledButton.icon(
                  onPressed: s.scanning || s.away ? null : widget.onRefresh,
                  icon: const Icon(Symbols.refresh),
                  label: Text(l10n.a11yRefresh),
                ),
            ],
          ),
        ),
        if (s.problem != null && !s.scanning)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              l10n.networkMapFailed,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: signal.onAttention,
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              _fit(box.biggest);
              return InteractiveViewer(
                transformationController: _view,
                constrained: false,
                minScale: _minScale,
                maxScale: 3,
                boundaryMargin: const EdgeInsets.all(240),
                child: SizedBox(
                  width: bounds.width,
                  height: bounds.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            painter: NetMapPainter(
                              map: map,
                              layout: _layout,
                              look: NetMapLook.of(context),
                              hubLabel: l10n.networkMapHub,
                              selected: _selected,
                              labelScale: _labelScale,
                            ),
                          ),
                        ),
                      ),
                      if (map.hub != null)
                        Positioned(
                          left: -bounds.left - 24,
                          top: -bounds.top - 24,
                          width: 48,
                          height: 48,
                          child: Semantics(label: l10n.networkMapHub),
                        ),
                      for (final n in map.nodes)
                        if (at[n.ieee] != null && n.kind != NetNodeKind.hub)
                          Positioned(
                            left: at[n.ieee]!.dx - bounds.left - 24,
                            top: at[n.ieee]!.dy - bounds.top - 24,
                            width: 48,
                            height: 48,
                            child: Semantics(
                              button: true,
                              label: _spoken(l10n, map, n),
                              child: GestureDetector(
                                key: ValueKey('net-${n.ieee}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _show(n),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (anyWeak || unconnected.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: signal.hairline)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (anyWeak)
                  Row(
                    children: [
                      SizedBox(
                        width: 34,
                        height: 12,
                        child: CustomPaint(
                          painter: _WeakSample(signal.onAttention),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        l10n.networkMapWeak,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: signal.onAttention,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                if (unconnected.isNotEmpty) ...[
                  if (anyWeak) const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: unconnected.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => ActionChip(
                        key: ValueKey('net-${unconnected[i].ieee}'),
                        avatar: Icon(Symbols.sensorsOff, size: 16, color: signal.offline),
                        label: Text(unconnected[i].name),
                        onPressed: () => _show(unconnected[i]),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// What a screen reader says for a device on the map.
String _spoken(AppLocalizations l10n, NetMap map, NetNode n) {
  final parent = n.parent == null ? null : map.node(n.parent!);
  return [
    n.name,
    if (parent != null)
      '${l10n.networkMapThrough} ${_nameOf(l10n, parent)}',
    if (n.weak) l10n.networkMapWeak,
    if (n.failed) l10n.networkMapNoReply,
  ].join(', ');
}

String _nameOf(AppLocalizations l10n, NetNode n) =>
    n.kind == NetNodeKind.hub ? l10n.networkMapHub : n.name;

class _WeakSample extends CustomPainter {
  _WeakSample(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var x = 2.0; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 2, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WeakSample old) => old.color != color;
}

/// One device: what it connects through, its signal, when it was last seen.
class _NodeSheet extends StatelessWidget {
  const _NodeSheet({required this.node, required this.map});
  final NetNode node;
  final NetMap map;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final signal = SignalColors.of(context);
    final n = node;
    final parent = n.parent == null ? null : map.node(n.parent!);
    final status = !n.seen
        ? l10n.networkMapNotSeen
        : n.failed
        ? l10n.networkMapNoReply
        : n.parent == null
        ? l10n.networkMapNoPath
        : n.weak
        ? l10n.networkMapWeak
        : null;
    final warm = n.weak ? signal.onAttention : theme.colorScheme.onSurfaceVariant;
    final last = n.lastSeen;
    final rows = <Widget>[
      if (parent != null)
        _Row(label: l10n.networkMapThrough, value: Text(_nameOf(l10n, parent))),
      if (n.lqi != null)
        _Row(
          label: l10n.networkMapSignal,
          value: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Bars(
                lqi: n.lqi!,
                on: n.weak ? signal.onAttention : signal.active,
                off: signal.hairline,
              ),
              const SizedBox(width: 8),
              Text('${n.lqi}'),
            ],
          ),
        ),
      if (last != null)
        _Row(
          label: l10n.networkMapLastSeen,
          value: Text(
            formatValueAge(
              context,
              DateTime.fromMillisecondsSinceEpoch(last),
              DateTime.now(),
            ),
          ),
        ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: n.weak ? signal.attention : signal.raised,
                    border: Border.all(
                      width: 1.5,
                      color: n.weak ? signal.onAttention : signal.hairline,
                    ),
                  ),
                  child: Icon(
                    n.kind == NetNodeKind.router
                        ? Symbols.router
                        : Symbols.batteryStd,
                    size: 24,
                    color: warm,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                      if (status != null)
                        Text(
                          status,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: warm,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    for (final (i, row) in rows.indexed) ...[
                      if (i > 0) Divider(height: 1, color: signal.hairline),
                      row,
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.panelFormOpenDevice),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          DefaultTextStyle.merge(
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            child: Flexible(child: value),
          ),
        ],
      ),
    );
  }
}

/// Four bars: one below the weak mark, then by thirds of the rest.
class _Bars extends StatelessWidget {
  const _Bars({required this.lqi, required this.on, required this.off});
  final int lqi;
  final Color on;
  final Color off;

  @override
  Widget build(BuildContext context) {
    final lit = lqi < 30 ? 1 : (lqi < 100 ? 2 : (lqi < 170 ? 3 : 4));
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 4,
              height: 5.0 + 3 * i,
              margin: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 3),
              decoration: BoxDecoration(
                color: i < lit ? on : off,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
        ],
      ),
    );
  }
}
