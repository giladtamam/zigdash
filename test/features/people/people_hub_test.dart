import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_seal.dart';

import '../gates/fake_hub.dart';

final _key = Uint8List.fromList(List<int>.generate(32, (i) => i));
const _real = 'ebVWLo_mVPlAeLES6KmLp5AfhTrmlb7X4OORC60ElmQ';
const _forged = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

String _state({Object? sealed, String? plain = _forged, bool on = true}) => jsonEncode({
      'v': 1,
      'on': on,
      'enginePub': ?plain,
      'sealed': ?sealed,
      'autoClose': ['0xabc'],
      'phones': [
        {'id': 'a1', 'n': 'Dana'},
        {'id': 'b2'},
      ],
    });

String _seal(Uint8List key, Map<String, Object?> m) => base64.encode(RemoteSeal.seal(key, m));

void main() {
  group('the state', () {
    test('the engine key only from `sealed`, opened with the Home key', () {
      final s = PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'at': 1, 'dir': 's'})), _key)!;
      expect(s.on, isTrue);
      expect(s.enginePub, _real);
      expect(s.autoClose, ['0xabc']);
      expect(s.phones.map((p) => (p.id, p.name)), [('a1', 'Dana'), ('b2', null)]);
    });

    test('a forged plain key is ignored: alone, beside another key\'s seal, or a seal saying "c"', () {
      expect(PeopleHubState.parse(_state(), _key)!.enginePub, isNull);
      final other = Uint8List.fromList(List<int>.filled(32, 7));
      expect(PeopleHubState.parse(_state(sealed: _seal(other, {'enginePub': _real, 'dir': 's'})), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'dir': 'c'})), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: 'not base64!'), _key)!.enginePub, isNull);
      expect(PeopleHubState.parse(_state(sealed: _seal(_key, {'enginePub': _real, 'dir': 's'})), null)!.enginePub, isNull);
    });

    test('off, and what isn\'t a state', () {
      expect(PeopleHubState.parse('{"v":1,"on":false}', _key)!.on, isFalse);
      expect(PeopleHubState.parse('{"v":2,"on":true}', _key), isNull);
      expect(PeopleHubState.parse('nope', _key), isNull);
    });
  });

  test('a set at home: the body sealed with `at` (always later) and dir "c"', () {
    final a = RemoteSeal.unseal(_key, base64.decode(peopleSetPayload(_key, {'servicePub': _real}, now: () => 5000)))!;
    expect(a, {'servicePub': _real, 'at': 5000, 'dir': 'c'});
    final b = RemoteSeal.unseal(_key, base64.decode(peopleSetPayload(_key, {'off': true}, now: () => 5000)))!;
    expect(b['at'], 5001);
  });

  group('the gate page\'s broker check', () {
    late SharedPreferences prefs;
    late DateTime now;
    late int checks;
    late bool? answer;
    late FakeHub hub;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      now = DateTime(2026, 12, 4, 9);
      checks = 0;
      answer = true;
      hub = FakeHub();
      addTearDown(hub.dispose);
    });

    ProviderContainer container({bool on = true}) {
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mqttManagerProvider.overrideWith((ref, _) async => hub),
        peopleStateProvider.overrideWith((ref, _) => Stream.value(PeopleHubState(on: on))),
        peopleCheckNowProvider.overrideWithValue(() => now),
        peopleBrokerCheckProvider.overrideWithValue((_) async {
          checks++;
          return answer;
        }),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<bool> read(ProviderContainer c) async {
      final sub = c.listen(peopleOnProvider('c1'), (_, _) {});
      await c.read(peopleStateProvider('c1').future);
      final r = await c.read(peopleBrokerOpenProvider('c1').future);
      sub.close();
      return r;
    }

    test('People off: never checked', () async {
      expect(await read(container(on: false)), isFalse);
      expect(checks, 0);
    });

    test('at most once a day, the answer kept in between', () async {
      expect(await read(container()), isTrue);
      answer = false;
      now = now.add(const Duration(hours: 23));
      expect(await read(container()), isTrue);
      expect(checks, 1);
      now = now.add(const Duration(hours: 2));
      expect(await read(container()), isFalse);
      expect(checks, 2);
      // No answer (away): the last one stands.
      answer = null;
      now = now.add(const Duration(days: 1));
      expect(await read(container()), isFalse);
    });

    test('away: not checked; no answer: checked again next time', () async {
      hub.endpoint = MqttEndpoint.relay;
      expect(await read(container()), isFalse);
      expect(checks, 0);
      hub.endpoint = MqttEndpoint.local;
      answer = null;
      expect(await read(container()), isFalse);
      expect(checks, 1);
      answer = true;
      expect(await read(container()), isTrue);
      expect(checks, 2);
    });
  });
}
