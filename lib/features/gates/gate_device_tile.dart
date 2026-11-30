/// A gate on the dashboard (docs/design/gate-press.md §3.4): a device tile
/// whose device is marked as a gate draws as a gate tile, never as a plain
/// switch.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../engine/engine_providers.dart';
import '../../engine/engine_status.dart';
import '../kiosk/kiosk.dart';
import 'gate.dart';
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile.dart';
import 'gate_tile_view.dart';
import 'gates_providers.dart';

/// The gate tile's Engine word from the Home's Engine phase. Not installed,
/// blocked or too old reads as off ("Turn on the Engine"); stopped after
/// errors as stopped. Every other phase reads as outdated until this app
/// asks the Engine whether it supports gate presses (task C7), so nothing
/// is pressed before the hub can check it.
GateEngine gateEngineOf(HubEnginePhase? phase) => switch (phase) {
  HubEnginePhase.tooOld ||
  HubEnginePhase.notInstalled ||
  HubEnginePhase.needsConsent ||
  HubEnginePhase.needsBroker => GateEngine.off,
  HubEnginePhase.stoppedSelf => GateEngine.stopped,
  _ => GateEngine.outdated,
};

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
    final phase = ref
        .watch(engineViewProvider(connectionId))
        .valueOrNull
        ?.phase;
    final kiosk = ref.watch(kioskProvider).on;
    final openUnconfirmed = gateOpenUnconfirmed(
      ref.watch(gatesOpenUnconfirmedProvider(connectionId)),
      entry,
    );
    return GateTile(
      name: name,
      // The sensor and the press come with the hub's gate support (C7).
      view: gateTileView(
        entry,
        engine: gateEngineOf(phase),
        missingOnHub: missingOnHub,
        sensorFresh: false,
        openUnconfirmed: openUnconfirmed,
      ),
      onOpenDetails: onOpenDetails,
      // The Engine's setup lives on the Automations tab, outside a kiosk.
      onTurnOnEngine: kiosk
          ? null
          : () => context.push(Routes.homeAutomations(connectionId)),
    );
  }
}
