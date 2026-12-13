/// ZigGate people at the hub (hub/src/people.js): People turned on and off
/// and its caps set with `zigdash/people/set`, the Engine's answer on the
/// retained `zigdash/people/state`, and the broker check People needs (R1).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show InternetAddress;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/repositories/connection_repo.dart';
import '../../data/database/database.dart' show Connection;
import '../../data/database/tables/connections.dart' show ConnectionTransport, MqttProtocol, transportOf;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../mqtt/broker_config.dart';
import '../../mqtt/client_factory.dart';
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/mqtt_status.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart';
import '../../remote/remote_seal.dart';
import '../../remote/remote_setup.dart' show remoteHomeProvider;
import 'people_client.dart';

abstract final class PeopleTopics {
  static const set = 'zigdash/people/set';
  static const state = 'zigdash/people/state';
}

/// A phone told about every People press (the state's `phones`).
class PeoplePhone {
  const PeoplePhone(this.id, this.name);
  final String id;
  final String? name;
}

/// People's caps: accepted presses per gate an hour and a day.
class PeopleCaps {
  const PeopleCaps(this.hour, this.day);
  final int hour;
  final int day;

  /// The Engine's own when none is set (people.js PEOPLE_CAPS).
  static const standard = PeopleCaps(12, 60);

  /// Whether both are at or below [other]'s: what the Engine takes from away.
  bool atOrBelow(PeopleCaps other) => hour <= other.hour && day <= other.day;

  Map<String, Object?> toJson() => {'hour': hour, 'day': day};

  @override
  bool operator ==(Object other) => other is PeopleCaps && other.hour == hour && other.day == day;

  @override
  int get hashCode => Object.hash(hour, day);

  @override
  String toString() => 'PeopleCaps($hour/$day)';
}

/// The Engine's retained `zigdash/people/state`.
class PeopleHubState {
  const PeopleHubState({
    required this.on,
    this.enginePub,
    this.sealedAt,
    this.autoClose = const [],
    this.phones = const [],
    this.caps,
  });

  final bool on;

  /// Only ever from the `sealed` field, opened with the Home key: a plain
  /// `enginePub` anyone on the broker could have written is ignored.
  final String? enginePub;

  /// The hub's time in the seal, ms.
  final int? sealedAt;
  final List<String> autoClose;
  final List<PeoplePhone> phones;

  /// Null when the state doesn't say (People off, or an older Engine).
  final PeopleCaps? caps;

  /// The state in [payload]; null when it isn't one. Without [key] no
  /// engine key is taken.
  static PeopleHubState? parse(String payload, Uint8List? key) {
    Object? j;
    try {
      j = jsonDecode(payload);
    } catch (_) {
      return null;
    }
    if (j is! Map || j['v'] != 1) return null;
    final on = j['on'] == true;
    String? enginePub;
    int? sealedAt;
    final sealed = j['sealed'];
    if (on && key != null && sealed is String) {
      Map<String, Object?>? inner;
      try {
        inner = RemoteSeal.unseal(key, base64.decode(sealed));
      } catch (_) {}
      final pub = inner?['enginePub'];
      if (inner?['dir'] == 's' && pub is String && peopleKeyPattern.hasMatch(pub)) {
        enginePub = pub;
        sealedAt = inner?['at'] is int ? inner!['at'] as int : null;
      }
    }
    final phones = <PeoplePhone>[];
    if (j['phones'] case final List list) {
      for (final p in list) {
        if (p is Map && p['id'] is String) phones.add(PeoplePhone(p['id'] as String, p['n'] is String ? p['n'] as String : null));
      }
    }
    PeopleCaps? caps;
    if (j['caps'] case {'hour': final int hour, 'day': final int day} when hour >= 0 && day >= 0) {
      caps = PeopleCaps(hour, day);
    }
    return PeopleHubState(
      on: on,
      caps: caps,
      enginePub: enginePub,
      sealedAt: sealedAt,
      autoClose: [if (j['autoClose'] case final List l) ...l.whereType<String>()],
      phones: phones,
    );
  }
}

var _lastAt = 0;

/// A time for a set message: now, and always later than the last one, so
/// the Engine never drops one as a copy.
int peopleSetTime([int Function()? now]) {
  _lastAt = max((now ?? () => DateTime.now().millisecondsSinceEpoch)(), _lastAt + 1);
  return _lastAt;
}

/// `zigdash/people/set` at home: base64 of [body] sealed with the Home key,
/// with `at` and `dir: "c"` (Zigbee2MQTT hands the Engine text).
String peopleSetPayload(Uint8List key, Map<String, Object?> body, {int Function()? now}) =>
    base64.encode(RemoteSeal.seal(key, {...body, 'at': peopleSetTime(now), 'dir': 'c'}));

/// Publishes [body] on `zigdash/people/set`: sealed with the Home key at
/// home; through the relay the link seals the plain body itself (the hub
/// takes only the safe direction from away). False when not connected.
bool peoplePublishSet(MqttManager mgr, Uint8List key, Map<String, Object?> body) {
  if (!mgr.isConnected) return false;
  final away = mgr.activeEndpoint == MqttEndpoint.relay;
  // Stamped with the hub's time (gate-press §3.3): the Engine drops a set
  // more than 5 minutes off its own clock.
  final payload = away ? jsonEncode(body) : peopleSetPayload(key, body, now: mgr.hubClock.sealTime);
  mgr.publishRaw(PeopleTopics.set, payload, qos: mc.MqttQos.atLeastOnce);
  return true;
}

const _skewMs = 5 * 60000;

/// Publishes [body] at home and waits for the Engine's next state (a live
/// one, not the copy the broker kept): on with a sealed engine key, or
/// with [off], off; and what [also] asks of it.
Future<PeopleHubState?> peopleSetAndWait(
  MqttManager mgr,
  Uint8List key,
  Map<String, Object?> body, {
  bool off = false,
  bool Function(PeopleHubState state)? also,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final got = Completer<PeopleHubState?>();
  // Only what comes after the publish: a copy kept or replayed says nothing of it.
  var sent = false;
  final sentAt = mgr.hubClock.sealTime();
  final sub = mgr.subscribe(PeopleTopics.state).listen((m) {
    if (!sent || m.retained || got.isCompleted) return;
    final s = PeopleHubState.parse(m.payload, key);
    // Sealed since the set (the hub's clock within the 5 minutes it allows
    // a set): an old genuine state sent again live is not this answer.
    final at = s?.sealedAt;
    if (s == null) return;
    final fits = off ? !s.on : (s.on && s.enginePub != null && at != null && at >= sentAt - _skewMs);
    if (fits && (also?.call(s) ?? true)) got.complete(s);
  }, onError: (Object _) {});
  try {
    await mgr.subscribedOn(PeopleTopics.state).timeout(timeout);
    await Future<void>.delayed(Duration.zero);
    sent = true;
    if (!peoplePublishSet(mgr, key, body)) return null;
    return await got.future.timeout(timeout, onTimeout: () => null);
  } catch (_) {
    return null;
  } finally {
    // Not awaited: a cancel may wait on the manager's stream.
    unawaited(sub.cancel());
    mgr.unsubscribe(PeopleTopics.state);
  }
}

/// The broker's CONNACK return code for a login at [config]'s address
/// ([user] null: none), as MQTT numbers it: 0 accepted, 1–5 refused; null
/// no answer. As MQTT 3.1, as the manager connects (the SMHUB's broker
/// drops 3.1.1).
Future<int?> brokerConnack(BrokerConfig config, String? user, String? pass) async {
  final open = BrokerConfig(id: config.id, host: config.host, port: config.port, protocol: config.protocol);
  final id = 'zd-check-${Random.secure().nextInt(1 << 32).toRadixString(16)}';
  mc.MqttClient? client;
  try {
    client = buildMqttClient(open, id)
      ..logging(on: false)
      ..keepAlivePeriod = 20
      ..connectTimeoutPeriod = 5000;
    await MqttManager.connectAsV31(client, user, pass).timeout(const Duration(seconds: 8));
  } catch (_) {
    // Refused (with a return code) or no answer: the status says which.
  }
  // Read before disconnecting: disconnect() rewrites the same status object, so a
  // broker that let us in would read as no answer.
  final state = client?.connectionStatus?.state;
  final code = client?.connectionStatus?.returnCode;
  try {
    client?.disconnect();
  } catch (_) {}
  if (state == mc.MqttConnectionState.connected || code == mc.MqttConnectReturnCode.connectionAccepted) return 0;
  return switch (code) {
    mc.MqttConnectReturnCode.unacceptedProtocolVersion => 1,
    mc.MqttConnectReturnCode.identifierRejected => 2,
    mc.MqttConnectReturnCode.brokerUnavailable => 3,
    mc.MqttConnectReturnCode.badUsernameOrPassword => 4,
    mc.MqttConnectReturnCode.notAuthorized => 5,
    _ => null,
  };
}

/// Whether the broker at [config]'s address takes a connection with no
/// login: true accepted, false refused, null no answer.
Future<bool?> brokerLetsAnyoneIn(BrokerConfig config) async => switch (await brokerConnack(config, null, null)) {
      0 => true,
      4 || 5 => false,
      _ => null,
    };

/// What [brokerLogin] found.
enum BrokerLogin {
  /// The broker checks passwords, and took this login.
  ok,

  /// The broker took a random login: it checks no passwords yet.
  notChecked,

  /// The broker checks passwords, and refused this login.
  refused,

  /// No answer, or a refusal for another reason.
  noAnswer,
}

/// Whether the broker of [conn] checks passwords, and takes [user] /
/// [pass]: first a random login (taken: no password file yet), then the
/// owner's. At [peopleCheckHost] of [mgr]'s live connection, else
/// [pinnedIp], the address it reached earlier (a broker restart clears
/// it). Empty values are refused without dialing.
Future<BrokerLogin> brokerLogin(
  Connection conn,
  MqttManager mgr,
  String user,
  String pass, {
  String? pinnedIp,
  Future<int?> Function(BrokerConfig config, String? user, String? pass) dial = brokerConnack,
}) async {
  if (user.isEmpty || pass.isEmpty) return BrokerLogin.refused;
  if (transportOf(conn.transport) != ConnectionTransport.mqtt) return BrokerLogin.noAnswer;
  final host = peopleCheckHost(conn.host, conn.protocol, mgr.connectedIp ?? pinnedIp);
  if (host == null) return BrokerLogin.noAnswer;
  final at = BrokerConfig(id: conn.id, host: host, port: conn.port, protocol: conn.protocol);
  String random() => Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
  switch (await dial(at, 'zd-${random()}', random() + random())) {
    case 0:
      return BrokerLogin.notChecked;
    case 4 || 5:
      break;
    default:
      return BrokerLogin.noAnswer;
  }
  return switch (await dial(at, user, pass)) {
    0 => BrokerLogin.ok,
    4 || 5 => BrokerLogin.refused,
    _ => BrokerLogin.noAnswer,
  };
}

/// Where the broker check dials: the address the live connection reached
/// ([connectedIp]), so a device on the LAN answering the broker's name
/// can't fake a refusal. By name over TLS, where the certificate proves the
/// broker, and over plain WebSocket, whose socket dart:io hides (an address
/// typed as an IP is that IP). Null (no check) when the address isn't known.
String? peopleCheckHost(String host, MqttProtocol protocol, String? connectedIp) {
  if (isSecureProtocol(protocol)) return host;
  if (connectedIp != null) return connectedIp;
  if (InternetAddress.tryParse(host) != null || protocol == MqttProtocol.ws) return host;
  return null;
}

/// The broker check for [conn], at [peopleCheckHost] of [mgr]'s live
/// connection, else [pinnedIp] (the address it reached earlier). Null (no
/// check) for a home that isn't on MQTT: Home Assistant and Zigbee2MQTT-page
/// homes have no broker of theirs to check.
Future<bool?> peopleBrokerCheck(
  Connection conn,
  MqttManager mgr, {
  String? pinnedIp,
  Future<bool?> Function(BrokerConfig config) dial = brokerLetsAnyoneIn,
}) async {
  if (transportOf(conn.transport) != ConnectionTransport.mqtt) return null;
  final host = peopleCheckHost(conn.host, conn.protocol, mgr.connectedIp ?? pinnedIp);
  if (host == null) return null;
  return dial(BrokerConfig(id: conn.id, host: host, port: conn.port, protocol: conn.protocol));
}

typedef PeopleBrokerCheck = Future<bool?> Function(String connectionId, {String? pinnedIp});

/// The broker check for a Home, at home (tests replace it).
final peopleBrokerCheckProvider = Provider<PeopleBrokerCheck>((ref) => (id, {pinnedIp}) async {
      final conn = await ref.read(connectionRepoProvider).getById(id);
      if (conn == null) return null;
      return peopleBrokerCheck(conn, await ref.read(mqttManagerProvider(id).future), pinnedIp: pinnedIp);
    });

typedef PeopleBrokerLoginCheck = Future<BrokerLogin> Function(String connectionId, String user, String pass,
    {String? pinnedIp});

/// [brokerLogin] for a Home, at home (tests replace it).
final peopleBrokerLoginProvider = Provider<PeopleBrokerLoginCheck>((ref) => (id, user, pass, {pinnedIp}) async {
      final conn = await ref.read(connectionRepoProvider).getById(id);
      if (conn == null) return BrokerLogin.noAnswer;
      return brokerLogin(conn, await ref.read(mqttManagerProvider(id).future), user, pass, pinnedIp: pinnedIp);
    });

/// The caps last seen in a Home's sealed state, or last saved or sent from
/// this phone: the Engine doesn't send its state through the relay, so a
/// phone away knows only these.
String peopleCapsKey(String connectionId) => 'people.caps.$connectionId';

/// The caps kept by [peopleKeepCaps]; null when none were.
PeopleCaps? peopleKeptCaps(SharedPreferences prefs, String connectionId) {
  final kept = prefs.getString(peopleCapsKey(connectionId))?.split('/');
  final hour = kept?.length == 2 ? int.tryParse(kept![0]) : null;
  final day = kept?.length == 2 ? int.tryParse(kept![1]) : null;
  return hour == null || day == null ? null : PeopleCaps(hour, day);
}

Future<void> peopleKeepCaps(SharedPreferences prefs, String connectionId, PeopleCaps caps) =>
    prefs.setString(peopleCapsKey(connectionId), '${caps.hour}/${caps.day}');

/// The Engine's People state for a Home, as this connection to the hub's
/// own broker hands it: at home, or through the Home's remote address.
///
/// Null on the relay and with no connection: the state never crosses the
/// relay. The null also clears what was heard before, which a rebuild
/// would otherwise keep. Read it through [peopleHeard].
final peopleStateProvider = StreamProvider.autoDispose.family<PeopleHubState?, String>((ref, connectionId) async* {
  final endpoint = await ref.watch(connectionEndpointProvider(connectionId).future);
  if (endpoint != MqttEndpoint.local && endpoint != MqttEndpoint.remote) {
    yield null;
    return;
  }
  final mgr = await ref.watch(mqttManagerProvider(connectionId).future);
  final prefs = ref.read(sharedPreferencesProvider);
  RemoteHome? login;
  try {
    login = await ref.watch(remoteHomeProvider(connectionId).future);
  } catch (_) {
    // No key: the state still says on or off.
  }
  final stream = mgr.subscribe(PeopleTopics.state);
  ref.onDispose(() => mgr.unsubscribe(PeopleTopics.state));
  await for (final m in stream) {
    // Only this connection's: a new watcher is handed the session's newest
    // message first, which may be from before a drop or a stay on the relay.
    if (m.connectionGeneration != mgr.connectionGeneration) continue;
    final s = PeopleHubState.parse(m.payload, login?.key);
    if (s == null) continue;
    // Only from a state whose seal checked out: plain caps anyone on the broker could write.
    if (s.caps case final caps? when s.enginePub != null) unawaited(peopleKeepCaps(prefs, connectionId, caps));
    // Kept for when the state can't be heard (away): an "on" only when
    // sealed, as above; any "off" clears it, since the hub never seals one.
    if (!s.on) {
      unawaited(prefs.remove(peopleSeenKey(connectionId)));
    } else if (s.enginePub != null) {
      unawaited(prefs.setBool(peopleSeenKey(connectionId), true));
    }
    yield s;
  }
});

/// Whether this phone last turned People on for the Home (the hub's state
/// may not reach a phone away). It alone starts the daily broker check.
String peopleOnKey(String connectionId) => 'people.on.$connectionId';

/// People on for the Home, as this phone last heard the hub say it with a
/// seal that checked out (written by [peopleStateProvider]). It lets a
/// phone that didn't turn People on itself see it on away.
String peopleSeenKey(String connectionId) => 'people.seen.$connectionId';

/// The hub's People state as heard now, from [peopleStateProvider]: only
/// an [AsyncData], so also while a refresh reads again on the same
/// connection. Null while a rebuild that a watched change caused still
/// carries the old connection's state (`isReloading`), and on an error.
PeopleHubState? peopleHeard(AsyncValue<PeopleHubState?> state) => state.asData?.value;

/// Whether People is on for a Home as this phone keeps it, with no word
/// from the hub: this phone turned People on, or last heard it on at home.
/// Not a `??` chain: a turn-off keeps `people.on` as `false`.
bool peopleOnKept(SharedPreferences prefs, String connectionId) =>
    prefs.getBool(peopleOnKey(connectionId)) == true || prefs.getBool(peopleSeenKey(connectionId)) == true;

/// Whether People is on for a Home: the hub's state, else what this phone did last.
final peopleOnProvider = Provider.autoDispose.family<bool, String>((ref, connectionId) {
  final state = peopleHeard(ref.watch(peopleStateProvider(connectionId)));
  return state?.on ?? peopleOnKept(ref.watch(sharedPreferencesProvider), connectionId);
});

/// People off for a Home: at home sealed with the Home key, waiting for
/// the Engine's off; away through the relay (the hub takes off from away).
/// Then the verifier drops the keys (again at the next start when it can't
/// be reached): its answer; refused when this phone failed on the way, with
/// nothing kept to send again; or null when the hub wasn't told.
Future<PeopleCall?> peopleTurnOff({
  required MqttManager mgr,
  required RemoteHome login,
  required PeopleClient client,
  required SharedPreferences prefs,
  required String connectionId,
}) async {
  const body = {'off': true};
  if (mgr.activeEndpoint == MqttEndpoint.relay) {
    if (!peoplePublishSet(mgr, login.key, body)) return null;
  } else if (await peopleSetAndWait(mgr, login.key, body, off: true) == null) {
    return null;
  }
  await prefs.setBool(peopleOnKey(connectionId), false);
  await prefs.remove(peopleSeenKey(connectionId));
  await prefs.remove(_checkKey(connectionId));
  try {
    return await client.dropServiceFor(connectionId, login);
  } catch (_) {
    // The hub took the off; keeping the drop for the next start (secure
    // storage) failed, so it isn't "it will finish later".
    return PeopleCall.refused;
  }
}

/// People off for a Home after its owner deleted their account: the
/// verifier dropped its keys already, so only the hub is told, best effort
/// (at home sealed with the Home key, waiting at most [timeout]; away
/// through the relay). Whether it was sent; this phone forgets its People
/// setting either way.
Future<bool> peopleOffAfterDelete({
  required MqttManager mgr,
  required RemoteHome login,
  required SharedPreferences prefs,
  required String connectionId,
  Duration timeout = const Duration(seconds: 5),
}) async {
  const body = {'off': true};
  try {
    // A manager made just now is still connecting.
    if (!mgr.isConnected) {
      await mgr.status$.firstWhere((s) => s == MqttStatus.connected).timeout(timeout);
    }
    if (mgr.activeEndpoint == MqttEndpoint.relay) return peoplePublishSet(mgr, login.key, body);
    return await peopleSetAndWait(mgr, login.key, body, off: true, timeout: timeout) != null;
  } catch (_) {
    return false;
  } finally {
    await peopleForgetOn(prefs, connectionId);
  }
}

/// Forgets that this phone turned People on for a Home or heard it on,
/// and its broker check.
Future<void> peopleForgetOn(SharedPreferences prefs, String connectionId) async {
  await prefs.remove(peopleOnKey(connectionId));
  await prefs.remove(peopleSeenKey(connectionId));
  await prefs.remove(_checkKey(connectionId));
}

/// Whether a People off for a Home still waits for the server.
final peopleDropWaitingProvider = FutureProvider.autoDispose.family<bool, String>((ref, connectionId) async {
  final client = ref.watch(peopleClientProvider);
  // After the start's retry, so a finished one isn't said.
  await client.settleDrops();
  return client.dropWaiting(connectionId);
});

String _checkKey(String connectionId) => 'people.brokerCheck.$connectionId';

/// Keeps a broker check's answer, so the gate page's daily check starts from it.
Future<void> peopleKeepBrokerCheck(SharedPreferences prefs, String connectionId, bool open, DateTime now) =>
    prefs.setString(_checkKey(connectionId), '${now.millisecondsSinceEpoch}:${open ? 1 : 0}');

/// The time of the gate page's broker check, so it runs at most once a day.
final peopleCheckNowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Whether a Home this phone turned People on for has a broker that lets
/// anyone in again: checked at most once a day, the answer kept in
/// between. This phone's own setting, not the state's plain `on`: anyone
/// on an open broker could publish `on:false` to hide it.
final peopleBrokerOpenProvider = FutureProvider.autoDispose.family<bool, String>((ref, connectionId) async {
  final prefs = ref.read(sharedPreferencesProvider);
  if (prefs.getBool(peopleOnKey(connectionId)) != true) return false;
  final mgr = await ref.read(mqttManagerProvider(connectionId).future);
  final now = ref.read(peopleCheckNowProvider)();
  final kept = prefs.getString(_checkKey(connectionId))?.split(':');
  final at = kept == null ? null : int.tryParse(kept.first);
  final open = kept != null && kept.length == 2 && kept[1] == '1';
  if (at != null && now.millisecondsSinceEpoch - at < const Duration(days: 1).inMilliseconds) return open;
  // Only at home, where the broker's address answers; no answer is no check.
  if (!mgr.isConnected || mgr.activeEndpoint != MqttEndpoint.local) return open;
  final r = await ref.read(peopleBrokerCheckProvider)(connectionId);
  if (r == null) return open;
  await peopleKeepBrokerCheck(prefs, connectionId, r, now);
  return r;
});
