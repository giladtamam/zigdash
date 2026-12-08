/// What [MqttManager] needs from the relay connection
/// (relay_mqtt_client.dart), without importing it: that file needs dart:io,
/// and the manager is also built for the web.
abstract interface class RelayLink {
  /// Whether ZigDash Engine on the hub is connected to the relay; null
  /// until known.
  bool? get hubOnline;
  Stream<bool> get hubOnline$;

  /// The time a command is sealed with (ms since the epoch): the hub's
  /// clock once known (docs/design/gate-press.md §3.3); null: the phone's.
  set sealTime(int Function()? now);
}
