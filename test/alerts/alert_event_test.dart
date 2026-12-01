import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alert_event.dart';
import 'package:zigdash/alerts/alert_push.dart';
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
  });
}
