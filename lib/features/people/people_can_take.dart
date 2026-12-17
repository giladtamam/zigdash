/// Whether People may take a gate, on its own: the People screen reads it,
/// and so does the gate setup's warning (gate_people_guard.dart), which
/// doesn't import the People screens.
library;

import '../gates/gate.dart';
import 'people_hub.dart';

/// Whether People may take [gate], as the Engine's `peopleCan` decides
/// (hub/src/people.js): an OPEN input, or a door sensor and the owner's
/// auto-close confirmation. The state lists only confirmations that still
/// hold for the gate as it is.
bool peopleCanTake(Gate gate, PeopleHubState state) =>
    gate.input == GateInput.open ||
    (gate.sensor?.closedValue != null && state.autoClose.any((k) => normalizeIeee(k) == normalizeIeee(gate.ieee)));
