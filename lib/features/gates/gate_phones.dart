/// This phone's entry in a Home's gate phones map (ziggate-history.md
/// §2.2): `zigdash/gate/phones/set {id, from, n?, alerts?, notify?}`,
/// answered on `zigdash/gate/phones/result`. At home only; never on the
/// press's path (its own topics, its own waits), so nothing here can hold
/// a press back.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../alerts/alert_push.dart';
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_history.dart' show GatePhone;
import 'gate_phone.dart';
import 'gate_store.dart' show gatePhoneId;
import 'gates_providers.dart';

/// Sends this phone's [change] (`n`, `alerts`, `notify`) and waits for the
/// hub's answer: null when it took it, else its why (`not_home`,
/// `blocked`, `stopped`), or `no_answer` after [wait].
Future<String?> gatePhonesSet(
  MqttManager mgr,
  SharedPreferences prefs,
  Map<String, Object?> change, {
  Duration wait = const Duration(seconds: 5),
  Random? random,
}) async {
  final r = random ?? Random.secure();
  final id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  final answer = Completer<String?>();
  final sub = mgr.subscribe(GateTopics.phonesResult).listen((m) {
    try {
      final j = jsonDecode(m.payload);
      if (j is! Map || j['id'] != id || answer.isCompleted) return;
      answer.complete(j['ok'] == true ? null : '${j['why'] ?? 'blocked'}');
    } catch (_) {}
  });
  try {
    try {
      await mgr.subscribedOn(GateTopics.phonesResult).timeout(wait);
    } catch (_) {
      return 'no_answer';
    }
    if (!mgr.isConnected) return 'no_answer';
    mgr.publish(
      GateTopics.phonesSet,
      jsonEncode({'id': id, 'from': gatePhoneId(prefs), ...change}),
      '',
    );
    return await answer.future.timeout(wait, onTimeout: () => 'no_answer');
  } finally {
    unawaited(sub.cancel());
    mgr.unsubscribe(GateTopics.phonesResult);
  }
}

/// Whether this phone's phones map entry [mine] has gate notices on for
/// the Alerts id [alertsId].
bool gateNoticesOn(GatePhone? mine, String? alertsId) =>
    mine != null &&
    mine.notify &&
    mine.alerts != null &&
    mine.alerts == alertsId;

/// The Gate notifications switch's own word while its write is on its way
/// (null: the phones map's): turned on or off here. It gives way to the
/// map as soon as the map agrees, so a later change there shows; a
/// refusal or no answer puts it back, quietly.
class GateNoticeWanted extends AutoDisposeFamilyNotifier<bool?, String> {
  @override
  bool? build(String connectionId) {
    ref.listen(gatePhonesProvider(connectionId), (_, next) {
      final wanted = state;
      if (wanted == null) return;
      final prefs = ref.read(sharedPreferencesProvider);
      final mine = next.valueOrNull?[gatePhoneId(prefs)];
      if (gateNoticesOn(mine, AlertPush.knownPhoneId(prefs)) == wanted) {
        state = null;
      }
    });
    return null;
  }

  /// Turns gate notices for this phone [on], with its name and its Alerts
  /// id for the Home. At home only (the switch is disabled away).
  Future<void> set(bool on) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final alerts = AlertPush.knownPhoneId(prefs);
    if (alerts == null || !ref.read(gateAtHomeProvider(arg))) return;
    final MqttManager mgr;
    try {
      mgr = await ref.read(mqttManagerProvider(arg).future);
    } catch (_) {
      return;
    }
    state = on;
    final why = await gatePhonesSet(mgr, prefs, {
      'n': ?gatePhoneName(prefs),
      'alerts': alerts,
      'notify': on,
    });
    if (why == null) return;
    try {
      if (state == on) state = null;
    } catch (_) {
      // The page closed meanwhile: nothing to put back.
    }
  }
}

final gateNoticeWantedProvider = NotifierProvider.autoDispose
    .family<GateNoticeWanted, bool?, String>(GateNoticeWanted.new);

/// The name this session already sent to each Home's phones map, so the
/// sync below writes a name once, whatever the hub keeps of it.
final _nameSyncedProvider = Provider<Map<String, String>>((ref) => {});

/// Keeps this phone's name in a Home's phones map: when its entry there
/// has another name than [gatePhoneName] (renamed in Settings while away
/// from this Home), it is written once, at home. The map's name comes
/// before a press's in rows and notices, so an old one would stay.
final gatePhoneNameSyncProvider = Provider.autoDispose.family<void, String>((
  ref,
  connectionId,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final name = gatePhoneName(prefs);
  final mine = ref
      .watch(gatePhonesProvider(connectionId))
      .valueOrNull?[gatePhoneId(prefs)];
  if (name == null || mine == null || mine.n == name) return;
  final synced = ref.read(_nameSyncedProvider);
  if (synced[connectionId] == name) return;
  if (!ref.watch(gateAtHomeProvider(connectionId))) return;
  final mgr = ref.watch(mqttManagerProvider(connectionId)).valueOrNull;
  if (mgr == null) return;
  synced[connectionId] = name;
  unawaited(gatePhonesSet(mgr, prefs, {'n': name}));
});

/// After a rename in Settings: each Home in [managers] that this phone
/// reaches at home now gets the new name in its phones map, without
/// waiting (one it doesn't reach gets it from its gate page later,
/// [gatePhoneNameSyncProvider]).
void sendGatePhoneName(
  SharedPreferences prefs,
  Iterable<MqttManager> managers,
) {
  final name = gatePhoneName(prefs);
  if (name == null) return;
  for (final mgr in managers) {
    if (!mgr.isConnected || mgr.activeEndpoint == MqttEndpoint.relay) continue;
    unawaited(gatePhonesSet(mgr, prefs, {'n': name}));
  }
}
