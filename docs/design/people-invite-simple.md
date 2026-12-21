# People: invite → accept → done

Status: plan, rev 3.6.2 (2026-12-17), APPROVED, and BUILT the same day on
`feat/people-invite-simple`. Owner, 2026-12-17: "Go with recomendation". So
D1 is yes, D3 is yes, and all of Part A is built in the plan's order: A6,
A4 and A1 first, then A2, A3 and A5. The built work scored 9/10 on both
sides; "As built" below lists where it differs from this plan. Push, deploy
and release each need their own go.

Scoring history:
- **Rev 1 scored 7/10** (independent review). It found these problems:
  - A3 hooked the wrong save: the input check is sent at step 2, before the
    sensor step.
  - The hub never republishes People's state after a gate change, so the
    app's local answer that A2 and A3 relied on can be stale.
  - A4 sat in the wrong place.
  - A1 missed the sign-in screen's waiting step, and its polls would blink.
  - Two claims about load were wrong, and so were several numbers in
    Part B.
- **Rev 2 fixes all of them, with one exception.** The review asked for
  "Cancel sends nothing" on the input check. That would let an OPEN outlive
  a step-by-step answer, which the setup forbids for safety. So the input
  check tells the owner instead (A3).
- **Rev 2 scored 8/10** (a new independent review). It had no blockers,
  and it agreed with the refusal above. It found these problems:
  - A3's Cancel couldn't be built in `gate_setup_entry.dart` alone, and
    A3's "old" gate wasn't defined.
  - A4 left four cases unstated: a throw while republishing, a throw after
    the maps swap, People off, and re-entry.
  - A6 didn't cover SMS invites.
  - A2 could stop wrongly for up to 2 s after a setup.
  - A1's poll on the sign-in screen would go through its busy path.
  - It also had five small corrections.
- **Rev 3 folds all of them in.** It scored 8.5/10 with no blockers.
- **Rev 3.1 folds in that review's four should-fixes:**
  - A2 keeps stopping on a live local None;
  - A3 keeps the People state alive, gives the hook a result type, and
    adds a port getter;
  - A4's nested calls only run the base;
  - A6 states the one-contact assumption.

  It also takes the nits: the shared fixture moves to `test/fixtures/` and
  holds cases, other offline Homes in A1's cost, and lost confirmations.
- **Rev 3.1 scored 8.5/10** with no blockers. One should-fix was left: A4's
  depth counter must come back down in a `finally`.
- **Rev 3.2 adds that, with a test.** It also takes the nits:
  - the PIN case carries R0 → R1;
  - the hook's `cancelled` is mapped to `GateSetupError.cancelled`;
  - Buttons asks before the PIN;
  - A2's whole check takes at most 8 s;
  - one line reference is corrected.
- **Rev 3.2 scored 8.5/10** with no blockers. Its edits had made two
  contradictions: a test that expected a republish step 5 rules out, and
  an 8 s cap that let a stale Can through.
- **Rev 3.3 fixes both:**
  - the test now expects a push but no republish;
  - a cap that runs out during the re-ask keeps the first (empty) answer;
  - the Buttons retry skips the hook;
  - `GateSetupError.cancelled` is for the sensor step only;
  - the line references are corrected.
- **Rev 3.3 scored 9/10** (no blockers, no should-fixes). Rev 3.4 takes its
  nits with no design change:
  - two more "What's left" lines for A2;
  - the Buttons Add path's Cancel goes back to the list;
  - step 5's wording;
  - line references.
- **Rev 3.5** (after the 9/10, before showing the owner):
  - The "closes by itself" tie to the rev turned out to be on purpose for
    setups (#39). A4 now keeps it for every setup step, and fixes only the
    renames, put-rights and Buttons saves.
  - A3 speaks on any setup mark of a confirmed gate with a sensor.
  - A3's texts are listed.
  - Effort is about 10 evenings.
  - A3 ships with or after A4.
- **Rev 3.5 scored 8.5/10**: the setup flag was per commit, so a setup of
  one gate could drop another gate's confirmation when that gate's rename
  was pending.
- **Rev 3.6 fixes it:**
  - `gatesMark` passes the marked gate, and only that gate is refused the
    carry;
  - the A4 tests no longer let the setup rule hide the field rule;
  - "Save anyway" reuses `connSaveAnyway`;
  - Risks names the same-answer setup ask.
- **Rev 3.6 scored 9/10** (no blockers, no should-fixes). Rev 3.6.1 takes
  its nits:
  - a line reference;
  - the `input` test goes OPEN → step;
  - the marked gates are kept in a set cleared with the depth counter, so
    a nested mark could never carry.
- **Rev 3.6.2** (facts only, no design change):
  - the day was replayed from the hub copy read that day: the sensor was
    taken off a confirmed gate after the accept;
  - the rename and Buttons part of A4 became owner decision D3.

**Parts.**
- **Part A** is a batch of fixes to today's invite and gate flows (app,
  Engine, verifier). Each step can ship on its own, except A3, which ships
  with or after A4 (it needs A4's Engine version and the shared cases).
- **Part B** is design only, for a building of about 100 invitees. It is not
  built, and it is gated like the buildings plan: committees say yes first.

## As built (2026-12-17)

All of Part A is built on `feat/people-invite-simple`. Independent reviews
scored the app side 9/10 (one round of fixes, from 8) and the server side
9/10 (three rounds, from 8.5). Later commits only add tests the reviews
asked for. Where the build differs from the plan:

**A6 (verifier).**
- The phone is let in only when the person has no number, as well as the
  invite going to an email address. The plan left that for the day a person
  has two contacts; it costs nothing now. Today the two checks can't be told
  apart in a test.
- Accepting by link refuses an invite whose sender no longer owns the
  Home, as the join at sign-in already did. A member's old, used link still
  opens their Home after that; only a new join is refused.

**A4 (Engine 3.17.0).**
- A confirmation stays only while it holds. After each gate change it
  moves with a rename, a put-right or a Buttons save, as planned. Otherwise
  it is deleted: the gate removed, new, set up again, changed, or at a rev
  it no longer has.
- A start with no gates file (such as after a PIN reset) adopts the
  broker's copies. As built:
  - every confirmation goes at that adopt, saved and told;
  - at start, each confirmed rev counts as seen for its gate, so every
    later rev comes above it, even when the save that drops a confirmation
    fails;
  - revs too big to count from are left out.
- People's own reads before a gate commit can no longer stop the commit.
  If they fail, the state and the list are sent again after it.

**A3 (app).**
- The sensor step asks before it starts saving, so no progress bar runs
  under the question. `GateSetupError.cancelled` isn't needed and isn't
  added.
- The "no longer opens" line shows over the next step, instead of being
  awaited inside the input step.
- Once the People line was shown or Save anyway answered, nothing more is
  asked in that run. Without this, a save sent back through the PIN step,
  or an older Engine that still lists the gate, asked twice.

**A1 (app).** A Check again or a pull that isn't answered says so under the
pending line. The screen's own asks still say nothing.

**A5 (app).** The gear also shows when the device is known and nothing else
is in it; then it holds only this row. The sheet scrolls, because at text
size 2 it overflowed.

**A2 (app).** As planned.

**Shipping.** One PR holds all of Part A. After the merge: the verifier
deploy (A6) from main, then app release 3.17.0 with Engine 3.17.0 (A1 to
A5). Before the release, Engine 3.17.0 runs sealed on copies of a real
3.16.x People file and gates file.

**Left open (reviewers' nits, none blocking):**
- Server:
  - the `email:` check has no test of its own (above);
  - a member who still holds an open invite to their own Home (possible
    only after an ownership move) gets a waiting phone let in when they
    accept it;
  - no test for a late adopt whose save fails, or for an adopt with People
    off;
  - an adopt doesn't push the gates list to the verifier.
- App:
  - a failed Check again on the no-gate line stops the screen's own checks;
  - the poll stops after 40 asks, not after exactly 10 minutes;
  - the Buttons save's `asked` parameter is unused, and the `_inviting`
    guard is redundant.

The owner's words (2026-12-17), after inviting a family member:
- "all the invite flow is complicated and very hard should be very simple,
  invite => accept => done";
- then: "also multi invite, think about a building with 100 invites".

## What happened (2026-12-17)

One invitee, on a tablet, hit three stops in a row.

1. **The tablet waited for the owner's approval after accepting.**
   - The cause, read on the verifier: the invited address had deleted its
     ZigDash account four minutes before the invite was sent.
   - A contact deleted in the last 30 days never gets an approved "first
     phone" (signin.mjs:489-492, people.mjs `deletedLately`, from the P7
     security review, #52).
   - A brand-new address is approved at once today. The wait was this
     hold, not the normal path.
2. **The waiting screen didn't move on after the owner approved.**
   `people_home_screen.dart` asks again only when it opens or is pulled
   down. There is no button and no check on resume.
3. **Then "No gate is ready yet".**
   - The gate was People's when the invite went out: step-by-step, with a
     sensor and the owner's "closes by itself". The 3.14.2 stop at Invite
     rightly let the invite through.
   - About ten minutes after the accept, the gate setup took its sensor
     off (the hub's copy: rev 25, step-by-step, no sensor). The owner was
     trying "Press with one tap", which exists only for that kind.
   - People can never take that kind (hub `people.js` `peopleCan`: an OPEN
     input, or a sensor plus "closes by itself"). Nothing warned that the
     change took the gate away from People.
   - Hub bug 2 below was visible that day. After the change, the hub's
     retained People state still listed the gate as confirmed.

Also that day, the owner looked for "Add to a dashboard" on the gate's
page. It isn't there.

### Found while reading: two hub bugs

1. **A rename takes a gate away from People.**
   - The hub keeps the owner's "closes by itself" answer as the gate's rev
     at that moment (`people.js` `autoClose`: key → rev). People may take
     the gate only while the rev stays the same (`people.js:646-648`).
   - **That tie is on purpose for setups.** People P2's review (#39) bound
     the answer to the rev so that "a gate set up again or changed needs
     the owner's confirmation again" (`people.js:620-621`). This plan keeps
     that for every setup step.
   - **But three things set a new rev that are not a setup, and change
     nothing that matters for safety:**
     - a rename in Zigbee2MQTT (`gates.js:546-557`);
     - both put-right paths for the retained copy (`gates.js:668-688`);
     - a Buttons save, which sends the same input and sensor
       (`gate_buttons_screen.dart:106`).

     This plan's view: none of them changes how the gate closes, so they
     shouldn't lose the answer.
     - The put-right bumps change nothing at all.
     - Renames and Buttons saves are the owner's call (D3). The hub's
       comment says "set up again or changed", and Buttons came after that
       review.
   - The new test at the end of `hub/test/people.test.js` (`todo`) shows the
     rename case. After a rename the gate is named right, but `people` is
     false. The file still passes: 79 pass, 1 todo.
2. **People's retained state goes stale after a gate change.**
   - `zigdash/people/state` lists the confirmations that hold
     (`people.js:659`). It is republished only from `people.js:351, 451,
     553, 568, 626`, never after a gate commit (the wrapper at
     `people.js:459-464` only pushes the gate list to the verifier).
   - After a rename it still lists the gate, while the hub's own
     `peopleGates()` says `people: false`.
   - The app's `peopleCanTake` (`people_screen.dart:72-74`) reads that list.
     So the owner's People screen can say a gate is shared when it isn't,
     and the 3.14.2 stop at Invite then lets the invite through.

## The goal

**Invite → accept → done.**

- **The owner** sends one invite and has nothing to approve after it.
- **The invitee** taps the link, signs in with the emailed code, and sees
  the gate.
- **When something still has to happen** (a gate not ready, a phone
  waiting), the screen moves on by itself once it's done.

**What stays:** the People safety rule. A gate People open must be OPEN
input, or have a sensor and close by itself. This plan doesn't touch that
rule, gates per person, or other devices.

## Part A: the fixes

Ordered by how many people each one helps.

### A1. Waiting screens check by itself (app)

This helps every wait: approval, a gate not ready. That includes an
existing member's new phone, which can't be invited again (409 member) and
so always waits for the owner.

**Two screens wait.**
- **`PeopleHomeScreen`** (`people_home_screen.dart`): its `pending` and
  no-gate-ready lines, and the failed line.
- **The sign-in screen's waiting step** (`people_invite_screen.dart`
  `_Step.waiting`, :434-441). This is where a phone that is pending
  everywhere starts (`lib/core/router/app_router.dart:87-91`). It already
  has a button and a check on resume, but no polling.

**One small shared poller (new file `people_wait_poll.dart`) gives both:**
- **On resume:** a refresh. `PeopleHomeScreen` gets a lifecycle observer,
  as the invite screen has (:142-145).
- **While a waiting line shows** (pending or no gate ready, on screen, app
  in the foreground): a refresh every 15 s. This lasts at most 10 minutes
  from when the line first showed. It stops once gates show or the screen
  goes.
- **Silent polls.** A poll calls the provider's refresh without the
  spinner, so the line and the button never blink. Only a pull or the
  button shows the spinner (today's `_refreshing`, `people_home_screen.dart`
  :66, :112-113).
- **On the sign-in screen,** the poll calls a variant of `_openHomes` that
  skips `_run` (`people_invite_screen.dart:148-156`). It doesn't set
  `_busy`, doesn't clear `_error`, and doesn't disable the button. A poll
  never replaces an error that is showing; it only moves the screen on
  when the answer is a Home to open.
- **"Check again"** under the waiting lines and the failed line on
  `PeopleHomeScreen`. It uses the text the sign-in screen's waiting step
  already has (`peopleBrokerCheckAgain`), so there is nothing new to
  translate. Its key is `people-home-check`, and it is disabled while a
  refresh runs.
- **No polling while the Home is offline.** The verifier pings an away hub
  on every ask and waits up to 5 s (`gates.mjs:46-50`). Offline gets
  resume and the button only.

**Cost.** At most 40 `GET /v1/people/home` calls per waiting screen in
those 10 minutes, about 4 a minute. The verifier's limit is 30 signed
requests a minute per phone (`people.mjs:64` `PHONE_PER_MINUTE`).
- For a Home that answers, the verifier pings it at most once a minute
  (`PONG_FRESH_MS`).
- `/home` asks for all of the person's Homes at once (`gates.mjs:86`). So
  a poll also pings any other Home of theirs that is offline: at most 40
  pings in the 10 minutes, each a wait of up to 5 s on the verifier.

**Tests (widget):**
- resume refreshes;
- while pending or no gate ready, a silent refresh comes every 15 s (no
  spinner) and stops after 10 minutes;
- no polling while offline or while gates show;
- the button refreshes and is disabled during a refresh;
- the sign-in waiting step polls the same way;
- an answer that lands after the screen is gone changes nothing.

### A2. Invite asks the verifier at the tap, at home and away (app)

**Today.** `peopleShare` (`people_screen.dart:131`) decides from the hub's
retained topics. It says "not known" away from home, and then Invite goes
ahead. At home it can be wrong, because of hub bug 2 above.

**Change: one rule, at home and away.** At Invite's tap, in this order:

1. **A known local None stops at once.** At home, when `peopleShare` says
   `PeopleShareNone`, Invite stops with its form (Ask, SetUp or None), as
   3.14.2 does today. A local None is live. Hub bug 2 only ever makes a
   false Can, never a false None.
2. **Otherwise the app refreshes `GET /v1/people/home`.** The button shows
   it's busy.
   - The whole check takes **at most 8 s**, the re-ask below included. An
     owner's other offline Home can make each `/home` take up to 5 s
     (`gates.mjs:48, :86`), so the 8 s can run out:
     - before the first answer: the local answer decides, as in "No
       answer" below;
     - during the re-ask: the first answer (empty) stands, and Invite
       stops.
   - The verifier answered for this Home (not offline, not pending) with
     an empty `gates` list: stop with `PeopleNoGateNone()` ("No gate can
     be shared yet.").
   - It answered with a list that isn't empty: go.
   - **No answer for this Home** (failed, timed out, offline, pending): the
     local answer as today. "Not known" means go.
- **The verifier says empty, but the live local answer says Can:** ask the
  verifier once more after 2 s before stopping. The hub can hold a second
  push for up to 2 s (`people.js:753-766`). Only if it is still empty,
  stop.
- **What's left:** a push the hub dropped while its remote link was down
  (`people.js:717`) can leave the verifier's cached list up to a minute old.
  A push doesn't refresh the cached pong's age (`svc.mjs:395-396`), and
  the verifier pings again once the pong is over 60 s old. For that
  minute:
  - Invite may wrongly say "No gate can be shared yet". A later tap works.
  - Or, away from home only, Invite may wrongly go ahead. At home, rule 1
    catches that.
- **An owner with another Home offline.** Each `/home` waits up to 5 s for
  that Home (`svc.mjs:56`, `gates.mjs:86`), so the re-ask can't finish
  within the 8 s, and a fresh empty answer always stops. That's the safe
  side, and a later tap works.
- **On an Engine older than A4** with a stale local Can:
  - when the verifier answers empty, the stop says "No gate can be shared
    yet." with nothing to tap;
  - when the verifier doesn't answer, Invite goes ahead, as today.

  Both are rare, because the app updates the Engine at home.

The verifier's list is the hub's live `peopleGates()`. It comes from a pong
at most a minute old, and the hub pushes it unasked after a change
(`people.js:459-464`). So it beats a stale local "Can" from an Engine that
doesn't republish yet.

Only this tap's answer counts. `peopleHomesProvider` starts from the kept
list (`people_homes.dart:122-135`), and the decision never reads that list.

**No refusal in `invite()` on the server.** Today's apps show "That didn't
work. Try again." for an error they don't know (`people_client.dart`
`invite()` maps it to `PeopleInvited.refused`).

**Tests (the pure decision function, then a widget test of the tap):**
- a known local None stops without asking the verifier;
- the verifier's list is empty: stop, after one more ask 2 s later when
  the local answer is Can;
- the 8 s run out during that re-ask: stop;
- the 8 s run out before the first answer: the local answer;
- it isn't empty: go (unless rule 1 stopped first);
- offline, failed or timed out: the local answer;
- the kept list alone never decides.

### A3. The setup says when a gate stops being People's (app)

**Where.** A hook, not a port wrapper. `_GateSetupOpening` is typed to
`MqttGateSetupPort` (it disposes it and reads `gateRev`), so wrapping the
port would mean copying its whole interface.
- `openGateSetup` and `openGateButtons` (`gate_setup_entry.dart`) hold the
  `ProviderContainer` and the navigator. They build a `beforeMark` hook and
  pass it to `GateSetupScreen` and `GateButtonsScreen`.
- The hook runs before each of the four places that send a mark. Nothing
  else in `lib/` sends one:
  - `_markStep` (`gate_setup_screen.dart:307`);
  - `_markInput` (:325-336);
  - the sensor step's `onSave` (:440);
  - the Buttons save (`gate_buttons_screen.dart:106`), once per save (see
    "Buttons asks once" below).
- **The hook's result**, from the new pure `gate_people_guard.dart`, is
  one of three:
  - `proceed`: send, say nothing;
  - `cancelled`: don't send;
  - `tellAfter(line)`: send, then show the line.

  `_markInput` only ever gets `proceed` or `tellAfter`; the sensor save and
  Buttons get `proceed` or a question whose Cancel becomes `cancelled`. The
  hook's result is its own type.
- **Files changed:** `gate_setup_entry.dart`, `gate_setup_screen.dart`,
  `gate_buttons_screen.dart`, `gate_setup_port.dart` (one getter, below),
  and the new `gate_people_guard.dart`.
- **Buttons asks once, and first.**
  - The hook runs once, at the start of the save, before both PIN paths:
    the ask when the Home has a PIN (`gate_buttons_screen.dart:98-101`), and
    the save calling itself again after a PIN it hadn't heard of
    (:114-119).
  - That retry passes a parameter that skips the hook.
  - So Cancel costs no PIN, and "Save anyway" is never asked twice.
  - On Cancel, `_save` returns false before any mark (it returns a bool).
    The Add path then goes back to the list, as it does today after a
    cancelled PIN (`gate_buttons_screen.dart:303-310`): no button added,
    no error.

**A new `GateSetupError.cancelled`** (the enum at
`gate_setup_screen.dart:30`), for the sensor step only.
- The sensor step's `onSave` (:440) returns it, without sending, when the
  hook's answer is `cancelled`.
- The sensor step then stays where it is, saying nothing. Today it treats
  null as saved and pops (:1394-1397), and shows anything else as an error,
  so it gets a `cancelled` case.
- `_markStep` and `_markInput` never get `cancelled`, and Buttons doesn't
  need the enum (above).

**What the hook reads.**
- **The old gate:** the port's live copy of this gate, read just before
  each mark, not `existing`.
  - The copy is private today (`_gateCopy`); only `gateRev` and `isGate`
    are public (`gate_setup_port.dart:160, 171, 219`). A new public getter,
    `gateNow`, returns it parsed.
  - So once `_markInput` has stored step-by-step, the sensor save compares
    against step-by-step and doesn't ask again.
- **The hub's People state** for the connection (`peopleStateProvider`).
  - It is an `autoDispose` stream (`people_hub.dart:369`), so a bare read
    from `gate_setup_entry.dart` would only see "loading". Today it works
    by accident, through the gate page's People row
    (`people_gate_row.dart:27-32`).
  - So `openGateSetup` and `openGateButtons` keep it alive with
    `container.listen(peopleStateProvider(id))` for the route's life, and
    close the listener on pop.
  - While it has no value yet, the hook stays silent and the mark goes.
  - Away, the state doesn't cross the relay (`people_hub.dart:365-368`),
    so the hook is silent away from home.
- **The Engine's own version:** `report.version`
  (`lib/engine/engine_status.dart` ~:287), not the "too old" check, which
  is about Zigbee2MQTT.
- **`peopleKeepsConfirmationFrom`:** a new constant, the first Engine
  version with A4. The app already updates an outdated Engine silently at
  home (`lib/engine/engine_providers.dart:403-405`), so the older-Engine
  rule is rare. It stays, with one test.

**When it speaks.** People is on, the gate is People's now
(`peopleCanTake(old, state)`), and it won't be after this mark. "Won't be"
means:
- the new input isn't OPEN;
- and one of these holds:
  - there's no sensor;
  - this mark is a setup step (A4 never carries those);
  - the Engine predates `peopleKeepsConfirmationFrom`;
  - a field outside A4's "may differ" list changes.

So on a confirmed gate with a sensor, a setup run that sends a mark says
so. The owner confirms "closes by itself" again on the People screen, as
today. A Buttons save on an A4 Engine stays quiet.

**One set of cases on both sides.** The rule lives in one fixture,
`test/fixtures/people_carry.json`, next to the existing shared
`gate_contract.json` (`gates.test.js:2415` reads that one). Both CI jobs
check out the whole repo and run from the root.
- The fixture holds cases, not just field names: an old gate, a new gate,
  whether the change is a setup step, and whether the confirmation
  carries.
- The hub test runs A4's carry decision on each case, and the Dart test
  runs the guard's carry function (the guard speaks when the input isn't
  OPEN and the confirmation won't carry).
- So a new hub field the Dart guard doesn't model fails a case.

**What it says.**
- **The input check's answer (`_markInput`) is always sent.** The setup's
  rule is that an OPEN never outlives a step-by-step answer (:322-324,
  §3.2); the gate really toggles. After it's stored, one line with one
  button: "{gate} no longer opens for People." / "OK".
- **The sensor step's save and the Buttons save ask first:** "{gate} will
  stop opening for People." with "Save anyway" and "Cancel". Cancel sends
  nothing.
- **`_markStep`** (a new gate's test press) passes through. A new gate isn't
  People's, so the guard never speaks there.

**New texts** (`lib/l10n/app_*.arb`, all 13 languages; AI translations are
fine):

| Key | English | Hebrew |
|---|---|---|
| `gatePeopleStopped` | "{gate} no longer opens for People." | "{gate} כבר לא נפתח דרך People." |
| `gatePeopleWillStop` | "{gate} will stop opening for People." | "{gate} יפסיק להיפתח דרך People." |


"Save anyway" reuses `connSaveAnyway` (same words in English and Hebrew),
and "OK" and "Cancel" are the existing ones. "People" stays as the feature's
name in Hebrew too, as `peopleTitle` does.

That day's change took the sensor off a confirmed gate, so A3 would have
asked at the sensor save. A change from OPEN to step-by-step shows the
line instead.

**Tests (widget):**
- the guided presses return step on an OPEN People gate: the mark is sent,
  then the line shows;
- a confirmed gate with a sensor that loses its sensor asks. Cancel sends
  nothing, and the screen stays with no error;
- after `_markInput` stored step-by-step, the sensor save doesn't ask
  again;
- a Buttons-only save doesn't ask on an A4 Engine, and asks on an older
  one;
- a setup run on a confirmed gate with a sensor, same answers: the sensor
  save asks (a setup step never carries);
- with People off, before the People state arrives, or for a gate that
  isn't People's, nothing shows;
- opened with nothing else watching the People state, the hook still sees
  it (the route's listener);
- Buttons with a PIN asked midway asks "Save anyway" once;
- Cancel on the Buttons Add path goes back to the list with no button
  added and no error;
- the Dart guard passes every case in `test/fixtures/people_carry.json`.

### A4. The hub keeps "closes by itself" across renames, put-rights and Buttons saves, and republishes People's state (Engine)

**Where.** The `gatesCommit` wrapper in `people.js` (:459-464), not the
base in `gates.js:395`, which knows nothing of People. Every
`this.gatesCommit` call (renames and put-rights included) resolves to this
wrapper. `gatesAdopt` doesn't go through it (below).

**Steps, in order:**
1. Before the base runs, keep the current gates `Map`, and the list of
   confirmations that hold. The base builds new copies and swaps them in,
   so the old `Map` stays intact.
2. Run the base. Steps 3–6 run in a `finally` (in the outermost call
   only, see Re-entry) whenever the `Map` was swapped
   (`gatesState(this).gates !== old`). The base swaps the maps and
   then runs `publishGates` and `gatesRecheckRules` (`gates.js:404-408`),
   which can throw after the change is in. If the base threw before the
   swap, nothing changed and nothing runs.
3. **Carry.** "New" is read from `gatesState(this)` after the base
   returns. A confirmation moves from the old rev to the new rev when all
   of these hold:
   - the gate is in both the old and new `Map`;
   - its rev changed;
   - the confirmation points at the old rev;
   - **this gate isn't the one a setup step just marked.**
     - A mark that doesn't name `buttons` is a setup step. `_markStep`,
       `_markInput` and the sensor save never send them (`Gate.toJson`,
       `'buttons': ?buttons`, `gate.dart:141`); only the Buttons save does
       (`gate_buttons_screen.dart:106`). `buttons: []` counts as naming
       them.
     - `gatesMark` (`gates.js:809`) passes the marked gate to the wrapper
       as an argument: `gatesCommit(mutate, { setup: ieee })` for a setup
       step, and for a remove.
     - Only that gate is refused the carry, so a gate set up again needs
       the owner's confirmation again, as today (`people.js:620-621`). The
       stored gates alone can't tell a same-list Buttons save from a
       same-answer setup mark, which is why it's an argument.
     - Other gates in the same commit still follow the field rule. A mark
       of gate A applies gate B's pending rename as a nested commit
       (`gates.js:407`), and B must still carry.
     - The marked gates collect in a set on the Engine, cleared in the same
       `finally` as the depth counter. So even a mark that ever ran nested
       could not carry (fails closed). Today a mark's commit is always the
       outermost one (`gates.js:714`, `:828`, `:869`).
   - **everything but `name`, `buttons`, `by`, `at` and `rev` is the same.**
     That list names what may differ, so a field added later is compared,
     and a change to it drops the confirmation. The comparison is deep and
     canonical (`gateCanonical`, `gates.js:101`), so key order in `sensor`
     doesn't matter.
   - The carry also runs while People is off. `peopleOff` keeps `autoClose`
     (`people.js:557-568`), so a rename while off must not lose it.
4. If anything carried, run `peopleSave()` in a try/catch. A failed save
   leaves the old rev on disk, so after a restart the gate is not shared
   (fails closed). The gates file is already written by then, so a crash
   between the two also fails closed.
5. **Republish People's state,** while People is on, when the list of
   confirmations that hold (`people.js:659`'s filter) differs from step 1's.
   It runs in a try/catch, as at `people.js:351` and `:451`, so a throw
   there never reaches `gatesMark` or the rename path as "not saved". This
   fixes hub bug 2 for every gate change that changes the list: drops and
   removals. After a carry the list is unchanged, so nothing is sent.
6. `peopleGatesChanged(before)`, as today, so the verifier's list includes
   the carry.

**Re-entry: only the outermost call runs steps 3–6.** The base's
`publishGates(false)` can call the wrapper again for a pending rename
(`gates.js:546-560`).
- A depth counter on the Engine marks the nested call. It is raised before
  the base and **lowered in a `finally`**. The nested rename's commit sits
  in a try/catch that swallows its throw (`gates.js:552-561`), so without
  the `finally` one failed write would leave every later commit "nested"
  for good: no carry, no republish, no verifier push. A nested call runs
  only its base.
- The outermost call compares its own old `Map` with the final one. A PIN
  set only sets `s.pin` (`gates.js:803`), so with a rename pending only the
  nested rename moves the rev, and the confirmation carries R0 → R1.
- A put-right bump with a rename pending (`gates.js:668-688`) also carries
  R0 → R2. A nested carry would have missed it: the inner call sees R1
  while the confirmation is at R0.
- The verifier gets one push with the final list. A nested step 6 would
  push `people: false` first and correct it up to 2 s later
  (`people.js:753-766`).

**Format and edge cases:**
- The stored value stays an integer rev. `people.js:306-308` keeps only
  integers on load, so there is no format change, an older Engine reads it
  as before, and rollback is safe.
- `gatesAdopt` (`gates.js:457-470`) sets revs without `gatesCommit`. An
  adopted gate is step-by-step with a new rev, so it never carries (fails
  closed), and its confirmation is asked again. (As built: the adopt also
  drops every confirmation; see "As built".)
- A removed gate (a tombstone) never carries.
- Confirmations already lost to past renames stay lost. The owner's People
  screen asks again ("Does {gate} close by itself?").

**Tests (hub):**
- the `todo` test becomes a real test;
- both put-right paths keep the confirmation;
- a Buttons-only save (a mark that names `buttons`) keeps it;
- a setup mark (no `buttons`) with the same answers drops it, as today;
- a setup mark of gate A while gate B has a rename pending: A's
  confirmation drops and B's carries;
- a change to `pressSeconds`, the sensor, or `input` from OPEN to step,
  sent in a mark that names `buttons` (so the field rule is what drops it, not the setup
  rule), drops it. `endpoint` can't change through `mark`, which refuses
  it (`gates.js:851`), so the comparison's unit test and the fixture
  cover it;
- a removed gate drops it;
- a carried confirmation survives an Engine restart;
- a rename while People is off keeps the confirmation for when it's on
  again;
- re-entry, two tests:
  - a PIN set with a rename pending keeps the confirmation;
  - a put-right bump with a rename pending keeps it too, and the verifier
    gets one push, never a `people: false` in between;
- a nested rename whose file write fails: the next rename still carries
  and pushes to the verifier (the counter came back to 0); the retained
  state is not republished, because the list of confirmations that hold
  is the same;
- `peoplePublishState` throwing doesn't turn a saved change into "not
  saved";
- a throw in `publishGates` after the swap still carries;
- after a drop, the retained `zigdash/people/state` no longer lists the
  gate. After a carry it still does, and nothing is republished when the
  list is the same;
- A4's comparison passes every case in `test/fixtures/people_carry.json`;
- the whole of `people.test.js` and `gates.test.js` pass.

### A5. "Add to a dashboard" on the gate's page (app)

**Today.** The Devices tab opens a gate's page (`gate_page.dart`), not its
device page. Only the row's long-press menu
(`lib/features/devices/screens/devices_screen.dart`) offers "Add to a
dashboard".

**Change.** Add the same row to the gate page's menu, calling the same
code. It has nothing to do with inviting and can ship in any release.

**Tests:** the menu shows the row, and it opens the same picker.

### A6. Accepting an invite lets that phone in (verifier): owner decision D1

**Today.** A brand-new invitee is approved at once (their first phone, at
sign-in). A phone that accepts an invite waits for the owner only when
something holds it:
- (a) the person already has another phone;
- (b) the address deleted an account in the last 30 days (that day's case);
- (c) support revoked the person;
- (d) an ownership move put the person in a Home before they had a phone.

**Change, if the owner says yes.** In `join()` (`invites.mjs`), inside the
same transaction as the membership, the joining phone is approved for the
invite's Home only (`people.approvePhone(phone.id, row.home)`). That
happens when all three hold:
- the phone is `pending` for that Home;
- support hasn't revoked the person: `revoked_at` is read at the join, so
  an invite sent before a revoke is caught too;
- **the invite went to an email address** (`row.contact` starts with
  `email:`, `people.mjs:113`). `accept()` takes any contact kind
  (`invites.mjs:181-196`). With SMS on, a SIM-swapped number would get in
  with no look, which is #52's own case. Deployment is email-only today
  (`relay/deploy/docker-compose.yml:64`), so this only matters later.
- **This assumes one contact per person.** `accept()` matches any of the
  person's contacts (`invites.mjs:183`), and nothing in the verifier adds a
  second contact to a person today. If that ever changes, this condition
  must also require that the person has no number.

Both ways in end in `join()`: the link's accept, and the join at sign-in.
Nesting is safe this way round. Invites' `tx` begins, and people's joins
it (`people.mjs:187-188`, `db.isTransaction`).

**What doesn't change:**
- The all-Homes flag. The person's other Homes decide for themselves.
- A phone rejected for the Home stays rejected. It can't happen at a join,
  because `removeFromHome` clears those decisions, but it is checked anyway.
- A revoked person still waits.
- The owner still gets "accepted" (`invite_accepted`). There is no "phone
  waiting" for that Home.

**What the owner gives up (for D1):**
1. In (a), (b) and (d), the owner no longer looks at the phone before it
   can open their gate. That look is weak (only a model name), and the
   invite was the owner's consent for whoever holds the address.
2. #52's 30-day hold no longer applies to an address the owner invites
   after the deletion. It still applies everywhere else: the all-Homes flag
   and other Homes.
3. Whichever device completes the emailed code first on an invited,
   not-yet-joined address gets in with no look. Today that is already true
   for a brand-new address.
4. A person whose only Home is the invite's becomes `whole`
   (`people.mjs:587`) and can delete the account. That isn't new: an
   owner's manual approval does the same today.

**#52's attack chain stays closed.** The chain: take over a contact, have
an attacker's own Home approve the phone, delete the account, then get a
fresh "first phone". It stays blocked because:
- `DELETE /v1/people/me` still needs the phone approved in every Home of
  the person, and an invite approves one Home;
- open invites die with a deleted account (`invites.mjs` `onDelete`).

**Also.** Sign-in's `pending` answer (`signin.mjs:511`) reads the phone
from before the callbacks, and only the all-Homes flag. Today's apps
ignore it: `people_client.dart:660-662` keeps the phone and person, and
`GET /home` decides per Home. The change reads it again after the
callbacks, and answers `pending` only when the phone is approved in no
Home and nothing was preapproved.

**Tests (`relay/verifier/test/invites.test.mjs`):**
- an address deleted lately accepts: approved for that Home, no
  `phone_waiting`, the all-Homes flag still 0;
- a later phone accepts: approved in that Home, still pending in the
  person's other Home;
- a person revoked before or after the invite was sent accepts: pending and
  `phone_waiting`, as today;
- the join at sign-in does the same as the link's accept;
- an SMS invite (the tests' `PEOPLE_CONTACTS` with sms) accepted by a
  pending phone stays pending, with `phone_waiting`;
- the #52 attack-chain test still fails at every step;
- existing tests change only where the new rule requires.

**Shipping and fallback.** Server only: a verifier deploy, no app release.
If the owner says no, A1 still moves the invitee on by itself once the
owner approves.

## Part B: a building of 100 (design only, not built)

The buildings plan's gate stands: nothing here is built before committees
say yes (B0.5 there).

### What a building of 100 runs into today

All of this is from the code.

1. **Email.** The provider caps are 30 an hour and 90 a day in all
   (`server.mjs`). Within them:
   - **invites:** at most 15 an hour and 45 a day across the whole service
     (half), 20 a day per Home, 30 a day per owner, and 10 an hour per
     client address (`signin.mjs:92`);
   - **sign-in codes:** at most 20 an hour and 60 a day across the service
     (two thirds, `signin.mjs:304-305`).

   So 100 residents need at least 5 days of invites, each day taking 20 of
   the whole service's 45. Their 100 sign-ins take every Home's sign-in
   codes for about two days, and other owners and invitees get "try later"
   meanwhile.
2. **Expiry.** An invite lasts 48 h. One that expires before the resident
   gets to it gets no code and no message.
3. **One at a time.** The app sends one invite at a time (a name, then an
   email).
4. **Gate caps.** By default 12 presses an hour and 60 a day per gate; the
   owner can raise them to at most 60 and 500 (`hub/src/people.js:133-134`).
   They are shared by every People press and link, so a building hits the
   default on its first morning.
5. **Owner notices.** At most 30 a day per phone; the rest are dropped.
   Invites at 20 a day can't reach that, but B1 below can (many joins in
   one day).
6. **No member cap in code.** The People list offers search from 10 rows.

### Options

- **B1 (recommended): an expected list, no invite emails.**
  - The owner pastes "name, email" lines. Each becomes an open invite that
    sends no email and lives 30 days.
  - The committee tells residents in its own way (a lobby notice, a group
    message): "Install ZigDash and sign in with the email you gave."
  - Sign-in proves the address and joins (`joinWaiting`, already live).
    Each resident costs one email (the code), spread over days by itself.
    Identity stays the mailbox.
  - Notes:
    - The listed addresses are "expected" for codes for 30 days
      (`signin.mjs:384-391`). Anyone can ask for a code to them, but the
      per-mailbox limits still hold.
    - A typo admits whoever owns the mistyped address, and no email warns
      anyone. The list screen shows each address back to the owner, and a
      "joined" mark per line.
  - Needs:
    - a list route with a per-Home cap;
    - a share of sign-in codes per Home's list, so one building can't take
      the whole service's codes;
    - a "37 of 100 joined" count;
    - one daily summary to the owner instead of a notice per join.
- **B2: the same list, with invite emails sent at a pace under the caps.**
  Each invite's 48 h counts from its own send. Simpler for residents, but
  two emails each, and it still takes days.
- **B3 (not recommended): a building link or join code with no email.**
  Whoever has the link joins, so a forwarded link lets anyone in. Keeping
  that safe means the owner approves each phone: 100 approvals again.

**Any option also needs gate caps a building can live with.** The ceiling
of 60 an hour and 500 a day may be too low for 100 flats. 240 an hour and
2000 a day was only a proposal (`people-polish.md` D3).

**Owner decision D2**, only when a building says yes: roll out over days
within the free email plan, or pay for an email plan (against "no paid
services").

## Decisions for the owner

- **D1 (A6):** should accepting an invite let that phone in at once, for
  that Home only, in cases (a), (b) and (d) too?
  - A brand-new invitee already gets in at once today. D1 changes only
    those three cases: a second phone, an address deleted in the last 30
    days, and an ownership move.
  - Recommended: yes. What it gives up is listed under A6.
- **D2 (Part B):** later, only when a building says yes.
- **D3 (A4):** after a rename in Zigbee2MQTT or a new button, should a gate
  stay open to People without the owner confirming "closes by itself"
  again?
  - Recommended: yes. Neither changes how the gate closes.
  - If no, A4 carries only across the put-right bumps (no change at all),
    and A3 asks at a Buttons save too. A setup run asks again either way.

## Release

- **A6 (if D1 is yes):** verifier only. Deploy after the owner's OK on the
  PR. Rollback: revert. Approvals already made stay, and the owner can
  remove the person.
- **A1, A2, A3 and the Engine with A4:** one app release (Android and iOS).
  - Emulator screenshots of the new UI come before asking for an upload.
  - A4's rollback is safe: the stored value stays an integer rev.
  - A hub still on an older Engine gets A3's older-Engine rule until it
    updates.
- **A5:** any release.
- **Effort:** A1 one evening, A2 one and a half, A3 three (with the 13
  languages), A4 two and a half, A5 half, A6 one. About 10 evenings.
- **The "no new gate features before the first installs" rule:** these are
  fixes to existing invite and gate flows, found in the owner's own trial,
  not new features.

## Risks

- **A1's polling adds load.** It is bounded at about 4 calls a minute for
  at most 10 minutes per waiting screen, with no polling while a Home is
  offline.
- **A2 adds a wait** of at most 8 s at Invite's tap. On no answer it falls
  back to today's behaviour.
- **A3 speaks on saves that don't need it** if its rule is wrong. Tests
  cover the cases that must stay quiet.
  - A same-answer setup save on a confirmed gate with a sensor asks on
    purpose, including "Change the sensor" (`gate_page.dart:405`). Such a
    save needs the owner's confirmation again (A4).
- **A4 carries a confirmation over a change that matters.** The rule lists
  what may differ, not what must match, so anything new is compared.
- **A6 removes the owner's look** in cases (a), (b) and (d). This is stated
  under A6 and is the owner's call (D1).

## Not in this plan

- Gates per person, other devices, or dropping the People safety rule.
- A refusal in the server's `invite()`: today's apps can't show it.
- Telling the invitee's phone when the owner approves later (a notice).
  A1 helps only while the app is open, and with D1 yes a wait for
  approval is rare.
- Building Part B.
