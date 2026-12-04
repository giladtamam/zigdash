import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';

const _ieee = '0x00124b0012345678';

GateEntry _gate({String input = 'step', bool sensor = true, int v = 1}) =>
    GateEntry.parse(
      _ieee,
      jsonEncode({
        'v': v,
        'rev': 1,
        'name': 'Gate',
        'input': input,
        if (sensor)
          'sensor': {
            'ieee': '0x0000000000000002',
            'property': 'contact',
            'closedValue': true,
          },
      }),
    )!;

GateTileView _v(
  GateEntry e, {
  GateEngine engine = GateEngine.ready,
  bool missing = false,
  Object? value,
  bool fresh = true,
  GatePressResult last = GatePressResult.none,
  bool openUnconfirmed = false,
  bool atHomeOnly = false,
  bool offline = false,
}) => gateTileView(
  e,
  engine: engine,
  missingOnHub: missing,
  atHomeOnly: atHomeOnly,
  sensorValue: value,
  sensorFresh: fresh,
  offline: offline,
  last: last,
  openUnconfirmed: openUnconfirmed,
);

void main() {
  group('the family wording (refusals unchanged)', _matrix);

  group('gateSensorChip: the sensor word alone', () {
    const sensor = GateSensor(
      ieee: '0xdoor',
      property: 'contact',
      closedValue: true,
    );
    const withSensor = Gate(ieee: '0xgate', name: 'Gate', sensor: sensor);
    const noSensor = Gate(ieee: '0xgate', name: 'Gate');
    for (final (what, gate, value, fresh, chip) in [
      ('no sensor', noSensor, null, true, GateChip.noSensor),
      (
        'no sensor, whatever is passed',
        noSensor,
        true,
        false,
        GateChip.noSensor,
      ),
      ('not fresh', withSensor, true, false, GateChip.unknown),
      ('no value yet', withSensor, null, true, GateChip.unknown),
      ('closed', withSensor, true, true, GateChip.closed),
      ('open', withSensor, false, true, GateChip.open),
    ]) {
      test(what, () {
        expect(
          gateSensorChip(gate, sensorValue: value, sensorFresh: fresh),
          chip,
        );
      });
    }
  });

  group('setup left with OPEN unconfirmed (this phone)', () {
    test('an OPEN gate is a hold, never one tap', () {
      final v = _v(_gate(input: 'open', sensor: false), openUnconfirmed: true);
      expect(v.action, GateAction.hold);
      expect(v.warning, GateWarning.mayClose);
    });

    test('even with the sensor closed and fresh', () {
      final v = _v(_gate(input: 'open'), value: true, openUnconfirmed: true);
      expect(v.action, GateAction.hold);
    });

    test('a retry after no answer is a hold too', () {
      final v = _v(
        _gate(input: 'open'),
        value: true,
        last: GatePressResult.noAnswer,
        openUnconfirmed: true,
      );
      expect(v.action, GateAction.hold);
    });
  });

  group('step-by-step gate with a sensor', () {
    final g = _gate();

    test('closed and fresh: one tap', () {
      expect(
        _v(g, value: true),
        const GateTileView(GateChip.closed, GateAction.tap),
      );
    });

    test('open: hold, may stop or close', () {
      expect(
        _v(g, value: false),
        const GateTileView(
          GateChip.open,
          GateAction.hold,
          GateWarning.mayClose,
        ),
      );
    });

    test('closed but stale, or no reading yet: hold', () {
      for (final view in [_v(g, value: true, fresh: false), _v(g)]) {
        expect(view.action, GateAction.hold);
        expect(view.chip, GateChip.unknown);
        expect(view.warning, GateWarning.mayClose);
      }
    });

    test('an inverted reed: the learnt closed value decides', () {
      final raw = jsonDecode(jsonEncode(_gate().gate!.toJson())) as Map;
      (raw['sensor'] as Map)['closedValue'] = false;
      final inverted = GateEntry.parse(
        _ieee,
        jsonEncode({...raw, 'v': 1, 'rev': 1}),
      )!;
      expect(_v(inverted, value: false).action, GateAction.tap);
      expect(_v(inverted, value: true).action, GateAction.hold);
    });

    test('just pressed after a hold: a neutral Pressed chip', () {
      expect(
        _v(g, value: false, last: GatePressResult.pressedHold),
        const GateTileView(GateChip.pressed, GateAction.pressed),
      );
    });

    test('just pressed: the 3 s gap', () {
      expect(
        _v(g, value: true, last: GatePressResult.pressed),
        const GateTileView(GateChip.opening, GateAction.pressed),
      );
    });

    test('refused as maybe open: hold, never a tap', () {
      expect(
        _v(g, value: true, last: GatePressResult.maybeOpen),
        const GateTileView(
          GateChip.notPressed,
          GateAction.hold,
          GateWarning.mayClose,
        ),
      );
    });

    test(
      "can't reach, late, no answer, another phone: try again if closed",
      () {
        for (final (r, chip) in [
          (GatePressResult.unreachable, GateChip.cantReachGate),
          // Nothing went out to the relay: Not pressed.
          (GatePressResult.late, GateChip.notPressed),
          (GatePressResult.pressedElsewhere, GateChip.notPressed),
          (GatePressResult.notSent, GateChip.notPressed),
          // The ON went out (or may have): the gate may have moved.
          (GatePressResult.noAnswer, GateChip.notResponding),
        ]) {
          expect(
            _v(g, value: true, last: r),
            GateTileView(chip, GateAction.tryAgain),
          );
          expect(_v(g, value: false, last: r).action, GateAction.hold);
        }
      },
    );
  });

  group('step-by-step gate without a sensor', () {
    final g = _gate(sensor: false);

    test('always hold: may stop or close the gate', () {
      expect(
        _v(g),
        const GateTileView(
          GateChip.noSensor,
          GateAction.hold,
          GateWarning.mayClose,
        ),
      );
      expect(
        _v(g, last: GatePressResult.unreachable),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.hold,
          GateWarning.mayClose,
        ),
      );
      expect(
        _v(g, last: GatePressResult.noAnswer),
        const GateTileView(
          GateChip.notResponding,
          GateAction.hold,
          GateWarning.mayClose,
        ),
      );
    });
  });

  group('OPEN-input gate', () {
    test('always one tap, with or without a sensor', () {
      expect(
        _v(_gate(input: 'open'), value: false),
        const GateTileView(GateChip.open, GateAction.tap),
      );
      expect(
        _v(_gate(input: 'open', sensor: false)),
        const GateTileView(GateChip.noSensor, GateAction.tap),
      );
      expect(
        _v(
          _gate(input: 'open'),
          value: false,
          last: GatePressResult.unreachable,
        ),
        const GateTileView(GateChip.cantReachGate, GateAction.tryAgain),
      );
    });
  });

  group('presses off: never a plain switch', () {
    final g = _gate();

    test("Engine off, stopped, outdated, silent: Can't reach the gate, "
        'nothing to press, the cause for the gear', () {
      expect(
        _v(g, value: true, engine: GateEngine.off),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.hubNotSetUp,
        ),
      );
      expect(
        _v(g, value: true, engine: GateEngine.stopped),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.hubOff,
        ),
      );
      expect(
        _v(g, value: true, engine: GateEngine.outdated),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.hubOutdated,
        ),
      );
      expect(
        _v(g, value: true, engine: GateEngine.notResponding),
        const GateTileView(GateChip.cantReachGate, GateAction.none),
      );
    });

    test("not heard live yet: Checking…; away, hub off: Can't reach", () {
      expect(
        _v(g, value: true, engine: GateEngine.checking),
        const GateTileView(GateChip.checking, GateAction.none),
      );
      expect(
        _v(g, value: true, engine: GateEngine.cantReach),
        const GateTileView(GateChip.cantReachGate, GateAction.none),
      );
    });

    test('out of reach on a phone that reaches the home only there: '
        'At home only, nothing to press', () {
      expect(
        _v(g, value: true, engine: GateEngine.cantReach, atHomeOnly: true),
        const GateTileView(GateChip.atHomeOnly, GateAction.none),
      );
      // Only for out of reach: a press that didn't arrive stays itself.
      expect(
        _v(
          g,
          value: true,
          atHomeOnly: true,
          last: GatePressResult.unreachable,
        ).chip,
        GateChip.cantReachGate,
      );
      expect(
        _v(g, value: true, engine: GateEngine.checking, atHomeOnly: true),
        const GateTileView(GateChip.checking, GateAction.none),
      );
    });

    test('At home only: no remote login or address, not connected, '
        'certainly away', () {
      expect(
        gateAtHomeOnly(
          reachesFromAway: false,
          connected: false,
          awayKnown: true,
        ),
        isTrue,
      );
      expect(
        gateAtHomeOnly(
          reachesFromAway: false,
          connected: false,
          awayKnown: false,
        ),
        isFalse,
        reason: "not known to be away: Can't reach the gate",
      );
      expect(
        gateAtHomeOnly(
          reachesFromAway: true,
          connected: false,
          awayKnown: true,
        ),
        isFalse,
      );
      expect(
        gateAtHomeOnly(
          reachesFromAway: false,
          connected: true,
          awayKnown: true,
        ),
        isFalse,
      );
    });

    test('settings missing on the hub, or written by a newer Engine', () {
      expect(
        _v(g, value: true, missing: true),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.settingsMissing,
        ),
      );
      expect(
        _v(_gate(v: 2), value: true),
        const GateTileView(GateChip.updateApp, GateAction.none),
      );
    });
  });

  group('a Shelly gate', () {
    test('offline: Offline, nothing to press, whatever the sensor says', () {
      for (final value in <Object?>[null, true, false]) {
        for (final last in GatePressResult.values.where(
          (r) =>
              r != GatePressResult.sending && r != GatePressResult.unconfirmed,
        )) {
          expect(
            _v(_gate(), value: value, offline: true, last: last),
            const GateTileView(GateChip.offline, GateAction.none),
            reason: '$value $last',
          );
        }
      }
      expect(
        _v(_gate(), offline: true, last: GatePressResult.sending).action,
        GateAction.pressing,
      );
    });

    test('the Engine and the hub come first', () {
      expect(
        _v(_gate(), offline: true, engine: GateEngine.off).chip,
        GateChip.cantReachGate,
      );
      expect(
        _v(_gate(), offline: true, missing: true).cause,
        GateCause.settingsMissing,
      );
    });

    test("couldn't confirm: Check the gate; back online, never one tap", () {
      expect(
        _v(_gate(), offline: true, last: GatePressResult.unconfirmed),
        const GateTileView(
          GateChip.unconfirmed,
          GateAction.none,
          GateWarning.checkGate,
        ),
      );
      for (final e in [_gate(), _gate(input: 'open'), _gate(sensor: false)]) {
        expect(
          _v(e, value: true, last: GatePressResult.unconfirmed),
          const GateTileView(
            GateChip.unconfirmed,
            GateAction.hold,
            GateWarning.checkGate,
          ),
        );
      }
    });

    test('out of service: nothing to press while it is shown', () {
      expect(
        _v(_gate(), value: true, last: GatePressResult.outOfService),
        const GateTileView(GateChip.outOfService, GateAction.none),
      );
    });

    test('the list word says Offline', () {
      expect(
        gateSensorChip(_gate().gate!, sensorFresh: true, offline: true),
        GateChip.offline,
      );
      expect(
        gateSensorChip(
          const Gate(ieee: 'shelly1g4-a0b1c2d3e4f5', name: 'Gate'),
          sensorFresh: true,
          offline: true,
        ),
        GateChip.offline,
        reason: 'even with no closed value learnt',
      );
    });

    test('every shelly_* answer has its reason', () {
      for (final r in GateOutOfService.values) {
        expect(GateOutOfService.of(r.why), r);
        expect(r.why, startsWith('shelly_'));
      }
      expect(GateOutOfService.of('shelly_new'), isNull);
      expect(GateOutOfService.of(null), isNull);
    });
  });

  group('C7 press results', () {
    test('Pressing… while a press waits, over the state chip', () {
      expect(
        _v(_gate(), value: true, last: GatePressResult.sending),
        const GateTileView(GateChip.closed, GateAction.pressing),
      );
      expect(
        _v(_gate(sensor: false), last: GatePressResult.sending),
        const GateTileView(GateChip.noSensor, GateAction.pressing),
      );
    });

    test('Engine stopped and Settings missing: nothing to press', () {
      expect(
        _v(_gate(), value: true, last: GatePressResult.engineStopped),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.hubOff,
        ),
      );
      expect(
        _v(_gate(), value: true, last: GatePressResult.missingOnHub),
        const GateTileView(
          GateChip.cantReachGate,
          GateAction.none,
          null,
          GateCause.settingsMissing,
        ),
      );
    });

    test('a kept closed value the phone does not know silent: one tap', () {
      expect(
        _v(_gate(), value: true),
        const GateTileView(GateChip.closed, GateAction.tap),
      );
      expect(_v(_gate(), value: true, fresh: false).action, GateAction.hold);
    });
  });
}

/// The rules as they were before the family wording (3.9, frozen here):
/// chip, action and warning by their old names. Only the words may change
/// since; what can be pressed, and how, may not.
(String, String, String?) _before(
  GateEntry entry, {
  required GateEngine engine,
  required bool missingOnHub,
  required bool atHomeOnly,
  required Object? sensorValue,
  required bool sensorFresh,
  required GatePressResult last,
  required bool openUnconfirmed,
}) {
  final gate = entry.gate;
  if (entry.status != GateStatus.active || gate == null) {
    return ('updateApp', 'none', null);
  }
  if (missingOnHub) return ('missingOnHub', 'none', null);
  switch (engine) {
    case GateEngine.off:
      return ('engineOff', 'turnOnEngine', null);
    case GateEngine.stopped:
      return ('engineStopped', 'none', null);
    case GateEngine.outdated:
      return ('updateEngine', 'none', null);
    case GateEngine.checking:
      return ('checking', 'none', null);
    case GateEngine.notResponding:
      return ('notResponding', 'none', null);
    case GateEngine.cantReach:
      return (atHomeOnly ? 'atHomeOnly' : 'cantReach', 'none', null);
    case GateEngine.ready:
      break;
  }
  final sensor = gate.sensor;
  final openInput = gate.input == GateInput.open && !openUnconfirmed;
  final bool? closed = sensor == null || sensorValue == null
      ? null
      : sensorValue == sensor.closedValue;
  final tapSafe =
      !openUnconfirmed && (openInput || (closed == true && sensorFresh));
  String stateChip() => sensor == null
      ? 'noSensor'
      : !sensorFresh || sensorValue == null
      ? 'sensorSilent'
      : sensorValue == sensor.closedValue
      ? 'closed'
      : 'open';
  switch (last) {
    case GatePressResult.sending:
      return (stateChip(), 'pressing', null);
    case GatePressResult.engineStopped:
      return ('engineStopped', 'none', null);
    case GatePressResult.missingOnHub:
      return ('missingOnHub', 'none', null);
    case GatePressResult.pressed:
      return ('opening', 'pressed', null);
    case GatePressResult.pressedHold:
      return ('pressed', 'pressed', null);
    case GatePressResult.maybeOpen:
      return openInput
          ? ('notPressed', 'tryAgain', null)
          : ('notPressed', 'hold', 'maybeOpen');
    case GatePressResult.late:
    case GatePressResult.unreachable:
    case GatePressResult.noAnswer:
    // Was noAnswer before it had its own value.
    case GatePressResult.notSent:
    case GatePressResult.pressedElsewhere:
      final chip = switch (last) {
        GatePressResult.late => 'tooLate',
        GatePressResult.unreachable => 'cantReach',
        GatePressResult.pressedElsewhere => 'pressedElsewhere',
        _ => 'notResponding',
      };
      if (tapSafe) return (chip, 'tryAgain', null);
      return (chip, 'hold', sensor == null ? 'opensStopsCloses' : 'mayClose');
    case GatePressResult.none:
      break;
    // Shelly answers, newer than these rules (_beforeResults).
    case GatePressResult.unconfirmed:
    case GatePressResult.outOfService:
      throw StateError('$last');
  }
  if (openInput) return (stateChip(), 'tap', null);
  if (sensor == null) return ('noSensor', 'hold', 'opensStopsCloses');
  if (tapSafe) return ('closed', 'tap', null);
  return (stateChip(), 'hold', 'mayClose');
}

/// The press results [_before] knew.
final _beforeResults = GatePressResult.values.where(
  (r) => r != GatePressResult.unconfirmed && r != GatePressResult.outOfService,
);

/// The family word each old chip became. The old notResponding was two
/// states: the Engine silent (nothing pressed) and a sent ON unconfirmed.
GateChip _now(
  String before, {
  required bool enginePart,
  bool notSent = false,
}) => switch (before) {
  'engineOff' ||
  'engineStopped' ||
  'updateEngine' ||
  'missingOnHub' ||
  'cantReach' => GateChip.cantReachGate,
  'notResponding' when enginePart => GateChip.cantReachGate,
  // Nothing went out to the relay: Not pressed.
  'notResponding' when notSent => GateChip.notPressed,
  'notResponding' => GateChip.notResponding,
  'tooLate' || 'pressedElsewhere' => GateChip.notPressed,
  'sensorSilent' => GateChip.unknown,
  final s => GateChip.values.byName(s),
};

void _matrix() {
  test('every state presses exactly as before: only the words changed', () {
    final entries = [
      _gate(),
      _gate(sensor: false),
      _gate(input: 'open'),
      _gate(input: 'open', sensor: false),
      _gate(v: 2),
    ];
    var checked = 0;
    for (final e in entries) {
      for (final engine in GateEngine.values) {
        for (final missing in [false, true]) {
          for (final atHomeOnly in [false, true]) {
            for (final value in <Object?>[null, true, false]) {
              for (final fresh in [true, false]) {
                for (final last in _beforeResults) {
                  for (final unconfirmed in [false, true]) {
                    final (chip, action, warning) = _before(
                      e,
                      engine: engine,
                      missingOnHub: missing,
                      atHomeOnly: atHomeOnly,
                      sensorValue: value,
                      sensorFresh: fresh,
                      last: last,
                      openUnconfirmed: unconfirmed,
                    );
                    final v = _v(
                      e,
                      engine: engine,
                      missing: missing,
                      atHomeOnly: atHomeOnly,
                      value: value,
                      fresh: fresh,
                      last: last,
                      openUnconfirmed: unconfirmed,
                    );
                    final what =
                        '$engine missing=$missing atHomeOnly=$atHomeOnly '
                        'value=$value fresh=$fresh $last '
                        'unconfirmed=$unconfirmed';
                    // Turn on the Engine never pressed the gate: it moved
                    // behind the gear, the tile offers nothing.
                    expect(
                      v.action.name,
                      action == 'turnOnEngine' ? 'none' : action,
                      reason: what,
                    );
                    // A hold always says what it may do; nothing else does.
                    expect(
                      v.warning,
                      warning == null ? isNull : GateWarning.mayClose,
                      reason: what,
                    );
                    expect(
                      v.chip,
                      _now(
                        chip,
                        enginePart:
                            engine == GateEngine.notResponding &&
                            e.status == GateStatus.active &&
                            !missing,
                        notSent: last == GatePressResult.notSent,
                      ),
                      reason: what,
                    );
                    // A cause only ever comes with nothing to press.
                    if (v.cause != null) {
                      expect(v.action, GateAction.none, reason: what);
                      expect(v.chip, GateChip.cantReachGate, reason: what);
                    }
                    checked++;
                  }
                }
              }
            }
          }
        }
      }
    }
    expect(
      checked,
      entries.length *
          GateEngine.values.length *
          2 *
          2 *
          3 *
          2 *
          _beforeResults.length *
          2,
    );
  });

  test('every state that pressed nothing still presses nothing', () {
    for (final engine in GateEngine.values.where(
      (e) => e != GateEngine.ready,
    )) {
      for (final missing in [false, true]) {
        for (final atHomeOnly in [false, true]) {
          final v = _v(
            _gate(input: 'open'),
            engine: engine,
            missing: missing,
            atHomeOnly: atHomeOnly,
            value: true,
          );
          expect(v.action, GateAction.none, reason: '$engine $missing');
          expect(
            v.chip,
            isIn(const {
              GateChip.cantReachGate,
              GateChip.atHomeOnly,
              GateChip.checking,
            }),
            reason: '$engine $missing $atHomeOnly',
          );
        }
      }
    }
  });
}
