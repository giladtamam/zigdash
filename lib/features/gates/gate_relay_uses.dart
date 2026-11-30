/// What already switches a relay that is about to become a gate
/// (docs/design/gate-press.md §3.3, "Existing rules"): ZigDash rules,
/// the Node-RED auto-close and schedule configs, and Zigbee groups.
/// Marking waits until they are removed. Scenes saved on phones don't count
/// (a scene skips a gate when it runs), but a rule that runs a scene does:
/// the hub keeps a copy of the scene's commands in the rule.
library;

import 'dart:convert';

import '../../engine/automation.dart';
import 'gate.dart';
import 'gate_matcher.dart';

/// The names of everything that uses the relay, for the blockers screen.
class RelayUses {
  const RelayUses({
    this.rules = const [],
    this.autoCloses = const [],
    this.schedules = const [],
    this.groups = const [],
  });

  final List<String> rules;
  final List<String> autoCloses;
  final List<String> schedules;
  final List<String> groups;

  /// A rule, an auto-close or a schedule switches it.
  bool get usedByRule =>
      rules.isNotEmpty || autoCloses.isNotEmpty || schedules.isNotEmpty;

  bool get inGroup => groups.isNotEmpty;
}

/// A retained `zigdash/automation/{autoclose,schedule}/<panel>/config`:
/// the tile's name and the topic it switches. Null for an empty payload
/// (deleted) or one without a target.
({String name, String target})? parseAutomationConfig(String payload) {
  if (payload.isEmpty) return null;
  Object? json;
  try {
    json = jsonDecode(payload);
  } catch (_) {
    return null;
  }
  if (json is! Map || json['target'] is! String) return null;
  final target = json['target'] as String;
  if (target.isEmpty) return null;
  final name = json['name'];
  return (
    name: name is String && name.isNotEmpty ? name : target,
    target: target,
  );
}

/// What uses the relay [ieee] (Zigbee2MQTT friendly name [name]) under
/// [base]. Every gang counts, since a relay becomes a gate on every gang.
/// A target this phone can't resolve counts as the relay, as the gate
/// matcher answers once the relay is a gate. Null while the device or
/// group list hasn't arrived: what uses it can't be told yet.
RelayUses? relayUses({
  required String ieee,
  required String name,
  required String base,
  required Map<String, String>? ieeeByName,
  required List<Z2mGroup>? groups,
  Iterable<Automation> rules = const [],
  Iterable<({String name, String target})> autoCloses = const [],
  Iterable<({String name, String target})> schedules = const [],
}) {
  if (ieeeByName == null || groups == null) return null;
  final id = normalizeIeee(ieee);
  final matcher = GateMatcher(
    base: base,
    gates: HomeGates({
      id: GateEntry(
        ieee: id,
        status: GateStatus.active,
        gate: Gate(ieee: id, name: name),
      ),
    }),
    ieeeByName: ieeeByName,
    groups: groups,
  );
  bool switches(EngineCommand c) {
    // The Engine resolves `ieee` as Zigbee2MQTT resolves an entity (a
    // friendly name or a group works too), so it is matched as that
    // entity's `/set`.
    final target = c.ieee;
    if (target != null) {
      return normalizeIeee(target) == id ||
          matcher.targetsGate('${matcher.base}/$target/set');
    }
    // The Engine sends a topic only when it is `<base>/…/set` (send(),
    // hub/src/engine.js); any other topic does nothing. With no base known,
    // every topic counts.
    final topic = c.topic;
    return topic != null &&
        (matcher.base.isEmpty ||
            (topic.startsWith('${matcher.base}/') && topic.endsWith('/set'))) &&
        matcher.targetsGate(topic);
  }

  return RelayUses(
    rules: [
      for (final r in rules)
        if (r.action.commands.any(switches)) r.name,
    ],
    autoCloses: [
      for (final c in autoCloses)
        if (matcher.targetsGate(c.target)) c.name,
    ],
    schedules: [
      for (final c in schedules)
        if (matcher.targetsGate(c.target)) c.name,
    ],
    groups: [
      for (final g in groups)
        if (g.memberIeees.contains(id)) g.friendlyName,
    ],
  );
}
