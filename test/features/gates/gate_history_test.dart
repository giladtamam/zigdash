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
      (GateRowKind.notPressed, 1796127624502, 'Eli · Gate may be open'),
      // Dana's NFC press got no answer; the opening 63 s later was not hers.
      (GateRowKind.opened, 1796127619502, 'Remote or gate button'),
      (GateRowKind.notResponding, 1796127556002, 'Dana'),
      (GateRowKind.closed, 1796127496002, null),
      // The press that opened it is part of the Opened row, at its time.
      (GateRowKind.opened, 1796127466002, 'Eli · away'),
      (GateRowKind.closed, 1796041066002, null),
      (GateRowKind.leftOpen, 1796040946002, '5 min'),
      (GateRowKind.opened, 1796040646002, 'Remote or gate button'),
      (GateRowKind.closed, 1796040046002, null),
      (GateRowKind.opened, 1796040006001, 'Dana'),
    ]);
  });

  test('a sensorless gate: Pressed rows only, in the same log', () {
    expect(gateRows(log, '0xTWO', phones: phones).map(_said).toList(), [
      (GateRowKind.pressed, 1796127684502, 'Dana'),
    ]);
  });

  test("the phones map's name comes before the press's", () {
    final renamed = {
      ...phones,
      'phone-a': const GatePhone(n: 'Mom', alerts: 'p1', notify: true),
    };
    final rows = gateRows(log, '0xgate', phones: renamed);
    expect(gateRowDetail(rows.last, l10n), 'Mom');
    expect(
      gateRowDetail(gateRows(log, '0xgate').last, l10n),
      'Dana',
      reason: 'no map: the press says it',
    );
  });

  test('who only, never how: "a phone", "Dana · away"; the hub keeps '
      'how', () {
    GateRow row({String? n, String? h, bool a = false}) => gateRows(
      GateLog([
        GateLogEntry(t: 1, g: '0xg', k: 'p', i: 1, f: 'p9', n: n, h: h, a: a),
      ]),
      '0xg',
    ).single;
    for (final h in [null, 'app', 'widget', 'qs', 'nfc', 'car', 'watch']) {
      expect(gateRowDetail(row(h: h), l10n), 'a phone', reason: '$h');
      expect(gateRowDetail(row(h: h, a: true), l10n), 'a phone · away');
      expect(gateRowDetail(row(n: 'Dana', h: h), l10n), 'Dana');
      expect(gateRowDetail(row(n: 'Dana', h: h, a: true), l10n), 'Dana · away');
    }
    expect(row(h: 'nfc').how, 'nfc', reason: 'read, not shown');
  });

  test('a People press (p from the Engine): "Noa · People", "People" with '
      'no name; on its opening and its refusal too', () {
    List<GateRow> rows(List<Map<String, Object?>> e) =>
        gateRows(GateLog.decode(jsonEncode({'v': 1, 'e': e}))!, '0xg');
    final named = rows([
      {
        't': 1,
        'g': '0xg',
        'k': 'p',
        'i': 1,
        'f': 'p_a',
        'n': 'Noa',
        'h': 'people',
        'p': 1,
      },
      {'t': 2, 'g': '0xg', 'k': 'o', 'r': 1},
      {'t': 3, 'g': '0xg', 'k': 'x', 'f': 'p_b', 'w': 'may_be_open', 'p': 1},
      {'t': 4, 'g': '0xg', 'k': 'p', 'i': 2, 'f': 'p9', 'n': 'Dana'},
    ]);
    expect(named.map((r) => (r.people, gateRowDetail(r, l10n))), [
      (false, 'Dana'),
      (true, 'People · Gate may be open'),
      (true, 'Noa · People'),
    ]);
    expect(named[2].kind, GateRowKind.opened);
    expect(
      gateRowDetail(
        rows([
          {'t': 1, 'g': '0xg', 'k': 'p', 'i': 1, 'p': 1},
        ]).single,
        l10n,
      ),
      'People',
    );
  });

  test('a press the hub names as the opening (r) is that Opened row, never '
      'a Pressed row too; one it did not name stays its own row', () {
    final rows = gateRows(
      GateLog([
        const GateLogEntry(t: 1000, g: '0xg', k: 'p', i: 4, n: 'Dana'),
        const GateLogEntry(t: 9000, g: '0xg', k: 'o', r: 4),
        const GateLogEntry(t: 20000, g: '0xg', k: 'p', i: 5, n: 'Eli'),
        const GateLogEntry(t: 30000, g: '0xg', k: 'o', z: true),
      ]),
      '0xg',
    );
    expect(rows.map((r) => (r.kind, gateRowDetail(r, l10n))), [
      (GateRowKind.opened, 'Remote or gate button'),
      (GateRowKind.pressed, 'Eli'),
      (GateRowKind.opened, 'Dana'),
    ]);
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
