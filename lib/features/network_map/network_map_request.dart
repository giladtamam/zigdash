import 'dart:async';
import 'dart:convert';

import '../../engine/engine_installer.dart' show HubLink;
import '../discovery/models/z2m_device.dart' show bridgeOnlineOf;

/// Asking Zigbee2MQTT for its network map (docs/design/network-map.md).

/// How asking for the map ended.
sealed class NetworkMapAnswer {
  const NetworkMapAnswer();
}

/// `data.value` of the answer: `{nodes, links}`.
class NetworkMapData extends NetworkMapAnswer {
  const NetworkMapData(this.value);
  final Map<String, dynamic> value;
}

/// Zigbee2MQTT answered with an error, or with something unreadable.
class NetworkMapFailed extends NetworkMapAnswer {
  const NetworkMapFailed();
}

/// No answer in time, or the request could not be sent.
class NetworkMapNoAnswer extends NetworkMapAnswer {
  const NetworkMapNoAnswer();
}

/// `bridge/state` says Zigbee2MQTT is not running.
class NetworkMapOffline extends NetworkMapAnswer {
  const NetworkMapOffline();
}

/// The home is reached through Remote control, which carries no bridge
/// requests: nothing was sent.
class NetworkMapAway extends NetworkMapAnswer {
  const NetworkMapAway();
}

/// The connection the request went out on dropped.
class NetworkMapDropped extends NetworkMapAnswer {
  const NetworkMapDropped();
}

/// How long to wait for a scan that asks [asked] devices (null: not known
/// yet). The scan is serial; a device that does not answer costs up to
/// 36 s (1 s sleep, the adapter's 15 s timeout, 5 s sleep, 15 s again).
Duration networkMapWait(int? asked) {
  if (asked == null) return const Duration(minutes: 5);
  final seconds = asked * 40 + 60;
  return Duration(seconds: seconds.clamp(120, 900));
}

/// How long Zigbee2MQTT may read offline during a scan before the wait
/// ends. Offline is also its last will: when only its broker connection
/// drops it comes back within seconds and the scan inside it carries on.
const networkMapOfflineGrace = Duration(seconds: 30);

/// How long to wait, once the state topic's subscription is acknowledged,
/// for the retained `bridge/state` that follows it.
const networkMapStateSettle = Duration(milliseconds: 500);

/// Asks Zigbee2MQTT at [base] to scan the network and waits for the answer
/// with the same transaction. Not sent when `bridge/state` says offline;
/// ends when it says offline for [networkMapOfflineGrace] during the wait,
/// and within a second once [abandoned] says the connection the request
/// went out on is gone. [onSent] is called when the request is published.
Future<NetworkMapAnswer> requestNetworkMap(
  HubLink link,
  String base, {
  required Duration within,
  bool Function()? abandoned,
  void Function()? onSent,
}) async {
  bool gone() {
    try {
      return abandoned?.call() ?? false;
    } catch (_) {
      return true;
    }
  }

  if (gone()) return const NetworkMapDropped();
  final topic = '$base/bridge/response/networkmap';
  final tx = 'zigdash-map-${DateTime.now().microsecondsSinceEpoch}';
  final done = Completer<NetworkMapAnswer>();
  void end(NetworkMapAnswer a) {
    if (!done.isCompleted) done.complete(a);
  }

  final sub = link.listen(topic).listen((raw) {
    if (raw.isEmpty) return;
    final answer = decodeNetworkMapResponse(raw, tx);
    if (answer != null) end(answer);
  });
  final stateTopic = '$base/bridge/state';
  bool? online;
  Timer? grace;
  var sent = false;
  Completer<void>? fresh;
  final state = link.listen(stateTopic).listen((raw) {
    final now = bridgeOnlineOf(raw);
    if (now == null) return;
    online = now;
    final f = fresh;
    if (f != null && !f.isCompleted) f.complete();
    grace?.cancel();
    grace = !now && sent
        ? Timer(networkMapOfflineGrace, () => end(const NetworkMapOffline()))
        : null;
  });
  final watch = abandoned == null
      ? null
      : Timer.periodic(const Duration(seconds: 1), (_) {
          if (gone()) end(const NetworkMapDropped());
        });
  try {
    // Only once the subscription is acknowledged, so the answer can't be
    // missed; not sent at all otherwise.
    final ready = link.connected && await link.ready(topic) && link.connected;
    if (!ready) return const NetworkMapNoAnswer();
    // The retained state follows this subscription's acknowledgement, and
    // a value the app kept from before may be old: give the broker's own a
    // moment and go by the newest.
    await link.ready(stateTopic);
    final settle = fresh = Completer<void>();
    await settle.future.timeout(networkMapStateSettle, onTimeout: () {});
    if (online == false) return const NetworkMapOffline();
    if (done.isCompleted) return await done.future;
    if (gone()) return const NetworkMapDropped();
    sent = true;
    onSent?.call();
    link.publish(
      '$base/bridge/request/networkmap',
      jsonEncode({'type': 'raw', 'routes': false, 'transaction': tx}),
    );
    return await done.future.timeout(
      within,
      onTimeout: () => const NetworkMapNoAnswer(),
    );
  } finally {
    watch?.cancel();
    grace?.cancel();
    unawaited(sub.cancel());
    unawaited(state.cancel());
  }
}

/// The answer in a `bridge/response/networkmap` payload, or null when it is
/// not ours: another transaction, none at all, or another map type (the
/// Zigbee2MQTT page asks on the same topic).
NetworkMapAnswer? decodeNetworkMapResponse(String raw, String tx) {
  final Object? j;
  try {
    j = jsonDecode(raw);
  } catch (_) {
    return null;
  }
  if (j is! Map || j['transaction'] != tx) return null;
  if (j['status'] != 'ok') return const NetworkMapFailed();
  final data = j['data'];
  if (data is! Map || data['type'] != 'raw') return const NetworkMapFailed();
  final value = data['value'];
  if (value is! Map || value['nodes'] is! List) return const NetworkMapFailed();
  return NetworkMapData(Map<String, dynamic>.from(value));
}
