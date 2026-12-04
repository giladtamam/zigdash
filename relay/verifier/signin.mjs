// ZigGate people: SMS sign-in on the verifier (people.mjs keeps the people,
// their phones and sessions).
//
// A person signs in with their phone number: the verifier sends a 6-digit code
// by SMS, the phone sends it back with its device key, and gets a session.
// The first phone of a person is approved; any later one (also after a revoke)
// waits for approval.
//
// Routes (server.mjs mounts them under /v1/people/):
//   GET  /v1/people/notice         -> {text, version}: shown before sign-in
//   POST /v1/people/signin/start   {number, devicePub, model, notice} -> {ok:true}, for unknown
//                                  numbers too; 400 number | devicePub | notice, 429 {retry_after},
//                                  503 sms is off | sms failed
//   POST /v1/people/signin/verify  {number, code, devicePub} -> {phone, person, pending};
//                                  401 code (also for another devicePub), 409 device in use |
//                                  device revoked, 400 bad body
//
// Codes: kept only as a keyed hash (the key lives in memory: a restart ends
// live codes), 10 minutes, single use, 5 wrong tries; a new start replaces
// the last. Per number 3 codes an hour and 10 a day; per
// client address 10 starts an hour.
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

/** What the app shows before sign-in; a new version must be accepted again. English only for now. */
export const NOTICE = {
  version: '1',
  text: 'To open gates with ZigGate, sign in with your phone number. ' +
    'ZigDash keeps your number, your phones and a log of the gates you open. ' +
    'Your number and phones are kept until you delete your account; the gate log for 12 months. ' +
    'Delete your account at any time in the app: everything above is deleted with it.',
};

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
    /** The code in the last message to [number], or null. */
    lastCode: (number) => {
      const m = sent.filter((s) => s.number === number).at(-1);
      return (m && /\b(\d{6})\b/.exec(m.text)?.[1]) ?? null;
    },
  };
}

const CODE_KEY = crypto.randomBytes(32);
const hashCode = (salt, code) => crypto.createHmac('sha256', CODE_KEY).update(`${salt}:${code}`).digest();

/**
 * Sign-in on [db] for [people] (createPeople's). [sms] is the provider (null:
 * sign-in is off); [prefixes] the number prefixes codes are sent to; [now] the clock.
 */
export function createSignin(db, people, { sms = null, prefixes = ['+972'], now = Date.now } = {}) {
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
      const recent = db.prepare('select at from people_signin_starts where key = ? and at > ? order by at desc limit ?')
        .all(key, t - window, most);
      if (recent.length >= most) wait = Math.max(wait, recent[most - 1].at + window - t);
    }
    return Math.ceil(wait / 1000);
  }

  async function start(json, address) {
    const { number, devicePub, model, notice } = json;
    if (typeof number !== 'string' || !/^\+[1-9][0-9]{6,14}$/.test(number) || !prefixes.some((p) => number.startsWith(p))) {
      return [400, { error: 'number' }];
    }
    if (!devicePublicKey(devicePub)) return [400, { error: 'devicePub' }];
    if (notice !== NOTICE.version) return [400, { error: 'notice' }];
    if (!sms) return [503, { error: 'sms is off' }];

    // Counted before sending, so a failed send uses up quota too (the safe side against pumping).
    const keys = [[`ip:${rateKey(address)}`, ADDRESS_LIMITS], [`number:${number}`, NUMBER_LIMITS]];
    const wait = Math.max(...keys.map(([key, limits]) => waitFor(key, limits)));
    if (wait > 0) return [429, { error: 'too many', retry_after: wait }];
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
      await sms.send(number, `ZigGate code: ${code}`);
    } catch {
      db.prepare('delete from people_codes where number = ? and salt = ?').run(number, salt);
      return [503, { error: 'sms failed' }];
    }
    return [200, { ok: true }];
  }

  function verify(json) {
    const { number, code, devicePub } = json;
    if (typeof number !== 'string' || typeof code !== 'string' || typeof devicePub !== 'string') return [400, { error: 'bad body' }];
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
    if (!phone) {
      const first = people.phonesOf(person.id).length === 0;
      phone = people.addPhone(person.id, { publicKey: devicePub, model: row.model });
      if (first) people.approvePhone(phone.id);
      phone = people.phone(phone.id);
    }
    people.createSession(phone.id);
    return [200, { phone: phone.id, person: person.id, pending: !phone.approved }];
  }

  return {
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
