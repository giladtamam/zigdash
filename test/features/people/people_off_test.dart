import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_account.dart' show peopleSessionProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_row.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/people/people_off.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart' show remoteSoldForProvider;
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart' show atHomeProvider, remoteFitsProvider, remoteHomeProvider;

import '../gates/fake_hub.dart';

final _login = RemoteHome(homeId: 'h1', url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: Uint8List(32));

/// The People server, answering a drop with [drop].
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  PeopleCall drop = PeopleCall.ok;
  final drops = <String>[];

  @override
  Future<PeopleCall> dropService(RemoteHome login) async {
    drops.add(login.homeId);
    return drop;
  }
}

class _Homes extends PeopleHomes {
  _Homes(this.list);
  final List<PeopleHome> list;

  @override
  List<PeopleHome> build() => list;
}

/// One People off for every place that offers it (people-navigation.md,
/// change 4): what it answers, and what it reads again.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;
  late _Verifier verifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({peopleOnKey('c1'): true, peopleSeenKey('c1'): true});
    prefs = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({'remote_home::c1': jsonEncode(_login.toJson())});
    hub = FakeHub()..endpoint = MqttEndpoint.relay;
    addTearDown(hub.dispose);
    verifier = _Verifier();
  });

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      peopleClientProvider.overrideWithValue(verifier),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  test('away: through the relay; People off at once, the broker warning gone, nothing kept saying on', () async {
    final c = container();
    await peopleKeepBrokerCheck(prefs, 'c1', true, DateTime.now());
    final on = c.listen(peopleOnProvider('c1'), (_, _) {});
    final broker = c.listen(peopleBrokerOpenProvider('c1'), (_, _) {});
    await c.read(peopleBrokerOpenProvider('c1').future);
    expect((on.read(), broker.read().valueOrNull), (true, true));

    final r = await peopleOff(c, 'c1');
    expect((r, r.told), (PeopleOff.done, true));
    expect(hub.published.single.$1, PeopleTopics.set);
    expect(hub.published.single.$2, {'off': true});
    expect(verifier.drops, ['h1']);
    await c.read(peopleBrokerOpenProvider('c1').future);
    expect((on.read(), broker.read().valueOrNull), (false, false));
    expect(prefs.getBool(peopleOnKey('c1')), isFalse);
    expect(prefs.getBool(peopleSeenKey('c1')), isNull);
  });

  test('the server not reached: off at the hub, the drop kept for the next start, said as waiting', () async {
    verifier.drop = PeopleCall.unreachable;
    final c = container();
    final waiting = c.listen(peopleDropWaitingProvider('c1'), (_, _) {});
    expect(await c.read(peopleDropWaitingProvider('c1').future), isFalse);
    final r = await peopleOff(c, 'c1');
    expect((r, r.told), (PeopleOff.serverLater, true));
    expect(await c.read(peopleDropWaitingProvider('c1').future), isTrue);
    expect(waiting.read().valueOrNull, isTrue);
  });

  test('the server refusing: off at the hub all the same', () async {
    verifier.drop = PeopleCall.refused;
    final r = await peopleOff(container(), 'c1');
    expect((r, r.told), (PeopleOff.serverRefused, true));
    expect(prefs.getBool(peopleOnKey('c1')), isFalse);
  });

  test('a phone that isn\'t the owner\'s: off at the hub, nothing more', () async {
    verifier.drop = PeopleCall.notOwner;
    expect(await peopleOff(container(), 'c1'), PeopleOff.done);
  });

  test('no Home login on this phone, or one that can\'t be read: nothing sent', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final r = await peopleOff(container(), 'c1');
    expect((r, r.told), (PeopleOff.noLogin, false));
    expect(hub.published, isEmpty);
    expect(verifier.drops, isEmpty);
    expect(prefs.getBool(peopleOnKey('c1')), isTrue);
  });

  test("the gate row goes at once on the owner's other phone, where People on reads false before and after", () async {
    // Nothing kept and nothing heard: the row shows from the kept list.
    await prefs.clear();
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      peopleClientProvider.overrideWithValue(verifier),
      remoteSoldForProvider.overrideWith((ref, _) => true),
      remoteFitsProvider.overrideWith((ref, _) => true),
      remoteHomeProvider.overrideWith((ref, _) async => _login),
      atHomeProvider.overrideWith((ref, _) => false),
      peopleSessionProvider.overrideWith((ref) async => const PeopleSession(phone: '00112233aabbccdd', person: 'p1')),
      peopleHomesProvider.overrideWith(() => _Homes(const [PeopleHome(home: 'h1', role: 'owner')])),
    ]);
    addTearDown(c.dispose);
    final row = c.listen(peopleGateRowProvider('c1'), (_, _) {});
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(row.read(), isTrue);
    expect(c.read(peopleOnProvider('c1')), isFalse);
    expect(await peopleOff(c, 'c1'), PeopleOff.done);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(row.read(), isFalse);
  });

  test('the relay not taking it: the hub wasn\'t told, People still on', () async {
    hub.drop();
    final r = await peopleOff(container(), 'c1');
    expect((r, r.told), (PeopleOff.hubNoAnswer, false));
    expect(verifier.drops, isEmpty);
    expect(prefs.getBool(peopleOnKey('c1')), isTrue);
  });
}
