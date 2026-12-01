import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';

Map<String, Object?> _copy(int rev, String input) => {
  'v': 1,
  'rev': rev,
  'ieee': _ieee,
  'name': 'Gate',
  'input': input,
  'kind': 'relay',
};

/// The Home's gate guard ends this phone's holds as the hub's copies come
/// (gate_store.dart, releaseGateHolds), with no restart.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late ProviderContainer container;
  late List<Map<String, int>> holds;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await setGateOpenUnconfirmed(prefs, 'c1', _ieee, 3);
    hub = FakeHub();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
      ],
    );
    holds = [];
    container.listen(
      gatesOpenUnconfirmedProvider('c1'),
      (_, next) => holds.add(next),
      fireImmediately: true,
    );
    addTearDown(() {
      container.dispose();
      hub.dispose();
    });
  });

  // The follower's quiet time after a burst of copies.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 800));

  test('a newer step-by-step copy ends the hold the tiles read', () async {
    await container.read(homeGateGuardProvider('c1').future);
    hub.send(GateTopics.gate(_ieee), _copy(3, 'open'));
    await settle();
    expect(container.read(gatesOpenUnconfirmedProvider('c1')), {_ieee: 3});
    hub.send(GateTopics.gate(_ieee), _copy(4, 'step'));
    await settle();
    expect(holds.last, isEmpty, reason: 'told, not only re-read');
    expect(gatesOpenUnconfirmed(prefs, 'c1'), isEmpty);
  });

  test("another phone's OPEN re-mark keeps it", () async {
    await container.read(homeGateGuardProvider('c1').future);
    hub.send(GateTopics.gate(_ieee), _copy(4, 'open'));
    await settle();
    expect(holds.last, {_ieee: 3});
    expect(gatesOpenUnconfirmed(prefs, 'c1'), {_ieee: 3});
  });

  test('a guard disposed while a hold ends throws nothing', () async {
    await container.read(homeGateGuardProvider('c1').future);
    hub.send(GateTopics.gate(_ieee), _copy(4, 'step'));
    container.dispose();
    await settle();
    expect(gatesOpenUnconfirmed(prefs, 'c1').length, lessThanOrEqualTo(1));
  });
}
