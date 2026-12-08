import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/network_map/network_map_layout.dart';
import 'package:zigdash/features/network_map/network_map_model.dart';

String id(int n) => '0x${n.toRadixString(16).padLeft(16, '0')}';
final hub = id(1);
final at = DateTime.utc(2026, 12, 8);

NetNode n(int i, NetNodeKind kind, [int? parent]) => NetNode(
  ieee: id(i),
  name: 'n$i',
  kind: kind,
  parent: parent == null ? null : id(parent),
  lqi: 100,
);

NetMap mapOf(List<NetNode> nodes) => NetMap(nodes: nodes, takenAt: at);

/// 1 hub, [routers] routers (ten on the hub, the rest ten per ring behind
/// them), [leaves] end devices dealt round the routers.
NetMap big(int routers, int leaves) => mapOf([
  n(1, NetNodeKind.hub),
  for (var i = 0; i < routers; i++)
    n(0x100 + i, NetNodeKind.router, i < 10 ? 1 : 0x100 + i - 10),
  for (var i = 0; i < leaves; i++)
    n(0x1000 + i, NetNodeKind.endDevice, routers == 0 ? 1 : 0x100 + i % routers),
]);

void main() {
  test('no hub: nothing to draw', () {
    final l = layoutNetworkMap(mapOf([n(2, NetNodeKind.router)]));
    expect(l.at, isEmpty);
  });

  test('the hub alone sits at the centre', () {
    final l = layoutNetworkMap(mapOf([n(1, NetNodeKind.hub)]));
    expect(l.at, {hub: Offset.zero});
    expect(l.bounds.contains(Offset.zero), isTrue);
  });

  test('every connected device is placed, unconnected ones are not', () {
    final m = mapOf([
      n(1, NetNodeKind.hub),
      n(2, NetNodeKind.router, 1),
      n(3, NetNodeKind.endDevice, 2),
      n(4, NetNodeKind.endDevice, 1),
      n(5, NetNodeKind.router),
      n(6, NetNodeKind.endDevice),
    ]);
    final l = layoutNetworkMap(m);
    expect(l.at.keys, unorderedEquals([id(1), id(2), id(3), id(4)]));
    for (final p in l.at.values) {
      expect(l.bounds.contains(p), isTrue);
    }
  });

  test('routers farther from the hub are drawn farther out', () {
    final l = layoutNetworkMap(big(30, 0));
    final near = l.at[id(0x100)]!.distance;
    final mid = l.at[id(0x100 + 10)]!.distance;
    final far = l.at[id(0x100 + 20)]!.distance;
    expect(mid - near, greaterThanOrEqualTo(netRingGap));
    expect(far - mid, greaterThanOrEqualTo(netRingGap));
  });

  test('a router two hops out sits behind the router it talks through', () {
    // Ten routers on the hub, two more behind the first two.
    final l = layoutNetworkMap(big(12, 0));
    for (final i in [10, 11]) {
      final child = l.at[id(0x100 + i)]!, parent = l.at[id(0x100 + i - 10)]!;
      expect((child.direction - parent.direction).abs(), lessThan(0.01));
      expect((child - parent).distance, lessThan(netRingGap * 1.6));
    }
  });

  test('routers on every ring keep a slot apart, in a big network', () {
    final m = big(60, 0);
    final l = layoutNetworkMap(m);
    final byRing = <int, List<Offset>>{};
    for (final n in m.nodes.where((n) => n.kind == NetNodeKind.router)) {
      (byRing[l.at[n.ieee]!.distance.round()] ??= []).add(l.at[n.ieee]!);
    }
    expect(byRing.length, 6);
    for (final points in byRing.values) {
      for (var a = 0; a < points.length; a++) {
        for (var b = a + 1; b < points.length; b++) {
          expect((points[a] - points[b]).distance, greaterThanOrEqualTo(netSlot - 0.01));
        }
      }
    }
  });

  test('many routers behind one: spread round it, none on another', () {
    final m = mapOf([
      n(1, NetNodeKind.hub),
      n(2, NetNodeKind.router, 1),
      n(3, NetNodeKind.router, 1),
      for (var i = 0; i < 9; i++) n(0x100 + i, NetNodeKind.router, 2),
      for (var i = 0; i < 9; i++) n(0x200 + i, NetNodeKind.router, 3),
    ]);
    final points = layoutNetworkMap(m).at.values.toList();
    for (var a = 0; a < points.length; a++) {
      for (var b = a + 1; b < points.length; b++) {
        expect((points[a] - points[b]).distance, greaterThanOrEqualTo(netSlot - 0.01));
      }
    }
  });

  test('an end device is drawn farther out than its router', () {
    final l = layoutNetworkMap(big(4, 12));
    for (var i = 0; i < 12; i++) {
      final leaf = l.at[id(0x1000 + i)]!, router = l.at[id(0x100 + i % 4)]!;
      expect(leaf.distance, greaterThan(router.distance));
      expect((leaf - router).distance, lessThanOrEqualTo(netLeafGap * 2 + 1));
    }
  });

  test('routers on a ring never overlap, however many', () {
    for (final count in [1, 2, 9, 40]) {
      final m = mapOf([
        n(1, NetNodeKind.hub),
        for (var i = 0; i < count; i++) n(0x100 + i, NetNodeKind.router, 1),
      ]);
      final points = layoutNetworkMap(m).at.values.toList();
      for (var a = 0; a < points.length; a++) {
        for (var b = a + 1; b < points.length; b++) {
          expect(
            (points[a] - points[b]).distance,
            greaterThanOrEqualTo(netSlot - 0.01),
            reason: '$count routers',
          );
        }
      }
    }
  });

  test('end devices of one router do not sit on each other', () {
    final m = mapOf([
      n(1, NetNodeKind.hub),
      n(2, NetNodeKind.router, 1),
      for (var i = 0; i < 20; i++) n(0x1000 + i, NetNodeKind.endDevice, 2),
    ]);
    final l = layoutNetworkMap(m);
    final points = [for (var i = 0; i < 20; i++) l.at[id(0x1000 + i)]!];
    for (var a = 0; a < points.length; a++) {
      for (var b = a + 1; b < points.length; b++) {
        expect((points[a] - points[b]).distance, greaterThan(netSlot * 0.8));
      }
    }
  });

  test('the hub\'s own end devices ring it, inside the first routers', () {
    final m = mapOf([
      n(1, NetNodeKind.hub),
      n(2, NetNodeKind.router, 1),
      for (var i = 0; i < 6; i++) n(0x1000 + i, NetNodeKind.endDevice, 1),
    ]);
    final l = layoutNetworkMap(m);
    final router = l.at[id(2)]!.distance;
    for (var i = 0; i < 6; i++) {
      final d = l.at[id(0x1000 + i)]!.distance;
      expect(d, greaterThanOrEqualTo(netLeafGap - 0.01));
      expect(router - d, greaterThanOrEqualTo(netRingGap - 0.01));
    }
  });

  test('the same map always draws the same way, whatever the node order', () {
    final a = big(12, 30);
    final b = mapOf(a.nodes.reversed.toList());
    expect(layoutNetworkMap(a).at, layoutNetworkMap(b).at);
    expect(layoutNetworkMap(a).bounds, layoutNetworkMap(b).bounds);
  });

  test('1, 16 and 150 devices lay out with finite positions', () {
    for (final m in [big(0, 0), big(5, 10), big(30, 119)]) {
      final l = layoutNetworkMap(m);
      expect(l.at, hasLength(m.nodes.length));
      for (final p in l.at.values) {
        expect(p.isFinite, isTrue);
      }
      expect(l.bounds.isFinite, isTrue);
    }
  });
}
