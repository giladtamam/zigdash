// History over the page (docs/design/plus-all-z2m.md §1 "Get, for
// History", §2b; stage 4): a day of History is read once by a get, the
// gets of one turn are batched, and a get that fails leaves nothing half
// read. Against a fake page that behaves like Zigbee2MQTT's frontend.ts.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';

import 'fake_z2m_page.dart';

String _day(int d, {String attr = 'temperature'}) =>
    'zigdash/history/0x01/$attr/2026-12-${d.toString().padLeft(2, '0')}';

String _record(int v) => '{"v":1,"s":[[0,$v,$v,$v]]}';

FakeZ2mPage _withEngine(FakeAsync async) {
  final page = FakeZ2mPage(now: () => async.getClock(DateTime(2026)).now());
  page.extensions[engineExtensionName] = doorEngineSource('4.0.0');
  page.restartTakes = Duration.zero;
  page
    ..up = true
    ..engine = (FakeEngine(page, doorEngineSource('4.0.0'))..start())
    ..kept['bridge/extensions'] = [
      {'name': engineExtensionName, 'code': ''},
    ];
  return page;
}

MqttManager _connect(FakeAsync async, FakeZ2mPage page, {String id = 'page-home'}) {
  final mgr = page.manager(id: id);
  unawaited(mgr.connect());
  async.flushMicrotasks();
  expect(mgr.status, MqttStatus.connected);
  return mgr;
}

/// The end of this turn of the event loop: the gets go out.
void _turn(FakeAsync async) {
  async.elapse(Duration.zero);
  async.flushMicrotasks();
}

/// Follows [topics]: what came for each, and how its subscribe ended.
class _View {
  _View(this.mgr, List<String> topics) {
    for (final t in topics) {
      ended[t] = 'waiting';
      _subs.add(mgr.subscribe(t).listen((m) => got[t] = m));
      mgr.subscribedOn(t).then((_) => ended[t] = 'acked', onError: (Object _) => ended[t] = 'refused');
    }
  }

  final MqttManager mgr;
  final got = <String, MqttRxMessage>{};
  final ended = <String, String>{};
  final _subs = <StreamSubscription<MqttRxMessage>>[];

  void close() {
    for (final s in _subs) {
      s.cancel();
    }
    for (final t in ended.keys) {
      mgr.unsubscribe(t);
    }
  }
}

/// The get frames the page received: their topic lists.
List<List<String>> _getFrames(FakeZ2mPage page) => [
  for (final f in page.received)
    if (f.$1 == 'zigdash/in' && f.$2 is Map && (f.$2 as Map)['get'] != null)
      ((f.$2 as Map)['get'] as List).cast<String>(),
];

void main() {
  test('the days of one turn go out as one get; kept records come, an absent day is acknowledged empty', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.broker[_day(21)] = _record(21);
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(19), _day(20), _day(21)]);
      async.flushMicrotasks();
      // Nothing yet: the turn has not ended.
      expect(_getFrames(page), isEmpty);
      _turn(async);
      expect(_getFrames(page), [
        [_day(19), _day(20), _day(21)],
      ]);
      expect(view.ended.values.toSet(), {'acked'});
      expect(view.got.keys.toSet(), {_day(20), _day(21)});
      expect(view.got[_day(21)]!.payload, _record(21));
      expect(view.got[_day(21)]!.retained, isTrue);
      // Never as a subscribe of its own, never on the broker.
      expect(page.received.map((f) => f.$1).toSet(), {'zigdash/in'});
      mgr.dispose();
    });
  });

  test('more than 64 days: gets of at most 64', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      final mgr = _connect(async, page);
      final topics = [
        for (var a = 0; a < 3; a++)
          for (var d = 1; d <= 25; d++) _day(d, attr: 'a$a'),
      ];
      final view = _View(mgr, topics);
      _turn(async);
      expect(_getFrames(page).map((g) => g.length), [64, 11]);
      expect(_getFrames(page).expand((g) => g).toSet(), topics.toSet());
      expect(view.ended.values.toSet(), {'acked'});
      mgr.dispose();
    });
  });

  test('a failed second batch: its days are refused, the first batch stands', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      final topics = [
        for (var a = 0; a < 3; a++)
          for (var d = 1; d <= 25; d++) _day(d, attr: 'a$a'),
      ];
      for (final t in topics) {
        page.broker[t] = _record(1);
      }
      page.getFails = (nth, _) => nth == 1;
      final mgr = _connect(async, page);
      final view = _View(mgr, topics);
      _turn(async);
      final first = _getFrames(page)[0], second = _getFrames(page)[1];
      expect(first.every((t) => view.ended[t] == 'acked'), isTrue);
      expect(second.every((t) => view.ended[t] == 'refused'), isTrue);
      // What the failed get brought before it lost its connection is dropped.
      expect(view.got.keys.toSet(), first.toSet());
      mgr.dispose();
    });
  });

  test('records and then err: refused, and nothing half read is handed on', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.getFails = (_, _) => true;
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20), _day(21)]);
      _turn(async);
      expect(view.ended.values.toSet(), {'refused'});
      expect(view.got, isEmpty);
      mgr.dispose();
    });
  });

  test('a get that never ends is refused after 10 s', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.getEnds = false;
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20), _day(21)]);
      _turn(async);
      async.elapse(const Duration(milliseconds: 9900));
      expect(view.ended.values.toSet(), {'waiting'});
      async.elapse(const Duration(milliseconds: 200));
      expect(view.ended.values.toSet(), {'refused'});
      expect(view.got, isEmpty);
      // A late done is nobody's.
      page.announce('bridge/zigdash/out', {'id': 'whatever', 'done': 1});
      async.flushMicrotasks();
      expect(view.ended.values.toSet(), {'refused'});
      mgr.dispose();
    });
  });

  test("History's retry: a refused day asked again inside 3 s sends a new get", () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.getFails = (nth, _) => nth == 0;
      final mgr = _connect(async, page);
      final first = _View(mgr, [_day(20)]);
      _turn(async);
      expect(first.ended[_day(20)], 'refused');
      first.close();
      async.elapse(const Duration(milliseconds: 200));
      final second = _View(mgr, [_day(20)]);
      _turn(async);
      expect(page.gets, hasLength(2));
      expect(second.ended[_day(20)], 'acked');
      expect(second.got[_day(20)]!.payload, _record(20));
      mgr.dispose();
    });
  });

  test('a view that closes and opens again reads again: a day is never kept warm', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      final mgr = _connect(async, page);
      final first = _View(mgr, [_day(20)]);
      _turn(async);
      first.close();
      // The recorder rewrote the day meanwhile.
      page.broker[_day(20)] = _record(99);
      async.elapse(const Duration(seconds: 1));
      final second = _View(mgr, [_day(20)]);
      _turn(async);
      expect(page.gets, hasLength(2));
      expect(second.got[_day(20)]!.payload, _record(99));
      mgr.dispose();
    });
  });

  test('a day left and asked again while its get runs: the old get ends for nobody', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.getTakes = const Duration(seconds: 1);
      page.getFails = (nth, _) => nth == 0;
      final mgr = _connect(async, page);
      final first = _View(mgr, [_day(20)]);
      _turn(async);
      first.close();
      final second = _View(mgr, [_day(20)]);
      _turn(async);
      async.elapse(const Duration(milliseconds: 1100));
      // The first get failed after the second was asked, and did not
      // refuse it.
      expect(page.gets, hasLength(2));
      expect(second.ended[_day(20)], 'acked');
      mgr.dispose();
    });
  });

  test('asked while the door waits: held, and sent when it opens', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.engine!.answersHello = false;
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20)]);
      _turn(async);
      expect(mgr.doorState, PageDoorState.waiting);
      expect(_getFrames(page), isEmpty);
      expect(view.ended[_day(20)], 'waiting');
      page.engine!.answersHello = true;
      mgr.pageDoor!.rehello();
      _turn(async);
      expect(mgr.doorState, PageDoorState.open);
      expect(view.ended[_day(20)], 'acked');
      expect(view.got[_day(20)]!.payload, _record(20));
      mgr.dispose();
    });
  });

  test('asked while the door waits, and no door comes: refused with it', () {
    fakeAsync((async) {
      final page = FakeZ2mPage();
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20)]);
      _turn(async);
      expect(view.ended[_day(20)], 'waiting');
      async.elapse(const Duration(seconds: 6));
      expect(mgr.doorState, PageDoorState.noDoor);
      expect(view.ended[_day(20)], 'refused');
      // And with no door a new ask is refused at once.
      final again = _View(mgr, [_day(21)]);
      async.flushMicrotasks();
      expect(again.ended[_day(21)], 'refused');
      expect(page.received.where((f) => f.$2 is Map && (f.$2 as Map)['get'] != null), isEmpty);
      mgr.dispose();
    });
  });

  test('the socket closes while a get runs: refused, not left waiting', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.getTakes = const Duration(seconds: 1);
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20)]);
      _turn(async);
      expect(view.ended[_day(20)], 'waiting');
      page.dropClients();
      async.flushMicrotasks();
      expect(view.ended[_day(20)], 'refused');
      mgr.dispose();
    });
  });

  test('the Engine is replaced while a get runs (a new hello): refused', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.getTakes = const Duration(seconds: 1);
      final mgr = _connect(async, page);
      final view = _View(mgr, [_day(20)]);
      _turn(async);
      mgr.pageDoor!.rehello();
      async.flushMicrotasks();
      expect(view.ended[_day(20)], 'refused');
      mgr.dispose();
    });
  });

  test("two phones on one page: neither takes the other's records or its end", () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.broker[_day(20)] = _record(20);
      page.broker[_day(21)] = _record(21);
      page.getTakes = const Duration(milliseconds: 100);
      final a = _connect(async, page, id: 'a');
      final b = _connect(async, page, id: 'b');
      final va = _View(a, [_day(20)]);
      _turn(async);
      async.elapse(const Duration(milliseconds: 50));
      final vb = _View(b, [_day(21)]);
      _turn(async);
      async.elapse(const Duration(milliseconds: 60));
      // A's get ended: B's still runs and saw none of it.
      expect(va.ended[_day(20)], 'acked');
      expect(vb.ended[_day(21)], 'waiting');
      expect(vb.got, isEmpty);
      async.elapse(const Duration(milliseconds: 60));
      expect(vb.ended[_day(21)], 'acked');
      expect(va.got.keys, [_day(20)]);
      expect(vb.got.keys, [_day(21)]);
      a.dispose();
      b.dispose();
    });
  });

  test('more than two gets at once wait their turn; none is lost', () {
    fakeAsync((async) {
      final page = _withEngine(async);
      page.getTakes = const Duration(milliseconds: 300);
      final mgr = _connect(async, page);
      final views = <_View>[];
      for (var i = 0; i < 4; i++) {
        views.add(_View(mgr, [_day(10 + i)]));
        _turn(async);
      }
      expect(_getFrames(page), hasLength(4));
      async.elapse(const Duration(milliseconds: 350));
      expect(views.map((v) => v.ended.values.single), ['acked', 'acked', 'waiting', 'waiting']);
      async.elapse(const Duration(milliseconds: 300));
      expect(views.map((v) => v.ended.values.single).toSet(), {'acked'});
      mgr.dispose();
    });
  });
}
