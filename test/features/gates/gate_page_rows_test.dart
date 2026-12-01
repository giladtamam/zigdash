import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_page_rows.dart';

EngineReport _report(int? gates) =>
    EngineReport.decode(jsonEncode({'engine': '3.10.0', 'gates': ?gates}))!;

void main() {
  group('the History card (ziggate-history.md §2.1)', () {
    test('nothing heard live: hidden', () {
      expect(gateHistoryRowFor(null, reportLive: false), GateHistoryRow.hidden);
      expect(
        gateHistoryRowFor(_report(2), reportLive: false),
        GateHistoryRow.hidden,
        reason: 'a kept report may be an Engine since replaced',
      );
    });

    test('an Engine without the gate log: Update the Engine', () {
      for (final gates in [null, 1]) {
        expect(
          gateHistoryRowFor(_report(gates), reportLive: true).kind,
          GateHistoryKind.updateEngine,
        );
      }
    });

    test('gates: 2 or later: History', () {
      for (final gates in [2, 3]) {
        expect(
          gateHistoryRowFor(_report(gates), reportLive: true).kind,
          GateHistoryKind.history,
        );
      }
    });
  });

  test('both rows are hidden until H2', () {
    // The providers' bodies; H2 replaces them.
    expect(GateNoticeRow.values.first, GateNoticeRow.hidden);
    expect(GateHistoryRow.hidden.kind, GateHistoryKind.hidden);
  });
}
