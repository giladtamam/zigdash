import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/network_map/network_map_model.dart';

const hub = '0x0000000000000001';
String id(int n) => '0x${n.toRadixString(16).padLeft(16, '0')}';

Map<String, Object?> node(String ieee, String type, {String? name, List<String>? failed}) => {
  'ieeeAddr': ieee,
  'friendlyName': name ?? ieee,
  'type': type,
  'networkAddress': 0x1234,
  if (failed != null) 'failed': failed,
};

/// [target] read its table and found [source] in it.
Map<String, Object?> link(String source, String target, int lqi, {int rel = 2, bool old = false}) => {
  'source': {'ieeeAddr': source, 'networkAddress': 1},
  'target': {'ieeeAddr': target, 'networkAddress': 2},
  if (old) 'linkquality': lqi else 'lqi': lqi,
  'relationship': rel,
  'depth': 1,
};

final at = DateTime.utc(2026, 12, 8, 10);

NetMap parse(List<Object?> nodes, List<Object?> links, {List<Z2mDevice> devices = const []}) =>
    parseNetworkMap({'nodes': nodes, 'links': links}, devices: devices, takenAt: at)!;

void main() {
  final r1 = id(0x11), r2 = id(0x12), r3 = id(0x13), e1 = id(0x21);

  test('not a map, or no node list: null', () {
    expect(parseNetworkMap(null, takenAt: at), isNull);
    expect(parseNetworkMap({'links': []}, takenAt: at), isNull);
  });

  test('hub only', () {
    final m = parse([node(hub, 'Coordinator', name: 'Coordinator')], []);
    expect(m.nodes, hasLength(1));
    expect(m.hub!.ieee, hub);
    expect(m.unconnected, isEmpty);
    expect(m.hops(hub), 0);
  });

  test('a router heard by the hub hangs on the hub', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router', name: 'Plug')],
      [link(r1, hub, 120)],
    );
    expect(m.node(r1)!.parent, hub);
    expect(m.node(r1)!.lqi, 120);
    expect(m.node(r1)!.name, 'Plug');
    expect(m.hops(r1), 1);
  });

  test('a link heard both ways counts as the weaker one', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router')],
      [link(r1, hub, 120), link(hub, r1, 25)],
    );
    expect(m.node(r1)!.lqi, 25);
    expect(m.node(r1)!.weak, isTrue);
  });

  test('a router two hops out takes the nearer router with the best link', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(r3, 'Router')],
      [
        link(r1, hub, 200),
        link(r2, hub, 200),
        link(r3, r1, 60),
        link(r3, r2, 90),
        link(r2, r3, 80), // both ways with r2: 80
      ],
    );
    expect(m.node(r3)!.parent, r2);
    expect(m.node(r3)!.lqi, 80);
    expect(m.hops(r3), 2);
  });

  test('an end device goes to the router that calls it its child', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(e1, 'EndDevice')],
      [
        link(r1, hub, 200),
        link(r2, hub, 200),
        link(e1, r1, 40, rel: 1),
        link(e1, r2, 250, rel: 3),
      ],
    );
    expect(m.node(e1)!.parent, r1);
    expect(m.node(e1)!.lqi, 40);
    expect(m.hops(e1), 2);
  });

  test('no router calls it its child: the one that hears it best', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(e1, 'EndDevice')],
      [
        link(r1, hub, 200),
        link(r2, hub, 200),
        link(e1, r1, 40, rel: 3),
        link(e1, r2, 90, rel: 3),
      ],
    );
    expect(m.node(e1)!.parent, r2);
  });

  test('two routers call it their child: the better of those two, not a third', () {
    final m = parse(
      [
        node(hub, 'Coordinator'),
        node(r1, 'Router'),
        node(r2, 'Router'),
        node(r3, 'Router'),
        node(e1, 'EndDevice'),
      ],
      [
        link(r1, hub, 200),
        link(r2, hub, 200),
        link(r3, hub, 200),
        link(e1, r1, 40, rel: 1),
        link(e1, r2, 90, rel: 1),
        link(e1, r3, 250, rel: 3),
      ],
    );
    expect(m.node(e1)!.parent, r2);
    expect(m.node(e1)!.lqi, 90);
  });

  test('an end device that is a child of the hub', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(e1, 'EndDevice')],
      [link(e1, hub, 77, rel: 1)],
    );
    expect(m.node(e1)!.parent, hub);
    expect(m.hops(e1), 1);
  });

  test('the old linkquality field is read when lqi is missing', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router')],
      [link(r1, hub, 66, old: true)],
    );
    expect(m.node(r1)!.lqi, 66);
  });

  test('relationship is read as a number only', () {
    final l = link(e1, r1, 40)..['relationship'] = 'Child';
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(e1, 'EndDevice')],
      [link(r1, hub, 200), link(r2, hub, 200), l, link(e1, r2, 90, rel: 3)],
    );
    expect(m.node(e1)!.parent, r2);
  });

  test('no path to the hub: unconnected, never hidden', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(e1, 'EndDevice')],
      [link(r1, hub, 200), link(e1, r2, 90, rel: 1)],
    );
    expect(m.unconnected.map((n) => n.ieee), unorderedEquals([r2, e1]));
    expect(m.hops(e1), isNull);
    expect(m.connected.map((n) => n.ieee), unorderedEquals([hub, r1]));
  });

  test('a failed router is marked and stays where a neighbour heard it', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router', failed: ['lqi'])],
      [link(r1, hub, 50)],
    );
    expect(m.node(r1)!.failed, isTrue);
    expect(m.node(r1)!.parent, hub);
  });

  test('dropped: no address, unknown end, self link, zero address, no lqi', () {
    final m = parse(
      [
        node(hub, 'Coordinator'),
        node(r1, 'Router'),
        {'friendlyName': 'ghost', 'type': 'Router'},
        'junk',
      ],
      [
        link(r1, r1, 200),
        link(id(0x99), hub, 200),
        link(r1, '0x0000000000000000', 200),
        {'source': {'ieeeAddr': r1}, 'target': {'ieeeAddr': hub}},
        'junk',
      ],
    );
    expect(m.nodes.map((n) => n.ieee), [hub, r1]);
    expect(m.node(r1)!.parent, isNull);
  });

  test('the deprecated address fields are read when the objects are missing', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router')],
      [
        {'sourceIeeeAddr': r1, 'targetIeeeAddr': hub, 'lqi': 99},
      ],
    );
    expect(m.node(r1)!.parent, hub);
  });

  test('names: the app name, then the friendly name, then the short address', () {
    final m = parse(
      [
        node(hub, 'Coordinator'),
        node(r1, 'Router', name: r1),
        node(r2, 'Router', name: 'Hall plug'),
        {'ieeeAddr': r3, 'type': 'Router', 'networkAddress': 0xab},
      ],
      [],
      devices: [
        Z2mDevice(friendlyName: r1, type: 'Router', ieeeAddress: r1, description: 'Smart plug'),
      ],
    );
    expect(m.node(r1)!.name, 'Smart plug 0011');
    expect(m.node(r1)!.named, isFalse);
    expect(m.node(r1)!.what, 'Smart plug');
    expect(m.node(r2)!.name, 'Hall plug');
    expect(m.node(r2)!.named, isTrue);
    expect(m.node(r3)!.name, '0x00ab');
    expect(m.node(r3)!.named, isFalse);
  });

  test('devices the scan did not return are added as not seen', () {
    final m = parse(
      [node(hub, 'Coordinator')],
      [],
      devices: [
        Z2mDevice(friendlyName: 'Door', type: 'EndDevice', ieeeAddress: e1),
        Z2mDevice(friendlyName: 'Off', type: 'Router', ieeeAddress: r1, disabled: true),
        Z2mDevice(friendlyName: 'Button', type: 'GreenPower', ieeeAddress: r2),
        const Z2mDevice(friendlyName: 'No address', type: 'Router'),
      ],
    );
    expect(m.nodes.map((n) => n.ieee), [hub, e1]);
    final door = m.node(e1)!;
    expect(door.seen, isFalse);
    expect(door.kind, NetNodeKind.endDevice);
    expect(m.unconnected.single.ieee, e1);
  });

  test('the same answer in another order gives the same map', () {
    final nodes = [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(e1, 'EndDevice')];
    final links = [link(r1, hub, 100), link(r2, hub, 100), link(e1, r1, 50), link(e1, r2, 50)];
    final a = parse(nodes, links), b = parse(nodes.reversed.toList(), links.reversed.toList());
    expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
  });

  test('150 nodes parse and every one is placed or listed', () {
    final nodes = [node(hub, 'Coordinator')], links = <Object?>[];
    for (var i = 0; i < 30; i++) {
      nodes.add(node(id(0x100 + i), 'Router'));
      links.add(link(id(0x100 + i), i < 10 ? hub : id(0x100 + i - 10), 100 + i));
    }
    for (var i = 0; i < 119; i++) {
      nodes.add(node(id(0x1000 + i), 'EndDevice'));
      links.add(link(id(0x1000 + i), id(0x100 + i % 30), 80, rel: 1));
    }
    final m = parse(nodes, links);
    expect(m.nodes, hasLength(150));
    expect(m.unconnected, isEmpty);
    expect(m.hops(id(0x100 + 29)), 3);
  });

  test('the cache form round-trips, and a damaged one is no map', () {
    final m = parse(
      [node(hub, 'Coordinator'), node(r1, 'Router', failed: ['lqi'])],
      [link(r1, hub, 20)],
      devices: [Z2mDevice(friendlyName: 'Door', type: 'EndDevice', ieeeAddress: e1, model: 'X1')],
    );
    final back = NetMap.fromJson(jsonDecode(jsonEncode(m.toJson())))!;
    expect(jsonEncode(back.toJson()), jsonEncode(m.toJson()));
    expect(back.takenAt, at);
    expect(back.node(r1)!.failed, isTrue);
    expect(back.node(e1)!.seen, isFalse);
    expect(NetMap.fromJson('x'), isNull);
    expect(NetMap.fromJson({'v': 99, 'at': 1, 'nodes': []}), isNull);
    expect(NetMap.fromJson({'v': 1, 'at': 1, 'nodes': [{'ieee': 1}]}), isNull);
    for (final bad in [{'parent': 5}, {'lqi': 'x'}, {'what': 1}, {'lastSeen': 'y'}]) {
      expect(
        NetMap.fromJson({
          'v': 1,
          'at': 1,
          'nodes': [{'ieee': hub, 'name': 'Hub', 'kind': 'hub', ...bad}],
        }),
        isNull,
        reason: '$bad',
      );
    }
  });

  test('asked: the coordinator, routers and unknown types; not end devices, disabled or Green Power', () {
    expect(networkMapAsked(const []), 1);
    expect(
      networkMapAsked([
        const Z2mDevice(friendlyName: 'a', type: 'Router'),
        const Z2mDevice(friendlyName: 'b', type: 'Unknown'),
        const Z2mDevice(friendlyName: 'c', type: 'EndDevice'),
        const Z2mDevice(friendlyName: 'd', type: 'Router', disabled: true),
        const Z2mDevice(friendlyName: 'e', type: 'GreenPower'),
      ]),
      3,
    );
  });

  test('bridge/devices carries disabled', () {
    final list = parseBridgeDevices(jsonEncode([
      {'friendly_name': 'a', 'type': 'Router', 'ieee_address': r1, 'disabled': true},
      {'friendly_name': 'b', 'type': 'Router', 'ieee_address': r2},
    ]));
    expect(list.map((d) => d.disabled), [true, false]);
  });

  group('weak links between routers (rev 3.3)', () {
    final r4 = id(0x14), ghost = id(0x99);

    // The link table of a real scan (2026-12-08), with invented addresses.
    NetMap real() => parse(
      [
        node(hub, 'Coordinator', name: 'Coordinator'),
        for (final r in [r1, r2, r3, r4]) node(r, 'Router'),
      ],
      [
        link(r2, hub, 116), link(r3, hub, 58), link(ghost, hub, 12),
        link(r4, hub, 7), link(r1, hub, 192),
        link(hub, r1, 255, rel: 0), link(r2, r1, 150), link(r3, r1, 77),
        link(hub, r2, 255), link(r3, r2, 0), link(ghost, r2, 0),
        link(r1, r2, 255),
        link(hub, r3, 158, rel: 0), link(r2, r3, 49), link(ghost, r3, 105),
        link(r4, r3, 150), link(r1, r3, 104),
        link(hub, r4, 71), link(r3, r4, 128), link(ghost, r4, 112),
        link(r1, r4, 27),
      ],
    );

    test('the real scan: only the weak router moves behind its neighbour', () {
      final m = real();
      for (final r in [r1, r2, r3]) {
        expect(m.node(r)!.parent, hub);
        expect(m.hops(r), 1);
      }
      expect(m.node(r1)!.lqi, 192);
      expect(m.node(r2)!.lqi, 116);
      expect(m.node(r3)!.lqi, 58);
      expect(m.node(r4)!.parent, r3);
      expect(m.node(r4)!.lqi, 128);
      expect(m.hops(r4), 2);
      expect(m.nodes.where((n) => n.weak), isEmpty);
      expect(m.unconnected, isEmpty);
      expect(m.node(ghost), isNull);
    });

    test('a 0 beside a real value is not measured, not weak', () {
      final m = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router')],
        [link(r1, hub, 0), link(hub, r1, 90)],
      );
      expect(m.node(r1)!.lqi, 90);
      expect(m.node(r1)!.weak, isFalse);
    });

    test('0 both ways, or 0 heard one way only, stays weak', () {
      final both = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router')],
        [link(r1, hub, 0), link(hub, r1, 0)],
      );
      expect(both.node(r1)!.lqi, 0);
      final one = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router')],
        [link(r1, hub, 0)],
      );
      expect(one.node(r1)!.weak, isTrue);
    });

    test('a router only a weak link reaches stays on it, weak', () {
      final m = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router')],
        [link(r1, hub, 12), link(hub, r1, 80)],
      );
      expect(m.node(r1)!.parent, hub);
      expect(m.node(r1)!.weak, isTrue);
    });

    test('a group behind weak links costs one weak link, the best one', () {
      // r1 and r2 hear the hub weakly (10 and 25) and each other well.
      final m = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router'), node(r3, 'Router')],
        [link(r1, hub, 10), link(r2, hub, 25), link(r1, r2, 200), link(r3, r1, 90)],
      );
      expect(m.node(r2)!.parent, hub);
      expect(m.node(r2)!.weak, isTrue);
      expect(m.node(r1)!.parent, r2);
      expect(m.node(r1)!.weak, isFalse);
      expect(m.node(r3)!.parent, r1);
      expect(m.hops(r3), 3, reason: 'steps along its parents');
      expect(m.nodes.where((n) => n.weak).map((n) => n.ieee), [r2]);
    });

    test('equal weak links: the lower address wins, whatever the order', () {
      NetMap of(List<Object?> links) => parse(
        [node(hub, 'Coordinator'), node(r1, 'Router'), node(r2, 'Router')],
        links,
      );
      final a = of([link(r1, hub, 20), link(r2, hub, 20), link(r1, r2, 100)]);
      final b = of([link(r1, r2, 100), link(r2, hub, 20), link(r1, hub, 20)]);
      for (final m in [a, b]) {
        expect(m.node(r1)!.parent, hub);
        expect(m.node(r2)!.parent, r1);
      }
    });

    test('an end device behind a router reached over a weak link is placed', () {
      final m = parse(
        [node(hub, 'Coordinator'), node(r1, 'Router'), node(e1, 'EndDevice')],
        [link(r1, hub, 5), link(e1, r1, 140, rel: 1)],
      );
      expect(m.node(e1)!.parent, r1);
      expect(m.hops(e1), 2);
    });
  });
}
