/// ZigGate people: a gate in a people Home (people P15), in the gate tile's
/// look (gate_tile.dart): its name, a chip, one action, and the last press's
/// answer in a short line. A tap presses through the verifier; there is no
/// hold (a person's press never stops or closes a gate).
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../l10n/app_localizations.dart';
import '../gates/gate_tile.dart' show GateActionButton, GateChipLabel;
import '../gates/gate_tile_view.dart';
import '../gates/gates_providers.dart' show gateClockProvider;
import '../panels/widgets/signal_tile.dart';
import 'people_client.dart';
import 'people_gate_state.dart';
import 'people_homes.dart';

/// How long "Pressed" shows after a press went through.
const peoplePressedFor = Duration(seconds: 3);

/// How long an answer's chip or line is a live region (gate-polish.md §2):
/// read once when it comes, not again each time it scrolls back on screen.
const peopleAnswerLiveFor = Duration(seconds: 10);

/// The line along an invitee's Pressed button: an invitee's copy of a gate
/// has no press length.
const _peoplePressSeconds = 1;

final _random = Random.secure();

/// A fresh press id (press.mjs: 1–64 of A–Z a–z 0–9 _ -).
String peoplePressId() => peopleB64(List<int>.generate(12, (_) => _random.nextInt(256)));

/// The short line for a press's answer; null for none.
String? peoplePressText(PeoplePress r, AppLocalizations l10n) => switch (r) {
      PeoplePress.busy => l10n.peoplePressBusy,
      PeoplePress.mayBeOpen => l10n.peoplePressMayBeOpen,
      PeoplePress.late => l10n.peoplePressLate,
      PeoplePress.limit => l10n.peoplePressLimit,
      PeoplePress.notPeople => l10n.peoplePressNotPeople,
      PeoplePress.refused => l10n.peoplePressRefused,
      PeoplePress.notPressed => l10n.peoplePressNotConfirmed,
      PeoplePress.tooMany => l10n.peoplePressWait,
      PeoplePress.pending => l10n.peopleHomePending,
      PeoplePress.unreachable => l10n.peopleUnreachable,
      // The plan ended between the list and the press.
      PeoplePress.planEnded => l10n.peoplePlanEnded,
      PeoplePress.ok || PeoplePress.offline => null,
    };

class PeopleGateTile extends ConsumerStatefulWidget {
  const PeopleGateTile({
    super.key,
    required this.home,
    required this.gate,
    this.offline = false,
  });

  final String home;
  final PeopleGate gate;

  /// The hub can't be heard: the tile's offline state, nothing to press.
  final bool offline;

  @override
  ConsumerState<PeopleGateTile> createState() => _PeopleGateTileState();
}

class _PeopleGateTileState extends ConsumerState<PeopleGateTile> {
  late final PeopleGateKey _key = (home: widget.home, gate: widget.gate.key);
  late final PeopleGateStates _states;

  /// The press waiting for an answer, kept for a retry with the same id.
  String? _id;
  var _pressing = false;
  PeoplePress? _answer;
  Timer? _pressedTimer;

  // The accepted press while Pressed shows, on the gates' clock.
  GatePressRun? _run;

  // The last answer is still news: its chip or line is a live region.
  var _live = false;
  Timer? _liveTimer;

  @override
  void initState() {
    super.initState();
    _states = ref.read(peopleGateStatesProvider.notifier);
    if (!widget.offline) _states.shown(_key);
  }

  @override
  void didUpdateWidget(PeopleGateTile old) {
    super.didUpdateWidget(old);
    if (old.offline && !widget.offline) _states.shown(_key);
    if (!old.offline && widget.offline) _states.hidden(_key);
  }

  @override
  void dispose() {
    _pressedTimer?.cancel();
    _liveTimer?.cancel();
    _states.hidden(_key);
    super.dispose();
  }

  Future<void> _press() async {
    final id = _id ??= peoplePressId();
    setState(() => _pressing = true);
    final r = await ref.read(peopleClientProvider).press(widget.home, widget.gate.key, id);
    if (!mounted) return;
    // No answer: the next tap sends the same id, so it can't press twice.
    if (r != PeoplePress.unreachable) _id = null;
    if (r == PeoplePress.ok || r == PeoplePress.notPressed) _states.pressed(_key);
    // The Home or its gates changed for this phone: the list catches up.
    if (r == PeoplePress.pending || r == PeoplePress.notPeople) {
      unawaited(ref.read(peopleHomesProvider.notifier).refresh());
    }
    _pressedTimer?.cancel();
    _run = null;
    if (r == PeoplePress.ok) {
      // One light click, from the press that was touched.
      unawaited(HapticFeedback.lightImpact());
      final clock = ref.read(gateClockProvider);
      _run = (at: clock(), now: clock, late: false);
      _pressedTimer = Timer(peoplePressedFor, () {
        if (mounted) {
          setState(() {
            _answer = null;
            _run = null;
          });
        }
      });
    }
    _liveTimer?.cancel();
    _liveTimer = Timer(peopleAnswerLiveFor, () {
      if (mounted) setState(() => _live = false);
    });
    setState(() {
      _pressing = false;
      _answer = r;
      _live = true;
    });
  }

  GateTileView _view(String? state) {
    if (_pressing) return GateTileView(_chip(state), GateAction.pressing);
    if (widget.offline) return const GateTileView(GateChip.cantReachGate, GateAction.none);
    return switch (_answer) {
      PeoplePress.ok => const GateTileView(GateChip.pressed, GateAction.pressed),
      PeoplePress.offline => const GateTileView(GateChip.cantReachGate, GateAction.tap),
      PeoplePress.unreachable => GateTileView(_chip(state), GateAction.tryAgain),
      // Pressing again changes nothing until the owner brings the plan back.
      PeoplePress.planEnded => GateTileView(_chip(state), GateAction.none),
      _ => GateTileView(_chip(state), GateAction.tap),
    };
  }

  /// The gate's last state; [GateChip.unknown] stands for none and isn't drawn.
  static GateChip _chip(String? state) => switch (state) {
        'open' => GateChip.open,
        'closed' => GateChip.closed,
        _ => GateChip.unknown,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = ref.watch(peopleGateStatesProvider.select((s) => s[_key]));
    final view = _view(state);
    // "Unavailable" shows no state: only a state the verifier gave is drawn.
    final showChip = view.chip != GateChip.unknown || state == 'unknown';
    final line = _answer == null ? null : peoplePressText(_answer!, l10n);
    // The answer is read once, with the chip's word or the answer line.
    final liveChip =
        _live &&
        !_pressing &&
        (_answer == PeoplePress.ok || _answer == PeoplePress.offline);
    return SignalTileCard(
      on: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.gate.name ?? l10n.gateDefaultName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (showChip) ...[
                  const SizedBox(width: 8),
                  Semantics(
                    container: true,
                    liveRegion: liveChip,
                    child: GateChipLabel(view.chip),
                  ),
                ],
              ],
            ),
          ),
          if (view.action != GateAction.none) ...[
            const SizedBox(height: 14),
            GateActionButton(
              key: const Key('people-press'),
              view: view,
              onPress: _pressing ? null : _press,
              run: _answer == PeoplePress.ok ? _run : null,
              pressSeconds: _peoplePressSeconds,
            ),
          ],
          if (line != null) ...[
            const SizedBox(height: 8),
            Semantics(
              container: true,
              liveRegion: _live && !_pressing,
              child: Text(line, key: const Key('people-press-answer'), style: theme.textTheme.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }
}
