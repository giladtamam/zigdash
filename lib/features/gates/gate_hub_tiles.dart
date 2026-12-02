/// Auto-close and schedule tiles are run by Node-RED on the hub, so no tap
/// is ever checked: their target is checked before the config is sent
/// (docs/design/gate-press.md §3.3).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../scenes/scenes_providers.dart' show homeBaseTopicFrom;
import 'gate_guard.dart';
import 'gates_providers.dart';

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
