import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleListener, BuildContext;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/analytics/analytics.dart';
import 'pro_trial.dart'
    show proTrialOfferedProvider, proTrialProp, proTrialProvider, proTrialWire;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;

/// ZigDash Pro (docs/design/history-2.7.md): a one-time purchase on Google
/// Play that unlocks depth features, starting with the 7- and 30-day
/// history views.
enum ProStatus {
  /// Everything is open: a build outside Play, or Pro was bought.
  unlocked,

  /// Pro can be bought and isn't yet (or a payment is still pending): Pro
  /// views show the locked sample.
  locked,

  /// Pro isn't offered here: not live yet, no Play on the device, or the
  /// product can't be found. Pro views are hidden entirely, so nobody is
  /// shown something they can't get.
  unavailable,
}

/// Which build this is: `foss` (GitHub, IzzyOnDroid, F-Droid: no billing,
/// everything unlocked), `play`, or `appstore` (docs/design/ios.md). Set by
/// tool/build_release.sh together with the flavor of the same name.
const proFlavor = String.fromEnvironment(
  'ZIGDASH_FLAVOR',
  defaultValue: 'foss',
);

/// Whether this build sells Pro through its store: Play or the App Store.
/// "Play" in the names below means that store (docs/design/ios-3.12.md):
/// ProBilling.swift answers the same contract as ProBilling.kt.
const proSold = proFlavor == 'play' || proFlavor == 'appstore';

/// Which store [proPurchaseToken] comes from, for the relay.
const proStore = proFlavor == 'appstore' ? 'apple' : 'play';

/// Whether the Play build offers Pro yet (the payments profile and the
/// product exist). Until then Pro views are hidden in the Play build.
const proLive = bool.fromEnvironment('ZIGDASH_PRO_LIVE');

const _billing = MethodChannel('zigdash/billing');

/// Whether this build sells ZigDash Plus, the subscription
/// (docs/design/pro-subscription.md): the Play build. The App Store build
/// keeps the one-time Pro until its own stage, and everything new is behind
/// this. A provider, so tests can run the Play rules.
final proPlusBuildProvider = Provider<bool>((_) => proFlavor == 'play');

/// [proPlusBuildProvider] where only a [BuildContext] is at hand: the
/// texts that name what is sold ("Plus" here, "Pro" elsewhere).
bool plusSoldIn(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(proPlusBuildProvider);

/// Whether the texts name Plus and not Pro: where Plus is sold, for
/// everyone but an owner of today's Pro, who keeps reading "Pro" where it
/// says what they own. Watched, since Play names the kind a moment after
/// the start.
final plusWordsProvider = Provider<bool>(
  (ref) =>
      ref.watch(proPlusBuildProvider) &&
      ref.watch(proKindProvider) != ProKind.owner,
);

/// How everything is held in the Play build: today's one-time Pro
/// ([owner], for good), the Plus subscription ([plus]), or not at all.
enum ProKind { owner, plus, none }

/// "owner" or "plus": the kind Play's `plan` last answered (Play build).
const proKindKey = 'pro_kind';

/// "1" once the one-time migration ran: a phone that had [proOwnedKey] from
/// before Plus existed is an owner, and nobody who bought Pro is re-asked.
const proKindMigratedKey = 'pro_kind_migrated';

/// When (ms) Play last said this phone holds Plus. The cached subscription
/// opens the features for [plusCachedFor] without a store answer, no more.
const plusSeenAtKey = 'plus_seen_at';
const plusCachedFor = Duration(days: 7);

/// "1" after Play said a subscriber no longer holds Plus, until it does
/// again: `lapsed` and `fixed` are each counted once.
const plusLapsedKey = 'plus_lapsed';

/// Plus's base plans, as the billing channel names them.
const plusMonth = 'month';
const plusYear = 'year';

/// The one-time migration, at the first start of the version with Plus and
/// before any billing call: [proOwnedKey] "1" with no kind is an owner.
/// The writes land in the preferences' own cache at once.
void migrateProKind(SharedPreferences prefs) {
  if (prefs.getString(proKindMigratedKey) == '1') return;
  if (prefs.getString(proOwnedKey) == '1' &&
      prefs.getString(proKindKey) == null) {
    unawaited(
      prefs.setString(proKindKey, ProKind.owner.name).then((_) {}, onError: (_) {}),
    );
  }
  unawaited(
    prefs.setString(proKindMigratedKey, '1').then((_) {}, onError: (_) {}),
  );
}

/// The kind this phone last stored.
ProKind storedProKind(SharedPreferences prefs) =>
    switch (prefs.getString(proKindKey)) {
      'owner' => ProKind.owner,
      'plus' => ProKind.plus,
      _ => ProKind.none,
    };

/// The latest clock time (ms) seen since Play last said this phone holds
/// Plus: a clock set back can't stretch [plusCachedFor] (as the trial's
/// `seenMax` does, pro_trial.dart). Set to that answer's own time whenever
/// Play says Plus again, so a clock that was wrongly ahead locks nobody.
const plusClockMaxKey = 'plus_clock_max';

/// Whether the stored subscription still stands at [now] without a store
/// answer: Play said so less than [plusCachedFor] ago, by the latest clock
/// time seen since ([plusClockMaxKey]), and [now] isn't before that answer.
/// Every look keeps the latest time, so each cold start and each
/// six-hourly check counts.
bool plusCacheHolds(SharedPreferences prefs, DateTime now) {
  final at = prefs.getInt(plusSeenAtKey);
  if (at == null) return false;
  final ms = now.millisecondsSinceEpoch;
  final seen = prefs.getInt(plusClockMaxKey);
  var latest = ms;
  if (seen != null && seen > ms) {
    latest = seen;
  } else if (seen == null || ms > seen) {
    unawaited(prefs.setInt(plusClockMaxKey, ms).then((_) {}, onError: (_) {}));
  }
  // Kept by a build from before the mark: a clock before the answer itself.
  if (seen == null && ms < at) return false;
  return latest - at < plusCachedFor.inMilliseconds;
}

/// When (ms) `fixed` was last counted on this phone. One recovery is seen
/// twice, by Play's answer here and by the relay's (PlanKeeper), a moment
/// apart: it is counted once.
const plusFixedAtKey = 'plus_fixed_at';
const plusFixedOnceFor = Duration(days: 1);

/// Whether a recovery seen at [now] is still to be counted: true once per
/// [plusFixedOnceFor], and remembered.
bool plusFixedCounts(SharedPreferences prefs, DateTime now) {
  final ms = now.millisecondsSinceEpoch;
  final last = prefs.getInt(plusFixedAtKey);
  if (last != null && ms >= last && ms - last < plusFixedOnceFor.inMilliseconds) {
    return false;
  }
  unawaited(prefs.setInt(plusFixedAtKey, ms).then((_) {}, onError: (_) {}));
  return true;
}

/// Counts up whenever Play itself reports a status (`statusChanged`: a
/// payment fixed in Play's own message, a purchase confirmed later), even
/// when it changes nothing this phone shows: PlanKeeper then asks the relay
/// at once.
final proPlayWordProvider = StateProvider<int>((ref) => 0);

/// The clock the cached subscription is read against; replaced in tests.
final proNowProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// How this phone holds everything (Play build; [ProKind.none] elsewhere):
/// read by the Plus screen, the Settings row, the payment card and the
/// usage events. Before Play answers, what was stored stands.
final proKindProvider = StateProvider<ProKind>((ref) {
  if (!ref.watch(proPlusBuildProvider)) return ProKind.none;
  try {
    final prefs = ref.read(sharedPreferencesProvider);
    migrateProKind(prefs);
    return storedProKind(prefs);
  } catch (_) {
    return ProKind.none;
  }
});

/// The words of the billing contract (pro-billing-fixes.md): what Kotlin
/// may answer. `status` answers one of the first six; `buy` also
/// `cancelled`, `changed` and `busy`.
const proAnswers = {
  'unlocked',
  'unlocked_unacked',
  'pending',
  'locked',
  'unavailable',
  'error',
  'cancelled',
  'changed',
  'busy',
};

/// What `statusChanged` may carry: only what Play confirmed.
const _confirmed = {'unlocked', 'unlocked_unacked', 'pending', 'locked'};

/// One billing answer: its plain [word] and, for `error` and `unavailable`,
/// Play's [code] after the colon (`error:network_error`).
typedef ProAnswer = ({String word, String? code});

/// Splits every billing answer (status, buy, Restore, `statusChanged`)
/// before anything else reads it. An unknown value, or none, is `error`.
ProAnswer splitAnswer(Object? raw) {
  if (raw is! String) return (word: 'error', code: null);
  final i = raw.indexOf(':');
  final word = i < 0 ? raw : raw.substring(0, i);
  if (!proAnswers.contains(word)) return (word: 'error', code: null);
  return (word: word, code: i < 0 ? null : raw.substring(i + 1));
}

/// "1"/"0": Play's last answer to "is Pro offered on this phone" (bought or
/// buyable). Play answers a moment after start; until it does, views that
/// only exist where Pro is sold use this instead of popping in (3.4.4).
const proOfferedKey = 'pro_offered';

/// "1" once Play said Pro is owned on this phone, removed when Play says it
/// isn't: a moment without Play (offline, the billing service restarting,
/// a fresh install before Play has synced) then can't hide what was bought.
const proOwnedKey = 'pro_owned';

/// App Store build: until when (ms) a purchase waits for approval (Ask to
/// Buy). StoreKit doesn't list a waiting purchase, so `status` answers
/// `locked` meanwhile; until this passes that reads as `pending`, and Get
/// Pro stays away. Removed when Apple says unlocked or locked unasked.
const proApplePendingKey = 'pro_apple_pending_until';

/// How long an unanswered Ask to Buy request is believed to wait.
const proApplePendingFor = Duration(hours: 24);

/// "1" once this install sent `unlocked` (3.8.6): the event goes once per
/// install, on the first change to owned after an Unlock tap, whichever
/// answer from Play brings it.
const proUnlockSentKey = 'pro_unlock_sent';

/// The last Unlock tap, as JSON (3.8.6): kept so a purchase Play confirms
/// after the app restarted (pending, cash, carrier billing) is still
/// counted with that tap's values. Removed once sent, or after
/// [proUnlockTapTtl].
const proUnlockTapKey = 'pro_unlock_tap';
const proUnlockTapTtl = Duration(days: 3);

typedef _UnlockTap = ({
  ProFrom? from,
  bool sale,
  String? trial,
  DateTime? trialEnd,
  DateTime at,

  /// Play build: the base plan tapped (Play's purchase doesn't say which).
  String? plan,
});

/// Waits before asking Play again after it didn't answer.
const proRetryDelays = [
  Duration(seconds: 3),
  Duration(seconds: 10),
  Duration(seconds: 30),
];

/// How long `status`, `offer` and `token` wait for Play.
const proAskLimit = Duration(seconds: 20);

/// While a purchase may still be unacknowledged (or a payment pending),
/// Play is asked again this often while the app stays open.
const proAckCheckEvery = Duration(hours: 6);

/// Back from Play's sheet with no answer: wait this long, then settle.
const proSettleAfterResume = Duration(seconds: 5);

/// A purchase that never answers: settle, and stop waiting.
const proBuyCeiling = Duration(minutes: 10);

/// Where the Pro screen was opened from, for the purchase events: set by
/// `openPro`, read when Unlock is tapped.
final proFromProvider = StateProvider<ProFrom?>((ref) => null);

/// True after a tap on the price found the sale gone: the Pro screen says
/// so, and shows the price Play charges now.
final proSaleEndedProvider = StateProvider<bool>((ref) => false);

/// A payment waits in Play (pending-billing). Pro stays locked; the Pro
/// screen shows only the pending line and the sale card hides.
final proPendingProvider = StateProvider<bool>((ref) => false);

/// True while Play's last `status` answer was `unavailable` (it can't sell
/// Pro on this phone). Before Play answers, its last answer stands
/// ([proOfferedKey] "0"), so the Settings row and the remote door don't
/// flash at every start where Play refuses. Never seeded for an owner (or,
/// in the Play build, a stored subscriber): an older ZigDash wrote "0" on
/// any refusal, an updating Play Store too.
final proPlayRefusedProvider = StateProvider<bool>((ref) {
  try {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(proOwnedKey) == '1') return false;
    if (ref.read(proPlusBuildProvider)) {
      migrateProKind(prefs);
      if (storedProKind(prefs) != ProKind.none) return false;
    }
    return prefs.getString(proOfferedKey) == '0';
  } catch (_) {
    return false;
  }
});

/// A purchase is open: Unlock gives no callback, Get Pro shows a spinner.
final proBuyingProvider = StateProvider<bool>((ref) => false);

/// Play answered `status` at least once this run; until then the Pro
/// screen shows a spinner, not "can't sell".
final proAnsweredProvider = StateProvider<bool>((ref) => false);

/// Play's answer: asked at start, again whenever the app comes back while
/// Pro isn't unlocked and acknowledged, after a purchase, and from Restore
/// purchase. When Play doesn't answer, the last known answer stands and
/// Play is asked again after [proRetryDelays]. Every answer goes through
/// [applyStatus] or [applyPurchase] (pro-billing-fixes.md, the contract).
class ProBilling extends Notifier<ProStatus> {
  Timer? _retry;
  int _tries = 0;

  /// The channel's handler belongs to the latest notifier only.
  static ProBilling? _channelOwner;

  /// Play said plain `unlocked` this run: the purchase is acknowledged and
  /// resumes stop asking. Until then (a cold start from [proOwnedKey]
  /// included) every resume asks, and so does [proAckCheckEvery].
  bool _ackedThisRun = false;
  Timer? _ackChecks;

  bool _buying = false;
  Timer? _settleSoon;
  Timer? _ceiling;

  /// The last Unlock tap (3.8.6): what `unlocked` is sent with when Play
  /// confirms the purchase, at once, minutes later (a resume or a retry
  /// asking again) or after a restart ([proUnlockTapKey]).
  _UnlockTap? _tap;
  bool _unlockSent = false;

  SharedPreferences? get _prefs {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  void _saveTap(_UnlockTap tap) {
    _tap = tap;
    unawaited(
      _prefs
          ?.setString(
            proUnlockTapKey,
            jsonEncode({
              'from': tap.from?.name,
              'sale': tap.sale,
              'trial': tap.trial,
              'trialEnd': tap.trialEnd?.millisecondsSinceEpoch,
              'at': tap.at.millisecondsSinceEpoch,
              'plan': ?tap.plan,
            }),
          )
          .then((_) {}, onError: (_) {}),
    );
  }

  void _forgetTap() {
    _tap = null;
    unawaited(_prefs?.remove(proUnlockTapKey).then((_) {}, onError: (_) {}));
  }

  /// This session's tap, else the stored one; an expired or unreadable
  /// one is forgotten.
  _UnlockTap? _currentTap() {
    final now = DateTime.now();
    var tap = _tap;
    if (tap == null) {
      final raw = _prefs?.getString(proUnlockTapKey);
      if (raw == null) return null;
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        final from = m['from'] as String?;
        final end = m['trialEnd'] as int?;
        tap = (
          from: from == null
              ? null
              : ProFrom.values.where((f) => f.name == from).firstOrNull,
          sale: m['sale'] == true,
          trial: m['trial'] as String?,
          trialEnd: end == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(end),
          at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
          plan: m['plan'] as String?,
        );
      } catch (_) {
        tap = null;
      }
    }
    if (tap == null || now.difference(tap.at) > proUnlockTapTtl) {
      _forgetTap();
      return null;
    }
    return tap;
  }

  @override
  ProStatus build() {
    AppLifecycleListener? life;
    try {
      life = AppLifecycleListener(onResume: _onResume);
    } catch (_) {
      // No Flutter binding (plain unit tests): no resume to listen to.
    }
    try {
      _billing.setMethodCallHandler(_fromPlay);
      _channelOwner = this;
    } catch (_) {
      // No binding: nothing arrives from Play.
    }
    _ackChecks = Timer.periodic(proAckCheckEvery, (_) => _check());
    ref.onDispose(() {
      _retry?.cancel();
      _ackChecks?.cancel();
      _settleSoon?.cancel();
      _ceiling?.cancel();
      life?.dispose();
      if (identical(_channelOwner, this)) {
        _channelOwner = null;
        try {
          _billing.setMethodCallHandler(null);
        } catch (_) {}
      }
    });
    // The Play build's one-time migration, before any billing call.
    if (_plus) {
      final p = _prefs;
      if (p != null) migrateProKind(p);
    }
    unawaited(Future.microtask(_askStatus));
    // An Unlock tap from an earlier run that expired is forgotten (3.8.6).
    unawaited(Future.microtask(_currentTap));
    if (_plus) return _cachedPlusStatus();
    bool owned;
    try {
      owned = ref.read(sharedPreferencesProvider).getString(proOwnedKey) == '1';
    } catch (_) {
      owned = false;
    }
    return owned ? ProStatus.unlocked : ProStatus.unavailable;
  }

  /// Whether this build sells Plus ([proPlusBuildProvider]).
  bool get _plus {
    try {
      return ref.read(proPlusBuildProvider);
    } catch (_) {
      return false;
    }
  }

  DateTime get _now {
    try {
      return ref.read(proNowProvider)();
    } catch (_) {
      return DateTime.now();
    }
  }

  ProKind get _storedKind {
    final p = _prefs;
    return p == null ? ProKind.none : storedProKind(p);
  }

  /// Play build, before Play answers: an owner's flag is for good; a
  /// subscriber's stands for [plusCachedFor], then reads locked until Play
  /// answers; nothing stored hides Pro views as before.
  ProStatus _cachedPlusStatus() {
    final p = _prefs;
    if (p == null) return ProStatus.unavailable;
    return switch (storedProKind(p)) {
      ProKind.owner => ProStatus.unlocked,
      ProKind.plus =>
        plusCacheHolds(p, _now) ? ProStatus.unlocked : ProStatus.locked,
      ProKind.none => ProStatus.unavailable,
    };
  }

  /// A stored subscriber whose [plusCachedFor] ran out without a store
  /// answer reads locked until Play answers. Called wherever Play didn't
  /// answer, so a wall tablet that stays open and offline runs out too.
  /// Nothing stored is touched: Play's next answer decides.
  void _enforcePlusLimit() {
    if (!_plus || state != ProStatus.unlocked) return;
    final p = _prefs;
    if (p == null) return;
    if (storedProKind(p) == ProKind.plus && !plusCacheHolds(p, _now)) {
      state = ProStatus.locked;
    }
  }

  bool get _pending {
    try {
      return ref.read(proPendingProvider);
    } catch (_) {
      return false;
    }
  }

  /// The kind Play's `plan` gave this run, once it did.
  ProKind? _kindThisRun;

  /// Whether Play is still asked on resume and every [proAckCheckEvery].
  /// In the Play build only an owner Play confirmed this run is left
  /// alone: a subscriber is asked on every resume and every six hours, so
  /// a lapse locks the features, and so is anyone whose `plan` is unknown.
  bool get _checking =>
      !_ackedThisRun ||
      state != ProStatus.unlocked ||
      _pending ||
      (_plus && _kindThisRun != ProKind.owner);

  /// Whether the 6-hourly check runs (for tests).
  @visibleForTesting
  bool get ackChecksOn => _ackChecks != null;

  void _onResume() {
    if (_buying) {
      // Back from Play's sheet without an answer yet: give Play's own
      // answer a moment, then settle.
      _settleSoon?.cancel();
      _settleSoon = Timer(proSettleAfterResume, () {
        if (_buying) unawaited(_settle());
      });
      return;
    }
    // Play's own "fix your payment" message, for everyone who is not an
    // owner; Play shows nothing when there is nothing to fix.
    if (_plus && _kindNow != ProKind.owner) unawaited(_showMessages());
    if (_checking) unawaited(refresh());
  }

  ProKind get _kindNow {
    try {
      return ref.read(proKindProvider);
    } catch (_) {
      return _storedKind;
    }
  }

  Future<void> _showMessages() async {
    try {
      await _billing.invokeMethod<Object?>('messages');
    } catch (_) {}
  }

  void _check() {
    if (!_buying && _checking) unawaited(refresh());
  }

  /// Starts or stops the 6-hourly check after an answer.
  void _syncChecks() {
    if (_checking) {
      _ackChecks ??= Timer.periodic(proAckCheckEvery, (_) => _check());
    } else {
      _ackChecks?.cancel();
      _ackChecks = null;
    }
  }

  /// Asks Play again now (Restore purchase, the app coming back) and returns
  /// its plain answer ("error" when it didn't answer; the status then stays).
  Future<String?> refresh() async {
    _retry?.cancel();
    _tries = 0;
    return _askStatus();
  }

  /// Restore purchase: [refresh], counted with what it found. The App
  /// Store build syncs with Apple first (App Review requires it), which may
  /// ask for the Apple ID's password: no time limit there.
  Future<String?> restore() async {
    final word = proFlavor == 'appstore' ? await _syncStore() : await refresh();
    _track(
      ProEvent(
        ProStep.restore,
        plan: _plus && _kindNow == ProKind.owner ? 'owner' : null,
        result: switch (word) {
          'unlocked' || 'unlocked_unacked' => 'unlocked',
          'locked' => 'none',
          'pending' => 'pending',
          'unavailable' => 'unavailable',
          _ => 'failed',
        },
      ),
    );
    return word;
  }

  /// The App Store's `restore`: the status after syncing with Apple.
  Future<String> _syncStore() async {
    _retry?.cancel();
    _tries = 0;
    String? raw;
    try {
      raw = await _billing.invokeMethod<String>('restore');
    } on MissingPluginException {
      raw = 'unavailable';
    } on PlatformException {
      raw = 'error';
    }
    return applyStatus(raw);
  }

  Future<String> _askStatus() async {
    String? raw;
    try {
      raw = await _billing.invokeMethod<String>('status').timeout(proAskLimit);
    } on MissingPluginException {
      raw = 'unavailable';
    } on PlatformException {
      raw = 'error';
    } on TimeoutException {
      raw = 'error';
    }
    return applyStatus(raw);
  }

  void _set<T>(StateProvider<T> p, T value) {
    try {
      ref.read(p.notifier).state = value;
    } catch (_) {}
  }

  /// Play's answer to `status`, as the contract's table says; returns the
  /// word it counted as (an owner's `unavailable` counts as `error`).
  Future<String> applyStatus(Object? raw) async {
    var word = splitAnswer(raw).word;
    _set(proAnsweredProvider, true);
    // Only `status`'s six words; anything else is no answer.
    if (!{..._confirmed, 'unavailable'}.contains(word)) word = 'error';
    // An updating Play Store must not take Pro away, nor Plus from a
    // stored subscriber (the 7 days below still run).
    if (word == 'unavailable' &&
        (_prefs?.getString(proOwnedKey) == '1' ||
            (_plus && _storedKind != ProKind.none))) {
      word = 'error';
    }
    if (word == 'error') {
      if (_tries < proRetryDelays.length) {
        _retry?.cancel();
        _retry = Timer(proRetryDelays[_tries++], () => unawaited(_askStatus()));
      }
      _enforcePlusLimit();
      return word;
    }
    _tries = 0;
    _retry?.cancel();
    if (word == 'locked' && _appleWaits) word = 'pending';
    if (word == 'unavailable') {
      state = ProStatus.unavailable;
      _set(proPendingProvider, false);
      _set(proPlayRefusedProvider, true);
      await _write((p) => p.setString(proOfferedKey, '0'));
    } else {
      await _applyConfirmed(word);
    }
    _syncChecks();
    return word;
  }

  /// A purchase's answer, as the contract's table says. Only what Play
  /// confirmed changes anything; the rest is for the screen's message.
  Future<String> applyPurchase(Object? raw) async {
    final word = splitAnswer(raw).word;
    if (_confirmed.contains(word)) {
      if (word == 'pending' && proFlavor == 'appstore') {
        final until = DateTime.now().add(proApplePendingFor);
        await _write(
          (p) => p.setInt(proApplePendingKey, until.millisecondsSinceEpoch),
        );
      }
      await _applyConfirmed(word);
      _syncChecks();
    }
    return word;
  }

  /// App Store build: a purchase still waits for approval
  /// ([proApplePendingKey]).
  bool get _appleWaits {
    if (proFlavor != 'appstore') return false;
    final until = _prefs?.getInt(proApplePendingKey);
    return until != null && DateTime.now().millisecondsSinceEpoch < until;
  }

  /// `unlocked`, `unlocked_unacked`, `pending` or `locked`, from any source.
  Future<void> _applyConfirmed(String word) async {
    _set(proPlayRefusedProvider, false);
    _set(proPendingProvider, word == 'pending');
    if (_plus) return _applyConfirmedPlus(word);
    if (word == 'unlocked' || word == 'unlocked_unacked') {
      if (word == 'unlocked') _ackedThisRun = true;
      _unlock();
      await _write((p) async {
        await p.setString(proOfferedKey, '1');
        await p.setString(proOwnedKey, '1');
        await p.remove(proApplePendingKey);
      });
    } else {
      state = ProStatus.locked;
      // Play says it isn't owned (a refund, another account): forget it.
      await _write((p) async {
        await p.setString(proOfferedKey, '1');
        await p.remove(proOwnedKey);
      });
    }
  }

  /// Play's `plan`: `owner`, `plus` or `none`; null when it failed, didn't
  /// answer in time, or said something else.
  Future<String?> _askPlan() async {
    final raw = await proAskPlay<String>('plan');
    return const {'owner', 'plus', 'none'}.contains(raw) ? raw : null;
  }

  /// The Play build's [_applyConfirmed] (pro-subscription.md, the App):
  ///
  /// | Play says | `plan` | stored |
  /// |---|---|---|
  /// | unlocked | owner | kind owner, [proOwnedKey] "1", for good |
  /// | unlocked | plus | kind plus, [plusSeenAtKey] now; [proOwnedKey] removed |
  /// | unlocked | none, failed or unanswered | nothing: open for this run, asked again |
  /// | locked, pending | (not asked) | kind, [proOwnedKey] and [plusSeenAtKey] removed |
  ///
  /// The features open at once; what is stored waits for `plan`, so
  /// [proOwnedKey] is only ever written for an owner.
  Future<void> _applyConfirmedPlus(String word) async {
    if (word != 'unlocked' && word != 'unlocked_unacked') {
      final was = _storedKind;
      state = ProStatus.locked;
      _kindThisRun = ProKind.none;
      _set(proKindProvider, ProKind.none);
      // A subscriber Play no longer lists: counted once, until Plus is back.
      final lapsed = was == ProKind.plus && word == 'locked';
      if (lapsed) _track(const ProEvent(ProStep.lapsed));
      await _write((p) async {
        await p.setString(proOfferedKey, '1');
        await p.remove(proOwnedKey);
        await p.remove(proKindKey);
        await p.remove(plusSeenAtKey);
        await p.remove(plusClockMaxKey);
        if (lapsed) await p.setString(plusLapsedKey, '1');
      });
      return;
    }
    if (word == 'unlocked') _ackedThisRun = true;
    _unlock();
    await _write((p) => p.setString(proOfferedKey, '1'));
    final plan = await _askPlan();
    // Play changed its mind meanwhile (a later answer was applied): that
    // answer stands.
    if (state != ProStatus.unlocked) return;
    switch (plan) {
      case 'owner':
        _kindThisRun = ProKind.owner;
        _set(proKindProvider, ProKind.owner);
        await _write((p) async {
          await p.setString(proOwnedKey, '1');
          await p.setString(proKindKey, ProKind.owner.name);
          await p.remove(plusSeenAtKey);
          await p.remove(plusClockMaxKey);
          await p.remove(plusLapsedKey);
        });
      case 'plus':
        _kindThisRun = ProKind.plus;
        _set(proKindProvider, ProKind.plus);
        final p = _prefs;
        final back = p?.getString(plusLapsedKey) == '1';
        if (back && p != null && plusFixedCounts(p, _now)) {
          _track(const ProEvent(ProStep.fixed));
        }
        final now = _now.millisecondsSinceEpoch;
        await _write((p) async {
          await p.setString(proKindKey, ProKind.plus.name);
          await p.setInt(plusSeenAtKey, now);
          await p.setInt(plusClockMaxKey, now);
          await p.remove(proOwnedKey);
          await p.remove(plusLapsedKey);
        });
      default:
        // `plan` failed, or disagreed with `status`: the features are open
        // for this run and nothing is stored. Asked again soon.
        if (_tries < proRetryDelays.length) {
          _retry?.cancel();
          _retry = Timer(
            proRetryDelays[_tries++],
            () => unawaited(_askStatus()),
          );
        }
    }
  }

  /// Every unlock goes here: `unlocked` is counted once per install.
  void _unlock() {
    final was = state;
    state = ProStatus.unlocked;
    if (was != ProStatus.unlocked) _trackUnlocked();
  }

  Future<void> _write(Future<void> Function(SharedPreferences) write) async {
    final p = _prefs;
    if (p == null) return;
    try {
      await write(p);
    } catch (_) {
      // Preferences are a convenience here; Play's answer stands without.
    }
  }

  /// What Kotlin sends unasked: a purchase confirmed later, an
  /// acknowledgement that succeeded on a retry, or one Play kept refusing.
  Future<Object?> _fromPlay(MethodCall call) async {
    switch (call.method) {
      case 'statusChanged':
        final word = splitAnswer(call.arguments).word;
        if (_confirmed.contains(word)) {
          // Apple's own word ends the wait for approval.
          await _write((p) => p.remove(proApplePendingKey));
          await _applyConfirmed(word);
          _syncChecks();
          // Play spoke unasked: the relay is asked about this phone's Homes
          // now, whether or not anything changed here.
          try {
            ref.read(proPlayWordProvider.notifier).state++;
          } catch (_) {}
        }
      case 'ackFailed':
        _track(
          ProEvent(
            ProStep.ackFailed,
            code: proCodeName(call.arguments as String?),
          ),
        );
    }
    return null;
  }

  void _track(ProEvent e) {
    try {
      ref.read(analyticsProvider).track(e);
    } catch (_) {}
  }

  void _setBuying(bool on) {
    _buying = on;
    _set(proBuyingProvider, on);
    if (!on) {
      _settleSoon?.cancel();
      _ceiling?.cancel();
    }
  }

  /// Asks Kotlin to answer a purchase that still waits. Called directly:
  /// a phone without it (iPhone, for now) gives no answer, never
  /// `unavailable`.
  Future<void> _settle() async {
    try {
      await _billing.invokeMethod<Object?>('settle');
    } catch (_) {}
  }

  /// Opens Play's sheet for the price that is on the button and returns
  /// the purchase's plain answer (null when it never came). When that price
  /// is gone (a sale ended between showing and tapping) nothing opens: the
  /// price is asked again and the screen says the sale has ended, so nobody
  /// is charged more than they were shown.
  ///
  /// Play build: [plan] is the Plus base plan tapped ([plusMonth] or
  /// [plusYear]); Play's sheet opens with that plan's offer, and there is no
  /// one-time price or sale to check.
  Future<String?> buy({String? plan}) async {
    if (_buying) return 'busy';
    final plus = _plus;
    if (plus && plan != plusMonth && plan != plusYear) return 'unavailable';
    _setBuying(true);
    final from = ref.read(proFromProvider);
    final shown = plus ? null : ref.read(proOfferProvider).valueOrNull;
    final sale = shown?.onSale(DateTime.now()) ?? false;
    final trial = ref.read(proTrialProvider);
    final String? trialWire;
    if (plus) {
      // A local trial (started before Plus) is still told apart; else the
      // store's own free trial, when this account may take it.
      final local = proTrialWire(trial, DateTime.now());
      final days = ref.read(plusOfferProvider).valueOrNull?.of(plan!)?.trialDays;
      trialWire = local != 'none'
          ? local
          : days != null
          ? 'store'
          : 'none';
    } else {
      trialWire = proTrialProp(
        ref.read(proTrialOfferedProvider),
        trial,
        DateTime.now(),
      );
    }
    _track(
      ProEvent(
        ProStep.unlockTapped,
        from: from,
        sale: plus ? null : sale,
        trial: trialWire,
        plan: plan,
      ),
    );
    _saveTap((
      from: from,
      sale: sale,
      trial: trialWire,
      trialEnd: trial.end,
      at: DateTime.now(),
      plan: plan,
    ));
    void result(String word, String? code) => _track(
      ProEvent(
        ProStep.buyResult,
        from: from,
        sale: plus ? null : sale,
        trial: trialWire,
        plan: plan,
        result: word,
        code: word == 'error' || word == 'unavailable'
            ? proCodeName(code)
            : null,
      ),
    );
    final done = Completer<String?>();
    _ceiling = Timer(proBuyCeiling, () {
      if (done.isCompleted) return;
      unawaited(_settle());
      result('error', 'timeout');
      _setBuying(false);
      done.complete(null);
    });
    // No time limit: Play's sheet may stay open for a bank app's approval.
    unawaited(
      _billing
          .invokeMethod<String>(
            'buy',
            plus
                ? {'plan': plan}
                : {
                    'offerId': shown?.offerId,
                    'priceMicros': shown?.priceMicros,
                  },
          )
          .then<Object?>(
            (raw) => raw,
            onError: (Object e) =>
                e is MissingPluginException ? 'unavailable' : 'error',
          )
          .then((raw) async {
            final answer = splitAnswer(raw);
            final late = done.isCompleted;
            if (!late) result(answer.word, answer.code);
            final word = await applyPurchase(raw);
            if (word == 'changed') {
              // The other way round (a sale began in between) only shows
              // the new, lower price: nothing to explain.
              if (sale) _set(proSaleEndedProvider, true);
              try {
                ref.invalidate(proOfferProvider);
              } catch (_) {}
            }
            if (late) return;
            _setBuying(false);
            done.complete(word);
          }),
    );
    return done.future;
  }

  /// `unlocked`, once per install, when Pro turns owned after an Unlock tap
  /// (3.8.6). Until 3.8.5 it was sent only when Play had confirmed by the
  /// time buy() returned, and Play often confirms later. A purchase
  /// restored without a tap (start, reinstall) is never counted; a tap
  /// older than [proUnlockTapTtl] doesn't count either.
  void _trackUnlocked() {
    if (_unlockSent) return;
    final tap = _currentTap();
    if (tap == null) return;
    final prefs = _prefs;
    if (prefs?.getString(proUnlockSentKey) == '1') {
      _forgetTap();
      return;
    }
    _unlockSent = true;
    _forgetTap();
    unawaited(
      prefs?.setString(proUnlockSentKey, '1').then((_) {}, onError: (_) {}),
    );
    final analytics = ref.read(analyticsProvider);
    analytics.track(
      ProEvent(
        ProStep.unlocked,
        from: tap.from,
        sale: tap.plan == null ? tap.sale : null,
        trial: tap.trial,
        plan: tap.plan,
      ),
    );
    // 3.6: bought while the trial ran or within a week after it.
    final end = tap.trialEnd;
    if (end != null &&
        DateTime.now().isBefore(end.add(const Duration(days: 7)))) {
      analytics.track(const ProTrialEvent(ProTrialStep.kept));
    }
  }
}

final proBillingProvider = NotifierProvider<ProBilling, ProStatus>(
  ProBilling.new,
);

/// This build's Pro status.
final proStatusProvider = Provider<ProStatus>((ref) {
  if (!proSold) return ProStatus.unlocked;
  if (!proLive) return ProStatus.unavailable;
  return ref.watch(proBillingProvider);
});

/// Whether this build sells Pro at all: a store build with Pro live.
final proSoldBuildProvider = Provider<bool>((ref) => proSold && proLive);

/// Whether Pro is shown where it is sold (the Settings row, the remote
/// door, the founder's Get Pro): the Play build, Pro live, and Play hasn't
/// refused. A slow or failed start still shows it.
final proShownProvider = Provider<bool>((ref) {
  if (!ref.watch(proSoldBuildProvider)) return false;
  // Keeps Play being asked, so the refused flag follows its answers.
  ref.watch(proBillingProvider);
  return !ref.watch(proPlayRefusedProvider);
});

/// Starts buying Pro and returns the purchase's answer; null when this
/// build can't (outside Play, before Pro is live, once it's bought, or
/// while a purchase is open), which disables Unlock.
final proPurchaseProvider = Provider<Future<String?> Function()?>((ref) {
  if (!proSold || !proLive) return null;
  // The Play build sells no one-time Pro: Plus only ([plusPurchaseProvider]).
  if (ref.watch(proPlusBuildProvider)) return null;
  if (ref.watch(proStatusProvider) != ProStatus.locked) return null;
  if (ref.watch(proBuyingProvider)) return null;
  return () => ref.read(proBillingProvider.notifier).buy();
});

/// Play build: starts buying Plus's [plusMonth] or [plusYear] plan and
/// returns the purchase's answer. Null while nothing may be bought: not the
/// Play build, everything is held already (an owner is never asked to pay),
/// Play hasn't said "for sale", a payment waits, or a purchase is open. A
/// stored subscriber whose [plusCachedFor] ran out reads locked and may buy:
/// Play itself refuses a second subscription.
final plusPurchaseProvider = Provider<Future<String?> Function(String plan)?>((
  ref,
) {
  if (!ref.watch(proPlusBuildProvider)) return null;
  if (ref.watch(proStatusProvider) != ProStatus.locked) return null;
  if (ref.watch(proKindProvider) == ProKind.owner) return null;
  if (ref.watch(proPendingProvider)) return null;
  if (ref.watch(proBuyingProvider)) return null;
  return (plan) => ref.read(proBillingProvider.notifier).buy(plan: plan);
});

/// Whether an Unlock button may lead to the screen that sells: one-time
/// Pro where that is sold, Plus in the Play build.
final proBuyableProvider = Provider<bool>(
  (ref) => ref.watch(proPlusBuildProvider)
      ? ref.watch(plusPurchaseProvider) != null
      : ref.watch(proPurchaseProvider) != null,
);

/// Asks Play for [method] with [proAskLimit]; null on no answer, an error,
/// or no Play (`offer` and `token`).
Future<T?> proAskPlay<T>(String method) async {
  try {
    return await _billing.invokeMethod<T>(method).timeout(proAskLimit);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  } on TimeoutException {
    return null;
  }
}

/// The proof of an owned Pro for the ZigDash relay (3.1): Play's purchase
/// token, or the App Store's signed transaction ([proStore] says which);
/// null outside a store build or without Pro.
Future<String?> proPurchaseToken() async {
  if (!proSold) return null;
  final t = await proAskPlay<String>('token');
  return (t == null || t.isEmpty) ? null : t;
}

/// A purchase token together with the product id it came from (`zigdash_pro`
/// or `zigdash_plus`), so the relay checks the right Google Play endpoint.
typedef ProPurchase = ({String token, String? product});

/// The winning purchase (owner first, else Plus) with its product id; null
/// outside a store build or without a purchase. On the App Store build (or a
/// test channel that only implements `token`), falls back to [proPurchaseToken]
/// with a null product (which the server reads as Pro).
/// The billing channel's `purchase` answer read: null without a token; a
/// product that is missing or empty is null (the server reads that as Pro).
ProPurchase? proPurchaseFrom(Map<Object?, Object?>? m) {
  final t = m?['token'];
  if (t is! String || t.isEmpty) return null;
  final p = m?['product'];
  return (token: t, product: p is String && p.isNotEmpty ? p : null);
}

Future<ProPurchase?> proPurchase() async {
  if (!proSold) return null;
  if (proFlavor == 'play') {
    try {
      final m = await _billing
          .invokeMethod<Map<Object?, Object?>>('purchase')
          .timeout(proAskLimit);
      return proPurchaseFrom(m);
    } on MissingPluginException {
      // Fall back to `token` for older test mocks that don't handle `purchase`.
    } on PlatformException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
  final t = await proPurchaseToken();
  return t == null ? null : (token: t, product: null);
}

/// What Play sells Pro for right now: the price, and during a sale the
/// full price, the percentage and when it ends (3.4.4). All of it is Play's
/// own answer for this user's country; nothing is computed from a fixed
/// price or a fixed date.
class ProOffer {
  const ProOffer({
    required this.price,
    this.priceMicros,
    this.fullPriceMicros,
    this.currency,
    this.percent,
    this.ends,
    this.offerId,
  });

  /// As Play formats it: "€4.79".
  final String price;
  final int? priceMicros;

  /// The price without the sale; null outside one.
  final int? fullPriceMicros;

  /// ISO 4217 code of both prices.
  final String? currency;

  /// Whole percent off; null outside a sale.
  final int? percent;

  /// When the sale ends; null when Play gives no end.
  final DateTime? ends;

  /// Play's id of the discount offer; null for the plain price.
  final String? offerId;

  /// Whether the sale line may be drawn at [now]: Play named a discount,
  /// and its end has not passed.
  bool onSale(DateTime now) =>
      fullPriceMicros != null &&
      percent != null &&
      percent! > 0 &&
      (ends == null || ends!.isAfter(now));

  /// The price without the sale, written for [locale]; null outside a sale
  /// or when the currency is unknown.
  String? fullPrice(String? locale) {
    final micros = fullPriceMicros;
    final code = currency;
    if (micros == null || code == null || code.isEmpty) return null;
    try {
      return NumberFormat.simpleCurrency(
        locale: locale,
        name: code,
      ).format(micros / 1000000);
    } catch (_) {
      return null;
    }
  }

  /// From the billing channel's answer; null when it carries no price.
  static ProOffer? fromChannel(Map<Object?, Object?>? m) {
    final price = m?['price'];
    if (m == null || price is! String || price.isEmpty) return null;
    final micros = (m['priceMicros'] as num?)?.toInt();
    final fullMicros = (m['fullPriceMicros'] as num?)?.toInt();
    final endMs = (m['endMs'] as num?)?.toInt();
    final sale = micros != null && fullMicros != null && fullMicros > micros;
    return ProOffer(
      price: price,
      priceMicros: micros,
      fullPriceMicros: sale ? fullMicros : null,
      currency: m['currency'] as String?,
      percent: sale
          ? (m['percent'] as num?)?.toInt() ??
                ((1 - micros / fullMicros) * 100).round()
          : null,
      ends: endMs == null || endMs <= 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(endMs),
      offerId: m['offerId'] as String?,
    );
  }
}

/// Play's current offer for Pro, or null where Pro can't be bought or Play
/// doesn't say. Asked again whenever a screen that shows it opens, and when
/// the app comes back to the front (the screens invalidate it), so a sale
/// line never outlives the sale.
///
/// The Play build sells no one-time Pro, so there is no such offer (and no
/// one-time discount) there: Plus's is [plusOfferProvider].
final proOfferProvider = FutureProvider.autoDispose<ProOffer?>((ref) async {
  if (!proSold || !proLive) return null;
  if (ref.watch(proPlusBuildProvider)) return null;
  return ProOffer.fromChannel(await proAskPlay<Map<Object?, Object?>>('offer'));
});

/// Pro's price as Play formats it for this user ("€7.99"), or null where
/// Pro can't be bought or Play doesn't say (2.9.6).
final proPriceProvider = FutureProvider.autoDispose<String?>(
  (ref) async => (await ref.watch(proOfferProvider.future))?.price,
);

/// One base plan of ZigDash Plus as Play sells it to this account.
class PlusPlan {
  const PlusPlan({required this.price, required this.period, this.trialDays});

  /// As Play formats it: "€2.99".
  final String price;

  /// ISO 8601, as Play gives it: `P1M` or `P1Y`.
  final String period;

  /// The days of Play's free trial, when this account may still take it.
  final int? trialDays;

  static PlusPlan? fromChannel(Object? m) {
    if (m is! Map) return null;
    final price = m['price'];
    final period = m['period'];
    if (price is! String || price.isEmpty || period is! String) return null;
    final days = (m['trialDays'] as num?)?.toInt();
    return PlusPlan(
      price: price,
      period: period,
      trialDays: days != null && days > 0 ? days : null,
    );
  }
}

/// What Play sells Plus for right now: its two base plans. A plan Play
/// doesn't list for this account is null, and its button isn't drawn.
class PlusOffer {
  const PlusOffer({this.month, this.year});

  final PlusPlan? month;
  final PlusPlan? year;

  PlusPlan? of(String plan) => switch (plan) {
    plusMonth => month,
    plusYear => year,
    _ => null,
  };

  /// From the billing channel's answer; null when it carries no plan.
  static PlusOffer? fromChannel(Map<Object?, Object?>? m) {
    if (m == null) return null;
    final month = PlusPlan.fromChannel(m[plusMonth]);
    final year = PlusPlan.fromChannel(m[plusYear]);
    if (month == null && year == null) return null;
    return PlusOffer(month: month, year: year);
  }
}

/// Play's current offer for Plus (Play build), or null where it can't be
/// bought or Play doesn't say. Asked again when the Plus screen opens or
/// the app comes back to the front.
final plusOfferProvider = FutureProvider.autoDispose<PlusOffer?>((ref) async {
  if (!ref.watch(proPlusBuildProvider)) return null;
  if (!ref.watch(proSoldBuildProvider)) return null;
  return PlusOffer.fromChannel(
    await proAskPlay<Map<Object?, Object?>>('offer'),
  );
});

/// Google Play's subscription centre for Plus: where a plan is changed,
/// cancelled or its payment fixed.
const plusManageUrl =
    'https://play.google.com/store/account/subscriptions'
    '?sku=zigdash_plus&package=com.giladtamam.zigdash';

/// The published Terms of Use linked from the Plus screen and store listings.
const plusTermsUrl =
    'https://github.com/giladtamam/zigdash/blob/main/store/TERMS.md';
