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

/// The controls (connection, the tile's context, its slot) with a tap waiting
/// for the connection, and the topic and command the latest tap there asked for.
final _waiting =
    <(String, BuildContext, Object?), (String, void Function(MqttManager mgr))>{};

/// Runs a control action with feedback: light haptic + [publish] once the
/// broker is connected (a tap waits up to 4 s for a reconnect, e.g. after
/// leaving Wi-Fi); otherwise a heavier haptic + a "Not connected" snackbar
/// and NO publish (so a silently-dropped tap is visible to the user).
/// A newer tap on the same control while one waits replaces its command:
/// only the latest is sent (Open then Stop stops; two TOGGLEs don't cancel
/// out), and the replaced tap says nothing. A tile with several switches
/// gives each its own [slot], so tapping light 1 then light 2 sends both.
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
  void Function(MqttManager mgr) publish, {
  Object? slot,
}) async {
  // The checks below can outlast the widget (a sheet closed right after a
  // tap): read through the scope's container, which doesn't.
  final container = ProviderScope.containerOf(context, listen: false);
  void refuse(String Function(BuildContext) text) {
    unawaited(HapticFeedback.heavyImpact());
    if (!context.mounted) return;
    // Several lights tapped offline say it once, not one after the other.
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text(context))));
  }

  final key = (connectionId, context, slot);
  if (_waiting.containsKey(key)) {
    _waiting[key] = (topic, publish);
    return;
  }
  _waiting[key] = (topic, publish);
  var latest = (topic, publish);
  final bool ready;
  final MqttManager mgr;
  try {
    mgr = await container.read(mqttManagerProvider(connectionId).future);
    ready = await mgr.readyForTap();
  } finally {
    latest = _waiting.remove(key) ?? latest;
  }
  if (!ready) {
    refuse((c) => c.l10n.controlNotConnected);
    return;
  }
  final (sendTopic, send) = latest;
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
        sendTopic,
        base: await homeBaseTopicFrom(container.read, connectionId) ?? '',
      )) {
    // An unreadable cache refuses every device until the hub's list comes,
    // with no gate tile to point to.
    refuse(
      (c) => gates.suspect ? c.l10n.controlNotSent : c.l10n.controlGateRefused,
    );
    return;
  }
  if (!mgr.takesCommands) {
    refuse((c) => c.l10n.controlNotConnected);
    return;
  }
  // Fire-and-forget: haptics are best-effort; no need to block on them.
  unawaited(HapticFeedback.selectionClick());
  send(mgr);
}

/// The snackbar for a hub-run tile the gate check refused, or null.
String Function(BuildContext)? hubConfigRefusal(bool? reachesGate) =>
    switch (reachesGate) {
      false => null,
      true => (BuildContext c) => c.l10n.panelFormGateTopic,
      null => (BuildContext c) => c.l10n.controlNotSent,
    };
