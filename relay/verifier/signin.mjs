// ZigGate people: sign-in on the verifier, by an emailed code or (where
// PEOPLE_CONTACTS lets it) an SMS one (people.mjs keeps the people, their
// contacts, phones and sessions).
//
// A person signs in with a contact (contactOf: an email address, or a phone
// number): the verifier sends a 6-digit code to it, the phone sends it back
// with its device key, and gets a session.
// The first phone of a person is approved; any later one, any phone of a
// revoked person (the same one too), any on a contact deleted in the last
// 30 days (people.mjs's deletedLately), and the first of a person already in a
// Home (an ownership move made them owner before they had a phone), waits for
// approval (but for a Home whose invite to an email address it accepts, which
// lets it in there unless support revoked the person: invites.mjs's join).
// A Home whose ownership moved to the contact (support.mjs) approves
// the next phone signed in on it within 7 days for that Home only (people.mjs's
// takePreapproved): after them, a swapped SIM on the number gets nothing.
// A new phone left waiting in a Home is a phone_waiting notice to its owner
// (notices.mjs); a known one signing in again (a revoked person's) is not.
//
// Routes (server.mjs mounts them under /v1/people/):
//   GET  /v1/people/notice?lang=   -> {text, version}: shown before sign-in, Hebrew for lang=he, else English
//   POST /v1/people/signin/start   {email | number, devicePub, model, notice, lang?, home?} (and, with
//                                  home, the Home's relay phone login as Basic: an owner turning
//                                  People on) -> {ok:true}, for unknown contacts too; 400 contact |
//                                  email | number | devicePub | notice, 429 {retry_after}, 503 email
//                                  is off | email failed | email busy (sms … for a number); with home
//                                  and its valid login, 409 people_not_offered for a Home not marked
//                                  for People (server.mjs's peopleOk): nothing counted, made or sent
//
// A code goes only to an expected contact: a person's, an open invite's, a pending
// ownership move's, or any with a valid relay login of a Home that has no owner yet.
// Every start with a valid Home login counts against that Home's 3 an hour and 10 a
// day (hub-start:<home>), whatever the contact and whether the Home is owned. Any other is answered
// the same {ok:true}, after about as long as a send takes, counted against the
// address's and the contact's limits but not the caps in all, and sent nothing,
// so nobody can spend the email budget (or find out who has an account) by
// starting sign-ins to random addresses.
//   POST /v1/people/signin/verify  {email | number, code, devicePub} -> {phone, person, pending},
//                                  start's lang (he or en) kept as the person's; 401 code (also for
//                                  another devicePub, or a bad email or number: nothing tells them
//                                  apart), 409 device in use | device revoked, 400 contact | bad body.
//                                  Last, the onSignedIn callbacks run: invites.mjs joins the open
//                                  invites to the email address the code proved, unless the code
//                                  was started with a Home's login (an owner turning People on),
//                                  which may let the phone into those Homes. pending: approved in
//                                  none of the person's Homes after that, and none preapproved.
//
// Contacts: exactly one of email and number, of a kind PEOPLE_CONTACTS lets in
// (else 400 contact). Emails: lower-cased and trimmed, then people.mjs's
// EMAIL_RE. Numbers: Israeli mobiles only, +9725XXXXXXXX; a local 05XXXXXXXX
// and +972 05XXXXXXXX (spaces and dashes allowed) are read as that, and only
// within the SMS prefixes.
//
// The code email is in Hebrew when start's lang is he, else English. Start's
// answer is the same for every contact (no enumeration): the lang waits in the code's row,
// and verify keeps it as the person's (people.lang, for the emails that come
// later; a person made by a move has none, and gets both languages).
//
// Codes: kept only as a keyed hash (the key lives in memory: a restart ends
// live codes), 10 minutes, single use, 5 wrong tries; a new start replaces
// the last. Per contact (email:<mailbox>, number:<number>) 3 codes an hour
// and 10 a day; per client address (an IPv6 one by its /64, SMS and email
// alike) 10 starts an hour and 20 a day; and at most smsPerHour (100) and smsPerDay (500)
// SMS in all (the 'all' bucket), emailPerHour (30) and emailPerDay (90) emails
// in all ('email'), over which start answers 503 sms busy or email busy and the
// log says so once an hour.
//
// Invites (invites.mjs) take their message through takeInvite: they count
// against the owner's address's own invite limit (invite-ip:<address>, 10 an
// hour), apart from sign-in's, so a home that sends invites never locks its own
// Wi-Fi out of signing in; and the invited contact's
// in a bucket of their own (invite-email:<address>, invite-number:<number>, the
// same 3 an hour and 10 a day), so invites never lock a contact out of
// sign-in; and the caps in all, of which invites may take at most half
// (rounded down; the 'invites' and 'emailInvites' buckets) and sign-in codes
// at most two thirds ('signins', 'emailSignins'), so each keeps a share the
// other can't take. A contact's own limits count its mailbox: an email's
// +tag, and a Gmail address's dots, don't make a new one (canonicalEmail);
// the address kept and sent to is the one given. A later option against
// sign-in abuse, not built: Play Integrity or a proof of work on start.
//
// Providers: SMS { async send(number, text) }, email { async send(to, subject,
// text) }; each throws when the message was not accepted. send() picks one by
// the contact's kind. fakeSms() and fakeEmail() below are for tests;
// resendEmail() is Resend's API (PEOPLE_EMAIL_KEY_FILE); a real SMS one comes later.

import crypto from 'node:crypto';
import fs from 'node:fs';
import { canonicalEmail, cleanModel, contact, contactsOf, devicePublicKey, normaliseEmail, readBody } from './people.mjs';
import { rateKey } from './passes.mjs';

const MINUTE = 60000, HOUR = 3600000, DAY = 86400000;
const CODE_MS = 10 * MINUTE;
const CODE_TRIES = 5;
// [window, most starts in it] per number, per client address for sign-in, and per client address for invites.
const NUMBER_LIMITS = [[HOUR, 3], [DAY, 10]];
const ADDRESS_LIMITS = [[HOUR, 10], [DAY, 20]];
const INVITE_ADDRESS_LIMITS = [[HOUR, 10]];
const HUB_START_LIMITS = [[HOUR, 3], [DAY, 10]]; // codes let in by one Home's relay login
const MOBILE = /^\+9725[0-9]{8}$/;

/** [number] as +9725XXXXXXXX, or null when it isn't an Israeli mobile number. */
export function normaliseNumber(number) {
  if (typeof number !== 'string') return null;
  const n = number.replace(/[\s-]/g, '').replace(/^0(?=5)/, '+972').replace(/^\+9720(?=5)/, '+972');
  return MOBILE.test(n) ? n : null;
}

/** The contact kinds there are: an email address, a phone number (by SMS). */
export const CONTACT_KINDS = ['email', 'sms'];

/**
 * The contact (people.mjs's {kind, value, key}) [body] gives in its email or
 * number, or the error: 'contact' for neither, both, or a kind not in [kinds];
 * 'email' or 'number' for a bad one; a number outside [prefixes] is a bad one.
 */
export function contactOf(body, { kinds = ['email'], prefixes = ['+972'] } = {}) {
  const hasEmail = body?.email != null, hasNumber = body?.number != null;
  if (hasEmail === hasNumber) return 'contact';
  const kind = hasEmail ? 'email' : 'sms';
  if (!kinds.includes(kind)) return 'contact';
  if (kind === 'email') {
    const email = normaliseEmail(body.email);
    return email ? contact('email', email) : 'email';
  }
  const number = normaliseNumber(body.number);
  return number && prefixes.some((p) => number.startsWith(p)) ? contact('sms', number) : 'number';
}

/** The line about who is in a home's gate log (the notice, the invite email and zigdash.app/i/ say it). */
export const LOG_LINE = {
  en: 'Your gate presses are logged with your name for the home\'s owner. If you work in the home or are a guest, that includes you.',
  he: 'הפתיחות שלך נרשמות עם שמך אצל בעל הבית. אם את/ה עובד/ת בבית או אורח/ת, זה כולל גם אותך.',
};

/**
 * The invite email's way in when the link doesn't open the app (an iPhone, or
 * Gmail's own browser): signing in with the invited address joins the Home
 * while the invite is open (invites.mjs). The labels are the app's
 * setupGateSignIn.
 */
export const INVITE_SIGNIN_LINE = {
  en: 'If the link doesn\'t open ZigDash: install the app, tap "Invited to a gate? Sign in" and sign in with this email address.',
  he: 'אם הקישור לא פותח את ZigDash: התקינו את האפליקציה, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל הזו.',
};

/**
 * What the app shows before sign-in, in Hebrew or English (the app sends its
 * language; English otherwise); a new version must be accepted again.
 */
export const NOTICE_TEXT = {
  en: 'To open gates with ZigDash, sign in with your email address. ' +
    'ZigDash keeps your email address, your name, your phones and a log of the gates you open. ' +
    `${LOG_LINE.en} ` +
    'Your email address, name and phones are kept until you delete your account; the gate log for 12 months. ' +
    'You can delete your account at any time in the app. After that, ZigDash keeps your gate presses without your name ' +
    'for 12 months, and for 30 days a scrambled copy of your address, so that signing in again within 30 days ' +
    'needs the home owner\'s approval again.',
  he: 'כדי לפתוח שערים עם ZigDash, נכנסים עם כתובת המייל. ' +
    'ZigDash שומרת את כתובת המייל שלך, את שמך, את הטלפונים שלך ויומן של השערים שפתחת. ' +
    `${LOG_LINE.he} ` +
    'כתובת המייל, השם והטלפונים נשמרים עד שתמחק/י את החשבון; יומן השער נשמר 12 חודשים. ' +
    'אפשר למחוק את החשבון בכל עת באפליקציה. אחרי זה ZigDash שומרת את הפתיחות שלך בלי שמך ' +
    'למשך 12 חודשים, ולמשך 30 יום עותק מעורבל של הכתובת שלך, כך שכניסה מחדש בתוך 30 יום ' +
    'צריכה שוב את אישור בעל הבית.',
};
export const NOTICE = { version: '3', text: NOTICE_TEXT.en };
/** The notice in [lang] (he; anything else is English). */
export const noticeIn = (lang) => ({ version: NOTICE.version, text: NOTICE_TEXT[lang === 'he' ? 'he' : 'en'] });

/** The sign-in email's subject and text: Hebrew for [lang] he, else English. */
export const CODE_EMAIL = (code, lang = 'en') => (lang === 'he'
  ? {
    subject: `קוד ZigDash שלך: ${code}`,
    text: `קוד ZigDash שלך הוא ${code}. הוא תקף ל-10 דקות. אין לשתף אותו. אם לא ביקשת אותו, אפשר להתעלם מהמייל הזה.`,
  }
  : {
    subject: `Your ZigDash code: ${code}`,
    text: `Your ZigDash code is ${code}. It works for 10 minutes. Never share it. If you didn't ask for it, ignore this email.`,
  });
/** Whether [subject] is a sign-in email's, in either language. */
const isCodeSubject = (subject) => {
  const code = /\b(\d{6})$/.exec(subject ?? '')?.[1];
  return !!code && [CODE_EMAIL(code, 'en').subject, CODE_EMAIL(code, 'he').subject].includes(subject);
};

/** The sign-in SMS; its last line lets Android and iOS fill the code in. */
export const SMS_TEXT = (code) => `ZigDash code ${code}. Never share it.\n@relay.zigdash.app #${code}`;

/** Where an invite link points: env PEOPLE_INVITE_BASE, the token appended. */
export const INVITE_BASE = 'https://zigdash.app/i/';

/** An invite's link: [base] (INVITE_BASE unless set) and its token. */
export const INVITE_LINK = (token, base = INVITE_BASE) => `${base}${token}`;

/**
 * The invite email (invites.mjs): the invitee's language is unknown, so Hebrew
 * first, then English; [ownerName] null names no sender.
 */
export const INVITE_EMAIL = (ownerName, token, base = INVITE_BASE) => {
  const link = INVITE_LINK(token, base);
  return {
    subject: 'הזמנה לפתוח שער ב-ZigDash / You\'re invited to open a gate in ZigDash',
    text: `${ownerName == null ? 'קיבלת הזמנה' : `קיבלת הזמנה מ-${ownerName}`} לפתוח שער ב-ZigDash: ${link}\n${LOG_LINE.he}\n${INVITE_SIGNIN_LINE.he}\n\n` +
      `${ownerName == null ? 'You\'re invited' : `${ownerName} invited you`} to open a gate in ZigDash: ${link}\n${LOG_LINE.en}\n${INVITE_SIGNIN_LINE.en}`,
  };
};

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
      const m = sent.filter((s) => s.number === number && s.text.startsWith('ZigDash code ')).at(-1);
      return (m && /\b(\d{6})\b/.exec(m.text)?.[1]) ?? null;
    },
  };
}

/** An email provider that sends nothing: it keeps each message, for tests. */
export function fakeEmail() {
  const sent = [];
  return {
    sent,
    fail: false,
    async send(to, subject, text) {
      if (this.fail) throw new Error('fake email: refused');
      sent.push({ to, subject, text });
    },
    /** The code in the last sign-in email to [to], or null. */
    lastCode: (to) => {
      const m = sent.filter((s) => s.to === to && isCodeSubject(s.subject)).at(-1);
      return (m && /\b(\d{6})\b/.exec(m.subject)?.[1]) ?? null;
    },
  };
}

/**
 * Email by Resend: POST [base]/emails with the [key] as a bearer token, from
 * [from], 10 s at most; a 2xx is accepted, anything else throws. The log has
 * the status only: never the answer (it may echo the address), nor the key.
 */
export function resendEmail({ key, from, base = 'https://api.resend.com', fetch = globalThis.fetch, log = console.error }) {
  return {
    async send(to, subject, text) {
      let res;
      try {
        res = await fetch(`${base}/emails`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ from, to: [to], subject, text }),
          signal: AbortSignal.timeout(10000),
        });
      } catch (e) {
        log(`verifier: email not sent (${e?.name === 'TimeoutError' ? 'timed out' : 'no answer'})`);
        throw new Error('email: not sent');
      }
      res.body?.cancel().catch(() => {});
      if (res.status < 200 || res.status > 299) {
        log(`verifier: email refused (${res.status})`);
        throw new Error(`email: ${res.status}`);
      }
    },
  };
}

/** The Resend key in [file] (mode 600, like PEOPLE_VAPID_FILE), or null (logged when set but unreadable). */
export function readEmailKey(file, log = console.error) {
  if (!file) return null;
  try {
    if (fs.statSync(file).mode & 0o077) throw new Error('open to group or others; chmod 600 it');
    const key = fs.readFileSync(file, 'utf8').trim();
    if (!/^[\x21-\x7e]{8,200}$/.test(key)) throw new Error('not a key');
    return key;
  } catch (e) {
    log(`verifier: PEOPLE_EMAIL_KEY_FILE unreadable (${e.code ?? e.message}); email is off`);
    return null;
  }
}

const CODE_KEY = crypto.randomBytes(32);
const hashCode = (salt, code) => crypto.createHmac('sha256', CODE_KEY).update(`${salt}:${code}`).digest();

/**
 * Sign-in on [db] for [people] (createPeople's). [sms] and [email] are the
 * providers (null: that kind is off); [contacts] the kinds on (PEOPLE_CONTACTS);
 * [prefixes] the number prefixes codes are sent to; [smsPerHour], [smsPerDay],
 * [emailPerHour] and [emailPerDay] the messages sent in all; [log] for the
 * warning over them; [now] the clock; [notices] createNotices's, or null.
 */
export function createSignin(db, people, {
  sms = null, email = null, contacts = ['email'], prefixes = ['+972'], smsPerHour = 100, smsPerDay = 500,
  emailPerHour = 30, emailPerDay = 90, log = () => {}, now = Date.now, notices = null, unexpectedMs = null,
} = {}) {
  /** Per kind: its provider, its buckets in all and for invites, their limits, and when the log last said so. */
  const caps = (provider, all, invites, signins, perHour, perDay, said) => ({
    provider, all, invites, signins, said, warnedAt: -Infinity,
    limits: [[HOUR, perHour], [DAY, perDay]],
    inviteLimits: [[HOUR, Math.floor(perHour / 2)], [DAY, Math.floor(perDay / 2)]],
    signinLimits: [[HOUR, Math.max(1, Math.floor((perHour * 2) / 3))], [DAY, Math.max(1, Math.floor((perDay * 2) / 3))]],
    over: `over ${perHour} an hour or ${perDay} a day in all (invites half of it, sign-in codes two thirds, at least 1); they answer 503`,
  });
  const kinds = {
    sms: caps(sms, 'all', 'invites', 'signins', smsPerHour, smsPerDay, 'sign-in SMS and invites'),
    email: caps(email, 'email', 'emailInvites', 'emailSignins', emailPerHour, emailPerDay, 'sign-in and invite emails'),
  };
  /** Whether [kind] is on (PEOPLE_CONTACTS) and has a provider. */
  const canSend = (kind) => contacts.includes(kind) && !!kinds[kind].provider;
  db.exec(`
    create table if not exists people_codes (contact text primary key, hash blob, salt text, device_pub text, model text,
      expires_at integer, tries integer, lang text);
    create table if not exists people_signin_starts (key text, at integer);
    create index if not exists people_signin_starts_key on people_signin_starts (key, at);
    create index if not exists people_signin_starts_at on people_signin_starts (at);
  `);
  // hub_home: the Home whose relay login started the code (an owner turning People on), for
  // verify's callbacks; added in place. Code before it names its columns, so it ignores it.
  if (!db.prepare('pragma table_info(people_codes)').all().some((col) => col.name === 'hub_home')) {
    db.exec('alter table people_codes add column hub_home text');
  }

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
   * Takes one message of [kind] from its caps in all (sign-in codes and invites),
   * and from its own share of them: invites half, sign-in codes two thirds, so
   * anonymous sign-in starts can't use up the owners' invites (nor invites
   * sign-in). False, and the log line once an hour, when over them.
   */
  function take(kind, invite = false) {
    const k = kinds[kind], t = now();
    const [own, ownLimits] = invite ? [k.invites, k.inviteLimits] : [k.signins, k.signinLimits];
    if (waitFor(k.all, k.limits) > 0 || waitFor(own, ownLimits) > 0) {
      if (t - k.warnedAt >= HOUR) {
        k.warnedAt = t;
        log(`verifier: ${k.said} ${k.over}`);
      }
      return false;
    }
    db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(k.all, t);
    db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(own, t);
    return true;
  }

  /**
   * A contact's own rate-limit key: email:<mailbox> (canonicalEmail's: a.b+x@gmail.com and
   * ab@gmail.com share one), number:<number>.
   */
  const limitKey = (c) => (c.kind === 'email' ? `email:${canonicalEmail(c.value)}` : `number:${c.value}`);

  // A deleted person's address leaves the sign-in tables in the deletion: a live code and the
  // rate-limit rows keyed by it (its own and its invite bucket), not left for the timed prune.
  people.onDelete((person) => {
    for (const c of contactsOf(person)) {
      db.prepare('delete from people_codes where contact = ?').run(c.key);
      // Its mailbox's rows, and any kept by the address as given (before limits went by mailbox).
      const keys = [...new Set([limitKey(c), c.kind === 'email' ? c.key : limitKey(c)])];
      for (const k of keys) db.prepare('delete from people_signin_starts where key in (?, ?)').run(k, `invite-${k}`);
    }
  });

  /**
   * Whether a code to [c] is expected without a Home's login: a person has it, or an open
   * invite or a pending ownership move is to it. The phone asking may also hold a relay login of
   * a Home with no owner yet (start's [hubHome]: an owner turning People on); only these get a
   * code; any other contact is answered alike and sent nothing.
   */
  function expected(c) {
    if (people.personByContact(c)) return true;
    try {
      if (db.prepare('select 1 from people_invites where contact = ? and used_at is null and revoked_at is null and expires_at > ?').get(c.key, now())) return true;
      if (db.prepare('select 1 from people_moves where to_contact = ? and finished_at is null').get(c.key)) return true;
    } catch { /* tables not made (a bare createSignin) */ }
    return false;
  }
  // How long a real send takes lately (none measured yet: 300 ms): an unexpected contact's answer waits about as long.
  let sendMs = null;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

  /** A Home's relay login lets in a new contact only while the Home has no owner (its owner is a person already). */
  const unowned = (home) => !db.prepare("select 1 from people_homes where home = ? and role = 'owner'").get(home);

  async function start(json, address, { hubHome = null } = {}) {
    const { devicePub, model, notice } = json;
    const lang = json.lang === 'he' || json.lang === 'en' ? json.lang : null;
    const c = contactOf(json, { kinds: contacts, prefixes });
    if (typeof c === 'string') return [400, { error: c }];
    if (!devicePublicKey(devicePub)) return [400, { error: 'devicePub' }];
    if (notice !== NOTICE.version) return [400, { error: 'notice' }];
    if (!kinds[c.kind].provider) return [503, { error: `${c.kind} is off` }];

    // Counted before sending, so a failed send uses up quota too (the safe side against pumping).
    // With a Home's login (hubHome): that Home's own 3 an hour and 10 a day, counted for every
    // contact alike (known or not, the Home owned or not), so its 429 tells nothing about either.
    const keys = [[`ip:${rateKey(address)}`, ADDRESS_LIMITS], [limitKey(c), NUMBER_LIMITS]];
    if (hubHome) keys.push([`hub-start:${hubHome}`, HUB_START_LIMITS]);
    const waits = keys.map(([key, limits]) => waitFor(key, limits));
    const wait = Math.max(...waits);
    if (wait > 0) {
      // Refused by the Home's or the contact's limit: the client address still pays for the try.
      if (hubHome && waits[0] === 0) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(keys[0][0], now());
      return [429, { error: 'too many', retry_after: wait }];
    }
    const expecting = expected(c) || (!!hubHome && unowned(hubHome));
    // Not expected: the caps in all are only looked at (the same 503 when full), never taken.
    if (expecting ? !take(c.kind) : waitFor(kinds[c.kind].all, kinds[c.kind].limits) > 0 ||
        waitFor(kinds[c.kind].signins, kinds[c.kind].signinLimits) > 0) return [503, { error: `${c.kind} busy` }];
    const t = now();
    db.prepare('delete from people_signin_starts where at <= ?').run(t - DAY);
    db.prepare('delete from people_codes where expires_at <= ?').run(t);
    for (const [key] of keys) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(key, t);
    if (!expecting) {
      await sleep(unexpectedMs ?? (sendMs ?? 300) * (0.8 + Math.random() * 0.4));
      return [200, { ok: true }];
    }

    // The language and the Home of an owner turning People on wait in the code's row for verify.
    const code = String(crypto.randomInt(1000000)).padStart(6, '0');
    const salt = crypto.randomBytes(16).toString('hex');
    db.prepare(`insert or replace into people_codes (contact, hash, salt, device_pub, model, expires_at, tries, lang, hub_home)
      values (?, ?, ?, ?, ?, ?, 0, ?, ?)`)
      .run(c.key, hashCode(salt, code), salt, devicePub, cleanModel(model), t + CODE_MS, lang, hubHome);
    const message = c.kind === 'email' ? CODE_EMAIL(code, lang ?? 'en') : { subject: null, text: SMS_TEXT(code) };
    const began = Date.now();
    const sent = await send(c, message.subject, message.text);
    const took = Date.now() - began;
    sendMs = Math.min(5000, Math.round(sendMs == null ? took : sendMs * 0.8 + took * 0.2));
    if (sent !== 'sent') {
      db.prepare('delete from people_codes where contact = ? and salt = ?').run(c.key, salt);
      return [503, { error: `${c.kind} failed` }];
    }
    return [200, { ok: true }];
  }

  /** Sends [subject] and [text] to contact [c] by its kind's provider (an SMS takes the text only): 'sent' or 'failed'. */
  async function send(c, subject, text) {
    if (!canSend(c.kind) || !c.value) return 'failed';
    try {
      if (c.kind === 'email') await email.send(c.value, subject, text);
      else await sms.send(c.value, text);
    } catch { return 'failed'; }
    return 'sent';
  }

  /** onSignedIn's callbacks, in the order they were added. */
  const signedIn = [];

  function verify(json) {
    const { code, devicePub } = json;
    if (typeof code !== 'string' || typeof devicePub !== 'string') return [400, { error: 'bad body' }];
    const c = contactOf(json, { kinds: contacts, prefixes });
    if (c === 'contact') return [400, { error: 'contact' }];
    if (typeof c === 'string') return [401, { error: 'code' }];
    const row = db.prepare('select * from people_codes where contact = ?').get(c.key);
    if (!row || row.expires_at <= now()) return [401, { error: 'code' }];
    const right = /^[0-9]{6}$/.test(code) && crypto.timingSafeEqual(hashCode(row.salt, code), Buffer.from(row.hash));
    if (!right || devicePub !== row.device_pub) {
      // A wrong code or another phone uses up a try; the fifth kills the code.
      if (row.tries + 1 >= CODE_TRIES) db.prepare('delete from people_codes where contact = ?').run(c.key);
      else db.prepare('update people_codes set tries = tries + 1 where contact = ?').run(c.key);
      return [401, { error: 'code' }];
    }
    db.prepare('delete from people_codes where contact = ?').run(c.key);

    // Refused before anyone is created; nothing below awaits, so no other request comes between.
    const known = people.personByContact(c);
    let phone = people.phoneByKey(devicePub);
    if (phone && phone.person !== known?.id) return [409, { error: 'device in use' }];
    if (phone && phone.revoked_at != null) return [409, { error: 'device revoked' }];
    const person = known ?? people.createPerson(c.kind === 'email' ? { email: c.value } : { phoneNumber: c.value });
    const added = !phone;
    if (!phone) {
      const first = people.phonesOf(person.id).length === 0 && person.revoked_at == null && !people.deletedLately(c.key) &&
        people.homesOf(person.id).length === 0;
      phone = people.addPhone(person.id, { publicKey: devicePub, model: row.model });
      if (first) people.approvePhone(phone.id);
      phone = people.phone(phone.id);
    }
    if (row.lang) people.setLang(person.id, row.lang);
    const moved = people.takePreapproved(person.id, phone.id);
    people.createSession(phone.id);
    if (added) {
      for (const h of people.homesOf(person.id)) if (people.phoneIn(people.phone(phone.id), h.home) === 'pending') notices?.phoneWaiting(phone.id, h.home);
    }
    // Last: a first phone is approved by now (only while its person is in no Home), and the
    // session is made. A callback that throws is logged by its error's name only (no address)
    // and fails neither the sign-in nor the next callback.
    for (const fn of signedIn) {
      try {
        fn(people.person(person.id), people.phone(phone.id), { contact: c, hubHome: row.hub_home ?? null });
      } catch (e) {
        log(`verifier: after sign-in: ${e?.name || 'error'}`);
      }
    }
    // Read again: a callback may have let the phone into a Home (an invite's join, invites.mjs).
    const after = people.phone(phone.id);
    const inAny = after.approved || people.homesOf(person.id).some((h) => people.phoneIn(after, h.home) === 'approved');
    return [200, { phone: phone.id, person: person.id, pending: !inAny && !moved.length }];
  }

  return {
    /**
     * [fn] (person, phone, {contact, hubHome}) runs after every sign-in, last: the person's
     * and the phone's rows as they are then, the contact the code proved ({kind, value, key}),
     * and the Home whose relay login started the code (an owner turning People on), or null.
     */
    onSignedIn: (fn) => { signedIn.push(fn); },
    /** The contact [body] gives (contactOf's, under PEOPLE_CONTACTS and the prefixes), or its error. */
    contactOf: (body) => contactOf(body, { kinds: contacts, prefixes }),
    /** Whether [kind] ('email' or 'sms') is on and has a provider. */
    canSend,
    /**
     * Takes one invite message to contact [c] (contactOf's) asked from [address]:
     * {ok: true} (counted: send it with send), {retryAfter} (seconds) over the
     * contact's invite limits or the address's, or {busy: true} over its kind's
     * caps. Nothing is counted unless ok.
     */
    takeInvite(c, address) {
      const keys = [[`invite-ip:${rateKey(address)}`, INVITE_ADDRESS_LIMITS], [`invite-${limitKey(c)}`, NUMBER_LIMITS]];
      const wait = Math.max(...keys.map(([key, limits]) => waitFor(key, limits)));
      if (wait > 0) return { retryAfter: wait };
      if (!take(c.kind, true)) return { busy: true };
      const t = now();
      db.prepare('delete from people_signin_starts where at <= ?').run(t - DAY);
      for (const [key] of keys) db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(key, t);
      return { ok: true };
    },
    /** Sends [subject] and [text] to contact [c], taken already: 'sent' or 'failed' (also when its kind is off). */
    send,
    /** The sign-in routes. [send] is server.mjs's, [address] the client's. False when the request isn't for one of them. */
    async handle(req, res, { send, address, phoneOf = null, entitled = null, peopleOk = null }) {
      const url = new URL(req.url, 'http://x');
      const route = `${req.method} ${url.pathname}`;
      if (route === 'GET /v1/people/notice') return send(res, 200, noticeIn(url.searchParams.get('lang')));
      if (route !== 'POST /v1/people/signin/start' && route !== 'POST /v1/people/signin/verify') return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      // An owner turning People on sends the Home and its relay login (Basic) with start;
      // only a Home still entitled (not an ended founder pass) counts.
      const hubHome = route.endsWith('/start') && !!phoneOf && !!entitled && typeof json.home === 'string' && /^[0-9a-f]{16}$/.test(json.home) &&
        !!req.headers.authorization && entitled(json.home) && !!(await phoneOf(req, json.home)) ? json.home : null;
      // An owner turning People on for a Home not marked for it is told so here, after the login
      // was checked (nobody without it learns which Homes are marked) and before start: no limit
      // counted, no code made, no email sent, no account left behind. A sign-in without a Home,
      // or with a login that isn't the Home's, goes on as ever.
      if (hubHome && peopleOk && !peopleOk(hubHome)) return send(res, 409, { error: 'people_not_offered' });
      const [status, answer] = route.endsWith('/start') ? await start(json, address, { hubHome }) : verify(json);
      return send(res, status, answer);
    },
  };
}
