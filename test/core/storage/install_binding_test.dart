import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/storage/install_binding.dart';

/// The marker file, in memory.
class _Disk {
  String? token;
  bool failRead = false;
  bool failWrite = false;
  int writes = 0;
  int keeps = 0;
  late final marker = InstallMarker(
    keep: () async => keeps++,
    read: () async {
      if (failRead) throw const FileSystemException('busy');
      return token;
    },
    write: (t) async {
      if (failWrite) throw const FileSystemException('full');
      writes++;
      token = t;
    },
  );
}

const _theirs = {
  'gate.phone.id': 'aaaaaaaaaaaaaaaa',
  'gate.phone.model': 'Pixel 8',
  'gate.phone.name': 'Dana',
  'alerts.phone.id': 'bbbbbbbbbbbbbbbb',
  'alerts.endpoint.h1': '{"endpoint":"https://x"}',
  'alerts.failed.h2': 'network',
  'alerts.home.h1': 'Home',
  'gates.h1': '{}',
  'people.push.endpoint': '{"endpoint":"https://x"}',
  'people.push.sent': 'ph1 https://x',
  'people_homes': '[]',
  'people_waiting': true,
};

Future<SharedPreferences> _prefs(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  test('first start with the marker (an update or a new install): the ids '
      'stay, the marker is written', () async {
    final disk = _Disk();
    final prefs = await _prefs({..._theirs});
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isFalse);
    for (final e in _theirs.entries) {
      expect(prefs.get(e.key), e.value, reason: e.key);
    }
    expect(disk.token, isNotNull);
    expect(prefs.getString(installMarkerKey), disk.token);
    // The next start matches: nothing happens.
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isFalse);
    expect(disk.writes, 1);
    expect(disk.keeps, 1, reason: 'kept out of backups at every start');
    expect(prefs.getString('gate.phone.id'), 'aaaaaaaaaaaaaaaa');
  });

  test('preferences restored from another phone (no marker file here): new '
      'gate and Alerts ids, no model, no push registrations; the typed name '
      'and the Homes stay', () async {
    final disk = _Disk();
    final prefs = await _prefs({..._theirs, installMarkerKey: 'theirs'});
    expect(
      await bindPhoneIdsToInstall(prefs, marker: disk.marker, random: Random(1)),
      isTrue,
    );
    final gate = prefs.getString('gate.phone.id')!;
    final alerts = prefs.getString('alerts.phone.id')!;
    expect(gate, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(alerts, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(gate, isNot('aaaaaaaaaaaaaaaa'));
    expect(alerts, isNot('bbbbbbbbbbbbbbbb'));
    expect(gate, isNot(alerts));
    expect(prefs.containsKey('gate.phone.model'), isFalse);
    expect(prefs.containsKey('alerts.endpoint.h1'), isFalse);
    expect(prefs.containsKey('alerts.failed.h2'), isFalse);
    // People's push registration and Homes were the old phone's.
    expect(prefs.containsKey('people.push.endpoint'), isFalse);
    expect(prefs.containsKey('people.push.sent'), isFalse);
    expect(prefs.containsKey('people_homes'), isFalse);
    expect(prefs.containsKey('people_waiting'), isFalse, reason: 'the old phone waited, not this one');
    expect(prefs.getString('gate.phone.name'), 'Dana');
    expect(prefs.getString('alerts.home.h1'), 'Home');
    expect(prefs.getString('gates.h1'), '{}');
    expect(prefs.getString(installMarkerKey), disk.token);
    expect(disk.token, isNot('theirs'));
    // Bound now: the next start keeps the new ids.
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isFalse);
    expect(prefs.getString('gate.phone.id'), gate);
  });

  test('a mismatched marker counts as another phone\'s; ids it never had '
      'are not made', () async {
    final disk = _Disk()..token = 'mine';
    final prefs = await _prefs({installMarkerKey: 'theirs'});
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isTrue);
    expect(prefs.containsKey('gate.phone.id'), isFalse);
    expect(prefs.containsKey('alerts.phone.id'), isFalse);
  });

  test('a marker it can\'t read changes nothing; one it can\'t write never '
      'makes every start a restore', () async {
    final disk = _Disk()..failRead = true;
    final prefs = await _prefs({..._theirs, installMarkerKey: 'theirs'});
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isFalse);
    expect(prefs.getString('gate.phone.id'), 'aaaaaaaaaaaaaaaa');
    expect(prefs.getString(installMarkerKey), 'theirs');

    disk
      ..failRead = false
      ..failWrite = true;
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isTrue);
    final renewed = prefs.getString('gate.phone.id');
    expect(prefs.containsKey(installMarkerKey), isFalse);
    // Still no file: the next start is a first one, the ids stay.
    expect(await bindPhoneIdsToInstall(prefs, marker: disk.marker), isFalse);
    expect(prefs.getString('gate.phone.id'), renewed);
  });
}
