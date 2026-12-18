import 'package:alchemist/alchemist.dart';
import 'package:flutter/material.dart';
import 'package:zigdash/features/gates/gate_tile.dart';
import 'package:zigdash/features/gates/gate_tile_view.dart';
import 'package:zigdash/features/panels/models/grid_layout.dart';

import 'golden_harness.dart';

// gate-polish.md §2: the press you can see. After the hub's ok the button
// turns the action colour with a tick; for a relay a line runs along its
// bottom edge for the press time, with a glow. Left: half way (the press
// 0.5 s ago of 1 s, drawn once). Right: the line done, the tick for the
// rest of the 3 s. Sized as the dashboard sizes a small tile.
void main() {
  goldenTest(
    'gate tile: pressed, the line half way and done',
    fileName: 'gate_tile_pressed_phone',
    pumpBeforeTest: pumpOnce,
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
                    for (final ran in const [500, 1500])
                      SizedBox(
                        width: width,
                        child: GateTile(
                          name: 'Gate',
                          view: const GateTileView(
                            GateChip.opening,
                            GateAction.pressed,
                          ).asOutcome,
                          run: (
                            at: Duration.zero,
                            now: () => Duration(milliseconds: ran),
                            late: false,
                          ),
                          pressSeconds: 1,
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
