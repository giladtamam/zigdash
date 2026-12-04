import '../../mqtt/mqtt_manager.dart';
import 'shelly_setup.dart';

/// [ShellyHome] on the Home's live MQTT connection.
class MqttShellyHome implements ShellyHome {
  MqttShellyHome(this._mgr);

  final MqttManager _mgr;

  @override
  ShellyBroker? get broker => shellyBrokerOf(_mgr.config, _mgr.password);

  @override
  Stream<ShellyOnline> online(String id) {
    final topic = '$shellyTopicBase/$id/online';
    return Stream.multi((c) {
      final sub = _mgr
          .subscribe(topic)
          .listen(
            (m) => c.add((
              online: m.payload.trim() == 'true',
              kept: m.retained,
              at: m.receivedAt,
            )),
          );
      c.onCancel = () {
        _mgr.unsubscribe(topic);
        return sub.cancel();
      };
    });
  }
}
