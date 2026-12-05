/// People's broker-login guide (docs/design/people-broker-login.md §1): what
/// the two screens in [PeopleOnScreen] run behind their buttons, apart from
/// the broker probes in people_hub.dart.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/connection_repo.dart';
import '../../engine/engine_installer.dart';
import '../../mqtt/mqtt_manager.dart';
import '../connections/discovery/hub_probe.dart';
import '../connections/discovery/hub_prober.dart';

/// What finds a hub's kind by its web pages (tests replace it: no LAN calls).
final peopleHubProberProvider = Provider<HubProber>((ref) => createHubProber());

/// The kind of hub a Home's broker runs on, from its web pages; null when
/// unknown. Asked once per screen, in the background: the SMLIGHT lines
/// show when it says so, and never wait for it.
final peopleHubKindProvider = FutureProvider.autoDispose.family<HubKind?, String>((ref, connectionId) async {
  final conn = await ref.read(connectionRepoProvider).getById(connectionId);
  if (conn == null) return null;
  return identifyHost(ref.read(peopleHubProberProvider), conn.host);
});

/// How long the guide waits for each thing (tests shorten them).
class PeopleBrokerWaits {
  const PeopleBrokerWaits({
    this.local = const Duration(seconds: 10),
    this.again = const Duration(seconds: 15),
    this.bridge = const Duration(seconds: 10),
    this.restart = const Duration(seconds: 120),
  });

  /// The new login's local connection after Save.
  final Duration local;

  /// The local connection after the owner turned anonymous off (Mosquitto
  /// restarts).
  final Duration again;

  /// Zigbee2MQTT's retained `bridge/state` and `bridge/info`.
  final Duration bridge;

  /// Zigbee2MQTT's restart with the login.
  final Duration restart;
}

final peopleBrokerWaitsProvider = Provider<PeopleBrokerWaits>((ref) => const PeopleBrokerWaits());

/// Zigbee2MQTT as the broker hands it: online, and its `bridge/info` (null
/// when none arrived).
typedef Z2mBridge = ({bool online, Map<Object?, Object?>? info});

/// Reads `$base/bridge/state` and `$base/bridge/info` on [mgr]: at once
/// when both are there (online), else what arrived within [within].
Future<Z2mBridge> readZ2mBridge(MqttManager mgr, String base, {Duration within = const Duration(seconds: 10)}) async {
  final stateTopic = '$base/bridge/state';
  final infoTopic = '$base/bridge/info';
  var online = false;
  Map<Object?, Object?>? info;
  final done = Completer<void>();
  void check() {
    if (online && info != null && !done.isCompleted) done.complete();
  }

  final subs = [
    mgr.subscribe(stateTopic).listen((m) {
      online = EngineInstaller.bridgeOnline(m.payload) ?? online;
      check();
    }),
    mgr.subscribe(infoTopic).listen((m) {
      try {
        final j = jsonDecode(m.payload);
        if (j is Map) info = j;
      } catch (_) {}
      check();
    }),
  ];
  try {
    await done.future.timeout(within, onTimeout: () {});
    return (online: online, info: info);
  } finally {
    for (final s in subs) {
      unawaited(s.cancel());
    }
    mgr.unsubscribe(stateTopic);
    mgr.unsubscribe(infoTopic);
  }
}

/// Whether Zigbee2MQTT already logs in as someone else, so the guide leaves
/// it alone (one bridged from Home Assistant): online, with a user that
/// isn't [owner]. The same user is written again: its password can't be
/// read, and the owner may just have changed it on the hub (an SMHUB keeps
/// one user and doesn't pass it to Zigbee2MQTT).
bool z2mKeepsOwnLogin(Z2mBridge bridge, String owner) {
  final user = EngineInstaller.bridgeUser(bridge.info);
  return bridge.online && user is String && user.isNotEmpty && user != owner;
}
