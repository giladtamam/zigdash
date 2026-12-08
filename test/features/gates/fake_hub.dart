import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/relay_link.dart';

/// A broker for the gate setup tests, close to [MqttManager]: a pattern's
/// first subscribe gets the topic's newest message this session at once
/// (the manager's `_latest`), then the broker's retained messages after its
/// SUBACK ([ackDelay]), on its stream and on [messages]; a later subscribe
/// replays the pattern's last message (the manager's BehaviorSubject);
/// [subscribeSentAt] says when its SUBSCRIBE went out; [liveUnder]
/// knows only what arrived in this session. [onPublish] plays the Engine or
/// the relay. [refs] counts subscriptions, to check every one is released.
class FakeHub extends MqttManager {
  FakeHub({super.elapsed, super.now})
    : _clock = now ?? DateTime.now,
      super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

  /// The connection: [reconnect] makes a new one (a new generation, its
  /// own SUBACKs), [drop] loses it.
  int generation = 1;
  bool connected = true;
  final DateTime Function() _clock;

  /// When the current connection came up; [reconnect] sets it.
  DateTime? connectedSince;

  @override
  DateTime? get connectedAt => connectedSince;
  final statuses = StreamController<MqttStatus>.broadcast();

  void reconnect() {
    generation++;
    connected = true;
    connectedSince = _clock();
    droppedSince = null;
    _endpoints.add(_endpointNow);
    _acked.clear();
    _sentAt.clear();
    for (final p in [...refs.keys]) {
      if ((refs[p] ?? 0) > 0) {
        _sentAt[p] = _clock();
        _ack(p);
      }
    }
    statuses.add(MqttStatus.connected);
  }

  /// The status [status] reports; null: by [connected].
  MqttStatus? statusNow;

  @override
  MqttStatus get status =>
      statusNow ?? (connected ? MqttStatus.connected : MqttStatus.reconnecting);

  /// When [drop] lost the connection; [reconnect] clears it.
  DateTime? droppedSince;

  @override
  DateTime? get droppedAt => droppedSince;

  void drop() {
    droppedSince ??= _clock();
    connected = false;
    // As the manager tells it: the endpoint goes first, then the status.
    _endpoints.add(null);
    statuses.add(MqttStatus.reconnecting);
  }

  @override
  Stream<MqttStatus> get status$ => statuses.stream;

  /// The relay connection, when away through it.
  FakeRelayLink? relay;

  @override
  RelayLink? get relayLink => relay;

  /// Gate pings sent (kept apart from [published]).
  final pings = <Map<String, Object?>>[];
  int Function()? _pingClock;
  var _pingRoundTrip = Duration.zero;

  /// Answers every gate ping with [hubNow] after [roundTrip], as the Engine
  /// does (until then pings go unanswered).
  void answerPings(
    int Function() hubNow, {
    Duration roundTrip = Duration.zero,
  }) {
    _pingClock = hubNow;
    _pingRoundTrip = roundTrip;
  }

  final published = <(String, Map<String, Object?>)>[];
  final retained = <String, String>{};
  final refs = <String, int>{};
  final _streams = <String, StreamController<MqttRxMessage>>{};
  final _last = <String, MqttRxMessage>{};
  final _acked = <String, Future<void>>{};
  final _received = <String, MqttRxMessage>{};

  /// The newest message per topic a subscription received this session.
  final _heard = <String, MqttRxMessage>{};

  /// [topic] gone from the broker, and from what this session heard: as a
  /// new manager (the app makes one after saving a login) would find it.
  void forget(String topic) {
    retained.remove(topic);
    _heard.remove(topic);
  }
  final _live = <String, MqttRxMessage>{};
  final _all = StreamController<MqttRxMessage>.broadcast();
  MqttEndpoint? _endpointNow = MqttEndpoint.local;
  final _endpoints = StreamController<MqttEndpoint?>.broadcast();

  /// Where the connection goes; setting it is heard on [endpoint$].
  MqttEndpoint? get endpoint => _endpointNow;
  set endpoint(MqttEndpoint? e) {
    _endpointNow = e;
    _endpoints.add(e);
  }

  @override
  Stream<MqttEndpoint?> get endpoint$ => Stream.multi((c) {
    c.add(_endpointNow);
    final sub = _endpoints.stream.listen(c.add);
    c.onCancel = sub.cancel;
  });
  Duration ackDelay = Duration.zero;

  /// [ackDelay] for one pattern.
  final ackDelays = <String, Duration>{};

  /// Patterns whose SUBACK never comes.
  final noAck = <String>{};
  void Function(String topic, Map<String, Object?> body)? onPublish;

  /// Subscriptions not released.
  Map<String, int> get open => {
    for (final e in refs.entries)
      if (e.value != 0) e.key: e.value,
  };

  static bool matches(String pattern, String topic) {
    final p = pattern.split('/');
    final t = topic.split('/');
    for (var i = 0; i < p.length; i++) {
      if (p[i] == '#') return true;
      if (i >= t.length) return false;
      if (p[i] != '+' && p[i] != t[i]) return false;
    }
    return p.length == t.length;
  }

  void _deliver(
    String topic,
    String payload, {
    int? gen,
    bool retained = false,
    DateTime? at,
  }) {
    final m = MqttRxMessage(
      topic: topic,
      payload: payload,
      receivedAt: at ?? _clock(),
      connectionGeneration: gen ?? generation,
      retained: retained,
    );
    _received[topic] = m;
    // The manager only receives what a subscription asked for.
    if (refs.entries.any((r) => r.value > 0 && matches(r.key, topic))) {
      _heard[topic] = m;
    }
    if (!m.retained && m.connectionGeneration >= 0) _live[topic] = m;
    for (final e in _streams.entries) {
      if (matches(e.key, topic)) {
        _last[e.key] = m;
        e.value.add(m);
      }
    }
    _all.add(m);
  }

  /// A message from the broker; [retain] also keeps it for new subscribers.
  /// [gen] -1 is a value saved from an earlier session, 0 an earlier
  /// connection (default: the current one). [handedOver]: the broker hands
  /// it over as kept (the retain flag), as on a subscribe.
  void send(
    String topic,
    Object payload, {
    bool retain = false,
    int? gen,
    bool handedOver = false,
    DateTime? at,
  }) {
    final text = payload is String ? payload : jsonEncode(payload);
    if (retain) retained[topic] = text;
    _deliver(topic, text, gen: gen, retained: handedOver, at: at);
  }

  @override
  int get connectionGeneration => generation;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final live = _streams.putIfAbsent(
      pattern,
      StreamController<MqttRxMessage>.broadcast,
    );
    final first = (refs[pattern] ?? 0) == 0;
    refs[pattern] = (refs[pattern] ?? 0) + 1;
    if (first) {
      if (connected) _sentAt[pattern] = _clock();
      _ack(pattern);
    }
    // As the manager: a first subscribe starts from the topic's newest
    // message this session, a later one from the subscription's last.
    final last = first ? _heard[pattern] : _last[pattern];
    return Stream.multi((c) {
      if (last != null) c.add(last);
      final sub = live.stream.listen(c.add);
      c.onCancel = sub.cancel;
    });
  }

  /// The SUBACK after [ackDelay], then the retained messages.
  void _ack(String pattern) {
    final ack = Future<void>.delayed(ackDelays[pattern] ?? ackDelay);
    _acked[pattern] = ack;
    unawaited(
      ack.then((_) {
        for (final e in {...retained}.entries) {
          if (matches(pattern, e.key)) {
            _deliver(e.key, e.value, retained: true);
          }
        }
      }),
    );
  }

  @override
  void unsubscribe(String pattern) {
    refs[pattern] = (refs[pattern] ?? 0) - 1;
  }

  /// When each pattern's SUBSCRIBE went out on this connection.
  final _sentAt = <String, DateTime>{};

  @override
  DateTime? subscribeSentAt(String pattern) =>
      connected ? _sentAt[pattern] : null;

  @override
  Future<void> subscribedOn(String pattern) {
    if (subscribeFails.contains(pattern)) {
      return Future.error(StateError('SUBSCRIBE refused'));
    }
    onSubscribedOn?.call(pattern);
    return noAck.contains(pattern)
        ? Completer<void>().future
        : _acked[pattern] ?? Completer<void>().future;
  }

  /// Topics whose SUBSCRIBE fails.
  final subscribeFails = <String>{};

  /// Called as a SUBACK is awaited (a test's moment to cut in).
  void Function(String pattern)? onSubscribedOn;

  @override
  Stream<MqttRxMessage> get messages => _all.stream;

  @override
  List<MqttRxMessage> liveUnder(String prefix) => [
    for (final m in _received.values)
      if (m.topic.startsWith(prefix)) m,
  ];

  @override
  MqttRxMessage? lastLive(String topic) => _live[topic];

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  bool get isConnected => connected;

  /// readyForTap calls made while disconnected: on the manager each one
  /// is ensureConnected starting an attempt now, skipping the backoff.
  int tapKicks = 0;

  /// As the manager's: at once while connected, else (an attempt started
  /// now, counted in [tapKicks]) when [reconnect] brings it back within
  /// 4 s.
  @override
  Future<bool> readyForTap() async {
    if (connected) return true;
    tapKicks++;
    try {
      await statuses.stream
          .firstWhere((s) => s == MqttStatus.connected)
          .timeout(const Duration(seconds: 4));
      return connected;
    } catch (_) {
      return false;
    }
  }

  @override
  void publishRaw(
    String topic,
    String payload, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    if (!connected) return;
    // A seal (base64 text, as zigdash/people/set at home) is kept as {raw}.
    Object? json;
    try {
      json = jsonDecode(payload);
    } catch (_) {}
    final body = json is Map
        ? Map<String, Object?>.from(json)
        : <String, Object?>{'raw': payload};
    if (topic == 'zigdash/gate/ping') {
      pings.add(body);
      final clock = _pingClock;
      if (clock != null) {
        Timer(_pingRoundTrip, () {
          send('zigdash/gate/pong', {'id': body['id'], 'hub': clock()});
        });
      }
      return;
    }
    published.add((topic, body));
    final handler = onPublish;
    if (handler != null) scheduleMicrotask(() => handler(topic, body));
  }
}

/// The relay as [FakeHub.relayLink]: whether the hub is on it.
class FakeRelayLink implements RelayLink {
  FakeRelayLink({this.hubOnline});

  @override
  bool? hubOnline;
  final online = StreamController<bool>.broadcast();

  @override
  Stream<bool> get hubOnline$ => online.stream;

  void say(bool on) {
    hubOnline = on;
    online.add(on);
  }

  @override
  set sealTime(int Function()? now) {}
}
