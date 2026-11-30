import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';

/// A broker for the gate setup tests, close to [MqttManager]: a pattern's
/// first subscribe gets the broker's retained messages after its SUBACK
/// ([ackDelay]), on its stream and on [messages]; a later subscribe replays
/// the pattern's last message (the manager's BehaviorSubject); [liveUnder]
/// knows only what arrived in this session. [onPublish] plays the Engine or
/// the relay. [refs] counts subscriptions, to check every one is released.
class FakeHub extends MqttManager {
  FakeHub({super.elapsed, super.now})
    : super(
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
  final statuses = StreamController<MqttStatus>.broadcast();

  void reconnect() {
    generation++;
    connected = true;
    _acked.clear();
    for (final p in [...refs.keys]) {
      if ((refs[p] ?? 0) > 0) _ack(p);
    }
    statuses.add(MqttStatus.connected);
  }

  void drop() {
    connected = false;
    statuses.add(MqttStatus.reconnecting);
  }

  @override
  Stream<MqttStatus> get status$ => statuses.stream;

  /// Answers every gate ping with [hubNow] after [roundTrip] (null: no
  /// answer), as the Engine does.
  void answerPings(int Function() hubNow, {Duration roundTrip = Duration.zero}) {
    final before = onPublish;
    onPublish = (topic, body) {
      before?.call(topic, body);
      if (topic != 'zigdash/gate/ping') return;
      Timer(roundTrip, () {
        send('zigdash/gate/pong', {'id': body['id'], 'hub': hubNow()});
      });
    };
  }

  final published = <(String, Map<String, Object?>)>[];
  final retained = <String, String>{};
  final refs = <String, int>{};
  final _streams = <String, StreamController<MqttRxMessage>>{};
  final _last = <String, MqttRxMessage>{};
  final _acked = <String, Future<void>>{};
  final _received = <String, MqttRxMessage>{};
  final _all = StreamController<MqttRxMessage>.broadcast();
  MqttEndpoint? endpoint = MqttEndpoint.local;
  Duration ackDelay = Duration.zero;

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
      receivedAt: at ?? DateTime.now(),
      connectionGeneration: gen ?? generation,
      retained: retained,
    );
    _received[topic] = m;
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
    if (first) _ack(pattern);
    final last = first ? null : _last[pattern];
    return Stream.multi((c) {
      if (last != null) c.add(last);
      final sub = live.stream.listen(c.add);
      c.onCancel = sub.cancel;
    });
  }

  /// The SUBACK after [ackDelay], then the retained messages.
  void _ack(String pattern) {
    final ack = Future<void>.delayed(ackDelay);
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

  @override
  Future<void> subscribedOn(String pattern) => noAck.contains(pattern)
      ? Completer<void>().future
      : _acked[pattern] ?? Completer<void>().future;

  @override
  Stream<MqttRxMessage> get messages => _all.stream;

  @override
  List<MqttRxMessage> liveUnder(String prefix) => [
    for (final m in _received.values)
      if (m.topic.startsWith(prefix)) m,
  ];

  @override
  MqttEndpoint? get activeEndpoint => endpoint;

  @override
  bool get isConnected => connected;

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    if (!connected) return;
    final body = Map<String, Object?>.from(jsonDecode(template) as Map);
    published.add((topic, body));
    final handler = onPublish;
    if (handler != null) scheduleMicrotask(() => handler(topic, body));
  }
}
