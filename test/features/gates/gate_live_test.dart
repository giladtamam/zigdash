import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_live.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';

import 'fake_hub.dart';

EngineReport _report({int gates = 1, bool stopped = false}) => EngineReport(
  version: '3.9.0',
  runningOn: 'hub',
  rulesLoaded: 0,
  rulesUnknown: const [],
  stoppedSelf: stopped,
  at: null,
  gates: gates,
);

const _state = {'engine': '3.9.0', 'gates': 1};

/// A fake clock for the phone, moved with fake time.
class _Phone {
  _Phone(this.async);
  final FakeAsync async;
  final start = DateTime(2026, 11, 30, 12);
  DateTime now() => start.add(async.elapsed);
}

void main() {
  group('the Engine word (gate-press.md §4)', () {
    test('off, stopped, and the rest by what was heard', () {
      expect(
        gateEngineFor(
          HubEnginePhase.tooOld,
          GateEngineHeard(report: _report(), live: true),
        ),
        GateEngine.outdated,
        reason: 'Zigbee2MQTT too old: the hub needs an update',
      );
      for (final p in [
        HubEnginePhase.notInstalled,
        HubEnginePhase.needsConsent,
        HubEnginePhase.needsBroker,
      ]) {
        expect(
          gateEngineFor(p, GateEngineHeard(report: _report(), live: true)),
          GateEngine.off,
          reason: '$p',
        );
      }
      expect(
        gateEngineFor(HubEnginePhase.stoppedSelf, const GateEngineHeard()),
        GateEngine.stopped,
      );
      expect(
        gateEngineFor(
          HubEnginePhase.running,
          GateEngineHeard(report: _report(stopped: true), live: true),
        ),
        GateEngine.stopped,
      );
    });

    test('ready only with gates and heard live', () {
      for (final p in [
        null,
        HubEnginePhase.checking,
        HubEnginePhase.running,
        HubEnginePhase.paused,
      ]) {
        expect(
          gateEngineFor(p, GateEngineHeard(report: _report(), live: true)),
          GateEngine.ready,
          reason: '$p',
        );
        expect(
          gateEngineFor(p, GateEngineHeard(report: _report())),
          p == HubEnginePhase.paused
              ? GateEngine.notResponding
              : GateEngine.checking,
          reason: '$p: a retained report alone',
        );
        expect(
          gateEngineFor(p, const GateEngineHeard(live: true)),
          GateEngine.checking,
          reason: '$p: no report yet',
        );
      }
    });

    test('a live report without gates is outdated; a retained one checks', () {
      expect(
        gateEngineFor(
          HubEnginePhase.running,
          GateEngineHeard(report: _report(gates: 0), reportLive: true),
        ),
        GateEngine.outdated,
      );
      expect(
        gateEngineFor(
          HubEnginePhase.running,
          GateEngineHeard(report: _report(gates: 0)),
        ),
        GateEngine.checking,
      );
    });

    test("away: the hub off the relay, or no word from it, can't reach", () {
      expect(
        gateEngineFor(
          HubEnginePhase.running,
          GateEngineHeard(
            report: _report(),
            live: true,
            away: true,
            hubOnline: false,
          ),
        ),
        GateEngine.cantReach,
      );
      expect(
        gateEngineFor(
          HubEnginePhase.unreachable,
          const GateEngineHeard(away: true),
        ),
        GateEngine.cantReach,
      );
      expect(
        gateEngineFor(
          HubEnginePhase.running,
          GateEngineHeard(
            report: _report(),
            live: true,
            away: true,
            hubOnline: true,
          ),
        ),
        GateEngine.ready,
      );
    });
  });

  group('the Engine heard live', () {
    test('a retained report alone is not live', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          ..send(EngineTopics.state, _state, retain: true);
        final watch = GateEngineWatch(hub, now: phone.now);
        async.elapse(Duration.zero);
        expect(watch.now.report?.supportsGates, isTrue);
        expect(watch.now.live, isFalse);
        expect(watch.now.reportLive, isFalse);
        watch.dispose();
        hub.dispose();
      });
    });

    test('a live report is live for 90 s, then not', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final watch = GateEngineWatch(hub, now: phone.now);
        final seen = <bool>[];
        watch.states.listen((h) => seen.add(h.live));
        hub.send(EngineTopics.state, _state, at: phone.now());
        async.elapse(const Duration(seconds: 89));
        expect(watch.now.live, isTrue);
        expect(watch.now.reportLive, isTrue);
        async.elapse(const Duration(seconds: 1));
        expect(watch.now.live, isFalse);
        expect(seen.last, isFalse, reason: 'told when the window ended');
        watch.dispose();
        hub.dispose();
      });
    });

    test('saved or from an earlier connection: not live', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final watch = GateEngineWatch(hub, now: phone.now);
        hub.send(EngineTopics.state, _state, gen: -1, at: phone.now());
        async.elapse(Duration.zero);
        expect(watch.now.live, isFalse);
        hub.send(EngineTopics.state, _state, at: phone.now());
        async.elapse(Duration.zero);
        expect(watch.now.live, isTrue);
        hub.reconnect();
        async.elapse(Duration.zero);
        expect(watch.now.live, isFalse);
        watch.dispose();
        hub.dispose();
      });
    });

    test('a pong counts: live at once, no 30 s state pass needed; '
        'with no report after it, not live after 90 s', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now, elapsed: () => async.elapsed)
          ..send(EngineTopics.state, _state, retain: true)
          ..answerPings(() => 1);
        final watch = GateEngineWatch(hub, now: phone.now);
        async.elapse(Duration.zero);
        expect(watch.now.live, isFalse);
        hub.setGates({'0x1'}, from: 'p');
        async.elapse(Duration.zero);
        expect(watch.now.live, isTrue);
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.ready,
        );
        async.elapse(const Duration(seconds: 90));
        expect(watch.now.live, isFalse);
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.checking,
        );
        watch.dispose();
        hub.dispose();
      });
    });

    test("a dropped connection is never live: Can't reach the gate; the app's "
        'first connection coming up is still Checking…', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final watch = GateEngineWatch(hub, now: phone.now);
        hub.send(EngineTopics.state, _state, at: phone.now());
        async.elapse(const Duration(seconds: 5));
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.ready,
        );
        hub.drop();
        async.elapse(Duration.zero);
        expect(watch.now.live, isFalse);
        // A quick reconnect's grace first.
        expect(watch.now.lost, isFalse);
        async.elapse(const Duration(seconds: 5));
        expect(watch.now.lost, isTrue);
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.cantReach,
        );
        hub.generation = 0; // no connection yet in this session
        expect(watch.now.lost, isFalse);
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.checking,
        );
        watch.dispose();
        hub.dispose();
      });
    });

    test("a quick reconnect never says Can't reach the gate", () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final watch = GateEngineWatch(hub, now: phone.now);
        final words = <GateEngine>[];
        final sub = watch.states.listen(
          (h) => words.add(gateEngineFor(HubEnginePhase.running, h)),
        );
        hub.send(EngineTopics.state, _state, at: phone.now());
        async.elapse(const Duration(seconds: 5));
        hub.drop();
        async.elapse(const Duration(milliseconds: 4500));
        hub.reconnect();
        async.elapse(const Duration(seconds: 5));
        expect(words, isNot(contains(GateEngine.cantReach)));
        // A drop that lasts says so when the grace ends, with no other event.
        hub.drop();
        async.elapse(const Duration(seconds: 5));
        expect(words.last, GateEngine.cantReach);
        unawaited(sub.cancel());
        watch.dispose();
        hub.dispose();
      });
    });

    test('a tile built mid-switch waits out the same grace; every try '
        'failed says so at once', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        hub.drop();
        async.elapse(const Duration(seconds: 3));
        final watch = GateEngineWatch(hub, now: phone.now);
        expect(watch.now.lost, isFalse, reason: 'dropped 3 s ago');
        async.elapse(const Duration(seconds: 2));
        expect(watch.now.lost, isTrue);
        hub.reconnect();
        async.elapse(Duration.zero);
        hub.drop();
        hub.statusNow = MqttStatus.error;
        expect(watch.now.lost, isTrue, reason: 'no grace for an error');
        watch.dispose();
        hub.dispose();
      });
    });

    test('a dead Engine: its report kept, silent past 90 s (paused): Not '
        'responding', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          ..send(EngineTopics.state, _state, retain: true);
        final watch = GateEngineWatch(hub, now: phone.now);
        async.elapse(Duration.zero);
        // Right after connecting: waiting for its first word.
        expect(
          gateEngineFor(HubEnginePhase.running, watch.now),
          GateEngine.checking,
        );
        // engineViewProvider says paused 90 s after the kept report.
        async.elapse(const Duration(seconds: 91));
        expect(
          gateEngineFor(HubEnginePhase.paused, watch.now),
          GateEngine.notResponding,
        );
        watch.dispose();
        hub.dispose();
      });
    });

    test('away: follows whether the hub is on the relay', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final relay = FakeRelayLink(hubOnline: true);
        final hub = FakeHub(now: phone.now)
          ..endpoint = MqttEndpoint.relay
          ..relay = relay;
        final watch = GateEngineWatch(hub, now: phone.now);
        final seen = <bool?>[];
        watch.states.listen((h) => seen.add(h.hubOnline));
        async.elapse(Duration.zero);
        expect(watch.now.away, isTrue);
        relay.say(false);
        async.elapse(Duration.zero);
        expect(seen.last, isFalse);
        watch.dispose();
        hub.dispose();
      });
    });
  });

  group("a Shelly gate's state", () {
    const topic = 'zigdash/gate/shelly1g4-a0b1c2d3e4f5/state';
    Map<String, Object?> st({bool? input, bool? online}) => {
      'v': 1,
      'output': false,
      'input': input,
      'online': online,
      'at': 1,
    };

    test('its input is the value, online false is offline', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          ..send(
            topic,
            st(input: false, online: true),
            retain: true,
            handedOver: true,
          );
        final watch = GateSensorWatch(
          hub,
          topic,
          'input',
          now: phone.now,
          shelly: true,
        );
        async.elapse(Duration.zero);
        expect(watch.now.value, false);
        expect(watch.now.offline, isFalse);
        hub.send(topic, st(input: true, online: false), at: phone.now());
        async.elapse(Duration.zero);
        expect(watch.now.value, true);
        expect(watch.now.offline, isTrue);
        expect(watch.now.heardAt, phone.now());
        // Not heard yet by the hub: no value; online unknown isn't offline.
        hub.send(topic, st(), at: phone.now());
        async.elapse(Duration.zero);
        expect(watch.now.value, isNull);
        expect(watch.now.offline, isFalse);
        // Anything else changes nothing.
        hub.send(topic, {'v': 2, 'input': true, 'online': false});
        hub.send(topic, 'not json');
        async.elapse(Duration.zero);
        expect(watch.now.value, isNull);
        expect(watch.now.offline, isFalse);
        watch.dispose();
        hub.dispose();
      });
    });
  });

  group('the door sensor', () {
    const topic = 'zigbee2mqtt/Gate door';

    test('a kept closed value is offered at once; kept messages alone '
        'never make it fresh or silent', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          // Kept on the broker for hours, never heard live by this app.
          ..send(
            topic,
            {'contact': true},
            retain: true,
            handedOver: true,
            at: phone.now().subtract(const Duration(hours: 5)),
          );
        final watch = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(watch.now.value, true);
        expect(watch.now.silent, isFalse, reason: 'only 0 s of connection');
        async.elapse(const Duration(hours: 3));
        expect(watch.now.silent, isFalse);
        final seen = <bool>[];
        watch.states.listen((s) => seen.add(s.silent));
        async.elapse(const Duration(milliseconds: 2));
        expect(watch.now.silent, isTrue, reason: 'none live in 3 h');
        expect(seen.last, isTrue, reason: 'told when it went silent');
        // A replay of the kept value (a later subscriber) changes nothing.
        hub.send(topic, {'contact': true}, handedOver: true, at: phone.now());
        async.elapse(Duration.zero);
        expect(watch.now.silent, isTrue);
        expect(watch.now.heardAt, isNull, reason: 'kept, never live');
        final liveAt = phone.now();
        hub.send(topic, {'contact': false}, at: liveAt);
        async.elapse(Duration.zero);
        expect(watch.now.silent, isFalse);
        expect(watch.now.value, false);
        expect(watch.now.heardAt, liveAt);
        // A new connection hasn't heard it yet: its silent count starts
        // over; Last seen stays this session's report.
        hub.reconnect();
        async.elapse(Duration.zero);
        expect(watch.now.silent, isFalse);
        expect(watch.now.heardAt, liveAt);
        watch.dispose();
        hub.dispose();
      });
    });

    test('counted from the connection, not the watch: a tile shown again '
        'never makes a silent sensor fresh', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          ..connectedSince = phone.now().subtract(const Duration(hours: 4))
          ..send(topic, {'contact': true}, retain: true, handedOver: true);
        final first = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(first.now.silent, isTrue, reason: 'none live in 4 h');
        first.dispose();
        final again = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(again.now.silent, isTrue);
        expect(again.now.value, true);
        // A new connection starts its own count.
        hub.reconnect();
        async.elapse(Duration.zero);
        expect(again.now.silent, isFalse);
        again.dispose();
        hub.dispose();
      });
    });

    test('Last seen: a live report heard before the watch, then handed '
        'over only as kept, still counts', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          ..connectedSince = phone.now().subtract(const Duration(hours: 4));
        // Live while nothing watched it (the broker keeps it too).
        final liveAt = phone.now();
        hub.send(topic, {'contact': true}, retain: true, at: liveAt);
        async.elapse(const Duration(hours: 1));
        // The page opens: its subscribe gets only the kept copy.
        final watch = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(watch.now.value, true);
        expect(watch.now.heardAt, liveAt);
        expect(
          watch.now.silent,
          isFalse,
          reason: 'heard live on this connection 1 h ago',
        );
        async.elapse(const Duration(hours: 2, milliseconds: 2));
        expect(watch.now.silent, isTrue);
        expect(watch.now.heardAt, liveAt, reason: 'Last seen 3 h ago');
        watch.dispose();
        hub.dispose();
      });
    });

    test('Last seen survives a rebuilt watch that hears only the kept '
        'copy', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final first = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(const Duration(minutes: 10));
        final liveAt = phone.now();
        hub.send(topic, {'contact': true}, retain: true, at: liveAt);
        async.elapse(Duration.zero);
        expect(first.now.heardAt, liveAt);
        first.dispose();
        async.elapse(const Duration(seconds: 5));
        final again = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(again.now.heardAt, liveAt);
        async.elapse(const Duration(hours: 3));
        expect(again.now.silent, isTrue);
        expect(again.now.heardAt, liveAt);
        again.dispose();
        hub.dispose();
      });
    });

    test('Last seen is this app session\'s: kept over a reconnect (the '
        'silent count starts over), never a value saved from before', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now)
          // Saved from an earlier session.
          ..send(topic, {'contact': true}, gen: -1, at: phone.now());
        final watch = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(watch.now.heardAt, isNull, reason: 'saved, never live');
        final liveAt = phone.now();
        hub.send(topic, {'contact': true}, at: liveAt);
        async.elapse(const Duration(hours: 1));
        hub.reconnect();
        async.elapse(Duration.zero);
        expect(watch.now.heardAt, liveAt);
        expect(watch.now.silent, isFalse);
        async.elapse(const Duration(hours: 3, milliseconds: 2));
        expect(watch.now.silent, isTrue, reason: 'none on this connection');
        expect(watch.now.heardAt, liveAt);
        // A watch built on the new connection: the same.
        final later = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(Duration.zero);
        expect(later.now.heardAt, liveAt);
        expect(later.now.silent, isTrue);
        later.dispose();
        watch.dispose();
        hub.dispose();
      });
    });

    test('silent 3 h after its last live message; a new connection starts '
        'over', () {
      fakeAsync((async) {
        final phone = _Phone(async);
        final hub = FakeHub(now: phone.now);
        final watch = GateSensorWatch(hub, topic, 'contact', now: phone.now);
        async.elapse(const Duration(hours: 2));
        hub.send(topic, {'battery': 90}, at: phone.now());
        async.elapse(const Duration(hours: 3));
        expect(watch.now.silent, isFalse);
        expect(watch.now.value, isNull, reason: 'no contact reading yet');
        async.elapse(const Duration(minutes: 1));
        expect(watch.now.silent, isTrue);
        hub.reconnect();
        async.elapse(Duration.zero);
        expect(watch.now.silent, isFalse);
        watch.dispose();
        hub.dispose();
      });
    });
  });
}
