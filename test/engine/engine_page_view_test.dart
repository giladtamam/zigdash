// The Engine on a page home (docs/design/plus-all-z2m.md §2, §2b): the
// view's phase from the page door, against a fake page that behaves like
// Zigbee2MQTT's frontend.ts.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import '../mqtt/fake_z2m_page.dart';
import 'engine_view_connected_test.dart' show NoHomeRepo;

const _home = 'page-home';

class _Rig {
  _Rig(this.a, this.page, this.mgr, this.c);
  final FakeAsync a;
  final FakeZ2mPage page;
  final MqttManager mgr;
  final ProviderContainer c;
  final views = <EngineView>[];

  List<HubEnginePhase> get phases => [for (final v in views) v.phase];
  HubEnginePhase get phase => views.last.phase;

  /// The phases since [from], without repeats.
  List<HubEnginePhase> since(int from) {
    final out = <HubEnginePhase>[];
    for (final p in phases.skip(from)) {
      if (out.isEmpty || out.last != p) out.add(p);
    }
    return out;
  }

  void watch() {
    c.listen<AsyncValue<EngineView>>(engineViewProvider(_home), (_, next) {
      final v = next.valueOrNull;
      if (v != null && !next.isLoading) views.add(v);
    }, fireImmediately: true);
    a.flushMicrotasks();
    a.elapse(Duration.zero);
  }

  /// Time passes with the Engine's heartbeat every 30 s, as on a hub.
  void live(Duration d) {
    var left = d;
    while (left > Duration.zero) {
      final step = left > const Duration(seconds: 30) ? const Duration(seconds: 30) : left;
      a.elapse(step);
      left -= step;
      page.engine?.heartbeat();
      a.flushMicrotasks();
    }
  }

  Future<(HubAnswer, String?)> install() async {
    final keep = c.listen(engineInstallerProvider(_home), (_, _) {});
    try {
      final installer = await c.read(engineInstallerProvider(_home).future);
      return await installer.install(await c.read(engineSourceProvider.future));
    } finally {
      keep.close();
    }
  }
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  void run(String name, void Function(FakeZ2mPage page) hub, void Function(_Rig r) body,
      {String? source}) {
    test(name, () {
      fakeAsync((a) {
        final start = DateTime(2026, 12, 21, 12);
        DateTime now() => start.add(a.elapsed);
        final page = FakeZ2mPage(now: now);
        hub(page);
        final mgr = page.manager(id: _home);
        unawaited(mgr.connect());
        a.flushMicrotasks();
        final c = ProviderContainer(overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionRepoProvider.overrideWithValue(NoHomeRepo()),
          homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          mqttManagerProvider.overrideWith((ref, _) async => mgr),
          engineSourceProvider.overrideWith((ref) async => source ?? doorEngineSource('4.0.0')),
        ]);
        body(_Rig(a, page, mgr, c));
        c.dispose();
        mgr.disconnect();
        a.elapse(const Duration(seconds: 5));
      });
    });
  }

  group('EngineHealth.judge reads the door after the hub', () {
    const hub = HubInfo(version: '2.14.4', externalJsAllowed: true);
    final now = DateTime(2026, 12, 21, 12);
    HubEnginePhase phase(PageDoorState? door,
            {HubInfo? info = hub, List<String>? ext = const [engineExtensionName], bool updatedHere = false}) =>
        EngineHealth.phase(
          hub: info,
          extensions: ext,
          report: EngineReport(
              version: '4.0.0', runningOn: 'hub', rulesLoaded: 0, rulesUnknown: const [], stoppedSelf: false, at: now),
          lastHeardAt: now,
          now: now,
          door: door,
          updatedHere: updatedHere,
        );

    test('the table', () {
      expect(phase(PageDoorState.waiting), HubEnginePhase.checking);
      expect(phase(PageDoorState.open), HubEnginePhase.running);
      expect(phase(PageDoorState.noDoor, ext: const []), HubEnginePhase.notInstalled);
      expect(phase(PageDoorState.noDoor), HubEnginePhase.needsUpdate);
      expect(phase(PageDoorState.noDoor, updatedHere: true), HubEnginePhase.needsBroker);
    });

    test('what the hub says alone comes first, door or not', () {
      for (final door in PageDoorState.values) {
        expect(phase(door, info: null), HubEnginePhase.checking);
        expect(phase(door, info: const HubInfo(version: '2.3.0', externalJsAllowed: true)), HubEnginePhase.tooOld);
        expect(phase(door, info: const HubInfo(version: '2.14.4', externalJsAllowed: false)),
            HubEnginePhase.needsConsent);
        expect(phase(door, ext: const []), HubEnginePhase.notInstalled);
      }
    });

    test('a home on its broker (no door) is judged as before', () {
      expect(phase(null), HubEnginePhase.running);
      expect(phase(null, updatedHere: true), HubEnginePhase.running);
    });
  });

  run('an Engine with the door: running, from its snapshot', (p) => p.install(doorEngineSource('4.0.0')), (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.running);
    expect(r.views.last.report!.version, '4.0.0');
    expect(r.phases, isNot(contains(HubEnginePhase.needsBroker)));
  });

  run('no Engine: not installed on the first frames, no 5 s wait for a hello', (p) {}, (r) {
    r.watch();
    expect(r.mgr.doorState, PageDoorState.waiting);
    expect(r.phase, HubEnginePhase.notInstalled);
  });

  run('Zigbee2MQTT too old: said at once', (p) => p..version = '2.3.0'..install(oldEngineSource('3.0.0')), (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.tooOld);
  });

  run('an old Engine: checking while the hello is out, then Update; updated: open and running',
      (p) => p.install(oldEngineSource('3.19.0')), (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.checking);
    r.a.elapse(const Duration(seconds: 6));
    expect(r.phase, HubEnginePhase.needsUpdate);
    // It sat there well past the report's 10 s grace.
    r.a.elapse(const Duration(seconds: 40));
    expect(r.phase, HubEnginePhase.needsUpdate);
    final from = r.views.length;
    HubAnswer? answer;
    r.install().then((v) => answer = v.$1);
    r.a.flushMicrotasks();
    r.a.elapse(const Duration(milliseconds: 200));
    expect(answer, HubAnswer.ok);
    expect(r.mgr.doorState, PageDoorState.open);
    expect(r.phase, HubEnginePhase.running);
    r.live(const Duration(seconds: 25));
    // No "paused, no report" flash on the way, and never "needs your
    // broker".
    expect(
      r.since(from).toSet().difference({HubEnginePhase.needsUpdate, HubEnginePhase.checking, HubEnginePhase.running}),
      isEmpty,
    );
    expect(r.since(from).last, HubEnginePhase.running);
    expect(r.phase, HubEnginePhase.running);
    expect(r.c.read(engineUpdatedHereProvider), {_home});
  });

  run('an update that still gives no door: needs your MQTT broker', (p) => p.install(oldEngineSource('3.19.0')),
      (r) {
    r.watch();
    r.a.elapse(const Duration(seconds: 6));
    expect(r.phase, HubEnginePhase.needsUpdate);
    HubAnswer? answer;
    r.install().then((v) => answer = v.$1);
    r.a.flushMicrotasks();
    expect(answer, HubAnswer.ok);
    // The new hello is out.
    expect(r.phase, HubEnginePhase.checking);
    r.a.elapse(const Duration(seconds: 6));
    expect(r.phase, HubEnginePhase.needsBroker);
  }, source: oldEngineSource('3.20.0'));

  run('install with no Engine present: no wait for an ack, and the same socket opens the door', (p) {}, (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.notInstalled);
    final generation = r.mgr.connectionGeneration;
    HubAnswer? answer;
    r.install().then((v) => answer = v.$1);
    r.a.flushMicrotasks();
    r.a.elapse(const Duration(milliseconds: 100));
    // Answered at once: the request never waited for an Engine.
    expect(answer, HubAnswer.ok);
    expect(r.mgr.connectionGeneration, generation);
    expect(r.mgr.doorState, PageDoorState.open);
    expect(r.phase, HubEnginePhase.running);
  });

  run('a failed install marks nothing as updated here', (p) => p..install(oldEngineSource('3.19.0'))..answersSave = false,
      (r) {
    r.watch();
    r.a.elapse(const Duration(seconds: 6));
    HubAnswer? answer;
    r.install().then((v) => answer = v.$1);
    r.a.elapse(const Duration(seconds: 31));
    expect(answer, HubAnswer.noAnswer);
    expect(r.c.read(engineUpdatedHereProvider), isEmpty);
    expect(r.phase, HubEnginePhase.needsUpdate);
  });

  run('running survives a socket drop: never Update, never the broker screen',
      (p) => p.install(doorEngineSource('4.0.0')), (r) {
    r.watch();
    r.live(const Duration(seconds: 20));
    expect(r.phase, HubEnginePhase.running);
    final from = r.views.length;
    r.page.dropClients();
    r.a.flushMicrotasks();
    // The dead client's door said "no door"; the view holds what it showed.
    expect(r.mgr.doorState, PageDoorState.noDoor);
    expect(r.phase, HubEnginePhase.running);
    r.a.elapse(const Duration(seconds: 3));
    expect(r.mgr.status, MqttStatus.connected);
    r.live(const Duration(seconds: 20));
    expect(r.since(from), [HubEnginePhase.running]);
  });

  run('a page that stays away: still what it showed, however long', (p) => p.install(doorEngineSource('4.0.0')),
      (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.running);
    final from = r.views.length;
    r.page
      ..up = false
      ..dropClients();
    r.a.elapse(const Duration(seconds: 60));
    expect(r.since(from), [HubEnginePhase.running]);
    expect(r.views.last.connected, isFalse);
  });

  run('a silent update of an outdated Engine shows no spinner', (p) => p.install(doorEngineSource('3.20.0')), (r) {
    r.watch();
    r.a.elapse(const Duration(seconds: 1));
    // The view saved the bundled Engine by itself; the client said hello
    // again on the same socket.
    expect(r.page.engine!.version, '4.0.0');
    expect(r.mgr.doorState, PageDoorState.open);
    r.live(const Duration(seconds: 20));
    expect(r.phases.skipWhile((p) => p != HubEnginePhase.running).toSet(), {HubEnginePhase.running});
    expect(r.views.last.report!.version, '4.0.0');
  });

  run('an Engine that stopped itself still answers the door: stopped, with its Start',
      (p) => p.install(doorEngineSource('4.0.0')), (r) {
    r.page.engine!
      ..stoppedSelf = true
      ..heartbeat();
    r.a.flushMicrotasks();
    r.watch();
    expect(r.phase, HubEnginePhase.stoppedSelf);
    // "Start again" goes through the door, and is heard.
    r.c.listen(engineInstallerProvider(_home), (_, _) {});
    r.c.read(engineInstallerProvider(_home).future).then((i) => i.startAgain());
    r.a.flushMicrotasks();
    r.a.elapse(const Duration(milliseconds: 100));
    expect(r.page.engine!.stoppedSelf, isFalse);
    expect(r.phase, HubEnginePhase.running);
  });

  run('a door that was open and goes silent is paused, as on a broker', (p) => p.install(doorEngineSource('4.0.0')),
      (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.running);
    r.a.elapse(const Duration(seconds: 120));
    expect(r.phase, HubEnginePhase.paused);
    expect(r.views.last.pausedWhy, PausedWhy.silent);
  });

  run('the Engine removed on this connection: not installed', (p) => p.install(doorEngineSource('4.0.0')), (r) {
    r.watch();
    expect(r.phase, HubEnginePhase.running);
    r.c.listen(engineInstallerProvider(_home), (_, _) {});
    r.c.read(engineInstallerProvider(_home).future).then((i) => i.remove());
    r.a.flushMicrotasks();
    r.a.elapse(const Duration(milliseconds: 100));
    expect(r.mgr.doorState, PageDoorState.noDoor);
    expect(r.phase, HubEnginePhase.notInstalled);
  });

  // engine_providers: the two readers of a state message's `retained`.
  run("a hub whose clock is slow: a live report isn't stale, and the snapshot after a reconnect waits for the next one",
      (p) => p..hubClockOff = const Duration(minutes: -20)..install(doorEngineSource('4.0.0')), (r) {
    r.watch();
    // The snapshot is a kept copy: by the hub's clock it looks stale.
    expect(r.phase, HubEnginePhase.paused);
    expect(r.views.last.pausedWhy, PausedWhy.stale);
    // A live frame is never marked kept: a slow clock, not a stopped Engine.
    r.page.engine!.heartbeat();
    r.a.flushMicrotasks();
    expect(r.phase, HubEnginePhase.running);
    expect(r.views.last.clockOff, isTrue);
    final from = r.views.length;
    r.page.dropClients();
    r.a.elapse(const Duration(seconds: 3));
    expect(r.mgr.doorState, PageDoorState.open);
    r.live(const Duration(seconds: 40));
    // The snapshot's kept copy was not read as paused this time.
    expect(r.since(from), [HubEnginePhase.running]);
  });

  group('MqttHubLink.ready and EngineInstaller on a page', () {
    run('a base topic is ready at once; a refused Engine topic says no at once', (p) {}, (r) {
      final link = MqttHubLink(r.mgr);
      bool? base, refused;
      link.listen('zigbee2mqtt/bridge/response/options').listen((_) {});
      link.listen('zigdash/people/state').listen((_) {});
      r.a.flushMicrotasks();
      link.ready('zigbee2mqtt/bridge/response/options').then((v) => base = v);
      link.ready('zigdash/people/state').then((v) => refused = v);
      r.a.flushMicrotasks();
      expect(base, isTrue);
      expect(refused, isFalse);
    });

    run('a request is sent without sitting out the 3 s (EngineInstaller._readyFor)', (p) {}, (r) {
      final installer = EngineInstaller(MqttHubLink(r.mgr), base: 'zigbee2mqtt');
      (HubAnswer, String?)? answer;
      installer.request('health_check', const {}).then((v) => answer = v);
      r.a.flushMicrotasks();
      r.a.elapse(const Duration(milliseconds: 50));
      expect(answer?.$1, HubAnswer.ok);
    });

    run('allowing add-ons: a restart that closes the socket without "offline" completes',
        (p) => p..externalJs = false..restartTakes = const Duration(seconds: 20)..install(''), (r) {
      r.watch();
      expect(r.phase, HubEnginePhase.needsConsent);
      final installer = EngineInstaller(MqttHubLink(r.mgr), base: 'zigbee2mqtt');
      HubAnswer? answer;
      installer.allowExtensionsAndRestart().then((v) => answer = v);
      r.a.flushMicrotasks();
      r.a.elapse(const Duration(seconds: 5));
      expect(r.page.up, isFalse);
      expect(answer, isNull);
      r.a.elapse(const Duration(seconds: 60));
      expect(r.mgr.status, MqttStatus.connected);
      expect(answer, HubAnswer.ok);
      expect(r.page.externalJs, isTrue);
    });

    run('on the same socket nothing ends the wait early', (p) => p..externalJs = false..install(''), (r) {
      final installer = EngineInstaller(MqttHubLink(r.mgr), base: 'zigbee2mqtt');
      HubAnswer? answer;
      // A hub that takes the options but never restarts.
      final restart = r.page.restart;
      r.page.restartTakes = const Duration(days: 1);
      installer.allowExtensionsAndRestart(backWithin: const Duration(seconds: 30)).then((v) => answer = v);
      r.a.flushMicrotasks();
      r.a.elapse(const Duration(seconds: 10));
      expect(answer, isNull);
      r.a.elapse(const Duration(seconds: 25));
      expect(answer, HubAnswer.noAnswer);
      expect(restart, isNotNull);
    });
  });
}
