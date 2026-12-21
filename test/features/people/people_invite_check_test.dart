import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_screen.dart';

/// people-invite-simple.md, step A2: Invite's answer at the tap.
void main() {
  const gate = [PeopleGate(key: '0x00124b0001aaaaaa', name: 'Front')];
  const can = PeopleShareCan(), notKnown = PeopleShareNotKnown();

  /// [answers] one by one (null: no answer for this Home); [asks] counts them.
  ({Future<List<PeopleGate>?> Function() ask, List<DateTime> asks}) verifier(List<List<PeopleGate>?> answers,
      {FakeAsync? clock, Completer<void>? hold}) {
    final asks = <DateTime>[];
    var i = 0;
    Future<List<PeopleGate>?> ask() async {
      asks.add(clock?.getClock(DateTime(2026)).now() ?? DateTime(2026));
      if (hold != null) await hold.future;
      // The last answer again once they run out.
      final got = answers[i < answers.length ? i : answers.length - 1];
      i++;
      return got;
    }

    return (ask: ask, asks: asks);
  }

  PeopleShare run(FakeAsync async, Future<PeopleShare> f) {
    PeopleShare? got;
    f.then((v) => got = v);
    async.elapse(const Duration(seconds: 30));
    return got!;
  }

  test('a known None stops with its own form, the verifier not asked', () {
    fakeAsync((async) {
      final v = verifier([gate]);
      const local = PeopleShareNone(PeopleNoGateNone());
      expect(run(async, peopleInviteCheck(local: local, ask: v.ask)), same(local));
      expect(v.asks, isEmpty);
    });
  });

  test('a gate listed: go, whatever the phone says', () {
    fakeAsync((async) {
      for (final local in [can, notKnown]) {
        final v = verifier([gate]);
        expect(run(async, peopleInviteCheck(local: local, ask: v.ask)), isA<PeopleShareCan>());
        expect(v.asks, hasLength(1));
      }
    });
  });

  test('none listed, the phone unsure: stop at once', () {
    fakeAsync((async) {
      final v = verifier([const []]);
      final got = run(async, peopleInviteCheck(local: notKnown, ask: v.ask));
      expect(got, isA<PeopleShareNone>());
      expect((got as PeopleShareNone).form, isA<PeopleNoGateNone>());
      expect(v.asks, hasLength(1));
    });
  });

  test('none listed while the phone says Can: asked once more 2 s later', () {
    fakeAsync((async) {
      final still = verifier([const [], const []], clock: async);
      expect(run(async, peopleInviteCheck(local: can, ask: still.ask)), isA<PeopleShareNone>());
      expect(still.asks, hasLength(2));
      expect(still.asks[1].difference(still.asks[0]), peopleInviteAskAgain);
      final pushed = verifier([const [], gate]);
      expect(run(async, peopleInviteCheck(local: can, ask: pushed.ask)), isA<PeopleShareCan>());
      // No answer the second time: the empty list stands.
      final gone = verifier([const [], null]);
      expect(run(async, peopleInviteCheck(local: can, ask: gone.ask)), isA<PeopleShareNone>());
    });
  });

  test('no answer for this Home, or the ask failing: the phone decides', () {
    fakeAsync((async) {
      for (final local in [can, notKnown]) {
        expect(run(async, peopleInviteCheck(local: local, ask: verifier([null]).ask)), same(local));
        expect(run(async, peopleInviteCheck(local: local, ask: () async => throw StateError('x'))), same(local));
      }
    });
  });

  test('8 s run out before the first answer: the phone decides', () {
    fakeAsync((async) {
      final hold = Completer<void>();
      final v = verifier([const []], hold: hold);
      PeopleShare? got;
      peopleInviteCheck(local: notKnown, ask: v.ask).then((x) => got = x);
      async.elapse(peopleInviteCheckCap - const Duration(milliseconds: 1));
      expect(got, isNull, reason: 'still asking');
      async.elapse(const Duration(milliseconds: 1));
      expect(got, same(notKnown));
      hold.complete();
      async.flushMicrotasks();
      expect(got, same(notKnown), reason: 'a late empty answer changes nothing');
    });
  });

  test('8 s run out during the second ask: the empty list stands', () {
    fakeAsync((async) {
      final hold = Completer<void>();
      var asks = 0;
      Future<List<PeopleGate>?> ask() async {
        if (++asks == 2) await hold.future;
        return asks == 1 ? const [] : gate;
      }

      PeopleShare? got;
      peopleInviteCheck(local: can, ask: ask).then((x) => got = x);
      async.elapse(peopleInviteCheckCap);
      expect(asks, 2);
      expect(got, isA<PeopleShareNone>());
      hold.complete();
    });
  });
}
