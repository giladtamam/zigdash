import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/connection_repo.dart';
import '../../core/lifecycle/network_watcher.dart' show networkKindProvider;
import '../../engine/engine_providers.dart';
import '../../mqtt/net_switch.dart' show NetworkKind;
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_status.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_setup.dart';
import '../devices/devices_providers.dart' show homeBaseTopicProvider;
import '../discovery/providers/discovery_provider.dart';
import '../settings/providers/settings_controller.dart';
import '../../shortcuts/shortcut_store.dart' show syncShortcutGates;
import 'gate.dart';
import 'gate_guard.dart';
import 'gate_history.dart';
import 'gate_live.dart';
import 'gate_phone.dart';
import 'gate_press_client.dart';
import 'gate_store.dart';
import 'gate_tile_view.dart';

/// A Home's gate guard in the app, for the session (as its MQTT manager):
/// in-app scenes, and later the tiles, ask it before switching anything.
final homeGateGuardProvider = FutureProvider.family<HomeGateGuard, String>((
  ref,
  connectionId,
) async {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final prefs = ref.watch(sharedPreferencesProvider);
  final guard = await HomeGateGuard.open(
    prefs: prefs,
    connectionId: connectionId,
    mgr: mgr,
  );
  // Widgets, tiles and Device Controls draw a gate as a gate (C8), after
  // the holds whose gate is no longer OPEN have ended.
  var disposed = false;
  final drawn = guard.watch().listen(
    (v) => unawaited(() async {
      if (await releaseGateHolds(prefs, connectionId, v.gates) && !disposed) {
        ref.invalidate(gatesOpenUnconfirmedProvider(connectionId));
      }
      await syncShortcutGates(
        prefs,
        connectionId,
        v.gates,
        gatesOpenUnconfirmed(prefs, connectionId),
      );
    }()),
  );
  // The Engine's word for the headless engine, from a live report, for as
  // long as the Home is followed: its gate tiles may be off screen (C8).
  final engine = GateEngineWatch(mgr, now: ref.watch(gateNowProvider));
  final heard = engine.states.listen(
    (h) => unawaited(rememberGateEngine(prefs, connectionId, h)),
  );
  ref.onDispose(() {
    disposed = true;
    unawaited(drawn.cancel());
    unawaited(heard.cancel());
    engine.dispose();
    unawaited(guard.dispose());
  });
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

/// The phone's clock as the gate tiles read it (tests replace it).
final gateNowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// A Home's gate presses, shared by every surface for the session (one
/// press per gate at a time).
final gatePressClientProvider = FutureProvider.family<GatePressClient, String>((
  ref,
  connectionId,
) async {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final prefs = ref.watch(sharedPreferencesProvider);
  final client = GatePressClient(
    mgr: mgr,
    phoneId: gatePhoneId(prefs),
    phoneName: () => gatePhoneName(prefs),
  );
  ref.onDispose(client.dispose);
  return client;
});

/// Bumps on every change of gate [ieee]'s press, so its tile redraws.
final gatePressChangesProvider = StreamProvider.autoDispose
    .family<int, ({String connectionId, String ieee})>((ref, key) async* {
      final client = await ref.watch(
        gatePressClientProvider(key.connectionId).future,
      );
      final ieee = normalizeIeee(key.ieee);
      var n = 0;
      yield n;
      await for (final changed in client.changes) {
        if (changed == ieee) yield ++n;
      }
    });

/// A Home's gate history log (ziggate-history.md §2.1), retained on the
/// hub's broker and mirrored to away phones through the relay; an empty or
/// unreadable copy reads as no rows. Loading until the first copy comes.
final gateLogProvider = StreamProvider.autoDispose.family<GateLog, String>((
  ref,
  connectionId,
) async* {
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final stream = mgr.subscribe(GateTopics.log);
  ref.onDispose(() => mgr.unsubscribe(GateTopics.log));
  await for (final m in stream) {
    // Never a copy saved by an earlier session (one an older build kept):
    // only what the broker hands over now.
    if (m.connectionGeneration < 0) continue;
    yield GateLog.decode(m.payload) ?? const GateLog([]);
  }
});

/// A Home's phones map (§2.2): each phone's name and gate notices.
final gatePhonesProvider = StreamProvider.autoDispose
    .family<Map<String, GatePhone>, String>((ref, connectionId) async* {
      final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
      final stream = mgr.subscribe(GateTopics.phones);
      ref.onDispose(() => mgr.unsubscribe(GateTopics.phones));
      await for (final m in stream) {
        if (m.connectionGeneration < 0) continue;
        yield GatePhone.decodeMap(m.payload);
      }
    });

/// Whether this phone reaches a Home's broker at home now (not through the
/// relay): only then may it change its phones map entry (the hub answers
/// a sealed phones/set `not_home`).
final gateAtHomeProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final endpoint = ref
      .watch(connectionEndpointProvider(connectionId))
      .valueOrNull;
  return endpoint != null && endpoint != MqttEndpoint.relay;
});

/// What a Home's gate tiles have heard of its Engine (gate_live.dart).
final gateEngineHeardProvider = StreamProvider.autoDispose
    .family<GateEngineHeard, String>((ref, connectionId) async* {
      final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
      final watch = GateEngineWatch(mgr, now: ref.watch(gateNowProvider));
      ref.onDispose(watch.dispose);
      yield* watch.states;
    });

/// The gate tiles' Engine word for a Home (gateEngineFor).
final gateEngineProvider = Provider.autoDispose.family<GateEngine, String>((
  ref,
  connectionId,
) {
  final phase = ref.watch(engineViewProvider(connectionId)).valueOrNull?.phase;
  final heard =
      ref.watch(gateEngineHeardProvider(connectionId)).valueOrNull ??
      const GateEngineHeard();
  return gateEngineFor(phase, heard);
});

/// A gate's door sensor ([ieee], [property]) on its tile: found by its
/// ieee in the Home's device list (at home the live one, away the one this
/// phone kept), then followed under its Zigbee2MQTT name. A Shelly gate's
/// own input ([shellyGateInput], [ieee] its Shelly id) is read from the
/// Engine's `zigdash/gate/<id>/state` instead, with whether it is online.
final gateSensorProvider = StreamProvider.autoDispose
    .family<
      GateSensorState,
      ({String connectionId, String ieee, String property})
    >((ref, key) async* {
      // The property marks a Shelly gate (no Zigbee2MQTT property has a ':').
      if (key.property == shellyGateInput) {
        final mgr = await ref.watch(
          mqttManagerProvider(key.connectionId).future,
        );
        final watch = GateSensorWatch(
          mgr,
          GateTopics.state(normalizeIeee(key.ieee)),
          'input',
          now: ref.watch(gateNowProvider),
          shelly: true,
        );
        ref.onDispose(watch.dispose);
        yield* watch.states;
        return;
      }
      final base = ref.watch(homeBaseTopicProvider(key.connectionId));
      if (base == null) return;
      final devices = await ref.watch(
        bridgeDevicesStreamProvider((
          connectionId: key.connectionId,
          base: base,
        )).future,
      );
      final ieee = normalizeIeee(key.ieee);
      final name = devices
          .where(
            (d) =>
                d.ieeeAddress != null && normalizeIeee(d.ieeeAddress!) == ieee,
          )
          .firstOrNull
          ?.friendlyName;
      if (name == null) return;
      final mgr = await ref.watch(mqttManagerProvider(key.connectionId).future);
      final watch = GateSensorWatch(
        mgr,
        '$base/$name',
        key.property,
        now: ref.watch(gateNowProvider),
      );
      ref.onDispose(watch.dispose);
      yield* watch.states;
    });

/// Where [gate]'s door sensor is read ([gateSensorProvider]'s ieee and
/// property): a Shelly gate's own input, even before its closed value is
/// learnt (its state also says whether it is online); else its sensor's,
/// null with none.
({String ieee, String property})? gateSensorSource(Gate gate) {
  if (gate.kind == GateKind.shelly) {
    return (ieee: gate.ieee, property: shellyGateInput);
  }
  final sensor = gate.sensor;
  return sensor == null ? null : (ieee: sensor.ieee, property: sensor.property);
}

/// What a gate's tile draws from the hub, and how it presses: [press] is
/// null until the Home's press client is up; [outOfService] says why while
/// [last] is [GatePressResult.outOfService].
typedef GateTileLive = ({
  GateEngine engine,
  GateSensorState? sensor,
  GatePressResult last,
  GateOutOfService? outOfService,
  void Function({required bool hold})? press,
});

/// [GateTileLive] for [entry], watched from a build.
GateTileLive gateTileLive(WidgetRef ref, String connectionId, GateEntry entry) {
  final engine = ref.watch(gateEngineProvider(connectionId));
  final report = ref
      .watch(gateEngineHeardProvider(connectionId))
      .valueOrNull
      ?.report;
  final gate = entry.gate;
  final source = gate == null ? null : gateSensorSource(gate);
  final sensorState = source == null
      ? null
      : ref
            .watch(
              gateSensorProvider((
                connectionId: connectionId,
                ieee: source.ieee,
                property: source.property,
              )),
            )
            .valueOrNull;
  ref.watch(
    gatePressChangesProvider((connectionId: connectionId, ieee: entry.ieee)),
  );
  final client = ref.watch(gatePressClientProvider(connectionId)).valueOrNull;
  // "Engine stopped" and "Settings missing" stay until the Engine's report
  // or this gate copy changes.
  final keep = (report?.version, report?.stoppedSelf, report?.gates, entry.rev);
  final last = client?.shown(entry.ieee, keep: keep) ?? GatePressResult.none;
  return (
    engine: engine,
    sensor: sensorState,
    last: last,
    outOfService: last == GatePressResult.outOfService
        ? client?.record(entry.ieee)?.outOfService
        : null,
    press: client == null || gate == null
        ? null
        : ({required bool hold}) => unawaited(
            client.press(gate, hold: hold, how: GateHow.app, keep: keep),
          ),
  );
}

/// Whether a Home's gates out of reach say "At home only" on this phone
/// (gateAtHomeOnly); false until its remote login and address are read.
final gateAtHomeOnlyProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final login = ref.watch(remoteHomeProvider(connectionId));
  final home = ref
      .watch(connectionsStreamProvider)
      .valueOrNull
      ?.where((c) => c.id == connectionId)
      .firstOrNull;
  if (!login.hasValue || home == null) return false;
  final status = ref.watch(connectionStatusProvider(connectionId)).valueOrNull;
  return gateAtHomeOnly(
    reachesFromAway:
        login.value != null || (home.remoteHost?.isNotEmpty ?? false),
    connected: status == MqttStatus.connected,
    awayKnown: ref.watch(gateAwayKnownProvider(connectionId)),
  );
});

/// Whether this phone is certainly away from a Home's network: on mobile
/// data, with no Wi-Fi (the network watcher). On Wi-Fi (maybe the home's,
/// its hub off), with a VPN or not yet known: false, and out of reach says
/// "Can't reach the gate".
final gateAwayKnownProvider = Provider.autoDispose.family<bool, String>(
  (ref, connectionId) =>
      ref.watch(networkKindProvider).valueOrNull == NetworkKind.mobile,
);
