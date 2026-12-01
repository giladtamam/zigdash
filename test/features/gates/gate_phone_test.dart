import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate_history.dart'
    show gateLeftOpenMinutes;
import 'package:zigdash/features/gates/gate_phone.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test("the name: the one typed, else the phone's model, else none", () async {
    expect(gatePhoneName(prefs), isNull);
    await rememberGatePhoneModel(prefs, read: () async => ' Pixel 8 ');
    expect(gatePhoneName(prefs), 'Pixel 8');
    await setGatePhoneName(prefs, '  Dana ');
    expect(gatePhoneName(prefs), 'Dana');
    await setGatePhoneName(prefs, '   ');
    expect(gatePhoneName(prefs), 'Pixel 8', reason: 'cleared: the model');
  });

  test('the phone\'s own name is read at every start; a failed read keeps '
      'what was kept; a typed name always wins', () async {
    Future<String?> fails() async => null;

    await rememberGatePhoneModel(prefs, read: fails);
    expect(prefs.containsKey(gatePhoneModelKey), isFalse);
    await rememberGatePhoneModel(prefs, read: () async => 'Galaxy S24 FE');
    await rememberGatePhoneModel(prefs, read: fails);
    expect(gatePhoneName(prefs), 'Galaxy S24 FE', reason: 'kept on a failure');
    // Renamed in Android's settings (or restored from another phone).
    await rememberGatePhoneModel(prefs, read: () async => 'Dana\'s S24');
    expect(gatePhoneName(prefs), "Dana's S24");
    await setGatePhoneName(prefs, 'Dana');
    await rememberGatePhoneModel(prefs, read: () async => 'Pixel 9');
    expect(gatePhoneName(prefs), 'Dana', reason: 'typed: never overwritten');
    expect(prefs.getString(gatePhoneNameKey), 'Dana');
  });

  test('cleaned as the hub keeps it (gates.js gateName): 24 UTF-16 units, '
      'never half a pair, no control characters', () {
    expect(gatePhoneNameClean('a' * 30), 'a' * 24);
    expect(gatePhoneNameClean('🇮🇱' * 30), '🇮🇱' * 6);
    expect(gatePhoneNameClean('${'a' * 23}😀'), 'a' * 23);
    expect(gatePhoneNameClean(' Da\u0000na\n\u2028 '), 'Dana');
    expect(
      gatePhoneNameClean('${'a' * 22}  bc'),
      'a' * 22,
      reason: 'trimmed again after the cut',
    );
  });

  test("the limits are the Engine's (gate_contract.json)", () {
    final limits =
        (jsonDecode(File('test/fixtures/gate_contract.json').readAsStringSync())
                as Map)['limits']
            as Map;
    expect(gatePhoneNameMax, limits['name']);
    expect(gateLeftOpenMinutes * 60000, limits['left_open_ms']);
  });

  test("Android: the phone's device name, else its model", () {
    expect(
      androidPhoneName(deviceName: 'Galaxy S24 FE', model: 'SM-S721B'),
      'Galaxy S24 FE',
    );
    expect(androidPhoneName(deviceName: ' ', model: 'Pixel 8'), 'Pixel 8');
    expect(androidPhoneName(deviceName: '', model: ''), isNull);
  });
}
