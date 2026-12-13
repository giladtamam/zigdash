/// ZigGate people P19: People's presses on the Remote control page, next to
/// Limits. Not a list of its own: the gate's history (the Engine's log,
/// rows marked `p`) with only People's rows. One gate People may take
/// opens straight; several ask which first.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../gates/gate.dart';
import '../gates/gates_providers.dart' show homeGatesNow;
import 'people_hub.dart';

/// The gates People may take, in the Home's gate order: this phone's gate
/// configs with an OPEN input, and the state's auto-close ones.
List<Gate> peoplePressGates(HomeGates gates, List<String> autoClose) {
  final auto = {for (final a in autoClose) normalizeIeee(a)};
  return [
    for (final e in gates.gates)
      if (e.gate case final g? when g.input == GateInput.open || auto.contains(normalizeIeee(e.ieee))) g,
  ];
}

class PeoplePressesRow extends ConsumerWidget {
  const PeoplePressesRow({super.key, required this.connectionId});

  final String connectionId;

  Future<void> _open(BuildContext context, List<Gate> gates) async {
    var gate = gates.length == 1 ? gates.single : null;
    gate ??= await showDialog<Gate>(
      context: context,
      builder: (ctx) => SimpleDialog(
        children: [
          for (final g in gates)
            SimpleDialogOption(
              key: Key('people-presses-gate-${g.ieee}'),
              onPressed: () => Navigator.pop(ctx, g),
              child: Text(g.name),
            ),
        ],
      ),
    );
    if (gate == null || !context.mounted) return;
    await context.push(Routes.homeGateHistory(connectionId, gate.ieee, people: true));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(peopleOnProvider(connectionId))) return const SizedBox.shrink();
    final autoClose = peopleHeard(ref.watch(peopleStateProvider(connectionId)))?.autoClose ?? const <String>[];
    final gates = peoplePressGates(homeGatesNow(ref, connectionId).gates, autoClose);
    if (gates.isEmpty) return const SizedBox.shrink();
    return ListTile(
      key: const Key('people-presses-row'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.history),
      title: Text(context.l10n.peoplePresses),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(context, gates),
    );
  }
}
