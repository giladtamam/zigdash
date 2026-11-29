import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_setup.dart';

final _t0 = DateTime.utc(2026, 11, 29, 12);
DateTime _at(int ms) => _t0.add(Duration(milliseconds: ms));

void main() {
  group('relay settings', () {
    test('inching ENABLE, 1 s, mode OFF; power-on off', () {
      expect(gateRelaySettings(1), {
        'inching_control_set': {
          'inching_control': 'ENABLE',
          'inching_time': 1,
          'inching_mode': 'OFF',
        },
        'power_on_behavior': 'off',
        'delayed_power_on_state': false,
      });
    });

    test('read back', () {
      expect(
        gateRelaySettingsReadBack({
          'power_on_behavior': 'off',
          'delayed_power_on_state': false,
        }),
        isTrue,
      );
      expect(gateRelaySettingsReadBack({'power_on_behavior': 'off'}), isTrue);
      expect(
        gateRelaySettingsReadBack({
          'power_on_behavior': 'off',
          'delayed_power_on_state': true,
        }),
        isFalse,
      );
      expect(
        gateRelaySettingsReadBack({'power_on_behavior': 'previous'}),
        isFalse,
      );
      expect(gateRelaySettingsReadBack({}), isFalse);
    });
  });

  group('test press', () {
    test('off by itself within pressSeconds + 1 s works', () {
      expect(
        judgeTestPress(onAt: _at(0), offAt: _at(1080), pressSeconds: 1),
        GateTestResult.works,
      );
      expect(
        judgeTestPress(onAt: _at(0), offAt: _at(2000), pressSeconds: 1),
        GateTestResult.works,
      );
    });

    test('late, never or backwards: did not end; no ON: no answer', () {
      expect(
        judgeTestPress(onAt: _at(0), offAt: _at(2001), pressSeconds: 1),
        GateTestResult.didNotEnd,
      );
      expect(
        judgeTestPress(onAt: _at(0), offAt: null, pressSeconds: 1),
        GateTestResult.didNotEnd,
      );
      expect(
        judgeTestPress(onAt: _at(500), offAt: _at(0), pressSeconds: 1),
        GateTestResult.didNotEnd,
      );
      expect(
        judgeTestPress(onAt: null, offAt: null, pressSeconds: 1),
        GateTestResult.noAnswer,
      );
    });
  });

  group('press twice', () {
    test('stopped or turned back: step-by-step', () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.stoppedOrTurnedBack);
      expect(c.stage, GateInputStage.done);
      expect(c.input, GateInput.step);
    });

    test('the second press waits 4 s after the first', () {
      final first = const GateInputCheck.start().pressed(_at(0));
      expect(first.secondPressFrom, _at(4000));
      expect(first.pressed(_at(3999)).stage, GateInputStage.secondPress);
      expect(first.pressed(_at(4000)).stage, GateInputStage.answer);
    });

    test('answers count only after both presses came back', () {
      const start = GateInputCheck.start();
      expect(
        start.answered(GateMoveAnswer.keptOpening).stage,
        GateInputStage.firstPress,
      );
      expect(
        start.pressed(_at(0)).answered(GateMoveAnswer.keptOpening).stage,
        GateInputStage.secondPress,
      );
    });

    test('kept opening, then stayed open on the fully open gate: OPEN', () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.keptOpening);
      expect(c.stage, GateInputStage.fullyOpenPress);
      expect(
        c.answeredOpen(GateOpenAnswer.stayedOpen).stage,
        GateInputStage.fullyOpenPress,
      );
      final open = c
          .pressed(_at(30000))
          .answeredOpen(GateOpenAnswer.stayedOpen);
      expect(open.input, GateInput.open);
    });

    test('the press on the fully open gate waits 10 s after the second', () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.keptOpening);
      expect(c.fullyOpenPressFrom, _at(14000));
      expect(c.pressed(_at(13999)).stage, GateInputStage.fullyOpenPress);
      expect(c.pressed(_at(14000)).stage, GateInputStage.fullyOpenAnswer);
    });

    test('kept opening, then closed on the fully open gate: step-by-step', () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.keptOpening)
          .pressed(_at(30000))
          .answeredOpen(GateOpenAnswer.closed);
      expect(c.input, GateInput.step);
    });

    test("didn't move: check the wiring", () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.didNotMove);
      expect(c.stage, GateInputStage.rewire);
      expect(c.input, isNull);
    });

    test('done stays done', () {
      final c = const GateInputCheck.start()
          .pressed(_at(0))
          .pressed(_at(4000))
          .answered(GateMoveAnswer.stoppedOrTurnedBack);
      expect(c.pressed(_at(9000)), same(c));
      expect(c.answered(GateMoveAnswer.keptOpening), same(c));
    });
  });

  group('door sensor', () {
    test('closed, a live open, closed again: learnt', () {
      final l = const GateSensorLearner.start()
          .closed(true)
          .live(false)
          .closedAgain(true);
      expect(l.stage, GateSensorStage.learnt);
      expect(l.closedValue, isTrue);
    });

    test('an inverted reed learns false as closed', () {
      final l = const GateSensorLearner.start()
          .closed(false)
          .live(true)
          .closedAgain(false);
      expect(l.closedValue, isFalse);
    });

    test('a stale "closed" value ends in a mismatch, never inverted', () {
      // The stored value says open (true) though the gate is closed: the
      // gate opens (true, no change), closes (false, live), and at "closed
      // again" the value is false, not the candidate.
      final l = const GateSensorLearner.start()
          .closed(true)
          .live(true)
          .live(false)
          .closedAgain(false);
      expect(l.stage, GateSensorStage.mismatch);
      expect(l.closedValue, isNull);
    });

    test('"closed again" before a live opposite does nothing', () {
      final l = const GateSensorLearner.start().closed(true).live(true);
      expect(l.closedAgain(true).stage, GateSensorStage.waitingOpen);
    });

    test('no reading yet, and non-boolean readings', () {
      expect(
        const GateSensorLearner.start().closed(null).stage,
        GateSensorStage.noReading,
      );
      expect(
        const GateSensorLearner.start().closed('closed').stage,
        GateSensorStage.noReading,
      );
      expect(
        const GateSensorLearner.start().closed(true).live('x').stage,
        GateSensorStage.waitingOpen,
      );
    });
  });
}
