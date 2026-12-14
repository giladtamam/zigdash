# People: search, polish and 200 people

Status: plan, revision 2.5, 2026-12-14. Nothing in Parts 1 and 2 is built.

- **Part 0 is done.** PR #112 was merged (main 800e5f3b) and deployed on
  2026-12-14, with the owner's yes. Checked after the deploy:
  - the iPhone link file answers 200 `application/json`;
  - Apple's CDN serves it;
  - the invite page has the new iPhone text in English and Hebrew;
  - the gate-opener page is unchanged.
- **The owner, 2026-12-14: "No need more paid service this point".** So
  Resend Pro is out, and D5 now plans within the free email plan.
- **Scores so far (Neon):**
  - revision 1: 5.5 overall;
  - revision 2: 8 overall;
  - revision 2.1: 8.5 overall;
  - revision 2.2: 8.5 overall;
  - revision 2.3: 9.5 for Part 1, 9.5 for Part 2, 9.5 overall, with no
    blocking issues and no wrong facts.
- **Revisions 2.1 to 2.3** fixed the earlier blocking issues:
  - D1 (a) keys on the People device key, with no new flag;
  - D2 (a) keeps "People" the same in every language;
  - change 4 lists every sign-in case in a table:
    - a phone with no hub still reaches its gate;
    - the demo home doesn't count as a hub;
    - the screen never closes by itself;
  - D7 (c) needs an Engine release, since the hub doesn't publish who is
    muted.
- **Revision 2.4** moved push's "register again" into the People homes
  refresh. Neon's re-check scored it 8.5 for Part 1, 9.5 for Part 2 and 8.5
  overall. A phone with a hub, closed while it waited, has no People homes,
  so no screen of its own refreshes them.
- **Revision 2.5 scored 9.5 for Part 1, 9.5 for Part 2 and 9.5 overall**
  (Neon, at 0182b12d), with no blocking issues and no wrong facts. It
  changed two things:
  - At start, when the kept waiting flag is set, the app refreshes People
    homes once. A phone approved while the app was closed gets its homes and
    its push back, whatever screen it opens on.
  - The reason for "register again" names the one case that needs it: a
    person the operator revoked, who signs in again on the same phone.

  Since then, only two citations were made exact and one optional cleanup
  was noted.

## What was asked

- On 2026-12-14 the owner asked whether People is ready for paying customers.
  Neon reviewed it. The owner answered the review with:
  - "yes", meaning: plan the small fix batch;
  - "also people should support about 200 people, probably we need search";
  - "also maybe note for each person like what apartment? or we can do it
    on the name".
- Then, about Resend Pro: "No need more paid service this point".
- The plan has three parts:
  - **Part 0:** the site fix (done).
  - **Part 1:** the small batch, plus search and a list for 200 people. App
    and server only. It can ship alone.
  - **Part 2:** the limits a home of about 200 people hits, as numbered
    decisions for the owner.

## The apartment: put it in the name

There's no new field. The name the owner gives each person is already kept
per home:
- it is typed at Invite: at most 40 characters (`people_add_screen.dart:98`,
  `cleanName` at `invites.mjs:78`);
- it can be changed later (`PATCH /v1/people/members`, the member's row);
- it travels with each press (`press.mjs:180`), so the gate's history on the
  hub shows it.

The hub keeps the first 24 UTF-16 units of a name (`GATE_NAME_MAX`,
`hub/src/gates.js:78`; cut in `gateName`, `:2167`, which keeps surrogate
pairs whole). A Hebrew or Latin letter is one unit. So **put the apartment
first**: "12 Dana Levi", not "Dana Levi, apartment 12". Search (change 1)
finds "12".

## What is true today (checked in the code, main 800e5f3b)

### People screen (`lib/features/people/people_screen.dart`)

- One `ListView(children: …)` (`:766`). Its sections, in order:
  - Waiting (`:784`);
  - People (`:826`);
  - Invited (`:837`);
  - Links (`:852`): "New link" first, then live links, then the links that
    ended in the last 30 days, shown greyed. The server returns every ended
    link from those 30 days, with no count limit (`links.mjs:372`). Only live
    links are capped, at 20 (`LIVE_LINKS`, `links.mjs:48`).
- No search.
- The order is the server's: owner first, then the order people joined
  (`relay/verifier/people.mjs:374`). The app doesn't sort.
- The + button (`:746`) has only a tooltip, "Invite" (`peopleInviteAdd`).
  While an invite is being sent, it shows a spinner (`:750-761`).

### Labels

- The Limits screen's chips read "12/60" (`peopleLimitsChip`,
  `app_en.arb:2721`; `people_limits_screen.dart:127`). The choices are fixed
  in the app (`peopleCapChoices`, `people_limits_screen.dart:25-32`).
- With remote control off, People shows one button, "Remote control"
  (`people_route.dart:239`, `l10n.remoteTitle`). "Turn on remote control"
  already exists as `remoteSetUp` (`app_en.arb:1767`).

### Codes and signing in

- **Neither code step can send a new code.**
  - The owner's step (`people_on_screen.dart:581-593`) has the code field and
    Sign in, and no way back to the email.
  - The invited person's step (`people_invite_screen.dart`) has the same, but
    its back button returns to the email (`:106-113`).
  - "Not you? Sign in again" (`peopleNotYou`) signs out, for a different
    person (`_signInAgain`). It sends no code.
- **A signed-out owner has one way back:**
  - Settings › add a home › "Invited to a gate? Sign in"
    (`setup_screen.dart:782`).
  - Settings › Gate access shows only when signed in
    (`settings/screens/settings_screen.dart:163`).
  - The gate page's People row hides when signed out (`people_gate_row.dart`,
    rule 6). `docs/design/people-navigation.md` left this out on purpose.
- **That one way back misroutes an owner.** The plain sign-in
  (`PeopleInviteScreen` with no token) opens the first home in the list when
  the person has no shared home, and that can be the owner's own
  (`people_invite_screen.dart:194-200`). It then opens it with `context.go`
  on the member's screen (`Routes.peopleHome`), and that screen becomes the
  start screen (`people_home_screen.dart:48-49`).
- **What a sign-in gets back depends on the phone.**
  - **The same phone**, after the server ended the session (90 days unused)
    or a manual sign-out, is still approved, so the owner is straight back.
    - A sign-out ends only the session, on the server
      (`relay/verifier/people.mjs:609-613`) and on the phone (`signOut`,
      `people_account.dart:57`, then `forgetSession`,
      `people_client.dart:506-508`).
    - The device key stays in secure storage.
    - Only Delete my account drops the key (`forgetDevice`, `:526-540`).
  - **A new phone, a restore, or a reinstall on Android:** secure storage
    doesn't come along, so the phone gets a new device key.
    - Android leaves it out of backups and transfers
      (`android/app/src/main/res/xml/backup_rules.xml`,
      `data_extraction_rules.xml`).
    - On iPhone, People's keychain items are "this device only"
      (`first_unlock_this_device`, `people_client.dart:46-48`), so they never
      move to another iPhone.
    - An iPhone reinstall can keep its keychain items, so it may come back as
      the same phone.

    A person who already has phones or homes gets a new phone as **pending**
    (`relay/verifier/signin.mjs:466-470`).
    - `GET /v1/people/home` then lists no homes.
    - The sign-in shows "Waiting for the owner to approve this phone".
    - Another approved owner phone has to approve it. An owner can't approve
      their own pending phone from it (`invites.mjs:208`).
    - If it was the owner's only phone, only the operator's owner-phone move
      (`support.mjs`) brings it back.
  - On a restored install, the kept People homes (`people_homes`) are
    forgotten as well (`lib/core/storage/install_binding.dart:38-40`).

### "ZigGate" where people see it

- The verifier:
  - the email sender, `'ZigGate <codes@zigdash.app>'` (`server.mjs:289`).
    `PEOPLE_EMAIL_FROM` can override it; the compose file doesn't set it;
  - the sign-in notice (`signin.mjs:132`, `:139`);
  - the code email (`:154-159`);
  - the SMS text (`:168`; SMS is off);
  - the invite email (`:183-185`);
  - the move email subjects (`support.mjs:171-172`). Their bodies say "your
    ZigDash gate" (`:155-162`).
- The invite page: its title and lead (`landing/i/index.html:6`, `:28`;
  `landing/assets/invite.js:8`, `:20`).
- The app: `peopleRevoked`, "This phone was removed from ZigGate."
  (`app_en.arb:2495`, all 13 languages).
- The link page already says ZigDash (`links.mjs:195`).
- **Other names:**
  - "People" is the feature's name. All 12 other languages keep it in
    English in the same 12 strings (`app_he.arb:2094`, `:2113`, `:2121`,
    `:2150`, `:2212`, `:2221-2224`, `:2242-2243`, `:2266`):
    - the title (`peopleTitle`);
    - turning it on and off;
    - the owner's delete warning;
    - "not open to People" on a link;
    - four notice texts;
    - two history labels;
    - remote control's start-over question.
  - The members heading (`peopleMembersList`) is a plain word. It's
    translated in every language (he "אנשים"), and in English it's "People",
    the same as the title above it.
  - "Gate access" is this person's own account, used in four places:
    - the Settings row;
    - the account screen (`people_account_screen.dart:93`);
    - the plain sign-in's title (`people_invite_screen.dart:382`);
    - the notification channel.
  - The deletion path names it: the policy, "Settings › Gate access › Delete
    my account" (`store/PRIVACY.md:690`), and the 13 `landing/delete-account/`
    pages, each in its language.

### Server operations

- **SQLite** opens with no pragmas (`server.mjs:311`). It's one synchronous
  connection, so only the nightly `sqlite3 .backup` (`backup-db.sh`) can hold
  a lock against a write.
- **`/v1/health` always answers 200** (`server.mjs:1134`). That's on purpose:
  two tests say it stays 200 when an MQTT login fails
  (`relay/verifier/test/svc.test.mjs:167`, `presence.test.mjs:157`).
  - `monitor.sh` reads it through Caddy, and so does the uptime Worker
    (`tool/uptime-worker/wrangler.toml:19`). No app reads it.
- **The owner's commands** (`cli.mjs`) reach the server over a private admin
  socket (`ADMIN_SOCKET`, `server.mjs:48`).
  - An op is two words, group and verb (`cli.mjs:83-84`).
  - Every op except `homes status` is written to `people_audit`, which is
    kept 24 months (`server.mjs:1334`).
  - `monitor.sh:129` runs `homes status --json` every 5 minutes.
- **`monitor.sh` runs every 5 minutes.** `health` and `mqtt` alert at most
  once an hour; every other check alerts at most once a day
  (`monitor.sh:86-89`).
- **Nobody hears about the email cap.** Its line (`signin.mjs:333`) doesn't
  match the alert pattern, `verifier: email (not sent|refused)`
  (`monitor.sh:246-248`).
- **Presence.** A home is told when its hub has been offline for 30 minutes
  (`PRESENCE_OFFLINE_SECONDS`, `monitor.sh:29`). Each one gets its own
  message (`monitor.sh:169-185`), named by a 6-character id. So a relay
  outage longer than 30 minutes sends one message per installed home.
- **Times use Israel's time zone.** The link page (`links.mjs:211-214`) and
  the move texts and page (`support.mjs:128`, `:579`) print them that way.
  The page at `:579` builds its own formatter instead of using `moveDate`.

## Part 0: the site (done 2026-12-14)

Main never had the iPhone link file, so a deploy of `landing/` from main had
dropped it, and invite links on iPhone opened the web page.

PR #112 put 1f6494c1 (the file and its `_headers` entry) and 38a72700 (the
invite text) on main, on top of main's 7 newer site commits. Then
`landing/` was deployed from main. From now on the site is deployed only from
main.

## Part 1: the changes

### 1. Search, order and a list for 200 (app)

- **The search field.**
  - It's pinned above the list, not a row inside it, so it stays reachable
    and keeps focus while 200 rows scroll: a `Column` with the field, then
    `Expanded(RefreshIndicator(ListView.builder(…)))`.
  - It shows when the screen has more than 10 rows: waiting, invited, live
    links, people and ended links. "New link" doesn't count. A family home
    doesn't see it.
  - The hint is "Search", with a clear (×) button.
  - It filters every section as you type, ignoring case. It matches:
    - a person's name (waiting and members);
    - an invite's name. Not its address: the server sends only a masked one
      (`contact_masked`, `invites.mjs:288-290`);
    - a link's label.
  - Digits match anywhere: "12" finds "12 Dana" and "112 Avi".
  - "New link" hides while there's text in the field, and so does any
    heading with nothing under it. When nothing matches, there's one line:
    "Nobody found".
- **The order.**
  - Waiting, Invited, Links, Members, Ended links.
    - Links holds "New link" and the live links (20 at most).
    - The ended links, which can be many, move to their own section at the
      bottom.
    - Members sits after Links because it's the long list.
  - In a family home everything still fits on one screen.
  - **Each heading shows its count**, when there's at least one: "Members ·
    187".
    - Links counts only the live links, so with none it reads "Links".
    - "New link" isn't counted.
  - **The members heading becomes "Members" in English**
    (`peopleMembersList`), so the screen doesn't say "People" twice. The
    other 12 languages already use their own word (he "אנשים") and stay.
  - **Inside a section:**
    - Waiting, Invited and Members go A→Z by name, with digits compared as
      numbers, so "3 Avi" comes before "12 Dana". In Members the owner comes
      first.
    - Links and Ended links keep the server's order, newest first
      (`links.mjs:372`).
- **The list.**
  - One `ListView.builder` over a flat list of rows (headings and items),
    with pull-to-refresh as today, and bottom padding so the button doesn't
    cover the last row.
  - At 200 rows the eager list would still work, since Flutter lays out only
    what's on screen. The builder costs nothing extra once the rows are one
    flat list, and it keeps 1,000 rows fine.
- **New strings** (13 languages, AI translations):
  - `peopleSearch`, "Search";
  - `peopleSearchNone`, "Nobody found";
  - `peopleLinksEnded`, "Ended links".

  Changed: `peopleMembersList`, in English only.

### 2. Clearer labels (app)

- **The + button** becomes `FloatingActionButton.extended`, with the + icon
  and "Invite" (`peopleInviteAdd`, no new string). While sending, the spinner
  takes the icon's place, as today.
- **The Limits chips** read "12/h · 60/day" (`peopleLimitsChip`, 13
  languages; he "12 בשעה · 60 ביום").
- **With remote control off**, the button says "Turn on remote control"
  (`remoteSetUp`, already translated).
- **A "busy" press** says "Just pressed" (`peoplePressBusy`, 13 languages; he
  "נלחץ הרגע") instead of "Busy. Try again".
  - Every busy answer means the gate was pressed moments ago: within 3 s on
    any gate (`GATE_BUSY_MS`, `gates.js:46`, checked at `:974`), or within
    60 s on a step-by-step gate (`people.js:1024`).
  - "Try again" asks for a retry that is either refused again or, on a
    step-by-step gate a minute later, would stop it.

### 3. "Send a new code" on both code steps (app)

- **The button.** Both code steps get one text button under Sign in, "Send a
  new code". New string: `peopleCodeAgain`.
  - It calls the step's own send again (`_sendCode`,
    `people_on_screen.dart:320`), with the same email. The server replaces
    the last code and keeps its limits:
    - 3 codes an hour and 10 a day per contact (`NUMBER_LIMITS`,
      `signin.mjs:87`);
    - for the owner's start, also 3 an hour and 10 a day per home
      (`HUB_START_LIMITS`, `:90`).
  - It's off for 30 s after each send, including the first one that opened
    the step.
  - A new code clears the code field.
  - The timer stops when the screen goes.
- **The owner's back button** goes back to the email step, as the invited
  person's does (`people_invite_screen.dart:106-113`). That's how to change
  the email.
  - It uses `PopScope` as `people_add_screen.dart:122-125` does. On the code
    step, back goes to the email step, and it does nothing while a call is
    running.
  - No new string.

### 4. A way back in for a signed-out owner (app, decision D1)

This is mainly about **the same phone**, after the server ended its session
or a manual sign-out: only then can an owner get back in alone. **A new
phone**, a restore, or a reinstall on Android comes back pending, as today.
Another owner phone approves it, or the operator's owner-phone move does, if
it was the owner's only phone. The pending step already says so.

- **First, the fix every option needs: on a phone with a hub of its own, the
  plain sign-in never opens a home the person owns.**
  - **Today**, with no invite, it opens the first shared home. When there's
    none, it opens the first home in the list (`list.firstOrNull`,
    `people_invite_screen.dart:194-200`), and every home in the list is then
    the person's own. It opens as a member's screen
    (`context.go(Routes.peopleHome(…))`) and becomes the start screen in
    place of the owner's dashboards.
  - **"A hub of its own"** means a home connection on this phone that isn't
    the demo home (`isDemoConnection`, `demo_service.dart:24`). That's the
    same test the onboarding check uses (`onboarding_provider.dart:63`).
    - The sign-in reads the list the way `people_account.dart:144` does: its
      first value, waiting 2 s at most. A timeout or an error counts as no
      hub, which keeps today's behavior.
    - Only the sign-in without an invite reads it. An invite link works as
      today, and an expired one still shows its own step (`_Step.gone`).
    - After the wait, the screen checks it's still open, as it does after
      its other calls.
  - **What the sign-in does, by where it starts** (changes in bold):

    | Starts from | Phone | A shared home | Only own homes | No home |
    | --- | --- | --- | --- | --- |
    | Setup's "Invited to a gate? Sign in" (`setup_screen.dart:782`), however Setup was opened; or the app's first screen while waiting (`app_router.dart:86-92`) | no hub | opens it | opens the first | waiting, or "nothing shared" |
    | Setup's "Invited to a gate? Sign in", however Setup was opened (Settings › add a home, the home switcher, a dashboard's menu) | hub | opens it | **stops on "nothing shared"** | waiting, or "nothing shared" |
    | Settings › Gate access, back mode (D1 (a)) | hub | **back to Settings** | **back to Settings** | waiting, or "nothing shared" |
    | Settings › Gate access, back mode (D1 (a)) | no hub | opens it | opens the first | waiting, or "nothing shared" |

    - **"Nothing shared"** is the step that reads "No gate is shared with
      you here. If you have an invite, open its link." (`peopleSignInNone`,
      `app_en.arb:2511`; the step at `:350-353`). It shows who is signed in,
      and back leaves it.
    - **"Waiting"** reads "Waiting for the owner to approve this phone"
      (`peopleHomePending`).
  - **Why a hub phone stops instead of going back.**
    - The screen checks homes at once when the person is already signed in
      (`_start`, `:91-98`), so going back would close it as it opens.
    - Stopping shows that the sign-in worked and that no one else's gate is
      shared.
    - Back from there returns to Setup. On a phone with a hub, Setup was
      pushed over the screen before it, so it can go back too
      (`setup_screen.dart:216`). Only the first-run Setup can't, and that's
      a phone with no hub.
  - **Why a phone with no hub still opens the home.** It has no dashboards
    to keep, and that screen is its only way to the gate. A new owner phone
    signing in from the first-run Setup would otherwise stay on Setup.
  - **After a wait ends in approval**, the same row applies, and push
    registers again (`sync(again: true)`).
    - **Why it's needed.** When the operator revokes a person (`people
      revoke`, `support.mjs:417`, then `revokePerson`, `people.mjs:327-333`),
      the verifier drops each of their phones' push registrations
      (`notices.mjs:73-77`).
      - The person can sign in again on the same phone, wait, and be
        approved.
      - That phone may still count its registration as sent
        (`people_push.dart:93-94`), because the revoke only made it forget its
        session (`people_client.dart:735-738`).
      - A brand-new phone's registration, sent while it waits, stays
        (`notices.mjs:7`, `:178`).
      - A revoked phone (`revokePhone`) never comes back, so it doesn't
        matter here.
    - **Where it happens: the refresh that ends the wait.**
      - The kept waiting flag (`PeopleHomes.waiting`,
        `people_homes.dart:163`) is set while a phone waits with no home
        kept. The waiting step shows only then
        (`people_invite_screen.dart:202`).
      - The refresh that finds homes clears it (`people_homes.dart:171-172`,
        through `_keep`, `:136-143`). That refresh now asks push to register
        again.
      - It reads the flag after the answer comes, just before it writes the
        new list. So a sign-out or a fresh sign-in during the call can't
        leave a stale value.
    - **At start, when the flag is set, the app refreshes once.** This goes
      in `main.dart:72-77`, after the account has settled, next to the push
      sync. Otherwise nothing changes at start.
      - **Why at start.** A phone with no hub that was closed while it
        waited reopens on the sign-in (`app_router.dart:86-92`), which
        refreshes anyway. A phone with a hub, or one that tried the demo
        (`demo_service.dart:77-78`), reopens on its dashboards. While the flag
        is set, it has no People homes, so it has no People row, switcher
        entry or tile that would refresh.
      - The refresh brings the homes back too, so a phone approved while the
        app was closed sees its gate at once.
      - Two refreshes at once, the sign-in's and the start's, are harmless.
        Push syncs one at a time, so a second ask only sends the
        registration once more (`people_push.dart:66-77`).
    - **Today:**
      - only the sign-in asks, just before a home opens
        (`people_invite_screen.dart:198-199`);
      - the push listener (`people_push.dart:49-52`) catches only homes kept
        as pending;
      - the start's own `sync()` (`main.dart:75`) sends only what wasn't
        sent before.

      So a person let back in while the app was closed can miss their People
      notices. And a phone with a hub doesn't see its People homes until it
      signs in again.
    - The sign-in's own call before a home opens goes, since the refresh has
      already made it. Its steps stay as they are.
    - **Optional cleanup while building:** a restored backup forgets the
      waiting flag too. `people_waiting` joins `people_homes` and
      `people.push.*` on the forget list (`install_binding.dart:38-40`).
      Without it, the start refresh clears a restored flag by itself.
    - `refresh()` doesn't join a call that's already running. A caller that
      just wrote a home, such as an accepted invite (`added`, then
      `refresh`, `people_invite_screen.dart:227-232`), needs an answer from
      after its write.
- (a) *(recommended)* **Settings › Gate access also shows when signed out,
  on a phone that keeps a People device key.** Its sign-in runs in a "back"
  mode.
  - **When it shows.** Two things must be true:
    - the sign-in state has settled empty: the session is `AsyncData` with
      no value, and is neither loading nor an error;
    - the phone's secure storage holds the device key (`peopleSeedKey`,
      `people_client.dart:26`).
  - **Why the device key.** Only a sign-in writes it (`:666`). Only
    `forgetDevice` removes it (`:526-540`). That runs on Delete my account,
    and when the account turns out to be deleted elsewhere (`accountGone`,
    `people_account.dart:65-68`). So:
    - every phone that ever signed in shows the row, including phones signed
      in on 3.12 before this release;
    - the row hides by itself once the account is gone;
    - nothing new is stored, and there's nothing to backfill.
    - Keys that other people left on this phone (`peopleSeedsKey`, `:31`)
      don't count. They still sign in from Settings › add a home, as today.
  - **Reading it.** The key is read each time Settings opens (an
    auto-disposed provider). A failed read counts as no key, so the row
    stays hidden, as today.
    - `peopleForget` refreshes that provider, next to the session it already
      refreshes (`people_account.dart:31-47`).
    - So an open Settings updates at once when `accountGone` runs in the
      background.
  - **The tap** opens the plain sign-in in back mode: the table's last two
    rows.
    - On a hub phone it goes back to Settings, even when the person also
      belongs to someone else's home.
      - Their homes are back in the home switcher (`home_shell.dart:350`),
        since the sign-in refreshes the list (`people_homes.dart:168-172`).
      - Without the mode, a shared home would open with `context.go` and
        become the start screen.
    - The row shows only when signed out. So a sign-in or a wait always comes
      first, and the screen never closes as it opens.
    - Back works as `_back()` does.
    - The email field drops its hint, "The address your invite was sent to"
      (`peopleSignInEmailHint`, `:304`). No invite brought this person here.
    - The gate page's People row then shows by its own rules.
- (b) **The gate page's People row also shows when signed out**, at home,
  when the hub says People is on. Sign-in works the same way.
  - It's easier to find.
  - But every family phone at home sees a row it can't use.
- (c) As today, plus the fix above.

To check while building, as tests:
- each cell of the table;
- the gate page's People row coming back after a back-mode sign-in.

### 5. One name outside the app (app, server, site; decision D2)

- (a) *(recommended)* **"ZigDash" in everything a person sees outside the
  app. "People" stays the feature's name.**
  - **The verifier:**
    - the email sender becomes "ZigDash <codes@zigdash.app>" (`server.mjs:289`).
      At deploy, check that `PEOPLE_EMAIL_FROM` isn't set in the VPS's
      `.env`: it would win. A display name doesn't affect delivery;
    - the sign-in notice (`signin.mjs:132`, `:139`);
    - the code email (`:154-159`);
    - the SMS text (`:168`, with its test helper at `:205`);
    - the invite email (`:183-185`);
    - the move email subjects (`support.mjs:171-172`).

    The notice keeps `NOTICE.version` "3". Only the product's name changes,
    not what's agreed to. A new version would make a sign-in in progress
    during the deploy fail once with a 400 (`signin.mjs:386`), since the app
    sends back the version it was shown (`people_client.dart:612`).
  - **The invite page:** the title "You're invited · ZigDash", and the lead
    "In the ZigDash app. Free.", in English and Hebrew. It's deployed from
    main with step B.
  - **The app:** `peopleRevoked` becomes "This phone was removed." (13
    languages).
  - **"People" stays as it is.** It's the feature's name, and the same English
    word in the same 12 strings in each of the 12 other languages. So all the
    screens already agree, the notices and the gate's history included.
  - **"Gate access" stays.** It is this person's own account: its Settings
    row, its screen, the plain sign-in and the notification channel. So the
    deletion path in the policy (`:690`) and on the 13 delete-account pages
    stays right.
  - "ZigGate" in code comments stays; nobody sees it.
- (b) **As (a), and "People" translated, in all 12 strings in the 12
  languages** (he "אנשים").
  - Each string needs natural wording around the new word, such as "מפעיל
    את אנשים…" becoming something a Hebrew speaker would say.
  - The members heading then repeats the title, as English does today. So it
    becomes each language's word for "Members" (he "משתתפים").
  - That's 13 strings in each of the 12 languages, 156 in all, to translate
    and check in one release. A notice already on a phone keeps the old word.
- (c) As today.

### 6. Server hardening (verifier and monitor)

- **busy_timeout.** `PRAGMA busy_timeout = 2000` right after the open
  (`server.mjs:311`). During the nightly backup, a write waits up to 2 s
  instead of failing. WAL stays out: it changes what the backup copies, and
  it's a separate decision.
- **A private deep check.** `/v1/health` stays as it is, so the two tests,
  the uptime Worker and any test server keep their answer.
  - **The command.** A new admin op, `health check` (group and verb, as
    `cli.mjs:83-84` expects), runs as `cli.mjs health check --json` over the
    admin socket. It's left out of `people_audit` like `homes status`
    (`server.mjs:1334`), so it doesn't fill the audit log every 5 minutes.
  - **It answers:**
    - whether `select 1` works on the database;
    - each MQTT client the verifier keeps (the service, presence and broker
      admin ones; names checked while building), as connected or not. A
      client is down after 30 s without a connection, and so is one that
      hasn't connected 30 s after start, so a broker restart stays quiet;
    - whether the People key is loaded.
  - **`monitor.sh`** runs it next to `homes status`, as the check `verifier`.
    - That check goes in the once-an-hour group with `health` and `mqtt`
      (`monitor.sh:87`).
    - A failed `docker exec`, or an answer that isn't the expected JSON, fails
      the check. That's unlike `presence_check`, which then does nothing
      (`monitor.sh:129`).
  - Nothing new is public.
- **Two alerts nobody gets today**, each under its own check name, at most
  once a day:
  - `email-cap`, on the line at `signin.mjs:333`;
  - `notice-cap`, on "notice dropped" (`notices.mjs:99`).

  Neither shares `email`'s window, which is for Resend failures. When its
  line is gone from the last 6 minutes, each passes with `norecover`, as
  `email` does (`monitor.sh:256`), so no "recovered" message follows.
- **One presence message per run.** Homes offline past the 30 minutes go
  into one message: the first 10 ids, then "and N more". Homes back online
  get one message too.
  - Each home's state file changes only after the send succeeds, so a failed
    send tries again and the overflow homes don't alert again 5 minutes
    later.
  - The test `relay/deploy/test/monitor-presence.sh` changes with it.
- **Times without Israel's clock.**
  - **The link page** (`links.mjs:211-214`) says how long the link still
    works: "Works for 2 more days", "for 5 more hours", "for 40 more
    minutes", or "for less than a minute".
    - The English has singular forms: "for 1 more day", "1 more hour", "1
      more minute".
    - The Hebrew uses the singular, dual and plural forms: יום אחד / יומיים /
      3 ימים, שעה אחת / שעתיים / 3 שעות, דקה אחת / 2 דקות.
    - The page is rendered for each visit, and the visitor reads it at the
      gate, so it needs no time zone.
  - **The move texts** keep the date and name the zone: "16 Dec 2026, 14:00
    (Israel time)" / "(שעון ישראל)" (`moveDate`, `support.mjs:128`).
    - The page at `:579` uses `moveDate` too, so the email and the page say
      the same.
    - The warning email is read later, so a time left would be wrong by then.
    - The operator runs moves, for homes in Israel for now.

## Part 2: 200 people (decisions)

**A condition first.** A gate that moves step by step takes one People press
a minute, whatever Limits says (`people.js:137`, `:1024`), because a second
pulse would stop it. So Part 2 is for gates wired to the motor's OPEN input.
That's install advice for the gate business, not code.

An OPEN-input gate takes presses 3 s apart. Any gate answers "busy" within
3 s of the last press (`GATE_BUSY_MS`, `gates.js:46`). That check runs at
`:974`, before the input check at `:975`. When two residents press together,
the second sees "Just pressed" (change 2) while the gate opens for both.

### Today's limits

| Limit | Today | Where |
| --- | --- | --- |
| Presses per gate | 12 an hour and 60 a day by default; up to 60 an hour and 500 a day at most; the choices are fixed in the app | `hub/src/people.js:133-134`; `people_limits_screen.dart:25-32` |
| State answers (the Open/Closed chip on members' tiles) | free for 60 s after an accepted People press, then 1 per 10 s for the whole gate and 50 a day | `people.js:118-120`, `:780` |
| The hub's People file | rewritten after every accepted press and every state answer; it holds the day's presses | `people.js:572-586`, `:801`, `:1048`, `:1060` |
| Emails for the whole service | 30 an hour and 90 a day (Resend's free plan: 100 a day, 3,000 a month); invites may use half and codes two thirds | `server.mjs:290-291`; `signin.mjs:290-291` |
| Invites | 20 a day per home, 30 a day per owner, 10 an hour per sending address | `invites.mjs:71-72`; `INVITE_ADDRESS_LIMITS`, `signin.mjs:89` |
| Sign-ins from one address | 10 an hour and 20 a day | `ADDRESS_LIMITS`, `signin.mjs:88` |
| Requests from one phone | 30 signed requests a minute | `PHONE_PER_MINUTE`, `people.mjs:64` |
| The server's notices to a phone | 30 a day per phone, all kinds together, move warnings too | `notices.mjs:32`, `:41`, `:97-100` |
| Press notices from the hub | one for every press, to each full-home phone with Gate alerts on | `people.js:904-907`, `:1052` |
| Gate history | 300 events, sent sealed under the relay's 64 KB | `gates.js:66`, `:73` |

These already hold at 200, and stay as they are:
- no cap on members per home;
- the members list comes back in one answer (`invites.mjs:188-198`);
- the hub reads 20 service messages a second (`people.js:130`);
- each person can press 30 times an hour (`press.mjs:31-32`);
- one SQLite connection;
- the relay's queues.

### D3. Presses per gate

When the cap is reached, the gate refuses: "Too many presses for now"
(`app_en.arb:2523`), and the owner gets one notice per gate each hour. At 200
people, a rush hour can pass 60 presses an hour, and a day can pass 500,
more so when leaving also needs a press.

- (a) *(recommended)* **Two Limits choices for big homes: 120/h · 1,000/day
  and 240/h · 2,000/day.**
  - The hub's maximum rises to match. The default stays 12/h · 60/day, and
    raising still works only at home, as today.
  - **What the cap protects.** It bounds how often a broken or misused People
    server can press. One press is enough to open, so a higher cap adds
    motor wear, not access.
  - **The same Engine release saves less often.** Presses and state answers
    write the file at most once a minute, plus on stop (`:801`, `:1048`,
    `:1060`), as cap refusals already do (`PEOPLE_CAP_SAVE_MS`, `:150`).
    Today the hub rewrites its People file each time, a growing file on the
    hub's flash. A crash then forgets up to a minute of counts.
  - `PEOPLE_SENT_MAX` (5,000 presses a day, `:147`) is shared by a home's
    gates. That's enough for two gates at 2,000 a day.
  - **Against a hub on the older Engine**, a bigger choice is refused whole
    (`peopleCaps`, `people.js:250-254`, `:600-601`) and the screen says "Not
    saved".
    - The app updates an outdated Engine by itself at home
      (`engine_providers.dart:480-492`).
    - The new chips show only when the hub reports the new Engine version
      (`EngineReport.version`).
  - **What it takes:** an Engine release and an app release (Android and
    iOS), for the new chips, plus a security re-score.
- (b) **Caps per person on the hub.** This doesn't work: the hub can't check
  a person's id, because the server supplies it. Each person is already held
  to 30 an hour by the server.
- (c) Leave it: 60/h · 500/day at most.

### D4. Members' Open/Closed chip

**What the budget protects.** It stops a member from polling the gate all
day to learn whether it's open, and through that when the home is empty.

**On an OPEN-input gate, presses almost never touch it.**
- The hub skips the sensor check for those gates (`gates.js:975`), so a press
  never answers "May be open already".
- The one exception is a busy answer. It spends from the budget
  (`people.js:1057`) when the earlier press wasn't a People press, such as
  the owner's app or the gate's button. The free 60 s follow only an accepted
  People press (`:796`).
- What spends the budget is members' tiles: each one asks the gate's state
  once when shown (`people_gate_state.dart:47`, `people.js:780`).
- Outside the 60 s after a press, the gate answers one ask every 10 s, from
  any member, and 50 a day.
- Past that, the tile shows no Open/Closed chip, and the press still works.

At 200 people most tiles would show no chip most of the time.

- (a) *(recommended)* **Leave it.** Presses aren't affected. The 20:00
  digest counts these answers (`stateAnswers`), so the first big home shows
  whether it matters.
- (b) **Scale it with the Limits choice.**
  - The day budget becomes a quarter of the day cap, and the 10 s gap gets
    shorter.
  - The startup read stops cutting the log to 50 (`people.js:322`).
  - It goes in D3's Engine release.

### D5. Getting 200 people in, on the free email plan

Each new person costs two emails: the invite and their sign-in code. Today:
- the whole service has 90 emails a day;
- invites may use half of them (45) and codes two thirds (60)
  (`signin.mjs:290-291`);
- a home sends 20 invites a day.

- (a) *(recommended)* **As today: 20 invites a day, so 200 people in at
  least 10 days.**
  - That's 40 of the 90 emails a day, which leaves room for every other
    owner's sign-ins and invites. No code.
  - **How a day goes.** 10 invites, then 10 more an hour later. One sending
    address takes 10 an hour (`INVITE_ADDRESS_LIMITS`, `signin.mjs:89`), and
    the whole service's invites take 15 an hour.
  - **Ten days is the floor.** An invite lasts 48 hours, so anyone who
    didn't join in time needs a new one from a later day's 20.
  - The monthly free limit (3,000 a month; check on the day) takes the 400
    or so easily.
  - Change 6's `email-cap` alert says when a day runs out.
- (b) **An allowance for that one home**, set by the operator with the admin
  CLI. For example, 40 invites a day brings it to 5 days.
  - It has to lift three limits for that home and its owner: 20 a day per
    home, 30 a day per owner, and 10 an hour per sending address.
  - The service's invite share stays 15 an hour, so 40 takes about 3 hours.
  - It's new verifier code and a deploy.
  - **On those days** the 40 invites and the 40 codes that follow take 80 of
    the service's 90 emails. That leaves 10 for every other owner, and other
    owners' invites wait.
  - 40 sign-ins from the building's one address would also pass D6's 20 a
    day. Half the residents would sign in on mobile data, or the next day.
- (c) **Share an invite as a link** (for example in the building's WhatsApp
  group) instead of emailing it. Only the code then costs an email: 200
  people in about 4 days, at 45–60 a day. That's a new feature: later, and
  only if big homes come.

One phone can make 30 signed requests a minute, and each invite in the app
takes 4 (the invite and the list's three reloads,
`people_screen.dart:354-360`). So an owner can type about 7 invites a
minute, which doesn't matter at 20 a day.

### D6. Sign-ins from one address

A building's Wi-Fi, or one mobile carrier's shared address, allows 10
sign-ins an hour and 20 a day (`ADDRESS_LIMITS`, `signin.mjs:88`, the owner's
choice of 2026-12-05). With D5 (a), at 20 new people a day, that fits.

- (a) *(recommended)* **Keep it.** On the evening the residents sign up
  together, the 11th in an hour gets "try later". They can sign in an hour
  later, or on mobile data.
- (b) **Raise it.** It's a constant, so this is a code change and a deploy.

### D7. Press notices

The hub sends "opened by Dana" for every press to each full-home phone with
Gate alerts on (`people.js:904-907`, `:1052`), as an urgent Web Push, with no
daily cap. At 200 people that's hundreds a day, on every full-home phone,
including family phones.

Today the only way to quiet them is turning Gate alerts off, which also
stops "left open", the digest and the move warnings.
- The Engine can mute one person's press notices, at home or from away, for
  up to 200 people (`people.js:85-86`, `:142`, `:610-619`).
- But no screen in the app sets it: the app never sends a `mute`.

- (a) *(recommended)* **A "Press notices" switch on the gate page, under Gate
  alerts, for each phone.**
  - It shows only when Gate alerts is on and the home has People on. Like
    Gate alerts, it works at home only (`gate_page.dart:173-174`), because
    the hub refuses `zigdash/gate/phones/set` from away (`gates.js:708`).
  - The hub keeps it in each phone's entry, next to `notify`:
    - set in `gatesPhonesSet` (`gates.js:2096-2110`);
    - copied and merged with the rest of the entry (`gatePhone`,
      `gatePhonesMerge`);
    - read by the app's clients (`gate_history.dart`, `gate_phones.dart`).
  - The hub skips `gateOpenedByPerson` for phones that turned it off.
    "Left open", the digest and every other notice still come.
  - It's on by default, as today.
  - It shows only when the hub reports the new Engine version, as D3's chips
    do. An older hub would ignore the field.
  - **What it takes:** an Engine release and an app release, in D3's
    release.
- (b) **The phone drops them** (`lib/alerts/alert_push.dart`, `onMessage`).
  It's app only, but each urgent push then shows nothing. Google's push
  service can lower the priority of an app whose urgent messages show
  nothing, and that would delay "left open" too.
- (c) **A mute for each person in the owner's People screen**, using the
  Engine's mute.
  - It needs an Engine release too. The hub keeps who is muted
    (`people.js:575`), but doesn't publish it in its state
    (`peoplePublishState`, `:651-663`), so the app couldn't show it.
  - It quiets that person on every phone, the owner's included, one person
    at a time.
  - It suits a family home ("not my son's presses") more than a building.
- (d) Leave it.

### D8. The server's notices on a joining day

Each accepted invite sends the owner's phones an `invite_accepted` notice
(`notices.mjs:24`). All the server's notices share 30 a day per phone,
including the ownership move warnings (`notices.mjs:32`). On a day 20 people
join, that's 20 of the 30. The hub's own move notices and the emails still
go out.

- (a) *(recommended)* **Move warnings never count toward the 30, and
  `invite_accepted` stops after 10 a day per phone.**
  - The People screen shows who joined.
  - `people_push_sent` gets a `kind` column (`notices.mjs:63`).
  - A capped "joined" notice logs its own info line, not "notice dropped",
    so `notice-cap` doesn't page anyone on a normal joining day.
  - **What it takes:** verifier code and a deploy, plus the policy's line
    "At most 30 a day per phone" (`store/PRIVACY.md:655-656`).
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
  - D3 and D7 are limits and one switch;
  - D8 is a notice rule;
  - sharing invites as links is a new feature, so it waits.
- Before selling to a building, also reread the fair-use line ("normal
  household use", `store/PRIVACY.md:869`).

- (a) *(recommended)* **Build Part 2 when a real 200-person gate with an OPEN
  input is agreed.**
  - D3 and D7 go in one Engine release with an app release on Android and
    iOS, so allow for both stores' review.
  - D8 is a verifier deploy.
  - D4, D5 and D6 stay as they are.
- (b) **Build D3, D7 and D8 now**, so they're ready.

## Owner decisions

| | Question | Recommended |
| --- | --- | --- |
| D1 | A signed-out owner's way back in | (a) Settings › Gate access when signed out, on a phone that keeps a People device key; on a phone with a hub, the sign-in never opens the owner's own home |
| D2 | One name | (a) "ZigDash" outside the app; "People" and "Gate access" stay as they are |
| D3 | Presses per gate | (a) two bigger Limits choices, up to 240/h · 2,000/day, saving once a minute |
| D4 | Members' Open/Closed chip | (a) leave it |
| D5 | Getting 200 people in | (a) as today: 20 a day, 10 days, free plan |
| D6 | Sign-ins per address | (a) keep 10 an hour, 20 a day |
| D7 | Press notices | (a) a per-phone switch on the gate page |
| D8 | Server notices on a joining day | (a) move warnings exempt; at most 10 "joined" a day |
| D9 | History depth | (a) keep 300 |
| D10 | When Part 2 is built | (a) when a 200-person gate with an OPEN input is agreed |

D1 and D2 are needed to build Part 1. The others are needed only for Part 2.

## Not in this plan

- Gates per person (later).
- Sharing other devices (cancelled).
- The videos (stopped).
- Widgets and shortcuts for members (put off until the first installs).
- Notices on iPhone (the owner's choice).
- Sharing invites as links (D5 (c)).
- Paid email (the owner, 2026-12-14).
- Moving the relay off the shared Caddy.
- A second copy of `~/keys` off this laptop.
- WAL for SQLite.
- Device attestation.
- Renaming "Gate access". The deletion path names it: the policy (`:690`)
  and the 13 delete-account pages.

## Counts and policy

- **No new event, and nothing new is sent to any server.**
  - Search runs on the phone.
  - D1 (a) stores nothing new: it reads the device key the phone already
    keeps.
  - The link page's time left is worked out on the server from what it
    already keeps.
- **Part 1 changes no line of `store/PRIVACY.md`.**
  - The policy has no "ZigGate".
  - D2 keeps "Gate access" in every option, so the deletion path at `:690`
    and the 13 delete-account pages stay right.
- **Part 2:**
  - D7 adds a field to each gate phone's entry, so the policy's list of what
    the hub keeps per phone (`:569-571`) gets "whether it wants press
    notices";
  - D8 changes `:655-656`;
  - D3, D4, D5, D6 and D9 change no stored data.

## Steps

Each step is its own commit, tests first, on a branch from main.

- **A (app):** changes 1 to 3, plus 4 and 5 as decided.
- **B (server and site):** change 6, plus change 5's server texts and invite
  page unless D2 is (c). The verifier deploy and the site deploy from main happen
  only with the owner's OK.
- **C (Part 2):** only after D10.

Then, for A and B:
1. Neon scores the built work, 9 or more.
2. Emulator screenshots, with made-up data:
   - the People screen with 250 members, in English and Hebrew;
   - a search for "12", and an empty search;
   - the Limits chips;
   - both code steps;
   - Settings signed out (D1 (a)).
3. The version bump, the changelog and the AAB. The owner uploads.
4. iOS gets A with the next iOS merge.

If a step slips, the steps before it still ship.

## Tests

App (widget tests with the existing People fakes):
- **250 made-up members.** Names with apartment numbers, in Hebrew and
  English, plus 30 invites, 5 live links and 40 ended links:
  - the sections in the new order, with their counts;
  - "Links" with no live link has no count;
  - "Members" in English, and "אנשים" in Hebrew;
  - the owner first, then natural A→Z ("3 Avi" before "12 Dana");
  - links stay newest first;
  - row 200 isn't built before it's scrolled to.
- **The search field:**
  - hidden at 10 rows, shown at 11, with "New link" not counted;
  - it stays on screen while the list scrolls;
  - "12" filters every section;
  - an invite is found by its name, not its masked address, and a link by
    its label;
  - "New link" hides while there's text, and so does a heading with no
    match, Links included;
  - "Nobody found" shows when nothing matches;
  - × clears it, and the full list comes back.
- **Labels:**
  - "Just pressed" for a busy press, in English and Hebrew;
  - the extended Invite button, with the spinner while sending;
  - "12/h · 60/day" in English and Hebrew;
  - "Turn on remote control".
- **Code steps:**
  - "Send a new code" calls start again, is off for 30 s from each send, and
    clears the code;
  - the owner's back button returns to the email step, and does nothing
    while busy.
- **The plain sign-in (change 4), one test per cell of the table:**
  - on a hub phone, an owner whose homes are all their own stops on the
    "nothing shared" step (`people-invite-none`), both after signing in and
    when already signed in;
  - back then returns to Setup, and no start screen changes;
  - on a phone with no hub, signing in from the first-run Setup opens the
    owner's home, as today, also after an approval on the waiting step;
  - a phone whose only connection is the demo home counts as no hub, in
    both modes;
  - a connections read that times out counts as no hub;
  - a refresh that clears the kept waiting flag and finds homes asks push to
    register again, on the sign-in for every outcome, going back included;
  - a refresh with the flag unset doesn't ask, and neither does one that
    finds no home;
  - at start with the flag set:
    - one refresh, after the account settled;
    - it brings the homes back, to the switcher and the gate page's People
      row;
    - it asks push to register again;
  - at start with the flag unset, no refresh;
  - an expired invite link still shows its own step;
  - a member still opens their shared home;
  - an empty list stops on the waiting step when the phone waits, and on
    the "nothing shared" step when it doesn't.
- **D1 (a):**
  - the row shows with a settled empty session and a device key;
  - it's hidden while the session loads or has an error, and with no device
    key;
  - a phone signed in before the upgrade (a device key, nothing else new)
    shows it once signed out;
  - it's gone after Delete my account, and after `accountGone`;
  - the row hides at once when `accountGone` runs while Settings is open;
  - on a phone with a hub, its sign-in returns to Settings, even for a person
    who also belongs to someone else's home, and changes no start screen;
  - on a phone with no hub, back mode opens the home, as the plain sign-in
    does;
  - with no home, it stops on the waiting or "nothing shared" step, and back
    returns to Settings;
  - the email hint is hidden in back mode.
- **D2 (a):** `peopleRevoked` in English and Hebrew.

Server (`relay/verifier/test`, `relay/deploy/test`):
- **`health check`:**
  - it reports the database, each MQTT client and the key;
  - a client down for 10 s still counts as up, one down for 40 s or never
    connected 40 s after start as down;
  - it writes nothing to `people_audit`.
- `/v1/health` is unchanged, so the existing tests still pass.
- `PRAGMA busy_timeout` reads 2000.
- **D2 (a) texts:** the sender, the notice, the code email, the SMS text,
  the invite email and the move subjects say ZigDash, in English and Hebrew.
  The notice version stays "3".
- **The link page:** the time left in days, hours, minutes and under a
  minute, in English and Hebrew, with the English singular forms and the
  Hebrew number forms.
- **The move texts and the page** name the zone, through `moveDate`.
- **`monitor.sh`:**
  - `email-cap` and `notice-cap` alert under their own names, and send no
    "recovered" once the line is gone;
  - `verifier` alerts at most once an hour;
  - a failed `docker exec`, or an answer that isn't JSON, fails `verifier`;
  - 12 homes offline in one run send one message (10 ids, then "and 2
    more");
  - a failed send leaves every home's state as it was.
- All existing verifier and Engine tests pass.

## Risks

- **Members below Links.** Owners used to seeing the members first now see
  them after Invited and Links. A family home still shows everything at once, so
  it changes only big homes, where it helps.
- **D1 (a) only helps the same phone.** A new phone still needs another owner
  phone, or the operator, to approve it. The waiting step says so, and the
  plan doesn't change that.
- **The notice keeps version 3 with new wording.** A person who agreed to
  version 3 earlier saw "ZigGate" where it now says "ZigDash". The meaning is
  the same.
- **D3 raises what a misused server could do**, from 60 presses an hour to
  240. It needs the security re-score before release.
- **D5 (a) takes 10 days for 200 people.** If a building wants it faster,
  (b) or (c) is the next step. Neither is paid.

## Effort

- A: about 6 evenings. Change 4's table, D1 (a) and their tests are about
  half of it.
- B: about 2 to 3.
- Part 2:
  - D3 and D7 (Engine and app): about 3 to 4 evenings, plus the security
    re-score and both stores' reviews;
  - D8: about 1, plus a deploy;
  - D4, D5 and D6: nothing, if left as they are.
