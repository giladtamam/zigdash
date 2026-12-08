/// ZigGate people: whether a gate in a people Home is open (people P15).
/// The verifier answers one state ask per person every 10 s (gates.mjs), and
/// the Engine counts every answer, so the phone asks only when a tile is
/// shown and for 60 s after a press, never more often than every 10 s for
/// all its tiles together.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'people_client.dart';

/// At most one state ask this often, for all of the person's gates.
const peopleStateGap = Duration(seconds: 10);

/// How long a press keeps its gate's state asked for.
const peopleStateAfterPress = Duration(seconds: 60);

typedef PeopleGateKey = ({String home, String gate});

/// The last state of each gate asked about: open, closed or unknown. A gate
/// whose state is unavailable isn't in it.
class PeopleGateStates extends Notifier<Map<PeopleGateKey, String>> {
  final _queue = <PeopleGateKey>{}; // in order asked

  /// Pressed within the last minute: asked again and again, in turn.
  final _watching = <PeopleGateKey, Timer>{};
  Timer? _cooling;
  var _asking = false;
  var _turn = 0;
  var _disposed = false;

  @override
  Map<PeopleGateKey, String> build() {
    ref.onDispose(() {
      _disposed = true;
      _cooling?.cancel();
      for (final t in _watching.values) {
        t.cancel();
      }
    });
    return const {};
  }

  /// A tile is shown: its gate's state, once.
  void shown(PeopleGateKey key) {
    _queue.add(key);
    _next();
  }

  /// The tile is gone: nothing more asked for it.
  void hidden(PeopleGateKey key) {
    _queue.remove(key);
    _watching.remove(key)?.cancel();
  }

  /// Pressed: its state asked for the next minute.
  void pressed(PeopleGateKey key) {
    _watching.remove(key)?.cancel();
    _watching[key] = Timer(peopleStateAfterPress, () => _watching.remove(key));
    _queue.add(key);
    _next();
  }

  Future<void> _next() async {
    if (_asking || _cooling != null) return;
    PeopleGateKey? key;
    if (_queue.isNotEmpty) {
      key = _queue.first;
      _queue.remove(key);
    } else if (_watching.isNotEmpty) {
      key = _watching.keys.elementAt(_turn++ % _watching.length);
    }
    if (key == null) return;
    _asking = true;
    String? got;
    try {
      got = await ref.read(peopleClientProvider).gateState(key.home, key.gate);
    } catch (_) {
      // No state is shown, never an error.
    }
    _asking = false;
    if (_disposed) return;
    // Unavailable: no state shown. No answer: the last one stays.
    if (got == 'unavailable') state = {...state}..remove(key);
    if (got != null && got != 'unavailable') state = {...state, key: got};
    _cooling = Timer(peopleStateGap, () {
      _cooling = null;
      _next();
    });
  }
}

final peopleGateStatesProvider =
    NotifierProvider<PeopleGateStates, Map<PeopleGateKey, String>>(PeopleGateStates.new);
