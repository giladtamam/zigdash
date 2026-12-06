import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/gates/gate_setup_entry.dart' show engineSettled, engineSettleWait;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../features/gates/fake_hub.dart';
import 'engine_view_connected_test.dart' show NoHomeRepo;

// docs/design/automation-reliability.md 1.3: no false "paused", no false
// "running".

const _info = 'zigbee2mqtt/bridge/info';
const _extensions = 'zigbee2mqtt/bridge/extensions';
const _hubInfo = {
  'version': '2.14.3',
  'config': {
    'advanced': {'enable_external_js': true},
  },
};
const _listed = [
  {'name': 'zigdash-engine.js'},
];

/// A phone and a hub on one fake clock; [freeze] moves the clock without
/// firing a timer (Android froze the app).
class _Rig {
  _Rig(this.async, this.prefs) {
    hub = FakeHub(now: now);
  }
  final FakeAsync async;
  final SharedPreferences prefs;
  final start = DateTime(2026, 12, 6, 12);
  var skew = Duration.zero;
  DateTime now() => start.add(async.elapsed + skew);
  late final FakeHub hub;
  ProviderContainer? container;
  ProviderSubscription<AsyncValue<EngineView>>? watching;
  final sink = _Sink();

  /// The Engine this app ships; by default no newer than the hub's.
  var bundled = "const ENGINE_VERSION = '3.0.0';";
  final views = <EngineView>[];
  EngineView get last => views.last;
  List<HubEnginePhase> get phases => [for (final v in views) v.phase];

  /// The hub's report, by the hub's clock [at] (default now).
  Map<String, Object?> report({DateTime? at}) => {
    'engine': '3.10.2',
    'rules_loaded': 1,
    'at': (at ?? now()).toUtc().toIso8601String(),
  };

  /// Zigbee2MQTT's retained info and an extension list with the Engine.
  void zigbee2mqtt({bool listed = true}) {
    hub.retained[_info] = jsonEncode(_hubInfo);
    if (listed) hub.retained[_extensions] = jsonEncode(_listed);
  }

  void heartbeat({DateTime? at, bool retain = true}) =>
      hub.send(EngineTopics.state, report(at: at), retain: retain);

  void open() {
    final c = container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectionRepoProvider.overrideWithValue(NoHomeRepo()),
        homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        engineSourceProvider.overrideWith((ref) async => bundled),
        analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
      ],
    );
    watching = c.listen<AsyncValue<EngineView>>(engineViewProvider('c1'), (_, next) {
      final v = next.valueOrNull;
      if (v != null && !next.isLoading) views.add(v);
    }, fireImmediately: true);
    async.flushMicrotasks();
    async.elapse(Duration.zero);
  }

  void elapse(Duration d) => async.elapse(d);
  void freeze(Duration d) => skew += d;

  void close() {
    container?.dispose();
    hub.dispose();
  }
}

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  void run(void Function(_Rig rig) body) => fakeAsync((async) {
    final rig = _Rig(async, prefs);
    body(rig);
    rig.close();
  });

  group('grace', () {
    test('extensions before the state: checking, then running', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        expect(rig.last.phase, HubEnginePhase.checking);
        rig.elapse(const Duration(seconds: 2));
        rig.heartbeat(retain: false);
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });

    test('no report: paused at 10 s by its own timer, inside the 20 s check', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        rig.elapse(const Duration(seconds: 9));
        expect(rig.last.phase, HubEnginePhase.checking);
        rig.elapse(const Duration(milliseconds: 1200));
        expect(rig.last.phase, HubEnginePhase.paused);
        expect(rig.last.pausedWhy, PausedWhy.noReport);
        expect(rig.last.graceOver, isTrue);
      });
    });

    test('cleared and back within 10 s: never paused', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        expect(rig.last.phase, HubEnginePhase.running);
        rig.elapse(const Duration(seconds: 20));
        rig.hub.send(EngineTopics.state, '', retain: true); // stop() clears it
        rig.elapse(const Duration(seconds: 6));
        rig.heartbeat();
        rig.elapse(const Duration(seconds: 30));
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });

    test('a late list caps the first grace inside the 20 s check', () {
      run((rig) {
        rig.zigbee2mqtt(listed: false);
        rig.open();
        rig.elapse(const Duration(seconds: 15));
        rig.hub.send(_extensions, _listed, retain: true);
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.checking);
        rig.elapse(const Duration(seconds: 4, milliseconds: 200)); // 19.2 s
        expect(rig.last.phase, HubEnginePhase.paused);
      });
    });

    test('a grace after 9 s of provider life still lasts 10 s', () {
      run((rig) {
        rig.zigbee2mqtt(listed: false);
        rig.open();
        rig.elapse(const Duration(seconds: 9));
        rig.hub.send(_extensions, _listed, retain: true);
        rig.elapse(const Duration(milliseconds: 9900)); // 18.9 s
        expect(rig.last.phase, HubEnginePhase.checking);
        rig.elapse(const Duration(milliseconds: 300));
        expect(rig.last.phase, HubEnginePhase.paused);
      });
    });

    test('first list at 25 s and the state 200 ms later: never paused', () {
      run((rig) {
        rig.zigbee2mqtt(listed: false);
        rig.open();
        rig.elapse(const Duration(seconds: 25));
        rig.hub.send(_extensions, _listed, retain: true);
        rig.elapse(const Duration(milliseconds: 200));
        rig.heartbeat(retain: false);
        rig.elapse(const Duration(seconds: 5));
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });
  });

  group('what counts for health', () {
    test('a last-known (-1) state never yields running', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        rig.hub.send(EngineTopics.state, rig.report(), gen: -1);
        rig.elapse(const Duration(seconds: 15));
        expect(rig.phases, isNot(contains(HubEnginePhase.running)));
        expect(rig.last.phase, HubEnginePhase.paused);
      });
    });

    test('a retained report 20 min old by the hub clock: paused (stale)', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.heartbeat(at: rig.now().subtract(const Duration(minutes: 20)));
        rig.open();
        expect(rig.last.phase, HubEnginePhase.paused);
        expect(rig.last.pausedWhy, PausedWhy.stale);
      });
    });

    test('a live heartbeat with an old hub time: running, clock off', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        rig.heartbeat(at: rig.now().subtract(const Duration(minutes: 20)), retain: false);
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.last.clockOff, isTrue);
      });
    });

    test('slow hub clock, only a retained report: paused (stale), then '
        'running + clock off on its first heartbeat', () {
      run((rig) {
        final slow = rig.now().subtract(const Duration(minutes: 20));
        rig.zigbee2mqtt();
        rig.heartbeat(at: slow);
        rig.open();
        expect(rig.last.pausedWhy, PausedWhy.stale);
        rig.elapse(const Duration(seconds: 20));
        rig.heartbeat(at: slow.add(const Duration(seconds: 20)), retain: false);
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.last.clockOff, isTrue);
      });
    });

    test('the gate watch subscribes a tick before the view with an old '
        'state: checking until the broker\'s copy', () {
      run((rig) {
        rig.zigbee2mqtt();
        // Heard earlier in the session, then let go.
        rig.hub.subscribe(EngineTopics.state);
        rig.heartbeat(retain: false);
        rig.hub.unsubscribe(EngineTopics.state);
        rig.elapse(const Duration(seconds: 100));
        // The gate watch: a new SUBSCRIBE, whose copy takes 2 s.
        rig.hub.ackDelays[EngineTopics.state] = const Duration(seconds: 2);
        rig.hub.subscribe(EngineTopics.state);
        rig.open();
        expect(rig.last.phase, HubEnginePhase.checking);
        rig.heartbeat(); // the broker's copy follows the SUBACK
        rig.elapse(const Duration(seconds: 2));
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });

    test('a watch subscribed all along with a silent Engine: paused (silent) at once', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.hub.subscribe(EngineTopics.state);
        rig.elapse(Duration.zero);
        rig.heartbeat(retain: false);
        rig.elapse(const Duration(seconds: 100));
        rig.open();
        expect(rig.last.phase, HubEnginePhase.paused);
        expect(rig.last.pausedWhy, PausedWhy.silent);
      });
    });
  });

  group('not connected: hold, don\'t judge', () {
    test('"Try again" while disconnected: checking', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        expect(rig.last.phase, HubEnginePhase.running);
        rig.hub.drop();
        rig.container!.invalidate(engineViewProvider('c1'));
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.checking);
        expect(rig.last.connected, isFalse);
      });
    });

    for (final relay in [false, true]) {
      final where = relay ? 'relay' : 'direct';
      test('running, drop, held; reconnect: no paused, running when the copy lands ($where)', () {
        run((rig) {
          if (relay) rig.hub.endpoint = MqttEndpoint.relay;
          rig.zigbee2mqtt();
          rig.heartbeat();
          rig.open();
          expect(rig.last.phase, HubEnginePhase.running);
          final from = rig.views.length;
          rig.hub.drop();
          rig.elapse(const Duration(seconds: 120));
          expect(rig.last.phase, HubEnginePhase.running, reason: 'held while not connected');
          expect(rig.last.connected, isFalse);
          rig.hub.ackDelays[EngineTopics.state] = const Duration(seconds: 4);
          rig.hub.endpoint = relay ? MqttEndpoint.relay : MqttEndpoint.local;
          rig.hub.reconnect();
          rig.elapse(const Duration(seconds: 3));
          expect(rig.last.phase, HubEnginePhase.running, reason: 'reconnect hold: no spinner');
          expect(rig.last.connected, isTrue);
          rig.elapse(const Duration(seconds: 2));
          expect(rig.last.phase, HubEnginePhase.running);
          expect(rig.phases.skip(from).toSet(), {HubEnginePhase.running},
              reason: 'neither paused nor a spinner since the drop');
        });
      });

      test('running, drop, Engine cleared, reconnect: '
          '${relay ? 'unreachable at 15 s' : 'paused at 10 s'} ($where)', () {
        run((rig) {
          if (relay) rig.hub.endpoint = MqttEndpoint.relay;
          rig.zigbee2mqtt();
          rig.heartbeat();
          rig.open();
          rig.hub.drop();
          rig.hub.retained.remove(EngineTopics.state);
          rig.elapse(const Duration(seconds: 30));
          rig.hub.reconnect();
          final hold = relay ? 15 : 10;
          rig.elapse(Duration(seconds: hold) - const Duration(milliseconds: 500));
          expect(rig.last.phase, HubEnginePhase.running, reason: 'held');
          rig.elapse(const Duration(seconds: 1));
          expect(rig.last.phase, relay ? HubEnginePhase.unreachable : HubEnginePhase.paused);
        });
      });
    }

    test('relay, then home: never paused', () {
      run((rig) {
        rig.hub.endpoint = MqttEndpoint.relay;
        rig.heartbeat();
        rig.open();
        expect(rig.last.phase, HubEnginePhase.running);
        rig.hub.drop();
        rig.zigbee2mqtt();
        rig.hub.ackDelays[EngineTopics.state] = const Duration(seconds: 1);
        rig.hub.endpoint = MqttEndpoint.local;
        rig.hub.reconnect();
        rig.elapse(const Duration(seconds: 5));
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });

    test('a known slow clock doesn\'t flip on reconnect', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        final slowBy = const Duration(minutes: 20);
        rig.heartbeat(at: rig.now().subtract(slowBy), retain: true);
        rig.hub.send(EngineTopics.state, rig.report(at: rig.now().subtract(slowBy)));
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        rig.hub.drop();
        rig.elapse(const Duration(seconds: 5));
        rig.hub.reconnect(); // the kept copy, stale by the hub's clock
        rig.elapse(const Duration(seconds: 25));
        expect(rig.last.phase, HubEnginePhase.running);
        rig.hub.send(EngineTopics.state, rig.report(at: rig.now().subtract(slowBy)));
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });

    test('a link flapping every 5 s doesn\'t hold for ever', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        rig.hub.retained.remove(EngineTopics.state);
        for (var i = 0; i < 3; i++) {
          rig.hub.drop();
          rig.elapse(const Duration(seconds: 1));
          rig.hub.reconnect();
          rig.elapse(const Duration(seconds: 4));
        }
        // 15 s since the first reconnect: the hold is over.
        expect(rig.last.phase, isNot(HubEnginePhase.running));
      });
    });
  });

  group('late timers', () {
    test('frozen, then a late tick while still connected: held, then judged '
        '35 s later (an Engine that died meanwhile: paused)', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        rig.heartbeat(retain: false);
        rig.elapse(Duration.zero);
        expect(rig.last.phase, HubEnginePhase.running);
        rig.freeze(const Duration(seconds: 80));
        rig.elapse(const Duration(seconds: 15)); // the late tick, 95 s on
        expect(rig.last.phase, HubEnginePhase.running, reason: 'held');
        rig.elapse(const Duration(seconds: 30));
        expect(rig.last.phase, HubEnginePhase.running, reason: 'on-time ticks inside the hold');
        rig.elapse(const Duration(seconds: 6)); // 35 s after the late tick
        expect(rig.last.phase, HubEnginePhase.paused);
        expect(rig.last.pausedWhy, PausedWhy.silent);
      });
    });

    test('a heartbeat inside the late hold ends it: running', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        rig.heartbeat(retain: false);
        rig.elapse(Duration.zero);
        rig.freeze(const Duration(seconds: 80));
        rig.elapse(const Duration(seconds: 15));
        rig.heartbeat(retain: false);
        rig.elapse(const Duration(seconds: 40));
        expect(rig.last.phase, HubEnginePhase.running);
        expect(rig.phases, isNot(contains(HubEnginePhase.paused)));
      });
    });
  });

  group('Gate setup reads the view', () {
    /// The first settled view, and when, within [engineSettleWait].
    (EngineView?, Duration) settle(_Rig rig) {
      EngineView? got;
      var at = Duration.zero;
      final began = rig.async.elapsed;
      for (var t = Duration.zero; t <= engineSettleWait; t += const Duration(milliseconds: 100)) {
        final v = rig.views.isEmpty ? null : rig.last;
        if (v != null && engineSettled(v)) {
          got = v;
          at = rig.async.elapsed - began;
          break;
        }
        rig.elapse(const Duration(milliseconds: 100));
      }
      return (got, at);
    }

    test('no state: paused with the grace over, so the reinstall is offered', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.open();
        final (v, _) = settle(rig);
        expect(v?.phase, HubEnginePhase.paused);
        expect(v?.report, isNull);
      });
    });

    test('a slow list (3 s): still offered within the wait', () {
      run((rig) {
        rig.zigbee2mqtt(listed: false);
        rig.open();
        rig.elapse(const Duration(seconds: 3));
        rig.hub.send(_extensions, _listed, retain: true);
        final (v, _) = settle(rig);
        expect(v?.phase, HubEnginePhase.paused);
      });
    });
  });

  test('the manager isn\'t connected: setup doesn\'t wait (the view says checking)', () {
    run((rig) {
      rig.hub.drop();
      rig.open();
      expect(rig.last.phase, HubEnginePhase.checking);
      expect(rig.hub.isConnected, isFalse);
    });
  });

  test('status: a reconnect after a drop keeps connected in step', () {
    run((rig) {
      rig.zigbee2mqtt();
      rig.heartbeat();
      rig.open();
      rig.hub.drop();
      rig.elapse(Duration.zero);
      expect(rig.last.connected, isFalse);
      rig.hub.statusNow = null;
      rig.hub.reconnect();
      rig.elapse(Duration.zero);
      expect(rig.last.connected, isTrue);
      expect(rig.hub.status, MqttStatus.connected);
    });
  });

  // automation-reliability.md 1.7: the silent update says how it went.
  group('the silent update', () {
    const save = 'zigbee2mqtt/bridge/request/extension/save';
    List<Map<String, String>> events(_Rig rig) => [
      for (final (name, props) in rig.sink.sent)
        if (name == 'engine_setup') props,
    ];

    // The request's last step (releasing the response topic) completes on
    // the real microtask queue, outside fake time: the events are read
    // after it.
    test('updated, from update, even when the view is gone before the answer', () async {
      late _Rig done;
      run((rig) {
        done = rig;
        rig.bundled = "const ENGINE_VERSION = '9.9.9';";
        rig.hub.onPublish = (topic, body) {
          if (topic != save) return;
          Timer(const Duration(seconds: 25), () {
            rig.hub.send('zigbee2mqtt/bridge/response/extension/save', {
              'status': 'ok',
              'transaction': body['transaction'],
            });
          });
        };
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        rig.elapse(const Duration(seconds: 1));
        expect(rig.hub.published.map((p) => p.$1), contains(save));
        rig.watching!.close(); // the tab closed: the provider goes
        rig.elapse(const Duration(seconds: 30));
      });
      await pumpEventQueue();
      expect(events(done), [
        {'step': 'updated', 'from': 'update', 'z2m': '2.14'},
      ]);
    });

    test('no answer: failed, from update, why no_answer', () async {
      late _Rig done;
      run((rig) {
        done = rig;
        rig.bundled = "const ENGINE_VERSION = '9.9.9';";
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        rig.elapse(const Duration(seconds: 31));
      });
      await pumpEventQueue();
      expect(events(done), [
        {'step': 'failed', 'from': 'update', 'z2m': '2.14', 'why': 'no_answer'},
      ]);
    });

    test('an Engine as new as the app: nothing sent, no event', () {
      run((rig) {
        rig.zigbee2mqtt();
        rig.heartbeat();
        rig.open();
        rig.elapse(const Duration(seconds: 31));
        expect(rig.hub.published, isEmpty);
        expect(events(rig), isEmpty);
      });
    });
  });
}
