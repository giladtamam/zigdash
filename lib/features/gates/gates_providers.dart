import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_guard.dart';
import 'gate_store.dart';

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

/// A Home's gates as the dashboard draws them (HomeGateGuard.watch): the
/// cached list at once, then every hub copy as it arrives.
final homeGatesProvider = StreamProvider.family<HomeGatesView, String>((
  ref,
  connectionId,
) async* {
  final guard = await ref.watch(homeGateGuardProvider(connectionId).future);
  yield* guard.watch();
});

/// The gates the dashboard draws: [homeGatesProvider], or this phone's
/// cached list while that is still opening, so a known gate never shows a
/// plain switch for a frame.
/// [listen] false reads without watching, outside build.
HomeGatesView homeGatesNow(
  WidgetRef ref,
  String connectionId, {
  bool listen = true,
}) {
  T get<T>(ProviderListenable<T> p) => listen ? ref.watch(p) : ref.read(p);
  return get(homeGatesProvider(connectionId)).valueOrNull ??
      HomeGatesView(
        HomeGates.decode(
          get(sharedPreferencesProvider).getString(homeGatesKey(connectionId)),
        ),
        const {},
      );
}

/// This phone's gates left with an unconfirmed OPEN input
/// (gatesOpenUnconfirmed); invalidated when setup changes the list.
final gatesOpenUnconfirmedProvider = Provider.family<Map<String, int>, String>(
  (ref, connectionId) =>
      gatesOpenUnconfirmed(ref.watch(sharedPreferencesProvider), connectionId),
);
