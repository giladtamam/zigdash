import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/engine/engine_status.dart';

/// A broker stand-in: records publishes and lets the test answer them.
class FakeLink implements HubLink {
  final published = <(String, String, bool)>[];
  final _streams = <String, StreamController<String>>{};
  void Function(String topic, String payload)? onPublish;

  @override
  Stream<String> listen(String topic) =>
      (_streams[topic] ??= StreamController<String>.broadcast()).stream;

  void emit(String topic, String payload) => _streams[topic]?.add(payload);

  @override
  void publish(String topic, String payload, {bool retain = false}) {
    published.add((topic, payload, retain));
    onPublish?.call(topic, payload);
  }

  @override
  bool connected = true;

  /// Topics whose subscription the broker refuses.
  final refused = <String>{};

  /// Topics [ready] was asked about, in order.
  final readied = <String>[];

  /// Runs while a subscription is acknowledged (a test's moment to drop).
  void Function(String topic)? onReady;

  @override
  Future<bool> ready(String topic) async {
    readied.add(topic);
    onReady?.call(topic);
    return !refused.contains(topic);
  }
}

String tx(String payload) => '${(jsonDecode(payload) as Map)['transaction']}';

void main() {
  final now = DateTime.utc(2026, 10, 22, 16);
  const hub28 = HubInfo(version: '2.8.0', externalJsAllowed: true);
  EngineReport report({bool stopped = false, DateTime? at}) => EngineReport(
      version: '3.0.0', runningOn: 'hub', rulesLoaded: 2, rulesUnknown: const [],
      stoppedSelf: stopped, at: at ?? now);

  group('HubInfo', () {
    test('reads version and the external JavaScript flag', () {
      final fresh = HubInfo.decode(jsonEncode({
        'version': '2.14.1',
        'config': {'advanced': {'enable_external_js': false}},
      }))!;
      expect(fresh.version, '2.14.1');
      expect(fresh.externalJsAllowed, isFalse);
      final old = HubInfo.decode(jsonEncode({'version': '2.8.0', 'config': {'advanced': {}}}))!;
      expect(old.externalJsAllowed, isTrue);
    });

    test('version floor 2.4', () {
      expect(const HubInfo(version: '2.3.9', externalJsAllowed: true).versionSupported, isFalse);
      expect(const HubInfo(version: '1.42.0', externalJsAllowed: true).versionSupported, isFalse);
      expect(const HubInfo(version: '2.4.0', externalJsAllowed: true).versionSupported, isTrue);
      expect(const HubInfo(version: '2.14.1-dev', externalJsAllowed: true).versionSupported, isTrue);
      expect(const HubInfo(version: '', externalJsAllowed: true).versionSupported, isTrue);
    });
  });

  group('EngineHealth.phase', () {
    HubEnginePhase phase({HubInfo? hub = hub28, List<String>? ext = const [], EngineReport? r, DateTime? heard}) =>
        EngineHealth.phase(hub: hub, extensions: ext, report: r, lastHeardAt: heard, now: now);

    test('checking until bridge info and extensions are known', () {
      expect(phase(hub: null), HubEnginePhase.checking);
      expect(phase(ext: null), HubEnginePhase.checking);
    });
    // 3.8.8: external JS off means no `bridge/extensions` ever (Zigbee2MQTT
    // doesn't load the extension that publishes it).
    test('external JS off: consent without waiting for extensions', () {
      const off = HubInfo(version: '2.14.3', externalJsAllowed: false);
      expect(phase(hub: off, ext: null), HubEnginePhase.needsConsent);
      expect(phase(hub: off), HubEnginePhase.needsConsent);
      expect(phase(hub: const HubInfo(version: '2.2.0', externalJsAllowed: false), ext: null), HubEnginePhase.tooOld);
      expect(phase(hub: off, ext: const ['zigdash-engine.js'], r: report(), heard: now), HubEnginePhase.needsConsent,
          reason: 'a retained extensions list never runs the Engine with external JS off');
    });
    test('too old below 2.4', () {
      expect(phase(hub: const HubInfo(version: '2.2.0', externalJsAllowed: true)), HubEnginePhase.tooOld);
    });
    test('not installed vs needs consent', () {
      expect(phase(), HubEnginePhase.notInstalled);
      expect(phase(hub: const HubInfo(version: '2.14.1', externalJsAllowed: false)), HubEnginePhase.needsConsent);
    });
    test('running, paused by silence, paused by a stale retained report', () {
      const ext = [engineExtensionName];
      expect(phase(ext: ext, r: report(), heard: now), HubEnginePhase.running);
      expect(phase(ext: ext, r: report(), heard: now.subtract(const Duration(seconds: 91))), HubEnginePhase.paused);
      expect(phase(ext: ext, r: report(at: now.subtract(const Duration(hours: 1))), heard: now), HubEnginePhase.paused);
      expect(phase(ext: ext), HubEnginePhase.paused, reason: 'installed, never reported');
    });
    test('stopped itself', () {
      expect(phase(ext: const [engineExtensionName], r: report(stopped: true), heard: now), HubEnginePhase.stoppedSelf);
      // It keeps reporting while stopped; an old report is a quiet hub.
      for (final (at, heard) in [
        (now.subtract(const Duration(hours: 1)), now),
        (now, now.subtract(const Duration(seconds: 91))),
      ]) {
        expect(phase(ext: const [engineExtensionName], r: report(stopped: true, at: at), heard: heard),
            HubEnginePhase.paused);
      }
    });
    // 3.1.7: through the relay the bridge topics never come; the Engine's
    // forwarded report decides alone.
    test('away: the forwarded report decides, never the bridge', () {
      HubEnginePhase away({EngineReport? r, DateTime? heard, bool gaveUp = false}) => EngineHealth.phase(
          hub: null, extensions: null, report: r, lastHeardAt: heard, now: now, viaRelay: true, gaveUp: gaveUp);
      expect(away(r: report(), heard: now), HubEnginePhase.running);
      expect(away(r: report(stopped: true), heard: now), HubEnginePhase.stoppedSelf);
      expect(away(r: report(), heard: now.subtract(const Duration(seconds: 91))), HubEnginePhase.paused);
      expect(away(), HubEnginePhase.checking, reason: 'still waiting');
      expect(away(gaveUp: true), HubEnginePhase.unreachable, reason: 'never a spinner forever');
    });
  });

  test('report decoding, outdated and clock checks', () {
    final r = EngineReport.decode(
        '{"engine":"3.0.0","running_on":"hub","rules_loaded":1,"rules_unknown":["f"],"stopped_self":false,"at":"2026-10-22T15:39:51.388Z"}')!;
    expect(r.rulesUnknown, ['f']);
    expect(EngineReport.decode(''), isNull);
    expect(EngineHealth.outdated(r, '3.0.1'), isTrue);
    expect(EngineHealth.outdated(r, '3.0.0'), isFalse);
    expect(EngineHealth.clockOff(r, DateTime.utc(2026, 10, 22, 15, 41)), isFalse);
    expect(EngineHealth.clockOff(r, DateTime.utc(2026, 10, 22, 15, 50)), isTrue);
  });

  test("the relay's refusal of the hub's login is read from remote.error", () {
    final refused = EngineReport.decode('{"engine":"3.7.1","remote":{"connected":false,"error":"refused"}}')!;
    expect(refused.remoteConnected, isFalse);
    expect(refused.remoteError, 'refused');
    expect(refused.remoteRefused, isTrue);
    final other = EngineReport.decode('{"engine":"3.7.1","remote":{"connected":false,"error":"timeout"}}')!;
    expect(other.remoteRefused, isFalse);
    expect(other.remoteError, 'timeout');
    final online = EngineReport.decode('{"engine":"3.7.0","remote":{"connected":true}}')!;
    expect([online.remoteConnected, online.remoteError], [true, null]);
    expect(EngineReport.decode('{"engine":"3.7.0"}')!.remoteError, isNull);
  });

  test('the bundled engine source carries its version', () {
    final source = File('hub/zigdash-engine.js').readAsStringSync();
    expect(bundledEngineVersion(source), '3.22.2');
  });

  test('a home on the Engine before the page door (3.17.0) is offered this one, once', () {
    final bundled = bundledEngineVersion(File('hub/zigdash-engine.js').readAsStringSync());
    EngineReport on(String v) => EngineReport.decode('{"engine":"$v"}')!;
    expect(EngineHealth.outdated(on('3.17.0'), bundled), isTrue);
    expect(EngineHealth.outdated(on('3.20.0'), bundled), isTrue);
    expect(EngineHealth.outdated(on('3.21.0'), bundled), isTrue);
    expect(EngineHealth.outdated(on('3.22.0'), bundled), isTrue);
    expect(EngineHealth.outdated(on('3.22.2'), bundled), isFalse);
    // The hand-installed Chat build is above every release: never replaced.
    expect(EngineHealth.outdated(on('9.0.0-chat'), bundled), isFalse);
  });

  group('EngineInstaller', () {
    test('install saves the extension and reads the answer', () async {
      final link = FakeLink();
      link.onPublish = (topic, payload) {
        if (topic == 'zigbee2mqtt/bridge/request/extension/save') {
          final j = jsonDecode(payload) as Map;
          expect(j['name'], engineExtensionName);
          expect(j['code'], 'code');
          scheduleMicrotask(() => link.emit('zigbee2mqtt/bridge/response/extension/save',
              jsonEncode({'status': 'ok', 'data': {}, 'transaction': j['transaction']})));
        }
      };
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').install('code');
      expect(answer.$1, HubAnswer.ok);
    });

    test('a hub that blocks extensions never answers', () async {
      final link = FakeLink();
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt',
              saveWithin: const Duration(milliseconds: 50))
          .install('code');
      expect(answer.$1, HubAnswer.noAnswer);
    });

    test('an error answer is passed on; another request\'s answer is ignored', () async {
      final link = FakeLink();
      link.onPublish = (topic, payload) => scheduleMicrotask(() {
            link.emit('zigbee2mqtt/bridge/response/extension/save',
                jsonEncode({'status': 'ok', 'transaction': 'someone-else'}));
            link.emit('zigbee2mqtt/bridge/response/extension/save',
                jsonEncode({'status': 'error', 'error': 'SyntaxError', 'transaction': tx(payload)}));
          });
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').install('code');
      expect(answer, (HubAnswer.refused, 'SyntaxError'));
    });

    test('consent: allow extensions, restart, wait until Zigbee2MQTT is back', () async {
      final link = FakeLink();
      link.onPublish = (topic, payload) {
        if (topic.endsWith('/bridge/request/options')) {
          expect((jsonDecode(payload) as Map)['options'], {'advanced': {'enable_external_js': true}});
          scheduleMicrotask(() => link.emit('zigbee2mqtt/bridge/response/options',
              jsonEncode({'status': 'ok', 'transaction': tx(payload)})));
        }
        if (topic.endsWith('/bridge/request/restart')) {
          scheduleMicrotask(() {
            link.emit('zigbee2mqtt/bridge/state', '{"state":"offline"}');
            link.emit('zigbee2mqtt/bridge/state', '{"state":"online"}');
          });
        }
      };
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').allowExtensionsAndRestart();
      expect(answer, HubAnswer.ok);
      expect(link.published.map((p) => p.$1),
          ['zigbee2mqtt/bridge/request/options', 'zigbee2mqtt/bridge/request/restart']);
    });

    // automation-reliability.md 1.4.
    test('not connected: no answer, nothing published', () async {
      final link = FakeLink()..connected = false;
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').install('code');
      expect(answer.$1, HubAnswer.noAnswer);
      expect(link.published, isEmpty);
      expect(await EngineInstaller(link, base: 'zigbee2mqtt').allowExtensionsAndRestart(), HubAnswer.noAnswer);
      expect(link.published, isEmpty);
    });

    test('a refused subscription: no answer, nothing published', () async {
      final link = FakeLink()..refused.add('zigbee2mqtt/bridge/response/extension/save');
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').install('code');
      expect(answer.$1, HubAnswer.noAnswer);
      expect(link.published, isEmpty);
    });

    test('a drop while the subscription is acknowledged: no answer, nothing published', () async {
      final link = FakeLink();
      link.onReady = (_) => link.connected = false;
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt').install('code');
      expect(answer.$1, HubAnswer.noAnswer);
      expect(link.published, isEmpty);
    });

    test('an answer without a transaction is not ours', () async {
      final link = FakeLink();
      link.onPublish = (topic, payload) => scheduleMicrotask(() {
            link.emit('zigbee2mqtt/bridge/response/extension/save', jsonEncode({'status': 'ok'}));
          });
      final answer = await EngineInstaller(link, base: 'zigbee2mqtt',
              saveWithin: const Duration(milliseconds: 50))
          .install('code');
      expect(answer.$1, HubAnswer.noAnswer);
    });

    test('the save gets 30 s, other requests 10 s', () {
      final installer = EngineInstaller(FakeLink(), base: 'zigbee2mqtt');
      expect(installer.saveWithin, const Duration(seconds: 30));
      expect(installer.answerWithin, const Duration(seconds: 10));
    });

    test('the restart waits until bridge/state is subscribed', () async {
      final link = FakeLink();
      link.onPublish = (topic, payload) {
        if (topic.endsWith('/bridge/request/options')) {
          scheduleMicrotask(() => link.emit('zigbee2mqtt/bridge/response/options',
              jsonEncode({'status': 'ok', 'transaction': tx(payload)})));
        }
        if (topic.endsWith('/bridge/request/restart')) {
          expect(link.readied.last, 'zigbee2mqtt/bridge/state');
          scheduleMicrotask(() {
            link.emit('zigbee2mqtt/bridge/state', '{"state":"offline"}');
            link.emit('zigbee2mqtt/bridge/state', '{"state":"online"}');
          });
        }
      };
      expect(await EngineInstaller(link, base: 'zigbee2mqtt').allowExtensionsAndRestart(), HubAnswer.ok);
      expect(link.readied, ['zigbee2mqtt/bridge/response/options', 'zigbee2mqtt/bridge/state']);
    });

    test('bridge/state refused: no restart', () async {
      final link = FakeLink()..refused.add('zigbee2mqtt/bridge/state');
      link.onPublish = (topic, payload) {
        if (topic.endsWith('/bridge/request/options')) {
          scheduleMicrotask(() => link.emit('zigbee2mqtt/bridge/response/options',
              jsonEncode({'status': 'ok', 'transaction': tx(payload)})));
        }
      };
      expect(await EngineInstaller(link, base: 'zigbee2mqtt').allowExtensionsAndRestart(), HubAnswer.noAnswer);
      expect(link.published.map((p) => p.$1), ['zigbee2mqtt/bridge/request/options']);
    });

    group('setBrokerLogin', () {
      const base = 'home/z2m';
      String info(Object? user) => jsonEncode({
            'version': '2.6.0',
            'config': {
              'mqtt': {'server': 'mqtt://localhost:1883', 'user': ?user},
            },
          });

      /// Zigbee2MQTT on [link]: takes the options ([optionsAnswer]), sends
      /// the retained online and info a subscribe replays when asked
      /// ([replay]), and on restart runs [onRestart].
      FakeLink hub({
        String optionsAnswer = 'ok',
        bool replay = false,
        void Function(FakeLink link)? onRestart,
      }) {
        final link = FakeLink();
        link.onPublish = (topic, payload) {
          if (topic == '$base/bridge/request/options') {
            scheduleMicrotask(() {
              if (replay) {
                link.emit('$base/bridge/state', '{"state":"online"}');
                link.emit('$base/bridge/info', info('zigdash'));
              }
              link.emit('$base/bridge/response/options',
                  jsonEncode({'status': optionsAnswer, 'transaction': tx(payload)}));
            });
          }
          if (topic == '$base/bridge/request/restart') scheduleMicrotask(() => onRestart?.call(link));
        };
        return link;
      }

      void comesBack(FakeLink link, {Object? user = 'zigdash', bool withInfo = true}) {
        link.emit('$base/bridge/state', '{"state":"offline"}');
        link.emit('$base/bridge/state', '{"state":"online"}');
        if (withInfo) link.emit('$base/bridge/info', info(user));
      }

      const short = Duration(milliseconds: 50);

      test('the exact options with a transaction, under the base topic, then the restart', () async {
        final link = hub(onRestart: comesBack);
        final r = await EngineInstaller(link, base: base).setBrokerLogin('zigdash', r'p{value}"\');
        expect(r, BrokerLoginSave.ok);
        expect(link.published.map((p) => p.$1), ['$base/bridge/request/options', '$base/bridge/request/restart']);
        final sent = jsonDecode(link.published.first.$2) as Map;
        expect(sent, {
          'options': {
            'mqtt': {'user': 'zigdash', 'password': r'p{value}"\'},
          },
          'transaction': isA<String>(),
        });
        expect(link.published.every((p) => !p.$3), isTrue, reason: 'never retained');
      });

      test('no restart before the options are ok', () async {
        final link = hub(optionsAnswer: 'error', onRestart: comesBack);
        expect(await EngineInstaller(link, base: base).setBrokerLogin('zigdash', 'pw'), BrokerLoginSave.refused);
        expect(link.published.map((p) => p.$1), ['$base/bridge/request/options']);
        final silent = FakeLink();
        expect(await EngineInstaller(silent, base: base, answerWithin: short).setBrokerLogin('zigdash', 'pw'),
            BrokerLoginSave.refused);
        expect(silent.published, hasLength(1));
      });

      test('the online and info a subscribe replays before the restart are ignored', () async {
        final link = hub(replay: true);
        final r = await EngineInstaller(link, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short);
        expect(r, BrokerLoginSave.restartTimedOut);
      });

      test('offline, then online, then new info is required', () async {
        final noInfo = hub(onRestart: (l) => comesBack(l, withInfo: false));
        expect(await EngineInstaller(noInfo, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short),
            BrokerLoginSave.restartTimedOut);
        final notBack = hub(onRestart: (l) => l.emit('$base/bridge/state', '{"state":"offline"}'));
        expect(await EngineInstaller(notBack, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short),
            BrokerLoginSave.restartTimedOut);
        // Info before the online, both after the offline: counts.
        final early = hub(onRestart: (l) {
          l.emit('$base/bridge/state', 'offline');
          l.emit('$base/bridge/info', info('zigdash'));
          l.emit('$base/bridge/state', 'online');
        });
        expect(await EngineInstaller(early, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short),
            BrokerLoginSave.ok);
      });

      test('back with another user, or none: userNotSaved', () async {
        for (final user in ['someone', null]) {
          final link = hub(onRestart: (l) => comesBack(l, user: user));
          expect(await EngineInstaller(link, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short),
              BrokerLoginSave.userNotSaved, reason: '$user');
        }
      });

      test('never back: restartTimedOut', () async {
        final link = hub();
        expect(await EngineInstaller(link, base: base).setBrokerLogin('zigdash', 'pw', backWithin: short),
            BrokerLoginSave.restartTimedOut);
      });
    });

    test('start again publishes the control command', () {
      final link = FakeLink();
      EngineInstaller(link, base: 'zigbee2mqtt').startAgain();
      expect(link.published.single.$1, EngineTopics.control);
      expect(link.published.single.$2, '{"cmd":"start"}');
    });
  });
}
