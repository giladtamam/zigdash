// ZigGate people: admin and support on the verifier (P11). The installer's
// `people …` commands (cli.mjs, over the admin socket: no network login), the
// support audit log, ownership moves, and the people data's retention.
//
// Commands (server.mjs's ops; each one, its arguments and its outcome is a
// people_audit row: who ran it on the host, what, when):
//   people show <email|number|person id>  the person, their Homes and roles, phones (model, approved
//                                      per Home, revoked), sessions and pending moves; no keys or ids
//                                      of sessions
//   people revoke <person|phone|email|number>  people.mjs's revokePerson or revokePhone
//   people delete <person|email|number>  as DELETE /v1/people/me does (an owner's Homes leave People)
//   people move-owner <home> <email|number> [--remove-old] [--no-notice]
//                                      the contact's person (created if needed) becomes the owner 48 h later
//   people owner-phone <home> <phone> [--no-notice]
//                                      the owner's phone approved for the Home 48 h later (every phone lost)
//   people moves                       the pending moves
//   people audit [--limit N]           the audit log, newest first (50)
// The audit keeps email addresses and phone numbers in the arguments masked
// (n***@g***.com, +97250****123).
//
// A move, at once: a warning to the current owner's contact, their email first
// (MOVE_EMAIL: in their language, people.lang, or Hebrew then English when it is
// unknown), else their number by SMS (MOVE_TEXT); an owner move's names the new
// contact and the day: an email whole (the warning goes only to the owner's own
// contact, and the short mask can match their own address), a number masked
// (+97250****123); an owner-phone move's says a new phone is being added as the
// owner; its link carries a 128-bit cancel token, kept only as a hash. With it
// the Engine notice (svc.mjs): {kind: "owner_move", masked, effective} for an
// owner move (masked as the audit's: n***@g***.com for an email), {kind:
// "owner_phone", effective} for an owner-phone move (the owner's own contact
// never goes to the hub's phones). A move needs a contact of the owner's whose
// kind is on (PEOPLE_CONTACTS) and can send.
// Every other end of a move whose warning went (sent_at), a cancel or a void, is
// the notice {kind: "move_cancelled", masked?, effective} with that move's own
// fields (masked for an owner move only), so the hub's phones hear it's off;
// best effort (logged when it fails: People may be off by then, as when the
// Home is deleted). An applied move sends none. The Engine ships with this:
// an older one drops owner_phone. The notice must reach the hub: a move is
// refused unless People is on for the Home and its Engine answers a ping first,
// and voided if the notice then can't be sent (logged: the owner had the warning);
// `--no-notice` (kept in the audit) doesn't require it, but sends it where it
// can. A warning that can't be sent records nothing, and a move only counts once
// its warning went (sent_at): one left unsent by a restart is void at the next
// sweep. A gate with no hub (boxhomes.mjs) has no hub to tell: its moves need
// no ping and no --no-notice, and no notice is sent or tried, not when they start
// and not when they end (`notice: null` in the answer). One pending move per
// Home. A move still pending once its warning (and its notice, when required)
// went is a move_pending notice to phones (notices.mjs).
// A finished move forgets the new contact (to_contact null, a contact key); a
// deleted person's contacts, id and phones leave the moves and the audit rows
// that named them (a move-owner row names its contact's person once the move
// applies). Either cancels it until it takes effect:
//   POST /v1/people/move/cancel {token}  the warning's token, single use -> {cancelled:true, home};
//                                        410 gone (unknown, used, cancelled or due alike);
//                                        429 {retry_after} past 30 tries an hour per address
//   POST /v1/people/move/cancel {home, effective?}
//                                        a full-home phone of the Home, its relay phone login (Basic)
//                                        -> {cancelled:true, home}; 401 not a phone of this home,
//                                        404 no move; 409 {error: "changed"} when effective (ms, the
//                                        app's move) isn't the pending move's, so a stale screen never
//                                        cancels a newer move (without it: the pending move, whichever);
//                                        the outcome names the login
// The warning's link opens a page without the app (HTML, no script, Hebrew or English
// by Accept-Language, as links.mjs's):
//   GET  /m/<token>          what is moving and a Cancel button; never cancels (chat apps fetch it
//                            for previews); 410 "This link no longer works" for a token that can't cancel
//   POST /m/<token>/cancel   the button: cancels as {token} does, then says so; counts against
//                            the 30 tries an hour per address (a page load doesn't)
// 48 hours later, without a cancel (tick, from the hourly sweep): an owner move
// makes the contact's person owner (people.mjs's moveOwner: their next sign-in is
// approved for the Home; the old owner a member, or removed with --remove-old,
// their live links for it revoked); an owner-phone move approves the phone for
// the Home. A move whose owner or phone changed meanwhile is void.
//
// Retention, once a day (tick): press log rows and link uses older than 12
// months deleted; finished moves and audit rows older than 24 months; moves'
// approvals of a next sign-in (people.mjs) past their 7 days; and, so a quiet
// server keeps nothing it only trims on use: sign-in codes past their 10
// minutes, sign-in starts older than 24 hours (these two every hour too),
// expired invites, deleted contacts' hashes past their 30 days, request nonces
// past their 5 minutes, push counts older than a day, expired link nonces, and
// links ended more than 30 days ago with their nonces and uses.

import crypto from 'node:crypto';
import { contact, contactByKey, contactsOf, maskContact, normaliseEmail, readBody } from './people.mjs';
import { normaliseNumber } from './signin.mjs';
import { createHits, pageLang } from './links.mjs';
import { rateKey } from './passes.mjs';
import { LOG_KEEP_MS } from './press.mjs';
import { KEEP_MS as LINK_KEEP_MS } from './links.mjs';
import { DELETED_DAYS } from './people.mjs';

const HOUR = 3600000, DAY = 86400000;
export const MOVE_MS = 48 * HOUR;
export const SUPPORT_KEEP_MS = 730 * DAY;  // finished moves and audit rows: 24 months
export const CANCEL_TRIES_PER_HOUR = 30;   // token cancels per client address
const UNSENT_MS = 10 * 60000;              // a move whose warning hasn't gone this long is void
export const MOVE_BASE = 'https://relay.zigdash.app/m/';
const HOME_RE = /^[0-9a-f]{16}$/;
const ID_RE = /^[0-9a-f]{16}$/;
const TOKEN_RE = /^[A-Za-z0-9_-]{22}$/;
const PAGE_RE = /^\/m\/([^/]+)$/;
const CANCEL_RE = /^\/m\/([^/]+)\/cancel$/;

const PAGE = {
  en: {
    owner: 'Ownership of your ZigDash gate is moving',
    phone: 'A new phone is being added as the owner of your ZigDash gate',
    on: (d) => `On ${d}`,
    cancel: 'Cancel it',
    cancelled: 'Cancelled. Nothing changes.',
    gone: 'This link no longer works',
    again: 'Try again in a moment',
  },
  he: {
    owner: 'הבעלות על השער שלך ב-ZigDash עוברת',
    phone: 'טלפון חדש מתווסף כבעלים של השער שלך ב-ZigDash',
    on: (d) => `ב-${d}`,
    cancel: 'ביטול',
    cancelled: 'בוטל. שום דבר לא משתנה.',
    gone: 'הקישור הזה כבר לא פעיל',
    again: 'נסו שוב בעוד רגע',
  },
};
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

/** +97250****123: never the whole number (the Engine refuses fewer than four hidden digits). */
export const maskMoved = (number) => number.slice(0, 6) + '*'.repeat(Math.max(4, number.length - 9)) + number.slice(-3);

/**
 * The day and time a move takes effect, as the warning and its page say it in
 * [lang], the zone named: the warning is read later, so a time left would be
 * wrong by then (the Homes are in Israel for now).
 */
export const moveDate = (t, lang = 'en') =>
  `${new Intl.DateTimeFormat(lang === 'he' ? 'he-IL' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Jerusalem' }).format(new Date(t))}` +
  (lang === 'he' ? ' (שעון ישראל)' : ' (Israel time)');

/**
 * An email address or phone number among an audit row's arguments, masked
 * (maskContact, maskMoved); anything else with an @ (a mistyped address) as
 * (an address); anything else as it is.
 */
const maskArg = (v) => {
  const c = contactIn(v);
  if (c) return maskContact(c, maskMoved);
  return typeof v === 'string' && v.includes('@') ? '(an address)' : v;
};
/** The contact (an email address, or a phone number in E.164) a command's argument gives, or null: an id is never one. */
function contactIn(v) {
  if (typeof v !== 'string' || ID_RE.test(v)) return null;
  const email = normaliseEmail(v);
  if (email) return contact('email', email);
  const bare = v.replace(/[\s-]/g, '');
  const number = normaliseNumber(v) ?? (/^\+[1-9][0-9]{6,14}$/.test(bare) ? bare : null);
  return number ? contact('sms', number) : null;
}

/**
 * The warning to the current owner: the SMS, and the email's English text. [to]
 * names an owner move's new contact: an email whole, a number masked.
 */
export const MOVE_TEXT = (kind, to, effective, token) =>
  (kind === 'owner' ? `Ownership of your ZigDash gate is moving to ${to} on ${moveDate(effective)}.`
    : `A new phone is being added as the owner of your ZigDash gate on ${moveDate(effective)}.`) +
  ` Not you? Open ZigDash to cancel: ${MOVE_BASE}${token}`;

/** The warning's Hebrew text. */
const MOVE_TEXT_HE = (kind, to, effective, token) =>
  (kind === 'owner' ? `הבעלות על השער שלך ב-ZigDash עוברת אל ${to} ב-${moveDate(effective, 'he')}.`
    : `טלפון חדש מתווסף כבעלים של השער שלך ב-ZigDash ב-${moveDate(effective, 'he')}.`) +
  ` לא את/ה? לביטול: ${MOVE_BASE}${token}`;

/**
 * The warning email to the current owner: in [lang] (he or en), or Hebrew first,
 * then English, when it is unknown (null).
 */
export const MOVE_EMAIL = (kind, to, effective, token, lang = null) => {
  const subject = {
    en: kind === 'owner' ? 'Your ZigDash gate\'s ownership is moving' : 'A new owner phone for your ZigDash gate',
    he: kind === 'owner' ? 'הבעלות על השער שלך ב-ZigDash עוברת' : 'טלפון בעלים חדש לשער שלך ב-ZigDash',
  };
  const text = { en: MOVE_TEXT(kind, to, effective, token), he: MOVE_TEXT_HE(kind, to, effective, token) };
  if (lang === 'he' || lang === 'en') return { subject: subject[lang], text: text[lang] };
  return { subject: `${subject.he} / ${subject.en}`, text: `${text.he}\n\n${text.en}` };
};

const hash = (s) => crypto.createHash('sha256').update(s).digest('hex');

/**
 * Admin and support on [db] for [people] (createPeople's), [signin]
 * (createSignin's, for its messages) and [svc] (createSvc's, for the notice); [notices]
 * createNotices's, or null. [isBox](home): whether it is a gate with no hub, also once its Home is deleted.
 */
export function createSupport(db, people, signin, svc, { now = Date.now, log = console.error, notices = null, isBox = () => false } = {}) {
  db.exec(`
    create table if not exists people_audit (id integer primary key autoincrement, at integer, actor text, op text,
      args text, outcome text);
    create index if not exists people_audit_at on people_audit (at);
    create table if not exists people_moves (id text primary key, home text, kind text, from_person text, to_contact text,
      phone text, remove_old integer, actor text, created integer, effective_at integer, token_hash text unique,
      sent_at integer, finished_at integer, outcome text);
    create index if not exists people_moves_home on people_moves (home, finished_at);
    create unique index if not exists people_moves_one_pending on people_moves (home) where finished_at is null;
  `);
  const cancelTries = createHits(now).over;
  let retainedAt = -Infinity;
  const pending = 'finished_at is null';
  // subject: the person an audit row's arguments named (by email, number, id or phone), for the scrub below; added in place.
  if (!db.prepare('pragma table_info(people_audit)').all().some((c) => c.name === 'subject')) {
    db.exec('alter table people_audit add column subject text');
  }
  /**
   * move_cancelled to [m]'s Engine for a move ending without applying (read
   * before it ends: finishing forgets to_contact); none when its warning never went.
   */
  const cancelledBody = (m) => (m.sent_at == null || (m.kind === 'owner' && !m.to_contact) ? null
    : { kind: 'move_cancelled', ...(m.kind === 'owner' ? { masked: maskContact(contactByKey(m.to_contact), maskMoved) } : {}), effective: m.effective_at });
  /** The move_cancelled notice for [m], best effort: its Promise (never rejects). */
  const toldOff = (m) => {
    const body = cancelledBody(m);
    if (!body || isBox(m.home)) return Promise.resolve(); // a box: no hub to tell
    return Promise.resolve().then(() => svc.notice(m.home, body))
      .catch((e) => log(`verifier: move ${m.id} cancel notice not sent (${e && e.message})`));
  };
  // A deleted person leaves the moves and the audit: a pending move to one of their contacts is void,
  // and their contacts (masked, as the audit keeps them), id and phones' ids are scrubbed from the rows
  // that named them (only those: another contact may share the mask).
  // The Engines hear a voided move only once the deletion is committed.
  people.onDelete((person) => {
    const contacts = contactsOf(person);
    const voided = [];
    for (const c of contacts) {
      voided.push(...db.prepare(`select * from people_moves where to_contact = ? and ${pending}`).all(c.key));
      db.prepare(`update people_moves set finished_at = ?, outcome = 'void' where to_contact = ? and ${pending}`).run(now(), c.key);
      db.prepare('update people_moves set to_contact = null where to_contact = ?').run(c.key);
    }
    db.prepare('update people_moves set from_person = null where from_person = ?').run(person.id);
    const phones = people.phonesOf(person.id).map((p) => p.id);
    for (const phone of phones) db.prepare('update people_moves set phone = null where phone = ?').run(phone);
    for (const s of [...contacts.map((c) => maskContact(c, maskMoved)), person.id, ...phones]) {
      db.prepare("update people_audit set args = replace(args, ?, '(deleted)') where subject = ?").run(s, person.id);
    }
    db.prepare('update people_audit set subject = null where subject = ?').run(person.id);
    return () => Promise.all(voided.map(toldOff));
  });
  // A finished move forgets the new owner's contact: only a pending one needs it.
  const finish = (id, outcome) =>
    db.prepare(`update people_moves set finished_at = ?, outcome = ?, to_contact = null where id = ? and ${pending}`).run(now(), outcome, id).changes === 1;
  const ownerOf = (home) => db.prepare("select person from people_homes where home = ? and role = 'owner'").get(home)?.person ?? null;

  /** The pending move [token] may still cancel, or null. */
  const moveOf = (token) => (typeof token === 'string' && TOKEN_RE.test(token)
    ? db.prepare(`select * from people_moves where token_hash = ? and ${pending} and sent_at is not null and effective_at > ?`).get(hash(token), now()) ?? null : null);
  /** Cancels the move [token] carries: its Home, or null when it can't. */
  const cancelByToken = (token) => {
    const m = moveOf(token);
    if (!m || !finish(m.id, 'cancelled by the owner\'s warning')) return null;
    toldOff(m);
    return m.home;
  };

  function page(res, status, lang, body, headers = {}) {
    res.writeHead(status, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
      'Referrer-Policy': 'no-referrer',
      'X-Content-Type-Options': 'nosniff',
      'X-Robots-Tag': 'noindex, nofollow',
      ...headers,
    });
    res.end(`<!doctype html><html lang="${lang}" dir="${lang === 'he' ? 'rtl' : 'ltr'}"><head><meta charset="utf-8">` +
      '<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>ZigDash</title><style>' +
      'body{font-family:system-ui,sans-serif;margin:0;padding:32px 20px;text-align:center;color:#1b1b1f;background:#fafafa}' +
      'h1{font-size:1.4em;margin:0 0 4px}p{margin:8px 0;color:#46464f}' +
      'button{font-size:1.25em;padding:18px 32px;margin:24px 0;border:0;border-radius:16px;background:#b3261e;color:#fff;width:100%;max-width:360px}' +
      `</style></head><body>${body}</body></html>`);
  }

  /** A Home that exists, by its id; throws otherwise. */
  function homeOf(ref) {
    const home = String(ref ?? '');
    if (!HOME_RE.test(home)) throw new Error('a Home ID is 16 hex characters');
    if (!db.prepare('select 1 from homes where id = ?').get(home)) throw new Error('no such Home');
    return home;
  }
  /** A person by their id, email address or number; throws when there's none. */
  function personOf(ref) {
    const text = String(ref ?? '');
    const c = ID_RE.test(text) ? null : contactIn(text);
    const person = ID_RE.test(text) ? people.person(text) : c ? people.personByContact(c) : null;
    if (!person) throw new Error('no such person');
    return person;
  }

  /**
   * Records a move of [kind] for [home] and tells the owner: the warning to their
   * contact, email first (nothing is recorded when it can't go) and the Engine notice (refused before anything when
   * the hub doesn't answer, void when the notice then fails; not required with
   * [noNotice], but still sent where it can be; none for a box). The move's view.
   */
  async function startMove(kind, home, owner, fields, actor, noNotice) {
    const PENDING = 'a move is already pending for that Home: wait for it or have it cancelled';
    const hasPending = () => !!db.prepare(`select 1 from people_moves where home = ? and ${pending}`).get(home);
    if (hasPending()) throw new Error(PENDING);
    // The owner's first contact whose kind is on and can send: their email first.
    const told = contactsOf(owner).find((c) => signin.canSend(c.kind));
    if (!told) throw new Error('none of the owner\'s contacts can be sent to (PEOPLE_CONTACTS, the email or SMS provider): the owner can\'t be told, so nothing is moved');
    const box = isBox(home); // no hub to tell
    if (!noNotice && !box) {
      if (!svc.isOn(home)) throw new Error('People is off for that Home: its Engine can\'t be told, so nothing is moved (--no-notice to move anyway)');
      try { await svc.ping(home); } catch (e) {
        throw new Error(`the Home's Engine didn't answer (${e.message}): nothing is moved (--no-notice to move anyway)`);
      }
    }
    const token = crypto.randomBytes(16).toString('base64url');
    const t = now();
    const move = { id: crypto.randomBytes(8).toString('hex'), home, kind, effective: t + MOVE_MS };
    // Checked again after the ping with no await before the insert, so of two runs at once only
    // one inserts (the unique index on pending moves backs this up). Kept before the warning is
    // awaited: a second move for the Home meanwhile is refused.
    if (hasPending()) throw new Error(PENDING);
    // The ping awaited: the owner may have deleted their account, People gone off, the phone gone.
    if (ownerOf(home) !== owner.id) throw new Error('the Home\'s owner changed while its Engine was asked: nothing is moved');
    if (!noNotice && !box && !svc.isOn(home)) throw new Error('People went off for that Home while its Engine was asked: nothing is moved');
    if (kind === 'phone') {
      const phone = people.phone(fields.phone);
      if (!phone || phone.person !== owner.id || phone.revoked_at != null) throw new Error('that phone went while the Home\'s Engine was asked: nothing is moved');
    }
    try {
      db.prepare(`insert into people_moves (id, home, kind, from_person, to_contact, phone, remove_old, actor, created, effective_at, token_hash)
        values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
        .run(move.id, home, kind, owner.id, fields.contact?.key ?? null, fields.phone ?? null, fields.removeOld ? 1 : 0, actor, t, move.effective, hash(token));
    } catch (e) {
      if (/UNIQUE/.test(e.message) && hasPending()) throw new Error(PENDING);
      throw e;
    }
    // The owner's own contact never goes to the hub's phones.
    const masked = kind === 'owner' ? maskContact(fields.contact, maskMoved) : '****';
    const notice = kind === 'owner' ? { kind: 'owner_move', masked, effective: move.effective } : { kind: 'owner_phone', effective: move.effective };
    // The warning goes only to the owner's own contact: an email target whole, since
    // n***@g***.com can match the owner's own address and read as housekeeping.
    const to = kind === 'owner' && fields.contact.kind === 'email' ? fields.contact.value : masked;
    const message = told.kind === 'email' ? MOVE_EMAIL(kind, to, move.effective, token, owner.lang ?? null)
      : { subject: null, text: MOVE_TEXT(kind, to, move.effective, token) };
    if (await signin.send(told, message.subject, message.text) !== 'sent') {
      db.prepare('delete from people_moves where id = ?').run(move.id);
      throw new Error(`the ${told.kind === 'email' ? 'email' : 'SMS'} to the owner failed: nothing is moved`);
    }
    // Cancelled by a phone of the Home while the warning went: no notice, and the installer told.
    if (db.prepare(`update people_moves set sent_at = ? where id = ? and ${pending}`).run(now(), move.id).changes !== 1) {
      throw new Error('cancelled by a phone of the Home while the warning was sent');
    }
    // Not counted against sign-in's caps: only the installer starts a move.
    // With --no-notice it is still sent where it can be; it just isn't required.
    // The move stands: the phones are told too (move_pending), unless it was cancelled meanwhile.
    const stands = (sentNotice) => {
      if (db.prepare(`select 1 from people_moves where id = ? and ${pending}`).get(move.id)) notices?.movePending({
        home, kind, owner: owner.id, effective: move.effective, phone: fields.phone ?? null,
        toPerson: kind === 'owner' ? people.personByContact(fields.contact)?.id ?? null : null,
      });
      return { ...move, masked, warned: told.kind, notice: sentNotice };
    };
    if (box) return stands(null);
    if (noNotice && !svc.isOn(home)) return stands(false);
    try { await svc.notice(home, notice); } catch (e) {
      if (noNotice) {
        log(`verifier: move ${move.id} notice not sent (${e.message}); --no-notice, so the move stands`);
        return stands(false);
      }
      const row = db.prepare('select * from people_moves where id = ?').get(move.id);
      // It may have reached the hub after all: told off too, best effort.
      if (finish(move.id, 'void: the Engine notice failed')) toldOff(row);
      log(`verifier: move ${move.id} void after its warning went (the Engine notice failed: ${e.message}); the owner was told of a move that won't happen`);
      throw new Error(`the Engine notice failed (${e.message}): the move is void, but the owner had its warning: tell them (its link no longer works)`);
    }
    return stands(true);
  }

  /**
   * Applies a due move: 'applied' (also when it was, but not marked finished
   * before a restart) or 'void' (its owner or phone changed meanwhile).
   */
  function apply(m) {
    const owner = db.prepare('select 1 from homes where id = ?').get(m.home) ? ownerOf(m.home) : null;
    const to = m.kind === 'owner' && m.to_contact ? contactByKey(m.to_contact) : null;
    if (to && owner && owner === people.personByContact(to)?.id) return 'applied';
    if (owner !== m.from_person) return 'void';
    if (m.kind === 'owner') {
      if (!to) return 'void';
      const person = people.personByContact(to) ??
        people.createPerson(to.kind === 'email' ? { email: to.value } : { phoneNumber: to.value });
      people.moveOwner(m.home, person.id, { removeOld: !!m.remove_old });
      // The command's audit row (the one naming this move) names them now: deleting them later scrubs it.
      db.prepare("update people_audit set subject = ? where subject is null and op = 'people move-owner' and outcome = ?").run(person.id, `ok: move ${m.id}`);
      return 'applied';
    }
    const phone = people.phone(m.phone);
    if (!phone || phone.person !== owner || phone.revoked_at != null) return 'void';
    if (people.phoneIn(phone, m.home) === 'approved') return 'applied';
    return people.approvePhone(phone.id, m.home) ? 'applied' : 'void';
  }

  const ops = {
    'people show': ({ who } = {}) => {
      const person = personOf(who);
      const homes = people.homesOf(person.id).map((h) => ({ home: h.home, role: h.role, name: people.membership(person.id, h.home)?.name ?? null }));
      const phones = people.phonesOf(person.id).map((p) => ({
        phone: p.id, model: p.model, created: p.created, signed_in_at: p.signed_in_at ?? null, revoked_at: p.revoked_at ?? null,
        all: !!p.approved, homes: homes.map((h) => ({ home: h.home, state: people.phoneIn(p, h.home) })),
      }));
      const sessions = db.prepare(`select phone, created, expires_at, revoked_at from people_sessions
        where phone in (select id from people_phones where person = ?) order by created desc`).all(person.id).map((s) => ({ ...s }));
      const keys = contactsOf(person).map((c) => c.key);
      const moves = db.prepare(`select * from people_moves where ${pending} and sent_at is not null and (from_person = ? or to_contact in (select value from json_each(?))) order by created`)
        .all(person.id, JSON.stringify(keys)).map(view);
      return {
        person: person.id, name: person.name, contacts: contactsOf(person).map((c) => c.value), created: person.created,
        revoked_at: person.revoked_at ?? null, homes, phones, sessions, moves,
      };
    },
    'people revoke': ({ who } = {}) => {
      const text = String(who ?? '');
      const phone = ID_RE.test(text) ? people.phone(text) : null;
      if (phone) return { phone: phone.id, revoked: people.revokePhone(phone.id) };
      const person = personOf(text);
      return { person: person.id, sessions_ended: people.revokePerson(person.id) };
    },
    'people delete': async ({ who } = {}) => {
      const person = personOf(who);
      const outcome = await people.deletePersonAndTell(person.id);
      return { person: person.id, outcome };
    },
    'people move-owner': async ({ home: ref, to: raw, remove_old: removeOld = false, no_notice: noNotice = false, by } = {}) => {
      const home = homeOf(ref);
      const text = String(raw ?? '');
      const to = signin.contactOf(text.includes('@') ? { email: text } : { number: text });
      if (to === 'email') throw new Error('the new owner\'s email: an address, name@example.com');
      if (to === 'number') throw new Error('the new owner\'s number: an Israeli mobile, +9725XXXXXXXX or 05XXXXXXXX');
      if (typeof to === 'string') throw new Error(`the new owner's contact: ${text.includes('@') ? 'email' : 'SMS'} is off (PEOPLE_CONTACTS)`);
      const owner = people.person(ownerOf(home));
      if (!owner) throw new Error('that Home has no owner: its first phone to claim it becomes the owner');
      if (contactsOf(owner).some((c) => c.key === to.key)) throw new Error('that contact owns the Home already');
      return startMove('owner', home, owner, { contact: to, removeOld: !!removeOld }, by, noNotice === true);
    },
    'people owner-phone': async ({ home: ref, phone: phoneId, no_notice: noNotice = false, by } = {}) => {
      const home = homeOf(ref);
      const owner = people.person(ownerOf(home));
      if (!owner) throw new Error('that Home has no owner');
      const phone = ID_RE.test(String(phoneId ?? '')) ? people.phone(phoneId) : null;
      if (!phone || phone.person !== owner.id) throw new Error('no such phone of the Home\'s owner');
      if (phone.revoked_at != null) throw new Error('that phone is revoked: sign in again on it for a new one');
      if (people.phoneIn(phone, home) === 'approved') throw new Error('that phone is approved for the Home already');
      return startMove('phone', home, owner, { phone: phone.id }, by, noNotice === true);
    },
    'people moves': () => ({ moves: db.prepare(`select * from people_moves where ${pending} and sent_at is not null order by effective_at`).all().map(view) }),
    'people audit': ({ limit = 50 } = {}) => {
      const n = Number(limit);
      if (!Number.isInteger(n) || n < 1 || n > 10000) throw new Error('limit: 1 to 10000');
      return { rows: db.prepare('select at, actor, op, args, outcome from people_audit order by id desc limit ?').all(n).map((r) => ({ ...r })) };
    },
  };
  /** A move as the commands show it. */
  function view(m) {
    return {
      id: m.id, home: m.home, kind: m.kind, from: m.from_person, to: m.kind === 'owner' ? (m.to_contact && contactByKey(m.to_contact).value) : m.phone,
      remove_old: !!m.remove_old, created: m.created, effective: m.effective_at, by: m.actor,
    };
  }

  /** The sign-in rows that last minutes or a day (signin.mjs trims them on use): every hour and with retain. */
  const pruneSignin = (t) => ({
    codes: Number(db.prepare('delete from people_codes where expires_at <= ?').run(t).changes),
    signin_starts: Number(db.prepare('delete from people_signin_starts where at <= ?').run(t - DAY).changes),
  });

  /**
   * Deletes what is kept no longer, daily: the sign-in rows, expired invites, sessions ended a
   * day ago, deleted-contact hashes after 30 days, old nonces and push marks, ended links after 30 days, and presses,
   * link uses, finished moves and audit rows past their time. The rows deleted per table
   * (press.mjs also trims its log hourly, on use).
   */
  function retain() {
    const t = now();
    retainedAt = t;
    const ended = `select id from people_links where min(coalesce(revoked_at, expires_at), expires_at) <= ${Number(t - LINK_KEEP_MS)}`;
    return {
      ...pruneSignin(t),
      invites: Number(db.prepare('delete from people_invites where expires_at <= ?').run(t).changes),
      deleted: Number(db.prepare('delete from people_deleted where deleted_at <= ?').run(t - DELETED_DAYS * DAY).changes),
      nonces: Number(db.prepare('delete from people_nonces where seen_at < ?').run(t - 5 * 60000).changes),
      push_sent: Number(db.prepare('delete from people_push_sent where at <= ?').run(t - DAY).changes),
      link_nonces: Number(db.prepare(`delete from people_link_nonces where expires_at <= ? or link in (${ended})`).run(t).changes),
      links: (db.prepare(`delete from people_link_uses where link in (${ended})`).run(),
        Number(db.prepare(`delete from people_links where id in (${ended})`).run().changes)),
      presses: Number(db.prepare('delete from people_presses where at < ?').run(t - LOG_KEEP_MS).changes),
      link_uses: Number(db.prepare('delete from people_link_uses where at < ?').run(t - LOG_KEEP_MS).changes),
      moves: Number(db.prepare('delete from people_moves where finished_at is not null and finished_at < ?').run(t - SUPPORT_KEEP_MS).changes),
      audit: Number(db.prepare('delete from people_audit where at < ?').run(t - SUPPORT_KEEP_MS).changes),
      preapproved: people.prunePreapproved(),
      // Ended a day ago or more (a phone's next call answers no_session, as the app treats revoked).
      sessions: Number(db.prepare('delete from people_sessions where revoked_at <= ? or expires_at <= ?').run(t - DAY, t - DAY).changes),
    };
  }

  return {
    ops,
    /** A person by their id, email address or number, as the `people …` commands find them; throws when there's none. */
    personOf,
    retain,
    /**
     * One admin command's audit row: [actor] who ran it on the host, [op] and its
     * [args] (as given, email addresses and phone numbers masked; a pass's code is never kept, nor
     * whom a `people delete` deleted), [outcome] 'ok' ('ok: move <id>' for a move) or the error.
     */
    audit(actor, op, args, outcome) {
      const given = args && typeof args === 'object' ? args : {};
      const kept = Object.fromEntries(Object.entries(given).map(([k, v]) => [k, maskArg(v)]));
      // Whom they name, if anyone yet (a move's new contact may have no person until it applies).
      const subject = Object.entries(given).filter(([k, v]) => k !== 'by' && k !== 'home' && typeof v === 'string').map(([, v]) => {
        if (ID_RE.test(v)) return people.person(v)?.id ?? people.phone(v)?.person ?? null;
        const c = contactIn(v);
        return c ? people.personByContact(c)?.id ?? null : null;
      }).find(Boolean) ?? null;
      delete kept.by;
      if ('pass' in kept) kept.pass = /^[0-9a-f]{6,64}$/.test(String(kept.pass)) ? kept.pass : '(a code)';
      if (op === 'people delete' && outcome === 'ok') kept.who = '(deleted)';
      db.prepare('insert into people_audit (at, actor, op, args, outcome, subject) values (?, ?, ?, ?, ?, ?)')
        .run(now(), String(actor || 'unknown').slice(0, 64), String(op).slice(0, 64), JSON.stringify(kept).slice(0, 1000), String(outcome).slice(0, 200),
          op === 'people delete' && outcome === 'ok' ? null : subject);
    },
    /**
     * From the hourly sweep: due moves applied (or void), and once a day the
     * retention. {applied, void, retained?}.
     */
    tick() {
      const out = { applied: 0, void: 0 };
      // Left unsent (a restart while the warning was asked for): the owner was never told.
      out.void += Number(db.prepare(`update people_moves set finished_at = ?, outcome = 'void', to_contact = null where ${pending} and sent_at is null and created <= ?`)
        .run(now(), now() - UNSENT_MS).changes);
      for (const m of db.prepare(`select * from people_moves where ${pending} and sent_at is not null and effective_at <= ? order by effective_at`).all(now())) {
        let outcome;
        try { outcome = apply(m); } catch (e) { log(`verifier: a move not applied (${e.message}); tried again next sweep`); continue; }
        if (finish(m.id, outcome)) {
          out[outcome]++;
          if (outcome === 'void') toldOff(m);
        }
      }
      if (now() - retainedAt >= DAY) out.retained = retain();
      else pruneSignin(now());
      return out;
    },
    /**
     * A deleted owner's Home (inside the deletion): its pending moves void, and the
     * move_cancelled bodies for its Engine (the moves whose warning went), for the
     * caller to send once People's keys for it are gone.
     */
    voidHome: (home) => {
      const voided = db.prepare(`select * from people_moves where home = ? and ${pending}`).all(home);
      db.prepare(`update people_moves set finished_at = ?, outcome = 'void', to_contact = null where home = ? and ${pending}`).run(now(), home);
      return voided.map(cancelledBody).filter(Boolean);
    },
    /** A deleted Home's pending moves end; finished ones are kept their 24 months. */
    dropHome: (home) => {
      const voided = db.prepare(`select * from people_moves where home = ? and ${pending}`).all(home);
      db.prepare(`update people_moves set finished_at = ?, outcome = 'void', to_contact = null where home = ? and ${pending}`).run(now(), home);
      voided.forEach(toldOff);
    },

    /** POST /v1/people/move/cancel and the /m/ page. [send] and [phoneOf] are server.mjs's, [address] the client's. False when not one of them. */
    async handle(req, res, { send, phoneOf, address }) {
      const path = new URL(req.url, 'http://x').pathname;
      const shown = req.method === 'GET' ? PAGE_RE.exec(path)?.[1] : null;
      const pressed = req.method === 'POST' ? CANCEL_RE.exec(path)?.[1] : null;
      if (shown || pressed) {
        const lang = pageLang(req.headers['accept-language']);
        const s = PAGE[lang];
        if (pressed && !(await readBody(req))) {
          res.on('finish', () => req.destroy());
          return page(res, 413, lang, `<p>${esc(s.again)}</p>`);
        }
        if (pressed) {
          // Only a press counts: a page load cancels nothing (chat apps fetch it for previews).
          const wait = cancelTries(rateKey(address), CANCEL_TRIES_PER_HOUR);
          if (wait) return page(res, 429, lang, `<p>${esc(s.again)}</p>`, { 'Retry-After': String(wait) });
          if (!cancelByToken(pressed)) return page(res, 410, lang, `<h1>${esc(s.gone)}</h1>`);
          return page(res, 200, lang, `<h1>${esc(s.cancelled)}</h1>`);
        }
        const m = moveOf(shown);
        if (!m) return page(res, 410, lang, `<h1>${esc(s.gone)}</h1>`);
        return page(res, 200, lang, `<h1>${esc(m.kind === 'owner' ? s.owner : s.phone)}</h1><p>${esc(s.on(moveDate(m.effective_at, lang)))}</p>` +
          `<form method="post" action="/m/${esc(shown)}/cancel"><button type="submit">${esc(s.cancel)}</button></form>`);
      }
      if (req.method !== 'POST' || path !== '/v1/people/move/cancel') return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      if (typeof json.token === 'string') {
        const wait = cancelTries(rateKey(address), CANCEL_TRIES_PER_HOUR);
        if (wait) return send(res, 429, { error: 'too many', retry_after: wait });
        const home = cancelByToken(json.token);
        if (!home) return send(res, 410, { error: 'gone' });
        return send(res, 200, { cancelled: true, home });
      }
      const home = typeof json.home === 'string' && HOME_RE.test(json.home) ? json.home : null;
      if (!home) return send(res, 400, { error: 'home missing' });
      const effective = json.effective;
      if (effective !== undefined && !Number.isSafeInteger(effective)) return send(res, 400, { error: 'bad effective' });
      // A phone's cancel: limited before its login is checked, apart from the link's tries.
      const wait = cancelTries(`phone:${rateKey(address)}`, CANCEL_TRIES_PER_HOUR);
      if (wait) return send(res, 429, { error: 'too many', retry_after: wait });
      const login = await phoneOf(req, home);
      if (!login) return send(res, 401, { error: 'not a phone of this home' });
      const m = db.prepare(`select * from people_moves where home = ? and ${pending} and effective_at > ?`).get(home, now());
      // A screen of an older move never cancels the one pending now.
      if (m && effective !== undefined && m.effective_at !== effective) return send(res, 409, { error: 'changed' });
      const done = db.prepare(`update people_moves set finished_at = ?, outcome = ?, to_contact = null where home = ? and ${pending} and effective_at > ?`)
        .run(now(), `cancelled by a phone of the Home (${login.username})`, home, now());
      if (!done.changes) return send(res, 404, { error: 'no move' });
      if (m) toldOff(m);
      return send(res, 200, { cancelled: true, home });
    },
  };
}
