/// Gate presses from a Quick Settings tile, a widget, Device Controls or an
/// NFC tag (docs/design/gate-press.md §3.3, §3.5, C8): the headless
/// engine's side. One per Home's manager: the gate list and the press
/// answers are subscribed as soon as the manager exists, while it still
/// connects, so a cold tap doesn't wait for them one after another.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../features/gates/gate.dart';
import '../features/gates/gate_guard.dart';
import '../features/gates/gate_phone.dart';
import '../features/gates/gate_press_client.dart';
import '../features/gates/gate_shortcuts.dart';
import '../features/gates/gate_store.dart';
import '../features/gates/gate_tile_view.dart';
import '../mqtt/mqtt_manager.dart';
import 'shortcut_commander.dart' show ShortcutOutcome;
import 'shortcut_store.dart';

/// A press is never sent more than this after the tap (§3.3): a cold
/// start fits the 6 s bar of §6.
const gateTapLimit = Duration(seconds: 8);

/// What a surface shows for a press's result (the native side's word for
/// each is ShortcutOutcomes.gateWord): every value has its own outcome.
/// Null is a press of this gate already on its way from this engine: the
/// surface keeps showing it ([gateBusy]).
String gateShortcutOutcome(GatePressResult? result) => switch (result) {
  GatePressResult.pressed || GatePressResult.pressedHold => 'gate_pressed',
  GatePressResult.maybeOpen => 'gate_refused',
  // Nothing went out: Press again, as for a late press.
  GatePressResult.late || GatePressResult.notSent => 'gate_late',
  GatePressResult.noAnswer => 'gate_no_answer',
  GatePressResult.unreachable => ShortcutOutcome.unreachable.name,
  GatePressResult.pressedElsewhere => 'gate_elsewhere',
  GatePressResult.sending || null => gateBusy,
  GatePressResult.engineStopped || GatePressResult.missingOnHub => 'gate_off',
  // Sent, and the Shelly went offline before confirming: as no answer.
  GatePressResult.unconfirmed => 'gate_no_answer',
  // Refused until the Shelly's settings are put right.
  GatePressResult.outOfService => 'gate_off',
  GatePressResult.none => _never(),
};

const gateBusy = 'gate_busy';

String _never() {
  debugPrint('gate press: no result');
  return 'gate_no_answer';
}

/// The `gate_press` event's result for [result]; null for none sent.
String? _eventResult(GatePressResult result) => switch (result) {
  GatePressResult.pressed || GatePressResult.pressedHold => 'ok',
  GatePressResult.maybeOpen => 'may_be_open',
  GatePressResult.late => 'late',
  // The event keeps its values (gate-press.md §6): a press not sent was
  // counted as no_answer before it had its own word.
  GatePressResult.noAnswer || GatePressResult.notSent => 'no_answer',
  GatePressResult.unreachable => 'unreachable',
  GatePressResult.pressedElsewhere => 'gap',
  GatePressResult.engineStopped || GatePressResult.missingOnHub => 'off',
  // The event keeps its values: the nearest one.
  GatePressResult.unconfirmed => 'no_answer',
  GatePressResult.outOfService => 'off',
  GatePressResult.none || GatePressResult.sending => null,
};

/// The `gate_press` event's time from the tap to the hub's answer, in
/// ranges (§6's bars: 3 s warm, 6 s cold, 8 s the limit).
String gatePressTime(Duration d) {
  final ms = d.inMilliseconds;
  if (ms < 1000) return '<1s';
  if (ms < 2000) return '1-2s';
  if (ms < 3000) return '2-3s';
  if (ms < 6000) return '3-6s';
  if (ms <= 8000) return '6-8s';
  return '>8s';
}

/// One press from a surface, kept for the app's next start (it sends them
/// as `gate_press` events): `{from, cold, ms, result}`, `ms` in the ranges
/// of [gatePressTime]. Each under its own
/// key, so the app removing the ones it sent never loses one written
/// meanwhile by this engine.
const gatePressEventPrefix = 'gate.press.';

/// At most this many are kept; the oldest go first.
const gatePressEventsKept = 50;

Future<void> _keepPressEvent(
  SharedPreferences prefs,
  Map<String, Object?> event, {
  required DateTime now,
}) async {
  var at = now.millisecondsSinceEpoch;
  while (prefs.containsKey('$gatePressEventPrefix$at')) {
    at++;
  }
  await prefs.setString('$gatePressEventPrefix$at', jsonEncode(event));
  final keys = gatePressEventKeys(prefs);
  if (keys.length <= gatePressEventsKept) return;
  for (final old in keys.take(keys.length - gatePressEventsKept)) {
    await prefs.remove(old);
  }
}

/// The kept press events' keys, oldest first.
List<String> gatePressEventKeys(SharedPreferences prefs) {
  int at(String key) =>
      int.tryParse(key.substring(gatePressEventPrefix.length)) ?? 0;
  return [
    for (final k in prefs.getKeys())
      if (k.startsWith(gatePressEventPrefix)) k,
  ]..sort((a, b) => at(a).compareTo(at(b)));
}

class ShortcutGates {
  ShortcutGates._(
    this._prefs,
    this.connectionId,
    this.mgr,
    this.guard,
    String phoneId,
  ) : client = GatePressClient(
        mgr: mgr,
        phoneId: phoneId,
        // Re-read with the rest of the preferences at each tap: the app may
        // have renewed the id (a restored phone) since this engine opened.
        phoneIdNow: () => gatePhoneId(_prefs),
        phoneName: () => gatePhoneName(_prefs),
      );

  /// Opens the Home's gate list and press client on [mgr]; call it as soon
  /// as the manager exists. [guard] stands in for the hub's list (tests).
  factory ShortcutGates.open({
    required SharedPreferences prefs,
    required String connectionId,
    required MqttManager mgr,
    Future<HomeGateGuard>? guard,
    DateTime Function()? now,
  }) {
    // Made (and saved) before the guard re-reads the preferences, which
    // would otherwise drop a new id.
    final phoneId = gatePhoneId(prefs);
    // A tap before the app's first start since this version still names
    // the phone from the next one on (never waited for).
    unawaited(rememberGatePhoneModel(prefs));
    return ShortcutGates._(
      prefs,
      connectionId,
      mgr,
      guard ??
          HomeGateGuard.open(
            prefs: prefs,
            connectionId: connectionId,
            mgr: mgr,
          ),
      phoneId,
    ).._now = now ?? DateTime.now;
  }

  final SharedPreferences _prefs;
  final String connectionId;
  final MqttManager mgr;
  final Future<HomeGateGuard> guard;
  final GatePressClient client;
  DateTime Function() _now = DateTime.now;

  /// A tap on device [ieee] from surface [from]. Null when it isn't a gate
  /// (the caller switches it, the broker reached); else the outcome to
  /// show. [reach] connects; the gate list and the press answers are
  /// already on their way meanwhile. [sinceTap] is the time since the tap
  /// now (null for an old surface: 3 s from the press), [cold] whether the
  /// manager had to connect.
  Future<Map<String, Object?>?> toggle({
    required String ieee,
    required Map<String, Object?>? command,
    required String? toggleKey,
    required bool pickedAsGate,
    required Future<bool> Function() reach,
    required String from,
    required bool cold,
    Duration Function()? sinceTap,
  }) async {
    final watch = Stopwatch()..start();
    // This phone's last list: a step-by-step gate with no sensor is
    // refused without a round trip (a stale list can only refuse wrongly),
    // and a known gate's answers are subscribed before the connection.
    final cached = HomeGates.decode(
      _prefs.getString(homeGatesKey(connectionId)),
    );
    final known = cached.suspect ? null : cached[ieee];
    if (known != null && known.isGate) {
      final gate = known.gate;
      if (known.status == GateStatus.active &&
          gate != null &&
          gateAppOnly(
            gate,
            openUnconfirmed: gateOpenUnconfirmed(
              gatesOpenUnconfirmed(_prefs, connectionId),
              known,
            ),
          )) {
        await _prefs.setString(
          shortcutGateKey(connectionId, ieee),
          shortcutGateAppOnly,
        );
        return {'outcome': 'gate_refused'};
      }
      client.follow(ieee);
    } else if (pickedAsGate) {
      client.follow(ieee);
    }
    if (!await reach()) return {'outcome': ShortcutOutcome.unreachable.name};
    // Read again: the app may have changed them since this engine last
    // read (gate setup left with OPEN unconfirmed makes it step-by-step
    // here, the Engine's verdict).
    await _prefs.reload();
    final open = gatesOpenUnconfirmed(_prefs, connectionId);
    final guard = await this.guard;
    final verdict = await guard.verdict(
      ieee: ieee,
      command: command,
      toggleKey: toggleKey,
      pickedAsGate: pickedAsGate,
      engineSupportsGates: gateEngineSupports(_prefs, connectionId),
      openUnconfirmed: open,
    );
    if (verdict == GateShortcutVerdict.plainSwitch) return null;
    final entry = (await guard.gates())[ieee];
    if (entry != null && entry.isGate) {
      // Drawn as a gate from now on (a gate marked on another phone).
      await _prefs.setString(
        shortcutGateKey(connectionId, ieee),
        shortcutGateValue(entry, open),
      );
    }
    switch (verdict) {
      case GateShortcutVerdict.plainSwitch:
        return null;
      case GateShortcutVerdict.refuse:
        return {'outcome': 'gate_refused'};
      case GateShortcutVerdict.pressesOff:
        return {'outcome': 'gate_off'};
      case GateShortcutVerdict.pressExpectClosed:
        break;
    }
    // Three seconds from here, and never past 8 s from the tap.
    final since = sinceTap?.call();
    Duration? deadline;
    if (since != null) {
      final left = gateTapLimit - since;
      deadline = left < client.tapLimit ? left : client.tapLimit;
    }
    final gate = entry?.gate;
    // The list changed under the verdict: nothing is pressed.
    if (gate == null) return {'outcome': 'gate_off'};
    final result = await client.press(
      gate,
      hold: false,
      how: gateHowOf(from),
      deadline: deadline,
    );
    final outcome = gateShortcutOutcome(result);
    final wire = result == null ? null : _eventResult(result);
    if (wire != null) {
      await _keepPressEvent(_prefs, {
        'from': from,
        'cold': cold,
        'ms': gatePressTime(sinceTap?.call() ?? watch.elapsed),
        'result': wire,
      }, now: _now());
    }
    return {'outcome': outcome};
  }

  Future<void> dispose() async {
    client.dispose();
    await (await guard).dispose();
  }
}
