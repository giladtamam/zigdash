// Sign-in sends a code only to an expected contact (signin.mjs): a person's, an
// open invite's, a pending move's, or with a Home's relay login. Tests that sign
// a new contact in for some other purpose give it an open invite first, to a
// Home nobody uses, as an owner's invite would. It has no sender, so the sign-in
// joins nothing by it (invites.mjs's joinWaiting); nothing else changes for it.
import crypto from 'node:crypto';
import { contactKey, normaliseEmail } from '../people.mjs';
import { normaliseNumber } from '../signin.mjs';

export const EXPECT_HOME = 'eeeeeeeeeeeeeeee';

/** An open invite to the contact in [body] ({number} or {email}), unless it is expected already. */
export function expectContact(v, body) {
  if (!body || typeof body !== 'object') return;
  const email = typeof body.email === 'string' ? normaliseEmail(body.email) : null;
  const number = typeof body.number === 'string' ? normaliseNumber(body.number) : null;
  for (const c of [email && { kind: 'email', value: email }, number && { kind: 'sms', value: number }]) {
    if (!c || v.people.personByContact(c)) continue;
    const key = contactKey(c), t = Date.now() - 1000;
    v.db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at) values (?, ?, ?, ?, ?, ?, ?)')
      .run(crypto.randomBytes(8).toString('hex'), EXPECT_HOME, crypto.randomBytes(16).toString('hex'), key, 'Test', t, 8640000000000000);
  }
}

/**
 * Marks [homes] as Homes People may be turned on for (homes.people_ok = 1), as `homes install`
 * does for a prepared hub (docs/design/people-prepared-hubs.md). A test that turns People on
 * for a Home it just made calls this first; a Home left out is refused with 409 people_not_offered.
 */
export function offerPeople(v, ...homes) {
  for (const home of homes) {
    if (v.db.prepare('update homes set people_ok = 1 where id = ?').run(home).changes !== 1) throw new Error(`no such Home: ${home}`);
  }
}
