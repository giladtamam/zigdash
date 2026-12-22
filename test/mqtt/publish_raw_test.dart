import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/features/share_home/home_share.dart';
import 'package:zigdash/features/share_home/share_home_screen.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';

// docs/design/automation-reliability.md 1.1: a finished payload is sent as
// it is; only a tile's own template fills `{value}`.

/// A connected broker that records the bytes published.
class _Client extends mc.MqttClient {
  _Client() : super.withPort('h', 'c', 1883);
  final sent = <(String, String, bool)>[];
  final _status = mc.MqttClientConnectionStatus();

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    _status.state = mc.MqttConnectionState.connected;
    return Future.value(_status);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;
  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      const Stream.empty();
  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) => null;
  @override
  void unsubscribe(String topic, {expectAcknowledge = false}) {}

  @override
  int publishMessage(String topic, mc.MqttQos qualityOfService, typed.Uint8Buffer data,
      {bool retain = false}) {
    sent.add((topic, utf8.decode(data), retain));
    return 1;
  }
}

void main() {
  late _Client client;
  late MqttManager mgr;

  setUp(() async {
    client = _Client();
    mgr = MqttManager(
      config: const BrokerConfig(id: 'home', host: 'h', port: 1883, protocol: MqttProtocol.tcp),
      password: '',
      clientFactory: (c, id, {host}) => client,
    );
    expect(await mgr.ensureConnected(), isTrue);
  });
  tearDown(() => mgr.dispose());

  test('a payload holding {value} arrives unchanged', () {
    const payload = '{"name":"Battery at {value}%","t":"{value}"}';
    mgr.publishRaw('zigdash/automations/rules/r1', payload, retain: true);
    expect(client.sent.single, ('zigdash/automations/rules/r1', payload, true));
  });

  test("a slider's template still fills {value}", () {
    mgr.publish('home/dimmer/set', '{"brightness":{value}}', 128);
    expect(client.sent.single.$2, '{"brightness":128}');
  });

  test('Hebrew text goes out as UTF-8', () {
    mgr.publishRaw('t', 'סוללה {value}');
    expect(client.sent.single.$2, 'סוללה {value}');
  });

  test('the Engine source MqttHubLink sends equals the asset', () {
    final source = File('hub/zigdash-engine.js').readAsStringSync();
    expect(source, contains('{value} ppm'), reason: 'the alert line this guards');
    MqttHubLink(mgr).publish('zigbee2mqtt/bridge/request/extension/save', source);
    expect(client.sent.single.$2, source);
  });

  group('Share this home', () {
    const invite = HomeInvite(
      name: 'Home',
      host: '192.168.1.2',
      port: 1883,
      protocol: MqttProtocol.tcp,
      code: 'abcdefghjk234567',
    );

    test('the dashboards go out as they are', () {
      const dashboards = '{"panels":[{"template":"{value}"}]}';
      shareDashboards(mgr, invite, dashboards);
      expect(client.sent.single, (invite.dashboardsTopic, dashboards, true));
    });

    test('clearing sends an empty retained payload', () {
      clearSharedDashboards(mgr, invite);
      expect(client.sent.single, (invite.dashboardsTopic, '', true));
    });
  });
}
