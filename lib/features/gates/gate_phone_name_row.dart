/// Settings › This phone's name (ziggate-history.md §1): the name this
/// phone's gate presses carry, shown in the gate history and in other
/// phones' gate notices. Only on a phone with a Home that has a gate.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/database/database.dart' show Connection;
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_phone.dart';
import 'gate_phones.dart';
import 'gate_store.dart' show homeGatesKey;

class GatePhoneNameRow extends ConsumerStatefulWidget {
  const GatePhoneNameRow({super.key, required this.homes});

  /// This phone's Homes: the row shows when one of them has a gate.
  final List<Connection> homes;

  @override
  ConsumerState<GatePhoneNameRow> createState() => _GatePhoneNameRowState();
}

class _GatePhoneNameRowState extends ConsumerState<GatePhoneNameRow> {
  Future<void> _edit(String? current) async {
    final typed = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(current ?? ''),
    );
    if (typed == null || !mounted) return;
    final prefs = ref.read(sharedPreferencesProvider);
    await setGatePhoneName(prefs, typed);
    if (!mounted) return;
    setState(() {});
    // The Homes this app already follows (never opens a connection).
    sendGatePhoneName(prefs, [
      for (final h in widget.homes)
        if (ref.exists(mqttManagerProvider(h.id)))
          ?ref.read(mqttManagerProvider(h.id)).valueOrNull,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(sharedPreferencesProvider);
    final hasGate = widget.homes.any(
      (h) => !HomeGates.decode(prefs.getString(homeGatesKey(h.id))).isEmpty,
    );
    if (!hasGate) return const SizedBox.shrink();
    final name = gatePhoneName(prefs);
    return ListTile(
      key: const Key('settings-phone-name'),
      leading: const Icon(Icons.smartphone),
      title: Text(context.l10n.settingsPhoneName),
      subtitle: name == null ? null : Text(name),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _edit(name),
    );
  }
}

/// The name, typed: its own state, so the field outlives the dialog's
/// closing animation.
class _NameDialog extends StatefulWidget {
  const _NameDialog(this.initial);

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.settingsPhoneName),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: gatePhoneNameMax,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
