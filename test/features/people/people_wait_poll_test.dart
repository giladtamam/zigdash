import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/people/people_wait_poll.dart';

/// people-invite-simple.md, step A1: the poller both waiting screens share.
void main() {
  test('asks every 15 s while waiting, 40 times at most', () {
    fakeAsync((async) {
      var asks = 0;
      final poll = PeopleWaitPoll(() async => asks++)..waiting = true;
      async.elapse(const Duration(seconds: 14));
      expect(asks, 0, reason: 'not at once: the screen asked when it opened');
      async.elapse(const Duration(seconds: 1));
      expect(asks, 1);
      async.elapse(peopleWaitEvery * 100);
      expect(asks, peopleWaitPolls, reason: '10 minutes, then the button or a pull');
      expect(peopleWaitEvery * peopleWaitPolls, const Duration(minutes: 10));
      poll.dispose();
    });
  });

  test('nothing while not waiting, in the background, or after dispose', () {
    fakeAsync((async) {
      var asks = 0;
      final poll = PeopleWaitPoll(() async => asks++);
      async.elapse(peopleWaitEvery * 4);
      expect(asks, 0, reason: 'no line that waits');
      poll.waiting = true;
      async.elapse(peopleWaitEvery);
      expect(asks, 1);
      poll.foreground = false;
      async.elapse(peopleWaitEvery * 4);
      expect(asks, 1, reason: 'in the background');
      poll.foreground = true;
      async.elapse(peopleWaitEvery);
      expect(asks, 2);
      poll.waiting = false;
      async.elapse(peopleWaitEvery * 4);
      expect(asks, 2, reason: 'gates show');
      poll.waiting = true;
      poll.dispose();
      poll.waiting = true;
      async.elapse(peopleWaitEvery * 4);
      expect(asks, 2, reason: 'the screen is gone');
    });
  });

  test('a tick while an ask runs is skipped; an ask that throws stops nothing', () {
    fakeAsync((async) {
      var asks = 0;
      final hold = Completer<void>();
      final poll = PeopleWaitPoll(() async {
        asks++;
        if (asks == 1) await hold.future;
        if (asks == 2) throw StateError('no answer');
      })..waiting = true;
      async.elapse(peopleWaitEvery * 3);
      expect(asks, 1, reason: 'the first one still asking');
      hold.complete();
      async.elapse(peopleWaitEvery * 2);
      expect(asks, 3);
      poll.dispose();
    });
  });

  test('another Home on the same screen gets its own 40', () {
    fakeAsync((async) {
      var asks = 0;
      final poll = PeopleWaitPoll(() async => asks++)..waiting = true;
      async.elapse(peopleWaitEvery * 100);
      expect(asks, peopleWaitPolls);
      poll.reset();
      async.elapse(peopleWaitEvery);
      expect(asks, peopleWaitPolls + 1);
      poll.dispose();
    });
  });
}
