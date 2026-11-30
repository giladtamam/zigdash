/// Whether the ZigGate view shows now (docs/design/gate-press.md §3.4b):
/// the setting (ziggate_setting.dart) for a Home this phone still has, with
/// at least one gate, and for a shared home once its gates and gate PIN
/// were heard. The router follows [zigGateHomeProvider].
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/connection_repo.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../kiosk/kiosk.dart';
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_store.dart';
import 'gates_providers.dart';
import 'ziggate_setting.dart';
import 'ziggate_view.dart';

/// The view can be turned on for a Home: a gate and its gate PIN (or the
/// hub's word that it has none) are known, so it can always be left.
bool zigGateCanTurnOn(HomeGates gates, GatePinKnown? pin) =>
    gates.gates.isNotEmpty && (pin is GatePinSet || pin is GatePinNone);

/// How leaving the view asks: with no gate known and no PIN to check, a
/// plain confirm, so the view never holds the phone for good.
GatePinKnown zigGateLeavePin(GatePinKnown? pin, HomeGates gates) {
  final known = pin ?? const GatePinUnknown();
  if (gates.gates.isEmpty &&
      (known is GatePinUnknown || known is GatePinUnreadable)) {
    return const GatePinNone();
  }
  return known;
}

class ZigGateLock {
  const ZigGateLock({
    this.connectionId,
    this.gone = false,
    this.gates = false,
    this.waiting = false,
    this.ready = false,
  });

  /// The Home of the setting, or null when off.
  final String? connectionId;

  /// The connection list has loaded without it: the setting goes once the
  /// store confirms it.
  final bool gone;

  /// It has a gate (a cache not yet trusted counts).
  final bool gates;

  /// A shared home's view, waiting for its gates and gate PIN.
  final bool waiting;

  /// Waiting, and both are heard: it turns on.
  final bool ready;

  /// The Home whose view shows, or null (off, or the dashboard for now).
  String? get viewHome =>
      connectionId != null && !gone && gates && (!waiting || ready)
      ? connectionId
      : null;
}

/// The setting against what this phone knows of its Home, again on every
/// change of the setting, the connection list, the Home's gates, and while
/// waiting its connection and gate PIN.
final zigGateLockProvider = Provider<ZigGateLock>((ref) {
  final setting = ref.watch(zigGateViewProvider);
  final id = setting.connectionId;
  if (id == null) return const ZigGateLock();
  // Kiosk holds the screen: the view waits until it ends.
  if (ref.watch(kioskProvider).on) return ZigGateLock(connectionId: id);
  final homes = ref.watch(connectionsStreamProvider);
  // Only once the list has loaded: a cold start keeps the view.
  if (homes.hasValue && !homes.requireValue.any((c) => c.id == id)) {
    return ZigGateLock(connectionId: id, gone: true);
  }
  final gates =
      ref.watch(homeGatesProvider(id)).valueOrNull?.gates ??
      HomeGates.decode(
        ref.watch(sharedPreferencesProvider).getString(homeGatesKey(id)),
      );
  if (gates.isEmpty) return ZigGateLock(connectionId: id);
  if (!setting.waiting) return ZigGateLock(connectionId: id, gates: true);
  // Checked again on every connect of the Home, until it holds.
  ref.watch(connectionStatusProvider(id));
  return ZigGateLock(
    connectionId: id,
    gates: true,
    waiting: true,
    ready: zigGateCanTurnOn(
      gates,
      ref.watch(gatePinKnownProvider(id)).valueOrNull,
    ),
  );
});

/// The Home whose ZigGate view the app is kept on, or null. Also drops the
/// setting of a Home that is gone and turns a waiting view on once ready.
final zigGateHomeProvider = Provider<String?>((ref) {
  ref.listen<ZigGateLock>(zigGateLockProvider, (_, lock) {
    final id = lock.connectionId;
    if (id == null) return;
    final setting = ref.read(zigGateViewProvider.notifier);
    if (lock.gone) {
      // The list can lag a Home just added (joining a shared home): only
      // the store itself saying it's gone drops the setting.
      unawaited(() async {
        try {
          final home = await ref.read(connectionRepoProvider).getById(id);
          if (home == null &&
              ref.read(zigGateViewProvider).connectionId == id) {
            await setting.turnOff();
          }
        } catch (_) {
          // Not known: kept.
        }
      }());
    } else if (lock.waiting && lock.ready) {
      scheduleMicrotask(() => unawaited(setting.ready(id)));
    }
  }, fireImmediately: true);
  return ref.watch(zigGateLockProvider).viewHome;
});
