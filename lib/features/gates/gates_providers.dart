import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/connection_repo.dart';
import '../../core/lifecycle/network_watcher.dart' show networkKindProvider;
import '../../engine/engine_providers.dart';
import '../../mqtt/net_switch.dart' show NetworkKind;
import '../../mqtt/mqtt_status.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_setup.dart';
import '../devices/devices_providers.dart' show homeBaseTopicProvider;
import '../discovery/providers/discovery_provider.dart';
import '../settings/providers/settings_controller.dart';
import '../../shortcuts/shortcut_service.dart' show shortcutServiceProvider;
import '../../shortcuts/shortcut_store.dart' show syncShortcutGates;
import 'gate.dart';
import 'gate_guard.dart';
import 'gate_live.dart';
import 'gate_press_client.dart';
import 'gate_store.dart';
import 'gate_tile_view.dart';
import 'ziggate_setting.dart' show zigGateViewProvider;
import 'ziggate_view.dart' show GatePinKnown, GatePinUnknown;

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
  // Widgets, tiles and Device Controls draw a gate as a gate (C8); the
  // ZigGate view's phone offers only its gates there.
  final drawn = guard.watch().listen((v) {
    final view = ref.read(zigGateViewProvider);
    // A suspect list writes nothing (and re-reads nothing): no resync.
    final service =
        view.connectionId == connectionId && !view.waiting && !v.gates.suspect
        ? ref.read(shortcutServiceProvider)
        : null;
    unawaited(
      syncShortcutGates(
        prefs,
        connectionId,
        v.gates,
        gatesOpenUnconfirmed(prefs, connectionId),
      )
          .then((_) => service?.resyncControls(reloaded: true))
          .catchError((Object _) {}),
    );
  });
  // The Engine's word for the headless engine, from a live report, for as
  // long as the Home is followed: its gate tiles may be off screen (C8).
  final engine = GateEngineWatch(mgr, now: ref.watch(gateNowProvider));
  final heard = engine.states.listen(
    (h) => unawaited(rememberGateEngine(prefs, connectionId, h)),
  );
  ref.onDispose(() {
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

/// This phone's cached gates of a Home, again after each write of them,
/// and re-read on coming back to the app: the headless shortcut engine
/// writes them from its own isolate, which this one never hears.
final homeGatesCachedProvider = StreamProvider.autoDispose
    .family<HomeGates, String>((ref, connectionId) {
      final prefs = ref.watch(sharedPreferencesProvider);
      HomeGates read() =>
          HomeGates.decode(prefs.getString(homeGatesKey(connectionId)));
      final out = StreamController<HomeGates>();
      out.add(read());
      final writes = homeGatesCacheWrites
          .where((id) => id == connectionId)
          .listen((_) => out.add(read()));
      AppLifecycleListener? life;
      try {
        life = AppLifecycleListener(
          onResume: () async {
            await reloadShared(prefs);
            if (!out.isClosed) out.add(read());
          },
        );
      } catch (_) {
        // No Flutter binding (plain unit tests): no resume to listen to.
      }
      ref.onDispose(() {
        unawaited(writes.cancel());
        life?.dispose();
        unawaited(out.close());
      });
      return out.stream;
    });

/// A Home's gates for a screen that only shows something when it has one
/// (Settings, Share this home), without connecting a Home for it: this
/// phone's cache, followed as it is written; once it has a gate, or this
/// session already follows the Home (its dashboard opened it), the live
/// list.
HomeGates homeGatesIfAny(WidgetRef ref, String connectionId) {
  final cached =
      ref.watch(homeGatesCachedProvider(connectionId)).valueOrNull ??
      HomeGates.decode(
        ref
            .watch(sharedPreferencesProvider)
            .getString(homeGatesKey(connectionId)),
      );
  if (cached.gates.isEmpty && !ref.exists(homeGatesProvider(connectionId))) {
    return cached;
  }
  return homeGatesNow(ref, connectionId).gates;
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
  final client = GatePressClient(
    mgr: mgr,
    phoneId: gatePhoneId(ref.watch(sharedPreferencesProvider)),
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
/// phone kept), then followed under its Zigbee2MQTT name.
final gateSensorProvider = StreamProvider.autoDispose
    .family<
      GateSensorState,
      ({String connectionId, String ieee, String property})
    >((ref, key) async* {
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

/// What a gate's tile (or its ZigGate view button) draws from the hub, and
/// how it presses: [press] is null until the Home's press client is up.
typedef GateTileLive = ({
  GateEngine engine,
  GateSensorState? sensor,
  GatePressResult last,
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
  final sensor = gate?.sensor;
  final sensorState = sensor == null
      ? null
      : ref
            .watch(
              gateSensorProvider((
                connectionId: connectionId,
                ieee: sensor.ieee,
                property: sensor.property,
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
  return (
    engine: engine,
    sensor: sensorState,
    last: client?.shown(entry.ieee, keep: keep) ?? GatePressResult.none,
    press: client == null || gate == null
        ? null
        : ({required bool hold}) =>
              unawaited(client.press(gate, hold: hold, keep: keep)),
  );
}

/// What this phone knows of a Home's gate PIN (`zigdash/gate/pinhash`,
/// retained): the copy kept from an earlier session (the last-known
/// store) until the hub's own arrives, then every change.
final gatePinKnownProvider = StreamProvider.autoDispose
    .family<GatePinKnown, String>((ref, connectionId) async* {
      final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
      ref.onDispose(() => mgr.unsubscribe(GateTopics.pinHash));
      yield* mgr.subscribe(GateTopics.pinHash).map((m) {
        if (m.payload.isEmpty) return const GatePinUnknown();
        try {
          return GatePinKnown.fromJson(jsonDecode(m.payload));
        } catch (_) {
          return const GatePinUnknown();
        }
      });
    });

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
/// "Can't reach home".
final gateAwayKnownProvider = Provider.autoDispose.family<bool, String>(
  (ref, connectionId) =>
      ref.watch(networkKindProvider).valueOrNull == NetworkKind.mobile,
);
