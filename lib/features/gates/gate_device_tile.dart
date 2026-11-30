/// A gate on the dashboard (docs/design/gate-press.md §3.4): a device tile
/// whose device is marked as a gate draws as a gate tile, never as a plain
/// switch, and presses through the hub's Engine (gate_press_client.dart).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../kiosk/kiosk.dart';
import 'gate.dart';
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile.dart';
import 'gate_tile_view.dart';
import 'gates_providers.dart';

class GateDeviceTile extends ConsumerWidget {
  const GateDeviceTile({
    super.key,
    required this.connectionId,
    required this.name,
    required this.entry,
    required this.missingOnHub,
    required this.onOpenDetails,
  });

  final String connectionId;
  final String name;
  final GateEntry entry;
  final bool missingOnHub;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kiosk = ref.watch(kioskProvider).on;
    final openUnconfirmed = gateOpenUnconfirmed(
      ref.watch(gatesOpenUnconfirmedProvider(connectionId)),
      entry,
    );
    final live = gateTileLive(ref, connectionId, entry);
    return GateTile(
      name: name,
      view: gateTileView(
        entry,
        engine: live.engine,
        missingOnHub: missingOnHub,
        atHomeOnly:
            live.engine == GateEngine.cantReach &&
            ref.watch(gateAtHomeOnlyProvider(connectionId)),
        sensorValue: live.sensor?.value,
        sensorFresh: !(live.sensor?.silent ?? false),
        last: live.last,
        openUnconfirmed: openUnconfirmed,
      ),
      onPress: live.press == null ? null : () => live.press!(hold: false),
      onHoldPress: live.press == null ? null : () => live.press!(hold: true),
      onOpenDetails: onOpenDetails,
      // The Engine's setup lives on the Automations tab, outside a kiosk.
      onTurnOnEngine: kiosk
          ? null
          : () => context.push(Routes.homeAutomations(connectionId)),
    );
  }
}
