import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_account.dart' show peopleSessionProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_row.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_hub.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/founder.dart' show FounderStatus, founderStatusProvider, remoteSoldForProvider;
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

import '../gates/fake_hub.dart';

const _homeId = 'h1';

final _login = RemoteHome(homeId: _homeId, url: 'https://relay.example', username: 'u', password: 'p', key: Uint8List(32));

/// What the relay says of the Home: People offered, or not.
final _offered = FounderStatus(people: true, fetchedAt: DateTime(2026, 12, 21));
final _notOffered = FounderStatus(fetchedAt: DateTime(2026, 12, 21));

const _session = PeopleSession(phone: '00112233aabbccdd', person: 'p1', contact: '+97250****123');

class _Homes extends PeopleHomes {
  _Homes(this.list);
  final List<PeopleHome> list;

  @override
  List<PeopleHome> build() => list;

  /// The list as a refresh brings it back.
  void put(List<PeopleHome> homes) => state = homes;
}

/// The gate page's People row (docs/design/people-navigation.md, change 1):
/// shown or hidden from what this phone keeps or hears, rule by rule.
void main() {
  late SharedPreferences prefs;
  late FakeHub hub;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    hub = FakeHub();
    addTearDown(hub.dispose);
  });

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void hubSays(bool on) => hub.send(PeopleTopics.state, {'v': 1, 'on': on}, retain: true);

  /// The row for this phone; the remote login from [login] (none: no login);
  /// [status] is the Home's status as the relay gave it (none: nothing
  /// kept and no answer), or [statusRead] when it is still on its way.
  Future<bool> row({
    FounderStatus? status,
    Future<FounderStatus?> Function()? statusRead,
    bool sold = true,
    bool fits = true,
    Future<RemoteHome?> Function()? login,
    bool noLogin = false,
    PeopleSession? session = _session,
    Future<PeopleSession?> Function()? sessionRead,
    List<PeopleHome> homes = const [PeopleHome(home: _homeId, role: 'owner')],
    void Function(ProviderContainer c)? then,
  }) async {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      remoteSoldForProvider.overrideWith((ref, _) => sold),
      peopleFitsProvider.overrideWith((ref, _) => fits),
      founderStatusProvider.overrideWith((ref, _) => statusRead?.call() ?? Future.value(status)),
      remoteHomeProvider.overrideWith((ref, _) => noLogin ? Future.value(null) : login?.call() ?? Future.value(_login)),
      mqttManagerProvider.overrideWith((ref, _) async => hub),
      atHomeProvider.overrideWith((ref, _) => hub.endpoint == MqttEndpoint.local),
      peopleSessionProvider.overrideWith((ref) => sessionRead?.call() ?? Future.value(session)),
      peopleHomesProvider.overrideWith(() => _Homes(homes)),
    ]);
    addTearDown(c.dispose);
    final sub = c.listen(peopleGateRowProvider('c1'), (_, _) {});
    await settle();
    then?.call(c);
    await settle();
    return sub.read();
  }

  group('hidden', () {
    test('remote control not sold here', () async => expect(await row(sold: false), isFalse));

    test('remote control can\'t work for this home', () async => expect(await row(fits: false), isFalse));

    test('while the remote login loads', () async {
      expect(await row(login: () => Completer<RemoteHome?>().future), isFalse);
    });

    test('a remote login that can\'t be read', () async {
      expect(await row(login: () => Future.error(StateError('keystore'))), isFalse);
    });

    test('while the remote login refreshes', () async {
      var calls = 0;
      expect(
        await row(
          login: () => calls++ == 0 ? Future.value(_login) : Completer<RemoteHome?>().future,
          then: (c) => c.invalidate(remoteHomeProvider('c1')),
        ),
        isFalse,
      );
    });

    test('a remote login that fails when read again, still carrying the earlier one', () async {
      var calls = 0;
      bool? before;
      expect(
        await row(
          login: () => calls++ == 0 ? Future.value(_login) : Future.error(StateError('keystore')),
          then: (c) {
            before = c.read(peopleGateRowProvider('c1'));
            c.invalidate(remoteHomeProvider('c1'));
          },
        ),
        isFalse,
      );
      expect(before, isTrue, reason: 'shown before the error');
    });

    test('a sign-in that fails when read again, still carrying the earlier one', () async {
      var calls = 0;
      bool? before;
      expect(
        await row(
          sessionRead: () => calls++ == 0 ? Future.value(_session) : Future.error(StateError('keystore')),
          then: (c) {
            before = c.read(peopleGateRowProvider('c1'));
            c.invalidate(peopleSessionProvider);
          },
        ),
        isFalse,
      );
      expect(before, isTrue, reason: 'shown before the error');
    });

    test('a family phone at home, People on', () async {
      hubSays(true);
      expect(await row(homes: const [PeopleHome(home: _homeId)]), isFalse);
    });

    test('signed out, or a sign-in the server ended, with the kept list still saying owner', () async {
      hubSays(true);
      expect(await row(session: null), isFalse);
    });

    test('signed in again from Settings › Gate access (people-polish.md, D1 (a)): shown again once the list is back', () async {
      hubSays(true);
      PeopleSession? now;
      late ProviderContainer container;
      // After a sign-out: no session, and the kept list cleared (peopleForget).
      expect(await row(sessionRead: () async => now, homes: const [], then: (c) => container = c), isFalse);
      // The sign-in invalidates the session…
      now = _session;
      container.invalidate(peopleSessionProvider);
      await settle();
      expect(container.read(peopleGateRowProvider('c1')), isFalse, reason: 'signed in, but the list is still empty');
      // …and its refresh brings the list back.
      (container.read(peopleHomesProvider.notifier) as _Homes).put(const [PeopleHome(home: _homeId, role: 'owner')]);
      await settle();
      expect(container.read(peopleGateRowProvider('c1')), isTrue);
    });

    test('an owner still waiting for approval', () async {
      hubSays(true);
      expect(await row(homes: const [PeopleHome(home: _homeId, role: 'owner', pending: true)]), isFalse);
    });

    test('away, after this phone turned People off: the kept list still says owner, but offline', () async {
      hub.endpoint = MqttEndpoint.relay;
      await prefs.setBool(peopleOnKey('c1'), false);
      expect(await row(homes: const [PeopleHome(home: _homeId, role: 'owner', offline: true)]), isFalse);
    });

    test('through the home\'s remote address, the hub says off: no turn-on row, and the "off" wins over the kept list', () async {
      hub.endpoint = MqttEndpoint.remote;
      await prefs.setBool(peopleOnKey('c1'), true);
      hubSays(false);
      expect(await row(status: _offered), isFalse);
    });

    // People only on prepared hubs (docs/design/people-prepared-hubs.md).
    test('no remote login on this phone, even where People would be offered', () async {
      expect(await row(noLogin: true, status: _offered), isFalse);
    });

    test('at home, the hub says off, and the relay doesn\'t offer People for the home', () async {
      hubSays(false);
      expect(await row(status: _notOffered), isFalse);
    });

    test('at home, the hub says off, and the relay said nothing about the home', () async {
      hubSays(false);
      expect(await row(), isFalse);
    });

    test('at home, the hub says off, while the relay is still asked', () async {
      hubSays(false);
      expect(await row(statusRead: () => Completer<FounderStatus?>().future), isFalse);
    });

    test('at home, the hub says off, and the status can\'t be read', () async {
      hubSays(false);
      expect(await row(statusRead: () => Future.error(StateError('keystore'))), isFalse);
    });
  });

  group('shown', () {
    test('at home, the hub says off, and the relay offers People: turning on, for any phone with a remote login', () async {
      hubSays(false);
      expect(await row(session: null, homes: const [], status: _offered), isTrue);
    });

    test('the row appears once the relay says People is offered (after a pull)', () async {
      hubSays(false);
      FounderStatus? said = _notOffered;
      late ProviderContainer container;
      expect(await row(statusRead: () async => said, then: (c) => container = c), isFalse);
      said = _offered;
      container.invalidate(founderStatusProvider('c1'));
      await settle();
      expect(container.read(peopleGateRowProvider('c1')), isTrue);
    });

    // A Home that has People on is not asked the new question: the
    // owner's phones stay in, whatever the status says.
    test('People on at home for a signed-in owner, on a home the relay doesn\'t offer People for', () async {
      hubSays(true);
      expect(await row(status: _notOffered), isTrue);
    });

    test('People on, away, the owner\'s other phone, with no status at all', () async {
      hub.endpoint = MqttEndpoint.relay;
      expect(await row(), isTrue);
      expect(await row(status: _notOffered), isTrue);
    });

    test('at home, the hub says on, and this phone owns the home', () async {
      hubSays(true);
      await prefs.setBool(peopleOnKey('c1'), false);
      expect(await row(), isTrue, reason: 'the hub\'s word wins over what was kept');
    });

    test('away, the owner\'s phone that turned People on', () async {
      hub.endpoint = MqttEndpoint.relay;
      await prefs.setBool(peopleOnKey('c1'), true);
      expect(await row(), isTrue);
    });

    test('away, the owner\'s other phone, which never turned People on itself', () async {
      hub.endpoint = MqttEndpoint.relay;
      expect(await row(), isTrue);
    });
  });
}
