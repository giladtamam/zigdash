import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/last_known/last_known_store.dart';
import '../../mqtt/net_switch.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/plan_keeper.dart';
import 'network_watcher.dart';

/// Forces every live [MqttManager] to reconnect when the app returns to the
/// foreground. Android suspends sockets and timers while backgrounded, so a
/// resumed app often holds a dead connection whose next scheduled retry may be
/// up to the backoff ceiling away. Nudging on `resumed` makes the app self-heal
/// instead of the user having to close and reopen it. Also starts the
/// [NetworkWatcher], which passes on network changes while the app runs.
class AppLifecycleReconnector extends ConsumerStatefulWidget {
  const AppLifecycleReconnector({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLifecycleReconnector> createState() =>
      _AppLifecycleReconnectorState();
}

class _AppLifecycleReconnectorState
    extends ConsumerState<AppLifecycleReconnector>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(networkWatcherProvider);
    // Play build: keeps a plus Home bound to this phone's subscription, at
    // the start and at every resume (pro-subscription.md). Nothing else.
    ref.read(planKeeperRunnerProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_resumed());
    } else if (state == AppLifecycleState.paused) {
      // Save pending last-known values before Android may end the process.
      ref.read(lastKnownStoreProvider).flush().ignore();
    }
  }

  /// The network may have changed while away: read it first, so each
  /// connection plans its attempt for the network it is on.
  Future<void> _resumed() async {
    final registry = ref.read(mqttManagerRegistryProvider);
    if (netSwitchOld) return registry.reconnectAll();
    final kind = await ref.read(networkWatcherProvider).current();
    netLog?.call('[net] resumed on ${kind?.name ?? 'an unread network'}');
    if (!mounted) return;
    registry.reconnectAll(kind);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
