# People: email caps (plan rev 3)

Rev 1 (4/10) and rev 2 (5/10, both Gemini 4 Neon) gave people already in a Home a share of the cap that strangers couldn't use. Each time the reviewer found new ways to tell known from unknown emails (pool state, send timing, database writes, evicted counters). Any rule that treats known and unknown contacts differently on the sign-in path gives that away, so rev 3 drops the idea. The owner chose the per-address limits (2026-12-05) and keeps Resend's free tier: People doesn't need more than 100 emails a day.

## Problem
Caps in all: 30 emails an hour and 90 a day (Resend's free tier is 100 a day). Per client address (IPv4, or IPv6 by /64): 10 starts an hour, shared by sign-in and invites, with no daily limit. Three addresses fill the hourly cap, and the same three fill the day in three hours (or one address in nine).

## Change (server only, `relay/verifier/signin.mjs`)
1. **Sign-in: 20 starts a day per address**, as well as 10 an hour. Filling the 90-a-day cap now takes at least five addresses instead of three hours' worth from three.
2. **Invites get their own per-address limit** (`invite-ip:<address>`, 10 an hour). Before, invites and sign-ins shared one. A family that sent invites from home Wi-Fi could lock itself out of signing in, and the new daily limit would have made that worse.
3. **An index on `people_signin_starts (at)`**, for the expiry delete that runs on every start.

Nothing on the sign-in path looks at who the contact is, as before. Rows are written only when a start is let through, so their number stays bounded by the caps.

## What this does not fix
A caller with many addresses (a few cloud VMs, or IPv6 /64s from one /48) can still fill the caps and block sign-in for everyone until the window passes. The real fixes are more capacity (paid Resend, $20 a month: no daily cap) and device attestation (Play Integrity / App Attest) before People goes public beyond the first users.

## Tests
- A client address: 20 starts a day, then 429 until the first is a day old (`signin.test.mjs`).
- Ten invites from one address, then ten sign-ins from the same address still pass (`invites.test.mjs`).
- All 272 verifier tests pass.

## Release
PR into `feat/people`; CI `verifier`; independent score ≥9. Deploy only with the owner's OK, together with the next verifier deploy.

Deploy transition (no migration needed): invites stored in the last 24 hours sit under the old shared `ip:<address>` key, so for up to a day they still count against that address's sign-ins, and `invite-ip:` starts empty. Both effects end within 24 hours and stay inside the per-Home, per-owner and overall caps.
