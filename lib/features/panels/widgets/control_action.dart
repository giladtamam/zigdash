import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';

/// The controls (connection, the tile's context) with a tap waiting for
/// the connection, and the command the latest tap there asked for.
final _waiting = <(String, BuildContext), void Function(MqttManager mgr)>{};

/// Runs a control action with feedback: light haptic + [publish] once the
/// broker is connected (a tap waits up to 4 s for a reconnect, e.g. after
/// leaving Wi-Fi); otherwise a heavier haptic + a "Not connected" snackbar
/// and NO publish (so a silently-dropped tap is visible to the user).
/// A newer tap on the same control while one waits replaces its command:
/// only the latest is sent (Open then Stop stops; two TOGGLEs don't cancel
/// out), and the replaced tap says nothing.
Future<void> runControlAction(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  void Function(MqttManager mgr) publish,
) async {
  final key = (connectionId, context);
  if (_waiting.containsKey(key)) {
    _waiting[key] = publish;
    return;
  }
  _waiting[key] = publish;
  var send = publish;
  final bool ready;
  final MqttManager mgr;
  try {
    mgr = await ref.read(mqttManagerProvider(connectionId).future);
    ready = await mgr.readyForTap();
  } finally {
    send = _waiting.remove(key) ?? send;
  }
  if (ready) {
    // Fire-and-forget: haptics are best-effort; no need to block on them.
    unawaited(HapticFeedback.selectionClick());
    send(mgr);
  } else {
    unawaited(HapticFeedback.heavyImpact());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.controlNotConnected)),
    );
  }
}
