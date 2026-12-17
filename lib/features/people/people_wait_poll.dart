/// ZigGate people: a screen that waits, for the owner's approval or for a
/// gate to be ready, asks again by itself (people-invite-simple.md, step A1):
/// every [peopleWaitEvery] while its waiting line shows and the app is in
/// the foreground, at most [peopleWaitPolls] times. Each ask is the screen's
/// own, silent: no spinner, no error.
library;

import 'dart:async';

/// How often a waiting screen asks again.
const peopleWaitEvery = Duration(seconds: 15);

/// How many times a waiting screen asks by itself: 10 minutes of
/// [peopleWaitEvery], about 4 of the verifier's 30 signed requests a minute.
const peopleWaitPolls = 40;

class PeopleWaitPoll {
  PeopleWaitPoll(this._ask);

  /// One silent ask; a tick while it runs is skipped.
  final Future<void> Function() _ask;

  Timer? _timer;
  var _asked = 0;
  var _waiting = false;
  var _foreground = true;
  var _asking = false;
  var _disposed = false;

  /// The asks made since the screen began waiting (or [reset]).
  int get asked => _asked;

  /// Whether the screen shows a line that waits, on a Home that isn't
  /// offline. Set on every build.
  set waiting(bool on) {
    _waiting = on;
    _arm();
  }

  /// Whether the app is in the foreground.
  set foreground(bool on) {
    _foreground = on;
    _arm();
  }

  /// Another Home on the same screen: its own [peopleWaitPolls].
  void reset() {
    _asked = 0;
    _arm();
  }

  void _arm() {
    final run = !_disposed && _waiting && _foreground && _asked < peopleWaitPolls;
    if (!run) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(peopleWaitEvery, (_) => _tick());
    }
  }

  Future<void> _tick() async {
    if (_asking || _asked >= peopleWaitPolls) return;
    _asked++;
    _asking = true;
    try {
      await _ask();
    } catch (_) {
      // Said nowhere: the next ask, a pull or the button tries again.
    } finally {
      _asking = false;
    }
    _arm();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}
