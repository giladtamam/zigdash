/// The ZigGate view mounted for a Home (docs/design/gate-press.md §3.4b):
/// its gates from the hub, each pressed like its dashboard tile.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../shortcuts/shortcut_service.dart' show appChannel;
import 'gate.dart';
import 'gate_store.dart' show gateOpenUnconfirmed;
import 'gate_tile_view.dart';
import 'gates_providers.dart';
import 'ziggate_lock.dart';
import 'ziggate_setting.dart';
import 'ziggate_view.dart';

class ZigGateScreen extends ConsumerWidget {
  const ZigGateScreen({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = connectionId;
    final home = homeGatesNow(ref, id);
    final entries = home.gates.gates.toList()
      ..sort(
        (a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()),
      );
    final engine = ref.watch(gateEngineProvider(id));
    final atHomeOnly =
        engine == GateEngine.cantReach && ref.watch(gateAtHomeOnlyProvider(id));
    final unconfirmed = ref.watch(gatesOpenUnconfirmedProvider(id));
    // Kept alive for More.
    ref.watch(gatePinKnownProvider(id));
    final lives = [for (final e in entries) gateTileLive(ref, id, e)];
    return PopScope(
      canPop: false,
      // Back leaves the app as on a home screen; the view stays.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(moveZigDashToBack());
      },
      child: ZigGateView(
        gates: [
          for (var i = 0; i < entries.length; i++)
            (
              name: _name(entries[i]),
              view: gateTileView(
                entries[i],
                engine: lives[i].engine,
                missingOnHub: home.missingOnHub.contains(entries[i].ieee),
                atHomeOnly: atHomeOnly,
                sensorValue: lives[i].sensor?.value,
                sensorFresh: !(lives[i].sensor?.silent ?? false),
                last: lives[i].last,
                openUnconfirmed: gateOpenUnconfirmed(unconfirmed, entries[i]),
              ),
            ),
        ],
        homeOnline: engine != GateEngine.cantReach,
        onPress: (i) => lives[i].press?.call(hold: false),
        onHoldPress: (i) => lives[i].press?.call(hold: true),
        onMore: () => _leave(context, ref, home.gates),
      ),
    );
  }

  static String _name(GateEntry e) => e.gate?.name ?? e.ieee;

  Future<void> _leave(
    BuildContext context,
    WidgetRef ref,
    HomeGates gates,
  ) async {
    final pin = zigGateLeavePin(
      ref.read(gatePinKnownProvider(connectionId)).valueOrNull,
      gates,
    );
    if (!await confirmLeaveZigGateView(context, pin)) return;
    await ref.read(zigGateViewProvider.notifier).turnOff();
    if (context.mounted) context.go(Routes.homeDashboards(connectionId));
  }
}

/// Sends ZigDash to the background, as Back on a home screen does.
Future<void> moveZigDashToBack() async {
  try {
    await appChannel.invokeMethod<bool>('moveTaskToBack');
  } on MissingPluginException {
    // Not Android.
  } on PlatformException {
    // Nothing to do: the view stays.
  }
}

/// The ZigGate view switch, for a Home with a gate. It turns on once the
/// Home's gates and gate PIN are heard (so the view can always be left);
/// until then it is shown off and can't be switched.
class ZigGateViewSettingRow extends ConsumerWidget {
  const ZigGateViewSettingRow({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gates = homeGatesIfAny(ref, connectionId);
    if (gates.gates.isEmpty) return const SizedBox.shrink();
    final setting = ref.watch(zigGateViewProvider);
    final on = setting.connectionId == connectionId;
    final canTurnOn = zigGateCanTurnOn(
      gates,
      ref.watch(gatePinKnownProvider(connectionId)).valueOrNull,
    );
    final controller = ref.read(zigGateViewProvider.notifier);
    return SwitchListTile(
      key: const Key('home-ziggate-view'),
      secondary: const Icon(Icons.fence),
      title: Text(context.l10n.zigGateViewSetting),
      value: on,
      onChanged: on
          ? (_) => controller.turnOff()
          : canTurnOn
          ? (_) => controller.turnOn(connectionId)
          : null,
    );
  }
}
