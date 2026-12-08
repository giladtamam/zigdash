/// Does an MQTT command reach a gate? Scenes keep only `{setTopic, payload}`
/// and own tiles a free topic, so both are matched by topic
/// (docs/design/gate-press.md §3.3). The target is resolved the way
/// Zigbee2MQTT resolves it: the exact ID first (a device by ieee or
/// friendly name, then a group by friendly name or id), then
/// `<device>/<endpoint>`. Every endpoint form of a gate's device counts:
/// Zigbee2MQTT takes endpoint names, numeric ids and `default`, and a
/// payload key's `_<endpoint>` suffix overrides the topic's endpoint, so the
/// topic alone can't tell which gang is switched.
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

/// Parses `<base>/bridge/groups`; null when any of it can't be read (the
/// matcher then treats every unknown target as a possible group).
List<Z2mGroup>? parseBridgeGroups(String payload) {
  Object? list;
  try {
    list = jsonDecode(payload);
  } catch (_) {
    return null;
  }
  if (list is! List) return null;
  final groups = <Z2mGroup>[];
  for (final g in list) {
    if (g is! Map || g['id'] is! int || g['friendly_name'] is! String) {
      return null;
    }
    final raw = g['members'];
    if (raw is! List) return null;
    final members = <String>{};
    for (final m in raw) {
      if (m is! Map || m['ieee_address'] is! String) return null;
      members.add(normalizeIeee(m['ieee_address'] as String));
    }
    groups.add(
      Z2mGroup(
        id: g['id'] as int,
        friendlyName: g['friendly_name'] as String,
        memberIeees: members,
      ),
    );
  }
  return groups;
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
    if (reservedTopic(topic)) return true;
    // Zigbee2MQTT builds its topic regex from the base unescaped, so a base
    // with regex characters (`home.z2m`) also matches other topics.
    final String rest;
    final prefix = '$base/';
    if (topic.startsWith(prefix)) {
      rest = topic.substring(prefix.length);
    } else if (_regexChars.hasMatch(base)) {
      final pattern = _baseRegExp('^$base/(.*)\$');
      if (pattern == null) return true; // not a valid pattern: can't tell
      final m = pattern.firstMatch(topic);
      if (m == null) return _gateUnderOtherBase(topic);
      rest = m[1]!;
    } else {
      return _gateUnderOtherBase(topic);
    }
    final byName = ieeeByName ?? _gateNames();
    final byIeee = {for (final i in byName.values) normalizeIeee(i)};
    // Every `/set` is a possible split: current Zigbee2MQTT takes the first
    // `/set` that ends the topic or is followed by `/`, versions before 1.38
    // took the first `/set` anywhere (`Gate/settings` switched `Gate`).
    // A device's own state topic, even when its name contains `/set` or
    // `/get` (`hall/get/door`): a forged state, refused.
    if (byName.containsKey(rest) || byIeee.contains(rest)) return true;
    var command = false;
    for (
      var i = rest.indexOf('/set');
      i >= 0;
      i = rest.indexOf('/set', i + 1)
    ) {
      if (i == 0) continue;
      command = true;
      final entity = rest.substring(0, i);
      // Zigbee2MQTT ignores every entity starting with `bridge`.
      if (entity.startsWith('bridge')) continue;
      if (_entityTargetsGate(entity, byName, byIeee)) return true;
    }
    if (command) return false;
    // A `/get` only reads. Anything else under the base is a device's own
    // state topic: publishing there forges a state, and ZigDash's
    // auto-close and alert flows act on states (a forged door contact
    // could make an auto-close rule switch a gate). Scenes and tiles never
    // need it.
    return !(rest.endsWith('/get') || rest.contains('/get/'));
  }

  /// ZigDash's own topics and the bridge's, refused in a Home with gates
  /// whatever the lists say (also when an own tile is saved, §3.3).
  bool reservedTopic(String topic) {
    // ZigDash's own topics (`zigdash/gates/…`, `zigdash/gate/…`, rules under
    // `zigdash/automations/…`) are the Engine's and the app's, never a
    // scene's or a tile's: a forged tombstone or rule would undo a gate.
    if (topic.startsWith('zigdash/')) return true;
    // Anything under `<base>/bridge/` is refused while the Home has gates.
    // 2.x requests: raw ZCL `bridge/request/action` switches a relay,
    // `extension/save` and `converter/save` run code on the hub, device
    // bind/rename/group requests re-route a gate. Zigbee2MQTT 1.x's legacy
    // API (on by default) does the same through `bridge/bind/<remote>`,
    // `bridge/group/<g>/add` and `bridge/config/rename`. Its regexes are
    // unanchored, so the bridge path counts anywhere in a topic; matching
    // every letter case is deliberately broader than Zigbee2MQTT (which
    // only lower-cases the request name). Scenes and tiles never publish
    // to the bridge, so nothing they need is lost.
    if (topic.toLowerCase().contains('${base.toLowerCase()}/bridge/')) {
      return true;
    }
    if (_regexChars.hasMatch(base)) {
      final bridge = _baseRegExp('$base/bridge/');
      if (bridge == null || bridge.hasMatch(topic)) return true;
    }
    return false;
  }

  /// A topic outside the base that still ends in a gate's own command:
  /// `<prefix>/<gate name or ieee>/set` or `…/<endpoint>/set`. One broker
  /// can serve two Zigbee2MQTTs, and the gate's may not be the base this
  /// phone took from the Home's first dashboard, so any prefix counts. Its
  /// groups and other names are only known under the base.
  bool _gateUnderOtherBase(String topic) {
    final lower = topic.toLowerCase();
    for (final e in gates.gates) {
      for (final (key, haystack) in [
        (normalizeIeee(e.ieee), lower),
        if (e.gate?.name case final name? when name.isNotEmpty) (name, topic),
      ]) {
        final needle = '/$key/';
        for (
          var i = haystack.indexOf(needle);
          i >= 0;
          i = haystack.indexOf(needle, i + 1)
        ) {
          if (_commandTail.hasMatch(haystack.substring(i + needle.length))) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static final _commandTail = RegExp(r'^([^/]+/)?set(/|$)');

  bool _entityTargetsGate(
    String entity,
    Map<String, String> byName,
    Set<String> byIeee,
  ) {
    // 0. The gate's own name as the Engine last published it, in case
    // bridge/devices is older than a rename.
    for (final e in gates.gates) {
      final name = e.gate?.name;
      if (name != null && (entity == name || entity.startsWith('$name/'))) {
        return true;
      }
    }
    // 1. The exact ID: a device.
    final exact = _deviceIeee(entity, byName, byIeee);
    if (exact != null) return gates.isGate(exact);
    // 2. The exact ID: a group.
    final known = groups;
    if (known != null) {
      for (final g in known) {
        if (entity == g.friendlyName || entity == '${g.id}') {
          return g.memberIeees.any(gates.isGate);
        }
      }
    }
    // 3. `<device>/<endpoint>`; without the group list it may also be a
    // group named so.
    final slash = entity.lastIndexOf('/');
    if (slash > 0) {
      final device = _deviceIeee(entity.substring(0, slash), byName, byIeee);
      if (device != null) return gates.isGate(device) || known == null;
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

  /// Zigbee2MQTT tries the ieee before the friendly name.
  static String? _deviceIeee(
    String id,
    Map<String, String> byName,
    Set<String> byIeee,
  ) {
    // Zigbee2MQTT compares ieees exactly (they are lower-case), so an
    // upper-case form is a friendly name or nothing.
    if (byIeee.contains(id)) return id;
    final named = byName[id];
    return named == null ? null : normalizeIeee(named);
  }

  /// [pattern] built from a base with regex characters, unescaped as
  /// Zigbee2MQTT builds it; null when it isn't a valid pattern.
  static RegExp? _baseRegExp(String pattern) {
    try {
      return RegExp(pattern);
    } on FormatException {
      return null;
    }
  }

  static final _regexChars = RegExp(r'[.*+?^${}()|[\]\\]');

  static String _trimSlashes(String s) {
    var out = s;
    while (out.endsWith('/')) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }
}
