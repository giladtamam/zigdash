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
    test('closed, open, closed: learnt', () {
      final l = const GateSensorLearner.start()
          .read(true)
          .read(false)
          .read(true);
      expect(l.stage, GateSensorStage.learnt);
      expect(l.closedValue, isTrue);
    });

    test('an inverted reed learns false as closed', () {
      final l = const GateSensorLearner.start()
          .read(false)
          .read(true)
          .read(false);
      expect(l.closedValue, isFalse);
      expect(l.stage, GateSensorStage.learnt);
    });

    test('repeats and non-boolean readings do not move it', () {
      var l = const GateSensorLearner.start().read(null).read('closed');
      expect(l.stage, GateSensorStage.waitingClosed);
      l = l.read(true).read(true);
      expect(l.stage, GateSensorStage.waitingOpen);
      l = l.read(false).read(false);
      expect(l.stage, GateSensorStage.waitingReturn);
      expect(l.read(true).read(false).stage, GateSensorStage.learnt);
    });
  });
}
