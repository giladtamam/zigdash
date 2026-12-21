import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/analytics/analytics.dart';
import '../data/repositories/connection_repo.dart';
import '../features/pro/pro.dart';
import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'founder.dart';
import 'remote_home.dart';
import 'remote_setup.dart';

/// When (ms) this phone last asked the relay about a Home's plan and
/// nothing had changed: it is asked at most once an hour.
String planCheckedKey(String connectionId) => 'plan_checked::$connectionId';

/// `<answer>:<token hash>`: the last token this phone posted for the Home
/// and what the relay said to it, so a token the relay refused is not
/// posted again at every resume.
String planTriedKey(String connectionId) => 'plan_tried::$connectionId';

/// How often a Home whose plan didn't change is looked at.
const planCheckEvery = Duration(hours: 1);

/// How often a Home is looked at while something waits to be put right:
/// the relay last said its plan ended or its payment didn't go through, or
/// said the store doesn't know this phone's purchase. Someone who fixes
/// their card in Google Play and comes back is not kept waiting an hour.
const planRetryEvery = Duration(minutes: 1);

/// How many looks in a row are that quick ([planRetryEvery]); after them a
/// Home that still waits is looked at every [planRetrySlowEvery], so a
/// phone opened often during a grace period never uses up the relay's
/// hourly limit for `POST /plan`, and the post that follows a fixed card
/// (Play says so: no wait at all) is not refused.
const planQuickRetries = 3;
const planRetrySlowEvery = Duration(minutes: 15);

/// How many looks in a row found this Home waiting to be put right.
String planRetriesKey(String connectionId) => 'plan_retries::$connectionId';

/// The hash of a token whose post got no answer (the relay down, Plus
/// switched off, its hourly limit): posted again with the same waits, not
/// at every resume.
String planLaterKey(String connectionId) => 'plan_later::$connectionId';

/// The person is on their way to Google Play to fix a payment: the next
/// resume looks at once, whatever the waits were.
Future<void> planLookSoonAll(SharedPreferences prefs) async {
  for (final key in prefs.getKeys().toList()) {
    if (key.startsWith('plan_checked::') || key.startsWith('plan_retries::') || key.startsWith('plan_later::')) {
      await prefs.remove(key);
    }
  }
}

/// The same for one Home.
Future<void> planLookSoon(SharedPreferences prefs, String connectionId) async {
  await prefs.remove(planCheckedKey(connectionId));
  await prefs.remove(planRetriesKey(connectionId));
  await prefs.remove(planLaterKey(connectionId));
}

/// What one pass did for a Home (for tests).
enum PlanKept {
  /// Not this phone's to post: no Plus bound by this phone, not a plus
  /// Home, or no valid Plus held now.
  notMine,

  /// Looked at less than [planCheckEvery] ago (or [planRetryEvery], while
  /// something waits to be put right), and the token is the same.
  waited,

  /// The relay said the Home is fine: nothing to post.
  fine,

  /// The relay was asked and didn't answer.
  unreachable,

  /// Posted; the relay's answer.
  posted,
  refused,
  tryLater,
}

/// Keeps a plus Home bound to this phone's Plus without anyone opening the
/// Remote screen (docs/design/pro-subscription.md, Server 4, findings S1,
/// S2, T1, R3): `POST /v1/homes/<id>/plan`, by itself, only
///  - for a Home whose stored kind is `plus`,
///  - that this phone itself bound with a Plus token before (it keeps that
///    token's hash; a phone that joined by QR code has none, never posts),
///  - while this phone holds a valid Plus: Play's `plan` said `plus`. An
///    owner's token is never posted from here: that would turn a plus Home
///    into one of today's Pro with nobody having said yes;
/// and then only when the token differs from the one last sent, or
/// `GET /v1/homes/<id>` says `ended` or `payment_issue` (a card fixed from
/// Google's email keeps the same token, so nothing else would tell the
/// server). One pass at a time, one post per Home per pass, and a Home
/// where nothing changed is asked about no more than hourly; one whose plan
/// ended or whose payment failed, every [planRetryEvery], and at once when
/// Play itself reports a change. A 503 is "try again later" and changes
/// nothing.
class PlanKeeper {
  PlanKeeper({
    required RemoteHomeStore store,
    required RemoteSetup setup,
    required SharedPreferences prefs,
    required ProKind Function() kind,
    required bool Function() unlocked,
    required Future<String?> Function() token,
    required Future<List<String>> Function() homes,
    DateTime Function()? now,
    void Function(String connectionId)? changed,
    bool Function()? fixed,
  }) : _store = store,
       _setup = setup,
       _prefs = prefs,
       _kind = kind,
       _unlocked = unlocked,
       _token = token,
       _homes = homes,
       _now = now ?? DateTime.now,
       _changed = changed,
       _fixed = fixed;

  final RemoteHomeStore _store;
  final RemoteSetup _setup;
  final SharedPreferences _prefs;
  final ProKind Function() _kind;
  final bool Function() _unlocked;
  final Future<String?> Function() _token;
  final Future<List<String>> Function() _homes;
  final DateTime Function() _now;
  final void Function(String connectionId)? _changed;
  /// Counts a recovery; false when it was counted already (Play's own
  /// answer saw the same one).
  final bool Function()? _fixed;

  bool _running = false;
  bool _again = false;

  /// One pass over this phone's Homes: at the app's start, at every
  /// resume, and when Play says this phone holds Plus. A pass under way is
  /// never joined by a second one.
  ///
  /// [playSpoke]: Play itself just reported a status (a payment fixed in
  /// its own message): the relay is asked now, whenever it was last asked,
  /// and a pass under way is followed by one more.
  Future<Map<String, PlanKept>> run({bool playSpoke = false}) async {
    final did = <String, PlanKept>{};
    if (_running) {
      if (playSpoke) _again = true;
      return did;
    }
    _running = true;
    try {
      did.addAll(await _pass(playSpoke));
      while (_again) {
        _again = false;
        did.addAll(await _pass(true));
      }
      return did;
    } finally {
      _running = false;
      _again = false;
    }
  }

  Future<Map<String, PlanKept>> _pass(bool playSpoke) async {
    final did = <String, PlanKept>{};
    // Only a subscriber has anything to post; an owner's token never is.
    if (_kind() != ProKind.plus || !_unlocked()) return did;
    List<String> ids;
    try {
      ids = await _homes();
    } catch (_) {
      return did;
    }
    String? token;
    for (final id in ids) {
      try {
        if (!await _mine(id)) {
          did[id] = PlanKept.notMine;
          continue;
        }
        token ??= await _token();
        if (token == null || token.isEmpty) {
          did[id] = PlanKept.notMine;
          continue;
        }
        // Asked again: Play may have changed its mind while we waited.
        if (_kind() != ProKind.plus) return did;
        did[id] = await _one(id, token, playSpoke);
      } catch (_) {
        did[id] = PlanKept.unreachable;
      }
    }
    return did;
  }

  /// How long to leave a Home alone after the last look: a minute while
  /// what this phone keeps says its plan ended or its payment failed, or
  /// the relay's last answer to this token was "no such purchase"; else an
  /// hour.
  Future<Duration> _every(String id, String? tried) async {
    final quick = (_prefs.getInt(planRetriesKey(id)) ?? 0) < planQuickRetries;
    try {
      final kept = await _store.readFounder(id);
      if (kept != null && (kept.ended || kept.paymentIssue)) {
        return quick ? planRetryEvery : planRetrySlowEvery;
      }
    } catch (_) {}
    // A refused token on a Home that is fine: a few quick looks, then the
    // usual hour.
    if (quick && tried != null && tried.startsWith('${PlanPostResult.noPurchase.name}:')) return planRetryEvery;
    return planCheckEvery;
  }

  /// A plus Home this phone itself bound with a Plus token.
  Future<bool> _mine(String id) async {
    if (await _store.read(id) == null) return false;
    if (await _store.readPlanSent(id) == null) return false;
    final kept = await _store.readFounder(id);
    return kept != null && kept.plus && !kept.deleted;
  }

  Future<PlanKept> _one(String id, String token, bool playSpoke) async {
    final hash = planTokenHash(token);
    final sent = await _store.readPlanSent(id);
    final tried = _prefs.getString(planTriedKey(id));
    final triedThis = tried != null && tried.endsWith(':$hash');
    final now = _now().millisecondsSinceEpoch;
    // A new token (month to year, a resubscribe after a lapse) that the
    // relay hasn't answered yet: posted now.
    final last = _prefs.getInt(planCheckedKey(id));
    if (hash != sent && !triedThis) {
      // Its last post got no answer: the same waits as below, so an outage
      // never uses up the relay's hourly limit for this Home.
      if (_prefs.getString(planLaterKey(id)) == hash) {
        if (playSpoke) await _prefs.remove(planRetriesKey(id));
        final quick = (_prefs.getInt(planRetriesKey(id)) ?? 0) < planQuickRetries;
        final wait = quick ? planRetryEvery : planRetrySlowEvery;
        if (!playSpoke && last != null && now >= last && now - last < wait.inMilliseconds) {
          return PlanKept.waited;
        }
      } else {
        await _prefs.remove(planRetriesKey(id));
      }
      return _post(id, token, hash, wasBad: false);
    }
    // Play itself said something changed: the quick looks start over.
    if (playSpoke) await _prefs.remove(planRetriesKey(id));

    if (!playSpoke && last != null && now >= last && now - last < (await _every(id, tried)).inMilliseconds) {
      return PlanKept.waited;
    }
    final status = await _setup.founderStatus(id);
    if (status == null) return PlanKept.unreachable;
    await _prefs.setInt(planCheckedKey(id), now);
    _changed?.call(id);
    var refusedToken = tried != null && tried.startsWith('${PlanPostResult.noPurchase.name}:');
    final bad = status.plus && !status.deleted && (status.ended || status.paymentIssue);
    if (tried != null && hash == sent && !tried.startsWith('${PlanPostResult.done.name}:')) {
      // A token the relay once refused is the one the Home runs on now
      // (bound from the Remote screen since): the old answer is forgotten.
      await _prefs.remove(planTriedKey(id));
      refusedToken = false;
    }
    if (!bad) await _prefs.remove(planLaterKey(id));
    if (bad || refusedToken) {
      await _prefs.setInt(planRetriesKey(id), (_prefs.getInt(planRetriesKey(id)) ?? 0) + 1);
    } else {
      await _prefs.remove(planRetriesKey(id));
    }
    if (!bad) return PlanKept.fine;
    // This token already has another Home: posting it again changes nothing.
    if (hash != sent && triedThis && tried.startsWith('${PlanPostResult.purchaseHasHome.name}:')) {
      return PlanKept.refused;
    }
    return _post(id, token, hash, wasBad: true);
  }

  Future<PlanKept> _post(String id, String token, String hash, {required bool wasBad}) async {
    final r = await _setup.postPlan(id, token);
    final now = _now().millisecondsSinceEpoch;
    if (r == PlanPostResult.tryLater) {
      // No answer, Plus switched off, or the relay's hourly limit: no
      // answer is recorded for the token, only when it was tried.
      await _prefs.setInt(planCheckedKey(id), now);
      if (!wasBad) {
        await _prefs.setString(planLaterKey(id), hash);
        await _prefs.setInt(planRetriesKey(id), (_prefs.getInt(planRetriesKey(id)) ?? 0) + 1);
      }
      return PlanKept.tryLater;
    }
    await _prefs.remove(planLaterKey(id));
    await _prefs.setString(planTriedKey(id), '${r.name}:$hash');
    await _prefs.setInt(planCheckedKey(id), now);
    if (r == PlanPostResult.purchaseHasHome && await _store.readPlanSent(id) == hash) {
      // The token this phone once bound the Home with runs another Home
      // now, so this Home is on someone else's plan: no longer this
      // phone's to post for (or to be told about a payment), until it is
      // bound from the Remote screen again.
      await _store.deletePlanSent(id);
    }
    if (r == PlanPostResult.homeIsOwner || r == PlanPostResult.homeIsFounder) {
      // The Home is one of today's Pro or a founder's pass: its stored kind
      // follows the relay, and this phone never posts for it again.
      await _setup.founderStatus(id);
    }
    if (!wasBad || r != PlanPostResult.done) _changed?.call(id);
    if (!wasBad) await _prefs.remove(planRetriesKey(id));
    if (r != PlanPostResult.done) return PlanKept.refused;
    if (wasBad) {
      // The answer to a post is `{kind, expires_at}` only: whether the
      // payment still fails is the status route's to say, so it is asked
      // once more, and the card stays up until the relay says it is paid.
      final after = await _setup.founderStatus(id);
      _changed?.call(id);
      if (after != null && after.plus && !after.ended && !after.paymentIssue) {
        await _prefs.remove(planRetriesKey(id));
        _fixed?.call();
      }
    }
    return PlanKept.posted;
  }
}

/// Counts a recovery the relay confirmed as `fixed`, once: false when
/// Play's own answer already counted the same one ([plusFixedCounts]).
final planFixedProvider = Provider<bool Function()>((ref) => () {
      try {
        if (!plusFixedCounts(ref.read(sharedPreferencesProvider), ref.read(proNowProvider)())) return false;
        ref.read(analyticsProvider).track(const ProEvent(ProStep.fixed));
        return true;
      } catch (_) {
        return false;
      }
    });

final planKeeperProvider = Provider<PlanKeeper>((ref) {
  return PlanKeeper(
    store: ref.watch(remoteHomeStoreProvider),
    setup: ref.watch(remoteSetupProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    kind: () => ref.read(proKindProvider),
    unlocked: () => ref.read(proStatusProvider) == ProStatus.unlocked,
    token: proPurchaseToken,
    homes: () async => [
      for (final c in await ref.read(connectionsStreamProvider.future)) c.id,
    ],
    changed: (id) => ref.invalidate(founderStatusProvider(id)),
    fixed: () => ref.read(planFixedProvider)(),
  );
});

/// Runs [PlanKeeper] for as long as the app lives (read once at the app's
/// root): at the start, at every resume, and when Play says this phone
/// holds Plus (its answer comes a moment after the start, and after a
/// resubscribe made in Google Play), and whenever Play itself reports a
/// status, changed here or not (a card fixed in Play's own message keeps
/// the kind and the token). Nothing at all outside the Play build.
final planKeeperRunnerProvider = Provider<void>((ref) {
  if (!ref.watch(proPlusBuildProvider)) return;
  void run({bool playSpoke = false}) {
    try {
      unawaited(ref.read(planKeeperProvider).run(playSpoke: playSpoke).then((_) {}, onError: (_) {}));
    } catch (_) {}
  }

  AppLifecycleListener? life;
  try {
    life = AppLifecycleListener(onResume: run);
  } catch (_) {
    // No Flutter binding (plain unit tests): no resume to listen to.
  }
  ref.onDispose(() => life?.dispose());
  // Plus is back on this phone (a card fixed in Google Play after the plan
  // was put on hold keeps the token): Play has spoken, so no wait.
  ref.listen<ProKind>(proKindProvider, (prev, kind) {
    if (kind == ProKind.plus) run(playSpoke: prev != null && prev != ProKind.plus);
  });
  ref.listen<ProStatus>(proStatusProvider, (prev, status) {
    if (prev != status && status == ProStatus.unlocked) run(playSpoke: prev == ProStatus.locked);
  });
  ref.listen<int>(proPlayWordProvider, (prev, n) {
    if (prev != n) run(playSpoke: true);
  });
  Future.microtask(run);
});
