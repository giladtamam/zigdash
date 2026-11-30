import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../mqtt/net_switch.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';

/// What the reconnect cares about in a connectivity_plus reading: any VPN,
/// and several kinds that don't reduce to one, are unknown.
NetworkKind networkKindOf(List<ConnectivityResult> results) {
  final kinds = results.toSet()..remove(ConnectivityResult.none);
  if (kinds.contains(ConnectivityResult.vpn)) return NetworkKind.unknown;
  if (kinds.isEmpty) return NetworkKind.none;
  if (kinds.every(
    (k) => k == ConnectivityResult.wifi || k == ConnectivityResult.ethernet,
  )) {
    return NetworkKind.wifiOrEthernet;
  }
  if (kinds.length == 1 && kinds.single == ConnectivityResult.mobile) {
    return NetworkKind.mobile;
  }
  return NetworkKind.unknown;
}

/// The network the phone is on now; null when it can't be read in time (a
/// shortcut tap never waits on it). Not unknown: that would read as a
/// change at the next tap and reconnect a working relay connection.
Future<NetworkKind?> readNetworkKind({
  Future<List<ConnectivityResult>> Function()? check,
  Duration within = const Duration(milliseconds: 300),
}) async {
  final results = await _readResults(check, within);
  return results == null ? null : networkKindOf(results);
}

Future<List<ConnectivityResult>?> _readResults(
  Future<List<ConnectivityResult>> Function()? check,
  Duration within,
) async {
  try {
    return await (check ?? Connectivity().checkConnectivity)().timeout(within);
  } catch (_) {
    return null;
  }
}

/// Tells every connection when the phone changes network, so a dead socket
/// isn't found only by a socket error or 90 s of silence. The first reading
/// is the network as it is, not a change; a burst of events is taken
/// [debounce] after its last one. A burst that ends on the same kind (home
/// Wi-Fi to a car's hotspot) has the connections checked instead.
class NetworkWatcher {
  NetworkWatcher(
    this._registry, {
    Stream<List<ConnectivityResult>>? changes,
    Future<List<ConnectivityResult>> Function()? check,
    this.debounce = const Duration(milliseconds: 500),
    DateTime Function()? now,
    bool? oldNetSwitch,
  }) : _changes = changes,
       _check = check,
       _now = now ?? DateTime.now,
       _old = oldNetSwitch ?? netSwitchOld;

  final MqttManagerRegistry _registry;
  final Stream<List<ConnectivityResult>>? _changes;
  final Future<List<ConnectivityResult>> Function()? _check;
  final Duration debounce;
  final DateTime Function() _now;
  final bool _old;

  StreamSubscription<List<ConnectivityResult>>? _sub;
  NetworkKind? _kind;
  final _kinds = StreamController<NetworkKind>.broadcast();

  /// The network as last taken (first reading, a settled change, or a read
  /// on return to the app); null until then.
  NetworkKind? get kind => _kind;

  /// [kind] on every change.
  Stream<NetworkKind> get kinds => _kinds.stream;

  void _take(NetworkKind kind) {
    final changed = kind != _kind;
    _kind = kind;
    if (changed && !_kinds.isClosed) _kinds.add(kind);
  }

  Set<ConnectivityResult>? _last;
  NetworkKind? _pending;
  DateTime? _since;
  Timer? _settle;

  void start() {
    _sub ??= (_changes ?? Connectivity().onConnectivityChanged).listen(
      _onEvent,
      onError: (Object _) {}, // no plugin (tests, some platforms): no signal
    );
  }

  void _onEvent(List<ConnectivityResult> results) {
    final last = _last;
    final now = results.toSet();
    if (last != null && last.length == now.length && last.containsAll(now)) {
      return; // a repeat
    }
    _last = now;
    final kind = networkKindOf(results);
    netLog?.call(
      '[net] event ${results.map((r) => r.name).join('+')}'
      ' = ${kind.name}',
    );
    if (_kind == null) {
      _take(kind);
      if (!_old) _registry.noteNetwork(kind);
      return;
    }
    _since ??= _now();
    _pending = kind;
    _settle?.cancel();
    _settle = Timer(debounce, _settled);
  }

  void _settled() {
    final kind = _pending!;
    final since = _since!;
    _since = null;
    final changed = kind != _kind;
    _take(kind);
    netLog?.call('[net] settled ${kind.name}${changed ? '' : ' (same)'}');
    if (_old) return;
    if (changed) {
      _registry.networkChanged(kind, since: since);
    } else {
      _registry.checkConnections();
    }
  }

  /// The network now, read on a return to the app before reconnecting;
  /// null when it can't be read.
  Future<NetworkKind?> current() async {
    final results = await _readResults(_check, const Duration(seconds: 1));
    if (results == null) return null;
    // The reading counts as heard: the same one queued while away is a
    // repeat, not a change.
    _last = results.toSet();
    _take(networkKindOf(results));
    return _kind;
  }

  void dispose() {
    _settle?.cancel();
    unawaited(_kinds.close());
    _sub?.cancel();
    _sub = null;
  }
}

/// The network the phone is on, as the watcher last took it: null until it
/// is first heard.
final networkKindProvider = StreamProvider<NetworkKind?>((ref) {
  final watcher = ref.watch(networkWatcherProvider);
  final out = StreamController<NetworkKind?>();
  // Changes are followed before the current kind is read, so none falls in
  // between.
  final sub = watcher.kinds.listen(out.add);
  out.add(watcher.kind);
  ref.onDispose(() {
    sub.cancel();
    out.close();
  });
  return out.stream;
});

final networkWatcherProvider = Provider<NetworkWatcher>((ref) {
  final watcher = NetworkWatcher(ref.watch(mqttManagerRegistryProvider))
    ..start();
  ref.onDispose(watcher.dispose);
  return watcher;
});
