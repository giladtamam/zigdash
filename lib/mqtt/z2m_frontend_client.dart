// A Home reached through Zigbee2MQTT's page instead of its MQTT broker.
//
// Looks like an mqtt_client [mc.MqttClient] to MqttManager, but speaks the
// Zigbee2MQTT frontend protocol: ws://host:8080/api(?token=…), where every
// frame is {"topic": "<topic without base topic>", "payload": <JSON>}. On
// connect Zigbee2MQTT sends its retained bridge topics and every device's
// state, then live updates; frames we send are handled as if published to
// "<base>/<topic>" on MQTT (lib/extension/frontend.ts).
//
// ZigDash Engine's own topics (`zigdash/…`) go through the page door
// (page_door.dart, docs/design/plus-all-z2m.md §1): in frames on
// `zigdash/in`, out frames on `bridge/zigdash/out`.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;

import 'page_door.dart';

/// The page's socket, as little of it as the client needs, so a test can
/// stand in for Zigbee2MQTT without one.
abstract interface class PageSocket {
  /// Text frames; done when the socket closes.
  Stream<Object?> get frames;
  void add(String text);
  Future<void> close();

  /// Why the page closed it (4401: a wrong or missing token).
  int? get closeCode;
}

typedef PageSocketConnector = Future<PageSocket> Function(Uri uri);

class _IoPageSocket implements PageSocket {
  _IoPageSocket(this._ws);
  final WebSocket _ws;

  @override
  Stream<Object?> get frames => _ws;
  @override
  void add(String text) => _ws.add(text);
  @override
  Future<void> close() => _ws.close();
  @override
  int? get closeCode => _ws.closeCode;
}

Future<PageSocket> _connectIo(Uri uri) async =>
    _IoPageSocket(await WebSocket.connect(uri.toString()));

class Z2mFrontendClient extends mc.MqttClient implements PageDoorLink {
  Z2mFrontendClient(
    this.uri,
    String clientId, {
    PageSocketConnector? connector,
    Duration helloWait = const Duration(seconds: 5),
  }) : _connector = connector ?? _connectIo,
       super(uri.host, clientId) {
    _door = PageDoor(
      sendIn: (frame) => _socket?.add(
        jsonEncode({'topic': PageDoorTopics.inFrame, 'payload': frame}),
      ),
      deliver: _emit,
      acked: (filter) => onSubscribed?.call(filter),
      refused: (filter) => onSubscribeFail?.call(filter),
      helloWait: helloWait,
    );
  }

  /// ws://host:port/api, with ?token= when the frontend has an auth_token.
  final Uri uri;
  final PageSocketConnector _connector;
  late final PageDoor _door;

  @override
  PageDoorState get doorState => _door.doorState;
  @override
  Stream<PageDoorState> get doorState$ => _door.doorState$;
  @override
  String? get engineVersion => _door.engineVersion;
  @override
  void rehello() => _door.rehello();
  @override
  Future<bool> send(
    String topic,
    String payload, {
    bool retain = false,
    Duration? within,
  }) => _door.send(topic, payload, retain: retain, within: within);

  PageSocket? _socket;
  final _status = mc.MqttClientConnectionStatus();

  /// Single-subscription, so it buffers: Zigbee2MQTT sends the bridge topics
  /// and device states once, right after the socket opens, before
  /// MqttManager starts listening (it listens after connect returns).
  final _updates =
      StreamController<List<mc.MqttReceivedMessage<mc.MqttMessage>>>(
        // A cancel future of its own zone: the manager awaits it when the
        // next connection takes over.
        onCancel: () => Future<void>.value(),
      );

  /// Zigbee2MQTT strips its base topic from frames; we add it back so the
  /// app sees the same topics as over MQTT. Read from bridge/info; frames
  /// that arrive before it are held back.
  String? _base;
  final _held = <(Map<String, Object?>, bool)>[];

  /// Spike counters: what could not be expressed over the frontend.
  int droppedPublishes = 0;
  int heldFrames = 0;

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      _updates.stream;

  @override
  Stream<mc.MqttPublishMessage>? get published => null;

  @override
  void logging({required bool on, bool logPayloads = true}) {}

  @override
  Future<mc.MqttClientConnectionStatus?> connect([
    String? username,
    String? password,
  ]) async {
    final attempt = ++_attempt;
    _status.state = mc.MqttConnectionState.connecting;
    try {
      final target = password == null || password.isEmpty
          ? uri
          : uri.replace(queryParameters: {'token': password});
      final socket = await _connector(
        target,
      ).timeout(Duration(milliseconds: connectTimeoutPeriod));
      if (attempt != _attempt) return _abandoned(socket);
      _socket = socket;
      socket.frames.listen(
        _onFrame,
        onDone: () => _onClosed(socket),
        onError: (_) => _onClosed(socket),
      );
      // The hello goes out with the socket: Zigbee2MQTT answers a frame
      // only after its whole replay (§1).
      _door.socketOpened();
      // A wrong token is not an HTTP 401: Zigbee2MQTT upgrades, then closes
      // with 4401. Wait for bridge/info so a refused socket counts as failed.
      final ok = await _firstInfo.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => false,
      );
      if (attempt != _attempt) return _abandoned(socket);
      if (!ok) {
        _status
          ..state = mc.MqttConnectionState.faulted
          ..returnCode = socket.closeCode == 4401
              ? mc.MqttConnectReturnCode.notAuthorized
              : mc.MqttConnectReturnCode.noneSpecified;
        await socket.close();
        return _status;
      }
      _status
        ..state = mc.MqttConnectionState.connected
        ..returnCode = mc.MqttConnectReturnCode.connectionAccepted;
    } catch (_) {
      _status.state = mc.MqttConnectionState.faulted;
      rethrow;
    }
    return _status;
  }

  final _firstInfo = Completer<bool>();

  /// Counts connect attempts; [disconnect] moves it on, so an attempt the
  /// owner gave up on (the manager's budget ran out while waiting for
  /// bridge/info) closes its socket instead of keeping it open and
  /// buffering every frame for nobody.
  var _attempt = 0;

  mc.MqttClientConnectionStatus _abandoned(PageSocket socket) {
    socket.close();
    if (identical(_socket, socket)) _socket = null;
    _door.socketClosed();
    _status.state = mc.MqttConnectionState.disconnected;
    return _status;
  }

  void _onFrame(Object? data) {
    if (data is! String) return;
    final Map<String, Object?> frame;
    try {
      frame = (jsonDecode(data) as Map).cast<String, Object?>();
    } catch (_) {
      return;
    }
    if (frame['topic'] == PageDoorTopics.outFrame) {
      _door.onOut(frame['payload']);
      return;
    }
    // Kept by Zigbee2MQTT and replayed at connect, or live (§1).
    final kept = _door.replaying;
    if (_base == null) {
      if (frame['topic'] == 'bridge/info') {
        final config = (frame['payload'] as Map?)?['config'] as Map?;
        _base =
            ((config?['mqtt'] as Map?)?['base_topic'] as String?) ??
            'zigbee2mqtt';
        if (!_firstInfo.isCompleted) _firstInfo.complete(true);
        _deliver(frame, kept);
        for (final (f, wasKept) in _held) {
          _deliver(f, wasKept);
        }
        _held.clear();
      } else {
        heldFrames++;
        _held.add((frame, kept));
      }
      return;
    }
    _deliver(frame, kept);
  }

  void _deliver(Map<String, Object?> frame, bool kept) {
    final topic = frame['topic'];
    if (topic is! String) return;
    final payload = frame['payload'];
    // MQTT carried JSON text; a bare string was sent as is.
    final text = payload is String ? payload : jsonEncode(payload);
    // The door follows an Engine saved or removed on this connection
    // (§2b): a save may have brought one that answers, a removal took it.
    // Whatever the replay mark says: Zigbee2MQTT never keeps a response,
    // and an install can come within the first half second of a socket
    // (right after the restart that allowed add-ons).
    if (payload is Map && payload['status'] == 'ok') {
      if (topic == 'bridge/response/extension/save') _door.rehello();
      if (topic == 'bridge/response/extension/remove') _door.extensionRemoved();
    }
    _emit('$_base/$topic', text, kept);
  }

  void _emit(String topic, String text, bool retained) {
    final bytes = (mc.MqttClientPayloadBuilder()..addUTF8String(text)).payload!;
    final message = mc.MqttPublishMessage().toTopic(topic).publishData(bytes);
    if (retained) message.setRetain(state: true);
    if (!_updates.isClosed) {
      _updates.add([mc.MqttReceivedMessage(topic, message)]);
    }
  }

  void _onClosed(PageSocket socket) {
    if (!identical(socket, _socket)) return;
    if (!_firstInfo.isCompleted) _firstInfo.complete(false);
    final wasConnected = _status.state == mc.MqttConnectionState.connected;
    // Disconnected first: the door's last word (no door) is then never
    // judged as the Engine's (§2b, "not judged while disconnected").
    _status.state = mc.MqttConnectionState.disconnected;
    _door.socketClosed();
    if (wasConnected) onDisconnected?.call();
  }

  /// Zigbee2MQTT's own topics arrive anyway, so their subscribe stands the
  /// moment the socket is open (as through the relay); the Engine's
  /// `zigdash/…` topics are the door's to grant (§1). Anything else is
  /// neither acknowledged nor refused, as before the door.
  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) {
    final base = _base;
    if (topic.startsWith('zigdash/')) {
      _door.subscribe(topic);
    } else if (base != null &&
        topic.startsWith('$base/') &&
        _status.state == mc.MqttConnectionState.connected) {
      onSubscribed?.call(topic);
    }
    return null;
  }

  @override
  void unsubscribe(String topic, {expectAcknowledge = false}) =>
      _door.unsubscribe(topic);

  @override
  int publishMessage(
    String topic,
    mc.MqttQos qualityOfService,
    typed.Uint8Buffer data, {
    bool retain = false,
  }) {
    final socket = _socket;
    final base = _base;
    // The Engine's topics go through the door; nobody waits for this one's
    // answer ([send] is for those who do).
    if (PageDoorTopics.takesIn(topic)) {
      if (socket == null || doorState != PageDoorState.open) {
        droppedPublishes++;
        return -1;
      }
      unawaited(
        _door.send(
          topic,
          utf8.decode(data, allowMalformed: true),
          retain: retain,
        ),
      );
      return 0;
    }
    // Else only "<base>/…" can be sent: the frontend prefixes the base
    // topic. Retained messages (Node-RED automation configs) and other
    // topics are not possible.
    if (socket == null ||
        base == null ||
        !topic.startsWith('$base/') ||
        retain) {
      droppedPublishes++;
      return -1;
    }
    final text = mc.MqttPublishPayload.bytesToStringAsString(data);
    Object? payload;
    try {
      payload = jsonDecode(text);
    } catch (_) {
      payload = text;
    }
    socket.add(
      jsonEncode({
        'topic': topic.substring(base.length + 1),
        'payload': payload,
      }),
    );
    return 0;
  }

  @override
  void disconnect() {
    _attempt++;
    final wasConnected = _status.state == mc.MqttConnectionState.connected;
    _status.state = mc.MqttConnectionState.disconnected;
    _socket?.close();
    _socket = null;
    _door.socketClosed();
    if (wasConnected) onDisconnected?.call();
  }
}
