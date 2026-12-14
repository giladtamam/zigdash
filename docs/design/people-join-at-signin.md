# People: a waiting invite joins at sign-in

Status: plan, rev 1 (2026-12-14). Server and texts only; no app release.

## The problem

An invited person joins a Home only through the invite link: the link holds
the invite's token, and `POST /v1/people/invites/accept` needs it (the server
keeps only its hash). Every other way in ends on "No gate is shared with you
yet":

- **iPhone and iPad.** The App Store builds can't be opened by a
  `zigdash.app` link at all: they were signed without the associated-domains
  entitlement (fixed separately, iOS build 163). So the invite page asks them
  to install ZigDash and "tap the link in your invite again", which only shows
  the same page again.
- **Gmail's iOS app** opens links in its own browser, which never hands a link
  to an app, so even a fixed build loops there.
- **Install from the invite page on iPhone**: the App Store has no install
  referrer, so the token is lost.

The person then does the natural thing: opens ZigDash, taps "Invited to a
gate? Sign in" (he: "הוזמנתם לשער? כניסה"), signs in with the invited
address — and is in no Home, because sign-in never joins one. Seen live on
2026-12-14 with two invitees (an iPhone and an iPad): both signed in, both
invites still open and unused.

## The decision (owner, 2026-12-14)

**Join at sign-in.** When a person completes sign-in with the emailed code,
every open invite to that contact is accepted for them, exactly as if they had
opened the link and tapped Accept. No separate Join tap: signing in with the
invited address is the yes. An explicit Join button for invites that arrive
while a person is already signed in is a possible later app change, not part
of this.

## The change

### 1. `relay/verifier/invites.mjs`: one join, two callers

- Move `accept()`'s writes into `join(row, personId, phoneId)`:
  1. in one transaction: `used_at` on the invite; `revokeInvites(row.home,
     c.key)` for every contact of the person; `people.addToHome(personId,
     row.home, 'member', row.name)`;
  2. after it: `notices.inviteAccepted(row.owner, row.home, row.name)`, and
     `notices.phoneWaiting(phoneId, row.home)` when the phone is pending for
     that Home.
  `accept()` keeps its checks (token, contact, owner → 410) and calls `join`,
  so the link and the sign-in write the same rows and send the same notices.
- New `joinWaiting(personId, phoneId)`: the open invites (`openInvite`) whose
  contact is one of `contactsOf(person)`, oldest first; for each, skip it when
  the person is already in that Home (owner or member: `people.membership`),
  otherwise `join`. Two invites to the same Home (an email and a number) give
  one membership; the second is revoked by the first join, so the loop reads
  each row again before joining it.
- `createInvites` registers it on sign-in: `signin.onSignedIn((person,
  phone) => joinWaiting(person, phone))`. No change to `server.mjs`.

### 2. `relay/verifier/signin.mjs`: the hook, after everything else

- `onSignedIn(fn)` stores one or more callbacks (like `people.onDelete`).
- `verify` calls them **last**: after the phone is made and (first phone)
  approved, after `takePreapproved`, `createSession` and the existing
  phone_waiting loop. Order matters: the first-phone rule approves a phone
  only while the person is in no Home, so joining earlier would leave a new
  person's only phone pending. Joining last gives what "sign in, then open the
  link" gives today.
- A callback that throws is logged (`log`, no contact in the line) and does
  not fail the sign-in: the session is made already, and the link still works.
- The answer is unchanged: `pending: !phone.approved && !moved.length`. A
  first phone answers `pending: false` and the app opens the Home; a later
  phone (pending everywhere) answers `pending: true` and the app shows that it
  waits for the owner, who gets the phone_waiting notice from `join`.

What the live apps do with it (no app change; checked in
`people_invite_screen.dart` on main):

- "Invited to a gate? Sign in" (no token) → `_openHomes()` → `GET
  /v1/people/home` lists the joined Home → `peopleSignInEnd` opens it.
- The link path (Android, or iPhone once links work) signs in first, then
  `_accept(signedInNow: true)`: the invite is used by then, the server answers
  410, and for `signedInNow` the app goes to `_openHomes()`, which opens the
  Home. No "invite no longer works" on that path.
- A person already signed in who taps the link later gets the app's "gone"
  step when they have Homes. Harmless (they are in); left for the app change.

### 3. Texts

- **Invite page** (`landing/i/index.html`, `landing/assets/invite.js`), the
  iPhone line:
  - en: `Install ZigDash, tap "Invited to a gate? Sign in" and sign in with the email address this invite came to.`
  - he: `התקינו את ZigDash, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל שאליה הגיעה ההזמנה.`
  - The page header comment about iPhones is updated to match.
- **Invite email** (`INVITE_EMAIL` in `signin.mjs`), one line after the link
  in each language:
  - he: `אין עדיין את האפליקציה? התקינו את ZigDash, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל הזו.`
  - en: `No app yet? Install ZigDash, tap "Invited to a gate? Sign in" and sign in with this email address.`
  - The SMS/share text (`INVITE_TEXT`) stays: SMS is off.
- **Privacy policy** (`store/PRIVACY.md`, Gate access for People), the
  invites row: "to send the invite and let only that address accept it" →
  "to send the invite and let only that address join the Home: by the link,
  or by signing in with that address while the invite is open". New
  effective date, saying the app collects nothing new.
- The sign-in notice (version 3) does not change: a new version would make
  every phone agree again, and it already says what People keeps.

### 4. Tests (`relay/verifier/test/`, the verifier CI job)

1. A new person signs in with an open invite: member of the Home, first phone
   approved, `GET /home` lists the Home with its gates, invite used, the owner
   gets invite_accepted.
2. A person with a phone already signs in on a new phone: joins, that phone is
   pending for the Home, verify answers `pending: true`, the owner gets
   phone_waiting once (not twice from the old loop and `join`).
3. Expired, revoked and used invites: no join.
4. Invites to two Homes: both joined. Email and number invites to one Home:
   one membership, the other invite revoked.
5. The person owns the invite's Home, or is a member already: nothing changes.
6. A contact deleted in the last 30 days: joins, phone pending (approval
   again, as the policy says).
7. The same phone signs out and in again: joins (the two live invitees' way
   back in).
8. After a sign-in join, `POST /invites/accept` with the token answers 410.
9. A throwing callback: sign-in still answers 200 and the session works.
10. The link-only accept path is unchanged (the existing invites tests pass).

## Deploy (after the owner's OK on the PR)

PR to main → CI green → merge → the verifier recipe of 2026-12-14
(`zigdash-relay-deploy`): compare server files with git (sha256); rollback
handles (docker tag of the running image id, src tgz and monitor.sh copy in
`/root`); a fresh backup (`deploy/backup-db.sh`); `rsync -rlt --checksum` of
main's `relay/verifier` with `COPYFILE_DISABLE=1` and `--exclude '._*'` (no
AppleDouble files this time); `docker compose up -d --build --no-deps
verifier` — never a bare up/down/restart, Mosquitto holds every hub. Gates:
`/v1/health`, `/v1/people/notice?lang=en|he`, `cli.mjs health check`, no new
log errors. Then the site from main (`landing/`, wrangler), and a look at the
live invite page in Hebrew and English.

Rollback: tag the saved image back and `up -d --no-deps verifier`. No schema
change, so no database restore; memberships made by joins stay (the owner can
remove a member).

After the deploy, the two waiting invitees sign out (Settings › Gate access)
and sign in again with the invited address before their invites expire
(Wednesday 2026-12-16, about 22:10 and 22:30 Israel time); the iPad, a
second phone, then waits for the owner's approval.

## Risks

- **Consent.** Anyone who knows an address and owns a Home can invite it;
  that person joins the next time they sign in, not while signed in already.
  The owner then sees their phone model and sign-in time in the members list.
  Bounded by what an invite needs (a Home with remote control, so Pro), 20
  invites a day per Home and 30 per owner, and the person can leave. The
  owner chose this over a separate Join tap.
- **Ordering.** Joining before the first-phone check would leave new
  people's phones pending: test 1 guards it.
- **Sign-in cost.** A few more reads and writes in `verify`; no network
  calls (notices are queued as today).

## Not in this change

- iOS build 163 (associated domains and app groups in the signed app),
  planned separately.
- Invites that arrive while a person is already signed in still need the link
  (or a sign-out and sign-in): the later app change is a list of waiting
  invites with Join.
