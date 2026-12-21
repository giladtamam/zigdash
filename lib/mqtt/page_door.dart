// The page door (docs/design/plus-all-z2m.md §1): how a Home reached
// through Zigbee2MQTT's page talks to ZigDash Engine without a broker.
//
// In: a frame on `<base>/zigdash/in`, which Zigbee2MQTT hands to its
// extensions and never publishes. Out: the Engine announces a frame on
// `<base>/bridge/zigdash/out`, which reaches every page client and never
// the broker. No dart:io here: MqttManager is also built for the web.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

/// Whether the Engine answers on the page.
enum PageDoorState {
  /// A hello is out and not answered yet.
  waiting,

  /// The Engine answered: its topics are served.
  open,

  /// No answer 5 s after a hello, or the socket closed: no Engine that
  /// knows the door.
  noDoor,
}

/// What [MqttManager] and the Engine's screens need from the page
/// connection (z2m_frontend_client.dart), without importing it.
abstract interface class PageDoorLink {
  PageDoorState get doorState;

  /// Every change of [doorState], told synchronously.
  Stream<PageDoorState> get doorState$;

  /// The Engine's version from its last answer; null before one.
  String? get engineVersion;

  /// Back to [PageDoorState.waiting] with a new hello: after the Engine
  /// was installed or updated on this connection.
  void rehello();

  /// Sends [payload] for [topic] through the door and waits for the
  /// Engine's `ok`. False at once without an open door or for a topic the
  /// door doesn't take; false on `err`, when the socket closes, when the
  /// door turns [PageDoorState.noDoor], or after [within] (5 s; 2 s for
  /// `zigdash/remote/set`).
  Future<bool> send(
    String topic,
    String payload, {
    bool retain = false,
    Duration? within,
  });
}

/// The door's list (§1): everything else under `zigdash/` is refused.
/// Kept equal to the Engine's (`doorRow` and `DOOR_DAY_RE` in
/// hub/src/door.js): what this list refuses is never sent, what it takes
/// the Engine takes.
///
/// The Engine answers an in frame `{"id", "ok": 1}` or `{"id", "err"}`,
/// where err is `topic` (off the list), `broker` (the home's broker did
/// not take it), `size` (over 64 KB) or `frame` (anything else: a broker
/// row that is not a JSON object or empty, a handler that threw). To the
/// app every err is the same "no". A frame's id is 1 to 64 characters.
abstract final class PageDoorTopics {
  /// Without the base topic: the page adds it.
  static const inFrame = 'zigdash/in';
  static const outFrame = 'bridge/zigdash/out';

  static const _rules = 'zigdash/automations/rules/';
  static const remoteSet = 'zigdash/remote/set';

  /// A rule's topic: its id is one level of letters, digits, `_` and `-`.
  static final _rule = RegExp(r'^zigdash/automations/rules/[A-Za-z0-9_-]+$');

  /// One reading's day, `zigdash/history/<ieee>/<attr>/<date>`: an exact
  /// topic, never the recorder's own (`bridge/…`, `tally/…`).
  static final _day = RegExp(
    r'^zigdash/history/(?!bridge/|tally/)[^/+#\u0000]+/[^/+#\u0000]+/\d{4}-\d{2}-\d{2}$',
  );

  /// The Engine takes [topic] from the page.
  static bool takesIn(String topic) {
    if (_rule.hasMatch(topic)) return true;
    return const {
      'zigdash/automations/meta',
      'zigdash/automations/control',
      remoteSet,
      'zigdash/history/config',
    }.contains(topic);
  }

  /// The Engine sends [filter]'s topics to the page (snapshot and live):
  /// one of its exact topics, or every rule (`…/rules/+`).
  static bool sendsOut(String filter) {
    if (filter == '$_rules+' || _rule.hasMatch(filter)) return true;
    return const {
      'zigdash/automations/meta',
      'zigdash/automations/state',
      'zigdash/automations/recent',
      'zigdash/history/config',
      'zigdash/history/bridge/state',
    }.contains(filter);
  }

  /// A day of one reading's History: read by a get, never subscribed.
  static bool isHistoryRecord(String topic) => _day.hasMatch(topic);
}

/// The door's state machine for one page socket: the hello, the snapshot,
/// what is subscribed, and every `ok` waited for. No socket here; the
/// client passes frames in and out.
class PageDoor implements PageDoorLink {
  PageDoor({
    required void Function(Map<String, Object?> frame) sendIn,
    required void Function(String topic, String payload, bool retained)
    deliver,
    required void Function(String filter) acked,
    required void Function(String filter) refused,
    this.helloWait = const Duration(seconds: 5),
    this.replayWait = const Duration(milliseconds: 500),
    this.okWait = const Duration(seconds: 5),
    this.remoteOkWait = const Duration(seconds: 2),
    this.getWait = const Duration(seconds: 10),
    Random? random,
  }) : _sendIn = sendIn,
       _deliver = deliver,
       _acked = acked,
       _refused = refused,
       _random = random ?? Random.secure();

  /// The most a frame's payload may weigh.
  static const maxPayloadBytes = 64 * 1024;

  final void Function(Map<String, Object?> frame) _sendIn;
  final void Function(String topic, String payload, bool retained) _deliver;
  final void Function(String filter) _acked;
  final void Function(String filter) _refused;
  final Random _random;

  final Duration helloWait;
  final Duration replayWait;
  final Duration okWait;
  final Duration remoteOkWait;

  /// How long a History get may go without `done` or `err`.
  final Duration getWait;

  /// The most day topics one get may ask for (the Engine's limit).
  static const maxGetTopics = 64;

  final _states = StreamController<PageDoorState>.broadcast(sync: true);
  var _state = PageDoorState.waiting;
  var _socketOpen = false;
  var _closed = false;

  /// The hello in flight: its snapshot frames and its ack carry this id.
  String? _helloId;
  Timer? _helloTimer;

  /// Zigbee2MQTT's replay at connect is over: base-topic frames are live.
  var _replayOver = false;
  Timer? _replayTimer;

  /// The on-list filters held, in the order they came.
  final _filters = <String>{};
  final _pending = <String, _PendingOk>{};

  /// History's day topics asked for in this turn of the event loop: sent
  /// as gets at its end, held while the door waits.
  final _days = <String>{};
  Timer? _daysTimer;

  /// The gets in flight, by their id.
  final _gets = <String, _Get>{};

  @override
  String? engineVersion;

  @override
  PageDoorState get doorState => _state;

  @override
  Stream<PageDoorState> get doorState$ => _states.stream;

  /// Base-topic frames still count as kept, not live (§1, "Replay end").
  bool get replaying => !_replayOver;

  void _set(PageDoorState next) {
    if (_state == next) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  String _newId() => [
    for (var i = 0; i < 8; i++) _random.nextInt(16).toRadixString(16),
  ].join();

  /// The socket opened: the replay's half second starts, and the hello
  /// goes out (its answer can only come after the whole replay).
  void socketOpened() {
    if (_closed || _socketOpen) return;
    _socketOpen = true;
    _replayTimer = Timer(replayWait, () => _replayOver = true);
    _hello();
  }

  void _hello() {
    _helloTimer?.cancel();
    final id = _helloId = _newId();
    _helloTimer = Timer(helloWait, () {
      if (_helloId != id) return;
      _helloId = null;
      // Already told when the hello followed a removal.
      if (_state != PageDoorState.noDoor) _noDoor();
    });
    _sendIn({'id': id, 'hello': 1});
  }

  @override
  void rehello() {
    if (_closed || !_socketOpen) return;
    _failPending();
    _failGets();
    // Waiting first: whoever asks about a filter meanwhile waits for the
    // answer instead of reading the last refusal.
    _set(PageDoorState.waiting);
    _hello();
  }

  void _noDoor() {
    _set(PageDoorState.noDoor);
    _failPending();
    _failGets();
    final days = _days.toList();
    _days.clear();
    for (final f in [..._filters, ...days]) {
      _refused(f);
    }
  }

  /// Every get in flight ends refused: what it brought so far is dropped.
  void _failGets() {
    final gets = _gets.values.toList();
    _gets.clear();
    for (final g in gets) {
      _refuseGet(g);
    }
  }

  void _refuseGet(_Get get) {
    get.timer?.cancel();
    for (final t in get.topics.toList()) {
      _refused(t);
    }
  }

  /// A day of History is read once, by a get (§1): asked with the others
  /// of this turn, refused with no door.
  void _askDay(String topic) {
    if (_closed || _state == PageDoorState.noDoor) {
      _refused(topic);
      return;
    }
    if (_gets.values.any((g) => g.topics.contains(topic))) return;
    _days.add(topic);
    _daysTimer ??= Timer(Duration.zero, _sendGets);
  }

  /// The day topics held go out, at most [maxGetTopics] a get. While the
  /// door waits they stay held: its answer sends or refuses them.
  void _sendGets() {
    _daysTimer?.cancel();
    _daysTimer = null;
    if (_closed || _state != PageDoorState.open || _days.isEmpty) return;
    final topics = _days.toList();
    _days.clear();
    for (var i = 0; i < topics.length; i += maxGetTopics) {
      final id = _newId();
      final get = _Get(topics.skip(i).take(maxGetTopics).toSet());
      get.timer = Timer(getWait, () {
        if (!identical(_gets[id], get)) return;
        _gets.remove(id);
        _refuseGet(get);
      });
      _gets[id] = get;
      _sendIn({'id': id, 'get': get.topics.toList()});
    }
  }

  void _failPending() {
    final waiting = _pending.values.toList();
    _pending.clear();
    for (final p in waiting) {
      p.end(false);
    }
  }

  /// `bridge/response/extension/remove` answered `ok` on this connection:
  /// an Engine that was there is gone. The answer does not say which
  /// extension went, so the door is asked once more: an Engine that is
  /// still there (someone removed another extension) opens it again.
  void extensionRemoved() {
    if (_closed || !_socketOpen) return;
    _noDoor();
    _hello();
  }

  /// The socket closed (or the client gave it up).
  void socketClosed() {
    if (_closed) return;
    _closed = true;
    _socketOpen = false;
    _helloTimer?.cancel();
    _replayTimer?.cancel();
    _daysTimer?.cancel();
    _helloId = null;
    _noDoor();
    _filters.clear();
    unawaited(_states.close());
  }

  /// A frame on [PageDoorTopics.outFrame]: an answer to one of ours, or a
  /// topic's message. One that carries another client's request id is not
  /// ours.
  void onOut(Object? raw) {
    if (_closed) return;
    Object? decoded = raw;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (decoded is! Map) return;
    final frame = decoded.cast<String, Object?>();
    final id = frame['id'];
    final topic = frame['t'];
    if (topic is String) {
      // A record of one of our gets: kept until its `done`, so a get that
      // ends in `err` leaves nothing half read.
      final get = id is String ? _gets[id] : null;
      if (get != null) {
        final record = frame['p'];
        if (get.topics.contains(topic)) {
          get.records[topic] = record is String ? record : jsonEncode(record);
        }
        return;
      }
      // A snapshot frame is ours only while our hello is open.
      if (id != null && id != _helloId) return;
      final payload = frame['p'];
      _deliver(
        topic,
        payload is String ? payload : jsonEncode(payload),
        frame['r'] == true,
      );
      return;
    }
    if (id is! String) return;
    if (frame['ack'] == 1) {
      if (id != _helloId) return;
      _helloId = null;
      _helloTimer?.cancel();
      _replayOver = true;
      _replayTimer?.cancel();
      final engine = frame['engine'];
      if (engine is String) engineVersion = engine;
      _set(PageDoorState.open);
      for (final f in _filters.toList()) {
        _acked(f);
      }
      _sendGets();
      return;
    }
    final get = _gets.remove(id);
    if (get != null) {
      get.timer?.cancel();
      if (frame['done'] != 1) return _refuseGet(get);
      // The records first, so whoever waits for a topic's acknowledgement
      // finds its day there (a day with no record brings none).
      for (final e in get.records.entries.toList()) {
        if (get.topics.contains(e.key)) _deliver(e.key, e.value, true);
      }
      for (final t in get.topics.toList()) {
        _acked(t);
      }
      return;
    }
    final pending = _pending.remove(id);
    if (pending == null) return;
    pending.end(frame['ok'] == 1);
  }

  /// A subscribe to a `zigdash/…` filter: acknowledged while the door is
  /// open, held while it waits, refused with no door or off the list.
  void subscribe(String filter) {
    if (PageDoorTopics.isHistoryRecord(filter)) return _askDay(filter);
    if (_closed ||
        !PageDoorTopics.sendsOut(filter) ||
        _state == PageDoorState.noDoor) {
      _refused(filter);
      // Kept all the same: a rehello that opens the door acknowledges it.
      if (!_closed && PageDoorTopics.sendsOut(filter)) _filters.add(filter);
      return;
    }
    _filters.add(filter);
    if (_state == PageDoorState.open) _acked(filter);
  }

  void unsubscribe(String filter) {
    _filters.remove(filter);
    // A day nobody waits for any more: out of what is held and of any get
    // in flight, whose end must not touch a later ask for the same day.
    _days.remove(filter);
    for (final g in _gets.values) {
      g.topics.remove(filter);
      g.records.remove(filter);
    }
  }

  @override
  Future<bool> send(
    String topic,
    String payload, {
    bool retain = false,
    Duration? within,
  }) {
    if (_closed ||
        _state != PageDoorState.open ||
        !PageDoorTopics.takesIn(topic) ||
        utf8.encode(payload).length > maxPayloadBytes) {
      return Future<bool>.value(false);
    }
    final id = _newId();
    final wait =
        within ??
        (topic == PageDoorTopics.remoteSet ? remoteOkWait : okWait);
    final pending = _PendingOk();
    pending.timer = Timer(wait, () {
      if (identical(_pending[id], pending)) _pending.remove(id);
      pending.end(false);
    });
    _pending[id] = pending;
    _sendIn({'id': id, 't': topic, 'p': payload, 'r': retain});
    return pending.done.future;
  }
}

class _PendingOk {
  final done = Completer<bool>();
  Timer? timer;

  void end(bool ok) {
    timer?.cancel();
    if (!done.isCompleted) done.complete(ok);
  }
}

/// One History get in flight: the day topics it asked for and the records
/// that came so far.
class _Get {
  _Get(this.topics);
  final Set<String> topics;
  final records = <String, String>{};
  Timer? timer;
}
