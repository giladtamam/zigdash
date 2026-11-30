import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';

/// A broker for the gate setup tests, close to [MqttManager]: a pattern's
/// first subscribe gets the broker's retained messages after its SUBACK
/// ([ackDelay]), on its stream and on [messages]; a later subscribe replays
/// the pattern's last message (the manager's BehaviorSubject); [liveUnder]
/// knows only what arrived in this session. [onPublish] plays the Engine or
/// the relay. [refs] counts subscriptions, to check every one is released.
class FakeHub extends MqttManager {
  FakeHub()
    : super(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );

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

  void _deliver(String topic, String payload, {int gen = 1}) {
    final m = MqttRxMessage(
      topic: topic,
      payload: payload,
      receivedAt: DateTime.now(),
      connectionGeneration: gen,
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
  /// connection.
  void send(String topic, Object payload, {bool retain = false, int gen = 1}) {
    final text = payload is String ? payload : jsonEncode(payload);
    if (retain) retained[topic] = text;
    _deliver(topic, text, gen: gen);
  }

  @override
  int get connectionGeneration => 1;

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    final live = _streams.putIfAbsent(
      pattern,
      StreamController<MqttRxMessage>.broadcast,
    );
    final first = (refs[pattern] ?? 0) == 0;
    refs[pattern] = (refs[pattern] ?? 0) + 1;
    if (first) {
      final ack = Future<void>.delayed(ackDelay);
      _acked[pattern] = ack;
      unawaited(
        ack.then((_) {
          for (final e in {...retained}.entries) {
            if (matches(pattern, e.key)) _deliver(e.key, e.value);
          }
        }),
      );
    }
    final last = first ? null : _last[pattern];
    return Stream.multi((c) {
      if (last != null) c.add(last);
      final sub = live.stream.listen(c.add);
      c.onCancel = sub.cancel;
    });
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
  bool get isConnected => true;

  @override
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    final body = Map<String, Object?>.from(jsonDecode(template) as Map);
    published.add((topic, body));
    final handler = onPublish;
    if (handler != null) scheduleMicrotask(() => handler(topic, body));
  }
}
