import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';

import 'golden_harness.dart';

// gate-one-tap.md: a gate with no sensor that opens, stops and closes on the
// same button. "Press with one tap" on: Press, with the warning under it.
// Off: the 1 s hold, as before.
void main() {
  goldenTest(
    'gate tile: one tap and the hold',
    fileName: 'gate_tile_one_tap_phone',
    builder: () => goldenMatrix(
      variants: phoneMatrix,
      overrides: () => [],
      screen: () => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GateTile(
                  name: 'Gate',
                  view: const GateTileView(
                    GateChip.noSensor,
                    GateAction.tapPress,
                    GateWarning.mayClose,
                  ),
                  onHoldPress: () {},
                ),
                const SizedBox(height: 16),
                GateTile(
                  name: 'Gate',
                  view: const GateTileView(
                    GateChip.noSensor,
                    GateAction.hold,
                    GateWarning.mayClose,
                  ),
                  onHoldPress: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
