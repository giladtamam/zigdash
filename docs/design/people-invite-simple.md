# People: invite → accept → done

Status: plan, rev 1 (2026-12-17). Unscored. Nothing built except one test,
marked `todo`, that proves a bug (A4).

- **Part A** is a batch of fixes to today's invite and gate flows (app,
  Engine, verifier). Each step can ship on its own.
- **Part B** is design only, for a building of about 100 invitees. It is not
  built and it is gated like the buildings plan (committees say yes first).

The owner's words (2026-12-17), after inviting a family member: "all the
invite flow is complicated and very hard should be very simple, invite =>
accept => done". Then: "also multi invite, think about a building with 100
invites".

## What happened (2026-12-17)

One invitee, on a tablet, hit three stops in a row.

1. **The tablet waited for the owner's approval after accepting.**
   - The cause, read on the verifier: the invited address had **deleted its
     ZigDash account four minutes before the invite was sent**.
   - A contact deleted in the last 30 days never gets an approved "first
     phone" (signin.mjs:489-492, people.mjs `deletedLately`). This came from
     the P7 security review (#52, below).
   - A brand-new address is approved at once today. The wait was this hold,
     not the normal path.
2. **The waiting screen didn't move on after the owner approved.**
   `people_home_screen.dart` asks again only when it opens or is pulled
   down. There is no button and no check on resume.
3. **Then "No gate is ready yet".**
   - The only gate had just been set to step-by-step with no sensor. The
     owner was trying "Press with one tap", which exists only for that kind.
   - People can never take that kind (hub `people.js` `peopleCan`: an OPEN
     input, or a sensor plus "closes by itself").
   - The stop at Invite (3.14.2) works only at home. Nothing warned when the
     gate change took the gate away from People.

Also that day, the owner looked for "Add to a dashboard" on the gate's page.
It isn't there.

### Found while reading: a rename takes a gate away from People

The hub keeps the owner's "closes by itself" answer as the gate's rev at
that moment (`people.js` `autoClose`: key → rev). People may take the gate
only while the rev stays the same (`people.js:646-648`). These all set a new
rev:

- a save from a phone (`gates.js` ~868-871), Buttons saves included;
- a rename in Zigbee2MQTT (`gates.js:546-557`);
- both put-right paths for the retained copy (`gates.js:669-686`), with no
  content change at all.

Each of them silently un-shares a gate with a sensor. The new test in
`hub/test/people.test.js` (the last one, `todo`) shows the rename case. The
gate is People's after the confirmation; after a rename in Zigbee2MQTT it is
named right, but `people` is false. The whole file still passes: 79 pass,
1 todo.

## The goal

**Invite → accept → done.**

- **The owner** sends one invite and has nothing to approve after it.
- **The invitee** taps the link, signs in with the emailed code, and sees the
  gate.
- **When something still has to happen** (the hub is away, the gate isn't
  ready, a phone waits), the screen moves on by itself once it's done.

What stays: the People safety rule (a gate People open must be OPEN input or
have a sensor and close by itself). This plan doesn't touch it, gates per
person, or other devices.

## Part A: the fixes

Ordered by how many people each one helps.

### A1. The waiting screen checks by itself (app)

This helps every wait: approval, a gate not ready, a hub away. That includes
an existing member's new phone, which can't be invited again (409 member)
and so always waits for the owner.

`PeopleHomeScreen` (`lib/features/people/people_home_screen.dart`) changes
in three ways:

- **On resume** it refreshes, as the invite screen's waiting step already
  does (`people_invite_screen.dart:142-145`).
- **While it shows a waiting line** (`pending`, `offline`, or no gate ready)
  and is on screen, it refreshes every 15 s.
  - This lasts at most 10 minutes from when the line first showed. After
    that, only resume, a pull, or the button refresh it.
  - It stops when gates show, when the screen goes, and while the app is in
    the background.
- **A "Check again" button** sits under the line. It uses the text the
  invite screen's waiting step already has (`peopleBrokerCheckAgain`), so
  there is nothing new to translate. Its key is `people-home-check`. It is
  disabled while a refresh runs.

**Cost.** At most 40 `GET /v1/people/home` calls in those 10 minutes. The
verifier asks the hub at most once a minute per Home (`gates.mjs`
`PONG_FRESH_MS`), so the hub sees at most 10 pings. `/home` has no
per-person limit today, and this stays far below where one would matter.

**Tests (widget):**
- resume refreshes;
- while pending, a refresh comes every 15 s and stops after 10 minutes;
- no polling while gates show;
- the button refreshes and is disabled during a refresh;
- an answer that lands after the screen is gone changes nothing.

### A2. Invite stops away from home too (app)

**Today.** `peopleShare` (`people_screen.dart:131`) says "not known" away
from home, and then Invite goes ahead even when no gate can be shared.

**Change.** When the local answer is "not known", the app uses the
verifier's answer for this Home from `GET /v1/people/home`. The People
screen already refreshes it when it opens.

- If the owner's Home there is not `offline` and not `pending`, and its
  `gates` list is empty, the answer is `PeopleShareNone(PeopleNoGateNone())`.
  That is the same stop and text as at home: "No gate can be shared yet."
- If the Home is offline or pending, the call failed, or no answer has come
  yet, the answer stays "not known" and nothing is stopped (as today).
- A known local answer (at home) always wins.

The verifier's list is the hub's own answer, at most a minute old
(`gates.mjs` `gatesOf`).

**No refusal in `invite()` on the server.** Today's apps show "That didn't
work. Try again." for an error they don't know (`people_client.dart`
`invite()` maps it to `PeopleInvited.refused`). That is worse than no stop.

**Tests:** for the pure decision function:
- local "not known" and the server's list empty (not offline) gives None;
- local "not known" and the Home offline gives "not known";
- local "not known" and the server's list not empty gives Can;
- a known local answer wins over the server's.

### A3. A gate change that takes a gate from People asks first (app)

**Where:** the setup's save (`gate_setup_screen.dart` `_save` → `onSave`)
and the Buttons save (`gate_buttons_screen.dart`). The check runs before
anything is sent.

**When all of these hold:**
- People is on (the hub's People state);
- the gate is People's now (`peopleCanTake(old, state)`);
- it won't be after the save. That means the new input isn't OPEN, and
  either it has no sensor or A4's rule won't carry the confirmation over.
  On a hub whose Engine predates A4 (the app knows the Engine's version: it already says when an Engine is too old),
  any save of a People gate with a sensor counts.

**What it shows:** one dialog, "{gate} will stop opening for People.", with
"Save anyway" and "Cancel". Nothing more, per the simple-design rule.

That day's switch from OPEN to step-by-step would have shown this dialog.

**Tests (widget):**
- OPEN → step with no sensor asks;
- a confirmed gate with a sensor that loses its sensor asks;
- a rename-only or Buttons-only save doesn't ask, on an A4 Engine;
- with People off, nothing asks;
- for a gate that isn't People's, nothing asks;
- Cancel sends nothing.

### A4. "Closes by itself" survives saves that change nothing about safety (Engine)

**Change.** The change goes in `gatesCommit` (`gates.js:395`), the one path
every gate change takes, right after `mutate`. For each gate whose rev
changed, the confirmation moves from the old rev to the new rev when both
hold:
- the confirmation pointed at the old rev;
- **everything but `name`, `buttons`, `by`, `at` and `rev` is the same.**

The list names what may differ, not what must match. So a field added later
is compared, and a change to it drops the confirmation.

**Details:**
- **Format:** the stored value stays an integer rev. `people.js:306-308`
  keeps only integers on load, so there is no format change, and an older
  Engine reads it as before. Rollback is safe.
- **Fails closed:** anything unexpected leaves the confirmation where it
  was. The gate then stops being People's, as today.
- **Removed gates:** a removed gate (a tombstone) never carries.
- **Write order:** People's state is saved after the gates file. A crash
  between the two leaves the old rev, so the gate shows as not shared (fails
  closed). The People state and the gates push go out after a change, as
  today.

**Tests (hub):**
- the `todo` test becomes a real test;
- both put-right paths keep the confirmation;
- a Buttons-only save keeps it;
- a change to `pressSeconds`, the sensor, `input` or `endpoint` drops it;
- a removed gate drops it;
- a carried confirmation survives an Engine restart;
- the whole `people.test.js` and `gates.test.js` pass.

### A5. "Add to a dashboard" on the gate's page (app)

**Today.** The Devices tab opens a gate's page (`gate_page.dart`), not its
device page. Only the row's long-press menu
(`lib/features/devices/screens/devices_screen.dart`) offers "Add to a
dashboard".

**Change.** Add the same row to the gate page's menu, calling the same code.

**Tests:** the menu shows the row, and it opens the same picker.

### A6. Accepting an invite lets that phone in (verifier), owner decision D1

**Today.** A brand-new invitee is approved at once: their first phone,
at sign-in. A phone that accepts an invite waits for the owner only when
something holds it:
- (a) the person already has another phone;
- (b) the address deleted an account in the last 30 days (that day's case);
- (c) support revoked the person;
- (d) an ownership move put the person in a Home before they had a phone.

**Change, if the owner says yes.** In `join()` (`invites.mjs`), inside the
same transaction as the membership, the joining phone is approved for the
invite's Home only, with `people.approvePhone(phone.id, row.home)`. That
happens when both hold:
- the phone is `pending` for that Home;
- support hasn't revoked the person (`revoked_at` is null).

Both ways in end in `join()`: the link's accept, and the join at sign-in.
People's `tx` runs inside an outer transaction (`db.isTransaction`), so the
nested call is safe.

**What doesn't change:**
- The all-Homes flag. The person's other Homes still decide for themselves.
- A phone rejected for the Home stays rejected. This can't happen at a join,
  because `removeFromHome` clears those decisions, but it is checked anyway.
- A revoked person still waits. Support's revoke means something was wrong
  with the account.
- The owner still gets "accepted" (`invite_accepted`). There is no "phone
  waiting" for that Home.

**What it gives up.** In (a), (b) and (d), the owner no longer looks at the
phone before it can open their gate. That look is weak (the owner sees only
a model name), and the invite already was the owner's consent for whoever
holds the address.

**The P7 attack (#52) stays closed.** That attack was a takeover of a
contact, then an attacker's own Home approving the phone, then a deleted
account, then a fresh "first phone". It stays blocked because:
- `DELETE /v1/people/me` needs the phone approved in **every** Home of the
  person, and an invite approves one Home;
- open invites die with a deleted account, so an invite that lifts the
  30-day hold was sent after the deletion, by an owner who chose that
  address.

**Also.** Sign-in's answer `pending` (signin.mjs, the end of verify) reads
the phone from before the callbacks and only the all-Homes flag. Today's
apps don't read it: `people_client.dart` keeps the phone and person, and
`GET /home` decides per Home. The change reads it again after the callbacks,
and answers `pending` only when the phone is approved in no Home and nothing
was preapproved.

**Tests (`relay/verifier/test/invites.test.mjs`):**
- an address deleted lately accepts: approved for that Home, no
  `phone_waiting`, the all-Homes flag still 0;
- a later phone accepts: approved in that Home, still pending in the
  person's other Home;
- a revoked person accepts: pending and `phone_waiting`, as today;
- the join at sign-in does the same as the link's accept;
- the #52 attack-chain test still fails at every step;
- existing tests change only where the new rule requires.

**Shipping.** Server only: a verifier deploy, no app release. If the owner
says no, A1 still moves the invitee on by itself once the owner approves.

## Part B: a building of 100 (design only, not built)

The buildings plan's gate stands: nothing here is built before committees
say yes (B0.5 there).

### What a building of 100 runs into today

All of this is from the code.

1. **Email.**
   - Invites: at most 20 a day per Home, 30 per owner, and 45 a day across
     the whole service (half of `PEOPLE_EMAIL_PER_DAY` 90).
   - Sign-in codes: at most 60 a day across the service (two thirds of it).
   - So 100 residents need at least 5 days of invites. On those days the
     building takes the whole service's invite budget, and its 100 sign-ins
     take every other Home's sign-in codes for about two days. Other owners
     and invitees get "try later" meanwhile.
2. **Expiry.** An invite lasts 48 h. One that expires before the resident
   gets to it gets no code and no message.
3. **One at a time.** The app sends one invite at a time (a name, then an
   email).
4. **Gate caps.** At most 60 presses an hour and 500 a day per gate (hub
   `people.js:133-134`), shared by every People press and link. 100 flats in
   the morning rush can pass 60 an hour.
5. **Owner notices.** At most 30 a day per phone; the rest are dropped. 100
   "accepted" notices lose 70.
6. **No member cap in code.** The People list offers search from 10 rows.

### Options

- **B1 (recommended): an expected list, no invite emails.**
  - The owner pastes "name, email" lines. Each line becomes an open invite
    that sends no email and lives longer (30 days).
  - The committee tells residents in its own way (a lobby notice, a group
    message): "Install ZigDash and sign in with the email you gave."
  - Sign-in proves the address and joins (`joinWaiting`, already live).
  - Each resident costs one email (the code), and the load spreads over
    days by itself. Identity stays the mailbox.
  - Needs:
    - a list route with a per-Home cap;
    - a sign-in code share per Home's list, so one building can't take the
      whole service's codes;
    - a "37 of 100 joined" count on the owner's screen.
- **B2: the same list, with invite emails sent at a pace under the caps.**
  Each invite's 48 h counts from its own send. Simpler for residents, but
  two emails each, and it still takes days.
- **B3 (not recommended): a building link or join code with no email.**
  Whoever has the link joins, so a forwarded link lets anyone in. Keeping
  that safe means the owner approves each phone, which is 100 approvals
  again.

Any option also needs:
- one daily summary to the owner instead of a notice per accept;
- a per-gate cap a building can raise (240 an hour / 2000 a day was only a
  proposal, `people-polish.md` D3).

**Owner decision D2**, only when a building says yes: roll out over days
within the free email plan, or pay for an email plan (against "no paid
services").

## Decisions for the owner

- **D1 (A6):** should accepting an invite let that phone in at once, for
  that Home only, also in cases (a), (b) and (d)? Recommended: yes. It is
  what "invite → accept → done" means, and the look it replaces is weak.
- **D2 (Part B):** later, only when a building says yes.

## Release

- **A6 (if D1 is yes):** verifier only. Deploy after the owner's OK on the
  PR. Rollback: revert. Approvals already made stay, and the owner can remove
  the person.
- **A1, A2, A3, A5 and the Engine with A4:** one app release (Android and
  iOS). Before asking for an upload: emulator screenshots of the new UI.
  Rollback of A4 is safe, because the stored value stays an integer rev.
- **Effort:** A1 one evening, A2 one, A3 one to two, A4 two, A5 half, A6
  one. About 7 evenings.
- **The "no new gate features before the first installs" rule:** these are
  fixes to existing invite and gate flows, found in the owner's own trial,
  not new features.

## Risks

- **A1's polling adds load.** It is bounded: 40 calls in 10 minutes per
  waiting screen, at most 10 hub pings.
- **A3 could ask on saves that don't need it** if its rule is wrong. Tests
  cover the cases that must not ask.
- **A4 could carry a confirmation over a change that matters.** The rule
  lists what may differ, not what must match, so anything new is compared.
- **A6 removes the owner's look** in cases (a), (b) and (d). This is stated
  above and is the owner's call (D1).

## Not in this plan

- Gates per person, other devices, or dropping the People safety rule.
- A refusal in the server's `invite()` (today's apps can't show it).
- Building Part B.
