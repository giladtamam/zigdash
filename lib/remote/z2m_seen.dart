import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;

/// Where [HaZ2mSeen] is kept: the ids of the homes, as a string list.
const haZ2mSeenKey = 'remote.ha_z2m_seen';

/// The Home Assistant homes on which Zigbee2MQTT has been seen
/// (docs/design/plus-all-z2m.md §3): remote control fits those, and not a
/// home whose Zigbee is Home Assistant's own (ZHA). Kept, so the home
/// still fits through the relay or offline; a notifier, so every screen
/// that asks follows the moment it is set.
///
/// Set at Home Assistant setup, and for homes from before by the home's
/// connection at its first `bridge/info` (`mqttManagerProvider`).
class HaZ2mSeen extends Notifier<Set<String>> {
  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null; // nothing kept (a test without preferences)
    }
  }

  @override
  Set<String> build() => {...?_prefs?.getStringList(haZ2mSeenKey)};

  bool has(String connectionId) => state.contains(connectionId);

  Future<void> add(String connectionId) async {
    if (state.contains(connectionId)) return;
    state = {...state, connectionId};
    await _prefs?.setStringList(haZ2mSeenKey, state.toList());
  }

  /// With the home, when it is deleted.
  Future<void> remove(String connectionId) async {
    if (!state.contains(connectionId)) return;
    state = {...state}..remove(connectionId);
    await _prefs?.setStringList(haZ2mSeenKey, state.toList());
  }
}

final haZ2mSeenProvider = NotifierProvider<HaZ2mSeen, Set<String>>(
  HaZ2mSeen.new,
);
