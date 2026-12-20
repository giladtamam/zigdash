// A gate with no hub, the server's part (box.mjs), by a clock moved by hand: the limits, what is told of the gate, the alerts, and what
// comes of messages that aren't right. The whole way of a press, with the Shelly's real program on a link that freezes, is in
// ../../shelly/test/chain.mjs; the list of closings on random days in ../../shelly/test/fuzz.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { createBoxes, DONE_MS, FRESH_MS, HEAT, LIMITS, PASS_MS } from '../box.mjs';
import { createPress } from '../press.mjs';
import { createGates } from '../gates.mjs';
import { handTime } from '../../shelly/fake/shelly.mjs';

const ID = '0123456789abcdef', OTHER = 'fedcba9876543210', S = 1000, M = 60 * S, H = 60 * M, DAY = 24 * H;

/** A gate that is on, in the Shelly's place whatever a test sends. */
function gate({ step = false, sensor = 'wired', button = true, limits, on = true, db = new DatabaseSync(':memory:') } = {}) {
  const clock = handTime(1.7e12), g = { clock, db, sent: [], logged: [], buttons: [], out: true, starts: 1, number: 0 };
  g.make = () => { g.boxes = createBoxes(db, { clock: { ...clock, mono: clock.now }, limits, log: (e) => g.logged.push(e), onButton: (p) => g.buttons.push(p), send: (id, what, m) => { if (g.out) g.sent.push([id, what, m]); return g.out; } }); g.boxes.line(true); };
  g.make();
  g.boxes.add({ id: ID, name: 'Our gate', step, sensor, button });
  g.up = (what, m, o = {}) => { g.boxes.up(`zg/${o.id ?? ID}/up/${what}`, Buffer.from(typeof m === 'string' ? m : JSON.stringify(m)), o); return g.sent.at(-1)?.[2]; };
  g.online = (v, o) => g.boxes.up(`zg/${ID}/online`, Buffer.from(String(v)), { retain: true, ...o });
  g.alive = (m = {}) => g.up('alive', { v: 1, step, fw: '2.2.1', up: clock.now() % 1e9, from: 900, starts: g.starts, guard: true, err: null, sensor: 'closed', batteries: {}, button: true, bad: [], stored: true, closed: 0, tC: 40, rssi: -60, mem: 9000, list: [], ...m });
  g.pass = (ms) => { for (let left = ms; left > 0; left -= M) { clock.pass(Math.min(left, M)); if (on) g.alive(); } g.sent = g.sent.filter(([, what]) => what !== 'ok'); };
  /** A tap; [reply]: what the Shelly answers the ask with, and [done] the press. */
  g.tap = ({ reply = { pass: '5-1', sensor: 'closed' }, done = { ok: true }, allowed } = {}) => {
    const before = g.sent.length, t = { answer: null }; g.boxes.press(ID, { person: 'p', name: 'N', allowed }, (a) => { assert.equal(t.answer, null); t.answer = a; });
    const [, what, m] = g.sent.slice(before).find(([, w]) => w === 'ask') ?? []; t.asked = what === 'ask'; t.n = m?.n;
    if (t.asked && reply) g.up('pass', { n: m.n, ...reply });
    t.sent = g.sent.slice(before).some(([, w]) => w === 'press');
    if (t.sent && done) g.up('done', { n: m.n, ...done });
    return t;
  };
  g.why = (o) => { const { answer } = g.tap(o); return answer?.ok ? 'ok' : answer?.why ?? answer; };
  g.kinds = () => g.boxes.alerts().map((a) => a.kind);
  if (on) { g.online('true'); g.alive(); }
  return g;
}
const quiet = (g) => assert.deepEqual(g.logged, []);

test('box: 12 presses an hour and 60 a day, counted from what was written down, so a restart forgets nothing', () => {
  assert.deepEqual([LIMITS, PASS_MS, DONE_MS, FRESH_MS, HEAT], [{ hour: 12, day: 60 }, 3000, 8500, 150000, 80]);
  const g = gate(); let n = 0;
  for (let i = 0; i < 12; i++) { assert.equal(g.why(), 'ok'); g.pass(3 * S); } assert.equal(g.why(), 'limit'); g.make(); g.alive(); assert.equal(g.why(), 'limit'); g.pass(H - 36 * S - 1); assert.equal(g.why(), 'limit'); g.pass(1); assert.equal(g.why(), 'ok'); n = 13;
  for (; n < 60; n++) { g.pass(10 * M); assert.equal(g.why(), 'ok', String(n)); } g.pass(H); assert.equal(g.why(), 'limit', 'the day'); g.make(); g.alive(); assert.equal(g.why(), 'limit'); assert.equal(g.boxes.presses(ID).length, 60);
  const day = gate({ limits: { hour: 100, day: 2 } }), t0 = day.clock.now(); assert.equal(day.why(), 'ok'); day.pass(H); assert.equal(day.why(), 'ok'); day.pass(t0 + DAY - 1 - day.clock.now()); assert.equal(day.why(), 'limit'); day.pass(1); assert.equal(day.why(), 'ok', 'the first one is a day old');
  const none = gate({ limits: { hour: Infinity, day: Infinity } }); for (let i = 0; i < 70; i++) { assert.equal(none.why(), 'ok'); none.pass(3 * S); } quiet(g);
});

test('box: what counts and what does not', () => {
  for (const [o, why, counts] of [
    [{}, 'ok', 1], [{ done: { why: 'switch' } }, 'not_pressed', 1], [{ done: { why: 'late' } }, 'late', 0], [{ done: { why: 'limit' } }, 'limit', 0], [{ done: { why: 'busy' } }, 'busy', 0], [{ done: { why: 'may_be_open' } }, 'may_be_open', 0],
    [{ done: { why: 'something new' } }, 'not_pressed', 1], [{ reply: { bad: ['switch:0.in_mode'] } }, 'offline', 0], [{ allowed: () => false }, { gone: false }, 0],
  ]) { const g = gate(); assert.deepEqual(g.why(o), why); assert.equal(g.boxes.presses(ID).reduce((a, p) => a + p.counts, 0), counts, JSON.stringify(o)); g.pass(M); for (let i = counts; i < 12; i++) { assert.equal(g.why(), 'ok'); g.pass(3 * S); } assert.equal(g.why(), 'limit'); quiet(g); }
  const g = gate(), t = g.tap({ done: null }); g.pass(DONE_MS - 1); assert.equal(t.answer, null); g.pass(1); assert.deepEqual(t.answer, { why: 'not_pressed' }); assert.deepEqual(g.boxes.presses(ID).map((p) => [p.why, p.counts, p.person, p.name]), [['not_pressed', 1, 'p', 'N']]);
});

test('box: nothing within 3 s of another closing, 60 s on a step-by-step gate; one press at a time', () => {
  for (const [step, wait] of [[false, 3 * S], [true, M]]) {
    const g = gate({ step }); for (let i = 0; i < 3; i++) { assert.equal(g.why(), 'ok'); g.pass(wait - 1); assert.equal(g.why(), 'busy'); g.pass(1); }
    g.pass(2 * M); g.alive({ list: [{ id: 'b-1', by: 'button', ms: 1000 }] }); assert.equal(g.why(), 'busy', 'after the button'); assert.equal(g.why(), 'refused', 'which says that somebody pressed: once in 10 s'); g.pass(wait); assert.equal(g.why(), 'ok');
    g.pass(2 * M); g.alive({ list: [{ id: 'o-1', by: 'other', from: 'HTTP_in', ms: 1000 }] }); assert.equal(g.why(), 'busy', 'after something else');
    const back = gate({ step }), { now } = back.clock; assert.equal(back.why(), 'ok'); back.clock.now = () => now() - H; back.make(); back.alive(); assert.equal(back.why(), 'ok', 'our clock was set back by an hour: the gate isn\'t busy for an hour');
    // Its own closing, told a moment later, doesn't start the wait again.
    const own = gate({ step }), t = own.tap(); own.clock.pass(2 * S); own.alive({ list: [{ id: t.n, by: 'app', ms: 1000 }] }); own.clock.pass(wait - 2 * S); assert.equal(own.why(), 'ok');
  }
  const g = gate(), first = g.tap({ reply: null }); g.clock.pass(S); const second = g.tap(); assert.ok(!second.asked); assert.deepEqual(second.answer, { why: 'busy' }); assert.deepEqual(g.tap().answer, { why: 'refused' }); g.clock.pass(PASS_MS); assert.deepEqual(first.answer, { why: 'offline' }); assert.equal(g.why(), 'ok'); quiet(g);
});

test('box: an input that only opens: pressed whatever its sensor reads', () => { for (const sensor of ['open', 'unknown', null, undefined]) { const g = gate(); assert.equal(g.why({ reply: { pass: '1-1', sensor } }), 'ok'); const step = gate({ step: true }); assert.equal(step.why({ reply: { pass: '1-1', sensor } }), 'may_be_open', String(sensor)); } });

test('box: the limit comes before "busy", as on a hub', () => { const g = gate({ limits: { hour: 1, day: 60 } }); assert.equal(g.why(), 'ok'); assert.equal(g.why(), 'limit'); });

test('box: the pass in time, by the clock when it is read; the rest of the answer too', () => {
  for (const [ms, want] of [[PASS_MS, 'ok'], [PASS_MS + 1, 'offline']]) { const g = gate(), t = g.tap({ reply: null }); g.clock.skip(ms); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }); const sent = g.sent.some(([, what]) => what === 'press'); assert.equal(sent, want === 'ok', String(ms)); if (sent) g.up('done', { n: t.n, ok: true }); assert.deepEqual(t.answer, want === 'ok' ? { ok: true } : { why: want }); }
  const g = gate(), t = g.tap({ reply: null }); g.clock.pass(PASS_MS - 1); assert.equal(t.answer, null); g.clock.pass(1); assert.deepEqual(t.answer, { why: 'offline' }); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }); assert.ok(!g.sent.some(([, what]) => what === 'press')); assert.equal(g.boxes.presses(ID).length, 0);
  // From the ask on 8.5 s, however late the pass came.
  const h = gate(), u = h.tap({ reply: null }); h.clock.pass(2900); h.up('pass', { n: u.n, pass: '1-1', sensor: 'closed' }); h.clock.pass(DONE_MS - 2901); assert.equal(u.answer, null); h.clock.pass(1); assert.deepEqual(u.answer, { why: 'not_pressed' });
  // An answer after ours changes only the log.
  h.up('done', { n: u.n, ok: true }); assert.equal(h.boxes.presses(ID)[0].why, 'ok'); assert.equal(h.boxes.presses(ID)[0].took, null); assert.deepEqual(u.answer, { why: 'not_pressed' }); h.up('done', { n: u.n, why: 'late' }); assert.equal(h.boxes.presses(ID)[0].why, 'ok', 'the first one stands'); quiet(g); quiet(h);
});

test('box: a pass that is none, or answers something else: nothing is sent', () => {
  for (const reply of [{}, { pass: 7 }, { pass: '' }, { pass: 'x'.repeat(41) }, { pass: 'a b' }, { pass: null, bad: ['not read yet'] }]) { const g = gate(), t = g.tap({ reply }); assert.deepEqual(t.answer, { why: 'offline' }, JSON.stringify(reply)); assert.ok(!t.sent); }
  const g = gate(), t = g.tap({ reply: null }); for (const n of ['x', undefined, null, 7]) g.up('pass', { n, pass: '1-1', sensor: 'closed' }); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }, { id: OTHER }); assert.equal(g.sent.filter(([, what]) => what === 'press').length, 0); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }); g.up('pass', { n: t.n, pass: '1-2', sensor: 'closed' });
  assert.deepEqual(g.sent.filter(([, what]) => what === 'press').map(([id, , m]) => [id, m]), [[ID, { n: t.n, pass: '1-1' }]]); for (const n of ['x', undefined, null]) g.up('done', { n, ok: true }); assert.equal(t.answer, null); g.up('done', { n: t.n, ok: true }); assert.deepEqual(t.answer, { ok: true }); g.up('done', { n: t.n, ok: true });
  const k = gate(), ns = new Set(); for (let i = 0; i < 5; i++) { ns.add(k.tap().n); k.pass(3 * S); } assert.equal(ns.size, 5); for (const n of ns) assert.match(n, /^[\w-]{22}$/); quiet(g);
});

test('box: what can\'t be written down isn\'t sent; and what can\'t be read isn\'t asked', () => {
  const g = gate(); g.db.exec("create trigger no before insert on box_presses begin select raise(abort, 'the disk is full'); end"); const t = g.tap(); assert.deepEqual(t.answer, { why: 'offline' }); assert.ok(!t.sent); assert.equal(g.logged.length, 1); g.db.exec('drop trigger no'); assert.equal(g.why(), 'ok');
  g.out = false; g.pass(3 * S); const u = g.tap(); assert.deepEqual(u.answer, { why: 'offline' }); g.out = true; assert.equal(g.why(), 'ok'); // our own line is down
  g.pass(3 * S); const w = g.tap({ reply: null }); g.out = false; g.up('pass', { n: w.n, pass: '1-1', sensor: 'closed' }); assert.deepEqual(w.answer, { why: 'offline' }); assert.deepEqual([g.boxes.presses(ID)[0].why, g.boxes.presses(ID)[0].counts], ['offline', 0]);
  const r = gate(); r.db.exec('alter table box_presses rename to elsewhere'); const x = r.tap(); assert.deepEqual(x.answer, { why: 'offline' }); assert.ok(!x.asked); assert.deepEqual(r.logged, ['boxes: no such table: box_presses']); r.up('done', { n: 'a', ok: true }); assert.equal(r.logged.length, 2);
  const a = gate(); a.db.exec("create trigger no before update on box_presses begin select raise(abort, 'the disk is full'); end"); assert.equal(a.why(), 'ok'); assert.deepEqual(a.logged, ['boxes: the disk is full']); assert.deepEqual([a.boxes.presses(ID)[0].why, a.boxes.presses(ID)[0].counts], [null, 1], 'it counts');
  const b = gate(); b.db.exec("create trigger no before insert on box_alerts begin select raise(abort, 'the disk is full'); end"); for (let i = 0; i < 3; i++) { const t3 = b.tap({ reply: null }); b.clock.pass(PASS_MS); assert.deepEqual(t3.answer, { why: 'offline' }); } assert.deepEqual(b.logged, ['boxes: the disk is full']);
  const k = gate(); k.db.exec('drop table box_alerts'); k.clock.pass(4 * M); k.boxes.tick(); assert.equal(k.logged.length, 1);
});

test('box: on while its last status is 150 s old at most, our line is up, and it is one of ours', () => {
  const g = gate({ on: false }); assert.equal(g.why(), 'offline', 'never heard of'); g.alive(); g.clock.pass(FRESH_MS); assert.equal(g.why(), 'ok'); g.clock.pass(1); assert.equal(g.why(), 'offline'); g.alive(); g.boxes.line(false); assert.equal(g.why(), 'offline'); g.boxes.line(true); g.clock.pass(3 * S); assert.equal(g.why(), 'ok');
  let a = null; g.boxes.press(OTHER, {}, (x) => { a = x; }); assert.deepEqual(a, { why: 'offline' }); g.make(); g.clock.pass(3 * S); assert.equal(g.why(), 'ok', 'a restarted server knows when it last heard it'); quiet(g);
});

test('box: what tells whether it is open: free for a minute after a press, else once in 10 s and 50 a day; then "refused"', async () => {
  const open = { reply: { pass: '1-1', sensor: 'open' } }, g = gate({ step: true });
  assert.equal(g.why(open), 'may_be_open'); assert.ok(!g.sent.some(([, what]) => what === 'press')); assert.equal(g.boxes.presses(ID).length, 0); g.clock.pass(10 * S - 1); assert.equal(g.why(open), 'refused'); g.clock.pass(1); assert.equal(g.why(open), 'may_be_open');
  assert.deepEqual(g.boxes.presses(ID).map((p) => [p.why, p.counts]), [['hidden', 1]], 'one that hides it takes a place'); g.pass(M); for (let i = 0; i < 11; i++) { assert.equal(g.why({ ...open }), i % 2 ? 'refused' : 'may_be_open', String(i)); g.pass(i % 2 ? 10 * S : S); }
  const s = gate({ step: true }); s.why(); for (let i = 0; i < 29; i++) { s.clock.pass(2 * S); assert.equal(s.why(), 'busy', 'free for a minute'); }
  const b = gate(), state = () => b.boxes.svc.stateOf(ID, 'gate'); let told = 0; for (let i = 0; i < 100; i++) { if ((await state()).state) told++; b.pass(10 * S); } assert.equal(told, 50); b.make(); b.alive(); assert.deepEqual(await state(), { unavailable: true }, 'also after a restart'); b.pass(DAY - 1000 * S); assert.deepEqual(await state(), { state: 'closed' });
  const f = gate(); f.why(); for (const wait of [0, 0, M]) { f.pass(wait); for (let i = 0; i < 3; i++) assert.deepEqual(await f.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }); } f.pass(1); assert.deepEqual(await f.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }); assert.deepEqual(await f.boxes.svc.stateOf(ID, 'gate'), { unavailable: true });
  const l = gate(), late = l.tap({ done: null }); l.clock.pass(DONE_MS); assert.deepEqual(late.answer, { why: 'not_pressed' }); l.clock.pass(M); l.alive(); l.up('done', { n: late.n, why: 'busy' }); assert.deepEqual(await l.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }, 'an answer after ours tells nobody anything');
  const o = gate(); assert.deepEqual(await o.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }); for (const why of ['late', 'limit']) assert.equal(o.why({ done: { why } }), why, 'says nothing of the gate');
  const back = gate(), { now } = back.clock; assert.equal(back.why(), 'ok'); back.clock.now = () => now() - H; back.make(); back.alive(); assert.deepEqual(await back.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }); assert.deepEqual(await back.boxes.svc.stateOf(ID, 'gate'), { unavailable: true }, 'our clock was set back by an hour: not free for an hour');
  // The Shelly's own "busy" and "may be open" too.
  for (const why of ['busy', 'may_be_open']) { const k = gate(); k.db.exec("create trigger no before update of told on boxes begin select raise(abort, 'the disk is full'); end"); assert.equal(k.why({ done: { why } }), 'refused', 'it can\'t be counted: not told, and answered at once'); assert.equal(k.logged.length, 1); }
  for (const why of ['busy', 'may_be_open']) { const k = gate(); assert.deepEqual(await k.boxes.svc.stateOf(ID, 'gate'), { state: 'closed' }); assert.equal(k.why({ done: { why } }), 'refused'); assert.deepEqual(k.boxes.presses(ID).map((p) => [p.why, p.counts]), [why === 'busy' ? ['busy', 0] : ['hidden', 1]]); } quiet(g);
});

test('box: whether it is open, from its last status', async () => {
  const g = gate(), of = async (m) => { g.pass(11 * S); g.alive(m); return g.boxes.svc.stateOf(ID, 'gate'); }; assert.deepEqual(await of({ sensor: 'open' }), { state: 'open' }); assert.deepEqual(await of({ sensor: 'closed' }), { state: 'closed' }); for (const sensor of ['unknown', null, 'x', undefined]) assert.deepEqual(await of({ sensor }), { state: 'unknown' });
  g.alive({ sensor: 'open' }); g.clock.pass(FRESH_MS); assert.deepEqual(await g.boxes.svc.stateOf(ID, 'gate'), { state: 'open' }); g.clock.pass(10 * S); assert.deepEqual(await g.boxes.svc.stateOf(ID, 'gate'), { state: 'unknown' }, 'too long ago'); assert.deepEqual(await g.boxes.svc.stateOf(ID, 'x'), { unknownGate: true }); assert.deepEqual(await g.boxes.svc.stateOf(OTHER, 'gate'), { unknownGate: true }); quiet(g);
});

test('box: its answer to each status: whether the button counts, and what it has written down', () => {
  const g = gate(); assert.deepEqual(g.alive(), { button: true, got: [] }); assert.equal(g.boxes.button(ID, false), true); assert.deepEqual(g.alive(), { button: false, got: [] }); g.make(); assert.deepEqual(g.alive(), { button: false, got: [] }); g.boxes.button(ID, true); assert.deepEqual(g.alive(), { button: true, got: [] }); g.make(); assert.deepEqual(g.alive(), { button: true, got: [] }); g.alive({ list: [{ id: 'b', by: 'button', ms: 1 }] }); assert.deepEqual(g.buttons, [{ box: ID, id: 'b', at: g.clock.now() }], 'the Shelly had no time yet');
  const none = gate({ button: false, on: false }); assert.equal(none.boxes.button(ID, true), false); assert.deepEqual(none.alive({ button: null }), { got: [] }); assert.equal(none.boxes.button(ID, true), false); assert.equal(none.boxes.button(OTHER, true), false); assert.deepEqual(none.alive({ button: null }), { got: [] }); assert.deepEqual(none.kinds(), []); quiet(g);
});

test('box: a sensor, a button or the word step-by-step that it was added without, or the other way: told, until they agree; and a button that only the gate knows of can be switched off', () => {
  for (const [row, m, texts] of [[{ sensor: null }, { sensor: 'open' }, ['it has a sensor, and was added without one']], [{ sensor: 'wired' }, { sensor: null }, ['it has no sensor, and was added with one']], [{ button: true }, { button: null }, ['it has no button, and was added with one']], [{ button: false }, { button: 'lost' }, ['it has a button, and was added without one']],
    [{ sensor: 'bluetooth' }, { sensor: 'unknown' }, []], [{ sensor: null, button: false }, { sensor: null, button: null }, []], [{ sensor: 'wired', button: true }, { sensor: undefined, button: undefined }, []], [{ step: true }, { step: false }, ['it is not set up as step-by-step, and was added with --step']], [{ step: false }, { step: true }, ['it is set up as step-by-step, and was added without --step']], [{ step: true }, { step: undefined }, []], [{ step: true }, { step: 'x' }, []], [{ sensor: null, button: false }, { sensor: 'closed', button: false }, ['it has a sensor, and was added without one; it has a button, and was added without one']]]) {
    const g = gate({ ...row, on: false }); g.alive(m); assert.deepEqual(g.boxes.alerts().map((a) => a.text), texts, JSON.stringify([row, m])); assert.ok(g.boxes.alerts().every((a) => a.kind === 'settings' && a.ended === null)); quiet(g);
  }
  const g = gate({ button: false, on: false }); assert.deepEqual(g.alive({ button: true }), { got: [] }); assert.equal(g.boxes.button(ID, false), true); assert.deepEqual(g.alive({ button: true }), { button: false, got: [] }); assert.equal(g.boxes.alerts()[0].ended, g.clock.now()); g.make(); assert.equal(g.boxes.list()[0].button, false); assert.deepEqual(g.alive({ button: false }), { button: false, got: [] }); assert.equal(g.boxes.button(ID, true), true); assert.equal(g.boxes.alerts().length, 1); quiet(g);
  const early = gate({ on: false }); assert.equal(early.boxes.button(ID, false), true, 'before its first status'); assert.deepEqual(early.alive(), { button: false, got: [] }); quiet(early);
});

test('box: each closing once, with its alert or none, however often it is told, also after a restart', () => {
  const g = gate(), t = g.tap(); g.clock.pass(4 * S); g.alive(); const list = [{ id: t.n, by: 'app', at: null, after: 300, ms: 1000 }, { id: 'b-1', by: 'button', at: 1700000001, ms: 1000 }, { id: 'o-1', by: 'other', from: 'HTTP_in', at: 1700000002, ms: 1000 }, { id: 's-1', many: 5, odd: 2 }, { id: 's-2', many: 3, odd: 0 }];
  for (let i = 0; i < 10; i++) { if (i === 5) g.make(); assert.deepEqual(g.alive({ list }).got, list.map((c) => c.id)); g.clock.pass(M); }
  assert.deepEqual(g.boxes.closings(ID).reverse().map(({ id, by, source, at, after, ms, going, many, odd }) => [id, by, source, at, after, ms, going, many, odd]), [[t.n, 'app', null, null, 300, 1000, 0, null, null], ['b-1', 'button', null, 1700000001, null, 1000, 0, null, null], ['o-1', 'other', 'HTTP_in', 1700000002, null, 1000, 0, null, null], ['s-1', null, null, null, null, null, 0, 5, 2], ['s-2', null, null, null, null, null, 0, 3, 0]]);
  assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.closing, a.text]), [['closing', 'o-1', 'closed by "HTTP_in", nobody asked for it, for 1.0 s'], ['closing', 's-1', 'told only as numbers: closings 5, faults 2']]); assert.deepEqual(g.buttons, [{ box: ID, id: 'b-1', at: 1700000001000 }]); quiet(g);
});

test('box: which closings weren\'t right', () => {
  const g = gate(), t = g.tap(), u = gate(), other = u.tap().n; g.pass(M);
  for (const [c, text] of [[{ id: t.n, by: 'app', ms: 2500 }, null], [{ id: 'a1', by: 'button', ms: 2500 }, null], [{ id: 'a2', by: 'button', ms: 2501 }, 'closed by the button, for 2.5 s'], [{ id: 'a3', by: 'button', ms: null }, "closed by the button, and its end wasn't seen"], [{ id: other, by: 'app', ms: 1000 }, 'closed by a press that we never sent, or that it had refused, for 1.0 s'],
    [{ id: t.n, by: 'app', ms: 2600 }, 'closed by a press from the app, for 2.6 s'], [{ id: 'a7', by: 'other', from: 'x'.repeat(30), ms: 1 }, `closed by "${'x'.repeat(20)}", nobody asked for it, for 0.0 s`],
    [{ id: 'a4', by: 'other', from: 'its own count', many: 3, odd: 3 }, "the Shelly's own count has 3 more than we were told of"], [{ id: 'a5', by: 'store', many: 0, odd: 1 }, 'its program found no list of closings and began a new one'], [{ id: 'a6', by: 'other', from: 'a "א"', ms: 5 }, 'closed by "a "_"", nobody asked for it, for 0.0 s']]) {
    const before = g.boxes.alerts().length; assert.deepEqual(g.alive({ list: [c] }).got, [c.id]); const now = g.boxes.alerts(); assert.deepEqual(now.slice(before).map((a) => a.text), text ? [text] : [], c.id);
  }
  assert.equal(g.boxes.closings(ID).find((c) => c.id === 'a7').source, 'x'.repeat(20));
  // One that the Shelly says it refused, and that closed the contact all the same; and one that we only couldn't confirm.
  for (const [why, kinds] of [['late', ['closing']], ['busy', ['closing']], ['may_be_open', ['closing']], ['limit', ['closing']], ['switch', []]]) { const r = gate(), p = r.tap({ done: { why } }); r.alive({ list: [{ id: p.n, by: 'app', ms: 1000 }] }); assert.deepEqual(r.kinds(), kinds, why); }
  // A press that was hidden, or couldn't be sent, was never sent.
  const h = gate({ step: true }); h.why({ reply: { pass: '1-1', sensor: 'open' } }); const hidden = h.tap({ reply: { pass: '1-1', sensor: 'open' } }); assert.deepEqual(hidden.answer, { why: 'refused' }); h.alive({ list: [{ id: hidden.n, by: 'app', ms: 1000 }] }); assert.deepEqual(h.kinds(), ['closing']); quiet(g);
});

test('box: one that goes on: not named, told once, and its alert says in the end what it was', () => {
  const g = gate(), k0 = { id: 'b-0', by: 'button' }, o = { id: 'o-1', by: 'other', from: 'HTTP_in' }; assert.deepEqual(g.alive({ list: [o], closed: 100 }).got, []); assert.deepEqual(g.boxes.alerts().map((a) => a.text), ['closed by "HTTP_in", nobody asked for it, and still closed']); g.alive({ list: [o], closed: 60000 }); assert.deepEqual(g.boxes.alerts().map((a) => a.text), ['closed by "HTTP_in", nobody asked for it, and still closed, for 60 s already']);
  assert.deepEqual(g.alive({ list: [{ ...o, ms: 61000 }] }).got, ['o-1']); assert.deepEqual(g.boxes.alerts().map((a) => a.text), ['closed by "HTTP_in", nobody asked for it, for 61.0 s']); assert.deepEqual(g.boxes.closings(ID).map((c) => [c.ms, c.going]), [[61000, 0]]);
  assert.deepEqual(g.alive({ closed: 5000 }), { button: true, got: [] }); assert.equal(g.boxes.list()[0].status.closed, 5000, 'nothing on its list yet');
  const two = gate(); two.alive({ list: [{ id: 'a', by: 'button', ms: 1000 }, k0], closed: 3000 }); assert.deepEqual(two.boxes.alerts().map((a) => [a.closing, a.text]), [['b-0', 'closed by the button, and still closed, for 3 s already']]);
  const b = gate(), k = { id: 'b-1', by: 'button' }; b.alive({ list: [k], closed: 2500 }); assert.deepEqual(b.kinds(), []); b.alive({ list: [k], closed: 2501 }); assert.deepEqual(b.kinds(), ['closing']); b.boxes.seen(ID, 'closing'); b.alive({ list: [{ ...k, ms: 9000 }] }); assert.deepEqual(b.kinds(), [], 'seen already'); assert.deepEqual(b.buttons.length, 1);
  // It isn't in the list any more: with a sum there it's in that, else it went with the power.
  const s = gate(); s.alive({ list: [k], closed: 100 }); s.alive({ list: [{ id: 's', many: 2, odd: 0 }] }); assert.deepEqual(s.kinds(), []); assert.deepEqual(s.boxes.closings(ID).map((c) => [c.id, c.ms, c.going]), [['s', null, 0], ['b-1', null, 0]]); const p = gate(); p.alive({ list: [k], closed: 100 }); p.alive({ list: [{ id: 'x', by: 'store', many: 0, odd: 1 }, { id: 'y', by: 'other', from: 'its own count', many: 1, odd: 1 }] }); assert.deepEqual(p.boxes.alerts().map((a) => a.text).slice(0, 1), ["closed by the button, and its end wasn't seen"]); assert.equal(p.boxes.alerts().length, 3); quiet(g);
});

test('box: of each closing also when the gate was last heard of before it, however often it is told', () => {
  const g = gate({ on: false }), since = () => g.boxes.closings(ID).reverse().map((c) => [c.id, c.since, c.heard]), t = g.clock.now(), a = { id: 'a', by: 'button' }, b = { id: 'b', many: 2, odd: 0 };
  g.alive({ list: [a] }); g.clock.pass(S); g.alive({ list: [{ ...a, ms: 900 }, b] }); g.clock.pass(S); g.alive(); g.clock.pass(S); g.alive({ list: [b, { id: 'c', by: 'other', ms: 5 }] }); assert.deepEqual(since(), [['a', null, t], ['b', t, t + S], ['c', t + 2 * S, t + 3 * S]]); quiet(g);
});

test('box: all of a status or nothing: if it can\'t be written, nothing is named and it all comes again', () => {
  const g = gate(), list = [{ id: 'o-1', by: 'other', from: 'HTTP_in', ms: 1000 }], before = g.boxes.list()[0].heard_at; g.clock.pass(S); g.db.exec("create trigger no before insert on box_alerts begin select raise(abort, 'the disk is full'); end"); assert.deepEqual(g.alive({ list, sensor: 'open' }), { button: true, got: [] }); assert.equal(g.logged.length, 1);
  assert.equal(g.boxes.closings(ID).length, 0); assert.equal(g.boxes.list()[0].heard_at, before); assert.equal(g.boxes.list()[0].status.sensor, 'closed'); g.db.exec('drop trigger no'); assert.deepEqual(g.alive({ list }).got, ['o-1']); assert.deepEqual(g.kinds(), ['closing']);
});

test('box: entries of the wrong shape are not written and not named, the others are, and that is told', () => {
  const right = { id: 'a-1', by: 'button', ms: 1000 };
  for (const junk of [null, 7, 'x', [], {}, { id: 7, by: 'app' }, { id: 'x'.repeat(41), by: 'app', ms: 5 }, { id: 'a b', by: 'app', ms: 5 }, { id: 'b', by: 'me', ms: 5 }, { id: 'b', by: 'app', ms: 'long' }, { id: 'b', by: 'app', ms: 1.5 }, { id: 'b', by: 'app', ms: -1 }, { id: 'b', by: 'app', ms: 1, at: 'x' }, { id: 'b', by: 'app', ms: 1, after: -5 }, { id: 'b', many: 1e20, odd: 0 }, { id: 'b', many: 2, odd: -5 }, { id: 'b', many: 2 }, { id: 'b', many: 2, odd: 0, ms: '\x1b[2J' }, { id: 'b', many: 2, odd: 0, after: 1 }, { id: 'b', many: 2, odd: 0, at: null }, { id: 'b', by: 'button', many: 2, odd: 0 }, { id: 'b', by: 'app', ms: 1, odd: {} }, { id: 'b', by: 'other', ms: 1, from: { toString: 1 } }, { id: 'b', many: 1, odd: 1, from: 7 }, right]) {
    const g = gate(); assert.deepEqual(g.alive({ list: [right, junk] }).got, ['a-1'], JSON.stringify(junk)); assert.equal(g.boxes.closings(ID).length, 1); assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.text, a.ended]), [['settings', 'an entry of its list has the wrong shape', null]]); quiet(g);
  }
  for (const list of [undefined, null, 7, 'x', {}]) { const g = gate(); assert.deepEqual(g.alive({ list }).got, []); assert.deepEqual(g.kinds(), ['settings']); } const g = gate(); g.alive({ list: Array.from({ length: 30 }, (_, i) => ({ id: `b-${i}`, by: 'button', ms: 1 })) }); assert.equal(g.boxes.closings(ID).length, 20); assert.deepEqual(g.kinds(), ['settings']);
});

test('box: a press of its button is told with the Shelly\'s own time, unless that can\'t be: later than now, or longer ago than we keep a closing', () => {
  const g = gate(), now = g.clock.now(), s = now / S, d = DAY / S; let n = 0;
  for (const [at, told] of [[s - 60, now - M], [s - 30 * d + 1, now - 30 * DAY + S], [s - 30 * d, now], [5, now], [0, now], [null, now], [undefined, now], [s, now], [s + 1, now], [s + 400 * d, now], [Number.MAX_SAFE_INTEGER, now]]) {
    g.alive({ list: [{ id: `b-${++n}`, by: 'button', at, ms: 300 }] }); assert.deepEqual(g.buttons.at(-1), { box: ID, id: `b-${n}`, at: told }, String(at));
  } quiet(g);
});

test('box: a deleted person\'s presses stay, without the person and their name', () => {
  const g = gate(); assert.equal(g.why(), 'ok'); g.pass(3 * S); g.boxes.press(ID, { person: 'q', name: 'Q' }, () => {}); g.up('pass', { n: g.sent.at(-1)[2].n, pass: '5-1', sensor: 'closed' });
  const rows = () => g.boxes.presses(ID).map((p) => [p.person, p.name]); assert.deepEqual(rows(), [['q', 'Q'], ['p', 'N']]); g.boxes.forgetPerson('x'); assert.deepEqual(rows(), [['q', 'Q'], ['p', 'N']]); g.boxes.forgetPerson('p'); assert.deepEqual(rows(), [['q', 'Q'], [null, null]]); quiet(g);
});

test('box: 100 new closings an hour at most, and 100 alerts of the other kinds', () => {
  const g = gate(); let n = 0; const eight = () => Array.from({ length: 8 }, () => ({ id: `o-${++n}`, by: 'other', from: 'x', ms: 1 })); for (let i = 0; i < 12; i++) { assert.equal(g.alive({ list: eight() }).got.length, 8); g.clock.pass(S); } const list = eight(); assert.deepEqual(g.alive({ list }).got, list.slice(0, 4).map((c) => c.id)); assert.equal(g.boxes.closings(ID).length, 100); assert.deepEqual(g.boxes.alerts().filter((a) => a.kind === 'settings').map((a) => a.text), ['more than 100 closings in an hour']); assert.deepEqual(g.alive({ list }).got, list.slice(0, 4).map((c) => c.id), 'the known ones as before');
  g.clock.pass(H - 12 * S); assert.equal(g.alive({ list }).got.length, 4 + 4, 'an hour later there is place again'); assert.equal(g.boxes.alerts().filter((a) => a.kind === 'closing').length, 104);
  const f = gate(), t0 = f.clock.now(); for (let i = 0; i < 150; i++) { f.alive({ err: `x${i}` }); f.clock.pass(S); f.alive(); f.clock.pass(S); } assert.equal(f.boxes.alerts().length, 100); for (let i = 0; i < 5; i++) { f.starts++; f.alive({ from: 30000 }); } assert.equal(f.boxes.alerts().length, 100); f.clock.pass(t0 + H - f.clock.now()); f.starts++; f.alive({ from: 30000 }); assert.equal(f.boxes.alerts().length, 101, 'the first one is an hour old'); f.starts++; f.alive({ from: 30000 }); assert.equal(f.boxes.alerts().length, 101); quiet(f);
  // Whoever has the login of a stolen one can't fill the table: one that isn't written down gets no alert either, also while the contact is closed.
  const s = gate(), x = (i) => ({ closed: 9999, list: [{ id: `x${i}`, by: 'app', ms: 100 }] }); for (let i = 0; i < 600; i++) { s.alive(x(i)); s.clock.pass(100); } const told = () => s.boxes.alerts().filter((a) => a.kind === 'closing').length; assert.deepEqual([s.boxes.closings(ID).length, told()], [100, 100]);
  s.alive(x(0)); s.alive(x(599)); assert.equal(told(), 100); s.clock.pass(H); s.alive(x(599)); assert.equal(told(), 101, 'an hour later it is'); quiet(s);
});

test('box: messages that are nothing: kept by the broker, too big, too many, of no box, or no JSON', () => {
  const g = gate(); g.clock.pass(10 * S); const heard = () => g.boxes.list()[0].heard_at, before = heard(); g.up('alive', '{"list":[]}', { retain: true }); g.up('alive', JSON.stringify({ list: [], x: 'x'.repeat(4096) })); for (const text of ['', '{', 'null', '7', '"x"', '[]']) g.up('alive', text); assert.equal(heard(), before); g.boxes.up(`zg/${ID}/up/other`, Buffer.from('{}')); g.boxes.up(`zg/${ID}/down/ask`, Buffer.from('{}')); g.boxes.up(`zg/x/up/alive`, Buffer.from('{}')); g.boxes.up(`homes/${ID}/up/alive`, Buffer.from('{}')); assert.equal(heard(), before); assert.deepEqual(g.sent.filter(([, what]) => what === 'ok').length, 1);
  g.clock.pass(S); const pad = JSON.stringify({ list: [], starts: 1, x: '' }).length; g.up('alive', JSON.stringify({ list: [], starts: 1, x: 'x'.repeat(4096 - pad) })); assert.equal(heard(), g.clock.now()); g.clock.pass(10 * S); g.sent.length = 0; for (let i = 0; i < 30; i++) g.alive(); assert.equal(g.sent.length, 20); g.clock.pass(50); g.alive(); g.alive(); assert.equal(g.sent.length, 21); g.clock.pass(S); for (let i = 0; i < 30; i++) g.alive(); assert.equal(g.sent.length, 41); quiet(g);
});

test('box: connected or not, by its own kept word; only a change moves the time', () => {
  const g = gate({ on: false }), is = () => { const b = g.boxes.list()[0]; return [b.connected, b.since]; }; assert.deepEqual(is(), [null, null]); g.online('true'); const t = g.clock.now(); assert.deepEqual(is(), [true, t]); g.clock.pass(M); g.online('true'); assert.deepEqual(is(), [true, t]); g.online('false'); assert.deepEqual(is(), [false, t + M]); g.clock.pass(M); g.make(); assert.deepEqual(is(), [false, t + M]); g.online('false'); assert.deepEqual(is(), [false, t + M]); g.online(''); assert.deepEqual(is(), [null, t + 2 * M]); g.online('yes', { retain: false }); assert.deepEqual(is(), [null, t + 2 * M]);
});

test('box: the states have one row while they last, seen or not, and a new one once they have ended', () => {
  const low = { batteries: { button: 19 } }, hot = { tC: HEAT + 1 };
  for (const [kind, bad, between, good, text] of [
    ['settings', { bad: ['switch:0.in_mode', 'password'] }, null, {}, 'setting switch:0.in_mode; setting password'], ['settings', { stored: false }, null, {}, "its list can't be stored"], ['settings', { guard: false }, null, {}, 'its other program was found stopped'], ['settings', { button: 'lost' }, null, {}, 'its button has to be set up'], ['settings', { err: 'TypeError: "x"\nא' }, null, {}, 'error: TypeError: "x"__'],
    ['heat', hot, { tC: HEAT - 5 }, { tC: HEAT - 5.1 }, `over ${HEAT} degrees C inside the Shelly`], ['battery', low, { batteries: { button: 30 } }, { batteries: { button: 31 } }, 'the battery of its button is low'], ['battery', { batteries: { button: 90, sensor: 5 } }, { batteries: { button: 90 , sensor: 30 } }, { batteries: { button: 90, sensor: 31 } }, 'the battery of its sensor is low'],
  ]) {
    const g = gate(), open = () => g.boxes.alerts().map((a) => [a.kind, a.text, a.ended]); g.clock.pass(DAY); g.alive(bad); assert.deepEqual(open(), [[kind, text, null]]); g.clock.pass(M); g.alive(bad); g.make(); g.alive(bad); assert.equal(open().length, 1); g.boxes.seen(ID, kind); g.alive(bad); assert.equal(open().length, 0, 'seen, and it goes on'); if (between) { g.alive(between); g.alive(bad); assert.equal(open().length, 0, kind); }
    g.alive(good); assert.equal(open().length, 0); g.clock.pass(M); g.alive(bad); assert.deepEqual(open(), [[kind, text, null]], 'again'); g.alive(good); assert.equal(open()[0][2], g.clock.now(), 'over, and told all the same'); quiet(g);
  }
  const g = gate(); g.alive({ tC: HEAT }); g.alive({ batteries: { button: 20, sensor: null } }); g.alive({ batteries: null, tC: null }); assert.deepEqual(g.kinds(), []);
  const h = gate(); h.alive({ ...hot, ...low }); for (const m of [{ tC: null, batteries: null }, { tC: null, batteries: {} }, { tC: null, batteries: { button: null } }]) { h.alive(m); assert.deepEqual(h.boxes.alerts().map((a) => [a.kind, a.ended]), [['battery', null], ['heat', null]], 'not told is not well'); }
  const e = gate(); e.alive({ err: 'x'.repeat(100) }); assert.equal(e.boxes.alerts()[0].text, `error: ${'x'.repeat(80)}`);
});

test('box: a new gate has no list of closings yet, and a day to get its button set up: nothing is told', () => {
  const lost = (id) => ({ list: [{ id, by: 'store', many: 0, odd: 1 }], button: 'lost' }), g = gate({ on: false }), t0 = g.clock.now(), texts = () => g.boxes.alerts().map((a) => a.text);
  g.online('true'); for (let i = 0; i < 3; i++) { if (i === 2) g.make(); assert.deepEqual(g.alive(lost('1-1')).got, ['1-1']); assert.deepEqual(texts(), [], 'also when our answer got lost, and after a restart'); g.clock.pass(M); }
  g.alive(lost('1-2')); assert.deepEqual(texts(), ['its program found no list of closings and began a new one'], 'one that it had before'); g.boxes.seen(ID, 'closing');
  g.clock.pass(t0 + DAY - 1 - g.clock.now()); g.alive({ button: 'lost' }); assert.deepEqual(texts(), []); g.clock.pass(1); g.alive({ button: 'lost' }); assert.deepEqual(texts(), ['its button has to be set up']); g.alive(); assert.equal(g.boxes.alerts()[0].ended, t0 + DAY, 'it counts now'); quiet(g);
  const other = gate({ on: false }); other.alive({ list: [{ id: 'o', by: 'other', from: 'HTTP_in', ms: 1000 }] }); assert.deepEqual(other.kinds(), ['closing'], 'a closing is told of a new gate too');
});

const GUARD = 'its other program was found stopped', STORE = 'its list can\'t be stored', STEP = 'it is not set up as step-by-step, and was added with --step', [BUTTON, SENSOR] = ['button', 'sensor'].map((x) => `the battery of its ${x} is low`), WARM = `over ${HEAT} degrees C inside the Shelly`;
/** What is told of a status, once what was told before it has been marked seen. */
const news = (g, m) => { for (const kind of ['settings', 'heat', 'battery']) g.boxes.seen(ID, kind); g.alive(m); return g.boxes.alerts().map((a) => a.text); };
/** How many states go on, seen or not. */
const going = (g) => g.db.prepare('select count(*) as n from box_alerts where ended is null').get().n;

test('box: until its row was marked seen or is full, each cause is added to it, once', () => {
  const g = gate(), text = () => g.boxes.alerts()[0].text; g.alive({ bad: ['a'] }); g.alive({ bad: ['a', 'b'], err: 'x' }); assert.equal(text(), 'setting a; setting b; error: x'); g.alive({ bad: ['b'] }); g.make(); g.alive({ bad: ['b', 'a'], guard: false }); assert.equal(text(), `setting a; setting b; error: x; ${GUARD}`); g.alive({ guard: false }); assert.equal(text(), `setting a; setting b; error: x; ${GUARD}`);
  for (let i = 0; i < 40; i++) { g.alive({ bad: [`more ${i}`] }); g.clock.pass(S); } const rows = g.boxes.alerts(); assert.deepEqual(rows.flatMap((a) => a.text.split('; ')), ['setting a', 'setting b', 'error: x', GUARD, ...Array.from({ length: 40 }, (_, i) => `setting more ${i}`)], 'and goes on in the next one'); assert.deepEqual(rows.map((a) => [a.kind, a.text.length > 280 && a.text.length <= 300, a.ended === null]), [['settings', true, false], ['settings', true, false], ['settings', false, true]]);
  for (const [more, told] of [[22, 1], [23, 2]]) { const h = gate(), bad = ['a', 'b', 'c'].map((x) => x.repeat(80)); h.alive({ bad }); h.alive({ bad: [...bad, 'd'.repeat(more)] }); assert.equal(h.kinds().length, told); h.alive({ bad: [...bad, 'd'.repeat(more)] }); assert.equal(h.kinds().length, told, 'the same again'); quiet(h); }
  const near = gate(), all = (m) => { near.alive(m); return near.boxes.alerts()[0].text; }; all({ bad: ['switch:0.auto_off_delay'] }); assert.equal(all({ bad: ['switch:0.auto_off'] }), 'setting switch:0.auto_off_delay; setting switch:0.auto_off', 'another name begins like it'); assert.match(all({ err: 'no setting x' }), /; error: no setting x$/); assert.match(all({ bad: ['x'] }), /; error: no setting x; setting x$/, 'an error ends like it'); quiet(g); quiet(near);
});

test('box: after its row was marked seen, what is new or back begins another row, with all that is wrong by then; what goes on does not', () => {
  const g = gate();
  for (const [m, told, what] of [
    [{ bad: ['a', 'b'] }, ['setting a; setting b'], 'it begins'], [{ bad: ['b', 'a'] }, [], 'the same'], [{ bad: ['b'] }, [], 'one less'], [{ bad: ['b'], guard: false }, [`${GUARD}; setting b`], 'a new one'], [{ bad: ['b'], guard: false }, [], 'it goes on'],
    [{ bad: ['b'] }, [], 'gone again'], [{ bad: ['b'], guard: false }, [`${GUARD}; setting b`], 'and back'], [{ bad: ['b'], err: 'x; y' }, ['setting b; error: x; y'], 'one for another'], [{ bad: ['b'], err: 'x; y' }, [], 'it goes on'], [{ bad: ['b'], err: 'x' }, ['setting b; error: x'], 'the same but shorter'],
    [{}, [], 'all well'], [{ bad: ['b'] }, ['setting b'], 'it begins again'], [{}, [], 'all well'],
    [{ batteries: { button: 19 } }, [BUTTON]], [{ batteries: { button: 5, sensor: 5 } }, [`${BUTTON}; ${SENSOR}`], 'the other one too'], [{ batteries: { button: 100, sensor: 5 } }, [], 'a new battery'], [{ batteries: { button: 5, sensor: 5 } }, [`${BUTTON}; ${SENSOR}`], 'which is low soon'],
    [{ batteries: {} }, [], 'not told: as it was'], [{ batteries: { button: 5, sensor: 5 } }, [], 'and told again'], [{ batteries: { button: 30, sensor: 30 } }, [], 'a little more'], [{ batteries: { button: 19, sensor: 19 } }, [], 'and less'], [{ batteries: { button: 31 } }, [], 'one is well'], [{ batteries: { sensor: 31 } }, [], 'and the other'], [{ batteries: { button: 20 } }, [], 'not low yet'], [{ batteries: { button: 19 } }, [BUTTON], 'low'], [{ batteries: { button: 31 } }, []],
    [{ tC: HEAT + 1 }, [WARM]], [{ tC: HEAT + 2 }, [], 'a degree more'], [{ tC: HEAT - 5 }, []], [{ tC: HEAT + 1 }, [], 'not 5 degrees less in between'], [{ tC: HEAT - 6 }, []], [{ tC: HEAT + 1 }, [WARM]],
  ]) { assert.deepEqual(news(g, m), told, `${what}: ${JSON.stringify(m)}`); g.clock.pass(S); g.make(); assert.ok(going(g) <= 1); }
  quiet(g);
});

test('box: a long text is cut where `boxes show` has the rest, and what is new is told all the same', () => {
  const g = gate({ step: true }), names = Array.from({ length: 9 }, (_, i) => `Shelly.GetComponents component:${i}`), all = { step: false, sensor: null, bad: names, err: 'x' }, [text] = news(g, all); assert.equal(text.length, 300); assert.ok(text.startsWith(`${STEP}; it has no sensor, and was added with one; setting ${names[0]}; `) && text.endsWith(' ...'), text);
  assert.deepEqual(news(g, all), [], 'the same'); const [more] = news(g, { ...all, stored: false, guard: false }); assert.ok(more.startsWith(`${STEP}; it has no sensor, and was added with one; ${GUARD}; ${STORE}; setting `) && more.length === 300, more); assert.deepEqual(news(g, { ...all, stored: false, guard: false }), []); quiet(g);
  const eight = gate(); assert.deepEqual(news(eight, { bad: Array.from({ length: 40 }, (_, i) => `n${i}`) }), ['setting n0; setting n1; setting n2; setting n3; setting n4; setting n5; setting n6; setting n7'], 'its program names 8 at most'); assert.deepEqual(news(gate(), { bad: ['y'.repeat(292)] }), [`setting ${'y'.repeat(80)}`]);
  const fits = gate(); assert.equal(news(fits, { bad: ['a'.repeat(80), 'b'.repeat(80), 'c'.repeat(80), 'd'.repeat(22)] })[0].length, 300); assert.ok(fits.boxes.alerts()[0].text.endsWith('d')); assert.ok(news(fits, { bad: ['a'.repeat(80), 'b'.repeat(80), 'c'.repeat(80), 'd'.repeat(23)] })[0].endsWith('ddd ...'));
});

test('box: on random days: what begins to go wrong, or is back, is in an alert that nobody has seen yet; what goes on, or stands in one, makes none', () => {
  let seed = 7, was = [], bad = [], last = 0; const dice = (n) => (seed = seed * 48271 % 2147483647) % n, g = gate({ on: false }), newest = () => g.db.prepare('select max(id) as id from box_alerts').get().id; g.clock.pass(DAY);
  const faults = [[{ step: true }, 'it is set up as step-by-step, and was added without --step'], [{ sensor: null }, 'it has no sensor, and was added with one'], [{ guard: false }, GUARD], [{ stored: false }, STORE], [{ list: [5] }, 'an entry of its list has the wrong shape'], [{ button: 'lost' }, 'its button has to be set up']];
  for (let i = 0; i < 1500; i++) {
    if (dice(5) === 0) bad = Array.from({ length: 12 }, (_, n) => `n${n}${'y'.repeat(7 * n)}`).filter(() => dice(i % 200 < 100 ? 8 : 2) === 0).slice(0, 8); // they stay for a while
    const its = faults.filter(() => dice(6) === 0), err = dice(5) ? null : 'z'.repeat(1 + 20 * dice(4)), rest = [...bad.map((x) => `setting ${x}`), ...(err ? [`error: ${err}`] : [])], is = [...its.map(([, text]) => text), ...rest];
    if (dice(4) === 0) g.boxes.seen(ID, 'settings'); if (dice(9) === 0) g.make(); const says = `; ${g.db.prepare('select text from box_alerts where ended is null and seen is null').get()?.text}; `; g.alive(Object.assign({ bad, err }, ...its.map(([m]) => m)));
    const open = g.boxes.alerts().map((a) => `; ${a.text}; `), begun = is.filter((x) => !was.includes(x)); for (const x of begun) assert.ok(open.some((t) => t.includes(`; ${x}; `) || (rest.includes(x) && t.endsWith(' ...; '))), `${i}: "${x}" is told nowhere`);
    if (begun.every((x) => says.includes(`; ${x}; `))) assert.equal(newest(), last, `${i}: nothing new, and one more alert`); assert.ok(going(g) <= 1); last = newest(); was = is; g.clock.pass(M);
  }
  assert.ok(last > 300); quiet(g);
});

test('box: what there was no place for in the hour is told once there is', () => {
  const g = gate(); for (let i = 0; i < 100; i++) { assert.deepEqual(news(g, { bad: [`n${i}`] }), [`setting n${i}`]); g.clock.pass(S); }
  for (let i = 0; i < 3; i++) { assert.deepEqual(news(g, { bad: ['n99', 'one more'], tC: HEAT + 1 }), [], 'over the 100'); assert.equal(going(g), 1, 'the one before goes on'); g.clock.pass(M); g.make(); } g.clock.pass(H); assert.deepEqual(news(g, { bad: ['n99', 'one more'], tC: HEAT + 1 }), [WARM, 'setting n99; setting one more']); assert.deepEqual(news(g, { bad: ['n99', 'one more'], tC: HEAT + 1 }), []); quiet(g);
});

test('box: a state that still goes on 30 days after it was marked seen is told once more, as its row goes then', () => {
  const g = gate(), still = () => { const told = news(g, { bad: ['a'] }); g.boxes.tick(); return told; }; assert.deepEqual(still(), ['setting a']); still(); g.clock.pass(30 * DAY); assert.deepEqual(still(), []); g.clock.pass(H + 1); assert.deepEqual(still(), []); assert.deepEqual(still(), ['setting a']); assert.deepEqual(still(), []); quiet(g);
});

test('box: what a Shelly says of what was told before counts for nothing', () => {
  const g = gate(), mine = { causes: { settings: ['setting a', GUARD], battery: [BUTTON] } }; assert.deepEqual(news(g, { bad: ['a'], ...mine }), ['setting a']); assert.deepEqual(news(g, { bad: ['a'], guard: false, ...mine }), [`${GUARD}; setting a`]); assert.deepEqual(news(g, { causes: 5 }), []); assert.deepEqual(news(g, { batteries: { button: 5 }, causes: null }), [BUTTON]); quiet(g);
  for (const causes of [undefined, 5, [], { settings: [] }, { battery: [] }]) { const h = gate(); h.db.prepare('update boxes set status = ?').run(JSON.stringify({ fw: '2.2.1', causes })); h.make(); assert.deepEqual(news(h, { guard: false, batteries: { button: 5 } }), [BUTTON, GUARD], 'as an older server had it'); quiet(h); }
});

test('box: settings that aren\'t read: told after 3 minutes', () => {
  const g = gate(), read = (ms, bad) => { const told = news(g, { bad }); g.clock.pass(ms); return told; }, CANT = 'its settings can\'t be read'; for (let i = 0; i < 4; i++) assert.deepEqual(read(M, null), []); assert.deepEqual(read(M, null), [CANT]);
  g.make(); for (let i = 0; i < 6; i++) assert.deepEqual(read(M, null), [], 'it goes on, also after a restart'); assert.deepEqual(read(M, []), []); for (let i = 0; i < 4; i++) assert.deepEqual(read(M, null), []); assert.deepEqual(read(M, null), [CANT], 'again'); const h = gate(); for (let i = 0; i < 9; i++) { h.alive({ bad: i % 3 ? null : [] }); h.clock.pass(90 * S); } assert.deepEqual(h.kinds(), []); quiet(g);
});

test('box: each start of its program by the guard', () => {
  const g = gate(); g.alive({ from: 20000, starts: 2 }); assert.deepEqual(g.kinds(), []); g.alive({ from: 20001, starts: 3 }); assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.text]), [['program', 'its program had stopped and was started again']]); for (let i = 0; i < 3; i++) g.alive({ from: 20001, starts: 3 }); g.make(); g.alive({ from: 20001, starts: 3 }); assert.equal(g.kinds().length, 1); g.alive({ from: 20001, starts: 4 }); assert.equal(g.kinds().length, 2); g.alive({ from: 90000, starts: 4 }); assert.equal(g.kinds().length, 3); g.alive({ from: 900, starts: 5 }); assert.equal(g.kinds().length, 3);
  const first = gate({ on: false }); first.alive({ from: 50000 }); assert.deepEqual(first.kinds(), ['program']); quiet(g);
});

test('box: another firmware than before, also while we were away: told once', () => {
  const g = gate(); g.alive({ fw: '2.2.2' }); g.make(); g.alive({ fw: '2.2.2' }); assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.text]), [['firmware', 'its firmware is 2.2.2 now, and was 2.2.1']]); g.alive({ fw: '"x"\n' }); assert.deepEqual(g.boxes.alerts().map((a) => a.text).slice(1), ['its firmware is "x"_ now, and was 2.2.2']); quiet(g);
});

test('box: connected, but its program says nothing for 3 minutes; not while our own line was down', () => {
  const g = gate(), silent = (ms) => { for (let i = 0; i < ms; i += 30 * S) { g.clock.pass(30 * S); g.boxes.tick(); } return g.kinds(); }; assert.deepEqual(silent(180 * S), []); assert.deepEqual(silent(30 * S), ['silent']); assert.deepEqual(silent(H), ['silent']); g.boxes.seen(ID, 'silent'); assert.deepEqual(silent(H), []); g.alive(); assert.deepEqual(silent(180 * S), [], 'from its last word'); assert.deepEqual(silent(30 * S), ['silent']); assert.equal(g.boxes.alerts()[0].text, 'as far as the broker knows it is connected, but its program says nothing');
  const line = gate(); line.boxes.line(false); line.clock.pass(H); line.boxes.tick(); assert.deepEqual(line.kinds(), []); line.boxes.line(true); line.boxes.line(true); line.boxes.tick(); line.clock.pass(180 * S); line.boxes.tick(); assert.deepEqual(line.kinds(), []); line.boxes.line(true); line.clock.pass(1); line.boxes.tick(); assert.deepEqual(line.kinds(), ['silent']);
  const off = gate(); off.online('false'); off.clock.pass(H); off.boxes.tick(); assert.deepEqual(off.kinds(), []); off.online('true'); off.clock.pass(180 * S); off.boxes.tick(); assert.deepEqual(off.kinds(), []); off.clock.pass(1); off.boxes.tick(); assert.deepEqual(off.kinds(), ['silent']); const never = gate({ on: false }); never.clock.pass(H); never.boxes.tick(); assert.deepEqual(never.kinds(), []); quiet(g);
});

test('box: three presses in a row that came to nothing though it was on', () => {
  for (const bad of [{ reply: null }, { reply: { bad: ['x'] } }, { done: { why: 'late' } }, { done: null }, { done: { why: 'switch' } }]) {
    const g = gate(), go = (o) => { g.tap(o); g.pass(M); }; go(bad); go(bad); go(); go(bad); go(bad); assert.deepEqual(g.kinds(), [], JSON.stringify(bad)); go({ done: { why: 'busy' } }); go({ allowed: () => false }); assert.deepEqual(g.kinds(), []); go(bad); assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.text, a.ended]), [['presses', 'three presses in a row came to nothing', null]]); go(bad); assert.equal(g.kinds().length, 1); go(); assert.notEqual(g.boxes.alerts()[0].ended, null); go(bad); go(bad); assert.equal(g.kinds().length, 1); go(bad); assert.equal(g.kinds().length, 2); quiet(g);
  }
  const off = gate({ on: false }); for (let i = 0; i < 5; i++) off.why(); assert.deepEqual(off.kinds(), []);
});

test('box: a press that closed the contact, heard of only after our own answer: it opened, so it isn\'t one that came to nothing', () => {
  const g = gate(), late = () => { const t = g.tap({ done: null }); g.clock.pass(DONE_MS); assert.deepEqual(t.answer, { why: 'not_pressed' }); g.clock.pass(S); return t.n; };
  for (let i = 0; i < 4; i++) { g.up('done', { n: late(), ok: true }); g.pass(M); } assert.deepEqual(g.kinds(), []); late(); g.pass(M); late(); g.pass(M); const n = late(); assert.deepEqual(g.boxes.alerts().map((a) => [a.kind, a.ended]), [['presses', null]]); g.up('done', { n, why: 'late' }); assert.equal(g.boxes.alerts()[0].ended, null);
  g.pass(M); g.up('done', { n: late(), ok: true }); assert.equal(g.boxes.alerts()[0].ended, g.clock.now()); g.pass(M); late(); g.pass(M); late(); assert.equal(g.kinds().length, 1, 'counted from the start again'); quiet(g);
});

test('box: three taps in a row that came late, or two and a press that came to nothing: our own clock may be off', () => {
  const g = gate(), { late } = g.boxes.svc, texts = () => g.boxes.alerts().map((a) => [a.kind, a.text, a.ended]), LATE = 'three presses in a row came to nothing, the last one as it came late: the phone\'s clock or ours may be off'; g.sent.length = 0;
  late(ID); late(ID); assert.equal(g.why(), 'ok'); g.pass(M); late(ID); late(ID); late(OTHER); assert.deepEqual(texts(), []); late(ID); assert.deepEqual(texts(), [['presses', LATE, null]]); for (let i = 0; i < 5; i++) late(ID); assert.equal(texts().length, 1); g.pass(S); assert.equal(g.why(), 'ok'); assert.deepEqual(texts(), [['presses', LATE, g.clock.now()]]);
  g.pass(M); late(ID); late(ID); g.tap({ reply: null }); g.pass(M); assert.equal(texts().at(-1)[1], 'three presses in a row came to nothing'); late(ID); assert.equal(texts().at(-1)[1], `three presses in a row came to nothing; ${LATE}`); assert.equal(texts().length, 2);
  g.boxes.seen(ID, 'presses'); for (let i = 0; i < 3; i++) { late(ID); g.tap({ reply: null }); g.pass(M); } assert.deepEqual(texts(), [], 'we know that nobody can open it, whatever the reason'); quiet(g);
  g.boxes.end(ID); late(ID); assert.deepEqual(g.sent.filter(([, what]) => what !== 'ok').map(([, what]) => what), ['ask', 'press', 'ask', 'press', 'ask', 'ask', 'ask', 'ask'], 'nothing goes to the gate for a late one'); const full = gate(); full.db.exec("create trigger no before insert on box_alerts begin select raise(abort, 'the disk is full'); end"); for (let i = 0; i < 3; i++) full.boxes.svc.late(ID); assert.deepEqual(full.logged, ['boxes: the disk is full']);
});

test('box: "seen" marks exactly what it shows', () => {
  const g = gate(); g.boxes.add({ id: OTHER, name: 'Another', sensor: null }); const o = (id) => ({ list: [{ id, by: 'other', from: 'x', ms: 1 }] }); g.alive(o('a')); g.alive({ ...o('b'), err: 'x' }); g.up('alive', { starts: 1, stored: true, guard: true, bad: [], ...o('c') }, { id: OTHER }); assert.equal(g.boxes.alerts().length, 4); const seen = g.boxes.seen(ID, 'closing'); assert.deepEqual(seen.map((a) => a.closing), ['a', 'b']); g.alive(o('d')); assert.deepEqual(g.boxes.alerts().map((a) => [a.box, a.kind, a.closing]), [[ID, 'closing', 'd'], [ID, 'settings', null], [OTHER, 'closing', 'c']]); assert.deepEqual(g.boxes.seen(ID, 'heat'), []); assert.deepEqual(g.boxes.seen(OTHER, 'closing').map((a) => a.closing), ['c']);
});

test('box: rows go after 30 days, alerts 30 days after they were seen', () => {
  const g = gate(), n = () => ['presses', 'closings', 'alerts'].map((t) => g.db.prepare(`select count(*) as n from box_${t}${t === 'alerts' ? " where kind = 'closing'" : ''}`).get().n), later = (ms) => { g.clock.pass(ms); g.boxes.tick(); return n(); };
  g.why(); g.alive({ list: [{ id: 'o', by: 'other', from: 'x', ms: 1 }] }); assert.deepEqual(later(30 * DAY), [1, 1, 1]); g.boxes.seen(ID, 'closing'); assert.deepEqual(later(H - 1), [1, 1, 1], 'once an hour is enough'); assert.deepEqual(later(1), [0, 0, 1]); assert.deepEqual(later(30 * DAY - H), [0, 0, 1]); assert.deepEqual(later(H), [0, 0, 0]); quiet(g);
});

test('box: added, ended, forgotten', () => {
  const g = gate(); for (const b of [{ id: 'x', name: 'a' }, { id: OTHER, name: '' }, { id: OTHER }, { id: OTHER, name: 7 }, { id: OTHER, name: 'a', sensor: 'x' }, {}]) assert.throws(() => g.boxes.add(b), { message: 'a box needs an id, a name and the kind of its sensor' }); assert.throws(() => g.boxes.add({ id: ID, name: 'again' }), /UNIQUE/); const t = g.tap({ reply: null }); g.boxes.end(ID); assert.deepEqual(t.answer, { why: 'offline' }); assert.equal(g.why(), 'offline'); g.sent.length = 0; g.alive(); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }); assert.equal(g.sent.length, 0); assert.equal(g.boxes.svc.isOn(ID), false); assert.notEqual(g.boxes.list()[0].ended, null); g.make(); assert.equal(g.why(), 'offline'); g.boxes.end(ID); g.online('false'); g.clock.pass(H); g.boxes.tick(); assert.deepEqual(g.kinds(), []);
  g.boxes.forget(ID); assert.deepEqual(g.boxes.list(), []); assert.equal(g.boxes.presses(ID).length, 0); g.make(); assert.deepEqual(g.boxes.list(), []); g.boxes.add({ id: OTHER, name: 'Plain' }); g.boxes.end(OTHER); assert.equal(g.boxes.list()[0].ended, g.clock.now()); const u = gate(), v = u.tap({ done: null }); u.boxes.end(ID); assert.deepEqual(v.answer, { why: 'not_pressed' }); quiet(g);
});

test('box: the list of them', () => {
  const g = gate({ on: false, step: true }), plain = { id: OTHER, name: 'Plain', step: false, sensor: null, button: null, ended: null, connected: null, since: null, on: false, heard_at: null, status: null }, t = g.clock.now(); g.boxes.add({ id: OTHER, name: 'Plain' });
  assert.deepEqual(g.boxes.list(), [{ ...plain, id: ID, name: 'Our gate', step: true, sensor: 'wired', button: true }, plain]); g.online('true'); g.alive(); g.boxes.button(ID, false); const [b] = g.boxes.list(); assert.deepEqual({ ...b, status: b.status.sensor }, { ...plain, id: ID, name: 'Our gate', step: true, sensor: 'wired', button: false, connected: true, since: t, on: true, heard_at: t, status: 'closed' }); assert.equal('list' in b.status, false);
  g.clock.pass(FRESH_MS + 1); assert.equal(g.boxes.list()[0].on, false); g.alive(); g.boxes.end(ID); assert.equal(g.boxes.list()[0].on, false); g.make(); assert.deepEqual(g.boxes.list()[1], plain);
});

test('box: it answers the code that decides who may press as a hub does', async () => {
  const g = gate(), people = { membership: () => ({ name: 'Dana' }) }, press = createPress(g.db, people, g.boxes.svc, { now: g.clock.now }), tap = (o) => press.pressAs({ home: ID, gate: 'gate', person: 'p1', name: 'Dana', method: 'app', allowed: () => true, ...o });
  const go = async (o, reply = { pass: '1-1', sensor: 'closed' }, done = { ok: true }) => { g.sent.length = 0; const a = tap(o); for (let i = 0; i < 9; i++) await null; const n = g.sent.find(([, what]) => what === 'ask')?.[2].n; if (n && reply) g.up('pass', { n, ...reply }); if (g.sent.some(([, what]) => what === 'press')) g.up('done', { n, ...done }); return a; };
  assert.deepEqual(await go(), { ok: true }); assert.equal(g.boxes.presses(ID)[0].person, 'p1'); assert.equal(g.boxes.presses(ID)[0].name, 'Dana'); g.pass(3 * S); assert.deepEqual(await go({}, undefined, { why: 'switch' }), { why: 'not_pressed' }); g.pass(3 * S); assert.deepEqual(await go({}, { bad: ['x'] }), { why: 'offline' }); assert.deepEqual(await go({ gate: 'x' }), { status: 403, why: 'not a gate for people' }); assert.deepEqual(await go({ allowed: () => 'revoked' }), { status: 401, why: 'revoked' });
  g.clock.pass(FRESH_MS + 1); assert.deepEqual(await go(), { why: 'offline' }); assert.equal(g.sent.length, 0); assert.deepEqual(press.logOf(ID).map((r) => r.why).sort(), ['not a gate for people', 'not_pressed', 'offline', 'offline', 'ok', 'revoked']);
  // The list of gates: a step-by-step gate only with a wired sensor; away: offline.
  const list = async (b) => { const signed = { ok: true, person: { id: 'p1' }, homes: [{ home: ID }], pendingHomes: [] }, gates = createGates({ verify: () => signed, stillSigned: () => true, roleNow: () => 'member', homeName: () => 'Home' }, b.boxes.svc, { now: b.clock.now }); let out; const req = { method: 'GET', url: '/v1/people/home', headers: {}, on: (e, f) => { if (e === 'end') setImmediate(f); return req; }, async *[Symbol.asyncIterator]() {} }; await gates.handle(req, {}, { send: (_, status, body) => { out = [status, body]; } }); return out; };
  assert.deepEqual(await list(gate({ step: true })), [200, { homes: [{ home: ID, name: 'Home', role: 'member', gates: [{ key: 'gate', name: 'Our gate' }] }] }]); for (const sensor of [null, 'bluetooth']) assert.deepEqual((await list(gate({ step: true, sensor })))[1].homes[0].gates, []); assert.equal((await list(gate({ sensor: null })))[1].homes[0].gates.length, 1); assert.deepEqual((await list(gate({ on: false })))[1].homes[0], { home: ID, name: 'Home', role: 'member', gates: [], offline: true });
  g.alive(); assert.deepEqual(await g.boxes.svc.ping(ID), { hub: g.clock.now(), gates: [{ key: 'gate', name: 'Our gate', people: true }], at: g.clock.now() }); await assert.rejects(g.boxes.svc.ping(OTHER), (e) => e.code === 'away' && e.message === 'away'); assert.equal(g.boxes.svc.isOn(OTHER), false); assert.equal(g.boxes.svc.isOn(ID), true);
});

test('box: on a disk, with a second connection that holds the database: answered, and nothing is sent that isn\'t written down', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-box-')), file = path.join(dir, 'x.db');
  try {
    const g = gate({ db: new DatabaseSync(file) }); g.db.exec('pragma busy_timeout = 20'); const t = g.tap({ reply: null }), holds = new DatabaseSync(file); holds.exec('begin immediate'); g.up('pass', { n: t.n, pass: '1-1', sensor: 'closed' }); assert.deepEqual(t.answer, { why: 'offline' }); assert.ok(!g.sent.some(([, what]) => what === 'press')); assert.deepEqual(g.alive({ list: [{ id: 'o', by: 'other', from: 'x', ms: 1 }] }), { button: true, got: [] }); holds.exec('rollback'); holds.close(); assert.equal(g.why(), 'ok'); assert.deepEqual(g.alive({ list: [{ id: 'o', by: 'other', from: 'x', ms: 1 }] }).got, ['o']); g.db.close();
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});
