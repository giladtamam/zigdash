# Pro: purchase reliability fixes (rev 2)

A Neon review (2026-12-06, main d6b05408) scored the Pro purchase flow
5/10. Data, 30 days, Play robot excluded: 13 Unlock taps from 8 people,
2 purchases (NL 3.6.1, DE 3.8.6 after 5 taps). No purchase after a tap: GB
3.8.5, US 3.5.3 (iPhone), DE 3.8.8, RU 3.8.8, PK 3.10.0 (3 taps). The app
logs nothing between `unlock_tapped` and `unlocked`, so none of these can
be told apart today.

Rev 1 scored 6/10. The problems it found:
- A new `ProStatus.pending` would open 7- and 30-day History, because `proLockedProvider` checks only for `locked`.
- A buy with no time limit could leave the button stuck for good.
- `connected()` races.
- The `unlocked_unacked` contract had holes.
- `onPurchasesUpdated` ignored its result code.
- A pending purchase answers `ITEM_ALREADY_OWNED`.
- `_ask` would turn `cancelled` into "not sold".
- Activity leaks.
- The Kotlin test flavour.
- Restore was still hidden on a fresh install.
- The Pro screen had two buttons that did the same thing.

Rev 2 answers each of these.

Android Play only. iPhone billing lives on `ios/prep` and gets its own
plan. One branch (`fix/pro-billing`), one release.

## Checked in the code

- `_ask` (`pro.dart:224`) gives `status` and `buy` a 20 s limit. Play's sheet often stays open longer (bank app approval, password, choosing a card). At 20 s the app takes "error" and shows nothing, and Play's later answer goes nowhere. `offer` (`:464`) and `token` (`:365`) have no limit at all.
- `acknowledge` (`ProBilling.kt:280`) ignores Play's answer and never retries. Play refunds an unacknowledged purchase after 3 days. Once Pro is unlocked, the app stops asking on resume (`pro.dart:185`), so a failed acknowledgement is retried only at the next cold start.
- `onPurchasesUpdated` (`:268`) ignores its result code and the purchases it is handed. It asks `queryPurchases` again, which can fail right after a payment.
- When `launchBillingFlow` fails (`:260`), the answer is "locked" for every code, and `pro_owned` is removed.
- In `buy`, a failed connection or product query (`:226-233`) answers "unavailable". `_ask` then writes `pro_offered = 0` (`:248`), and Pro disappears from Settings, History and the wall sheet.
- A pending payment is mapped to `locked` (`pro.dart:51`). Restore then says "no Pro purchase for this Google account".
- A second `buy` answers the first one "locked" and opens a second sheet (`:244`). The check comes after the asynchronous connect and product calls, so it can race. `connected()` (`:78`) starts a new connection for each caller, and the `lastSetupCode` it writes is shared.
- `BillingClient` is built on the activity (`:44`). `MainActivity` never tears it down.
- The Settings row is hidden whenever the status is `unavailable` (`settings_screen.dart:267`). That includes a fresh install where Play is just slow to answer.

## Changes

**1. The status keeps its three values.**
- `ProStatus` stays `unlocked`, `locked` and `unavailable`, so every gate (`proLockedProvider`, `proVisibleProvider`, `proPurchaseProvider`) behaves as it does today.
- A pending payment is a separate `proPendingProvider` (bool), set from Play's answers. While it is true, the status is `locked`, so History stays locked and the Unlock buttons still open the Pro screen.
- On the Pro screen, the "Get Pro" button is replaced by one line: "Payment pending in Google Play. Pro unlocks when it goes through."

*Test:* widget tests — with pending set, History 7-day stays locked, and the Pro screen shows the line with no button.

**2. Kotlin: one thread, one purchase, one connection.**
- All `ProBilling` state lives on the main thread: `buying`, the waiting `buy` result, the list of callers waiting for a connection, and the acknowledgements in flight.
- `connected()` queues its callers behind a single `startConnection`, and hands each of them the response code.
- `buy` checks `buying` on entry (on main, before connecting). A second call answers `busy`.
- Every reply goes through `main.post`.

*Test:* JVM test of the pure parts (item 9).

**3. What Play says after a purchase.** `onPurchasesUpdated(r, purchases)` maps `r.responseCode`:

| Response code | Result |
|---|---|
| `OK` with our product `PURCHASED` | acknowledge, waiting for the first answer, then `unlocked`; `unlocked_unacked` if that first answer failed |
| `OK` with our product `PENDING` | `pending` |
| `USER_CANCELED` | `cancelled` |
| `ITEM_ALREADY_OWNED` | run `status` and pass on its answer, which tells purchased from pending |
| `BILLING_UNAVAILABLE`, `ITEM_UNAVAILABLE`, `FEATURE_NOT_SUPPORTED` | `unavailable` |
| anything else | `error` |

A failed `launchBillingFlow` goes through the same mapping. A failed connection or product query inside `buy` answers `error`.

*Test:* JVM test on the mapping helper, per code.

**4. Buying never sticks.**
- `buy` has no 20 s limit.
- If the app resumes while a `buy` is waiting, Dart waits 5 s and then calls `settle`. Kotlin answers the waiting call from a fresh `status` (Play sometimes never calls back after a bank-app switch).
- Dart also stops waiting after 10 minutes, as a last resort.
- The resume `refresh()` is skipped while buying.
- `buying` is cleared on every answer, error or ceiling.
- `offer` and `token` get the 20 s limit.

*Test:* unit tests — an answer after 25 s unlocks; resume without an answer settles; every outcome clears the busy flag.

**5. Purchase answers are separate from status answers.** `buy` no longer goes through `_ask`'s status handling.

| Purchase answer | What the app does |
|---|---|
| `unlocked` / `unlocked_unacked` | unlock (and track it once) |
| `pending` | set the pending flag |
| `cancelled`, `busy` | nothing |
| `changed` | today's text |
| `error` | "Couldn't reach Google Play. Try again in a moment." (`proRestoreFailed`) |
| `unavailable` | "Google Play can't sell Pro on this phone right now." (new string, all 13 languages); the status is not changed |

Only a `status` answer writes the status, `pro_offered` and `pro_owned`:
- `pro_offered` becomes `0` only on a plain `unavailable` from Play, never on `error`;
- `pro_owned` is removed only on a plain `locked`.

*Test:* unit test per outcome — status, message, preferences.

**6. An acknowledgement that sticks.**
- Kotlin retries a failed acknowledgement after 5 s, 30 s and 2 min on passing codes (`SERVICE_UNAVAILABLE`, `NETWORK_ERROR`, `SERVICE_DISCONNECTED`, `ERROR`). Only one acknowledgement is in flight per token.
- `status` acknowledges and waits for the first answer as well, answering `unlocked_unacked` if it is still not acknowledged.
- When a retry succeeds, Kotlin sends `statusChanged: unlocked` (on main).
- When retries run out, or the code is not a passing one, Kotlin sends `ackFailed: <code name>` once per token.
- Dart treats `unlocked_unacked` as unlocked everywhere: the status, Restore ("Pro restored"), and analytics (`unlocked`). It keeps asking on every resume, and every 6 h while open, until a plain `unlocked` comes.

*Test:* JVM test of the retry decision; Dart tests — `unlocked_unacked` unlocks, keeps the resume check on, Restore says restored, and a plain `unlocked` stops the 6 h timer.

**7. Purchases that settle later.**
- When `onPurchasesUpdated` arrives with no `buy` waiting (for example a slow card), Kotlin applies item 3 and sends the result to Dart as `statusChanged`.
- Dart applies it like a `status` answer, and clears the pending flag on `unlocked`.

*Test:* unit test — an incoming `statusChanged: unlocked` after a tap unlocks and tracks it.

**8. Restore is always reachable, with one button.**
- The Settings row shows in the Play build while Pro is live, unless Play answered a plain `unavailable` on this run and `proOfferedProvider` is false. A slow or failed start therefore still shows the row.
- On the Pro screen with status `unavailable`, there is one line ("Couldn't reach Google Play.") and one button, "Try again", which calls `refresh()` and invalidates `proOfferProvider`. Restore is hidden in this state.

*Test:* widget tests — a fresh install whose first answer is `error` shows the row; the unavailable screen has one button.

**9. Kotlin lifecycle and tests.**
- `BillingClient` is built on `applicationContext`.
- `ProBilling.dispose()`, called from `MainActivity.cleanUpFlutterEngine`, cancels the retry callbacks, answers a waiting `buy` with `error`, clears the channel and ends the connection.
- The response-code mapping and the retry decision are a pure object in `src/main`, using plain `Int` codes, so `ShortcutOutcomesTest`'s folder (`src/test`) builds for both flavours.

*Test:* JVM tests (`testPlayDebugUnitTest` and `testFossDebugUnitTest` both pass).

**10. Analytics** (no tokens, prices or ids):
- `pro` step `buy_result` with `result` (an item 5 answer), `from`, `sale` and `trial`;
- step `ack_failed` with `code`, from Kotlin's `ackFailed`;
- step `restore` with `result` (`unlocked`, `none`, `pending`, `failed`).

There will be a privacy policy line for the new steps, published only with the owner's OK.

*Test:* event tests.

## Not in this release

These each get their own plan after this release:
- iPhone billing (merging `ios/prep` with the same outcomes);
- the trial's start race and atomic file writes;
- the relay re-checking refunded purchases;
- the offer-id check in `buy` (`fullPriceMicros`);
- the sale card cache.

## Release

App only, from `main`. It can ride with the automation fixes. The version is decided with the owner at release.

Before release, test on a Play internal-testing build with a licence tester:
- buy: cancel, then complete;
- Restore;
- a pending purchase with Play's slow test card;
- switching away to another app while the sheet is open.

Ask the owner to check Play Console orders for refunds of unacknowledged purchases.

## Read after release (3 weeks)

- `buy_result` by result and country;
- any `ack_failed`;
- Restore results;
- taps with no result (should now be 0).
