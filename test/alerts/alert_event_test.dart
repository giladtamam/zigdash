import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/alerts/alerts_providers.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/l10n/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('an event from the hub is read and worded', () {
    final e = AlertEvent.decode(
        '{"v":1,"kind":"leak","connection":"home","device":"0x1","name":"Kitchen sensor",'
        '"home":"My Home","cleared":false,"value":null,"at":"2026-10-10T20:13:57.000Z"}')!;
    expect(e.connectionId, 'home');
    expect(e.urgent, isTrue);
    expect(e.text(l10n), '💧 Leak — Kitchen sensor (My Home)');
    expect(e.text(l10n, oneHome: true), '💧 Leak — Kitchen sensor');
    expect(e.at.toUtc().hour, 20);
  });

  test('cleared, opened, battery and test texts', () {
    AlertEvent ev(String kind, {bool cleared = false, num? value}) => AlertEvent(
        kind: kind, connectionId: 'home', device: '0x1', name: 'X', home: '',
        cleared: cleared, value: value, at: DateTime(2026));
    expect(ev('leak', cleared: true).text(l10n), '✅ X is dry again');
    expect(ev('leak', cleared: true).urgent, isFalse);
    expect(ev('smoke').text(l10n), '🔥 Smoke — X');
    expect(ev('opened').text(l10n), '🚪 X opened');
    expect(ev('battery', value: 12).text(l10n), '🔋 Battery low — X, 12%');
    expect(ev('test').text(l10n), 'ZigDash test alert');
  });

  test('rubbish is rejected', () {
    expect(AlertEvent.decode('nope'), isNull);
    expect(AlertEvent.decode('[1]'), isNull);
  });

  group('gate notices (ziggate-history.md §2.2)', () {
    final notice = (jsonDecode(
      File('test/fixtures/gate_contract.json').readAsStringSync(),
    ) as Map)['example']['notice'] as Map;

    test("the Engine's notice decodes, with who opened it", () {
      final e = AlertEvent.decode(jsonEncode(notice))!;
      expect(e.kind, 'gateOpened');
      expect(e.isGate, isTrue);
      expect(e.urgent, isFalse);
      expect(e.by, 'Dana');
      expect(e.device, '0xgate');
      expect(e.connectionId, 'c1');
      expect(e.text(l10n, oneHome: true), '🚪 Gate opened by Dana');
      expect(e.toJson()['by'], 'Dana');
    });

    test('each kind reads its own way; no name: "a phone"', () {
      AlertEvent ev(String kind, {String? by}) => AlertEvent(
          kind: kind, connectionId: 'c1', device: '0xgate', name: 'Gate',
          home: 'Home', cleared: false, at: DateTime(2026), by: by);
      expect(ev('gateOpened', by: 'Eli').text(l10n, oneHome: true),
          '🚪 Gate opened by Eli');
      expect(ev('gateOpened').text(l10n, oneHome: true),
          '🚪 Gate opened by a phone');
      expect(ev('gatePressed', by: 'Eli').text(l10n, oneHome: true),
          '🚪 Gate pressed by Eli');
      expect(ev('gateLeftOpen').text(l10n), '🚪 Gate left open (Home)');
      final kinds = (jsonDecode(
        File('test/fixtures/gate_contract.json').readAsStringSync(),
      ) as Map)['notice_kinds'] as List;
      expect(AlertEvent.gateKinds, unorderedEquals(kinds));
      for (final k in kinds) {
        expect(ev(k as String, by: 'Eli').text(l10n), isNot('Gate'));
      }
    });

    test('by: null or empty reads as none', () {
      final j = {...notice, 'by': null};
      expect(AlertEvent.decode(jsonEncode(j))!.by, isNull);
      expect(AlertEvent.decode(jsonEncode({...notice, 'by': ''}))!.by, isNull);
    });
  });

  group('the tap payload', () {
    test('a fourth part, the kind, round trips', () {
      final e = AlertEvent(kind: 'gateLeftOpen', connectionId: 'c1',
          device: '0xgate', name: 'Gate', home: 'Home', cleared: false,
          at: DateTime(2026));
      final t = AlertTap.parse(AlertTap.payload('mine', e))!;
      expect((t.connectionId, t.ieee, t.home, t.kind),
          ('mine', '0xgate', 'Home', 'gateLeftOpen'));
    });

    test("an older notification's three parts still open its device", () {
      final t = AlertTap.parse('c1|0x1|My Home')!;
      expect((t.connectionId, t.ieee, t.home, t.kind),
          ('c1', '0x1', 'My Home', null));
      expect(AlertTap.parse('c1|'), isA<AlertTap>());
      expect(AlertTap.parse('|0x1|Home|leak'), isNull);
      expect(AlertTap.parse(''), isNull);
    });

    test("a Home's name with a bar in it stays whole", () {
      final t = AlertTap.parse('c1|0x1|Home | Beach|gateOpened')!;
      expect((t.home, t.kind), ('Home | Beach', 'gateOpened'));
    });

    test("an ownership move's fields ride in its kind segment (people P19)", () {
      final e = AlertEvent(kind: 'peopleOwnerMove', connectionId: 'c1', device: null,
          name: '', home: 'Home | Beach', cleared: false, at: DateTime(2026),
          masked: '+97250****123', effective: DateTime.fromMillisecondsSinceEpoch(1765281600000));
      final payload = AlertTap.payload('mine', e);
      expect(payload, 'mine||Home | Beach|peopleOwnerMove;+97250****123;1765281600000');
      final t = AlertTap.parse(payload)!;
      expect((t.connectionId, t.ieee, t.home, t.kind, t.masked, t.effective),
          ('mine', null, 'Home | Beach', 'peopleOwnerMove', '+97250****123', 1765281600000));
      final phone = AlertTap.parse('mine||Home|peopleOwnerPhone;;1765281600000')!;
      expect((phone.kind, phone.masked, phone.effective), ('peopleOwnerPhone', null, 1765281600000));
      final gate = AlertTap.parse('c1|0x1|Home|gateOpened')!;
      expect((gate.kind, gate.masked, gate.effective), ('gateOpened', null, null));
      // Out of DateTime's range: no date carried, never a throw later.
      expect(AlertTap.parse('mine||Home|peopleOwnerMove;;8640000000000001')!.effective, isNull);
      expect(AlertTap.parse('mine||Home|peopleOwnerMove;;99999999999999999999')!.effective, isNull);
    });
  });

  test('an effective that is not a date in range drops the notice', () {
    String raw(String effective) =>
        '{"v":1,"kind":"peopleOwnerMove","connection":"c1","home":"Home","at":"2026-12-05T10:00:00.000Z",'
        '"masked":"+97250****123","effective":$effective}';
    for (final bad in ['8640000000000001', '-8640000000000001', '1765281600000.5', '1e400', '"1765281600000"', 'true']) {
      expect(AlertEvent.decode(raw(bad)), isNull, reason: bad);
    }
    expect(AlertEvent.decode(raw('8640000000000000'))!.effective!.millisecondsSinceEpoch, 8640000000000000);
    expect(AlertEvent.decode(raw('null'))!.effective, isNull, reason: 'none: kept');
  });

  group('People notices (people P19)', () {
    final effective = DateTime(2026, 12, 9, 12).millisecondsSinceEpoch;
    AlertEvent people(Map<String, Object?> fields) => AlertEvent.decode(jsonEncode({
          'v': 1, 'connection': 'c1', 'home': 'Home', 'device': null,
          'name': null, 'cleared': false, 'value': null,
          'at': '2026-12-05T10:00:00.000Z', ...fields,
        }))!;

    setUpAll(() => initializeDateFormatting('en'));

    test('a press by a person, by name or via People', () {
      final named = people({'kind': 'gateOpenedByPerson', 'device': '0xgate', 'name': 'Gate', 'by': 'Noa', 'via': 'people'});
      expect(named.text(l10n, oneHome: true), '🚪 Gate opened by Noa');
      expect(named.text(l10n), '🚪 Gate opened by Noa (Home)');
      final anon = people({'kind': 'gateOpenedByPerson', 'device': '0xgate', 'name': 'Gate', 'by': null});
      expect(anon.text(l10n, oneHome: true), '🚪 Gate opened via People');
    });

    test('a limit reached', () {
      expect(people({'kind': 'peopleCapReached', 'device': '0xgate', 'name': 'Gate'}).text(l10n, oneHome: true),
          '🚪 Gate: People limit reached');
    });

    test('the digest tells the first of presses, limits and state answers', () {
      String digest(List<Map<String, Object?>> gates, int answers) =>
          people({'kind': 'peopleDigest', 'gates': gates, 'stateAnswers': answers}).text(l10n, oneHome: true);
      expect(
          digest([
            {'device': '0x1', 'name': 'Gate', 'presses': 3, 'capHits': 2},
            {'device': '0x2', 'name': 'Back', 'presses': 1, 'capHits': 0},
          ], 5),
          'Today: 4 presses by People');
      expect(digest([{'device': '0x1', 'name': 'Gate', 'presses': 0, 'capHits': 2}], 5),
          'Today: People limit reached 2 times');
      expect(digest([], 5), 'Today: gate state asked 5 times');
      final e = people({'kind': 'peopleDigest', 'gates': [{'device': '0x1', 'name': 'Gate', 'presses': 1, 'capHits': 0}], 'stateAnswers': 2});
      expect((e.gates.single.name, e.gates.single.presses, e.stateAnswers), ('Gate', 1, 2));
    });

    test('an ownership move, an owner phone and a cancel', () {
      final move = people({'kind': 'peopleOwnerMove', 'masked': '+97250****123', 'effective': effective});
      expect((move.masked, move.effective), ('+97250****123', DateTime.fromMillisecondsSinceEpoch(effective)));
      expect(move.text(l10n, oneHome: true), 'Ownership moving to \u2066+97250****123\u2069 on Dec 9');
      expect(move.text(l10n), 'Ownership moving to \u2066+97250****123\u2069 on Dec 9 (Home)');
      expect(people({'kind': 'peopleOwnerPhone', 'effective': effective}).text(l10n, oneHome: true),
          'A new owner phone on Dec 9');
      expect(people({'kind': 'peopleMoveCancelled', 'masked': '+97250****123', 'effective': effective}).text(l10n, oneHome: true),
          'Ownership move cancelled');
    });

    test("a move's contact only in the Engine's shape; else the line without one", () {
      for (final ok in ['+97250****123', '****', '972****1234', '+1****', 'n***@g***.com', '****@****.co-il']) {
        expect(people({'kind': 'peopleOwnerMove', 'masked': ok, 'effective': effective}).text(l10n, oneHome: true),
            'Ownership moving to \u2066$ok\u2069 on Dec 9', reason: ok);
      }
      for (final bad in [
        'Call +1 555 0100 now', '+97250***123', '+9725012****123', '+97250****12345', '+97250****123;1', 'a****',
        // Never a whole address, nor one half masked.
        'noa@gmail.com', 'n***@gmail.com', 'noa@g***.com', 'n***@g***.com.evil', 'N***@g***.com', 'n**@g***.com',
      ]) {
        final e = people({'kind': 'peopleOwnerMove', 'masked': bad, 'effective': effective});
        expect(e.masked, isNull, reason: 'not decoded: $bad');
        expect(e.text(l10n, oneHome: true), "The home's owner changes on Dec 9", reason: bad);
        // Built from a tap's fields, as the move screen does.
        final built = AlertEvent(kind: 'peopleOwnerMove', connectionId: 'c1', device: null, name: '', home: '',
            cleared: false, at: DateTime(2026, 12, 5), masked: bad, effective: DateTime.fromMillisecondsSinceEpoch(effective));
        expect(built.text(l10n, oneHome: true), "The home's owner changes on Dec 9", reason: bad);
      }
      expect(people({'kind': 'peopleOwnerMove', 'effective': effective}).text(l10n, oneHome: true),
          "The home's owner changes on Dec 9", reason: 'no masked: no "?"');
      expect(people({'kind': 'peopleOwnerMove'}).text(l10n, oneHome: true), "The home's owner changes soon");
    });

    test('none of them rings', () {
      for (final kind in AlertEvent.peopleKinds) {
        expect(people({'kind': kind}).urgent, isFalse, reason: kind);
      }
    });
  });

  group('notification ids (people P19)', () {
    AlertEvent ev(String kind, {int? effective, String? device, DateTime? at}) => AlertEvent(
        kind: kind, connectionId: 'c1', device: device, name: '', home: 'Home',
        cleared: false, at: at ?? DateTime(2026, 12, 5),
        masked: '+97250****123',
        effective: effective == null ? null : DateTime.fromMillisecondsSinceEpoch(effective));
    const first = 1765000000000, second = 1765600000000;

    test('a cancel replaces only its own move', () {
      final move1 = AlertPush.notificationId('c1', ev('peopleOwnerMove', effective: first));
      final move2 = AlertPush.notificationId('c1', ev('peopleOwnerMove', effective: second));
      final phone = AlertPush.notificationId('c1', ev('peopleOwnerPhone', effective: second));
      final cancel1 = AlertPush.notificationId('c1', ev('peopleMoveCancelled', effective: first, at: DateTime(2026, 12, 6)));
      expect(move1, isNot(move2));
      expect(cancel1, move1);
      expect(cancel1, isNot(move2));
      expect(phone, move2); // the same move, told as an owner phone
      expect(AlertPush.notificationId('c2', ev('peopleOwnerMove', effective: first)), isNot(move1));
      expect(move1, greaterThanOrEqualTo(0));
    });

    test("a move's id is the same in every run (not Object.hash's seed)", () {
      // FNV-1a of 'move|c1|1765281600000', fixed: no seed.
      expect(AlertPush.notificationId('c1', ev('peopleMoveCancelled', effective: 1765281600000)), 1770104844);
    });

    test('device alerts use deterministic stable ids across kind/property/direction', () {
      final gate1 = AlertPush.notificationId('c1', ev('gateOpened', device: '0xgate'));
      final gate2 = AlertPush.notificationId('c1', ev('gateOpened', device: '0xgate'));
      expect(gate1, gate2);
      expect(gate1, greaterThanOrEqualTo(0));

      final coOn = AlertPush.notificationId(
          'c1',
          AlertEvent(
              kind: 'co', connectionId: 'c1', device: '0xco', name: 'CO',
              home: 'Home', cleared: false, at: DateTime(2026, 12, 21)));
      final coOff = AlertPush.notificationId(
          'c1',
          AlertEvent(
              kind: 'co', connectionId: 'c1', device: '0xco', name: 'CO',
              home: 'Home', cleared: true, at: DateTime(2026, 12, 21, 1)));
      final coBat = AlertPush.notificationId(
          'c1',
          AlertEvent(
              kind: 'battery', connectionId: 'c1', device: '0xco', name: 'CO',
              home: 'Home', cleared: false, value: 15, at: DateTime(2026, 12, 21)));
      expect(coOff, coOn, reason: 'CO clear replaces CO alarm');
      expect(coBat, isNot(coOn), reason: 'battery never clobbers CO alarm');

      final voc = AlertPush.notificationId(
          'c1',
          AlertEvent(
              kind: 'limit', connectionId: 'c1', device: '0xair', name: 'Air',
              home: 'Home', cleared: false, value: 60, property: 'voc',
              direction: 'above', limit: 50, unit: 'ppb', at: DateTime(2026, 12, 21)));
      final pm25 = AlertPush.notificationId(
          'c1',
          AlertEvent(
              kind: 'limit', connectionId: 'c1', device: '0xair', name: 'Air',
              home: 'Home', cleared: false, value: 40, property: 'pm25',
              direction: 'above', limit: 35, unit: 'µg/m³', at: DateTime(2026, 12, 21)));
      expect(voc, isNot(pm25), reason: 'two limits on one sensor keep distinct ids');

      final at = DateTime(2026, 12, 5, 20);
      expect(AlertPush.notificationId('c1', ev('peopleDigest', at: at)), at.millisecondsSinceEpoch ~/ 1000);
    });
  });

  group('CO and reading-limit events', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final de = lookupAppLocalizations(const Locale('de'));
    final he = lookupAppLocalizations(const Locale('he'));

    test('number and unit formatting preserves 3-decimal precision without trailing zeros', () {
      expect(formatAlertNumber(0), '0');
      expect(formatAlertNumber(50.0), '50');
      expect(formatAlertNumber(16.5), '16.5');
      expect(formatAlertNumber(0.08), '0.08');
      expect(formatAlertValue(0.08, 'mg/m³'), '0.08 mg/m³');
      expect(formatAlertValue(18, '°C'), '18°C');
      expect(formatAlertValue(70, '%'), '70%');
      expect(formatAlertValue(62, 'ppb'), '62 ppb');
      expect(formatAlertNumber(16.5, comma: true), '16,5');
      expect(formatAlertNumber(50, comma: true), '50');
      expect(formatAlertValue(0.08, 'mg/m³', comma: true), '0,08 mg/m³');
      expect(usesCommaDecimal('de'), isTrue);
      expect(usesCommaDecimal('pt_BR'), isTrue);
      expect(usesCommaDecimal('en'), isFalse);
      expect(usesCommaDecimal('he'), isFalse);
    });

    test('CO event urgency and English/German text', () {
      final on = AlertEvent.decode(
          '{"v":1,"kind":"co","connection":"c1","device":"0xco","name":"Flur CO","home":"Zuhause","cleared":false,"value":45,"at":"2026-12-21T12:00:00Z"}')!;
      final off = AlertEvent.decode(
          '{"v":1,"kind":"co","connection":"c1","device":"0xco","name":"Flur CO","home":"Zuhause","cleared":true,"value":0,"at":"2026-12-21T12:05:00Z"}')!;
      expect(on.urgent, isTrue);
      expect(off.urgent, isFalse);
      expect(on.text(de, oneHome: true), '⚠️ Kohlenmonoxid — Flur CO, \u206645\u2069 ppm');
      expect(off.text(de, oneHome: true), '✅ Kein Kohlenmonoxid mehr bei Flur CO');
      expect(on.text(en, oneHome: true), '⚠️ Carbon monoxide — Flur CO, \u206645\u2069 ppm');
    });

    test('limit event urgency, German formaldehyde precision, and Hebrew LTR wrapping', () {
      final hcho = AlertEvent.decode(
          '{"v":1,"kind":"limit","connection":"c1","device":"0xair","name":"Luftsensor","home":"Zuhause","cleared":false,"value":0.09,"property":"formaldehyd","reading":"Formaldehyd","direction":"above","limit":0.08,"unit":"mg/m³","at":"2026-12-21T12:00:00Z"}')!;
      expect(hcho.urgent, isFalse);
      expect(hcho.text(de, oneHome: true),
          '📈 Luftsensor — Formaldehyd \u20660,09 mg/m³\u2069 (über \u20660,08 mg/m³\u2069)');
      expect(hcho.text(en, oneHome: true),
          '📈 Luftsensor — Formaldehyde \u20660.09 mg/m³\u2069 (above \u20660.08 mg/m³\u2069)');
      expect(hcho.text(he, oneHome: true), contains('\u20660.09 mg/m³\u2069'));
      expect(hcho.text(he, oneHome: true), contains('\u20660.08 mg/m³\u2069'));
    });

    test('judgeAlertsHub covers every readiness state in top-to-bottom order', () {
      EngineReport rep({int alerts = 2, String? runner = 'engine'}) => EngineReport(
          version: '3.20.0', runningOn: 'hub', rulesLoaded: 0,
          rulesUnknown: const [], stoppedSelf: false, at: DateTime(2026, 12, 21),
          alerts: alerts, alertsRunner: runner);

      expect(judgeAlertsHub(null, true), AlertsHubReadiness.checking);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.checking), true),
          AlertsHubReadiness.checking);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.needsBroker), null),
          AlertsHubReadiness.hubNotReady);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.demo), null),
          AlertsHubReadiness.hubNotReady);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.running, connected: true, away: true, report: rep()), true),
          AlertsHubReadiness.away);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.running, connected: false), true),
          AlertsHubReadiness.offline);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.running, connected: true, report: rep(alerts: 2, runner: 'engine')), true),
          AlertsHubReadiness.ready);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.running, connected: true, report: rep(alerts: 2, runner: 'starting')), true),
          AlertsHubReadiness.ready);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.stoppedSelf, connected: true, report: rep(alerts: 2, runner: 'engine')), true),
          AlertsHubReadiness.ready);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.running, connected: true, report: rep(alerts: 0, runner: null)), true),
          AlertsHubReadiness.needsHubUpdate);
      expect(judgeAlertsHub(EngineView(phase: HubEnginePhase.running, connected: true, report: rep(alerts: 2, runner: 'node_red')), true),
          AlertsHubReadiness.nodeRedRunning);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.notInstalled, connected: true), true),
          AlertsHubReadiness.nodeRedRunning);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.paused, connected: true), true),
          AlertsHubReadiness.paused);
      expect(judgeAlertsHub(const EngineView(phase: HubEnginePhase.notInstalled, connected: true), false),
          AlertsHubReadiness.hubNotReady);
    });
  });
}
