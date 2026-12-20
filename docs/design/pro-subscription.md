# ZigDash Plus: Pro becomes a subscription

Rev 3, 2026-12-20. Status: plan, nothing built. Base: main 5f9d513a.
Rev 2 was scored 5/10 by an independent reviewer; rev 3 closes its ten
findings (marked F1 to F10 where they land) and adds the store trial.

## Why

Remote and People run on the owner's server (relay.zigdash.app, the verifier).
Pro is a one-time 7.99 EUR and promises them for life. The owner cannot promise
a lifetime service for one payment.

## Owner's decisions (2026-12-20)

1. No one-time Pro is sold any more. **Only Plus**, a subscription that holds
   everything Pro holds today: History for 7 and 30 days, the wall tablet
   extras, unlimited automations, Remote, People, Chat.
2. 2.99 EUR a month, and a yearly price (24.99, proposed and not objected to).
3. Everyone who owns Pro today keeps everything, for good.
4. A **7-day free trial from the store** on both plans. It replaces the local
   14-day trial for new installs; a local trial already running finishes.
5. Start now. Android and the server first, iOS as a second step.
6. A paid gate install includes 12 months (proposed, not objected to).

## What is sold after this

| | Free | Plus | Owners of today's Pro |
|---|---|---|---|
| Dashboards, devices, 3 automations, alerts, widgets | yes | yes | yes |
| History 7/30 days, wall tablet extras | | yes | yes |
| More than 3 automations | | yes | yes |
| Remote, People, Chat | | yes | yes |

## The rule for "today's Pro"

Product id `zigdash_pro` means everything, forever, on every store. It is never
reinterpreted, and it stops being sold:

- Play: deactivated the day the new Android version is at 100%. Old builds then
  find no product and hide Pro (`ProStatus.unavailable`), as they do today.
- App Store: stays on sale until the iOS version with Plus ships (stage 5).
  Buyers until then are owners. Accepted: iOS sold 0 Pro in the 30 days read
  on 2026-12-06.
- An old Android build can sell `zigdash_pro` until the deactivation. Accepted:
  those buyers are owners too.

**Stage 0 check:** with a licence tester who owns a one-time test product,
deactivate it and confirm that `queryPurchasesAsync` still returns it and that
`purchases.productsv2` still says PURCHASED. Google's docs are silent. If
owners stop reading as owned, the product stays active, the new app never
offers it, and the server refuses a `zigdash_pro` bought after a cut date (30
days after the new version is live) with 402 `needs_plus`. Known hole of that
fallback, accepted (F9): an old APK could still buy it and keep the local
features (History, wall, automations); only Remote and People are refused, and
the owner refunds such a purchase by hand.

## Store setup

- Play: one subscription `zigdash_plus` with base plans `month` and `year`,
  each with a 7-day free trial offer for new subscribers. **Pause is switched
  off.** Grace period at its longest for each base plan (the exact days are
  read in the console in stage 0), account hold on.
- Resubscribe and plan change happen in Play's own subscription screen
  ("Manage in Google Play"); the app does not build its own plan switch (F2).

## Server (relay/verifier)

Today a Home is bound to `sha(purchase token)`, and `entitled()`
(server.mjs:390) is true forever for every Home that is not a founder's pass.
The founder machinery is the model, but it is **not** reused as it is (F1):

1. `homes.kind` gains `'plus'`. A plus Home has `expires_at` like a founder
   Home. Every place that tests `'founder'` is visited and decided, one by
   one, in the build (13 in server.mjs: 390, 524, 692, 703-710, 1101, 1225,
   1254, 1265, 1276, 1296 and the rest by grep):
   - time-limited (`founder || plus`): `entitled()`, the switch-off and
     switch-on of the sweep, `GET /v1/homes/<id>` (`kind`, `expires_at`,
     `ended`), the internal entitlement answer for Chat.
   - founder only, unchanged: redeeming, extending and revoking codes, the
     pass listing, the 90-day deletion (see Lapse for plus).
2. Table `plans(home, store, token_enc, linked, state, expires_at,
   checked_at)`. The raw Play token is kept encrypted with a key file named
   `PLAN_KEY_FILE` (own file, in the secrets copy and in `health check`),
   because Play must be asked again. `deleteHome` deletes the row (F1).
3. `planKey(store, token)` asks `purchases.subscriptionsv2.get`. A plan is
   **valid** when the line item is `zigdash_plus`, and the state is
   - ACTIVE or IN_GRACE_PERIOD, or
   - CANCELED with `expiryTime` still ahead (paid until then) (F2).
   ON_HOLD, PAUSED, EXPIRED, PENDING and a revoked purchase are not valid.
   Acknowledged, or bought less than 3 days ago. `expires_at` = `expiryTime`
   plus 3 days of slack for a store outage. A free trial reads as ACTIVE.
4. Token change (F2). Play issues a new token on month to year (with
   `linkedPurchaseToken`) and on a resubscribe after expiry (unlinked).
   - `POST /v1/homes` with a plus token whose `linkedPurchaseToken` is bound
     to a Home returns **that** Home (rebinds it), never a second one.
   - `POST /v1/homes/<id>/plan` (phone login, `{store, purchaseToken}`)
     rebinds the Home to a valid token no other Home holds. It accepts
     `zigdash_plus` and `zigdash_pro` (a founder or plus Home whose owner
     holds today's Pro becomes kind null), so `/upgrade` becomes an alias of
     it and `FounderUpgrader` (founder.dart:160) keeps working (F6).
   - The app posts `/plan` by itself whenever the token it holds differs from
     the one it last sent for a Home, and after the store reports a recovered
     payment, so recovery is at once and not at the next sweep.
5. Sweep: once a day for each plus Home whose `expires_at` is within 4 days or
   whose state is not ACTIVE, once a week for the rest. Play unreachable
   changes nothing; the failure is logged in a fixed line, and monitor.sh
   gains a check for that line older than 24 h (F7).
6. Lapse: the Home is switched off like an ended pass. Remote and People stop;
   nothing is deleted. A lapsed plus Home is deleted after 90 days like an
   ended pass, with an email-free warning: the app shows the date.
   While lapsed (F6): `invites.mjs`, `links.mjs`, `people.mjs` and `svc.mjs`
   refuse new invites and links with 402 `plan_ended`; `press.mjs` answers an
   invited person "this home's plan has ended, tell the owner", not "offline".
7. The Chat ticket path (server.mjs:1090) asks `entitled(home)` for a plus
   Home, not `purchaseValid(token)`.
8. `GET /v1/homes/<id>` gains `payment_issue: true` while the plan is
   IN_GRACE_PERIOD or ON_HOLD (F4).
9. Operations (F7): `cli.mjs plans list | show <home> | extend <home> <days> |
   check <home>`; a setting `PLUS=off` that makes every plus request answer
   503 and skips the sweep (owners and founders untouched). Migration: new
   columns and the table are added in place, every row kept; rollback is
   `PLUS=off` or the previous image, since old code ignores the new table and
   treats kind `'plus'` as entitled forever (safe, generous).

**A gate must not lock because a card failed.** The grace period keeps Remote
and People on; the owner sees the payment message (below); installed gate
Homes run on a founder's pass with a set end (12 months), not on a
subscription.

## App

One entitlement, two ways to hold it. `proStatusProvider` answers `unlocked`
for an owned `zigdash_pro` or a valid `zigdash_plus`; the gates stay where
they are. `proKindProvider` (`owner`, `plus`, `none`) is read by the Plus
screen, the Settings row (owners keep seeing "Pro"), the payment card and
analytics. The foss build stays fully unlocked.

Billing channel (ProBilling.kt, PurchaseFlow.kt). The answer stays one string;
a new method `plan` answers `owner`, `month`, `year` or `none` (F9):
- `status` asks INAPP, then SUBS. **If the INAPP query fails the answer is
  `error`, never `locked`**: an owner must never be offered Plus because Play
  hiccuped (F9). Owner wins when both are held.
- `offer` returns the two base plans (price, period, trial days if this
  account is still eligible). The one-time offer and discount fields go.
- `buy` takes `month` or `year`. `token` returns the owner's token, else the
  subscription's.
- On resume, for a subscriber: `showInAppMessages(TRANSACTIONAL)`, Play's own
  "fix your payment" message (F4). The app cannot read grace from the
  `Purchase` object; for a Home on the relay the card "Your payment didn't go
  through. Fix it in Google Play" comes from `payment_issue`.

A lapsed subscriber must lose the local features (F3). Today `_ackedThisRun`
(pro.dart:196, 324, 483) stops every re-check once Play said unlocked, and
`proOwnedKey` opens Pro at start with no store answer. New rule:
- `owner`: unchanged, the cached flag is for good.
- `plus`: asked again on every resume and every 6 hours while open; the
  cached flag holds for at most 7 days without a store answer, then the app
  reads locked until Play answers. A wall tablet that stays open is covered by
  the 6-hour check.

Client kinds (F1): `founder.dart:39,65,86` turns every kind but `'founder'`
into null. `FounderStatus` learns `'plus'`, and the three screens that read it
(`remote_screen.dart:478`, `chat_linker.dart:311`, `people_route.dart:134`)
show an ended plan as "Your plan ended. Everything is kept until <date>" with
one button, "Get Plus".

Screens (one action per screen):
- The Plus screen: what you get, two buttons (month, year), and on the screen
  itself the price, the period, "7 days free, then 2.99 a month", "renews
  until you cancel", and the link "Manage in Google Play" (Play's subscription
  centre, required). The store rules are read again before it is drawn.
- An owner of today's Pro sees "You have everything, for good." No buttons.

Trials: new installs get only the store's 7-day trial. `pro_trial.dart` stops
offering and starting the local trial (the offer card and the heartbeat
start); a trial already running ends as promised, and its ending card says
"Keep it with Plus". The Devices-tab sale card and the one-time discount paths
are removed.

Never broken by a lapse: automations already made keep running on the hub and
stay editable; the 30 days of History data stay; only the 7/30-day views, the
wall extras, an automation past three, Remote and People ask for Plus.

Analytics: the `pro` event gains `plan` (`month`, `year`, `owner`), `trial`
(`store`), and the steps `lapsed` and `fixed`.

## Words (before the Play submission, not after) (F8, F10)

- lib/l10n, 13 languages: every key that names Pro as the thing on sale or
  promises one payment. Known: `proTitle`, `proAbout`, `proScreenIntro`,
  `proGet*`, `proRemoteFair`, `proOnce*`, `proBuy*`, `proRestore*`,
  `proSale*`, `proTrial*`, `founder*`, `remoteSeePro`, `autoCeiling*`,
  `chatRowNoPro`; the list is closed by a grep for "Pro" in app_en.arb at the
  start of stage 2 (about 92 lines).
- Play listing, 13 languages: the short description and lines 33 **and 47**
  of the full description.
- landing/: every page found by a grep for one payment, one-time, no monthly
  and no subscription, in all languages (gate, zigbee-shutter, gate-opener,
  wall-tablet, zigbee2mqtt-android, de and the rest).
- store/PRIVACY.md: the encrypted token and how long it is kept, the new `pro`
  properties, the price wording. Published before the release, as always.
- README.md line 80.

## Stages

0. **Store facts** (2 days): the product as a draft; licence-tester checks:
   deactivated one-time product still owned; the token on month to year and on
   resubscribe; what `subscriptionsv2` answers in trial, grace, hold and
   cancelled-but-paid; the longest grace period. Count the Homes of kind null
   on the relay.
1. **Verifier** (6 to 7 days): the server section with tests beside
   founders.test.mjs, each store state through the existing hooks, the CLI,
   monitor check, `PLUS=off`. Deployed before the app; old apps see no change.
2. **Android app** (7 to 9 days): channel, `proKindProvider`, the re-check
   rule, client kinds, the Plus screen, texts, tests; seen in the app with a
   licence tester on the internal track (buy, trial, cancel, payment decline
   with Play's test cards, month to year, reinstall, owner on a second phone).
3. **Words** (2 to 3 days).
4. **Release**: privacy policy, verifier deploy, Android at 100%, deactivate
   `zigdash_pro`, site deploy. Each with its own go.
5. **iOS** (7 to 8 days, own go) (F5): two products in one subscription group
   (`zigdash_plus_month`, `zigdash_plus_year`), StoreKit in ProBilling.swift
   with `RenewalInfo` for billing retry and grace; the server keeps the
   original transaction id and asks the App Store Server API in the same
   sweep (needs an in-app purchase key from the owner; free), so a refund is
   seen and a Home does not depend on its owner opening the app; Terms of Use
   and privacy links on the screen and in the App Store page (guideline
   3.1.2).

17 to 21 working days without iOS, 24 to 29 with it.

## Read

30 days after Android is live: Plus screens shown, trials started, trials
that became paid, still active after the first renewal, by plan. If fewer
than 3 people hold a paid Plus after 60 days, the price is asked again; the
server parts stay either way (they are what ends the lifetime promise).

## Accepted, on purpose

- A local 14-day trial already running can be reset by clearing the app's
  data, as today; it is no longer offered to new installs.
- A subscriber who goes offline keeps the local features for up to 7 days.
- The fallback cut date's local-only hole (above).
- iOS keeps selling one-time Pro until stage 5.

## Not in this plan

Web payments, family sharing, promo codes for Plus, a price change for people
already subscribed, an in-app plan switch.
