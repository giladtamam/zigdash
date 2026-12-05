/// A Wi-Fi gate (`shelly`): what setup writes to the Shelly over the local
/// network, each write read back. Its password when it has none; Cloud,
/// Bluetooth RPC and Matter off; the Home's broker under `zg/<id>`, as the
/// Engine reads it (hub/src/gates.js). A Shelly with scripts, schedules
/// or webhooks is refused before anything is written.
library;

import 'dart:async';

import '../../data/database/tables/connections.dart';
import '../../mqtt/broker_config.dart';
import 'shelly.dart';
import 'shelly_link_api.dart';

/// A Shelly gate's MQTT `topic_prefix` is `zg/<id>`.
const shellyTopicBase = 'zg';

/// Why setup stopped. Each is said on the screen.
enum ShellySetupStop {
  /// No answer, or one this setup can't read.
  noAnswer,

  /// The password no longer works: asked again.
  locked,

  /// Refused: anything of these on it could switch the gate.
  scripts,
  schedules,
  webhooks,

  /// Read back wrong after the write.
  password,
  cloud,
  ble,
  matter,
  mqtt,

  /// The output's no-stick config (`Switch.SetConfig {id:0}`).
  output,

  /// The Home isn't on a broker the Shelly can use.
  noBroker,

  /// The Shelly never said `zg/<id>/online` true on the Home's broker.
  offline,
}

/// The broker the Shelly is to join: the Home's own address and login.
typedef ShellyBroker = ({String server, String? user, String? pass});

/// [ShellyBroker] for the Home's [config] and [password]: plain MQTT over
/// TCP only (the Shelly can't follow TLS with the Home's own certificate,
/// WebSocket, Home Assistant or Zigbee2MQTT's page). Null otherwise.
ShellyBroker? shellyBrokerOf(BrokerConfig config, String password) {
  if (config.transport != ConnectionTransport.mqtt) return null;
  if (config.protocol != MqttProtocol.tcp) return null;
  final host = config.host.trim();
  if (host.isEmpty) return null;
  final user = config.username?.trim() ?? '';
  return (
    server: host.contains(':')
        ? '[$host]:${config.port}'
        : '$host:${config.port}',
    user: user.isEmpty ? null : user,
    pass: user.isEmpty || password.isEmpty ? null : password,
  );
}

/// One `zg/<id>/online` message: [kept] when the broker handed over its
/// retained copy, [at] when it came.
typedef ShellyOnline = ({bool online, bool kept, DateTime at});

/// The Home's broker, as the Shelly step needs it.
abstract interface class ShellyHome {
  /// Null when the Home isn't on a broker the Shelly can use.
  ShellyBroker? get broker;

  /// `zg/[id]/online`, from the first message (a kept copy too) until
  /// cancelled.
  Stream<ShellyOnline> online(String id);
}

/// The writes for the Shelly [id] at [host], with its [password] (null
/// while it has none).
class ShellySetup {
  ShellySetup({
    required ShellyLink link,
    required this.host,
    required this.id,
    this.password,
    this.onlineWait = const Duration(seconds: 90),
    DateTime Function() now = DateTime.now,
  }) : _link = link,
       _now = now;

  final ShellyLink _link;
  final String host;
  final String id;
  String? password;

  /// How long the Shelly has to reboot and come online on the broker.
  final Duration onlineWait;
  final DateTime Function() _now;

  /// A write answered `restart_required`: the Shelly reboots before it
  /// joins the broker.
  var _restart = false;

  String get topicPrefix => '$shellyTopicBase/$id';

  Future<Object?> _rpc(String method, [Map<String, Object?>? params]) =>
      _link.rpc(host, method, password: password, realm: id, params: params);

  /// [_rpc]'s result as a map; anything else is no answer.
  Future<Map<Object?, Object?>> _read(
    String method, [
    Map<String, Object?>? params,
  ]) async {
    final r = await _rpc(method, params);
    if (r is! Map) throw FormatException(method);
    return r;
  }

  /// `[method] {config}`, noting a `restart_required`. An RPC error is the
  /// write not kept: [notKept].
  Future<void> _set(
    String method,
    Map<String, Object?> config,
    ShellySetupStop notKept, {
    Map<String, Object?> params = const {},
  }) async {
    Object? r;
    try {
      r = await _rpc(method, {...params, 'config': config});
    } on ShellyRpcError {
      throw _Stop(notKept);
    }
    if (r is Map && r['restart_required'] == true) _restart = true;
  }

  /// Runs [steps], a [ShellySetupStop] for what stopped them, null when
  /// all went through.
  Future<ShellySetupStop?> _run(Future<void> Function() steps) async {
    try {
      await steps();
      return null;
    } on _Stop catch (s) {
      return s.why;
    } on ShellyUnauthorized {
      return ShellySetupStop.locked;
    } catch (_) {
      return ShellySetupStop.noAnswer;
    }
  }

  /// A Home whose broker the Shelly can't use, or scripts, schedules or
  /// webhooks on the Shelly (each could switch the gate behind the
  /// Engine's back): checked before anything is written.
  Future<ShellySetupStop?> refusal(ShellyHome home) => _run(() async {
    if (home.broker == null) throw const _Stop(ShellySetupStop.noBroker);
    for (final (method, key, why) in const [
      ('Script.List', 'scripts', ShellySetupStop.scripts),
      ('Schedule.List', 'jobs', ShellySetupStop.schedules),
      ('Webhook.List', 'hooks', ShellySetupStop.webhooks),
    ]) {
      final list = (await _read(method))[key];
      if (list is! List) throw FormatException(method);
      if (list.isNotEmpty) throw _Stop(why);
    }
  });

  /// `Shelly.SetAuth` with [newPassword], on a Shelly with none; read back
  /// as `auth_en` on `/shelly` and a protected read the new password opens
  /// (not `Shelly.GetDeviceInfo`: Shelly never protects it).
  Future<ShellySetupStop?> setPassword(String newPassword) => _run(() async {
    try {
      await _rpc('Shelly.SetAuth', {
        'user': shellyUser,
        'realm': id,
        'ha1': shellyHa1(id, newPassword),
      });
    } on ShellyRpcError {
      throw const _Stop(ShellySetupStop.password);
    }
    // Taken: from here on it is the Shelly's password, even if the
    // read-back gets no answer.
    password = newPassword;
    final info = await _link.info(host);
    if (info is! Map || info['id'] != id) throw const FormatException('id');
    if (info['auth_en'] != true) throw const _Stop(ShellySetupStop.password);
    try {
      await _link.rpc(host, 'Sys.GetConfig', password: newPassword, realm: id);
    } on ShellyUnauthorized {
      throw const _Stop(ShellySetupStop.password);
    }
  });

  /// Cloud off, Bluetooth RPC off, Matter off; each read back.
  Future<ShellySetupStop?> harden() => _run(() async {
    await _set('Cloud.SetConfig', {'enable': false}, ShellySetupStop.cloud);
    if ((await _read('Cloud.GetConfig'))['enable'] != false) {
      throw const _Stop(ShellySetupStop.cloud);
    }
    await _set('BLE.SetConfig', {
      'rpc': {'enable': false},
    }, ShellySetupStop.ble);
    final ble = (await _read('BLE.GetConfig'))['rpc'];
    if (ble is! Map || ble['enable'] != false) {
      throw const _Stop(ShellySetupStop.ble);
    }
    await _set('Matter.SetConfig', {'enable': false}, ShellySetupStop.matter);
    if ((await _read('Matter.GetConfig'))['enable'] != false) {
      throw const _Stop(ShellySetupStop.matter);
    }
  });

  /// The run of [setUp] still going (Back during its online wait).
  Future<ShellySetupStop?>? _setUp;
  void Function()? _onWaiting;
  var _waiting = false;

  /// [refusal], [harden], then [joinHome]. A call while an earlier one is
  /// still going joins it (no second write or reboot); [onWaiting] fires
  /// when only the online wait is left, at once if it already is.
  Future<ShellySetupStop?> setUp(
    ShellyHome home, {
    void Function()? onWaiting,
  }) {
    _onWaiting = onWaiting;
    final running = _setUp;
    if (running != null) {
      if (_waiting) onWaiting?.call();
      return running;
    }
    Future<ShellySetupStop?> run() async {
      try {
        return await refusal(home) ??
            await harden() ??
            await joinHome(
              home,
              onWaiting: () {
                _waiting = true;
                _onWaiting?.call();
              },
            );
      } finally {
        _setUp = null;
        _waiting = false;
      }
    }

    return _setUp = run();
  }

  /// The MQTT config for [broker], as the Engine expects it.
  Map<String, Object?> mqttConfig(ShellyBroker broker) => {
    'enable': true,
    'server': broker.server,
    'user': broker.user,
    'pass': broker.pass,
    'ssl_ca': null,
    'topic_prefix': topicPrefix,
    'rpc_ntf': true,
    'status_ntf': true,
    'enable_rpc': true,
    'enable_control': false,
  };

  /// The Home's broker, read back (all but the password, which Shelly
  /// never shows); a reboot when any write asked for one; then
  /// `zg/<id>/online` true on the Home's broker. A message heard before
  /// this never counts; the broker's kept copy only without a reboot and
  /// with `MQTT.GetStatus` connected (a graceful disconnect leaves an old
  /// true kept). [onWaiting] fires when only that wait is left. After
  /// `offline`, Try again reboots it.
  Future<ShellySetupStop?> joinHome(
    ShellyHome home, {
    void Function()? onWaiting,
  }) => _run(() async {
    final broker = home.broker;
    if (broker == null) throw const _Stop(ShellySetupStop.noBroker);
    final config = mqttConfig(broker);
    await _set('MQTT.SetConfig', config, ShellySetupStop.mqtt);
    final read = await _read('MQTT.GetConfig');
    for (final e in config.entries) {
      if (e.key == 'pass') continue;
      if (read[e.key] != e.value) throw const _Stop(ShellySetupStop.mqtt);
    }
    // Listening before the reboot: its online true may come quickly.
    final reboot = _restart;
    final connected =
        !reboot && (await _read('MQTT.GetStatus'))['connected'] == true;
    final since = _now();
    final heard = Completer<void>();
    final sub = home.online(id).listen((m) {
      if (!m.online || heard.isCompleted) return;
      // A kept copy is handed over now, whenever it was published.
      if (m.kept ? !connected : m.at.isBefore(since)) return;
      heard.complete();
    });
    try {
      if (reboot) {
        await _rpc('Shelly.Reboot', const {});
        _restart = false;
      }
      onWaiting?.call();
      await heard.future.timeout(onlineWait);
    } on TimeoutException {
      // Its MQTT client may be stuck: Try again starts it afresh.
      _restart = true;
      throw const _Stop(ShellySetupStop.offline);
    } finally {
      unawaited(sub.cancel());
    }
  });

  /// What the Engine checks on the gate's output before any press
  /// (hub/src/gates.js): it ends every press itself after [pressSeconds],
  /// starts off after a power cut, and its input never switches it.
  static Map<String, Object?> outputConfig(num pressSeconds) => {
    'auto_off': true,
    'auto_off_delay': pressSeconds,
    'initial_state': 'off',
    'in_mode': 'detached',
  };

  /// `Switch.SetConfig {id:0}` with [outputConfig], read back with
  /// `Switch.GetConfig {id:0}`.
  Future<ShellySetupStop?> noStick(num pressSeconds) => _run(() async {
    final config = outputConfig(pressSeconds);
    await _set(
      'Switch.SetConfig',
      config,
      ShellySetupStop.output,
      params: const {'id': 0},
    );
    final read = await _read('Switch.GetConfig', const {'id': 0});
    for (final e in config.entries) {
      if (read[e.key] != e.value) throw const _Stop(ShellySetupStop.output);
    }
  });

  /// How often [testPress] reads the output while it waits for it to end.
  static const testPoll = Duration(milliseconds: 200);

  /// The test press over the local network: `Switch.Set {id:0, on:true,
  /// toggle_after: pressSeconds}`, then `Switch.GetStatus {id:0}` until the
  /// output, once read on, is off by itself, at most `pressSeconds + 1 s`
  /// from the press (judgeTestPress). `onAt` null: the press wasn't taken,
  /// or the output was never read on; `offAt` null: still on, and then
  /// switched off here. Throws when nothing answers.
  Future<({DateTime? onAt, DateTime? offAt})> testPress(
    num pressSeconds, {
    Duration poll = testPoll,
  }) async {
    try {
      await _rpc('Switch.Set', {
        'id': 0,
        'on': true,
        'toggle_after': pressSeconds,
      });
    } on ShellyRpcError {
      return (onAt: null, offAt: null);
    }
    final onAt = _now();
    // Timed on the monotonic clock: a clock step changes nothing.
    final watch = Stopwatch()..start();
    final limit = Duration(milliseconds: ((pressSeconds + 1) * 1000).round());
    Future<void> off() async {
      try {
        await _rpc('Switch.Set', const {'id': 0, 'on': false});
      } catch (_) {}
    }

    // A slow read can run past the limit: judged on when it was read
    // (judgeTestPress), and auto_off, written before, ends it anyway. Off
    // counts only after it was read on: an output that never closed, or
    // was already open again at the first read, never passes.
    var seenOn = false;
    while (watch.elapsed < limit) {
      // The first read at once: the output is on for at least 0.5 s.
      if (seenOn) await Future<void>.delayed(poll);
      final Map<Object?, Object?> status;
      try {
        status = await _read('Switch.GetStatus', const {'id': 0});
      } catch (_) {
        await off();
        rethrow;
      }
      final output = status['output'];
      if (output == true) {
        seenOn = true;
      } else if (!seenOn) {
        // Never read on: as if the press wasn't taken.
        await off();
        return (onAt: null, offAt: null);
      } else if (output == false) {
        return (onAt: onAt, offAt: onAt.add(watch.elapsed));
      }
    }
    // It didn't end the press itself: end it here, and it can't be a gate.
    await off();
    return (onAt: onAt, offAt: null);
  }
}

class _Stop implements Exception {
  const _Stop(this.why);

  final ShellySetupStop why;
}
