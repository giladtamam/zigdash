import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/mqtt/hub_clock.dart';

import '../features/gates/fake_hub.dart';

const _hub0 = 1764504000000; // the hub's clock at the start of each test

/// The hub's clock as the fake Engine reads it: [_hub0] plus fake time.
int Function() _hubClockOf(FakeAsync async) =>
    () => _hub0 + async.elapsed.inMilliseconds;

List<Map<String, Object?>> _pings(FakeHub hub) => hub.pings;

void main() {
  FakeHub hubIn(FakeAsync async, {DateTime Function()? now}) {
    // The phone's clock runs with the stopwatch unless a test moves it.
    final hub = FakeHub(
      elapsed: () => async.elapsed,
      now: now ?? () => DateTime(2026, 11, 30, 12).add(async.elapsed),
    );
    addTearDown(hub.dispose);
    return hub;
  }

  test('the pong is subscribed (SUBACK) before the first ping', () {
    fakeAsync((async) {
      final hub = hubIn(async)..ackDelay = const Duration(milliseconds: 300);
      hub.setGates({'0x1'}, from: 'phone-a');
      async.elapse(Duration.zero);
      expect(hub.open, contains(hubClockPongTopic));
      async.elapse(const Duration(milliseconds: 200));
      expect(_pings(hub), isEmpty, reason: 'no SUBACK yet');
      async.elapse(const Duration(milliseconds: 150));
      expect(_pings(hub), hasLength(1));
      expect(_pings(hub).single['from'], 'phone-a');
      expect(_pings(hub).single['id'], isA<String>());
    });
  });

  test('the offset is taken at the midpoint of send and receive', () {
    fakeAsync((async) {
      final hub = hubIn(async);
      // The hub's clock runs 7 minutes behind; the answer is stamped at
      // the 200 ms midpoint of a 400 ms round trip and arrives at 400 ms.
      const behind = _hub0 - 420000;
      hub.answerPings(
        () => behind + async.elapsed.inMilliseconds - 200,
        roundTrip: const Duration(milliseconds: 400),
      );
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), isNull);
      async.elapse(const Duration(milliseconds: 400));
      expect(hub.hubClock.hubNow(), behind + 400);
      async.elapse(const Duration(seconds: 1));
      expect(hub.hubClock.hubNow(), behind + 1400);
    });
  });

  test('a lost ping is sent again after 1.5 s, three at most, then none', () {
    fakeAsync((async) {
      final hub = hubIn(async);
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(1));
      async.elapse(const Duration(milliseconds: 1400));
      expect(_pings(hub), hasLength(1));
      async.elapse(const Duration(milliseconds: 100));
      expect(_pings(hub), hasLength(2));
      async.elapse(const Duration(milliseconds: 1500));
      expect(_pings(hub), hasLength(3));
      async.elapse(const Duration(seconds: 10));
      expect(_pings(hub), hasLength(3));
      expect(hub.hubClock.hubNow(), isNull);
      // Each ping its own id; a late pong to one of them is no longer
      // taken once the round has given up.
      final ids = {for (final p in _pings(hub)) p['id']};
      expect(ids, hasLength(3));
      hub.send(hubClockPongTopic, {'id': _pings(hub).first['id'], 'hub': 1});
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), isNull);
    });
  });

  test('never two pings within 1.1 s', () {
    fakeAsync((async) {
      final hub = hubIn(async)..answerPings(_hubClockOf(async));
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(1));
      expect(hub.hubClock.hubNow(), isNotNull);
      hub.hubClock.reping();
      hub.hubClock.reping();
      async.elapse(const Duration(milliseconds: 1000));
      expect(_pings(hub), hasLength(1));
      async.elapse(const Duration(milliseconds: 100));
      expect(_pings(hub), hasLength(2));
    });
  });

  test('the phone clock moving apart from the stopwatch (asleep, or set) '
      'drops the offset; a press waits for the new pong', () {
    fakeAsync((async) {
      var phone = DateTime(2026, 11, 30, 12);
      var slept = Duration.zero;
      final hub = hubIn(async, now: () => phone.add(async.elapsed + slept))
        // The hub's clock runs with real time, sleep included.
        ..answerPings(() => _hub0 + (async.elapsed + slept).inMilliseconds);
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), _hub0);
      // A little jitter is fine.
      slept = const Duration(milliseconds: 900);
      expect(hub.hubClock.hubNow(), _hub0);
      // The screen was off for a minute: Android's stopwatch stood still.
      slept = const Duration(seconds: 60);
      final pings = hub.pings.length;
      int? got;
      hub.hubClock.hubTime(from: 'p').then((t) => got = t);
      async.elapse(Duration.zero);
      expect(got, isNull, reason: 'never the old offset');
      async.elapse(const Duration(milliseconds: 1100));
      expect(hub.pings, hasLength(pings + 1));
      expect(got, _hub0 + 60000 + 1100);
      // The phone's clock set by an hour: asked again too, never wrong.
      phone = phone.add(const Duration(hours: 1));
      expect(hub.hubClock.hubNow(), isNull);
    });
  });

  test('a round with no answer backs off for 10 min (relay commands '
      'would start one each)', () {
    fakeAsync((async) {
      final hub = hubIn(async)..answerPings(_hubClockOf(async));
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(hub.pings, hasLength(1));
      // The Engine stops answering.
      hub.answerPings(_hubClockOf(async), roundTrip: const Duration(days: 1));
      async.elapse(const Duration(minutes: 10, seconds: 1));
      expect(hub.hubClock.sealTime(), isNotNull);
      async.elapse(const Duration(seconds: 5));
      expect(hub.pings, hasLength(4), reason: 'one round of three');
      for (var i = 0; i < 50; i++) {
        hub.hubClock.sealTime();
        async.elapse(const Duration(seconds: 10));
      }
      expect(hub.pings, hasLength(4), reason: 'backed off');
      async.elapse(const Duration(minutes: 2));
      hub.hubClock.sealTime();
      async.elapse(Duration.zero);
      expect(hub.pings, hasLength(5));
    });
  });

  test('late: the offset is dropped and asked again', () {
    fakeAsync((async) {
      final hub = hubIn(async)..answerPings(_hubClockOf(async));
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(const Duration(seconds: 2));
      expect(hub.hubClock.hubNow(), isNotNull);
      hub.hubClock.late();
      expect(hub.hubClock.hubNow(), isNull);
      async.elapse(Duration.zero);
      expect(hub.pings, hasLength(2));
      expect(hub.hubClock.hubNow(), _hub0 + 2000);
    });
  });

  test('pings again when asked (resume, a late answer) and after 10 min', () {
    fakeAsync((async) {
      final hub = hubIn(async)..answerPings(_hubClockOf(async));
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(1));
      async.elapse(const Duration(seconds: 5));
      hub.hubClock.reping();
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(2));
      async.elapse(const Duration(minutes: 9));
      hub.hubClock.hubNow();
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(2), reason: 'under 10 min old');
      async.elapse(const Duration(minutes: 1, seconds: 1));
      // Still answers from the old offset while measuring again.
      expect(hub.hubClock.hubNow(), isNotNull);
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(3));
    });
  });

  test('a new connection forgets the offset and measures again', () {
    fakeAsync((async) {
      final hub = hubIn(async)
        ..ackDelay = const Duration(milliseconds: 50)
        ..answerPings(_hubClockOf(async));
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(const Duration(milliseconds: 60));
      expect(hub.hubClock.hubNow(), isNotNull);
      expect(hub.hubClock.heardAt, isNotNull);
      async.elapse(const Duration(seconds: 3));
      hub.reconnect();
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), isNull);
      expect(hub.hubClock.heardAt, isNull);
      expect(_pings(hub), hasLength(1), reason: "the new SUBACK first");
      async.elapse(const Duration(milliseconds: 60));
      expect(_pings(hub), hasLength(2));
      expect(hub.hubClock.hubNow(), isNotNull);
    });
  });

  test('a pong from an earlier connection or for another id is ignored', () {
    fakeAsync((async) {
      final hub = hubIn(async);
      hub.setGates({'0x1'}, from: 'p');
      async.elapse(Duration.zero);
      final id = _pings(hub).single['id'];
      hub.send(hubClockPongTopic, {'id': 'someone-else', 'hub': 1});
      hub.send(hubClockPongTopic, {'id': id, 'hub': 1}, gen: 0);
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), isNull);
      hub.send(hubClockPongTopic, {'id': id, 'hub': 1000});
      async.elapse(Duration.zero);
      expect(hub.hubClock.hubNow(), 1000);
    });
  });

  test(
    'starts when the first gate appears mid-connection, stops with none',
    () {
      fakeAsync((async) {
        final hub = hubIn(async)..answerPings(_hubClockOf(async));
        hub.hubClock; // made, connected, no gates
        async.elapse(const Duration(seconds: 5));
        expect(_pings(hub), isEmpty);
        expect(hub.open, isNot(contains(hubClockPongTopic)));
        hub.setGates({'0x1'}, from: 'p');
        async.elapse(Duration.zero);
        expect(_pings(hub), hasLength(1));
        hub.setGates({}, from: 'p');
        expect(hub.open, isNot(contains(hubClockPongTopic)));
        // No gates: a reconnect pings nothing.
        hub.reconnect();
        async.elapse(const Duration(seconds: 5));
        expect(_pings(hub), hasLength(1));
      });
    },
  );

  test('asked by a press on a Home without gates: the pong is let go after '
      'its round', () {
    fakeAsync((async) {
      final hub = hubIn(async)..answerPings(_hubClockOf(async));
      int? got;
      hub.hubClock.hubTime(from: 'p').then((t) => got = t);
      async.elapse(Duration.zero);
      expect(got, _hub0);
      expect(hub.open, isNot(contains(hubClockPongTopic)));
      // An old offset isn't used there: the next press asks again.
      async.elapse(const Duration(minutes: 11));
      expect(hub.hubClock.hubNow(), isNull);
      hub.hubClock.hubTime(from: 'p').then((t) => got = t);
      async.elapse(Duration.zero);
      expect(got, _hub0 + 660000);
      expect(hub.pings, hasLength(2));
      expect(hub.open, isNot(contains(hubClockPongTopic)));
    });
  });

  test('a press waits up to 2 s for the hub time, asking on demand', () {
    fakeAsync((async) {
      final hub = hubIn(async);
      int? got = -1;
      hub.hubClock
          .hubTime(from: 'p')
          .then((t) => got = t); // no gates: asked for this press
      async.elapse(Duration.zero);
      expect(_pings(hub), hasLength(1));
      async.elapse(const Duration(milliseconds: 1999));
      expect(got, -1);
      async.elapse(const Duration(milliseconds: 1));
      expect(got, isNull);

      hub.answerPings(_hubClockOf(async));
      hub.hubClock.hubTime(from: 'p').then((t) => got = t);
      // The next ping keeps the 1.1 s spacing; the answer comes in time.
      async.elapse(const Duration(seconds: 1));
      expect(got, _hub0 + async.elapsed.inMilliseconds);
    });
  });

  test('not connected: no hub time, and no ping', () {
    fakeAsync((async) {
      final hub = hubIn(async)..connected = false;
      int? got = -1;
      hub.hubClock.hubTime(from: 'p').then((t) => got = t);
      async.elapse(Duration.zero);
      expect(got, isNull);
      expect(_pings(hub), isEmpty);
    });
  });
}
