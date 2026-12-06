/// ZigGate people: the Homes this person may open gates in, as the
/// verifier's `GET /v1/people/home` lists them (relay/verifier/gates.mjs).
/// Each is a Home of its own kind in the app: only its gates. The last list
/// is kept on the phone, so the app opens on them before the verifier answers.
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'people_client.dart';

const _homesKey = 'people_homes';

/// What a Home id may be: it goes into routes and prefs keys.
final _homeIdRe = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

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
    return PeopleGate(key: key, name: name is String && name.isNotEmpty ? name : null);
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
  });

  final String home;
  final String role;

  /// The owner's name for the Home, when the verifier gives one.
  final String? name;
  final List<PeopleGate> gates;
  final bool pending;
  final bool offline;

  PeopleHome copyWith({bool? pending}) => PeopleHome(
        home: home,
        role: role,
        name: name,
        gates: gates,
        pending: pending ?? this.pending,
        offline: offline,
      );

  Map<String, Object?> toJson() => {
        'home': home,
        'role': role,
        'name': ?name,
        'gates': [for (final g in gates) g.toJson()],
        if (pending) 'pending': true,
        if (offline) 'offline': true,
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

  Future<void> _keep(List<PeopleHome> homes) async {
    state = homes;
    final prefs = ref.read(sharedPreferencesProvider);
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

  /// Homes this phone waits for the owner's approval in, at the last answer.
  /// A phone approved for none is told how many, not which: with none kept
  /// (a new phone), the list is empty and this says it waits.
  int get waiting => _waiting;
  var _waiting = 0;

  /// Asks the verifier again. Signed out: no Homes. Not reached: the kept
  /// list stays. A phone approved for no Home keeps its Homes, all waiting.
  Future<PeopleCall> refresh() async {
    final (r, homes, pending) = await ref.read(peopleClientProvider).homes();
    switch (r) {
      case PeopleCall.ok:
        _waiting = homes.isEmpty ? pending : homes.where((h) => h.pending).length;
        await _keep(homes.isEmpty && pending > 0 ? [for (final h in state) h.copyWith(pending: true)] : homes);
      case PeopleCall.signedOut:
        _waiting = 0;
        await _keep(const []);
      default:
        break;
    }
    return r;
  }
}

final peopleHomesProvider = NotifierProvider<PeopleHomes, List<PeopleHome>>(PeopleHomes.new);
