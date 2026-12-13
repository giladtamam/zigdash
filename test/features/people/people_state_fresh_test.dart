import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_seal.dart';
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

  /// [login]: the Home's login, whose key opens a sealed state.
  ProviderContainer container({RemoteHome? login}) {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      remoteHomeProvider.overrideWith((ref, _) async => login),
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

  group('people.seen: People on as last heard at home', () {
    final key = Uint8List.fromList(List<int>.generate(32, (i) => i));
    final login = RemoteHome(homeId: '0123456789abcdef', url: 'wss://x/mqtt', username: 'u', password: 'p', key: key);
    const enginePub = 'ebVWLo_mVPlAeLES6KmLp5AfhTrmlb7X4OORC60ElmQ';

    void hubSaysOnSealed() => hub.send(
          PeopleTopics.state,
          {
            'v': 1,
            'on': true,
            'sealed': base64.encode(RemoteSeal.seal(key, {'enginePub': enginePub, 'at': 1, 'dir': 's'})),
          },
          retain: true,
        );

    Future<void> toRelay() async {
      hub.drop();
      hub.endpoint = MqttEndpoint.relay;
      hub.reconnect();
      await settle();
    }

    test('a sealed "on" heard at home: People still on away, though this phone turned it off before', () async {
      await prefs.setBool(peopleOnKey('c1'), false);
      hubSaysOnSealed();
      final c = container(login: login);
      final on = c.listen(peopleOnProvider('c1'), (_, _) {});
      await settle();
      expect(prefs.getBool(peopleSeenKey('c1')), isTrue);
      await toRelay();
      expect(c.read(peopleStateProvider('c1')).valueOrNull, isNull);
      expect(on.read(), isTrue);
    });

    test('an "on" with no seal that opens: nothing kept', () async {
      hubSays(true);
      final c = container(login: login);
      final on = c.listen(peopleOnProvider('c1'), (_, _) {});
      await settle();
      expect(on.read(), isTrue, reason: 'heard, so shown while at home');
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
      await toRelay();
      expect(on.read(), isFalse);
    });

    test('a seal with no Home key on this phone: nothing kept', () async {
      hubSaysOnSealed();
      final c = container();
      c.listen(peopleOnProvider('c1'), (_, _) {});
      await settle();
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
    });

    test('an "off", which the hub never seals, clears it', () async {
      await prefs.setBool(peopleSeenKey('c1'), true);
      hubSays(false);
      final c = container(login: login);
      final on = c.listen(peopleOnProvider('c1'), (_, _) {});
      await settle();
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
      await toRelay();
      expect(on.read(), isFalse);
    });

    test('turned off away after an "on" heard at home: a refresh brings nothing back', () async {
      hubSaysOnSealed();
      final c = container(login: login);
      final on = c.listen(peopleOnProvider('c1'), (_, _) {});
      await settle();
      await toRelay();
      expect(on.read(), isTrue);
      // What turning off keeps, then the refresh that follows it.
      await prefs.setBool(peopleOnKey('c1'), false);
      await prefs.remove(peopleSeenKey('c1'));
      c.invalidate(peopleStateProvider('c1'));
      c.invalidate(peopleOnProvider('c1'));
      await settle();
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
      expect(on.read(), isFalse);
    });

    test("forgotten with this phone's People setting", () async {
      await prefs.setBool(peopleOnKey('c1'), true);
      await prefs.setBool(peopleSeenKey('c1'), true);
      await peopleForgetOn(prefs, 'c1');
      expect(prefs.getBool(peopleOnKey('c1')), isNull);
      expect(prefs.getBool(peopleSeenKey('c1')), isNull);
      expect(peopleOnKept(prefs, 'c1'), isFalse);
    });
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
