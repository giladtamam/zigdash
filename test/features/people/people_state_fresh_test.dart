import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_setup.dart' show remoteHomeProvider;

import '../gates/fake_hub.dart';

/// The hub's People state counts only from the current connection to the
/// hub's own broker: the real provider, over a broker that hands a new
/// watcher the session's newest message, as the manager does.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    hub = FakeHub();
    addTearDown(hub.dispose);
  });

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      remoteHomeProvider.overrideWith((ref, _) async => null),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void hubSays(bool on) => hub.send(PeopleTopics.state, {'v': 1, 'on': on}, retain: true);

  test('at home: the hub\'s state is heard, and it is the answer', () async {
    await prefs.setBool(peopleOnKey('c1'), false);
    hubSays(true);
    final c = container();
    final on = c.listen(peopleOnProvider('c1'), (_, _) {});
    await settle();
    expect(peopleHeard(c.read(peopleStateProvider('c1')))?.on, isTrue);
    expect(on.read(), isTrue);
  });

  test('through the home\'s remote address: heard too', () async {
    hub.endpoint = MqttEndpoint.remote;
    hubSays(true);
    final c = container();
    final state = c.listen(peopleStateProvider('c1'), (_, _) {});
    await settle();
    expect(peopleHeard(state.read())?.on, isTrue);
  });

  test('home, then the relay in one session: the state heard at home is cleared, and the kept answer is used', () async {
    await prefs.setBool(peopleOnKey('c1'), false);
    hubSays(true);
    final c = container();
    final on = c.listen(peopleOnProvider('c1'), (_, _) {});
    await settle();
    expect(on.read(), isTrue);

    hub.drop();
    hub.endpoint = MqttEndpoint.relay;
    hub.reconnect();
    await settle();
    final now = c.read(peopleStateProvider('c1'));
    expect(now.hasValue, isTrue);
    expect(now.valueOrNull, isNull, reason: 'cleared, not kept from home');
    expect(on.read(), isFalse, reason: 'what this phone kept');
  });

  test('on the relay from the start: nothing is asked of the broker', () async {
    hub.endpoint = MqttEndpoint.relay;
    hubSays(true);
    await prefs.setBool(peopleOnKey('c1'), true);
    final c = container();
    final on = c.listen(peopleOnProvider('c1'), (_, _) {});
    await settle();
    expect(c.read(peopleStateProvider('c1')).valueOrNull, isNull);
    expect(hub.refs[PeopleTopics.state] ?? 0, 0);
    expect(on.read(), isTrue, reason: 'what this phone kept');
  });

  test('after a reconnect, the state handed over from the earlier connection is not used', () async {
    hubSays(true);
    final c = container();
    final state = c.listen(peopleStateProvider('c1'), (_, _) {});
    await settle();
    expect(peopleHeard(state.read())?.on, isTrue);

    // People goes off on the hub while the phone is off its broker.
    hub.drop();
    await settle();
    hub.retained[PeopleTopics.state] = jsonEncode({'v': 1, 'on': false});
    hub.ackDelay = const Duration(milliseconds: 50);
    hub.reconnect();
    await settle();
    expect(peopleHeard(state.read()), isNull, reason: 'the earlier connection\'s "on" is handed over first, and dropped');

    await Future<void>.delayed(const Duration(milliseconds: 60));
    await settle();
    expect(peopleHeard(state.read())?.on, isFalse);
  });

  test('a drop and a reconnect folded into one rebuild: the state carried over is not used', () async {
    hubSays(true);
    final c = container();
    final state = c.listen(peopleStateProvider('c1'), (_, _) {});
    await settle();
    expect(peopleHeard(state.read())?.on, isTrue);

    hub.ackDelay = const Duration(milliseconds: 50);
    hub.drop();
    hub.reconnect();
    await settle();
    final now = state.read();
    expect(now.isReloading, isTrue, reason: 'the case under test: one rebuild for both changes');
    expect(now.valueOrNull?.on, isTrue, reason: 'Riverpod carries the old value');
    expect(peopleHeard(now), isNull);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    await settle();
    expect(peopleHeard(state.read())?.on, isTrue, reason: 'the new connection\'s own state');
  });

  group('peopleHeard', () {
    const on = PeopleHubState(on: true);

    test('a value', () => expect(peopleHeard(const AsyncData(on)), on));

    test('loading, with nothing before: none', () => expect(peopleHeard(const AsyncLoading<PeopleHubState?>()), isNull));

    test('a refresh on the same connection keeps the value', () {
      final v = const AsyncLoading<PeopleHubState?>().copyWithPrevious(const AsyncData(on));
      expect(v.isRefreshing, isTrue);
      expect(peopleHeard(v), on);
    });

    test('a rebuild that a watched change caused: the carried value is not used', () {
      final v = const AsyncLoading<PeopleHubState?>().copyWithPrevious(const AsyncData(on), isRefresh: false);
      expect(v.isReloading, isTrue);
      expect(v.valueOrNull, on);
      expect(peopleHeard(v), isNull);
    });

    test('an error that still carries an older value: not used', () {
      final v = AsyncError<PeopleHubState?>(StateError('x'), StackTrace.empty).copyWithPrevious(const AsyncData(on));
      expect(v.valueOrNull, on);
      expect(peopleHeard(v), isNull);
    });
  });
}
