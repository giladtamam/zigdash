import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_providers.dart' show EngineView;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/gates/gate.dart';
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

    test('a two-gang relay: none yet (its settings are per gang)', () {
      expect(
        gateRelayEndpoints(
          classifyExposes([
            _switch('switch', ep: 'l1'),
            _switch('switch', ep: 'l2'),
          ]),
        ),
        isEmpty,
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

  group('the relay as setup opens it (gateRelayNow)', () {
    const ieee = '0x00124b0012345678';
    Z2mDevice relay(String name) =>
        Z2mDevice(friendlyName: name, type: 'Router', ieeeAddress: ieee);
    const lamp = Z2mDevice(
      friendlyName: 'Lamp',
      type: 'Router',
      ieeeAddress: '0x2',
    );

    ProviderContainer container(StreamController<List<Z2mDevice>> lists) {
      final c = ProviderContainer(
        overrides: [
          bridgeDevicesStreamProvider.overrideWith((ref, _) => lists.stream),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(lists.close);
      return c;
    }

    test('just renamed: waits for the list that shows the new name', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      Z2mDevice? got;
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee.toUpperCase(),
        expectName: 'Gate',
      ).then((d) => got = d);
      lists.add([relay(ieee), lamp]);
      await pumpEventQueue();
      expect(got, isNull, reason: 'the list from before the rename');
      lists.add([relay('Gate'), lamp]);
      await done;
      expect(got?.friendlyName, 'Gate');
    });

    test('the name never shows: the newest list\'s name', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee,
        expectName: 'Gate',
        wait: const Duration(milliseconds: 200),
      );
      lists
        ..add([relay(ieee)])
        ..add([relay('Front gate')]);
      expect((await done)?.friendlyName, 'Front gate');
    });

    test('not in the list: none', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(
        c,
        'c1',
        'zigbee2mqtt',
        ieee,
        expectName: 'Gate',
        wait: const Duration(milliseconds: 100),
      );
      lists.add([lamp]);
      expect(await done, isNull);
    });

    test('no name expected: the first list', () async {
      final lists = StreamController<List<Z2mDevice>>();
      final c = container(lists);
      final done = gateRelayNow(c, 'c1', 'zigbee2mqtt', ieee);
      lists.add([relay('Old')]);
      expect((await done)?.friendlyName, 'Old');
    });
  });

  test('how setup ended is kept for this phone, at its gate copy', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124B0012345678';
    GateEntry copy({int rev = 3, String input = 'open'}) => GateEntry.parse(
      ieee,
      jsonEncode({'v': 1, 'rev': rev, 'name': 'Gate', 'input': input}),
    )!;

    expect(
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.leftOpenUnconfirmed,
        3,
      ),
      isTrue,
    );
    final kept = gatesOpenUnconfirmed(prefs, 'c1');
    expect(kept, {ieee.toLowerCase(): 3});
    expect(gatesOpenUnconfirmed(prefs, 'c2'), isEmpty);
    expect(gateOpenUnconfirmed(kept, copy()), isTrue);
    // Re-marked from any phone, set back to step-by-step, or removed: over.
    expect(gateOpenUnconfirmed(kept, copy(rev: 4)), isFalse);
    expect(gateOpenUnconfirmed(kept, copy(input: 'step')), isFalse);

    // Leaving again without saving changes nothing.
    for (final r in [GateSetupResult.left, GateSetupResult.leftAsGate, null]) {
      expect(await rememberGateSetupResult(prefs, 'c1', ieee, r, 5), isFalse);
    }
    expect(gatesOpenUnconfirmed(prefs, 'c1'), {ieee.toLowerCase(): 3});

    expect(
      await rememberGateSetupResult(
        prefs,
        'c1',
        ieee,
        GateSetupResult.saved,
        6,
      ),
      isTrue,
    );
    expect(gatesOpenUnconfirmed(prefs, 'c1'), isEmpty);
  });

  test('left before any copy was heard: held until saved', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ieee = '0x00124b0012345678';
    await rememberGateSetupResult(
      prefs,
      'c1',
      ieee,
      GateSetupResult.leftOpenUnconfirmed,
      null,
    );
    final kept = gatesOpenUnconfirmed(prefs, 'c1');
    for (final rev in [0, 7]) {
      final copy = GateEntry.parse(
        ieee,
        jsonEncode({'v': 1, 'rev': rev, 'name': 'Gate', 'input': 'open'}),
      )!;
      expect(gateOpenUnconfirmed(kept, copy), isTrue);
    }
  });

  test("the Engine says it handles gates with gates: 1", () {
    expect(
      EngineReport.decode('{"engine":"3.9.0","gates":1}')!.supportsGates,
      isTrue,
    );
    expect(EngineReport.decode('{"engine":"3.8.0"}')!.supportsGates, isFalse);
  });

  group('engineSettled (the Engine as setup reads it)', () {
    const report = EngineReport(
      version: '3.9.0',
      runningOn: 'hub',
      rulesLoaded: 0,
      rulesUnknown: [],
      stoppedSelf: false,
      at: null,
      gates: 1,
    );
    test('the extension list before the report is not an answer yet', () {
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.paused)),
        isFalse,
      );
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.checking)),
        isFalse,
      );
    });
    test('a report, or a phase with no Engine, is', () {
      expect(
        engineSettled(
          const EngineView(phase: HubEnginePhase.running, report: report),
        ),
        isTrue,
      );
      expect(
        engineSettled(
          const EngineView(phase: HubEnginePhase.paused, report: report),
        ),
        isTrue,
      );
      expect(
        engineSettled(const EngineView(phase: HubEnginePhase.notInstalled)),
        isTrue,
      );
    });
  });
}
