import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/analytics/analytics.dart';
import 'pro_trial.dart'
    show proTrialOfferedProvider, proTrialProp, proTrialProvider;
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
/// flash at every start where Play refuses. Never seeded for an owner:
/// an older ZigDash wrote "0" on any refusal, an updating Play Store too.
final proPlayRefusedProvider = StateProvider<bool>((ref) {
  try {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(proOwnedKey) == '1') return false;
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
    unawaited(Future.microtask(_askStatus));
    // An Unlock tap from an earlier run that expired is forgotten (3.8.6).
    unawaited(Future.microtask(_currentTap));
    bool owned;
    try {
      owned = ref.read(sharedPreferencesProvider).getString(proOwnedKey) == '1';
    } catch (_) {
      owned = false;
    }
    return owned ? ProStatus.unlocked : ProStatus.unavailable;
  }

  bool get _pending {
    try {
      return ref.read(proPendingProvider);
    } catch (_) {
      return false;
    }
  }

  /// Whether Play is still asked on resume and every [proAckCheckEvery].
  bool get _checking =>
      !_ackedThisRun || state != ProStatus.unlocked || _pending;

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
    if (_checking) unawaited(refresh());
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
    // An updating Play Store must not take Pro away.
    if (word == 'unavailable' && _prefs?.getString(proOwnedKey) == '1') {
      word = 'error';
    }
    if (word == 'error') {
      if (_tries < proRetryDelays.length) {
        _retry?.cancel();
        _retry = Timer(proRetryDelays[_tries++], () => unawaited(_askStatus()));
      }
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
  Future<String?> buy() async {
    if (_buying) return 'busy';
    _setBuying(true);
    final from = ref.read(proFromProvider);
    final shown = ref.read(proOfferProvider).valueOrNull;
    final sale = shown?.onSale(DateTime.now()) ?? false;
    final trial = ref.read(proTrialProvider);
    final trialWire = proTrialProp(
      ref.read(proTrialOfferedProvider),
      trial,
      DateTime.now(),
    );
    _track(
      ProEvent(ProStep.unlockTapped, from: from, sale: sale, trial: trialWire),
    );
    _saveTap((
      from: from,
      sale: sale,
      trial: trialWire,
      trialEnd: trial.end,
      at: DateTime.now(),
    ));
    void result(String word, String? code) => _track(
      ProEvent(
        ProStep.buyResult,
        from: from,
        sale: sale,
        trial: trialWire,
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
          .invokeMethod<String>('buy', {
            'offerId': shown?.offerId,
            'priceMicros': shown?.priceMicros,
          })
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
        sale: tap.sale,
        trial: tap.trial,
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
  if (ref.watch(proStatusProvider) != ProStatus.locked) return null;
  if (ref.watch(proBuyingProvider)) return null;
  return () => ref.read(proBillingProvider.notifier).buy();
});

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
final proOfferProvider = FutureProvider.autoDispose<ProOffer?>((ref) async {
  if (!proSold || !proLive) return null;
  return ProOffer.fromChannel(await proAskPlay<Map<Object?, Object?>>('offer'));
});

/// Pro's price as Play formats it for this user ("€7.99"), or null where
/// Pro can't be bought or Play doesn't say (2.9.6).
final proPriceProvider = FutureProvider.autoDispose<String?>(
  (ref) async => (await ref.watch(proOfferProvider.future))?.price,
);
