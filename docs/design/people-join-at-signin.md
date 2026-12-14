# People: a waiting invite joins at sign-in

Status: plan, rev 3.1 (2026-12-15), built on this branch. Server and texts only;
no app release.

- Rev 1 scored 7/10 (Neon): the tests' expected-contact invites would join
  every test person, the existing link tests would answer 410, and rows vs ids
  was unclear.
- Rev 2 scored 8/10: an old link answered 200 to a phone the owner rejected;
  a join at an owner's People-on sign-in could block their own claim; and two
  existing tests would quietly stop testing what they say.
- Rev 3 fixes those, takes the nice-to-haves, and corrects the consent risk:
  nobody can leave a Home by themselves today. It scored 9/10. Rev 3.1 folds
  in that review's last points: test 3's notices, the members that later
  subtests use, an email count, a fresh person row, two policy rows, and the
  rollback.

## The problem

An invited person joins a Home only through the invite link: the link holds
the invite's token, and `POST /v1/people/invites/accept` needs it (the server
keeps only its hash). Every other way in ends on "No gate is shared with you
here":

- **iPhone and iPad.** The App Store builds can't be opened by a
  `zigdash.app` link at all: they were signed without the associated-domains
  entitlement (fixed separately, iOS build 163). The invite page asks them to
  install ZigDash and "tap the link in your invite again", which only shows the
  same page again.
- **Gmail's iOS app** opens links in its own browser, which never hands a link
  to an app, so even a fixed build loops there.
- **Install from the invite page on iPhone**: the App Store has no install
  referrer, so the token is lost.

The person then does the natural thing: opens ZigDash, taps "Invited to a
gate? Sign in" (he: "הוזמנתם לשער? כניסה"), signs in with the invited
address, and is in no Home, because sign-in never joins one. Seen live on
2026-12-14 with two invitees (an iPhone and an iPad): both signed in, both
invites still open and unused.

## The decision (owner, 2026-12-14)

**Join at sign-in.** When a person completes sign-in with the emailed code,
every open invite to that address is accepted for them, as if they had opened
the link and tapped Accept. No separate Join tap: signing in with the invited
address is the yes. An explicit Join list for invites that arrive while a
person is already signed in is a possible later app change.

Three limits, all mine, none of them changes what an invitee sees:

- **Email only, and only the address this sign-in proved.** The invite and the
  code land in the same inbox, so the code proves what the link would. A text
  message doesn't: a SIM swap gets the number's new codes but not an invite
  SMS sent before it, so an invite by SMS still needs its link. Production
  sends email only (`PEOPLE_CONTACTS=email`).
- **Only an invite whose sender still owns its Home.** True of every open
  invite (an owner who stops owning has theirs revoked, `onOwnerLeft`; a
  deleted owner's Home too, `closeHome`), so it's a guard, not a rule people
  meet. It also keeps the tests' expected-contact invites (`test/expect.mjs`:
  to `EXPECT_HOME`, no sender) from joining anyone.
- **Not at an owner's People-on sign-in.** The People-on screen starts
  sign-in with its Home's relay login (`hubHome` in `start`). That sign-in
  sets up the owner's own Home, and joining another one there could block it:
  `POST /v1/people/owner` answers 401 pending to a phone approved nowhere yet
  (a later phone) once its person is in any Home (`people.mjs:616-617`). Their
  invites still join by the link, or at a sign-in from "Invited to a gate?
  Sign in" or Settings › Gate access (the same screen, no Home sent).

## The change

### 1. `relay/verifier/invites.mjs`

- **`join(row, person, phone)`**, rows not ids (`contactsOf` needs the person
  row): `accept()`'s writes moved as they are. In one transaction: `used_at`
  on the invite, `revokeInvites(row.home, c.key)` for every contact of the
  person, `people.addToHome(person.id, row.home, 'member', row.name)`. After
  it: `notices.inviteAccepted(row.owner, row.home, row.name)`, and
  `notices.phoneWaiting(phone.id, row.home)` when that phone is pending for
  the Home.
- **`accept(signed, json)`** reads the invite by its token's hash when it is
  neither revoked nor expired, used or not:
  - not one of the signed person's contacts, or their own Home: 410, as today;
  - **used already, the signed person a member of its Home, and this phone not
    rejected for it** (`people.phoneIn(...) !== 'rejected'`): **200 `{home,
    role: 'member'}` with no write and no notice**. Used otherwise (another
    person, a removed member, a rejected phone): 410;
  - open: `join`, 200.

  Why the used case answers: the app's link path signs in first, which now
  joins, then accepts. With 200 it goes to the invited Home
  (`context.go(Routes.peopleHome(home))`); with 410 it would fall back to
  `_openHomes()`, which opens the first shared Home, maybe another one. And a
  member who taps their link again later sees the Home instead of "this invite
  no longer works". A pending phone gets what an open accept gives it today
  (the same 200, the same app path). An invite still makes one membership,
  once; a second accept changes nothing and tells nobody.
- **`joinWaiting(person, phone, {contact, hubHome})`**: nothing when
  `contact.kind !== 'email'` or `hubHome` is set. Otherwise the open invites
  (`openInvite`) with `contact = contact.key`, oldest first (`created`, then
  `rowid`). Each is read again before it joins (a join revokes the person's
  other invites to that Home). It is skipped when the person is in that Home
  already (owner or member), or when its sender (`row.owner`) doesn't own the
  Home now. Otherwise `join`.
- **`signin.onSignedIn(joinWaiting)`** in `createInvites`.
- **`invite()`**: the revoke after a failed send gets `and used_at is null`.
  The row is open while its email is sent (up to 10 s), so a sign-in in that
  window can join it. Then the owner sees "email failed" and a new member; the
  row stays used, not revoked under them.
- **Comments** that say "single use" or "used → 410" (the header at
  `invites.mjs:23-26` and `:49-50`, the route list at `server.mjs:119`) say
  instead: one membership, once; the link answers again for the member it
  joined; and an open invite to an email also joins at that address's sign-in.

### 2. `relay/verifier/signin.mjs` and `server.mjs`

- **`people_codes` gets a `hub_home` column**, added in place like
  `people_invites.owner` (nullable; the code before this names its columns
  when it writes, so a rollback ignores it). `start` stores its `hubHome` in
  the code's row.
- **`onSignedIn(fn)`**: `fn(person, phone, {contact, hubHome})` gets the
  person's and the phone's rows as they are after sign-in (read again), the contact this code
  proved (`{kind, value, key}`), and the code row's `hub_home` (or null).
- `verify` calls them **last**, after the phone is made and (first phone)
  approved, after `takePreapproved`, `createSession` and the existing
  phone_waiting loop. The first-phone rule approves a phone only while the
  person is in no Home, so joining earlier would leave a new person's only
  phone pending. Joining last gives what "sign in, then open the link" gives
  today, and a phone that waits gets one phone_waiting per Home (from
  `join`), not two.
- **Each callback in its own `try`/`catch`**: one that throws is logged as
  `verifier: after sign-in: ${e?.name || 'error'}` (no address, no message)
  and neither fails the sign-in nor skips the next callback. The session is
  made already, and the link still works.
- The answer is unchanged: `pending: !phone.approved && !moved.length`.
- `createVerifier` also returns `signin`, for the throwing-callback test.
- The verify line in the header comment says that it also joins the open
  invites to the email address it proved, except at a People-on sign-in.

What the live apps do with it, no app change (Android 3.16.0 on main; iOS
3.12.1 at tag `v3.12.1`, the same in both):

| Path | What happens |
| --- | --- |
| "Invited to a gate? Sign in", a first phone | `_openHomes()`: `GET /v1/people/home` lists the joined Home, which opens |
| The same, a later phone (pending) | `GET /home` answers no Homes and `pending`; the app shows that it waits for the owner and opens the Home after approval ("Check again", or on resume) |
| The link, not signed in (Android) | sign-in joins; accept answers 200; the invited Home opens |
| The link, signed in already | Accept: 200 as today (open) or again (joined) |
| People-on (owner, own hub) | nothing joins; claiming the Home works as today |

### 3. Texts

- **Invite page** (`landing/i/index.html`, `landing/assets/invite.js`), the
  iPhone line (it shows on iPads too):
  - en: `Install ZigDash, tap "Invited to a gate? Sign in" and sign in with the email address this invite came to.`
  - he: `התקינו את ZigDash, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל שאליה הגיעה ההזמנה.`
  - The page's comment: on an iPhone the App Store build doesn't open the
    link yet; signing in there with the invited address joins.
- **Invite email** (`INVITE_EMAIL` in `signin.mjs`), one line after the
  log line in each language:
  - he: `אם הקישור לא פותח את ZigDash: התקינו את האפליקציה, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל הזו.`
  - en: `If the link doesn't open ZigDash: install the app, tap "Invited to a gate? Sign in" and sign in with this email address.`
  - The SMS text (`INVITE_TEXT`) stays: SMS is off, and an SMS invite needs
    its link.
- **Privacy policy** (`store/PRIVACY.md`, Gate access for People), the
  invites row: "to send the invite and let only that address accept it" →
  "to send the invite and let only that address join the Home: by the link,
  or by signing in with that address while the invite is open". The effective
  date becomes the merge day, noting that an invite can also be accepted by
  signing in with its address, that the app collects nothing new, and that
  it replaces the policy of 14 December 2026. Two more rows: "Your Homes"
  is kept until the owner removes you or you delete your account (it said
  "until you leave", which the app can't do), and "Sign-in codes" names the
  Home's ID that a People-on sign-in keeps with its code.
- The sign-in notice (version 3) stays: a new version would make every phone
  agree again, and it says what People keeps already.

### 4. Tests (`relay/verifier/test/`, the verifier CI job)

Measured on a copy of main with the rev 3 design (a prototype, without the
text changes):

- **Plain run:** 351 of 356 pass. The failures are `:108` and `:123` below,
  their parent test, and `links.test.mjs:271`. That last one is a
  clock-boundary flake ("23 more hours" vs "1 more day"): `links.mjs` isn't
  touched, and it passed in the other runs.
- **Loud run:** a sign-in join and the used-invite 200 each answered 500, so
  every existing test that reaches new behaviour fails at its first such line.
  Exactly four subtests failed: `invites.test.mjs:81` (at `:108`), `:111` (at
  `:123`), `:823` (at `:846`) and `:931` (at `:937`). All four are below; no
  test in `signin`, `notices`, `support`, `press` or `http` reached a join.

**Changed**

- `invites.test.mjs:108` and `:123` ("single use"; "used: once more"): the
  same member's second accept answers 200 with the same body and makes no
  change; another person still gets 410. Removal is tested in new test 2
  instead, because later subtests use these members.
- `invites.test.mjs:832` and `:833`: the email's exact text, for the new
  lines.
- `invites.test.mjs:846-847`: `noa` signs in before the invite is sent, so
  this test still accepts an open invite by its link (its email count becomes
  a delta). The sign-in join is covered by the new tests.
- `invites.test.mjs:931-940` ("deleting an email-only person revokes their
  open invites"): sign in first, then send the invite, then delete. Otherwise
  the sign-in uses the invite, and the test passes without testing the revoke.
- `test/expect.mjs`'s comment: its invites have no sender, so sign-in joins
  none of them.

**New** (email; `notices.test.mjs` for the pushes)

1. A new person signs in with an open invite: a member, the first phone
   approved (`pending: false`), `GET /home` lists the Home, the invite is no
   longer open, and the owner gets one invite_accepted.
2. Then the link: 200 `{home, role: 'member'}`, no change and no second
   notice. 410 for another person with the token, for an expired used
   invite, for a phone the owner rejected for the Home, and after the member
   is removed.
3. A later phone of a person already in Home A, with open invites to Homes B
   and C: joins both, pending in each, `pending: true`. A's owner gets one
   phone_waiting, from sign-in's own loop as today. The owners of B and C
   each get one invite_accepted and one phone_waiting, from the join. No
   notice comes twice.
4. Expired, revoked and used invites: no join.
5. Invites to two Homes: both joined, oldest first. A person with both
   contacts and an email and a number invite to one Home: signing in by email
   joins and revokes the number's; signing in by number joins nothing.
6. The person owns the invite's Home, or is in it: nothing changes.
7. Sender guard: an invite with no sender (`expectContact`'s) isn't joined,
   and `GET /home` has no Homes. An invite whose sender no longer owns the
   Home isn't joined either; the role is changed in the database directly,
   since every real way out revokes the invite.
8. A contact deleted in the last 30 days, invited after the deletion, signs
   in again: joins, the phone pending.
9. Sign out (`POST /v1/people/signout`) and in again on the same phone, while
   an invite is open: an approved first phone joins and opens the Home
   (`pending: false`); a pending later phone joins and waits, and the owner
   gets one phone_waiting. These are the two live invitees' ways back in.
10. A throwing callback (`v.signin.onSignedIn`): verify answers 200, the
    session works, a later callback still runs, and the log line has no
    address.
11. People-on: a person with an earlier phone and an open invite to Home B
    signs in on a new phone with Home A's relay login (`hubHome`). B isn't
    joined, the invite stays open, and `POST /v1/people/owner` for A answers
    200.
12. The failed-send window: an invite joined by a sign-in while its email is
    sent, and then the send fails. The owner gets 503, and the row stays used,
    not revoked.

## Deploy (after the owner's OK on the PR)

PR to main → CI green → merge → the verifier recipe of 2026-12-14
(`zigdash-relay-deploy`):

1. Compare the server files with git (sha256).
2. Rollback handles: a docker tag of the running image id, plus a src tgz and
   a monitor.sh copy in `/root`.
3. A fresh backup (`deploy/backup-db.sh`).
4. `rsync -rlt --checksum` of main's `relay/verifier`, with
   `COPYFILE_DISABLE=1` and `--exclude '._*'`.
5. `docker compose up -d --build --no-deps verifier`. Never a bare up, down or
   restart: Mosquitto holds every hub.
6. Gates: `/v1/health`, `/v1/people/notice?lang=en|he`, `cli.mjs health
   check`, no new log errors, and the `hub_home` column in `people_codes`.

Then the site from main (`landing/`, wrangler), and a look at the live invite
page in Hebrew and English.

Rollback: tag the saved image back, put the saved src tgz back (so a later
`--build` doesn't bring the new files again), and `docker compose up -d
--no-build --no-deps verifier`. The one schema change is a nullable column, which the
old code ignores, so there is no database restore. Memberships made by joins
stay; the owner can remove a member.

**The two waiting invitees**, after the deploy and before their invites expire
(Wednesday 2026-12-16, about 22:10 and 22:30 Israel time). There is no
Settings › Gate access on the setup screen they see, so the path is:

1. Open ZigDash and tap "הוזמנתם לשער? כניסה".
2. Tap "לא אתם? כניסה מחדש" (this signs out, and the phone keeps its key).
3. Tap "מסכימים", enter the same email, then the code.

The iPhone, already approved, opens the Home. The iPad is that person's later
phone, so it waits until the owner approves it in the members list. If they
miss the deadline, the owner sends the invite again.

## Risks

- **Consent.** Anyone who knows an address and owns a Home can invite it;
  that person joins the next time they sign in with it to gate access (not
  while signed in, and not at People-on). The inviting owner then sees their
  phone model and sign-in time in the members list. **Nobody can leave a Home
  by themselves today**: only the owner removes a member, or the person
  deletes their account in Settings › Gate access. A phone that isn't
  approved in every one of their Homes can't delete (403 pending); an
  approved first phone can. The same holds today after an accept by link. Bounded by
  what an invite needs (a Home with remote control, so Pro), 20 invites a
  day per Home and 30 per owner, and the invite email, which reaches the
  person first. The owner chose this over a separate Join tap; a Leave
  button belongs with the later Join list.
- **SIM swap.** Covered by joining by email only (see the decision).
- **Ordering.** Joining before the first-phone check would leave new people's
  phones pending. Test 1 guards it.
- **The link answering again.** Only for the member it joined, on a phone not
  rejected for that Home, with no write. Test 2 guards it.
- **The failed-send window.** A join can beat a failed send by a few seconds.
  Test 12 shows what the owner sees.
- **Sign-in cost.** A few more reads and writes in `verify`, and no network
  call (notices are queued as today).

## Not in this change

- iOS build 163 (associated domains and app groups in the signed app),
  planned separately.
- Invites that arrive while a person is already signed in still need the link,
  or "Not you? Sign in again". The later app change is a list of waiting
  invites with Join, and Leave.
