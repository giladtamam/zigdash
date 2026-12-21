import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/analytics/analytics.dart';
import '../core/l10n/l10n_ext.dart';
import '../engine/engine_installer.dart' show HubAnswer;
import '../engine/engine_providers.dart' show EngineView, engineViewProvider;
import '../features/devices/device_profile.dart';
import '../features/devices/devices_providers.dart';
import '../features/discovery/models/z2m_device.dart';
import '../features/discovery/providers/discovery_provider.dart';
import '../features/history/history_setup_flow.dart' show installEngineOn;
import '../features/panels/providers/panel_value_provider.dart' show composeTopic;
import '../l10n/app_localizations.dart';
import 'alert_event.dart'
    show formatAlertNumber, readingLabel, usesCommaDecimal;
import 'alerts_config.dart';
import 'alerts_providers.dart';
import 'alerts_screen.dart' show kindLabel, newAlertId;
import 'alerts_service.dart';

/// Adds or edits one alert (docs/design/alerts-2.3.md,
/// docs/design/alert-limits.md): the kind, the devices that report it, a
/// door's hours, a battery's threshold, or a reading's above/below limit.
class AlertEditorScreen extends ConsumerStatefulWidget {
  const AlertEditorScreen(
      {super.key,
      required this.connectionId,
      required this.alertId,
      this.kind,
      this.ieee});

  final String connectionId;

  /// `new` for a new alert.
  final String alertId;

  /// For a new alert from a device page: its kind and the device to tick.
  final String? kind;
  final String? ieee;

  @override
  ConsumerState<AlertEditorScreen> createState() => _AlertEditorScreenState();
}

/// Parses a numeric limit string. Rejects multiple decimal separators or mixed
/// `,` and `.` (so `"1,000.5"` or `"1,000,000"` never silently become `1`).
/// When [commaDecimal] is true (comma-decimal locales such as German), a single
/// `,` is accepted as the decimal point (e.g. `0,08` → `0.08`) and a thousands-
/// style dot like `"1.000"` is rejected so it never silently saves as `1.0`;
/// when false (English, Hebrew), `,` is rejected so `"1,000"` never becomes `1.0`.
double? parseAlertLimit(String raw, {bool commaDecimal = true}) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final hasComma = s.contains(',');
  final hasDot = s.contains('.');
  if (hasComma && hasDot) return null;
  if (hasComma && !commaDecimal) return null;
  if (hasDot && commaDecimal && _dotThousands.hasMatch(s)) return null;
  if (','.allMatches(s).length > 1 || '.'.allMatches(s).length > 1) return null;
  final normalized = hasComma ? s.replaceFirst(',', '.') : s;
  final v = double.tryParse(normalized);
  return (v != null && v.isFinite) ? v : null;
}

final _dotThousands = RegExp(r'^-?[1-9]\d*\.\d{3}$');

/// Whether [locale] uses `,` as a decimal separator.
bool _usesCommaDecimal(Locale locale) => usesCommaDecimal(locale.languageCode);

class _AlertEditorScreenState extends ConsumerState<AlertEditorScreen> {
  AlertRule? _rule;
  bool _loaded = false;
  bool _left = false;
  bool _saving = false;
  bool _updatingHub = false;
  final _limitCtrl = TextEditingController();

  @override
  void dispose() {
    _limitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final configAsync = ref.watch(alertsConfigProvider(widget.connectionId));
    final config = configAsync.valueOrNull;
    // No alerts on this Home (turned off on another phone while this was
    // open): nothing to edit, back to where it came from.
    if (configAsync.hasValue && config == null && !_left) {
      _left = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.canPop()) context.pop();
      });
    }
    final engineView =
        ref.watch(engineViewProvider(widget.connectionId)).valueOrNull;
    final online =
        ref.watch(alertsBridgeOnlineProvider(widget.connectionId)).valueOrNull;
    final readiness = judgeAlertsHub(engineView, online);

    final base =
        ref.watch(homeBaseTopicProvider(widget.connectionId)) ?? 'zigbee2mqtt';
    final devices = ref
            .watch(bridgeDevicesStreamProvider(
                (connectionId: widget.connectionId, base: base)))
            .valueOrNull ??
        const <Z2mDevice>[];
    if (config != null &&
        !_loaded &&
        (widget.ieee == null || devices.isNotEmpty)) {
      _loaded = true;
      _rule = _initialRule(config, devices, base, l10n);
      if (_rule?.limit != null) {
        // Shown the way it is typed: `1,125` in German, so saving the
        // rule unchanged never reads `1.125` as a thousands dot.
        _limitCtrl.text = formatAlertNumber(_rule!.limit!,
            comma: _usesCommaDecimal(Localizations.localeOf(context)));
      }
    }
    final rule = _rule;
    if (rule == null || config == null) {
      return Scaffold(appBar: AppBar(title: Text(l10n.alertsEditTitle)));
    }
    final candidates = [
      for (final d in devices)
        if (d.ieeeAddress != null &&
            _reports(classifyExposes(d.rawExposes), rule.kind))
          AlertDevice(
              ieee: d.ieeeAddress!,
              topic: composeTopic(base, d.friendlyName),
              name: d.friendlyName),
    ];
    final byIeee = {
      for (final d in devices)
        if (d.ieeeAddress != null) d.ieeeAddress!: d,
    };
    final chosen = {for (final d in rule.devices) d.ieee};
    final isNew = !config.allAlerts.any((a) => a.id == rule.id);

    // For a limit rule, keep the saved device visible even while `devices` is
    // loading or if the device was removed/renamed from Zigbee2MQTT.
    final selectedLimitDevice =
        rule.kind == AlertKind.limit && rule.devices.isNotEmpty
            ? rule.devices.first
            : null;
    final limitDevices = [
      ...candidates,
      if (selectedLimitDevice != null &&
          !candidates.any((c) => c.ieee == selectedLimitDevice.ieee))
        selectedLimitDevice,
    ];
    final selectedZ2m =
        selectedLimitDevice == null ? null : byIeee[selectedLimitDevice.ieee];
    final readings = selectedZ2m == null
        ? const <DeviceFeature>[]
        : alertReadingsOf(classifyExposes(selectedZ2m.rawExposes));
    final selectedFeature =
        readings.where((f) => f.property == rule.property).firstOrNull;
    final limitUnit = selectedFeature?.unit ?? rule.unit;

    final blockedReason = _blockedReason(l10n, rule.kind, readiness);
    final commaDecimal = _usesCommaDecimal(Localizations.localeOf(context));
    final parsedLimit =
        parseAlertLimit(_limitCtrl.text, commaDecimal: commaDecimal);
    final fieldsValid = rule.kind == AlertKind.limit
        ? rule.devices.isNotEmpty &&
            (rule.property?.isNotEmpty ?? false) &&
            parsedLimit != null
        : rule.devices.isNotEmpty;
    final canSave = !_saving && blockedReason == null && fieldsValid;
    final canDelete = !_saving &&
        readiness != AlertsHubReadiness.away &&
        readiness != AlertsHubReadiness.offline;

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? l10n.alertsAdd : l10n.alertsEditTitle),
        actions: [
          if (!isNew)
            IconButton(
              tooltip: l10n.alertsDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: canDelete ? () => _save(config, remove: true) : null,
            ),
          TextButton(
            onPressed: canSave ? () => _save(config) : null,
            child: Text(l10n.save),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (blockedReason != null)
                _ReadinessBanner(
                  message: blockedReason,
                  showUpdate: rule.kind.isV2 &&
                      readiness == AlertsHubReadiness.needsHubUpdate,
                  updating: _updatingHub,
                  onUpdate: () => _updateHub(l10n, engineView),
                ),
              Text(l10n.alertsKind,
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in AlertKind.values)
                    ChoiceChip(
                      label: Text(kindLabel(l10n, k)),
                      selected: rule.kind == k,
                      onSelected: (_) => _selectKind(k),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(l10n.alertsDevices,
                  style: Theme.of(context).textTheme.labelLarge),
              if (rule.kind == AlertKind.limit) ...[
                if (limitDevices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(l10n.alertsNoDevicesForKind),
                  ),
                for (final d in limitDevices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      selectedLimitDevice?.ieee == d.ieee
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selectedLimitDevice?.ieee == d.ieee
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(d.name),
                    selected: selectedLimitDevice?.ieee == d.ieee,
                    onTap: () => _selectLimitDevice(d, byIeee[d.ieee], l10n),
                  ),
                if (selectedLimitDevice != null) ...[
                  const SizedBox(height: 16),
                  Text(l10n.alertsReading,
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  if (readings.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in readings)
                          ChoiceChip(
                            label: Text(readingLabel(l10n, f.property)),
                            selected: rule.property == f.property,
                            onSelected: (_) => setState(() {
                              _rule = rule.copyWith(
                                property: () => f.property,
                                reading: () => readingLabel(l10n, f.property),
                                unit: () => f.unit,
                              );
                            }),
                          ),
                      ],
                    )
                  else if (rule.property != null)
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(readingLabel(l10n, rule.property!,
                              fallback: rule.reading)),
                          selected: true,
                          onSelected: (_) {},
                        ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      SegmentedButton<LimitDirection>(
                        segments: [
                          ButtonSegment(
                            value: LimitDirection.above,
                            label: Text(l10n.alertsLimitAbove),
                          ),
                          ButtonSegment(
                            value: LimitDirection.below,
                            label: Text(l10n.alertsLimitBelow),
                          ),
                        ],
                        selected: {rule.direction ?? LimitDirection.above},
                        onSelectionChanged: (s) => setState(() => _rule =
                            rule.copyWith(direction: () => s.first)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const Key('alert-limit-value'),
                          controller: _limitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                            labelText: l10n.alertsLimitValue,
                            suffixText:
                                (limitUnit != null && limitUnit.isNotEmpty)
                                    ? limitUnit
                                    : null,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ] else ...[
                if (candidates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(l10n.alertsNoDevicesForKind),
                  ),
                for (final d in candidates)
                  CheckboxListTile(
                    title: Text(d.name),
                    value: chosen.contains(d.ieee),
                    onChanged: (v) =>
                        setState(() => _rule = rule.copyWith(devices: [
                              for (final x in rule.devices)
                                if (x.ieee != d.ieee) x,
                              if (v == true) d,
                            ])),
                  ),
              ],
              if (rule.kind == AlertKind.opened) ...[
                const SizedBox(height: 16),
                SwitchListTile(
                  title: Text(l10n.alertsHours),
                  subtitle: Text(rule.from == null
                      ? l10n.alertsHoursAny
                      : '${rule.from} – ${rule.to}'),
                  value: rule.from != null,
                  onChanged: (v) => setState(() => _rule = rule.copyWith(
                      from: () => v ? '23:00' : null,
                      to: () => v ? '06:00' : null)),
                ),
                if (rule.from != null)
                  Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: Text(l10n.alertsHoursFrom),
                          subtitle: Text(rule.from!),
                          onTap: () => _pickTime(
                              rule.from!,
                              (t) => setState(
                                  () => _rule = rule.copyWith(from: () => t))),
                        ),
                      ),
                      Expanded(
                        child: ListTile(
                          title: Text(l10n.alertsHoursTo),
                          subtitle: Text(rule.to!),
                          onTap: () => _pickTime(
                              rule.to!,
                              (t) => setState(
                                  () => _rule = rule.copyWith(to: () => t))),
                        ),
                      ),
                    ],
                  ),
              ],
              if (rule.kind == AlertKind.battery) ...[
                const SizedBox(height: 16),
                Text('${l10n.alertsThreshold} ${rule.threshold}%',
                    style: Theme.of(context).textTheme.labelLarge),
                Slider(
                  value: rule.threshold.toDouble(),
                  min: 5,
                  max: 50,
                  divisions: 9,
                  label: '${rule.threshold}%',
                  onChanged: (v) => setState(
                      () => _rule = rule.copyWith(threshold: v.round())),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  AlertRule _initialRule(AlertsConfig config, List<Z2mDevice> devices,
      String base, AppLocalizations l10n) {
    final byId =
        config.allAlerts.where((a) => a.id == widget.alertId).firstOrNull;
    if (byId != null) {
      // Refresh each device's topic and name by IEEE so a renamed device heals
      // when its alert is opened and re-saved.
      if (devices.isEmpty) return byId;
      final byIeee = {
        for (final d in devices)
          if (d.ieeeAddress != null) d.ieeeAddress!: d,
      };
      return byId.copyWith(devices: [
        for (final d in byId.devices)
          if (byIeee[d.ieee] case final live?)
            AlertDevice(
                ieee: d.ieee,
                topic: composeTopic(base, live.friendlyName),
                name: live.friendlyName)
          else
            d,
      ]);
    }

    final wantedKind = AlertKind.values.asNameMap()[widget.kind];
    final device =
        devices.where((d) => d.ieeeAddress == widget.ieee).firstOrNull;

    // For Notify me… on a limit device, always start a new rule so a user can
    // add several limits (e.g. VOC and PM2.5) on the same multi-sensor.
    if (wantedKind != AlertKind.limit && widget.ieee != null) {
      final existing = config.allAlerts
          .where((a) =>
              (wantedKind == null || a.kind == wantedKind) &&
              a.devices.any((d) => d.ieee == widget.ieee))
          .firstOrNull;
      if (existing != null) return existing;
    }

    final kind = wantedKind ?? AlertKind.leak;
    final alertDevice = device == null
        ? null
        : AlertDevice(
            ieee: device.ieeeAddress!,
            topic: composeTopic(base, device.friendlyName),
            name: device.friendlyName);
    if (kind == AlertKind.limit && device != null && alertDevice != null) {
      final readings = alertReadingsOf(classifyExposes(device.rawExposes));
      final used = {
        for (final r in config.v2Alerts)
          if (r.kind == AlertKind.limit &&
              r.devices.any((d) => d.ieee == alertDevice.ieee) &&
              r.property != null)
            r.property!,
      };
      final first = readings
              .where((f) => !used.contains(f.property))
              .firstOrNull ??
          readings.firstOrNull;
      return AlertRule(
        id: newAlertId(),
        kind: AlertKind.limit,
        devices: [alertDevice],
        property: first?.property,
        reading:
            first == null ? null : readingLabel(l10n, first.property),
        direction: LimitDirection.above,
        unit: first?.unit,
      );
    }
    return AlertRule(
      id: newAlertId(),
      kind: kind,
      devices: [if (alertDevice != null) alertDevice],
      direction: kind == AlertKind.limit ? LimitDirection.above : null,
    );
  }

  void _selectKind(AlertKind k) {
    final rule = _rule!;
    if (rule.kind == k) return;
    _limitCtrl.clear();
    setState(() {
      _rule = rule.copyWith(
        kind: k,
        devices: const [],
        property: () => null,
        reading: () => null,
        direction: () => k == AlertKind.limit ? LimitDirection.above : null,
        limit: () => null,
        unit: () => null,
      );
    });
  }

  void _selectLimitDevice(
      AlertDevice d, Z2mDevice? z2m, AppLocalizations l10n) {
    final rule = _rule!;
    if (rule.devices.length == 1 && rule.devices.first.ieee == d.ieee) return;
    final readings = z2m == null
        ? const <DeviceFeature>[]
        : alertReadingsOf(classifyExposes(z2m.rawExposes));
    final first = readings.firstOrNull;
    setState(() {
      _rule = rule.copyWith(
        devices: [d],
        property: () => first?.property,
        reading: () =>
            first == null ? null : readingLabel(l10n, first.property),
        direction: () => rule.direction ?? LimitDirection.above,
        unit: () => first?.unit,
      );
    });
  }

  String? _blockedReason(
      AppLocalizations l10n, AlertKind kind, AlertsHubReadiness r) {
    if (r == AlertsHubReadiness.away) return l10n.alertsNeedHome;
    if (r == AlertsHubReadiness.offline) return l10n.alertsNotConnected;
    if (!kind.isV2) return null;
    return switch (r) {
      AlertsHubReadiness.ready => null,
      AlertsHubReadiness.checking => l10n.engineChecking,
      AlertsHubReadiness.needsHubUpdate => l10n.alertsHubNeedsUpdate,
      AlertsHubReadiness.nodeRedRunning => l10n.alertsNodeRedRunning,
      AlertsHubReadiness.paused => l10n.alertsStatusPaused,
      AlertsHubReadiness.hubNotReady => l10n.alertsHubNotReady,
      AlertsHubReadiness.away => l10n.alertsNeedHome,
      AlertsHubReadiness.offline => l10n.alertsNotConnected,
    };
  }

  static bool _reports(DeviceProfile p, AlertKind kind) =>
      alertKindsOf(p).contains(kind);

  Future<void> _pickTime(String hhmm, void Function(String) done) async {
    final parts = hhmm.split(':');
    final t = await showTimePicker(
        context: context,
        initialTime:
            TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])));
    if (t != null) {
      done(
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _updateHub(AppLocalizations l10n, EngineView? view) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _updatingHub = true);
    try {
      final (answer, _) = await installEngineOn(
        ref,
        widget.connectionId,
        from: EngineFrom.update,
        z2m: view?.hub?.version,
      );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(answer == HubAnswer.ok
            ? l10n.alertsHubUpdated
            : l10n.alertsHubFailed),
      ));
    } finally {
      if (mounted) setState(() => _updatingHub = false);
    }
  }

  Future<void> _save(AlertsConfig config, {bool remove = false}) async {
    final l10n = context.l10n;
    final commaDecimal = _usesCommaDecimal(Localizations.localeOf(context));
    var rule = _rule!;
    if (!remove && rule.kind == AlertKind.limit) {
      final parsed =
          parseAlertLimit(_limitCtrl.text, commaDecimal: commaDecimal);
      if (parsed == null) return;
      rule = rule.copyWith(
        limit: () => parsed,
        direction: () => rule.direction ?? LimitDirection.above,
        reading: () => rule.property == null
            ? rule.reading
            : readingLabel(l10n, rule.property!, fallback: rule.reading),
      );
    }

    final wasInV1 = config.alerts.any((a) => a.id == rule.id);
    final wasInV2 = config.v2Alerts.any((a) => a.id == rule.id);
    final added = !remove && !wasInV1 && !wasInV2;
    final touchesV1 = wasInV1 || (!remove && !rule.kind.isV2);
    final touchesV2 = wasInV2 || (!remove && rule.kind.isV2);

    AlertsConfig apply(AlertsConfig cur) {
      final nextV1 = [
        for (final a in cur.alerts)
          if (a.id != rule.id) a,
        if (!remove && !rule.kind.isV2) rule,
      ];
      final nextV2 = [
        for (final a in cur.v2Alerts)
          if (a.id != rule.id) a,
        if (!remove && rule.kind.isV2) rule,
      ];
      return cur.copyWith(
        alerts: nextV1,
        v2Alerts: nextV2,
        v2Text: touchesV2 && !AlertsService.hasAllV2Texts(cur.v2Text)
            ? AlertsService.v2TextsFor(l10n)
            : cur.v2Text,
      );
    }

    setState(() => _saving = true);
    final AlertPublishStatus status;
    try {
      final service = ref.read(alertsServiceProvider);
      if (touchesV1 && touchesV2) {
        status = await service.mutateBoth(widget.connectionId, apply);
      } else if (touchesV2) {
        status = await service.mutateRules(widget.connectionId, apply);
      } else {
        status = await service.mutateConfig(widget.connectionId, apply);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    if (status != AlertPublishStatus.ok) {
      final msg = status == AlertPublishStatus.away
          ? l10n.alertsNeedHome
          : l10n.alertsNotConnected;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    if (added) ref.read(analyticsProvider).track(AlertAdded(rule.kind.name));
    Navigator.of(context).pop();
  }
}

class _ReadinessBanner extends StatelessWidget {
  const _ReadinessBanner({
    required this.message,
    required this.showUpdate,
    required this.updating,
    required this.onUpdate,
  });

  final String message;
  final bool showUpdate;
  final bool updating;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Card(
      key: const Key('alert-editor-blocked'),
      color: theme.colorScheme.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: theme.textTheme.bodyMedium),
            if (showUpdate) ...[
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('alert-editor-update-hub'),
                onPressed: updating ? null : onUpdate,
                child: updating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.alertsUpdateHub),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Read-only, non-diagnostic top-level numeric sensor exposes eligible for a
/// [AlertKind.limit] alert (excludes writable config knobs, `battery`, and
/// `linkquality`).
List<DeviceFeature> alertReadingsOf(DeviceProfile p) => [
      for (final f in p.readings)
        if (!f.settable) f,
    ];

/// The alert kinds a device can have, from what it reports.
Set<AlertKind> alertKindsOf(DeviceProfile p) => {
      if (p.feature('water_leak') != null) AlertKind.leak,
      if (p.feature('smoke') != null) AlertKind.smoke,
      if (p.feature('carbon_monoxide') != null) AlertKind.co,
      if (p.feature('contact') != null) AlertKind.opened,
      if (alertReadingsOf(p).isNotEmpty) AlertKind.limit,
      if (p.battery != null || p.feature('battery_low') != null)
        AlertKind.battery,
    };

/// The alert a device page offers first (`leak`, `smoke`, `co`, `opened`,
/// `limit`, `battery`), or null when the device reports none of these.
String? alertKindFor(DeviceProfile p) {
  final kinds = alertKindsOf(p);
  for (final k in AlertKind.values) {
    if (kinds.contains(k)) return k.name;
  }
  return null;
}
