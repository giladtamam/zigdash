# People: search, polish and 200 people

Status: plan, revision 1, 2026-12-14. Not scored yet. Nothing built.

## What was asked

- On 2026-12-14 the owner asked whether People is ready for paying customers.
  Neon reviewed it. The owner answered the review with:
  - "yes", meaning: plan the small fix batch;
  - "also people should support about 200 people, probably we need search";
  - "also maybe note for each person like what apartment? or we can do it
    on the name".
- This plan has two parts, so the small batch doesn't wait for the bigger
  questions:
  - **Part 1**: the small batch, plus search and a list that stays fast with
    200 people. App and server only. It can ship alone.
  - **Part 2**: the limits a home of about 200 people hits, as numbered
    decisions for the owner.

## The apartment: put it in the name

There's no new field. The name the owner gives each person is already kept
per home:
- it is typed at Invite (`people_add_screen.dart:98`, at most 40 characters,
  `cleanName` in `invites.mjs:78`);
- it can be changed later (`PATCH /v1/people/members`, the member's row);
- it travels with each press (`press.mjs:180`), so the gate's history on the
  hub shows it.

The hub keeps the first 24 characters of a name (`GATE_NAME_MAX`,
`hub/src/gates.js:78`, cut in `gateName`, `:2167`). So **put the apartment
first**: "12 Dana Levi", not "Dana Levi, apartment 12". Search (change 1)
finds "12".

## What is true today (checked in the code, main c0b98092)

People screen (`lib/features/people/people_screen.dart`):
- one `ListView(children: …)` (`:766`). Its sections, in order:
  - Waiting (`:784`);
  - People (`:826`);
  - Invited (`:837`);
  - Links (`:852`), with "New link" as the section's first row;
- no search;
- the order is the server's: owner first, then the order people joined
  (`relay/verifier/people.mjs:374`). The app doesn't sort;
- the + button (`:746`) has only a tooltip, "Invite" (`peopleInviteAdd`).

Server, for a home of any size:
- `GET /v1/people/members` returns every member in one answer, with no cap
  per home (`invites.mjs:188-198`);
- the hub reads 20 service messages a second, 40 in a burst
  (`hub/src/people.js:130-131`);
- each person may press once every 3 s, 30 times an hour (`press.mjs:31-32`).

Labels:
- the Limits screen's chips read "12/60" (`peopleLimitsChip`,
  `app_en.arb:2721`; `people_limits_screen.dart:127`);
- with remote control off, People shows one button, "Remote control"
  (`people_route.dart:239`, `l10n.remoteTitle`).
  "Turn on remote control" already exists as `remoteSetUp`
  (`app_en.arb:1767`).

Signing in:
- the owner's code step (`people_on_screen.dart`, `_Step.code`) has the code
  field and Sign in. There's no "send a new code" and no way to change the
  email. The invited person's screen has one (`_signInAgain`,
  `people_invite_screen.dart`);
- a signed-out owner has one way back:
  - Settings › add a home › "Invited to a gate? Sign in"
    (`setup_screen.dart:782`);
  - Settings › Gate access shows only when signed in
    (`settings/screens/settings_screen.dart:163`);
  - the gate page's People row hides when signed out
    (`people_gate_row.dart`, rule 6);
  - `docs/design/people-navigation.md` left this out on purpose ("Not in this
    plan").

One feature has four names:
- "People": the title, kept in English in all 13 languages (`peopleTitle`);
- "Gate access": the Settings row and the notification channel
  (`peopleGateAccess`, `peopleNoticesChannel`);
- "ZigGate":
  - the email sender (`'ZigGate <codes@zigdash.app>'`,
    `relay/verifier/server.mjs:289`);
  - the invite page (`landing/assets/invite.js:34`);
- "your ZigDash gate": the move warnings (`support.mjs:155-162`).

Server operations:
- SQLite opens with no pragmas (`server.mjs:311`). It is one synchronous
  connection, so only the nightly `sqlite3 .backup` (`backup-db.sh`) can hold
  a lock against a write;
- `/v1/health` always answers 200 (`server.mjs:1134`). `monitor.sh:36` and
  the second check in `relay/README.md:84` both read it;
- the email-cap line (`signin.mjs:333`, "over 30 an hour or 90 a day in
  all…") doesn't match `monitor.sh`'s alert pattern
  (`verifier: email (not sent|refused)`, `:246-248`). Nobody hears about it;
- `monitor.sh:165-185` sends one Telegram message for each home that goes
  offline. A relay blip sends one message per home;
- the link page and the move pages print times in Israel's time zone:
  - the link page (`links.mjs:211-214`): "The Homes are in Israel for now";
  - the move pages (`support.mjs:128`, `:579`).

iPhone:
- People and gates are live on iPhone since iOS 3.12.1 (153), 2026-12-08,
  with no notices on iPhone (the owner's choice).
- The invite page still says "Gate invites open on Android for now. ZigGate
  on iPhone is coming soon." (`landing/assets/invite.js:34`,
  `landing/i/index.html:34`).
- The new text is ready, but only on the local branch `site/ios-invite`, at
  38a72700: "Install ZigDash, then tap the link in your invite again."
- The invite's universal link has never been tried on a real iPhone.

## Part 1: the changes

### 1. Search, order and a list for 200 (app)

- **Search field.** At the top of the People screen, under the home's name,
  when the screen has more than 10 rows in all (waiting, people, invited,
  links). A family home doesn't see it.
  - Hint "Search", with a clear (×) button.
  - It filters every section as you type and matches, ignoring case:
    - a person's name (waiting and people);
    - an invite's name and email;
    - a link's label.
  - Digits match anywhere: "12" finds "12 Dana" and "112 Avi".
  - Nothing matches: one line, "Nobody found".
- **Order.**
  - Sections: Waiting, Invited, Links, People. People goes last because it's
    the only list that stays long. Invited shrinks as people join, and Links
    stays short (20 live at most, `links.mjs:13`). In a family home
    everything fits on one screen, so the new order makes no difference
    there.
  - Each heading shows its count: "People · 187".
  - Inside a section: the owner first, then A→Z with digits compared as
    numbers. So "3 Avi" comes before "12 Dana", which apartment numbers need.
- **The list.** One `ListView.builder` over a flat list of rows (headings and
  items), with pull-to-refresh as today. The bottom gets padding so the
  button doesn't cover the last row.
  - At 200 rows the eager list would still work, because Flutter only lays
    out what's on screen.
  - The builder costs nothing extra once the rows are one flat list, and it
    keeps 1,000 rows fine.
- **New strings** (13 languages, AI translations): `peopleSearch` "Search",
  `peopleSearchNone` "Nobody found".

### 2. Clearer labels (app)

- **The + button** becomes `FloatingActionButton.extended`: the + icon and
  "Invite" (`peopleInviteAdd`, no new string).
- **The Limits chips** read "12/h · 60/day" (`peopleLimitsChip`, 13
  languages; he "12 בשעה · 60 ביום").
- **With remote control off**, the button says "Turn on remote control"
  (`remoteSetUp`, already translated).

### 3. "Send a new code" on the owner's code step (app)

`people_on_screen.dart`'s code step gets the invited person's two text
buttons, with the same rules:
- "Send a new code": the same start again. The server replaces the last code
  and keeps its own limits: 3 codes an hour and 10 a day per contact
  (`signin.mjs:52`);
- "Change email": back to the email step.

### 4. A way back in for a signed-out owner (app, decision D1)

The recommended option, D1 (a):
- Settings › Gate access also shows when signed out, on a phone that was
  signed in before (a kept flag, set at sign-in).
- The tap opens `Routes.peopleSignIn`, the plain sign-in
  (`PeopleInviteScreen` with no token, titled "Gate access",
  `people_invite_screen.dart:382`).
- After sign-in, the kept list names the owner's homes, and the gate page's
  People row comes back by its own rules.
- To check while building: a test where the owner signs in through
  `Routes.peopleSignIn` and the People row comes back.

### 5. One name (app, server, site; decision D2)

Recommended, D2 (a):
- **In the app: "People" everywhere.**
  - The Settings row and the notification channel ("Gate access") become
    "People".
  - The title is translated in each language (he "אנשים"). It's a plain word,
    not a brand.
  - The list heading `peopleMembersList` becomes "Members" (he "חברים"), so
    the title isn't repeated just under it.
- **Outside the app: "ZigDash", the name people install.**
  - The email sender becomes "ZigDash <codes@zigdash.app>". A display name
    doesn't affect delivery.
  - The invite emails, the invite page and the link page say ZigDash.
  - "ZigGate" stays the name of the install business on the site
    (`/gate-opener/`).

### 6. Server hardening (verifier and monitor)

- **busy_timeout.** Add `PRAGMA busy_timeout = 2000` right after the open
  (`server.mjs:311`). During the nightly backup, a write then waits up to
  2 s instead of failing. WAL stays out: it changes what the backup copies,
  and it's a separate decision.
- **A real health check.** `/v1/health` answers 200 only when:
  - `select 1` works on the database;
  - the admin and service MQTT clients are connected. A client counts as
    down only after 30 s without a connection, so a broker restart doesn't
    show as a failure;
  - the People key is loaded.

  Otherwise it answers 503 `{ok:false, failing:["db"|"mqtt"|"key"]}`.
  - Nothing restarts on a 503: the compose file has no health check, so no
    restart loop.
  - Both checks that read it then alert. `monitor.sh` runs every 5 minutes
    and alerts on the first failing run, at most once an hour
    (`monitor.sh:2-9`).
- **Alerts nobody gets today.** `monitor.sh` also alerts on:
  - the email-cap line (`signin.mjs:333`), which is logged once an hour;
  - a missing or bad People key at start.
- **One presence message per run.** `monitor.sh:165-185` sends one Telegram
  message listing the homes that went offline (the first 10, then "and N
  more"), and one for those back. The test `relay/deploy/test/monitor-presence.sh`
  changes with it.
- **Times without Israel's clock.**
  - **The link page** (`links.mjs:211-214`) says how long the link still
    works: "Works for 2 more days", "for 5 more hours", "for 40 more
    minutes". A visitor reads it once, at the gate, so it needs no time zone.
    The page is already rendered for each visit.
  - **The move texts** (`support.mjs:128`, `:579`) keep the date and name the
    zone: "16 Dec 2026, 14:00 (Israel time)" / "(שעון ישראל)". The warning
    email is read later, so a time left would be wrong by then. Moves are run
    by the operator, for homes in Israel for now.

### 7. The iPhone invite text (site)

- Deploy 38a72700 from `site/ios-invite` to zigdash.app (Cloudflare Pages,
  a manual `wrangler` deploy). It's owed since 3.12.1 went live, and it waits
  for the owner's OK.
- If D2 (a) is chosen, the invite page says ZigDash in the same deploy.
- Before a big home: open a real invite on a real iPhone (the owner's
  device).

## Part 2: 200 people (decisions)

| Limit | Today | Where |
| --- | --- | --- |
| Presses per gate | 12 an hour, 60 a day by default; the owner can pick up to 60 an hour, 500 a day | `hub/src/people.js:133-134` |
| Answers that tell the gate's state | free for 60 s after an accepted People press, then 1 per 10 s, 50 a day | `people.js:118-120` |
| Emails for the whole service | 30 an hour, 90 a day (Resend's free plan: 100 a day), invites get half | `server.mjs:290-291` |
| Invites | 20 a day per home, 30 a day per owner | `invites.mjs:51`, `:71` |
| Sign-ins from one address | 10 an hour, 20 a day | `signin.mjs:52-54` |
| Press notices | one to every full-home phone for each press; muting is per person, 200 at most | `people.js:1052`, `:142` |
| Gate history | 300 events, sent sealed under the relay's 64 KB | `gates.js:66`, `:73` |

These already hold at 200, and stay as they are:
- no cap on members per home;
- the hub's 20 messages a second;
- 5,000 presses a day in the digest (`people.js:147`);
- one SQLite connection;
- the relay's queues.

### D3. Presses per gate

When the cap is reached, the gate refuses: "Too many presses for now"
(`app_en.arb:2523`). The owner then gets one notice per gate each hour.

At 200 people, a rush hour can pass 60 presses an hour, and a day can pass
500, more so when leaving also needs a press. Then a resident is stuck at
the gate.

- (a) *(recommended)* Add two Limits choices for big homes: 120/h · 1,000/day
  and 240/h · 2,000/day. The hub's maximum rises to match. The default stays
  12/h · 60/day, and raising still works only at home, as today.
  - What the cap protects: it bounds how often a broken or misused People
    server can press. One press is enough to open, so a higher cap adds
    motor wear, not access.
  - This needs an Engine release and a security re-score.
- (b) Caps per person on the hub. This doesn't work: the hub can't check a
  person's id, because the server supplies it. Each person is already held to
  30 an hour by the server.
- (c) Leave it: 60/h · 500/day at most.

A note on gates that move step by step: People takes no press for 60 s after
any press (`people.js:137`, `:1023-1026`), because a second pulse would stop
the gate. A gate many people use should be wired to the motor's OPEN input,
which takes presses back to back. That is install advice, not code.

### D4. Answers that tell the gate's state

When the 50 a day are spent:
- a press that would say "May be open already" says "Not pressed";
- each such press also takes a cap slot (`people.js:1057-1063`).

At a busy gate this can run out by midday, and it makes D3's refusals come
sooner.

- (a) *(recommended)* The budget follows the Limits choice: a quarter of the
  day cap, at least 50 (500 at 2,000/day). The 20:00 digest already counts
  these answers (`stateAnswers`), so the first big home shows whether a
  quarter is right. This goes in D3's Engine release.
- (b) Leave 50.

### D5. Getting 200 people in (emails and invites)

200 people need about 200 invite emails and 200 sign-in codes.

Today the whole service has 90 emails a day, and invites get half of them.
A home gets 20 invites a day. So one building takes 10 days and crowds out
every other owner's sign-ins.

This reopens the owner's choice of 2026-12-05 to stay on Resend's free plan
(`docs/design/people-email-caps.md`: "People doesn't need more than 100
emails a day").

- (a) *(recommended)* When a 200-person home is real:
  - Resend Pro: $20 a month, 50,000 emails, no daily cap;
  - raise `PEOPLE_EMAIL_PER_HOUR` and `PEOPLE_EMAIL_PER_DAY` (env, no code);
  - a per-home invite allowance, set by the operator with the admin CLI (for
    example 100 a day). It is new, small CLI and server code.

  The owner types 200 invites, which is about an hour or two.
- (b) Stay free. That means 20 invites a day for 10 days, with everyone's
  sign-ins sharing the same 90 emails. It doesn't work for a building.
- (c) A join link for the home, or pasting a list. These are new features:
  later, and only if a second big home comes.

### D6. Sign-ins from one address

At an evening where residents sign up together on the building's Wi-Fi, or
on one mobile carrier's shared address, the 11th sign-in in an hour gets
"try later". The limit is 10 an hour and 20 a day per address, the owner's
choice of 2026-12-05.

- (a) *(recommended, only together with D5 (a))* Raise it to 30 an hour and
  100 a day per address. The limits per contact (3 an hour, 10 a day) and the
  overall email cap still hold.
- (b) Keep it. Residents then sign in on mobile data, where carriers'
  shared addresses can still collide.

### D7. Press notices for the owner

Each press sends "opened by Dana" to every full-home phone (`people.js:1052`).
The hub sends Web Push straight to the push service, with no daily cap, so
nothing is dropped. At 200 people it's simply hundreds of notices a day.
Muting is per person, 200 at most.

- (a) *(recommended)* A per-phone "Press notices" switch in the People
  screen's ⋯ menu, next to Limits.
  - When it's off, this phone drops `gateOpenedByPerson` in
    `lib/alerts/alert_push.dart`.
  - The 20:00 digest, "left open" and every other notice still come.
  - App only, no Engine change. Muting then isn't needed, so its 200 stays.
- (b) A switch per gate in the Engine, for all phones at once. That's an
  Engine release.
- (c) Leave it.

### D8. Gate history depth

A press writes up to two rows (the press and the opening). At 200 people,
the 300 rows cover about a day, or less. The server also logs presses
(`people_presses`), but no owner screen reads them (`press.mjs:198-199`).

- (a) *(recommended)* Keep 300 for now, and look at it with the first big
  home.
- (b) A longer history: more rows on the hub, sent to the app in pages. That
  is new Engine and app work, which belongs with the building plan.

### D9. When to build Part 2

- These changes make one big home work inside People.
- The building plan (a separate resident app, committee admin, a yearly fee;
  `gate-buildings-plan.md`, gated on B0.5) stays gated.
- The owner's rule of 2026-12-08 says no new gate features before the first
  installs.
  - Part 1 is polish.
  - D3, D4 and D7 are limits and one switch.
  - The join link and pasting a list are new features, so they wait.

- (a) *(recommended)* Build Part 2 when a real 200-person gate is agreed:
  D3, D4 and D7 in one release, and D5 and D6 as configuration on the day it
  starts.
- (b) Build D3, D4 and D7 now, so they're ready.

## Owner decisions

| | Question | Recommended |
| --- | --- | --- |
| D1 | A signed-out owner's way back in | (a) Settings › Gate access also when signed out, on a phone that was signed in |
| D2 | One name | (a) "People" in the app, translated; "ZigDash" outside the app |
| D3 | Presses per gate | (a) two bigger Limits choices, up to 240/h · 2,000/day |
| D4 | State answers | (a) a quarter of the day cap, at least 50 |
| D5 | Emails and invites | (a) Resend Pro and a per-home allowance, when a big home is real |
| D6 | Sign-ins per address | (a) 30 an hour, 100 a day, with D5 (a) |
| D7 | Press notices | (a) a per-phone switch |
| D8 | History depth | (a) keep 300 |
| D9 | When Part 2 is built | (a) when a 200-person gate is agreed |

D1 and D2 are needed to build Part 1. The others are needed only for Part 2.

## Not in this plan

- Gates per person (later).
- Sharing other devices (cancelled).
- The videos (stopped).
- Widgets and shortcuts for members (put off until the first installs).
- Notices on iPhone (the owner's choice).
- A join link and pasting a list (D5 (c)).
- Moving the relay off the shared Caddy.
- A second copy of `~/keys` off this laptop.
- WAL for SQLite.
- Device attestation.

## Counts and policy

- No new event. Nothing new is sent to any server:
  - search runs on the phone;
  - the Settings flag and D7's switch stay on the phone;
  - the link page's time left is worked out on the server from what it
    already keeps.
- So Part 1 changes no line of `store/PRIVACY.md`, and neither do D3 to D8.
  - The policy names Resend already (`:304`, `:648`), and Pro is the same
    company.
  - If D2 (a) is chosen, check the policy for the word "ZigGate" with the
    change. Today it has none.

## Steps

Each step is its own commit, tests first, on a branch from main.

- **A (app):** changes 1 to 3, plus 4 and 5 as decided.
- **B (server):** change 6, plus change 5's sender and texts if D2 (a) is
  chosen. Deployed only with the owner's OK.
- **C (site):** change 7, with the owner's OK.
- **D (Part 2):** only after D9.

Then, for A and B:
1. Neon scores the built work, 9 or more.
2. Emulator screenshots with made-up data:
   - the People screen with 250 members, in English and Hebrew;
   - a search for "12";
   - an empty search;
   - the Limits chips;
   - the code step;
   - Settings signed out.
3. The version bump, the changelog and the AAB. The owner uploads.
4. iOS gets A with the next iOS merge.

If a step slips, the steps before it still ship.

## Tests

App (widget tests with the existing People fakes):
- **250 made-up members.** Names with apartment numbers, in Hebrew and
  English, plus 30 invites and 5 links:
  - sections in the new order, with their counts;
  - the owner first, then natural A→Z ("3 Avi" before "12 Dana");
  - row 200 isn't built before it is scrolled to.
- **The search field:**
  - hidden at 10 rows, shown at 11;
  - "12" filters every section;
  - an invite is found by its email, and a link by its label;
  - "Nobody found";
  - × clears the field and the full list comes back.
- **Labels.** The extended Invite button, "12/h · 60/day" in English and
  Hebrew, and "Turn on remote control".
- **The code step.** "Send a new code" calls start again, and "Change email"
  goes back to the email step.
- **D1.** The row shows when signed out with the flag set, and stays hidden
  without the flag. After a sign-in, the gate page's People row comes back.

Server (`relay/verifier/test`, `relay/deploy/test`):
- **Health.** 503 with `failing` when:
  - the database is closed;
  - an MQTT client has been disconnected for 40 s (after 10 s it's still
    200);
  - the key is missing.

  200 when everything is up.
- `PRAGMA busy_timeout` reads 2000.
- **Link page.** The time left (days, hours, minutes) in English and Hebrew.
- **Move texts** name the zone.
- **monitor.sh.**
  - The email-cap line alerts.
  - Twelve homes going offline in one run send one message: 10 names and
    "and 2 more".
- All existing verifier and Engine tests pass.

## Risks

- **Members last.** Owners used to seeing People first now see it below
  Invited and Links. A family home's screen shows everything at once, so it
  matters only for big homes, which is where it helps.
- **The health check alerts more.** That's the point, but a false alarm
  costs the owner's attention. `monitor.sh` alerts on the first failing run,
  so the 30 s grace for MQTT keeps a broker restart quiet. A test covers a
  disconnect of 10 s (200) and one of 40 s (503).
- **The name change (D2).** Owners who learned "Gate access" find "People" in
  Settings. The email sender's new name could look like a different
  sender to someone who got "ZigGate" emails before. Few people have them
  so far.
- **D3 raises what a misused server could do.** It means up to 240 presses
  an hour instead of 60. It needs the security re-score before release.

## Effort

- A: about 3 to 4 evenings.
- B: about 2.
- C: minutes.
- Part 2:
  - D3 and D4: about 1 to 2 evenings, plus the security re-score;
  - D7: about 1;
  - D5 and D6: about 1 for the allowance, plus $20 a month.
