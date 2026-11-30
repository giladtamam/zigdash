/// "This relay opens a gate" (docs/design/gate-press.md §3.1): where a
/// relay's sheet opens the gate setup, and what the phone keeps when it
/// ends.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../engine/automations_repo.dart' show automationsProvider;
import '../../engine/engine_providers.dart' show engineViewProvider;
import '../../engine/engine_status.dart' show HubEnginePhase;
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../devices/device_profile.dart';
import '../discovery/providers/discovery_provider.dart';
import '../scenes/scenes_providers.dart' show homeBaseTopicFrom;
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_setup_port.dart';
import 'gate_setup_screen.dart';
import 'gate_store.dart';
import 'gates_providers.dart';

/// The gangs of a relay that can become a gate: each non-light switch, by
/// its endpoint (null for the whole device). Empty for a garage or gate
/// controller (`trigger`): it makes its own pulse, so the relay's timed
/// press and its test don't apply, and its setup comes later.
List<String?> gateRelayEndpoints(DeviceProfile profile) {
  if (profile.gateTrigger != null) return const [];
  return [
    for (final f in profile.switches)
      if (f.parent != 'light')
        f.property.startsWith('state_') ? f.property.substring(6) : null,
  ];
}

/// Opens the setup for gang [endpoint] of the relay [ieee] and keeps its
/// result: a gate left with an OPEN input the check didn't confirm is
/// pressed with a hold on this phone until setup is saved. Reads and shows
/// through what the caller captured, since the sheet that started it is
/// closed by then. Null when setup couldn't open (the snackbar says so).
Future<GateSetupResult?> openGateSetup({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required String ieee,
  String? endpoint,
}) async {
  MqttGateSetupPort? port;
  try {
    final mgr = await container
        .read(mqttManagerProvider(connectionId).future)
        .timeout(const Duration(seconds: 6));
    final base = await homeBaseTopicFrom(container.read, connectionId);
    if (base != null) {
      // The topics use Zigbee2MQTT's name, not the tile's.
      final devices = await _value(
        container,
        bridgeDevicesStreamProvider((connectionId: connectionId, base: base)),
        (_) => true,
        const Duration(seconds: 4),
      );
      final device = devices
          .where(
            (d) => normalizeIeee(d.ieeeAddress ?? '') == normalizeIeee(ieee),
          )
          .firstOrNull;
      if (device != null) {
        port = MqttGateSetupPort(
          mgr: mgr,
          base: base,
          ieee: ieee,
          name: device.friendlyName,
          endpoint: endpoint,
          engine: () => _value(
            container,
            engineViewProvider(connectionId),
            (v) => v.phase != HubEnginePhase.checking,
            const Duration(seconds: 6),
          ),
          rules: () => _value(
            container,
            automationsProvider(connectionId),
            (_) => true,
            const Duration(seconds: 4),
          ),
        );
      }
    }
  } catch (_) {}
  if (port == null) {
    messenger.showSnackBar(SnackBar(content: Text(notSent)));
    return null;
  }
  final GateSetupResult? result;
  try {
    result = await navigator.push<GateSetupResult>(
      MaterialPageRoute(builder: (_) => GateSetupScreen(port: port!)),
    );
  } finally {
    port.dispose();
  }
  if (await rememberGateSetupResult(
    container.read(sharedPreferencesProvider),
    connectionId,
    ieee,
    result,
  )) {
    container.invalidate(gatesOpenUnconfirmedProvider(connectionId));
  }
  return result;
}

/// Keeps what this phone needs from how setup ended: left with an OPEN
/// input the check didn't confirm, every press is a hold here until setup
/// is saved again. True when the kept list may have changed.
Future<bool> rememberGateSetupResult(
  SharedPreferences prefs,
  String connectionId,
  String ieee,
  GateSetupResult? result,
) async {
  final unconfirmed = switch (result) {
    GateSetupResult.leftOpenUnconfirmed => true,
    GateSetupResult.saved => false,
    _ => null,
  };
  if (unconfirmed == null) return false;
  await setGateOpenUnconfirmed(
    prefs,
    connectionId,
    ieee,
    unconfirmed: unconfirmed,
  );
  return true;
}

/// [provider]'s first value that passes [ok], kept alive while waiting.
Future<T> _value<T>(
  ProviderContainer container,
  ProviderListenable<AsyncValue<T>> provider,
  bool Function(T) ok,
  Duration wait,
) {
  final done = Completer<T>();
  final sub = container.listen<AsyncValue<T>>(provider, (_, next) {
    if (next case AsyncData(:final value) when ok(value)) {
      if (!done.isCompleted) done.complete(value);
    } else if (next case AsyncError(:final error)) {
      if (!done.isCompleted) done.completeError(error);
    }
  }, fireImmediately: true);
  return done.future.timeout(wait).whenComplete(sub.close);
}
