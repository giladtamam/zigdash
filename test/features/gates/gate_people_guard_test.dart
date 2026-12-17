import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/engine/engine_providers.dart' show EngineView;
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_people_guard.dart';
import 'package:zigdash/features/gates/gate_setup_port.dart';
import 'package:zigdash/features/gates/gate_setup_screen.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/mqtt/endpoint.dart';

import 'fake_hub.dart';

const _gate = '0x00124b0000000a01';
const _sensor = '0x00124b0000000d01';
const _button = '0x00124b0000000b01';

/// A gate as the Engine publishes its copy (hub/src/gates.js gateCopy).
Map<String, Object?> _copy({
  String input = 'step',
  Object? sensor = const {
    'ieee': _sensor,
    'property': 'contact',
    'closedValue': true,
  },
  num pressSeconds = 1,
  String? endpoint,
  List<String>? buttons,
}) => {
  'v': 1,
  'rev': 7,
  'ieee': _gate,
  'endpoint': ?endpoint,
  'name': 'Front gate',
  'input': input,
  'kind': 'relay',
  'sensor': sensor,
  'pressSeconds': pressSeconds,
  'buttons': ?buttons,
  'by': 'phone-a',
  'at': '2026-12-17T10:00:00.000Z',
};

({Gate gate, Map<String, Object?> json}) _old(Map<String, Object?> json) =>
    (gate: GateEntry.parse(_gate, jsonEncode(json))!.gate!, json: json);

/// The gate a mark sends, as the port builds it ([MqttGateSetupPort.markGate]).
Map<String, Object?> _mark({
  GateInput input = GateInput.step,
  GateSensor? sensor = const GateSensor(
    ieee: _sensor,
    property: 'contact',
    closedValue: true,
  ),
  num pressSeconds = 1,
  List<String>? buttons,
}) => Gate(
  ieee: _gate,
  name: 'Front gate',
  input: input,
  sensor: sensor,
  pressSeconds: pressSeconds,
  buttons: buttons,
).toJson();

const _confirmed = PeopleHubState(on: true, autoClose: [_gate]);

void main() {
  group('the shared cases (test/fixtures/people_carry.json, as the hub)', () {
    final fixture =
        jsonDecode(File('test/fixtures/people_carry.json').readAsStringSync())
            as Map<String, Object?>;

    test('the free fields are the Engine\'s, and the copy\'s v', () {
      expect(gatePeopleCarryFree, {
        ...(fixture['free']! as List).cast<String>(),
        'v',
      });
    });

    for (final c in (fixture['cases']! as List).cast<Map<String, Object?>>()) {
      test(c['why']! as String, () {
        expect(
          gatePeopleCarries(c['old'], c['new'], setup: c['setup']! as bool),
          c['carries'],
        );
      });
    }
  });

  group('will a mark take the gate off People', () {
    bool stops({
      PeopleHubState? state = _confirmed,
      Map<String, Object?>? old,
      Map<String, Object?>? next,
      String? version = '3.17.0',
    }) => gatePeopleWillStop(
      state: state,
      old: _old(old ?? _copy()),
      next: next ?? _mark(buttons: const [_button]),
      engineVersion: version,
    );

    test('a Buttons save on an Engine with A4: no', () {
      expect(stops(), isFalse);
      expect(stops(version: '3.18.2'), isFalse);
    });

    test('a Buttons save on an older Engine: yes', () {
      expect(stops(version: '3.16.2'), isTrue);
      expect(stops(version: '3.9'), isTrue);
    });

    test("an Engine whose version isn't known yet counts as new", () {
      expect(stops(version: null), isFalse);
      expect(stops(version: 'dev'), isFalse);
      // ...and still says yes when a field it rests on changes.
      expect(
        stops(version: null, next: _mark(pressSeconds: 2, buttons: const [])),
        isTrue,
      );
    });

    test('any setup step (a mark that names no buttons): yes', () {
      expect(stops(next: _mark()), isTrue);
      expect(stops(next: _mark(), version: '9.0.0'), isTrue);
    });

    test('no learnt sensor after it: yes', () {
      expect(stops(next: _mark(sensor: null, buttons: const [])), isTrue);
      expect(
        stops(
          next: _mark(
            sensor: const GateSensor(
              ieee: _sensor,
              property: 'contact',
              closedValue: null,
            ),
            buttons: const [],
          ),
        ),
        isTrue,
      );
    });

    test('OPEN after it: never', () {
      expect(stops(next: _mark(input: GateInput.open)), isFalse);
      expect(
        stops(
          old: _copy(input: 'open'),
          next: _mark(input: GateInput.open, sensor: null),
          version: '3.10.0',
        ),
        isFalse,
      );
    });

    test('an OPEN gate the check finds step-by-step: yes', () {
      // People's through its OPEN input, with no confirmation at all.
      expect(
        stops(
          state: const PeopleHubState(on: true),
          old: _copy(input: 'open'),
          next: _mark(),
        ),
        isTrue,
      );
    });

    test("not People's now: never", () {
      // Step-by-step with a sensor, but not confirmed.
      expect(
        stops(state: const PeopleHubState(on: true), next: _mark()),
        isFalse,
      );
      // People off, or its state not heard yet.
      expect(
        stops(
          state: const PeopleHubState(on: false, autoClose: [_gate]),
          next: _mark(),
        ),
        isFalse,
      );
      expect(stops(state: null, next: _mark()), isFalse);
      // No copy of the gate heard.
      expect(
        gatePeopleWillStop(
          state: _confirmed,
          old: null,
          next: _mark(),
          engineVersion: '3.17.0',
        ),
        isFalse,
      );
    });

    test('a confirmation listed in capitals still counts', () {
      expect(
        stops(
          state: PeopleHubState(on: true, autoClose: [_gate.toUpperCase()]),
          next: _mark(),
        ),
        isTrue,
      );
    });
  });

  group('the hook (gatePeopleBeforeMark)', () {
    GateBeforeMark hook({
      bool atHome = true,
      PeopleHubState? Function()? state,
      Map<String, Object?> Function()? old,
      String? version = '3.17.0',
    }) => gatePeopleBeforeMark(
      atHome: () => atHome,
      state: state ?? () => _confirmed,
      engineVersion: () => version,
      old: () => _old((old ?? _copy)()),
      next: ({required input, required sensor, buttons}) => Gate(
        ieee: _gate,
        name: 'Front gate',
        input: input,
        sensor: sensor,
        buttons: buttons,
      ),
    );

    const kept = GateSensor(
      ieee: _sensor,
      property: 'contact',
      closedValue: true,
    );

    test('the test press and the input check say so after; the sensor save '
        'and Buttons ask first', () {
      final h = hook(version: '3.16.0');
      for (final (kind, want) in [
        (GateMarkKind.step, GateMarkTellAfter),
        (GateMarkKind.input, GateMarkTellAfter),
        (GateMarkKind.sensor, GateMarkAskFirst),
      ]) {
        final go = h(kind, input: GateInput.step, sensor: kept);
        expect(go.runtimeType, want, reason: '$kind');
      }
      final go = h(
        GateMarkKind.buttons,
        input: GateInput.step,
        sensor: kept,
        buttons: const [],
      );
      expect(go, isA<GateMarkAskFirst>());
      // The gate's name as the hub's copy has it.
      expect((go as GateMarkAskFirst).gate, 'Front gate');
    });

    test('away: silent (marks go at home only)', () {
      final go = hook(atHome: false)(
        GateMarkKind.sensor,
        input: GateInput.step,
        sensor: kept,
      );
      expect(go, isA<GateMarkProceed>());
    });

    test('a Buttons save on an Engine with A4: silent', () {
      final go = hook()(
        GateMarkKind.buttons,
        input: GateInput.step,
        sensor: kept,
        buttons: const [_button],
      );
      expect(go, isA<GateMarkProceed>());
    });

    test('read at each mark: once the input check stored step-by-step (and '
        'the confirmation dropped), the sensor save asks nothing', () {
      var copy = _copy(input: 'open');
      var state = const PeopleHubState(on: true, autoClose: [_gate]);
      final h = hook(old: () => copy, state: () => state);
      expect(
        h(GateMarkKind.input, input: GateInput.step, sensor: kept),
        isA<GateMarkTellAfter>(),
      );
      // The hub's copy and People state after that mark.
      copy = _copy();
      state = const PeopleHubState(on: true);
      expect(
        h(GateMarkKind.sensor, input: GateInput.step, sensor: kept),
        isA<GateMarkProceed>(),
      );
    });
  });

  group("the real port: the hub's copy against the port's own mark", () {
    Future<MqttGateSetupPort> port(
      FakeHub hub, {
      String? endpoint,
      num pressSeconds = 1,
    }) async {
      final p = MqttGateSetupPort(
        mgr: hub,
        base: 'zigbee2mqtt',
        ieee: _gate,
        name: 'Front gate',
        endpoint: endpoint,
        pressSeconds: pressSeconds,
        engine: () async => const EngineView(phase: HubEnginePhase.running),
        engineUntil: (ok, wait) async =>
            const EngineView(phase: HubEnginePhase.running),
        engineSource: () async => '',
        knownGate: () async => true,
        phoneId: 'phone-a',
      );
      addTearDown(p.dispose);
      await pumpEventQueue();
      return p;
    }

    for (final (why, copy, endpoint) in [
      ('no gang, no buttons', _copy(), null),
      (
        'a gang, buttons and a longer press',
        _copy(endpoint: 'l1', buttons: const [_button], pressSeconds: 1.5),
        'l1',
      ),
    ]) {
      test('$why: a Buttons save carries', () async {
        final hub = FakeHub();
        addTearDown(hub.dispose);
        final p = await port(
          hub,
          endpoint: endpoint,
          pressSeconds: copy['pressSeconds']! as num,
        );
        expect(p.gateCopyNow, isNull, reason: 'nothing heard yet');
        hub.send(GateTopics.gate(_gate), copy);
        await pumpEventQueue();
        final now = p.gateCopyNow!;
        expect(now.json, copy);
        final mark = p
            .markGate(
              input: now.gate.input,
              sensor: now.gate.sensor,
              buttons: [...?now.gate.buttons, '0x00124b0000000b02'],
            )
            .toJson();
        expect(gatePeopleCarries(now.json, mark, setup: false), isTrue);
        expect(
          gatePeopleWillStop(
            state: _confirmed,
            old: now,
            next: mark,
            engineVersion: '3.17.0',
          ),
          isFalse,
        );
      });
    }

    test("a field the port sends otherwise doesn't carry", () async {
      final hub = FakeHub();
      addTearDown(hub.dispose);
      // The copy says 1.5 s; this port would send 1 s.
      final p = await port(hub);
      hub.send(GateTopics.gate(_gate), _copy(pressSeconds: 1.5));
      await pumpEventQueue();
      final now = p.gateCopyNow!;
      final mark = p
          .markGate(input: now.gate.input, sensor: now.gate.sensor, buttons: [])
          .toJson();
      expect(gatePeopleCarries(now.json, mark, setup: false), isFalse);
    });

    test(
      'a sensor ieee the copy has in capitals: the mark sends it as the '
      'app reads it, so the Engine stores a change, and it is said',
      () async {
        final hub = FakeHub();
        addTearDown(hub.dispose);
        final p = await port(hub);
        hub.send(
          GateTopics.gate(_gate),
          _copy(
            sensor: {
              'ieee': _sensor.toUpperCase(),
              'property': 'contact',
              'closedValue': true,
            },
          ),
        );
        await pumpEventQueue();
        final now = p.gateCopyNow!;
        final mark = p
            .markGate(
              input: now.gate.input,
              sensor: now.gate.sensor,
              buttons: [],
            )
            .toJson();
        expect(gatePeopleCarries(now.json, mark, setup: false), isFalse);
      },
    );

    test('an empty payload keeps the copy; a removed gate or one in a newer '
        'format is no copy', () async {
      final hub = FakeHub();
      addTearDown(hub.dispose);
      final p = await port(hub);
      hub.send(GateTopics.gate(_gate), _copy());
      await pumpEventQueue();
      hub.send(GateTopics.gate(_gate), '');
      await pumpEventQueue();
      expect(p.gateCopyNow?.json, _copy());
      hub.send(GateTopics.gate(_gate), {'v': 1, 'rev': 8, 'removed': true});
      await pumpEventQueue();
      expect(p.gateCopyNow, isNull);
      hub.send(GateTopics.gate(_gate), {..._copy(), 'v': 2});
      await pumpEventQueue();
      expect(p.gateCopyNow, isNull);
    });

    test('atHome follows the connection', () async {
      final hub = FakeHub();
      addTearDown(hub.dispose);
      final p = await port(hub);
      expect(p.atHome, isTrue);
      hub.endpoint = MqttEndpoint.remote;
      expect(p.atHome, isFalse);
    });
  });
}
