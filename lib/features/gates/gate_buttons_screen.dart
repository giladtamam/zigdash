import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../l10n/app_localizations.dart';
import '../../mqtt/mqtt_manager.dart';
import '../discovery/models/z2m_device.dart';
import '../discovery/providers/discovery_provider.dart';
import 'gate.dart';
import 'gates_providers.dart' show homeGatesProvider;
import 'gate_setup_screen.dart';

/// B1 (ziggate-tasks.md): the Zigbee buttons that press a gate through the
/// Engine, a backup to the phone. Approved models only (the Engine refuses
/// others). A button is added in three steps, one action each: pick it,
/// press it once (so it's the one in hand, and it's saved then), press it
/// three times from where it will be used (its range).
const gateButtonModels = {'SNZB-01P'};
const gateButtonsMax = 3;

enum _Step { list, pick, pressOnce, test }

class GateButtonsScreen extends ConsumerStatefulWidget {
  const GateButtonsScreen({
    super.key,
    required this.port,
    required this.mgr,
    required this.connectionId,
    required this.base,
    required this.gate,
    this.beforeMark,
  });

  final GateSetupPort port;
  final MqttManager mgr;
  final String connectionId;
  final String base;
  final Gate gate;

  /// Asked before each save whether it takes the gate off People; null:
  /// never (A3).
  final GateBeforeMark? beforeMark;

  @override
  ConsumerState<GateButtonsScreen> createState() => _GateButtonsScreenState();
}

class _GateButtonsScreenState extends ConsumerState<GateButtonsScreen> {
  late List<String> _buttons = [...?widget.gate.buttons];
  _Step _step = _Step.list;
  Z2mDevice? _picked;
  int _heard = 0;
  bool _saving = false;
  String? _error;
  StreamSubscription<MqttRxMessage>? _listen;
  String? _listenTopic;
  String? _pin;
  // Save anyway answered to "will stop opening for People" ([_save]).
  var _peopleTold = false;

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  void _stopListening() {
    _listen?.cancel();
    _listen = null;
    final t = _listenTopic;
    if (t != null) widget.mgr.unsubscribe(t);
    _listenTopic = null;
  }

  /// Calls [onSingle] for every `single` the device sends from now on.
  void _listenTo(Z2mDevice device, void Function() onSingle) {
    _stopListening();
    final topic = '${widget.base}/${device.friendlyName}';
    _listenTopic = topic;
    // A subscribe hands back this session's last message on the topic, not
    // marked as kept: only a press made after now counts.
    final from = DateTime.now();
    _listen = widget.mgr.subscribe(topic).listen((msg) {
      if (msg.retained || msg.receivedAt.isBefore(from)) return;
      try {
        final j = jsonDecode(msg.payload);
        if (j is Map && j['action'] == 'single') onSingle();
      } catch (_) {}
    });
  }

  /// The Home's gate PIN, asked once when it has one (marks need it).
  Future<String?> _askPin() async {
    final pin = await showDialog<String>(
      context: context,
      builder: (_) => const _PinDialog(),
    );
    return pin == null || pin.isEmpty ? null : pin;
  }

  /// Saves [buttons]. When the save would take the gate off People, asks
  /// first, before any PIN ([asked]: already answered, the retry after a
  /// PIN this phone hadn't heard of); Cancel sends nothing. Once Save
  /// anyway is answered, this screen asks no more: the hub's People state
  /// may still list the gate (an Engine before 3.17.0 doesn't publish it
  /// again after a change).
  Future<bool> _save(List<String> buttons, {bool asked = false}) async {
    if (!asked && !_peopleTold) {
      final go =
          widget.beforeMark?.call(
            GateMarkKind.buttons,
            input: widget.gate.input,
            sensor: widget.gate.sensor,
            buttons: buttons,
          ) ??
          const GateMarkProceed();
      if (go is GateMarkAskFirst) {
        if (!await askGatePeopleWillStop(context, go.gate) || !mounted) {
          return false;
        }
        _peopleTold = true;
      }
    }
    if (widget.port.homeHasPin && _pin == null) {
      _pin = await _askPin();
      if (!mounted || _pin == null) return false;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await widget.port.mark(
      input: widget.gate.input,
      sensor: widget.gate.sensor,
      pin: _pin,
      buttons: buttons,
    );
    if (!mounted) return false;
    // The Home has a PIN this phone hadn't heard of yet: ask, then try once more.
    if (err == GateSetupError.pinExists && _pin == null) {
      setState(() => _saving = false);
      _pin = await _askPin();
      if (!mounted || _pin == null) return false;
      return _save(buttons, asked: true);
    }
    if (err == GateSetupError.wrongPin) _pin = null;
    setState(() {
      _saving = false;
      if (err == null) _buttons = buttons;
      _error = switch (err) {
        null => null,
        GateSetupError.notHome => context.l10n.gateButtonsAtHome,
        GateSetupError.wrongPin => context.l10n.gatePinWrong,
        _ => context.l10n.gateButtonsNotSaved,
      };
    });
    return err == null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final devices =
        ref
            .watch(
              bridgeDevicesStreamProvider((
                connectionId: widget.connectionId,
                base: widget.base,
              )),
            )
            .valueOrNull ??
        const <Z2mDevice>[];
    String nameOf(String ieee) =>
        devices
            .where((d) => normalizeIeee(d.ieeeAddress ?? '') == ieee)
            .firstOrNull
            ?.friendlyName ??
        ieee;

    final body = switch (_step) {
      _Step.list => _list(l10n, nameOf),
      _Step.pick => _pick(l10n, devices),
      _Step.pressOnce => _pressOnce(l10n),
      _Step.test => _test(l10n),
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.gateButtonsTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              ...body,
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _list(AppLocalizations l10n, String Function(String) nameOf) => [
    for (final b in _buttons)
      ListTile(
        leading: const Icon(Icons.radio_button_checked),
        title: Text(nameOf(b)),
        trailing: TextButton(
          onPressed: _saving
              ? null
              : () => _save([
                  for (final x in _buttons)
                    if (x != b) x,
                ]),
          child: Text(l10n.gateButtonsRemove),
        ),
      ),
    if (_buttons.isEmpty) ListTile(title: Text(l10n.gateButtonsNone)),
    const SizedBox(height: 16),
    FilledButton.icon(
      icon: const Icon(Icons.add),
      label: Text(l10n.gateButtonsAdd),
      onPressed: _saving || _buttons.length >= gateButtonsMax
          ? null
          : () => setState(() {
              _step = _Step.pick;
              _error = null;
            }),
    ),
  ];

  List<Widget> _pick(AppLocalizations l10n, List<Z2mDevice> devices) {
    // A button of another gate presses that gate on every click, the ones
    // made here too: never offered.
    final taken = {
      for (final e
          in ref
                  .watch(homeGatesProvider(widget.connectionId))
                  .valueOrNull
                  ?.gates
                  .gates ??
              const <GateEntry>[])
        ...?e.gate?.buttons,
    };
    final candidates = [
      for (final d in devices)
        if (gateButtonModels.contains(d.model) &&
            d.ieeeAddress != null &&
            !_buttons.contains(normalizeIeee(d.ieeeAddress!)) &&
            !taken.contains(normalizeIeee(d.ieeeAddress!)) &&
            normalizeIeee(d.ieeeAddress!) != widget.gate.ieee)
          d,
    ];
    return [
      Text(l10n.gateButtonsPick, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      if (candidates.isEmpty) Text(l10n.gateButtonsPairFirst),
      for (final d in candidates)
        ListTile(
          leading: const Icon(Icons.radio_button_checked),
          title: Text(d.friendlyName),
          onTap: () {
            setState(() {
              _picked = d;
              _step = _Step.pressOnce;
            });
            _listenTo(d, () {
              _stopListening();
              if (!mounted) return;
              // The range test comes before the save: a press of a saved
              // button moves the gate.
              setState(() {
                _heard = 0;
                _step = _Step.test;
              });
              _listenTo(d, () {
                if (mounted && _heard < 3) setState(() => _heard++);
              });
            });
          },
        ),
      const SizedBox(height: 16),
      TextButton(
        onPressed: () => setState(() => _step = _Step.list),
        child: Text(MaterialLocalizations.of(context).backButtonTooltip),
      ),
    ];
  }

  List<Widget> _pressOnce(AppLocalizations l10n) => [
    Text(
      l10n.gateButtonsPressOnce,
      style: Theme.of(context).textTheme.titleLarge,
    ),
    const SizedBox(height: 8),
    Text(_picked?.friendlyName ?? ''),
    const SizedBox(height: 8),
    Text(l10n.gateButtonsAnyone),
    if (_saving)
      const Padding(
        padding: EdgeInsets.only(top: 16),
        child: Center(child: CircularProgressIndicator()),
      ),
  ];

  List<Widget> _test(AppLocalizations l10n) => [
    Text(
      _heard >= 3 ? l10n.gateButtonsWorks : l10n.gateButtonsTest,
      style: Theme.of(context).textTheme.titleLarge,
    ),
    const SizedBox(height: 8),
    Text(l10n.gateButtonsTestCount(_heard)),
    const SizedBox(height: 8),
    Text(l10n.gateButtonsHowTo),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: _saving
          ? null
          : () async {
              _stopListening();
              final picked = _picked?.ieeeAddress;
              if (picked != null) {
                await _save([..._buttons, normalizeIeee(picked)]);
              }
              // The list either way: it shows the button, or the error.
              if (mounted) setState(() => _step = _Step.list);
            },
      child: Text(_heard >= 3 ? l10n.gateButtonsDone : l10n.gateButtonsLater),
    ),
  ];
}

/// The PIN field in its own widget, so its controller lives as long as the
/// dialog does (also through the closing animation).
class _PinDialog extends StatefulWidget {
  const _PinDialog();

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    content: TextField(
      controller: _controller,
      autofocus: true,
      obscureText: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: context.l10n.gateSetupPinLabel),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(MaterialLocalizations.of(context).okButtonLabel),
      ),
    ],
  );
}
