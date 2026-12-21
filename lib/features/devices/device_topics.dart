/// The device or group a message under [base] reports for: the part after
/// `$base/`, which may itself have a "/" in it. Zigbee2MQTT allows that in a
/// name, to make a tree of topics (its docs: `kitchen/floor_light`), so a
/// slash alone doesn't make a sub-topic (docs/design/slash-names.md §2).
///
/// Null when the topic isn't under `$base/` or nothing comes after it, and
/// for:
/// - the bridge: a first part `bridge` (`bridge`, `bridge/devices`…);
/// - availability: the last of several parts is `availability`;
/// - requests: a part after the first is `set` or `get` (`…/set`, `…/get`,
///   `…/set/<x>`, `…/get/<x>`, and `a/set/b`, which Zigbee2MQTT reads as
///   device `a`, attribute `b`).
String? reportName(String topic, String base) {
  final prefix = '$base/';
  if (!topic.startsWith(prefix) || topic.length == prefix.length) return null;
  final rest = topic.substring(prefix.length);
  final parts = rest.split('/');
  if (parts.first == 'bridge') return null;
  if (parts.length > 1 && parts.last == 'availability') return null;
  for (var i = 1; i < parts.length; i++) {
    if (parts[i] == 'set' || parts[i] == 'get') return null;
  }
  return rest;
}
