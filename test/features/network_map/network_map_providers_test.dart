import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/network_map/network_map_model.dart';
import 'package:zigdash/features/network_map/network_map_providers.dart';
import 'package:zigdash/features/network_map/network_map_request.dart';

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));

  List<Map<String, String>> get map => [
    for (final e in sent)
      if (e.$1 == 'network_map') e.$2,
  ];
}

const hub = '0x0000000000000001';
const r1 = '0x0000000000000011';

Map<String, dynamic> value() => {
  'nodes': [
    {'ieeeAddr': hub, 'type': 'Coordinator', 'friendlyName': 'Coordinator'},
    {'ieeeAddr': r1, 'type': 'Router', 'friendlyName': 'Plug'},
  ],
  'links': [
    {
      'source': {'ieeeAddr': r1},
      'target': {'ieeeAddr': hub},
      'lqi': 120,
      'relationship': 1,
    },
  ],
};

void main() {
  late Directory dir;
  late _Sink sink;
  late ProviderContainer container;
  late NetworkMapHome home;
  late List<Z2mDevice>? devices;

  /// What each ask is answered with; [asks] counts them, [sends] says
  /// whether the request "went out" before the answer.
  late List<Completer<NetworkMapAnswer>> answers;
  var asks = 0;
  var sends = true;
  var homeFails = false;
  int? askedWith;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('netmap');
    sink = _Sink();
    home = (demo: false, away: false);
    devices = const [];
    answers = [];
    asks = 0;
    sends = true;
    homeFails = false;
    askedWith = null;
    container = ProviderContainer(
      overrides: [
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
        networkMapStoreProvider.overrideWith((ref) async => NetworkMapStore(dir)),
        networkMapHomeProvider.overrideWithValue((_) async {
          if (homeFails) throw StateError('no home');
          return home;
        }),
        networkMapDevicesProvider.overrideWith((ref, id) => devices),
        networkMapAskProvider.overrideWithValue((id, {asked, onSent}) {
          asks++;
          askedWith = asked;
          if (sends) onSent?.call();
          final c = Completer<NetworkMapAnswer>();
          answers.add(c);
          return c.future;
        }),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await dir.delete(recursive: true);
  });

  NetworkMapNotifier notifier() => container.read(networkMapProvider('h').notifier);
  NetworkMapState state() => container.read(networkMapProvider('h'));
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  test('first open with nothing kept scans, keeps the map and counts it', () async {
    devices = const [
      Z2mDevice(friendlyName: 'Plug', type: 'Router', ieeeAddress: r1),
      Z2mDevice(friendlyName: 'Door', type: 'EndDevice', ieeeAddress: '0x21'),
    ];
    final opening = notifier().open();
    await settle();
    expect(state().scanning, isTrue);
    expect(askedWith, 2, reason: 'the coordinator and one router');
    answers.single.complete(NetworkMapData(value()));
    await opening;
    expect(state().scanning, isFalse);
    expect(state().problem, isNull);
    expect(state().map!.node(r1)!.parent, hub);
    expect(state().map!.unconnected.single.name, 'Door');
    expect((await NetworkMapStore(dir).read('h'))!.nodes, hasLength(3));
    expect(sink.map, [
      {'step': 'opened', 'cached': 'no', 'demo': 'no'},
      {'step': 'scan_started', 'from': 'first'},
      {
        'step': 'scan_done',
        'nodes': '1_10',
        'took': 'under_10s',
        'routers_failed': '0',
        'unconnected': '1_3',
      },
    ]);
  });

  test('a kept map is shown at once and nothing is asked', () async {
    await NetworkMapStore(dir).save(
      'h',
      parseNetworkMap(value(), takenAt: DateTime.utc(2026, 12, 1))!,
    );
    await notifier().open();
    expect(state().map!.takenAt, DateTime.utc(2026, 12, 1));
    expect(asks, 0);
    expect(sink.map, [
      {'step': 'opened', 'cached': 'yes', 'demo': 'no'},
    ]);
  });

  test('Refresh asks again; a second tap while it runs does not', () async {
    await NetworkMapStore(dir).save('h', parseNetworkMap(value(), takenAt: DateTime.utc(2026))!);
    await notifier().open();
    final a = notifier().scan();
    final b = notifier().scan();
    await settle();
    expect(asks, 1);
    answers.single.complete(NetworkMapData(value()));
    await Future.wait([a, b]);
    expect(state().map!.takenAt.isAfter(DateTime.utc(2026, 6)), isTrue);
    expect(sink.map[1], {'step': 'scan_started', 'from': 'refresh'});
  });

  test('leaving and reopening joins the scan that is running', () async {
    notifier().open();
    await settle();
    notifier().open(); // the screen again
    await settle();
    expect(asks, 1);
    expect(state().scanning, isTrue);
    answers.single.complete(NetworkMapData(value()));
    await settle();
    expect(state().map, isNotNull);
  });

  for (final (answer, problem, why) in <(NetworkMapAnswer, NetworkMapProblem, String)>[
    (const NetworkMapFailed(), NetworkMapProblem.failed, 'error'),
    (const NetworkMapNoAnswer(), NetworkMapProblem.noAnswer, 'no_answer'),
    (const NetworkMapOffline(), NetworkMapProblem.offline, 'offline'),
    (const NetworkMapDropped(), NetworkMapProblem.dropped, 'dropped'),
  ]) {
    test('a scan that ends $why keeps the old map and says so', () async {
      await NetworkMapStore(dir).save('h', parseNetworkMap(value(), takenAt: DateTime.utc(2026))!);
      await notifier().open();
      final scanning = notifier().scan();
      await settle();
      answers.single.complete(answer);
      await scanning;
      expect(state().problem, problem);
      expect(state().map!.takenAt, DateTime.utc(2026));
      expect(sink.map.last, {'step': 'scan_failed', 'why': why});
    });
  }

  test('an answer that is not a map counts as an error', () async {
    final opening = notifier().open();
    await settle();
    answers.single.complete(const NetworkMapData({'nodes': 'x'}));
    await opening;
    expect(state().problem, NetworkMapProblem.failed);
    expect(state().map, isNull);
  });

  test('offline before asking: counted as offline, with no scan started', () async {
    sends = false;
    final opening = notifier().open();
    await settle();
    answers.single.complete(const NetworkMapOffline());
    await opening;
    expect(sink.map, [
      {'step': 'opened', 'cached': 'no', 'demo': 'no'},
      {'step': 'scan_failed', 'why': 'offline'},
    ]);
  });

  test('a request that never went out is not a failed scan', () async {
    sends = false;
    final opening = notifier().open();
    await settle();
    answers.single.complete(const NetworkMapNoAnswer());
    await opening;
    expect(state().problem, NetworkMapProblem.noAnswer);
    expect(sink.map, hasLength(1));
  });

  test('away: nothing is asked on open, and nothing is counted as a scan', () async {
    home = (demo: false, away: true);
    await notifier().open();
    expect(asks, 0);
    expect(state().away, isTrue);
    expect(state().scanning, isFalse);
    expect(sink.map, [
      {'step': 'opened', 'cached': 'no', 'demo': 'no'},
    ]);
  });

  test('away found out by a Refresh: no problem shown, nothing counted', () async {
    await NetworkMapStore(dir).save('h', parseNetworkMap(value(), takenAt: DateTime.utc(2026))!);
    await notifier().open();
    sends = false;
    final scanning = notifier().scan();
    await settle();
    answers.single.complete(const NetworkMapAway());
    await scanning;
    expect(state().away, isTrue);
    expect(state().problem, isNull);
    expect(sink.map, hasLength(1));
  });

  test('the demo home shows a sample map and asks nothing', () async {
    home = (demo: true, away: false);
    devices = const [
      Z2mDevice(friendlyName: 'Lamp', type: 'Router', ieeeAddress: '0x11'),
      Z2mDevice(friendlyName: 'Plug', type: 'Router', ieeeAddress: '0x12'),
      Z2mDevice(friendlyName: 'Door', type: 'EndDevice', ieeeAddress: '0x21'),
      Z2mDevice(friendlyName: 'Leak', type: 'EndDevice', ieeeAddress: '0x22'),
    ];
    await notifier().open();
    await notifier().scan();
    expect(asks, 0);
    final map = state().map!;
    expect(state().demo, isTrue);
    expect(map.nodes, hasLength(5));
    expect(map.unconnected, isEmpty);
    expect(map.nodes.where((n) => n.weak), hasLength(1));
    expect(await NetworkMapStore(dir).read('h'), isNull, reason: 'not kept');
    expect(sink.map, [
      {'step': 'opened', 'cached': 'no', 'demo': 'yes'},
    ]);
  });

  test('the home is deleted during a scan: its answer is not kept or shown', () async {
    final opening = notifier().open();
    await settle();
    expect(state().scanning, isTrue);
    // What deleting a home does.
    await NetworkMapStore(dir).deleteHome('h');
    container.invalidate(networkMapProvider('h'));
    expect(state().loaded, isFalse);
    answers.single.complete(NetworkMapData(value()));
    await opening;
    await settle();
    expect(state().map, isNull);
    expect(File('${dir.path}/h.json').existsSync(), isFalse);
    expect(sink.map.where((e) => e['step'] == 'scan_done'), isEmpty);
  });

  test('after a reset the screen can open again', () async {
    await NetworkMapStore(dir).save('h', parseNetworkMap(value(), takenAt: DateTime.utc(2026))!);
    await notifier().open();
    container.invalidate(networkMapProvider('h'));
    await notifier().open();
    expect(state().loaded, isTrue);
    expect(state().map, isNotNull);
  });

  test('the home cannot be looked up: says it failed instead of staying empty', () async {
    homeFails = true;
    await notifier().open();
    expect(state().loaded, isTrue);
    expect(state().problem, NetworkMapProblem.failed);
    expect(asks, 0);
  });

  test('the device list that arrives during the scan names the devices', () async {
    devices = null;
    final opening = notifier().open();
    await settle();
    expect(askedWith, isNull, reason: 'no list yet');
    answers.single.complete(NetworkMapData(value()));
    await opening;
    expect(state().map!.node(r1)!.name, 'Plug');
  });

  test('the store: a damaged file is no map, and delete removes it', () async {
    final store = NetworkMapStore(dir);
    expect(await store.read('h'), isNull);
    await File('${dir.path}/h.json').writeAsString('{broken');
    expect(await store.read('h'), isNull);
    await store.save('h', parseNetworkMap(value(), takenAt: DateTime.utc(2026))!);
    expect(await store.read('h'), isNotNull);
    await store.deleteHome('h');
    expect(await store.read('h'), isNull);
    await store.deleteHome('h'); // already gone
  });

  test('offered to every home with a broker, not to a Zigbee2MQTT page home', () {
    expect(networkMapOffered(null), isTrue, reason: 'unset means MQTT');
    expect(networkMapOffered(ConnectionTransport.mqtt), isTrue);
    expect(networkMapOffered(ConnectionTransport.homeAssistant), isTrue);
    expect(networkMapOffered(ConnectionTransport.z2mPage), isFalse);
  });

  test('the buckets', () {
    expect([1, 10, 11, 30, 31, 80, 81].map(networkMapNodesBucket), [
      '1_10', '1_10', '11_30', '11_30', '31_80', '31_80', '80_plus',
    ]);
    expect(
      [9, 10, 59, 60, 299, 300].map((s) => networkMapTookBucket(Duration(seconds: s))),
      ['under_10s', '10_60s', '10_60s', '1_5min', '1_5min', 'over_5min'],
    );
    expect([0, 1, 2, 3].map(networkMapFailedBucket), ['0', '1_2', '1_2', '3_plus']);
    expect([0, 1, 3, 4].map(networkMapUnconnectedBucket), ['0', '1_3', '1_3', '4_plus']);
  });
}
