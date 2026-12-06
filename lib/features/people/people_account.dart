/// ZigGate people: this phone's person account (people P15). Settings ›
/// Gate access shows it while signed in as a person: the masked contact,
/// sign out, and deleting the account (`DELETE /v1/people/me`,
/// relay/verifier/people.mjs).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/last_dashboard_store.dart';
import '../../data/database/database.dart' show Connection;
import '../../data/repositories/connection_repo.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart';
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'people_client.dart';
import 'people_gate_state.dart';
import 'people_homes.dart';
import 'people_hub.dart';
import 'people_push.dart';

/// This phone's sign-in as a person, or null. Invalidated on sign-out.
final peopleSessionProvider = FutureProvider.autoDispose<PeopleSession?>(
  (ref) => ref.watch(peopleClientProvider).session(),
);

/// The person's side, gone from this phone: their notices, their Homes,
/// the one the app would open, the gates' states. [device]: the device key
/// too, so nothing People made is left (an account deleted, its
/// subscription with it on the verifier).
Future<void> peopleForget(Ref ref, {bool device = false, bool tell = true}) async {
  final client = ref.read(peopleClientProvider);
  await ref.read(peoplePushProvider).forget(tell: tell && !device, all: device);
  if (device) {
    await client.forgetDevice();
  } else {
    await client.forgetSession();
  }
  final store = ref.read(lastDashboardStoreProvider);
  for (final h in ref.read(peopleHomesProvider)) {
    await store.forget(peopleHomeKey(h.home));
  }
  await ref.read(peopleHomesProvider.notifier).clear();
  ref.invalidate(peopleGateStatesProvider);
  ref.invalidate(peopleSessionProvider);
}

/// The owned Homes whose hubs still wait to hear People is off: kept
/// before a delete is sent, so a lost answer doesn't leave them on.
const peoplePendingOffKey = 'people.pendingOff';

/// Signing out and deleting the account, for Settings › Gate access.
class PeopleAccount {
  PeopleAccount(this._ref);
  final Ref _ref;

  /// Signing out isn't deleting: no Home waits for `off` after it.
  Future<void> signOut() async {
    await _ref.read(sharedPreferencesProvider).remove(peoplePendingOffKey);
    await peopleForget(_ref);
  }

  /// Any signed call heard that the verifier knows this phone no more:
  /// with Homes waiting for `off` (a delete whose answer was lost), they
  /// hear it, and the account's keys leave the phone. One at a time.
  Future<void> accountGone() => _gone ??= _accountGone().whenComplete(() => _gone = null);
  Future<void>? _gone;

  Future<void> _accountGone() async {
    final prefs = _ref.read(sharedPreferencesProvider);
    if (prefs.getStringList(peoplePendingOffKey)?.isNotEmpty != true) return;
    await _finishOff();
    await peopleForget(_ref, device: true);
  }

  /// At app start: Homes still waiting for `off` are settled. Signed in:
  /// the verifier is asked (gone → [accountGone] sends them; there → no
  /// delete happened); not signed in: nothing deleted to finish.
  Future<void> finishAtStart() async {
    final prefs = _ref.read(sharedPreferencesProvider);
    if (prefs.getStringList(peoplePendingOffKey)?.isNotEmpty != true) return;
    final client = _ref.read(peopleClientProvider);
    if (await client.session() == null) return prefs.remove(peoplePendingOffKey).then((_) {});
    final (r, _, _) = await client.homes();
    if (r == PeopleCall.ok || (r == PeopleCall.signedOut && !client.accountGone)) {
      await prefs.remove(peoplePendingOffKey);
    }
  }

  /// Before the delete confirm: the person's Homes asked again, and the
  /// ones they own (whose People turn off with the account). Signed out on
  /// the verifier: signed out here too, and when the account is gone (a
  /// delete whose answer was lost), the hubs still waiting are told.
  Future<(PeopleCall, Set<String>)> beforeDelete() async {
    final kept = _ref.read(peopleHomesProvider);
    final r = await _ref.read(peopleHomesProvider.notifier).refresh();
    if (r == PeopleCall.signedOut) {
      await _signedOut();
      // The refresh emptied the list first: the Homes the app may open, too.
      final store = _ref.read(lastDashboardStoreProvider);
      for (final h in kept) {
        await store.forget(peopleHomeKey(h.home));
      }
    }
    final owned = {
      for (final h in _ref.read(peopleHomesProvider))
        if (h.role == 'owner' && !h.pending) h.home,
    };
    return (r, r == PeopleCall.ok ? owned : const <String>{});
  }

  /// Deletes the account on the verifier; when deleted (or the verifier
  /// says this phone is signed out already), everything People keeps on
  /// the phone goes with it. The [owned] Homes are kept first as waiting
  /// for `off`; once deleted, the hubs of the Homes the verifier names are
  /// told People is off (it holds no Home key).
  Future<PeopleDelete> delete({Set<String> owned = const {}}) async {
    final prefs = _ref.read(sharedPreferencesProvider);
    // An older list never stays: it may name a Home no longer theirs.
    if (owned.isNotEmpty) {
      await prefs.setStringList(peoplePendingOffKey, owned.toList());
    } else {
      await prefs.remove(peoplePendingOffKey);
    }
    final (r, homes) = await _ref.read(peopleClientProvider).deleteAccount();
    switch (r) {
      case PeopleDelete.deleted:
        // The verifier's list is the one that counts.
        await prefs.setStringList(peoplePendingOffKey, homes.toList());
        await _finishOff();
        await peopleForget(_ref, device: true);
      case PeopleDelete.signedOut:
        // The verifier no longer knows this sign-in: nothing to tell it.
        await _signedOut();
      case PeopleDelete.unreachable:
        // Deleted or not: kept for the next try, which will know.
        break;
      default:
        await prefs.remove(peoplePendingOffKey);
    }
    return r;
  }

  /// Signed out on the verifier: the account gone (unknown phone) sends
  /// the waiting `off`s; a sign-in that only ended leaves the Homes on.
  Future<void> _signedOut() async {
    final gone = _ref.read(peopleClientProvider).accountGone;
    if (gone) {
      await _finishOff();
    } else {
      await _ref.read(sharedPreferencesProvider).remove(peoplePendingOffKey);
    }
    // Gone: the device key with it, as for a delete answered.
    await peopleForget(_ref, tell: false, device: gone);
  }

  /// People off on this phone's connections to the Homes waiting for it
  /// (the verifier's Home ids, matched through each connection's remote
  /// login), all at once, each within 5 s. Best effort: the verifier
  /// already refuses every press.
  Future<void> _finishOff() async {
    final prefs = _ref.read(sharedPreferencesProvider);
    final owned = (prefs.getStringList(peoplePendingOffKey) ?? const <String>[]).toSet();
    if (owned.isEmpty) return prefs.remove(peoplePendingOffKey).then((_) {});
    List<Connection> connections = const [];
    try {
      connections = await _ref.read(connectionRepoProvider).watchAll().first.timeout(const Duration(seconds: 2));
    } catch (_) {}
    await Future.wait([for (final c in connections) _offAt(c.id, owned)]);
    await prefs.remove(peoplePendingOffKey);
  }

  Future<void> _offAt(String connectionId, Set<String> owned) async {
    final prefs = _ref.read(sharedPreferencesProvider);
    try {
      final login = await _ref.read(remoteHomeStoreProvider).read(connectionId);
      if (login == null || !owned.contains(login.homeId)) return;
      // Forgotten first: whatever the hub hears, this phone no longer has People on there.
      await peopleForgetOn(prefs, connectionId);
      await () async {
        final mgr = await _ref.read(mqttManagerProvider(connectionId).future);
        await peopleOffAfterDelete(
          mgr: mgr,
          login: login,
          prefs: prefs,
          connectionId: connectionId,
          timeout: const Duration(seconds: 4),
        );
      }().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Not reached: the hub keeps People on, but nothing presses without the verifier's keys.
    }
  }
}

final peopleAccountProvider = Provider<PeopleAccount>((ref) {
  final account = PeopleAccount(ref);
  // Whichever call hears the account is gone, the waiting offs go out.
  ref.watch(peopleClientProvider).onAccountGone = account.accountGone;
  return account;
});
