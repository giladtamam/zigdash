/// The hub's clock for one Home's connection (docs/design/gate-press.md
/// §3.3), kept by its [MqttManager]: gate presses carry it, and through the
/// relay every command is sealed with it, so a phone whose own clock is
/// wrong is still on time at the hub.
///
/// On each connection (once the Home has gates, or when a press asks) the
/// phone sends `zigdash/gate/ping {id, from}` and the Engine answers at once
/// on `zigdash/gate/pong {id, hub}`. The hub's clock is taken to be `hub` at
/// the midpoint of send and receive, both on a monotonic stopwatch; a
/// phone that slept, or whose clock was set, drops it and asks again.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'mqtt_manager.dart';
import 'mqtt_status.dart';

/// Where the phone asks for the hub's clock, and where the Engine answers.
const hubClockPingTopic = 'zigdash/gate/ping';
const hubClockPongTopic = 'zigdash/gate/pong';

class HubClock {
  HubClock(
    this._mgr, {
    DateTime Function()? now,
    Duration Function()? elapsed,
    Random? random,
    this.lostAfter = const Duration(milliseconds: 1500),
    this.spacing = const Duration(milliseconds: 1100),
    this.tries = 3,
    this.maxAge = const Duration(minutes: 10),
    this.subackWait = const Duration(seconds: 2),
    this.maxDrift = const Duration(seconds: 1),
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure() {
    if (elapsed != null) {
      _elapsed = elapsed;
    } else {
      final watch = Stopwatch()..start();
      _elapsed = () => watch.elapsed;
    }
    _status = _mgr.status$.listen(_onStatus);
  }

  final MqttManager _mgr;
  final DateTime Function() _now;
  late final Duration Function() _elapsed;
  final Random _random;

  /// A ping with no pong by then is lost, and sent again.
  final Duration lostAfter;

  /// Never two pings closer than this: the Engine answers one a second per
  /// phone.
  final Duration spacing;

  /// Pings per round; after that, no hub clock until the next round.
  final int tries;

  /// An offset older than this is measured again (in the background).
  final Duration maxAge;

  /// How long the pong subscription's SUBACK is awaited before the ping.
  final Duration subackWait;

  /// The stopwatch and the phone's clock may part by this much since the
  /// pong; more, and the offset is dropped: Android's stopwatch stands
  /// still while the phone sleeps, so after the screen was off it would
  /// give an old hub time.
  final Duration maxDrift;

  StreamSubscription<MqttStatus>? _status;
  StreamSubscription<MqttRxMessage>? _pongs;
  String? _from;
  var _gates = false;
  // A press asked for the clock on a Home with no gates (setup's check):
  // pinged for that round only.
  var _demand = false;
  bool get _wanted => _gates || _demand;

  // The connection the offset and the round belong to; -1: none yet.
  int _gen = -1;
  // The hub's clock was [_hubAtMid] at [_midAt] on the stopwatch; it is
  // asked again [maxAge] after [_measuredAt] (moved on by a round that got
  // no answer). The pong came at [_pongMono] on the stopwatch and
  // [_pongWall] on the phone's clock.
  int? _hubAtMid;
  var _midAt = Duration.zero;
  var _measuredAt = Duration.zero;
  var _pongMono = Duration.zero;
  var _pongWall = DateTime(0);

  // The round in flight: the pings sent, by id, with when each went.
  var _round = false;
  var _token = 0;
  final _out = <String, Duration>{};
  var _sent = 0;
  Duration? _lastPing;
  Timer? _timer;
  final _waiters = <Completer<void>>[];

  DateTime? _pongAt;
  int _pongGen = -1;
  final _heard = StreamController<void>.broadcast();
  var _disposed = false;

  /// The Home has gates (or none any more): with any, the clock is asked on
  /// every connection. [from] is this phone's gate id.
  void setGates(bool any, {required String from}) {
    _from = from;
    if (any == _gates || _disposed) return;
    _gates = any;
    if (any) {
      if (!_mgr.isConnected) return;
      _current();
      if (_hubAtMid == null) _start();
    } else if (!_demand) {
      _cancelRound();
      _unsubscribe();
    }
  }

  /// The hub's clock now (ms since the epoch), or null when this connection
  /// hasn't measured it yet. An old measure is redone in the background.
  int? hubNow() {
    final at = _hubAtMid;
    if (at == null || _mgr.connectionGeneration != _gen) return null;
    final e = _elapsed();
    final drift = _now().difference(_pongWall) - (e - _pongMono);
    if (drift.abs() > maxDrift) {
      // The phone slept (or its clock was set): ask again; a press waits.
      _hubAtMid = null;
      reping();
      return null;
    }
    if (e - _measuredAt > maxAge) {
      // A Home without gates keeps no clock going: a press asks again.
      if (!_gates) return null;
      reping();
    }
    return at + (e - _midAt).inMilliseconds;
  }

  /// The relay's seal time: the hub's clock once known, else the phone's
  /// (other commands never wait for it).
  int sealTime() => hubNow() ?? _now().millisecondsSinceEpoch;

  /// The hub's clock, asking for it when this connection has none, for up
  /// to [wait]; null without an answer. Only gate presses wait for it.
  Future<int?> hubTime({
    required String from,
    Duration wait = const Duration(seconds: 2),
  }) async {
    _from = from;
    final known = hubNow();
    if (known != null) return known;
    if (!_mgr.isConnected || _disposed) return null;
    _current();
    if (!_gates) _demand = true;
    _start();
    final waiter = Completer<void>();
    _waiters.add(waiter);
    try {
      await waiter.future.timeout(wait);
    } on TimeoutException {
      // No answer in time.
    } finally {
      _waiters.remove(waiter);
    }
    return hubNow();
  }

  /// Measures again (back in the foreground, an old offset); the current
  /// offset stays in use meanwhile.
  void reping() {
    if (!_wanted || !_mgr.isConnected || _round || _disposed) return;
    _start();
  }

  /// The hub answered a press `late`: this offset is wrong (the hub's clock
  /// was set after boot, or the phone slept). It is dropped and asked
  /// again, so the next press waits for the new one.
  void late() {
    _hubAtMid = null;
    if (!_mgr.isConnected || _disposed) return;
    if (!_gates) _demand = true;
    _start();
  }

  /// When the last pong of the current connection came (the phone's
  /// clock), or null: the Engine answering there is the Engine heard live
  /// (gate-press.md §4).
  DateTime? get heardAt =>
      _pongGen == _mgr.connectionGeneration ? _pongAt : null;

  /// Fires on every pong taken in.
  Stream<void> get heard => _heard.stream;

  void dispose() {
    _disposed = true;
    _cancelRound();
    unawaited(_status?.cancel());
    unawaited(_pongs?.cancel());
    unawaited(_heard.close());
  }

  // ---------------------------------------------------------------------

  void _onStatus(MqttStatus s) {
    if (s == MqttStatus.connected) {
      if (_mgr.connectionGeneration == _gen) return;
      _current();
      _start();
    } else if (!_mgr.isConnected) {
      _cancelRound();
    }
  }

  /// A new connection: the last one's offset and round are forgotten.
  void _current() {
    final gen = _mgr.connectionGeneration;
    if (gen == _gen) return;
    _gen = gen;
    _cancelRound();
    _hubAtMid = null;
    _demand = false;
    if (!_wanted) _unsubscribe();
  }

  /// A round: subscribed to the pong first, then up to [tries] pings.
  void _start() {
    if (!_wanted || !_mgr.isConnected || _round || _disposed) return;
    _current();
    _round = true;
    _sent = 0;
    final token = ++_token;
    _pongs ??= _mgr.subscribe(hubClockPongTopic).listen(_onPong);
    () async {
      try {
        await _mgr.subscribedOn(hubClockPongTopic).timeout(subackWait);
      } on TimeoutException {
        // Ping anyway: a lost pong is sent again.
      } catch (_) {
        // Refused (a page home, a broker's ACL): no pong can come, so
        // there is no hub clock here and nobody waits for one.
        if (token != _token || !_round) return;
        _measuredAt = _elapsed();
        _cancelRound();
        _demandDone();
        return;
      }
      if (token == _token && _round) _ping(token);
    }();
  }

  void _ping(int token) {
    final last = _lastPing;
    final since = last == null ? null : _elapsed() - last;
    if (since != null && since < spacing) {
      _timer?.cancel();
      _timer = Timer(spacing - since, () {
        if (token == _token && _round) _ping(token);
      });
      return;
    }
    final id = List.generate(
      12,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    final at = _elapsed();
    _out[id] = at;
    _sent++;
    _lastPing = at;
    _mgr.publishRaw(
      hubClockPingTopic,
      jsonEncode({'id': id, if (_from != null) 'from': _from}),
    );
    _timer?.cancel();
    _timer = Timer(lostAfter, () {
      if (token != _token || !_round) return;
      if (_sent < tries) {
        _ping(token);
      } else {
        // Given up: the next try waits [maxAge] (else every relay command
        // would start another round).
        _measuredAt = _elapsed();
        _cancelRound();
        _demandDone();
      }
    });
  }

  void _onPong(MqttRxMessage m) {
    // Only this connection's answers to this round's pings: a pong saved
    // or replayed from earlier names an id no longer asked.
    if (m.connectionGeneration != _gen) return;
    Object? j;
    try {
      j = jsonDecode(m.payload);
    } catch (_) {
      return;
    }
    if (j is! Map) return;
    final sent = _out[j['id']];
    final hub = j['hub'];
    if (sent == null || hub is! num || !hub.isFinite) return;
    final now = _elapsed();
    _hubAtMid = hub.round();
    _midAt = sent + (now - sent) ~/ 2;
    _measuredAt = now;
    _pongMono = now;
    _pongWall = _pongAt = _now();
    _pongGen = _gen;
    _cancelRound();
    _demandDone();
    if (!_heard.isClosed) _heard.add(null);
  }

  /// A round asked for by a press on a Home without gates is over: the
  /// pong isn't followed any more.
  void _demandDone() {
    if (!_demand || _gates) return;
    _demand = false;
    _unsubscribe();
  }

  /// Ends the round in flight (answered, given up or cut off) and wakes
  /// whoever waits for it.
  void _cancelRound() {
    _round = false;
    _token++;
    _timer?.cancel();
    _timer = null;
    _out.clear();
    for (final w in _waiters) {
      if (!w.isCompleted) w.complete();
    }
  }

  void _unsubscribe() {
    final sub = _pongs;
    if (sub == null) return;
    _pongs = null;
    unawaited(sub.cancel());
    _mgr.unsubscribe(hubClockPongTopic);
  }
}
