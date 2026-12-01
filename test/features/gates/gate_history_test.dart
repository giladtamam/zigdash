import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/l10n/app_localizations_en.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

/// The log, phones map and notice the Engine wrote in hub/test/gates.test.js.
final _example =
    (jsonDecode(File('test/fixtures/gate_contract.json').readAsStringSync())
            as Map)['example']
        as Map;
final _logJson = jsonEncode(_example['log']);
final _phonesJson = jsonEncode(_example['phones']);

typedef _Want = (GateRowKind, int, String?);

/// A row as (kind, its time, its second line in English).
_Want _said(GateRow r) => (
  r.kind,
  r.at.millisecondsSinceEpoch,
  gateRowDetail(r, AppLocalizationsEn()),
);

void main() {
  final l10n = AppLocalizationsEn();
  final log = GateLog.decode(_logJson)!;
  final phones = GatePhone.decodeMap(_phonesJson);

  setUpAll(initializeDateFormatting);

  test('the example log: merged rows, newest first, as the screen says '
      'them', () {
    expect(gateRows(log, '0xgate', phones: phones).map(_said).toList(), [
      (GateRowKind.closed, 1796127624502, null),
      (
        GateRowKind.notPressed,
        1796127624502,
        'Eli (Quick tile) · Gate may be open',
      ),
      // Dana's NFC press got no answer; the opening 63 s later was not hers.
      (GateRowKind.opened, 1796127619502, 'Remote or gate button'),
      (GateRowKind.notResponding, 1796127556002, 'Dana (NFC)'),
      (GateRowKind.closed, 1796127496002, null),
      // The press that opened it is part of the Opened row, at its time.
      (GateRowKind.opened, 1796127466002, 'Eli (App, away)'),
      (GateRowKind.closed, 1796041066002, null),
      (GateRowKind.leftOpen, 1796040946002, '5 min'),
      (GateRowKind.opened, 1796040646002, 'Remote or gate button'),
      (GateRowKind.closed, 1796040046002, null),
      (GateRowKind.opened, 1796040006001, 'Dana (Widget)'),
    ]);
  });

  test('a sensorless gate: Pressed rows only, in the same log', () {
    expect(gateRows(log, '0xTWO', phones: phones).map(_said).toList(), [
      (GateRowKind.pressed, 1796127684502, 'Dana (Car)'),
    ]);
  });

  test("the phones map's name comes before the press's", () {
    final renamed = {
      ...phones,
      'phone-a': const GatePhone(n: 'Mom', alerts: 'p1', notify: true),
    };
    final rows = gateRows(log, '0xgate', phones: renamed);
    expect(gateRowDetail(rows.last, l10n), 'Mom (Widget)');
    expect(
      gateRowDetail(gateRows(log, '0xgate').last, l10n),
      'Dana (Widget)',
      reason: 'no map: the press says it',
    );
  });

  test('no name anywhere: "a phone"; no how: the name alone; a how this '
      'app does not know: the name alone', () {
    GateRow row({String? h, bool a = false}) => gateRows(
      GateLog([
        GateLogEntry(t: 1, g: '0xg', k: 'p', i: 1, f: 'p9', h: h, a: a),
      ]),
      '0xg',
    ).single;
    expect(gateRowDetail(row(h: 'qs'), l10n), 'a phone (Quick tile)');
    expect(gateRowDetail(row(), l10n), 'a phone');
    expect(gateRowDetail(row(a: true), l10n), 'a phone (away)');
    expect(gateRowDetail(row(h: 'watch'), l10n), 'a phone');
  });

  test('an opening whose press left the log still names no one wrongly', () {
    final rows = gateRows(
      GateLog([const GateLogEntry(t: 5, g: '0xg', k: 'o', r: 7)]),
      '0xg',
    );
    expect(rows.single.kind, GateRowKind.opened);
    expect(gateRowDetail(rows.single, l10n), 'a phone');
  });

  test('the order is the log\'s, never sorted by time (a hub without a '
      'clock yet)', () {
    final rows = gateRows(
      GateLog([
        const GateLogEntry(t: 2000, g: '0xg', k: 'o', z: true),
        const GateLogEntry(t: 1000, g: '0xg', k: 'c'),
      ]),
      '0xg',
    );
    expect(rows.map((r) => r.kind), [GateRowKind.closed, GateRowKind.opened]);
  });

  test('titles and the preview', () {
    final rows = gateRows(log, '0xgate', phones: phones);
    expect(
      {for (final r in rows) gateRowTitle(r, l10n)},
      {'Closed', 'Not pressed', 'Opened', 'Not responding', 'Left open'},
    );
    final newest = rows.first;
    expect(
      gateRowPreview(newest, l10n, newest.at, time: _hm),
      'Closed · ${_hm(newest.at)}',
    );
    expect(
      gateRowPreview(
        newest,
        l10n,
        newest.at.add(const Duration(days: 2)),
        time: _hm,
      ),
      startsWith('Closed · '),
    );
    expect(
      gateRowPreview(
        newest,
        l10n,
        newest.at.add(const Duration(days: 2)),
        time: _hm,
      ),
      isNot(contains(':')),
      reason: 'another day: its date, not its time',
    );
  });

  test('an empty, unreadable or newer log reads as none', () {
    expect(GateLog.decode(''), isNull);
    expect(GateLog.decode('nope'), isNull);
    expect(GateLog.decode('{"v":2,"at":1,"e":[]}'), isNull);
    expect(
      GateLog.decode(
        '{"v":1,"at":1,"e":[{"t":1,"g":"0xg","k":"c"},{"k":"c"},7]}',
      )!.entries,
      hasLength(1),
    );
    expect(GatePhone.decodeMap('[]'), isEmpty);
  });

  test('the relay mirror gives the same list as the broker at home', () {
    Future<List<GateRow>> rowsOver(MqttEndpoint endpoint) async {
      final hub = FakeHub()..endpoint = endpoint;
      hub.retained[GateTopics.log] = _logJson;
      hub.retained[GateTopics.phones] = _phonesJson;
      final container = ProviderContainer(
        overrides: [mqttManagerProvider.overrideWith((ref, _) async => hub)],
      );
      addTearDown(container.dispose);
      final got = await container.read(gateLogProvider('c1').future);
      final map = await container.read(gatePhonesProvider('c1').future);
      return gateRows(got, '0xgate', phones: map);
    }

    return () async {
      final home = await rowsOver(MqttEndpoint.local);
      final away = await rowsOver(MqttEndpoint.relay);
      expect(away, home);
      expect(home, gateRows(log, '0xgate', phones: phones));
    }();
  });

  test('day header', () {
    expect(gateDayHeader(DateTime(2026, 12, 1), 'en'), 'Dec 1 (Tuesday)');
  });
}

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
