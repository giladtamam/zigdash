import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/mqtt_status.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart';
import 'devices_providers.dart';
import 'z2m_bridge.dart';

/// The user's own names for the switches of a home's devices: IEEE address →
/// switch property → name.
///
/// They live in Zigbee2MQTT (a device option, [switchNamesOption]) and come
/// with `bridge/info`. The relay never carries bridge topics, so the last
/// names seen at home are kept on the phone and shown away.
typedef SwitchNamesMap = Map<String, Map<String, String>>;

String _prefix(String connectionId) => 'switch_names.$connectionId.';

/// The kept names of a home: those of [base], or with no base (the home's
/// base topic is not loaded yet) those of the one base it has names for.
SwitchNamesMap keptSwitchNames(
  SharedPreferences prefs,
  String connectionId, {
  String? base,
}) {
  final prefix = _prefix(connectionId);
  final key = base != null
      ? '$prefix$base'
      : prefs.getKeys().where((k) => k.startsWith(prefix)).firstOrNull;
  final stored = key == null ? null : prefs.getString(key);
  if (stored == null) return const {};
  try {
    final decoded = jsonDecode(stored);
    if (decoded is! Map) return const {};
    return {
      for (final MapEntry(key: ieee, value: names) in decoded.entries)
        if (ieee is String && names is Map)
          ieee: {
            for (final MapEntry(key: property, value: name) in names.entries)
              if (property is String && name is String) property: name,
          },
    };
  } catch (_) {
    return const {};
  }
}

/// Removes a home's kept names (the home is deleted).
Future<void> forgetSwitchNames(
  SharedPreferences prefs,
  String connectionId,
) async {
  final prefix = _prefix(connectionId);
  for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
    await prefs.remove(key);
  }
}

/// The switch names of a home, live from `bridge/info` and seeded with the
/// kept copy, so the first frame has them (a named two-switch card is laid
/// out differently from an unnamed one).
class SwitchNames
    extends AutoDisposeFamilyNotifier<SwitchNamesMap, DeviceHealthArgs> {
  String? _lastPayload;
  bool _heard = false;

  @override
  SwitchNamesMap build(DeviceHealthArgs arg) {
    final topic = '${arg.base}/bridge/info';
    StreamSubscription<MqttRxMessage>? listener;
    MqttManager? subscribedOn;
    void release() {
      listener?.cancel();
      subscribedOn?.unsubscribe(topic);
      listener = null;
      subscribedOn = null;
    }

    // Followed, not read once: turning Remote on or editing the home makes
    // a new manager, and the names must be heard on that one.
    ref.listen(mqttManagerProvider(arg.connectionId), (_, next) {
      final mgr = next.valueOrNull;
      if (identical(mgr, subscribedOn)) return;
      release();
      if (mgr == null) return;
      _lastPayload = null;
      subscribedOn = mgr;
      listener = mgr.subscribe(topic).listen((m) => _onInfo(m.payload));
    }, fireImmediately: true);
    ref.onDispose(release);
    return keptSwitchNames(
      ref.read(sharedPreferencesProvider),
      arg.connectionId,
      base: arg.base,
    );
  }

  void _onInfo(String payload) {
    if (payload == _lastPayload) return;
    _lastPayload = payload;
    final parsed = parseSwitchNames(payload);
    // Unreadable is not "no names": the kept copy stays.
    if (parsed == null) return;
    final first = !_heard;
    _heard = true;
    final before = state;
    var same = parsed.length == before.length;
    // A device whose names did not change keeps its map, so only the
    // widgets of a device that changed rebuild.
    final next = <String, Map<String, String>>{};
    parsed.forEach((ieee, names) {
      final old = before[ieee];
      if (old != null && mapEquals(old, names)) {
        next[ieee] = old;
      } else {
        next[ieee] = names;
        same = false;
      }
    });
    if (same) {
      // The first word from this base: a copy kept under an earlier base
      // topic goes, also when this one has no names.
      if (first) _keep(before);
      return;
    }
    _keep(next);
    state = next;
  }

  void _keep(SwitchNamesMap names) {
    final prefs = ref.read(sharedPreferencesProvider);
    final prefix = _prefix(arg.connectionId);
    final key = '$prefix${arg.base}';
    // One copy per home: a changed base topic leaves none behind.
    for (final other
        in prefs.getKeys().where((k) => k.startsWith(prefix) && k != key).toList()) {
      prefs.remove(other).ignore();
    }
    if (names.isEmpty) {
      prefs.remove(key).ignore();
    } else {
      prefs.setString(key, jsonEncode(names)).ignore();
    }
  }
}

final switchNamesProvider = NotifierProvider.autoDispose
    .family<SwitchNames, SwitchNamesMap, DeviceHealthArgs>(SwitchNames.new);

/// The names of the switches of device [ieee], for a widget: live once the
/// home's base topic is known, the kept copy until then. Null without an
/// address or names.
Map<String, String>? watchSwitchNames(
  WidgetRef ref,
  String connectionId,
  String? ieee,
) {
  if (ieee == null) return null;
  // The raw base, never a guessed default: another Zigbee2MQTT on the same
  // broker must not answer for this home.
  final base = ref.watch(homeBaseTopicProvider(connectionId));
  if (base == null) {
    return keptSwitchNames(
      ref.read(sharedPreferencesProvider),
      connectionId,
    )[ieee];
  }
  return ref.watch(
    switchNamesProvider((
      connectionId: connectionId,
      base: base,
    )).select((names) => names[ieee]),
  );
}

/// Whether Zigbee2MQTT's bridge can be asked something now: connected, and
/// not through the relay (the hub refuses bridge requests from away). A
/// broker's own outside address counts: bridge requests work there.
final bridgeReachableProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final endpoint = ref
      .watch(connectionEndpointProvider(connectionId))
      .valueOrNull;
  final status = ref.watch(connectionStatusProvider(connectionId)).valueOrNull;
  return status == MqttStatus.connected &&
      endpoint != null &&
      endpoint != MqttEndpoint.relay;
});

/// Whether the home is reached through the relay now, where Zigbee2MQTT
/// can be asked nothing (no rename, no names).
final throughRelayProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) =>
    ref.watch(connectionEndpointProvider(connectionId)).valueOrNull ==
    MqttEndpoint.relay);

final _random = Random();

/// Asks Zigbee2MQTT to set or clear (null) the names in [changed] for the
/// switches of device [ieee], in one request; null when it did, otherwise
/// its error (empty: no answer within [renameAnswerWait]).
Future<String?> saveSwitchNames(
  MqttManager mgr,
  String base,
  String ieee,
  Map<String, String?> changed,
) async {
  final responseTopic = '$base/bridge/response/device/options';
  final transaction =
      'zd-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
  final answer = Completer<String?>();
  final sub = mgr.subscribe(responseTopic).listen((m) {
    try {
      final j = jsonDecode(m.payload);
      // Zigbee2MQTT echoes the transaction, on an error too: another
      // phone's answer, or a replayed one, is not ours.
      if (j is! Map || j['transaction'] != transaction) return;
      if (!answer.isCompleted) {
        answer.complete(j['status'] == 'ok' ? null : '${j['error'] ?? '?'}');
      }
    } catch (_) {}
  });
  try {
    final request = switchNamesRequest(base, ieee, changed, transaction);
    mgr.publishRaw(request.topic, request.payload);
    return await answer.future.timeout(renameAnswerWait, onTimeout: () => '');
  } finally {
    unawaited(sub.cancel());
    mgr.unsubscribe(responseTopic);
  }
}
