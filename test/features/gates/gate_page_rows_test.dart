import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gate_page_rows.dart';

EngineReport _report(int? gates) =>
    EngineReport.decode(jsonEncode({'engine': '3.10.0', 'gates': ?gates}))!;

void main() {
  group('the History card (ziggate-history.md §2.1)', () {
    test('no report: hidden', () {
      expect(gateHistoryRowFor(null, reportLive: false), GateHistoryRow.hidden);
      expect(gateHistoryRowFor(null, reportLive: true), GateHistoryRow.hidden);
    });

    test('an Engine without the gate log, heard live: updateEngine (the row '
        'hidden, the gear says Hub needs an update)', () {
      for (final gates in [null, 1]) {
        expect(
          gateHistoryRowFor(_report(gates), reportLive: true).kind,
          GateHistoryKind.updateEngine,
        );
      }
    });

    test('… only kept (it may be updated since): hidden, never Update', () {
      for (final gates in [null, 1]) {
        expect(
          gateHistoryRowFor(_report(gates), reportLive: false),
          GateHistoryRow.hidden,
        );
      }
    });

    test('gates: 2 or later: History, live or kept (the log comes retained, '
        'also away)', () {
      for (final gates in [2, 3]) {
        for (final live in [true, false]) {
          expect(
            gateHistoryRowFor(_report(gates), reportLive: live).kind,
            GateHistoryKind.history,
          );
        }
      }
    });
  });

  group('the Gate alerts row (§2.2)', () {
    GateNoticeRow row({
      bool available = true,
      int gates = 2,
      bool? inAlerts = true,
      GatePhone? mine,
      bool? wanted,
    }) => gateNoticeRowFor(
      available: available,
      report: _report(gates),
      inAlerts: inAlerts,
      mine: mine,
      alertsId: 'p1',
      wanted: wanted,
    );

    test('no switch on iPhone, nor with an Engine that sends no notices', () {
      expect(row(available: false), GateNoticeRow.hidden);
      expect(row(gates: 1), GateNoticeRow.hidden);
      expect(
        gateNoticeRowFor(
          available: true,
          report: null,
          inAlerts: true,
          mine: null,
          alertsId: 'p1',
        ),
        GateNoticeRow.hidden,
      );
    });

    test("without this phone's Alerts on the Home: Set up alerts", () {
      expect(row(inAlerts: false), GateNoticeRow.setUp);
      expect(row(inAlerts: null), GateNoticeRow.hidden, reason: 'not read');
    });

    test('with it: the phones map says on or off', () {
      expect(row(), GateNoticeRow.off, reason: 'not in the map yet');
      expect(
        row(
          mine: const GatePhone(n: 'Dana', alerts: 'p1', notify: true),
        ),
        GateNoticeRow.on,
      );
      expect(
        row(
          mine: const GatePhone(n: 'Dana', alerts: 'p1'),
        ),
        GateNoticeRow.off,
      );
      expect(
        row(
          mine: const GatePhone(n: 'Dana', alerts: 'old', notify: true),
        ),
        GateNoticeRow.off,
        reason: 'another Alerts id (a reinstall): no notice reaches this one',
      );
    });

    test('the switch\'s own word while its write is on its way', () {
      expect(row(wanted: true), GateNoticeRow.on);
      expect(
        row(mine: const GatePhone(alerts: 'p1', notify: true), wanted: false),
        GateNoticeRow.off,
      );
    });
  });
}
