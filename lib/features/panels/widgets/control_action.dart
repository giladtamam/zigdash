import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../gates/gate_guard.dart';
import '../../gates/gates_providers.dart';
import '../../scenes/scenes_providers.dart' show homeBaseTopicFrom;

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
  // The checks below can outlast the widget (a sheet closed right after a
  // tap): read through the scope's container, which doesn't.
  final container = ProviderScope.containerOf(context, listen: false);
  void refuse(String Function(BuildContext) text) {
    unawaited(HapticFeedback.heavyImpact());
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text(context))));
  }

  final mgr = await container.read(mqttManagerProvider(connectionId).future);
  if (!mgr.isConnected) {
    refuse((c) => c.l10n.controlNotConnected);
    return;
  }
  final HomeGateGuard guard;
  try {
    guard = await container.read(homeGateGuardProvider(connectionId).future);
  } catch (_) {
    // Can't tell a gate from a lamp: send nothing, and open it again on the
    // next tap.
    container.invalidate(homeGateGuardProvider(connectionId));
    refuse((c) => c.l10n.controlNotSent);
    return;
  }
  // A Home with no gates (most) reads nothing more.
  final gates = await guard.gates();
  if (!gates.isEmpty &&
      await guard.targetsGate(
        topic,
        base: await homeBaseTopicFrom(container.read, connectionId) ?? '',
      )) {
    // An unreadable cache refuses every device until the hub's list comes,
    // with no gate tile to point to.
    refuse(
      (c) => gates.suspect ? c.l10n.controlNotSent : c.l10n.controlGateRefused,
    );
    return;
  }
  if (!mgr.isConnected) {
    refuse((c) => c.l10n.controlNotConnected);
    return;
  }
  // Fire-and-forget: haptics are best-effort; no need to block on them.
  unawaited(HapticFeedback.selectionClick());
  publish(mgr);
}

/// For an own tile that switches [topic] without the app (an auto-close or
/// schedule, run by Node-RED on the hub, so no tap is ever checked): true
/// when it could switch a gate, null when that can't be told (the guard
/// couldn't open). [read] and [invalidate] are a widget's container or a
/// provider's ref.
Future<bool?> hubTileReachesGate(
  T Function<T>(ProviderListenable<T> provider) read,
  void Function(ProviderOrFamily provider) invalidate,
  String connectionId,
  String topic,
) async {
  final HomeGateGuard guard;
  try {
    guard = await read(homeGateGuardProvider(connectionId).future);
  } catch (_) {
    invalidate(homeGateGuardProvider(connectionId));
    return null;
  }
  if ((await guard.gates()).isEmpty) return false;
  return guard.targetsGate(
    topic,
    base: await homeBaseTopicFrom(read, connectionId) ?? '',
  );
}

/// The snackbar for a hub-run tile the gate check refused, or null.
String Function(BuildContext)? hubConfigRefusal(bool? reachesGate) =>
    switch (reachesGate) {
      false => null,
      true => (BuildContext c) => c.l10n.panelFormGateTopic,
      null => (BuildContext c) => c.l10n.controlNotSent,
    };
