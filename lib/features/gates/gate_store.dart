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
/// the device is a gate.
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
       _quiet = quiet {
    _quietTimer = Timer(quiet, _settle);
    _capTimer = Timer(cap, _settle);
    _sub = messages.listen(_onMessage);
  }

  final SharedPreferences _prefs;
  final String _key;
  final Duration _quiet;
  final HomeGates _gates;
  late final StreamSubscription<MqttRxMessage> _sub;
  Timer? _quietTimer;
  Timer? _capTimer;
  final _settled = Completer<HomeGates>();
  final _changes = StreamController<HomeGates>.broadcast();

  /// The gates as now known.
  HomeGates get gates => _gates;

  /// The gates once the retained burst has arrived.
  Future<HomeGates> get settled => _settled.future;

  /// Every change after a message.
  Stream<HomeGates> get changes => _changes.stream;

  void _onMessage(MqttRxMessage m) {
    if (!_settled.isCompleted) {
      _quietTimer?.cancel();
      _quietTimer = Timer(_quiet, _settle);
    }
    if (!_gates.apply(m.topic, m.payload)) return;
    unawaited(_prefs.setString(_key, _gates.encode()));
    _changes.add(_gates);
  }

  void _settle() {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    if (!_settled.isCompleted) _settled.complete(_gates);
  }

  /// Marks the cache trusted again (HomeGates.confirm) and saves it.
  Future<void> confirm() async {
    if (!_gates.suspect) return;
    _gates.confirm();
    await _prefs.setString(_key, _gates.encode());
    _changes.add(_gates);
  }

  Future<void> dispose() async {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    await _sub.cancel();
    await _changes.close();
  }
}
