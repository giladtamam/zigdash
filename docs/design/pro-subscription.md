# ZigDash Plus: Pro becomes a subscription

Rev 2, 2026-12-20. Status: plan, nothing built. Base: main 5f9d513a.

## Why

Remote and People run on the owner's server (relay.zigdash.app, the verifier).
Pro is a one-time 7.99 EUR and promises them for life. The owner cannot promise
a lifetime service for one payment.

## Owner's decisions this plan is built on (2026-12-20)

1. **No one-time Pro is sold any more. Only Plus**, a subscription that holds
   everything Pro holds today: History for 7 and 30 days, the wall tablet
   extras, unlimited automations, Remote, People, Chat.
2. Monthly 2.99 EUR and a yearly price (24.99 proposed, D2).
3. Everyone who owns Pro today keeps everything, for good.
4. Start now.

## What is sold after this

| | Free | Plus (2.99/month or yearly) | Owners of today's Pro |
|---|---|---|---|
| Dashboards, devices, 3 automations, alerts, widgets | yes | yes | yes |
| History 7/30 days, wall tablet extras | | yes | yes |
| More than 3 automations | | yes | yes |
| Remote, People, Chat | | yes | yes |

Plus is the same set of features as Pro, so the app keeps **one** entitlement.

## The rule for "today's Pro"

Product id `zigdash_pro` means everything, forever, on every store. It is never
reinterpreted, and it stops being sold:

- Play: deactivated the day the new Android version is at 100%. Old builds then
  find no product; they already hide Pro in that case (`ProStatus.unavailable`).
- App Store: stays on sale until the iOS version with Plus ships (stage 5).
  Whoever buys it there until then is an owner of today's Pro. Accepted leak:
  iOS sold 0 Pro in the 30 days read on 2026-12-06.
- Between the new Android version going live and the deactivation, an old
  build can still sell `zigdash_pro`. Accepted: those buyers are owners too.

**Check before relying on it (stage 0):** with a licence tester who owns a
one-time test product, deactivate it and confirm `queryPurchasesAsync` still
returns it and `productsv2` still says PURCHASED. Public reports disagree and
Google's docs don't say. If owners stop reading as owned, the product is not
deactivated: it stays active, the new app never offers it, and old builds are
closed out with the existing in-app update prompt plus a cut date on the
server (a `zigdash_pro` bought after the date, by Play `purchaseCompletionTime`
or Apple `originalPurchaseDate`, is refused with 402 `needs_plus` and the
owner refunds it by hand). The cut date is 30 days after the new version is
live.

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

One entitlement, two ways to hold it. `proStatusProvider` answers `unlocked`
for an owned `zigdash_pro` **or** an active `zigdash_plus`; every gate in the
app stays where it is (history_sheet, wall_display, wall_display_sheet,
automations_screen, remote_screen, founder_ui, chat_linker, Settings). A new
`proKindProvider` (`owner`, `plus`, `none`) is read only by the Pro screen,
the payment card and analytics. The foss build stays fully unlocked.

Billing channel (ProBilling.kt, PurchaseFlow.kt), same contract:
- `status`: owned `zigdash_pro` first, then `zigdash_plus` (SUBS query). The
  answer words don't change; a subscription in grace answers `unlocked`, on
  hold or expired answers `locked`. A second key `plan` says `owner`, `month`
  or `year`.
- `offer`: the two base plans of `zigdash_plus` (price, period); the
  one-time offer and its discount fields go.
- `buy` takes `month` or `year`. `token` returns the owner's token if there is
  one, else the subscription's.
- Acknowledge rules in PurchaseFlow apply to the subscription as they are.

Screens (one action per screen):
- The Pro screen becomes the Plus screen: what you get, two buttons (month,
  year), the renewal sentence the stores require, "Manage in Google Play".
  "One payment, no subscription" and "every later feature at no extra cost"
  go.
- An owner of today's Pro sees: "You have everything, for good." No buttons.
- One card while Play reports a payment problem (see Lapse).

The 14-day trial stays as it is (History, wall, automations; local, no cost;
Remote stays out). Its ending card says "Keep it with Plus" with the monthly
price. The Devices-tab sale card and the one-time discount code paths are
removed (a one-time sale no longer exists).

Never broken by a lapse: automations already made keep running on the hub and
stay editable, and the 30 days of History data stay on the hub; only the
7/30-day views, the wall extras, adding an automation past three, Remote and
People ask for Plus again (the rule the trial already uses).

Analytics: the `pro` event keeps its steps and gains `plan` (`month`, `year`,
`owner`) and the steps `lapsed` and `fixed`. No new data kinds.

## Texts that promise one payment (must change with the release)

- lib/l10n: `proAbout`, `proScreenIntro`, `proGetFuture`, `proGetRemote`,
  `proRemoteFair`, `proOnce`, `proOnceIos`, `proBuy`, `proBuyPrice`,
  `proRestore*`, `proSale*`, `proTrialNoPayment`, `proTrialKeep`,
  `proTrialAfterEnd`, in 13 languages. The word "Pro" becomes "Plus"
  wherever it is the thing on sale; owners keep seeing "Pro".
- Play listing: the short description ("no monthly fee") and line 33 of the
  full description, in every listed language; App Store pages with stage 5.
- landing/: index.html lines 59, 94, 115 and their translations (6 files).
- README.md line 80; the privacy policy (GitHub).
- The store's subscription disclosure rules are read again before the Plus
  screen is drawn (price, period, renewal, how to cancel, on the screen
  itself).

## Stages

0. **Store facts, no code shipped** (2 days): create `zigdash_plus` (two base
   plans) in Play as a draft; licence tester checks:
   deactivated product still owned; token on month to year; token on
   resubscribe after expiry; what `subscriptionsv2` returns in grace and on
   hold (test subscriptions renew in minutes). Count Homes of kind null on
   the relay (the owners of today's Pro with Remote).
1. **Verifier** (4 days): the changes above with tests beside
   founders.test.mjs; fake store states through the existing hooks. Deployed
   before the app; old apps see no change.
2. **Android app** (5 days): billing channel, `proKindProvider`, the Plus
   screen, the payment card, texts in 13 languages, tests; seen in the app
   with a licence tester on the internal track.
3. **Words** (1 day): listing, site, README, privacy policy.
4. **Release**: verifier deploy, Android at 100%, then deactivate
   `zigdash_pro` on Play, site deploy. Each with its own go.
5. **iOS** (5 days, own go): a subscription group in App Store Connect,
   StoreKit in ProBilling.swift, apple.mjs reads `expiresDate`; renewal by the
   app presenting its newest signed transaction at start (no new key), with
   App Store Server Notifications as a later step if lapses are missed.

About 17 working days; 12 without iOS. It displaces the "first three paid gates" focus; the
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
- D3. (Closed 2026-12-20: no one-time Pro.)
- D4. A paid gate install includes Remote and People for 12 months (proposed),
  then 2.99 a month.
- D5. A free trial on Plus from the store (7 days, proposed: none at first, so
  the first read is clean).

## Not in this plan

Web payments, family sharing, promo codes for Plus, moving owners of today's
Pro to anything, a price change for people already subscribed.
