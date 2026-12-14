import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alert_push.dart' show AlertTap;
import 'package:zigdash/features/people/people_notice.dart';
import 'package:zigdash/features/people/people_tap.dart';
import 'package:zigdash/remote/remote_home.dart';

const _home = '0123456789abcdef';

RemoteHome _login(String homeId) =>
    RemoteHome(homeId: homeId, url: 'wss://relay.example/mqtt', username: 'u', password: 'p', key: Uint8List(32));

PeoplePushNotice _notice(String kind) =>
    PeoplePushNotice.decode(jsonEncode({'v': 1, 'kind': kind, 'home': _home, 'at': 1700000000000}))!;

/// A tap on a People notification (people-navigation.md, change 7): its
/// payload, read only by the People path, and the hub it opens People on.
void main() {
  group('the payload', () {
    test('each kind: written with the notification, read back by the People path only', () {
      for (final kind in PeoplePushNotice.kinds) {
        final payload = PeopleTap.payload(_notice(kind));
        expect(payload, 'people:$_home:$kind');
        final tap = PeopleTap.parse(payload)!;
        expect((tap.home, tap.kind), (_home, kind));
        expect(AlertTap.parse(payload), isNull, reason: 'not an Alerts tap');
      }
    });

    test("an Alerts payload is no People tap, one on a People Home's key included", () {
      for (final payload in [
        'c1|0xabc|Home|gateOpen',
        'c1|0xabc|Home',
        'c1||Home|peopleOwnerMove;+97250****123;1765281600000',
        'people:$_home|0xabc|Home|gateOpen',
        'people:$_home|0xabc|Home: Beach|gateOpen',
      ]) {
        expect(PeopleTap.parse(payload), isNull, reason: payload);
      }
    });

    test('anything else is refused', () {
      for (final payload in [
        null,
        '',
        'people',
        'people:$_home',
        'people:$_home:',
        'people::phone_waiting',
        'people:$_home:gate_open',
        'people:$_home:phone_waiting:x',
        'alerts:$_home:phone_waiting',
        'people:a/b:phone_waiting',
        'people:${'a' * 65}:phone_waiting',
      ]) {
        expect(PeopleTap.parse(payload), isNull, reason: '$payload');
      }
    });

    test("a notice whose Home id isn't one this app takes is not shown", () {
      for (final home in ['a:b', 'a|b', '../setup', 'a/b', '', 'x' * 65]) {
        expect(PeoplePushNotice.decode(jsonEncode({'v': 1, 'kind': 'phone_waiting', 'home': home})), isNull, reason: home);
      }
      expect(PeoplePushNotice.decode(jsonEncode({'v': 1, 'kind': 'phone_waiting', 'home': 'A-z_9'})), isNotNull);
    });
  });

  group('the hub a tap opens People on', () {
    Future<String?> opens(PeopleTap tap, List<(String, RemoteHome?)> hubs, {Set<String> unreadable = const {}}) =>
        peopleTapConnection(tap, [for (final (id, _) in hubs) id], (id) async {
          if (unreadable.contains(id)) throw StateError('keystore');
          return hubs.firstWhere((h) => h.$1 == id).$2;
        });

    for (final kind in ['phone_waiting', 'invite_accepted', 'link_used']) {
      test("$kind: People on the hub whose login is the notice's Home", () async {
        expect(await opens(PeopleTap(_home, kind), [('c1', _login('other')), ('c2', _login(_home))]), 'c2');
      });
    }

    test('move_pending, or a notice added later: the app as it is, though the hub is here', () async {
      expect(await opens(const PeopleTap(_home, 'move_pending'), [('c1', _login(_home))]), isNull);
      expect(await opens(const PeopleTap(_home, 'gate_shared'), [('c1', _login(_home))]), isNull, reason: 'only the three open People');
      expect(peopleTapOpens, {'phone_waiting', 'invite_accepted', 'link_used'});
    });

    test('a Home no hub here has: the app as it is, also on a phone with one hub', () async {
      const tap = PeopleTap(_home, 'phone_waiting');
      expect(await opens(tap, [('c1', _login('other'))]), isNull);
      expect(await opens(tap, [('c1', null)]), isNull, reason: 'a hub with no remote login');
      expect(await opens(tap, []), isNull);
    });

    test("a login that can't be read is no match, and the scan goes on", () async {
      const tap = PeopleTap(_home, 'phone_waiting');
      expect(await opens(tap, [('c1', _login('other')), ('c2', _login(_home))], unreadable: {'c1'}), 'c2');
      expect(await opens(tap, [('c1', _login(_home))], unreadable: {'c1'}), isNull);
    });
  });
}
