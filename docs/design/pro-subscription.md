# ZigDash Plus: a subscription for what runs on our server

Rev 1, 2026-12-20. Status: plan, nothing built. Base: main 5f9d513a.

## Why

Remote and People run on the owner's server (relay.zigdash.app, the verifier).
Pro is a one-time 7.99 EUR and promises them for life. The owner cannot promise
a lifetime service for one payment.

## Owner's answers this plan is built on (2026-12-20)

1. The subscription holds **Remote and unlimited automations**. History for 7
   and 30 days and the wall tablet extras stay a one-time purchase.
   (Read from "remove and automation"; confirm.)
2. **People** (invites, shared gates) is part of the subscription.
3. Monthly 2.99 EUR **and** a yearly price. 24.99 was only an example: D2.
4. Start now.
5. Everyone who owns Pro today keeps everything, for good.

## What is sold after this

| | Free | Pro (one-time, as today) | Plus (2.99/month or yearly) | Owners of today's Pro |
|---|---|---|---|---|
| Dashboards, devices, 3 automations, alerts, widgets | yes | yes | yes | yes |
| History 7/30 days, wall tablet extras | | yes | | yes |
| More than 3 automations | | | yes | yes |
| Remote, People, Chat | | | yes | yes |

Working name "ZigDash Plus" (D1). Plus does not include Pro and Pro does not
include Plus: two plain products, no bundle.

## The rule for "today's Pro"

Product id `zigdash_pro` means everything, forever, on every store. It is never
reinterpreted. The reduced one-time Pro is a **new** product, `zigdash_pro_home`
(same 7.99, D3). `zigdash_pro` stops being sold:

- Play: deactivated the day the new Android version is at 100%. Old builds then
  find no product; they already hide Pro in that case (`ProStatus.unavailable`).
- App Store: stays on sale until the iOS version with Plus ships (stage 5).
  Whoever buys it there until then is an owner of today's Pro. Accepted leak:
  iOS sold 0 Pro in the 30 days read on 2026-12-06.

**Check before relying on it (stage 0):** with a licence tester who owns
`zigdash_pro`, deactivate the product on the internal track's test product and
confirm `queryPurchasesAsync` still returns it and the verifier's
`productsv2` call still says PURCHASED. Public reports disagree, Google's docs
don't say. If owners stop reading as owned, fallback: keep `zigdash_pro`
active, and the server and app treat it as today's Pro only when its purchase
time is before the cut date (Play `purchaseCompletionTime`, Apple
`originalPurchaseDate`); the cut date is set 30 days after the new version is
live so old builds stop mattering.

## Server (relay/verifier)

Today: a Home is bound to `sha(purchase token)` and `entitled()` (server.mjs:390)
is true forever for any Home that is not a founder's pass. The verifier keeps
no token, so it cannot ask the store again.

Changes:

1. `homes.kind` gains `'plus'` beside null (today's Pro) and `'founder'`. A
   plus Home has `expires_at`, exactly like a founder Home, so `entitled()`,
   the hourly sweep, switch off/on and the 90-day deletion are reused as they
   are. Nothing changes for kind null.
2. A new table `plans(home, store, token_enc, checked_at, state)`: the raw
   Play token, encrypted with a key from the environment (same pattern as the
   service keys). Needed to ask Play again. Privacy policy: one new line (the
   policy now says only a hash is kept).
3. `planKey(store, token)`: Play `purchases.subscriptionsv2.get`. Valid when
   the state is ACTIVE or IN_GRACE_PERIOD, the line item's product is
   `zigdash_plus` and `acknowledgementState` is acknowledged or the purchase
   is under 3 days old. `expires_at` = the item's `expiryTime` + 3 days of
   slack for a store outage. CANCELED keeps running until `expiryTime`.
4. Renewal: the sweep asks Play once a day for each plus Home whose
   `expires_at` is within 4 days, and for every plus Home once a week. No
   Pub/Sub, no new service. Play unreachable changes nothing (the slack
   covers 3 days; the sweep logs it and monitor.sh alerts after 24 h).
5. `POST /v1/homes` accepts a plus token like a Pro token (new Home, kind
   plus). `POST /v1/homes/<id>/plan` (phone login, `{store, purchaseToken}`):
   rebinds the Home to a new valid token that no other Home holds. This is the
   one path for monthly to yearly, a resubscribe after a lapse, and a founder
   or lapsed Home taking Plus. (`/upgrade` stays for `zigdash_pro`.)
6. The Chat ticket path (server.mjs:1090) asks `entitled(home)` for a plus
   Home instead of `purchaseValid(token)`.
7. `zigdash_pro_home` is refused everywhere with 402 `needs_plus`.

Lapse (ON_HOLD, EXPIRED, refunded): the Home is switched off like an ended
founder's pass: Remote and People stop, nothing is deleted for 90 days, and
it comes back at once when the plan is paid (`/plan` or the sweep).

**A gate must not lock because a card failed.** Three guards:
- Play's grace period is set to its longest for each base plan; Remote and
  People keep working through it.
- The owner's app shows one card while Play reports a payment problem: "Your
  payment didn't go through. Fix it in Google Play" with one button.
- Homes installed by the owner (paid gate installs) run on a founder's pass,
  which already exists, with a set end (D4). They are not subscriptions.

## App

Two entitlements where there is one:

- `proStatusProvider` (kept): History and wall. True for `zigdash_pro` and
  `zigdash_pro_home`.
- `plusProvider` (new): Remote, People, Chat, automations past three. True for
  `zigdash_pro` or an active `zigdash_plus`. The foss build stays fully
  unlocked.

Billing channel (ProBilling.kt, PurchaseFlow.kt): the same contract, asked per
product: `status`, `offer`, `buy`, `token` take a product argument (`pro`,
`plus`); `offer` for plus returns both base plans. Play Billing 8 is already
in; subscriptions need `enablePendingPurchases` unchanged and
`QueryPurchasesParams` for SUBS. Acknowledge rules in PurchaseFlow apply to
both.

Gates that move from Pro to Plus: `remote_screen.dart` (300, 417, 461),
`founder_ui.dart`, `chat_linker.dart:307`, `automations_screen.dart` (627,
797), the Settings row.

Screens (one action per screen):
- The Pro screen loses the Remote and automations lines and "every later
  feature at no extra cost"; it keeps "One payment".
- A Plus screen, opened from Remote, People and the fourth automation: three
  lines of what you get, two buttons (month, year), the renewal sentence the
  stores require, "Manage in Google Play".
- Owners of today's Pro never see the Plus screen. Their Pro screen says
  "You have everything, for good."

The 14-day trial keeps covering History, wall and automations (all local, no
cost); when it ends, automations past three ask for Plus instead of Pro.
Remote stays out of the trial, as today. The sale card and `proOffer` stay
with the one-time Pro.

Never broken by a lapse: automations already made keep running on the hub and
stay editable; only adding one past three asks for Plus (the rule the trial
already uses).

Analytics: `plus` event with step (`shown`, `tapped`, `bought`, `lapsed`,
`fixed`), plan (`month`, `year`), from. No new data kinds.

## Texts that promise one payment (must change with the release)

- lib/l10n: `proAbout`, `proScreenIntro`, `proGetFuture`, `proGetAutomations`,
  `proGetRemote`, `proRemoteFair`, `proOnce`, `proOnceIos`, `proTrialWhat`,
  `proTrialUsedAutomation`, `proTrialAfterEnd`, in 13 languages.
- Play listing: the short description ("no monthly fee") and line 33 of the
  full description, in every listed language; App Store pages with stage 5.
- landing/: index.html lines 59, 94, 115 and their translations (6 files).
- README.md line 80; the privacy policy (GitHub).
- The store's subscription disclosure rules are read again before the Plus
  screen is drawn (price, period, renewal, how to cancel, on the screen
  itself).

## Stages

0. **Store facts, no code shipped** (2 days): create `zigdash_plus` (two base
   plans) and `zigdash_pro_home` in Play as drafts; licence tester checks:
   deactivated product still owned; token on month to year; token on
   resubscribe after expiry; what `subscriptionsv2` returns in grace and on
   hold (test subscriptions renew in minutes). Count Homes of kind null on
   the relay (the owners of today's Pro with Remote).
1. **Verifier** (4 days): the changes above with tests beside
   founders.test.mjs; fake store states through the existing hooks. Deployed
   before the app; old apps see no change.
2. **Android app** (6 days): billing channel, `plusProvider`, gates, the Plus
   screen, the payment card, texts in 13 languages, tests; seen in the app
   with a licence tester on the internal track.
3. **Words** (1 day): listing, site, README, privacy policy.
4. **Release**: verifier deploy, Android at 100%, then deactivate
   `zigdash_pro` on Play, site deploy. Each with its own go.
5. **iOS** (5 days, own go): a subscription group in App Store Connect,
   StoreKit in ProBilling.swift, apple.mjs reads `expiresDate`; renewal by the
   app presenting its newest signed transaction at start (no new key), with
   App Store Server Notifications as a later step if lapses are missed.

About 18 working days. It displaces the "first three paid gates" focus; the
owner chose now.

## Read

30 days after Android is live: Plus screens shown, bought (month, year), still
active after the first renewal, Remote Homes of each kind. If fewer than 3
people hold Plus after 60 days, the price or the split is wrong and is asked
again; the server parts stay either way (they are what ends the lifetime
promise).

## Decisions for the owner

- D1. The name: "ZigDash Plus" (proposed).
- D2. The yearly price: 24.99 EUR (proposed; two months free would be 29.90).
- D3. One-time Pro without Remote and automations: stay at 7.99 (proposed) or
  go to 4.99.
- D4. A paid gate install includes Remote and People for 12 months (proposed),
  then 2.99 a month.
- D5. A free trial on Plus from the store (7 days, proposed: none at first, so
  the first read is clean).

## Not in this plan

Web payments, family sharing, promo codes for Plus, moving owners of today's
Pro to anything, a price change for people already subscribed.
