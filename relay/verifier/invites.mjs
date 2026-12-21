// ZigGate people: the owner invites people by contact (an email address, or a
// phone number where PEOPLE_CONTACTS lets SMS in), keeps their names, removes
// them, and approves their phones. The people, phones and sessions are
// people.mjs's; the message goes through signin.mjs's takeInvite and send (its
// limits per contact and per address, both in buckets of invites' own, apart
// from sign-in's, and its caps in all, of email or SMS).
//
// Routes (server.mjs mounts them under /v1/people/), signed by a phone approved
// for some Home (a refused signature, a pending or revoked phone: 401 {error:
// <reason>}, 429 too_many); "owner" is the owner of that Home on a phone approved
// for it (their phone pending for it: 403 pending), anyone else 403 not the owner:
//   POST   /v1/people/invites         owner, {home, name, email | number} -> {id, expires}: one email
//                                     (or SMS) with the link; the contact's open invite to the Home,
//                                     if any, is replaced (its token no longer works) once this one
//                                     is sent; 400 home missing | name | contact | email | number
//                                     (signin.mjs's contactOf), 409 member (already in the Home),
//                                     429 {error: "daily", retry_after} over 20 a day for the Home or
//                                     30 a day for the owner across their Homes; 429 {error: "too
//                                     many", retry_after} over the contact's invite limits or the
//                                     owner's address's (signin.mjs's; both in buckets of invites'
//                                     own, apart from sign-in codes),
//                                     503 email is off | email busy | email failed (sms … for a number)
//   POST   /v1/people/invites/accept  {token}, signed by a phone of a person with the invited
//                                     contact, a pending one too (let into the Home by an email
//                                     invite, see below; else it stays pending for the Home until
//                                     its owner approves it) -> {home, role:"member"}; 410 gone
//                                     for another contact, an expired or revoked invite alike. The
//                                     person's other open invites to the Home (to any of their
//                                     contacts) are revoked with it. A used invite answers the same
//                                     again, changing nothing, only to the member it joined, on a
//                                     phone not rejected for the Home; else 410 gone.
//   GET    /v1/people/invites?home=   owner -> {invites: [{id, name, contact_masked, expires}]}: open
//                                     ones; contact_masked n***@g***.com or +97250*****67
//   DELETE /v1/people/invites/<id>    owner -> {deleted:true}; 404 when not open
//   GET    /v1/people/members?home=   owner -> {members: [{person, name, role,
//                                     phones: [{phone, model, signedInAt, approved}]}]}: approved for
//                                     this Home; phones rejected for it aren't listed. model is what
//                                     the phone said at sign-in, after cleanModel (people.mjs)
//   PATCH  /v1/people/members         owner, {home, person, name} -> {person, name}; 404 not a member
//   DELETE /v1/people/members         owner, {home, person} -> {removed:true}, and the open invites
//                                     to the Home for their contacts revoked; 409 owner, 404 not a member
//   PUT    /v1/people/homes/<home>/name
//                                     owner, {name} -> {home, name}: the Home's name, in GET
//                                     /v1/people/home (gates.mjs); 400 name (1 to 40 after cleanName)
//   POST   /v1/people/phones/<id>/approve | /reject
//                                     owner, {home}, a phone of a person in the Home, pending for it
//                                     -> {phone, approved}: for that Home only (a phone rejected for
//                                     it stays out of it, elsewhere nothing changes); 403 another
//                                     phone (an owner's own phone, only from another of theirs),
//                                     409 already approved, 404 no such phone (rejected too)
//
// Invites: a 128-bit token, kept only as a hash, 48 hours, one membership once, for one
// contact (its key, people.mjs's contactKey); one open per Home and contact;
// at most 20 a day per Home and 30 a day per owner across their Homes (failed
// sends count, refused ones don't). A person's first phone acts in the Home
// they accept as sign-in approved it. Accepting an invite to an email address
// also lets the accepting phone into that Home (that Home only) when it waits
// there: a later phone, one on an address deleted in the last 30 days, one of a
// person an ownership move put in a Home first; not a phone of a person support
// revoked, nor of a person with a number, nor by an SMS invite (a swapped SIM
// gets the codes): those wait for the owner's approval for that Home, as does
// any phone that joins otherwise. An open invite to an email address also joins at a
// sign-in that proves the address (signin.mjs's onSignedIn), as an accept by
// its link would, while its sender owns the Home; not at an owner's People-on
// sign-in, and never by a number (a SIM swap gets new codes, not an old SMS).
// Deleting a person revokes every open invite to their contacts; an owner who
// stops owning a Home (an ownership move, support.mjs)
// has the open invites they sent to it revoked. The message names the owner
// only when their name is letters, spaces, ' and - (at most 30); otherwise it
// names no sender (the landing page does), and holds no other text the owner
// typed. Its text is signin.mjs's INVITE_EMAIL (Hebrew first, then English) or
// INVITE_TEXT, its link https://zigdash.app/i/<token> (env PEOPLE_INVITE_BASE).
// The name is the owner's for the person and kept on the membership, not on the person.
// An accepted invite is an invite_accepted notice to its owner, and a phone left
// waiting for the Home a phone_waiting notice (notices.mjs).

import crypto from 'node:crypto';
import { cleanModel, contactByKey, contactsOf, maskContact, plainText, readBody } from './people.mjs';
import { INVITE_BASE, INVITE_EMAIL, INVITE_TEXT } from './signin.mjs';

const HOUR = 3600000, DAY = 86400000;
export const INVITE_MS = 48 * HOUR;
export const INVITES_PER_DAY = 20; // per Home
export const OWNER_INVITES_PER_DAY = 30; // per owner, across their Homes
const HOME_RE = /^[0-9a-f]{16}$/;
const ID_RE = /^[0-9a-f]{16}$/;
const TOKEN_RE = /^[A-Za-z0-9_-]{22}$/;

/** [name] without control, zero-width and bidi characters, trimmed: 1 to [most] characters, or null. */
export function cleanName(name, most = 40) {
  if (typeof name !== 'string') return null;
  const clean = plainText(name);
  const length = [...clean].length;
  return length >= 1 && length <= most ? clean : null;
}

/** [name] as an invite may name its sender: letters, spaces, ' and -, 1 to 30, with a letter; else null. */
export const senderName = (name) => (typeof name === 'string' && /^(?=.*\p{L})[\p{L} '-]{1,30}$/u.test(name) ? name : null);

/** +97250*****67: enough for the owner to tell invites apart. */
export const maskNumber = (number) => number.slice(0, 6) + '*'.repeat(Math.max(0, number.length - 8)) + number.slice(-2);

const hashToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

/** The invite and member routes on [db] for [people] (createPeople's) and [signin] (createSignin's); [notices] createNotices's, or null. */
export function createInvites(db, people, signin, { now = Date.now, notices = null, inviteBase = INVITE_BASE, planEnded = () => false } = {}) {
  db.exec(`
    create table if not exists people_invites (id text primary key, home text, hash text unique, contact text, name text,
      created integer, expires_at integer, used_at integer, revoked_at integer);
    create index if not exists people_invites_home on people_invites (home, created);
    create index if not exists people_invites_contact on people_invites (contact);
  `);
  // owner: the person who sent it, for their day's count across Homes; added in place.
  if (!db.prepare('pragma table_info(people_invites)').all().some((c) => c.name === 'owner')) {
    db.exec('alter table people_invites add column owner text');
  }
  db.exec('create index if not exists people_invites_owner on people_invites (owner, created)');
  const tx = (fn) => {
    db.exec('begin');
    try { const r = fn(); db.exec('commit'); return r; } catch (e) { db.exec('rollback'); throw e; }
  };
  const openInvite = 'used_at is null and revoked_at is null and expires_at > ?';
  /** Revokes the open invites to [home] for the contact key [key]. */
  const revokeInvites = (home, key) =>
    db.prepare(`update people_invites set revoked_at = ? where home = ? and contact = ? and ${openInvite}`).run(now(), home, key, now());
  // A deleted person's open invites go with them: a new sign-in on their contacts takes none of them.
  // Every invite to them or from them keeps no address or name (home, sender and time stay, for the
  // daily caps, until retain() prunes the expired ones).
  people.onDelete((person) => {
    for (const c of contactsOf(person)) {
      db.prepare(`update people_invites set revoked_at = ? where contact = ? and ${openInvite}`).run(now(), c.key, now());
      db.prepare("update people_invites set contact = '', name = '' where contact = ?").run(c.key);
    }
    db.prepare("update people_invites set contact = '', name = '' where owner = ?").run(person.id);
  });
  // An owner who stops owning a Home (an ownership move: demoted or removed) has their open
  // invites to it revoked; those from before invites kept their sender were the owner's too.
  people.onOwnerLeft((person, home) =>
    db.prepare(`update people_invites set revoked_at = ? where home = ? and (owner = ? or owner is null) and ${openInvite}`)
      .run(now(), home, person, now()));
  /** Seconds until the oldest of [most] invites in the last day ([rows], oldest first) is a day old, or 0 under [most]. */
  const dayWait = (rows, most, t) => (rows.length >= most ? Math.ceil((rows[0].created + DAY - t) / 1000) : 0);

  async function invite(signed, json, address) {
    const home = json.home;
    const name = cleanName(json.name);
    if (!name) return [400, { error: 'name' }];
    const c = signin.contactOf(json);
    if (typeof c === 'string') return [400, { error: c }];
    if (!signin.canSend(c.kind)) return [503, { error: `${c.kind} is off` }];
    const invited = people.personByContact(c);
    if (invited && people.membership(invited.id, home)) return [409, { error: 'member' }];
    const t = now();
    const ofHome = db.prepare('select created from people_invites where home = ? and created > ? order by created limit ?')
      .all(home, t - DAY, INVITES_PER_DAY);
    const ofOwner = db.prepare('select created from people_invites where owner = ? and created > ? order by created limit ?')
      .all(signed.person.id, t - DAY, OWNER_INVITES_PER_DAY);
    const wait = Math.max(dayWait(ofHome, INVITES_PER_DAY, t), dayWait(ofOwner, OWNER_INVITES_PER_DAY, t));
    if (wait > 0) return [429, { error: 'daily', retry_after: wait }];
    const taken = signin.takeInvite(c, address);
    if (taken.retryAfter) return [429, { error: 'too many', retry_after: taken.retryAfter }];
    if (taken.busy) return [503, { error: `${c.kind} busy` }];
    db.prepare('delete from people_invites where expires_at <= ?').run(t); // expired ones are older than the day's count
    const token = crypto.randomBytes(16).toString('base64url');
    const row = { id: crypto.randomBytes(8).toString('hex'), expires: t + INVITE_MS };
    // Kept before sending, so a failed send counts toward the day's 20 and 30 too.
    const { lastInsertRowid } = db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at, owner) values (?, ?, ?, ?, ?, ?, ?, ?)')
      .run(row.id, home, hashToken(token), c.key, name, t, row.expires, signed.person.id);
    // Only a name that can't carry a link or a number reaches the message; none (sign-in leaves none) names no sender.
    const sender = senderName(signed.person.name);
    const message = c.kind === 'email' ? INVITE_EMAIL(sender, token, inviteBase) : { subject: null, text: INVITE_TEXT(sender, token, inviteBase) };
    if (await signin.send(c, message.subject, message.text) !== 'sent') {
      // A sign-in meanwhile may have joined it (joinWaiting): that membership stays, and so does the row.
      db.prepare('update people_invites set revoked_at = ? where id = ? and used_at is null').run(now(), row.id);
      return [503, { error: `${c.kind} failed` }];
    }
    // Sent: it replaces the contact's earlier open invites to the Home (not a later one sent meanwhile).
    db.prepare(`update people_invites set revoked_at = ? where home = ? and contact = ? and rowid < ? and ${openInvite}`)
      .run(now(), home, c.key, lastInsertRowid, now());
    return [200, row];
  }

  function accept(signed, json) {
    const gone = [410, { error: 'gone' }];
    if (typeof json.token !== 'string') return [400, { error: 'bad body' }];
    if (!TOKEN_RE.test(json.token)) return gone;
    // Nothing below awaits: no other request comes between the check and the use.
    const row = db.prepare('select * from people_invites where hash = ? and revoked_at is null and expires_at > ?').get(hashToken(json.token), now());
    if (!row || !contactsOf(signed.person).some((c) => c.key === row.contact)) return gone;
    const role = people.membership(signed.person.id, row.home)?.role;
    if (role === 'owner') return gone;
    if (row.used_at != null) {
      // Used: by this person's sign-in (the app's link path signs in, then accepts) or an earlier
      // tap. Said again, with nothing changed, only to the member it joined, on a phone not rejected there.
      if (role !== 'member' || people.phoneIn(people.phone(signed.phone.id), row.home) === 'rejected') return gone;
      return [200, { home: row.home, role: 'member' }];
    }
    // As at sign-in (joinWaiting): no invite joins once its sender no longer owns the Home. Every
    // real way out of owning revokes them already; invites from before senders were kept were the owner's.
    if (row.owner != null && people.membership(row.owner, row.home)?.role !== 'owner') return gone;
    join(row, signed.person, signed.phone);
    return [200, { home: row.home, role: 'member' }];
  }

  /**
   * Whether joining by [row] lets the phone [phoneId] of [personId] into the invite's Home at
   * once: an invite to an email address (the owner's consent for whoever holds it), a person
   * with no number (so the address is how they got in) whom support hasn't revoked, and the
   * phone, not revoked, pending there. Read at the join, so a revoke after the invite counts.
   */
  function letsIn(row, personId, phoneId) {
    // Today a person with no number has no sms: contact to accept with, so this check and the
    // number's below can't be told apart in a test; kept for the day a person has both.
    if (!row.contact.startsWith('email:')) return false;
    const person = people.person(personId), phone = people.phone(phoneId);
    return person != null && phone != null && person.phone_number == null && person.revoked_at == null &&
      phone.revoked_at == null && people.phoneIn(phone, row.home) === 'pending';
  }

  /**
   * [person] (a row) joins the Home of the open invite [row] as a member, signed in on [phone]
   * (a row): the invite used, their other open invites to the Home revoked, the phone let in
   * when letsIn says so (for that Home only), its owner told, and the owner asked to approve
   * the phone when it still waits there.
   */
  function join(row, person, phone) {
    tx(() => {
      db.prepare('update people_invites set used_at = ? where id = ?').run(now(), row.id);
      for (const c of contactsOf(person)) revokeInvites(row.home, c.key);
      people.addToHome(person.id, row.home, 'member', row.name);
      if (letsIn(row, person.id, phone.id)) people.approvePhone(phone.id, row.home);
    });
    notices?.inviteAccepted(row.owner, row.home, row.name);
    if (people.phoneIn(people.phone(phone.id), row.home) === 'pending') notices?.phoneWaiting(phone.id, row.home);
  }

  /**
   * After a sign-in (signin.mjs's onSignedIn): the open invites to the email address the code
   * proved, oldest first, each joined as its link's accept would. Not for a number, nor at an
   * owner's People-on sign-in ([hubHome]); not into a Home the person is in already, nor by an
   * invite whose sender no longer owns its Home (every real way out revokes those; the tests'
   * expected-contact invites have no sender).
   */
  function joinWaiting(person, phone, { contact, hubHome }) {
    if (contact.kind !== 'email' || hubHome) return;
    const ids = db.prepare(`select id from people_invites where contact = ? and ${openInvite} order by created, rowid`)
      .all(contact.key, now());
    for (const { id } of ids) {
      // Read again: a join revokes the person's other invites to that Home.
      const row = db.prepare(`select * from people_invites where id = ? and ${openInvite}`).get(id, now());
      if (!row || people.membership(person.id, row.home)) continue;
      if (row.owner == null || people.membership(row.owner, row.home)?.role !== 'owner') continue;
      join(row, person, phone);
    }
  }
  signin.onSignedIn(joinWaiting);

  function members(home) {
    const list = people.membersOf(home).map((m) => ({
      person: m.person,
      name: m.name ?? null,
      role: m.role,
      phones: people.phonesOf(m.person).filter((p) => p.revoked_at == null)
        .map((p) => ({ p, state: people.phoneIn(p, home) })).filter(({ state }) => state !== 'rejected')
        .map(({ p, state }) => ({ phone: p.id, model: cleanModel(p.model), signedInAt: p.signed_in_at ?? null, approved: state === 'approved' })),
    }));
    return [200, { members: list }];
  }

  /**
   * Approve or reject [phoneId] for [home], by its owner ([signed]): for that
   * Home only. Only the owner of a Home decides for it, so an owner's own phone
   * is decided for their Home only by them, from another of their phones.
   */
  function decide(signed, phoneId, home, approve) {
    const phone = ID_RE.test(phoneId) ? people.phone(phoneId) : null;
    if (!phone || phone.revoked_at != null || !people.membership(phone.person, home)) return [404, { error: 'no such phone' }];
    if (phone.id === signed.phone.id) return [403, { error: 'another phone' }];
    const state = people.phoneIn(phone, home);
    if (state === 'approved') return [409, { error: 'already approved' }];
    if (state === 'rejected') return [404, { error: 'no such phone' }];
    if (approve) {
      if (!people.approvePhone(phone.id, home)) return [404, { error: 'no such phone' }];
      return [200, { phone: phone.id, approved: true }];
    }
    people.rejectPhone(phone.id, home);
    return [200, { phone: phone.id, approved: false }];
  }

  return {
    /** A deleted Home's invites. */
    dropHome: (home) => { db.prepare('delete from people_invites where home = ?').run(home); },
    /** A deleted owner's Home (inside the deletion): its open invites revoked, and no invite of it keeps an address or a name. */
    closeHome: (home) => {
      db.prepare(`update people_invites set revoked_at = ? where home = ? and ${openInvite}`).run(now(), home, now());
      db.prepare("update people_invites set contact = '', name = '' where home = ?").run(home);
    },

    /**
     * The invite, member and approval routes. [send] is server.mjs's, [address] the
     * client's. False when the request isn't for one of them.
     */
    async handle(req, res, { send, address }) {
      const url = new URL(req.url, 'http://x');
      const path = url.pathname;
      const decision = /^\/v1\/people\/phones\/([^/]+)\/(approve|reject)$/.exec(path);
      const inviteId = /^\/v1\/people\/invites\/([0-9a-f]{16})$/.exec(path)?.[1];
      const homeNamed = /^\/v1\/people\/homes\/([^/]+)\/name$/.exec(path)?.[1];
      const route = decision ? `${req.method} phones` : inviteId ? `${req.method} invite`
        : homeNamed !== undefined ? `${req.method} home name` : `${req.method} ${path}`;
      const routes = ['POST /v1/people/invites', 'POST /v1/people/invites/accept', 'GET /v1/people/invites', 'DELETE invite',
        'GET /v1/people/members', 'PATCH /v1/people/members', 'DELETE /v1/people/members', 'POST phones', 'PUT home name'];
      if (!routes.includes(route)) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      // A phone still pending everywhere may accept: it joins, and waits for this Home's owner too.
      const accepting = route === 'POST /v1/people/invites/accept';
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body }, { pending: accepting });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });
      const reply = ([status, answer]) => send(res, status, answer);

      let json = {};
      if (req.method === 'POST' || req.method === 'PATCH' || req.method === 'PUT' || req.method === 'DELETE') {
        try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
        if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      }
      if (accepting) return reply(accept(signed, json));

      // Every other route is the owner's of one Home.
      let home;
      if (inviteId) home = db.prepare('select home from people_invites where id = ?').get(inviteId)?.home;
      else if (homeNamed !== undefined) home = homeNamed;
      else home = req.method === 'GET' ? url.searchParams.get('home') : json.home;
      const owner = (h) => signed.homes.some((m) => m.home === h && m.role === 'owner');
      const pendingOwner = (h) => signed.pendingHomes.some((m) => m.home === h && m.role === 'owner');
      if (inviteId) {
        if (home && pendingOwner(home)) return send(res, 403, { error: 'pending' });
        if (!home || !owner(home)) return send(res, 404, { error: 'no such invite' });
      } else {
        if (typeof home !== 'string' || !HOME_RE.test(home)) return send(res, 400, { error: 'home missing' });
        if (pendingOwner(home)) return send(res, 403, { error: 'pending' });
        if (!owner(home)) return send(res, 403, { error: 'not the owner' });
      }

      if (decision) return reply(decide(signed, decision[1], home, decision[2] === 'approve'));
      if (route === 'PUT home name') {
        const name = cleanName(json.name);
        if (!name) return send(res, 400, { error: 'name' });
        people.setHomeName(home, name);
        return send(res, 200, { home, name });
      }

      if (route === 'POST /v1/people/invites') {
        // A plus Home whose plan ended invites nobody new; listing, revoking and removing still work.
        if (planEnded(home)) return send(res, 402, { error: 'plan_ended' });
        return reply(await invite(signed, json, address));
      }
      if (route === 'GET /v1/people/invites') {
        const invites = db.prepare(`select * from people_invites where home = ? and contact <> '' and ${openInvite} order by created`).all(home, now())
          .map((i) => ({ id: i.id, name: i.name, contact_masked: maskContact(contactByKey(i.contact), maskNumber), expires: i.expires_at }));
        return send(res, 200, { invites });
      }
      if (route === 'DELETE invite') {
        const done = db.prepare(`update people_invites set revoked_at = ? where id = ? and ${openInvite}`).run(now(), inviteId, now());
        if (done.changes !== 1) return send(res, 404, { error: 'no such invite' });
        return send(res, 200, { deleted: true });
      }
      if (route === 'GET /v1/people/members') return reply(members(home));

      const person = typeof json.person === 'string' && ID_RE.test(json.person) ? json.person : null;
      if (!person || !people.membership(person, home)) return send(res, 404, { error: 'not a member' });
      if (route === 'PATCH /v1/people/members') {
        const name = cleanName(json.name);
        if (!name) return send(res, 400, { error: 'name' });
        people.renameInHome(person, home, name);
        return send(res, 200, { person, name });
      }
      const outcome = people.removeFromHome(person, home);
      if (outcome === 'owner') return send(res, 409, { error: 'owner' });
      // Their open invites to the Home go with them: none brings them back.
      for (const c of contactsOf(people.person(person))) revokeInvites(home, c.key);
      return send(res, 200, { removed: true });
    },
  };
}
