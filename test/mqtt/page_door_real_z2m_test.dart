// The page door end to end, with no fake (docs/design/plus-all-z2m.md,
// stages 1 and 2 against each other): the app's own page client
// (MqttManager, Z2mFrontendClient, PageDoor, AutomationsRepo,
// EngineInstaller) over a real WebSocket to the real Zigbee2MQTT `frontend`
// extension, with the built ZigDash Engine loaded as on a hub and a real
// Mosquitto behind it. Everything on 127.0.0.1.
//
//   env -u NODE_OPTIONS node hub/build.mjs
//   env -u NODE_OPTIONS tool/flutter test --no-pub test/mqtt/page_door_real_z2m_test.dart
//
// It needs what hub/test/z2m/run.sh leaves behind (the Zigbee2MQTT clones
// in ${ZIGDASH_Z2M_CACHE:-~/.cache/zigdash}/z2m-<version>, with their
// node_modules), `node` and `mosquitto`. Where one is missing (CI) every
// case is skipped. ZIGDASH_NO_Z2M_E2E=1 skips it too.
//
// Only the radio (zigbee-herdsman), Zigbee2MQTT's data folder and its
// logger are test mocks: hub/test/z2m/zigdash-serve.test.ts.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/automations_repo.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/history/history_config.dart';
import 'package:zigdash/features/history/history_record.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';

const _versions = ['2.13.0', '2.14.4'];
const _base = 'zigbee2mqtt';
const _rules = 'zigdash/automations/rules/+';

// History (stage 4): one reading's days, read by gets.
const _historyIeee = '0x00124b0000000001';
const _historyBeat = 'zigdash/history/bridge/state';
const _historyConfig = 'zigdash/history/config';

/// A day on the broker before Zigbee2MQTT started.
const _dayBefore = 'zigdash/history/$_historyIeee/temperature/2026-01-05';
const _dayBeforeOther = 'zigdash/history/$_historyIeee/humidity/2026-01-05';

/// A day nobody ever wrote.
const _dayAbsent = 'zigdash/history/$_historyIeee/temperature/2026-01-01';

/// A day record as the recorder writes it: [slot, average, min, max].
String _dayRecord(int slots, {String? by}) => jsonEncode({
  'v': 1,
  'unit': '°C',
  if (by != null) 'by': by,
  'b': [
    for (var i = 0; i < slots; i++) [i, 20 + i / 10, 19.5, 21.5],
  ],
});

/// The Engine of ZigDash 3.19.0, the last release without the door.
const _oldEngineRef = 'v3.19.0:hub/zigdash-engine.js';

String? _onPath(String name) {
  final dirs = [
    ...(Platform.environment['PATH'] ?? '').split(':'),
    '/opt/homebrew/sbin',
    '/opt/homebrew/bin',
    '/usr/local/sbin',
    '/usr/local/bin',
    '/usr/sbin',
  ];
  for (final d in dirs) {
    if (d.isEmpty) continue;
    final f = File('$d/$name');
    if (f.existsSync()) return f.path;
  }
  return null;
}

String _clone(String version) {
  final cache =
      Platform.environment['ZIGDASH_Z2M_CACHE'] ?? '${Platform.environment['HOME'] ?? ''}/.cache/zigdash';
  return '$cache/z2m-$version';
}

/// Why this machine can't run the proof for [version]; null when it can.
String? _missing(String version) {
  if (Platform.environment['ZIGDASH_NO_Z2M_E2E'] == '1') return 'ZIGDASH_NO_Z2M_E2E=1';
  if (!File('${_clone(version)}/node_modules/vitest/vitest.mjs').existsSync()) {
    return 'no Zigbee2MQTT $version in ${_clone(version)} (hub/test/z2m/run.sh makes it)';
  }
  if (_onPath('node') == null) return 'no node on the PATH';
  if (_onPath('mosquitto') == null) return 'no mosquitto on the PATH';
  if (!File('hub/zigdash-engine.js').existsSync()) return 'no hub/zigdash-engine.js';
  return null;
}

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

/// Generous: the whole Flutter suite may be running beside it.
Future<void> _until(bool Function() test, {Duration within = const Duration(seconds: 15), String? what}) async {
  final end = DateTime.now().add(within);
  while (!test()) {
    if (DateTime.now().isAfter(end)) fail('not within ${within.inSeconds} s: ${what ?? 'the wait'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// The real Zigbee2MQTT page and its broker, for one group.
class _Hub {
  late final Directory dir;
  late final int brokerPort;
  late final int pagePort;
  Process? _mosquitto;
  Process? _z2m;
  final _z2mOut = StringBuffer();

  /// [seed]: kept messages put on the broker before Zigbee2MQTT starts.
  Future<void> start(String version, {Map<String, String> seed = const {}}) async {
    dir = await Directory.systemTemp.createTemp('zigdash-e2e-');
    brokerPort = await _freePort();
    pagePort = await _freePort();
    await File('${dir.path}/mosquitto.conf').writeAsString(
      'listener $brokerPort 127.0.0.1\nallow_anonymous true\npersistence false\n',
    );
    _mosquitto = await Process.start(_onPath('mosquitto')!, ['-c', '${dir.path}/mosquitto.conf']);
    unawaited(_mosquitto!.stdout.drain<void>());
    unawaited(_mosquitto!.stderr.drain<void>());
    await _until(() {
      try {
        final s = RawSynchronousSocket.connectSync('127.0.0.1', brokerPort);
        s.closeSync();
        return true;
      } catch (_) {
        return false;
      }
    }, what: 'Mosquitto');
    if (seed.isNotEmpty) {
      final writer = MqttServerClient.withPort('127.0.0.1', 'zd-e2e-seed', brokerPort)..logging(on: false);
      await writer.connect();
      final acked = <int>{};
      writer.published!.listen((m) => acked.add(m.variableHeader!.messageIdentifier!));
      for (final e in seed.entries) {
        final b = mc.MqttClientPayloadBuilder()..addUTF8String(e.value);
        writer.publishMessage(e.key, mc.MqttQos.atLeastOnce, b.payload!, retain: true);
      }
      await _until(() => acked.length == seed.length, what: 'the broker keeping the seed');
      writer.disconnect();
    }

    final clone = _clone(version);
    await Directory('$clone/test/zd-serve').create(recursive: true);
    await File('hub/test/z2m/zigdash-serve.test.ts').copy('$clone/test/zd-serve/zigdash-serve.test.ts');
    final env = Map.of(Platform.environment)
      ..remove('NODE_OPTIONS')
      ..remove('ZIGBEE2MQTT_DATA')
      ..addAll({
        'ZIGDASH_SERVE_PORT': '$pagePort',
        'ZIGDASH_SERVE_MQTT': 'mqtt://127.0.0.1:$brokerPort',
        'ZIGDASH_SERVE_READY': '${dir.path}/ready',
        'ZIGDASH_SERVE_STOP': '${dir.path}/stop',
        'ZIGDASH_ENGINE': File('hub/zigdash-engine.js').absolute.path,
      });
    final z2m = _z2m = await Process.start(
      _onPath('node')!,
      ['node_modules/vitest/vitest.mjs', 'run', '--config', './test/vitest.config.mts', 'test/zd-serve/'],
      workingDirectory: clone,
      environment: env,
      includeParentEnvironment: false,
    );
    z2m.stdout.transform(utf8.decoder).listen(_z2mOut.write);
    z2m.stderr.transform(utf8.decoder).listen(_z2mOut.write);
    var exited = false;
    unawaited(z2m.exitCode.then((_) => exited = true));
    final ready = File('${dir.path}/ready');
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (!ready.existsSync()) {
      if (exited || DateTime.now().isAfter(end)) fail('Zigbee2MQTT $version did not start:\n$_z2mOut');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> stop() async {
    final z2m = _z2m;
    if (z2m != null) {
      await File('${dir.path}/stop').writeAsString('stop');
      await z2m.exitCode.timeout(const Duration(seconds: 15), onTimeout: () {
        z2m.kill(ProcessSignal.sigkill);
        return -1;
      });
    }
    _mosquitto?.kill();
    await _mosquitto?.exitCode;
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// The app's manager for a Home connected through this page, built by
  /// the app's own client factory.
  MqttManager manager(String id) => MqttManager(
    config: BrokerConfig(
      id: id,
      host: '127.0.0.1',
      port: pagePort,
      protocol: MqttProtocol.ws,
      transport: ConnectionTransport.z2mPage,
    ),
    password: '',
    clientIdOverride: 'zd-$id',
    watchCert: (mc.MqttClient _, BrokerConfig _, void Function() _) {},
  );

  Future<MqttManager> connected(String id) async {
    final mgr = manager(id);
    await mgr.connect();
    expect(mgr.status, MqttStatus.connected);
    await _until(() => mgr.doorState != PageDoorState.waiting, what: 'the door of $id');
    return mgr;
  }
}

/// A phone on the home's broker: everything the broker carries.
class _BrokerPhone {
  late final MqttServerClient _client;
  final retained = <String, String>{};
  final topics = <String>[];

  Future<void> connect(int port) async {
    _client = MqttServerClient.withPort('127.0.0.1', 'zd-e2e-broker-phone', port)
      ..logging(on: false)
      ..keepAlivePeriod = 30;
    await _client.connect();
    _client.updates!.listen((events) {
      for (final e in events) {
        final text = utf8.decode((e.payload as mc.MqttPublishMessage).payload.message);
        topics.add(e.topic);
        if (text.isEmpty) {
          retained.remove(e.topic);
        } else {
          retained[e.topic] = text;
        }
      }
    });
    _client.subscribe('#', mc.MqttQos.atLeastOnce);
  }

  void write(String topic, String payload) {
    final b = mc.MqttClientPayloadBuilder();
    if (payload.isNotEmpty) b.addUTF8String(payload);
    _client.publishMessage(topic, mc.MqttQos.atLeastOnce, b.payload!, retain: true);
  }

  void close() => _client.disconnect();
}

/// A bare socket on the page: every frame of the door as it is broadcast.
class _RawPage {
  late final WebSocket _ws;
  final out = <Map<String, Object?>>[];

  Future<void> connect(int port) async {
    _ws = await WebSocket.connect('ws://127.0.0.1:$port/api');
    _ws.listen((data) {
      final frame = (jsonDecode(data as String) as Map).cast<String, Object?>();
      if (frame['topic'] == PageDoorTopics.outFrame) {
        out.add((frame['payload'] as Map).cast<String, Object?>());
      }
    });
  }

  void send(Map<String, Object?> frame) =>
      _ws.add(jsonEncode({'topic': PageDoorTopics.inFrame, 'payload': frame}));

  Iterable<Map<String, Object?>> answers(String id) => out.where((f) => f['id'] == id);

  Future<void> close() => _ws.close();
}

Automation _rule(String id, {String name = 'Lamp at seven', String at = '07:00'}) => Automation.decode(
  id,
  jsonEncode({
    'v': 1,
    'name': name,
    'enabled': true,
    'conditions': <Object?>[],
    'trigger': {'type': 'time', 'at': at},
    'action': {
      'type': 'device',
      'commands': [
        {'ieee': '0x000b57fffec6a5b2', 'payload': {'state': 'ON'}},
      ],
    },
  }),
)!;

void main() {
  for (final version in _versions) {
    final missing = _missing(version);
    group('Zigbee2MQTT $version, real page, real Engine', skip: missing, () {
      final hub = _Hub();
      final phone = _BrokerPhone();
      final raw = _RawPage();
      final managers = <String, MqttManager>{};
      late AutomationsRepo repo;
      late String engineSource;

      setUpAll(() async {
        SharedPreferences.setMockInitialValues({});
        engineSource = await File('hub/zigdash-engine.js').readAsString();
        await hub.start(version, seed: {_dayBefore: _dayRecord(40), _dayBeforeOther: _dayRecord(8)});
        await phone.connect(hub.brokerPort);
        await raw.connect(hub.pagePort);
        repo = AutomationsRepo(
          (id) async => managers[id]!,
          await SharedPreferences.getInstance(),
          timeZone: () async => 'Europe/Berlin',
        );
      });

      tearDownAll(() async {
        for (final m in managers.values) {
          await m.dispose();
        }
        phone.close();
        await raw.close();
        await hub.stop();
      });

      Future<MqttManager> connect(String id) async => managers[id] = await hub.connected(id);

      Future<void> drop(String id) async => managers.remove(id)?.dispose();

      test('connect, hello, snapshot: open, the Engine version, a rule a broker phone wrote', () async {
        // One phone on the broker wrote a rule before anyone came by the page.
        phone.write(EngineTopics.rule('fromBroker'), _rule('fromBroker', name: 'From the broker').encode());
        await _until(
          () => (phone.retained[EngineTopics.state] ?? '').contains('"rules_loaded":1'),
          what: 'the Engine loading the rule',
        );
        final mgr = hub.manager('a');
        managers['a'] = mgr;
        final states = <MqttRxMessage>[];
        final rules = <MqttRxMessage>[];
        mgr.subscribe(EngineTopics.state).listen(states.add);
        mgr.subscribe(_rules).listen(rules.add);
        await mgr.connect();
        expect(mgr.status, MqttStatus.connected);
        await _until(() => mgr.doorState == PageDoorState.open, what: 'the door');
        expect(mgr.pageDoor!.engineVersion, bundledEngineVersion(engineSource));
        await mgr.subscribedOn(EngineTopics.state).timeout(const Duration(seconds: 2));
        await mgr.subscribedOn(_rules).timeout(const Duration(seconds: 2));
        await _until(() => states.isNotEmpty && rules.isNotEmpty, what: 'the snapshot');
        // The snapshot is what was kept, and it is there the moment the door is.
        expect(states.first.retained, isTrue);
        expect(EngineReport.decode(states.first.payload)!.rulesLoaded, 1);
        expect(rules.single.retained, isTrue);
        expect(rules.single.topic, EngineTopics.rule('fromBroker'));
        expect(Automation.decode('fromBroker', rules.single.payload)!.name, 'From the broker');
        // Zigbee2MQTT's own topics came the usual way.
        expect(mgr.liveUnder('$_base/bridge/info'), isNotEmpty);
        // Nothing of the door is on the broker.
        expect(phone.topics.where((t) => t.contains('zigdash/in') || t.contains('zigdash/out')), isEmpty);
      });

      test('a first automation lands on the broker as a kept row; ok comes after its echo', () async {
        final mgr = managers['a']!;
        final seen = <List<Automation>>[];
        final watch = repo.watch('a').listen(seen.add);
        final rule = _rule('e2e1');
        raw.out.clear();
        final started = DateTime.now();
        expect(await repo.save('a', rule), isTrue);
        final took = DateTime.now().difference(started);
        // The broker has it, kept, as the app wrote it; and the Home's meta.
        await _until(() => phone.retained.containsKey(EngineTopics.rule('e2e1')), what: 'the row on the broker');
        expect(phone.retained[EngineTopics.rule('e2e1')], rule.encode());
        expect(jsonDecode(phone.retained[EngineTopics.meta]!), {'timezone': 'Europe/Berlin'});
        // The Engine loaded it, and the app's list has both rules.
        await _until(
          () => (phone.retained[EngineTopics.state] ?? '').contains('"rules_loaded":2'),
          what: 'the Engine loading the rule',
        );
        await _until(() => seen.isNotEmpty && seen.last.length == 2, what: "the app's list");
        expect(seen.last.map((r) => r.id).toSet(), {'fromBroker', 'e2e1'});
        // On the wire: the row's live frame, then the ok (the echo came first).
        final live = raw.out.indexWhere((f) => f['t'] == EngineTopics.rule('e2e1'));
        final oks = [
          for (var i = 0; i < raw.out.length; i++)
            if (raw.out[i]['ok'] == 1) i,
        ];
        expect(live, isNonNegative);
        expect(raw.out[live], {'t': EngineTopics.rule('e2e1'), 'p': rule.encode(), 'r': false});
        expect(oks, hasLength(2), reason: 'one for the meta, one for the rule');
        expect(oks.last, greaterThan(live));
        expect(raw.out.where((f) => f.containsKey('err')), isEmpty);
        expect(took, lessThan(const Duration(seconds: 3)));
        expect(mgr.doorState, PageDoorState.open);
        // Not awaited: the list's generator ends with its next event.
        unawaited(watch.cancel());
      });

      test('delete: the row is gone from the broker and from the list', () async {
        final seen = <List<Automation>>[];
        final watch = repo.watch('a').listen(seen.add);
        expect(await repo.delete('a', 'e2e1'), isTrue);
        await _until(() => !phone.retained.containsKey(EngineTopics.rule('e2e1')), what: 'the row leaving the broker');
        await _until(() => seen.isNotEmpty && seen.last.length == 1, what: "the app's list");
        expect(seen.last.single.id, 'fromBroker');
        await _until(
          () => (phone.retained[EngineTopics.state] ?? '').contains('"rules_loaded":1'),
          what: 'the Engine dropping the rule',
        );
        // Not awaited: the list's generator ends with its next event.
        unawaited(watch.cancel());
      });

      test('remote/set: answered ok, never on the broker; one the Engine cannot read ends at once', () async {
        final door = managers['a']!.pageDoor!;
        phone.topics.clear();
        expect(await door.send(PageDoorTopics.remoteSet, jsonEncode({'off': true})), isTrue);
        // ok says the Engine's handler returned, not that Remote runs: a
        // login with fields missing is taken and dropped.
        expect(await door.send(PageDoorTopics.remoteSet, jsonEncode({'url': 'wss://relay.example.test'})), isTrue);
        final started = DateTime.now();
        expect(await door.send(PageDoorTopics.remoteSet, '{not json'), isFalse);
        expect(DateTime.now().difference(started), lessThan(const Duration(seconds: 1)));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(phone.topics.where((t) => t.contains('remote/set') || t.contains('zigdash/in')), isEmpty);
        // A handler that threw is not an Engine crash.
        expect(EngineReport.decode(phone.retained[EngineTopics.state]!)!.stoppedSelf, isFalse);
      });

      test('an oversized frame: the app never sends it; the Engine refuses one that comes', () async {
        final mgr = managers['a']!;
        final big = jsonEncode({'a': 'x' * (64 * 1024)});
        raw.out.clear();
        expect(await mgr.pageDoor!.send(EngineTopics.meta, big, retain: true), isFalse);
        raw.send({'id': 'rawsize1', 't': EngineTopics.meta, 'p': big, 'r': true});
        await _until(() => raw.answers('rawsize1').isNotEmpty, what: "the Engine's answer");
        expect(raw.out, [
          {'id': 'rawsize1', 'err': 'size'},
        ]);
        // Other answers of the Engine the plan does not name, all a plain "no" to the app.
        raw.send({'id': 'rawframe', 't': EngineTopics.rule('x1'), 'p': '[1]', 'r': true});
        raw.send({'id': 'rawtopic', 't': 'zigdash/people/set', 'p': '{}', 'r': true});
        raw.send({'id': 'rawrule1', 't': EngineTopics.rule('a.b'), 'p': '{}', 'r': true});
        raw.send({'id': 'x' * 65, 't': EngineTopics.meta, 'p': '{}', 'r': true});
        await _until(() => raw.answers('rawrule1').isNotEmpty, what: "the Engine's answers");
        expect(raw.answers('rawframe').single, {'id': 'rawframe', 'err': 'frame'});
        expect(raw.answers('rawtopic').single, {'id': 'rawtopic', 'err': 'topic'});
        expect(raw.answers('rawrule1').single, {'id': 'rawrule1', 'err': 'topic'});
        expect(raw.out.where((f) => '${f['id']}'.length > 64), isEmpty);
        // The app's connection saw none of it, and still works.
        expect(mgr.doorState, PageDoorState.open);
        expect(jsonDecode(phone.retained[EngineTopics.meta]!), {'timezone': 'Europe/Berlin'});
        expect(await repo.save('a', _rule('e2e2')), isTrue);
      });

      test("two clients at once: neither takes the other's answers or snapshot", () async {
        final a = managers['a']!;
        final b = await connect('b');
        expect(b.doorState, PageDoorState.open);
        final seenA = <MqttRxMessage>[];
        final seenB = <MqttRxMessage>[];
        final subA = a.subscribe(_rules).listen(seenA.add);
        final subB = b.subscribe(_rules).listen(seenB.add);
        await b.subscribedOn(_rules).timeout(const Duration(seconds: 2));
        await _until(
          () => b.liveUnder('zigdash/automations/rules/').length == 2,
          what: "the second client's snapshot",
        );
        seenA.clear();
        seenB.clear();
        // A yes and a no, sent in the same moment.
        final yes = a.pageDoor!.send(EngineTopics.rule('e2e3'), _rule('e2e3').encode(), retain: true);
        final no = b.pageDoor!.send(EngineTopics.rule('e2e4'), '[1]', retain: true);
        expect(await yes, isTrue);
        expect(await no, isFalse);
        // And the other way round.
        final no2 = a.pageDoor!.send(EngineTopics.rule('e2e5'), '[1]', retain: true);
        final yes2 = b.pageDoor!.send(EngineTopics.rule('e2e6'), _rule('e2e6').encode(), retain: true);
        expect(await no2, isFalse);
        expect(await yes2, isTrue);
        // A live frame has no id: both see both rules, once each.
        await _until(() => seenA.length == 2 && seenB.length == 2, what: 'the live frames');
        expect(seenA.map((m) => m.topic), [EngineTopics.rule('e2e3'), EngineTopics.rule('e2e6')]);
        expect(seenB.map((m) => m.topic), [EngineTopics.rule('e2e3'), EngineTopics.rule('e2e6')]);
        expect(seenA.every((m) => !m.retained) && seenB.every((m) => !m.retained), isTrue);
        // The second client asks again: its snapshot is broadcast, and only it takes it.
        seenA.clear();
        seenB.clear();
        b.pageDoor!.rehello();
        expect(b.doorState, PageDoorState.waiting);
        await _until(() => b.doorState == PageDoorState.open, what: 'the second hello');
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(seenA, isEmpty);
        expect(seenB.map((m) => m.topic).toSet(), {
          for (final id in ['fromBroker', 'e2e2', 'e2e3', 'e2e6']) EngineTopics.rule(id),
        });
        expect(seenB.every((m) => m.retained), isTrue);
        expect(a.doorState, PageDoorState.open);
        expect(phone.retained.keys.where((t) => t.startsWith('zigdash/automations/rules/')).toSet(), {
          for (final id in ['fromBroker', 'e2e2', 'e2e3', 'e2e6']) EngineTopics.rule(id),
        });
        await subA.cancel();
        await subB.cancel();
        a.unsubscribe(_rules);
        b.unsubscribe(_rules);
      });

      test('History: a day from before the start, a day the Engine wrote this run, an absent day', () async {
        final mgr = await connect('h1');
        expect(mgr.doorState, PageDoorState.open);
        // The recorder, 40 s after the Engine started.
        await _until(
          () => phone.retained[_historyBeat] == 'online',
          within: const Duration(seconds: 80),
          what: 'the recorder',
        );
        // Today, by the recorder's clock (UTC in this config). In the day's
        // first slot it has nothing closed to write, and at its very end
        // the date would turn under the test: then that day is left out.
        final utc = DateTime.now().toUtc();
        final minute = utc.hour * 60 + utc.minute;
        final own = minute >= 20 && minute < 1435;
        final today = historyRecordTopic(_historyIeee, 'temperature', utc);
        String config(List<HistoryReading> readings) => encodeHistoryConfig(
          home: 'Home',
          base: _base,
          timeZone: 'UTC',
          readings: readings,
        );
        if (own) {
          // The recorder forgets the reading, takes it again, and reads
          // today's first slot back from the broker; at its next minute it
          // writes the day itself, which Zigbee2MQTT's own connection then
          // never hears again.
          phone.write(_historyConfig, config(const []));
          await Future<void>.delayed(const Duration(milliseconds: 500));
          phone.write(_historyConfig, config(const [
            HistoryReading(ieee: _historyIeee, path: 'temperature', topic: '$_base/Sensor', unit: '°C'),
          ]));
          await Future<void>.delayed(const Duration(milliseconds: 500));
          phone.write(today, _dayRecord(1, by: 'seed'));
          await _until(
            () => phone.retained.containsKey(today) && !phone.retained[today]!.contains('seed'),
            within: const Duration(seconds: 90),
            what: 'the Engine writing today',
          );
        } else {
          printOnFailure('no day written by the Engine at ${utc.toIso8601String()}');
        }
        phone.topics.clear();
        raw.out.clear();
        final topics = [_dayBefore, if (own) today, _dayAbsent];
        final got = <String, MqttRxMessage>{};
        final subs = [
          for (final t in topics) mgr.subscribe(t).listen((m) => got[t] = m),
        ];
        final asked = Stopwatch()..start();
        await Future.wait([for (final t in topics) mgr.subscribedOn(t)]).timeout(const Duration(seconds: 9));
        asked.stop();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(got[_dayBefore]!.payload, _dayRecord(40));
        expect(got[_dayBefore]!.retained, isTrue);
        expect(parseDayRecord(got[_dayBefore]!.payload, DateTime(2026, 1, 5)), hasLength(40));
        if (own) {
          expect(got[today]!.payload, phone.retained[today]);
          expect(got[today]!.payload, isNot(contains('seed')));
          expect(parseDayRecord(got[today]!.payload, utc), hasLength(1));
        }
        // Acknowledged with nothing: a day with no record.
        expect(got.containsKey(_dayAbsent), isFalse);
        // An absent day never answers: the Engine ends 1.5 s after its
        // subscribe, and the app's 10 s are far.
        expect(asked.elapsed, lessThan(const Duration(seconds: 5)));
        // The get is nothing on the broker.
        expect(phone.topics.where((t) => t.contains('zigdash/in') || t.contains('zigdash/out')), isEmpty);
        for (final s in subs) {
          await s.cancel();
        }
        for (final t in topics) {
          mgr.unsubscribe(t);
        }
        // Left, the day is read again when asked again (never kept warm).
        final again = <MqttRxMessage>[];
        final sub = mgr.subscribe(_dayBefore).listen(again.add);
        await mgr.subscribedOn(_dayBefore).timeout(const Duration(seconds: 9));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        // (This session's copy comes first, then what the new get read.)
        expect(again.last.payload, _dayRecord(40));
        expect(raw.out.where((f) => f['done'] == 1), hasLength(greaterThanOrEqualTo(2)));
        await sub.cancel();
        mgr.unsubscribe(_dayBefore);
        // Its waits alone (the recorder's 40 s, its next minute) can add up
        // to the file's three minutes.
      }, timeout: const Timeout(Duration(minutes: 6)));

      test('History: two gets at once, each phone its own days', () async {
        final one = managers['h1']!;
        final two = await connect('h2');
        final gotOne = <String, String>{};
        final gotTwo = <String, String>{};
        raw.out.clear();
        final subs = [
          one.subscribe(_dayBefore).listen((m) => gotOne[m.topic] = m.payload),
          two.subscribe(_dayBeforeOther).listen((m) => gotTwo[m.topic] = m.payload),
          two.subscribe(_dayAbsent).listen((m) => gotTwo[m.topic] = m.payload),
        ];
        await Future.wait([
          one.subscribedOn(_dayBefore),
          two.subscribedOn(_dayBeforeOther),
          two.subscribedOn(_dayAbsent),
        ]).timeout(const Duration(seconds: 9));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(gotOne, {_dayBefore: _dayRecord(40)});
        expect(gotTwo, {_dayBeforeOther: _dayRecord(8)});
        // On the page both were broadcast, each under its own id, each
        // ended by its own done.
        final ids = raw.out.where((f) => f['done'] == 1).map((f) => f['id']).toSet();
        expect(ids, hasLength(2));
        for (final id in ids) {
          expect(raw.out.where((f) => f['id'] == id && f['err'] != null), isEmpty);
        }
        for (final s in subs) {
          await s.cancel();
        }
        one.unsubscribe(_dayBefore);
        two
          ..unsubscribe(_dayBeforeOther)
          ..unsubscribe(_dayAbsent);
        await drop('h1');
        await drop('h2');
      });

      test('History: the config goes through the door and is kept on the broker', () async {
        final a = managers['a']!;
        final config = encodeHistoryConfig(home: 'Home', base: _base, timeZone: 'UTC', readings: const []);
        phone.topics.clear();
        expect(await a.pageDoor!.send(_historyConfig, config, retain: true), isTrue);
        await _until(() => phone.retained[_historyConfig] == config, what: 'the config on the broker');
      });

      test("someone else's extension saved and removed: the door comes back by itself", () async {
        final a = managers['a']!;
        final b = managers['b']!;
        final installer = EngineInstaller(MqttHubLink(a), base: _base);
        final doorB = <PageDoorState>[];
        final subB = b.doorState$.listen(doorB.add);
        const other = 'zz-other.js';
        const code =
            'class Other { constructor() {} async start() {} async stop() {} }\nmodule.exports = Other;\n';
        // Zigbee2MQTT's answers do not name the extension: every page client asks its door again.
        expect((await installer.request('extension/save', {'name': other, 'code': code})).$1, HubAnswer.ok);
        await _until(
          () => a.doorState == PageDoorState.open && doorB.contains(PageDoorState.waiting) && b.doorState == PageDoorState.open,
          what: 'both doors after the save',
        );
        doorB.clear();
        expect((await installer.request('extension/remove', {'name': other})).$1, HubAnswer.ok);
        await _until(
          () => a.doorState == PageDoorState.open && doorB.contains(PageDoorState.noDoor) && b.doorState == PageDoorState.open,
          what: 'both doors after the removal',
        );
        expect(await repo.save('a', _rule('e2e3')), isTrue);
        await subB.cancel();
      });

      test('the Engine removed and added again: no door, rehello, open; the rules are back', () async {
        final a = managers['a']!;
        final b = managers['b']!;
        final installer = EngineInstaller(MqttHubLink(a), base: _base);
        final doorB = <PageDoorState>[];
        final subB = b.doorState$.listen(doorB.add);
        expect(await installer.remove(), (HubAnswer.ok, null));
        // Told on the page to everyone: both doors are gone at once.
        await _until(
          () => a.doorState == PageDoorState.noDoor && b.doorState == PageDoorState.noDoor,
          what: 'both doors closing',
        );
        final keep = a.subscribe(EngineTopics.state).listen((_) {});
        await expectLater(a.subscribedOn(EngineTopics.state), throwsStateError);
        final started = DateTime.now();
        expect(await repo.save('a', _rule('e2e7')), isFalse);
        expect(DateTime.now().difference(started), lessThan(const Duration(milliseconds: 500)));
        expect(phone.retained.containsKey(EngineTopics.rule('e2e7')), isFalse);
        // The page itself is still there.
        expect(a.status, MqttStatus.connected);

        final seen = <List<Automation>>[];
        final watch = repo.watch('a').listen(seen.add);
        expect((await installer.install(engineSource)).$1, HubAnswer.ok);
        await _until(
          () => a.doorState == PageDoorState.open && b.doorState == PageDoorState.open,
          what: 'both doors opening',
        );
        expect(doorB, containsAllInOrder([PageDoorState.noDoor, PageDoorState.waiting, PageDoorState.open]));
        // The filter held through the refusal is acknowledged again.
        await a.subscribedOn(EngineTopics.state).timeout(const Duration(seconds: 2));
        // A hello right after an install can beat the broker's kept rows:
        // whatever the snapshot lacked follows as live frames.
        await _until(() => seen.isNotEmpty && seen.last.length == 4, what: 'the rules after the install');
        expect(seen.last.map((r) => r.id).toSet(), {'fromBroker', 'e2e2', 'e2e3', 'e2e6'});
        expect(await repo.save('a', _rule('e2e7')), isTrue);
        await _until(() => phone.retained.containsKey(EngineTopics.rule('e2e7')), what: 'the row on the broker');
        // Not awaited: the list's generator ends with its next event.
        unawaited(watch.cancel());
        await keep.cancel();
        a.unsubscribe(EngineTopics.state);
        await subB.cancel();
        await drop('b');
      });

      test('an old Engine (3.19.0, no door): Update, nothing else breaks; the update opens the door', () async {
        final old = Process.runSync('git', ['show', _oldEngineRef], stdoutEncoding: utf8);
        if (old.exitCode != 0) {
          markTestSkipped('no $_oldEngineRef in this checkout');
          return;
        }
        final oldSource = old.stdout as String;
        expect(oldSource.contains(PageDoorTopics.inFrame), isFalse, reason: 'the old Engine has no door');
        final a = managers['a']!;
        final installer = EngineInstaller(MqttHubLink(a), base: _base);
        expect((await installer.install(oldSource)).$1, HubAnswer.ok);
        // The save's answer sends a hello by itself; nobody answers it.
        expect(a.doorState, PageDoorState.waiting);
        // 5 s with no answer.
        await _until(() => a.doorState == PageDoorState.noDoor, what: 'the door giving up');
        final info = a.liveUnder('$_base/bridge/info').single;
        final listed = a.liveUnder('$_base/bridge/extensions').single;
        final names = [for (final e in jsonDecode(listed.payload) as List) '${(e as Map)['name']}'];
        expect(names, contains(engineExtensionName));
        HubEnginePhase phase({bool updatedHere = false}) => EngineHealth.judge(
          hub: HubInfo.decode(info.payload),
          extensions: names,
          report: null,
          lastHeardAt: null,
          now: DateTime.now(),
          door: a.doorState,
          updatedHere: updatedHere,
        ).phase;
        expect(phase(), HubEnginePhase.needsUpdate);
        // Nothing else breaks: the old Engine runs its rules as before, the
        // app's frames are refused here and never reach it or the broker.
        await _until(() {
          final report = EngineReport.decode(phone.retained[EngineTopics.state] ?? '');
          return report != null && report.rulesLoaded == 5 && !report.stoppedSelf;
        }, what: 'the old Engine running its rules');
        phone.topics.clear();
        expect(await repo.save('a', _rule('e2e8')), isFalse);
        expect(await repo.delete('a', 'e2e7'), isFalse);
        raw.out.clear();
        raw.send({'id': 'rawold01', 'hello': 1});
        raw.send({'id': 'rawold02', 't': EngineTopics.rule('e2e8'), 'p': _rule('e2e8').encode(), 'r': true});
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(raw.out, isEmpty);
        expect(phone.topics.where((t) => t.contains('zigdash/in') || t.contains('e2e8')), isEmpty);
        expect(phone.retained.containsKey(EngineTopics.rule('e2e7')), isTrue);
        expect(EngineReport.decode(phone.retained[EngineTopics.state]!)!.stoppedSelf, isFalse);
        // A phone on the broker still works with it.
        phone.write(EngineTopics.rule('e2e7'), '');
        await _until(
          () => EngineReport.decode(phone.retained[EngineTopics.state] ?? '')?.rulesLoaded == 4,
          what: 'the old Engine hearing the broker phone',
        );
        expect(a.status, MqttStatus.connected);

        // Update: the door opens on the same socket.
        expect((await installer.install(engineSource)).$1, HubAnswer.ok);
        await _until(() => a.doorState == PageDoorState.open, what: 'the door after the update');
        expect(a.pageDoor!.engineVersion, bundledEngineVersion(engineSource));
        expect(await repo.save('a', _rule('e2e8')), isTrue);
      });
    });
  }
}
