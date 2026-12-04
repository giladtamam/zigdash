import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/shelly_home.dart';
import 'package:zigdash/features/gates/shelly_setup.dart';

import 'fake_hub.dart';

void main() {
  test('the Home\'s broker as the manager connects to it', () {
    expect(MqttShellyHome(FakeHub()).broker, (
      server: 'x:1883',
      user: null,
      pass: null,
    ));
  });

  test('zg/<id>/online: kept copy, then live; released on cancel', () async {
    final hub = FakeHub();
    const topic = 'zg/shelly1g4-a0b1c2d3e4f5/online';
    hub.send(topic, 'false', retain: true);
    final heard = <ShellyOnline>[];
    final sub = MqttShellyHome(
      hub,
    ).online('shelly1g4-a0b1c2d3e4f5').listen(heard.add);
    await hub.subscribedOn(topic);
    await pumpEventQueue();
    hub.send(topic, 'true', retain: true);
    await pumpEventQueue();
    expect(heard.map((m) => (m.online, m.kept)), [
      (false, true),
      (true, false),
    ]);
    await sub.cancel();
    expect(hub.refs[topic], 0);
  });
}
