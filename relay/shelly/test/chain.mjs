// node relay/shelly/test/chain.mjs [seed] [rounds] : the whole way of a press. The server's own part (../../verifier/box.mjs), the first
// program as it is built, and between them a mobile link that is slow, freezes in one direction or both, breaks and comes back; a
// server that restarts in the middle, or is held up by its database; people who lose their right meanwhile; a contact that follows
// late, or not at all. First the cases, one by one, then random days.
// Checked against the real contact, in real time:
// - one tap closes it once at most, and never later than 8 s after the ask (and the contact's own half second);
// - after any answer but ok that tap can't close it any more; after offline, late, busy, may_be_open, limit or refused it never did;
//   ok means it did;
// - on a step-by-step gate only while the sensor reads closed; never within 3 s (60 s there) of another; 12 an hour and 60 a day;
// - someone whose right was gone when the pass came doesn't open it;
// - in the end the server's list has each closing once, and an alert for each that wasn't right and no other.
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { createBoxes } from '../../verifier/box.mjs';
import { handTime, shelly } from '../fake/shelly.mjs';
import { ADDR, DOWN, ID, UP, ready, single } from './fake.mjs';

/** A link that keeps the order of what it carries, each way for itself, as one TCP connection does. */
function link(clock, { delay = () => 80 } = {}) {
  const ways = { down: { q: [], until: 0, last: 0 }, up: { q: [], until: 0, last: 0 } }, l = { open: true, carried: 0 };
  const pump = (w) => { while (w.q.length && w.q[0].due <= clock.now() && w.until <= clock.now()) { const { f } = w.q.shift(); l.carried++; f(); } if (w.q.length) clock.at(Math.max(1, Math.max(w.q[0].due, w.until) - clock.now()), () => pump(w)); };
  l.carry = (way, f) => { if (!l.open) return; const w = ways[way], due = Math.max(w.last, clock.now() + delay()); w.last = due; w.q.push({ due, f }); if (w.q.length === 1) clock.at(Math.max(0, due - clock.now()), () => pump(w)); };
  /** Nothing gets through for [ms]; what was sent meanwhile comes after it. */
  l.freeze = (ms, ...which) => { for (const k of which.length ? which : ['down', 'up']) ways[k].until = Math.max(ways[k].until, clock.now() + ms); };
  /** It breaks: what is on its way is gone. */
  l.cut = () => { l.open = false; for (const w of Object.values(ways)) { w.q = []; w.until = 0; w.last = 0; } };
  return l;
}

/** A gate with no hub, its server and the link. [limits]: none an hour or a day when null. */
function gate({ STEP = false, sensor = 'closed', limits = null, delay, held = () => 0, clock = handTime(1e12), button = undefined, ...o } = {}) {
  const db = new DatabaseSync(':memory:'), real = [], store = new Map(), taps = [], g = { db, real, taps, clock, problems: [] };
  const l = link(clock, { delay }), wire = { closed: true, open: false, unknown: null };
  const s = shelly({ kept: ready({ step: STEP, ...(button === null && { button: null }) }, store), log: real, clock, up: 1000, hooks: { 1: { noted: () => {}, summed: () => {} } }, out: (topic, text) => l.carry('up', () => toServer(topic, text)), ...o });
  s.sensor = wire[sensor];
  s.rpc('Script.Eval', { id: 1, code: 'setUpButton()' });
  const toShelly = (topic, text) => { const m = JSON.parse(text); g.before?.(topic, m); s.who = topic === `${DOWN}press` ? { by: 'app', n: m.n, at: clock.now(), sensor: s.sensor } : { by: 'other' }; s.message(topic, text); s.who = { by: 'other' }; };
  function toServer(topic, text, retain = false) { const ms = held(); if (ms) clock.skip(ms); g.read?.(topic, JSON.parse(text)); boxes.up(topic, Buffer.from(text), { retain }); }
  const make = () => {
    const mine = {}; g.life = mine;
    return createBoxes(db, { clock: { now: clock.now, mono: clock.now, at: (ms, f) => clock.at(ms, () => { if (g.life === mine) f(); }), drop: clock.drop }, limits: limits ?? { hour: Infinity, day: Infinity }, log: (e) => g.problems.push(e),
      send: (id, what, m) => { assert.equal(g.life, mine); assert.equal(id, ID); const text = JSON.stringify(m); if (what === 'ask') g.asked = m.n; g.sent?.(what, m); l.carry('down', () => toShelly(`${DOWN}${what}`, text)); return true; } });
  };
  let boxes = make();
  boxes.add({ id: ID, name: 'a gate', step: STEP, sensor: 'wired', button: button !== null });
  boxes.line(true); toServer(`zg/${ID}/online`, 'true', true);
  Object.assign(g, {
    s, l,
    pass: (ms) => clock.pass(ms),
    /** Someone taps. The tap: {at, n, answer, answeredAt}. */
    tap(allowed = () => true) {
      const t = { at: clock.now(), n: null, answer: null }; taps.push(t); g.asked = null;
      boxes.press(ID, { person: 'someone', allowed }, (a) => { assert.equal(t.answer, null, 'one answer'); t.answer = a; t.answeredAt = clock.now(); }); t.n = g.asked; return t;
    },
    restartServer(ms) { for (const t of taps) if (!t.answer) t.gone = true; boxes = make(); clock.pass(ms); boxes.line(true); toServer(`zg/${ID}/online`, s.online ? 'true' : 'false', true); },
    /** The link breaks; the broker says so; it comes back after [ms]. */
    broken(ms, f = () => clock.pass(ms)) { l.cut(); s.disconnect(); toServer(`zg/${ID}/online`, 'false'); f(); l.open = true; s.connect(); toServer(`zg/${ID}/online`, 'true'); },
    wire: (v) => { if (wire[v] !== s.sensor) s.wire(wire[v]); },
  });
  Object.defineProperty(g, 'boxes', { get: () => boxes }); // after a restart another one
  s.clock.pass(2000); s.message(`${DOWN}ok`, '{}'); s.clock.pass(60000);
  return g;
}

/** The rules at the top, for everything that happened so far. */
function rules(g, { STEP = false, lag = 500, waits = true, limits = null } = {}) {
  const wait = STEP ? 60000 : 3000, mine = g.real.filter((r) => r.by === 'app');
  for (const t of g.taps) {
    const closed = t.n ? mine.filter((r) => r.n === t.n) : [];
    assert.ok(closed.length <= 1, 'one tap, one closing');
    for (const r of closed) { assert.ok(r.at - t.at <= 8000, `closed ${r.at - t.at} ms after the ask`); assert.ok(!STEP || r.sensor === true, 'the sensor read closed'); if (t.answeredAt !== undefined) assert.ok(r.at <= t.answeredAt + lag, 'nothing after the answer'); }
    if (!t.answer) continue;
    if (t.answer.ok) assert.equal(closed.length, 1, 'ok means closed'); else if (t.answer.why !== 'not_pressed') assert.equal(closed.length, 0, `it closed, and the answer was ${JSON.stringify(t.answer)}`);
    if (t.answer.why === 'may_be_open') assert.ok(STEP, 'only a step-by-step gate may be open');
  }
  for (const r of mine) assert.ok(g.taps.some((t) => t.n === r.n), 'a press that nobody made');
  if (waits) for (const [i, r] of g.real.entries()) if (i && r.by === 'app') assert.ok(r.at - (g.real[i - 1].at ?? 0) >= wait, 'too soon');
  if (limits) for (const r of mine) for (const [ms, most] of [[3600000, limits.hour], [86400000, limits.day]]) assert.ok(mine.filter((x) => x.at > r.at - ms && x.at <= r.at).length <= most, `more than ${most}`);
}

let n = 0;
const only = process.argv[2] && Number.isNaN(+process.argv[2]) ? process.argv[2] : null;
const ok = (name, f) => { if (only && !name.includes(only)) return; f(); n++; console.log('ok', name); };
const S = 1000, M = 60 * S, H = 60 * M;
const quiet = (g) => { g.pass(3 * M); assert.deepEqual(g.problems, []); assert.deepEqual(g.s.faults, []); assert.deepEqual(g.s.uncaught, []); const open = g.boxes.alerts().filter((a) => !(a.kind === 'closing' && /new one/.test(a.text)) && !(a.kind === 'settings' && /button/.test(a.text))); return open.map((a) => a.kind); };

ok('a good link: a pass, the press, and its contact is seen closed', () => {
  const g = gate(), t = g.tap(); g.pass(400); assert.deepEqual(t.answer, { ok: true }); assert.equal(t.answeredAt - t.at, 320); assert.equal(g.real.length, 1); g.pass(M); rules(g); const [p] = g.boxes.presses(ID); assert.deepEqual([p.why, p.passed, p.took, p.person], ['ok', 160, 320, 'someone']); assert.deepEqual(quiet(g), []);
  const [c] = g.boxes.closings(ID); assert.deepEqual([c.id, c.by, c.ms, c.going], [t.n, 'app', 1000, 0]);
});
for (const [where, way] of [['before the ask', ['down', 'up']], ['on the way of the ask', ['down']], ['on the way of the pass', ['up']], ['on the way of the press', ['down']], ['on the way of the answer', ['up']]]) {
  ok(`frozen for 5 to 60 s ${where}: never later than 8 s, and the answer is the last word`, () => {
    for (const ms of [2500, 5000, 5500, 8000, 10000, 25000, 40000, 60000]) for (const STEP of [false, true]) {
      const g = gate({ STEP }), freeze = () => g.l.freeze(ms, ...way); let t = null;
      if (where === 'on the way of the press') g.sent = (what) => { if (what === 'press') freeze(); };
      else if (where === 'on the way of the answer') g.before = (topic) => { if (topic === `${DOWN}press`) freeze(); };
      else if (where === 'on the way of the pass') g.before = (topic) => { if (topic === `${DOWN}ask`) freeze(); };
      else freeze();
      t = g.tap(); g.pass(20 * S); assert.ok(t.answer, 'an answer in any case'); assert.ok(t.answeredAt - t.at <= 8500); g.pass(2 * M); rules(g, { STEP });
      const closed = g.real.length, late = ms > (where === 'on the way of the press' ? 4900 : 2900);
      if (where === 'on the way of the answer') { assert.equal(closed, 1); assert.deepEqual(t.answer, ms <= 8000 ? { ok: true } : { why: 'not_pressed' }); } else if (late) { assert.equal(closed, 0, `${where} ${ms}`); assert.deepEqual(t.answer, { why: where === 'on the way of the press' ? (ms <= 8000 ? 'late' : 'not_pressed') : 'offline' }); } else assert.deepEqual([closed, t.answer], [1, { ok: true }]);
      assert.deepEqual(quiet(g), []); g.sent = g.before = null; const again = g.tap(); g.pass(M); assert.deepEqual(again.answer, { ok: true }, 'the next tap is a new one'); rules(g, { STEP });
    }
  });
}
ok('the link breaks at any moment of it, for a second or for minutes', () => {
  for (const at of [10, 80, 100, 170, 250, 330, 1000]) for (const ms of [1000, 20000, 200000]) { const g = gate(), t = g.tap(); g.pass(at); g.broken(ms); g.pass(20 * S); assert.ok(t.answer); rules(g); g.pass(M); rules(g); assert.equal(g.real.length, at > 240 ? 1 : 0); assert.deepEqual(quiet(g), []); }
});
ok('the server restarts at any moment of it: never a second closing, and the press counts', () => {
  for (const at of [0, 10, 90, 170, 250, 330]) { const g = gate({ limits: { hour: 1, day: 60 } }), t = g.tap(); g.pass(at); g.restartServer(2000); g.pass(20 * S); rules(g); const sent = at >= 160; assert.equal(g.real.length, sent ? 1 : 0); assert.equal(t.answer, at >= 320 ? t.answer : null); g.pass(2 * M); const b = g.tap(); g.pass(20 * S); assert.deepEqual(b.answer, sent ? { why: 'limit' } : { ok: true }, String(at)); rules(g); if (sent) assert.equal(g.boxes.presses(ID)[0].why, 'ok', 'its answer came to the new one'); }
});
ok('our own database holds everything up: a pass that is read after 3 s is nothing', () => {
  for (const [ms, closes] of [[0, true], [2000, true], [2800, true], [2900, false], [5000, false]]) { let hold = 0; const g = gate({ held: () => { const x = hold; hold = 0; return x; } }); g.read = null; const t = g.tap(); hold = ms; g.pass(20 * S); assert.equal(g.real.length, closes ? 1 : 0, String(ms)); assert.deepEqual(t.answer, closes ? { ok: true } : { why: 'offline' }); rules(g); }
});
ok('held up while it asks whether the person may still: the Shelly refuses a pass that has become too old', () => {
  for (const [ms, closes] of [[2000, true], [4700, true], [4900, false], [9000, false]]) { const g = gate(), t = g.tap(() => { g.clock.skip(ms); return true; }); g.pass(30 * S); assert.equal(g.real.length, closes ? 1 : 0, String(ms)); rules(g); assert.ok(t.answer); }
});
ok('someone whose right goes while the Shelly is asked, or can\'t be looked up: nothing is sent', () => {
  for (const [allowed, want] of [[() => false, { gone: false }], [() => 'revoked', { gone: 'revoked' }], [() => { throw new Error('busy'); }, { why: 'offline' }]]) { const g = gate(), sent = []; g.sent = (what) => sent.push(what); const t = g.tap(allowed); g.pass(20 * S); assert.deepEqual(t.answer, want); assert.equal(g.real.length, 0); assert.deepEqual(sent.filter((x) => x !== 'ok'), ['ask']); assert.equal(g.boxes.presses(ID).length, 0); g.pass(5 * S); const again = g.tap(); g.pass(S); assert.deepEqual(again.answer, { ok: true }); }
});
ok('the sensor of a step-by-step gate opens between the pass and the press: the Shelly looks again', () => { const g = gate({ STEP: true }); g.sent = (what) => { if (what === 'press') g.wire('open'); }; const t = g.tap(); g.pass(20 * S); assert.deepEqual(t.answer, { why: 'may_be_open' }); assert.equal(g.real.length, 0); rules(g, { STEP: true }); });
ok('a contact that doesn\'t move, or only after half a second: couldn\'t confirm, and what comes late is told', () => {
  for (const [change, closings] of [[(s) => { s.broken = true; }, 0], [(s) => { s.lag = 700; }, 1]]) { const g = gate(); change(g.s); const t = g.tap(); g.pass(20 * S); assert.deepEqual(t.answer, { why: 'not_pressed' }); assert.equal(g.real.length, closings); assert.deepEqual(quiet(g), closings ? ['closing'] : []); }
});
ok('the Shelly restarts between the pass and the press: the pass from before is nothing', () => { const g = gate(); g.sent = (what) => { if (what === 'press') { g.s.reboot(); g.s.connect(); } }; const t = g.tap(); g.pass(20 * S); assert.equal(g.real.length, 0); assert.deepEqual(t.answer, { why: 'late' }); rules(g); });

if (only) process.exit(0);
// ---- random days
let x = Number(process.argv[2] || 1) | 0; // mulberry32
const rnd = () => { x = (x + 0x6d2b79f5) | 0; let t = Math.imul(x ^ (x >>> 15), 1 | x); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const pick = (a) => a[Math.floor(rnd() * a.length)], count = { taps: 0, app: 0, button: 0, other: 0, freezes: 0, cuts: 0, servers: 0, shellys: 0, held: 0 }, answers = {};
for (let round = 0; round < Number(process.argv[3] || 60); round++) {
  const STEP = rnd() < 0.4, limits = rnd() < 0.5 ? { hour: 12, day: 60 } : null, slow = pick([60, 300, 900]), lag = pick([0, 0, 30, 400]);
  const hold = pick([0, 0, 0.02]), allowedNow = { yes: true };
  const g = gate({ STEP, limits, lag, told: pick(['before', 'after']), second: pick(['adds', 'replaces', 'refuses']), keeps: rnd() < 0.5, twice: rnd() < 0.3, frees: pick(['before', 'after']), delay: () => 20 + Math.floor(rnd() * rnd() * 4 * slow), held: () => { if (rnd() >= hold) return 0; count.held++; return Math.floor(rnd() * 2600); } });
  let number = 0, id = 0;
  for (let step = 0; step < 150; step++) {
    g.pass(pick([0, 30, 100, 400, 1500, 3000, 3100, 5000, 9000, 60000, 61000, 200000, 900000]));
    const what = rnd();
    if (rnd() < 0.2) g.wire(pick(['closed', 'closed', 'open', 'unknown']));
    if (what < 0.55) {
      count.taps++; const right = rnd() < 0.9, t = g.tap(() => { if (rnd() < 0.05) g.clock.skip(Math.floor(rnd() * 6000)); return right || 'revoked'; }); t.right = right;
      if (rnd() < 0.4) { g.pass(pick([0, 40, 90, 150, 200, 300, 600])); const k = rnd(); if (k < 0.5) { count.freezes++; g.l.freeze(pick([1000, 2500, 3000, 4500, 5500, 8000, 20000, 60000]), ...pick([['down'], ['up'], ['down', 'up']])); } else if (k < 0.7) { count.cuts++; g.broken(pick([100, 5000, 100000])); } else if (k < 0.85) { count.servers++; g.restartServer(pick([500, 3000])); } else if (k < 0.95) { count.shellys++; g.s.disconnect(); g.l.cut(); g.s.reboot(); g.pass(pick([1000, 4000])); g.l.open = true; g.s.connect(); } }
    } else if (what < 0.65) { number += 1 + Math.floor(rnd() * 5); id = (id + 1) & 255; const before = g.s.ons; g.s.who = { by: 'button', at: g.clock.now() }; g.s.radio(ADDR, single(id, number)); g.s.who = { by: 'other' }; if (g.s.ons > before) count.button++; }
    else if (what < 0.68) { // not within half a second of a press's command: then nobody can tell the two apart
      g.pass(70 * S);
      if (!g.s.contact) { count.other++; g.s.who = { by: 'other', at: g.clock.now() }; g.s.move(true, 'HTTP_in')(); g.pass(1000); g.s.move(false, 'timer')(); g.s.who = { by: 'other' }; }
    }
    else if (what < 0.72) { count.freezes++; g.l.freeze(pick([1000, 5000, 30000, 90000])); }
    else if (what < 0.75) { count.cuts++; g.broken(pick([1000, 60000, 400000])); }
    else if (what < 0.77) { count.servers++; g.restartServer(pick([500, 3000, 200000])); }
  }
  g.wire('closed'); g.pass(10 * M); // the link is fine again for a while: everything is told
  rules(g, { STEP, limits, waits: false });
  const wait = STEP ? 60000 : 3000;
  for (const [i, r] of g.real.entries()) if (i && r.by === 'app') assert.ok(r.at - g.real[i - 1].at >= wait - lag, `too soon: ${r.at - g.real[i - 1].at}`);
  for (const t of g.taps) { const k = t.answer ? (t.answer.ok ? 'ok' : t.answer.why ?? 'gone') : 'no answer (the server restarted)'; answers[k] = (answers[k] ?? 0) + 1; assert.ok(t.answer || t.gone, 'an answer'); if (!t.right) assert.ok(!g.real.some((r) => r.n === t.n), 'its right was gone'); }
  count.app += g.real.filter((r) => r.by === 'app').length;
  // The list: each real closing once, or in a sum.
  const rows = g.boxes.closings(ID), mine = rows.filter((r) => r.by === 'app'), sums = rows.filter((r) => r.many > 0).reduce((a, r) => a + r.many, 0);
  for (const r of mine) assert.ok(g.real.some((c) => c.n === r.id), 'a closing that wasn\'t'); assert.ok(g.real.length >= rows.filter((r) => r.many === null).length); assert.ok(sums + rows.filter((r) => r.many === null).length >= g.real.length - g.s.restarts * 2, 'a closing that nobody was told of');
  for (const a of g.boxes.alerts().filter((a) => a.kind === 'closing')) { const r = rows.find((c) => c.id === a.closing); assert.ok(r.by !== 'app' || r.ms === null || r.ms > 2500 || g.s.restarts, `an alert for one that was right: ${JSON.stringify([a, r])}`); }
  assert.deepEqual(g.problems, []); assert.deepEqual(g.s.faults, []); assert.deepEqual(g.s.uncaught, []);
}
console.log(`${n} cases pass`);
console.log(`${count.taps} taps: ${Object.entries(answers).map(([k, v]) => `${v} ${k}`).join(', ')}. ${count.app} closings by the app, ${count.button} by the button, ${count.other} by something else; ${count.freezes} times frozen, ${count.cuts} broken, ${count.servers} restarts of the server, ${count.shellys} of the Shelly, ${count.held} times held up. No rule broken.`);
