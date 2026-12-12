import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/panels/models/grid_layout.dart';

import 'golden_harness.dart';

// gate-one-tap.md: a gate with no sensor that opens, stops and closes on the
// same button. "Press with one tap" on: Press, with the warning under it.
// Off: the 1 s hold, as before. Sized as the dashboard sizes a small tile
// (panel_grid.dart): two columns on a phone, one at large text.
void main() {
  goldenTest(
    'gate tile: one tap and the hold',
    fileName: 'gate_tile_one_tap_phone',
    builder: () => goldenMatrix(
      variants: phoneMatrix,
      overrides: () => [],
      screen: () => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final columns = gridColumns(
                box.maxWidth,
                textScale: MediaQuery.textScalerOf(context).scale(1),
              );
              final width = ((box.maxWidth - 16 - (columns - 1) * 8) / columns)
                  .floorToDouble();
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final action in [GateAction.tapPress, GateAction.hold])
                      SizedBox(
                        width: width,
                        child: GateTile(
                          name: 'Gate',
                          view: GateTileView(
                            GateChip.noSensor,
                            action,
                            GateWarning.mayClose,
                          ),
                          onHoldPress: () {},
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
