/// A tap on a People notification (people-navigation.md, change 7): the
/// notification's payload, and the hub it opens People on.
library;

import '../../remote/remote_home.dart';
import 'people_homes.dart' show peopleHomeIdOk;
import 'people_notice.dart';

class PeopleTap {
  const PeopleTap(this.home, this.kind);

  /// The notice's Home id on the verifier.
  final String home;

  /// One of [PeoplePushNotice.kinds].
  final String kind;

  /// The payload [parse] reads, `people:<home>:<kind>`. The Home id has no
  /// `:` or `|` ([PeoplePushNotice.decode] takes no other).
  static String payload(PeoplePushNotice notice) => 'people:${notice.home}:${notice.kind}';

  /// The tap a notification's [payload] holds; null for any other payload,
  /// an Alerts one (`id|ieee|home|kind`) included.
  static PeopleTap? parse(String? payload) {
    final parts = payload?.split(':');
    if (parts == null || parts.length != 3 || parts[0] != 'people') return null;
    final home = parts[1], kind = parts[2];
    if (!peopleHomeIdOk(home) || !PeoplePushNotice.kinds.contains(kind)) return null;
    return PeopleTap(home, kind);
  }
}

/// The notices whose tap opens People; any other (a move: the hub's own
/// move notice opens its screen) opens the app as it is.
const peopleTapOpens = {'phone_waiting', 'invite_accepted', 'link_used'};

/// The connection whose People [tap] opens, or null to open the app as it
/// is: a notice not in [peopleTapOpens], or a Home no hub on this phone
/// has. The hub is found by id only, the one whose remote
/// login's `homeId` is the notice's Home: never by name, nor as the only
/// hub, so a tap can't open another home. Each login is read on its own
/// ([login] may throw): one that can't be read is no match, and the scan
/// goes on.
Future<String?> peopleTapConnection(
  PeopleTap tap,
  Iterable<String> connectionIds,
  Future<RemoteHome?> Function(String connectionId) login,
) async {
  if (!peopleTapOpens.contains(tap.kind)) return null;
  for (final id in connectionIds) {
    RemoteHome? l;
    try {
      l = await login(id);
    } catch (_) {
      continue;
    }
    if (l?.homeId == tap.home) return id;
  }
  return null;
}
