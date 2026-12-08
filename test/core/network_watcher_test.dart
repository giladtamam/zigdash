import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/lifecycle/network_watcher.dart';
import 'package:zigdash/mqtt/net_switch.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// Records what the watcher tells the connections.
class _Registry extends MqttManagerRegistry {
  final calls = <String>[];
  DateTime? since;

  @override
  void noteNetwork(NetworkKind kind) => calls.add('note ${kind.name}');

  @override
  void networkChanged(NetworkKind kind, {DateTime? since}) {
    calls.add('changed ${kind.name}');
    this.since = since;
  }

  @override
  void checkConnections() => calls.add('check');
}

const wifi = [ConnectivityResult.wifi];
const mobile = [ConnectivityResult.mobile];

void main() {
  group('networkKindOf', () {
    test('reduces a reading to one kind', () {
      expect(networkKindOf(wifi), NetworkKind.wifiOrEthernet);
      expect(
        networkKindOf([ConnectivityResult.ethernet]),
        NetworkKind.wifiOrEthernet,
      );
      expect(
        networkKindOf([ConnectivityResult.wifi, ConnectivityResult.ethernet]),
        NetworkKind.wifiOrEthernet,
      );
      expect(networkKindOf(mobile), NetworkKind.mobile);
      expect(networkKindOf([ConnectivityResult.none]), NetworkKind.none);
      expect(networkKindOf(const []), NetworkKind.none);
    });

    test('any VPN, and kinds that don\'t reduce, are unknown', () {
      expect(
        networkKindOf([ConnectivityResult.vpn, ConnectivityResult.wifi]),
        NetworkKind.unknown,
      );
      expect(
        networkKindOf([ConnectivityResult.mobile, ConnectivityResult.vpn]),
        NetworkKind.unknown,
      );
      expect(
        networkKindOf([ConnectivityResult.wifi, ConnectivityResult.mobile]),
        NetworkKind.unknown,
      );
      expect(
        networkKindOf([ConnectivityResult.bluetooth]),
        NetworkKind.unknown,
      );
      expect(networkKindOf([ConnectivityResult.other]), NetworkKind.unknown);
    });
  });

  group('NetworkWatcher', () {
    late StreamController<List<ConnectivityResult>> events;
    late _Registry registry;

    NetworkWatcher watcher(FakeAsync async, {bool old = false}) {
      events = StreamController();
      registry = _Registry();
      return NetworkWatcher(
        registry,
        changes: events.stream,
        now: () => DateTime(2026, 11, 30).add(async.elapsed),
        oldNetSwitch: old,
      )..start();
    }

    test('the first event is the network as it is, not a change', () {
      fakeAsync((async) {
        final w = watcher(async);
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, ['note wifiOrEthernet']);
        w.dispose();
      });
    });

    test('a repeated reading is dropped', () {
      fakeAsync((async) {
        final w = watcher(async);
        events.add(wifi);
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        events.add([ConnectivityResult.wifi]);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, ['note wifiOrEthernet']);
        w.dispose();
      });
    });

    test('a burst is taken 500 ms after its last event, from its first', () {
      fakeAsync((async) {
        final w = watcher(async);
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        events.add([ConnectivityResult.none]);
        async.elapse(const Duration(milliseconds: 300));
        events.add(mobile);
        async.elapse(const Duration(milliseconds: 499));
        expect(registry.calls, ['note wifiOrEthernet']);
        async.elapse(const Duration(milliseconds: 1));
        expect(registry.calls, ['note wifiOrEthernet', 'changed mobile']);
        expect(
          registry.since,
          DateTime(2026, 11, 30).add(const Duration(seconds: 1)),
        );
        w.dispose();
      });
    });

    test('a burst that ends on the same kind checks the connections', () {
      fakeAsync((async) {
        final w = watcher(async);
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        events.add(mobile); // home Wi-Fi gone, the car's hotspot next
        async.elapse(const Duration(milliseconds: 200));
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, ['note wifiOrEthernet', 'check']);
        w.dispose();
      });
    });

    test('a VPN coming up is a change to unknown', () {
      fakeAsync((async) {
        final w = watcher(async);
        events.add(wifi);
        events.add([ConnectivityResult.wifi, ConnectivityResult.vpn]);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, ['note wifiOrEthernet', 'changed unknown']);
        w.dispose();
      });
    });

    test('in old mode events are only logged', () {
      fakeAsync((async) {
        final lines = <String>[];
        netLog = lines.add;
        addTearDown(() => netLog = null);
        final w = watcher(async, old: true);
        events.add(wifi);
        events.add(mobile);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, isEmpty);
        expect(lines, hasLength(3), reason: 'two events and the settled kind');
        w.dispose();
      });
    });

    test('current() reads the network', () async {
      final w = NetworkWatcher(_Registry(), check: () async => mobile);
      expect(await w.current(), NetworkKind.mobile);
    });

    test('a reading that fails or is late is no reading, not unknown', () {
      fakeAsync((async) {
        expect(
          readNetworkKind(check: () => Future.error(StateError('no plugin'))),
          completion(isNull),
        );
        NetworkKind? late = NetworkKind.unknown;
        readNetworkKind(
          check: () => Completer<List<ConnectivityResult>>().future,
        ).then((k) => late = k);
        async.elapse(const Duration(milliseconds: 300));
        expect(late, isNull, reason: 'a tap waits 300 ms at most');
      });
    });

    test(
      'a reading on resume counts as heard: the same one queued is a repeat',
      () {
        fakeAsync((async) {
          events = StreamController();
          registry = _Registry();
          final w = NetworkWatcher(
            registry,
            changes: events.stream,
            check: () async => mobile,
          )..start();
          events.add(wifi);
          async.flushMicrotasks();
          w.current(); // changed to mobile while away
          async.flushMicrotasks();
          events.add(mobile); // delivered after the resume
          async.elapse(const Duration(seconds: 1));
          expect(registry.calls, ['note wifiOrEthernet']);
          w.dispose();
        });
      },
    );

    test('a failed read on resume keeps the network as last heard', () {
      fakeAsync((async) {
        events = StreamController();
        registry = _Registry();
        final w = NetworkWatcher(
          registry,
          changes: events.stream,
          check: () => Future.error(StateError('no plugin')),
        )..start();
        events.add(wifi);
        async.flushMicrotasks();
        NetworkKind? read = NetworkKind.unknown;
        w.current().then((k) => read = k);
        async.flushMicrotasks();
        expect(read, isNull);
        events.add(mobile);
        async.elapse(const Duration(milliseconds: 100));
        events.add(wifi);
        async.elapse(const Duration(seconds: 1));
        expect(registry.calls, [
          'note wifiOrEthernet',
          'check',
        ], reason: 'still Wi-Fi: no change from a failed read');
        w.dispose();
      });
    });
  });

  test('the kind as taken: first reading, then each settled change', () {
    fakeAsync((async) {
      final events = StreamController<List<ConnectivityResult>>();
      final w = NetworkWatcher(_Registry(), changes: events.stream);
      final seen = <NetworkKind>[];
      w.kinds.listen(seen.add);
      w.start();
      expect(w.kind, isNull);
      events.add(wifi);
      async.flushMicrotasks();
      expect(w.kind, NetworkKind.wifiOrEthernet);
      events.add(mobile);
      async.elapse(const Duration(milliseconds: 100));
      expect(w.kind, NetworkKind.wifiOrEthernet, reason: 'not settled yet');
      async.elapse(const Duration(seconds: 1));
      expect(w.kind, NetworkKind.mobile);
      expect(seen, [NetworkKind.wifiOrEthernet, NetworkKind.mobile]);
      w.dispose();
    });
  });
}
