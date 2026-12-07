# Remote control: a second setup must not break the first

Rev 3, 2026-12-07. Plan only; nothing is built.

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

A third case, one purchase used in two houses, is different: the verifier
returns the first house's Home and renews its hub login (server.mjs:965).

Only the hub knows in the first two cases. It already says so: the Engine's state
carries `remote` whenever a Home is set (hub/src/engine.js:400, there since
the first relay Engine, 3.1.0), and the app already reads it
(lib/engine/engine_status.dart:81).

How often: 5 turn-ons by 5 people in the last 40 days. Rare today. It
matters because People (3.12) makes the cost a whole household's access,
and installed gates depend on it.

## What changes

### 1. Verifier (deploys alone, old apps unaffected)

The verifier is the only one that knows a purchase already has a Home,
so it decides when the question is asked.

- **Limit first.** In `POST /v1/homes`, count the phones before
  `renewHub`, inside the Home's lock. At the limit: 409, and nothing on
  the broker is touched. In the founder route the count sits next to the
  claim (before the lock), so a refusal does not use the code up.
- **`start_over`** (new, optional field; purchase route only), all inside
  the Home's lock:
  - `false`: if the purchase's Home has a phone, answer 409
    `home_in_use` and touch nothing. Otherwise as today.
  - `true`: the request is proof of the purchase, so it may clear the
    Home. Delete every phone (broker client with `settle`, then the
    row), drop the Home's People service key as turning Remote off does
    (svc.mjs `dropHome`), then `renewHub` and `newPhone`. A new key
    means exactly this, and it ends the dead end of a sole owner at five
    phones.
  - absent (old apps): exactly today's answer, apart from the limit
    order. No new refusal for them (iOS is on 3.8.8; an old app shows
    any non-200 as "refused").

Tests (relay/verifier/test, against the real broker as the suite runs):
a sixth setup answers 409 and the hub's old password still connects;
`start_over: false` on a Home with a phone answers 409 and the hub's old
password still connects; `start_over: true` at five phones answers 200,
leaves one phone, the removed logins are refused and the People service
key is gone; `start_over` of either value on a new Home is a plain
setup; a request without the field behaves as before; a founder's code
at the limit is not claimed.

### 2. App (next Android build after 3.12.0; iOS with its 3.12)

- **New page state `already`**, decided before the Pro check: no login
  on this phone, connected at home, and the hub heard now reports
  `remote` (connected or not). So it also shows to someone without Pro
  and hides the founder's code field. The page says, in one line: "This
  home already has remote control. On a phone that has it: Remote
  control → Add a phone." "Restore from a file" stays below, as on every
  off state.
  In `remoteStateOf` it sits after `on` and before `!sold`.
- **Start over** is a text button under it. It asks once: "Other phones
  lose remote control. People turns off." After yes the page is the
  usual off page for this phone (Turn on, See Pro, or the code field),
  and its setup sends `start_over: true`. The yes is kept for the visit
  to the page; a restart asks again.
- **The same question from the verifier.** A plain "Turn on" sends
  `start_over: false`. On 409 `home_in_use` (the purchase has a Home the
  hub did not report: a hub that lost its data, or a second house) the
  app asks the same question and, after yes, sends `true`.
- **No "Turn on" while the hub is unheard.** Where the page would be
  `ready` but the Engine looks paused (no fresh report), it shows the
  existing Automations button, which explains a paused Engine, instead
  of "Turn on". The code field waits the same way.
- A founder's code refused at the phone limit shows "refused", not
  "already used".
- `setUp` and `_redeem` save the login on the phone first, then send it
  to the hub. If that message is lost, the `on` page shows the hub
  offline and "Reconnect the hub" sends the saved key again
  (remote_setup.dart:315).
- `_setUpAgain` (the relay deleted the Home) also tells the hub "off"
  when at home, so the page does not land on `already` for a dead Home.
- Analytics: the page state `already` and the step `start_over`, both
  values of the existing Remote event. The policy text is checked at
  build time and published only with the owner's OK.

An old Engine needs nothing: the `remote` field is in every Engine that
can do remote control.

Tests (test/remote/remote_screen_test.dart, a new remote_setup test):
`already` shows no "Turn on", no "See Pro" and no code field, with and
without Pro; a paused Engine shows the Automations button and no "Turn
on" (the test at remote_screen_test.dart:296 changes with it); Start
over asks, and only "yes" leads to the off page and to `start_over:
true`; a plain "Turn on" sends `false`, and `home_in_use` asks the
question and sends nothing to the hub; the login is in the store before
the hub message goes out; `ready` with a fresh report and no `remote`
is as today.

Strings: four short ones, in the 13 languages.

### Not in this plan

- Getting the key back from the hub for a lone phone with no backup
  file. It needs a new Engine message and a new trust decision. Start
  over covers the case; People has to be turned on again. Revisit at the
  first support case.
- Waiting for the hub's "connected" before saying "ready".
- One purchase for two houses. The second house now gets the question
  instead of silently taking the first one's Home, but it is still one
  Home per purchase.
- A Home left behind on the relay when another purchase starts over on
  the same hub. Its presses fail; its owner's Turn off clears it.
- A phone that was started over keeps showing "on" until it is used
  from away. The same is true today for a removed phone.
- A reissued founder's code at five phones: the owner removes a phone
  first. Dead phones still count on that route.
- After the relay deleted a Home, a phone that was away lands on
  `already` at home. Start over is the way out.
- Apps before this build (and iOS until its 3.12) still set up twice
  without asking. The verifier's limit order protects their hub login.
- Refunds, the relay allowlist and the other review findings: separate
  plans.

## Order

1. Verifier change with its tests; scored; deployed with the owner's OK.
   Safe on its own.
2. App change with its tests, on the emulator with screenshots; scored;
   internal testing; one run with two real phones on the owner's hub (A
   on, B shows `already`, B joins by the code, A still works from away;
   then B starts over: A is refused from away, the phone list shows one
   phone, People is off);
   then production as 3.12.1.
3. 3.12.0 goes to 50% and 100% on its own dates. It does not wait: the
   fault is in every live version, and holding the rollout fixes nothing.

## Done when

- From this build on, a setup that would replace a Home's key cannot
  happen without the Start over question, whether the hub or the
  verifier is the one that knows.
- A refused setup leaves the hub's login untouched.
- After Start over the Home has one phone and no People service key.
- Verifier and app suites pass; the two-phone run passed.
