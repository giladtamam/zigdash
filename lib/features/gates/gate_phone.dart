/// This phone as the gate history names it (ziggate-history.md §1, §2.2):
/// its name, which every press carries as `n` (Settings › This phone's
/// name; the phone's model until one is typed), and how a press came, its
/// `h`. Both are the phone's word, passive fields on the press: the hub
/// logs them and never decides anything by them.
library;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The name typed in Settings; empty or missing: the model.
const gatePhoneNameKey = 'gate.phone.name';

/// The phone's own name (Android's device name, "Galaxy S24 FE", else
/// its model; an iPhone's model), read once at app start
/// ([rememberGatePhoneModel]), so a press reads it without waiting (the
/// headless engine too).
const gatePhoneModelKey = 'gate.phone.model';

/// The hub keeps at most this many characters of a name
/// (gate_contract.json limits.name).
const gatePhoneNameMax = 24;

/// How a press came, as the hub logs it (gate_contract.json `how`).
enum GateHow { app, widget, qs, nfc, shortcut, controls, car }

/// The `h` of a press from the headless engine's surface [from] (the
/// native side's word: `widget`, `qs`, `nfc`, `controls`); null for one
/// the contract has no word for, which then sends no `h`.
GateHow? gateHowOf(String from) =>
    GateHow.values.where((h) => h.name == from).firstOrNull;

/// This phone's name for its presses: the one typed in Settings, else its
/// model; null before the model was first read.
String? gatePhoneName(SharedPreferences prefs) {
  final typed = prefs.getString(gatePhoneNameKey)?.trim();
  if (typed != null && typed.isNotEmpty) return typed;
  final model = prefs.getString(gatePhoneModelKey)?.trim();
  return model == null || model.isEmpty ? null : model;
}

/// Keeps [name] as this phone's name (trimmed, at most
/// [gatePhoneNameMax] characters); an empty one goes back to the model.
Future<void> setGatePhoneName(SharedPreferences prefs, String name) async {
  final n = gatePhoneNameClean(name);
  if (n.isEmpty) {
    await prefs.remove(gatePhoneNameKey);
  } else {
    await prefs.setString(gatePhoneNameKey, n);
  }
}

/// [name] as it is kept and sent, cleaned exactly as the hub keeps it
/// (gates.js gateName): no control characters, trimmed, at most
/// [gatePhoneNameMax] UTF-16 units, never half a surrogate pair. So the
/// phones map's copy equals this phone's, and a sync never chases it.
String gatePhoneNameClean(String name) {
  var n = name.replaceAll(_controls, '').trim();
  if (n.length > gatePhoneNameMax) {
    n = n.substring(0, gatePhoneNameMax);
    final last = n.codeUnitAt(n.length - 1);
    if (last >= 0xd800 && last <= 0xdbff) n = n.substring(0, n.length - 1);
    n = n.trim();
  }
  return n;
}

final _controls = RegExp('[\u0000-\u001f\u007f-\u009f\u2028\u2029]');

/// Reads the phone's own name at every app start and keeps it
/// ([gatePhoneModelKey]), so a renamed phone, or one restored from another
/// phone's backup, carries its own. A failed read keeps what was kept. A
/// name typed in Settings is another key and always wins.
/// [read] stands in for the platform (tests).
Future<void> rememberGatePhoneModel(
  SharedPreferences prefs, {
  Future<String?> Function() read = phoneDefaultName,
}) async {
  final model = (await read())?.trim();
  if (model == null || model.isEmpty) return;
  final clean = gatePhoneNameClean(model);
  if (clean.isEmpty || prefs.getString(gatePhoneModelKey) == clean) return;
  await prefs.setString(gatePhoneModelKey, clean);
}

/// "Galaxy S24 FE", "iPhone 15 Pro"; null when it can't be read.
Future<String?> phoneDefaultName() async {
  try {
    if (kIsWeb) return null;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final a = await DeviceInfoPlugin().androidInfo;
        return androidPhoneName(deviceName: a.name, model: a.model);
      case TargetPlatform.iOS:
        final i = await DeviceInfoPlugin().iosInfo;
        return i.modelName.isNotEmpty ? i.modelName : 'iPhone';
      default:
        return null;
    }
  } catch (_) {
    return null;
  }
}

/// An Android phone's default name: its device name as Settings › About
/// phone shows it (Settings.Global DEVICE_NAME, "Galaxy S24 FE" on a
/// Samsung, where the model reads "SM-S721B"), else its model.
String? androidPhoneName({required String deviceName, required String model}) {
  final name = deviceName.trim();
  if (name.isNotEmpty) return name;
  final m = model.trim();
  return m.isEmpty ? null : m;
}
