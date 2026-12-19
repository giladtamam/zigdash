import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/devices/device_topics.dart';

void main() {
  group('reportName (slash-names.md §2)', () {
    const base = 'zigbee2mqtt';

    test('a device or group reports on its name, "/" or not', () {
      for (final name in [
        'Desk lamp',
        'kitchen/relay',
        'a/b/c',
        // A first part that only looks like a request or the bridge.
        'set/lamp',
        'get/lamp',
        'bridge_lamp',
        'Bridge/lamp',
        'garden/bridge',
        // A second Zigbee2MQTT whose base sits under this one: its bridge
        // topics get in, and nothing reads them.
        'x/bridge/info',
        // One part: today's listeners take it too.
        'availability',
      ]) {
        expect(reportName('$base/$name', base), name, reason: name);
      }
    });

    test('requests are not reports', () {
      for (final rest in [
        'a/set',
        'a/get',
        'a/set/state',
        'a/get/state',
        // Zigbee2MQTT reads this as device a, attribute b.
        'a/set/b',
        'kitchen/relay/set',
        'kitchen/relay/get',
        'kitchen/relay/set/state',
      ]) {
        expect(reportName('$base/$rest', base), isNull, reason: rest);
      }
    });

    test('availability is not a report', () {
      expect(reportName('$base/kitchen/relay/availability', base), isNull);
      expect(reportName('$base/Desk lamp/availability', base), isNull);
    });

    test("the bridge's own topics are not reports", () {
      for (final rest in [
        'bridge',
        'bridge/devices',
        'bridge/info',
        'bridge/response/x',
      ]) {
        expect(reportName('$base/$rest', base), isNull, reason: rest);
      }
    });

    test('outside the base, or nothing after it', () {
      expect(reportName('$base/', base), isNull);
      expect(reportName(base, base), isNull);
      expect(reportName('other/Desk lamp', base), isNull);
      expect(reportName('${base}x/Desk lamp', base), isNull);
      expect(reportName('zigdash/gate/log', base), isNull);
    });

    test('a base with a "/" in it', () {
      const nested = 'home/z2m';
      expect(reportName('$nested/kitchen/relay', nested), 'kitchen/relay');
      expect(reportName('$nested/kitchen/relay/set', nested), isNull);
      expect(reportName('$nested/bridge/devices', nested), isNull);
      expect(reportName('home/kitchen/relay', nested), isNull);
    });
  });
}
