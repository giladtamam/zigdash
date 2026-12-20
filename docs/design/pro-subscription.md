# ZigDash Plus: Pro becomes a subscription

Rev 6.1, 2026-12-20. Status: plan, nothing built. Base: main 5f9d513a.
Scored by an independent reviewer: rev 2 = 5/10, rev 3 = 6/10, rev 4 = 7/10,
rev 5 = 8/10, rev 6 = 9/10 (its two findings, U1 and U2, are closed in 6.1).
Rev 6 closes the three findings on rev 5 (marked T1 to T3; S1
to S4 are rev 4's; R1 to R8 are rev
3's, F1 to F10 rev 2's).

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
- The app offers no switch between month and year in this version (F2). A
  subscriber's screen has one link, "Manage in Google Play". A resubscribe
  made there after a lapse gives a new token that the server cannot find from
  the old one (Play links new to old only), so **the owner opens the app once
  and the Home is back**; the ended screens say so. Accepted (R3). The same
  holds if Play's own screen ever lets someone change month to year there:
  Play ends the old token at once, the sweep switches the Home off, and it is
  back when the app is next opened (S2). The Plus screen says, beside the
  link: "After a change in Google Play, open ZigDash once." Play's
  server notifications (Pub/Sub) are the later step if this turns out to hurt;
  they are a new service and are not built now.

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
     pass listing.
   - the 90-day deletion of an ended Home covers both kinds (T3).
2. Table `plans(home, store, token_enc, linked, state, expires_at,
   checked_at)`. The raw Play token is kept encrypted with a key file named
   `PLAN_KEY_FILE` (own file, in the secrets copy and in `health check`),
   because Play must be asked again. `deleteHome` deletes the row (F1).
3. `planKey(store, token)` asks `purchases.subscriptionsv2.get`. A plan is
   **valid** when the line item is `zigdash_plus`, and the state is
   - ACTIVE or IN_GRACE_PERIOD, or
   - CANCELED with `expiryTime` still ahead (paid until then) (F2).
   ON_HOLD, PAUSED, EXPIRED, PENDING and a revoked purchase are not valid.
   Acknowledged, or bought less than 3 days ago. A free trial reads as ACTIVE.
   `expires_at` = `expiryTime` plus 3 days of slack for a store outage while
   the plan is valid; **the moment Play answers ON_HOLD, EXPIRED, PAUSED or
   revoked, `expires_at` is set to `min(expires_at, now)`**, with no slack
   (R7), as `passes revoke` does (server.mjs:1266). It is set once and never
   moved later by the following sweeps, so the 30-day hourly window, the
   "kept until" date and the 90-day deletion all count from the real end (T3).
4. Token change (F2). Play issues a new token on month to year (with
   `linkedPurchaseToken`) and on a resubscribe after expiry (unlinked).
   - Rebinding is one function used by both routes below: it writes the new
     token to `plans`, sets `homes.token_hash` and `expires_at`, and if the
     Home was switched off switches it on and tells the chat service, as the
     sweep does for a pass that is valid again (S2).
   - `POST /v1/homes` with a plus token whose `linkedPurchaseToken` is bound
     to a Home returns **that** Home (rebinds it), never a second one.
   - `POST /v1/homes/<id>/plan` (phone login, `{store, purchaseToken}`)
     rebinds the Home to a valid token no other Home holds. It accepts
     `zigdash_plus` and `zigdash_pro` (a founder or plus Home whose owner
     holds today's Pro becomes kind null and its `plans` row is deleted), so
     `/upgrade` becomes an alias of it and `FounderUpgrader` (founder.dart:160)
     keeps working (F6).
   - **One paired phone cannot take a Home over (T1).** While a plus Home is
     valid, `/plan` accepts only the token it already holds or one whose
     `linkedPurchaseToken` chain leads to it; any other Plus token is refused
     with 409 `home_has_plan`. An unlinked token is accepted only when the
     Home's plan has ended or is on hold. Before refusing, the server asks
     Play about the Home's stored token **now**: the 409 is given only if Play
     still says it is valid (503 if Play does not answer). Otherwise someone
     who resubscribed right after an expiry would be refused against the 3
     days of slack and switched off at the next sweep (U2).
   - **`/plan` never makes a Home worse (S1).** A Home of kind null (today's
     Pro) is never turned into plus or touched by a plus token: 409
     `home_is_owner`. A founder Home becomes plus or kind null only through
     the asked upgrade (the consent step `/upgrade` has today,
     founder.dart:154), never by the automatic post.
   - `POST /v1/homes` and `/plan` answer `{kind, expires_at}` (server.mjs:1014
     answers neither today), and the app stores them (R5).
   - The app posts `/plan` by itself **only for a Home whose stored kind is
     `plus` and that this phone itself bound with a Plus token before** (it
     keeps a last-sent token for the Home; a phone that joined by QR has none
     and never posts) (S1, T1), at every start and resume (S2: today the Home is read
     only on the Remote and Chat screens), when the phone holds a valid Plus
     and either its token differs from the one last sent for that Home, or
     `GET /v1/homes/<id>` says `ended` or `payment_issue` (a card fixed from
     Google's email keeps the same token, so nothing else would tell the
     server) (R3). At most once per resume, and no more than hourly when
     nothing changed.
5. Sweep (the existing hourly one): **every hour** for a plus Home in grace,
   on hold, or ended less than 30 days ago (so a card fixed outside the app
   brings the Home back within the hour, R3); once a day when `expires_at` is
   within 4 days; once a week for the rest. Play unreachable changes nothing.
   `health check` gains `plan_key` (the key file reads) and
   `last_plan_sweep_ok` (a time); monitor.sh alerts when that time is older
   than 24 h (its log window is only 6 minutes, so no log check) (F7, R8).
6. Lapse: the Home is switched off like an ended pass. Remote and People stop;
   nothing is deleted. A lapsed plus Home is deleted 90 days after its end
   like an ended pass (the deletion sweep, server.mjs:703-710, is one of the
   sites that become `founder || plus`), with an email-free warning: the app shows the date.
   While lapsed (F6, R6): `invites.mjs`, `links.mjs`, `people.mjs` and
   `svc.mjs` refuse new invites and links with 402 `plan_ended`. An invited
   person is told the truth on every path, as wire codes and not prose:
   `GET /v1/people/home` (gates.mjs:93) answers `plan_ended: true` instead of
   `offline: true`; `press.mjs` answers `why: 'plan_ended'`; a web link
   (links.mjs:245) shows an ended page. `people_client.dart:960`,
   `people_home_screen.dart:174` and `people_gate_tile.dart:153` learn
   `planEnded`: "This home's plan has ended. Tell the owner."
7. The Chat ticket path (server.mjs:1090) asks `entitled(home)` for a plus
   Home, not `purchaseValid(token)`.
8. `GET /v1/homes/<id>` gains `payment_issue: true` while the plan is
   IN_GRACE_PERIOD or ON_HOLD (F4).
9. Operations (F7): `cli.mjs plans list | show <home> | extend <home> <days> |
   check <home>`; `extend` writes `extend_until`, which the sweep respects and
   never overwrites (R7); a setting `PLUS=off` that makes every plus request answer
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

**iOS is not touched before stage 5 (R2).** The Dart billing code is shared by
both stores. Everything below is behind `proFlavor == 'play'`; the App Store
build keeps today's one-time offer, buy, Pro screen, sale card and local
trial exactly as they are until stage 5, and CI builds both flavors.

Billing channel (ProBilling.kt, PurchaseFlow.kt). The answer stays one string;
a new method `plan` answers `owner`, `plus` or `none` (F9). Play's `Purchase`
does not say which base plan was bought (R1): month or year is taken from the
buy tap for analytics, and from the server (`subscriptionsv2` offer details)
where a screen needs it.
- `status` asks INAPP, then SUBS. **If the INAPP query fails the answer is
  `error`, never `locked`**: an owner must never be offered Plus because Play
  hiccuped (F9). Owner wins when both are held.
- `offer` returns the two base plans (price, period, trial days if this
  account is still eligible). The one-time offer and discount fields go.
- `buy` takes `month` or `year`. `token` returns the owner's token, else the
  subscription's.
- On resume, for everyone who is not an owner: `showInAppMessages(
  TRANSACTIONAL)`, Play's own "fix your payment" message; Play shows nothing
  when there is nothing to fix. Not only for subscribers: a plan on hold is
  no longer listed by `queryPurchasesAsync`, so the app would read `none`
  exactly when the message is needed (F4, R4). The app cannot read grace from the
  `Purchase` object; for a Home on the relay the card "Your payment didn't go
  through. Fix it in Google Play" comes from `payment_issue`.

A lapsed subscriber must lose the local features (F3). Today `_ackedThisRun`
(pro.dart:196, 324, 483) stops every re-check once Play said unlocked, and
`proOwnedKey` opens Pro at start with no store answer. New rule:
- `owner`: unchanged, the cached flag is for good.
- `plus`: asked again on every resume and every 6 hours while open; the
  cached flag holds for at most 7 days without a store answer, then the app
  reads locked until Play answers. The 7 days are enforced inside
  `applyStatus`'s `error` branch too (pro.dart:431), so a wall tablet that
  stays open and offline also runs out (R7).
- A phone that has `pro_owned = '1'` from before this version and no stored
  kind is an `owner` (R7): nobody who bought Pro is ever re-asked. This is a
  **one-time migration at the first start of the new version, before any
  billing call** (T2); it writes kind `owner` and a "migrated" mark and never
  runs again.
- After the migration `pro_owned = '1'` is written only once `plan` answered
  `owner`. A subscriber is cached in a key of its own, `plus_seen_at` (a
  time), which is what the 7 days count from. `unlocked` with `plan` failed
  or unanswered opens the features for this run and stores nothing (T2).

Client kinds (F1): `founder.dart:39,65,86` turns every kind but `'founder'`
into null. `FounderStatus` learns `'plus'` as its **own** kind, not as a
founder (R5):
- **A plus Home is ended only when the server says so (U1).** `endedAt`
  (founder.dart:42-43) ends a Home when the phone's clock passes
  `expiresAt`; right for a pass with a fixed end, wrong for a plan that
  renews (its `expiresAt` is only this period plus 3 days, and the status is
  cached for 24 h, founder.dart:115-127). For kind `plus` only the server's
  `ended` and `deleted` answers count; `expiresAt` is used for nothing but the
  "kept until" date once ended. People, Chat and Remote all read this.
- "pass ends soon" and "Use Pro" prompts (`endsSoonAt`, remote_screen.dart:558,
  chat_screen.dart:646) stay founder only; a plus Home renews every month and
  must never show them.
- `remote_setup.dart` (175, 269, 284, 374) stores the `kind` and `expires_at`
  the server now answers, stops hardcoding `kind: null` after an upgrade, and
  `_noteRefusal` handles `plan_ended`.
- `chatTicket` sends no purchase token for a plus Home (the server asks
  `entitled`), and `chatRowStateOf` (chat_linker.dart:289-292, 310) lets a
  phone paired to an active plus Home in without a purchase of its own, as it
  does for a founder Home, so Chat works on a second phone (S3).
- `chat_api.dart:134` and `_noteEnd` handle `plan_ended` beside `pass_ended`;
  `remote_setup.dart:262` no longer assumes `'founder'` for an empty cache
  (it asks the server); `resumeFounderUpgrade` (founder_ui.dart:51) also runs
  for an ended plus Home whose owner now holds Plus or Pro (S3).
- Ended plan, on `remote_screen.dart:478`, `chat_linker.dart:311` and
  `people_route.dart:134`: "Your plan ended. Everything is kept until <date>"
  with one button, "Get Plus".
The list is closed by a grep for `FounderStatus` and `.founder` at the start
of stage 2.

Screens (one action per screen):
- The Plus screen: what you get, two buttons (month, year), and on the screen
  itself the price, the period, "7 days free, then 2.99 a month", "renews
  until you cancel", and the link "Manage in Google Play" (Play's subscription
  centre, required). The store rules are read again before it is drawn.
- An owner of today's Pro sees "You have everything, for good." No buttons.

Trials (Play build): new installs get only the store's 7-day trial. `pro_trial.dart` stops
offering and starting the local trial (the offer card and the heartbeat
start); a trial already running ends as promised, and its ending card says
"Keep it with Plus". The Devices-tab sale card and the one-time discount paths
are off in the Play build and removed with stage 5.

Never broken by a lapse: automations already made keep running on the hub and
stay editable; the 30 days of History data stay; only the 7/30-day views, the
wall extras, an automation past three, Remote and People ask for Plus.

Analytics: the `pro` event gains `plan` (`month`, `year`, `owner`), `trial`
(`store`), and the steps `lapsed` and `fixed`.

## Words (before the Play submission, not after) (F8, F10)

- lib/l10n, 13 languages. **The shared `pro*` keys are not rewritten before
  stage 5 (S4)**: the App Store build's Pro screen (pro_screen.dart:206-330)
  reads them while it still sells one-time Pro. The Play build gets new
  `plus*` keys and its own screen; the old keys are deleted with stage 5.
  Keys the Play build must stop showing or replace with a `plus*` twin: `proTitle`, `proAbout`, `proScreenIntro`,
  `proGet*`, `proRemoteFair`, `proOnce*`, `proBuy*`, `proRestore*`,
  `proSale*`, `proTrial*`, `founder*`, `remoteSeePro`, `autoCeiling*`,
  `chatRowNoPro`; the list is closed by a grep for "Pro" in app_en.arb at the
  start of stage 2 (about 92 lines).
- Play listing, 13 languages: the short description and lines 15, 24, 33 and
  47 of the full description (Pro by name, the 14-day trial, one payment).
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
   and recovery with Play's test cards, resubscribe from Google Play,
   reinstall, an owner on a second phone, Chat on a second phone of a plus
   Home, an invited person on a lapsed Home). The App Store flavor is built
   and its Pro screen checked unchanged.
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

- The local 14-day trial is no longer started by the new build; clearing the
  app's data there ends a running one. Only an old APK can still start one.
- After a resubscribe made in Google Play, the Home comes back when the owner
  opens the app once.
- A subscriber who goes offline keeps the local features for up to 7 days.
- The fallback cut date's local-only hole (above).
- iOS keeps selling one-time Pro until stage 5.

## Not in this plan

Web payments, family sharing, promo codes for Plus, a price change for people
already subscribed, an in-app plan switch.

## Appendix: wire contract (stage 1)

What the verifier answers once stage 1 is deployed. Everything an app before
Plus sends keeps its answer, with three additions it ignores: `kind` and
`expires_at` on `POST /v1/homes` and on `/upgrade`.

Server settings: `PLAY_PLUS_PRODUCT` (`zigdash_plus`), `PLAN_KEY_FILE` (32
random bytes in hex or base64, mode 600; without it every Plus request is
503 `plan key missing`, also with `VERIFY=fake`), `PLUS=off`.

### Bodies

`store` is `play` for Plus (the App Store has no Plus before stage 5: a Plus
token with `store: "apple"` is 402 `no_plan`). `product` says which product
`purchaseToken` is, so the server asks Play once:

- `"zigdash_plus"`: only the subscription is checked.
- `"zigdash_pro"`: only the one-time purchase is checked.
- left out (apps before Plus): Pro, exactly as before. A Plus token is never
  recognised without `product`.

### POST /v1/homes

`{store, purchaseToken, product?, start_over?}`, no login.
`start_over` works as it does today (`home_in_use`, `phone limit reached`).

- 200 `{homeId, hub, phone, kind, expires_at}`. `kind` is `null` (today's
  Pro), `"plus"` or `"founder"`; `expires_at` is a time in ms, `null` for
  kind null. With `payment_issue: true` when the plan is in its grace period.
- A Plus token already bound to a Home, or whose `linkedPurchaseToken` chain
  (up to 5 steps, each asked from Play) leads to a Home, answers **that**
  Home and binds it to the new token. Otherwise a new Home of kind `plus`.
- **This route renews the hub's login and adds a phone every time.** It is
  for pairing only. To tell the server about a changed token or a fixed
  payment, post `/plan`.
- 402 `{error: "no_plan", state?}`: `product` was `zigdash_plus` and Play
  knows no valid plan for the token. `state` when Play named one: `hold`,
  `paused`, `expired`, `pending`, `canceled`, `unacknowledged`, `other`.
- 402 `no Pro purchase`: as today (no `product`, or `zigdash_pro`).
- 409 `purchase_has_home`: the token's Home is no plus Home any more (it
  took a purchase of Pro); that purchase pairs it.
- 503 `plus_off` (`PLUS=off`), `plan key missing`, `Play did not answer`,
  `try again` (the Home changed while Play was asked). Nothing was changed;
  ask again later.

### POST /v1/homes/<id>/plan (and its alias /upgrade)

Phone login. `{store, purchaseToken, product?, upgrade?}`. At most 10 an hour
per Home (429 `too many attempts`); each one asks Play.

- 200 `{kind, expires_at}` (and `payment_issue: true` in grace). The Home is
  switched back on if it was off.
- With a **Pro** token (`product` left out or `zigdash_pro`): a founder or
  plus Home becomes kind null for good and its plan row is deleted; answer
  `{kind: null, expires_at: null}`. A kind-null Home given its own token
  again: the same answer. Refusals as today: 402 `no_purchase`, 409
  `purchase_has_home`, 400 `not a founder home` (a kind-null Home, another
  Pro purchase).
- With a **Plus** token (`product: "zigdash_plus"`):
  - 409 `home_is_owner`: the Home is kind null. Never changed by a Plus
    token; Play is not even asked.
  - 409 `home_is_founder`: a founder Home, on `/plan`, without
    `"upgrade": true`. The asked upgrade sends `upgrade: true` (or posts
    `/upgrade`, where it is implied); the automatic post never does. A
    founder Home that becomes plus keeps the days its pass still had: it
    stays on until the later of the two ends.
  - 402 `{error: "no_plan", state?}`: the token is no valid plan.
  - 409 `purchase_has_home`: the token, or the chain of tokens it replaced,
    belongs to another Home.
  - the token the Home already holds: 200, the plan is read again from Play
    (this is how a fixed card brings a Home back at once).
  - a token whose `linkedPurchaseToken` chain leads to the Home's token: 200,
    the Home is bound to it.
  - any other token: Play is asked about the Home's stored token **now**.
    Still valid: 409 `home_has_plan`. No longer valid (ended, on hold,
    unknown to Play): 200, the Home is bound to the new token.
  - 503 `plus_off`, `plan key missing`, `Play did not answer`, `try again`:
    nothing changed.
  - a token that is no valid plan and is the Home's own (now on hold, or
    over) is 402 `no_plan` too, and the Home ends with that answer, not at
    the next sweep.
- 401 `not a phone of this home`, 410 `deleted`, 400 `purchaseToken missing`.

### GET /v1/homes/<id>

Phone login. `{kind, expires_at, ended}` as today, and for a plus Home
`payment_issue: true` while Play says IN_GRACE_PERIOD or ON_HOLD (the field
is absent otherwise, never `false`). A Home on hold is `ended: true` **and**
`payment_issue: true`. For kind `plus`, `expires_at` is the end of the paid
period plus 3 days while the plan is valid, and the real end once `ended`;
"kept until" is `expires_at` + 90 days (the server deletes no earlier, and
only after Play confirmed the end within the last 8 days and the Home was
off for 7).

### An ended plus Home

`plan_ended` on the phone's routes where a founder Home answers `pass_ended`,
and on the People routes. (The chat service's internal `chat-acl` add keeps
answering 402 `pass_ended` for a plus Home too: the chat service reads that
word as final, and it is not changed in stage 1.)

| Route | Answer |
|---|---|
| `POST /v1/homes/<id>/hub`, `POST /v1/homes/<id>/phones` | 402 `plan_ended` |
| `POST /v1/homes/<id>/chat-ticket` with link topics | 402 `plan_ended` (without topics: a ticket, to list and remove links) |
| `POST /v1/people/invites`, `POST /v1/people/links` | 402 `plan_ended` |
| `POST /v1/people/owner`, `POST /v1/people/service`, `POST /v1/people/engine` | 402 `plan_ended` |
| `GET /v1/people/home` | the Home as `{home, name?, role, gates: [], plan_ended: true}` (no `offline`) |
| `POST /v1/people/press` | 200 `{why: "plan_ended"}` |
| `GET /v1/people/state` | 200 `{state: "unavailable"}`, as an offline Home |
| `GET /l/<token>`, `POST /l/<token>/press` | 402, a page "This home's plan has ended. Tell the owner."; no press is used |

Listing, revoking and removing (invites, links, members, the service key)
keep working. A plus Home's Chat ticket needs no `purchase_token` (one sent
is ignored), like a founder Home's.

### PLUS=off

Every request that carries `product: "zigdash_plus"` answers 503 `plus_off`.
Plus Homes stay exactly as they are and count as entitled (nothing lapses
while it is off); Pro tokens, kind-null Homes and founder Homes work as
always.

### Fake tokens (VERIFY=fake)

`test-pro-…` is a Pro purchase, as before. A Plus token is

    test-plus-<state>-<anything>[~<linked token>]

Everything after the first `~` is the `linkedPurchaseToken` (which may itself
carry a `~`, for a chain). `<state>`:

| `<state>` | Play's answer |
|---|---|
| `active` | ACTIVE, paid until 30 days from now (every time it is asked) |
| `grace` | IN_GRACE_PERIOD, until 3 days from now |
| `canceled` | CANCELED, paid until 10 days from now |
| `hold` | ON_HOLD |
| `paused` | PAUSED |
| `expired` | EXPIRED |
| `pending` | PENDING |
| `unacked` | ACTIVE, not acknowledged, bought 4 days ago (not valid) |
| `until<unix seconds>` | ACTIVE until that time, EXPIRED after it |
| `down` | Play does not answer (503) |

Any other token is no purchase. A token's state can be changed while the
server runs, as Play would change it, with the admin command (fake only, kept
in memory):

    node cli.mjs plans fake <token> <state>     # any state above; `clear` undoes it

Month to year is `test-plus-active-B~test-plus-active-A` after
`plans fake test-plus-active-A expired`. A resubscribe after an expiry is a
new token with no `~`.

### The owner's commands

    node cli.mjs plans list
    node cli.mjs plans show <home id>
    node cli.mjs plans extend <home id> <days>   # on until then whatever Play says, never earlier than a date it has; 0 takes it back
    node cli.mjs plans check <home id>           # asks Play now

`health check` gains `plus` (false with `PLUS=off`), `plan_key` and
`last_plan_sweep_ok` (ms; null with `PLUS=off`).
