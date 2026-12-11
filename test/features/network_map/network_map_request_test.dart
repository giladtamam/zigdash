import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/features/network_map/network_map_request.dart';

class _Link implements HubLink {
  final published = <(String, String)>[];
  final listened = <String>[];
  final _streams = <String, StreamController<String>>{};
  void Function(String topic, String payload)? onPublish;
  bool isReady = true;

  /// Runs when a topic's subscription is acknowledged.
  void Function(String topic)? onReady;
  @override
  bool connected = true;

  @override
  Stream<String> listen(String topic) {
    listened.add(topic);
    return (_streams[topic] ??= StreamController<String>.broadcast()).stream;
  }

  void emit(String topic, String payload) => _streams[topic]?.add(payload);

  @override
  void publish(String topic, String payload, {bool retain = false}) {
    published.add((topic, payload));
    onPublish?.call(topic, payload);
  }

  @override
  Future<bool> ready(String topic) async {
    if (isReady) scheduleMicrotask(() => onReady?.call(topic));
    return isReady;
  }
}

const req = 'z/bridge/request/networkmap';
const res = 'z/bridge/response/networkmap';
const within = Duration(minutes: 3);

String _tx(_Link l) => jsonDecode(l.published.single.$2)['transaction'] as String;

String ok(String tx, {String type = 'raw'}) => jsonEncode({
  'status': 'ok',
  'transaction': tx,
  'data': {
    'type': type,
    'routes': false,
    'value': {'nodes': [], 'links': []},
  },
});

void main() {
  test('the wait grows with the devices asked, between 2 and 15 minutes', () {
    expect(networkMapWait(null), const Duration(minutes: 5));
    expect(networkMapWait(0), const Duration(minutes: 2));
    expect(networkMapWait(1), const Duration(minutes: 2));
    expect(networkMapWait(5), const Duration(seconds: 260));
    expect(networkMapWait(30), const Duration(minutes: 15));
    expect(networkMapWait(100), const Duration(minutes: 15));
  });

  test('asks for a raw map without routes and takes the answer', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      expect(link.published.single.$1, req);
      final sent = jsonDecode(link.published.single.$2) as Map;
      expect(sent['type'], 'raw');
      expect(sent['routes'], false);
      expect(link.listened.first, res, reason: 'listens before it asks');
      link.emit(res, ok(_tx(link)));
      async.flushMicrotasks();
      expect(got, isA<NetworkMapData>());
      expect((got as NetworkMapData).value['nodes'], isEmpty);
    });
  });

  test('another transaction, none, or junk is not ours', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      link.emit(res, ok('someone-else'));
      link.emit(res, jsonEncode({'status': 'ok', 'data': {'type': 'raw', 'value': {'nodes': []}}}));
      link.emit(res, jsonEncode({'status': 'error', 'error': 'x'}));
      link.emit(res, 'not json');
      link.emit(res, '');
      async.elapse(const Duration(seconds: 30));
      expect(got, isNull);
      async.elapse(within);
      expect(got, isA<NetworkMapNoAnswer>());
    });
  });

  test('an error with our transaction, another type or no nodes: failed', () {
    for (final payload in <String Function(String)>[
      (t) => jsonEncode({'status': 'error', 'transaction': t, 'error': 'x'}),
      (t) => ok(t, type: 'graphviz'),
      (t) => jsonEncode({'status': 'ok', 'transaction': t, 'data': {'type': 'raw', 'value': {}}}),
      (t) => jsonEncode({'status': 'ok', 'transaction': t}),
    ]) {
      fakeAsync((async) {
        final link = _Link();
        NetworkMapAnswer? got;
        requestNetworkMap(link, 'z', within: within).then((a) => got = a);
        async.elapse(networkMapStateSettle);
        link.emit(res, payload(_tx(link)));
        async.flushMicrotasks();
        expect(got, isA<NetworkMapFailed>());
      });
    }
  });

  test('nothing is sent when the subscription is not acknowledged', () {
    fakeAsync((async) {
      final link = _Link()..isReady = false;
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      expect(link.published, isEmpty);
      expect(got, isA<NetworkMapNoAnswer>());
    });
  });

  test('nothing is sent when the broker is not connected', () {
    fakeAsync((async) {
      final link = _Link()..connected = false;
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      expect(link.published, isEmpty);
      expect(got, isA<NetworkMapNoAnswer>());
    });
  });

  test('already offline: nothing is sent', () {
    for (final offline in ['offline', '{"state":"offline"}']) {
      fakeAsync((async) {
        final link = _Link();
        NetworkMapAnswer? got;
        requestNetworkMap(link, 'z', within: within).then((a) => got = a);
        link.emit('z/bridge/state', offline);
        async.elapse(networkMapStateSettle);
        expect(link.published, isEmpty);
        expect(got, isA<NetworkMapOffline>());
      });
    }
  });

  test('offline that arrives just after the acknowledgement: nothing is sent', () {
    fakeAsync((async) {
      final link = _Link();
      link.onReady = (t) {
        if (t == 'z/bridge/state') link.emit(t, '{"state":"offline"}');
      };
      NetworkMapAnswer? got;
      var sent = 0;
      requestNetworkMap(link, 'z', within: within, onSent: () => sent++)
          .then((a) => got = a);
      async.elapse(const Duration(seconds: 1));
      expect(link.published, isEmpty);
      expect(sent, 0);
      expect(got, isA<NetworkMapOffline>());
    });
  });

  test('an old offline the app kept, then the broker says online: it asks', () {
    fakeAsync((async) {
      final link = _Link();
      link.onReady = (t) {
        if (t == 'z/bridge/state') link.emit(t, '{"state":"online"}');
      };
      NetworkMapAnswer? got;
      var sent = 0;
      requestNetworkMap(link, 'z', within: within, onSent: () => sent++)
          .then((a) => got = a);
      link.emit('z/bridge/state', '{"state":"offline"}');
      async.elapse(const Duration(seconds: 1));
      expect(link.published, hasLength(1));
      expect(sent, 1);
      expect(got, isNull);
    });
  });

  test('no state at all: it asks after the short settle', () {
    fakeAsync((async) {
      final link = _Link();
      requestNetworkMap(link, 'z', within: within);
      async.elapse(const Duration(milliseconds: 400));
      expect(link.published, isEmpty);
      async.elapse(const Duration(milliseconds: 200));
      expect(link.published, hasLength(1));
    });
  });

  test('offline during the scan ends the wait after half a minute', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      link.emit('z/bridge/state', '{"state":"online"}');
      link.emit('z/bridge/state', '{"state":"offline"}');
      async.elapse(const Duration(seconds: 29));
      expect(got, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(got, isA<NetworkMapOffline>());
    });
  });

  test('offline then online again within half a minute: the scan goes on', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(networkMapStateSettle);
      link.emit('z/bridge/state', '{"state":"offline"}');
      async.elapse(const Duration(seconds: 10));
      link.emit('z/bridge/state', '{"state":"online"}');
      async.elapse(const Duration(seconds: 60));
      expect(got, isNull);
      link.emit(res, ok(_tx(link)));
      async.flushMicrotasks();
      expect(got, isA<NetworkMapData>());
    });
  });

  test('a state that says nothing readable changes nothing', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      link.emit('z/bridge/state', 'whatever');
      async.elapse(const Duration(seconds: 60));
      expect(link.published, hasLength(1));
      expect(got, isNull);
    });
  });

  test('a dropped connection ends the wait within a second', () {
    fakeAsync((async) {
      final link = _Link();
      var dropped = false;
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within, abandoned: () => dropped)
          .then((a) => got = a);
      async.elapse(const Duration(seconds: 5));
      expect(got, isNull);
      dropped = true;
      async.elapse(const Duration(seconds: 1));
      expect(got, isA<NetworkMapDropped>());
    });
  });

  test('already dropped: nothing is sent', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within, abandoned: () => true)
          .then((a) => got = a);
      async.elapse(networkMapStateSettle);
      expect(link.published, isEmpty);
      expect(got, isA<NetworkMapDropped>());
    });
  });

  test('no answer in time', () {
    fakeAsync((async) {
      final link = _Link();
      NetworkMapAnswer? got;
      requestNetworkMap(link, 'z', within: within).then((a) => got = a);
      async.elapse(within - const Duration(seconds: 1));
      expect(got, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(got, isA<NetworkMapNoAnswer>());
    });
  });
}
