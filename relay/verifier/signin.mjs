// ZigGate people: SMS sign-in on the verifier (people.mjs keeps the people,
// their phones and sessions).
//
// A person signs in with their phone number: the verifier sends a 6-digit code
// by SMS, the phone sends it back with its device key, and gets a session.
// The first phone of a person is approved; any later one, any phone of a
// revoked person (the same one too), any on a number deleted in the last
// 30 days (people.mjs's deletedLately), and the first of a person already in a
// Home (an ownership move made them owner before they had a phone), waits for
// approval. A Home whose ownership moved to the number (support.mjs) approves
// the next phone signed in on it within 7 days for that Home only (people.mjs's
// takePreapproved): after them, a swapped SIM on the number gets nothing.
// A new phone left waiting in a Home is a phone_waiting notice to its owner
// (notices.mjs); a known one signing in again (a revoked person's) is not.
//
// Routes (server.mjs mounts them under /v1/people/):
//   GET  /v1/people/notice         -> {text, version}: shown before sign-in
//   POST /v1/people/signin/start   {number, devicePub, model, notice} -> {ok:true}, for unknown
//                                  numbers too; 400 number | devicePub | notice, 429 {retry_after},
//                                  503 sms is off | sms failed | sms busy
//   POST /v1/people/signin/verify  {number, code, devicePub} -> {phone, person, pending};
//                                  401 code (also for another devicePub), 409 device in use |
//                                  device revoked, 400 bad body
//
// Numbers: Israeli mobiles only, +9725XXXXXXXX; a local 05XXXXXXXX and
// +972 05XXXXXXXX (spaces and dashes allowed) are read as that.
//
// Codes: kept only as a keyed hash (the key lives in memory: a restart ends
// live codes), 10 minutes, single use, 5 wrong tries; a new start replaces
// the last. Per number 3 codes an hour and 10 a day; per client address
// (an IPv6 one by its /64) 10 starts an hour; and at most smsPerHour (100)
// and smsPerDay (500) codes in all, over which start answers 503 sms busy and
// the log says so once an hour.
//
// Invites (invites.mjs) take their SMS through takeInviteSms: they count against
// the owner's address's limits, as codes do, and the invited number's in a
// bucket of their own (invite-number:, the same 3 an hour and 10 a day), so
// invites never lock a number out of sign-in; and the caps in all, of which
// invites may take at most half (rounded down), so sign-in codes keep theirs.
//
// The SMS provider is { async send(number, text) }: it throws when the message
// was not accepted. fakeSms() below is the one for tests; a real one comes later.

import crypto from 'node:crypto';
import { devicePublicKey, readBody } from './people.mjs';
import { rateKey } from './passes.mjs';

const MINUTE = 60000, HOUR = 3600000, DAY = 86400000;
const CODE_MS = 10 * MINUTE;
const CODE_TRIES = 5;
// [window, most starts in it] per number and per client address.
const NUMBER_LIMITS = [[HOUR, 3], [DAY, 10]];
const ADDRESS_LIMITS = [[HOUR, 10]];
const MOBILE = /^\+9725[0-9]{8}$/;

/** [number] as +9725XXXXXXXX, or null when it isn't an Israeli mobile number. */
export function normaliseNumber(number) {
  if (typeof number !== 'string') return null;
  const n = number.replace(/[\s-]/g, '').replace(/^0(?=5)/, '+972').replace(/^\+9720(?=5)/, '+972');
  return MOBILE.test(n) ? n : null;
}

/** What the app shows before sign-in; a new version must be accepted again. English only for now. */
export const NOTICE = {
  version: '1',
  text: 'To open gates with ZigGate, sign in with your phone number. ' +
    'ZigDash keeps your number, your phones and a log of the gates you open. ' +
    'Your number and phones are kept until you delete your account; the gate log for 12 months. ' +
    'Delete your account at any time in the app: everything above is deleted with it.',
};

/** The sign-in SMS; its last line lets Android and iOS fill the code in. */
export const SMS_TEXT = (code) => `ZigGate code ${code}. Never share it.\n@relay.zigdash.app #${code}`;

/** Where an invite link points: env PEOPLE_INVITE_BASE, the token appended. */
export const INVITE_BASE = 'https://zigdash.app/i/';

/** An invite's link: [base] (INVITE_BASE unless set) and its token. */
export const INVITE_LINK = (token, base = INVITE_BASE) => `${base}${token}`;

/** The invite SMS (invites.mjs); [ownerName] null names no sender. */
export const INVITE_TEXT = (ownerName, token, base = INVITE_BASE) =>
  `${ownerName == null ? 'You are invited' : `${ownerName} invited you`} to open the gate with ZigDash: ${INVITE_LINK(token, base)}`;

/** An SMS provider that sends nothing: it keeps each message, for tests. */
export function fakeSms() {
  const sent = [];
  return {
    sent,
    fail: false,
    async send(number, text) {
      if (this.fail) throw new Error('fake sms: refused');
      sent.push({ number, text });
    },
    /** The code in the last sign-in message to [number], or null. */
    lastCode: (number) => {
      const m = sent.filter((s) => s.number === number && s.text.startsWith('ZigGate code ')).at(-1);
      return (m && /\b(\d{6})\b/.exec(m.text)?.[1]) ?? null;
    },
  };
}

const CODE_KEY = crypto.randomBytes(32);
const hashCode = (salt, code) => crypto.createHmac('sha256', CODE_KEY).update(`${salt}:${code}`).digest();

/**
 * Sign-in on [db] for [people] (createPeople's). [sms] is the provider (null:
 * sign-in is off); [prefixes] the number prefixes codes are sent to; [smsPerHour]
 * and [smsPerDay] the codes sent in all; [log] for the warning over them; [now] the clock;
 * [notices] createNotices's, or null.
 */
export function createSignin(db, people, {
  sms = null, prefixes = ['+972'], smsPerHour = 100, smsPerDay = 500, log = () => {}, now = Date.now, notices = null,
} = {}) {
  const ALL_LIMITS = [[HOUR, smsPerHour], [DAY, smsPerDay]];
  const INVITE_LIMITS = [[HOUR, Math.floor(smsPerHour / 2)], [DAY, Math.floor(smsPerDay / 2)]];
  let warnedAt = -Infinity;
  db.exec(`
    create table if not exists people_codes (number text primary key, hash blob, salt text, device_pub text, model text,
      expires_at integer, tries integer);
    create table if not exists people_signin_starts (key text, at integer);
    create index if not exists people_signin_starts_key on people_signin_starts (key, at);
  `);

  /** Seconds until [key] may start again under [limits], or 0. */
  function waitFor(key, limits) {
    const t = now();
    let wait = 0;
    for (const [window, most] of limits) {
      if (most <= 0) return Math.ceil(window / 1000);
      const recent = db.prepare('select at from people_signin_starts where key = ? and at > ? order by at desc limit ?')
        .all(key, t - window, most);
      if (recent.length >= most) wait = Math.max(wait, recent[most - 1].at + window - t);
    }
    return Math.ceil(wait / 1000);
  }

  /**
   * Takes one SMS from the caps in all (sign-in codes and invites), an invite's
   * from invites' half of them too: false, and the log line once an hour, when over them.
   */
  function takeSms(invite = false) {
    const t = now();
    if (waitFor('all', ALL_LIMITS) > 0 || (invite && waitFor('invites', INVITE_LIMITS) > 0)) {
      if (t - warnedAt >= HOUR) {
        warnedAt = t;
        log(`verifier: sign-in SMS and invites over ${smsPerHour} an hour or ${smsPerDay} a day in all (invites half of it); they answer 503`);
      }
      return false;
    }
    db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run('all', t);
    if (invite) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run('invites', t);
    return true;
  }

  async function start(json, address) {
    const { devicePub, model, notice } = json;
    const number = normaliseNumber(json.number);
    if (!number || !prefixes.some((p) => number.startsWith(p))) return [400, { error: 'number' }];
    if (!devicePublicKey(devicePub)) return [400, { error: 'devicePub' }];
    if (notice !== NOTICE.version) return [400, { error: 'notice' }];
    if (!sms) return [503, { error: 'sms is off' }];

    // Counted before sending, so a failed send uses up quota too (the safe side against pumping).
    const keys = [[`ip:${rateKey(address)}`, ADDRESS_LIMITS], [`number:${number}`, NUMBER_LIMITS]];
    const wait = Math.max(...keys.map(([key, limits]) => waitFor(key, limits)));
    if (wait > 0) return [429, { error: 'too many', retry_after: wait }];
    if (!takeSms()) return [503, { error: 'sms busy' }];
    const t = now();
    db.prepare('delete from people_signin_starts where at <= ?').run(t - DAY);
    db.prepare('delete from people_codes where expires_at <= ?').run(t);
    for (const [key] of keys) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(key, t);

    // Known and unknown numbers alike: nothing here looks at the people.
    const code = String(crypto.randomInt(1000000)).padStart(6, '0');
    const salt = crypto.randomBytes(16).toString('hex');
    db.prepare('insert or replace into people_codes (number, hash, salt, device_pub, model, expires_at, tries) values (?, ?, ?, ?, ?, ?, 0)')
      .run(number, hashCode(salt, code), salt, devicePub, String(model ?? '').slice(0, 100), t + CODE_MS);
    try {
      await sms.send(number, SMS_TEXT(code));
    } catch {
      db.prepare('delete from people_codes where number = ? and salt = ?').run(number, salt);
      return [503, { error: 'sms failed' }];
    }
    return [200, { ok: true }];
  }

  function verify(json) {
    const { code, devicePub } = json;
    if (typeof json.number !== 'string' || typeof code !== 'string' || typeof devicePub !== 'string') return [400, { error: 'bad body' }];
    const number = normaliseNumber(json.number);
    if (!number) return [401, { error: 'code' }];
    const row = db.prepare('select * from people_codes where number = ?').get(number);
    if (!row || row.expires_at <= now()) return [401, { error: 'code' }];
    const right = /^[0-9]{6}$/.test(code) && crypto.timingSafeEqual(hashCode(row.salt, code), Buffer.from(row.hash));
    if (!right || devicePub !== row.device_pub) {
      // A wrong code or another phone uses up a try; the fifth kills the code.
      if (row.tries + 1 >= CODE_TRIES) db.prepare('delete from people_codes where number = ?').run(number);
      else db.prepare('update people_codes set tries = tries + 1 where number = ?').run(number);
      return [401, { error: 'code' }];
    }
    db.prepare('delete from people_codes where number = ?').run(number);

    // Refused before anyone is created; nothing below awaits, so no other request comes between.
    const known = people.personByNumber(number);
    let phone = people.phoneByKey(devicePub);
    if (phone && phone.person !== known?.id) return [409, { error: 'device in use' }];
    if (phone && phone.revoked_at != null) return [409, { error: 'device revoked' }];
    const person = known ?? people.createPerson({ phoneNumber: number });
    const added = !phone;
    if (!phone) {
      const first = people.phonesOf(person.id).length === 0 && person.revoked_at == null && !people.deletedLately(number) &&
        people.homesOf(person.id).length === 0;
      phone = people.addPhone(person.id, { publicKey: devicePub, model: row.model });
      if (first) people.approvePhone(phone.id);
      phone = people.phone(phone.id);
    }
    const moved = people.takePreapproved(person.id, phone.id);
    people.createSession(phone.id);
    if (added) {
      for (const h of people.homesOf(person.id)) if (people.phoneIn(people.phone(phone.id), h.home) === 'pending') notices?.phoneWaiting(phone.id, h.home);
    }
    return [200, { phone: phone.id, person: person.id, pending: !phone.approved && !moved.length }];
  }

  return {
    /** [number] as +9725XXXXXXXX when SMS may go to it (an Israeli mobile within the prefixes), or null. */
    smsNumber(number) {
      const n = normaliseNumber(number);
      return n && prefixes.some((p) => n.startsWith(p)) ? n : null;
    },
    /** Whether an SMS provider is given. */
    smsOn: () => !!sms,
    /**
     * Takes one invite SMS to [number] (smsNumber's) asked from [address]: {ok: true}
     * (counted: send it with sendSms), {retryAfter} (seconds) over the number's
     * invite limits or the address's, or {busy: true} over the caps. Nothing is
     * counted unless ok.
     */
    takeInviteSms(number, address) {
      const keys = [[`ip:${rateKey(address)}`, ADDRESS_LIMITS], [`invite-number:${number}`, NUMBER_LIMITS]];
      const wait = Math.max(...keys.map(([key, limits]) => waitFor(key, limits)));
      if (wait > 0) return { retryAfter: wait };
      if (!takeSms(true)) return { busy: true };
      const t = now();
      db.prepare('delete from people_signin_starts where at <= ?').run(t - DAY);
      for (const [key] of keys) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(key, t);
      return { ok: true };
    },
    /** Sends [text] to [number], taken already: 'sent' or 'failed'. */
    async sendSms(number, text) {
      try { await sms.send(number, text); } catch { return 'failed'; }
      return 'sent';
    },
    /** The sign-in routes. [send] is server.mjs's, [address] the client's. False when the request isn't for one of them. */
    async handle(req, res, { send, address }) {
      const route = `${req.method} ${new URL(req.url, 'http://x').pathname}`;
      if (route === 'GET /v1/people/notice') return send(res, 200, NOTICE);
      if (route !== 'POST /v1/people/signin/start' && route !== 'POST /v1/people/signin/verify') return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      const [status, answer] = route.endsWith('/start') ? await start(json, address) : verify(json);
      return send(res, status, answer);
    },
  };
}
