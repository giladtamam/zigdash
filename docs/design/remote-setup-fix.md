# Remote control: a second setup must not break the first

Rev 1, 2026-12-07. Plan only; nothing is built.

## The problem

Turning on remote control a second time for a home replaces what the first
setup made, without a word:

1. `RemoteSetup.setUp` (lib/remote/remote_setup.dart:139) makes a new Home
   key each time (`RemoteSeal.newKey()`) and hands it to the Engine. Every
   phone paired before holds the old key and stops working from away.
2. The Engine turns People off when the key changes
   (hub/src/people.js:373). Everyone with access needs a new invite.
3. The verifier gives the hub a new login before it looks at the phone
   limit (relay/verifier/server.mjs:973, and :933 for a founder's code).
   At five phones the answer is 409, and the hub's login is already
   replaced: the hub drops off the relay until someone reconnects it.
4. After a new key the old phones still count towards the limit of five,
   though none of them can do anything.
5. `setUp` sends the key to the hub and only then saves it on the phone.
   If the app stops in between, the hub holds a key no phone has.

Who gets here: a phone with no saved login for the home, at home, with Pro
(`RemoteState.ready`). The same phone cannot do it twice: with a saved
login the page is `on` (remote_screen.dart:92). So it is

- a reinstall, a new phone, or a second device on the same store account
  (same purchase: the verifier sees the same Home), or
- another person's Pro, or one person's Play and Apple purchases
  (different purchase: the verifier sees a new Home and cannot know).

Only the hub knows in both cases. It already says so: the Engine's state
carries `remote` whenever a Home is set (hub/src/engine.js:400, there since
the first relay Engine, 3.1.0), and the app already reads it
(lib/engine/engine_status.dart:81).

How often: 5 turn-ons by 5 people in the last 40 days. Rare today. It
matters because People (3.12) makes the cost a whole household's access,
and installed gates depend on it.

## What changes

### 1. Verifier (deploys alone, old apps unaffected)

- **Limit first.** In both `POST /v1/homes` routes, count the phones
  before `renewHub`. At the limit: 409, and nothing on the broker is
  touched.
- **`start_over: true`** (new, optional field; purchase route only). The
  request is proof of the purchase, so it may clear the Home: inside the
  Home's lock, delete every phone of the Home (broker client and row),
  then `renewHub` and `newPhone` as today. This is what a new key means
  anyway, and it ends the dead end of a sole owner at five phones.
- Without the field the answer is exactly today's, apart from the limit
  order. No new refusal for old apps (iOS is on 3.8.8; an old app shows
  any non-200 as "refused").
- The founder route gets the limit order only. A reissued code is already
  the owner's start-over, run by hand.

Tests (relay/verifier/test/verifier.test.mjs): a sixth setup answers 409
and no `setClientPassword` reached the broker; `start_over` at five phones
answers 200, leaves one phone, and the removed logins are refused; a
request without the field behaves as before; the founder retry at the
limit leaves the hub login alone.

### 2. App (next Android build after 3.12.0; iOS with its 3.12)

- **New page state `already`**: `ready`, and the hub heard now reports
  `remote` (connected or not). The page shows one line, "This home
  already has remote control", and one button: **Add this phone**. It
  opens a short sheet: on a phone that has it, Remote control → Add a
  phone, then scan here. The existing "Restore from a file" button stays
  below, as on every off state.
- **Start over** is a text button under it. It asks once: "Other phones
  lose remote control. People need new invites." Then it runs `setUp`
  with `start_over: true`.
- `ready` without a Home on the hub is unchanged: "Turn on remote
  control".
- The founder's code field follows the same rule: in `already` it is
  behind Start over.
- `setUp` and `_redeem` save the login on the phone first, then send it to
  the hub. A lost message is already recoverable: the `on` page shows the
  hub offline and "Reconnect the hub", which sends the saved key again
  (remote_setup.dart:315).
- One analytics value: `RemoteStep.startOver`. No new event name. The
  policy text is checked at build time and published only with the
  owner's OK.

An old Engine needs nothing: the `remote` field is in every Engine that
can do remote control. If the hub is not heard (Engine paused or silent)
the page is not `ready` in the first place.

Tests (test/remote/remote_screen_test.dart, a new remote_setup test):
`already` shows no "Turn on" button; Start over asks, and only "yes"
calls the relay with `start_over`; the login is in the store before the
hub message goes out; `ready` with no `remote` in the report is as today.

Strings: three short ones, in the 13 languages.

### Not in this plan

- Getting the key back from the hub for a lone phone with no backup file.
  It needs a new Engine message and a new trust decision. Start over
  covers the case at the cost of new invites. Revisit at the first support
  case.
- Waiting for the hub's "connected" before saying "ready". The `on` page
  already shows the hub's state and the way to fix it.
- Refunds, the relay allowlist and the other review findings: separate
  plans.

## Order

1. Verifier change with its tests; scored; deployed with the owner's OK.
   Safe on its own.
2. App change with its tests, on the emulator with screenshots; scored;
   internal testing; then production as 3.12.1.
3. 3.12.0 goes to 50% and 100% on its own dates. It does not wait: the
   fault is in every live version, and holding the rollout fixes nothing.

## Done when

- A second setup cannot happen without the Start over question.
- A refused setup leaves the hub's login untouched.
- After Start over the Home has one phone.
- Verifier and app suites pass; the emulator shows `already` on a home
  whose hub has remote control and whose phone has no login.
