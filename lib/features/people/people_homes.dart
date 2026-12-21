/// ZigGate people: the Homes this person may open gates in, as the
/// verifier's `GET /v1/people/home` lists them (relay/verifier/gates.mjs).
/// Each is a Home of its own kind in the app: only its gates. The last list
/// is kept on the phone, so the app opens on them before the verifier answers.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../remote/relay_wire.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'people_client.dart';
import 'people_push.dart';

const _homesKey = 'people_homes';
const _waitingKey = 'people_waiting';

/// What a Home id may be: it goes into routes and prefs keys.
final _homeIdRe = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Whether [home] is a Home id this app takes: it goes into routes, prefs
/// keys and notification payloads.
bool peopleHomeIdOk(String home) => _homeIdRe.hasMatch(home);

final _addressRe = RegExp(r'^0x[0-9a-fA-F]{16}$');

/// A gate People may press: its key on the hub and its name.
class PeopleGate {
  const PeopleGate({required this.key, this.name});
  final String key;
  final String? name;

  Map<String, Object?> toJson() => {'key': key, 'name': name};

  static PeopleGate? fromJson(Object? j) {
    if (j is! Map) return null;
    final key = j['key'], name = j['name'];
    if (key is! String || key.isEmpty) return null;
    // A device never named in Zigbee2MQTT is called by its address: no name.
    return PeopleGate(key: key, name: name is String && name.isNotEmpty && !_addressRe.hasMatch(name) ? name : null);
  }
}

/// One Home this person belongs to. [pending]: this phone waits for the
/// owner's approval; [offline]: the hub can't be heard.
class PeopleHome {
  const PeopleHome({
    required this.home,
    this.role = 'member',
    this.name,
    this.gates = const [],
    this.pending = false,
    this.offline = false,
    this.planEnded = false,
  });

  final String home;
  final String role;

  /// The owner's name for the Home, when the verifier gives one.
  final String? name;
  final List<PeopleGate> gates;
  final bool pending;
  final bool offline;

  /// The Home's plan has ended (docs/design/pro-subscription.md): the
  /// verifier says so instead of "offline", so an invited person is told
  /// the truth. Nothing can be pressed until the owner brings it back.
  final bool planEnded;

  PeopleHome copyWith({bool? pending}) => PeopleHome(
        home: home,
        role: role,
        name: name,
        gates: gates,
        pending: pending ?? this.pending,
        offline: offline,
        planEnded: planEnded,
      );

  Map<String, Object?> toJson() => {
        'home': home,
        'role': role,
        'name': ?name,
        'gates': [for (final g in gates) g.toJson()],
        if (pending) 'pending': true,
        if (offline) 'offline': true,
        if (planEnded) RelayField.planEnded: true,
      };

  static PeopleHome? fromJson(Object? j) {
    if (j is! Map) return null;
    final home = j['home'], role = j['role'], name = j['name'], gates = j['gates'];
    if (home is! String || !_homeIdRe.hasMatch(home)) return null;
    return PeopleHome(
      home: home,
      role: role is String ? role : 'member',
      name: name is String && name.isNotEmpty ? name : null,
      gates: [
        if (gates is List)
          for (final g in gates)
            if (PeopleGate.fromJson(g) case final gate?) gate,
      ],
      pending: j['pending'] == true,
      offline: j['offline'] == true,
      planEnded: j[RelayField.planEnded] == true,
    );
  }
}

/// The owner's name for people Home [home] as kept on this phone, or null
/// (for a notification's title, also in a headless start).
String? peopleHomeName(SharedPreferences? prefs, String home) {
  final raw = prefs?.getString(_homesKey);
  if (raw == null) return null;
  try {
    final list = jsonDecode(raw);
    if (list is! List) return null;
    for (final h in list) {
      if (PeopleHome.fromJson(h) case final got? when got.home == home) return got.name;
    }
  } catch (_) {}
  return null;
}

/// The person's Homes: the kept list at once, the verifier's on [refresh].
class PeopleHomes extends Notifier<List<PeopleHome>> {
  @override
  List<PeopleHome> build() {
    final raw = ref.read(sharedPreferencesProvider).getString(_homesKey);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      return [
        if (list is List)
          for (final h in list)
            if (PeopleHome.fromJson(h) case final home?) home,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _keep(List<PeopleHome> homes, {bool waiting = false}) async {
    state = homes;
    final prefs = ref.read(sharedPreferencesProvider);
    if (waiting) {
      await prefs.setBool(_waitingKey, true);
    } else {
      await prefs.remove(_waitingKey);
    }
    if (homes.isEmpty) {
      await prefs.remove(_homesKey);
    } else {
      await prefs.setString(_homesKey, jsonEncode([for (final h in homes) h.toJson()]));
    }
  }

  /// A Home just joined: in the list at once, before the verifier is asked.
  Future<void> added(String home) async {
    if (state.any((h) => h.home == home)) return;
    await _keep([...state, PeopleHome(home: home)]);
  }

  /// No Homes on this phone (signed out, or the account deleted).
  Future<void> clear() => _keep(const []);

  /// A new phone waits for the owner's approval, with no Home to list: a
  /// phone approved for none is told how many it has, not which. Kept, so the
  /// app opens on the waiting and not on the Zigbee setup.
  bool get waiting => ref.read(sharedPreferencesProvider).getBool(_waitingKey) ?? false;

  /// Asks the verifier again. Signed out: no Homes. Not reached: the kept
  /// list stays. A phone approved for no Home keeps its Homes, all waiting.
  /// Each call asks the verifier itself: a caller that just wrote a Home
  /// needs an answer from after its write.
  ///
  /// Push registers again when a wait ends: a Home kept as waiting comes
  /// back approved (the verifier dropped the registration when the phone
  /// was made to wait), or the kept flag that this phone waits, with no Home
  /// kept, gives way to Homes. A person the operator revoked and let back in
  /// on the same phone has theirs dropped while the phone counts it as sent
  /// (people-polish.md, change 4).
  Future<PeopleCall> refresh() async {
    final (r, homes, pending) = await ref.read(peopleClientProvider).homes();
    switch (r) {
      case PeopleCall.ok:
        final none = homes.isEmpty && pending > 0;
        // Read after the answer, right before the write: a sign-out or a new
        // sign-in during the call leaves no stale value.
        final waited = waiting;
        final held = {for (final h in state) if (h.pending) h.home};
        await _keep(none ? [for (final h in state) h.copyWith(pending: true)] : homes, waiting: none && state.isEmpty);
        final approved = homes.any((h) => !h.pending && held.contains(h.home));
        if (approved || (waited && homes.isNotEmpty)) unawaited(ref.read(peoplePushProvider).sync(again: true));
      case PeopleCall.signedOut:
        await _keep(const []);
      default:
        break;
    }
    return r;
  }

  /// At start, once the account settled: one refresh when the kept flag
  /// says this phone waits for an owner. A phone approved while the app was
  /// closed then gets its Homes, and its push, whatever screen it opens on:
  /// with the flag set it has no People Home to refresh from.
  Future<void> refreshIfWaiting() async {
    if (!waiting) return;
    try {
      await refresh();
    } catch (_) {
      // Asked again at the next start, or from the sign-in.
    }
  }
}

final peopleHomesProvider = NotifierProvider<PeopleHomes, List<PeopleHome>>(PeopleHomes.new);
