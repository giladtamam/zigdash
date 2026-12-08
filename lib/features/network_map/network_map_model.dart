import 'dart:collection';

import '../devices/device_health.dart' show weakLinkQuality;
import '../discovery/models/z2m_device.dart';

/// Zigbee network map (docs/design/network-map.md): what a Zigbee2MQTT
/// `networkmap` answer says about who talks through whom.

enum NetNodeKind { hub, router, endDevice }

/// One device on the map.
class NetNode {
  const NetNode({
    required this.ieee,
    required this.name,
    required this.kind,
    this.parent,
    this.lqi,
    this.failed = false,
    this.seen = true,
    this.named = true,
    this.what,
    this.lastSeen,
  });

  final String ieee;

  /// The name the app shows for it.
  final String name;
  final NetNodeKind kind;

  /// The device it talks through; null for the hub and for a device with
  /// no path to the hub.
  final String? parent;

  /// Quality of the link to [parent].
  final int? lqi;

  /// A router that did not answer the scan.
  final bool failed;

  /// False for a device Zigbee2MQTT knows that the scan did not return.
  final bool seen;

  /// Whether [name] was given by someone (not an address, nor made from one).
  final bool named;

  /// What it is, "Motion sensor" or the model, when known.
  final String? what;

  /// Milliseconds since the epoch, when Zigbee2MQTT gave it.
  final int? lastSeen;

  bool get weak => lqi != null && lqi! < weakLinkQuality;

  Map<String, Object?> toJson() => {
    'ieee': ieee,
    'name': name,
    'kind': kind.name,
    if (parent != null) 'parent': parent,
    if (lqi != null) 'lqi': lqi,
    if (failed) 'failed': true,
    if (!seen) 'seen': false,
    if (!named) 'named': false,
    if (what != null) 'what': what,
    if (lastSeen != null) 'lastSeen': lastSeen,
  };

  static NetNode? fromJson(Object? j) {
    if (j is! Map) return null;
    final ieee = j['ieee'], name = j['name'];
    final kind = NetNodeKind.values
        .where((k) => k.name == j['kind'])
        .firstOrNull;
    if (ieee is! String || name is! String || kind == null) return null;
    final parent = j['parent'], lqi = j['lqi'];
    final what = j['what'], lastSeen = j['lastSeen'];
    if (parent is! String? || what is! String?) return null;
    if (lqi is! num? || lastSeen is! num?) return null;
    return NetNode(
      ieee: ieee,
      name: name,
      kind: kind,
      parent: parent,
      lqi: lqi?.toInt(),
      failed: j['failed'] == true,
      seen: j['seen'] != false,
      named: j['named'] != false,
      what: what,
      lastSeen: lastSeen?.toInt(),
    );
  }
}

/// The map of one home at [takenAt].
class NetMap {
  NetMap({required List<NetNode> nodes, required this.takenAt})
    : nodes = List.unmodifiable(nodes),
      _byIeee = {for (final n in nodes) n.ieee: n};

  final List<NetNode> nodes;
  final DateTime takenAt;
  final Map<String, NetNode> _byIeee;

  NetNode? node(String ieee) => _byIeee[ieee];

  NetNode? get hub =>
      nodes.where((n) => n.kind == NetNodeKind.hub).firstOrNull;

  /// The hub and every device with a path to it.
  Iterable<NetNode> get connected =>
      nodes.where((n) => n.kind == NetNodeKind.hub || n.parent != null);

  /// Devices with no path to the hub, or not returned by the scan.
  Iterable<NetNode> get unconnected =>
      nodes.where((n) => n.kind != NetNodeKind.hub && n.parent == null);

  /// Hops from the hub: 0 for the hub, null when unconnected.
  int? hops(String ieee) {
    var n = _byIeee[ieee];
    var count = 0;
    while (n != null && n.kind != NetNodeKind.hub) {
      final p = n.parent;
      if (p == null || count > nodes.length) return null;
      n = _byIeee[p];
      count++;
    }
    return n == null ? null : count;
  }

  static const _version = 1;

  Map<String, Object?> toJson() => {
    'v': _version,
    'at': takenAt.toUtc().millisecondsSinceEpoch,
    'nodes': [for (final n in nodes) n.toJson()],
  };

  /// Null when [j] is not a map this version wrote.
  static NetMap? fromJson(Object? j) {
    if (j is! Map || j['v'] != _version) return null;
    final at = j['at'], list = j['nodes'];
    if (at is! int || list is! List) return null;
    final nodes = <NetNode>[];
    for (final item in list) {
      final n = NetNode.fromJson(item);
      if (n == null) return null;
      nodes.add(n);
    }
    return NetMap(
      nodes: nodes,
      takenAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    );
  }
}

final _ieeeName = RegExp(r'^0x[0-9a-fA-F]{16}$');
const _noAddress = '0x0000000000000000';

class _Link {
  _Link(this.source, this.target, this.lqi, this.relationship);
  final String source;
  final String target;
  final int lqi;
  final int? relationship;
}

/// The map in a `networkmap` answer's `data.value`, merged with [devices]
/// (`bridge/devices`). Null when [value] has no node list.
///
/// A link's `target` is the router whose neighbour table was read and its
/// `source` an entry in that table, so an end device is only ever a source.
NetMap? parseNetworkMap(
  Object? value, {
  List<Z2mDevice> devices = const [],
  required DateTime takenAt,
}) {
  if (value is! Map) return null;
  final rawNodes = value['nodes'], rawLinks = value['links'];
  if (rawNodes is! List) return null;

  final known = {
    for (final d in devices)
      if (d.ieeeAddress != null) d.ieeeAddress!: d,
  };

  final kinds = <String, NetNodeKind>{};
  final scanned = <String, Map>{};
  for (final n in rawNodes) {
    if (n is! Map) continue;
    final ieee = n['ieeeAddr'];
    if (ieee is! String || ieee.isEmpty || ieee == _noAddress) continue;
    scanned[ieee] = n;
    kinds[ieee] = switch (n['type']) {
      'Coordinator' => NetNodeKind.hub,
      'EndDevice' => NetNodeKind.endDevice,
      _ => NetNodeKind.router,
    };
  }

  final links = <_Link>[];
  for (final l in rawLinks is List ? rawLinks : const []) {
    if (l is! Map) continue;
    final source = _end(l['source']) ?? l['sourceIeeeAddr'];
    final target = _end(l['target']) ?? l['targetIeeeAddr'];
    if (source is! String || target is! String) continue;
    if (source == target || source == _noAddress || target == _noAddress) {
      continue;
    }
    if (!kinds.containsKey(source) || !kinds.containsKey(target)) continue;
    final lqi = l['lqi'] ?? l['linkquality'];
    if (lqi is! num) continue;
    final rel = l['relationship'];
    links.add(_Link(source, target, lqi.toInt(), rel is num ? rel.toInt() : null));
  }

  final parent = <String, String>{};
  final quality = <String, int>{};

  // Routers: fewest steps from the hub over links taken as undirected,
  // where a weak link is used only when nothing else reaches a router
  // (docs/design/network-map.md 4.2). A link heard both ways counts as the
  // weaker of the two; a 0 beside a real value is not a measurement.
  final heard = <String, Map<String, int>>{}; // target -> source -> lqi
  for (final l in links) {
    if (kinds[l.source] == NetNodeKind.endDevice ||
        kinds[l.target] == NetNodeKind.endDevice) {
      continue;
    }
    (heard[l.target] ??= {})[l.source] = l.lqi;
  }
  int? between(String a, String b) {
    final ab = heard[a]?[b], ba = heard[b]?[a];
    if (ab == null) return ba;
    if (ba == null) return ab;
    // 0 beside a real value: that router did not measure it.
    if (ab == 0) return ba;
    if (ba == 0) return ab;
    return ab < ba ? ab : ba;
  }

  final neighbours = <String, SplayTreeSet<String>>{};
  for (final e in heard.entries) {
    for (final s in e.value.keys) {
      (neighbours[e.key] ??= SplayTreeSet()).add(s);
      (neighbours[s] ??= SplayTreeSet()).add(e.key);
    }
  }
  final hubs = kinds.entries
      .where((e) => e.value == NetNodeKind.hub)
      .map((e) => e.key)
      .toList()
    ..sort();
  final hop = <String, int>{for (final h in hubs.take(1)) h: 0};

  // One wave over the links that are not weak: every router not placed
  // yet takes the placed neighbour with the best such link (equal: the
  // one nearer the hub, then the lower address) and sits one step after
  // it. False when it placed none.
  bool wave() {
    final added = <String, String>{};
    for (final n in neighbours.keys) {
      if (hop.containsKey(n) || kinds[n] == NetNodeKind.hub) continue;
      String? best;
      var bestLqi = -1;
      for (final p in neighbours[n]!) {
        final at = hop[p];
        if (at == null) continue;
        final q = between(n, p)!;
        if (q < weakLinkQuality) continue;
        if (q > bestLqi || (q == bestLqi && at < hop[best]!)) {
          best = p;
          bestLqi = q;
        }
      }
      if (best == null) continue;
      added[n] = best;
      quality[n] = bestLqi;
    }
    for (final e in added.entries) {
      parent[e.key] = e.value;
      hop[e.key] = hop[e.value]! + 1;
    }
    return added.isNotEmpty;
  }

  // The one best weak link from a placed router to one not placed yet
  // (equal: the placed one nearer the hub, then the lower addresses).
  // False when there is none.
  bool weakest() {
    String? node, best;
    var bestLqi = -1;
    for (final n in SplayTreeSet<String>.of(neighbours.keys)) {
      if (hop.containsKey(n) || kinds[n] == NetNodeKind.hub) continue;
      for (final p in neighbours[n]!) {
        final at = hop[p];
        if (at == null) continue;
        final q = between(n, p)!;
        if (q > bestLqi || (q == bestLqi && at < hop[best]!)) {
          node = n;
          best = p;
          bestLqi = q;
        }
      }
    }
    if (node == null) return false;
    parent[node] = best!;
    quality[node] = bestLqi;
    hop[node] = hop[best]! + 1;
    return true;
  }

  // Waves from the hub while they place routers; then one weak link, and
  // waves again from the router it reached.
  do {
    while (wave()) {}
  } while (weakest());

  // End devices: the router that calls it its child (several: the one of
  // them that hears it best); with none saying so, the one that hears it
  // best. Only a router with a path to
  // the hub counts.
  final asSource = <String, List<_Link>>{};
  for (final l in links) {
    if (kinds[l.source] != NetNodeKind.endDevice) continue;
    if (kinds[l.target] == NetNodeKind.endDevice) continue;
    if (!hop.containsKey(l.target)) continue;
    (asSource[l.source] ??= []).add(l);
  }
  for (final e in asSource.entries) {
    final children = e.value.where((l) => l.relationship == 1).toList();
    final from = children.isNotEmpty ? children : e.value;
    final best = from.reduce(
      (a, b) =>
          b.lqi > a.lqi || (b.lqi == a.lqi && b.target.compareTo(a.target) < 0)
          ? b
          : a,
    );
    parent[e.key] = best.target;
    quality[e.key] = best.lqi;
  }

  final nodes = <NetNode>[];
  for (final e in scanned.entries) {
    final ieee = e.key, n = e.value;
    final d = known[ieee];
    final friendly = d?.friendlyName ?? n['friendlyName'];
    final failed = n['failed'];
    final def = n['definition'];
    final what =
        d?.description ??
        d?.model ??
        (def is Map ? (def['description'] ?? def['model']) : null) ??
        n['modelID'];
    final last = n['lastSeen'];
    nodes.add(
      NetNode(
        ieee: ieee,
        name: _name(ieee, d, friendly, n['networkAddress']),
        kind: kinds[ieee]!,
        parent: parent[ieee],
        lqi: quality[ieee],
        failed: failed is List && failed.contains('lqi'),
        named: friendly is String &&
            friendly.isNotEmpty &&
            !_ieeeName.hasMatch(friendly),
        what: what is String && what.isNotEmpty ? what : null,
        lastSeen: last is num ? last.toInt() : null,
      ),
    );
  }
  for (final d in devices) {
    final ieee = d.ieeeAddress;
    if (ieee == null || scanned.containsKey(ieee)) continue;
    if (d.disabled || d.type == 'GreenPower') continue;
    nodes.add(
      NetNode(
        ieee: ieee,
        name: d.displayName,
        kind: d.type == 'EndDevice'
            ? NetNodeKind.endDevice
            : NetNodeKind.router,
        seen: false,
        named: !_ieeeName.hasMatch(d.friendlyName),
        what: d.description ?? d.model,
      ),
    );
  }
  nodes.sort((a, b) => a.ieee.compareTo(b.ieee));
  return NetMap(nodes: nodes, takenAt: takenAt);
}

String? _end(Object? end) {
  final ieee = end is Map ? end['ieeeAddr'] : null;
  return ieee is String ? ieee : null;
}

String _name(String ieee, Z2mDevice? d, Object? friendly, Object? nwk) {
  if (d != null && d.friendlyName.isNotEmpty) return d.displayName;
  if (friendly is String && friendly.isNotEmpty) return friendly;
  if (nwk is num) {
    return '0x${nwk.toInt().toRadixString(16).padLeft(4, '0')}';
  }
  return ieee.length > 4 ? ieee.substring(ieee.length - 4) : ieee;
}

/// How many devices a scan asks: everything in `bridge/devices` that is
/// not an end device, Green Power or disabled, plus the coordinator.
int networkMapAsked(List<Z2mDevice> devices) =>
    1 +
    devices
        .where(
          (d) => d.type != 'EndDevice' && d.type != 'GreenPower' && !d.disabled,
        )
        .length;
