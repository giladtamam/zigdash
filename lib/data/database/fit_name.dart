/// The longest name the tables take (`withLength(min: 1, max: 64)`): a
/// longer one, or an empty one, is refused and takes the whole save down with it.
const maxNameLength = 64;

/// [name] cut to what the tables take. Device names come from Zigbee2MQTT,
/// where they have no limit.
String fitName(String name, {int max = maxNameLength}) {
  if (name.isEmpty) return '?';
  if (name.length <= max) return name;
  var end = max - 1;
  // Never half of an emoji.
  if (name.codeUnitAt(end - 1) & 0xFC00 == 0xD800) end--;
  return '${name.substring(0, end).trimRight()}…';
}
