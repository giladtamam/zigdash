/// A Home's gates kept on the phone (docs/design/gate-press.md §3.1, §3.3):
/// cached in shared preferences so the app and the headless shortcut engine
/// read the same list, and followed from the hub's retained
/// `zigdash/gates/#` copies.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import '../../mqtt/mqtt_manager.dart' show MqttRxMessage;
import 'gate.dart';

/// This phone's id in gate pings and presses (their `from`), the same for
/// every Home; the headless engine (C8) reads the same key.
const gatePhoneIdKey = 'gate.phone.id';

/// [gatePhoneIdKey]'s value: 16 random hex characters, made once.
String gatePhoneId(SharedPreferences prefs) {
  final known = prefs.getString(gatePhoneIdKey);
  if (known != null && known.isNotEmpty) return known;
  final r = Random.secure();
  final id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  unawaited(prefs.setString(gatePhoneIdKey, id));
  return id;
}

/// Removes the ZigGate view's per-phone setting, which an earlier build of
/// the gate branch kept (dropped 2026-12-01: gates are dashboard devices).
/// Run at every app start; it writes only when a key is still there.
Future<void> forgetZigGateView(SharedPreferences prefs) async {
  for (final key in const ['ziggate_view', 'ziggate_view_waiting']) {
    if (prefs.containsKey(key)) await prefs.remove(key);
  }
}

/// The cached [HomeGates] of one Home (HomeGates.encode).
String homeGatesKey(String connectionId) => 'gates.$connectionId';

Future<void>? _reloading;

/// Re-reads the store from disk, once for every caller that asks while a
/// re-read is under way (several screens coming back at once).
Future<void> reloadShared(SharedPreferences prefs) =>
    _reloading ??= prefs.reload().whenComplete(() => _reloading = null);

/// Every [shortcutGateKey] of a Home starts with this (shortcut_store.dart).
String shortcutGatePrefix(String connectionId) =>
    'shortcut.gate.$connectionId.';

/// Removes everything this phone keeps about a deleted Home's gates: its
/// cached gates, the Engine's last word, the OPEN holds, the forgotten
/// list and the shortcuts' gate keys. This phone's own id, name and model
/// are the phone's, not the Home's: they stay until uninstall.
Future<void> forgetHomeGates(
  SharedPreferences prefs,
  String connectionId,
) async {
  // The headless engine writes some of these too.
  await reloadShared(prefs);
  final prefix = shortcutGatePrefix(connectionId);
  final keys = {
    homeGatesKey(connectionId),
    gateEngineKey(connectionId),
    gatesOpenUnconfirmedKey(connectionId),
    gatesOneTapKey(connectionId),
    forgottenGatesKey(connectionId),
    for (final k in prefs.getKeys())
      if (k.startsWith(prefix)) k,
  };
  for (final k in keys) {
    if (prefs.containsKey(k)) await prefs.remove(k);
  }
}

/// Bumped whenever this phone's record of which devices are gates changed
/// (the cached list saved, a shortcut gate key added or removed): the iOS
/// widgets' data is shared again, without the gates (ios_widgets.dart).
final gateListChanged = ValueNotifier<int>(0);

/// The cached gates, re-read: the app and the headless engine both write.
Future<HomeGates> readHomeGates(
  SharedPreferences prefs,
  String connectionId,
) async {
  await prefs.reload();
  return HomeGates.decode(prefs.getString(homeGatesKey(connectionId)));
}

/// The Engine's last word on gate presses for one Home (§4): `{"gates":
/// bool, "at": ms}`, kept by the app so the headless shortcut engine, which
/// never hears the Engine's report, knows whether to press (C8).
String gateEngineKey(String connectionId) => 'gate.engine.$connectionId';

/// Keeps [supportsGates] for the Home, written only when it changes.
Future<void> saveGateEngine(
  SharedPreferences prefs,
  String connectionId,
  bool supportsGates, {
  DateTime? now,
}) async {
  if (_gateEngine(prefs, connectionId) == supportsGates) return;
  await prefs.setString(
    gateEngineKey(connectionId),
    jsonEncode({
      'gates': supportsGates,
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
    }),
  );
}

/// Whether the Home's Engine last said it presses gates; false when this
/// phone never heard it (presses stay off).
bool gateEngineSupports(SharedPreferences prefs, String connectionId) =>
    _gateEngine(prefs, connectionId) ?? false;

bool? _gateEngine(SharedPreferences prefs, String connectionId) {
  try {
    final j = jsonDecode(prefs.getString(gateEngineKey(connectionId)) ?? '');
    return j is Map && j['gates'] is bool ? j['gates'] as bool : null;
  } catch (_) {
    return null;
  }
}

/// Gates whose setup was left while the hub still stores an OPEN input the
/// latest check didn't confirm (GateSetupResult.leftOpenUnconfirmed), each
/// with the `rev` of the gate copy it was left at: every press on this
/// phone is a hold while the hub's copy is still OPEN, whatever its rev,
/// until setup is saved on this phone or a newer copy that is no longer
/// OPEN (or removed) is seen ([releaseGateHolds]). Another phone's re-mark
/// doesn't end it: a sensor saved from a gate's page marks OPEN again with
/// no check, so it says nothing about what this phone's check found.
String gatesOpenUnconfirmedKey(String connectionId) =>
    'gates.openUnconfirmed.$connectionId';

/// ieee → rev.
Map<String, int> gatesOpenUnconfirmed(
  SharedPreferences prefs,
  String connectionId,
) {
  try {
    final raw = prefs.getString(gatesOpenUnconfirmedKey(connectionId));
    final json = raw == null ? null : jsonDecode(raw);
    if (json is! Map) return const {};
    return {
      for (final e in json.entries)
        if (e.value is int) '${e.key}': e.value as int,
    };
  } catch (_) {
    return const {};
  }
}

/// Keeps [ieee] at [rev], or drops it when [rev] is null.
Future<void> setGateOpenUnconfirmed(
  SharedPreferences prefs,
  String connectionId,
  String ieee,
  int? rev,
) async {
  final map = {...gatesOpenUnconfirmed(prefs, connectionId)};
  final key = normalizeIeee(ieee);
  if (rev == null ? map.remove(key) == null : map[key] == rev) return;
  if (rev != null) map[key] = rev;
  await prefs.setString(gatesOpenUnconfirmedKey(connectionId), jsonEncode(map));
}

/// This phone's gates pressed with one tap (docs/design/gate-one-tap.md):
/// a list of ieees per Home. Only read for a step-by-step gate with no
/// sensor; an entry for any other gate, or a removed one, does nothing.
String gatesOneTapKey(String connectionId) => 'gates.oneTap.$connectionId';

Set<String> gatesOneTap(SharedPreferences prefs, String connectionId) {
  try {
    final raw = prefs.getString(gatesOneTapKey(connectionId));
    final json = raw == null ? null : jsonDecode(raw);
    if (json is! List) return const {};
    return {
      for (final e in json)
        if (e is String) e,
    };
  } catch (_) {
    return const {};
  }
}

/// Turns one tap [on] or off for gate [ieee] on this phone.
Future<void> setGateOneTap(
  SharedPreferences prefs,
  String connectionId,
  String ieee, {
  required bool on,
}) async {
  final set = {...gatesOneTap(prefs, connectionId)};
  final key = normalizeIeee(ieee);
  if (on ? !set.add(key) : !set.remove(key)) return;
  await prefs.setString(gatesOneTapKey(connectionId), jsonEncode([...set]));
}

/// Kept for a setup left before any copy of the gate was heard.
const int gateRevUnknown = -1;

/// Whether this phone holds every press of [entry]: it keeps the gate
/// ([gatesOpenUnconfirmed]) and the hub's copy is OPEN.
bool gateOpenUnconfirmed(Map<String, int> kept, GateEntry entry) =>
    entry.gate?.input == GateInput.open &&
    kept.containsKey(normalizeIeee(entry.ieee));

/// Ends this phone's holds on gates whose copy in [gates] is removed or no
/// longer OPEN and newer than the copy the hold was kept at: the list may
/// hand over an older copy first (this phone's cache, or a copy kept from
/// before), and a step-by-step copy from before the OPEN mark says nothing
/// of it. A hold kept before any copy was heard ([gateRevUnknown]) is never
/// ended here, only by setup saved on this phone. A gate not in [gates],
/// or in a newer format, keeps its hold. True when any was ended.
Future<bool> releaseGateHolds(
  SharedPreferences prefs,
  String connectionId,
  HomeGates gates,
) async {
  var released = false;
  for (final MapEntry(key: ieee, value: keptRev) in gatesOpenUnconfirmed(
    prefs,
    connectionId,
  ).entries) {
    if (keptRev == gateRevUnknown) continue;
    final e = gates[ieee];
    if (e == null || e.rev <= keptRev) continue;
    final over = switch (e.status) {
      GateStatus.removed => true,
      GateStatus.active => e.gate?.input != GateInput.open,
      GateStatus.unknownVersion => false,
    };
    if (!over) continue;
    await setGateOpenUnconfirmed(prefs, connectionId, ieee, null);
    released = true;
  }
  return released;
}

/// Gates the user chose to "Forget on this phone" (a JSON list of ieees):
/// saves by any follower drop them, until the hub sends that gate again.
String forgottenGatesKey(String connectionId) =>
    'gates.forgotten.$connectionId';

/// Applies the hub's retained gate copies to a Home's cached gates and keeps
/// the cache saved. [settled] completes once the retained burst after a
/// subscribe has arrived: [quiet] with no new gate message (from the start,
/// so a Home with no gates settles after [quiet] too), or [cap] at the
/// latest. A relay tap on a just-connected phone waits for it before
/// deciding whether the device is a gate. Only gate messages restart the
/// quiet time, so the whole connection's stream can be passed. Create it
/// right after the subscribe, and call [subscribed] after every
/// re-subscribe (a reconnect).
///
/// The hub's retained copies are the truth and the cache only a fallback.
/// Each follower (the app's, the headless engine's) saves its view, its
/// `initial` cache plus what it received, and only once the burst has
/// arrived; the last writer wins. A view can lack a gate whose copy hadn't
/// arrived when [cap] fired, and can keep a gate the hub no longer has
/// (it stays a gate: fail-safe; [missingOnHub] lists those).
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
       _forgottenKey = forgottenGatesKey(connectionId),
       _gates = initial,
       _quiet = quiet,
       _cap = cap {
    _forgotten = _readForgotten();
    // The instance may be stale (the other isolate writes too): re-read.
    _saving = _saving.then((_) async {
      try {
        await _prefs.reload();
        _forgotten = _readForgotten();
      } catch (_) {}
    });
    _arm();
    _sub = messages.listen(_onMessage);
  }

  final SharedPreferences _prefs;
  final String _key;
  final String _forgottenKey;
  Duration _quiet;

  /// The quiet time for the next burst (longer off the home network).
  set quiet(Duration value) => _quiet = value;
  final Duration _cap;
  final HomeGates _gates;
  late final StreamSubscription<MqttRxMessage> _sub;
  Timer? _quietTimer;
  Timer? _capTimer;
  var _capRestarted = false;
  var _settled = Completer<HomeGates>();
  var _disposed = false;
  var _dirty = false;
  Future<void> _saving = Future<void>.value();
  final _seen = <String>{};
  // The forgotten list as last read, so a hub copy only touches prefs when
  // it un-forgets something.
  var _forgotten = <String>{};
  final _reconciling = <String>{};
  // Whether the last wait ended by the quiet time (the whole burst seen),
  // not by the cap: only then can a gate be called missing on the hub.
  var _burstComplete = false;
  final _changes = StreamController<HomeGates>.broadcast();

  /// The gates as now known.
  HomeGates get gates => _gates;

  /// The gates once the retained burst has arrived.
  Future<HomeGates> get settled => _settled.future;

  /// Completes when every save started so far has been written.
  Future<void> get saved => _saving;

  /// Every change (the same [HomeGates] object, updated).
  Stream<HomeGates> get changes => _changes.stream;

  /// The last burst ended on its quiet time (the hub's whole list came),
  /// not on the cap.
  bool get burstComplete => _settled.isCompleted && _burstComplete;

  /// Gates this phone has that the hub didn't send in the last burst:
  /// "Gate settings missing on the hub" (§3.1). Empty until settled.
  Set<String> get missingOnHub => _settled.isCompleted && _burstComplete
      ? {
          for (final e in _gates.gates)
            if (!_seen.contains(e.ieee)) e.ieee,
        }
      : const {};

  void _arm() {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    _capRestarted = false;
    _burstComplete = false;
    _quietTimer = Timer(_quiet, _quietEnded);
    _capTimer = Timer(_cap, _settle);
  }

  void _quietEnded() {
    if (!_settled.isCompleted) _burstComplete = true;
    _settle();
  }

  /// The subscription was made again (a reconnect): wait for its retained
  /// burst before [settled] completes again. While a wait is still open the
  /// quiet time restarts, and the cap once (a reconnect near the cap still
  /// gets its burst), so a wait never exceeds twice [cap].
  void subscribed() {
    if (_disposed) return;
    final hadMissing = missingOnHub.isNotEmpty;
    _seen.clear();
    if (hadMissing) _emit();
    if (_settled.isCompleted) {
      _settled = Completer<HomeGates>();
      _arm();
      return;
    }
    _quietTimer?.cancel();
    _quietTimer = Timer(_quiet, _quietEnded);
    if (!_capRestarted) {
      _capRestarted = true;
      _capTimer?.cancel();
      _capTimer = Timer(_cap, _settle);
    }
  }

  /// The subscription was refused: no list can come, so nothing is waited
  /// for (docs/design/plus-all-z2m.md §2b). Answers from the cache; the
  /// burst is not complete.
  void refused() {
    if (_disposed) return;
    _settle();
  }

  void _onMessage(MqttRxMessage m) {
    final raw = GateTopics.ieeeOf(m.topic);
    if (_disposed || raw == null) return;
    final ieee = normalizeIeee(raw);
    if (!_settled.isCompleted) {
      _quietTimer?.cancel();
      _quietTimer = Timer(_quiet, _quietEnded);
    }
    var seenChanged = false;
    if (m.payload.isNotEmpty) {
      // The hub has this one (a gate or a tombstone): it is no longer
      // forgotten, changed or not.
      seenChanged = _seen.add(ieee);
      // Another follower (possibly in the other isolate) may have forgotten
      // it since this one last looked: check, and if so un-forget it and
      // write the cache back with it.
      // Checked on every copy, with a prefs reload each (a few a minute: the
      // Engine republishes each gate every 30 s; a Home has one or two
      // gates). Checking less often would let another follower's forget
      // stay unnoticed, which errs the unsafe way. Checks still waiting are
      // not queued twice.
      if (_reconciling.add(ieee)) _reconcile(ieee);
    } else {
      // The broker cleared its copy: the hub no longer shows this one.
      seenChanged = _seen.remove(ieee);
    }
    if (_gates.apply(m.topic, m.payload)) {
      _changed();
    } else if (seenChanged && _settled.isCompleted) {
      _emit(); // missingOnHub changed
    }
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(_gates);
  }

  void _changed() {
    if (_settled.isCompleted) {
      _save();
    } else {
      _dirty = true;
    }
    _emit();
  }

  /// Saves the view, without the forgotten gates (except those the hub has
  /// sent since this follower subscribed), one write at a time; a failed
  /// write leaves the older copy, which the next save replaces.
  ///
  /// The forgotten list is read, changed and written without a lock, so
  /// the app and the headless engine could overwrite each other's change
  /// to it; both outcomes keep a gate a gate or a forgotten one gone, and
  /// the hub's next copy settles it.
  Future<void> _save() {
    _dirty = false;
    return _saving = _saving.then((_) async {
      try {
        await _prefs.reload();
        await _writeView();
      } catch (_) {}
    });
  }

  /// The one way the cache is written (after a reload): the forgotten list
  /// re-read, the gates the hub has sent since this follower subscribed
  /// taken off it, the gates still on it dropped, then the view written.
  Future<void> _writeView() async {
    _forgotten = _readForgotten();
    final back = _forgotten.intersection(_seen);
    if (back.isNotEmpty) {
      _forgotten.removeAll(back);
      await _prefs.setStringList(_forgottenKey, _forgotten.toList());
    }
    var dropped = false;
    for (final ieee in _forgotten) {
      if (_gates[ieee] == null) continue;
      _gates.forget(ieee);
      dropped = true;
    }
    await _prefs.setString(_key, _gates.encode());
    gateListChanged.value++;
    if (dropped) _emit();
  }

  Set<String> _readForgotten() {
    final raw = _prefs.getStringList(_forgottenKey);
    return {...?raw};
  }

  /// The hub has sent [ieee]: reload, and if it is on the forgotten list,
  /// take it off and (once settled) write the cache back, so a follower
  /// that starts offline reads it as a gate again.
  void _reconcile(String ieee) {
    _saving = _saving.then((_) async {
      _reconciling.remove(ieee);
      try {
        await _prefs.reload();
        _forgotten = _readForgotten();
        if (!_forgotten.contains(ieee)) return;
        if (_settled.isCompleted) {
          // [ieee] is in the seen set, so _writeView takes it off the list.
          await _writeView();
        } else {
          _forgotten.remove(ieee);
          await _prefs.setStringList(_forgottenKey, _forgotten.toList());
          _dirty = true;
        }
      } catch (_) {}
    });
  }

  /// "Forget on this phone": drops [ieee] here and for every other follower
  /// of this Home (their next save leaves it out), until the hub sends it
  /// again. Only a gate in [missingOnHub] can be forgotten (anything else,
  /// or a call before the burst has arrived or after [dispose], does
  /// nothing), so a stale screen can't drop a gate the hub just sent.
  Future<void> forget(String ieee) {
    final key = normalizeIeee(ieee);
    if (_disposed || !missingOnHub.contains(key)) return Future<void>.value();
    _gates.forget(key);
    _forgotten.add(key);
    _saving = _saving.then((_) async {
      try {
        await _prefs.reload();
        _forgotten = _readForgotten()..add(key);
        await _prefs.setStringList(_forgottenKey, _forgotten.toList());
      } catch (_) {}
    });
    final saved = _save();
    _emit();
    return saved;
  }

  void _settle() {
    _quietTimer?.cancel();
    _capTimer?.cancel();
    if (_settled.isCompleted) return;
    _save();
    _settled.complete(_gates);
    _emit(); // missingOnHub is known now
  }

  /// Marks the cache trusted again (HomeGates.confirm) and saves it.
  Future<void> confirm() {
    if (_disposed || !_gates.suspect) return Future<void>.value();
    _gates.confirm();
    _emit();
    if (_settled.isCompleted) return _save();
    _dirty = true;
    return Future<void>.value();
  }

  /// Ends the follower; a tap still waiting on [settled] gets a suspect
  /// copy (every device may be a gate), since the burst never completed.
  /// Changes that arrived during that open wait are still saved (the view
  /// only grows by what the hub sent, so it is safe to keep).
  Future<void> dispose() async {
    _disposed = true;
    _quietTimer?.cancel();
    _capTimer?.cancel();
    if (!_settled.isCompleted) _settled.complete(_gates.asSuspect());
    if (_dirty) await _save();
    await _saving;
    await _sub.cancel();
    await _changes.close();
  }
}
