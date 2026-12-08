import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/engine/engine_installer.dart';
import 'package:zigdash/features/hub_backup/hub_backup.dart';
import 'package:zigdash/features/hub_backup/hub_backup_providers.dart';
import 'package:zigdash/features/hub_backup/hub_restore.dart';

class _Link implements HubLink {
  final published = <(String, String)>[];
  final _streams = <String, StreamController<String>>{};
  void Function(String topic, String payload)? onPublish;

  @override
  Stream<String> listen(String topic) =>
      (_streams[topic] ??= StreamController<String>.broadcast()).stream;

  void emit(String topic, String payload) => _streams[topic]?.add(payload);

  @override
  void publish(String topic, String payload, {bool retain = false}) {
    published.add((topic, payload));
    onPublish?.call(topic, payload);
  }
  @override
  bool get connected => true;

  @override
  Future<bool> ready(String topic) async => true;
}

/// A hub that allows extensions and saves the restore one, and records
/// what the restore publishes.
class _RestoreHub extends _Link {
  @override
  Stream<String> listen(String topic) {
    final stream = super.listen(topic);
    if (topic == 'zigbee2mqtt/bridge/info') {
      scheduleMicrotask(
        () => emit(
          topic,
          jsonEncode({
            'config': {
              'advanced': {'enable_external_js': true},
            },
          }),
        ),
      );
    }
    return stream;
  }

  @override
  void publish(String topic, String payload, {bool retain = false}) {
    super.publish(topic, payload, retain: retain);
    if (topic.startsWith('zigbee2mqtt/bridge/request/extension/')) {
      final tx = (jsonDecode(payload) as Map)['transaction'];
      scheduleMicrotask(
        () => emit(
          topic.replaceFirst('request', 'response'),
          jsonEncode({'status': 'ok', 'transaction': tx}),
        ),
      );
    }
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

String _tx(String payload) => '${(jsonDecode(payload) as Map)['transaction']}';

final _zip = _zipOf({'configuration.yaml': 'pan_id: 0x2ef6\n'});

/// A zip of [entries], deflated when [deflate], laid out as Zigbee2MQTT's.
Uint8List _zipOf(Map<String, String> entries, {bool deflate = true}) {
  final locals = BytesBuilder();
  final central = BytesBuilder();
  for (final MapEntry(:key, :value) in entries.entries) {
    final data = utf8.encode(value);
    final body = deflate ? ZLibEncoder(raw: true).convert(data) : data;
    final name = utf8.encode(key);
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(8, deflate ? 8 : 0, Endian.little)
      ..setUint32(18, body.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, name.length, Endian.little);
    final dir = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(10, deflate ? 8 : 0, Endian.little)
      ..setUint32(20, body.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint32(42, locals.length, Endian.little);
    locals
      ..add(local.buffer.asUint8List())
      ..add(name)
      ..add(body);
    central
      ..add(dir.buffer.asUint8List())
      ..add(name);
  }
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, central.length, Endian.little)
    ..setUint32(16, locals.length, Endian.little);
  return Uint8List.fromList([
    ...locals.takeBytes(),
    ...central.takeBytes(),
    ...end.buffer.asUint8List(),
  ]);
}

/// The entries in [zip], read through its central directory and local
/// headers as an unzipper does.
Map<String, String> _unzip(Uint8List zip) {
  final d = ByteData.sublistView(zip);
  final eocd = zip.length - 22;
  expect(d.getUint32(eocd, Endian.little), 0x06054b50);
  final out = <String, String>{};
  var p = d.getUint32(eocd + 16, Endian.little);
  for (var n = 0; n < d.getUint16(eocd + 10, Endian.little); n++) {
    expect(d.getUint32(p, Endian.little), 0x02014b50);
    final method = d.getUint16(p + 10, Endian.little);
    final size = d.getUint32(p + 20, Endian.little);
    final nameLen = d.getUint16(p + 28, Endian.little);
    final local = d.getUint32(p + 42, Endian.little);
    final name = utf8.decode(zip.sublist(p + 46, p + 46 + nameLen));
    expect(d.getUint32(local, Endian.little), 0x04034b50);
    final start =
        local +
        30 +
        d.getUint16(local + 26, Endian.little) +
        d.getUint16(local + 28, Endian.little);
    final raw = zip.sublist(start, start + size);
    out[name] = utf8.decode(
      method == 8 ? ZLibDecoder(raw: true).convert(raw) : raw,
    );
    p += 46 + nameLen;
  }
  expect(out, hasLength(d.getUint16(eocd + 8, Endian.little)));
  return out;
}

/// A link whose Zigbee2MQTT answers a backup request with [answer].
_Link _answering(Map<String, Object?> Function(String tx) answer) {
  final link = _Link();
  link.onPublish = (topic, payload) {
    if (topic == 'zigbee2mqtt/bridge/request/backup') {
      scheduleMicrotask(
        () => link.emit(
          'zigbee2mqtt/bridge/response/backup',
          jsonEncode(answer(_tx(payload))),
        ),
      );
    }
  };
  return link;
}

void main() {
  group('the backup request', () {
    test('returns the zip Zigbee2MQTT sent for this transaction', () async {
      final link = _answering(
        (tx) => {
          'status': 'ok',
          'transaction': tx,
          'data': {'zip': base64Encode(_zip)},
        },
      );
      final answer = await requestHubBackup(link, 'zigbee2mqtt');
      expect((answer as HubBackupZip).bytes, _zip);
      expect(link.published.single.$1, 'zigbee2mqtt/bridge/request/backup');
    });

    test('"not supported" is "can\'t back up", not a failure', () async {
      final link = _answering(
        (tx) => {
          'status': 'error',
          'transaction': tx,
          'error': 'This adapter does not support backup',
        },
      );
      expect(
        await requestHubBackup(link, 'zigbee2mqtt'),
        isA<HubBackupRefused>(),
      );
    });

    test('any other error is a failure worth another try', () async {
      final link = _answering(
        (tx) => {'status': 'error', 'transaction': tx, 'error': 'busy'},
      );
      expect(
        await requestHubBackup(link, 'zigbee2mqtt'),
        isA<HubBackupFailed>(),
      );
      expect(
        decodeBackupResponse(
          jsonEncode({'status': 'ok', 'transaction': 'mine', 'data': {}}),
          'mine',
        ),
        isA<HubBackupFailed>(),
      );
    });

    test('an error without a transaction could be anyone\'s', () {
      expect(
        decodeBackupResponse(jsonEncode({'status': 'error'}), 'mine'),
        isNull,
      );
    });

    test('stops waiting soon after the connection drops', () async {
      var dropped = false;
      final started = DateTime.now();
      Timer(const Duration(milliseconds: 100), () => dropped = true);
      final answer = await requestHubBackup(
        _Link(),
        'zigbee2mqtt',
        within: const Duration(seconds: 30),
        abandoned: () => dropped,
      );
      expect(answer, isA<HubBackupNoAnswer>());
      expect(
        DateTime.now().difference(started),
        lessThan(const Duration(seconds: 3)),
      );
    });

    test('silence ends as no answer', () async {
      final answer = await requestHubBackup(
        _Link(),
        'zigbee2mqtt',
        within: const Duration(milliseconds: 20),
      );
      expect(answer, isA<HubBackupNoAnswer>());
    });

    test('another transaction\'s answer is not ours', () {
      expect(
        decodeBackupResponse(
          jsonEncode({'status': 'ok', 'transaction': 'other', 'data': {}}),
          'mine',
        ),
        isNull,
      );
      expect(decodeBackupResponse('not json', 'mine'), isNull);
    });
  });

  test('a sealed backup opens only with its key', () {
    final key = BackupSeal.newKey();
    final sealed = BackupSeal.seal(key, _zip);
    expect(sealed, isNot(containsAllInOrder(_zip)));
    expect(BackupSeal.unseal(key, sealed), _zip);
    expect(BackupSeal.unseal(BackupSeal.newKey(), sealed), isNull);
  });

  group('the Engine\'s secret files', () {
    final key = BackupSeal.newKey();
    const others = {
      'configuration.yaml': 'pan_id: 0x2ef6\n',
      'database.db': '{"id":1}\n',
      'coordinator_backup.json': '{"network_key":{}}',
      'extension/zigdash-engine.js': '// engine',
      'zigdash-chat.json': '{}',
    };
    final secret = {
      for (final name in hubBackupSecretFiles) name: 'secret $name',
      for (final name in hubBackupSecretFiles) 'sub/$name': 'secret sub',
      'a/b/zigdash-people-key.json': 'secret deep',
    };

    test('are taken out of a backup, everything else kept as it was', () {
      for (final deflate in [true, false]) {
        final zip = _zipOf({
          'zigdash-remote.json': 'secret first',
          ...others,
          ...secret,
        }, deflate: deflate);
        final kept = stripHubSecrets(zip)!;
        expect(_unzip(kept), others);
        for (final name in hubBackupSecretFiles) {
          expect(
            String.fromCharCodes(kept).contains(name),
            isFalse,
            reason: name,
          );
        }
      }
    });

    /// A backup holding them, cut short or with its directory damaged.
    List<Uint8List> corrupt() {
      final zip = _zipOf({...others, ...secret});
      final cdStart = ByteData.sublistView(
        zip,
      ).getUint32(zip.length - 22 + 16, Endian.little);
      return [
        zip.sublist(0, zip.length - 1),
        Uint8List.fromList(zip)..[cdStart] = 0,
        Uint8List.fromList(utf8.encode('PK fake zip')),
        Uint8List(0),
      ];
    }

    test('a backup without them is unchanged', () {
      final zip = _zipOf(others);
      expect(identical(stripHubSecrets(zip), zip), isTrue);
    });

    test('a zip that can\'t be read gives nothing back', () {
      for (final zip in corrupt()) {
        expect(stripHubSecrets(zip), isNull);
      }
    });

    test('a zip that can\'t be read is not kept', () async {
      final dir = await Directory.systemTemp.createTemp('hub-backup');
      addTearDown(() => dir.delete(recursive: true));
      final store = HubBackupStore(root: dir, key: () async => key);
      for (final zip in corrupt()) {
        expect(
          await store.save('home-a', zip, DateTime.utc(2026, 12, 4)),
          isNull,
        );
      }
      expect(await store.list('home-a'), isEmpty);
    });

    test('are never in a kept backup', () async {
      final dir = await Directory.systemTemp.createTemp('hub-backup');
      addTearDown(() => dir.delete(recursive: true));
      final store = HubBackupStore(root: dir, key: () async => key);
      final entry = await store.save(
        'home-a',
        _zipOf({...others, ...secret}),
        DateTime.utc(2026, 12, 4),
      );
      expect(_unzip((await store.read(entry!))!), others);
    });

    test('copies of them are taken out too', () {
      const copies = {
        'zigdash-gates.json.bad-1796000000000': 'secret',
        'zigdash-people.json.tmp': 'secret',
        'zigdash-people-key.json.tmp': 'secret',
        'sub/zigdash-remote.json.bak': 'secret',
      };
      expect(_unzip(stripHubSecrets(_zipOf({...others, ...copies}))!), others);
    });

    test('names are compared as the file system would', () {
      for (final name in [
        'ZigDash-Remote.JSON',
        'zigdash-remote.json.',
        'zigdash-remote.json. .',
        'zigdash-people.json ',
        'zigdash-people-key.json:\$DATA',
        'zigdash-gates.json::\$DATA',
        r'sub\ZIGDASH-GATES.JSON.TMP:x',
      ]) {
        expect(isHubSecretFile(name), isTrue, reason: name);
      }
      for (final name in [
        'zigdash-chat.json',
        'zigdash-gates.jsonx',
        'my-zigdash-remote.json',
        'zigdash-people-key.json/x',
      ]) {
        expect(isHubSecretFile(name), isFalse, reason: name);
      }
    });

    /// A backup kept by an older version, before they were taken out.
    Future<(HubBackupStore, HubBackupEntry)> oldBackup(Directory dir) async {
      final store = HubBackupStore(root: dir, key: () async => key);
      final at = DateTime.utc(2026, 11, 1);
      final file = File('${dir.path}/home-a/${HubBackupStore.stamp(at)}.zdbk');
      await file.create(recursive: true);
      await file.writeAsBytes(
        BackupSeal.seal(key, _zipOf({...others, ...secret})),
      );
      return (store, (await store.list('home-a')).single);
    }

    test('an old backup holding them is read without them', () async {
      final dir = await Directory.systemTemp.createTemp('hub-backup');
      addTearDown(() => dir.delete(recursive: true));
      final (store, entry) = await oldBackup(dir);
      expect(_unzip((await store.read(entry))!), others);
    });

    test('an old backup holding them is restored without them', () async {
      final dir = await Directory.systemTemp.createTemp('hub-backup');
      addTearDown(() => dir.delete(recursive: true));
      final (store, entry) = await oldBackup(dir);
      final hub = _RestoreHub();
      await HubRestorer(
        hub,
        base: 'zigbee2mqtt',
        answerWithin: const Duration(milliseconds: 200),
      ).restore((await store.read(entry))!, extensionSource: '// js');
      final sent = hub.published.singleWhere((m) => m.$1 == restoreTopic);
      final zip = base64Decode((jsonDecode(sent.$2) as Map)['zip'] as String);
      expect(_unzip(zip), others);
      for (final name in hubBackupSecretFiles) {
        expect(sent.$2.contains(name), isFalse, reason: name);
        expect(String.fromCharCodes(zip).contains(name), isFalse);
      }
    });

    test('an old backup that can\'t be read gives nothing to restore', () async {
      final dir = await Directory.systemTemp.createTemp('hub-backup');
      addTearDown(() => dir.delete(recursive: true));
      final (store, entry) = await oldBackup(dir);
      final sealed = BackupSeal.seal(key, corrupt().first);
      await entry.file.writeAsBytes(sealed);
      expect(await store.read(entry), isNull);
    });
  });

  group('the store', () {
    late Directory dir;
    late HubBackupStore store;
    final key = BackupSeal.newKey();
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('hub-backup');
      store = HubBackupStore(root: dir, key: () async => key, keep: 3);
    });
    tearDown(() => dir.delete(recursive: true));

    test('keeps the newest per home, sealed, and opens them', () async {
      for (var d = 1; d <= 5; d++) {
        await store.save('home-a', _zip, DateTime.utc(2026, 10, d, 8));
      }
      await store.save('home-b', _zip, DateTime.utc(2026, 10, 9));
      final a = await store.list('home-a');
      expect(a.map((e) => e.at.day), [5, 4, 3]);
      expect(await a.first.file.readAsBytes(), isNot(_zip));
      expect(await store.read(a.first), _zip);
      expect(await store.list('home-b'), hasLength(1));
      await store.deleteHome('home-a');
      expect(await store.list('home-a'), isEmpty);
    });

    test('file names carry the UTC time', () {
      final t = DateTime.utc(2026, 10, 31, 10, 15, 2);
      expect(HubBackupStore.stamp(t), '20261031T101502Z');
      expect(HubBackupStore.parseStamp('20261031T101502Z.zdbk'), t);
      expect(HubBackupStore.parseStamp('notes.txt'), isNull);
    });
  });

  test('a backup is due after a day, or when there is none', () {
    final now = DateTime.utc(2026, 10, 31, 12);
    expect(hubBackupDue(null, now), isTrue);
    expect(hubBackupDue(now.subtract(const Duration(hours: 23)), now), isFalse);
    expect(hubBackupDue(now.subtract(const Duration(hours: 24)), now), isTrue);
  });

  test('a saved copy is named after the home and the day', () {
    expect(
      hubBackupFileName('Beit Gilad!', DateTime(2026, 10, 31, 9)),
      'zigbee2mqtt-backup-beit-gilad-2026-10-31.zip',
    );
  });

  group('taking a backup', () {
    late Directory dir;
    late _Sink sink;
    late ProviderContainer container;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('hub-backup');
      sink = _Sink();
      final key = BackupSeal.newKey();
      container = ProviderContainer(
        overrides: [
          analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
          hubBackupStoreProvider.overrideWith(
            (ref) async => HubBackupStore(root: dir, key: () async => key),
          ),
        ],
      );
    });
    tearDown(() async {
      container.dispose();
      await dir.delete(recursive: true);
    });

    Future<HubBackupOutcome> take(HubLink link, {bool auto = true}) => container
        .read(hubBackupRunnerProvider)
        .take(
          link,
          'zigbee2mqtt',
          'home-a',
          auto: auto,
          now: DateTime.utc(2026, 10, 31),
        );

    test('keeps it and counts it, nothing about what is inside', () async {
      final link = _answering(
        (tx) => {
          'status': 'ok',
          'transaction': tx,
          'data': {'zip': base64Encode(_zip)},
        },
      );
      expect(await take(link), HubBackupOutcome.made);
      final store = await container.read(hubBackupStoreProvider.future);
      expect(await store.list('home-a'), hasLength(1));
      expect(sink.sent.single.$1, 'hub_backup');
      expect(sink.sent.single.$2, {
        'step': 'made',
        'auto': 'yes',
        'took': 'under_10s',
      });
    });

    test('a zip that can\'t be read is refused, not kept', () async {
      final bad = _zip.sublist(0, _zip.length - 1);
      final link = _answering(
        (tx) => {
          'status': 'ok',
          'transaction': tx,
          'data': {'zip': base64Encode(bad)},
        },
      );
      expect(await take(link, auto: false), HubBackupOutcome.refused);
      final store = await container.read(hubBackupStoreProvider.future);
      expect(await store.list('home-a'), isEmpty);
      expect(sink.sent.single.$2, {'step': 'unsupported', 'auto': 'no'});
    });

    test('a hub that can\'t back up is counted as unsupported', () async {
      final link = _answering(
        (tx) => {
          'status': 'error',
          'transaction': tx,
          'error': 'Backup not supported',
        },
      );
      expect(await take(link, auto: false), HubBackupOutcome.refused);
      expect(sink.sent.single.$2, {'step': 'unsupported', 'auto': 'no'});
    });

    test('another hub error is a failure, counted as hub_error', () async {
      final link = _answering(
        (tx) => {'status': 'error', 'transaction': tx, 'error': 'busy'},
      );
      expect(await take(link, auto: false), HubBackupOutcome.noAnswer);
      expect(sink.sent.single.$2, {
        'step': 'failed',
        'auto': 'no',
        'why': 'hub_error',
      });
    });

    test('an automatic try that gets no answer says which try and why',
        () async {
      final outcome = await container
          .read(hubBackupRunnerProvider)
          .take(
            _Link(),
            'zigbee2mqtt',
            'home-a',
            auto: true,
            attempt: 2,
            now: DateTime.utc(2026, 11, 13),
            why: () => HubBackupWhy.background,
            within: const Duration(milliseconds: 20),
          );
      expect(outcome, HubBackupOutcome.noAnswer);
      expect(sink.sent.single.$2, {
        'step': 'failed',
        'auto': 'yes',
        'try': '2',
        'why': 'background',
      });
    });
  });

  test('Zigbee2MQTT gets two minutes to answer, not 30 seconds', () {
    // It first asks the coordinator, queued behind the dashboard's device
    // requests: 1 in 7 automatic backups ran out of 30 s (Nov 10-13).
    expect(hubBackupWait, const Duration(minutes: 2));
  });

  test('a slow answer is kept while the request still waits', () async {
    final link = _Link();
    link.onPublish = (topic, payload) => Timer(
      const Duration(milliseconds: 60),
      () => link.emit(
        'zigbee2mqtt/bridge/response/backup',
        jsonEncode({
          'status': 'ok',
          'transaction': _tx(payload),
          'data': {'zip': base64Encode(_zip)},
        }),
      ),
    );
    final answer = await requestHubBackup(
      link,
      'zigbee2mqtt',
      within: const Duration(milliseconds: 500),
    );
    expect(answer, isA<HubBackupZip>());
  });

  group('waiting for the dashboard to go quiet', () {
    test('returns at once when nothing was asked', () async {
      fakeAsync((async) {
        var done = false;
        waitForQuiet(() => null, now: () => async.getClock(DateTime(2026)).now())
            .then((_) => done = true);
        async.flushMicrotasks();
        expect(done, isTrue);
      });
    });

    test('waits until the last request is 10 s old', () async {
      fakeAsync((async) {
        DateTime now() => async.getClock(DateTime(2026)).now();
        final last = now();
        var done = false;
        waitForQuiet(() => last, now: now).then((_) => done = true);
        async.elapse(const Duration(seconds: 9));
        expect(done, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(done, isTrue);
      });
    });

    test('gives up after 40 s of steady requests', () async {
      fakeAsync((async) {
        DateTime now() => async.getClock(DateTime(2026)).now();
        var done = false;
        waitForQuiet(now, now: now).then((_) => done = true);
        async.elapse(const Duration(seconds: 39));
        expect(done, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(done, isTrue);
      });
    });
  });

  test('backup durations are counted in four buckets', () {
    expect(hubBackupTook(const Duration(seconds: 1)), 'under_10s');
    expect(hubBackupTook(const Duration(seconds: 29)), '10_30s');
    expect(hubBackupTook(const Duration(seconds: 45)), '30_60s');
    expect(hubBackupTook(const Duration(seconds: 90)), 'over_60s');
  });
}
