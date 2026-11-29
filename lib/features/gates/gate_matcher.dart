/// Does an MQTT command reach a gate? Scenes keep only `{setTopic, payload}`
/// and own tiles a free topic, so both are matched by topic
/// (docs/design/gate-press.md §3.3): a gate's current friendly name, its
/// endpoint form, its ieee form, and any Zigbee group that contains it.
library;

import 'dart:convert';

import 'gate.dart';

/// A Zigbee group from the retained `<base>/bridge/groups`.
class Z2mGroup {
  const Z2mGroup({
    required this.id,
    required this.friendlyName,
    required this.memberIeees,
  });

  final int id;
  final String friendlyName;
  final Set<String> memberIeees;
}

/// Parses `<base>/bridge/groups`; an unreadable payload gives no groups.
List<Z2mGroup> parseBridgeGroups(String payload) {
  try {
    final list = jsonDecode(payload);
    if (list is! List) return const [];
    return [
      for (final g in list)
        if (g is Map && g['id'] is int && g['friendly_name'] is String)
          Z2mGroup(
            id: g['id'] as int,
            friendlyName: g['friendly_name'] as String,
            memberIeees: {
              for (final m in (g['members'] as List?) ?? const [])
                if (m is Map && m['ieee_address'] is String)
                  m['ieee_address'] as String,
            },
          ),
    ];
  } catch (_) {
    return const [];
  }
}

class GateMatcher {
  const GateMatcher({
    required this.base,
    required this.gates,
    this.groups,
    this.devices,
  });

  /// The Home's Zigbee2MQTT base topic, e.g. `zigbee2mqtt`.
  final String base;
  final HomeGates gates;

  /// Null when the group list hasn't arrived: then every group command is
  /// treated as reaching a gate while the Home has any (§4 build notes).
  final List<Z2mGroup>? groups;

  /// The friendly names (and ieees) of the Home's devices, to tell a device
  /// command from a group command when [groups] is null.
  final Set<String>? devices;

  /// True when publishing to [topic] would switch a gate.
  bool targetsGate(String topic) {
    final target = _target(topic);
    if (target == null) return false;
    final entries = gates.gates.toList();
    if (entries.isEmpty) return false;
    for (final e in entries) {
      if (target == e.ieee) return true;
      final name = e.gate?.name;
      if (name != null && (target == name || target.startsWith('$name/'))) {
        return true;
      }
    }
    final known = groups;
    if (known == null) return _couldBeGroup(target);
    for (final g in known) {
      if (target != g.friendlyName && target != '${g.id}') continue;
      if (g.memberIeees.any(gates.isGate)) return true;
    }
    return false;
  }

  /// The entity part of a `<base>/<entity>/set` or `<base>/<entity>/set/<attr>`
  /// topic, or null when [topic] isn't a set command under [base].
  String? _target(String topic) {
    final prefix = '$base/';
    if (!topic.startsWith(prefix)) return null;
    final rest = topic.substring(prefix.length);
    final String entity;
    if (rest.endsWith('/set')) {
      entity = rest.substring(0, rest.length - 4);
    } else {
      final i = rest.lastIndexOf('/set/');
      if (i < 0) return null;
      entity = rest.substring(0, i);
    }
    if (entity.isEmpty || entity == 'bridge' || entity.startsWith('bridge/')) {
      return null;
    }
    return entity;
  }

  /// Without the group list, anything that isn't a known device (or one of
  /// its endpoints) could be a group with a gate in it: refuse rather than
  /// guess.
  bool _couldBeGroup(String target) {
    final known = devices;
    if (known == null) return true;
    for (final d in known) {
      if (target == d || target.startsWith('$d/')) return false;
    }
    return true;
  }
}
