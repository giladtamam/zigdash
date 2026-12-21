// ZigGate people on the verifier: people who may open a Home's gate without
// the Home key, each signed in on their own phone.
//
// A person has a contact or two (an email address, a phone number in E.164;
// one at least), a name (none yet after sign-in) and the language of their
// emails (he or en, from sign-in; none when a move made them), and belongs to
// Homes as their owner (one per Home) or a member.
// Each of their phones holds an Ed25519 device key (raw 32 bytes, base64url)
// and is pending until approved. Approval is per Home: a phone acts in a Home
// when it is approved for it (its owner approved it, or it claimed the Home),
// or approved for all of the person's Homes (a person's first phone, as sign-in
// decides). Revoking a person makes their phones pending again everywhere and
// marks them revoked: any later sign-in of theirs waits for approval.
// A deleted person's contacts are kept 30 days as keyed hashes: a sign-in on one
// within them is not a first phone (pending), so a swapped SIM (or a taken
// mailbox) can't delete someone and come back approved.
//
// A contact is {kind: 'email' | 'sms', value, key}: the value a lower-cased,
// trimmed address (EMAIL_RE, at most 254 characters) or an E.164 number; the
// key (contactKey) email:<address> or the number, the one key codes, invites,
// moves, rate limits and deleted hashes go by.
// An ownership move (support.mjs) makes another person the Home's owner: the
// old owner stays a member or leaves. When the new owner has no phone approved
// for that Home, their next sign-in within 7 days of the move is approved for it
// (people_preapproved); the row goes as soon as a phone of theirs acts in the
// Home, and after those 7 days a phone of theirs waits like any other.
// A session is bound to one phone: 90 days, renewed on every use; one per phone
// (a new one ends the last).
//
// Every request is signed by the phone's device key:
//   X-ZD-Phone  the phone's id
//   X-ZD-Time   unix seconds, at most 60 s off
//   X-ZD-Nonce  16–64 of [A-Za-z0-9_-], not seen from that phone in the last 5 minutes
//   X-ZD-Sig    Ed25519 signature (base64url) over METHOD\nPATH\nTIME\nNONCE\nsha256hex(body),
//               PATH as sent (with its query string, if any)
// At most 30 signed requests a minute per phone (429 {error: too_many}).
//
// Routes (server.mjs mounts them under /v1/people/):
//   DELETE /v1/people/me     signed -> {deleted:true, homes}: the person, their phones, sessions
//                            and memberships deleted, their contacts' open invites revoked; 409
//                            owner for an owner unless ?homes=off (3.12 on), then [homes], the
//                            Homes they owned, leave People with them (onOwnedHomeGone: every member and link
//                            ends, the service keys, the Home's name and its invites' contacts
//                            go, a pending move is void and its Engine told, best effort, within
//                            5 s, before the answer); 403 pending unless the phone is approved
//                            in every Home of theirs (with none, approved by sign-in)
//   POST   /v1/people/signout  signed (pending too) -> {signed_out:true}: the signing phone's
//                            session ends and its push subscription goes (onSignOut); the
//                            phone signs in again with a new code
//   POST   /v1/people/owner  signed (pending too, for a person in no Home) and the Home's
//                            phone login (Basic), {home}: the person becomes the Home's owner,
//                            the signing phone approved for it; 409 owned when it has one; 409
//                            people_not_offered for a Home not marked for People (server.mjs's
//                            peopleOk), asked after the login and the plan
//   A refused signature answers 401 {error: <reason>}, or 429 {error: too_many}.
//
// Sign-in (by email or SMS) is signin.mjs; invites, members and approvals invites.mjs.
// Presses come later; they use the functions returned here.

import crypto from 'node:crypto';

const DAY = 86400000;
export const SESSION_DAYS = 90;
const SKEW_MS = 60000;      // the most a request's time may be off
const NONCE_MS = 5 * 60000; // a nonce is remembered this long per phone
const PHONE_PER_MINUTE = 30; // signed requests a phone may make a minute
export const DELETED_DAYS = 30; // a deleted contact's sign-in is not a first phone this long
export const PREAPPROVED_DAYS = 7; // a move's approval of the new owner's next sign-in lasts this long

const id = () => crypto.randomBytes(8).toString('hex');
const sha256hex = (b) => crypto.createHash('sha256').update(b).digest('hex');

/** The text a phone signs for one request. */
export function signedText(method, path, time, nonce, body) {
  return `${method.toUpperCase()}\n${path}\n${time}\n${nonce}\n${sha256hex(body ?? Buffer.alloc(0))}`;
}

/** An Ed25519 public key from its raw 32 bytes in base64url, or null. */
export function devicePublicKey(raw) {
  if (typeof raw !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(raw) || Buffer.from(raw, 'base64url').length !== 32) return null;
  try { return crypto.createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: raw }, format: 'jwk' }); } catch { return null; }
}

/** [text] without control, zero-width and bidi characters, trimmed; '' for a non-string. */
export const plainText = (text) => (typeof text === 'string' ? text.replace(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu, '').trim() : '');

/** A phone's model as the phone says it: plain text, at most 40 characters ('' when none). */
export const cleanModel = (model) => [...plainText(model)].slice(0, 40).join('').trim();

/** An email address as kept: lower-cased and trimmed, nothing else rewritten. The app has the same one. */
export const EMAIL_RE = /^(?!\.)(?!.*\.\.)[a-z0-9._%+-]{1,64}(?<!\.)@[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$/;

/** [email] lower-cased and trimmed, or null when it isn't an address (EMAIL_RE, at most 254 characters). */
export function normaliseEmail(email) {
  if (typeof email !== 'string') return null;
  const e = email.trim().toLowerCase();
  return e.length <= 254 && EMAIL_RE.test(e) ? e : null;
}

/**
 * The mailbox an address (normaliseEmail's) reaches, for rate limits only: no +tag,
 * and for Gmail no dots and gmail.com for googlemail.com. Never kept or sent to.
 */
export function canonicalEmail(email) {
  const at = email.lastIndexOf('@');
  let local = email.slice(0, at), domain = email.slice(at + 1);
  const plus = local.indexOf('+');
  if (plus > 0) local = local.slice(0, plus);
  if (domain === 'googlemail.com') domain = 'gmail.com';
  if (domain === 'gmail.com') local = local.replaceAll('.', '') || local;
  return `${local}@${domain}`;
}

/** A contact's key: email:<address> for an email, the E.164 number for a phone. */
export const contactKey = (c) => (c.kind === 'email' ? `email:${c.value}` : c.value);

/** A contact of [kind] with [value] (normalised already), its key filled in. */
export const contact = (kind, value) => ({ kind, value, key: contactKey({ kind, value }) });

/** The contact a key (contactKey's) is for. */
export const contactByKey = (key) => (key.startsWith('email:') ? contact('email', key.slice(6)) : contact('sms', key));

/** A person's (a row's) contacts, the email first. */
export const contactsOf = (person) => [
  ...(person.email ? [contact('email', person.email)] : []),
  ...(person.phone_number ? [contact('sms', person.phone_number)] : []),
];

/**
 * [c] masked: an email as n***@g***.com (the local part's and the domain's
 * first character, * when not a letter or digit, and the last label); a number
 * by [maskNumber], each site's own (as it is when not given).
 */
export function maskContact(c, maskNumber = (n) => n) {
  if (c.kind !== 'email') return maskNumber(c.value);
  const [local, domain] = c.value.split('@');
  const first = (s) => (/^[a-z0-9]/.test(s) ? s[0] : '*');
  return `${first(local)}***@${first(domain)}***.${domain.split('.').at(-1)}`;
}

/**
 * The people store on [db] (the verifier's DatabaseSync). [key] (PEOPLE_KEY_FILE's,
 * or null: a random one kept in [db]) keys deleted contacts' hashes. [now] is the
 * clock (tests move it).
 */
export function createPeople(db, { key = null, now = Date.now } = {}) {
  db.exec(`
    create table if not exists people (id text primary key, name text, phone_number text unique, email text, lang text,
      created integer);
    create unique index if not exists people_email on people (email);
    create table if not exists people_phones (id text primary key, person text, public_key text unique, model text,
      approved integer, created integer, signed_in_at integer, revoked_at integer);
    create table if not exists people_sessions (id text primary key, phone text, created integer, expires_at integer, revoked_at integer);
    create table if not exists people_homes (person text, home text, role text, primary key (person, home));
    create unique index if not exists people_one_owner on people_homes (home) where role = 'owner';
    create table if not exists people_nonces (phone text, nonce text, seen_at integer, primary key (phone, nonce));
    create index if not exists people_nonces_seen on people_nonces (seen_at);
    create index if not exists people_phones_person on people_phones (person);
    create index if not exists people_sessions_phone on people_sessions (phone);
    create table if not exists people_phone_homes (phone text, home text, approved integer, primary key (phone, home));
    create index if not exists people_phone_homes_home on people_phone_homes (home);
    create table if not exists people_deleted (hash text primary key, deleted_at integer);
    create table if not exists people_secrets (name text primary key, value blob);
    create table if not exists people_preapproved (person text, home text, expires_at integer, primary key (person, home));
    create table if not exists people_home_names (home text primary key, name text);
  `);
  if (!key) db.prepare('insert or ignore into people_secrets (name, value) values (?, ?)').run('deleted numbers', crypto.randomBytes(32));
  const numberKey = key ? crypto.createHmac('sha256', key).update('deleted numbers').digest()
    : db.prepare('select value from people_secrets where name = ?').get('deleted numbers').value;
  const contactHash = (key) => crypto.createHmac('sha256', numberKey).update(key).digest('hex');
  const onDelete = []; // called with the person's row inside deletePerson's transaction; may return the work after it
  const onOwnedHomeGone = []; // called with (home, person row) per owned Home inside it; may return the work after it
  const onOwnerLeft = []; // called with (person id, home) inside moveOwner's transaction
  const onPhoneGone = []; // called with a phone's id when it is revoked, its person revoked, or deleted
  const onSignOut = []; // called with a phone's id when it signs out (POST /v1/people/signout)
  // revoked_at: when the person was revoked (their phones wait for approval again); added in place.
  if (!db.prepare('pragma table_info(people)').all().some((c) => c.name === 'revoked_at')) {
    db.exec('alter table people add column revoked_at integer');
  }
  // expires_at: when a move's approval of the next sign-in lapses; added in place (rows without it approve nothing).
  if (!db.prepare('pragma table_info(people_preapproved)').all().some((c) => c.name === 'expires_at')) {
    db.exec('alter table people_preapproved add column expires_at integer');
  }
  // name: the owner's name for a member, kept per Home (invites.mjs); added in place.
  if (!db.prepare('pragma table_info(people_homes)').all().some((c) => c.name === 'name')) {
    db.exec('alter table people_homes add column name text');
  }
  // Inside another module's transaction (one deletion spans several), the work joins it.
  const tx = (fn) => {
    if (db.isTransaction) return fn();
    db.exec('begin');
    try { const r = fn(); db.exec('commit'); return r; } catch (e) { db.exec('rollback'); throw e; }
  };
  const personRow = (personId) => db.prepare('select * from people where id = ?').get(personId);
  const phoneRow = (phoneId) => db.prepare('select * from people_phones where id = ?').get(phoneId);
  const homesOf = (personId) => db.prepare('select home, role from people_homes where person = ? order by home').all(personId);
  /** Whether the phone (a row) may act in the Home: approved for all, or for that Home. */
  const approvedIn = (phone, home) => !!phone.approved ||
    !!db.prepare('select 1 from people_phone_homes where phone = ? and home = ? and approved = 1').get(phone.id, home);
  const endSessions = (where, ...args) =>
    db.prepare(`update people_sessions set revoked_at = ? where revoked_at is null and ${where}`).run(now(), ...args);

  /**
   * deletePerson's transaction: {outcome, after, homes}, [after] the hooks' work for once it is
   * committed, [homes] the Homes they owned (left People). [owner] false: 'owner' for someone
   * who owns a Home, nothing deleted (the app before 3.12 can't turn their People off).
   */
  function deleteNow(personId, { owner = true } = {}) {
    const after = [];
    const homes = [];
    const outcome = tx(() => {
      const person = personRow(personId);
      if (!person) return 'missing';
      const owned = homesOf(personId).filter((h) => h.role === 'owner').map((h) => h.home);
      if (owned.length && !owner) return 'owner';
      for (const home of owned) {
        homes.push(home);
        for (const fn of onOwnedHomeGone) {
          const then = fn(home, person);
          if (typeof then === 'function') after.push(then);
        }
        people.dropHome(home);
      }
      for (const fn of onDelete) {
        const then = fn(person);
        if (typeof then === 'function') after.push(then);
      }
      for (const p of people.phonesOf(personId)) for (const fn of onPhoneGone) fn(p.id);
      db.prepare('delete from people_deleted where deleted_at <= ?').run(now() - DELETED_DAYS * DAY);
      for (const c of contactsOf(person)) {
        db.prepare('insert or replace into people_deleted (hash, deleted_at) values (?, ?)').run(contactHash(c.key), now());
      }
      const phones = "(select id from people_phones where person = ?)";
      db.prepare(`delete from people_sessions where phone in ${phones}`).run(personId);
      db.prepare(`delete from people_nonces where phone in ${phones}`).run(personId);
      db.prepare(`delete from people_phone_homes where phone in ${phones}`).run(personId);
      db.prepare('delete from people_phones where person = ?').run(personId);
      db.prepare('delete from people_homes where person = ?').run(personId);
      db.prepare('delete from people_preapproved where person = ?').run(personId);
      db.prepare('delete from people where id = ?').run(personId);
      return 'deleted';
    });
    const deleted = outcome === 'deleted';
    return { outcome, after: deleted ? after : [], homes: deleted ? homes : [] };
  }

  const people = {
    /**
     * A new person, named or not (null), with a phone number, an email address
     * (normalised already) or both; throws on a bad name, number or address, on
     * neither, or on one already taken.
     */
    createPerson({ name = null, phoneNumber = null, email = null }) {
      if (name !== null && (typeof name !== 'string' || !name.trim() || name.length > 100)) throw new Error('name: 1 to 100 characters');
      if (phoneNumber == null && email == null) throw new Error('a phone number or an email address');
      if (phoneNumber != null && (typeof phoneNumber !== 'string' || !/^\+[1-9][0-9]{6,14}$/.test(phoneNumber))) throw new Error('phone number: E.164');
      if (email != null && normaliseEmail(email) !== email) throw new Error('email: an address, lower case');
      if (phoneNumber != null && db.prepare('select 1 from people where phone_number = ?').get(phoneNumber)) throw new Error('phone number taken');
      if (email != null && db.prepare('select 1 from people where email = ?').get(email)) throw new Error('email taken');
      const person = { id: id(), name: name?.trim() ?? null, phone_number: phoneNumber, email, lang: null, created: now() };
      db.prepare('insert into people (id, name, phone_number, email, created) values (?, ?, ?, ?, ?)')
        .run(person.id, person.name, person.phone_number, person.email, person.created);
      return person;
    },
    person: (personId) => personRow(personId) ?? null,
    personByNumber: (phoneNumber) => db.prepare('select * from people where phone_number = ?').get(phoneNumber) ?? null,
    /** Keeps [lang] (he or en; anything else is left out) as the language the person's emails are in. */
    setLang(personId, lang) {
      if (lang === 'he' || lang === 'en') db.prepare('update people set lang = ? where id = ?').run(lang, personId);
    },
    /** The person with contact [c] (by email or number), or null. */
    personByContact: (c) => (c.kind === 'email'
      ? db.prepare('select * from people where email = ?').get(c.value)
      : db.prepare('select * from people where phone_number = ?').get(c.value)) ?? null,

    /** A phone of [personId], pending approval; throws on a bad or already used key. */
    addPhone(personId, { publicKey: key, model }) {
      if (!personRow(personId)) throw new Error('no such person');
      if (!devicePublicKey(key)) throw new Error('public key: Ed25519, 32 bytes base64url');
      if (db.prepare('select 1 from people_phones where public_key = ?').get(key)) throw new Error('public key in use');
      const phone = { id: id(), person: personId, public_key: key, model: cleanModel(model), approved: 0, created: now() };
      db.prepare('insert into people_phones (id, person, public_key, model, approved, created) values (?, ?, ?, ?, ?, ?)')
        .run(phone.id, phone.person, phone.public_key, phone.model, phone.approved, phone.created);
      return phone;
    },
    phone: (phoneId) => phoneRow(phoneId) ?? null,
    phoneByKey: (key) => db.prepare('select * from people_phones where public_key = ?').get(key) ?? null,
    phonesOf: (personId) => db.prepare('select * from people_phones where person = ? order by created').all(personId),
    /**
     * Approves the phone for [home], or for all of the person's Homes without one
     * (sign-in's first phone). False for an unknown or revoked phone. Only an
     * approval for all lifts a revoked person's revoke: one Home's owner can't
     * lift it for sign-in's first-phone rule or for other Homes.
     */
    approvePhone: (phoneId, home = null) => tx(() => {
      const phone = phoneRow(phoneId);
      if (!phone || phone.revoked_at != null) return false;
      if (home == null) db.prepare('update people_phones set approved = 1 where id = ?').run(phoneId);
      else db.prepare('insert or replace into people_phone_homes (phone, home, approved) values (?, ?, 1)').run(phoneId, home);
      if (home == null) db.prepare('update people set revoked_at = null where id = ?').run(phone.person);
      return true;
    }),
    /** Refuses a phone pending for [home]: it stays out of that Home for good, and nothing else changes for it. */
    rejectPhone: (phoneId, home) => {
      db.prepare('insert or replace into people_phone_homes (phone, home, approved) values (?, ?, 0)').run(phoneId, home);
    },
    /** 'approved', 'rejected' or 'pending': what the phone (a row) is in the Home. */
    phoneIn(phone, home) {
      if (phone.approved) return 'approved';
      const row = db.prepare('select approved from people_phone_homes where phone = ? and home = ?').get(phone.id, home);
      return row ? (row.approved ? 'approved' : 'rejected') : 'pending';
    },
    /**
     * The phone can't sign anything again; its sessions end at once. Its model
     * goes; its public key stays (until the person is deleted) so the same
     * device is refused at sign-in ('device revoked'), not added again.
     */
    revokePhone: (phoneId) => tx(() => {
      endSessions('phone = ?', phoneId);
      for (const fn of onPhoneGone) fn(phoneId);
      db.prepare('delete from people_phone_homes where phone = ?').run(phoneId);
      return db.prepare('update people_phones set approved = 0, model = null, revoked_at = coalesce(revoked_at, ?) where id = ?').run(now(), phoneId).changes === 1;
    }),
    /**
     * Every session of every phone of the person ends at once, and the person is
     * marked revoked: their phones may sign in again, but pending approval.
     * The number of sessions ended.
     */
    revokePerson: (personId) => tx(() => {
      db.prepare('update people set revoked_at = coalesce(revoked_at, ?) where id = ?').run(now(), personId);
      for (const p of people.phonesOf(personId)) for (const fn of onPhoneGone) fn(p.id);
      db.prepare('update people_phones set approved = 0 where person = ?').run(personId);
      db.prepare('delete from people_phone_homes where phone in (select id from people_phones where person = ?)').run(personId);
      return endSessions('phone in (select id from people_phones where person = ?)', personId).changes;
    }),

    /** A new session for a phone (pending ones too: signing waits for approval); the phone's last one ends. */
    createSession(phoneId) {
      const phone = phoneRow(phoneId);
      if (!phone || phone.revoked_at != null) throw new Error('no such phone');
      return tx(() => {
        endSessions('phone = ?', phoneId);
        const t = now();
        const session = { id: id(), phone: phoneId, created: t, expires_at: t + SESSION_DAYS * DAY };
        db.prepare('insert into people_sessions (id, phone, created, expires_at) values (?, ?, ?, ?)')
          .run(session.id, session.phone, session.created, session.expires_at);
        db.prepare('update people_phones set signed_in_at = ? where id = ?').run(t, phoneId);
        return session;
      });
    },
    /** 90 days from now for a live session; false when it is revoked or expired. */
    renewSession: (sessionId) =>
      db.prepare('update people_sessions set expires_at = ? where id = ? and revoked_at is null and expires_at > ?')
        .run(now() + SESSION_DAYS * DAY, sessionId, now()).changes === 1,
    revokeSession: (sessionId) => endSessions('id = ?', sessionId).changes === 1,

    homesOf,
    /**
     * Adds the person to a Home as 'member' or 'owner', with the owner's [name]
     * for them (null keeps the one they have); throws when the Home has another
     * owner, or for its owner.
     */
    addToHome(personId, home, role, name = null) {
      if (role !== 'owner' && role !== 'member') throw new Error('role: owner or member');
      if (!personRow(personId)) throw new Error('no such person');
      if (db.prepare("select 1 from people_homes where person = ? and home = ? and role = 'owner'").get(personId, home)) {
        throw new Error('already the owner');
      }
      db.prepare(`insert into people_homes (person, home, role, name) values (?, ?, ?, ?)
        on conflict (person, home) do update set role = excluded.role, name = coalesce(excluded.name, name)`)
        .run(personId, home, role, name);
    },
    /** The person's membership of the Home ({person, home, role, name}), or null. */
    membership: (personId, home) => db.prepare('select * from people_homes where person = ? and home = ?').get(personId, home) ?? null,
    /** The Home's people, the owner first. */
    membersOf: (home) => db.prepare("select * from people_homes where home = ? order by role = 'owner' desc, rowid").all(home),
    /** The Home's name, set by its owner (invites.mjs; kept through an ownership move), or null when none is set. */
    homeName: (home) => db.prepare('select name from people_home_names where home = ?').get(home)?.name ?? null,
    /** Names the Home ([name] already cleaned). */
    setHomeName: (home, name) =>
      db.prepare('insert into people_home_names (home, name) values (?, ?) on conflict (home) do update set name = excluded.name').run(home, name),
    /** False when the person isn't in the Home. */
    renameInHome: (personId, home, name) =>
      db.prepare('update people_homes set name = ? where person = ? and home = ?').run(name, personId, home).changes === 1,
    /**
     * Takes a member out of the Home: their next signed request no longer has it,
     * so their sessions stop reaching it at once, and their phones' decisions for
     * it are forgotten. 'removed', 'owner' or 'missing'.
     */
    removeFromHome: (personId, home) => tx(() => {
      const row = db.prepare('select role from people_homes where person = ? and home = ?').get(personId, home);
      if (!row) return 'missing';
      if (row.role === 'owner') return 'owner';
      db.prepare('delete from people_homes where person = ? and home = ?').run(personId, home);
      db.prepare('delete from people_phone_homes where home = ? and phone in (select id from people_phones where person = ?)').run(home, personId);
      db.prepare('delete from people_preapproved where person = ? and home = ?').run(personId, home);
      return 'removed';
    }),
    /**
     * Binds the person as the Home's owner while it has none: 'ok' or 'owned'.
     * [phoneId], the phone that claimed it, is approved for the Home.
     */
    claimOwner: (personId, home, phoneId = null) => tx(() => {
      if (db.prepare("select 1 from people_homes where home = ? and role = 'owner'").get(home)) return 'owned';
      people.addToHome(personId, home, 'owner');
      if (phoneId) db.prepare('insert or replace into people_phone_homes (phone, home, approved) values (?, ?, 1)').run(phoneId, home);
      return 'ok';
    }),
    /**
     * Makes [personId] the Home's owner (an ownership move): the old owner stays a
     * member, or with [removeOld] leaves the Home as removeFromHome does; the
     * onOwnerLeft hooks run for them. When no phone of the new owner is approved
     * for the Home, their next sign-in within 7 days is (takePreapproved). The old
     * owner's id, or null when it had none.
     */
    moveOwner: (home, personId, { removeOld = false } = {}) => tx(() => {
      if (!personRow(personId)) throw new Error('no such person');
      const old = db.prepare("select person from people_homes where home = ? and role = 'owner'").get(home)?.person ?? null;
      if (old === personId) return old;
      if (old) {
        if (removeOld) {
          db.prepare('delete from people_homes where person = ? and home = ?').run(old, home);
          db.prepare('delete from people_phone_homes where home = ? and phone in (select id from people_phones where person = ?)').run(home, old);
        } else {
          db.prepare("update people_homes set role = 'member' where person = ? and home = ?").run(old, home);
        }
        // A move to them that they never signed in for no longer approves anything here.
        db.prepare('delete from people_preapproved where person = ? and home = ?').run(old, home);
        for (const fn of onOwnerLeft) fn(old, home);
      }
      people.addToHome(personId, home, 'owner');
      // Only for an owner who can't act here yet, and not for long: a number's SIM may change hands.
      if (!people.phonesOf(personId).some((p) => p.revoked_at == null && approvedIn(p, home))) {
        db.prepare('insert or replace into people_preapproved (person, home, expires_at) values (?, ?, ?)')
          .run(personId, home, now() + PREAPPROVED_DAYS * DAY);
      }
      return old;
    }),
    /** [fn] (person id, home) runs when a person stops owning a Home, inside the change. */
    onOwnerLeft: (fn) => { onOwnerLeft.push(fn); },
    /**
     * Approves [phoneId] for the Homes waiting for the person's next sign-in
     * (moveOwner's, within their 7 days) that they are still in, and forgets them:
     * the Homes it was approved for.
     */
    takePreapproved: (personId, phoneId) => {
      // A person revoked since waits for the owner like anyone revoked; the rows wait for a sign-in after it's lifted.
      if (personRow(personId)?.revoked_at != null) return [];
      const homes = db.prepare(`select p.home from people_preapproved p join people_homes h on h.person = p.person and h.home = p.home
        where p.person = ? and p.expires_at > ?`).all(personId, now()).map((r) => r.home);
      const approved = homes.filter((home) => people.approvePhone(phoneId, home));
      db.prepare('delete from people_preapproved where person = ?').run(personId);
      return approved;
    },
    /** Moves' approvals past their 7 days, deleted: the number of rows. */
    prunePreapproved: () => Number(db.prepare('delete from people_preapproved where expires_at is null or expires_at <= ?').run(now()).changes),
    /** A deleted Home's memberships and phone decisions. */
    dropHome: (home) => {
      db.prepare('delete from people_homes where home = ?').run(home);
      db.prepare('delete from people_phone_homes where home = ?').run(home);
      db.prepare('delete from people_preapproved where home = ?').run(home);
      db.prepare('delete from people_home_names where home = ?').run(home);
    },

    /**
     * Deletes the person with their phones, sessions, nonces and memberships, and
     * keeps each of their contacts' hash 30 days (deletedLately): 'deleted' or 'missing'.
     * Each Home they own leaves People in the same transaction (the onOwnedHomeGone
     * hooks, then dropHome); the work those hooks hand back runs after it, not waited
     * for here (deletePersonAndTell waits).
     */
    deletePerson: (personId) => {
      const { outcome, after } = deleteNow(personId);
      for (const fn of after) Promise.resolve().then(fn).catch(() => {});
      return outcome;
    },
    /**
     * deletePerson, then the hooks' work after it (an Engine told its move is off),
     * each given at most [waitMs]; a failing or slow one doesn't undo the deletion.
     */
    deletePersonAndTell: async (personId, { waitMs = 5000 } = {}) =>
      (await people.deleteAccount(personId, { waitMs })).outcome,
    /**
     * deletePersonAndTell for DELETE /v1/people/me: {outcome, homes}, [homes] the
     * Homes they owned; [owner] false refuses ('owner') someone who owns one.
     */
    deleteAccount: async (personId, { waitMs = 5000, owner = true } = {}) => {
      const { outcome, after, homes } = deleteNow(personId, { owner });
      await Promise.all(after.map((fn) => {
        let timer;
        const limit = new Promise((resolve) => { timer = setTimeout(resolve, waitMs); timer.unref?.(); });
        return Promise.race([Promise.resolve().then(fn).catch(() => {}), limit]).finally(() => clearTimeout(timer));
      }));
      return { outcome, homes };
    },
    /** Whether a person with the contact key [key] (contactKey's; a number is its own) was deleted in the last 30 days. */
    deletedLately: (key) =>
      !!db.prepare('select 1 from people_deleted where hash = ? and deleted_at > ?').get(contactHash(key), now() - DELETED_DAYS * DAY),
    /** [fn] (the person's row) runs when a person is deleted, inside the deletion; it may return a function to run after it. */
    onDelete: (fn) => { onDelete.push(fn); },
    /**
     * [fn] (home, the person's row) runs for each Home a deleted person owned, inside the
     * deletion and before the Home's memberships go; it may return a function to run after it.
     */
    onOwnedHomeGone: (fn) => { onOwnedHomeGone.push(fn); },
    /** [fn] (a phone's id) runs when the phone is revoked, its person revoked or deleted, inside the change. */
    onPhoneGone: (fn) => { onPhoneGone.push(fn); },
    onSignOut: (fn) => { onSignOut.push(fn); },
    /** Whether the phone's last session is live: not revoked, not expired. */
    signedIn: (phoneId) => {
      const session = db.prepare('select revoked_at, expires_at from people_sessions where phone = ? order by rowid desc limit 1').get(phoneId);
      return !!session && session.revoked_at == null && session.expires_at > now();
    },

    /**
     * Checks one signed request ({method, path, headers, body}; header names in
     * lower case, body a Buffer) and renews its session. {ok: true, person,
     * phone, homes, pendingHomes, whole, session} or {ok: false, status, reason}: 401
     * headers, time, unknown_phone, signature, revoked, no_session, expired,
     * pending (approved for no Home; taken with [pending] true, for the routes a
     * phone still waiting may use), replay; 429 too_many. [homes] are the
     * person's Homes this phone is approved for; [pendingHomes] the ones it still
     * waits on (not those it was rejected for). [whole]: the phone may act for
     * the whole person, approved in every Home of theirs (with none, by sign-in);
     * routes about the person, not one Home, answer 403 pending without it.
     */
    /**
     * After an await: is a verify()'s phone still signed in? Its person, the phone
     * and its session are all still there and not revoked.
     */
    stillSigned(signed) {
      const phone = phoneRow(signed.phone.id);
      if (!phone || phone.revoked_at != null || !personRow(phone.person)) return null;
      const session = db.prepare('select * from people_sessions where phone = ? order by rowid desc limit 1').get(phone.id);
      if (!session || session.id !== signed.session.id || session.revoked_at != null || session.expires_at <= now()) return null;
      return phone;
    },
    /** After an await: the signed phone's place in [home] now ('owner'/'member', 'pending'), or null. */
    roleNow(signed, home) {
      const phone = people.stillSigned(signed);
      const m = phone && people.membership(phone.person, home);
      if (!m) return null;
      if (approvedIn(phone, home)) return m.role;
      return people.phoneIn(phone, home) === 'pending' ? 'pending' : null;
    },
    verify({ method, path, headers, body }, { pending = false } = {}) {
      const h = (name) => (typeof headers[name] === 'string' ? headers[name] : '');
      const phoneId = h('x-zd-phone'), time = h('x-zd-time'), nonce = h('x-zd-nonce'), sig = h('x-zd-sig');
      const refuse = (reason) => ({ ok: false, status: reason === 'too_many' ? 429 : 401, reason });
      if (!/^[0-9a-f]{16}$/.test(phoneId) || !/^[0-9]{1,12}$/.test(time) || !/^[A-Za-z0-9_-]{16,64}$/.test(nonce) ||
          !/^[A-Za-z0-9_-]{86}$/.test(sig)) return refuse('headers');
      const t = now();
      if (Math.abs(t - Number(time) * 1000) > SKEW_MS) return refuse('time');
      const phone = phoneRow(phoneId);
      if (!phone) return refuse('unknown_phone');
      const key = devicePublicKey(phone.public_key);
      if (!key || !crypto.verify(null, Buffer.from(signedText(method, path, time, nonce, body)), key, Buffer.from(sig, 'base64url'))) {
        return refuse('signature');
      }
      // Refused before the nonce is kept: a revoked or (where refused) pending phone stores nothing.
      // One taken with [pending] counts against its limit and renews its session like any other.
      if (phone.revoked_at != null) return refuse('revoked');
      const session = db.prepare('select * from people_sessions where phone = ? order by rowid desc limit 1').get(phoneId);
      if (!session) return refuse('no_session');
      if (session.revoked_at != null) return refuse('revoked');
      if (session.expires_at <= t) return refuse('expired');
      if (!pending && !phone.approved && !db.prepare('select 1 from people_phone_homes where phone = ? and approved = 1').get(phoneId)) {
        return refuse('pending');
      }
      // The kept nonces are the phone's accepted requests: the last minute's count against its limit.
      db.prepare('delete from people_nonces where seen_at < ?').run(t - NONCE_MS);
      if (db.prepare('select count(*) as n from people_nonces where phone = ? and seen_at > ?').get(phoneId, t - 60000).n >= PHONE_PER_MINUTE) {
        return refuse('too_many');
      }
      // Remembered only for a signed, accepted request: nobody else can use up a phone's nonces.
      if (db.prepare('insert or ignore into people_nonces (phone, nonce, seen_at) values (?, ?, ?)').run(phoneId, nonce, t).changes === 0) {
        return refuse('replay');
      }
      people.renewSession(session.id);
      const person = personRow(phone.person);
      const all = homesOf(person.id);
      const homes = all.filter((h) => approvedIn(phone, h.home));
      const pendingHomes = all.filter((h) => !homes.includes(h) && people.phoneIn(phone, h.home) === 'pending');
      // A phone of theirs acts in these Homes: a move's approval of a next sign-in there is spent.
      if (homes.length && db.prepare('select 1 from people_preapproved where person = ?').get(person.id)) {
        db.prepare('delete from people_preapproved where person = ? and home in (select value from json_each(?))')
          .run(person.id, JSON.stringify(homes.map((h) => h.home)));
      }
      const whole = all.length ? homes.length === all.length : !!phone.approved;
      return { ok: true, person, phone, homes, pendingHomes, whole, session: { ...session, expires_at: t + SESSION_DAYS * DAY } };
    },

    /**
     * The /v1/people/ routes. [send] and [phoneOf] are server.mjs's. False
     * when the request isn't for one of them.
     */
    async handle(req, res, { send, phoneOf, planEnded = () => false, peopleOk = () => true }) {
      const url = new URL(req.url, 'http://x');
      const route = `${req.method} ${url.pathname}`;
      if (!['DELETE /v1/people/me', 'POST /v1/people/owner', 'POST /v1/people/signout'].includes(route)) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      // Both take a pending phone: deleting answers 403 without [whole]; claiming one in no Home (a
      // number deleted lately) needs the Home's login.
      const deleting = route === 'DELETE /v1/people/me';
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body }, { pending: true });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });
      if (route === 'POST /v1/people/signout') {
        tx(() => {
          people.revokeSession(signed.session.id);
          for (const fn of onSignOut) fn(signed.phone.id);
        });
        return send(res, 200, { signed_out: true });
      }
      const waiting = !signed.phone.approved && !signed.homes.length;
      if (!deleting && waiting && homesOf(signed.person.id).length) return send(res, 401, { error: 'pending' });

      if (deleting) {
        // A phone one Home's owner approved doesn't speak for the person in the others.
        if (!signed.whole) return send(res, 403, { error: 'pending' });
        // No await between verify() and the deletion: the person checked is the one deleted.
        // An owner's Homes leave People only when the app says it knows (?homes=off, signed
        // with the path): an app before 3.12 gets 409 owner, as before.
        const { outcome, homes } = await people.deleteAccount(signed.person.id, { owner: url.searchParams.get('homes') === 'off' });
        if (outcome === 'owner') return send(res, 409, { error: 'owner' });
        return send(res, 200, { deleted: true, homes });
      }

      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      const home = json && typeof json.home === 'string' && /^[0-9a-f]{16}$/.test(json.home) ? json.home : null;
      if (!home) return send(res, 400, { error: 'home missing' });
      if (!(await phoneOf(req, home))) return send(res, 401, { error: 'not a phone of this home' });
      // The phone's login was checked off the event loop: it may have been signed out meanwhile.
      if (!people.stillSigned(signed)) return send(res, 401, { error: 'revoked' });
      // People isn't turned on for a plus Home whose plan ended.
      if (planEnded(home)) return send(res, 402, { error: 'plan_ended' });
      // People is turned on only for a Home marked for it (an installer's, or one that had it on).
      // 409, not 403: apps before 172 read every 403 here as "this home already has an owner".
      if (!peopleOk(home)) return send(res, 409, { error: 'people_not_offered' });
      if (people.claimOwner(signed.person.id, home, signed.phone.id) === 'owned') return send(res, 409, { error: 'owned' });
      return send(res, 200, { home, role: 'owner' });
    },
  };
  return people;
}

/** The raw body (at most 32 KiB), or null when larger (the caller answers, then drops the connection). */
export function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    const onData = (c) => {
      size += c.length;
      if (size <= 32768) return chunks.push(c);
      req.off('data', onData);
      req.pause();
      resolve(null);
    };
    req.on('data', onData);
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}
