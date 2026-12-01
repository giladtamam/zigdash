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
}) => gateTileView(
  e,
  engine: engine,
  missingOnHub: missing,
  atHomeOnly: atHomeOnly,
  sensorValue: value,
  sensorFresh: fresh,
  last: last,
  openUnconfirmed: openUnconfirmed,
);

void main() {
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
      ('not fresh', withSensor, true, false, GateChip.sensorSilent),
      ('no value yet', withSensor, null, true, GateChip.sensorSilent),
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
      expect(v.warning, GateWarning.opensStopsCloses);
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
        expect(view.chip, GateChip.sensorSilent);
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
          GateWarning.maybeOpen,
        ),
      );
    });

    test(
      "can't reach, late, no answer, another phone: try again if closed",
      () {
        for (final (r, chip) in [
          (GatePressResult.unreachable, GateChip.cantReach),
          (GatePressResult.late, GateChip.tooLate),
          (GatePressResult.noAnswer, GateChip.notResponding),
          (GatePressResult.pressedElsewhere, GateChip.pressedElsewhere),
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

    test('always hold: opens, stops or closes', () {
      expect(
        _v(g),
        const GateTileView(
          GateChip.noSensor,
          GateAction.hold,
          GateWarning.opensStopsCloses,
        ),
      );
      expect(
        _v(g, last: GatePressResult.unreachable),
        const GateTileView(
          GateChip.cantReach,
          GateAction.hold,
          GateWarning.opensStopsCloses,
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
        const GateTileView(GateChip.cantReach, GateAction.tryAgain),
      );
    });
  });

  group('presses off: never a plain switch', () {
    final g = _gate();

    test('Engine off, stopped, outdated', () {
      expect(
        _v(g, value: true, engine: GateEngine.off),
        const GateTileView(GateChip.engineOff, GateAction.turnOnEngine),
      );
      expect(
        _v(g, value: true, engine: GateEngine.stopped),
        const GateTileView(GateChip.engineStopped, GateAction.none),
      );
      expect(
        _v(g, value: true, engine: GateEngine.outdated),
        const GateTileView(GateChip.updateEngine, GateAction.none),
      );
    });

    test("not heard live yet: Checking…; away, hub off: Can't reach", () {
      expect(
        _v(g, value: true, engine: GateEngine.checking),
        const GateTileView(GateChip.checking, GateAction.none),
      );
      expect(
        _v(g, value: true, engine: GateEngine.cantReach),
        const GateTileView(GateChip.cantReach, GateAction.none),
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
        GateChip.cantReach,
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
        reason: "not known to be away: Can't reach home",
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
        const GateTileView(GateChip.missingOnHub, GateAction.none),
      );
      expect(
        _v(_gate(v: 2), value: true),
        const GateTileView(GateChip.updateApp, GateAction.none),
      );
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
        const GateTileView(GateChip.engineStopped, GateAction.none),
      );
      expect(
        _v(_gate(), value: true, last: GatePressResult.missingOnHub),
        const GateTileView(GateChip.missingOnHub, GateAction.none),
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
