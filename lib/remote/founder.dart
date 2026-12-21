import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'relay_wire.dart';
import 'remote_home.dart';
import 'remote_setup.dart';

/// A founder's pass (docs/design/founders-pass.md): remote control and Chat
/// for one Home, 90 days from the day its code was entered, kept by the
/// relay. What this phone last heard about it, kept with the Home's remote
/// login. The code itself is never kept.
class FounderStatus {
  const FounderStatus({
    this.kind,
    this.expiresAt,
    this.ended = false,
    this.deleted = false,
    this.paymentIssue = false,
    this.people = false,
    required this.fetchedAt,
  });

  /// "founder" for a pass, "plus" for a Home on a ZigDash Plus subscription
  /// (docs/design/pro-subscription.md); null for a Home bought with Pro.
  final String? kind;

  /// When the pass ends; for a plus Home, the end of the paid period (plus
  /// the relay's slack) or, once ended, when it ended. Null for a Pro Home.
  final DateTime? expiresAt;

  /// The relay said the pass or plan has ended (or answered 402
  /// `pass_ended` / `plan_ended`).
  final bool ended;

  /// The relay deleted the Home (410 `deleted`).
  final bool deleted;

  /// A plus Home whose payment didn't go through (grace period or on hold).
  final bool paymentIssue;

  /// The relay says People can be turned on for the Home: an installer set
  /// its hub up, or People was on already
  /// (docs/design/people-prepared-hubs.md).
  final bool people;

  /// When the relay last said so.
  final DateTime fetchedAt;

  bool get founder => kind == RelayKind.founder;

  /// A Home on a subscription: its own kind, not a founder's pass.
  bool get plus => kind == RelayKind.plus;

  /// A Home the relay keeps for a time (a pass or a plan), where a paired
  /// phone needs no purchase of its own.
  bool get timed => founder || plus;

  /// Over at [now]. A pass has a fixed end: the relay said so, or its end
  /// has passed. A plan renews, so a plus Home is ended only when the relay
  /// says so, never by this phone's clock.
  bool endedAt(DateTime now) => switch (kind) {
        RelayKind.founder => ended || deleted || (expiresAt != null && !now.isBefore(expiresAt!)),
        RelayKind.plus => ended || deleted,
        _ => false,
      };

  /// Remote control and Chat work through the pass or the plan at [now].
  bool activeAt(DateTime now) => timed && !deleted && !endedAt(now);

  /// The last 7 days of a pass: both screens show the date and Get Pro.
  /// Never for a plus Home: it renews.
  bool endsSoonAt(DateTime now) =>
      founder && activeAt(now) && expiresAt != null && expiresAt!.difference(now) <= const Duration(days: 7);

  /// Until when the relay keeps an ended plus Home; null when it gave no end.
  DateTime? get keptUntil => plus ? expiresAt?.add(relayKeptFor) : null;

  FounderStatus copyWith({bool? ended, bool? deleted, bool? people, DateTime? fetchedAt}) => FounderStatus(
        kind: kind,
        expiresAt: expiresAt,
        ended: ended ?? this.ended,
        deleted: deleted ?? this.deleted,
        paymentIssue: paymentIssue,
        people: people ?? this.people,
        fetchedAt: fetchedAt ?? this.fetchedAt,
      );

  static String? _kind(Object? k) => k == RelayKind.founder || k == RelayKind.plus ? k as String : null;

  /// From `GET /v1/homes/<id>`:
  /// `{kind, expires_at, ended, payment_issue, people}`, or the answer of
  /// `POST /v1/homes` and `/plan`.
  static FounderStatus fromRelay(Map<String, Object?> j, DateTime now) {
    final ms = j[RelayField.expiresAt];
    return FounderStatus(
      kind: _kind(j[RelayField.kind]),
      expiresAt: ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null,
      ended: j[RelayField.ended] == true,
      paymentIssue: j[RelayField.paymentIssue] == true,
      people: j[RelayField.people] == true,
      fetchedAt: now,
    );
  }

  Map<String, Object?> toJson() => {
        'kind': kind,
        'expires_at': expiresAt?.millisecondsSinceEpoch,
        'ended': ended,
        'deleted': deleted,
        'payment_issue': paymentIssue,
        'people': people,
        'fetched_at': fetchedAt.millisecondsSinceEpoch,
      };

  /// What was kept. One kept by a build from before `people` has no such
  /// key: what it says of the Home stands, but it counts as old, so the
  /// relay is asked at the next chance.
  static FounderStatus? fromJson(Object? j) {
    if (j is! Map) return null;
    final fetched = j['fetched_at'];
    if (fetched is! num) return null;
    final ms = j['expires_at'];
    final people = j['people'];
    return FounderStatus(
      kind: _kind(j['kind']),
      expiresAt: ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null,
      ended: j['ended'] == true,
      deleted: j['deleted'] == true,
      paymentIssue: j['payment_issue'] == true,
      people: people == true,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(people is bool ? fetched.toInt() : 0),
    );
  }
}

/// A founder's code as the relay hashes it: upper case, spaces and dashes
/// gone, I and L read as 1, O as 0 (Crockford base32).
String normaliseFounderCode(String code) => code
    .toUpperCase()
    .replaceAll(RegExp(r'[\s\-‐-―]'), '')
    .replaceAll(RegExp('[IL]'), '1')
    .replaceAll('O', '0');

const _nonceChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';

/// A random `redeem_nonce` (24 characters of `[A-Za-z0-9_-]`).
String newRedeemNonce([Random? random]) {
  final r = random ?? Random.secure();
  return String.fromCharCodes([for (var i = 0; i < 24; i++) _nonceChars.codeUnitAt(r.nextInt(_nonceChars.length))]);
}

/// The clock the pass is read against; replaced in tests.
final founderNowProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// How long a status from the relay stands before it is asked again.
const founderStatusFor = Duration(days: 1);

/// A kept status is still good at [now]: under a day old. One dated after
/// [now] (the phone's clock was moved back) counts as old, not as fresh for
/// ever.
bool founderStatusFresh(FounderStatus status, DateTime now) {
  final age = now.difference(status.fetchedAt);
  return !age.isNegative && age < founderStatusFor;
}

/// The founder status of [connectionId]'s Home: the cached one, asked of the
/// relay again when it is over a day old. Null without a remote login.
final founderStatusProvider = FutureProvider.autoDispose.family<FounderStatus?, String>((ref, connectionId) async {
  final login = await ref.watch(remoteHomeProvider(connectionId).future);
  if (login == null) return null;
  FounderStatus? cached;
  try {
    cached = await ref.watch(remoteHomeStoreProvider).readFounder(connectionId);
  } catch (_) {}
  final now = ref.read(founderNowProvider)();
  if (cached != null && founderStatusFresh(cached, now)) return cached;
  try {
    return await ref.read(remoteSetupProvider).founderStatus(connectionId) ?? cached;
  } catch (_) {
    return cached;
  }
});

/// Asks the relay for the status now (the Remote and Chat screens do on
/// opening), then shows what it said; with no answer, what is shown stays.
/// Replaced in tests.
final founderRefreshProvider = Provider<Future<void> Function(String connectionId)>((ref) => (id) async {
      try {
        if (await ref.read(remoteHomeStoreProvider).read(id) == null) return;
        if (await ref.read(remoteSetupProvider).founderStatus(id) == null) return;
      } catch (_) {
        return;
      }
      ref.invalidate(founderStatusProvider(id));
    });

/// Whether People can be turned on for [connectionId]'s Home: the relay's
/// word, nothing else (docs/design/people-prepared-hubs.md).
final peopleOfferedProvider = Provider.autoDispose.family<bool, String>(
    (ref, connectionId) => ref.watch(founderStatusProvider(connectionId)).valueOrNull?.people == true);

/// Whether remote control is offered for [connectionId]: where Pro is sold,
/// and for a founder's or a plus Home even where Play billing isn't
/// available (a paired phone needs no purchase of its own there).
final remoteSoldForProvider = Provider.autoDispose.family<bool, String>((ref, connectionId) =>
    ref.watch(remoteSoldProvider) || (ref.watch(founderStatusProvider(connectionId)).valueOrNull?.timed ?? false));

/// "Get Pro" was tapped on a founder line for this Home: when that purchase
/// succeeds, the Home moves to it (`/upgrade`). Kept until the relay
/// answers, so a lost connection is retried later; nothing else upgrades
/// without the person's yes.
String founderUpgradeKey(String connectionId) => 'founder_upgrade::$connectionId';

/// Moves a founder's Home to this phone's Pro purchase, only when asked:
/// retried on network errors only, and stopped by any answer from the relay.
class FounderUpgrader {
  FounderUpgrader(this._setup, this._prefs, {Duration Function(int attempt)? delay})
      : _delay = delay ?? ((n) => Duration(seconds: 2 << n));

  final RemoteSetup _setup;
  final SharedPreferences _prefs;
  final Duration Function(int attempt) _delay;

  static const attempts = 3;

  bool wanted(String connectionId) => _prefs.getBool(founderUpgradeKey(connectionId)) ?? false;

  Future<void> remember(String connectionId) => _prefs.setBool(founderUpgradeKey(connectionId), true);

  Future<void> forget(String connectionId) => _prefs.remove(founderUpgradeKey(connectionId));

  Future<FounderUpgradeResult> run(String connectionId) async {
    var r = FounderUpgradeResult.unreachable;
    for (var i = 0; i < attempts; i++) {
      if (i > 0) await Future<void>.delayed(_delay(i - 1));
      r = await _setup.upgrade(connectionId);
      if (r != FounderUpgradeResult.unreachable) break;
    }
    // Asked for, and the relay answered: done or refused, never again by
    // itself. Unreachable: the next visit tries again.
    if (r != FounderUpgradeResult.unreachable) await forget(connectionId);
    return r;
  }
}

final founderUpgraderProvider = Provider<FounderUpgrader>(
    (ref) => FounderUpgrader(ref.watch(remoteSetupProvider), ref.watch(sharedPreferencesProvider)));

/// The founder status, kept with the Home's remote login.
extension FounderStore on RemoteHomeStore {
  Future<FounderStatus?> readFounder(String connectionId) async =>
      FounderStatus.fromJson(await readFounderJson(connectionId));

  Future<void> writeFounder(String connectionId, FounderStatus status) =>
      writeFounderJson(connectionId, status.toJson());
}
