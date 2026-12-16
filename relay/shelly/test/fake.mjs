// The stand-in for a Shelly (../fake/shelly.mjs) as the cases and the random days use it: the programs as they are built, driven
// through their real ways in (a message, a packet on the air, a change the Shelly tells, a timer).
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { build, readBox } from '../build.mjs';
import { settings } from '../install.mjs';
import { shelly, flash, script, lose } from '../fake/shelly.mjs';
import { ADDR, KEY, seal, single, status } from '../fake/bthome.mjs';
export { lose, seal, single, status, ADDR, KEY };

export const ID = '0123456789abcdef';
export const DOWN = `zg/${ID}/down/`, UP = `zg/${ID}/up/`;
/** A gate with a button and a wired sensor, unless it says something else. */
export const box = (o = {}) => ({ id: ID, step: false, sensor: 'wired', button: { addr: ADDR, key: KEY }, ...o });
const broken = process.env.BROKEN ? JSON.parse(fs.readFileSync(process.env.BROKEN, 'utf8')) : null; // {file, text}: a fault that break.mjs puts in
const read = broken && ((f) => (f === broken.file ? broken.text : fs.readFileSync(new URL(`../src/${f}`, import.meta.url), 'utf8')));
const built = new Map();
/** Its two programs, as they are built. With what tells the stand-in of each entry of the list: noted and summed. */
export function programs(o = {}) {
  const b = box(o), key = JSON.stringify(b);
  if (!built.has(key)) {
    const { press, guard } = build(b, read ?? undefined), add = press.short('add'), both = press.short('both');
    const code = press.code.replace(`\nfunction ${add}(c){`, `\nfunction ${add}(c){noted(c);`)
      .replace(`\nfunction ${both}(a,b){`, `\nfunction ${both}(a,b){let s=${both}0(a,b);summed(a.id,b.id,s.id);return s}\nfunction ${both}0(a,b){`);
    assert.equal(code.split(/noted\(c\)|summed\(a\.id/).length, 3);
    built.set(key, { b: readBox(b), press: { code, short: press.short }, guard });
  }
  return built.get(key);
}
/** What outlives a restart, with the plan's settings and a password, and the two programs on it. */
export function ready(o = {}, store = new Map()) {
  const p = programs(o), kept = flash(), s = shelly({ kept });
  const { methods } = s.rpc('Shelly.ListMethods');
  for (const [method, params] of settings(p.b)) if (methods.includes(method)) s.rpc(method, params);
  kept.auth = { user: 'admin' };
  kept.scripts.set(1, script(1, 'press', p.press.code, true, store)); kept.scripts.set(2, script(2, 'guard', p.guard.code));
  return kept;
}
/** Every stand-in made since the last look: none may have done what a program shouldn't (run.mjs looks after each case). */
export const made = [];
export function clean() {
  for (const { s, d } of made.splice(0)) {
    assert.deepEqual(s.faults, [], 'what a program must not do');
    if (!d?.stops) assert.deepEqual(s.uncaught, [], 'an error that nobody caught');
    if (d && !d.errs) assert.deepEqual([...d.errors, d.run && s.running.has(1) ? d.run('err') : null], [null], 'an error that the program caught');
  }
}

/** The first program on a Shelly started [t] ms ago; in the guard's place something that only runs.
 * [store] is what outlives a restart. [settled]: past the wait after a start. [layers] 3: the contact opens by itself after 1 s;
 * 2: only by auto_off, after 2 s; 1: only by the program's OFF.
 * [book], kept by the caller through restarts: closings, every real one {by, n, ms, id: the program's entry for it}; made, the
 * entry of each new store; sums, into which sums an entry went (more than one, if an old copy of the store came back). A closing
 * already there when the program starts stands in it as a second one, as the program can't know.
 * The rest goes to the stand-in as it is. */
export function device({ STEP = false, sensor = 'closed', t = 1000, store = new Map(), setUp = true, settled = true, layers = 3, book = { closings: [], made: [], sums: new Map() }, with: parts = {}, ...o } = {}) {
  const all = book.closings, p = programs({ step: STEP, ...parts }), kept = ready({ step: STEP, ...parts }, store);
  kept.scripts.get(2).code = '';
  const d = { store, book, sent: [], alive: null, statuses: 0, errors: [], kept: null };
  /** The program makes an entry: for the closing going on, or (by the Shelly's own count) for those it wasn't told of. */
  const noted = (c) => {
    if (c.by === 'store') { book.made.push({ id: c.id }); return; }
    if (c.many !== undefined) { let k = c.many; for (const r of all) if (k && !r.id && !r.gone) { r.id = c.id; r.found = true; k--; } if (k) book.twice = (book.twice || 0) + k; return; }
    let r = all.at(-1);
    if (r.id) { r = { by: 'other', late: true }; s.split(r); }
    if (s.closedFor()) r.late = true;  // found while it was closed already
    if (r.lost && c.by === 'other') r.by = 'other'; // its entry went with the store (the caller says so), and it's still closed: nobody can know whose it is
    r.id = c.id;
  };
  const hooks = { 1: { noted, summed: (a, b, sum) => { for (const i of [a, b]) book.sums.set(i, [...(book.sums.get(i) || []), sum]); } } };
  const out = (topic, text) => {
    const what = topic.slice(UP.length), m = JSON.parse(text);
    if (what !== 'alive') { // a pass or why there is none; a press that closed the contact or why not; with the number it answers
      assert.ok(typeof m.n === 'string' && (what === 'pass' ? ('pass' in m) !== ('bad' in m) : what === 'done' && ('ok' in m) !== ('why' in m)), text);
      d.sent.push([what, m]); return;
    }
    d.alive = m; d.statuses++; if (m.err !== null) d.errors.push(m.err); d.heard?.(m);
  };
  if (setUp && !store.has('heard')) store.set('heard', '{"n":-1,"at":-1,"id":-1}');
  let s = null;
  const wire = { closed: true, open: false, unknown: null };
  s = shelly({ kept, up: t, log: all, hooks, out, toggles: layers === 3, autoOff: layers >= 2, hold: true, ...o });
  s.sensor = wire[sensor];
  d.s = s; made.push({ s, d });
  Object.defineProperties(d, {
    t: { get: () => s.up(), set: (v) => s.clock.skip(v - s.up()) }, contact: { get: () => s.contact, set: (v) => { assert.equal(v, false); s.halt(); } },
    sensor: { get: () => Object.keys(wire).find((k) => wire[k] === s.sensor), set: (v) => { if (wire[v] !== s.sensor) s.wire(wire[v]); } },
    ons: { get: () => s.ons }, events: { get: () => s.events.map(([name]) => name) }, clock: { get: () => s.unixtime, set: (v) => { s.unixtime = v; } }, who: { get: () => s.who, set: (v) => { s.who = v; } },
    ...Object.fromEntries(['broken', 'stuck', 'deaf'].map((k) => [k, { get: () => s[k], set: (v) => { s[k] = v; } }])),
  });
  d.now = s.now; d.jump = s.jump; d.lag = s.lag;
  /** A piece of code inside the program, with the names of the sources. */
  d.run = (code) => s.run(p.press.short(code));
  const send = (what, m) => s.message(DOWN + what, typeof m === 'string' ? m : Buffer.from(JSON.stringify(m)).toString('latin1'));
  d.send = send;
  d.ask = (n) => { send('ask', { n }); return d.sent.at(-1)?.[1]; };
  d.press = (n, pass) => { s.who = { by: 'app', n }; send('press', { n, pass }); return d.sent.at(-1)?.[1]; };
  /** How often a packet (a Buffer) closed the contact (or will, after its lag). */
  d.hear = (b, addr = ADDR) => { const n = () => (s.lag ? s.commands : s.ons), before = n(); s.who = { by: 'button' }; s.radio(addr, b); return n() - before; };
  d.move = (on, source) => s.move(on, source);
  /** Something else than our program closes the contact, for a second. */
  d.strange = (...a) => { s.who = { by: 'other' }; s.move(true, a.length ? a[0] : 'WS_in')(); d.pass(1000); s.move(false, 'timer')(); };
  d.kept = () => JSON.parse(d.run('JSON.stringify(kept)'));
  /** A status, now. */
  d.closings = () => { d.run('status()'); return d.alive; };
  d.ok = (m) => send('ok', m);
  /** A setting goes wrong, or is right again, and the program reads them. */
  d.settings = (right) => { kept.config['switch:0'].in_mode = right ? 'detached' : 'follow'; d.run('readSettings()'); };
  d.pass = (ms) => s.clock.pass(ms);
  /** The program stops, its timers with it. The Shelly and its contact go on. */
  d.stop = () => {
    if (d.run('isClosed')) all.findLast((r) => r.id).cut = true; // it won't see the end of that one
    s.stop(1);
  };
  d.start = () => s.start(1);
  s.boot({ up: t });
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

/** A Shelly with both programs, and a server that answers each status while [server]. [first]: 'runs' is the real first program;
 * 'stops' ends at each start, 'crashes' takes the Shelly down at each start. [says]: its status says so of a program that crashed
 * the Shelly. [loses]: what was written in the second before a restart goes. */
export function guarded({ first = 'runs', server = true, loses = false, ...o } = {}) {
  const kept = ready(), real = kept.scripts.get(1).code, codes = { runs: real, stops: "throw new Error('stops');", crashes: 'crash();' };
  const g = { server, stops: true, errors: [], errs: true };
  const out = (topic, text) => { if (g.server && topic === `${UP}alive`) s.clock.at(50, () => s.message(`${DOWN}ok`, JSON.stringify({ button: true, got: JSON.parse(text).list.filter((c) => c.ms !== undefined || c.many !== undefined).map((c) => c.id) }))); };
  const s = shelly({ kept, up: 0, hold: true, hooks: { 1: { noted: () => {}, summed: () => {} } }, out, ...o });
  if (loses) s.loses = () => ({ loses: [[2, 'tries']] });
  g.s = s; made.push({ s, d: g });
  Object.defineProperties(g, {
    first: { get: () => Object.keys(codes).find((k) => codes[k] === kept.scripts.get(1).code), set: (v) => { kept.scripts.get(1).code = codes[v]; } },
    running: { get: () => s.running.has(1), set: (v) => { assert.equal(v, false); s.stop(1); } },
    enabled: { get: () => kept.scripts.get(1).enable }, safe: { get: () => s.safe }, store: { get: () => kept.scripts.get(2).store },
    starts: { get: () => g.started.length }, boots: { get: () => s.askedAt.length }, restarted: { get: () => s.askedAt },
    started: { get: () => (s.starts ?? []).filter((x) => x.id === 1).map((x) => x.t) }, // when the guard started the first program
  });
  g.fall = () => s.crash(1);
  g.cut = () => s.cut();
  g.pass = (ms) => s.clock.pass(ms);
  s.boot();
  g.first = first;                     // from its next start on
  return g;
}
