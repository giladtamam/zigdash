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

/// Whether this phone keeps a People device key, read each time Settings
/// shows; a failed read counts as none. Signed out with one, Settings ›
/// Gate access is the way back in (people-polish.md, D1 (a)). Other
/// people's keys on this phone don't count.
final peopleDeviceKeyProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.watch(peopleClientProvider).hasDeviceKey();
  } catch (_) {
    return false;
  }
});

/// The person's side, gone from this phone: their notices, their Homes,
/// the one the app would open, the gates' states. [device]: the device key
/// too, so nothing People made is left (an account deleted, its
/// subscription with it on the verifier). [endSession]: the verifier ends
/// the sign-in's session too (a sign-out), after the notices are dropped.
Future<void> peopleForget(Ref ref, {bool device = false, bool tell = true, bool endSession = false}) async {
  final client = ref.read(peopleClientProvider);
  await ref.read(peoplePushProvider).forget(tell: tell && !device, all: device);
  if (endSession) await client.endSession();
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
  ref.invalidate(peopleDeviceKeyProvider);
}

/// Signing out and deleting the account, for Settings › Gate access.
class PeopleAccount {
  PeopleAccount(this._ref);
  final Ref _ref;

  /// Signing out isn't deleting: nothing waits for `off` after it (the
  /// client forgets that with the sign-in). The verifier ends the session,
  /// best effort: the phone signs out without an answer too.
  Future<void> signOut() => peopleForget(_ref, endSession: true);

  /// The verifier knows [phone] no more (401 unknown_phone, from any
  /// call; PeopleClient runs this before forgetting the sign-in): the
  /// account is gone, so everything People kept leaves the phone, the
  /// device key too, first (a sign-in made while the hubs are told stays);
  /// then [homes], those a delete from this phone left waiting (its answer
  /// lost), hear People is off.
  Future<void> accountGone(String phone, Set<String> homes) async {
    await peopleForget(_ref, device: true, tell: false);
    if (homes.isNotEmpty) await _offAll(homes);
  }

  /// At app start: a delete whose answer may be lost is settled by one
  /// signed call (unknown_phone sends the offs, any 200 or other 401 drops
  /// them; the client decides). Not signed in: nothing to settle. One at a time.
  Future<void> finishAtStart() => _starting ??= _finishAtStart().whenComplete(() => _starting = null);
  Future<void>? _starting;

  Future<void> _finishAtStart() async {
    final client = _ref.read(peopleClientProvider);
    final pending = await client.readPendingOff();
    if (pending == null) return;
    // Not signed in, or signed in as another phone since: nothing of that delete to settle.
    if ((await client.session())?.phone != pending.$1) return client.clearPendingOff();
    await client.homes();
  }

  /// Before the delete confirm: the person's Homes asked again, and the
  /// ones they own (whose People turn off with the account). Signed out on
  /// the verifier: signed out here too (gone: [accountGone] has run).
  Future<(PeopleCall, Set<String>)> beforeDelete() async {
    final kept = _ref.read(peopleHomesProvider);
    final r = await _ref.read(peopleHomesProvider.notifier).refresh();
    if (r == PeopleCall.signedOut) {
      await peopleForget(_ref, tell: false);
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
  /// the phone goes with it. The [owned] Homes are kept first for this
  /// phone (a lost answer is settled by the next signed call); once
  /// deleted, the hubs of the Homes the verifier names are told People is
  /// off (it holds no Home key).
  Future<PeopleDelete> delete({Set<String> owned = const {}}) async {
    final client = _ref.read(peopleClientProvider);
    // None owned: an older list never stays (it may name a Home no longer theirs).
    await client.keepPendingOff(owned);
    final (r, homes) = await client.deleteAccount();
    switch (r) {
      case PeopleDelete.deleted:
        // The verifier's list is the one that counts; kept until the hubs
        // are told, so an app stopped meanwhile finishes at its next start.
        await client.keepPendingOff(homes);
        if (homes.isNotEmpty) await _offAll(homes);
        await client.clearPendingOff();
        await peopleForget(_ref, device: true);
      case PeopleDelete.signedOut:
        // The verifier no longer knows this sign-in: nothing to tell it.
        await peopleForget(_ref, tell: false);
      case PeopleDelete.unreachable:
        // Deleted or not: kept for the next signed call, which will know.
        break;
      default:
        await client.clearPendingOff();
    }
    return r;
  }

  /// People off on this phone's connections to [owned] (the verifier's
  /// Home ids, matched through each connection's remote login), all at
  /// once, each within 5 s. Best effort: the verifier already refuses
  /// every press.
  Future<void> _offAll(Set<String> owned) async {
    List<Connection> connections = const [];
    try {
      connections = await _ref.read(connectionRepoProvider).watchAll().first.timeout(const Duration(seconds: 2));
    } catch (_) {}
    await Future.wait([for (final c in connections) _offAt(c.id, owned)]);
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
