import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/analytics/analytics.dart';
import '../../data/database/tables/connections.dart';
import '../../data/repositories/connection_repo.dart';
import '../../engine/engine_providers.dart' show MqttHubLink;
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_status.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../devices/devices_providers.dart' show homeBaseTopicProvider;
import '../discovery/models/z2m_device.dart';
import '../discovery/providers/discovery_provider.dart'
    show bridgeDevicesStreamProvider;
import '../onboarding/demo_service.dart' show isDemoConnection;
import 'network_map_model.dart';
import 'network_map_request.dart';

/// Whether a home on [transport] gets the network map: every home with a
/// broker to ask. A home read from Zigbee2MQTT's own page has none.
bool networkMapOffered(ConnectionTransport? transport) =>
    transportOf(transport) != ConnectionTransport.z2mPage;

/// The last map of each home, kept on the phone as
/// `<root>/<home id>.json`.
class NetworkMapStore {
  NetworkMapStore(this.root);
  final Directory root;

  File _file(String homeId) => File('${root.path}/$homeId.json');

  /// Null when there is none, or it can't be read.
  Future<NetMap?> read(String homeId) async {
    try {
      final file = _file(homeId);
      if (!await file.exists()) return null;
      return NetMap.fromJson(jsonDecode(await file.readAsString()));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String homeId, NetMap map) async {
    await root.create(recursive: true);
    await _file(homeId).writeAsString(jsonEncode(map.toJson()), flush: true);
  }

  Future<void> deleteHome(String homeId) async {
    final file = _file(homeId);
    if (await file.exists()) await file.delete();
  }
}

final networkMapStoreProvider = FutureProvider<NetworkMapStore>((ref) async {
  final support = await getApplicationSupportDirectory();
  return NetworkMapStore(Directory('${support.path}/network-map'));
});

/// What a home's connection allows right now.
typedef NetworkMapHome = ({bool demo, bool away});

/// Whether the home is the demo, and whether it is reached through Remote
/// control (which carries no bridge requests).
final networkMapHomeProvider = Provider<Future<NetworkMapHome> Function(String)>(
  (ref) => (connectionId) async {
    final home = await ref.read(connectionRepoProvider).getById(connectionId);
    if (isDemoConnection(home?.host)) return (demo: true, away: false);
    final mgr = await ref.read(mqttManagerProvider(connectionId).future);
    return (demo: false, away: mgr.activeEndpoint == MqttEndpoint.relay);
  },
);

/// Asks the home's Zigbee2MQTT for its map over the live connection.
typedef NetworkMapAsk =
    Future<NetworkMapAnswer> Function(
      String connectionId, {
      int? asked,
      void Function()? onSent,
    });

final networkMapAskProvider = Provider<NetworkMapAsk>(
  (ref) => (connectionId, {asked, onSent}) async {
    final mgr = await ref.read(mqttManagerProvider(connectionId).future);
    if (mgr.status != MqttStatus.connected || !mgr.isConnected) {
      return const NetworkMapNoAnswer();
    }
    if (mgr.activeEndpoint == MqttEndpoint.relay) return const NetworkMapAway();
    final base =
        ref.read(homeBaseTopicProvider(connectionId)) ?? 'zigbee2mqtt';
    final gen = mgr.connectionGeneration;
    return requestNetworkMap(
      MqttHubLink(mgr),
      base,
      within: networkMapWait(asked),
      abandoned: () => !mgr.isConnected || mgr.connectionGeneration != gen,
      onSent: onSent,
    );
  },
);

/// The home's device list; null before it arrived. Listened to for the
/// length of a scan, so the list is there when the scan ends even if no
/// screen shows it any more.
final networkMapDevicesProvider = Provider.autoDispose
    .family<List<Z2mDevice>?, String>((ref, connectionId) {
      final base = ref.watch(homeBaseTopicProvider(connectionId));
      if (base == null) return null;
      return ref
          .watch(
            bridgeDevicesStreamProvider((
              connectionId: connectionId,
              base: base,
            )),
          )
          .valueOrNull;
    });

enum NetworkMapProblem { failed, noAnswer, offline, dropped }

class NetworkMapState {
  const NetworkMapState({
    this.loaded = false,
    this.map,
    this.scanning = false,
    this.problem,
    this.away = false,
    this.demo = false,
  });

  /// The kept map was looked for; until then nothing is known.
  final bool loaded;
  final NetMap? map;
  final bool scanning;

  /// How the last scan failed; null after a good one.
  final NetworkMapProblem? problem;

  /// Reached through Remote control: nothing can be asked.
  final bool away;
  final bool demo;

  NetworkMapState copyWith({
    bool? loaded,
    NetMap? map,
    bool? scanning,
    NetworkMapProblem? Function()? problem,
    bool? away,
    bool? demo,
  }) => NetworkMapState(
    loaded: loaded ?? this.loaded,
    map: map ?? this.map,
    scanning: scanning ?? this.scanning,
    problem: problem == null ? this.problem : problem(),
    away: away ?? this.away,
    demo: demo ?? this.demo,
  );
}

/// One home's map and its one scan. Not disposed with the screen: leaving
/// and reopening joins the scan that is running.
class NetworkMapNotifier extends FamilyNotifier<NetworkMapState, String> {
  Future<void>? _loading;

  /// Moves when the provider is reset (its home was deleted): what a scan
  /// from before brings back is dropped, not kept.
  var _generation = 0;

  @override
  NetworkMapState build(String arg) {
    _loading = null;
    _generation++;
    return const NetworkMapState();
  }

  Future<void> _load() async {
    final generation = _generation;
    NetMap? kept;
    try {
      kept = await (await ref.read(networkMapStoreProvider.future)).read(arg);
    } catch (_) {}
    if (generation != _generation) return;
    state = state.copyWith(loaded: true, map: state.map ?? kept);
  }

  /// The screen was opened: shows the kept map, and scans when there is
  /// none. Never scans on its own otherwise.
  Future<void> open() async {
    final generation = _generation;
    await (_loading ??= _load());
    final NetworkMapHome home;
    try {
      home = await ref.read(networkMapHomeProvider)(arg);
    } catch (_) {
      if (generation == _generation && state.map == null) {
        state = state.copyWith(problem: () => NetworkMapProblem.failed);
      }
      return;
    }
    if (generation != _generation) return;
    final analytics = ref.read(analyticsProvider);
    if (home.demo) {
      state = state.copyWith(
        demo: true,
        map: demoNetworkMap(
          ref.read(networkMapDevicesProvider(arg)) ?? const [],
          DateTime.now(),
        ),
      );
      analytics.track(
        const NetworkMapEvent(NetworkMapStep.opened, cached: false, demo: true),
      );
      return;
    }
    state = state.copyWith(away: home.away);
    analytics.track(
      NetworkMapEvent(
        NetworkMapStep.opened,
        cached: state.map != null,
        demo: false,
      ),
    );
    if (state.map == null && !state.scanning && !home.away) {
      await scan();
    }
  }

  /// Asks for a new map. Does nothing while one is being read, in the demo
  /// home, or before [open] looked for the kept one.
  Future<void> scan() async {
    if (state.scanning || state.demo || !state.loaded) return;
    final first = state.map == null;
    state = state.copyWith(scanning: true, problem: () => null);
    final generation = _generation;
    final analytics = ref.read(analyticsProvider);
    // Held for the whole scan: the names and the count of devices asked.
    final list = ref.listen(networkMapDevicesProvider(arg), (_, __) {});
    try {
      await _scan(generation, first, analytics, list.read);
    } finally {
      list.close();
    }
  }

  Future<void> _scan(
    int generation,
    bool first,
    Analytics analytics,
    List<Z2mDevice>? Function() listed,
  ) async {
    final devices = listed();
    final started = DateTime.now();
    var sent = false;
    NetworkMapAnswer answer;
    try {
      answer = await ref.read(networkMapAskProvider)(
        arg,
        asked: devices == null ? null : networkMapAsked(devices),
        onSent: () {
          sent = true;
          analytics.track(
            NetworkMapEvent(NetworkMapStep.scanStarted, first: first),
          );
        },
      );
    } catch (_) {
      answer = const NetworkMapFailed();
    }
    // The home was deleted meanwhile: nothing of it is kept or shown.
    if (generation != _generation) return;
    NetMap? map;
    if (answer is NetworkMapData) {
      map = parseNetworkMap(
        answer.value,
        // The list as it is now: it may have arrived during the scan.
        devices: listed() ?? const [],
        takenAt: DateTime.now(),
      );
    }
    if (map != null) {
      try {
        await (await ref.read(networkMapStoreProvider.future)).save(arg, map);
      } catch (_) {}
      if (generation != _generation) {
        // Deleted while the file was written: take it away again.
        try {
          await (await ref.read(networkMapStoreProvider.future)).deleteHome(arg);
        } catch (_) {}
        return;
      }
      analytics.track(
        NetworkMapEvent(
          NetworkMapStep.scanDone,
          nodes: networkMapNodesBucket(map.nodes.length),
          took: networkMapTookBucket(DateTime.now().difference(started)),
          routersFailed: networkMapFailedBucket(
            map.nodes.where((n) => n.failed).length,
          ),
          unconnected: networkMapUnconnectedBucket(map.unconnected.length),
        ),
      );
      state = state.copyWith(
        map: map,
        scanning: false,
        away: false,
        problem: () => null,
      );
      return;
    }
    if (answer is NetworkMapAway) {
      state = state.copyWith(scanning: false, away: true);
      return;
    }
    final problem = switch (answer) {
      NetworkMapNoAnswer() => NetworkMapProblem.noAnswer,
      NetworkMapOffline() => NetworkMapProblem.offline,
      NetworkMapDropped() => NetworkMapProblem.dropped,
      _ => NetworkMapProblem.failed,
    };
    // A request that never went out (not connected) is not a failed scan;
    // offline is told apart either way.
    if (sent || problem == NetworkMapProblem.offline) {
      analytics.track(
        NetworkMapEvent(
          NetworkMapStep.scanFailed,
          why: switch (problem) {
            NetworkMapProblem.failed => 'error',
            NetworkMapProblem.noAnswer => 'no_answer',
            NetworkMapProblem.offline => 'offline',
            NetworkMapProblem.dropped => 'dropped',
          },
        ),
      );
    }
    state = state.copyWith(scanning: false, problem: () => problem);
  }
}

final networkMapProvider =
    NotifierProvider.family<NetworkMapNotifier, NetworkMapState, String>(
      NetworkMapNotifier.new,
    );

String networkMapNodesBucket(int n) => switch (n) {
  <= 10 => '1_10',
  <= 30 => '11_30',
  <= 80 => '31_80',
  _ => '80_plus',
};

String networkMapTookBucket(Duration d) => switch (d.inSeconds) {
  < 10 => 'under_10s',
  < 60 => '10_60s',
  < 300 => '1_5min',
  _ => 'over_5min',
};

String networkMapFailedBucket(int n) => switch (n) {
  0 => '0',
  <= 2 => '1_2',
  _ => '3_plus',
};

String networkMapUnconnectedBucket(int n) => switch (n) {
  0 => '0',
  <= 3 => '1_3',
  _ => '4_plus',
};

/// The demo home's sample map, made from its device list: its routers on
/// the hub, its battery devices dealt round them, one weak link.
NetMap demoNetworkMap(List<Z2mDevice> devices, DateTime now) {
  const hub = '0x00000000000000ff';
  final listed = [
    for (final d in devices)
      if (d.ieeeAddress != null && !d.disabled && d.type != 'GreenPower') d,
  ]..sort((a, b) => a.ieeeAddress!.compareTo(b.ieeeAddress!));
  final routers = listed.where((d) => d.type != 'EndDevice').toList();
  final leaves = listed.where((d) => d.type == 'EndDevice').toList();
  return NetMap(
    takenAt: now,
    nodes: [
      const NetNode(ieee: hub, name: '', kind: NetNodeKind.hub),
      for (final (i, d) in routers.indexed)
        NetNode(
          ieee: d.ieeeAddress!,
          name: d.displayName,
          kind: NetNodeKind.router,
          parent: hub,
          lqi: 180 - (i * 23) % 90,
          what: d.description ?? d.model,
        ),
      for (final (i, d) in leaves.indexed)
        NetNode(
          ieee: d.ieeeAddress!,
          name: d.displayName,
          kind: NetNodeKind.endDevice,
          parent: routers.isEmpty
              ? hub
              : routers[i % routers.length].ieeeAddress,
          lqi: i == leaves.length - 1 ? 22 : 150 - (i * 31) % 100,
          what: d.description ?? d.model,
        ),
    ],
  );
}
