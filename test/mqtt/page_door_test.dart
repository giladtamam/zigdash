// The page door's client side (docs/design/plus-all-z2m.md §1, §2b),
// against a fake page that behaves like Zigbee2MQTT's frontend.ts.

import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';

import 'fake_z2m_page.dart';

const _state = 'zigdash/automations/state';
const _rule = 'zigdash/automations/rules/r1';
const _rules = 'zigdash/automations/rules/+';
const _meta = 'zigdash/automations/meta';

/// A page whose Engine has the door.
FakeZ2mPage _withEngine(FakeAsync async, {String version = '4.0.0'}) {
  final page = FakeZ2mPage(now: () => async.getClock(DateTime(2026)).now());
  page.extensions[engineExtensionName] = doorEngineSource(version);
  page.restartTakes = Duration.zero;
  page
    ..up = true
    ..engine = (FakeEngine(page, doorEngineSource(version))..start())
    ..kept['bridge/extensions'] = [
      {'name': engineExtensionName, 'code': ''},
    ];
  return page;
}

MqttManager _connect(FakeAsync async, FakeZ2mPage page) {
  final mgr = page.manager();
  unawaited(mgr.connect());
  async.flushMicrotasks();
  expect(mgr.status, MqttStatus.connected);
  return mgr;
}

/// Whether [pattern] is acknowledged, refused, or still waiting, asked now.
String _asked(FakeAsync async, MqttManager mgr, String pattern) {
  var answer = 'waiting';
  mgr.subscribedOn(pattern).then((_) => answer = 'acked', onError: (Object _) => answer = 'refused');
  async.flushMicrotasks();
  return answer;
}

void main() {
  group('the door opens', () {
    test('a hello is answered: open, with the Engine version and the snapshot', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.brokerWrite(_rule, '{"name":"lamp"}');
        final mgr = _connect(async, page);
        final got = <MqttRxMessage>[];
        mgr.subscribe(_rules).listen(got.add);
        async.flushMicrotasks();
        expect(mgr.pageDoor, isNotNull);
        expect(mgr.doorState, PageDoorState.open);
        expect(mgr.pageDoor!.engineVersion, '4.0.0');
        // The snapshot came as kept; this session's copy is there for a
        // wildcard subscriber that came later.
        expect(mgr.liveUnder('zigdash/automations/rules/').single.payload, '{"name":"lamp"}');
        expect(mgr.liveUnder('zigdash/automations/rules/').single.retained, isTrue);
        expect(_asked(async, mgr, _rules), 'acked');
        // A broker phone writes: a live frame, never marked kept.
        page.brokerWrite(_rule, '{"name":"lamp 2"}');
        async.flushMicrotasks();
        expect(got.last.payload, '{"name":"lamp 2"}');
        expect(got.last.retained, isFalse);
        mgr.dispose();
      });
    });

    test('the hello and every in frame travel on zigdash/in, never as a retained publish', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        mgr.publishRaw(_rule, '{"name":"x"}', retain: true);
        async.flushMicrotasks();
        final frames = page.received.where((f) => f.$1 == 'zigdash/in').map((f) => f.$2 as Map).toList();
        expect(frames.first['hello'], 1);
        expect((frames.first['id'] as String).length, 8);
        expect(frames.last, {'id': frames.last['id'], 't': _rule, 'p': '{"name":"x"}', 'r': true});
        expect(page.received.map((f) => f.$1).toSet(), {'zigdash/in'});
        expect(page.broker[_rule], '{"name":"x"}');
        mgr.dispose();
      });
    });

    test('a topic off the list is not sent at all', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        mgr.publishRaw('zigdash/people/set', '{}', retain: true);
        mgr.publishRaw('zigdash/gate/ping', '{}');
        async.flushMicrotasks();
        expect(page.received.where((f) => f.$2 is Map && (f.$2 as Map)['t'] != null), isEmpty);
        var ok = true;
        mgr.pageDoor!.send('zigdash/alerts/config', '{}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        mgr.dispose();
      });
    });
  });

  group('no Engine on the page', () {
    test('a base-topic subscribe stands at once; no wait for an ack', () {
      fakeAsync((async) {
        final page = FakeZ2mPage();
        final mgr = _connect(async, page);
        mgr.subscribe('zigbee2mqtt/bridge/response/extension/save');
        expect(_asked(async, mgr, 'zigbee2mqtt/bridge/response/extension/save'), 'acked');
        expect(mgr.doorState, PageDoorState.waiting);
        mgr.dispose();
      });
    });

    test('no ack in 5 s: no door, and the Engine filters are refused', () {
      fakeAsync((async) {
        final page = FakeZ2mPage();
        final mgr = _connect(async, page);
        final states = <PageDoorState>[];
        mgr.doorState$.listen(states.add);
        mgr.subscribe(_state);
        expect(_asked(async, mgr, _state), 'waiting');
        async.elapse(const Duration(milliseconds: 4900));
        expect(mgr.doorState, PageDoorState.waiting);
        async.elapse(const Duration(milliseconds: 200));
        expect(mgr.doorState, PageDoorState.noDoor);
        expect(states, [PageDoorState.waiting, PageDoorState.noDoor]);
        // Asked after the refusal: told at once, no limit sat out.
        expect(_asked(async, mgr, _state), 'refused');
        mgr.dispose();
      });
    });

    test('install with no Engine present: rehello opens the door on the same socket', () {
      fakeAsync((async) {
        final page = FakeZ2mPage(now: () => async.getClock(DateTime(2026)).now());
        final mgr = _connect(async, page);
        mgr.subscribe(_state);
        async.elapse(const Duration(seconds: 6));
        expect(mgr.doorState, PageDoorState.noDoor);
        final generation = mgr.connectionGeneration;
        // The save goes over the base topic, which works without a door.
        mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/save',
          jsonEncode({'name': engineExtensionName, 'code': doorEngineSource('4.0.0'), 'transaction': 't1'}),
        );
        // A caller that asks while the new hello is out waits for it.
        async.flushMicrotasks();
        expect(mgr.doorState, PageDoorState.open);
        expect(mgr.connectionGeneration, generation);
        expect(_asked(async, mgr, _state), 'acked');
        expect(page.clients, hasLength(1));
        mgr.dispose();
      });
    });
  });

  group('a refusal is remembered', () {
    test('off the list: refused at once, before anyone asks', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        mgr.subscribe('zigdash/gates/#');
        final sw = async.getClock(DateTime(2026)).stopwatch()..start();
        expect(_asked(async, mgr, 'zigdash/gates/#'), 'refused');
        expect(sw.elapsed, Duration.zero);
        mgr.dispose();
      });
    });

    test('cleared by a reconnect: the next connection is asked afresh', () {
      fakeAsync((async) {
        final page = FakeZ2mPage(now: () => async.getClock(DateTime(2026)).now());
        final mgr = _connect(async, page);
        mgr.subscribe(_state);
        async.elapse(const Duration(seconds: 6));
        expect(_asked(async, mgr, _state), 'refused');
        // The Engine arrives while the phone is away; the socket drops.
        page.extensions[engineExtensionName] = doorEngineSource('4.0.0');
        page.restart();
        async.elapse(const Duration(seconds: 4));
        expect(mgr.status, MqttStatus.connected);
        expect(mgr.doorState, PageDoorState.open);
        expect(_asked(async, mgr, _state), 'acked');
        mgr.dispose();
      });
    });

    test('noDoor, then rehello, then open: a caller waiting is acknowledged', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.engine!.answersHello = false;
        final mgr = _connect(async, page);
        mgr.subscribe(_state);
        async.elapse(const Duration(seconds: 6));
        expect(mgr.doorState, PageDoorState.noDoor);
        expect(_asked(async, mgr, _state), 'refused');
        var answer = 'waiting';
        page.engine!.answersHello = true;
        mgr.pageDoor!.rehello();
        // Asked while the hello is out: waits, instead of the old refusal.
        expect(mgr.doorState, PageDoorState.waiting);
        mgr.subscribedOn(_state).then((_) => answer = 'acked', onError: (Object _) => answer = 'refused');
        async.flushMicrotasks();
        expect(answer, 'acked');
        expect(mgr.doorState, PageDoorState.open);
        mgr.dispose();
      });
    });

    test('a refused subscribe retried inside the 3 s grace asks the client again', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.engine!.answersHello = false;
        final mgr = _connect(async, page);
        mgr.subscribe(_state);
        mgr.subscribe('zigbee2mqtt/kitchen');
        async.elapse(const Duration(seconds: 6));
        expect(_asked(async, mgr, _state), 'refused');
        final client = mgr.pageDoor! as Z2mFrontendClient;
        final asked = <String>[];
        final refused = client.onSubscribeFail!;
        client.onSubscribeFail = (t) {
          asked.add(t);
          refused(t);
        };
        // A refused one goes at once, so the next subscribe is a new ask.
        mgr.unsubscribe(_state);
        mgr.subscribe(_state);
        async.flushMicrotasks();
        expect(asked, [_state]);
        expect(_asked(async, mgr, _state), 'refused');
        // An acknowledged one keeps its grace: back in time, nothing asked.
        final acks = <String>[];
        final acked = client.onSubscribed!;
        client.onSubscribed = (t) {
          acks.add(t);
          acked(t);
        };
        mgr.unsubscribe('zigbee2mqtt/kitchen');
        async.elapse(const Duration(seconds: 1));
        mgr.subscribe('zigbee2mqtt/kitchen');
        async.flushMicrotasks();
        expect(acks, isEmpty);
        expect(_asked(async, mgr, 'zigbee2mqtt/kitchen'), 'acked');
        mgr.dispose();
      });
    });

    test('a held entry refused on this connection is asked again when its watcher returns', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        // Held in its grace while the door goes away under it.
        mgr.subscribe(_state);
        async.flushMicrotasks();
        mgr.unsubscribe(_state);
        page.received.clear();
        mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/remove',
          jsonEncode({'name': engineExtensionName, 'transaction': 't1'}),
        );
        async.flushMicrotasks();
        expect(mgr.doorState, PageDoorState.noDoor);
        final client = mgr.pageDoor! as Z2mFrontendClient;
        final asked = <String>[];
        final refused = client.onSubscribeFail!;
        client.onSubscribeFail = (t) {
          asked.add(t);
          refused(t);
        };
        mgr.subscribe(_state);
        async.flushMicrotasks();
        expect(asked, [_state]);
        expect(_asked(async, mgr, _state), 'refused');
        mgr.dispose();
      });
    });

    test('on a broker home too: a refusal before subscribedOn fails at once', () {
      fakeAsync((async) {
        final client = _Refuser();
        final mgr = MqttManager(
          config: FakeZ2mPage().manager().config,
          password: '',
          clientFactory: (config, id, {host}) => client,
          watchCert: (mc.MqttClient _, _, void Function() _) {},
        );
        unawaited(mgr.connect());
        async.flushMicrotasks();
        mgr.subscribe('zigdash/people/state');
        expect(_asked(async, mgr, 'zigdash/people/state'), 'refused');
        mgr.dispose();
      });
    });
  });

  group('replay end', () {
    test('kept until the first ack, live after it (mqtt_manager lastLive)', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.kept['kitchen'] = {'state': 'ON'};
        final mgr = _connect(async, page);
        final got = <MqttRxMessage>[];
        mgr.subscribe('zigbee2mqtt/kitchen').listen(got.add);
        async.flushMicrotasks();
        expect(got.single.retained, isTrue);
        // A kept copy says nothing about now.
        expect(mgr.lastLive('zigbee2mqtt/kitchen'), isNull);
        page.publish('kitchen', {'state': 'OFF'});
        async.flushMicrotasks();
        expect(got.last.retained, isFalse);
        expect(mgr.lastLive('zigbee2mqtt/kitchen')!.payload, '{"state":"OFF"}');
        mgr.dispose();
      });
    });

    test('with no Engine: kept for the first half second, live after', () {
      fakeAsync((async) {
        final page = FakeZ2mPage();
        final mgr = _connect(async, page);
        final got = <MqttRxMessage>[];
        mgr.subscribe('zigbee2mqtt/kitchen').listen(got.add);
        async.elapse(const Duration(milliseconds: 300));
        page.publish('kitchen', {'state': 'ON'});
        async.elapse(const Duration(milliseconds: 300));
        page.publish('kitchen', {'state': 'OFF'});
        async.flushMicrotasks();
        expect([for (final m in got) m.retained], [true, false]);
        mgr.dispose();
      });
    });

    test('a rehello never resets the mark', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        final got = <MqttRxMessage>[];
        mgr.subscribe('zigbee2mqtt/kitchen').listen(got.add);
        mgr.pageDoor!.rehello();
        expect(mgr.doorState, PageDoorState.waiting);
        page.publish('kitchen', {'state': 'ON'});
        async.flushMicrotasks();
        expect(got.single.retained, isFalse);
        mgr.dispose();
      });
    });
  });

  group('two phones on one page', () {
    test("neither takes the other's snapshot", () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.brokerWrite(_rule, '{"name":"lamp"}');
        final a = _connect(async, page);
        final seen = <MqttRxMessage>[];
        a.subscribe(_rules).listen(seen.add);
        async.flushMicrotasks();
        seen.clear();
        // The second phone's hello: its snapshot is broadcast to both.
        final b = _connect(async, page);
        async.flushMicrotasks();
        expect(seen, isEmpty);
        expect(b.liveUnder('zigdash/automations/rules/'), hasLength(1));
        expect(a.doorState, PageDoorState.open);
        // A live frame has no id: both get it.
        final seenB = <MqttRxMessage>[];
        b.subscribe(_rules).listen(seenB.add);
        async.flushMicrotasks();
        seenB.clear();
        page.brokerWrite(_rule, '{"name":"lamp 2"}');
        async.flushMicrotasks();
        expect(seen.single.payload, '{"name":"lamp 2"}');
        expect(seenB.single.payload, '{"name":"lamp 2"}');
        a.dispose();
        b.dispose();
      });
    });

    test("an ok for the other phone's frame ends nothing here", () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final a = _connect(async, page);
        final b = _connect(async, page);
        page.engine!.answersOk = false;
        bool? mine;
        a.pageDoor!.send(_rule, '{"name":"a"}', retain: true).then((v) => mine = v);
        async.flushMicrotasks();
        page.engine!.answersOk = true;
        bool? theirs;
        b.pageDoor!.send(_rule, '{"name":"b"}', retain: true).then((v) => theirs = v);
        async.flushMicrotasks();
        expect(theirs, isTrue);
        expect(mine, isNull);
        async.elapse(const Duration(seconds: 5));
        expect(mine, isFalse);
        a.dispose();
        b.dispose();
      });
    });
  });

  group("the door's stream", () {
    test('a cold start, a reconnect and an extension removal', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = page.manager();
        final states = <PageDoorState>[];
        mgr.doorState$.listen(states.add);
        async.flushMicrotasks();
        // None before the first connect: waiting.
        expect(states, [PageDoorState.waiting]);
        expect(mgr.pageDoor, isNull);
        unawaited(mgr.connect());
        async.flushMicrotasks();
        expect(states, [PageDoorState.waiting, PageDoorState.open]);
        // The socket drops: that client's door ends, the next one waits
        // and opens. The same stream all along.
        page.dropClients();
        async.flushMicrotasks();
        expect(states.last, PageDoorState.noDoor);
        async.elapse(const Duration(seconds: 2));
        expect(mgr.status, MqttStatus.connected);
        expect(states, [
          PageDoorState.waiting,
          PageDoorState.open,
          PageDoorState.noDoor,
          PageDoorState.waiting,
          PageDoorState.open,
        ]);
        mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/remove',
          jsonEncode({'name': engineExtensionName, 'transaction': 't1'}),
        );
        async.flushMicrotasks();
        expect(states.last, PageDoorState.noDoor);
        mgr.dispose();
      });
    });
  });

  group('how a wait ends', () {
    test('ok: true once the Engine answered', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(page.broker[_rule], '{"name":"x"}');
        mgr.dispose();
      });
    });

    test('err (the broker is down behind Zigbee2MQTT): false', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.brokerUp = false;
        final mgr = _connect(async, page);
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        mgr.dispose();
      });
    });

    test('the socket closes: false at once', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        page.engine!.answersOk = false;
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isNull);
        page.dropClients();
        async.flushMicrotasks();
        expect(ok, isFalse);
        mgr.dispose();
      });
    });

    test('never an ok: false after 5 s; 2 s for remote/set', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        page.engine!.answersOk = false;
        bool? rule, remote;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => rule = v);
        mgr.pageDoor!.send('zigdash/remote/set', '{"key":"made-up"}').then((v) => remote = v);
        async.elapse(const Duration(milliseconds: 1900));
        expect(remote, isNull);
        async.elapse(const Duration(milliseconds: 200));
        expect(remote, isFalse);
        expect(rule, isNull);
        async.elapse(const Duration(seconds: 3));
        expect(rule, isFalse);
        // Handled by the Engine, never published.
        expect(page.engine!.remoteSets, ['{"key":"made-up"}']);
        expect(page.broker.containsKey('zigdash/remote/set'), isFalse);
        mgr.dispose();
      });
    });

    test('no open door: false at once, nothing sent', () {
      fakeAsync((async) {
        final page = FakeZ2mPage();
        final mgr = _connect(async, page);
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        expect(page.received.where((f) => (f.$2 as Map)['t'] != null), isEmpty);
        mgr.dispose();
      });
    });

    test('the door turns noDoor under a wait: false', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        page.engine!.answersOk = false;
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.flushMicrotasks();
        mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/remove',
          jsonEncode({'name': engineExtensionName, 'transaction': 't1'}),
        );
        async.flushMicrotasks();
        expect(ok, isFalse);
        mgr.dispose();
      });
    });
  });

  // Where the Engine's door (hub/src/door.js) and the app were built apart:
  // each pinned here on the fake page, and against the real Engine in
  // page_door_real_z2m_test.dart.
  group('the two halves agree', () {
    test('automations/meta is on the way out: acknowledged, in the snapshot and live', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        page.brokerWrite(_meta, '{"timezone":"Europe/Berlin"}');
        final mgr = _connect(async, page);
        final seen = <MqttRxMessage>[];
        mgr.subscribe(_meta).listen(seen.add);
        expect(_asked(async, mgr, _meta), 'acked');
        expect(seen.single.retained, isTrue);
        page.brokerWrite(_meta, '{"timezone":"UTC"}');
        async.flushMicrotasks();
        expect(seen.last.payload, '{"timezone":"UTC"}');
        expect(seen.last.retained, isFalse);
        mgr.dispose();
      });
    });

    test("the list is the Engine's: rule ids, days of History, nothing wider", () {
      expect(PageDoorTopics.takesIn('zigdash/automations/rules/mjx3k2_a-B9'), isTrue);
      for (final bad in ['a.b', 'a b', 'a/b', '+', '#', '', 'é']) {
        expect(PageDoorTopics.takesIn('zigdash/automations/rules/$bad'), isFalse, reason: bad);
      }
      expect(PageDoorTopics.sendsOut(_rules), isTrue);
      expect(PageDoorTopics.sendsOut('zigdash/automations/rules/r1'), isTrue);
      expect(PageDoorTopics.sendsOut('zigdash/automations/rules/#'), isFalse);
      expect(PageDoorTopics.sendsOut('zigdash/automations/rules/a.b'), isFalse);
      expect(PageDoorTopics.sendsOut('zigdash/automations/#'), isFalse);
      expect(PageDoorTopics.sendsOut('zigdash/remote/set'), isFalse);
      expect(PageDoorTopics.sendsOut('zigdash/automations/control'), isFalse);
      expect(PageDoorTopics.takesIn('zigdash/automations/state'), isFalse);
      expect(PageDoorTopics.takesIn('zigdash/history/bridge/state'), isFalse);

      expect(PageDoorTopics.isHistoryRecord('zigdash/history/0x01/temperature/2026-12-21'), isTrue);
      for (final not in [
        'zigdash/history/config',
        'zigdash/history/bridge/state',
        'zigdash/history/bridge/x/2026-12-21',
        'zigdash/history/tally/0x01/2026-12-21',
        'zigdash/history/tally/0x01/energy/2026-12-21',
        'zigdash/history/0x01/temperature',
        'zigdash/history/0x01/temperature/today',
        'zigdash/history/0x01/temperature/2026-12-21/x',
        'zigdash/history/+/temperature/2026-12-21',
        'zigdash/history/0x01/+/2026-12-21',
        'zigdash/history/#',
      ]) {
        expect(PageDoorTopics.isHistoryRecord(not), isFalse, reason: not);
      }
    });

    test('a frame id is 8 characters, well inside the 64 the Engine takes', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true);
        async.flushMicrotasks();
        final ids = [for (final f in page.engine!.handled) '${f['id']}'];
        expect(ids, hasLength(2));
        expect(ids.every((id) => RegExp(r'^[0-9a-f]{8}$').hasMatch(id)), isTrue);
        mgr.dispose();
      });
    });

    test('every err the Engine has is a no, at once: topic, broker, size, frame, and one not known yet', () {
      fakeAsync((async) {
        for (final err in ['topic', 'broker', 'size', 'frame', 'later']) {
          final sent = <Map<String, Object?>>[];
          final door = PageDoor(sendIn: sent.add, deliver: (_, _, _) {}, acked: (_) {}, refused: (_) {});
          door.socketOpened();
          door.onOut({'id': sent.single['id'], 'ack': 1, 'engine': '4.0.0'});
          bool? ok;
          door.send(_rule, '{}', retain: true).then((v) => ok = v);
          door.onOut({'id': sent.last['id'], 'err': err});
          async.flushMicrotasks();
          expect(ok, isFalse, reason: err);
          door.socketClosed();
        }
      });
    });

    test('a broker row that is not a JSON object is refused by the Engine, and nothing is kept', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        for (final p in ['[1]', '7', '"text"', '{not json']) {
          bool? ok;
          mgr.pageDoor!.send(_rule, p, retain: true).then((v) => ok = v);
          async.flushMicrotasks();
          expect(ok, isFalse, reason: p);
        }
        expect(page.broker.containsKey(_rule), isFalse);
        mgr.dispose();
      });
    });

    test('remote/set the Engine cannot read: false at once, not after 2 s', () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        bool? ok;
        mgr.pageDoor!.send(PageDoorTopics.remoteSet, '{not json').then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        expect(page.engine!.remoteSets, isEmpty);
        // One it can read is ok, whatever it holds.
        mgr.pageDoor!.send(PageDoorTopics.remoteSet, '{"off":true}').then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        mgr.dispose();
      });
    });

    test("a late ok (the row's echo takes 2.9 s): the live frames come first, then true", () {
      fakeAsync((async) {
        final page = _withEngine(async)..echoTakes = const Duration(milliseconds: 2900);
        final mgr = _connect(async, page);
        final seen = <MqttRxMessage>[];
        mgr.subscribe(_rules).listen(seen.add);
        async.flushMicrotasks();
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 2800));
        expect(ok, isNull);
        expect(seen, isEmpty);
        expect(page.broker.containsKey(_rule), isFalse);
        async.elapse(const Duration(milliseconds: 200));
        expect(ok, isTrue);
        expect(seen.single.payload, '{"name":"x"}');
        expect(seen.single.retained, isFalse);
        mgr.dispose();
      });
    });

    test('a broker that never hands the row back: the Engine says no after 3 s, before the 5 s', () {
      fakeAsync((async) {
        final page = _withEngine(async)..brokerEchoes = false;
        final mgr = _connect(async, page);
        bool? ok;
        mgr.pageDoor!.send(_rule, '{"name":"x"}', retain: true).then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 2900));
        expect(ok, isNull);
        async.elapse(const Duration(milliseconds: 200));
        expect(ok, isFalse);
        mgr.dispose();
      });
    });

    test("someone else's extension saved or removed: the door comes back by itself", () {
      fakeAsync((async) {
        final page = _withEngine(async);
        final mgr = _connect(async, page);
        mgr.subscribe(_state);
        final doors = <PageDoorState>[];
        mgr.doorState$.listen(doors.add);
        async.flushMicrotasks();
        doors.clear();
        void request(String what, Map<String, Object?> body) => mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/$what',
          jsonEncode({...body, 'transaction': 't-$what'}),
        );
        // Zigbee2MQTT's answer does not name the extension.
        request('save', {'name': 'other.js', 'code': '// not ours'});
        async.flushMicrotasks();
        expect(doors, [PageDoorState.waiting, PageDoorState.open]);
        doors.clear();
        request('remove', {'name': 'other.js'});
        async.flushMicrotasks();
        expect(doors, [PageDoorState.noDoor, PageDoorState.open]);
        expect(_asked(async, mgr, _state), 'acked');
        // The Engine itself removed: no door, and it stays so.
        doors.clear();
        request('remove', {'name': engineExtensionName});
        async.flushMicrotasks();
        expect(doors, [PageDoorState.noDoor]);
        expect(_asked(async, mgr, _state), 'refused');
        async.elapse(const Duration(seconds: 6));
        expect(doors, [PageDoorState.noDoor]);
        expect(_asked(async, mgr, _state), 'refused');
        mgr.dispose();
      });
    });

    test('a thin snapshot right after an install: the kept rules follow as live frames', () {
      fakeAsync((async) {
        final page = FakeZ2mPage(now: () => async.getClock(DateTime(2026)).now())
          ..keptRowsTake = const Duration(milliseconds: 200);
        page.broker[_rule] = '{"name":"lamp"}';
        page.broker['zigdash/automations/rules/r2'] = '{"name":"fan"}';
        final mgr = _connect(async, page);
        final rules = <MqttRxMessage>[];
        final states = <MqttRxMessage>[];
        mgr.subscribe(_rules).listen(rules.add);
        mgr.subscribe(_state).listen(states.add);
        async.elapse(const Duration(seconds: 6));
        expect(mgr.doorState, PageDoorState.noDoor);
        mgr.publishRaw(
          'zigbee2mqtt/bridge/request/extension/save',
          jsonEncode({'name': engineExtensionName, 'code': doorEngineSource('4.0.0'), 'transaction': 't1'}),
        );
        async.flushMicrotasks();
        // Open already, with the Engine's own report and no rule yet.
        expect(mgr.doorState, PageDoorState.open);
        expect(_asked(async, mgr, _rules), 'acked');
        expect(rules, isEmpty);
        expect(EngineReport.decode(states.last.payload)!.rulesLoaded, 0);
        async.elapse(const Duration(milliseconds: 250));
        expect(rules.map((m) => m.topic), [_rule, 'zigdash/automations/rules/r2']);
        expect(rules.every((m) => !m.retained), isTrue);
        expect(mgr.liveUnder('zigdash/automations/rules/'), hasLength(2));
        expect(EngineReport.decode(states.last.payload)!.rulesLoaded, 2);
        mgr.dispose();
      });
    });
  });

  // Stage 4: read by a get (page_door_get_test.dart), where stage 2
  // refused it.
  test('a day of History on a page is read by a get, and dropped at once when left', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      final mgr = _connect(async, page);
      const day = 'zigdash/history/0x01/temperature/2026-12-21';
      mgr.subscribe(day);
      async.elapse(Duration.zero);
      expect(_asked(async, mgr, day), 'acked');
      expect(page.gets, [
        [day],
      ]);
      mgr.unsubscribe(day);
      // Gone, not held: nobody subscribed means it never completes.
      expect(_asked(async, mgr, day), 'waiting');
      mgr.dispose();
    });
  });

  test('the same page behind a real socket: hello, snapshot, an in frame and its ok', () async {
    final page = FakeZ2mPage();
    page.extensions[engineExtensionName] = doorEngineSource('4.0.0');
    page.restart();
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    page.brokerWrite(_rule, '{"name":"lamp"}');
    final server = await page.serve();
    final client = Z2mFrontendClient(Uri.parse('ws://127.0.0.1:${server.port}/api'), 'zd-io')
      ..connectTimeoutPeriod = 4000;
    final opened = client.doorState$.firstWhere((s) => s == PageDoorState.open);
    final got = <String, String>{};
    client.updates!.listen((events) {
      for (final e in events) {
        got[e.topic] = utf8.decode((e.payload as mc.MqttPublishMessage).payload.message);
      }
    });
    await client.connect();
    await opened.timeout(const Duration(seconds: 3));
    expect(client.engineVersion, '4.0.0');
    expect(await client.send(_rule, '{"name":"lamp 2"}', retain: true), isTrue);
    expect(page.broker[_rule], '{"name":"lamp 2"}');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(got[_rule], '{"name":"lamp 2"}');
    expect(got.containsKey('zigbee2mqtt/bridge/info'), isTrue);
    expect(got.keys.where((t) => t.contains('zigdash/out')), isEmpty);
    client.disconnect();
    await server.close(force: true);
  });
}

/// A broker that refuses every subscription.
class _Refuser extends mc.MqttClient {
  _Refuser() : super.withPort('h', 'c', 1883);
  final _status = mc.MqttClientConnectionStatus();
  final _updates = StreamController<List<mc.MqttReceivedMessage<mc.MqttMessage>>>();

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    _status.state = mc.MqttConnectionState.connected;
    return Future.value(_status);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;
  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates => _updates.stream;
  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) {
    onSubscribeFail?.call(topic);
    return null;
  }

  @override
  void unsubscribe(String topic, {expectAcknowledge = false}) {}
}
