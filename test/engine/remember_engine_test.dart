import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_store.dart';

EngineView _running(int rules, {int gates = 0}) => EngineView(
      phase: HubEnginePhase.running,
      report: EngineReport(
        version: '3.4.1',
        runningOn: 'z2m',
        rulesLoaded: rules,
        rulesUnknown: const [],
        stoppedSelf: false,
        at: DateTime(2026, 11, 5),
        gates: gates,
      ),
    );

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('a running Engine leaves its rule count for the next launch', () async {
    expect(engineKnownRules(prefs, 'a'), 0);
    rememberEngine(prefs, 'a', _running(3));
    await pumpEventQueue();
    expect(engineKnownInstalled(prefs, 'a'), isTrue);
    expect(engineKnownRules(prefs, 'a'), 3);
    expect(engineKnownRules(prefs, 'b'), 0);

    rememberEngine(prefs, 'a', _running(0));
    await pumpEventQueue();
    expect(engineKnownRules(prefs, 'a'), 0);
  });

  test('while the hub has not answered, the last count stays', () async {
    rememberEngine(prefs, 'a', _running(2));
    await pumpEventQueue();
    rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.checking));
    await pumpEventQueue();
    expect(engineKnownRules(prefs, 'a'), 2);
  });

  test('an Engine that is gone takes its count with it', () async {
    rememberEngine(prefs, 'a', _running(2));
    await pumpEventQueue();
    rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.notInstalled));
    await pumpEventQueue();
    expect(engineKnownInstalled(prefs, 'a'), isFalse);
    expect(engineKnownRules(prefs, 'a'), 0);
  });

  group("the Engine's gate verdict for the headless engine (C8)", () {
    test('never heard: presses off', () {
      expect(gateEngineSupports(prefs, 'a'), isFalse);
    });

    test('kept per Home from the report, and off once the Engine is gone',
        () async {
      rememberEngine(prefs, 'a', _running(0, gates: 1));
      rememberEngine(prefs, 'b', _running(0));
      await pumpEventQueue();
      expect(gateEngineSupports(prefs, 'a'), isTrue);
      expect(gateEngineSupports(prefs, 'b'), isFalse);
      final kept = prefs.getString(gateEngineKey('a'));
      // Still checking: the last verdict stays, unwritten.
      rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.checking));
      rememberEngine(prefs, 'a', _running(4, gates: 1));
      await pumpEventQueue();
      expect(prefs.getString(gateEngineKey('a')), kept);
      rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.notInstalled));
      await pumpEventQueue();
      expect(gateEngineSupports(prefs, 'a'), isFalse);
    });
  });
}
