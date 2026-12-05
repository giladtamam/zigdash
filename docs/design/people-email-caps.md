# People: email caps that a few addresses can't exhaust (plan rev 2)

Rev 1 scored 4/10 (Gemini 4 Neon). Rev 2 answers each finding; the finding numbers are in brackets.

## Problem
`relay/verifier/signin.mjs` sends sign-in codes and invites by email (Resend, free tier ~100/day, 3,000/month, 2 requests/s).
Caps today: per contact 3 codes an hour and 10 a day; per client address (IPv4, or IPv6 by /64) 10 starts an hour; in all 30 emails an hour and 90 a day (invites at most half).
Three addresses fill the hourly cap and every other sign-in answers 503 `email busy`. A /48 of IPv6 gives 65,536 /64s, so per-address limits alone can't fix it.

## Goal
- A flood of starts for **new** contacts can't stop people **in a Home** or **with an open invite** from signing in.
- Resend's tier stays protected: the totals in all don't grow.
- Nothing an unauthenticated caller can observe (status, body, timing, a later `verify`, delivery to an inbox they own) tells whether a contact is known.
- Server only: no app change, no release.

## Design
1. **Known contacts [1, 9].** A contact is known when its person is in at least one Home (`people_homes`), or it has an open invite (not used, revoked or expired). A bare `people` row is **not** enough: anyone can make one with a throwaway inbox. `server.mjs` passes `createSignin` an `isKnown(contact)` callback built from `people` and a new `invites.hasOpenInvite(contactKey)`, so `signin.mjs` never reads `people_invites` itself.
   - A new owner gets a session from `verify` and calls `POST /v1/people/owner` with it, so they never need a second code to become known.
2. **One sign-in pool, shared by everyone [2].** Every sign-in start that passes the limits counts in one bucket, `emailSignin` (and `smsSignin`), whoever it is for. Its threshold is T = max(1, floor(cap / share)) per hour and per day, with share = `PEOPLE_NEW_SHARE` (default 3: 10 an hour, 30 a day).
   - Below T: every start gets a real code.
   - At or above T: a known contact still gets a real code (it counts in `emailSignin` and the caps in all); a new contact gets a **dead code** (step 4).
   - Because known and new count the same below T, an attacker who fills the pool to T−1 and then starts a victim moves the pool to T either way, so a probe to an inbox they own can't tell the difference.
3. **Answers that never depend on known [3, 7].** After the per-address and per-contact limits, `start` stores the code row and answers `200 {ok: true}` **before** sending. The email goes out from a paced queue in the background.
   - The queue sends at most one message every 550 ms (under Resend's 2/s). On a 429 it retries once after 1 s.
   - A failed send is logged (masked), not answered: the app already offers "send again".
   - Because no answer waits on Resend, a fast or slow send can't be timed, and an outage looks the same for everyone. No made-up delay is needed.
   - `support.mjs`'s ownership-move emails (sent from the admin CLI) go through the same queue and count in the `email` caps, but **await** the queue's result, because a failed warning must cancel the move (support.mjs keeps that rule). They are rare and admin-only, so their wait leaks nothing.
4. **Dead codes [6].** A new contact over T gets exactly the same database writes as a real start: its `people_codes` row is replaced, with the hash of a random 32-byte value that no 6-digit code can match. `verify` then does the same work for it: an HMAC, a try counted, the row deleted on the fifth wrong try.
5. **The whole cap [4].** When the caps in all are full (counted by real sends only: known starts, invites, support), every start answers 503 `email busy`, known or not, as today. Only known contacts, invites and support mail can fill them, so an unauthenticated caller can't bring them near the edge. The one way left is an owner inviting addresses they control: that needs Pro and a hub, is limited by the existing invite caps (30 a day per owner), and is tied to their account. The log line for `email busy` stays. An alert to the owner is a later item (the verifier has no alert hook today).
6. **Counters that a /48 can't bloat [5].** The per-address and per-contact keys move from SQLite to a bounded in-memory map (the `createHits` pattern in `links.mjs`, at most 50,000 keys, oldest evicted). Only the pool and cap buckets stay in `people_signin_starts`, which gets an index on `at`. A restart forgets the in-memory counts, as it already forgets live codes.
7. **Per-address limits [10].** `signin/start` alone gets a second address limit of 20 a day; invites keep their own limits (10 an hour per address, 20 a day per Home, 30 a day per owner). `verify` gets an address limit of 30 an hour (in memory), answering 429.
8. **Config [8].** `PEOPLE_NEW_SHARE` is read with `positive()` like the other caps (bad values fall back to 3 with a log line). share = 1 turns the split off and restores rev-0 behaviour, apart from the background send. When cap < share, T is 1 and the start-up log says so.
9. **Logs [11].** "New-contact pool full" has its own once-an-hour timestamp, separate from `email busy`.

## Residual risk (accepted)
- An owner with Pro, a hub and many inboxes can invite those inboxes and then spend the caps in all. Bounded by invite caps, attributable, and logged.
- A real new owner who signs up during a flood gets a dead code; "send again" works once the hour passes.

## Not doing (and why)
- Device attestation (Play Integrity / App Attest): needs an app release; revisit before People goes public beyond the first users.
- Grouping IPv4 by /24: Israeli carriers share NAT ranges; it would block real people.
- A captcha: no web page in the sign-in flow.

## Tests (`relay/verifier/test/signin.test.mjs`, `invites.test.mjs`)
Existing tests that set small caps and use new contacts get `PEOPLE_NEW_SHARE: '1'` [8]: signin.test.mjs 374–391, 470, 554–564; invites.test.mjs 669–697, 706–725. Tests use a fake queue clock so nothing sleeps.
New:
- A flood of new contacts from three addresses fills the pool; then a contact in a Home and a contact with an open invite get real codes; a new contact gets 200, its row exists, no email goes out, and any 6-digit code fails `verify` [1].
- Not known: a bare `people` row; used, revoked and expired invites [11a, 11b].
- Canary: pool at T−1, start a known or a new victim, then start the attacker's own inbox: the same outcome both ways [2, 11c].
- The per-contact limit still answers 429 on the 4th dead-code start [11d]; the pool's day threshold across hours [11e].
- A Resend 429 and an outage: `start` still answers 200 in both cases; the queue retries once, logs, and never sends faster than one per 550 ms [3].
- Same writes on both paths: a dead code counts tries and dies on the 5th, like a real one [6].
- `verify` per-address limit; the in-memory map evicts at its size limit; the index exists [5].
- Logs: pool-full and busy lines each once an hour, independently [11f]; `smsSignin` parity and bad `PEOPLE_NEW_SHARE` values [11g].
- Invites: no 20-a-day address limit; the existing 10-an-hour still applies [10].

## Release
1. Branch `fix/people-email-caps` from `feat/people`, PR into `feat/people`; CI `verifier` green.
2. Independent score ≥9 on this plan and on the code; a security review of the diff.
3. Deploy the verifier only after the owner says yes: back up `/opt/zigdash-relay/deploy` and the DB; tar `relay/verifier` + `deploy/`; `docker compose up -d --build verifier`; check `/v1/people/notice` and one real email sign-in.
