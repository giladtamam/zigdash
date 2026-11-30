import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../gates/gates_providers.dart';
import '../../scenes/scenes_providers.dart' show homeBaseTopic;

/// Runs a control action with feedback: light haptic + [publish] when the
/// broker is connected; otherwise a heavier haptic + a "Not connected"
/// snackbar and NO publish (so a silently-dropped tap is visible to the user).
///
/// [topic] is where [publish] sends. Anything that could switch a gate
/// (its device by any name, a group with it, the bridge) is refused with
/// its own snackbar: a gate is pressed only from its gate tile, through the
/// hub (docs/design/gate-press.md §3.3). Every in-app control comes here:
/// device tiles, the device sheet and page, and own tiles.
Future<void> runControlAction(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  String topic,
  void Function(MqttManager mgr) publish,
) async {
  final mgr = await ref.read(mqttManagerProvider(connectionId).future);
  final guard = await ref.read(homeGateGuardProvider(connectionId).future);
  // A Home with no gates (most) reads nothing more.
  if (!(await guard.gates()).isEmpty &&
      await guard.targetsGate(
        topic,
        base: await homeBaseTopic(ref, connectionId) ?? '',
      )) {
    unawaited(HapticFeedback.heavyImpact());
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.controlGateRefused)));
    return;
  }
  if (mgr.isConnected) {
    // Fire-and-forget: haptics are best-effort; no need to block on them.
    unawaited(HapticFeedback.selectionClick());
    publish(mgr);
  } else {
    unawaited(HapticFeedback.heavyImpact());
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.controlNotConnected)));
  }
}
