// ZigGate people: a person's press (P9, docs/design/ziggate-features.md §4.1).
// The verifier decides who may press; the Engine (hub/src/people.js) decides
// whether the gate may be pressed now and presses it through its own path.
//
//   POST /v1/people/press {home, gate, id}
//     signed by the person's device key (people.mjs), the phone approved for that Home
//     -> {ok:true} or {why}: why is the Engine's (busy, may_be_open, late, limit,
//        not_people, refused, not_pressed = "couldn't confirm, check the gate", ...)
//        or the verifier's: offline (no answer from the hub in time)
//     400 home, gate or id missing; 401 the signature or phone (people.mjs's reason);
//     403 not a member, pending (the phone not approved for the Home), not a gate for people;
//     429 {retry_after}: one press per 3 s and 30 an hour per person (refused ones count)
//
// The phone's `id` makes a retry safe: the same person asking again with the
// same id within 10 minutes gets the first answer and never a second press.
// The Engine sees an id the verifier makes (never the phone's, so two
// people's ids can't meet), the person's id and the owner's name for them
// (people_homes.name), and `at` in the hub's own clock from the last pong,
// which its late check reads. Every press is logged (people_presses) and
// kept 12 months.

import crypto from 'node:crypto';
import { readBody } from './people.mjs';

export const PRESS_GAP_MS = 3000; // one press per person this often
export const PRESS_PER_HOUR = 30;
export const PONG_FRESH_MS = 60000; // the hub clock comes from a pong at most this old
export const ID_KEEP_MS = 10 * 60000;
export const LOG_KEEP_MS = 365 * 24 * 3600000;
const HOUR_MS = 3600000;
const HOME_RE = /^[0-9a-f]{16}$/;
const ID_RE = /^[A-Za-z0-9_-]{1,64}$/;

/**
 * The press route on [people] (createPeople's) and [svc] (createSvc's).
 * [now] is the clock svc's lastPong is kept in.
 */
export function createPress(db, people, svc, { now = Date.now } = {}) {
  db.exec(`
    create table if not exists people_presses (id text primary key, home text, gate text, person text, phone text,
      at integer, why text, method text);
    create index if not exists people_presses_person_at on people_presses (person, at);
    create index if not exists people_presses_at on people_presses (at);
  `);
  try { db.exec('alter table people_presses add column method text'); } catch { /* already there */ }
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

  async function press(home, gate, person, name) {
    const last = await pong(home);
    if (!last) return { why: 'offline' };
    const g = last.gates.find((x) => x && x.key === gate);
    if (!g || g.people !== true) return { status: 403, why: 'not a gate for people' };
    // The hub's clock now, from its last pong: the Engine's late check reads it.
    const at = Math.round(last.hub + (now() - last.at));
    const engineId = crypto.randomBytes(12).toString('base64url');
    const body = { gate, id: engineId, at, expect: 'closed', person };
    if (name) body.name = name;
    let b;
    try { b = await svc.press(home, body); } catch { return { why: 'offline' }; }
    if (!b || b.id !== engineId) return { why: 'offline' };
    return b.ok === true ? { ok: true } : { why: typeof b.why === 'string' ? b.why : 'refused' };
  }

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

      const t = now();
      const lastAt = db.prepare('select max(at) as at from people_presses where person = ?').get(person).at;
      const wait = lastAt == null ? 0 : lastAt + PRESS_GAP_MS - t;
      if (wait > 0) return send(res, 429, { error: 'too many', retry_after: Math.ceil(wait / 1000) });
      const hour = db.prepare('select count(*) as n, min(at) as first from people_presses where person = ? and at > ?').get(person, t - HOUR_MS);
      if (hour.n >= PRESS_PER_HOUR) return send(res, 429, { error: 'too many', retry_after: Math.ceil((hour.first + HOUR_MS - t) / 1000) });

      // Logged before the hub is asked, so a burst can't slip past the limits while one is in flight.
      const logId = crypto.randomBytes(8).toString('hex');
      db.prepare('insert into people_presses (id, home, gate, person, phone, at, why, method) values (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(logId, home, gate, person, signed.phone.id, t, 'pending', 'app');
      const name = people.membership(person, home)?.name || null;
      // One promise per (person, id): a repeat, also while this one is in flight, gets the same answer.
      const answer = press(home, gate, person, name)
        .catch(() => ({ why: 'offline' }))
        .then((result) => {
          try { db.prepare('update people_presses set why = ? where id = ?').run(result.ok ? 'ok' : result.why, logId); } catch { /* the log row stays pending */ }
          if (result.status) return { status: result.status, body: { error: result.why } };
          return { status: 200, body: result.ok ? { ok: true } : { why: result.why } };
        });
      ids.set(key, { at: t, answer });
      const a = await answer;
      return send(res, a.status, a.body);
    },

    /** A Home's press log, newest first (for owners in a later task). */
    logOf: (home, limit = 100) => db.prepare('select * from people_presses where home = ? order by at desc limit ?').all(home, limit),
    /** A deleted Home's log rows. */
    dropHome: (home) => db.prepare('delete from people_presses where home = ?').run(home),
    /** A deleted person's log rows keep the press but lose the person (kept anonymised to the retention date). */
    forgetPerson: (person) => db.prepare("update people_presses set person = null, phone = null where person = ?").run(person),
  };
}
