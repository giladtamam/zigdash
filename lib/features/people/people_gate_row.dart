import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../remote/founder.dart' show peopleOfferedProvider, remoteSoldForProvider;
import '../../remote/remote_home.dart';
import '../../remote/remote_setup.dart' show atHomeProvider, peopleFitsProvider, remoteHomeProvider;
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'people_account.dart' show peopleSessionProvider;
import 'people_homes.dart';
import 'people_hub.dart';

/// Whether a gate's page shows its People row, People's one way in
/// (docs/design/people-navigation.md, change 1). From what this phone keeps
/// or hears from the hub, never the People server; a tap opens the People
/// address, which checks everything again. The first rule that holds:
/// 1. remote control not sold here, or it can't work for this Home (the
///    dashboard globe's rule): hidden;
/// 2. the remote login not settled (loading, refreshing, or an error that
///    may still carry an older value): hidden;
/// 3. no remote login on this phone: hidden;
/// 4. straight on the hub's broker, and the hub says People is off: shown
///    only where the relay offers People for the Home (turning on;
///    docs/design/people-prepared-hubs.md);
/// 5. signed in to People, the kept list says this phone owns the Home, and
///    People is on: shown;
/// 6. anything else (a family phone, signed out, a Home turned off): hidden.
final peopleGateRowProvider = Provider.autoDispose.family<bool, String>((ref, connectionId) {
  if (!ref.watch(remoteSoldForProvider(connectionId)) || !ref.watch(peopleFitsProvider(connectionId))) return false;
  final login = ref.watch(remoteHomeProvider(connectionId));
  if (login is! AsyncData<RemoteHome?> || login.isLoading || login.hasError) return false;
  final home = login.value;
  if (home == null) return false;
  final heard = peopleHeard(ref.watch(peopleStateProvider(connectionId)));
  if (heard != null && !heard.on && ref.watch(atHomeProvider(connectionId))) {
    return ref.watch(peopleOfferedProvider(connectionId));
  }
  // Kept through a refresh, not through an error that still carries it.
  if (ref.watch(peopleSessionProvider).asData?.value == null) return false;
  final owned = ref
      .watch(peopleHomesProvider)
      .where((h) => h.home == home.homeId && h.role == 'owner' && !h.pending)
      .firstOrNull;
  if (owned == null) return false;
  // The hub's state, when heard, decides alone; nothing kept overrules it.
  if (heard != null) return heard.on;
  // Away, or not heard yet: what this phone keeps; or, on a phone that never
  // turned People off itself (the owner's other phone), a Home the server
  // doesn't list as off.
  final prefs = ref.watch(sharedPreferencesProvider);
  return ref.watch(peopleOnProvider(connectionId)) ||
      (prefs.getBool(peopleOnKey(connectionId)) != false && !owned.offline);
});
