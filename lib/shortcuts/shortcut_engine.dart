import 'dart:async';
import '../data/database/tables/connections.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant, Locale;

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart'
    show PlatformDispatcher, debugPrint, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/app_l10n.dart';
import '../core/storage/secure_storage.dart';
import '../data/database/daos/connection_dao.dart';
import '../data/database/daos/dashboard_dao.dart';
import '../data/database/daos/scene_dao.dart';
import '../data/database/database.dart';
import '../features/scenes/models/scene.dart';
import '../core/lifecycle/network_watcher.dart';
import '../mqtt/broker_config.dart';
import '../mqtt/client_factory.dart' show probeHome;
import '../mqtt/mqtt_manager.dart';
import '../mqtt/net_switch.dart';
import '../remote/remote_home.dart';
import '../features/devices/device_profile.dart';
import '../features/devices/device_tiles.dart' show z2mBase;
import '../features/discovery/models/z2m_device.dart';
import '../features/scenes/all_shutters.dart';
import '../features/panels/widgets/device_tile_panel.dart'
    show decodeDeviceState;
import '../features/gates/gate_guard.dart';
import 'shortcut_commander.dart';
import 'shortcut_gates.dart';
import '../mqtt/dropped_connection.dart';
import 'shortcut_store.dart';

/// The headless command engine for shortcuts (docs/design/roadmap-post-2.0.md,
/// 2.1 §1): a cached FlutterEngine runs this entrypoint, and the native
/// widget, tile and control code calls it over the `zigdash/shortcuts`
/// channel. It reads the app's databases but never writes them; the state a
/// shortcut shows lives in shared preferences, which the native side reads.
@pragma('vm:entry-point')
void shortcutEngine() {
  WidgetsFlutterBinding.ensureInitialized();
  // When Android freezes the idle app, the broker connection's socket dies
  // and mqtt_client reports it as an uncaught error; the next tap reconnects
  // (ensureConnected). Other errors still surface.
  PlatformDispatcher.instance.onError = ignoreDroppedConnection;
  netLog = debugPrint;
  DartPluginRegistrant.ensureInitialized();
  final engine = ShortcutEngine();
  const channel = MethodChannel('zigdash/shortcuts');
  channel.setMethodCallHandler((call) async {
    final args = Map<String, Object?>.from(call.arguments as Map? ?? {});
    switch (call.method) {
      case 'toggle':
        return jsonEncode(
          await engine.toggle(
            args['connectionId'] as String,
            args['ieee'] as String,
            pickedAsGate: args['pickedAsGate'] == true,
            sinceTapMs: args['sinceTapMs'] as int?,
            from: args['from'] as String? ?? '',
          ),
        );
      case 'cover':
        return jsonEncode(
          await engine.toggle(
            args['connectionId'] as String,
            args['ieee'] as String,
            command: {'state': args['action'] as String},
          ),
        );
      case 'position':
        return jsonEncode(
          await engine.toggle(
            args['connectionId'] as String,
            args['ieee'] as String,
            command: {'position': args['position'] as int},
          ),
        );
      case 'set':
        return jsonEncode(
          await engine.control(
            args['connectionId'] as String,
            args['ieee'] as String,
            on: args['on'] as bool,
            sinceTapMs: args['sinceTapMs'] as int?,
          ),
        );
      case 'level':
        return jsonEncode(
          await engine.control(
            args['connectionId'] as String,
            args['ieee'] as String,
            level: args['level'] as int,
          ),
        );
      case 'watch':
        return jsonEncode(
          await engine.watch(
            args['connectionId'] as String,
            (args['ieees'] as List).cast<String>(),
          ),
        );
      case 'scene':
        return jsonEncode(
          await engine.scene(
            args['connectionId'] as String,
            args['sceneId'] as String,
          ),
        );
    }
    throw MissingPluginException(call.method);
  });
  channel.invokeMethod('ready');
}

/// The broker as the app sees it, the relay login included.
@visibleForTesting
BrokerConfig shortcutBrokerConfig(Connection conn, RemoteHome? relay) =>
    BrokerConfig(
      id: conn.id,
      host: conn.host,
      port: conn.port,
      protocol: conn.protocol,
      username: conn.username,
      keepAliveSeconds: conn.keepAliveSeconds,
      remoteHost: conn.remoteHost,
      transport: transportOf(conn.transport),
      relay: relay,
    );

/// What the cached manager was built from: a change rebuilds it, so adding
/// or removing Remote takes effect at the next tap.
@visibleForTesting
String shortcutManagerKey(
  Connection conn,
  String password,
  RemoteHome? relay,
) => [
  conn.host,
  conn.port,
  conn.protocol.name,
  conn.username,
  conn.keepAliveSeconds,
  conn.remoteHost,
  transportOf(conn.transport).name,
  password,
  relay?.homeId,
  relay?.username,
].join('|');

class ShortcutEngine {
  ShortcutEngine({
    @visibleForTesting Future<AppDatabase>? database,
    @visibleForTesting Future<MqttManager?> Function(String connectionId)?
    manager,
  }) : _db = database,
       _managerOverride = manager;

  Future<AppDatabase>? _db;
  final Future<MqttManager?> Function(String connectionId)? _managerOverride;

  /// The app's database, read-only: the app may be running (and migrating
  /// after an update) at the same time.
  Future<AppDatabase> get _database => _db ??= _openReadOnly();

  static Future<AppDatabase> _openReadOnly() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'zigdash.sqlite'));
    late final AppDatabase db;
    db = AppDatabase.readOnly(
      NativeDatabase(
        file,
        setup: (raw) {
          db.fileVersion = raw.userVersion;
          raw.execute('PRAGMA query_only = ON');
          raw.execute('PRAGMA busy_timeout = 2000');
        },
      ),
    );
    return db;
  }

  /// The shared preferences, re-read: the app writes them from its own
  /// isolate (a device's state, the language), and the plugin's copy here
  /// would otherwise never see it.
  Future<SharedPreferences> get _prefs async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs;
  }

  /// One manager per home, rebuilt when the home's settings, password or
  /// relay login change in the app.
  final _managers = <String, ({String key, MqttManager mgr})>{};

  /// Per home, its gates and gate presses, following the manager they were
  /// opened on.
  final _gates = <String, ShortcutGates>{};

  Future<ShortcutGates> _gatesOf(String connectionId, MqttManager mgr) async {
    final cached = _gates[connectionId];
    if (cached != null && identical(cached.mgr, mgr)) return cached;
    if (cached != null) unawaited(cached.dispose());
    return _gates[connectionId] = ShortcutGates.open(
      prefs: await _prefs,
      connectionId: connectionId,
      mgr: mgr,
    );
  }

  Future<HomeGateGuard> _guard(String connectionId, MqttManager mgr) async =>
      (await _gatesOf(connectionId, mgr)).guard;

  /// Per home, the setup in progress: two quick taps wait for one setup
  /// instead of each creating a manager.
  final _setups = <String, Future<MqttManager?>>{};

  Future<MqttManager?> _manager(String connectionId) {
    final override = _managerOverride;
    if (override != null) return override(connectionId);
    final previous = _setups[connectionId] ?? Future<MqttManager?>.value();
    final next = previous
        .catchError((Object _) => null)
        .then((_) => _setUp(connectionId));
    _setups[connectionId] = next;
    return next;
  }

  Future<MqttManager?> _setUp(String connectionId) async {
    final db = await _database;
    final conn = await ConnectionDao(db).getById(connectionId);
    if (conn == null) return null;
    final password = await createSecureStore().readPassword(connectionId) ?? '';
    // Away from home a widget, tile or NFC tag goes through the relay too.
    RemoteHome? relay;
    if (!netSwitchOld) {
      try {
        relay = await createRemoteHomeStore().read(connectionId);
      } catch (_) {}
    }
    final key = shortcutManagerKey(conn, password, relay);
    final cached = _managers[connectionId];
    final MqttManager mgr;
    if (cached != null && cached.key == key) {
      mgr = cached.mgr;
    } else {
      unawaited(cached?.mgr.dispose()); // settings changed: stop the old one
      mgr = MqttManager(
        config: shortcutBrokerConfig(conn, relay),
        password: password,
        homeProbe: relay == null ? null : probeHome,
      );
      _managers[connectionId] = (key: key, mgr: mgr);
    }
    // Every tap: the attempt is planned for the network the phone is on,
    // and one that changed since the last tap is handled as a change.
    final network = netSwitchOld ? null : await readNetworkKind();
    if (network != null) mgr.noteNetwork(network);
    return mgr;
  }

  Future<ShortcutDevice?> _device(String connectionId, String ieee) async =>
      resolveShortcutDevice(await _database, connectionId, ieee);

  Future<ShortcutCommander> _commander() async {
    final code = (await _prefs).getString('locale');
    return ShortcutCommander(
      l10n: appL10n(code == null || code.isEmpty ? null : Locale(code)),
    );
  }

  /// Switches device [ieee] (a plain toggle, or [command]). A gate is never
  /// switched: only a hub-checked press opens it (gate-press.md §3.5,
  /// ShortcutGates). [pickedAsGate]: the shortcut was picked as the
  /// device's gate. [sinceTapMs]: the time since the tap when the call
  /// left the native side; [from] the surface, for the gate_press event.
  Future<Map<String, Object?>> toggle(
    String connectionId,
    String ieee, {
    Map<String, Object?>? command,
    bool pickedAsGate = false,
    int? sinceTapMs,
    String from = '',
  }) async {
    final sw = Stopwatch()..start();
    final device = await _device(connectionId, ieee);
    final tDevice = sw.elapsedMilliseconds;
    final mgr = await _manager(connectionId);
    final tManager = sw.elapsedMilliseconds;
    if (device == null || mgr == null) return {'outcome': 'removed'};
    // The broker is reached inside, while the gate list and the press
    // answers subscribe, so the verdict rests on the hub's list, not only
    // on this phone's cache.
    final gate = await (await _gatesOf(connectionId, mgr)).toggle(
      ieee: ieee,
      command: command,
      toggleKey: device.profile.switches.firstOrNull?.property,
      pickedAsGate: pickedAsGate,
      reach: () async => (await _commander()).reach(mgr),
      from: from,
      cold: !mgr.isConnected,
      sinceTap: sinceTapMs == null
          ? null
          : () => Duration(milliseconds: sinceTapMs) + sw.elapsed,
    );
    if (gate != null) return gate;
    final prefs = await _prefs;
    final key = shortcutStateKey(connectionId, ieee);
    final last = _decode(prefs.getString(key));
    final result = await (await _commander()).toggle(
      mgr,
      device,
      lastPayload: last['payload'] as String?,
      lastAt: last['at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(last['at'] as int)
          : null,
      command: command,
    );
    if (result.outcome == ShortcutOutcome.confirmed) {
      await prefs.setString(key, jsonEncode(result.toJson()));
      // A shutter is confirmed when its motor starts; follow it to the end
      // so the shortcut shows it moving and where it stops.
      if (device.profile.deviceClass == DeviceClass.cover) {
        _follow(mgr, device, key, await _commander());
      }
    } else if (result.outcome == ShortcutOutcome.unconfirmed &&
        command == null &&
        device.profile.deviceClass == DeviceClass.cover) {
      // The shutter didn't move: it was most likely already there (moved by
      // a wall switch or an automation while the app was closed). Record
      // that, so the next tap goes the other way.
      final target = ShortcutCommander.commandFor(
        device,
        last['payload'] as String?,
      )['state'];
      final assumed = (await _commander()).describe(
        device,
        jsonEncode({'state': target}),
        DateTime.now(),
      );
      await prefs.setString(key, jsonEncode(assumed.toJson()));
    }
    return {
      ...result.toJson(),
      // Where the time went, for the debug log (ms since the call).
      'timing': {
        'device': tDevice,
        'manager': tManager,
        'done': sw.elapsedMilliseconds,
      },
    };
  }

  /// Device Controls: switch [ieee] [on] or off, or set its [level]
  /// (a shutter's position, a light's brightness). A Device Control is
  /// never picked as a gate: its "on" is the device's first switch ON (a
  /// press only when that is the gate's own switch), never a toggle.
  Future<Map<String, Object?>> control(
    String connectionId,
    String ieee, {
    bool? on,
    int? level,
    int? sinceTapMs,
  }) async {
    final sw = Stopwatch()..start();
    final device = await _device(connectionId, ieee);
    if (device == null) return {'outcome': 'removed'};
    if (on == true &&
        device.profile.switches.isEmpty &&
        device.profile.deviceClass != DeviceClass.cover) {
      // No switch to turn on: a gate controller's trigger is its press,
      // anything else has nothing to do.
      final mgr = await _manager(connectionId);
      if (mgr == null) return {'outcome': 'removed'};
      return await (await _gatesOf(connectionId, mgr)).toggle(
            ieee: ieee,
            command: null,
            toggleKey: null,
            pickedAsGate: false,
            reach: () async => (await _commander()).reach(mgr),
            from: 'controls',
            cold: !mgr.isConnected,
            sinceTap: sinceTapMs == null
                ? null
                : () => Duration(milliseconds: sinceTapMs) + sw.elapsed,
          ) ??
          {'outcome': 'removed'};
    }
    final command = on != null
        ? ShortcutCommander.switchTo(device, on: on)
        : ShortcutCommander.levelTo(device, level ?? 0);
    if (command == null) return {'outcome': 'removed'};
    return toggle(
      connectionId,
      ieee,
      command: command,
      sinceTapMs: sinceTapMs == null
          ? null
          : sinceTapMs + sw.elapsedMilliseconds,
      from: 'controls',
    );
  }

  /// Device Controls or the shutter pop-up opened: asks [ieees] for their
  /// state and writes what they report for [within], so the controls show
  /// the current state. Gentle on the hub: one small request at a time,
  /// [spacing] apart, and none for a device that reported in the last
  /// [freshFor] or that isn't asked at all (sensors).
  Future<Map<String, Object?>> watch(
    String connectionId,
    List<String> ieees, {
    Duration within = const Duration(seconds: 30),
    Duration spacing = const Duration(milliseconds: 400),
    Duration freshFor = const Duration(minutes: 1),
  }) async {
    final mgr = await _manager(connectionId);
    if (mgr == null) return {'outcome': 'removed'};
    final commander = await _commander();
    if (!await commander.reach(mgr)) return {'outcome': 'unreachable'};
    final prefs = await _prefs;
    var asked = 0;
    for (final ieee in ieees) {
      final d = await _device(connectionId, ieee);
      if (d == null) continue;
      final key = shortcutStateKey(connectionId, ieee);
      final sub = mgr.subscribe(d.subscribeTopic).listen((m) {
        if (m.payload.isEmpty) return;
        prefs.setString(
          key,
          jsonEncode(commander.describe(d, m.payload, m.receivedAt).toJson()),
        );
      });
      Timer(within, () {
        sub.cancel();
        mgr.unsubscribe(d.subscribeTopic);
      });
      final get = ShortcutCommander.stateRequest(d);
      final at = _decode(prefs.getString(key))['at'];
      final fresh =
          at is int &&
          DateTime.now()
                  .difference(DateTime.fromMillisecondsSinceEpoch(at))
                  .compareTo(freshFor) <
              0;
      if (get == null || fresh) continue;
      if (asked++ > 0) await Future<void>.delayed(spacing);
      mgr.publish('${d.subscribeTopic}/get', jsonEncode(get), '');
    }
    return {'outcome': 'sent', 'asked': asked};
  }

  /// Writes [d]'s state as it reports it, until its motor stops or after
  /// [limit]; the native tile and widget redraw on each write.
  void _follow(
    MqttManager mgr,
    ShortcutDevice d,
    String key,
    ShortcutCommander commander, {
    Duration limit = const Duration(seconds: 45),
  }) {
    late final StreamSubscription<MqttRxMessage> sub;
    Timer? stop;
    void end() {
      stop?.cancel();
      sub.cancel();
      mgr.unsubscribe(d.subscribeTopic);
    }

    final since = DateTime.now();
    sub = mgr.subscribe(d.subscribeTopic).listen((m) async {
      // The subscription first replays the last message, from before the
      // tap; its "Stop" would end the follow at once.
      if (m.payload.isEmpty || m.receivedAt.isBefore(since)) return;
      final r = commander.describe(d, m.payload, m.receivedAt);
      (await _prefs).setString(key, jsonEncode(r.toJson()));
      final motor = decodeDeviceState(m.payload)['motor_run_status'];
      if (motor is String && motor.toUpperCase() == 'STOP') end();
    });
    stop = Timer(limit, end);
  }

  Future<Map<String, Object?>> scene(
    String connectionId,
    String sceneId,
  ) async {
    final mgr = await _manager(connectionId);
    if (mgr == null) return {'outcome': 'removed'};
    final commander = await _commander();
    final List<SceneAction> actions;
    final command = allShuttersCommand(sceneId);
    if (command != null) {
      // A built-in "All shutters" scene: the Home's covers right now, from
      // the bridge's retained device list, once the broker is reached (a
      // fresh engine is still connecting when the tap arrives).
      if (!await commander.reach(mgr)) {
        return {'outcome': ShortcutOutcome.unreachable.name};
      }
      actions = await _shutterActions(connectionId, command, mgr);
      if (actions.isEmpty) return {'outcome': ShortcutOutcome.unreachable.name};
    } else {
      final scene = await SceneDao(await _database).getById(sceneId);
      if (scene == null) return {'outcome': 'removed'};
      actions = SceneAction.decodeList(scene.actions);
    }
    // A scene never presses a gate (§3.3), decided on the hub's list.
    if (!await commander.reach(mgr)) {
      return {'outcome': ShortcutOutcome.unreachable.name};
    }
    final runnable = await (await _guard(
      connectionId,
      mgr,
    )).sceneActions(actions, base: await _homeBase(connectionId));
    final prefs = await _prefs;
    // A scene's widget shows its last run like a device's state: "Sent",
    // then "Confirmed" once every device answered.
    final key = shortcutStateKey(connectionId, sceneId);
    Future<void> say(String line) => prefs.setString(
      key,
      jsonEncode({'line': line, 'at': DateTime.now().millisecondsSinceEpoch}),
    );
    final outcome = await commander.runScene(
      mgr,
      runnable,
      onSent: () => say(commander.l10n.shortcutSceneSent),
      // Own tiles off the base aren't waited for (3.8.7).
      base: await _homeBase(connectionId),
    );
    if (outcome == ShortcutOutcome.confirmed) {
      await say(commander.l10n.shortcutSceneConfirmed);
    }
    return {
      'outcome': outcome.name,
      // Gate actions left out (§3.3).
      'skipped': actions.length - runnable.length,
    };
  }

  /// The Home's Zigbee2MQTT base topic, as the app derives it: the one set
  /// in Settings, else from the first dashboard's prefix.
  Future<String> _homeBase(String connectionId) async {
    final db = await _database;
    final conn = await ConnectionDao(db).getById(connectionId);
    final first = (await DashboardDao(
      db,
    ).getByConnection(connectionId)).firstOrNull;
    return z2mBase(first?.topicPrefix, homeBase: conn?.z2mBaseTopic);
  }

  /// [command] for every included shutter of the Home, or empty when the
  /// bridge's device list does not arrive within [shutterListTimeout].
  Future<List<SceneAction>> _shutterActions(
    String connectionId,
    ShutterCommand command,
    MqttManager mgr,
  ) async {
    final base = await _homeBase(connectionId);
    final topic = '$base/bridge/devices';
    List<Z2mDevice> devices;
    try {
      final first = await mgr
          .subscribe(topic)
          .firstWhere((m) => m.payload.isNotEmpty)
          .timeout(shutterListTimeout);
      devices = parseBridgeDevices(first.payload);
    } catch (_) {
      devices = const [];
    } finally {
      mgr.unsubscribe(topic);
    }
    final excluded = excludedShutters(await _prefs, connectionId);
    return shutterActions(command, base, devices, excluded);
  }

  static Map<String, Object?> _decode(String? raw) {
    if (raw == null) return const {};
    try {
      return Map<String, Object?>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const {};
    }
  }
}
