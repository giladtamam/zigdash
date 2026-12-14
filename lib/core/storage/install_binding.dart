/// This phone's own ids belong to this install, never to a copy of it.
///
/// Shared preferences travel with Android's Auto Backup and device
/// transfer (and iCloud backups on iOS), so a phone restored from another
/// phone's backup would start with that phone's gate id (`gate.phone.id`:
/// the same entry in a Home's gate phones map), its Alerts id
/// (`alerts.phone.id`: the same entry in a Home's Alerts config, so each
/// phone's saves overwrite the other's) and its model. A marker file that is
/// never backed up (excluded in android/app/src/main/res/xml/backup_rules.xml
/// and data_extraction_rules.xml; marked isExcludedFromBackup on iOS)
/// holds a random token, and the preferences keep the same token. When the
/// preferences have a token the file doesn't match, they came from
/// elsewhere: this phone gets new ids and forgets what was the other
/// phone's. No hardware id is read.
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The token, as the preferences keep it.
const installMarkerKey = 'install.marker';

/// The marker file in the app's documents folder (Android: app_flutter).
const installMarkerFileName = 'install_marker';

/// The ids and keys that are this phone's, not the install's data.
const _gatePhoneIdKey = 'gate.phone.id';
const _gatePhoneModelKey = 'gate.phone.model';
const _alertsPhoneIdKey = 'alerts.phone.id';
const _alertsEndpointPrefix = 'alerts.endpoint.';

/// People's push registration (`people.push.*`), Homes (`people_homes`) and
/// the flag that this phone waits for an owner (`people_waiting`) belong to
/// the phone they were made on, like Alerts' endpoints.
const _peoplePrefixes = ['people.push.', 'people_homes', 'people_waiting'];
const _alertsFailedPrefix = 'alerts.failed.';

/// Reads and writes the marker; tests replace it. [read] gives null when
/// there is no marker and throws when it can't tell. [keep] marks it out
/// of backups again (iOS), at every start: idempotent, and a mark lost by
/// an earlier failure or an OS change is put back.
class InstallMarker {
  const InstallMarker({required this.read, required this.write, this.keep});
  final Future<String?> Function() read;
  final Future<void> Function(String token) write;
  final Future<void> Function()? keep;

  static Future<File> _file() async => File(
    p.join(
      (await getApplicationDocumentsDirectory()).path,
      installMarkerFileName,
    ),
  );

  static const _noBackup = MethodChannel('zigdash/no_backup');

  /// The real file, kept out of backups.
  static final file = InstallMarker(
    read: () async {
      final f = await _file();
      return await f.exists() ? (await f.readAsString()).trim() : null;
    },
    write: (token) async {
      final f = await _file();
      await f.writeAsString(token, flush: true);
      await _exclude(f);
    },
    keep: () async {
      final f = await _file();
      if (await f.exists()) await _exclude(f);
    },
  );

  /// iOS only (Android excludes it in its backup rules).
  static Future<void> _exclude(File f) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await _noBackup.invokeMethod<bool>('exclude', f.path);
    } catch (_) {
      // Backed up after all: a restore then keeps the ids, as before.
    }
  }
}

/// Run once at app start, before anything reads the ids. Returns whether
/// the preferences came from another install (and the ids were renewed).
/// A first start of a version with the marker (an update, or a fresh
/// install) keeps the ids: nothing tells it apart from a restore of an
/// older backup, and renewing them would drop every update's Alerts.
/// Never throws; a marker it can't read or write changes nothing.
Future<bool> bindPhoneIdsToInstall(
  SharedPreferences prefs, {
  InstallMarker? marker,
  Random? random,
}) async {
  final m = marker ?? InstallMarker.file;
  final r = random ?? Random.secure();
  try {
    final saved = prefs.getString(installMarkerKey);
    final onDisk = await m.read();
    if (saved != null && onDisk == saved) {
      await m.keep?.call();
      return false;
    }
    final restored = saved != null;
    if (restored) {
      if (prefs.containsKey(_gatePhoneIdKey)) {
        await prefs.setString(_gatePhoneIdKey, _hex(r, 16));
      }
      if (prefs.containsKey(_alertsPhoneIdKey)) {
        await prefs.setString(_alertsPhoneIdKey, _hex(r, 16));
      }
      await prefs.remove(_gatePhoneModelKey);
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith(_alertsEndpointPrefix) ||
            k.startsWith(_alertsFailedPrefix) ||
            _peoplePrefixes.any(k.startsWith)) {
          await prefs.remove(k);
        }
      }
    }
    final token = _hex(r, 32);
    try {
      await m.write(token);
    } catch (_) {
      // No marker on disk: keep none in the preferences either, so the
      // next start counts as a first one instead of a restore.
      await prefs.remove(installMarkerKey);
      return restored;
    }
    await prefs.setString(installMarkerKey, token);
    return restored;
  } catch (e) {
    debugPrint('install binding: $e');
    return false;
  }
}

String _hex(Random r, int n) =>
    List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
