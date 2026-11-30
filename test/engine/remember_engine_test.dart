import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_live.dart';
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
    EngineReport report(int gates) => EngineReport(
          version: '3.9.0',
          runningOn: 'z2m',
          rulesLoaded: 0,
          rulesUnknown: const [],
          stoppedSelf: false,
          at: DateTime(2026, 12, 1),
          gates: gates,
        );

    test('never heard: presses off', () {
      expect(gateEngineSupports(prefs, 'a'), isFalse);
    });

    test('a retained or saved report writes nothing, a live one does',
        () async {
      await rememberGateEngine(
          prefs, 'a', GateEngineHeard(report: report(1)));
      expect(prefs.getString(gateEngineKey('a')), isNull);
      // A running Engine's view (any report) no longer says it either.
      rememberEngine(prefs, 'a', _running(0, gates: 1));
      await pumpEventQueue();
      expect(gateEngineSupports(prefs, 'a'), isFalse);
      await rememberGateEngine(
          prefs, 'a', GateEngineHeard(report: report(1), reportLive: true));
      expect(gateEngineSupports(prefs, 'a'), isTrue);
      await rememberGateEngine(
          prefs, 'b', GateEngineHeard(report: report(0), reportLive: true));
      expect(gateEngineSupports(prefs, 'b'), isFalse);
      expect(prefs.getString(gateEngineKey('b')), isNotNull);
    });

    test('kept while checking, off once the Engine is gone', () async {
      await rememberGateEngine(
          prefs, 'a', GateEngineHeard(report: report(1), reportLive: true));
      final kept = prefs.getString(gateEngineKey('a'));
      rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.checking));
      await rememberGateEngine(
          prefs, 'a', GateEngineHeard(report: report(1), reportLive: true));
      await pumpEventQueue();
      expect(prefs.getString(gateEngineKey('a')), kept, reason: 'unchanged: not rewritten');
      rememberEngine(prefs, 'a', const EngineView(phase: HubEnginePhase.notInstalled));
      await pumpEventQueue();
      expect(gateEngineSupports(prefs, 'a'), isFalse);
    });
  });
}
