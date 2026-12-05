/// ZigGate people: a gate in a people Home (people P15), in the gate tile's
/// look (gate_tile.dart): its name, a chip, one action.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../gates/gate_tile.dart' show GateChipLabel;
import '../gates/gate_tile_view.dart';
import '../panels/widgets/signal_tile.dart';
import 'people_homes.dart';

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
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chip = widget.offline ? GateChip.cantReachGate : null;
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
                    widget.gate.name ?? context.l10n.gateDefaultName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (chip != null) ...[
                  const SizedBox(width: 8),
                  GateChipLabel(chip),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
