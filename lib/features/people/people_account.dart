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

/// Signing out and deleting the account, for Settings › Gate access.
class PeopleAccount {
  PeopleAccount(this._ref);
  final Ref _ref;

  Future<void> signOut() => peopleForget(_ref);

  /// Before the delete confirm: the person's Homes asked again, and the
  /// ones they own (whose People turn off with the account). Signed out on
  /// the verifier: signed out here too.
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
  /// the phone goes with it. Only once deleted, the hubs of the [owned]
  /// Homes are told People is off (the verifier holds no Home key).
  Future<PeopleDelete> delete({Set<String> owned = const {}}) async {
    final r = await _ref.read(peopleClientProvider).deleteAccount();
    if (r == PeopleDelete.deleted) {
      if (owned.isNotEmpty) await _offAt(owned);
      await peopleForget(_ref, device: true);
    }
    // The verifier no longer knows this sign-in: nothing to tell it.
    if (r == PeopleDelete.signedOut) await peopleForget(_ref, tell: false);
    return r;
  }

  /// People off on this phone's connections to the [owned] Homes (the
  /// verifier's Home ids, matched through each connection's remote login).
  /// Best effort: the verifier already refuses every press.
  Future<void> _offAt(Set<String> owned) async {
    final prefs = _ref.read(sharedPreferencesProvider);
    final List<Connection> connections;
    try {
      connections = await _ref.read(connectionRepoProvider).watchAll().first.timeout(const Duration(seconds: 5));
    } catch (_) {
      return;
    }
    for (final c in connections) {
      try {
        final login = await _ref.read(remoteHomeStoreProvider).read(c.id);
        if (login == null || !owned.contains(login.homeId)) continue;
        try {
          final mgr = await _ref.read(mqttManagerProvider(c.id).future).timeout(const Duration(seconds: 5));
          await peopleOffAfterDelete(mgr: mgr, login: login, prefs: prefs, connectionId: c.id);
        } catch (_) {
          await peopleForgetOn(prefs, c.id);
        }
      } catch (_) {
        // The next connection still.
      }
    }
  }
}

final peopleAccountProvider = Provider<PeopleAccount>(PeopleAccount.new);
