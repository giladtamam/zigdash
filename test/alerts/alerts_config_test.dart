import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alerts_config.dart';

void main() {
  const phone = AlertPhone(
      id: 'p1', name: 'Galaxy', endpoint: 'https://fcm/x', p256dh: 'k', auth: 'a');
  final config = AlertsConfig(
    connectionId: 'home',
    home: 'My Home',
    base: 'zigbee2mqtt',
    timeZone: 'Asia/Jerusalem',
    vapid: const VapidKeys(publicKey: 'PUB', privateJwk: {'kty': 'EC', 'd': 'D'}),
    phones: const [phone],
    text: const {'leak': '💧 Leak — {name}'},
    alerts: const [
      AlertRule(id: 'a1', kind: AlertKind.leak, devices: [
        AlertDevice(ieee: '0x1', topic: 'zigbee2mqtt/Kitchen', name: 'Kitchen')
      ]),
      AlertRule(id: 'a2', kind: AlertKind.opened, devices: [
        AlertDevice(ieee: '0x2', topic: 'zigbee2mqtt/Door', name: 'Door')
      ], from: '23:00', to: '06:00'),
      AlertRule(id: 'a3', kind: AlertKind.battery, devices: [
        AlertDevice(ieee: '0x3', topic: 'zigbee2mqtt/Bed', name: 'Bed')
      ], threshold: 15),
    ],
  );

  test('the contract round-trips, with what the hub reads', () {
    final j = config.toJson();
    expect(j['version'], 1);
    expect(j['connection'], 'home');
    expect((j['alerts'] as List)[1], containsPair('from', '23:00'));
    expect((j['alerts'] as List)[2], containsPair('threshold', 15));
    expect((j['alerts'] as List)[0], isNot(contains('threshold')));
    final back = AlertsConfig.decode(jsonEncode(j))!;
    expect(back.encode(), config.encode());
    expect(back.alerts[2].kind, AlertKind.battery);
    expect(back.phones.single.endpoint, 'https://fcm/x');
  });

  test('an empty retained payload means alerts are off', () {
    expect(AlertsConfig.decode(''), isNull);
    expect(AlertsConfig.decode('  '), isNull);
    expect(AlertsConfig.decode('not json'), isNull);
  });

  test('phones are added or replaced by id, and removed', () {
    final two = config.withPhone(const AlertPhone(
        id: 'p2', name: 'Pixel', endpoint: 'e2', p256dh: 'k2', auth: 'a2'));
    expect(two.phones.map((p) => p.id), ['p1', 'p2']);
    final replaced = two.withPhone(const AlertPhone(
        id: 'p1', name: 'Galaxy', endpoint: 'new', p256dh: 'k', auth: 'a'));
    expect(replaced.phones.map((p) => p.endpoint), ['e2', 'new']);
    expect(replaced.withoutPhone('p2').phones.map((p) => p.id), ['p1']);
  });

  test("the retained config wins, except this phone's own entry", () {
    // Another phone renamed an alert's device and added itself.
    final retained = AlertsConfig.fromJson(config.toJson()).copyWith(
      phones: [
        const AlertPhone(id: 'p2', name: 'Pixel', endpoint: 'e2', p256dh: 'k2', auth: 'a2'),
        const AlertPhone(id: 'p1', name: 'Galaxy', endpoint: 'stale', p256dh: 'k', auth: 'a'),
      ],
      alerts: [config.alerts.first],
    );
    final merged = config.mergedFrom(retained, myPhoneId: 'p1');
    expect(merged.alerts.length, 1, reason: 'their alerts');
    expect(merged.phones.map((p) => '${p.id}:${p.endpoint}'),
        ['p2:e2', 'p1:https://fcm/x'],
        reason: 'their phones, my own entry as I have it');
  });

  group('v2 alert rules (CO and reading limits)', () {
    const coRule = AlertRule(
      id: 'v2co',
      kind: AlertKind.co,
      devices: [
        AlertDevice(ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO')
      ],
    );
    const limitRule = AlertRule(
      id: 'v2hcho',
      kind: AlertKind.limit,
      devices: [
        AlertDevice(ieee: '0xair', topic: 'zigbee2mqtt/Air sensor', name: 'Air sensor')
      ],
      property: 'formaldehyd',
      reading: 'Formaldehyde',
      direction: LimitDirection.above,
      limit: 0.08,
      unit: 'mg/m³',
    );
    final withV2 = config.copyWith(
      v2Alerts: const [coRule, limitRule],
      v2Text: const {'co': '⚠️ CO — {name}'},
    );

    test('encodeV1 stays strictly v1 so older phones never see or corrupt v2 rules', () {
      final v1 = jsonDecode(withV2.encodeV1()) as Map<String, dynamic>;
      expect(v1.containsKey('v2Alerts'), isFalse);
      expect(v1.containsKey('v2Text'), isFalse);
      final kinds = [for (final a in (v1['alerts'] as List)) (a as Map)['kind']];
      expect(kinds, isNot(contains('co')));
      expect(kinds, isNot(contains('limit')));
      expect(withV2.encode(), withV2.encodeV1());
    });

    test('encodeLocal preserves v1 and v2; encodeV2/decodeV2 round-trips', () {
      final local = AlertsConfig.decode(withV2.encodeLocal())!;
      expect(local.alerts.length, 3);
      expect(local.v2Alerts.length, 2);
      expect(local.v2Alerts[0].kind, AlertKind.co);
      expect(local.v2Alerts[1].limit, 0.08);
      expect(local.v2Alerts[1].direction, LimitDirection.above);
      expect(local.v2Alerts[1].unit, 'mg/m³');
      expect(local.v2Text['co'], '⚠️ CO — {name}');

      final v2Decoded = AlertsConfig.decodeV2(withV2.encodeV2())!;
      expect(v2Decoded.alerts.length, 2);
      expect(v2Decoded.text['co'], '⚠️ CO — {name}');
      // Empty v2Alerts still encodes as retained JSON with alerts: [] so
      // offline phones clear their local copy on reconnect (not '').
      final emptyV2 = jsonDecode(config.encodeV2()) as Map<String, dynamic>;
      expect(emptyV2['version'], 2);
      expect(emptyV2['alerts'], isEmpty);
      expect(AlertsConfig.decodeV2(config.encodeV2())!.alerts, isEmpty);
      expect(AlertsConfig.decodeV2('')!.alerts, isEmpty);
    });

    test('unknown future alert kind returns null instead of corrupting to leak', () {
      expect(AlertRule.fromJson({'id': 'x', 'kind': 'future_kind', 'devices': []}), isNull);
    });

    test('mergedFrom preserves local v2Alerts and v2Text when v1 config updates', () {
      final retainedV1 = AlertsConfig.decode(config.encodeV1())!;
      final merged = withV2.mergedFrom(retainedV1, myPhoneId: 'p1');
      expect(merged.v2Alerts.map((r) => r.id), ['v2co', 'v2hcho']);
      expect(merged.v2Text['co'], '⚠️ CO — {name}');
    });
  });
}
