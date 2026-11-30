import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/gates/gate_setup_entry.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/gates/gate_store.dart';

Map<String, Object?> _switch(String type, {String? ep}) => {
  'type': type,
  'features': [
    {
      'type': 'binary',
      'name': 'state',
      'property': ep == null ? 'state' : 'state_$ep',
      'access': 7,
      'value_on': 'ON',
      'value_off': 'OFF',
    },
  ],
};

void main() {
  group('which gangs can become a gate', () {
    test('a one-gang relay: the whole device', () {
      expect(gateRelayEndpoints(classifyExposes([_switch('switch')])), [null]);
    });

    test('a two-gang relay: each gang', () {
      expect(
        gateRelayEndpoints(
          classifyExposes([
            _switch('switch', ep: 'l1'),
            _switch('switch', ep: 'l2'),
          ]),
        ),
        ['l1', 'l2'],
      );
    });

    test('a light, or a garage controller (its own pulse): none', () {
      expect(gateRelayEndpoints(classifyExposes([_switch('light')])), isEmpty);
      expect(
        gateRelayEndpoints(
          classifyExposes([
            _switch('switch'),
            {
              'type': 'binary',
              'property': 'trigger',
              'access': 2,
              'value_on': true,
              'value_off': false,
            },
          ]),
        ),
        isEmpty,
      );
    });
  });

  test('how setup ended is kept for this phone', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124B0012345678';

    expect(
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.leftOpenUnconfirmed,
      ),
      isTrue,
    );
    expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee.toLowerCase()});
    expect(gatesOpenUnconfirmed(prefs, 'c2'), isEmpty);

    // Leaving again without saving changes nothing.
    for (final r in [GateSetupResult.left, GateSetupResult.leftAsGate, null]) {
      expect(await rememberGateSetupResult(prefs, 'c1', ieee, r), isFalse);
    }
    expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee.toLowerCase()});

    expect(
      await rememberGateSetupResult(prefs, 'c1', ieee, GateSetupResult.saved),
      isTrue,
    );
    expect(gatesOpenUnconfirmed(prefs, 'c1'), isEmpty);
  });

  test("the Engine says it handles gates with gates: 1", () {
    expect(
      EngineReport.decode('{"engine":"3.9.0","gates":1}')!.supportsGates,
      isTrue,
    );
    expect(EngineReport.decode('{"engine":"3.8.0"}')!.supportsGates, isFalse);
  });
}
