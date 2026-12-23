import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';

EngineReport _report({
  String? runner,
  Map<String, String> flows = const {},
  bool stoppedSelf = false,
}) => EngineReport(
  version: '3.21.0',
  runningOn: 'hub',
  rulesLoaded: 0,
  rulesUnknown: const [],
  stoppedSelf: stoppedSelf,
  at: DateTime(2026, 12, 22),
  alerts: runner == null ? 1 : 2,
  alertsRunner: runner,
  flows: flows,
);

EngineView _view(
  HubEnginePhase phase, {
  EngineReport? report,
  bool away = false,
}) => EngineView(phase: phase, report: report, away: away, connected: true);

bool? _judge(EngineView? v, bool? online, {bool over = false}) =>
    judgeAlertsPaused(v, online, offlineGraceOver: over);

void main() {
  group('judgeAlertsPaused', () {
    test(
      'an Engine restarting: offline heartbeat, report "starting" → not paused',
      () {
        final v = _view(
          HubEnginePhase.running,
          report: _report(runner: 'starting'),
        );
        expect(_judge(v, false), isFalse);
        expect(
          _judge(v, false, over: true),
          isFalse,
          reason: 'the heartbeat is ignored',
        );
      },
    );

    test('Engine running alerts, stale retained offline → not paused', () {
      expect(
        _judge(
          _view(HubEnginePhase.running, report: _report(runner: 'engine')),
          false,
        ),
        isFalse,
      );
    });

    test('the Engine itself is paused (its 90 s grace ran) → paused', () {
      expect(
        _judge(
          _view(HubEnginePhase.paused, report: _report(runner: 'engine')),
          true,
        ),
        isTrue,
      );
    });

    test('stopped by itself still runs alerts → not paused', () {
      final v = _view(
        HubEnginePhase.stoppedSelf,
        report: _report(runner: 'engine', stoppedSelf: true),
      );
      expect(_judge(v, false, over: true), isFalse);
    });

    test('a Node-RED alerts flow: its heartbeat, null-safe', () {
      final v = _view(
        HubEnginePhase.running,
        report: _report(runner: 'node_red'),
      );
      expect(_judge(v, false), isTrue);
      expect(_judge(v, true), isFalse);
      expect(_judge(v, null), isNull);
    });

    test(
      'not installed but a stale report says "engine": the heartbeat after its grace',
      () {
        final v = _view(
          HubEnginePhase.notInstalled,
          report: _report(runner: 'engine'),
        );
        expect(_judge(v, false), isNull);
        expect(_judge(v, false, over: true), isTrue);
      },
    );

    test(
      'an older Engine (no alerts_runner): active flow follows the Engine, passive the heartbeat',
      () {
        final active = _view(
          HubEnginePhase.running,
          report: _report(flows: {'alerts': 'active'}),
        );
        expect(_judge(active, false, over: true), isFalse);
        expect(
          _judge(
            _view(
              HubEnginePhase.paused,
              report: _report(flows: {'alerts': 'active'}),
            ),
            true,
          ),
          isTrue,
        );
        final passive = _view(
          HubEnginePhase.running,
          report: _report(flows: {'alerts': 'passive'}),
        );
        expect(_judge(passive, false), isNull);
        expect(_judge(passive, false, over: true), isTrue);
      },
    );

    test(
      'report cleared while Zigbee2MQTT restarts: the heartbeat after its grace',
      () {
        final v = _view(HubEnginePhase.paused);
        expect(_judge(v, false), isNull);
        expect(_judge(v, false, over: true), isTrue);
      },
    );

    test('away, demo and no broker: nothing to say', () {
      expect(
        _judge(
          _view(
            HubEnginePhase.paused,
            report: _report(runner: 'engine'),
            away: true,
          ),
          false,
          over: true,
        ),
        isNull,
      );
      expect(_judge(_view(HubEnginePhase.demo), false, over: true), isNull);
      expect(
        _judge(_view(HubEnginePhase.needsBroker), false, over: true),
        isNull,
      );
    });

    test('no Engine view yet: online is not paused, unknown stays unknown', () {
      expect(_judge(null, true), isFalse);
      expect(_judge(null, null), isNull);
      expect(_judge(null, false), isNull);
    });
  });

  group('alertsPausedProvider', () {
    // A Home with no Engine report: only the heartbeat and its grace decide.
    late StreamController<bool> heartbeat;
    late StreamController<EngineView> views;

    ProviderContainer container() {
      heartbeat = StreamController<bool>.broadcast();
      views = StreamController<EngineView>.broadcast();
      addTearDown(heartbeat.close);
      addTearDown(views.close);
      return ProviderContainer(
        overrides: [
          alertsBridgeOnlineProvider.overrideWith((ref, _) => heartbeat.stream),
          engineViewProvider.overrideWith((ref, _) => views.stream),
        ],
      );
    }

    test(
      'offline for 90 s is paused; the Engine view every 15 s does not restart the grace',
      () {
        fakeAsync((async) {
          final c = container();
          final seen = <bool?>[];
          c.listen(
            alertsPausedProvider('h'),
            (_, next) => seen.add(next),
            fireImmediately: true,
          );
          heartbeat.add(false);
          async.flushMicrotasks();
          for (var t = 0; t < 5; t++) {
            views.add(_view(HubEnginePhase.notInstalled));
            async.elapse(const Duration(seconds: 15));
          }
          views.add(_view(HubEnginePhase.notInstalled));
          async.elapse(const Duration(seconds: 14));
          expect(
            c.read(alertsPausedProvider('h')),
            isNull,
            reason: '89 s: not over yet',
          );
          async.elapse(const Duration(seconds: 2));
          expect(c.read(alertsPausedProvider('h')), isTrue);
          heartbeat.add(true);
          async.flushMicrotasks();
          expect(c.read(alertsPausedProvider('h')), isFalse);
          expect(seen, [null, true, false]);
          c.dispose();
        });
      },
    );

    test(
      'back online within 90 s is never paused, and the grace starts over',
      () {
        fakeAsync((async) {
          final c = container();
          c.listen(
            alertsPausedProvider('h'),
            (_, __) {},
            fireImmediately: true,
          );
          heartbeat.add(false);
          async.elapse(const Duration(seconds: 60));
          heartbeat.add(true);
          async.elapse(const Duration(seconds: 60));
          expect(c.read(alertsPausedProvider('h')), isFalse);
          heartbeat.add(false);
          async.elapse(const Duration(seconds: 89));
          expect(c.read(alertsPausedProvider('h')), isNull);
          async.elapse(const Duration(seconds: 2));
          expect(c.read(alertsPausedProvider('h')), isTrue);
          c.dispose();
        });
      },
    );

    test(
      'an offline heard before the provider existed still starts the grace',
      () {
        fakeAsync((async) {
          final c = container();
          c.listen(alertsBridgeOnlineProvider('h'), (_, __) {});
          heartbeat.add(false);
          async.flushMicrotasks();
          expect(c.read(alertsBridgeOnlineProvider('h')).valueOrNull, isFalse);
          c.listen(
            alertsPausedProvider('h'),
            (_, __) {},
            fireImmediately: true,
          );
          expect(c.read(alertsPausedProvider('h')), isNull, reason: 'grace');
          async.elapse(const Duration(seconds: 91));
          expect(c.read(alertsPausedProvider('h')), isTrue);
          c.dispose();
        });
      },
    );

    test('an Engine view already paused is paused at once', () {
      fakeAsync((async) {
        final c = container();
        c.listen(engineViewProvider('h'), (_, __) {});
        views.add(
          _view(HubEnginePhase.paused, report: _report(runner: 'engine')),
        );
        async.flushMicrotasks();
        c.listen(alertsPausedProvider('h'), (_, __) {}, fireImmediately: true);
        expect(c.read(alertsPausedProvider('h')), isTrue);
        c.dispose();
      });
    });

    test('disposed with the grace running: no timer left, no write after', () {
      fakeAsync((async) {
        final c = container();
        c.listen(alertsPausedProvider('h'), (_, __) {}, fireImmediately: true);
        heartbeat.add(false);
        async.flushMicrotasks();
        expect(async.pendingTimers, isNotEmpty);
        c.dispose();
        expect(async.pendingTimers, isEmpty);
        async.elapse(const Duration(seconds: 120));
      });
    });
  });
}
