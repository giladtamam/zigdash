// ZigGate people: a person's press (P9, docs/design/ziggate-features.md §4.1).
// The verifier decides who may press; the Engine (hub/src/people.js) decides
// whether the gate may be pressed now and presses it through its own path.
//
//   POST /v1/people/press {home, gate, id}
//     signed by the person's device key (people.mjs), the phone approved for that Home
//     -> {ok:true} or {why}: why is the Engine's (busy, may_be_open, late, limit,
//        not_people, refused, not_pressed = "couldn't confirm, check the gate", ...)
//        or the verifier's: offline (no answer from the hub in time), late (a box, below)
//     400 home, gate or id missing; 401 the signature or phone (people.mjs's reason; pending:
//     a phone approved for no Home, e.g. a deleted person's contact signed in again);
//     401 revoked: signed out meanwhile (the phone or its session);
//     403 not a member, pending (the phone not approved for the Home), not a gate for people;
//     429 {retry_after}: one press per 3 s and 30 an hour per person (refused ones count)
//
// The phone's `id` makes a retry safe: the same person asking again with the
// same id gets the first answer and never a second press, also after a
// verifier restart (the id is kept in the log row). Membership and approval
// are checked again after the wait for the hub's clock, so a person removed
// meanwhile doesn't press. No answer in time is "not_pressed" (couldn't
// confirm), never "offline": the press may have gone out.
// The Engine sees an id the verifier makes (never the phone's, so two
// people's ids can't meet), the person's id and the owner's name for them
// (people_homes.name), and `at` in the hub's own clock from the last pong,
// which its late check reads. Every press is logged (people_presses) and
// kept 12 months. A one-time link presses through the same path (pressAs,
// links.mjs), as person `l_<link id>`, method 'link'. A hub's own answer is
// never a 401 or 403 (OURS): the app signs out at a 401 revoked.
//
// A gate with no hub ("a box", boxhomes.mjs's svc.isBox, box.mjs) has no
// Engine to check, so it is done here. A tap may have been held up on its
// way, and the person may have driven off: x-zd-time (the phone's time,
// checked by people.verify) more than 5 s behind our clock or 2 s ahead is
// answered {why: late}. Looked at right after the repeat check, before the
// limits and any write, so a tap refused there is kept nowhere (one line in
// the server's log, how far it was off and nothing else; and svc.late, so that
// box.mjs tells us of three in a row: our own clock may be off) and the next tap
// is a new one; and again right before svc.press, since a write may wait 2 s
// (busy_timeout): logged 'late'. phone_off is how far off it was at the
// first look (null for a hub and a link). svc.press is given `allowed`,
// which box.mjs asks again after the Shelly's answer: if it isn't true
// nothing is sent, and {id, gone} is answered 401 revoked or 403 not a
// member, as above. A press of the gate's own button is one row (onButton,
// method 'button', no person or phone), written in box.mjs's transaction.

import crypto from 'node:crypto';
import { readBody } from './people.mjs';

export const PRESS_GAP_MS = 3000; // one press per person this often
export const PRESS_PER_HOUR = 30;
export const PONG_FRESH_MS = 60000; // the hub clock comes from a pong at most this old
export const ID_KEEP_MS = 10 * 60000;
export const LOG_KEEP_MS = 365 * 24 * 3600000;
export const LATE_MS = 5000; // a box: a tap whose phone time is further behind than this is late
export const AHEAD_MS = 2000; // or further ahead than this
const HOUR_MS = 3600000;
const HOME_RE = /^[0-9a-f]{16}$/;
const ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
/** [off] ms between our clock and the phone's time: too far for a box. */
const astray = (off) => off > LATE_MS || off < -AHEAD_MS;
/** What the log keeps for our own answers. A repeated tap gets them back, and the app signs out at a 401: never taken from a hub. */
const OURS = new Set(['ok', 'pending', 'unknown', 'revoked', 'not a member', 'not a gate for people']);

/**
 * The press route on [people] (createPeople's) and [svc] (createSvc's).
 * [now] is the clock svc's lastPong is kept in. [svc] may also have isBox(home) and late(home) (boxhomes.mjs's).
 */
export function createPress(db, people, svc, { now = Date.now, log = console.error } = {}) {
  const isBox = (home) => svc.isBox?.(home) === true;
  db.exec(`
    create table if not exists people_presses (id text primary key, home text, gate text, person text, phone text,
      at integer, why text, method text);
    create index if not exists people_presses_person_at on people_presses (person, at);
    create index if not exists people_presses_at on people_presses (at);
  `);
  for (const col of ['method text', 'client_id text', 'phone_off integer']) {
    try { db.exec(`alter table people_presses add column ${col}`); } catch (e) { if (!/duplicate column/i.test(String(e && e.message))) throw e; }
  }
  db.exec('drop index if exists people_presses_client');
  db.exec('create index if not exists people_presses_client_at on people_presses (person, client_id, at)');
  // A press still pending from before a restart never got its answer here.
  db.prepare("update people_presses set why = 'unknown' where why = 'pending'").run();
  const ids = new Map(); // `${person}|${id}` -> {at, answer: Promise<{status, body}>}
  let prunedAt = 0;

  /** The Home's last pong at most 60 s old, pinging for one if needed; null when none can be had. */
  async function pong(home) {
    const last = svc.lastPong(home);
    if (last && now() - last.at <= PONG_FRESH_MS) return last;
    try { await svc.ping(home); } catch { return null; }
    return svc.lastPong(home);
  }

  function prune() {
    const t = now();
    for (const [k, v] of ids) if (t - v.at > ID_KEEP_MS) ids.delete(k);
    if (t - prunedAt > HOUR_MS) {
      prunedAt = t;
      db.prepare('delete from people_presses where at < ?').run(t - LOG_KEEP_MS);
    }
  }

  /** Still a member, the phone still approved for the Home and not revoked: checked again after every wait. */
  function stillAllowed(person, phone, home) {
    const p = people.phone(phone);
    return !!people.membership(person, home) && !!p && p.revoked_at == null && people.phoneIn(p, home) === 'approved';
  }

  /**
   * Asks the hub to press [gate] as [person]; [allowed] is checked again after
   * the wait for the pong (the app's: still signed in, a member on an approved
   * phone; a link's: still live): false, or 'revoked' for a sign-in gone. A box
   * asks it once more after the Shelly's answer. [phoneAt]: a box's tap, the
   * phone's time in ms, looked at again right before the press goes.
   */
  async function press(home, gate, person, name, logId, allowed, phoneAt) {
    const box = isBox(home); // as it is now: the Home may go during a wait
    const last = await pong(home);
    if (!last) return { why: 'offline' };
    const g = last.gates.find((x) => x && x.key === gate);
    if (!g || g.people !== true) return { status: 403, why: 'not a gate for people' };
    // Only a gate the hub lists reaches the owner's log, as the hub names it.
    db.prepare('update people_presses set gate = ? where id = ?').run(g.key, logId);
    // Removed or revoked while the pong was awaited: no press ('revoked': signed out meanwhile).
    const still = allowed();
    if (still === 'revoked') return { status: 401, why: 'revoked' };
    if (!still) return { status: 403, why: 'not a member' };
    // The hub's clock now, from its last pong: the Engine's late check reads it.
    const at = Math.round(last.hub + (now() - last.at));
    const engineId = crypto.randomBytes(12).toString('base64url');
    const body = { gate, id: engineId, at, expect: 'closed', person };
    if (name) body.name = name;
    // A write above may have waited (busy_timeout): the tap may be late by now.
    if (phoneAt != null && astray(now() - phoneAt)) return { why: 'late' };
    let b;
    try { b = await svc.press(home, body, allowed); } catch (e) {
      // No answer in time: the press may have gone out ("couldn't confirm"); not reached at all: offline.
      return { why: e && e.code === 'timeout' ? 'not_pressed' : 'offline' };
    }
    if (!b || b.id !== engineId) return { why: 'offline' };
    // A box: no longer allowed once the Shelly had answered, so nothing was sent. box.mjs says so, which is ours; a hub can't.
    if (box && Object.hasOwn(b, 'gone')) return b.gone === 'revoked' ? { status: 401, why: 'revoked' } : { status: 403, why: 'not a member' };
    return b.ok === true ? { ok: true } : { why: typeof b.why === 'string' && !OURS.has(b.why) ? b.why : 'refused' };
  }

  /**
   * One press, logged before the hub is asked (synchronously, so a burst can't
   * slip past a caller's limits while one is in flight): {ok:true}, {why} or
   * {status, why}. [method] is 'app' or 'link'; [phone] and [clientId] the app's,
   * [phoneAt] and [phoneOff] too, for a box only (see press()).
   */
  function logged({ home, gate, person, phone = null, name = null, method, clientId = null, allowed, phoneAt = null, phoneOff = null }) {
    const logId = crypto.randomBytes(8).toString('hex');
    // The gate is logged only once the hub lists it (press()), never the caller's text.
    db.prepare('insert into people_presses (id, home, gate, person, phone, at, why, method, client_id, phone_off) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)')
      .run(logId, home, null, person, phone, now(), 'pending', method, clientId, phoneOff);
    return press(home, gate, person, name, logId, allowed, phoneAt)
      .catch(() => ({ why: 'offline' }))
      .then((result) => {
        try { db.prepare('update people_presses set why = ? where id = ?').run(result.ok ? 'ok' : result.why, logId); } catch { /* the log row stays pending */ }
        return result;
      });
  }

  const buttonRow = db.prepare("insert into people_presses (id, home, gate, person, phone, at, why, method) values (?, ?, 'gate', null, null, ?, 'ok', 'button')");

  /** When [person] last pressed (or tried to), or null. */
  const lastAt = (person) => db.prepare('select max(at) as at from people_presses where person = ?').get(person).at;

  return {
    /** The /v1/people/press route. [send] is server.mjs's. False when the request isn't for it. */
    async handle(req, res, { send }) {
      const url = new URL(req.url, 'http://x');
      if (req.method !== 'POST' || url.pathname !== '/v1/people/press') return false;
      const raw = await readBody(req);
      if (!raw) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body: raw });
      if (!signed.ok) return send(res, signed.status ?? 401, { error: signed.reason });
      let b;
      try { b = JSON.parse(raw.toString() || '{}'); } catch { b = null; }
      const home = b && b.home;
      const gate = b && b.gate;
      const id = b && b.id;
      if (typeof home !== 'string' || !HOME_RE.test(home)) return send(res, 400, { error: 'home missing' });
      if (typeof gate !== 'string' || !gate || gate.length > 200) return send(res, 400, { error: 'gate missing' });
      if (typeof id !== 'string' || !ID_RE.test(id)) return send(res, 400, { error: 'id missing' });
      if (signed.pendingHomes.some((h) => h.home === home)) return send(res, 403, { error: 'pending' });
      if (!signed.homes.some((h) => h.home === home)) return send(res, 403, { error: 'not a member' });
      if (!svc.isOn(home)) return send(res, 200, { why: 'offline' });

      const person = signed.person.id;
      prune();
      const key = `${person}|${id}`;
      const seen = ids.get(key);
      if (seen) { const a = await seen.answer; return send(res, a.status, a.body); }
      // The same id after a verifier restart: its logged answer, never a second press.
      const before = db.prepare('select why, at from people_presses where person = ? and client_id = ? and at > ? order by at desc limit 1').get(person, id, now() - ID_KEEP_MS);
      if (before) {
        if (before.why === 'ok') return send(res, 200, { ok: true });
        if (before.why === 'not a gate for people' || before.why === 'not a member') return send(res, 403, { error: before.why });
        if (before.why === 'revoked') return send(res, 401, { error: 'revoked' });
        return send(res, 200, { why: before.why === 'pending' || before.why === 'unknown' ? 'not_pressed' : before.why });
      }

      // A box: a tap that was held up, or a phone clock that is off. Kept nowhere, so the next tap is a new one.
      const phoneAt = isBox(home) ? Number(req.headers['x-zd-time']) * 1000 : null;
      const phoneOff = phoneAt == null ? null : now() - phoneAt;
      if (phoneOff != null && astray(phoneOff)) {
        log(`press: a box's tap ${phoneOff > 0 ? `${phoneOff} ms behind` : `${-phoneOff} ms ahead of`} our clock: late`);
        svc.late?.(home);
        return send(res, 200, { why: 'late' });
      }

      const t = now();
      const last = lastAt(person);
      const wait = last == null ? 0 : last + PRESS_GAP_MS - t;
      if (wait > 0) return send(res, 429, { error: 'too many', retry_after: Math.ceil(wait / 1000) });
      const hour = db.prepare('select count(*) as n, min(at) as first from people_presses where person = ? and at > ?').get(person, t - HOUR_MS);
      if (hour.n >= PRESS_PER_HOUR) return send(res, 429, { error: 'too many', retry_after: Math.ceil((hour.first + HOUR_MS - t) / 1000) });

      const name = people.membership(person, home)?.name || null;
      const phone = signed.phone.id;
      // One promise per (person, id): a repeat, also while this one is in flight, gets the same answer.
      const answer = logged({ home, gate, person, phone, name, method: 'app', clientId: id, phoneAt, phoneOff, allowed: () => (people.stillSigned(signed) ? stillAllowed(person, phone, home) : 'revoked') })
        .then((result) => {
          if (result.status) return { status: result.status, body: { error: result.why } };
          return { status: 200, body: result.ok ? { ok: true } : { why: result.why } };
        });
      ids.set(key, { at: t, answer });
      const a = await answer;
      return send(res, a.status, a.body);
    },

    /** A press as someone other than a phone's person (links.mjs: `l_<link id>`); see logged(). */
    pressAs: logged,
    /** box.mjs's onButton: a press of a box's own button, inside its transaction, as one row and nothing else. */
    onButton: ({ box, at }) => { buttonRow.run(crypto.randomBytes(8).toString('hex'), box, at); },
    lastAt,
    /** Tests: as after a restart, the in-memory id cache is gone. */
    _forgetCache: () => ids.clear(),
    /** A Home's press log, newest first (for owners in a later task). */
    logOf: (home, limit = 100) => db.prepare('select * from people_presses where home = ? order by at desc limit ?').all(home, limit),
    /** A deleted Home's log rows. */
    dropHome: (home) => db.prepare('delete from people_presses where home = ?').run(home),
    /** A deleted person's log rows keep the press but lose the person (kept anonymised to the retention date). */
    forgetPerson: (person) => db.prepare("update people_presses set person = null, phone = null where person = ?").run(person),
    /** A Home that left People (its owner deleted): its presses kept without anyone's id. */
    forgetHome: (home) => db.prepare('update people_presses set person = null, phone = null where home = ?').run(home),
  };
}
