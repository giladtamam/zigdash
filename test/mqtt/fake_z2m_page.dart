// A stand-in for Zigbee2MQTT's page (lib/extension/frontend.ts) with a
// bridge, an extension slot for ZigDash Engine and a broker behind it, for
// the page-door tests (docs/design/plus-all-z2m.md, stage 2).
//
// As the real page does (hub/test/z2m/zigdash-page.body.ts):
//  - at connect it replays every kept message under the base topic, before
//    it handles a frame from that client;
//  - a frame `{topic, payload}` is handled as a message on `<base>/<topic>`
//    by the bridge and the extensions, and is never published;
//  - everything published under `<base>/` reaches every page client as
//    `{topic (without the base), payload (parsed JSON)}`;
//  - the Engine's out frames are announced on `<base>/bridge/zigdash/out`:
//    to every client, never kept, never on the broker.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';
import 'package:zigdash/data/database/tables/connections.dart';

/// An Engine that knows the page door, as the test's source text.
String doorEngineSource(String version) =>
    "const ENGINE_VERSION = '$version';\n// PAGE-DOOR\n";

/// An Engine from before the door.
String oldEngineSource(String version) => "const ENGINE_VERSION = '$version';\n";

class FakeZ2mPage {
  FakeZ2mPage({
    this.base = 'zigbee2mqtt',
    this.version = '2.14.4',
    this.externalJs = true,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    _boot();
  }

  final String base;
  String version;
  bool externalJs;
  final DateTime Function() now;

  /// Zigbee2MQTT's kept messages under the base topic, without the base.
  final kept = <String, Object?>{};

  /// The home's broker: retained messages by full topic.
  final broker = <String, String>{};

  /// How far the hub's clock is from the phone's.
  Duration hubClockOff = Duration.zero;

  /// Zigbee2MQTT's link to the broker is up.
  bool brokerUp = true;

  /// How long the broker takes to hand a row the Engine published back to
  /// it (the echo its `ok` waits for). Zero: within the same turn; on a
  /// real hub a few milliseconds, and the Engine waits up to 3 s.
  Duration echoTakes = Duration.zero;

  /// The broker hands back what the Engine publishes (false: it takes the
  /// publish and nothing returns, which the Engine answers `err: broker`
  /// after 3 s).
  bool brokerEchoes = true;

  /// How long after an Engine starts the broker's kept rows reach it. Zero:
  /// before any frame of a client is handled, so a hello gets them all. On
  /// a real hub a hello sent right after an install can beat them: the
  /// snapshot then holds only the Engine's own report, and the rows follow
  /// as live frames.
  Duration keptRowsTake = Duration.zero;

  /// Every History get the Engine took, in order: its day topics.
  final gets = <List<String>>[];

  /// How long a get holds its broker connection before it ends (on a real
  /// hub 300 ms after the last record, 1.5 s when a day has none). Zero:
  /// within the same turn. Two run at a time, 16 more wait, as on the hub.
  Duration getTakes = Duration.zero;

  /// A get ends (false: its records come and then nothing, not even `err`).
  bool getEnds = true;

  /// Says which gets lose their broker connection after their records:
  /// they end in `err: broker`. Asked with the get's place (0 is the
  /// first) and its topics.
  bool Function(int nth, List<String> topics)? getFails;

  /// Saved extensions, by name.
  final extensions = <String, String>{};

  /// The loaded Engine, when one is saved and add-ons are allowed.
  FakeEngine? engine;

  /// The page takes connections (false while Zigbee2MQTT restarts).
  bool up = true;

  /// A restart says `offline` before it closes the sockets. The real one
  /// does, but the page often closes before it is read.
  bool offlineBeforeRestart = false;

  /// How long a restart keeps the page away.
  Duration restartTakes = const Duration(seconds: 2);

  /// An extension save is answered (false: never, as when add-ons are
  /// blocked).
  bool answersSave = true;

  /// An extension save is answered with an error, and nothing is saved.
  bool refusesSave = false;

  /// Called with every Engine the page loads (to set how it answers).
  void Function(FakeEngine engine)? onEngine;

  final clients = <FakePageClient>[];

  /// Every frame the page got from any client: (topic, payload).
  final received = <(String, Object?)>[];

  void _boot() {
    kept['bridge/state'] = {'state': 'online'};
    kept['bridge/info'] = _info();
    if (externalJs) {
      kept['bridge/extensions'] = _extensionList();
    } else {
      kept.remove('bridge/extensions');
    }
    kept['bridge/devices'] = <Object?>[];
    engine = null;
    final code = extensions[engineExtensionName];
    if (externalJs && code != null) _load(code);
  }

  void _load(String code) {
    final e = engine = FakeEngine(this, code);
    onEngine?.call(e);
    e.start();
  }

  Map<String, Object?> _info() => {
    'version': version,
    'config': {
      'mqtt': {'base_topic': base},
      'advanced': {'enable_external_js': externalJs},
    },
  };

  List<Object?> _extensionList() => [
    for (final e in extensions.entries) {'name': e.key, 'code': e.value},
  ];

  /// After [version] or [externalJs] was set by hand, before anyone
  /// connects: what Zigbee2MQTT keeps says so.
  void refresh() => _boot();

  /// Puts an Engine on the hub as if saved earlier, before anyone
  /// connects.
  void install(String code) {
    extensions[engineExtensionName] = code;
    _boot();
  }

  /// The app's side of a new page socket.
  Future<PageSocket> connect(Uri uri) async {
    if (!up) throw const SocketException('connection refused');
    final client = FakePageClient._(this);
    clients.add(client);
    for (final e in kept.entries.toList()) {
      client._toApp(e.key, e.value);
    }
    return client;
  }

  /// The same page behind a real WebSocket on the loopback.
  Future<HttpServer> serve() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      if (req.uri.path != '/api' ||
          !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final ws = await WebSocketTransformer.upgrade(req);
      final client = await connect(req.uri) as FakePageClient;
      client.frames.listen((f) => ws.add(f as String), onDone: ws.close);
      ws.listen((f) => client.add(f as String), onDone: client.close);
    });
    return server;
  }

  /// A manager for a page home on this page.
  MqttManager manager({String id = 'page-home', DateTime Function()? clock}) =>
      MqttManager(
        config: BrokerConfig(
          id: id,
          host: 'hub.test',
          port: 8080,
          protocol: MqttProtocol.ws,
          transport: ConnectionTransport.z2mPage,
        ),
        password: '',
        clientIdOverride: 'zd-test',
        now: clock ?? now,
        clientFactory: (config, clientId, {host}) => Z2mFrontendClient(
          Uri(scheme: 'ws', host: 'hub.test', port: 8080, path: '/api'),
          clientId,
          connector: connect,
        ),
        watchCert: (mc.MqttClient _, BrokerConfig _, void Function() _) {},
      );

  /// Published by Zigbee2MQTT under its base topic: every client gets it.
  void publish(String topic, Object? payload, {bool retain = false}) {
    if (retain) kept[topic] = payload;
    for (final c in clients.toList()) {
      c._toApp(topic, payload);
    }
  }

  /// Announced on the event bus only (the Engine's out frames): every
  /// client, never kept.
  void announce(String topic, Object? payload) {
    for (final c in clients.toList()) {
      c._toApp(topic, payload);
    }
  }

  /// Someone writes to the home's broker directly (a phone on the broker).
  void brokerWrite(String topic, String payload) {
    if (payload.isEmpty) {
      broker.remove(topic);
    } else {
      broker[topic] = payload;
    }
    try {
      engine?.onBroker(topic, payload);
    } catch (_) {
      // Counted by the Engine's guard.
    }
  }

  void _onFrame(FakePageClient from, String topic, Object? payload) {
    received.add((topic, payload));
    final body = payload is Map ? payload.cast<String, Object?>() : null;
    final tx = body?['transaction'];
    void respond(String name, {String? error}) => publish(
      'bridge/response/$name',
      {
        'data': <String, Object?>{},
        'status': error == null ? 'ok' : 'error',
        if (error != null) 'error': error,
        if (tx != null) 'transaction': tx,
      },
    );
    switch (topic) {
      case 'bridge/request/extension/save':
        if (!answersSave || !externalJs) return;
        if (refusesSave) return respond('extension/save', error: 'refused');
        extensions['${body!['name']}'] = '${body['code']}';
        if (body['name'] == engineExtensionName) {
          engine?.stop();
          _load('${body['code']}');
        }
        publish('bridge/extensions', _extensionList(), retain: true);
        respond('extension/save');
      case 'bridge/request/extension/remove':
        extensions.remove('${body!['name']}');
        if (body['name'] == engineExtensionName) {
          engine?.stop();
          engine = null;
        }
        publish('bridge/extensions', _extensionList(), retain: true);
        respond('extension/remove');
      case 'bridge/request/options':
        final advanced = ((body!['options'] as Map?)?['advanced'] as Map?);
        if (advanced?['enable_external_js'] == true) externalJs = true;
        kept['bridge/info'] = _info();
        respond('options');
      case 'bridge/request/restart':
        respond('restart');
        restart();
      case 'bridge/request/health_check':
        respond('health_check');
      case 'zigdash/in':
        engine?.onIn(body ?? const {});
    }
  }

  /// Zigbee2MQTT restarts: every socket closes, and the page is back after
  /// [restartTakes].
  void restart() {
    if (offlineBeforeRestart) publish('bridge/state', {'state': 'offline'});
    up = false;
    engine?.stop();
    engine = null;
    dropClients();
    Timer(restartTakes, () {
      up = true;
      _boot();
    });
  }

  /// Every socket closes (a network blip); the page stays up.
  void dropClients() {
    for (final c in clients.toList()) {
      c._closeFromPage();
    }
    clients.clear();
  }
}

class FakePageClient implements PageSocket {
  FakePageClient._(this._page);
  final FakeZ2mPage _page;
  final _frames = StreamController<Object?>();
  var _open = true;

  @override
  Stream<Object?> get frames => _frames.stream;

  @override
  int? closeCode;

  void _toApp(String topic, Object? payload) {
    if (_open) _frames.add(jsonEncode({'topic': topic, 'payload': payload}));
  }

  /// A frame from the app: handled after what the page already sent.
  @override
  void add(String text) {
    if (!_open) return;
    scheduleMicrotask(() {
      if (!_open) return;
      final frame = (jsonDecode(text) as Map).cast<String, Object?>();
      _page._onFrame(this, '${frame['topic']}', frame['payload']);
    });
  }

  @override
  Future<void> close() async {
    if (!_open) return;
    _open = false;
    _page.clients.remove(this);
    unawaited(_frames.close());
  }

  void _closeFromPage() {
    if (!_open) return;
    _open = false;
    unawaited(_frames.close());
  }
}

/// ZigDash Engine as the page sees it: the door of hub/src/door.js for an
/// Engine that has one, silence on `zigdash/in` for one that doesn't. Kept
/// equal to door.js (proved against the real one by
/// page_door_real_z2m_test.dart). Simpler than the real Engine in one
/// place: every rule that is a JSON object counts as loaded.
class FakeEngine {
  FakeEngine(this._page, this.code)
    : version = bundledEngineVersion(code) ?? '0.0.0',
      door = code.contains('PAGE-DOOR');

  final FakeZ2mPage _page;
  final String code;
  final String version;

  /// This Engine answers on the page.
  final bool door;

  bool stoppedSelf = false;
  var _running = false;

  /// The History flow records here (its beat is `online`, and `offline` is
  /// said at stop).
  bool historyActive = false;

  /// In frames are answered (false: never, not even `err`: a Zigbee2MQTT
  /// that hangs. A working Engine always answers an in frame).
  bool answersOk = true;

  /// Hellos are answered.
  bool answersHello = true;

  /// What `zigdash/remote/set` brought, never published.
  final remoteSets = <String>[];

  /// Every in frame the Engine handled.
  final handled = <Map<String, Object?>>[];

  /// The last payload of each snapshot row.
  final doorCache = <String, String>{};

  /// The rules the Engine holds.
  final _loaded = <String>{};

  /// Broker rows waiting to come back: (id, topic, payload).
  final _echoes = <({String id, String topic, String payload, Timer timer})>[];
  final _timers = <Timer>[];

  static const _state = 'zigdash/automations/state';
  static const _rules = 'zigdash/automations/rules/';
  static const _echoWait = Duration(seconds: 3);
  static const _getMax = 64;

  /// The Engine's own report at once; the broker's kept rows follow with
  /// its subscribe, each through the handler (a live frame for each).
  void start() {
    _running = true;
    heartbeat();
    void kept() {
      if (!_running) return;
      for (final e in _page.broker.entries.toList()) {
        // The Engine's last report from before this start is not a row.
        if (e.key == _state) continue;
        // Nor the recorder's beat from before it.
        if (e.key == 'zigdash/history/bridge/state') continue;
        if (_snapshotRow(e.key) || e.key == 'zigdash/automations/control') {
          try {
            onBroker(e.key, e.value);
          } catch (_) {
            // Counted by the Engine's guard; the next row still comes.
          }
        }
      }
    }

    if (_page.keptRowsTake == Duration.zero) {
      scheduleMicrotask(kept);
    } else {
      _timers.add(Timer(_page.keptRowsTake, kept));
    }
  }

  /// At stop the Engine says its recorder is offline (when it records) and
  /// clears its report, both as live frames. Nothing waiting is answered.
  void stop() {
    if (!_running) return;
    for (final e in _echoes) {
      e.timer.cancel();
    }
    _echoes.clear();
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    if (historyActive) _live('zigdash/history/bridge/state', 'offline');
    _getsRunning = 0;
    _getsWaiting.clear();
    _page.broker.remove(_state);
    _live(_state, '');
    _running = false;
    doorCache.clear();
    _loaded.clear();
  }

  static final _ruleTopic = RegExp(r'^zigdash/automations/rules/[A-Za-z0-9_-]+$');
  static final _dayTopic = RegExp(
    r'^zigdash/history/(?!bridge/|tally/)[^/+#\u0000]+/[^/+#\u0000]+/\d{4}-\d{2}-\d{2}$',
  );

  static bool _isObject(String text) {
    try {
      return jsonDecode(text) is Map;
    } catch (_) {
      return false;
    }
  }

  bool _snapshotRow(String topic) =>
      _ruleTopic.hasMatch(topic) ||
      topic == _state ||
      topic == 'zigdash/automations/meta' ||
      topic == 'zigdash/automations/recent' ||
      topic == 'zigdash/history/config' ||
      topic == 'zigdash/history/bridge/state';

  /// 'B': published on the broker; 'P': to the handler only; null: refused.
  String? _inRow(String topic) {
    if (_ruleTopic.hasMatch(topic)) return 'B';
    return switch (topic) {
      'zigdash/automations/meta' ||
      'zigdash/automations/control' ||
      'zigdash/history/config' => 'B',
      'zigdash/remote/set' => 'P',
      _ => null,
    };
  }

  int get rulesLoaded => _loaded.length;

  /// The Engine's report, every 30 s on a real hub.
  void heartbeat() {
    if (!_running) return;
    final report = jsonEncode({
      'engine': version,
      'running_on': 'hub',
      'rules_loaded': rulesLoaded,
      'rules_unknown': <String>[],
      'stopped_self': stoppedSelf,
      'at': _page.now().add(_page.hubClockOff).toUtc().toIso8601String(),
    });
    _page.broker[_state] = report;
    _live(_state, report);
  }

  void _out(Map<String, Object?> frame) {
    if (door) _page.announce('bridge/zigdash/out', frame);
  }

  void _live(String topic, String payload) {
    if (!_snapshotRow(topic)) return;
    if (payload.isEmpty) {
      doorCache.remove(topic);
    } else {
      doorCache[topic] = payload;
    }
    _out({'t': topic, 'p': payload, 'r': false});
  }

  /// A message that came from the broker to the Engine's handler. Throws
  /// where the real handler does: a rule, meta or control that is not JSON.
  void onBroker(String topic, String payload) {
    if (!_running) return;
    // A row this Engine published through the door, coming back: answered
    // once the handler has run, `err` when it threw.
    final at = _echoes.indexWhere((e) => e.topic == topic && e.payload == payload);
    if (at >= 0) {
      final echo = _echoes.removeAt(at);
      echo.timer.cancel();
      try {
        _handle(topic, payload);
      } catch (_) {
        if (answersOk) _out({'id': echo.id, 'err': 'frame'});
        rethrow;
      }
      if (answersOk) _out({'id': echo.id, 'ok': 1});
      return;
    }
    _handle(topic, payload);
  }

  void _handle(String topic, String payload) {
    if (topic == 'zigdash/automations/control') {
      final cmd = payload.isEmpty ? null : (jsonDecode(payload) as Map)['cmd'];
      if (cmd == 'start') {
        stoppedSelf = false;
        heartbeat();
      }
      return;
    }
    if (topic.startsWith(_rules)) {
      _live(topic, payload);
      final id = topic.substring(_rules.length);
      if (payload.isEmpty) {
        _loaded.remove(id);
      } else {
        jsonDecode(payload);
        _loaded.add(id);
      }
      heartbeat();
      return;
    }
    _live(topic, payload);
    if (topic == 'zigdash/automations/meta' && payload.isNotEmpty) jsonDecode(payload);
  }

  void onIn(Map<String, Object?> frame) {
    if (!_running || !door) return;
    final id = frame['id'];
    // Without an id there is nobody to answer.
    if (id is! String || id.isEmpty || id.length > 64) return;
    handled.add(frame);
    if (frame.containsKey('hello')) {
      if (!answersHello) return;
      for (final e in doorCache.entries.toList()) {
        _out({'t': e.key, 'p': e.value, 'r': true, 'id': id});
      }
      _out({'id': id, 'ack': 1, 'engine': version});
      return;
    }
    if (frame.containsKey('get')) return _get(id, frame['get']);
    void answer(Map<String, Object?> a) {
      if (answersOk) _out({'id': id, ...a});
    }

    final topic = frame['t'];
    final payload = frame['p'];
    if (!frame.containsKey('t')) return answer({'err': 'frame'});
    final row = topic is String ? _inRow(topic) : null;
    if (topic is! String || row == null) return answer({'err': 'topic'});
    if (payload is! String) return answer({'err': 'frame'});
    if (utf8.encode(payload).length > 64 * 1024) return answer({'err': 'size'});
    if (row == 'P') {
      // Straight to the handler, never published. `ok` even when the login
      // lacks fields; `err` when the handler cannot read it.
      try {
        if (payload.isNotEmpty) jsonDecode(payload);
      } catch (_) {
        return answer({'err': 'frame'});
      }
      remoteSets.add(payload);
      return answer({'ok': 1});
    }
    // Every broker row is a JSON object, or empty for a delete.
    if (payload.isNotEmpty && !_isObject(payload)) return answer({'err': 'frame'});
    if (!_page.brokerUp) return answer({'err': 'broker'});
    // Published at the real topic, heard back through Zigbee2MQTT's own
    // subscription (the echo), then answered; `err: broker` when it has not
    // come back in 3 s.
    late final ({String id, String topic, String payload, Timer timer}) echo;
    echo = (
      id: id,
      topic: topic,
      payload: payload,
      timer: Timer(_echoWait, () {
        if (_echoes.remove(echo)) answer({'err': 'broker'});
      }),
    );
    _echoes.add(echo);
    if (!_page.brokerEchoes) return;
    void back() {
      if (!_running || !_echoes.contains(echo)) return;
      if (frame['r'] == true) {
        if (payload.isEmpty) {
          _page.broker.remove(topic);
        } else {
          _page.broker[topic] = payload;
        }
      }
      try {
        onBroker(topic, payload);
      } catch (_) {
        // Counted by the Engine's guard.
      }
    }

    if (_page.echoTakes == Duration.zero) {
      back();
    } else {
      _timers.add(Timer(_page.echoTakes, back));
    }
  }

  /// History's get: the kept day records of the asked topics, then `done`.
  void _get(String id, Object? topics) {
    void answer(Map<String, Object?> a) {
      if (answersOk) _out({'id': id, ...a});
    }

    if (topics is! List || topics.isEmpty) return answer({'err': 'frame'});
    if (topics.length > _getMax) return answer({'err': 'size'});
    if (topics.any((t) => t is! String || !_dayTopic.hasMatch(t))) return answer({'err': 'topic'});
    final want = topics.cast<String>().toSet().toList();
    void run() {
      final nth = _page.gets.length;
      _page.gets.add(want);
      _getsRunning++;
      void end() {
        if (!_running) return;
        _getsRunning--;
        if (!_page.brokerUp) {
          answer({'err': 'broker'});
        } else {
          for (final t in want) {
            final record = _page.broker[t];
            if (record != null && answersOk) _out({'t': t, 'p': record, 'r': true, 'id': id});
          }
          if (_page.getFails?.call(nth, want) ?? false) {
            answer({'err': 'broker'});
          } else if (_page.getEnds) {
            answer({'done': 1});
          }
        }
        if (_getsWaiting.isNotEmpty && _getsRunning < 2) _getsWaiting.removeAt(0)();
      }

      if (_page.getTakes == Duration.zero) {
        end();
      } else {
        _timers.add(Timer(_page.getTakes, end));
      }
    }

    if (_getsRunning < 2) return run();
    if (_getsWaiting.length >= 16) return answer({'err': 'broker'});
    _getsWaiting.add(run);
  }

  var _getsRunning = 0;
  final _getsWaiting = <void Function()>[];
}
