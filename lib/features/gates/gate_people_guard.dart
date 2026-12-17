/// A3 (docs/design/people-invite-simple.md): whether a gate setup or
/// Buttons mark takes the gate off People, so the setup can say so. The
/// Engine's own rule is A4's `peopleCarries` (hub/src/people.js); both
/// sides run the cases in test/fixtures/people_carry.json.
library;

import '../../engine/engine_status.dart' show compareVersions, parseVersion;
import '../people/people_can_take.dart';
import '../people/people_hub.dart' show PeopleHubState;
import 'gate.dart';
import 'gate_setup_screen.dart';

/// The first Engine whose "closes by itself" confirmation outlives a change
/// that doesn't touch how the gate closes (A4: a rename, a Buttons save).
const peopleKeepsConfirmationFrom = '3.17.0';

/// The fields the confirmation doesn't rest on: the Engine's
/// `PEOPLE_CARRY_FREE`, and `v`, the wire version only the copy has.
const gatePeopleCarryFree = {'name', 'buttons', 'by', 'at', 'rev', 'v'};

/// Whether the confirmation for the gate as [old] carries to it as [next]
/// (A4's `peopleCarries`): never for a setup step ([setup]), else when
/// nothing outside [gatePeopleCarryFree] differs. Compared deep: maps by
/// key in any order, lists in order, numbers by value (1 and 1.0 alike).
bool gatePeopleCarries(Object? old, Object? next, {required bool setup}) {
  if (setup || old is! Map || next is! Map) return false;
  return _same(_rest(old), _rest(next));
}

Map<Object?, Object?> _rest(Map<Object?, Object?> gate) => {
  for (final e in gate.entries)
    if (!gatePeopleCarryFree.contains(e.key)) e.key: e.value,
};

bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key) || !_same(e.value, b[e.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Whether a mark that sends [next] (the gate as the mark carries it)
/// takes the gate off People. Only when People is on ([state]) and the
/// gate is People's now ([old], the hub's copy, read and as sent). Then
/// it does unless the new input is OPEN, and the confirmation stays: it
/// doesn't with no learnt sensor, for a setup step (a mark that names no
/// buttons), on an Engine from before [peopleKeepsConfirmationFrom], or
/// when a field it rests on changes. Silent when the state or the copy
/// isn't known; an Engine whose version isn't known yet counts as new.
bool gatePeopleWillStop({
  required PeopleHubState? state,
  required ({Gate gate, Map<String, Object?> json})? old,
  required Map<String, Object?> next,
  required String? engineVersion,
}) {
  if (state == null || !state.on || old == null) return false;
  if (!peopleCanTake(old.gate, state)) return false;
  if (next['input'] == GateInput.open.name) return false;
  if (GateSensor.fromJson(next['sensor'])?.closedValue == null) return true;
  if (!next.containsKey('buttons')) return true;
  final have = engineVersion == null ? null : parseVersion(engineVersion);
  if (have != null &&
      compareVersions(have, parseVersion(peopleKeepsConfirmationFrom)!) < 0) {
    return true;
  }
  return !gatePeopleCarries(old.json, next, setup: false);
}

/// The setup's and the Buttons screen's [GateBeforeMark] for one gate,
/// read at each mark: [atHome] (marks go at home only), the hub's People
/// [state] as heard, the Engine's [engineVersion], the hub's copy of the
/// gate ([old]) and the gate the mark sends ([next]). A mark that takes the
/// gate off People: the test press's and the input check's are always
/// sent and say so after; the sensor save and Buttons ask first.
GateBeforeMark gatePeopleBeforeMark({
  required bool Function() atHome,
  required PeopleHubState? Function() state,
  required String? Function() engineVersion,
  required ({Gate gate, Map<String, Object?> json})? Function() old,
  required Gate Function({
    required GateInput input,
    required GateSensor? sensor,
    List<String>? buttons,
  })
  next,
}) => (kind, {required input, required sensor, buttons}) {
  if (!atHome()) return const GateMarkProceed();
  final was = old();
  final stops = gatePeopleWillStop(
    state: state(),
    old: was,
    next: next(input: input, sensor: sensor, buttons: buttons).toJson(),
    engineVersion: engineVersion(),
  );
  if (!stops || was == null) return const GateMarkProceed();
  return switch (kind) {
    GateMarkKind.step || GateMarkKind.input => GateMarkTellAfter(was.gate.name),
    GateMarkKind.sensor ||
    GateMarkKind.buttons => GateMarkAskFirst(was.gate.name),
  };
};
