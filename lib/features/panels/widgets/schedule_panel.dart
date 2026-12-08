import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../data/database/database.dart';
import '../../../data/repositories/panel_repo.dart';
import '../../../mqtt/json_path.dart';
import '../models/panel_config.dart';
import '../providers/panel_value_provider.dart';
import '../services/automation_config_publisher.dart';
import '../../gates/gate_hub_tiles.dart';
import 'control_action.dart' show hubConfigRefusal;

/// Dashboard tile for a server-side daily schedule. Shows the open/close
/// times and an enable switch; reflects the Node-RED flow's reported
/// next-action and warns when the scheduler is offline. The actual clock
/// lives in Node-RED — this widget only writes config + reads status.
class SchedulePanel extends ConsumerStatefulWidget {
  const SchedulePanel({
    super.key,
    required this.connectionId,
    required this.target,
    required this.panel,
    required this.config,
  });

  final String connectionId;
  final String target; // composed shutter command topic (publish topic)
  final Panel panel;
  final ScheduleConfig config;

  @override
  ConsumerState<SchedulePanel> createState() => _SchedulePanelState();
}

class _SchedulePanelState extends ConsumerState<SchedulePanel> {
  bool _busy = false;

  Future<void> _toggleEnabled(bool v) async {
    if (_busy) return;
    setState(() => _busy = true);
    final panel = widget.panel;
    final next = widget.config.copyWith(enabled: v);
    void say(String Function(BuildContext) text) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(text(context))));
    }

    try {
      // Turning on a tile whose target could switch a gate: refused before
      // anything changes (the hub runs it with no tap to check).
      if (v) {
        final container = ProviderScope.containerOf(context, listen: false);
        final refusal = hubConfigRefusal(await hubTileReachesGate(
            container.read, container.invalidate, widget.connectionId,
            widget.target));
        if (refusal != null) return say(refusal);
        if (!mounted) return;
      }
      await ref.read(panelRepoProvider).update(
            id: panel.id,
            name: panel.name,
            topic: panel.topic,
            subscribeTopic: panel.subscribeTopic,
            topicPrefixOverride: panel.topicPrefixOverride,
            qos: panel.qos,
            retain: panel.retain,
            width: panel.width,
            config: next,
          );
      final result =
          await ref.read(automationConfigPublisherProvider).publishConfig(
                connectionId: widget.connectionId,
                panelId: panel.id,
                name: panel.name,
                target: widget.target,
                config: next,
              );
      switch (result) {
        case HubConfigPublish.sent:
          break;
        case HubConfigPublish.offline:
          say((c) => c.l10n.panelScheduleSavedOffline);
        case HubConfigPublish.reachesGate:
          say(hubConfigRefusal(true)!);
        case HubConfigPublish.notChecked:
          say(hubConfigRefusal(null)!);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final panel = widget.panel;
    final config = widget.config;

    // One subscription to the state topic; pull both fields from the payload.
    final stateAsync = ref.watch(panelValueProvider(PanelStreamKey(
      connectionId: widget.connectionId,
      topic: AutomationConfigPublisher.stateTopic(panel.id),
      jsonPath: null,
    )));
    final bridgeAsync = ref.watch(panelValueProvider(PanelStreamKey(
      connectionId: widget.connectionId,
      topic: AutomationConfigPublisher.bridgeStateTopic,
      jsonPath: null,
    )));

    String? nextAction;
    String? nextAt;
    stateAsync.whenData((raw) {
      if (raw == null) return;
      nextAction = extractByPath(raw.toString(), 'nextAction')?.toString();
      nextAt = extractByPath(raw.toString(), 'nextAt')?.toString();
    });

    final offline = bridgeAsync.maybeWhen(
      data: (v) => v?.toString() != 'online',
      orElse: () => true,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Icon(Icons.schedule, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(panel.name,
                    style: Theme.of(context).textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Switch(
                value: config.enabled,
                onChanged: _busy ? null : _toggleEnabled,
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.wb_sunny_outlined, size: 18),
              const SizedBox(width: 6),
              Text(context.l10n.panelScheduleOpensAt(config.openTime)),
              const SizedBox(width: 16),
              const Icon(Icons.nightlight_outlined, size: 18),
              const SizedBox(width: 6),
              Text(context.l10n.panelScheduleClosesAt(config.closeTime)),
            ]),
            const SizedBox(height: 8),
            if (offline)
              Row(children: [
                Icon(Icons.cloud_off, size: 16, color: scheme.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(context.l10n.panelScheduleOfflineWarning,
                      style: TextStyle(color: scheme.error, fontSize: 12)),
                ),
              ])
            else if (config.enabled && nextAction != null && nextAt != null)
              Text(
                  context.l10n.panelScheduleNext(
                    nextAction == 'open'
                        ? context.l10n.panelScheduleActionOpen
                        : nextAction == 'close'
                            ? context.l10n.panelScheduleActionClose
                            : nextAction!,
                    nextAt!,
                  ),
                  style: TextStyle(color: scheme.outline, fontSize: 12))
            else if (!config.enabled)
              Text(context.l10n.panelScheduleDisabled,
                  style: TextStyle(color: scheme.outline, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
