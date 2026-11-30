import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

const _state = {'engine': '3.9.0', 'gates': 1};

/// The Engine's gate word is kept for the headless engine while the Home's
/// gates are followed (homeGateGuardProvider), not only while a gate tile
/// is on screen (C8).
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    hub = FakeHub();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
      ],
    );
    addTearDown(() {
      container.dispose();
      hub.dispose();
    });
  });

  test('a live report, with no gate tile watched: saved', () async {
    await container.read(homeGateGuardProvider('c1').future);
    hub.send(EngineTopics.state, _state);
    await pumpEventQueue();
    expect(gateEngineSupports(prefs, 'c1'), isTrue);
  });

  test('a retained report handed over at subscribe: not saved', () async {
    hub.send(EngineTopics.state, _state, retain: true);
    await container.read(homeGateGuardProvider('c1').future);
    await pumpEventQueue();
    expect(prefs.getString(gateEngineKey('c1')), isNull);
  });
}
