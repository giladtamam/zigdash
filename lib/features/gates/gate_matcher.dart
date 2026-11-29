/// Does an MQTT command reach a gate? Scenes keep only `{setTopic, payload}`
/// and own tiles a free topic, so both are matched by topic
/// (docs/design/gate-press.md §3.3). The target is resolved the way
/// Zigbee2MQTT resolves it: the exact ID first (a device by friendly name
/// or ieee, then a group by friendly name or id), then `<device>/<endpoint>`.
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

/// Parses `<base>/bridge/groups`; null when the payload can't be read (the
/// matcher then treats every unknown target as a possible group).
List<Z2mGroup>? parseBridgeGroups(String payload) {
  try {
    final list = jsonDecode(payload);
    if (list is! List) return null;
    return [
      for (final g in list)
        if (g is Map && g['id'] is int && g['friendly_name'] is String)
          Z2mGroup(
            id: g['id'] as int,
            friendlyName: g['friendly_name'] as String,
            memberIeees: {
              for (final m in (g['members'] as List?) ?? const [])
                if (m is Map && m['ieee_address'] is String)
                  normalizeIeee(m['ieee_address'] as String),
            },
          ),
    ];
  } catch (_) {
    return null;
  }
}

class GateMatcher {
  GateMatcher({
    required String base,
    required this.gates,
    this.ieeeByName,
    this.groups,
  }) : base = _trimSlashes(base);

  /// The Home's Zigbee2MQTT base topic, e.g. `zigbee2mqtt` (may contain `/`).
  final String base;
  final HomeGates gates;

  /// Friendly name → ieee of every device in `<base>/bridge/devices`. Null
  /// while the list hasn't arrived.
  final Map<String, String>? ieeeByName;

  /// Null while `<base>/bridge/groups` hasn't arrived.
  final List<Z2mGroup>? groups;

  /// True when publishing to [topic] could switch a gate. When it can't be
  /// told (a list missing, a target nobody knows, a stale cache) and the
  /// Home has gates, the answer is true.
  bool targetsGate(String topic) {
    if (gates.isEmpty) return false;
    // No base topic known: any topic could be a gate's.
    if (base.isEmpty) return true;
    final target = _target(topic);
    if (target == null) return false;

    final byName = ieeeByName ?? _gateNames();
    final byIeee = {for (final i in byName.values) normalizeIeee(i)};

    // 1. The exact ID: a device.
    final exact = _deviceIeee(target, byName, byIeee);
    if (exact != null) return gates.isGate(exact);
    // 2. The exact ID: a group.
    final known = groups;
    if (known != null) {
      for (final g in known) {
        if (target == g.friendlyName || target == '${g.id}') {
          return g.memberIeees.any(gates.isGate);
        }
      }
    }
    // 3. `<device>/<endpoint>`. Every endpoint form of a gate's device is
    // refused: Zigbee2MQTT takes endpoint names, numeric ids and `default`,
    // and a payload key's `_<endpoint>` suffix overrides the topic's
    // endpoint, so the topic alone can't tell which gang is switched.
    final slash = target.lastIndexOf('/');
    if (slash > 0) {
      final device = _deviceIeee(target.substring(0, slash), byName, byIeee);
      // Without the group list, `<device>/<x>` may be a group named so.
      if (device != null) return gates.isGate(device) || groups == null;
    }
    // Nobody knows this target: a renamed gate, or a group we can't see.
    return true;
  }

  /// Without the device list, the gates' own names are the only devices
  /// this matcher knows.
  Map<String, String> _gateNames() => {
    for (final e in gates.gates)
      if (e.gate != null) e.gate!.name: e.ieee,
  };

  static String? _deviceIeee(
    String id,
    Map<String, String> byName,
    Set<String> byIeee,
  ) {
    // Zigbee2MQTT tries the ieee before the friendly name.
    final lower = normalizeIeee(id);
    if (byIeee.contains(lower)) return lower;
    final named = byName[id];
    if (named != null) return normalizeIeee(named);
    // An ieee the lists don't know may still be a gate.
    return _ieeeForm.hasMatch(lower) ? lower : null;
  }

  static final _ieeeForm = RegExp(r'^0x[0-9a-f]{16}$');

  /// Zigbee2MQTT's own split: the shortest entity before a `/set` that ends
  /// the topic or is followed by `/<attribute>`.
  static final _setTopic = RegExp(r'^(.+?)/set(?:/.*)?$');

  /// The entity part of a `<base>/<entity>/set` or `<base>/<entity>/set/<attr>`
  /// topic, or null when [topic] isn't a set command under [base].
  String? _target(String topic) {
    final prefix = '$base/';
    if (!topic.startsWith(prefix)) return null;
    final entity = _setTopic.firstMatch(topic.substring(prefix.length))?[1];
    // Zigbee2MQTT ignores every entity starting with `bridge`.
    if (entity == null || entity.startsWith('bridge')) return null;
    return entity;
  }

  static String _trimSlashes(String s) {
    var out = s.trim();
    while (out.endsWith('/')) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }
}
