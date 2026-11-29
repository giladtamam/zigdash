import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/signal_colors.dart';
import '../../core/theme/tokens.dart';
import 'gate.dart';
import 'gate_pin.dart';
import 'gate_setup.dart';

/// A door sensor the installer can pick in step 4.
typedef GateSensorChoice = ({String ieee, String name, String property});

/// What the setup needs from the Home (MQTT and the Engine), so the
/// screens can be tested without a hub. Wired in C5.
abstract interface class GateSetupPort {
  /// The Home already has a gate PIN (a second gate): step 1 asks for it
  /// instead of choosing one.
  bool get homeHasPin;

  /// Checks [pin] against the Home's gate PIN.
  Future<bool> checkPin(String pin);

  /// Writes [gateRelaySettings] and returns the relay's reported state
  /// afterwards.
  Future<Map<String, Object?>> writeRelaySettings(num pressSeconds);

  /// The layer-1 test press: a direct ON with no `on_time`; returns when
  /// the relay reported ON and OFF (null: not by `pressSeconds + 1 s`, and
  /// then the port has switched it off).
  Future<({DateTime? onAt, DateTime? offAt})> testPress(num pressSeconds);

  /// A press through the hub (`expect: any`); true when it came back
  /// Pressed.
  Future<bool> press();

  /// The Home's door sensors.
  List<GateSensorChoice> get sensors;

  /// Readings of [sensor]'s property.
  Stream<Object?> sensorValues(GateSensorChoice sensor);

  /// Sets the PIN first when [newPin], then marks the gate; true when the
  /// Engine accepted both.
  Future<bool> save({
    required GateInput input,
    required GateSensor? sensor,
    required String pin,
    required bool newPin,
  });
}

/// "This relay opens a gate" (docs/design/gate-press.md §3.2, the Setup
/// mockups): gate PIN, test press with the wire off, press twice, door
/// sensor. One step per screen, one main action each. Pops true once the
/// gate is saved on the hub.
class GateSetupScreen extends StatefulWidget {
  const GateSetupScreen({
    super.key,
    required this.port,
    this.pressSeconds = 1,
    this.now = DateTime.now,
  });

  final GateSetupPort port;
  final num pressSeconds;
  final DateTime Function() now;

  @override
  State<GateSetupScreen> createState() => _GateSetupScreenState();
}

class _GateSetupScreenState extends State<GateSetupScreen> {
  var _step = 0;
  String? _pin;
  GateInput? _input;

  void _next() => setState(() => _step++);

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop(false);
    } else {
      setState(() => _step--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final body = switch (_step) {
      0 => _PinStep(
        port: widget.port,
        onDone: (pin) {
          _pin = pin;
          _next();
        },
      ),
      1 => _TestStep(
        port: widget.port,
        pressSeconds: widget.pressSeconds,
        onDone: _next,
      ),
      2 => _InputStep(
        port: widget.port,
        now: widget.now,
        onRewire: () => setState(() => _step = 1),
        onDone: (input) {
          _input = input;
          _next();
        },
      ),
      _ => _SensorStep(
        port: widget.port,
        input: _input!,
        onSave: (sensor) => widget.port.save(
          input: _input!,
          sensor: sensor,
          pin: _pin!,
          newPin: !widget.port.homeHasPin,
        ),
        onSaved: () => Navigator.of(context).pop(true),
      ),
    };
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.gateSetupStep(_step + 1, 4),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: SignalColors.of(context).onStale,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _back,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(l10n.gateSetupBack),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: KeyedSubtree(key: ValueKey(_step), child: body),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The title, one line under it, the step's content, and its main button
/// at the bottom.
class _StepLayout extends StatelessWidget {
  const _StepLayout({
    required this.title,
    this.body,
    required this.children,
    this.action,
  });

  final String title;
  final String? body;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (body != null) ...[
                const SizedBox(height: 12),
                Text(
                  body!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    );
  }
}

/// The amber 56 px main button of a step.
class _MainButton extends StatelessWidget {
  const _MainButton({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(SignalRadii.button)),
        ),
        backgroundColor: roles.active,
        foregroundColor: roles.onActive,
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// A one-line result under an action: healthy or attention.
class _Status extends StatelessWidget {
  const _Status(this.text, {this.ok = false});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: ok ? roles.onHealthy : roles.onAttention,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// Step 1 ---------------------------------------------------------------------

class _PinStep extends StatefulWidget {
  const _PinStep({required this.port, required this.onDone});

  final GateSetupPort port;
  final ValueChanged<String> onDone;

  @override
  State<_PinStep> createState() => _PinStepState();
}

class _PinStepState extends State<_PinStep> {
  final _first = TextEditingController();
  final _again = TextEditingController();
  var _wrong = false;
  var _checking = false;

  @override
  void initState() {
    super.initState();
    _first.addListener(_changed);
    _again.addListener(_changed);
  }

  // Text edits only: focus and cursor moves notify too.
  var _seen = '';

  void _changed() {
    final now = '${_first.text}|${_again.text}';
    if (now == _seen) return;
    _seen = now;
    setState(() => _wrong = false);
  }

  @override
  void dispose() {
    _first.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _first.text;
    if (!widget.port.homeHasPin) {
      widget.onDone(pin);
      return;
    }
    setState(() => _checking = true);
    var ok = false;
    try {
      ok = await widget.port.checkPin(pin);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _checking = false;
      _wrong = !ok;
    });
    if (ok) widget.onDone(pin);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final existing = widget.port.homeHasPin;
    final valid = isValidGatePin(_first.text);
    final differ =
        !existing &&
        _again.text.length >= _first.text.length &&
        _again.text.isNotEmpty &&
        _again.text != _first.text;
    final ready = valid && (existing || _again.text == _first.text);
    return _StepLayout(
      title: existing ? l10n.gateSetupEnterPin : l10n.gateSetupChoosePin,
      body: existing ? null : l10n.gateSetupChoosePinBody,
      action: _MainButton(
        label: l10n.gateSetupNext,
        onPressed: ready && !_checking ? _submit : null,
      ),
      children: [
        _PinField(label: l10n.gateSetupPinLabel, controller: _first),
        if (!existing) ...[
          const SizedBox(height: 16),
          _PinField(label: l10n.gateSetupPinAgain, controller: _again),
          if (differ) _Status(l10n.gateSetupPinsDiffer),
        ],
        if (_wrong) _Status(l10n.gatePinWrong),
      ],
    );
  }
}

class _PinField extends StatelessWidget {
  const _PinField({required this.label, required this.controller});

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: true,
    keyboardType: TextInputType.number,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    style: Theme.of(context).textTheme.headlineSmall,
    decoration: InputDecoration(labelText: label, counterText: ''),
  );
}

// Step 2 ---------------------------------------------------------------------

enum _TestOutcome { works, didNotEnd, noAnswer, settings }

class _TestStep extends StatefulWidget {
  const _TestStep({
    required this.port,
    required this.pressSeconds,
    required this.onDone,
  });

  final GateSetupPort port;
  final num pressSeconds;
  final VoidCallback onDone;

  @override
  State<_TestStep> createState() => _TestStepState();
}

class _TestStepState extends State<_TestStep> {
  var _running = false;
  _TestOutcome? _outcome;
  Duration? _took;

  Future<void> _test() async {
    setState(() {
      _running = true;
      _outcome = null;
    });
    _TestOutcome outcome;
    Duration? took;
    try {
      final state = await widget.port.writeRelaySettings(widget.pressSeconds);
      if (!gateRelaySettingsReadBack(state)) {
        outcome = _TestOutcome.settings;
      } else {
        final r = await widget.port.testPress(widget.pressSeconds);
        outcome = switch (judgeTestPress(
          onAt: r.onAt,
          offAt: r.offAt,
          pressSeconds: widget.pressSeconds,
        )) {
          GateTestResult.works => _TestOutcome.works,
          GateTestResult.didNotEnd => _TestOutcome.didNotEnd,
          GateTestResult.noAnswer => _TestOutcome.noAnswer,
        };
        if (outcome == _TestOutcome.works) took = r.offAt!.difference(r.onAt!);
      }
    } catch (_) {
      outcome = _TestOutcome.noAnswer;
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _outcome = outcome;
      _took = took;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final works = _outcome == _TestOutcome.works;
    final seconds = _took == null
        ? ''
        : (_took!.inMilliseconds / 1000).toStringAsFixed(1);
    return _StepLayout(
      title: l10n.gateSetupTestTitle,
      body: l10n.gateSetupTestBody,
      action: works
          ? _MainButton(label: l10n.gateSetupNext, onPressed: widget.onDone)
          : _MainButton(
              label: _outcome == null
                  ? l10n.gateSetupTestButton
                  : l10n.gateSetupTestAgain,
              onPressed: _running ? null : _test,
            ),
      children: [
        if (_running) const LinearProgressIndicator(),
        if (_outcome != null)
          _Status(switch (_outcome!) {
            _TestOutcome.works => l10n.gateSetupTestWorks(seconds),
            _TestOutcome.didNotEnd => l10n.gateSetupTestDidNotEnd,
            _TestOutcome.noAnswer => l10n.gateSetupTestNoAnswer,
            _TestOutcome.settings => l10n.gateSetupTestSettings,
          }, ok: works),
      ],
    );
  }
}

// Step 3 ---------------------------------------------------------------------

class _InputStep extends StatefulWidget {
  const _InputStep({
    required this.port,
    required this.now,
    required this.onRewire,
    required this.onDone,
  });

  final GateSetupPort port;
  final DateTime Function() now;
  final VoidCallback onRewire;
  final ValueChanged<GateInput> onDone;

  @override
  State<_InputStep> createState() => _InputStepState();
}

class _InputStepState extends State<_InputStep> {
  var _check = const GateInputCheck.start();
  var _pressing = false;
  var _notPressed = false;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _press() async {
    setState(() {
      _pressing = true;
      _notPressed = false;
    });
    var ok = false;
    try {
      ok = await widget.port.press();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _pressing = false;
      if (ok) {
        _check = _check.pressed(widget.now());
      } else {
        _notPressed = true;
      }
    });
    _tick?.cancel();
    if (_check.stage == GateInputStage.secondPress) {
      // Redraws the countdown on the Press again button.
      _tick = Timer.periodic(const Duration(milliseconds: 250), (t) {
        if (!mounted || !_waiting) t.cancel();
        if (mounted) setState(() {});
      });
    }
  }

  bool get _waiting =>
      _check.stage == GateInputStage.secondPress &&
      widget.now().isBefore(_check.secondPressFrom!);

  void _set(GateInputCheck next) {
    setState(() => _check = next);
    if (next.stage == GateInputStage.rewire) widget.onRewire();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stage = _check.stage;
    Widget answer(String label, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(SignalRadii.button)),
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
    final left = _check.secondPressFrom == null
        ? 0
        : (_check.secondPressFrom!.difference(widget.now()).inMilliseconds /
                  1000)
              .ceil();
    final Widget? action = switch (stage) {
      GateInputStage.firstPress || GateInputStage.fullyOpenPress => _MainButton(
        label: l10n.gateSetupPress,
        onPressed: _pressing ? null : _press,
      ),
      GateInputStage.secondPress => _MainButton(
        label: _waiting
            ? l10n.gateSetupPressAgainIn(left)
            : l10n.gateSetupPressAgain,
        onPressed: _pressing || _waiting ? null : _press,
      ),
      GateInputStage.done => _MainButton(
        label: l10n.gateSetupNext,
        onPressed: () => widget.onDone(_check.input!),
      ),
      _ => null,
    };
    return _StepLayout(
      title: l10n.gateSetupInputTitle,
      body: switch (stage) {
        GateInputStage.fullyOpenPress ||
        GateInputStage.fullyOpenAnswer => l10n.gateSetupFullyOpenBody,
        _ => l10n.gateSetupInputBody,
      },
      action: action,
      children: [
        if (_pressing) const LinearProgressIndicator(),
        if (_notPressed) _Status(l10n.gateChipNotPressed),
        if (stage == GateInputStage.secondPress)
          _Status(l10n.gateSetupPress1Done, ok: true),
        if (stage == GateInputStage.answer) ...[
          Text(l10n.gateSetupAfterSecond),
          answer(
            l10n.gateSetupStopped,
            () => _set(_check.answered(GateMoveAnswer.stoppedOrTurnedBack)),
          ),
          answer(
            l10n.gateSetupKeptOpening,
            () => _set(_check.answered(GateMoveAnswer.keptOpening)),
          ),
          answer(
            l10n.gateSetupDidNotMove,
            () => _set(_check.answered(GateMoveAnswer.didNotMove)),
          ),
        ],
        if (stage == GateInputStage.fullyOpenAnswer) ...[
          Text(l10n.gateSetupAfterFullyOpen),
          answer(
            l10n.gateSetupStayedOpen,
            () => _set(_check.answeredOpen(GateOpenAnswer.stayedOpen)),
          ),
          answer(
            l10n.gateChipClosed,
            () => _set(_check.answeredOpen(GateOpenAnswer.closed)),
          ),
        ],
        if (stage == GateInputStage.done)
          _Status(
            _check.input == GateInput.open
                ? l10n.gateSetupInputOpen
                : l10n.gateSetupInputStep,
            ok: true,
          ),
      ],
    );
  }
}

// Step 4 ---------------------------------------------------------------------

class _SensorStep extends StatefulWidget {
  const _SensorStep({
    required this.port,
    required this.input,
    required this.onSave,
    required this.onSaved,
  });

  final GateSetupPort port;
  final GateInput input;
  final Future<bool> Function(GateSensor? sensor) onSave;
  final VoidCallback onSaved;

  @override
  State<_SensorStep> createState() => _SensorStepState();
}

class _SensorStepState extends State<_SensorStep> {
  // Index into the sensors; -1: no sensor.
  late int _choice = widget.port.sensors.isEmpty ? -1 : 0;
  var _learner = const GateSensorLearner.start();
  StreamSubscription<Object?>? _sub;
  var _saving = false;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _sub?.cancel();
    _sub = null;
    _learner = const GateSensorLearner.start();
    if (_choice < 0) return;
    _sub = widget.port.sensorValues(widget.port.sensors[_choice]).listen((v) {
      if (mounted) setState(() => _learner = _learner.read(v));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    GateSensor? sensor;
    if (_choice >= 0) {
      final s = widget.port.sensors[_choice];
      sensor = GateSensor(
        ieee: s.ieee,
        property: s.property,
        closedValue: _learner.closedValue,
      );
    }
    var ok = false;
    try {
      ok = await widget.onSave(sensor);
    } catch (_) {}
    if (!mounted) return;
    if (ok) {
      widget.onSaved();
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    final sensors = widget.port.sensors;
    final learnt = _learner.stage == GateSensorStage.learnt;
    final ready = _choice < 0 || learnt;
    Widget option(int index, String title, {String? subtitle, Widget? chip}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: RadioListTile<int>(
            value: index,
            enabled: !_saving,
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            secondary: chip,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(Radius.circular(20)),
              side: BorderSide(color: roles.hairline),
            ),
          ),
        );
    return _StepLayout(
      title: l10n.gateSetupSensorTitle,
      body: _choice < 0 ? null : l10n.gateSetupSensorBody,
      action: _MainButton(
        label: l10n.gateSetupDone,
        onPressed: ready && !_saving ? _save : null,
      ),
      children: [
        RadioGroup<int>(
          groupValue: _choice,
          onChanged: (v) => setState(() {
            _choice = v!;
            _listen();
          }),
          child: Column(
            children: [
              for (var i = 0; i < sensors.length; i++)
                option(
                  i,
                  sensors[i].name,
                  chip: i == _choice ? _SensorChip(learnt: learnt) : null,
                ),
              option(
                -1,
                l10n.gateSetupNoSensor,
                subtitle: widget.input == GateInput.step
                    ? l10n.gateSetupNoSensorStep
                    : null,
              ),
            ],
          ),
        ),
        if (_saving) const LinearProgressIndicator(),
        if (_failed) _Status(l10n.gateSetupSaveFailed),
      ],
    );
  }
}

class _SensorChip extends StatelessWidget {
  const _SensorChip({required this.learnt});

  final bool learnt;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    final l10n = context.l10n;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: learnt ? roles.healthy : roles.raised,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            learnt ? l10n.gateSetupSensorReady : l10n.gateSetupSensorWaiting,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: learnt
                  ? roles.onHealthy
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
