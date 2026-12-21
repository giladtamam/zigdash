import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rxdart/rxdart.dart';

import '../endpoint.dart';
import '../page_door.dart';
import 'mqtt_manager_provider.dart';

/// Where the Engine of a Home reached through Zigbee2MQTT's page can be
/// asked from right now (docs/design/plus-all-z2m.md §2b).
enum PageDoorReach {
  /// The door is open: the Engine's topics and History's days are served.
  open,

  /// Connected, and the door has not answered yet (5 s at most).
  waiting,

  /// Connected, and no door: no Engine that knows it.
  closed,

  /// Not connected just now: the door is not judged (§2b), so what a
  /// screen showed stays.
  offline,

  /// Through the relay, away from home, where a page home has no door.
  away,
}

/// [PageDoorReach] for a page home; null for every other Home.
final pageDoorReachProvider = StreamProvider.autoDispose
    .family<PageDoorReach?, String>((ref, connectionId) async* {
      final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
      if (!mgr.config.viaZ2mPage) {
        yield null;
        return;
      }
      PageDoorReach now() {
        if (mgr.activeEndpoint == MqttEndpoint.relay) return PageDoorReach.away;
        if (!mgr.isConnected || mgr.pageDoor == null) return PageDoorReach.offline;
        return switch (mgr.doorState) {
          PageDoorState.open => PageDoorReach.open,
          PageDoorState.waiting => PageDoorReach.waiting,
          PageDoorState.noDoor => PageDoorReach.closed,
        };
      }

      yield now();
      yield* Rx.merge<Object?>([
        mgr.doorState$,
        mgr.endpoint$,
        mgr.status$,
      ]).map((_) => now()).distinct();
    });
