# People: search, polish and 200 people

Status: plan, revision 1, 2026-12-14. Not scored yet. Nothing built.

## What was asked

- On 2026-12-14 the owner asked whether People is ready for paying customers.
  Neon reviewed it. The owner answered the review with:
  - "yes", meaning: plan the small fix batch;
  - "also people should support about 200 people, probably we need search";
  - "also maybe note for each person like what apartment? or we can do it
    on the name".
- This plan has three parts, so the small batch doesn't wait for the bigger
  questions:
  - **Part 0**: a site fix that's broken in production today (change 0).
  - **Part 1**: the small batch, plus search and a list that stays fast with
    200 people. App and server only. It can ship alone.
  - **Part 2**: the limits a home of about 200 people hits, as numbered
    decisions for the owner.

## The apartment: put it in the name

There's no new field. The name the owner gives each person is already kept
per home:
- it is typed at Invite (`people_add_screen.dart:98`, at most 40 characters;
  `cleanName`, `invites.mjs:78`);
- it can be changed later (`PATCH /v1/people/members`, the member's row);
- it travels with each press (`press.mjs:180`), so the gate's history on the
  hub shows it.

The hub keeps the first 24 characters of a name (`GATE_NAME_MAX`,
`hub/src/gates.js:78`; cut in `gateName`, `:2167`). So **put the apartment
first**: "12 Dana Levi", not "Dana Levi, apartment 12". Search (change 1)
finds "12".

## What is true today (checked in the code, main c0b98092, and on zigdash.app)

### iPhone and the site

- People and gates are live on iPhone since iOS 3.12.1 (153), 2026-12-08.
  There are no notices on iPhone (the owner's choice). That release is on the
  local branch `ios/merge-3.12`, not on main.
- **The iPhone link file is gone from production.** Checked 2026-12-14:
  - `https://zigdash.app/.well-known/apple-app-site-association` answers
    **404**. On 2026-12-08 it answered 200.
  - So an invite link on an iPhone opens the web page, not the app.
- **The live invite page still tells iPhone users "Gate invites open on
  Android for now. ZigGate on iPhone is coming soon."**
  (`landing/i/index.html:34`, `landing/assets/invite.js:11`, both live).
- Why:
  - The link file (1f6494c1) and the new invite text (38a72700, "Install
    ZigDash, then tap the link in your invite again.") exist only on the
    local branch `site/ios-invite`, from 47bc78c9.
  - Main never had them. A deploy of `landing/` from main after 2026-12-08
    replaced the site without the file. The deploy is manual with `wrangler`
    and ships the whole folder.
  - Main has 4 site changes since 47bc78c9: the gate-opener page, its photo,
    and two Hebrew pages. A deploy from `site/ios-invite` would roll those
    back.
- The invite's universal link has never been tried on a real iPhone.

### People screen (`lib/features/people/people_screen.dart`)

- One `ListView(children: …)` (`:766`). Its sections, in order:
  - Waiting (`:784`);
  - People (`:826`);
  - Invited (`:837`);
  - Links (`:852`), with "New link" as the section's first row.
- No search.
- The order is the server's: owner first, then the order people joined
  (`relay/verifier/people.mjs:374`). The app doesn't sort.
- The + button (`:746`) has only a tooltip, "Invite" (`peopleInviteAdd`).

### Labels

- The Limits screen's chips read "12/60" (`peopleLimitsChip`,
  `app_en.arb:2721`; `people_limits_screen.dart:127`).
- With remote control off, People shows one button, "Remote control"
  (`people_route.dart:239`, `l10n.remoteTitle`). "Turn on remote control"
  already exists as `remoteSetUp` (`app_en.arb:1767`).

### Codes and signing in

- **Neither code step can send a new code.**
  - The owner's step (`people_on_screen.dart:581-593`) has the code field and
    Sign in. It has no way back to the email.
  - The invited person's step (`people_invite_screen.dart`) has the same.
    Its back button goes back to the email (`:106-113`).
  - "Not you? Sign in again" (`peopleNotYou`) is for a different person
    (`_signInAgain` signs out). It doesn't send a code.
- **A signed-out owner has one way back:**
  - Settings › add a home › "Invited to a gate? Sign in"
    (`setup_screen.dart:782`).
  - Settings › Gate access shows only when signed in
    (`settings/screens/settings_screen.dart:163`).
  - The gate page's People row hides when signed out (`people_gate_row.dart`,
    rule 6). `docs/design/people-navigation.md` left this out on purpose
    ("Not in this plan").
- **Owners end up signed out by:**
  - a new phone, a reinstall, or a restore. People's sign-in and device key
    live in secure storage, which backups and transfers leave out
    (`android/app/src/main/res/xml/backup_rules.xml`,
    `data_extraction_rules.xml`);
  - on a restored install, the kept People homes (`people_homes`) are
    forgotten too (`lib/core/storage/install_binding.dart:38-40`);
  - the server ending a session (90 days unused).

### One feature has four names

- "People": the title, kept in English in all 13 languages (`peopleTitle`).
- "Gate access": the Settings row, the sign-in screen's title and the
  notification channel (`peopleGateAccess`, `peopleNoticesChannel`).
- "ZigGate":
  - the email sender, `'ZigGate <codes@zigdash.app>'`
    (`relay/verifier/server.mjs:289`);
  - the invite page.
- "your ZigDash gate": the move warnings (`support.mjs:155-162`).

### Server operations

- **SQLite** opens with no pragmas (`server.mjs:311`). It's one synchronous
  connection, so only the nightly `sqlite3 .backup` (`backup-db.sh`) can hold
  a lock against a write.
- **`/v1/health` always answers 200** (`server.mjs:1134`), and that's
  deliberate. Two tests say it stays 200 when an MQTT login fails
  (`relay/verifier/test/svc.test.mjs:167`, `presence.test.mjs:157`). Two
  outside checks read it through Caddy:
  - `monitor.sh` (every 5 minutes; it alerts on the first failing run, at most
    once an hour, `monitor.sh:2-9`);
  - the uptime Worker (`tool/uptime-worker/wrangler.toml:19`).

  No app reads it.
- **The owner's commands** (`cli.mjs`) reach the server over a private admin
  socket (`ADMIN_SOCKET`, `server.mjs:48`). `monitor.sh:129` already runs
  `cli.mjs homes status --json` that way.
- **Nobody hears about the email cap.** Its log line (`signin.mjs:333`, "over
  30 an hour or 90 a day in all…") doesn't match `monitor.sh`'s alert pattern,
  `verifier: email (not sent|refused)` (`:246-248`).
- **`monitor.sh:165-185` sends one Telegram message for each home that goes
  offline**, so a relay blip sends one message per home.
- **Times use Israel's time zone.** The link page (`links.mjs:211-214`, "The
  Homes are in Israel for now") and the move texts (`support.mjs:128`, `:579`)
  print them that way.

## Part 0: the site (urgent, separate from the rest)

### 0. Put the iPhone link file and the invite text on main, then deploy

- A pull request onto main with 1f6494c1 (the link file and its `_headers`
  entry) and 38a72700 (the invite text). It's a cherry-pick, so main's four
  newer site changes stay.
- Then deploy `landing/` from main with `wrangler`.
- Check afterwards:
  - the link file answers 200 with `application/json`;
  - the invite page's iPhone text is the new one;
  - the gate-opener page is still the newest one.
- From then on every site deploy comes from main, which has the file.
- This needs the owner's OK twice: for the merge and for the deploy.
- If D2 (a) is chosen, the word ZigGate on the invite page changes later,
  with change 5. This fix doesn't wait for it.

## Part 1: the changes

### 1. Search, order and a list for 200 (app)

- **Search field.** At the top of the People screen, under the home's name,
  when the screen has more than 10 rows in all (waiting, people, invited,
  links). A family home doesn't see it.
  - The hint is "Search", with a clear (×) button.
  - It filters every section as you type, ignoring case. It matches:
    - a person's name (waiting and people);
    - an invite's name and email;
    - a link's label.
  - Digits match anywhere: "12" finds "12 Dana" and "112 Avi".
  - When nothing matches, one line: "Nobody found".
- **Order.**
  - Sections: Waiting, Invited, Links, People. People goes last because it's
    the only list that stays long. Invited shrinks as people join, and Links
    stays short: 20 live at most (`links.mjs:13`). In a family home everything
    fits on one screen, so the new order changes nothing there.
  - Each heading shows its count: "People · 187".
  - Inside a section: the owner first, then A→Z with digits compared as
    numbers. So "3 Avi" comes before "12 Dana", which apartment numbers need.
- **The list.** One `ListView.builder` over a flat list of rows (headings and
  items), with pull-to-refresh as today. Bottom padding keeps the button off
  the last row.
  - At 200 rows the eager list would still work: Flutter lays out only what's
    on screen.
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

### 3. "Send a new code" on both code steps (app)

- Both code steps get one text button under Sign in: "Send a new code".
  - It sends the same start again. The server replaces the last code, and
    keeps its limits: 3 codes an hour and 10 a day per contact
    (`signin.mjs:52`).
  - It is off for 30 s after each send.
  - New string: `peopleCodeAgain` "Send a new code".
- The owner's code step's back button goes back to the email step, as the
  invited person's already does (`people_invite_screen.dart:106-113`). That
  is how to change the email. No new string.

### 4. A way back in for a signed-out owner (app, decision D1)

- (a) *(recommended)* **The gate page's People row**: also shown at home
  when the hub says People is on and this phone is signed out.
  - The tap opens `Routes.peopleSignIn`, the plain sign-in
    (`PeopleInviteScreen` with no token, `people_invite_screen.dart:382`).
  - After sign-in, the row follows its own rules again: People for the
    owner, and hidden for anyone else (rule 6).
  - It covers every way of being signed out, including a fresh install,
    since it reads only the hub.
  - The cost: a family phone at home sees the row too, until it signs in or
    ignores it. Signing in as someone who isn't the owner opens nothing:
    that person's other phones wait for approval as today.
  - Away from home the phone doesn't hear the hub's state, so the row stays
    hidden there.
- (b) **Settings › Gate access with a kept flag.** The row also shows when
  signed out, on a phone that was signed in before. The flag is a new
  preference set at sign-in, outside `install_binding.dart`'s forget list.
  - The flag travels with Android's backups and transfers and with iCloud
    backups, so it covers a server-ended session and a restored phone.
  - It doesn't cover a fresh install, or an iPhone reinstall, which deletes
    the app's data.
- (c) **Settings › Gate access always shown.** Every user sees it, most of
  whom never use People, and curious sign-ins spend the email budget.
- (d) As today.

To check while building: a test where the owner signs in through
`Routes.peopleSignIn` and the gate page's People row comes back.

### 5. One name (app, server, site; decision D2)

- (a) *(recommended)* **"People" in the app, "ZigDash" outside it.**
  - In the app:
    - the Settings row, the sign-in screen's title and the notification
      channel ("Gate access") become "People";
    - the title is translated in each language (he "אנשים"). It's a plain
      word, not a brand;
    - the list heading `peopleMembersList` becomes "Members" (he
      "משתתפים"), so the title isn't repeated just under it.
  - Outside the app, "ZigDash", the name people install:
    - the email sender becomes "ZigDash <codes@zigdash.app>". A display name
      doesn't affect delivery;
    - the invite emails, the invite page and the link page say ZigDash;
    - "ZigGate" stays the name of the install business on the site
      (`/gate-opener/`).
- (b) **"People" in the app, "ZigGate" outside it**, as the brand of the gate.
  The invited person then installs an app with a different name.
- (c) As today.

### 6. Server hardening (verifier and monitor)

- **busy_timeout.** `PRAGMA busy_timeout = 2000` right after the open
  (`server.mjs:311`). During the nightly backup, a write then waits up to 2 s
  instead of failing. WAL stays out: it changes what the backup copies, and
  it's a separate decision.
- **A private deep check. `/v1/health` stays as it is**, so the two tests,
  the uptime Worker and any test server keep their answer.
  - A new admin command, `cli.mjs health --json`, goes over the admin socket,
    as `homes status` does. It answers:
    - whether `select 1` works on the database;
    - each MQTT client the verifier keeps (the service, presence and broker
      admin ones; names to check while building), as connected or not. A
      client counts as down only after 30 s without a connection, so a broker
      restart stays quiet;
    - whether the People key is loaded.
  - `monitor.sh` runs it next to `homes status` and alerts on any part
    that's down, with its own once-an-hour rule.
  - Nothing new is public.
- **Alerts nobody gets today.** `monitor.sh` also alerts on:
  - the email-cap line (`signin.mjs:333`), which is logged once an hour;
  - a dropped notice (`notices.mjs:99`, "notice dropped").
- **One presence message per run.** `monitor.sh:165-185` sends one Telegram
  message listing the homes that went offline (the first 10, then "and N
  more"), and one for the homes back online. The test
  `relay/deploy/test/monitor-presence.sh` changes with it.
- **Times without Israel's clock.**
  - **The link page** (`links.mjs:211-214`) says how long the link still
    works: "Works for 2 more days", "for 5 more hours", "for 40 more
    minutes".
    - The page is rendered for each visit, and the visitor reads it at the
      gate, so it needs no time zone.
  - **The move texts** (`support.mjs:128`, `:579`) keep the date and name the
    zone: "16 Dec 2026, 14:00 (Israel time)" / "(שעון ישראל)".
    - The warning email is read later, so a time left would be wrong by
      then.
    - The operator runs moves, for homes in Israel for now.

## Part 2: 200 people (decisions)

**A condition first.** A gate that moves step by step takes one People press
a minute, whatever Limits says (`people.js:137`, `:1024`). A second pulse
would stop the gate. So Part 2 is for gates wired to the motor's OPEN input,
which takes presses back to back. For a step-by-step gate, a 200-person home
doesn't work at rush hour, and no limit below fixes that. This is install
advice for the gate business, not code.

### Today's limits

| Limit | Today | Where |
| --- | --- | --- |
| Presses per gate | 12 an hour and 60 a day by default; the owner can pick up to 60 an hour and 500 a day | `hub/src/people.js:133-134` |
| Answers that tell the gate's state | free for 60 s after an accepted People press, then 1 per 10 s and 50 a day | `people.js:118-120` |
| The hub's People file | rewritten on every accepted press, holding every press of the last day | `people.js:572-586`, `:1048` |
| Emails for the whole service | 30 an hour and 90 a day (Resend's free plan allows 100 a day); invites get half | `server.mjs:290-291` |
| Invites | 20 a day per home, 30 a day per owner, 10 an hour per sending address | `invites.mjs:51`, `:71`; `signin.mjs:59-61` |
| Sign-ins from one address | 10 an hour and 20 a day | `signin.mjs:52-54` |
| The server's notices to a phone | 30 a day per phone, all kinds together, move warnings too | `notices.mjs:32`, `:41`, `:97-100` |
| Press notices from the hub | one to each full-home phone with gate notices on, for every press | `people.js:904-907`, `:1052` |
| Gate history | 300 events, sent sealed under the relay's 64 KB | `gates.js:66`, `:73` |

These already hold at 200, and stay as they are:
- no cap on members per home;
- the members list comes back in one answer (`invites.mjs:188-198`);
- the hub reads 20 service messages a second (`people.js:130`);
- each person can press 30 times an hour (`press.mjs:31-32`);
- 5,000 presses a day in the digest (`people.js:147`);
- one SQLite connection;
- the relay's queues.

### D3. Presses per gate

When the cap is reached, the gate refuses: "Too many presses for now"
(`app_en.arb:2523`), and the owner gets one notice per gate each hour.
At 200 people, a rush hour can pass 60 presses an hour and a day can pass
500, more so when leaving also needs a press. Then a resident is stuck at
the gate.

- (a) *(recommended)* **Two Limits choices for big homes: 120/h · 1,000/day
  and 240/h · 2,000/day.** The hub's maximum rises to match. The default
  stays 12/h · 60/day, and raising still works only at home, as today.
  - **What the cap protects.** It bounds how often a broken or misused People
    server can press. One press is enough to open, so a higher cap adds
    motor wear, not access.
  - **The same release saves less often.** The hub rewrites its People file
    on every accepted press today, and the file holds the day's presses
    (`people.js:572-586`, `:1048`). At 2,000 a day that's 2,000 rewrites of a growing
    file on the hub's flash. Presses then save at most once a minute, plus on
    stop, as cap refusals already do (`PEOPLE_CAP_SAVE_MS`, `people.js:150`).
    State answers save on each one too (`:801`), and they get the same rule,
    since D4 lets more of them through. A crash then forgets up to a minute
    of counts.
  - This needs an Engine release and a security re-score.
- (b) **Caps per person on the hub.** This doesn't work: the hub can't check
  a person's id, because the server supplies it. Each person is already held
  to 30 an hour by the server.
- (c) Leave it: 60/h · 500/day at most.

### D4. Answers that tell the gate's state

**What the budget protects.** It stops a member from polling the gate all
day to learn whether it's open, and through that when the home is empty.

When the 50 a day are spent:
- a press that would say "May be open already" says "Not pressed";
- and each such press takes a cap slot (`people.js:1057-1063`).

At a busy gate this can run out by midday, and it brings D3's refusals
sooner. At a gate 200 people pass through, its state is no secret to them.

- (a) *(recommended)* **The budget follows the Limits choice:** a quarter of
  the day cap, at least 50 (500 at 2,000/day). It goes in D3's Engine
  release.
  - The 20:00 digest already counts these answers (`stateAnswers`), so the
    first big home shows whether a quarter is right.
  - Family homes keep 50.
- (b) Leave 50.

### D5. Getting 200 people in (emails and invites)

200 people need about 200 invite emails and 200 sign-in codes. Today:
- the whole service has 90 emails a day, and invites get half of them;
- one owner can send 20 invites a day per home and 30 a day in all, at most
  10 an hour from one address.

So one building takes at least 10 days, and crowds out every other owner's
sign-ins. This reopens the owner's choice of 2026-12-05 to stay on Resend's
free plan (`docs/design/people-email-caps.md`: "People doesn't need more than
100 emails a day").

- (a) *(recommended)* **When a 200-person home is real:**
  - Resend Pro: $20 a month for 50,000 emails, with no daily cap (check the
    price on the day);
  - raise `PEOPLE_EMAIL_PER_HOUR` and `PEOPLE_EMAIL_PER_DAY` (env, no code);
  - an allowance for that one home, set by the operator with the admin CLI,
    for example 100 invites a day and 50 an hour. It lifts all three invite
    limits for it: per home, per owner and per sending address. That's new,
    small CLI and server code.

  With all three lifted, the owner types 200 invites in about an hour or two.
- (b) **Stay free.** At least 10 days of invites, with everyone's sign-ins
  sharing the same 90 emails. It doesn't work for a building.
- (c) **A join link for the home, or pasting a list.** These are new
  features: later, and only if a second big home comes.

### D6. Sign-ins from one address

At an evening where residents sign up together on the building's Wi-Fi, or
on one mobile carrier's shared address, the 11th sign-in in an hour gets
"try later". The limit is 10 an hour and 20 a day per address, the owner's
choice of 2026-12-05.

- (a) *(recommended, only together with D5 (a))* **Raise it to 30 an hour and
  100 a day per address.** The limits per contact (3 an hour, 10 a day) and
  the overall email cap still hold.
- (b) **Keep it.** Residents then sign in on mobile data, where carriers'
  shared addresses can still collide.

### D7. Press notices for the owner

The hub sends "opened by Dana" for every press to each full-home phone that
has gate notices on (`people.js:904-907`, `:1052`). Today the only ways to
quiet them are:
- muting each person (200 at most, `people.js:142`);
- turning gate notices off, which also stops "left open", the digest and the
  move warnings.

The hub sends each one as an urgent Web Push, with no daily cap. At 200
people that's hundreds of notices a day.

- (a) *(recommended)* **A per-phone "Press notices" flag on the hub**, kept
  with the phone's gate notices flag (the phones request,
  `gates.js:2096-2110`). The hub skips `gateOpenedByPerson` for phones that
  turned it off.
  - The switch sits in the People screen's ⋯ menu, next to Limits.
  - The digest, "left open" and every other notice still come.
  - It goes in D3's Engine release.
- (b) **The phone drops them** (`lib/alerts/alert_push.dart`, `onMessage`).
  App only, but each urgent push then shows nothing. Google's push service
  can lower the priority of an app whose urgent messages show nothing, and
  that would delay "left open" too.
- (c) Leave it.

### D8. The server's notices on a joining day

Each accepted invite sends the owner's phones an `invite_accepted` notice
(`notices.mjs:24`). All the server's notices share 30 a day per phone,
including the ownership move warnings (`notices.mjs:32`). On a day 50 people
join, the owner's phones stop getting any server notice after 30. The hub's
own move notices and the emails still go out.

- (a) *(recommended)* **Move warnings never count toward the 30.**
  `invite_accepted` stops after 10 a day per phone, and the People screen
  shows who joined. Server only.
- (b) Leave it.

### D9. Gate history depth

A press writes up to two rows: the press and the opening. At 200 people the
300 rows cover about a day, or less. The server also logs presses
(`people_presses`), but no owner screen reads them yet (`press.mjs:198-199`).

- (a) *(recommended)* **Keep 300 for now**, and look at it with the first
  big home.
- (b) **A longer history:** more rows on the hub, sent to the app in pages.
  That's new Engine and app work, and it belongs with the building plan.

### D10. When to build Part 2

- These changes make one big home work inside People.
- The building plan stays gated on B0.5. It's a separate resident app,
  committee admin and a yearly fee: `docs/growth/gate-buildings-plan.md` on
  the local branch `plan/gate-buildings`.
- The owner's rule of 2026-12-08 is no new gate features before the first
  installs:
  - Part 1 is polish;
  - D3, D4, D7 and D8 are limits, one switch and a notice rule;
  - the join link and pasting a list are new features, so they wait.

- (a) *(recommended)* **Build Part 2 when a real 200-person gate is
  agreed**, with an OPEN input: D3, D4 and D7 in one Engine release, D8 with
  it, and D5 and D6 as configuration on the day it starts.
- (b) **Build D3, D4, D7 and D8 now**, so they're ready.

## Owner decisions

| | Question | Recommended |
| --- | --- | --- |
| D1 | A signed-out owner's way back in | (a) the gate page's People row at home, when signed out |
| D2 | One name | (a) "People" in the app, translated; "ZigDash" outside it |
| D3 | Presses per gate | (a) two bigger Limits choices, up to 240/h · 2,000/day, saving once a minute |
| D4 | State answers | (a) a quarter of the day cap, at least 50 |
| D5 | Emails and invites | (a) Resend Pro and a one-home allowance, when a big home is real |
| D6 | Sign-ins per address | (a) 30 an hour and 100 a day, with D5 (a) |
| D7 | Press notices | (a) a per-phone flag on the hub |
| D8 | Server notices on a joining day | (a) move warnings exempt; at most 10 "joined" a day |
| D9 | History depth | (a) keep 300 |
| D10 | When Part 2 is built | (a) when a 200-person gate with an OPEN input is agreed |

Change 0 needs only the owner's OK. D1 and D2 are needed to build Part 1;
the rest only for Part 2.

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

- No new event, and nothing new is sent to any server.
  - Search runs on the phone.
  - D1 reads only what the phone already hears from the hub.
  - The link page's time left is worked out on the server from what it
    already keeps.
- So Part 1 changes no line of `store/PRIVACY.md`.
- D7's flag is one more field in the phones entry the hub already keeps.
  The policy's line on the hub's gate phones gets "and whether it wants
  press notices" with that release.
- D3, D4, D5, D6, D8 and D9 change no stored data. The policy names Resend
  already (`:304`, `:648`), and Pro is the same company.
- If D2 (a) is chosen, check the policy for the word "ZigGate" in the same
  change. Today it has none.

## Steps

Each step is its own commit, tests first, on a branch from main.

- **0 (site):** change 0, now, with the owner's OK.
- **A (app):** changes 1 to 3, plus 4 and 5 as decided.
- **B (server):** change 6, plus change 5's sender and texts if D2 (a) is
  chosen. Deployed only with the owner's OK.
- **C (Part 2):** only after D10.

Then, for A and B:
1. Neon scores the built work, 9 or more.
2. Emulator screenshots with made-up data:
   - the People screen with 250 members, in English and Hebrew;
   - a search for "12";
   - an empty search;
   - the Limits chips;
   - both code steps;
   - the gate page signed out, if D1 (a).
3. The version bump, the changelog and the AAB. The owner uploads.
4. iOS gets A with the next iOS merge.

If a step slips, the steps before it still ship.

## Tests

App (widget tests with the existing People fakes):
- **250 made-up members.** Names with apartment numbers, in Hebrew and
  English, plus 30 invites and 5 links:
  - sections in the new order, with their counts;
  - the owner first, then natural A→Z ("3 Avi" before "12 Dana");
  - row 200 isn't built before it's scrolled to.
- **The search field:**
  - hidden at 10 rows, shown at 11;
  - "12" filters every section;
  - an invite is found by its email, and a link by its label;
  - "Nobody found";
  - × clears it and the full list comes back.
- **Labels.** The extended Invite button, "12/h · 60/day" in English and
  Hebrew, and "Turn on remote control".
- **Code steps.**
  - "Send a new code" calls start again and is off for 30 s.
  - The owner's back button returns to the email step.
- **D1 (a).**
  - Signed out, at home, the hub says on: the row shows.
  - Away, or the hub says off: no row.
  - After the owner signs in through `Routes.peopleSignIn`: the row opens
    People.

Server (`relay/verifier/test`, `relay/deploy/test`):
- **`cli.mjs health --json`:**
  - the database, each MQTT client and the key are reported;
  - a client disconnected for 10 s still counts as up, and one disconnected
    for 40 s as down.
- `/v1/health` is unchanged: the existing tests still pass.
- `PRAGMA busy_timeout` reads 2000.
- **Link page.** The time left (days, hours, minutes) in English and Hebrew.
- **Move texts** name the zone.
- **monitor.sh.**
  - The email-cap line alerts, and so does a dropped notice.
  - Twelve homes going offline in one run send one message: 10 names, then
    "and 2 more".
- All existing verifier and Engine tests pass.

## Risks

- **Members last.** Owners used to People at the top find it below Invited
  and Links. A family home shows everything at once, so it changes only big
  homes, where it helps.
- **D1 (a) on family phones.** A family phone at home sees a People row it
  can't use. One tap explains it, through the sign-in screen, but it's one
  more row on the gate page for that phone.
- **The name change (D2).** Owners who learned "Gate access" find "People"
  in Settings. People who got emails from "ZigGate" before could take
  "ZigDash" for a different sender, though few have them so far.
- **D3 raises what a misused server could do**, from 60 presses an hour to
  240. It needs the security re-score before release.
- **Change 0 again.** Until every site deploy comes from main, a deploy from
  an old branch can drop the link file or roll the site back. The memory note
  on the site gets this rule.

## Effort

- 0: under an hour, after the OK.
- A: about 3 to 4 evenings.
- B: about 2.
- Part 2:
  - D3, D4 and D7 (Engine): about 2 to 3 evenings, plus the security re-score;
  - D8: about 1;
  - D5 and D6: about 1 for the allowance, plus $20 a month.
