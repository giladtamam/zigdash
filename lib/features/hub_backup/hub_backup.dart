import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../../engine/engine_installer.dart' show HubLink;

/// Hub backup (docs/design/hub-backup.md): Zigbee2MQTT's own data folder,
/// asked for with `bridge/request/backup`, kept sealed on the phone.

/// How asking Zigbee2MQTT for a backup ended.
sealed class HubBackupAnswer {
  const HubBackupAnswer();
}

/// The zip of Zigbee2MQTT's data folder.
class HubBackupZip extends HubBackupAnswer {
  const HubBackupZip(this.bytes);
  final Uint8List bytes;
}

/// Zigbee2MQTT said this adapter can't back up. Not retried on its own.
class HubBackupRefused extends HubBackupAnswer {
  const HubBackupRefused();
}

/// Zigbee2MQTT answered with another error (it was starting, the
/// coordinator was busy): worth another try later.
class HubBackupFailed extends HubBackupAnswer {
  const HubBackupFailed();
}

/// No answer in time (Zigbee2MQTT down, or not this base topic).
class HubBackupNoAnswer extends HubBackupAnswer {
  const HubBackupNoAnswer();
}

/// How long a backup request waits for Zigbee2MQTT. It first asks the
/// coordinator for its own backup, in the same adapter queue as device
/// requests, so right after a dashboard opens it can take well over the
/// 30 seconds 3.3 to 3.5.2 waited (1 in 7 automatic backups ran out).
const hubBackupWait = Duration(minutes: 2);

/// Asks Zigbee2MQTT at [base] for its backup and waits for the answer with
/// the same transaction. Stops waiting within a second once [abandoned]
/// says so (the connection the request went out on dropped: its answer
/// can't arrive, and waiting on would overlap the next connection's try).
Future<HubBackupAnswer> requestHubBackup(
  HubLink link,
  String base, {
  Duration within = hubBackupWait,
  bool Function()? abandoned,
}) async {
  bool gone() {
    try {
      return abandoned?.call() ?? false;
    } catch (_) {
      return true;
    }
  }

  if (gone()) return const HubBackupNoAnswer();
  final tx = 'zigdash-backup-${DateTime.now().millisecondsSinceEpoch}';
  final done = Completer<HubBackupAnswer>();
  final sub = link.listen('$base/bridge/response/backup').listen((raw) {
    if (done.isCompleted || raw.isEmpty) return;
    final answer = decodeBackupResponse(raw, tx);
    if (answer != null) done.complete(answer);
  });
  final watch = abandoned == null
      ? null
      : Timer.periodic(const Duration(seconds: 1), (_) {
          if (!done.isCompleted && gone()) {
            done.complete(const HubBackupNoAnswer());
          }
        });
  try {
    link.publish(
      '$base/bridge/request/backup',
      jsonEncode({'transaction': tx}),
    );
    return await done.future.timeout(
      within,
      onTimeout: () => const HubBackupNoAnswer(),
    );
  } finally {
    watch?.cancel();
    await sub.cancel();
  }
}

/// The answer in a `bridge/response/backup` payload, or null when it is
/// someone else's (another transaction) or unreadable. Zigbee2MQTT echoes
/// the transaction; an error without one could be anyone's, so only an ok
/// answer is taken without it (versions that didn't echo it).
HubBackupAnswer? decodeBackupResponse(String raw, String tx) {
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return null;
    final echoed = j['transaction'];
    if (echoed != null && echoed != tx) return null;
    if (j['status'] != 'ok') {
      if (echoed == null) return null;
      final error = '${j['error'] ?? ''}'.toLowerCase();
      // Zigbee2MQTT's words for an adapter without backups, e.g. "This
      // adapter does not support backup" / "not supported".
      return error.contains('support')
          ? const HubBackupRefused()
          : const HubBackupFailed();
    }
    final zip = (j['data'] as Map?)?['zip'];
    if (zip is! String || zip.isEmpty) return const HubBackupFailed();
    return HubBackupZip(base64Decode(zip));
  } catch (_) {
    return null;
  }
}

/// The Engine's secret files in Zigbee2MQTT's data folder (the relay login
/// and Home key, People's settings and private key, the gates). A kept or
/// saved backup never holds them, and the hub never restores them.
/// Same names as `SECRET` in hub/zigdash-restore.js.
const hubBackupSecretFiles = {
  'zigdash-remote.json',
  'zigdash-people.json',
  'zigdash-people-key.json',
  'zigdash-gates.json',
};

/// Whether a zip entry is one of [hubBackupSecretFiles] or a copy of one
/// (`zigdash-gates.json.bad-…`, `zigdash-people.json.tmp`), in any folder.
/// The name is compared lowercased, without trailing dots and spaces or a
/// `:stream` suffix. Same check as `isSecret` in hub/zigdash-restore.js.
bool isHubSecretFile(String name) {
  var last = name.split(RegExp(r'[/\\]')).last;
  final colon = last.indexOf(':');
  if (colon >= 0) last = last.substring(0, colon);
  last = last.replaceFirst(RegExp(r'[. ]+$'), '').toLowerCase();
  return hubBackupSecretFiles.any((s) => last == s || last.startsWith('$s.'));
}

/// [zip] without the entries [isHubSecretFile] names.
/// The other entries are copied byte for byte; one with nothing to strip
/// comes back as it is. Null when this can't read it: such a zip is neither
/// kept nor saved, since it may hold them.
Uint8List? stripHubSecrets(Uint8List zip) {
  try {
    final d = ByteData.sublistView(zip);
    var eocd = -1;
    for (var i = zip.length - 22; i >= max(0, zip.length - 65557); i--) {
      if (d.getUint32(i, Endian.little) == 0x06054b50) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) return null;
    final count = d.getUint16(eocd + 10, Endian.little);
    final cdStart = d.getUint32(eocd + 16, Endian.little);
    final entries = <({int central, int centralEnd, int local, bool secret})>[];
    var p = cdStart;
    for (var n = 0; n < count; n++) {
      if (d.getUint32(p, Endian.little) != 0x02014b50) return null;
      final nameLen = d.getUint16(p + 28, Endian.little);
      final end =
          p +
          46 +
          nameLen +
          d.getUint16(p + 30, Endian.little) +
          d.getUint16(p + 32, Endian.little);
      final name = utf8.decode(
        zip.sublist(p + 46, p + 46 + nameLen),
        allowMalformed: true,
      );
      entries.add((
        central: p,
        centralEnd: end,
        local: d.getUint32(p + 42, Endian.little),
        secret: isHubSecretFile(name),
      ));
      p = end;
    }
    if (!entries.any((e) => e.secret)) return zip;
    // An entry's local part runs to the next one's, or to the directory.
    final starts = [...entries.map((e) => e.local), cdStart]..sort();
    int localEnd(int start) => starts.firstWhere((s) => s > start);
    final out = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    var kept = 0;
    for (final e in entries) {
      if (e.secret) continue;
      if (d.getUint32(e.local, Endian.little) != 0x04034b50) return null;
      final header = Uint8List.fromList(zip.sublist(e.central, e.centralEnd));
      ByteData.sublistView(header).setUint32(42, out.length, Endian.little);
      out.add(zip.sublist(e.local, localEnd(e.local)));
      central.add(header);
      kept++;
    }
    final cd = central.takeBytes();
    final end = Uint8List.fromList(zip.sublist(eocd));
    ByteData.sublistView(end)
      ..setUint16(8, kept, Endian.little)
      ..setUint16(10, kept, Endian.little)
      ..setUint32(12, cd.length, Endian.little)
      ..setUint32(16, out.length, Endian.little);
    out
      ..add(cd)
      ..add(end);
    return out.takeBytes();
  } catch (_) {
    return null;
  }
}

/// AES-256-GCM over raw bytes, laid out as [RemoteSeal] does: iv(12) |
/// ciphertext | tag(16).
abstract final class BackupSeal {
  static final _random = Random.secure();

  static Uint8List seal(Uint8List key, Uint8List plain) {
    final iv = Uint8List.fromList(
      List<int>.generate(12, (_) => _random.nextInt(256)),
    );
    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    return Uint8List.fromList([...iv, ...cipher.process(plain)]);
  }

  /// The bytes inside [sealed], or null when they were not sealed with [key].
  static Uint8List? unseal(Uint8List key, Uint8List sealed) {
    if (sealed.length < 29) return null;
    try {
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(key),
            128,
            sealed.sublist(0, 12),
            Uint8List(0),
          ),
        );
      return cipher.process(sealed.sublist(12));
    } catch (_) {
      return null;
    }
  }

  static Uint8List newKey() =>
      Uint8List.fromList(List<int>.generate(32, (_) => _random.nextInt(256)));
}

/// One backup kept on the phone.
class HubBackupEntry {
  const HubBackupEntry({required this.at, required this.file});
  final DateTime at;
  final File file;
}

/// Sealed backups in `<root>/<home id>/<UTC stamp>.zdbk`, the newest
/// [keep] per home.
class HubBackupStore {
  HubBackupStore({required this.root, required this.key, this.keep = 7});

  final Directory root;
  final Future<Uint8List> Function() key;
  final int keep;

  Directory _dir(String homeId) => Directory('${root.path}/$homeId');

  /// Newest first.
  Future<List<HubBackupEntry>> list(String homeId) async {
    final dir = _dir(homeId);
    if (!await dir.exists()) return const [];
    final out = <HubBackupEntry>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.zdbk')) continue;
      final at = parseStamp(f.uri.pathSegments.last);
      if (at != null) out.add(HubBackupEntry(at: at, file: f));
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  /// Null, and nothing kept, when [zip] can't be read ([stripHubSecrets]).
  Future<HubBackupEntry?> save(
    String homeId,
    Uint8List zip,
    DateTime now,
  ) async {
    final stripped = stripHubSecrets(zip);
    if (stripped == null) return null;
    final dir = _dir(homeId);
    await dir.create(recursive: true);
    final file = File('${dir.path}/${stamp(now)}.zdbk');
    await file.writeAsBytes(
      BackupSeal.seal(await key(), stripped),
      flush: true,
    );
    final all = await list(homeId);
    for (final old in all.skip(keep)) {
      try {
        await old.file.delete();
      } catch (_) {}
    }
    return HubBackupEntry(at: now.toUtc(), file: file);
  }

  /// The zip inside [entry] without the secret files ([stripHubSecrets]:
  /// older versions kept backups with them), or null when it can't be
  /// opened (a new key after reinstalling, or a damaged file) or read.
  Future<Uint8List?> read(HubBackupEntry entry) async {
    final zip = BackupSeal.unseal(await key(), await entry.file.readAsBytes());
    return zip == null ? null : stripHubSecrets(zip);
  }

  Future<void> deleteHome(String homeId) async {
    final dir = _dir(homeId);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// `20261031T101500Z`.
  static String stamp(DateTime t) {
    final u = t.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year}${two(u.month)}${two(u.day)}T'
        '${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  static DateTime? parseStamp(String name) {
    final m = RegExp(
      r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z\.zdbk$',
    ).firstMatch(name);
    if (m == null) return null;
    int g(int i) => int.parse(m[i]!);
    return DateTime.utc(g(1), g(2), g(3), g(4), g(5), g(6));
  }
}

/// Waits until [lastAsked] (when the dashboard last asked a device for its
/// state) is [quiet] in the past, so the automatic backup isn't queued
/// behind those requests; gives up waiting after [atMost], or once [stop].
Future<void> waitForQuiet(
  DateTime? Function() lastAsked, {
  Duration quiet = const Duration(seconds: 10),
  Duration atMost = const Duration(seconds: 40),
  Duration tick = const Duration(seconds: 1),
  DateTime Function() now = DateTime.now,
  bool Function()? stop,
}) async {
  final until = now().add(atMost);
  while (now().isBefore(until)) {
    if (stop?.call() ?? false) return;
    final last = lastAsked();
    if (last == null || now().difference(last) >= quiet) return;
    await Future<void>.delayed(tick);
  }
}

/// How long a backup took, in the buckets the usage data counts.
String hubBackupTook(Duration d) => switch (d.inSeconds) {
  < 10 => 'under_10s',
  < 30 => '10_30s',
  < 60 => '30_60s',
  _ => 'over_60s',
};

/// How long a backup stays fresh before the automatic one takes another.
const hubBackupEvery = Duration(hours: 24);

/// Whether a home whose newest backup is [newest] is due for one at [now].
bool hubBackupDue(DateTime? newest, DateTime now) =>
    newest == null || now.difference(newest) >= hubBackupEvery;

/// `zigbee2mqtt-backup-<home>-<yyyy-mm-dd>.zip` for Save a copy.
String hubBackupFileName(String homeName, DateTime at) {
  final safe = homeName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final l = at.toLocal();
  final date =
      '${l.year}-${l.month.toString().padLeft(2, '0')}'
      '-${l.day.toString().padLeft(2, '0')}';
  return 'zigbee2mqtt-backup-${safe.isEmpty ? 'home' : safe}-$date.zip';
}
