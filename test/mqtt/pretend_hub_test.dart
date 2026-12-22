import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/net_switch.dart';

// A manager whose commands a pretend hub answers: the demo home
// (docs/design/demo-home-taps.md, The manager).

const _config = BrokerConfig(
  id: 'demo',
  host: 'demo.local',
  port: 1883,
  protocol: MqttProtocol.tcp,
);

final _at = DateTime(2026, 12, 15, 12);

MqttRxMessage _says(String topic, String payload, [DateTime? at]) =>
    MqttRxMessage(
      topic: topic,
      payload: payload,
      receivedAt: at ?? _at,
      connectionGeneration: -2,
    );

/// Answers `<topic>/set` with the command on `<topic>`.
List<MqttRxMessage> _echo(String topic, String payload, DateTime now) => [
  _says(topic.replaceFirst(RegExp(r'/set$'), ''), payload, now),
];

/// Every host a manager tried to connect to. The manager lives with a
/// client that can't be built, so a test has to look here.
final _tried = <String?>[];
mc.MqttClient _noClient(BrokerConfig config, String clientId, {String? host}) {
  _tried.add(host);
  throw StateError('no client here');
}

MqttManager _manager([PretendHub hub = _echo]) => MqttManager(
  config: _config,
  password: '',
  now: () => _at,
  pretendHub: hub,
  clientFactory: _noClient,
);

/// A real home's manager, on line or not as [connected] says.
class _Real extends MqttManager {
  _Real() : super(config: _config, password: '', clientFactory: _noClient);

  bool connected = false;
  @override
  bool get isConnected => connected;
}

void main() {
  setUp(_tried.clear);

  test('an answer comes in the next turn, not inside the send', () {
    fakeAsync((async) {
      final m = _manager();
      final heard = <String>[];
      m.subscribe('home/lamp').listen((r) => heard.add(r.payload));
      m.publishRaw('home/lamp/set', 'ON');
      async.flushMicrotasks();
      expect(heard, isEmpty);
      async.elapse(Duration.zero);
      expect(heard, ['ON']);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('a screen that asks first and listens a moment later hears it', () {
    fakeAsync((async) {
      final m = _manager();
      final heard = <String>[];
      m.publishRaw('home/lamp/set', 'ON');
      // The scene form: it asks, and its stream starts listening after a
      // few microtasks.
      scheduleMicrotask(
        () => scheduleMicrotask(
          () => m.subscribe('home/#').listen((r) => heard.add(r.payload)),
        ),
      );
      async.elapse(Duration.zero);
      expect(heard, ['ON']);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('quick commands are all asked at once and answered in order', () {
    fakeAsync((async) {
      var brightness = 10;
      // Lazy on purpose: its answers are read when it is asked.
      Iterable<MqttRxMessage> dimmer(
        String topic,
        String payload,
        DateTime now,
      ) sync* {
        brightness += int.parse(payload);
        yield _says('home/lamp', '$brightness', now);
      }

      final m = _manager(dimmer);
      final heard = <String>[];
      m.subscribe('home/lamp').listen((r) => heard.add(r.payload));
      m
        ..publishRaw('home/lamp/up', '5')
        ..publish('home/lamp/up', '{value}0', 2);
      expect(brightness, 35, reason: 'the second builds on the first');
      async.elapse(Duration.zero);
      expect(heard, ['15', '35']);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('a later watcher starts from the newest answer', () {
    fakeAsync((async) {
      final m = _manager()
        ..seedLastKnown([_says('home/lamp', 'OFF')], asLive: true);
      m.publishRaw('home/lamp/set', 'ON');
      async.elapse(Duration.zero);
      final heard = <String>[];
      m.subscribe('home/lamp').listen((r) => heard.add(r.payload));
      async.elapse(Duration.zero);
      expect(heard, ['ON']);
      expect(m.latestUnder('home/').map((r) => r.payload), ['ON']);
      expect(m.liveUnder('home/').map((r) => r.payload), ['ON']);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('only watchers hear of it: the app does not count or save it', () {
    fakeAsync((async) {
      final m = _manager();
      final elsewhere = <Object>[];
      final statuses = <MqttStatus>[];
      m.messages.listen(elsewhere.add);
      m.commandsSent.listen(elsewhere.add);
      m.status$.listen(statuses.add);
      m.subscribe('home/lamp').listen((_) {});
      m.publishRaw('home/lamp/set', 'ON');
      async.elapse(const Duration(seconds: 1));
      expect(elsewhere, isEmpty);
      expect(statuses, [MqttStatus.disconnected]);
      expect(m.isConnected, isFalse);
      expect(m.lastLive('home/lamp'), isNull);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('no answer, no waiting; one that fails breaks nothing', () {
    fakeAsync((async) {
      final m = _manager((topic, payload, now) {
        if (payload == 'silence') return const [];
        if (payload == 'trouble') throw StateError('a bug in the demo');
        return _echo(topic, payload, now);
      });
      final heard = <String>[];
      m.subscribe('home/lamp').listen((r) => heard.add(r.payload));
      m.publishRaw('home/lamp/set', 'silence');
      expect(async.pendingTimers, isEmpty);
      runZoned(
        () => m.publishRaw('home/lamp/set', 'trouble'),
        zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
      );
      expect(async.pendingTimers, isEmpty);
      m.publishRaw('home/lamp/set', 'ON');
      async.elapse(Duration.zero);
      expect(heard, ['ON']);
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('ready for a tap at once, also after everything the app tells a '
      'manager about the network', () {
    fakeAsync((async) {
      final m = _manager();
      void expectReady() {
        bool? ready;
        m.readyForTap().then((v) => ready = v);
        async.flushMicrotasks();
        expect(ready, isTrue);
        expect(m.takesCommands, isTrue);
      }

      expectReady();
      m.noteNetwork(NetworkKind.wifiOrEthernet);
      m.networkChanged(NetworkKind.mobile);
      m.networkChanged(NetworkKind.none);
      m.checkConnection();
      m.reconnectNow(network: NetworkKind.wifiOrEthernet);
      async.elapse(const Duration(seconds: 70));
      expect(_tried, isEmpty, reason: 'there is nothing to connect to');
      expectReady();
      m.dispose();
      async.flushMicrotasks();
    });
  });

  test('once disposed it takes nothing, and drops what was on its way', () {
    fakeAsync((async) {
      final asked = <String>[];
      final m = _manager((topic, payload, now) {
        asked.add(payload);
        return _echo(topic, payload, now);
      });
      final heard = <String>[];
      m.subscribe('home/lamp').listen((r) => heard.add(r.payload));
      m.publishRaw('home/lamp/set', 'ON');
      m.dispose();
      expect(async.pendingTimers, isEmpty);
      m.publishRaw('home/lamp/set', 'OFF');
      bool? ready;
      m.readyForTap().then((v) => ready = v);
      async.elapse(const Duration(seconds: 1));
      expect(asked, ['ON']);
      expect(heard, isEmpty);
      expect(ready, isFalse);
      expect(m.takesCommands, isFalse);
      expect(m.hasPretendHub, isTrue);
    });
  });

  test('a real home takes commands exactly while connected', () {
    final m = _Real();
    expect(m.hasPretendHub, isFalse);
    expect(m.takesCommands, isFalse);
    m.connected = true;
    expect(m.takesCommands, isTrue);
    m.connected = false;
    expect(m.takesCommands, isFalse);
    // Nothing is sent, and nothing comes back.
    final heard = <Object>[];
    m.subscribe('home/lamp').listen(heard.add);
    m.publishRaw('home/lamp/set', 'ON');
    expect(m.latestUnder('home/'), isEmpty);
    expect(heard, isEmpty);
    return m.dispose();
  });
}
