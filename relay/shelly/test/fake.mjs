// Stand-ins for what a Shelly gives its programs, and Bluetooth packets sealed as BTHome does (AES-CCM). Where the docs leave
// something open they do the less kind thing: the Shelly acts and answers only after the function that asked has ended, the
// program can be started again while the Shelly and its contact go on, and the last write can be lost with the power.
import fs from 'node:fs';
import vm from 'node:vm';
import crypto from 'node:crypto';

const ADDR = '54:48:e6:8f:80:a5', KEY = '231d39c1d7cc1ab1aee224cd096db932'; // the example of bthome.io/encryption
const nonce = (addr, info, c) => Buffer.concat([Buffer.from(addr.replaceAll(':', ''), 'hex'), Buffer.from('d2fc', 'hex'), Buffer.from([info]), c]);
export function seal(plainHex, counter, { key = KEY, addr = ADDR, info = 0x41 } = {}) {
  const c = Buffer.alloc(4);
  c.writeUInt32LE(counter);
  const e = crypto.createCipheriv('aes-128-ccm', Buffer.from(key, 'hex'), nonce(addr, info, c), { authTagLength: 4 });
  return Buffer.concat([Buffer.from([info]), e.update(Buffer.from(plainHex, 'hex')), e.final(), c, e.getAuthTag()]);
}
const hex = (n) => (n & 255).toString(16).padStart(2, '0');
/** One packet of single press [id]; of its status (battery). */
export const single = (id, counter, o) => seal(`00${hex(id)}01643a01`, counter, o);
export const status = (id, counter) => seal(`00${hex(id)}0164`, counter);

const BTHome = {
  parseData(d, addr, key) {
    const b = Buffer.from(d, 'latin1'), c = b.subarray(-8, -4);
    const o = crypto.createDecipheriv('aes-128-ccm', Buffer.from(key, 'hex'), nonce(addr, b[0], c), { authTagLength: 4 });
    o.setAuthTag(b.subarray(-4));
    let p;
    try { p = Buffer.concat([o.update(b.subarray(1, -8)), o.final()]); } catch { return null; }
    const v = [];
    for (let i = 0; i < p.length;) v.push({ objID: p[i++], val: p[i++] });
    return v;
  },
};
/** A program as the Shelly reads it: it has no hoisting (docs), so a function called before its own line fails here too. */
const source = (f) => fs.readFileSync(new URL('../src/' + f, import.meta.url), 'utf8').replace(/^function (\w+)\(/gm, 'var $1 = function $1(');
/** The Shelly's: an error on text that isn't valid (docs). Stricter here: on anything that isn't ASCII. */
const strict = { parse: JSON.parse, stringify: (x) => { const s = JSON.stringify(x); if (s && /[^\x20-\x7e]/.test(s)) throw new Error('not valid text'); return s; } };
/** Script.storage over a Map, at the running time now(). store.fails {k, how}: writes of k (or of all) fail, 'loud' (an error) or 'silent'. */
const storage = (store, now) => ({ storage: {
  getItem: (k) => store.get(k) ?? null,
  setItem: (k, v) => {
    if (store.fails && (store.fails.k ?? k) === k) { if (store.fails.how === 'loud') throw new Error('no space'); return; }
    if (typeof v !== 'string' || v.length > 1024 || k.length > 16) throw new Error('only strings of 1,024 bytes');
    store.log?.push({ k, was: store.get(k), t: now() }); store.set(k, v);
    if (store.size > 12) throw new Error('only 12');
  },
} });
/** The power goes at [t] (now() of the device), and what was written of [k] in the second before it doesn't last. */
export function lose(store, k, t) {
  for (const w of (store.log ?? []).filter((w) => w.k === k && t - w.t >= 0 && t - w.t < 1000).reverse()) if (w.was === undefined) store.delete(k); else store.set(k, w.was);
}

/** The first program on a Shelly started [t] ms ago.
 * [store] is what outlives a restart. [settled]: past the wait after a start. [told]: whether the Shelly tells of its
 * contact's change before or after it answers the command. [layers] 3: it opens the contact by itself after 1 s; 1: only the
 * program's OFF does. [drops]: says of each change of one of our own presses whether the Shelly forgets to tell it.
 * [lag]: the contact closes this many ms after the command was answered; 0: before.
 * [own]: the Shelly's own count of closings, {n, lasts}, kept by the caller through restarts; null: this model has none.
 * lasts false: it starts over with each start of the Shelly.
 * [book], kept by the caller too: closings, every real one {by, n, ms, id: the program's entry for it}; made, the entry of each
 * new store; sums, into which sums an entry went (more than one, if an old copy of the store came back). A closing already there when the program starts stands in it as a second one, as the program can't know. */
export function device({ STEP = false, sensor = 'closed', t = 1000, store = new Map(), setUp = true, settled = true, told = 'before', layers = 3, drops = () => false, lag = 0, own = null, book = { closings: [], made: [], sums: new Map() } } = {}) {
  const d = { t, sensor, store, book, sent: [], events: [], ons: 0, contact: false, broken: false, stuck: false, deaf: false, lag, cmds: 0, timers: new Map(), clock: null, who: {} };
  if (own && !own.lasts) own.n = 0;
  store.log = [];                      // what was written before this start has lasted
  let ctx = null, handle = 0, closedAt = 0, closer = {}, busy = false, jumped = 0;
  d.now = () => d.t - jumped;          // the same, but it never starts over
  const due = [], all = book.closings; // due: what the Shelly does once the program's function has ended
  const flush = () => { if (busy) return; busy = true; try { while (due.length) due.shift()(); } finally { busy = false; } };
  const later = (ms, f, its = false) => { d.timers.set(++handle, { at: d.t + ms, f, its }); return handle; };
  d.run = (s) => { const r = ctx ? vm.runInContext(s, ctx) : undefined; flush(); return r; };
  /** The contact changes (or can't), and the Shelly tells the program. */
  d.move = (on, source) => {
    if (d.contact === on || (d.stuck && !on)) return () => {};
    d.contact = on;
    if (on) { closedAt = d.t; closer = { ...d.who }; all.push(closer); if (own) own.n++; } else all.at(-1).ms = d.t - closedAt;
    const dropped = d.deaf || (closer.by !== 'other' && drops());
    if (dropped) all.at(-1).dropped = true;
    return () => { if (!dropped && ctx) { ctx.s = { component: 'switch:0', id: 0, delta: { id: 0, output: on, source } }; d.run('onContact(s)'); } };
  };
  /** The program makes an entry: for the closing going on, or (by the Shelly's own count) for those it wasn't told of. */
  const noted = (c) => {
    if (c.by === 'store') { book.made.push({ id: c.id }); return; }
    if (c.many !== undefined) { let k = c.many; for (const r of all) if (k && !r.id && !r.gone) { r.id = c.id; r.found = true; k--; } if (k) book.twice = (book.twice || 0) + k; return; }
    let r = all.at(-1);
    if (r.id) { r = { by: 'other', late: true }; all.push(r); closedAt = d.t; }
    if (d.t !== closedAt) r.late = true; // found while it was closed already
    if (r.lost && c.by === 'other') r.by = 'other'; // its entry went with the store (the caller says so), and it's still closed: nobody can know whose it is
    r.id = c.id;
  };
  const begin = () => {
    ctx = vm.createContext({
      STEP, JSON: strict, BTHome, BUTTON: { addr: ADDR, key: KEY }, bad: ['in_mode'], Script: storage(store, d.now), noted, summed: (a, b, s) => { for (const i of [a, b]) book.sums.set(i, [...(book.sums.get(i) || []), s]); },
      Timer: {
        set: (ms, repeat, f) => { if ([...d.timers.values()].filter((x) => x.its).length >= 5) throw new Error('only 5 timers'); return later(ms, f, true); },
        clear: (h) => d.timers.delete(h),
      },
      Shelly: {
        getUptimeMs: () => d.t,
        emitEvent: (name) => d.events.push(name),
        getComponentStatus: (type) => (type === 'sys' ? { unixtime: d.clock } : { output: d.contact, ...(own && { counts: { switch_on: own.n } }) }),
        call: (method, p, cb, u) => {
          const asked = ctx, who = d.who, broken = d.broken, set = method === 'Switch.Set' && !broken;
          if (set && p.on) d.cmds++;
          const move = () => {
            if (!set) return () => {};
            const was = d.contact, now = d.who;
            d.who = who; const tell = d.move(p.on, 'loopback'); d.who = now;
            if (p.on && !was) d.ons++;
            if (p.on && layers === 3) later(p.toggle_after * 1000, () => d.move(false, 'timer')());
            return tell;
          };
          const answer = () => { if (cb && ctx === asked) cb({}, broken ? -1 : 0, '', u); };
          if (set && p.on && d.lag) { due.push(answer); later(d.lag, () => move()()); }
          else due.push(() => { const tell = move(); if (told === 'before') tell(); answer(); if (told === 'after') tell(); });
        },
      },
      sensor: () => d.sensor, up: (k, b) => d.sent.push([k, JSON.parse(strict.stringify(b))]),
    });
    d.run(source('core.js') + source('packet.js') + source('closings.js')
      .replace('var add = function add(c) {', 'var add = function add(c) { noted(c);')
      .replace('var both = function both(', 'var both = function both(a, b) { var s = both0(a, b); summed(a.id, b.id, s.id); return s; };\nvar both0 = function both0('));
    d.run('setChecked(true)');
    if (setUp && !store.has('heard')) d.run('setUpButton()');
  };
  d.ask = (n) => { d.run(`onAsk(${JSON.stringify(n)})`); return d.sent.at(-1)?.[1]; };
  d.press = (n, pass) => { d.who = { by: 'app', n }; d.run(`onPress(${JSON.stringify(n)}, ${JSON.stringify(pass)})`); return d.sent.at(-1)?.[1]; };
  /** How often a packet (a Buffer) closed the contact (or will, after its lag). */
  d.hear = (b) => { const n = () => (d.lag ? d.cmds : d.ons), before = n(); d.who = { by: 'button' }; ctx.packet = b.toString('latin1'); d.run('onButton(packet)'); return n() - before; };
  /** Something else than our program closes the contact, for a second. */
  d.strange = (source = 'WS_in') => { d.who = { by: 'other' }; d.move(true, source)(); d.pass(1000); d.move(false, 'timer')(); };
  d.kept = () => JSON.parse(d.run('JSON.stringify(kept)'));
  /** A status: what it carries of the closings. */
  d.closings = () => JSON.parse(d.run('watch(); JSON.stringify(closings())'));
  d.ok = (m) => d.run(`onOk(${JSON.stringify(m)})`);
  /** Time passes; timers fire on the way. */
  d.pass = (ms) => {
    const end = d.t + ms;
    for (;;) {
      const next = [...d.timers].filter(([, x]) => x.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
      if (!next) break;
      d.timers.delete(next[0]); d.t = Math.max(d.t, next[1].at); next[1].f(); flush();
    }
    d.t = end;
  };
  /** The program stops, its timers with it. The Shelly and its contact go on. */
  d.stop = () => {
    if (d.run('isClosed')) all.findLast((r) => r.id).cut = true; // it won't see the end of that one
    for (const [h, x] of d.timers) if (x.its) d.timers.delete(h);
    ctx = null; due.length = 0;
  };
  d.start = begin;
  /** Its running time starts over; what it is waiting for goes on. */
  d.jump = (to) => { jumped += to - d.t; for (const x of d.timers.values()) x.at += to - d.t; closedAt += to - d.t; d.t = to; };
  begin();
  if (settled) d.pass(60000);
  return d;
}

/** An entry as the program makes them; what isn't one is not written down and not named. */
const shape = (c) => !!c && typeof c === 'object' && typeof c.id === 'string' && /^[\w-]{1,40}$/.test(c.id) &&
  (c.many !== undefined ? [c.many, c.odd].every((k) => Number.isInteger(k) && k >= 0 && k < 1e6) : ['app', 'button', 'other'].includes(c.by) && (c.ms === undefined || c.ms === null || c.ms >= 0));
/** What the server does with a status's closings: each is written down once, with its length once it has ended, and for each that
 * wasn't right one alert is opened. [knows]: the presses it has sent; null: not asked. [now]: its clock; with it, it takes 100 new
 * ones an hour at most. */
export function listener(knows = null, now = null) {
  const s = { rows: new Map(), alerts: new Map(), starts: 0, unstored: 0, settings: 0 };
  let taken = [];
  const full = () => { if (!now) return false; taken = taken.filter((t) => now() - t < 3600000); return taken.length >= 100 || !taken.push(now()); };
  const open = (r, odd) => { if (odd && !s.alerts.has(r.id)) s.alerts.set(r.id, odd); };
  s.hear = ({ starts, stored, closed, list: all }) => {
    const list = (Array.isArray(all) ? all : []).filter((c, i, a) => shape(c) && a.findIndex((b) => b?.id === c.id) === i);
    if (!Array.isArray(all) || list.length < all.length) s.settings++;
    s.starts = starts; if (!stored) s.unstored++;
    for (const r of s.rows.values()) if (r.many === undefined && r.ms === undefined && !list.some((c) => c.id === r.id)) { // it went on when we last heard of it:
      r.ms = null; r.unknown = true;                                        // it is in a sum by now, which says whether it was right, or
      if (!list.some((c) => c.many > 1)) open(r, 1);                        // it went with the power, and nobody saw its end
    }
    for (const c of list) {
      const had = s.rows.get(c.id);
      if (had && (had.many !== undefined || had.ms !== undefined)) continue; // it has this one, with its end
      if (!had && full()) continue;                                         // not written and not named: the program goes on adding them up
      s.rows.set(c.id, c);
      open(c, c.many !== undefined ? c.odd : +(c.by === 'other' || c.ms === null || c.ms > 2500 || (c.by === 'app' && knows !== null && !knows.includes(c.id))));
    }
    if (closed > 2500 && list.length) open(list.at(-1), 1);                 // it is closed right now, for too long
    return { got: list.filter((c) => s.rows.has(c.id) && (c.many !== undefined || c.ms !== undefined)).map((c) => c.id) }; // its answer: one that goes on comes again
  };
  return s;
}

/** A Shelly with the guard and a first program that behaves as [first] says: 'runs', 'stops' (each start ends at once) or 'crashes'.
 * [says]: its status says so of a program that crashed the Shelly. [loses]: what was written in the second before a restart goes. */
export function guarded({ first = 'runs', server = true, says = true, loses = false } = {}) {
  const g = { t: 0, total: 0, first, server, store: new Map(), boots: 0, starts: 0, running: true, enabled: true, crashed: false, log: [], crashes: [], safe: false };
  let ctx, crash = false, rebootAt = null;
  const answers = [], timers = []; // the Shelly answers a call after the function that made it has ended
  const boot = () => {
    if (loses) lose(g.store, 'tries', g.total);
    g.store.log = []; g.t = 0; g.running = g.enabled && !g.safe && g.first !== 'stops'; ctx = rebootAt = null; crash = false; answers.length = timers.length = 0;
    if (g.safe) return;
    ctx = vm.createContext({ OTHER: 1, JSON: strict, Script: storage(g.store, () => g.total), Timer: { set: (ms, repeat, f) => timers.push({ at: g.t + ms, f }) }, Shelly: { getUptimeMs: () => g.t, call } });
    vm.runInContext(source('guard.js'), ctx);
  };
  function call(method, p, cb) {
    if (method === 'Script.GetStatus') answers.push(() => cb({ id: 1, running: g.running, ...(g.crashed && says && { errors: ['crashed'] }) }, 0));
    if (method === 'Script.SetConfig') { g.enabled = p.config.enable; answers.push(() => cb({}, 0)); }
    if (method === 'Script.Start') { if (!g.enabled) return; g.starts++; g.crashed = false; g.log.push(['start', g.total]); if (g.first === 'runs') g.running = true; if (g.first === 'crashes') crash = true; }
    if (method === 'Shelly.Reboot') { g.boots++; g.log.push(['restart', g.total]); rebootAt = g.t + Math.max(500, p.delay_ms ?? 1000); }
  }
  boot();
  /** The first program crashes the Shelly, which switches that program off. After crashes in a row it starts in its Safe Mode:
   * no program is started until its power is cut. The docs don't say how many it takes; here two within ten minutes. */
  g.fall = () => {
    g.enabled = false; g.crashed = true; g.crashes = [...g.crashes, g.total].filter((at) => g.total - at < 600000);
    if (g.crashes.length >= 2) g.safe = true;
    boot();
  };
  g.cut = () => { g.safe = false; g.crashes = []; boot(); };
  g.pass = (ms) => {
    for (let i = 0; i < ms; i += 5000) {
      g.t += 5000; g.total += 5000;
      if (!ctx) continue;
      for (const x of timers.splice(0)) if (x.at <= g.t) x.f(); else timers.push(x);
      if (g.t % 30000 === 0) {
        if (g.running && g.server && g.t % 60000 === 0) vm.runInContext("onEvent({ info: { event: 'zg_ok' } })", ctx);
        vm.runInContext('lookAfter(); lookAtLink()', ctx);
      }
      while (answers.length && !crash) answers.shift()();
      if (crash) g.fall(); else if (rebootAt !== null && g.t >= rebootAt) boot();
    }
  };
  return g;
}
