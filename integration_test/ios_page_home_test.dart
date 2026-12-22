// iOS 3.21.1 Check C: a page home's link (Zigbee2MQTT's page, no broker
// details) on the iPhone's own runtime: the page client over a real
// WebSocket on the loopback, the Engine's door open, a rule written through
// it and read back. The same path History, automations and Remote use.
//
//   tool/flutter test integration_test/ios_page_home_test.dart -d <simulator> \
//     --flavor appstore --dart-define=ZIGDASH_FLAVOR=appstore
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';

import '../test/mqtt/fake_z2m_page.dart';

const _rule = 'zigdash/automations/rules/r1';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('page home over a real socket: door open, a rule written and read back', (t) async {
    await t.runAsync(() async {
      final page = FakeZ2mPage();
      page.extensions[engineExtensionName] = doorEngineSource('3.21.0');
      page.restart();
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      page.brokerWrite(_rule, '{"name":"lamp"}');
      final server = await page.serve();
      final client = Z2mFrontendClient(Uri.parse('ws://127.0.0.1:${server.port}/api'), 'zd-ios')
        ..connectTimeoutPeriod = 4000;
      final opened = client.doorState$.firstWhere((s) => s == PageDoorState.open);
      final got = <String, String>{};
      client.updates!.listen((events) {
        for (final e in events) {
          got[e.topic] = utf8.decode((e.payload as mc.MqttPublishMessage).payload.message);
        }
      });
      await client.connect();
      await opened.timeout(const Duration(seconds: 3));
      expect(client.engineVersion, '3.21.0');
      expect(await client.send(_rule, '{"name":"lamp 2"}', retain: true), isTrue);
      expect(page.broker[_rule], '{"name":"lamp 2"}');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(got[_rule], '{"name":"lamp 2"}');
      expect(got.containsKey('zigbee2mqtt/bridge/info'), isTrue);
      // ignore: avoid_print
      print('IOS[page] door open, engine ${client.engineVersion}, ${got.length} topics');
      client.disconnect();
      await server.close(force: true);
    });
  });
}
