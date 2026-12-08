import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database/daos/device_registry_dao.dart';
import '../data/database/database.dart';
import '../data/database/tables/panels.dart';
import '../features/devices/device_profile.dart';
import '../features/gates/gate.dart';
import '../features/gates/gate_shortcuts.dart' show gateAppOnly;
import '../features/gates/gate_store.dart'
    show gateOpenUnconfirmed, reloadShared, shortcutGatePrefix;
import '../features/panels/models/panel_config.dart';
import '../features/panels/providers/panel_value_provider.dart'
    show composeTopic;
import 'shortcut_commander.dart';

// What the app and the headless engine share with the native widget, tile
// and control code, in shared preferences (read natively from
// FlutterSharedPreferences with the plugin's "flutter." prefix; see
// ShortcutPrefs.kt).

/// `{"payload", "at", "line", "on"}`: what a device's shortcuts show.
String shortcutStateKey(String connectionId, String ieee) =>
    'shortcut.state.$connectionId.$ieee';

/// `{"connectionId", "ieee", "name"}`: the device a tile slot controls;
/// `"pickedAsGate": true` when it was picked as the device's gate.
String shortcutTileKey(int slot) => 'shortcut.tile.$slot';

/// A device that is a gate, for drawing only (docs/design/gate-press.md
/// §3.5, C8): the gate's own switch key (Gate.ownKey: `state`,
/// `state_<endpoint>` or `trigger`) when a shortcut picked as the gate may
/// press it, [shortcutGateAppOnly] when only the app can (step-by-step with
/// no sensor, or a gate this app can't read). Device Controls, which are
/// never picked as a gate, press only when the device's first switch is
/// that key. One key per device: the app writes the Home's from its gate
/// list, the headless engine its device's after a gate outcome, so the two
/// never rewrite each other's entries. It never lets anything press: the
/// hub's list decides that at each tap.
String shortcutGateKey(String connectionId, String ieee) =>
    '${shortcutGatePrefix(connectionId)}${normalizeIeee(ieee)}';
const shortcutGateAppOnly = 'app';

/// Whether a shortcut picked for a device whose [shortcutGateKey] is
/// [value] is picked as its gate.
bool shortcutGatePickable(String? value) =>
    value != null && value != shortcutGateAppOnly;

/// [shortcutGateKey]'s value for [entry] (a gate), with this phone's
/// [openUnconfirmed] gates.
String shortcutGateValue(GateEntry entry, Map<String, int> openUnconfirmed) {
  final gate = entry.gate;
  if (gate == null ||
      gateAppOnly(
        gate,
        openUnconfirmed: gateOpenUnconfirmed(openUnconfirmed, entry),
      )) {
    return shortcutGateAppOnly;
  }
  return gate.ownKey;
}

/// Writes [shortcutGateKey] for each of the Home's gates and drops it for
/// devices that are no longer one. A suspect list (every device may be a
/// gate) changes nothing.
/// Bumped whenever [syncShortcutGates] changed which devices are gates:
/// the iOS widgets' data is shared again (ios_widgets.dart leaves gates out).
final shortcutGatesChanged = ValueNotifier<int>(0);

Future<void> syncShortcutGates(
  SharedPreferences prefs,
  String connectionId,
  HomeGates gates,
  Map<String, int> openUnconfirmed,
) async {
  if (gates.suspect) return;
  // The headless engine writes these too.
  await reloadShared(prefs);
  final want = {
    for (final e in gates.gates)
      shortcutGateKey(connectionId, e.ieee): shortcutGateValue(
        e,
        openUnconfirmed,
      ),
  };
  final prefix = shortcutGatePrefix(connectionId);
  var changed = false;
  for (final key in prefs.getKeys().toList()) {
    if (key.startsWith(prefix) && !want.containsKey(key)) {
      await prefs.remove(key);
      changed = true;
    }
  }
  for (final e in want.entries) {
    if (prefs.getString(e.key) != e.value) {
      changed = changed || !prefs.containsKey(e.key);
      await prefs.setString(e.key, e.value);
    }
  }
  if (changed) shortcutGatesChanged.value++;
}

/// The [shortcutGateKey] value of [ieee], re-read: null when it is not
/// known as a gate.
String? shortcutGateOf(
  SharedPreferences prefs,
  String connectionId,
  String ieee,
) => prefs.getString(shortcutGateKey(connectionId, ieee));

/// The devices offered to Android's Device Controls, a JSON list of
/// [encodeControl] maps.
const shortcutControlsKey = 'shortcut.controls';

/// One device for Device Controls. [kind] picks its control: `switch`
/// (on/off), `dimmer` (on/off and brightness), `cover` (position, or open
/// and close without [position]) or `sensor` (its reading only).
Map<String, Object?> encodeControl(
        {required String connectionId,
        required String home,
        required String ieee,
        required String name,
        required DeviceProfile profile}) {
  final cover = profile.deviceClass == DeviceClass.cover;
  final kind = cover
      ? 'cover'
      : profile.switches.isEmpty
          ? 'sensor'
          : profile.brightness != null
              ? 'dimmer'
              : 'switch';
  return {
    'connectionId': connectionId,
    'home': home,
    'ieee': ieee,
    'name': name,
    'class': profile.deviceClass.name,
    'kind': kind,
    if (cover && profile.position != null) 'position': true,
    // What its "on" switches: a gate's control presses only on its own
    // switch (C8).
    if (profile.switches.isNotEmpty) 'switch': profile.switches.first.property,
  };
}

/// The scenes offered to the scene widget's picker, a JSON list of
/// `{"connectionId", "home", "sceneId", "name"}`, per Home in the app's
/// order.
const shortcutScenesKey = 'shortcut.scenes';

/// The groups offered to the group widget's picker: one per dashboard
/// section (tiles outside a section form one named after the dashboard), a
/// JSON list of `{"connectionId", "id", "home", "dashboard", "name",
/// "ieees", "scenes"}` with at most [groupDevices] devices and [groupScenes]
/// scenes. "id" is [groupIdOf].
const shortcutGroupsKey = 'shortcut.groups';

/// A group's id in [shortcutGroupsKey]: its section's id, or the dashboard's
/// for the tiles outside a section.
String groupIdOf({required String dashboardId, String? sectionId}) =>
    sectionId ?? 'dashboard:$dashboardId';
const groupDevices = 5;
const groupScenes = 3;

/// The native side's words, in the app's language.
const shortcutStringsKey = 'shortcut.strings';

/// [cover]: a shutter, whose tile opens the slider pop-up instead of
/// toggling; [position]: it can be set to a position; [deviceClass]: picks
/// the tile's icon (a shutter, a bulb, a plug).
String encodeTileAssignment(
        {required String connectionId,
        required String ieee,
        required String name,
        bool cover = false,
        bool position = false,
        String? deviceClass,
        bool pickedAsGate = false}) =>
    jsonEncode({
      'connectionId': connectionId,
      'ieee': ieee,
      'name': name,
      if (deviceClass != null) 'class': deviceClass,
      if (cover) 'cover': true,
      if (position) 'position': true,
      if (pickedAsGate) 'pickedAsGate': true,
    });

/// The device [ieee] in [connectionId], from its dashboard tile (which
/// follows renames), or null when it has no device tile. Read-only.
Future<ShortcutDevice?> resolveShortcutDevice(
    AppDatabase db, String connectionId, String ieee) async {
  for (final (panel, prefix)
      in await DeviceRegistryDao(db).tilesOfHome(connectionId)) {
    if (panel.deviceIeee != ieee || panel.type != PanelType.device) continue;
    final config = PanelConfig.decode(panel.type, panel.config);
    if (config is! DeviceTileConfig) continue;
    final effective = panel.topicPrefixOverride ?? prefix;
    return ShortcutDevice(
      ieee: ieee,
      name: panel.name,
      publishTopic: composeTopic(effective, panel.topic),
      subscribeTopic:
          composeTopic(effective, panel.subscribeTopic ?? panel.topic),
      profile: config.profile,
    );
  }
  return null;
}
