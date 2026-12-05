/// ZigGate people: this phone's person account (people P15). Settings ›
/// Gate access shows it while signed in as a person: the masked contact,
/// sign out, and deleting the account (`DELETE /v1/people/me`,
/// relay/verifier/people.mjs).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/last_dashboard_store.dart';
import 'people_client.dart';
import 'people_gate_state.dart';
import 'people_homes.dart';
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

  /// Deletes the account on the verifier; when deleted (or the verifier
  /// says this phone is signed out already), everything People keeps on
  /// the phone goes with it.
  Future<PeopleDelete> delete() async {
    final r = await _ref.read(peopleClientProvider).deleteAccount();
    if (r == PeopleDelete.deleted) await peopleForget(_ref, device: true);
    // The verifier no longer knows this sign-in: nothing to tell it.
    if (r == PeopleDelete.signedOut) await peopleForget(_ref, tell: false);
    return r;
  }
}

final peopleAccountProvider = Provider<PeopleAccount>(PeopleAccount.new);
