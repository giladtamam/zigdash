# People: a waiting invite joins at sign-in

Status: plan, rev 2 (2026-12-14). Server and texts only; no app release.
Rev 1 scored 7/10 (Neon): the tests' expected-contact invites would join
every test person to a Home, the existing link tests would answer 410, and
rows vs ids was unclear. Rev 2 fixes those, joins by email only, and lets the
link answer again for the person it joined.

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

Two limits, both mine (rev 2), neither changes what people see today:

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
  - **used already, and the signed person is a member of its Home: 200
    `{home, role: 'member'}`, with no write and no notice**; used, and they
    aren't (removed since): 410;
  - open: `join`, 200.

  Why the used case answers: the app's link path signs in first, which now
  joins, then accepts. With 200 it goes to the invited Home
  (`context.go(Routes.peopleHome(home))`); with 410 it would fall back to
  `_openHomes()`, which opens the first shared Home, maybe another one. And a
  member who taps their link again later sees the Home instead of "this invite
  no longer works". Another person, a removed member, a revoked or expired
  invite: 410 as before. An invite still makes one membership once; a second
  accept changes nothing and tells nobody.
- **`joinWaiting(person, phone, contact)`**: nothing unless `contact.kind ===
  'email'`. The open invites (`openInvite`) with `contact = contact.key`,
  oldest first (`created`, then `rowid`). Each is read again before it joins
  (a join revokes the person's other invites to that Home). It is skipped
  when the person is in that Home already (owner or member), or when its
  sender (`row.owner`) doesn't own the Home now. Otherwise `join`.
- **`signin.onSignedIn(joinWaiting)`** in `createInvites`.

### 2. `relay/verifier/signin.mjs` and `server.mjs`

- **`onSignedIn(fn)`**: `fn(person, phone, contact)` gets the person row, the
  phone row as it is after sign-in, and the contact this code proved
  (`{kind, value, key}`).
- `verify` calls them **last**, after the phone is made and (first phone)
  approved, after `takePreapproved`, `createSession` and the existing
  phone_waiting loop. The first-phone rule approves a phone only while the
  person is in no Home, so joining earlier would leave a new person's only
  phone pending. Joining last gives what "sign in, then open the link" gives
  today, and a phone that waits gets one phone_waiting (from `join`), not two.
- **Each callback in its own `try`/`catch`**: one that throws is logged as
  `verifier: after sign-in: <error name>` (no address, no message) and
  neither fails the sign-in nor skips the next callback. The session is made
  already, and the link still works.
- The answer is unchanged: `pending: !phone.approved && !moved.length`.
- `createVerifier` also returns `signin`, for the throwing-callback test.

What the live apps do with it, no app change (Android 3.16.0 on main; iOS
3.12.1 at tag `v3.12.1`, the same in both):

| Path | What happens |
| --- | --- |
| "Invited to a gate? Sign in", a first phone | `_openHomes()`: `GET /v1/people/home` lists the joined Home, which opens |
| The same, a later phone (pending) | `GET /home` answers no Homes and `pending`; the app shows that it waits for the owner and opens the Home after approval ("Check again", or on resume) |
| The link, not signed in (Android) | sign-in joins; accept answers 200; the invited Home opens |
| The link, signed in already | Accept: 200 as today (open) or again (joined) |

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
  it replaces the policy of 14 December 2026.
- The sign-in notice (version 3) stays: a new version would make every phone
  agree again, and it says what People keeps already.

### 4. Tests (`relay/verifier/test/`, the verifier CI job)

Measured first on a copy of main with this design: 353 of 356 pass. The
three failures are the two changed lines below and their parent test.

**Changed**

- `invites.test.mjs:108` and `:123` ("single use"; "used: once more"): the
  same member's second accept answers 200 with the same body, makes no change
  and sends no notice; after the owner removes them it answers 410.
- `invites.test.mjs:832` and `:833`, the email's exact text, for the new lines.
- `test/expect.mjs`'s comment: its invites have no sender, so sign-in joins
  none of them.

**New** (email; `notices.test.mjs` for the pushes)

1. A new person signs in with an open invite: a member, the first phone
   approved (`pending: false`), `GET /home` lists the Home, the invite is
   no longer open, and the owner gets one invite_accepted.
2. Then the link: 200 `{home, role: 'member'}`, nothing new; after removal,
   410.
3. A later phone of someone signed in elsewhere: joins, that phone pending
   for the Home, `pending: true`; the owner gets one phone_waiting and one
   invite_accepted.
4. Expired, revoked and used invites: no join.
5. Invites to two Homes: both joined, oldest first. A person with both
   contacts and an email and a number invite to one Home: signing in by email
   joins and revokes the number's; signing in by number joins nothing.
6. The person owns the invite's Home, or is in it: nothing changes.
7. An invite with no sender (`expectContact`'s): not joined; `GET /home` has
   no Homes.
8. A contact deleted in the last 30 days signs in again: joins, the phone
   pending.
9. The same phone signs out (`POST /v1/people/signout`) and in again: joins.
   This is the live invitees' way back in.
10. A throwing callback (`v.signin.onSignedIn`): verify answers 200, the
    session works, a later callback still runs, and the log line has no
    address.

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
   check`, no new log errors.

Then the site from main (`landing/`, wrangler), and a look at the live invite
page in Hebrew and English.

Rollback: tag the saved image back and `up -d --no-deps verifier`. There is
no schema change, so no database restore. Memberships made by joins stay; the
owner can remove a member.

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
  that person joins the next time they sign in with it (not while signed in).
  The owner then sees their phone model and sign-in time in the members list.
  This is bounded by what an invite needs (a Home with remote control, so
  Pro), by 20 invites a day per Home and 30 per owner, and by the person being
  able to leave. The owner chose this over a separate Join tap.
- **SIM swap.** Covered by joining by email only (see the decision).
- **Ordering.** Joining before the first-phone check would leave new people's
  phones pending. Test 1 guards it.
- **The link answering again.** Only for the person it joined, while they're
  a member, with no write. Test 2 guards it.
- **Sign-in cost.** A few more reads and writes in `verify`, and no network
  call (notices are queued as today).

## Not in this change

- iOS build 163 (associated domains and app groups in the signed app),
  planned separately.
- Invites that arrive while a person is already signed in still need the link,
  or "Not you? Sign in again". The later app change is a list of waiting
  invites with Join.
