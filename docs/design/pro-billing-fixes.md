# Pro: purchase reliability fixes (rev 1)

A Neon review (2026-12-06, main d6b05408) scored the Pro purchase flow
5/10. Data, 30 days, Play robot excluded: 13 Unlock taps from 8 people,
2 purchases (NL 3.6.1, DE 3.8.6 after 5 taps). No purchase after a tap: GB
3.8.5, US 3.5.3 (iPhone), DE 3.8.8, RU 3.8.8, PK 3.10.0 (3 taps). The app
logs nothing between `unlock_tapped` and `unlocked`, so none of these can
be told apart today.

Android Play only. iPhone billing lives on `ios/prep` and gets its own
plan. One branch (`fix/pro-billing`), one release.

## Checked in the code

- `_ask` (`lib/features/pro/pro.dart:218`) puts a 20 s limit on every
  channel call, `buy` included. Play's sheet often stays open longer (bank
  app approval, password, choosing a card). At 20 s the app takes
  "error", shows nothing, and Play's later answer goes to a call nobody
  waits for. When the sheet closes the app resumes and asks Play again,
  so a purchase that went through still unlocks, but late and without a
  word.
- `acknowledge` (`ProBilling.kt:280`) ignores Play's answer and never
  retries. Play refunds an unacknowledged purchase after 3 days. Every
  `status` call acknowledges again, but once Pro is unlocked the app stops
  asking on resume (`pro.dart:185`), so a failed acknowledgement is only
  retried on the next cold start. A wall tablet left running for 3 days
  can lose the sale.
- `launchBillingFlow` failing (`ProBilling.kt:260`) answers "locked" for
  every code, `ITEM_ALREADY_OWNED` included: the screen stays the same, no
  message, and `pro_owned` is removed.
- A failed connection or product query in `buy` (`ProBilling.kt:226-233`)
  answers "unavailable", which hides Pro and disables the button for the
  session, even for a passing network error. In `status`, a failed product
  query (`:196`) also answers "unavailable".
- "pending" (cash, carrier billing, a slow card) maps to `locked`
  (`pro.dart:51`): no word on the screen, the button stays, and Restore
  says "Google Play has no Pro purchase for this Google account".
- A purchase that settles while the app is open, with no `buy` waiting
  (`ProBilling.kt:268-276`), reaches the app only at the next resume.
- The Settings row hides whenever the status is `unavailable`
  (`settings_screen.dart:267`), so a phone where Play failed at start can't
  reach Restore.
- The "Get Pro" button has no busy state; a second tap answers the first
  call "locked" and opens a second sheet (`ProBilling.kt:244`).

## Changes

| # | What | Test |
|---|---|---|
| 1 | **No time limit on buying.** `_ask` keeps its 20 s limit for `status`, `offer` and `token`; `buy` waits for Play's answer. | unit: a `buy` answering after 25 s unlocks and is tracked |
| 2 | **One purchase at a time.** `ProBilling` (Dart) keeps a `buying` flag; `proPurchaseProvider` gives no callback while it is set; the button shows a small spinner. Kotlin answers a second `buy` while one waits with "busy" instead of cancelling the first. | widget: double tap opens one sheet; button busy while waiting |
| 3 | **Acknowledgement that sticks.** `acknowledge` reads Play's answer; on a passing error (`SERVICE_UNAVAILABLE`, `NETWORK_ERROR`, `SERVICE_DISCONNECTED`, `ERROR`) it retries after 5 s, 30 s, 2 min. `status` answers "unlocked_unacked" while an owned purchase isn't acknowledged yet; Dart treats it as unlocked, and keeps asking on every resume and every 6 h while the app stays open until a plain "unlocked" comes back. One acknowledgement in flight per token. | Kotlin logic in a small pure helper with a JVM unit test (retry decision per code); Dart: "unlocked_unacked" unlocks and keeps the resume check on |
| 4 | **Say what happened.** Kotlin `buy` answers a short outcome: `unlocked`, `pending`, `cancelled` (`USER_CANCELED`), `owned` (`ITEM_ALREADY_OWNED` → runs `status` and acknowledges, then answers `unlocked`), `unavailable` (`BILLING_UNAVAILABLE`, `ITEM_UNAVAILABLE`, `FEATURE_NOT_SUPPORTED`), `error` (anything else, including a failed connection or product query), `changed`, `busy`. Dart: `cancelled` → nothing shown; `pending` → the pending line (5); `error` → "Couldn't reach Google Play. Try again in a moment." (the existing `proRestoreFailed` text); `unavailable` → "Google Play can't sell Pro on this phone right now." (new, 13 languages). None of these removes `pro_owned` except a plain `locked` from `status`. | unit per outcome: state, message, `pro_owned` kept |
| 5 | **Pending.** New `ProStatus.pending`: Pro views stay locked; the Pro screen shows "Payment pending in Google Play. Pro unlocks when it goes through." instead of the button; Restore says the same. Settings and the trial treat pending as locked. | widget: pending screen; Restore text |
| 6 | **Purchases that settle later.** Kotlin, when `onPurchasesUpdated` arrives with no `buy` waiting, asks `status` and sends it to Dart on the same channel (`statusChanged`); Dart applies it as an answer to `status`. | unit: an incoming `statusChanged: unlocked` unlocks and tracks `unlocked` after a tap |
| 7 | **Transient failures aren't "not sold".** `product()` hands back the response code; `status` answers "error" (retried) for passing codes and "unavailable" only for `BILLING_UNAVAILABLE`, `FEATURE_NOT_SUPPORTED`, or OK with no product. | unit on the pure code-mapping helper |
| 8 | **Restore always reachable.** The Settings row shows in the Play build whenever Pro is live and Play said once on this phone that Pro is offered (`pro_offered` = 1) or the status isn't `unavailable`. On the Pro screen with status `unavailable`, the button is replaced by "Couldn't reach Google Play." and a Try again that calls `refresh`. | widget: row shown after a failed start on a phone that was offered Pro |
| 9 | **Analytics** (no tokens, prices or ids): `pro` step `buy_result` with `result` (the outcome in 4), `from`, `sale`, `trial`; step `ack_failed` with `code` (a Play code name) once per purchase; step `restore` with `result` (`unlocked`, `none`, `pending`, `failed`). Privacy policy line for the new steps (published only with the owner's OK). | event tests |

## Not in this release

iPhone billing (merge of `ios/prep` with the same outcomes); the trial's
start race and atomic file writes; the relay re-checking refunded
purchases; the offer-id check in `buy` (`fullPriceMicros`); sale card
cache. Each gets its own plan after this release.

## Release

App-only, from `main`. Can ride with the automation fixes and the hub
backup fix (PR #99, merged). Version decided with the owner at release.
Test on a Play internal-testing build with a licence tester: buy
(cancel, then complete), Restore, and a slow-card pending purchase
(Play's test card "Slow test card, approves after a few minutes").
Owner to check Play Console orders for refunds marked as not
acknowledged.

## Read after release (3 weeks)

`buy_result` by result and country; any `ack_failed`; Restore results;
taps without a result (should be 0 now).
