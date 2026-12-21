// A page socket that closes takes its door with it, whatever the reason:
// a network drop, or Zigbee2MQTT's 4401 (a page that asks for its
// password: a wrong or missing token). The door ends as "no door", what
// waits on it fails at once, and nothing is left waiting on a closed
// socket (docs/design/plus-all-z2m.md §2b).

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/z2m_frontend_client.dart';

class _Socket implements PageSocket {
  final _frames = StreamController<Object?>();
  final sent = <Map<String, Object?>>[];

  @override
  Stream<Object?> get frames => _frames.stream;

  @override
  int? closeCode;

  @override
  void add(String text) => sent.add((jsonDecode(text) as Map).cast<String, Object?>());

  @override
  Future<void> close() async {
    if (!_frames.isClosed) unawaited(_frames.close());
  }

  void toApp(String topic, Object? payload) => _frames.add(jsonEncode({'topic': topic, 'payload': payload}));

  /// Zigbee2MQTT closes it.
  void closedByPage(int code) {
    closeCode = code;
    unawaited(_frames.close());
  }
}

const _info = {
  'version': '2.14.4',
  'config': {
    'mqtt': {'base_topic': 'zigbee2mqtt'},
  },
};

void main() {
  for (final code in [4401, 1006]) {
    test('closed with $code while the door waits: no door, its stream ends, a waiting send fails, '
        'the topic is refused, disconnected once', () async {
      final socket = _Socket();
      final client = Z2mFrontendClient(
        Uri.parse('ws://127.0.0.1:8080/api'),
        'zd-test',
        connector: (_) async => socket,
      );
      var disconnects = 0;
      final refused = <String>[];
      client.onDisconnected = () => disconnects++;
      client.onSubscribeFail = refused.add;
      final connecting = client.connect();
      await pumpEventQueue();
      socket.toApp('bridge/info', _info);
      expect((await connecting)!.state, mc.MqttConnectionState.connected);
      // The hello is out and unanswered.
      expect(socket.sent.single['topic'], PageDoorTopics.inFrame);
      expect(client.doorState, PageDoorState.waiting);
      final states = <PageDoorState>[];
      var ended = false;
      client.doorState$.listen(states.add, onDone: () => ended = true);
      client.subscribe('zigdash/automations/state', mc.MqttQos.atLeastOnce);
      bool? sent;
      unawaited(client.send('zigdash/automations/rules/r1', '{}', retain: true).then((ok) => sent = ok));

      socket.closedByPage(code);
      await pumpEventQueue();
      expect(client.doorState, PageDoorState.noDoor);
      expect(states.last, PageDoorState.noDoor);
      expect(ended, isTrue, reason: 'nothing waits on a closed door');
      expect(sent, isFalse);
      expect(refused, contains('zigdash/automations/state'));
      expect(client.connectionStatus!.state, mc.MqttConnectionState.disconnected);
      expect(disconnects, 1);
      // Nothing more goes out on it, and a late send fails at once.
      final out = socket.sent.length;
      client.rehello();
      expect(await client.send('zigdash/automations/rules/r2', '{}', retain: true), isFalse);
      expect(socket.sent.length, out);
    });
  }

  test('closed with 4401 before bridge/info (the page asks for its password): not authorized, the door cleaned up', () async {
    final socket = _Socket();
    final client = Z2mFrontendClient(
      Uri.parse('ws://127.0.0.1:8080/api'),
      'zd-test',
      connector: (_) async => socket,
    );
    var disconnects = 0;
    client.onDisconnected = () => disconnects++;
    final connecting = client.connect();
    await pumpEventQueue();
    expect(client.doorState, PageDoorState.waiting);
    var ended = false;
    client.doorState$.listen((_) {}, onDone: () => ended = true);
    socket.closedByPage(4401);
    final status = (await connecting)!;
    expect(status.state, mc.MqttConnectionState.faulted);
    expect(status.returnCode, mc.MqttConnectReturnCode.notAuthorized);
    expect(client.doorState, PageDoorState.noDoor);
    await pumpEventQueue();
    expect(ended, isTrue);
    expect(disconnects, 0, reason: 'it never was connected');
  });
}
