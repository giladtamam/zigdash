# Pro: purchase reliability fixes (rev 5.1)

A Neon review (2026-12-06, main d6b05408) scored the Pro purchase flow
5/10. Data, 30 days, Play robot excluded: 13 Unlock taps from 8 people,
2 purchases (NL 3.6.1, DE 3.8.6 after 5 taps). No purchase after a tap: GB
3.8.5, US 3.5.3 (iPhone), DE 3.8.8, RU 3.8.8, PK 3.10.0 (3 taps). The app
logs nothing between `unlock_tapped` and `unlocked`, so none of these can
be told apart today.

Rev 1 scored 6/10 (pending would open History; a buy could hang; races in
`connected()`; holes in the ack contract; `onPurchasesUpdated` codes;
pending answers `ITEM_ALREADY_OWNED`; cancel hiding Pro; leaks; test
flavour; Restore hidden; two same buttons). Rev 2 scored 7/10:

- a transient product-query error in `status` still answered "unavailable";
- a late cancel sent as `statusChanged` would hide Pro;
- `locked` was missing from the purchase answers;
- `settle` could race a slow acknowledgement;
- the 10 min ceiling left Kotlin busy;
- `pro_owned` was not written after a purchase;
- a cold start from `pro_owned` stopped the acknowledgement checks;
- pending never cleared;
- Restore's text was not set for pending and `unlocked_unacked`;
- the foss `ProBilling` has no `dispose`;
- the Settings rule read a non-reactive preference;
- `status` and an acknowledgement already in flight;
- the Dart busy guard was dropped.

Rev 3 answered each and scored 8/10 (Fable; Neon out of quota): an
owner's `unavailable` from `status` (an updating Play Store) would hide
Pro now that owners are asked on every resume; the acknowledgement join
during retry waits could hang `status`; the race-prone parts were not in
the testable object; `OK` without our product read as "can't sell";
`buy_result` couldn't tell errors apart; Kotlin `buying` could still stick
behind a first acknowledgement that never answers, or a settled buy could
still launch; Restore had no `unavailable` line; iPhone has no `settle`.
Rev 4 answered each and scored 8.5/10 (Fable): `locked` after
`ITEM_ALREADY_OWNED` looked like a closed sheet and wiped `pro_owned`; a
slow acknowledgement could still turn a restore into `error` (cap only on
buy); no Kotlin limit before the sheet opens, and `settle` could hang;
`unavailable` had two texts; the refused flag wasn't seeded at cold
start; the JVM tests ran nowhere in CI; the `error:<code>` form wasn't in
the contract. Rev 5 answered each and scored 9/10 (Fable) with three
additions, made in rev 5.1: a time limit on a connection attempt, the
acknowledgement in-flight entry freed by its 10 s cap, and how CI starts
Gradle. The answers are written as one contract,
the two tables below, so that they can't contradict each other.

Android Play only. iPhone billing lives on `ios/prep` and gets its own
plan. One branch (`fix/pro-billing`), one release.

## Checked in the code

- **Time limits.** `_ask` (`pro.dart:224`) gives `status` and `buy` 20 s. Play's sheet often stays open longer, for bank-app approval or choosing a card. At 20 s the app takes "error", shows nothing, and Play's later answer goes nowhere. `offer` (`:464`) and `token` (`:365`) have no limit.
- **Acknowledgement.** `acknowledge` (`ProBilling.kt:280`) ignores Play's answer and never retries, and Play refunds an unacknowledged purchase after 3 days. Once Pro is unlocked the app stops asking on resume (`pro.dart:185`), so a failed acknowledgement is retried only at the next cold start.
- **Purchase callback.** `onPurchasesUpdated` (`:268`) ignores its result code and the purchases it is handed, and asks `queryPurchases` again.
- **Failed launch.** A failed `launchBillingFlow` (`:260`) answers "locked" for every code, and `pro_owned` is removed.
- **"Unavailable" on a passing error.** `product()` (`:108`) gives `null` for any failure. `status` (`:196`) and `buy` (`:226-233`) both turn that into "unavailable". `_ask` then writes `pro_offered = 0` (`:248`) and Pro disappears.
- **Unknown answers.** `_parse` (`pro.dart:47`) maps any unknown answer to `unavailable`.
- **Pending.** A pending payment maps to `locked`, and Restore then says "no Pro purchase for this Google account" (`pro_screen.dart:97`).
- **Second `buy`.** A second `buy` answers the first one "locked" and opens a second sheet (`:244`). The check comes after the asynchronous calls. `connected()` (`:78`) starts a new connection for each caller and writes a shared `lastSetupCode`.
- **Lifecycle.** `BillingClient` is built on the activity (`:44`), and nothing tears it down. The foss `ProBilling` (`src/foss/.../ProBilling.kt`) is an `object` with only `register`.
- **Settings row.** The Settings row is hidden whenever the status is `unavailable` (`settings_screen.dart:267`). That includes a fresh install where Play answers slowly.

## The contract

### Kotlin answers

Every value Kotlin sends to Dart is one of these. `error` and
`unavailable` may carry a reason after a colon (`error:network_error`,
`error:item_already_owned`, `error:timeout`, `unavailable:billing_unavailable`);
one Dart function, `splitAnswer`, splits every answer (status, buy,
Restore, `statusChanged`) before anything else reads it, so the tables
below see only the plain word:

| Answer | Meaning |
|---|---|
| `unlocked` | Pro is owned and acknowledged |
| `unlocked_unacked` | Pro is owned, but not acknowledged yet |
| `pending` | Payment is waiting in Play |
| `locked` | Play answered and there is no Pro |
| `unavailable` | Play can't sell Pro here: `BILLING_UNAVAILABLE`, `FEATURE_NOT_SUPPORTED`, `ITEM_UNAVAILABLE`, or `OK` with no product |
| `error` | Any other code, a failed connection, or a time limit |
| `cancelled` | The buyer closed the sheet (purchase answers only) |
| `changed` | The price changed (purchase answers only) |
| `busy` | A purchase is already open (purchase answers only) |

Where each answer can appear:
- **`status`** answers one of the first six.
- **`buy`** may also answer `cancelled`, `changed` and `busy`.
- **`statusChanged`** (unsolicited, Kotlin to Dart) sends only `unlocked`, `unlocked_unacked`, `pending` or `locked`, and only once Play has confirmed it. It never sends `cancelled`, `error` or `unavailable`.
- **`ackFailed`** (Kotlin to Dart) sends a Play code name, once per token.

### Dart reactions

Dart handles each answer in one function per source: `applyStatus` and `applyPurchase`. An unknown value counts as `error`.

| Answer | Status | Prefs | Pending flag | Ack checks | Message (purchase only) |
|---|---|---|---|---|---|
| `unlocked` | unlocked | owned=1, offered=1 | cleared | stop (acknowledged this run) | — |
| `unlocked_unacked` | unlocked | owned=1, offered=1 | cleared | keep on | — |
| `pending` | locked | owned removed, offered=1 | set | — | — |
| `locked` | locked | owned removed, offered=1 | cleared | — | none on a purchase (Play found no purchase: closed sheet) |
| `unavailable` from `status` | unavailable (but with `pro_owned = 1` it counts as `error`: an updating Play Store must not take Pro away) | offered=0 | cleared | — | — |
| `unavailable` from `buy` | unchanged | unchanged | unchanged | — | "Google Play can't sell Pro on this phone right now." (new, 13 languages) |
| `error` | unchanged; `status` retried as today | unchanged | unchanged | — | "Couldn't reach Google Play. Try again in a moment." (`proRestoreFailed`) |
| `cancelled`, `busy` | unchanged | unchanged | unchanged | — | — |
| `changed` | unchanged | unchanged | unchanged | — | today's sale-ended text |

**Restore** shows:
- `unlocked` or `unlocked_unacked`: "Pro restored";
- `pending`: the pending line;
- `locked`: `proRestoreNone`;
- `unavailable`: "Google Play can't sell Pro on this phone right now.";
- `error`: `proRestoreFailed`.

Every unlock (from `applyStatus`, `applyPurchase` or `statusChanged`) goes
through one `_unlock()` that tracks `unlocked` once per install, as today (`pro.dart:65`).

New strings, all 13 languages: the pending line, "Google Play can't sell
Pro on this phone right now.", "Couldn't reach Google Play." ("Try again"
reuses the existing retry string).

## Changes

**1. Pending is a flag, not a status.**
- `ProStatus` keeps its three values, so every gate behaves as today. History stays locked while a payment is pending.
- A new `proPendingProvider` (bool) holds pending, set and cleared by the table above.
- While pending, the Pro screen shows only the pending line. The Get Pro button, sale banner, "once" line and Restore are hidden.
- The sale card is hidden too (`sale_card.dart:42`).

*Test:* widget tests — pending keeps 7-day History locked; the Pro screen shows the line only; no sale card. Unit test — pending then `locked` clears the flag.

**2. Kotlin runs on one thread, with one purchase and one connection.**
- Every Play callback posts to `main` first. All state lives on `main`: `buying`, `pendingBuy`, the queue of callers waiting for a connection, and the acknowledgements in flight.
- `connected()` queues its callers behind a single `startConnection`. An attempt that hasn't answered in 15 s answers the queue `error`, and the next caller starts a new numbered attempt. Each attempt has a number, so a late disconnect from an older attempt is ignored. Each caller is handed the code.
- `buy` checks `buying` on entry (on `main`) and answers `busy` if a purchase is open.
- Every answer to a `buy` goes through `finishBuy(answer)`. It answers once, nulls `pendingBuy` and clears `buying`; a second call does nothing.
- Each `buy` gets a number; just before `launchBillingFlow` it checks that the same buy is still waiting, so a buy already settled never opens a sheet.
- From `buy` to `launchBillingFlow` (connect and product query) Kotlin allows 20 s, then answers `error:timeout` through `finishBuy`; the timer is cancelled at launch (tested), so it never fires under an open sheet.
- `settle` answers its waiting buy from a fresh `status`, or `error:timeout` after 10 s if `status` is silent; either way through `finishBuy`, so Kotlin's `buying` is always cleared.
- Billing's `enableAutoServiceReconnection()` stays; the queue calls `startConnection` only when the client isn't ready, so the two don't overlap (to be checked against the Billing 8 notes while building).

*Test:* JVM tests on `PurchaseFlow` (item 8): `finishBuy` once, `busy`, settle while resolving, settle then a late product answer launches nothing, the connection queue with attempt numbers.

**3. `product()` hands back its code.**
- `status` and `buy` map a failed product query through the table above: a passing code gives `error`; `unavailable` only for the listed codes or `OK` with no product.

*Test:* JVM mapping test.

**4. What Play says after a purchase.** `onPurchasesUpdated(r, purchases)` maps the code:

| Code | Result |
|---|---|
| `OK` with our product `PURCHASED` | acknowledge, wait for the first answer, then `unlocked` / `unlocked_unacked` |
| `OK` with our product `PENDING` | `pending` |
| `USER_CANCELED` | `cancelled` |
| `ITEM_ALREADY_OWNED` | run `status` and pass on its answer (this tells a purchase from a pending payment); if that answer is `locked` (Play's cache disagrees with itself) answer `error:item_already_owned` instead, so nothing is removed and the buyer sees `proRestoreFailed` |
| `OK` without our product purchased or pending (empty list, or another state) | run `status` and pass on its answer |
| anything else | the mapping from item 3 |

- While a `buy` waits, the result goes to `finishBuy`. Once the purchase is being resolved (acknowledgement running), `settle` does nothing (the first acknowledgement answer is capped at 10 s inside `acknowledge`, item 6, so this always ends).
- With no `buy` waiting, only the results allowed in `statusChanged` are sent. A late `cancelled` or `error` is dropped.
- A failed `launchBillingFlow` goes through the same mapping.
- Just before launching, if the activity is finishing or destroyed, or `ProBilling` is disposed, the answer is `error`.

*Test:* JVM test per code.

**5. Buying never sticks.**
- `buy` has no 20 s limit.
- Dart keeps a `buying` flag. While it is set, the Unlock buttons give no callback and the Get Pro button shows a spinner, so a double tap tracks one `unlock_tapped`. The resume `refresh()` is skipped while buying.
- If the app resumes while buying, Dart waits 5 s and then calls `settle`. Kotlin, if a `buy` still waits and is not being resolved, answers it through `finishBuy` from a fresh `status`.
- After 10 minutes, Dart calls `settle` as well and stops waiting.
- `settle` is called directly, not through `_ask`: a missing method (iPhone, until its own plan) is no answer, never `unavailable`.
- `buy()` returns the purchase answer; the Pro screen shows the message from the table.
- `offer` and `token` get the 20 s limit and catch `TimeoutException`. A timeout gives `null`, as an error does today.

*Test:* unit tests — an answer after 25 s unlocks; resume without an answer settles; the ceiling settles and the next tap works; every outcome clears `buying`; one `unlock_tapped` per double tap; `offer` and `token` timeouts give `null`.

**6. An acknowledgement that sticks.**
- `acknowledge(p, done)`:
  - already acknowledged: `done("unlocked")` at once;
  - an acknowledgement in flight for this token, before its first answer: `done` joins that first answer;
  - the first answer is Play's or, after 10 s, `unlocked_unacked`, whichever comes first, for every caller (`buy`, `status`, Restore), so a `status` never meets Dart's 20 s limit because of a slow acknowledgement;
  - after the first answer, while retries wait: `done("unlocked_unacked")` at once;
  - otherwise it sends one, through `connected {}`.
- The 10 s cap counts as a passing failure: it frees the in-flight entry and enters the retries. A failed `connected {}` inside `acknowledge`, and `BILLING_UNAVAILABLE` (Play Store updating), are retried too.
- Passing codes (`SERVICE_TIMEOUT`, `SERVICE_UNAVAILABLE`, `NETWORK_ERROR`, `SERVICE_DISCONNECTED`, `ERROR`) are retried after 5 s, 30 s and 2 min. `done` gets the first answer (`unlocked` or `unlocked_unacked`), and the retries carry on alone.
- When a retry succeeds, Kotlin sends `statusChanged: unlocked`. When retries run out, or the code is not a passing one, it sends `ackFailed` once per token; that once-only record is kept apart from the in-flight set, so a later `status` can try again.
- In Dart, `_ackedThisRun` starts false and becomes true only on a plain `unlocked` this run. Until then (including a cold start from `pro_owned = 1`), and while a payment is pending, every resume asks `status`, and a 6 h timer does too while the app stays open.

*Test:* JVM tests for the retry decision and the join. Dart tests — cold start from `pro_owned` with `error` keeps checking; `unlocked_unacked` keeps checking; a plain `unlocked` stops the 6 h timer.

**7. Restore is always reachable, with one button.**
- A reactive `proPlayRefusedProvider`: true while the last `status` answer was `unavailable`; any answer other than `unavailable` or `error` clears it, and an owner's `unavailable` (counted as `error`) leaves it as it was. At cold start, before Play answers, it is seeded from `pro_offered == '0'`, so a phone where Play refuses doesn't flash the row and the remote door at every start.
- The remote door (`remoteSoldProvider`, `remote_setup.dart:399`; `founder_ui.dart:106`) uses the same rule.
- The Settings row shows when the build is Play, Pro is live, and Play hasn't refused. So a slow or failed start still shows the row.
- On the Pro screen with status `unavailable`, there is one line (when Play refused, `proPlayRefusedProvider`: "Google Play can't sell Pro on this phone right now."; otherwise "Couldn't reach Google Play.") and one button, "Try again", with a spinner while it works. Before Play's first answer of this run, the screen shows only a spinner, so the line never flashes on a fresh install. It calls `refresh()` and invalidates `proOfferProvider`. Restore is hidden in this state.

*Test:* widget tests — a fresh install whose first answer is `error` shows the row; the unavailable screen has one button.

**8. Kotlin lifecycle and tests.**
- `BillingClient` is built on `applicationContext`.
- `register` returns an `AutoCloseable` in both `play` and `foss` (foss returns a no-op). `MainActivity` keeps it and closes it in `cleanUpFlutterEngine` before `super`.
- Closing cancels the retry callbacks, answers a waiting `buy` with `error`, drops the channel and ends the connection.
- The purchase and acknowledgement state machine is a pure class `PurchaseFlow` in `src/main` (plain `Int` codes, the Play client calls, the timer and the main-thread post injected as functions): `finishBuy`, buy numbers, settle, the connection queue, the join and retries, the code mapping and the `statusChanged` filter. Play's `ProBilling` only wires it to `BillingClient`. Its tests sit in `src/test` next to `ShortcutOutcomesTest`, so both flavours build them.
- A play-only test (`src/testPlay`) checks that every plain code equals its `BillingResponseCode` constant.

*Test:* `testPlayDebugUnitTest` and `testFossDebugUnitTest`, run in CI by a new step in `.github/workflows/check.yml` . The Gradle wrapper isn't committed (`android/.gitignore`), so the step first runs `flutter build apk --debug --flavor play` (which generates it and the Flutter Gradle setup), then `./gradlew testPlayDebugUnitTest testFossDebugUnitTest` in `android/`; the job's 30 min limit is checked on the first run and raised if needed.

**9. Analytics** (no tokens, prices or ids):
- `pro` step `buy_result`, with `result` (a purchase answer from the contract), `code` on `error` and `unavailable` (the Play code name from an allowlist, `no_connection`, `launch_failed`, `activity_gone`, else `other`; Kotlin answers `error:<code>` / `unavailable:<code>` and Dart splits at the first colon before the contract applies, so `status` keeps working with today's plain answers), `from`, `sale` and `trial`;
- step `ack_failed`, with `code` from an allowlist of Play code names (otherwise `other`);
- step `restore`, with `result` (`unlocked`, `none`, `pending`, `unavailable`, `failed`).

A privacy policy line covers the new steps; it is published only with the owner's OK.

*Test:* event tests, including `statusChanged` and `ackFailed` arriving in Dart, and `unlocked` once per install. Also: an owner's `unavailable` keeps Pro; the seeded refused flag hides the row and the remote door; the Restore text per answer; `splitAnswer` on `statusChanged`; closing answers a waiting `buy`; a connection attempt that never answers frees the queue after 15 s.

## Not in this release

Each of these gets its own plan after this release:
- iPhone billing (merging `ios/prep` with the same contract);
- the trial's start race and atomic file writes;
- the relay re-checking refunded purchases;
- the offer-id check in `buy` (`fullPriceMicros`).

## Release

App-only, from `main`. It can ride with the automation fixes. The version is decided with the owner at release.

Test on a Play internal-testing build with a licence tester:
- buy: cancel, then complete;
- Restore;
- a pending purchase with Play's slow test card, which later approves and declines;
- switching away to another app while the sheet is open;
- network off right after paying (acknowledgement retries, `unlocked_unacked`, then `statusChanged`);
- Restore on a second install.

Ask the owner to check Play Console orders for refunds of unacknowledged purchases.

## Read after release (3 weeks)

- `buy_result` by result and country;
- any `ack_failed`;
- Restore results;
- taps with no result (should be 0 now).
