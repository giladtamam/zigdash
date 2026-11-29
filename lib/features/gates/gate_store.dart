/// A Home's gates kept on the phone (docs/design/gate-press.md §3.1, §3.3):
/// cached in shared preferences so the app and the headless shortcut engine
/// read the same list, and followed from the hub's retained
/// `zigdash/gates/#` copies.
library;

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../mqtt/mqtt_manager.dart' show MqttRxMessage;
import 'gate.dart';

/// The cached [HomeGates] of one Home (HomeGates.encode).
String homeGatesKey(String connectionId) => 'gates.$connectionId';

/// The cached gates, re-read: the app and the headless engine both write.
Future<HomeGates> readHomeGates(
  SharedPreferences prefs,
  String connectionId,
) async {
  await prefs.reload();
  return HomeGates.decode(prefs.getString(homeGatesKey(connectionId)));
}

/// Applies the hub's retained gate copies to a Home's cached gates and keeps
/// the cache saved. [settled] completes once the retained burst after a
/// subscribe has arrived: [quiet] with no new message (from the start, so a
/// Home with no gates settles after [quiet] too), or [cap] at the latest. A
/// relay tap on a just-connected phone waits for it before deciding whether
/// the device is a gate. Only gate messages restart the quiet time, so the
/// whole connection's stream can be passed. Create it right after the
/// subscribe, and call [subscribed] after every re-subscribe (a reconnect).
///
/// The hub's retained copies are the truth and the cache only a fallback:
/// each follower (the app's, the headless engine's) writes its whole view,
/// and only once the burst has arrived, so every write is a complete copy
/// of what the hub holds; the last writer wins, and both read the same
/// broker.
class HomeGatesFollower {
  HomeGatesFollower({
    required SharedPreferences prefs,
    required String connectionId,
    required HomeGates initial,
    required Stream<MqttRxMessage> messages,
    Duration quiet = const Duration(milliseconds: 300),
    Duration cap = const Duration(seconds: 3),
  }) : _prefs = prefs,
       _key = homeGatesKey(connectionId),
       _gates = initial,
       _quiet = quiet,
       _cap = cap {
    _arm();
    _sub = messages.listen(_onMessage);
  }

  final SharedPreferences _prefs;
  final String _key;
  final Duration _quiet;
  final Duration _cap;
  final HomeGates _gates;
  late final StreamSubscription<MqttRxMessage> _sub;
  Timer? _quietTimer;
  Timer? _capTimer;
  var _settled = Completer<HomeGates>();
  var _disposed = false;
  final _changes = StreamController<HomeGates>.broadcast();

  /// The gates as now known.
  HomeGates get gates => _gates;

  /// The gates once the retained burst has arrived.
  Future<HomeGates> get settled => _settled.future;

  /// Every change after a message (the same [HomeGates] object, updated).
  Stream<HomeGates> get changes => _changes.stream;

  void _arm() {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    _quietTimer = Timer(_quiet, _settle);
    _capTimer = Timer(_cap, _settle);
  }

  /// The subscription was made again (a reconnect): wait for its retained
  /// burst before [settled] completes again. While a wait is still open only
  /// the quiet time restarts, so [cap] stays the longest wait.
  void subscribed() {
    if (_disposed) return;
    if (_settled.isCompleted) {
      _settled = Completer<HomeGates>();
      _arm();
    } else {
      _quietTimer?.cancel();
      _quietTimer = Timer(_quiet, _settle);
    }
  }

  void _onMessage(MqttRxMessage m) {
    if (_disposed || GateTopics.ieeeOf(m.topic) == null) return;
    if (!_settled.isCompleted) {
      _quietTimer?.cancel();
      _quietTimer = Timer(_quiet, _settle);
    }
    if (!_gates.apply(m.topic, m.payload)) return;
    if (_settled.isCompleted) _save();
    _changes.add(_gates);
  }

  /// Writes the whole view; a failed write leaves the older copy, which the
  /// next complete view replaces.
  void _save() {
    unawaited(
      _prefs.setString(_key, _gates.encode()).then((_) {}, onError: (_) {}),
    );
  }

  void _settle() {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    if (_settled.isCompleted) return;
    _save();
    _settled.complete(_gates);
  }

  /// Marks the cache trusted again (HomeGates.confirm) and saves it.
  Future<void> confirm() async {
    if (_disposed || !_gates.suspect) return;
    _gates.confirm();
    if (_settled.isCompleted) _save();
    if (!_changes.isClosed) _changes.add(_gates);
  }

  /// Ends the follower; a tap still waiting on [settled] gets a suspect
  /// copy (every device may be a gate), since the burst never completed.
  Future<void> dispose() async {
    _disposed = true;
    _quietTimer?.cancel();
    _capTimer?.cancel();
    if (!_settled.isCompleted) _settled.complete(_gates.asSuspect());
    await _sub.cancel();
    await _changes.close();
  }
}
