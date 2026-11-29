import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart';
import 'gate_guard.dart';

/// A Home's gate guard in the app, for the session (as its MQTT manager):
/// in-app scenes, and later the tiles, ask it before switching anything.
final homeGateGuardProvider = FutureProvider.family<HomeGateGuard, String>((
  ref,
  connectionId,
) async {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final guard = await HomeGateGuard.open(
    prefs: ref.watch(sharedPreferencesProvider),
    connectionId: connectionId,
    mgr: mgr,
  );
  ref.onDispose(guard.dispose);
  return guard;
});
