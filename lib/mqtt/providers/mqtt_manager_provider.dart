import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/tables/connections.dart';

import '../../core/storage/secure_storage.dart';
import '../../data/last_known/last_known_store.dart';
import '../../features/onboarding/demo_home.dart' show DemoHub, demoValues;
import '../../features/onboarding/demo_service.dart' show isDemoConnection;
import '../../data/repositories/connection_repo.dart';
import '../../features/support/support_log.dart';
import '../broker_config.dart';
import '../endpoint.dart';
import '../client_factory.dart' show probeHome;
import '../mqtt_manager.dart';
import '../mqtt_status.dart';
import '../net_switch.dart';
import '../../engine/engine_status.dart' show HubInfo;
import '../../features/scenes/scenes_providers.dart' show homeBaseTopicFrom;
import '../../remote/remote_home.dart';
import '../../remote/z2m_seen.dart';

/// Tracks every live [MqttManager] so app-lifecycle code can act on all of them
/// at once — to force an immediate reconnect when the app returns to the
/// foreground (a backgrounded socket is usually dead), and to pass on network
/// changes (NetworkWatcher). Managers register on creation and unregister on
/// dispose, so this only ever holds active ones.
class MqttManagerRegistry {
  final Set<MqttManager> _managers = {};

  /// The network as last heard, for managers created later.
  NetworkKind? network;

  void register(MqttManager manager) {
    _managers.add(manager);
    final kind = network;
    if (kind != null) manager.noteNetwork(kind);
  }

  void unregister(MqttManager manager) => _managers.remove(manager);

  /// Whether [connectionId]'s devices answer without a connection (the demo
  /// home), for a tile to ask: watching the manager itself would start it.
  bool hasPretendHub(String connectionId) => _managers.any(
    (m) => m.hasPretendHub && m.config.id == connectionId,
  );

  /// [network] is the network read on the return to the app.
  void reconnectAll([NetworkKind? network]) {
    if (network != null) this.network = network;
    for (final manager in _managers) {
      manager.reconnectNow(network: network);
    }
  }

  /// The network as it is when the watcher starts: not a change.
  void noteNetwork(NetworkKind kind) {
    network = kind;
    for (final manager in _managers) {
      manager.noteNetwork(kind);
    }
  }

  void networkChanged(NetworkKind kind, {DateTime? since}) {
    network = kind;
    for (final manager in _managers) {
      manager.networkChanged(kind, since: since);
    }
  }

  void checkConnections() {
    for (final manager in _managers) {
      manager.checkConnection();
    }
  }
}

final mqttManagerRegistryProvider = Provider<MqttManagerRegistry>(
  (ref) => MqttManagerRegistry(),
);

/// One manager per Connection ID. Lives for the session — `autoDispose` here
/// caused Riverpod to recreate the manager on every status stream restart, so
/// no connection attempt ever survived long enough to receive CONNACK. The
/// manager is disposed explicitly when its Connection row is deleted.
final mqttManagerProvider = FutureProvider.family<MqttManager, String>((
  ref,
  connectionId,
) async {
  var outdated = false;
  ref.onDispose(() => outdated = true);
  final repo = ref.watch(connectionRepoProvider);
  final conn = await repo.getById(connectionId);
  if (conn == null) {
    throw StateError('Connection $connectionId not found');
  }
  final password =
      await ref.watch(secureStorageProvider).readPassword(connectionId) ?? '';
  final relay = await ref.watch(remoteHomeStoreProvider).read(connectionId);
  // The home was changed while this build read it. Riverpod drops this
  // build's result for the newer one's, but not its manager: that would stay
  // connected, and registered, beside the new one.
  if (outdated) {
    throw StateError('Connection $connectionId changed while it was read');
  }
  final manager = MqttManager(
    config: BrokerConfig(
      id: conn.id,
      host: conn.host,
      port: conn.port,
      protocol: conn.protocol,
      username: conn.username,
      keepAliveSeconds: conn.keepAliveSeconds,
      remoteHost: conn.remoteHost,
      transport: transportOf(conn.transport),
      relay: relay,
    ),
    password: password,
    homeProbe: relay == null ? null : probeHome,
    // The demo never connects: its devices answer in memory.
    pretendHub: isDemoConnection(conn.host) ? DemoHub().answer : null,
  );

  final registry = ref.watch(mqttManagerRegistryProvider);
  registry.register(manager);

  ref.onDispose(() {
    registry.unregister(manager);
    manager.dispose();
  });

  // Last-known values first, so tiles are never empty when the broker is
  // unreachable; then keep saving what arrives. A store failure never
  // blocks connecting.
  // The demo never connects: its tiles show canned values as current.
  if (isDemoConnection(conn.host)) {
    manager.seedLastKnown(demoValues(DateTime.now()), asLive: true);
  }
  final store = ref.read(lastKnownStoreProvider);
  try {
    manager.seedLastKnown(
      await store.load(connectionId).timeout(const Duration(seconds: 2)),
    );
  } catch (_) {}
  // Changed or deleted while its values loaded: this manager is already
  // disposed, so nothing more is attached to it.
  if (outdated) {
    throw StateError('Connection $connectionId changed while it was read');
  }
  final saving = manager.messages.listen((m) => store.record(connectionId, m));
  ref.onDispose(saving.cancel);

  // Support details keeps the last failure kind until a connection works.
  if (!isDemoConnection(conn.host)) {
    final support = ref.read(supportLogProvider);
    final watching = manager.status$.listen((s) {
      if (s == MqttStatus.connected) {
        support.clear();
      } else if (s == MqttStatus.error && manager.lastFailure != null) {
        support.recordFailure(manager.lastFailure!);
      }
    });
    ref.onDispose(watching.cancel);
  }

  // Fire-and-forget connect — UI watches status$ to observe progress. The
  // demo has no broker: it stays offline, quietly, without a status line.
  if (!isDemoConnection(conn.host)) manager.connect();

  // A Home Assistant home from before the flag (plus-all-z2m.md §3). Read,
  // never watched: a watch would rebuild this manager, and reconnect, the
  // moment the flag is set.
  if (manager.config.viaHomeAssistant &&
      !ref.read(haZ2mSeenProvider.notifier).has(connectionId)) {
    ref.onDispose(
      watchForZ2m(
        manager,
        // Older homes keep a custom base topic on their first dashboard.
        base: () => homeBaseTopicFrom(ref.read, connectionId),
        onSeen: () =>
            unawaited(ref.read(haZ2mSeenProvider.notifier).add(connectionId)),
      ),
    );
  }

  return manager;
});

/// Where Zigbee2MQTT's own base topic is not known.
const _defaultBase = 'zigbee2mqtt';

/// Tells [onSeen], once, at the first `bridge/info` on [manager] that is
/// Zigbee2MQTT's: asked once, on the first connection that is not the
/// relay's, under [base] (the default when it gives none). A cleared
/// (empty) payload, one with no version, or a value saved from an earlier
/// session doesn't count. Returns what stops it: called on the hit and
/// when the manager goes.
void Function() watchForZ2m(
  MqttManager manager, {
  required Future<String?> Function() base,
  required void Function() onSeen,
}) {
  StreamSubscription<MqttStatus>? status;
  StreamSubscription<MqttRxMessage>? info;
  var asked = false;
  var over = false;
  // The topic this holds on the manager, given back once.
  String? held;
  void stop() {
    over = true;
    status?.cancel();
    info?.cancel();
    final topic = held;
    held = null;
    if (topic != null) manager.unsubscribe(topic);
  }

  status = manager.status$.listen((s) async {
    if (over || asked || s != MqttStatus.connected) return;
    if (manager.activeEndpoint == MqttEndpoint.relay) return;
    asked = true;
    final topic = '${await base() ?? _defaultBase}/bridge/info';
    if (over) return;
    held = topic;
    info = manager.subscribe(topic).listen((m) {
      if (over || m.connectionGeneration < 0 || m.payload.isEmpty) return;
      if (manager.activeEndpoint == MqttEndpoint.relay) return;
      final hub = HubInfo.decode(m.payload);
      if (hub == null || hub.version.isEmpty) return;
      stop();
      onSeen();
    });
  });
  return stop;
}

/// Live status stream for a given connection. While the manager future is
/// resolving, yields `connecting`.
final connectionStatusProvider = StreamProvider.family<MqttStatus, String>((
  ref,
  connectionId,
) async* {
  final managerAsync = ref.watch(mqttManagerProvider(connectionId));
  yield* managerAsync.when(
    loading: () => Stream.value(MqttStatus.connecting),
    error: (_, __) => Stream.value(MqttStatus.error),
    data: (mgr) => mgr.status$,
  );
});

/// Live active-endpoint stream for a connection (null until connected).
final connectionEndpointProvider = StreamProvider.family<MqttEndpoint?, String>(
  (ref, connectionId) async* {
    final managerAsync = ref.watch(mqttManagerProvider(connectionId));
    yield* managerAsync.when(
      loading: () => Stream.value(null),
      error: (_, __) => Stream.value(null),
      data: (mgr) => mgr.endpoint$,
    );
  },
);
