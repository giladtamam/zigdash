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

/// What has to change before a relay can become a gate (the setupBlockers
/// note): checked when setup opens, and the Engine refuses a mark anyway.
enum GateSetupBlocker {
  engineOff,
  engineOutdated,

  /// The Home's gate PIN is in a format only a newer ZigDash reads.
  appOutdated,
  notHome,
  usedByRule,
  inGroup,
}

/// Why the Engine refused a PIN or a mark.
enum GateSetupError {
  wrongPin,
  notHome,
  engineOff,

  /// OPEN input needs the guided presses within the last 10 min (§3.1).
  checkExpired,

  /// A rule, group or the like uses the relay.
  blocked,

  /// The Home already has a PIN (another phone set it): enter it instead.
  pinExists,
  noAnswer,
}

/// Which of the setup's marks [GateBeforeMark] is asked about
/// (docs/design/people-invite-simple.md A3).
enum GateMarkKind {
  /// The test press's step-by-step mark of a new relay.
  step,

  /// The input the guided presses found.
  input,

  /// The sensor step's save.
  sensor,

  /// A save on the gate's Buttons screen.
  buttons,
}

/// What a screen does about People before a mark ([GateBeforeMark]).
sealed class GateMarkGo {
  const GateMarkGo();
}

/// Send, and say nothing.
class GateMarkProceed extends GateMarkGo {
  const GateMarkProceed();
}

/// Send; once stored, say [gate] no longer opens for People.
class GateMarkTellAfter extends GateMarkGo {
  const GateMarkTellAfter(this.gate);
  final String gate;
}

/// Ask first: [gate] will stop opening for People. "Save anyway" sends,
/// Cancel sends nothing.
class GateMarkAskFirst extends GateMarkGo {
  const GateMarkAskFirst(this.gate);
  final String gate;
}

/// Asked right before each mark with what the mark will say: whether it
/// takes the gate off People (gate_people_guard.dart). The screens show
/// the line or the question.
typedef GateBeforeMark =
    GateMarkGo Function(
      GateMarkKind kind, {
      required GateInput input,
      required GateSensor? sensor,
      List<String>? buttons,
    });

/// After a mark that took [gate] off People: one line and OK.
Future<void> showGatePeopleStopped(BuildContext context, String gate) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(context.l10n.gatePeopleStopped(gate)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    );

/// Before a mark that would take [gate] off People: true for "Save
/// anyway"; Cancel, or the dialog dismissed, is false.
Future<bool> askGatePeopleWillStop(BuildContext context, String gate) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(context.l10n.gatePeopleWillStop(gate)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.connSaveAnyway),
          ),
        ],
      ),
    ) ==
    true;

/// How setup ended, for the caller to redraw the relay.
enum GateSetupResult {
  /// Left before anything was saved: still a plain relay.
  left,

  /// Left after the first mark: a gate with no sensor, stored step-by-step
  /// or, after the guided presses, OPEN (on step-by-step every press then
  /// needs the hold).
  leftAsGate,

  /// Left while the Engine still stores OPEN though the latest check said
  /// step-by-step (the re-mark was refused): the caller shows the gate as
  /// unfinished and keeps every press on this phone a hold until setup is
  /// run again.
  leftOpenUnconfirmed,

  /// Saved with its input and sensor.
  saved,
}

/// Where setup run again on a gate starts, after what blocks it (and the
/// PIN, when the Home has one).
enum GateSetupStart {
  /// Press twice: the input check, then the sensor (the gear).
  input,

  /// The door sensor (the gear's Door sensor).
  sensor,

  /// What keeps the hub from pressing (the gear's Turn on / Update): only
  /// the Engine and at-home blockers, the install started at once when it
  /// can be sent from here; closes as soon as nothing blocks.
  hub,
}

/// How [GateSetupPort.installEngine] ended.
enum GateEngineInstall {
  /// The hub took the Engine: the blockers are checked again.
  installed,

  /// Rules wait for the Engine (3.6.2): asked about in Automations, not
  /// here.
  needsUser,

  /// Not sent or not taken: away, external JavaScript off, refused or no
  /// answer.
  notSent,
}

/// [GateSetupPort.checkPin] found the Home's PIN in a format only a newer
/// ZigDash reads.
class GatePinFormatNewer implements Exception {
  const GatePinFormatNewer();
}

/// What the setup needs from the Home (MQTT and the Engine), so the
/// screens can be tested without a hub. The order follows §3.1: the PIN and
/// a step-by-step mark once the test press works (so the guided presses go
/// through the gate path), OPEN right after the guided presses, the sensor
/// last. Run again on a gate (the gate page's gear or Door sensor row), it
/// starts at the guided presses or the sensor and never at the test press.
abstract interface class GateSetupPort {
  /// The Home already has a gate PIN (a second gate, or another phone set
  /// one): step 1 asks for it instead of choosing one. Live: read from the
  /// retained `zigdash/gate/pinhash` each time.
  bool get homeHasPin;

  /// The Engine's retained copy shows this relay as a gate now (so a mark
  /// whose answer was lost still counts).
  bool get isGate;

  /// What blocks setup now; empty when nothing does. [hubOnly] (the gear's
  /// Turn on / Set up): only the Engine, the PIN format and being at home
  /// matter, so a missing device or group list doesn't make it fail.
  Future<Set<GateSetupBlocker>> blockers({bool hubOnly = false});

  /// Installs, updates or restarts the Engine for [GateSetupBlocker.engineOff]
  /// and [GateSetupBlocker.engineOutdated]; once the hub took it, returns
  /// after the Engine runs with gates (or a wait), so the next check sees it.
  Future<GateEngineInstall> installEngine();

  /// Whether [installEngine] can be sent, as the last [blockers] found: at
  /// home, an Engine phase it can save over, and no rules waiting for a
  /// first install. Otherwise the Engine is turned on from Automations.
  bool get engineInstallable;

  /// Checks [pin] against the Home's gate PIN; throws when the hub doesn't
  /// answer.
  Future<bool> checkPin(String pin);

  /// Writes [gateRelaySettings] and returns the relay's state as it
  /// reported it after the write.
  Future<Map<String, Object?>> writeRelaySettings(num pressSeconds);

  /// The layer-1 test press: a direct ON with no `on_time`; returns when
  /// the relay reported ON and OFF (null: not by `pressSeconds + 1 s`, and
  /// then the port has switched it off).
  Future<({DateTime? onAt, DateTime? offAt})> testPress(num pressSeconds);

  /// `zigdash/gate/<ieee>/mark`, with [pin] when the Home has one (v1
  /// sets none, §3.4c); null when the Engine stored it.
  Future<GateSetupError?> mark({
    required GateInput input,
    required GateSensor? sensor,
    String? pin,
    List<String>? buttons,
  });

  /// A guided press through the hub (`check: true`, `expect: any`); true
  /// when it came back Pressed.
  Future<bool> press();

  /// The Home's door sensors.
  List<GateSensorChoice> get sensors;

  /// [sensor]'s current value as last reported (null: none yet).
  Object? sensorValueNow(GateSensorChoice sensor);

  /// [sensor]'s new reports only: never a replay of its stored state.
  Stream<Object?> sensorReadings(GateSensorChoice sensor);
}

/// "This relay opens a gate" (docs/design/gate-press.md §3.2, the Setup
/// mockups): what blocks it first, then gate PIN, test press with the wire
/// off, press twice, door sensor. One step per screen, one main action
/// each; Back is off while something is in progress. Pops a
/// [GateSetupResult].
class GateSetupScreen extends StatefulWidget {
  const GateSetupScreen({
    super.key,
    required this.port,
    this.pressSeconds = 1,
    this.now = DateTime.now,
    this.onOpenAutomations,
    this.existing,
    this.start = GateSetupStart.input,
    this.openUnconfirmed = false,
    this.beforeMark,
  });

  final GateSetupPort port;
  final num pressSeconds;
  final DateTime Function() now;

  /// Asked before each mark whether it takes the gate off People; null:
  /// never (A3).
  final GateBeforeMark? beforeMark;

  /// The gate as the hub has it, when setup is run again on one: no test
  /// press, its input and sensor kept until changed here.
  final Gate? existing;

  /// Where a run on [existing] starts.
  final GateSetupStart start;

  /// This phone keeps every press of [existing] a hold (an OPEN input the
  /// latest check didn't confirm): the run starts at the input check
  /// whatever [start] says, since only that check may end the hold.
  final bool openUnconfirmed;

  /// After the setup has closed: where the Engine is turned on when it
  /// can't be from here. Null hides the way (a kiosk).
  final VoidCallback? onOpenAutomations;

  @override
  State<GateSetupScreen> createState() => _GateSetupScreenState();
}

class _GateSetupScreenState extends State<GateSetupScreen> {
  // -1: what blocks setup.
  var _step = -1;
  var _busy = false;
  // The Home's gate PIN, entered on step 1 when it has one.
  String? _pin;
  // The Engine stored the step-by-step mark (or it was a gate already).
  late var _marked = widget.existing != null;
  // The input the Engine has stored for this relay now, and the one the
  // latest check found.
  late GateInput? _stored = widget.existing?.input;
  GateInput? _wanted;
  // The step a marked relay starts at instead of the test press: the
  // input check, or for a run on a gate from its Door sensor row the
  // sensor.
  late final int _start =
      widget.existing != null &&
          widget.start == GateSetupStart.sensor &&
          !widget.openUnconfirmed
      ? 3
      : 2;

  bool get _openUnconfirmed =>
      _stored == GateInput.open && _wanted == GateInput.step;

  /// Only what keeps the hub from pressing (the gear): never a step.
  bool get _hubOnly =>
      widget.existing != null && widget.start == GateSetupStart.hub;
  // Set when the Engine refused: why step 1 or the blockers screen shows.
  String? _pinMessage;
  var _engineBlocked = false;
  // The Engine asked for a PIN, even if the retained hash is late.
  var _pinExists = false;
  // The step to return to after the PIN or blockers screen.
  int? _resume;
  // Why step 3 is shown again (the OPEN check expired at the last save).
  String? _inputMessage;
  late GateInput? _input = widget.existing?.input;

  void _go(int step) => setState(() {
    // No PIN on the Home: no PIN step (v1 sets none, §3.4c).
    if (step == 0 && !_pinKnown) step = 1;
    // Once the relay is a gate, never the direct test press again (§3.2
    // layer 1), whatever route asks for it: the step it starts at instead.
    _step = _marked && step == 1 ? _start : step;
  });

  /// [fn] only while step [step] is the one shown: a late answer from a
  /// step that has been left (a double tap) moves nothing.
  VoidCallback _from(int step, VoidCallback fn) => () {
    if (mounted && _step == step) fn();
  };

  ValueChanged<T> _fromV<T>(int step, ValueChanged<T> fn) => (v) {
    if (mounted && _step == step) fn(v);
  };

  void _setBusy(bool busy) {
    if (mounted && busy != _busy) setState(() => _busy = busy);
  }

  /// Saved on the sensor step. A run on a gate that skipped the input check
  /// (the Door sensor row) saved only its sensor: it says nothing about the
  /// input, so it never ends this phone's OPEN-unconfirmed hold.
  GateSetupResult get _savedAs =>
      widget.existing == null || (_wanted != null && _wanted == _stored)
      ? GateSetupResult.saved
      : GateSetupResult.leftAsGate;

  GateSetupResult get _leftAs => !_marked && !widget.port.isGate
      ? GateSetupResult.left
      : _openUnconfirmed
      ? GateSetupResult.leftOpenUnconfirmed
      : GateSetupResult.leftAsGate;

  void _back() {
    if (_busy) return;
    if (_step <= 0 ||
        (_step == 1 && !_pinKnown) ||
        (_marked && _step <= _start)) {
      // Already a gate: never back to the direct test press (§3.2 layer
      // 1 is for relays that aren't gates yet).
      Navigator.of(context).pop(_leftAs);
    } else {
      _go(_step - 1);
    }
  }

  /// Leaves setup as Back would, then opens Automations.
  void _openAutomations() {
    final open = widget.onOpenAutomations;
    if (_busy || open == null) return;
    Navigator.of(context).pop(_leftAs);
    open();
  }

  // People was told in this run (the line shown, or Save anyway answered):
  // nothing more is said. The hub's People state may still list the gate
  // (an Engine before 3.17.0 doesn't publish it again after a change), and
  // a save sent back through the PIN step would ask again.
  var _peopleTold = false;

  /// What [GateSetupScreen.beforeMark] says about this mark (A3).
  GateMarkGo _people(
    GateMarkKind kind, {
    required GateInput input,
    required GateSensor? sensor,
  }) => _peopleTold
      ? const GateMarkProceed()
      : widget.beforeMark?.call(kind, input: input, sensor: sensor) ??
            const GateMarkProceed();

  /// Once [err] says the mark was stored, the line [go] asks for, if any:
  /// over the step that comes next (not awaited, so the step that sent the
  /// mark doesn't stay busy under it).
  void _tellAfter(GateMarkGo go, GateSetupError? err) {
    if (err != null || go is! GateMarkTellAfter || !mounted) return;
    _peopleTold = true;
    unawaited(showGatePeopleStopped(context, go.gate));
  }

  /// After the test press works: a step-by-step mark, so the guided
  /// presses go through the gate path. No PIN is ever set here.
  Future<GateSetupError?> _markStep() async {
    // A new relay is no one's gate: People never speaks here in practice.
    final go = _people(GateMarkKind.step, input: GateInput.step, sensor: null);
    var err = await widget.port.mark(
      input: GateInput.step,
      sensor: null,
      pin: _pin,
    );
    // Stored, but the answer was lost: the retained copy says so.
    if (err == GateSetupError.noAnswer && widget.port.isGate) err = null;
    if (err == null) {
      _marked = true;
      _stored = GateInput.step;
    }
    _tellAfter(go, err);
    return err;
  }

  /// After the guided presses: the Engine stores what the latest check
  /// found, so an OPEN from an earlier run never outlives a step-by-step
  /// answer (§3.2: "step-by-step and stays so"). Always sent, even when it
  /// takes the gate off People: the line says so once it's stored.
  Future<GateSetupError?> _markInput(GateInput input) async {
    _wanted = input;
    if (input == _stored) return null;
    // A gate's sensor stays until the sensor step changes it.
    final sensor = widget.existing?.sensor;
    final go = _people(GateMarkKind.input, input: input, sensor: sensor);
    final err = await widget.port.mark(input: input, sensor: sensor, pin: _pin);
    if (err == null) _stored = input;
    _tellAfter(go, err);
    return err;
  }

  /// Before the sensor step's save, and before it shows as saving: when
  /// the save would take the gate off People, asks first. True to save;
  /// Cancel (or the question dismissed) sends nothing.
  Future<bool> _sensorGo(GateSensor? sensor) async {
    final go = _people(GateMarkKind.sensor, input: _input!, sensor: sensor);
    if (go is! GateMarkAskFirst) return true;
    if (!mounted || !await askGatePeopleWillStop(context, go.gate)) {
      return false;
    }
    _peopleTold = true;
    return true;
  }

  /// Step 1 asks for the Home's PIN only when it has one (set earlier),
  /// however this phone learnt it.
  bool get _pinKnown => widget.port.homeHasPin || _pinExists;

  /// Whether the Engine's [err] sends setup to the PIN or blockers screen.
  static bool _reroutes(GateSetupError err) =>
      err == GateSetupError.blocked ||
      err == GateSetupError.pinExists ||
      err == GateSetupError.wrongPin;

  /// The Engine refused a PIN or mark made on step [from]: fix it there,
  /// then come back to [from].
  void _refused(GateSetupError err, int from) {
    _resume = from;
    _inputMessage = null;
    if (err == GateSetupError.blocked) {
      _engineBlocked = true;
      _go(-1);
    } else {
      if (err == GateSetupError.pinExists || err == GateSetupError.wrongPin) {
        _pinExists = true;
      }
      // Sent without a PIN: the Home has one this phone didn't know of (an
      // Engine before pin_exists on /mark said wrong_pin).
      _pinMessage = _errorText(
        err == GateSetupError.wrongPin && _pin == null
            ? GateSetupError.pinExists
            : err,
        context,
      );
      _go(0);
    }
  }

  void _resumeOr(int step) {
    final to = _resume ?? step;
    _resume = null;
    _go(to);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final port = widget.port;
    final body = switch (_step) {
      -1 => _BlockersStep(
        port: port,
        engineBlocked: _engineBlocked,
        hubOnly: _hubOnly,
        onOpenAutomations: widget.onOpenAutomations == null
            ? null
            : _openAutomations,
        onClear: _from(-1, () {
          if (_hubOnly) {
            Navigator.of(context).pop(_leftAs);
            return;
          }
          _engineBlocked = false;
          // Back to the step the Engine refused, unless the PIN is still
          // to be chosen.
          _resumeOr(0);
        }),
      ),
      0 => _PinStep(
        port: port,
        message: _pinMessage,
        onBusy: _setBusy,
        onDone: _fromV(0, (String pin) {
          _pin = pin;
          _pinMessage = null;
          _resumeOr(1);
        }),
      ),
      1 => _TestStep(
        port: port,
        pressSeconds: widget.pressSeconds,
        onBusy: _setBusy,
        markStep: _markStep,
        onRefused: _fromV(1, (GateSetupError err) => _refused(err, 1)),
        onDone: _from(1, () => _go(2)),
      ),
      2 => _InputStep(
        port: port,
        now: widget.now,
        onBusy: _setBusy,
        markInput: _markInput,
        stillOpen: () => _openUnconfirmed,
        again: widget.existing != null,
        message: _inputMessage,
        onRefused: _fromV(2, (GateSetupError err) => _refused(err, 2)),
        onDone: _fromV(2, (GateInput input) {
          _inputMessage = null;
          _input = input;
          _go(3);
        }),
      ),
      _ => _SensorStep(
        port: port,
        input: _input!,
        kept: widget.existing?.sensor?.ieee,
        onBusy: _setBusy,
        before: _sensorGo,
        onSave: (sensor) =>
            port.mark(input: _input!, sensor: sensor, pin: _pin),
        onRefused: _fromV(3, (GateSetupError err) {
          if (err == GateSetupError.checkExpired) {
            // OPEN needs the guided presses again.
            _inputMessage = _errorText(err, context);
            _go(2);
          } else {
            _refused(err, 3);
          }
        }),
        onSaved: _from(3, () => Navigator.of(context).pop(_savedAs)),
      ),
    };
    return PopScope(
      canPop: false,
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
                    // No step counter: the blockers and PIN screens come and
                    // go, so any count would be wrong.
                    const Spacer(),
                    TextButton(
                      onPressed: _busy ? null : _back,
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

String _errorText(GateSetupError e, BuildContext context) {
  final l10n = context.l10n;
  return switch (e) {
    GateSetupError.wrongPin => l10n.gatePinWrong,
    GateSetupError.notHome => l10n.gateSetupBlockNotHome,
    GateSetupError.engineOff => l10n.gateSetupBlockEngineOff,
    GateSetupError.checkExpired => l10n.gateSetupErrExpired,
    GateSetupError.blocked => l10n.gateSetupBlockRule,
    GateSetupError.pinExists => l10n.gateSetupErrPinExists,
    GateSetupError.noAnswer => l10n.gateSetupErrNoAnswer,
  };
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

// What blocks setup ----------------------------------------------------------

class _BlockersStep extends StatefulWidget {
  const _BlockersStep({
    required this.port,
    required this.engineBlocked,
    required this.onClear,
    this.hubOnly = false,
    this.onOpenAutomations,
  });

  final GateSetupPort port;
  final VoidCallback? onOpenAutomations;

  /// The gear's Turn on / Update: only the Engine and being at home count,
  /// and the install starts by itself once (the tap that opened it asked).
  final bool hubOnly;

  /// The Engine refused the mark: stay here even if the check finds
  /// nothing, so it can't loop back silently.
  final bool engineBlocked;
  final VoidCallback onClear;

  @override
  State<_BlockersStep> createState() => _BlockersStepState();
}

class _BlockersStepState extends State<_BlockersStep> {
  Set<GateSetupBlocker>? _blockers;
  var _noAnswer = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  var _checkedOnce = false;
  var _checking = false;
  var _autoInstalled = false;

  static const _hubBlockers = {
    GateSetupBlocker.engineOff,
    GateSetupBlocker.engineOutdated,
    GateSetupBlocker.notHome,
  };

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    setState(() {
      _blockers = null;
      _noAnswer = false;
    });
    Set<GateSetupBlocker>? found;
    try {
      found = await widget.port.blockers(hubOnly: widget.hubOnly);
      if (widget.hubOnly) found = found.intersection(_hubBlockers);
    } catch (_) {}
    if (!mounted) return;
    _checking = false;
    final firstAfterRefusal = widget.engineBlocked && !_checkedOnce;
    _checkedOnce = true;
    if (found != null && found.isEmpty && !firstAfterRefusal) {
      widget.onClear();
      return;
    }
    setState(() {
      _blockers = found ?? const {};
      _noAnswer = found == null;
    });
    if (widget.hubOnly &&
        !_autoInstalled &&
        found != null &&
        !found.contains(GateSetupBlocker.notHome) &&
        (found.contains(GateSetupBlocker.engineOff) ||
            found.contains(GateSetupBlocker.engineOutdated)) &&
        widget.port.engineInstallable) {
      _autoInstalled = true;
      await _install();
    }
  }

  var _installing = false;

  /// Turn on / Update: once the hub took the Engine, checks again; else the
  /// line stays (rules waiting for it are asked about in Automations).
  Future<void> _install() async {
    if (_installing || _checking) return;
    setState(() => _installing = true);
    var result = GateEngineInstall.notSent;
    try {
      result = await widget.port.installEngine();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _installing = false;
      _toAutomations = result != GateEngineInstall.installed;
    });
    if (result == GateEngineInstall.installed) await _check();
  }

  /// The install can't be sent from here (consent, waiting rules, an old
  /// Zigbee2MQTT) or wasn't taken: Automations instead.
  var _toAutomations = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final blockers = _blockers;
    if (blockers == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _StepLayout(
      title: l10n.gateSetupBlockersTitle,
      action: _MainButton(
        label: l10n.gateSetupCheckAgain,
        onPressed: _installing ? null : _check,
      ),
      children: [
        if (_noAnswer) _Status(l10n.gateSetupErrNoAnswer),
        if (widget.engineBlocked && blockers.isEmpty)
          _Status(l10n.gateSetupBlockRule),
        for (final b in GateSetupBlocker.values)
          if (blockers.contains(b)) ...[
            _Status(switch (b) {
              GateSetupBlocker.engineOff => l10n.gateSetupBlockEngineOff,
              GateSetupBlocker.engineOutdated => l10n.gateCauseHubOutdated,
              GateSetupBlocker.appOutdated => l10n.gateChipUpdateApp,
              GateSetupBlocker.notHome => l10n.gateSetupBlockNotHome,
              GateSetupBlocker.usedByRule => l10n.gateSetupBlockRule,
              GateSetupBlocker.inGroup => l10n.gateSetupBlockGroup,
            }),
            // Installing goes over Zigbee2MQTT's bridge: at home only.
            if ((b == GateSetupBlocker.engineOff ||
                    b == GateSetupBlocker.engineOutdated) &&
                !blockers.contains(GateSetupBlocker.notHome))
              if (!_toAutomations && widget.port.engineInstallable)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    onPressed: _installing ? null : _install,
                    child: Text(
                      b == GateSetupBlocker.engineOff
                          ? l10n.gateEngineTurnOn
                          : l10n.gateEngineUpdate,
                    ),
                  ),
                )
              else if (widget.onOpenAutomations != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    onPressed: _installing ? null : widget.onOpenAutomations,
                    child: Text(l10n.gateOpenAutomations),
                  ),
                ),
          ],
        if (_installing) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }
}

// Step 1 ---------------------------------------------------------------------

class _PinStep extends StatefulWidget {
  const _PinStep({
    required this.port,
    required this.message,
    required this.onBusy,
    required this.onDone,
  });

  final GateSetupPort port;

  /// Why setup came back here (the Engine asked for the PIN).
  final String? message;
  final ValueChanged<bool> onBusy;
  final ValueChanged<String> onDone;

  @override
  State<_PinStep> createState() => _PinStepState();
}

/// The Home's gate PIN, set earlier: entered and checked here. v1 never
/// chooses one (§3.4c).
class _PinStepState extends State<_PinStep> {
  final _pin = TextEditingController();
  late String? _error = widget.message;
  var _checking = false;
  // Text edits only: focus and cursor moves notify too.
  var _seen = '';

  @override
  void initState() {
    super.initState();
    _pin.addListener(_changed);
  }

  void _changed() {
    if (_pin.text == _seen) return;
    _seen = _pin.text;
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_checking) return;
    final pin = _pin.text;
    setState(() => _checking = true);
    widget.onBusy(true);
    bool? ok;
    var newer = false;
    try {
      ok = await widget.port.checkPin(pin);
    } on GatePinFormatNewer {
      newer = true;
    } catch (_) {}
    widget.onBusy(false);
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _checking = false;
      _error = newer
          ? l10n.gateChipUpdateApp
          : ok == null
          ? l10n.gateSetupErrNoAnswer
          : (ok ? null : l10n.gatePinWrong);
    });
    if (ok == true) widget.onDone(pin);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ready = isValidGatePin(_pin.text);
    return _StepLayout(
      title: l10n.gateSetupEnterPin,
      action: _MainButton(
        label: l10n.gateSetupNext,
        onPressed: ready && !_checking ? _submit : null,
      ),
      children: [
        _PinField(label: l10n.gateSetupPinLabel, controller: _pin),
        if (_checking) const LinearProgressIndicator(),
        if (_error != null) _Status(_error!),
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
    required this.onBusy,
    required this.markStep,
    required this.onRefused,
    required this.onDone,
  });

  final GateSetupPort port;
  final num pressSeconds;
  final ValueChanged<bool> onBusy;
  final Future<GateSetupError?> Function() markStep;
  final ValueChanged<GateSetupError> onRefused;
  final VoidCallback onDone;

  @override
  State<_TestStep> createState() => _TestStepState();
}

class _TestStepState extends State<_TestStep> {
  var _running = false;
  _TestOutcome? _outcome;
  Duration? _took;
  String? _saveError;

  Future<void> _test() async {
    if (_running) return;
    setState(() {
      _running = true;
      _outcome = null;
      _saveError = null;
    });
    widget.onBusy(true);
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
    widget.onBusy(false);
    if (!mounted) return;
    setState(() {
      _running = false;
      _outcome = outcome;
      _took = took;
    });
  }

  Future<void> _next() async {
    if (_running) return;
    setState(() {
      _running = true;
      _saveError = null;
    });
    widget.onBusy(true);
    GateSetupError? err;
    try {
      err = await widget.markStep();
    } catch (_) {
      err = GateSetupError.noAnswer;
    }
    widget.onBusy(false);
    if (!mounted) return;
    if (err == null) {
      widget.onDone();
      return;
    }
    if (_GateSetupScreenState._reroutes(err)) {
      widget.onRefused(err);
      return;
    }
    setState(() {
      _running = false;
      _saveError = _errorText(err!, context);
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
          ? _MainButton(
              label: l10n.gateSetupNext,
              onPressed: _running ? null : _next,
            )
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
        if (_saveError != null) _Status(_saveError!),
      ],
    );
  }
}

// Step 3 ---------------------------------------------------------------------

class _InputStep extends StatefulWidget {
  const _InputStep({
    required this.port,
    required this.now,
    required this.onBusy,
    required this.markInput,
    required this.stillOpen,
    this.again = false,
    this.message,
    required this.onRefused,
    required this.onDone,
  });

  final GateSetupPort port;
  final DateTime Function() now;
  final ValueChanged<bool> onBusy;
  final Future<GateSetupError?> Function(GateInput input) markInput;

  /// The Engine still stores OPEN though this check said step-by-step.
  final bool Function() stillOpen;

  /// Run again on a gate: its wire was never disconnected, so the body
  /// doesn't say to connect it.
  final bool again;

  /// Why this step is shown again.
  final String? message;
  final ValueChanged<GateSetupError> onRefused;
  final ValueChanged<GateInput> onDone;

  @override
  State<_InputStep> createState() => _InputStepState();
}

class _InputStepState extends State<_InputStep> {
  var _check = const GateInputCheck.start();
  var _pressing = false;
  var _notPressed = false;
  // "Didn't move": the relay is a gate by now, so no direct test press;
  // check the wiring and press twice again.
  var _rewire = false;
  late String? _saveError = widget.message;
  Timer? _tick;
  // Whether the last build drew a countdown.
  var _shownWaiting = false;

  @override
  void initState() {
    super.initState();
    // Redraws the countdowns on the press buttons.
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final waiting = _waitUntil != null;
      // While counting down, and once more when the screen still shows a
      // wait that has ended, so the button wakes up.
      if (mounted && (waiting || _shownWaiting)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// When the next press may be sent, while that is still ahead.
  DateTime? get _waitUntil {
    final from = switch (_check.stage) {
      GateInputStage.secondPress => _check.secondPressFrom,
      GateInputStage.fullyOpenPress => _check.fullyOpenPressFrom,
      _ => null,
    };
    return from != null && widget.now().isBefore(from) ? from : null;
  }

  Future<void> _press() async {
    // One press per tap: a second would stop the gate and spoil the check.
    if (_pressing) return;
    setState(() {
      _pressing = true;
      _notPressed = false;
      _rewire = false;
    });
    widget.onBusy(true);
    var ok = false;
    try {
      ok = await widget.port.press();
    } catch (_) {}
    widget.onBusy(false);
    if (!mounted) return;
    setState(() {
      _pressing = false;
      if (ok) {
        _check = _check.pressed(widget.now());
      } else {
        _notPressed = true;
      }
    });
  }

  void _set(GateInputCheck next) {
    // A second tap on the same answer changes nothing.
    if (identical(next, _check)) return;
    setState(() {
      _rewire = next.stage == GateInputStage.rewire;
      _check = _rewire ? const GateInputCheck.start() : next;
    });
  }

  Future<void> _next() async {
    if (_pressing) return;
    final input = _check.input!;
    setState(() {
      _pressing = true;
      _saveError = null;
    });
    widget.onBusy(true);
    GateSetupError? err;
    try {
      err = await widget.markInput(input);
    } catch (_) {
      err = GateSetupError.noAnswer;
    }
    widget.onBusy(false);
    if (!mounted) return;
    if (err == null) {
      widget.onDone(input);
      return;
    }
    if (_GateSetupScreenState._reroutes(err)) {
      widget.onRefused(err);
      return;
    }
    setState(() {
      _pressing = false;
      _saveError = _errorText(err!, context);
      // Too long since the presses: press twice again.
      if (err == GateSetupError.checkExpired) {
        _check = const GateInputCheck.start();
      }
    });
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
    final until = _waitUntil;
    _shownWaiting = until != null;
    final left = until == null
        ? 0
        : (until.difference(widget.now()).inMilliseconds / 1000).ceil();
    final Widget? action = switch (stage) {
      GateInputStage.firstPress => _MainButton(
        label: l10n.gateSetupPress,
        onPressed: _pressing ? null : _press,
      ),
      GateInputStage.secondPress => _MainButton(
        label: until != null
            ? l10n.gateSetupPressAgainIn(left)
            : l10n.gateSetupPressAgain,
        onPressed: _pressing || until != null ? null : _press,
      ),
      GateInputStage.fullyOpenPress => _MainButton(
        label: until != null
            ? l10n.gateSetupPressAgainIn(left)
            : l10n.gateSetupFullyOpenPress,
        onPressed: _pressing || until != null ? null : _press,
      ),
      GateInputStage.done => _MainButton(
        label: l10n.gateSetupNext,
        onPressed: _pressing ? null : _next,
      ),
      _ => null,
    };
    return _StepLayout(
      title: l10n.gateSetupInputTitle,
      body: switch (stage) {
        GateInputStage.fullyOpenPress ||
        GateInputStage.fullyOpenAnswer => l10n.gateSetupFullyOpenBody,
        _ when widget.again => l10n.gateSetupInputBodyAgain,
        _ => l10n.gateSetupInputBody,
      },
      action: action,
      children: [
        if (_pressing) const LinearProgressIndicator(),
        if (_notPressed) _Status(l10n.gateChipNotPressed),
        if (_rewire) _Status(l10n.gateSetupRewire),
        if (_saveError != null) _Status(_saveError!),
        if (_saveError != null && widget.stillOpen())
          _Status(l10n.gateSetupStillOpen),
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
    this.kept,
    required this.onBusy,
    this.before,
    required this.onSave,
    required this.onRefused,
    required this.onSaved,
  });

  final GateSetupPort port;
  final GateInput input;

  /// A gate's current sensor, chosen first when the Home still lists it.
  final String? kept;
  final ValueChanged<bool> onBusy;

  /// Asked before the save starts (A3's "will stop opening for People");
  /// false sends nothing and leaves the step as it is.
  final Future<bool> Function(GateSensor? sensor)? before;
  final Future<GateSetupError?> Function(GateSensor? sensor) onSave;
  final ValueChanged<GateSetupError> onRefused;
  final VoidCallback onSaved;

  @override
  State<_SensorStep> createState() => _SensorStepState();
}

class _SensorStepState extends State<_SensorStep> {
  // The chosen sensor's ieee; null: no sensor; [_unchosen]: nothing yet.
  late String? _choice = _first();

  /// A gate's sensor the Home no longer lists: nothing is chosen (and
  /// there's no Done) until the user picks, so one tap can't remove it.
  static const _unchosen = '';

  String? _first() {
    final sensors = widget.port.sensors;
    final kept = widget.kept;
    if (kept != null) {
      for (final s in sensors) {
        if (normalizeIeee(s.ieee) == normalizeIeee(kept)) return s.ieee;
      }
      return _unchosen;
    }
    return sensors.isEmpty ? null : sensors.first.ieee;
  }

  var _learner = const GateSensorLearner.start();
  StreamSubscription<Object?>? _sub;
  var _saving = false;
  // The People question is up: a second tap on Done asks nothing more.
  var _asking = false;
  String? _error;

  GateSensorChoice? get _sensor {
    for (final s in widget.port.sensors) {
      if (s.ieee == _choice) return s;
    }
    return null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _choose(String? ieee) {
    _sub?.cancel();
    _sub = null;
    setState(() {
      _choice = ieee;
      _learner = const GateSensorLearner.start();
      _error = null;
    });
  }

  /// "It's fully closed": the current value is the candidate, then only new
  /// reports count.
  void _closed() {
    final sensor = _sensor;
    if (sensor == null) return;
    _sub?.cancel();
    final learner = const GateSensorLearner.start().closed(
      widget.port.sensorValueNow(sensor),
    );
    setState(() {
      _learner = learner;
      _error = null;
    });
    if (learner.stage != GateSensorStage.waitingOpen) return;
    _sub = widget.port.sensorReadings(sensor).listen((v) {
      if (mounted) setState(() => _learner = _learner.live(v));
    }, onError: (_) {});
  }

  void _closedAgain() {
    final sensor = _sensor;
    if (sensor == null) return;
    _sub?.cancel();
    _sub = null;
    setState(
      () => _learner = _learner.closedAgain(widget.port.sensorValueNow(sensor)),
    );
  }

  Future<void> _save() async {
    if (_saving || _asking) return;
    final sensor = _sensor;
    final gateSensor = sensor == null
        ? null
        : GateSensor(
            ieee: sensor.ieee,
            property: sensor.property,
            closedValue: _learner.closedValue,
          );
    if (widget.before case final before?) {
      _asking = true;
      final bool go;
      try {
        go = await before(gateSensor);
      } finally {
        _asking = false;
      }
      if (!go || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    widget.onBusy(true);
    GateSetupError? err;
    try {
      err = await widget.onSave(gateSensor);
    } catch (_) {
      err = GateSetupError.noAnswer;
    }
    widget.onBusy(false);
    if (!mounted) return;
    if (err == null) {
      widget.onSaved();
      return;
    }
    if (_GateSetupScreenState._reroutes(err) ||
        err == GateSetupError.checkExpired) {
      widget.onRefused(err);
      return;
    }
    setState(() {
      _saving = false;
      _error = _errorText(err!, context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    final sensors = widget.port.sensors;
    final stage = _learner.stage;
    final learnt = stage == GateSensorStage.learnt;
    final noSensor = _choice == null;
    Widget option(
      String? ieee,
      String title, {
      String? subtitle,
      Widget? chip,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RadioListTile<String?>(
        value: ieee,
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
    final Widget? action;
    if (_choice == _unchosen) {
      action = null;
    } else if (noSensor || learnt) {
      action = _MainButton(
        label: l10n.gateSetupDone,
        onPressed: _saving ? null : _save,
      );
    } else if (stage == GateSensorStage.waitingOpen ||
        stage == GateSensorStage.sawOpen) {
      action = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // No report coming (a sensor that only reports on change, or
          // the gate was open): begin the cycle again.
          TextButton(
            onPressed: () => _choose(_choice),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(l10n.gateSetupStartAgain),
          ),
          _MainButton(
            label: l10n.gateSetupSensorClosedAgain,
            onPressed: stage == GateSensorStage.sawOpen ? _closedAgain : null,
          ),
        ],
      );
    } else {
      action = _MainButton(
        label: l10n.gateSetupSensorClosedButton,
        onPressed: _closed,
      );
    }
    return _StepLayout(
      title: l10n.gateSetupSensorTitle,
      body: noSensor || _choice == _unchosen
          ? null
          : switch (stage) {
              GateSensorStage.waitingOpen ||
              GateSensorStage.sawOpen => l10n.gateSetupSensorCycle,
              GateSensorStage.learnt => null,
              _ => l10n.gateSetupSensorBody,
            },
      action: action,
      children: [
        RadioGroup<String?>(
          groupValue: _choice,
          onChanged: _choose,
          child: Column(
            children: [
              for (final s in sensors)
                option(
                  s.ieee,
                  s.name,
                  chip:
                      s.ieee == _choice &&
                          (stage == GateSensorStage.waitingOpen ||
                              stage == GateSensorStage.sawOpen ||
                              learnt)
                      ? _SensorChip(learnt: learnt)
                      : null,
                ),
              option(
                null,
                l10n.gateSetupNoSensor,
                subtitle: widget.input == GateInput.step
                    ? l10n.gateSetupNoSensorStep
                    : null,
              ),
            ],
          ),
        ),
        if (stage == GateSensorStage.mismatch)
          _Status(l10n.gateSetupSensorMismatch),
        if (stage == GateSensorStage.noReading)
          _Status(l10n.gateSetupSensorNoReading),
        if (_saving) const LinearProgressIndicator(),
        if (_error != null) _Status(_error!),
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
