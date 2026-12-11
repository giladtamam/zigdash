import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'network_map_model.dart';

/// Where each connected device of a [NetMap] is drawn
/// (docs/design/network-map.md 4.3): the hub in the middle, routers on
/// rings by hops, end devices fanned out behind the device they talk
/// through. The same map always gives the same picture.
class NetLayout {
  const NetLayout(this.at, this.bounds);

  /// Centre of each connected device, the hub at the origin.
  final Map<String, Offset> at;

  /// Everything in [at], with room for the icons and names.
  final Rect bounds;
}

/// Room one device takes on a ring: its icon and its name under it.
const netSlot = 96.0;

/// Least distance between two rings.
const netRingGap = 160.0;

/// Distance from a device to the first row of its end devices, and between
/// rows.
const netLeafGap = 108.0;

/// The least radius of a ring that holds [count] devices a slot apart.
double _ringFor(int count) =>
    count < 2 ? 0 : netSlot / (2 * math.sin(math.pi / count));

/// The angle between two devices a slot apart at [distance] from a centre.
double _stepAt(double distance) =>
    2 * math.asin(math.min(1, netSlot / (2 * distance)));

/// Angles for devices that each want to sit at [wanted] (sorted, one per
/// device, equal for the children of one router), at least [step] apart:
/// each group centred on its direction, pushed along where groups meet.
List<double> _spread(List<double> wanted, double step) {
  final n = wanted.length;
  // Centre each run of equal directions on that direction.
  final out = List<double>.filled(n, 0);
  for (var i = 0; i < n;) {
    var j = i;
    while (j < n && wanted[j] == wanted[i]) {
      j++;
    }
    for (var k = i; k < j; k++) {
      out[k] = wanted[i] + (k - i - (j - i - 1) / 2) * step;
    }
    i = j;
  }
  // Push apart, then shift back by the mean push so nothing drifts.
  var pushed = 0.0;
  for (var i = 1; i < n; i++) {
    final least = out[i - 1] + step;
    if (out[i] < least) {
      pushed += least - out[i];
      out[i] = least;
    }
  }
  final back = pushed / n;
  for (var i = 0; i < n; i++) {
    out[i] -= back;
  }
  // The last must not come round onto the first.
  if (n > 1 && out.last - out.first > 2 * math.pi - step) {
    return [for (var i = 0; i < n; i++) out.first + 2 * math.pi * i / n];
  }
  return out;
}

NetLayout layoutNetworkMap(NetMap map) {
  final hub = map.hub;
  if (hub == null) return const NetLayout({}, Rect.zero);
  final at = <String, Offset>{hub.ieee: Offset.zero};
  final angle = <String, double>{};

  final children = <String, List<NetNode>>{};
  for (final n in map.nodes) {
    final p = n.parent;
    if (p != null) (children[p] ??= []).add(n);
  }
  for (final list in children.values) {
    list.sort((a, b) => a.ieee.compareTo(b.ieee));
  }
  List<NetNode> routersOf(String ieee) => [
    for (final n in children[ieee] ?? const <NetNode>[])
      if (n.kind != NetNodeKind.endDevice) n,
  ];
  List<NetNode> leavesOf(String ieee) => [
    for (final n in children[ieee] ?? const <NetNode>[])
      if (n.kind == NetNodeKind.endDevice) n,
  ];

  // The hub's own end devices sit on a small ring around it.
  final hubLeaves = leavesOf(hub.ieee);
  var inner = 0.0;
  if (hubLeaves.isNotEmpty) {
    inner = math.max(netLeafGap, _ringFor(hubLeaves.length));
    for (var i = 0; i < hubLeaves.length; i++) {
      // Offset by half a step so they fall between the first routers.
      final a = 2 * math.pi * (i + 0.5) / hubLeaves.length - math.pi / 2;
      at[hubLeaves[i].ieee] = Offset(math.cos(a), math.sin(a)) * inner;
    }
  }

  // Rings of routers. The first ring is spread evenly; on the next ones a
  // router sits as near as it can to the direction of the router it talks
  // through, so its line does not cross the map.
  var ring = [hub];
  var radius = inner;
  while (true) {
    final next = <NetNode>[];
    final wanted = <double>[];
    for (final p in ring) {
      final own = routersOf(p.ieee);
      next.addAll(own);
      wanted.addAll(List.filled(own.length, angle[p.ieee] ?? 0));
    }
    if (next.isEmpty) break;
    final first = ring.length == 1 && ring.first.kind == NetNodeKind.hub;
    // A quarter more room than a full ring needs, so groups can sit apart.
    radius = math.max(
      radius + netRingGap,
      _ringFor(next.length) * (first ? 1 : 1.25),
    );
    final angles = first
        ? [
            for (var i = 0; i < next.length; i++)
              2 * math.pi * i / next.length - math.pi / 2,
          ]
        : _spread(wanted, _stepAt(radius));
    for (var i = 0; i < next.length; i++) {
      angle[next[i].ieee] = angles[i];
      at[next[i].ieee] =
          Offset(math.cos(angles[i]), math.sin(angles[i])) * radius;
    }
    ring = next;
  }

  // End devices fan out behind their router, away from the hub.
  for (final router in angle.keys.toList()) {
    final leaves = leavesOf(router);
    if (leaves.isEmpty) continue;
    final out = angle[router]!;
    final from = at[router]!;
    var i = 0, row = 0;
    while (i < leaves.length) {
      final distance = netLeafGap * (row + 1);
      // A slot apart at this distance, over no more than a half circle.
      final step = _stepAt(distance);
      final room = (math.pi / step).floor() + 1;
      final count = math.min(room, leaves.length - i);
      for (var k = 0; k < count; k++) {
        final a = out + (k - (count - 1) / 2) * step;
        at[leaves[i + k].ieee] =
            from + Offset(math.cos(a), math.sin(a)) * distance;
      }
      i += count;
      row++;
    }
  }

  var bounds = Rect.fromCircle(center: Offset.zero, radius: netSlot / 2);
  for (final p in at.values) {
    bounds = bounds.expandToInclude(
      Rect.fromCenter(center: p, width: netSlot, height: netSlot),
    );
  }
  return NetLayout(Map.unmodifiable(at), bounds);
}
