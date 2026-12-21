// ZigGate people: one-time links for a courier or a visitor (P10,
// docs/design/ziggate-features.md §4.4): a web page with one button, no app,
// no account. The owner makes them; the press goes through press.mjs's path
// as the link, so the Engine (hub/src/people.js) still decides whether.
//
// Owner routes (server.mjs mounts them under /v1/people/), signed (people.mjs)
// by the Home's owner on a phone approved for it (pending for it: 403 pending;
// anyone else 403 not the owner):
//   POST   /v1/people/links {home, gate, label, days, presses}
//                           -> {id, url, expires}: gate a People gate of the Home (from a pong at most
//                              60 s old; 403 not a gate for people, 503 offline when none can be had);
//                              days 1–7, presses 1–10, label 1–30 letters, digits and spaces (400 each);
//                              409 too many when the Home has 20 live links
//   GET    /v1/people/links?home=
//                           -> {links: [{id, gate, label, expires, pressesLeft, revoked}]}, newest first:
//                              the live ones and those ended (expired or revoked) in the last 30 days
//   DELETE /v1/people/links/<id>
//                           -> {revoked:true}, at once; 404 not a link of a Home the signer owns
//   Creating and revoking together: 30 an hour per owner, then 429 {error: too many, retry_after}.
//
// The page, no sign-in (HTML, inline CSS, no script; Hebrew or English by
// Accept-Language):
//   GET  /l/<token>         the gate's name, the label, "Open the gate", presses left, expiry. Never
//                           presses: chat apps fetch it for previews. Each page carries a nonce for
//                           its button: 10 minutes, single use.
//   POST /l/<token>/press   form, nonce=…: presses once as the link (Engine person `l_<link id>`,
//                           name the label, logged as method 'link'), then the result. A missing,
//                           used or stale nonce: 403 and the page again with a fresh one, no press.
//   Unknown, expired, used up or revoked: one page (410) "This link no longer works", the same for each.
//   429 page: per link one press per 3 s; per client address 30 page loads and 10 presses an hour.
//
// A link's token is 128 random bits, kept only as a hash, and never listed or
// logged. A press counts against the link when an ON may have gone out (ok, or
// not_pressed: no confirmation), as the Engine counts it. Every press is a
// people_link_uses row for the link's creator, and a link_used notice to them (notices.mjs).
// A deleted creator's live links are revoked, and their links and uses forget them.
// A creator who stops owning the Home (an ownership move, support.mjs) has their
// live links for it revoked.
// A link ended more than 30 days ago is deleted with its uses (checked hourly).

import crypto from 'node:crypto';
import { readBody } from './people.mjs';
import { rateKey } from './passes.mjs';
import { PRESS_GAP_MS } from './press.mjs';

const MINUTE = 60000, HOUR = 3600000, DAY = 86400000;
export const LINK_BASE = 'https://relay.zigdash.app/l/';
export const LIVE_LINKS = 20;
export const NONCE_MS = 10 * 60000;
export const PAGES_PER_HOUR = 30;
export const PRESSES_PER_HOUR = 10;
export const CHANGES_PER_HOUR = 30;
export const KEEP_MS = 30 * DAY;
export const HIT_KEYS = 10000;
export const PONG_FRESH_MS = 60000;
const HOME_RE = /^[0-9a-f]{16}$/;
const ID_RE = /^[0-9a-f]{16}$/;
const TOKEN_RE = /^[A-Za-z0-9_-]{22}$/;
const LABEL_RE = /^[\p{L}\p{N} ]{1,30}$/u;
const PAGE_RE = /^\/l\/([^/]+)$/;
const PRESS_RE = /^\/l\/([^/]+)\/press$/;
// Engine answers that may have sent an ON: they use up one of the link's presses.
const SENT = new Set(['ok', 'not_pressed']);

const hash = (s) => crypto.createHash('sha256').update(s).digest('hex');
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// One, two (Hebrew's dual) and more of each unit: יום אחד / יומיים / 3 ימים.
const HE_UNITS = {
  day: ['יום אחד', 'יומיים', '# ימים'],
  hour: ['שעה אחת', 'שעתיים', '# שעות'],
  minute: ['דקה אחת', '# דקות', '# דקות'],
};

const TEXT = {
  en: {
    open: 'Open the gate',
    left: (n) => (n === 1 ? '1 press left' : `${n} presses left`),
    works: (n, unit) => (unit ? `Works for ${n} more ${unit}${n === 1 ? '' : 's'}` : 'Works for less than a minute'),
    gone: 'This link no longer works',
    plan_ended: 'This home’s plan has ended. Tell the owner.',
    ok: 'Opening',
    may_be_open: 'The gate seems open',
    again: 'Try again in a moment',
    not_pressed: 'Couldn’t confirm, check the gate',
  },
  he: {
    open: 'פתיחת השער',
    left: (n) => (n === 1 ? 'נותרה לחיצה אחת' : `נותרו ${n} לחיצות`),
    works: (n, unit) => (unit ? `בתוקף עוד ${HE_UNITS[unit][Math.min(n, 3) - 1].replace('#', n)}` : 'בתוקף עוד פחות מדקה'),
    gone: 'הקישור הזה כבר לא פעיל',
    plan_ended: 'התוכנית של הבית הזה הסתיימה. עדכנו את בעל הבית.',
    ok: 'פותח',
    may_be_open: 'נראה שהשער פתוח',
    again: 'נסו שוב בעוד רגע',
    not_pressed: 'לא הצלחנו לוודא, בדקו את השער',
  },
};

/**
 * How long a link still works, [ms] from now, as its page says it in [lang]: in
 * whole days, hours or minutes, rounded down so it never says more than is
 * left. The page is made for each visit and read at the gate: no time zone.
 */
export function timeLeft(ms, lang = 'en') {
  const s = TEXT[lang] || TEXT.en;
  if (ms >= DAY) return s.works(Math.floor(ms / DAY), 'day');
  if (ms >= HOUR) return s.works(Math.floor(ms / HOUR), 'hour');
  if (ms >= MINUTE) return s.works(Math.floor(ms / MINUTE), 'minute');
  return s.works(0, null);
}

/**
 * Hourly counters by key (an address's page loads or presses, an owner's
 * changes), at most about [most] keys: past that, keys without a hit in the
 * hour go, then the least recent, down to nine tenths so the walk is rare.
 */
export function createHits(now, most = HIT_KEYS) {
  const hits = new Map(); // key -> times in the last hour, the most recent key last
  /** Counts one hit for [key]; the seconds to wait when it already had [limit] this hour (not counted), else 0. */
  function over(key, limit) {
    const t = now();
    const list = (hits.get(key) ?? []).filter((at) => t - at < HOUR);
    hits.delete(key);
    if (hits.size >= most) prune(t); // before [key] is back: its list may still be empty
    hits.set(key, list);
    if (list.length >= limit) return Math.max(1, Math.ceil((list[0] + HOUR - t) / 1000));
    list.push(t);
    return 0;
  }
  function prune(t) {
    for (const [k, list] of hits) if (!list.some((at) => t - at < HOUR)) hits.delete(k);
    const keep = Math.floor(most * 0.9);
    for (const k of hits.keys()) { if (hits.size <= keep) break; hits.delete(k); }
  }
  return { over, get size() { return hits.size; } };
}

/** 'he' when the reader's first language is Hebrew, else 'en'. */
export function pageLang(acceptLanguage) {
  const langs = String(acceptLanguage || '').split(',').map((part) => {
    const [tag, ...params] = part.trim().split(';');
    const q = params.map((x) => x.trim()).find((x) => x.startsWith('q='));
    return { tag: tag.toLowerCase(), q: q ? Number(q.slice(2)) || 0 : 1 };
  });
  const first = langs.filter((l) => l.tag && l.q > 0).sort((x, y) => y.q - x.q)[0];
  return first && /^(he|iw)(-|$)/.test(first.tag) ? 'he' : 'en';
}

/**
 * The link routes on [db] for [people] (createPeople's), [svc] (createSvc's)
 * and [press] (createPress's). [now] is the clock svc's lastPong is kept in;
 * [notices] createNotices's, or null.
 */
export function createLinks(db, people, svc, press, { now = Date.now, base = LINK_BASE, notices = null, planEnded = () => false } = {}) {
  db.exec(`
    create table if not exists people_links (id text primary key, home text, gate text, gate_name text, label text,
      hash text unique, creator text, created integer, expires_at integer, presses integer, used integer default 0,
      revoked_at integer);
    create index if not exists people_links_home on people_links (home, created);
    create table if not exists people_link_nonces (hash text primary key, link text, expires_at integer);
    create index if not exists people_link_nonces_expires on people_link_nonces (expires_at);
    create table if not exists people_link_uses (id text primary key, link text, home text, creator text, at integer, why text);
    create index if not exists people_link_uses_link on people_link_uses (link, at);
  `);
  const overLimit = createHits(now).over; // `page:<address>`, `press:<address>`
  const changes = createHits(now); // person -> their creating and revoking (apart: no address flood drops them)
  let prunedAt = 0;

  const live = 'revoked_at is null and expires_at > ? and used < presses';
  const linkOf = (token) => (TOKEN_RE.test(token) ? db.prepare('select * from people_links where hash = ?').get(hash(token)) ?? null : null);
  const isLive = (link) => !!link && link.revoked_at == null && link.expires_at > now() && link.used < link.presses;

  // When a link ended: revoked or expired, whichever came first (a live one's is to come).
  const ended = 'min(coalesce(revoked_at, expires_at), expires_at)';

  /** Once an hour: the links ended more than 30 days ago go, with their nonces and uses. */
  function prune() {
    const t = now();
    if (t - prunedAt <= HOUR) return;
    prunedAt = t;
    const old = `select id from people_links where ${ended} <= ?`;
    db.prepare(`delete from people_link_nonces where link in (${old})`).run(t - KEEP_MS);
    db.prepare(`delete from people_link_uses where link in (${old})`).run(t - KEEP_MS);
    db.prepare(`delete from people_links where ${ended} <= ?`).run(t - KEEP_MS);
  }

  /** The Home's gates from a pong at most 60 s old (pinging for one if needed), or null. */
  async function gatesOf(home) {
    if (!svc.isOn(home)) return null;
    const last = svc.lastPong(home);
    if (last && now() - last.at <= PONG_FRESH_MS) return last.gates;
    try { return (await svc.ping(home)).gates; } catch { return null; }
  }

  /** The gate's name for the page: the hub's latest (never asked for: a page load doesn't reach the hub), or the one at creation. */
  function gateName(link) {
    const g = svc.lastPong(link.home)?.gates?.find((x) => x && x.key === link.gate);
    return (g && typeof g.name === 'string' && g.name) || link.gate_name || link.gate;
  }

  // ---------- the page ----------

  function html(res, status, lang, body, headers = {}) {
    const dir = lang === 'he' ? 'rtl' : 'ltr';
    res.writeHead(status, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
      'Referrer-Policy': 'no-referrer',
      'X-Content-Type-Options': 'nosniff',
      'X-Robots-Tag': 'noindex, nofollow',
      ...headers,
    });
    res.end(`<!doctype html><html lang="${lang}" dir="${dir}"><head><meta charset="utf-8">` +
      '<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">' +
      '<title>ZigDash</title><style>' +
      'body{font-family:system-ui,sans-serif;margin:0;padding:32px 20px;text-align:center;color:#1b1b1f;background:#fafafa}' +
      'h1{font-size:1.5em;margin:0 0 4px}p{margin:8px 0;color:#46464f}.result{font-weight:600;color:#1b1b1f}' +
      'button{font-size:1.25em;padding:18px 32px;margin:24px 0;border:0;border-radius:16px;background:#3a5ba9;color:#fff;width:100%;max-width:360px}' +
      '</style></head><body>' + body + '</body></html>');
  }
  const gonePage = (res, lang) => html(res, 410, lang, `<h1>${esc(TEXT[lang].gone)}</h1>`);
  /** A live link of a plus Home whose plan ended: it may work again, so it isn't "gone"; nothing is pressed or used. */
  const endedPage = (res, lang) => html(res, 402, lang, `<h1>${esc(TEXT[lang].plan_ended)}</h1>`);
  const busyPage = (res, lang, wait) => html(res, 429, lang, `<p class="result">${esc(TEXT[lang].again)}</p>`, { 'Retry-After': String(wait) });

  /** The link's page with a fresh nonce for its button; [result] the last press's line. */
  function linkPage(res, status, lang, token, link, result = null) {
    const t = now();
    db.prepare('delete from people_link_nonces where expires_at <= ?').run(t);
    const nonce = crypto.randomBytes(16).toString('base64url');
    db.prepare('insert into people_link_nonces (hash, link, expires_at) values (?, ?, ?)').run(hash(nonce), link.id, t + NONCE_MS);
    const s = TEXT[lang];
    html(res, status, lang,
      `<h1>${esc(gateName(link))}</h1><p>${esc(link.label)}</p>` +
      (result ? `<p class="result">${esc(result)}</p>` : '') +
      `<form method="post" action="/l/${esc(token)}/press"><input type="hidden" name="nonce" value="${esc(nonce)}">` +
      `<button type="submit">${esc(s.open)}</button></form>` +
      `<p>${esc(s.left(link.presses - link.used))}</p><p>${esc(timeLeft(link.expires_at - t, lang))}</p>`);
  }

  /** The result line for an answer from press.mjs's path. */
  function resultLine(lang, result) {
    const s = TEXT[lang];
    if (result.ok) return s.ok;
    if (result.why === 'may_be_open') return s.may_be_open;
    if (result.why === 'not_pressed') return s.not_pressed;
    return s.again;
  }

  async function pressLink(req, res, token, lang, address) {
    const raw = await readBody(req);
    if (!raw) {
      res.on('finish', () => req.destroy());
      return html(res, 413, lang, `<p class="result">${esc(TEXT[lang].again)}</p>`);
    }
    // Counted before anything is looked up, unknown tokens too.
    const wait = overLimit(`press:${address}`, PRESSES_PER_HOUR);
    if (wait) return busyPage(res, lang, wait);
    const link = linkOf(token);
    if (!isLive(link)) return gonePage(res, lang);
    if (planEnded(link.home)) return endedPage(res, lang);
    const nonce = new URLSearchParams(raw.toString()).get('nonce') ?? '';
    // Single use: taken here whether or not a press follows.
    const taken = nonce.length <= 64 &&
      db.prepare('delete from people_link_nonces where hash = ? and link = ? and expires_at > ?').run(hash(nonce), link.id, now()).changes === 1;
    if (!taken) return linkPage(res, 403, lang, token, link);

    const person = `l_${link.id}`;
    // Nothing below awaits until press.pressAs has logged the press: the gap and the count hold for bursts.
    const last = press.lastAt(person);
    const gap = last == null ? 0 : last + PRESS_GAP_MS - now();
    // Too soon: the page again with a fresh nonce, so the button is there to try once more.
    if (gap > 0) return linkPage(res, 429, lang, token, link, TEXT[lang].again);
    // One of the link's presses held while asking; given back when no ON went out. An offline hub is
    // asked too (press.mjs answers offline): the try is logged and gapped like any other.
    const held = db.prepare(`update people_links set used = used + 1 where id = ? and ${live}`).run(link.id, now()).changes === 1;
    if (!held) return gonePage(res, lang);
    const result = await press.pressAs({
      home: link.home, gate: link.gate, person, name: link.label, method: 'link', allowed: () => !!liveLinkHeld(link.id),
    });
    if (!SENT.has(result.ok ? 'ok' : result.why)) db.prepare('update people_links set used = used - 1 where id = ? and used > 0').run(link.id);
    const why = result.ok ? 'ok' : result.why;
    // The creator as it is now: forgotten if they were deleted while the hub was asked; no use at all
    // when the link itself went meanwhile (its Home deleted, or its owner's account).
    db.prepare(`insert into people_link_uses (id, link, home, creator, at, why)
      select ?, ?, ?, creator, ?, ? from people_links where id = ?`)
      .run(crypto.randomBytes(8).toString('hex'), link.id, link.home, now(), why, link.id);
    const after = db.prepare('select * from people_links where id = ?').get(link.id);
    // Gone meanwhile (its Home deleted): nobody to tell, and the link no longer works.
    if (!after) return gonePage(res, lang);
    notices?.linkUsed(after, gateName(after), why);
    // No longer a People gate, or revoked while the hub was asked: the link no longer works.
    if (result.status === 403) return gonePage(res, lang);
    const line = resultLine(lang, result);
    if (!isLive(after)) return html(res, 200, lang, `<h1>${esc(gateName(after))}</h1><p>${esc(after.label)}</p><p class="result">${esc(line)}</p>`);
    return linkPage(res, 200, lang, token, after, line);
  }

  /** Still not revoked or expired, the press it holds counted in (used ≤ presses). */
  const liveLinkHeld = (id) => db.prepare('select 1 from people_links where id = ? and revoked_at is null and expires_at > ? and used <= presses').get(id, now());

  // ---------- the owner's routes ----------

  async function create(signed, home, json) {
    const label = typeof json.label === 'string' ? json.label.trim() : '';
    if (!LABEL_RE.test(label)) return [400, { error: 'label' }];
    if (!Number.isInteger(json.days) || json.days < 1 || json.days > 7) return [400, { error: 'days' }];
    if (!Number.isInteger(json.presses) || json.presses < 1 || json.presses > 10) return [400, { error: 'presses' }];
    if (typeof json.gate !== 'string' || !json.gate || json.gate.length > 200) return [400, { error: 'gate missing' }];
    const gates = await gatesOf(home);
    if (!gates) return [503, { error: 'offline' }];
    const g = gates.find((x) => x && typeof x === 'object' && x.key === json.gate && x.people === true);
    if (!g) return [403, { error: 'not a gate for people' }];
    // Checked after the wait, per Home: the signer may have signed out, stopped owning it, or their phone been revoked meanwhile.
    if (!people.stillSigned(signed)) return [401, { error: 'revoked' }];
    if (people.membership(signed.person.id, home)?.role !== 'owner') return [403, { error: 'not the owner' }];
    const phone = people.phone(signed.phone.id);
    if (!phone || phone.revoked_at != null || people.phoneIn(phone, home) !== 'approved') return [403, { error: 'pending' }];
    const t = now();
    if (db.prepare(`select count(*) as n from people_links where home = ? and ${live}`).get(home, t).n >= LIVE_LINKS) {
      return [409, { error: 'too many' }];
    }
    const token = crypto.randomBytes(16).toString('base64url');
    const row = { id: crypto.randomBytes(8).toString('hex'), expires: t + json.days * DAY };
    db.prepare('insert into people_links (id, home, gate, gate_name, label, hash, creator, created, expires_at, presses) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)')
      .run(row.id, home, g.key, typeof g.name === 'string' ? g.name.slice(0, 100) : null, label, hash(token), signed.person.id, t, row.expires, json.presses);
    return [200, { id: row.id, url: base + token, expires: row.expires }];
  }

  return {
    /** The /v1/people/links routes and the /l/ page. [send] is server.mjs's, [address] the client's. False when not one of them. */
    async handle(req, res, { send, address }) {
      prune();
      const url = new URL(req.url, 'http://x');
      const path = url.pathname;
      const page = PAGE_RE.exec(path)?.[1];
      const pressed = PRESS_RE.exec(path)?.[1];
      if ((page && req.method === 'GET') || (pressed && req.method === 'POST')) {
        const lang = pageLang(req.headers['accept-language']);
        const key = rateKey(address);
        if (pressed) return pressLink(req, res, pressed, lang, key);
        const wait = overLimit(`page:${key}`, PAGES_PER_HOUR);
        if (wait) return busyPage(res, lang, wait);
        const link = linkOf(page);
        if (!isLive(link)) return gonePage(res, lang);
        return planEnded(link.home) ? endedPage(res, lang) : linkPage(res, 200, lang, page, link);
      }

      const linkId = /^\/v1\/people\/links\/([0-9a-f]{16})$/.exec(path)?.[1];
      const route = linkId ? `${req.method} link` : `${req.method} ${path}`;
      if (!['POST /v1/people/links', 'GET /v1/people/links', 'DELETE link'].includes(route)) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });
      const owner = (h) => signed.homes.some((m) => m.home === h && m.role === 'owner');
      const pendingOwner = (h) => signed.pendingHomes.some((m) => m.home === h && m.role === 'owner');
      /** The owner's creating and revoking, counted together; a 429 answer when over. */
      const busy = () => {
        const wait = changes.over(signed.person.id, CHANGES_PER_HOUR);
        return wait ? [429, { error: 'too many', retry_after: wait }] : null;
      };

      if (linkId) {
        const home = db.prepare('select home from people_links where id = ?').get(linkId)?.home;
        if (home && pendingOwner(home)) return send(res, 403, { error: 'pending' });
        if (!home || !owner(home)) return send(res, 404, { error: 'no such link' });
        const over = busy();
        if (over) return send(res, ...over);
        db.prepare('update people_links set revoked_at = coalesce(revoked_at, ?) where id = ?').run(now(), linkId);
        db.prepare('delete from people_link_nonces where link = ?').run(linkId);
        return send(res, 200, { revoked: true });
      }

      let json = {};
      if (req.method === 'POST') {
        try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
        if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      }
      const home = req.method === 'GET' ? url.searchParams.get('home') : json.home;
      if (typeof home !== 'string' || !HOME_RE.test(home)) return send(res, 400, { error: 'home missing' });
      if (pendingOwner(home)) return send(res, 403, { error: 'pending' });
      if (!owner(home)) return send(res, 403, { error: 'not the owner' });

      if (req.method === 'POST') {
        // A plus Home whose plan ended makes no new links; listing and revoking still work.
        if (planEnded(home)) return send(res, 402, { error: 'plan_ended' });
        const [status, answer] = busy() ?? await create(signed, home, json);
        return send(res, status, answer);
      }
      const links = db.prepare(`select * from people_links where home = ? and ${ended} > ? order by created desc, rowid desc`).all(home, now() - KEEP_MS)
        .map((l) => ({ id: l.id, gate: l.gate, label: l.label, expires: l.expires_at, pressesLeft: l.presses - l.used, revoked: l.revoked_at != null }));
      return send(res, 200, { links });
    },

    /** A link's uses, newest first. */
    usesOf: (linkId) => db.prepare('select * from people_link_uses where link = ? order by at desc, rowid desc').all(linkId),
    /** A deleted person's links (people.onDelete, inside the deletion): the unexpired ones revoked; the links and their uses kept without the person. */
    forgetPerson: (person) => {
      db.prepare('delete from people_link_nonces where link in (select id from people_links where creator = ?)').run(person);
      // Used up ones too: a last press still with the hub gives its press back when no ON went out.
      db.prepare('update people_links set revoked_at = ? where creator = ? and revoked_at is null and expires_at > ?').run(now(), person, now());
      db.prepare('update people_link_uses set creator = null where creator = ?').run(person);
      db.prepare('update people_links set creator = null where creator = ?').run(person);
    },
    /** [person] no longer owns [home] (people.onOwnerLeft, inside the change): their unexpired links for it revoked. */
    forgetOwner: (person, home) => {
      db.prepare('delete from people_link_nonces where link in (select id from people_links where creator = ? and home = ?)').run(person, home);
      db.prepare('update people_links set revoked_at = ? where creator = ? and home = ? and revoked_at is null and expires_at > ?')
        .run(now(), person, home, now());
    },
    /** A deleted Home's links, their nonces and uses. */
    dropHome: (home) => {
      db.prepare('delete from people_link_nonces where link in (select id from people_links where home = ?)').run(home);
      db.prepare('delete from people_link_uses where home = ?').run(home);
      db.prepare('delete from people_links where home = ?').run(home);
    },
  };
}
