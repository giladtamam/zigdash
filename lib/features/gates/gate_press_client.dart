/// A Home's gate presses through its Engine (docs/design/gate-press.md
/// §3.3, §3.4): the phone sends `zigdash/gate/<ieee>/press` `{id, at, expect,
/// from, n, h}` in hub time (`n` this phone's name and `h` how it came, for
/// the gate history: ziggate-history.md §2.1), at home or sealed through
/// the relay, and the Engine answers `{id, ok | why, hub}` on the gate's
/// result topic, never retained.
/// One client per Home, shared by every gate tile of the Home: one press
/// per gate at a time, and no automatic retry.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../mqtt/mqtt_manager.dart';
import 'gate.dart';
import 'gate_phone.dart';
import 'gate_tile_view.dart';

/// What the tile shows for the Engine's answer [answer] to a press (a hold
/// when [hold]). Anything this app doesn't know reads as "settings missing
/// on the hub": a retry wouldn't help.
GatePressResult gatePressResultOf(
  Map<String, Object?> answer, {
  required bool hold,
}) {
  if (answer['ok'] == true) {
    return hold ? GatePressResult.pressedHold : GatePressResult.pressed;
  }
  return switch (answer['why']) {
    'may_be_open' => GatePressResult.maybeOpen,
    'late' => GatePressResult.late,
    'busy' => GatePressResult.pressedElsewhere,
    // The ON went out and no relay report came in time: the gate may have
    // moved.
    'not_pressed' => GatePressResult.noAnswer,
    // Refused before pressing (the no-file settle, or an Engine from
    // before tile presses): nothing went out, the same press may work now.
    'not_ready' || 'unsupported' => GatePressResult.notSent,
    'stopped' => GatePressResult.engineStopped,
    // `blocked` (not a gate on the hub) and anything newer.
    _ => GatePressResult.missingOnHub,
  };
}

/// A gate's last press: its result, when it came (on the client's
/// monotonic clock) and what the tile kept with it ([keep]).
class GatePressRecord {
  const GatePressRecord(
    this.result,
    this.at, {
    this.id,
    this.keep,
    this.late = false,
  });

  final GatePressResult result;
  final Duration at;

  /// The answer came after the wait, in place of the "no answer" it left:
  /// the relay let go long before (gate-polish.md §2).
  final bool late;

  /// The press's id, while its answer may still come.
  final String? id;

  /// What the surface passed with the press (the Engine report and gate
  /// copy it saw): [GatePressResult.engineStopped] and
  /// [GatePressResult.missingOnHub] stay while that is unchanged.
  final Object? keep;
}

class GatePressClient {
  GatePressClient({
    required MqttManager mgr,
    required String phoneId,
    String Function()? phoneIdNow,
    this.phoneName,
    Duration Function()? elapsed,
    Random? random,
    this.clockWait = const Duration(seconds: 2),
    this.tapLimit = const Duration(seconds: 3),
    this.answerWait = const Duration(seconds: 7),
    this.idKeep = const Duration(seconds: 60),
    this.shownFor = const Duration(seconds: 10),
    this.pressedFor = const Duration(seconds: 3),
  }) : _mgr = mgr,
       _phoneId = phoneId,
       _phoneIdNow = phoneIdNow,
       _random = random ?? Random.secure() {
    if (elapsed != null) {
      _elapsed = elapsed;
    } else {
      final watch = Stopwatch()..start();
      _elapsed = () => watch.elapsed;
    }
  }

  final MqttManager _mgr;

  final String _phoneId;
  final String Function()? _phoneIdNow;

  /// This phone's gate id (gatePhoneId): the presses' and pings' `from`,
  /// read at each press when [phoneIdNow] is given (a long-lived headless
  /// engine sees an id renewed since, install_binding.dart).
  String get phoneId {
    try {
      return _phoneIdNow?.call() ?? _phoneId;
    } catch (_) {
      return _phoneId;
    }
  }

  /// This phone's name (gatePhoneName), read at each press so a rename in
  /// Settings applies at once: the presses' `n`, none while null.
  final String? Function()? phoneName;
  final Random _random;
  late final Duration Function() _elapsed;

  /// How long a press waits for the hub's clock.
  final Duration clockWait;

  /// A press never goes out later than this after [press] starts (no
  /// queue); a surface can pass a tighter `deadline`.
  final Duration tapLimit;

  /// How long a sent press waits for its answer (the Engine answers
  /// not_pressed at 3.5 s; the relay adds transit).
  final Duration answerWait;

  /// An answer after the wait still counts this long.
  final Duration idKeep;

  /// How long a result is shown (until the next press otherwise).
  final Duration shownFor;

  /// A press accepted: nothing to press for the hub's 3 s gap.
  final Duration pressedFor;

  final _last = <String, GatePressRecord>{};
  final _inFlight = <String>{};
  // Ids sent and not forgotten yet: gate, hold, when sent.
  final _sent = <String, ({String ieee, bool hold, Duration at})>{};
  final _waiting = <String, Completer<Map<String, Object?>?>>{};
  final _results = <String, StreamSubscription<MqttRxMessage>>{};
  final _expiry = <String, Timer>{};
  // Gates whose last result is no longer shown.
  final _expired = <String>{};
  final _changes = StreamController<String>.broadcast();
  var _disposed = false;

  /// The ieee of each gate whose press state changed.
  Stream<String> get changes => _changes.stream;

  /// The last press of gate [ieee], or null.
  GatePressRecord? record(String ieee) => _last[normalizeIeee(ieee)];

  /// The client's monotonic clock, the one [GatePressRecord.at] is on.
  Duration now() => _elapsed();

  /// Gate [ieee]'s accepted press while it shows Pressed (the hub's 3 s
  /// gap), for the line on its button (gate-polish.md §2); null otherwise.
  GatePressRun? run(String ieee) {
    final key = normalizeIeee(ieee);
    final r = _last[key];
    if (r == null || _expired.contains(key)) return null;
    if (r.result != GatePressResult.pressed &&
        r.result != GatePressResult.pressedHold) {
      return null;
    }
    return (at: r.at, now: _elapsed, late: r.late);
  }

  /// What the tile shows of gate [ieee]'s last press now: a press on its
  /// way; an accepted press for the hub's 3 s gap; "stopped" and "missing"
  /// while [keep] is what it was; anything else for [shownFor].
  GatePressResult shown(String ieee, {Object? keep}) {
    final r = record(ieee);
    if (r == null) return GatePressResult.none;
    switch (r.result) {
      case GatePressResult.sending:
        return r.result;
      case GatePressResult.engineStopped || GatePressResult.missingOnHub:
        return r.keep == keep ? r.result : GatePressResult.none;
      default:
        // Timed by its timer, so a redraw and the answer agree.
        return _expired.contains(normalizeIeee(ieee))
            ? GatePressResult.none
            : r.result;
    }
  }

  /// Presses [gate]: a hold ([hold]) may stop or close it, a tap asks the
  /// hub to press only a closed gate. Null when a press on this gate is
  /// already on its way (the tap is ignored). [keep] goes with the result.
  /// [how] is the surface, the press's `h` (none when null).
  /// The press is sent within [deadline] of this call ([tapLimit] when
  /// null), or not at all: [GatePressResult.late] (gate-press.md §3.3).
  Future<GatePressResult?> press(
    Gate gate, {
    required bool hold,
    required GateHow? how,
    Object? keep,
    Duration? deadline,
  }) async {
    final ieee = normalizeIeee(gate.ieee);
    if (_disposed || _inFlight.contains(ieee)) return null;
    final tapAt = _elapsed();
    final limit = deadline ?? tapLimit;
    Duration left() => limit - (_elapsed() - tapAt);
    if (!_mgr.isConnected || _mgr.relayLink?.hubOnline == false) {
      return _record(ieee, GatePressResult.unreachable, keep: keep);
    }
    if (left() <= Duration.zero) {
      return _record(ieee, GatePressResult.late, keep: keep);
    }
    _inFlight.add(ieee);
    _record(ieee, GatePressResult.sending, keep: keep);
    final id = _newId();
    final gen = _mgr.connectionGeneration;
    final resultTopic = GateTopics.result(ieee);
    follow(ieee);
    try {
      // The hub's clock first: asked at connect, so usually known.
      final from = phoneId;
      final known = await _mgr.hubClock.hubTime(
        from: from,
        wait: clockWait < limit ? clockWait : limit,
      );
      if (known == null) {
        // Nothing sent. The connection may have gone meanwhile: then it
        // can't reach home; a surface's deadline that ran out first is the
        // phone's lateness; else the hub's clock never answered.
        return _record(
          ieee,
          !_mgr.isConnected
              ? GatePressResult.unreachable
              : left() <= Duration.zero
              ? GatePressResult.late
              : GatePressResult.notSent,
          keep: keep,
        );
      }
      // The answer comes once, right after: be subscribed first. Past the
      // deadline nothing is sent: the phone was too late, not the hub.
      if (left() <= Duration.zero) {
        return _record(ieee, GatePressResult.late, keep: keep);
      }
      try {
        await _mgr.subscribedOn(resultTopic).timeout(left());
      } on TimeoutException {
        return _record(ieee, GatePressResult.late, keep: keep);
      } catch (_) {
        // Not subscribed to the answer: nothing sent.
        return _record(ieee, GatePressResult.notSent, keep: keep);
      }
      if (!_mgr.isConnected) {
        return _record(ieee, GatePressResult.unreachable, keep: keep);
      }
      final at = _mgr.hubClock.hubNow();
      if (_mgr.connectionGeneration != gen || at == null) {
        // A new connection (or no hub time) before sending: nothing sent.
        return _record(ieee, GatePressResult.notSent, keep: keep);
      }
      if (left() <= Duration.zero) {
        return _record(ieee, GatePressResult.late, keep: keep);
      }
      // Read before anything is registered for the answer: a name that
      // can't be read sends none, and never leaves a wait behind.
      String? name;
      try {
        name = phoneName?.call();
      } catch (_) {}
      final answer = Completer<Map<String, Object?>?>();
      _waiting[id] = answer;
      _sent[id] = (ieee: ieee, hold: hold, at: _elapsed());
      // A new connection, or none, while waiting: the press may have
      // gone, its answer won't come (never retained).
      final cut = _mgr.status$.listen((_) {
        if (_mgr.connectionGeneration != gen || !_mgr.isConnected) {
          if (!answer.isCompleted) answer.complete(null);
        }
      });
      _mgr.publishRaw(
        GateTopics.press(ieee),
        jsonEncode({
          'id': id,
          'at': at,
          'expect': hold ? 'any' : 'closed',
          'from': from,
          if (name != null && name.isNotEmpty) 'n': name,
          'h': ?how?.name,
        }),
      );
      Map<String, Object?>? got;
      try {
        got = await answer.future.timeout(answerWait, onTimeout: () => null);
      } finally {
        _waiting.remove(id);
        unawaited(cut.cancel());
      }
      if (got == null) {
        // A late answer with this id still replaces it (_onResult).
        return _record(ieee, GatePressResult.noAnswer, id: id, keep: keep);
      }
      final result = gatePressResultOf(got, hold: hold);
      if (result == GatePressResult.late) _mgr.hubClock.late();
      return _record(ieee, result, keep: keep);
    } finally {
      _inFlight.remove(ieee);
    }
  }

  /// Follows gate [ieee]'s answers for the client's life (they name the
  /// press by id, so another phone's and a replayed one are dropped). A
  /// shortcut calls it before the connection is up, so the SUBACK is in
  /// by the time it presses.
  void follow(String ieee) {
    final key = normalizeIeee(ieee);
    if (_disposed || _results.containsKey(key)) return;
    _results[key] = _mgr.subscribe(GateTopics.result(key)).listen(_onResult);
  }

  void _onResult(MqttRxMessage m) {
    Map<String, Object?>? r;
    try {
      final j = jsonDecode(m.payload);
      if (j is Map<String, Object?>) r = j;
    } catch (_) {}
    final id = r?['id'];
    if (r == null || id is! String) return;
    final sent = _sent[id];
    if (sent == null) return;
    final waiter = _waiting[id];
    if (waiter != null) {
      if (!waiter.isCompleted) waiter.complete(r);
      return;
    }
    // After the wait: it replaces the "no answer" it left, if still shown.
    final now = _last[sent.ieee];
    if (now == null ||
        now.id != id ||
        now.result != GatePressResult.noAnswer ||
        _expired.contains(sent.ieee) ||
        _elapsed() - sent.at > idKeep) {
      return;
    }
    _sent.remove(id);
    final result = gatePressResultOf(r, hold: sent.hold);
    if (result == GatePressResult.late) _mgr.hubClock.late();
    _record(sent.ieee, result, keep: now.keep, late: true);
  }

  GatePressResult _record(
    String ieee,
    GatePressResult result, {
    String? id,
    Object? keep,
    bool late = false,
  }) {
    if (_disposed) return result;
    _last[ieee] = GatePressRecord(
      result,
      _elapsed(),
      id: id,
      keep: keep,
      late: late,
    );
    _forgetOldIds();
    // Redraw when the result stops being shown.
    _expiry.remove(ieee)?.cancel();
    _expired.remove(ieee);
    final until = switch (result) {
      GatePressResult.pressed || GatePressResult.pressedHold => pressedFor,
      GatePressResult.sending ||
      GatePressResult.engineStopped ||
      GatePressResult.missingOnHub => null,
      _ => shownFor,
    };
    if (until != null) {
      _expiry[ieee] = Timer(until, () {
        _expiry.remove(ieee);
        _expired.add(ieee);
        if (!_changes.isClosed) _changes.add(ieee);
      });
    }
    if (!_changes.isClosed) _changes.add(ieee);
    return result;
  }

  void _forgetOldIds() {
    final now = _elapsed();
    _sent.removeWhere(
      (id, s) => !_waiting.containsKey(id) && now - s.at > idKeep,
    );
  }

  String _newId() =>
      List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final t in _expiry.values) {
      t.cancel();
    }
    _expiry.clear();
    for (final w in _waiting.values) {
      if (!w.isCompleted) w.complete(null);
    }
    for (final e in _results.entries) {
      unawaited(e.value.cancel());
      _mgr.unsubscribe(GateTopics.result(e.key));
    }
    _results.clear();
    unawaited(_changes.close());
  }
}
