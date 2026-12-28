import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../data/database/database.dart';
import '../../../l10n/app_localizations.dart';
import '../../../mqtt/mqtt_status.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/window_class.dart';
import '../../devices/device_profile.dart';
import '../../devices/switch_names.dart';
import '../../devices/device_state_refresher.dart';
import '../../devices/device_state.dart';
import '../../../core/router/routes.dart';
import '../../gates/gate_controls.dart';
import '../../dashboards/wall_display.dart' show wallDimmedProvider;
import '../../gates/gate_tile.dart';
import '../../gates/gate_tile_view.dart' show GateAction;
import '../../gates/gates_providers.dart' show homeGatesNow;
import '../../kiosk/kiosk.dart';
import '../models/panel_config.dart';
import '../providers/panel_value_provider.dart';
import 'control_action.dart';
import 'device_sheet.dart';
import 'signal_tile.dart';
import '../../history/history_config.dart' show historyShownOnDeviceTile;
import '../../history/history_sheet.dart';

/// Decodes a Zigbee2MQTT state payload; anything else reads as "no state".
Map<String, Object?> decodeDeviceState(Object? payload) {
  if (payload is Map) return payload.cast<String, Object?>();
  if (payload is! String || payload.isEmpty) return const {};
  try {
    final v = json.decode(payload);
    return v is Map ? v.cast<String, Object?>() : const {};
  } catch (_) {
    return const {};
  }
}

/// Publishes a `/set` command for a device tile (refused for a gate:
/// runControlAction).
Future<void> sendDeviceCommand(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  String publishTopic,
  Map<String, Object?> command, {
  Object? slot,
}) => runControlAction(
  context,
  ref,
  connectionId,
  publishTopic,
  (mgr) => mgr.publishRaw(publishTopic, json.encode(command)),
  slot: slot,
);

/// A whole device on the dashboard. The icon is the quick action (for
/// classes that have one), the body opens the class's controls sheet.
class DeviceTilePanel extends ConsumerWidget {
  const DeviceTilePanel({
    super.key,
    required this.connectionId,
    required this.publishTopic,
    required this.subscribeTopic,
    required this.panel,
    required this.config,
  });

  final String connectionId;
  final String publishTopic;
  final String subscribeTopic;
  final Panel panel;
  final DeviceTileConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = config.profile;
    final payload = ref
        .watch(
          panelValueProvider(
            PanelStreamKey(
              connectionId: connectionId,
              topic: subscribeTopic,
              jsonPath: null,
            ),
          ),
        )
        .valueOrNull;
    final state = DeviceState(profile, decodeDeviceState(payload));
    final cls = profile.deviceClass;

    // Once per connection, ask the device for its state (Zigbee2MQTT does
    // not retain it). Rebuilds on reconnect via the status watch.
    final connected =
        ref.watch(connectionStatusProvider(connectionId)).valueOrNull ==
        MqttStatus.connected;
    final refresher = ref
        .watch(deviceStateRefresherProvider(connectionId))
        .valueOrNull;
    if (connected && refresher != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => refresher.request(subscribeTopic, profile),
      );
    }
    final alarming = cls == DeviceClass.leakSmoke && state.alarm == true;

    void openSheet() => showDeviceSheet(
      context,
      connectionId: connectionId,
      publishTopic: publishTopic,
      subscribeTopic: subscribeTopic,
      panel: panel,
      config: config,
    );

    // A gate is never a plain switch (gate-press.md §3.4). Its press, Engine
    // and sensor are watched by a Consumer of its own, so they redraw the
    // gate, not this whole tile.
    if (homeGatesNow(ref, connectionId).gateOf(panel.deviceIeee) != null) {
      return Consumer(
        builder: (context, ref, _) {
          final gate = gateControls(ref, connectionId, panel.deviceIeee);
          // The same list in the same frame; one gone in between redraws
          // this tile as a plain one on its next build.
          if (gate == null) return const SizedBox.shrink();
          return AbsorbPointer(
            // The touch that wakes a dimmed wall display must not press
            // the gate; a hold never did.
            absorbing:
                gate.view.action == GateAction.tapPress &&
                ref.watch(wallDimmedProvider),
            child: GateTile(
              name: panel.name,
              view: gate.view,
              onPress: gate.onPress,
              onHoldPress: gate.onHoldPress,
              run: gate.run,
              pressSeconds: gate.pressSeconds,
              // The gate's page; a kiosk keeps the sheet (pages are outside
              // it).
              onOpenDetails: ref.watch(kioskProvider).on
                  ? openSheet
                  : () => context.push(
                      Routes.homeGate(connectionId, gate.entry.ieee),
                    ),
            ),
          );
        },
      );
    }

    Future<void> toggle(DeviceFeature f) => sendDeviceCommand(
      context,
      ref,
      connectionId,
      publishTopic,
      DeviceCommand.toggle(f, state.isOn(f)),
      slot: f.endpoint,
    );

    final switches = profile.switches;
    final ieee = panel.deviceIeee;
    // The user's names for its switches (light-names plan): only a device
    // with several listens, and a name of a switch it no longer has counts
    // for nothing.
    final names = switches.length < 2
        ? const <String, String>{}
        : profile.effectiveSwitchNames(
            watchSwitchNames(ref, connectionId, ieee),
          );
    final showsSwitches =
        cls == DeviceClass.light ||
        cls == DeviceClass.colorLight ||
        cls == DeviceClass.switchPlug ||
        (cls == DeviceClass.generic && switches.isNotEmpty);
    // More switches than fit beside the icon, a shutter's lights, or two
    // switches the user named: a row of their own, so every one is on the
    // card with its name.
    final chipRow = cls == DeviceClass.cover
        ? switches.isNotEmpty
        : showsSwitches &&
              (switches.length > 2 ||
                  (switches.length == 2 && names.isNotEmpty));
    final anyOn = switches.any((f) => state.isOn(f) == true);

    final silent =
        ref
            .watch(
              deviceSilentProvider((
                connectionId: connectionId,
                topic: subscribeTopic,
              )),
            )
            .valueOrNull ??
        false;
    final big = _bigValue(state, l10n);
    // 3.1.2: a sensor tile's graph one tap away (it was at the bottom of
    // the sheet, where few found it).
    final graphed = ieee == null || big == null
        ? null
        : historyShownOnDeviceTile(profile).firstOrNull;
    final line = deviceStateLine(state, l10n, notResponding: silent);
    final color = cls == DeviceClass.colorLight ? state.lightColor : null;

    // Signal (signal-2.0.md §4): amber and borderless when on, the attention
    // container during an alarm, the idle tile with its hairline otherwise
    // (signal_tile.dart, 3.8.7).
    final roles = SignalColors.of(context);
    final filled = alarming || anyOn;
    final (:fg, :fgVariant) = signalTileForeground(
      context,
      on: anyOn,
      alarming: alarming,
    );
    return SignalTileCard(
      on: anyOn,
      alarming: alarming,
      onTap: openSheet,
      semanticsActions: {
        CustomSemanticsAction(label: l10n.deviceControls): openSheet,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (showsSwitches && switches.isNotEmpty && !chipRow)
                for (final (i, f) in switches.indexed)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: QuickActionChip(
                      icon: deviceClassIcon(cls, alarm: state.alarm),
                      on: state.isOn(f),
                      tooltip: _switchTooltip(profile, i, l10n),
                      onPressed: () => toggle(f),
                    ),
                  )
              else
                SignalIcon(
                  deviceClassIcon(cls, alarm: state.alarm),
                  active: filled,
                  color: fgVariant,
                ),
              const Spacer(),
              if (graphed != null)
                IconButton(
                  key: const Key('tile-history'),
                  tooltip: l10n.historyTitle,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.timeline, color: fgVariant),
                  onPressed: () => showHistorySheet(
                    context,
                    connectionId: connectionId,
                    ieee: ieee!,
                    path: graphed.property,
                    title:
                        '${panel.name} · ${humanizeProperty(graphed.property)}',
                    unit: graphed.unit,
                    topic: subscribeTopic,
                  ),
                ),
              if (color != null)
                ExcludeSemantics(
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(0xFF000000 | color),
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (big != null)
            Text(
              big,
              style: theme.textTheme.headlineMedium?.copyWith(color: fg),
            ),
          Text(
            panel.name,
            style: theme.textTheme.titleMedium?.copyWith(color: fg),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            line,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: state.batteryLow && !filled
                  ? roles.onAttention
                  : fgVariant,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (cls == DeviceClass.colorLight && profile.brightness != null)
            // On amber, the slider is drawn in ink so it stays visible.
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: filled ? fg : null,
                thumbColor: filled ? fg : null,
                inactiveTrackColor: filled ? fg.withValues(alpha: 0.24) : null,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: fgVariant),
                child: _InlineBrightness(
                  state: state,
                  onChanged: (pct) => sendDeviceCommand(
                    context,
                    ref,
                    connectionId,
                    publishTopic,
                    DeviceCommand.brightnessPercent(profile.brightness!, pct),
                  ),
                ),
              ),
            ),
          if (cls == DeviceClass.cover)
            _CoverControls(
              state: state,
              // On amber, the buttons are drawn in ink so they stay visible.
              color: filled ? fg : null,
              onAction: (a) => sendDeviceCommand(
                context,
                ref,
                connectionId,
                publishTopic,
                DeviceCommand.cover(a),
              ),
            ),
          if (chipRow)
            _SwitchChips(
              profile: profile,
              state: state,
              color: fgVariant,
              onToggle: toggle,
              names: names,
            ),
        ],
      ),
    );
  }

  /// The large number some classes lead with (climate, generic readings).
  String? _bigValue(DeviceState state, AppLocalizations l10n) {
    if (state.profile.deviceClass != DeviceClass.climate) return null;
    final f = state.profile.readings.firstOrNull;
    if (f == null) return null;
    final v = state.reading(f);
    return v == null ? '—' : formatReading(v, f.unit);
  }
}

/// The state line under a device tile's name: state · main value · battery.
/// Before any state: "Not responding" once the device ignored its state
/// request, otherwise "Waiting for first report".
String deviceStateLine(
  DeviceState state,
  AppLocalizations l10n, {
  bool notResponding = false,
  bool batteryWord = false,
}) {
  if (!state.hasReported) {
    return notResponding ? l10n.deviceNotResponding : l10n.deviceWaiting;
  }
  final profile = state.profile;
  final parts = <String>[];
  String onOff(bool? on) => on == null
      ? '—'
      : on
      ? l10n.deviceOn
      : l10n.deviceOff;
  switch (profile.deviceClass) {
    case DeviceClass.light:
    case DeviceClass.colorLight:
      final f = profile.switches.firstOrNull;
      parts.add(onOff(f == null ? null : state.isOn(f)));
      final pct = state.brightnessPercent;
      if (pct != null && f != null && state.isOn(f) == true) {
        parts.add(ltr('$pct%'));
      }
      final k = state.kelvin;
      if (k != null && profile.deviceClass == DeviceClass.colorLight) {
        // Nearest 100 K: bulbs report mireds, so exact kelvins read as noise.
        parts.add(ltr('${(k / 100).round() * 100} K'));
      }
    case DeviceClass.switchPlug:
    case DeviceClass.generic:
      final sw = profile.switches;
      if (sw.length > 1) {
        final on = sw.where((f) => state.isOn(f) == true).length;
        parts.add(l10n.deviceEndpointsOnOff(on, sw.length - on));
      } else if (sw.length == 1) {
        parts.add(onOff(state.isOn(sw.single)));
      }
      final r = profile.readings.firstOrNull;
      final v = r == null ? null : state.reading(r);
      if (v != null) parts.add(formatReading(v, r!.unit));
    case DeviceClass.cover:
      final s = state.values['state'];
      if (s is String) {
        parts.add(
          s.toUpperCase() == 'OPEN'
              ? l10n.deviceOpen
              : s.toUpperCase() == 'CLOSE' || s.toUpperCase() == 'CLOSED'
              ? l10n.deviceClosed
              : s,
        );
      }
      final pos = state.position;
      if (pos != null) parts.add(ltr('$pos%'));
    case DeviceClass.contact:
      final a = state.alarm;
      parts.add(
        a == null
            ? '—'
            : a
            ? l10n.deviceClosed
            : l10n.deviceOpen,
      );
    case DeviceClass.motion:
      final a = state.alarm;
      parts.add(
        a == null
            ? '—'
            : a
            ? l10n.deviceMotion
            : l10n.deviceClear,
      );
    case DeviceClass.leakSmoke:
      final a = state.alarm;
      final p = profile.alarm?.property;
      parts.add(
        a == null
            ? '—'
            : !a
            ? l10n.deviceClear
            : p == 'smoke'
            ? l10n.deviceSmokeDetected
            : p == 'carbon_monoxide'
            ? l10n.deviceCoDetected
            : p == 'gas'
            ? l10n.deviceGasDetected
            : l10n.deviceLeakDetected,
      );
    case DeviceClass.climate:
      final rs = profile.readings.skip(1).take(1);
      for (final f in rs) {
        final v = state.reading(f);
        if (v != null) parts.add(formatReading(v, f.unit));
      }
  }
  final b = state.battery;
  // [batteryWord]: "Battery 100%" where a bare "100%" could be anything.
  if (b != null) parts.add(batteryWord ? l10n.deviceBattery(b) : ltr('$b%'));
  return parts.isEmpty ? '—' : parts.join(' · ');
}

/// A reading with its unit: one decimal at most, no trailing ".0". Wrapped
/// as a left-to-right run so "1200 W" never reorders in Hebrew.
String formatReading(num v, String? unit) {
  final text = v is int || v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(1);
  if (unit == null || unit.isEmpty) return ltr(text);
  return ltr(
    unit == '°C' || unit == '°F' || unit == '%' ? '$text$unit' : '$text $unit',
  );
}

/// Isolates [s] as a left-to-right run (U+2066 … U+2069).
String ltr(String s) => '\u2066$s\u2069';

/// A device class's app icon, from the Symbols subset (ADR 0005). Draw it
/// with [SignalIcon] so it fills when the device is on.
IconData deviceClassIcon(DeviceClass cls, {bool? alarm}) => switch (cls) {
  DeviceClass.colorLight || DeviceClass.light => Symbols.lightbulb,
  DeviceClass.switchPlug => Symbols.powerSettingsNew,
  DeviceClass.cover => Symbols.blinds,
  DeviceClass.leakSmoke =>
    alarm == true ? Symbols.waterDamage : Symbols.waterDrop,
  DeviceClass.contact =>
    alarm == false ? Symbols.doorFront : Symbols.sensorDoor,
  DeviceClass.motion => Symbols.sensors,
  DeviceClass.climate => Symbols.thermostat,
  DeviceClass.generic => Symbols.deviceUnknown,
};

class _InlineBrightness extends StatelessWidget {
  const _InlineBrightness({required this.state, required this.onChanged});

  final DeviceState state;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final pct = state.brightnessPercent;
    return Row(
      children: [
        const Icon(Icons.brightness_6_outlined, size: 18),
        Expanded(
          child: CommitSlider(
            label: context.l10n.deviceBrightness,
            value: pct?.toDouble(),
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
      ],
    );
  }
}

class _CoverControls extends StatelessWidget {
  const _CoverControls({
    required this.state,
    required this.onAction,
    this.color,
  });

  final DeviceState state;

  /// The buttons' ink; null keeps the theme's.
  final Color? color;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pos = state.position;
    final ink = color;
    final style = ink == null
        ? null
        : IconButton.styleFrom(
            foregroundColor: ink,
            side: BorderSide(color: ink),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        // Three don't fit side by side on the smallest tile.
        Wrap(
          children: [
            IconButton.outlined(
              style: style,
              tooltip: l10n.panelCoverOpen,
              onPressed: () => onAction('OPEN'),
              icon: const Icon(Icons.keyboard_arrow_up),
            ),
            IconButton.outlined(
              style: style,
              tooltip: l10n.panelCoverStop,
              onPressed: () => onAction('STOP'),
              icon: const Icon(Icons.stop),
            ),
            IconButton.outlined(
              style: style,
              tooltip: l10n.panelCoverClose,
              onPressed: () => onAction('CLOSE'),
              icon: const Icon(Icons.keyboard_arrow_down),
            ),
          ],
        ),
        if (pos != null)
          Semantics(
            label: l10n.devicePosition,
            value: '$pos%',
            child: LinearProgressIndicator(value: pos / 100),
          ),
      ],
    );
  }
}

/// "2 · Turn on or off" ("Ceiling · Turn on or off" once named), so each
/// of several switches reads as its own.
String _switchTooltip(
  DeviceProfile profile,
  int i,
  AppLocalizations l10n, {
  Map<String, String>? names,
}) => [?profile.switchLabel(i, names: names), l10n.deviceToggle].join(' · ');

/// A device's switches, one chip each with its number under it, wrapping on
/// a small tile. Once the user named any ([names]), each chip stands in a
/// column of one fixed width with its name on up to two lines; a device
/// with no names is laid out exactly as before.
class _SwitchChips extends StatelessWidget {
  const _SwitchChips({
    required this.profile,
    required this.state,
    required this.color,
    required this.onToggle,
    this.names = const {},
  });

  final Map<String, String> names;

  final DeviceProfile profile;
  final DeviceState state;
  final Color color;
  final ValueChanged<DeviceFeature> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(
      context,
    ).textTheme.labelMedium?.copyWith(color: color);
    final named = names.isNotEmpty;
    // A constant per window class (the grid row measures intrinsic heights,
    // so the tile cannot ask its own width): the chip and half the gap that
    // stood between chips. n such columns are never wider than n unnamed
    // chips with their gaps (6n <= 12(n-1) from two chips up), so a named
    // row wraps where the unnamed one did, never sooner.
    final column =
        SignalSpacing.quickAction[WindowClass.of(context).index] + 6;
    Widget chipColumn(List<Widget> children) => named
        ? SizedBox(
            width: column,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          )
        : Column(mainAxisSize: MainAxisSize.min, children: children);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: named ? 0 : 12,
        runSpacing: 8,
        children: [
          for (final (i, f) in profile.switches.indexed)
            chipColumn(
              [
                QuickActionChip(
                  icon: deviceClassIcon(
                    profile.deviceClass == DeviceClass.cover
                        ? DeviceClass.switchPlug
                        : profile.deviceClass,
                  ),
                  on: state.isOn(f),
                  tooltip: _switchTooltip(profile, i, l10n, names: names),
                  onPressed: () => onToggle(f),
                ),
                // The chip's tooltip already says it.
                if (profile.switchLabel(i, names: names) case final label?)
                  ExcludeSemantics(
                    child: named
                        ? Text(
                            label,
                            style: _fitWord(context, label, style, column),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          )
                        : Text(label, style: style),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// [style], made smaller when [label]'s longest word is a little wider than
/// [width]: "Bathroom" then stays one word under its chip instead of
/// breaking as "Bathroo / m". Down to 80% only; a longer word still breaks.
TextStyle? _fitWord(
  BuildContext context,
  String label,
  TextStyle? style,
  double width,
) {
  final size = style?.fontSize;
  if (style == null || size == null) return style;
  final scaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final word in label.split(RegExp(r'\s+'))) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  if (widest <= width) return style;
  final factor = width / widest;
  // A hair under the exact fit, so rounding never tips it over the edge.
  return factor < 0.8 ? style : style.copyWith(fontSize: size * factor * 0.98);
}

/// A slider that shows the reported value, follows the finger while
/// dragging, and sends once on release (not a command per frame). Disabled
/// while the value is unknown.
class CommitSlider extends StatefulWidget {
  const CommitSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.format,
  });

  final String label;
  final double? value;
  final double min;
  final double max;
  final String Function(double)? format;
  final ValueChanged<double> onChanged;

  @override
  State<CommitSlider> createState() => _CommitSliderState();
}

class _CommitSliderState extends State<CommitSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final v = (_dragging ?? widget.value ?? widget.min)
        .clamp(widget.min, widget.max)
        .toDouble();
    return Semantics(
      label: widget.label,
      child: Slider(
        value: v,
        min: widget.min,
        max: widget.max,
        label: widget.format?.call(v),
        onChanged: widget.value == null
            ? null
            : (x) => setState(() => _dragging = x),
        onChangeEnd: (x) {
          setState(() => _dragging = null);
          widget.onChanged(x);
        },
      ),
    );
  }
}
