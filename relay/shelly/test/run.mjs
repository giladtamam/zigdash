// node relay/shelly/test/run.mjs : the cases the Shelly's two programs must pass, as they are built.
import assert from 'node:assert/strict';
import { clean, device, guarded, listener, lose, made, seal, single, status } from './fake.mjs';
import { pressed, rules } from './rules.mjs';

let n = 0;
const M1 = 60000, only = process.argv[2]; // only the cases with this in their name
const ok = (name, f) => { if (only && !name.includes(only)) return; f(); clean(); n++; console.log('ok', name); };
// bthome.io's own example: these packets are sealed as the standard says.
assert.equal(seal('02ca0903bf13', 0x00112233).toString('hex'), '41e445f3c9962b332211006c7c4519');

// ---- a press from the app
ok('5.0 s after its pass a press closes; after 5.001 s it is late', () => {
  const d = device(); let a = d.ask('a'); d.pass(5000); assert.deepEqual(d.press('a', a.pass), { n: 'a', ok: true });
  d.pass(10000); a = d.ask('b'); d.pass(5001); assert.equal(d.press('b', a.pass).why, 'late'); assert.equal(d.ons, 1);
});
ok('a pass works once; a wrong one and an older one are late', () => {
  const d = device(); const a = d.ask('a'); d.press('a', a.pass); const said = d.sent.length; d.press('a', a.pass); assert.equal(d.sent.length, said, 'the same again: it has its answer');
  const b = d.ask('b'), c = d.ask('c'); assert.equal(d.press('b', b.pass).why, 'late'); assert.equal(d.press('c', 'x').why, 'late');
  assert.equal(d.press('b', c.pass).why, 'late', 'the pass of another press'); d.pass(4000); assert.equal(d.press('c', c.pass).ok, true); assert.equal(d.ons, 2);
});
ok('each message comes twice: one pass, the contact closes once, and one answer, also to one that is refused', () => {
  for (const lag of [0, 60]) {
    const d = device({ twice: true, lag, STEP: true }), a = d.ask('a'); assert.deepEqual(d.sent, [['pass', a], ['pass', a]]); d.press('a', a.pass); d.pass(M1); assert.deepEqual(d.sent.slice(2), [['done', { n: 'a', ok: true }]]); assert.equal(d.ons, 1);
    const b = d.ask('b'); d.sensor = 'open'; d.press('b', b.pass); assert.deepEqual(d.sent.slice(5), [['done', { n: 'b', why: 'may_be_open' }]]); d.sensor = 'closed'; d.press('b', b.pass); assert.equal(d.sent.length, 6, 'used up');
    const c = d.ask('c'); d.pass(4000); assert.deepEqual(d.ask('c'), c); d.pass(1001); assert.equal(d.press('c', c.pass).why, 'late', 'its 5 s began with the first ask'); d.pass(3000); assert.equal(d.ons, 1);
  }
});
ok('after a restart an old pass is nothing', () => { const a = device().ask('a'); const e = device(); assert.equal(e.press('a', a.pass).why, 'late'); assert.equal(e.ons, 0); });
ok('settings not read or wrong: no pass, no press, no button', () => {
  const d = device(); d.settings(false); assert.deepEqual(d.ask('a').bad, ['switch:0.in_mode']); assert.equal(d.hear(single(1, 5)), 0); assert.equal(d.ons, 0);
});
ok('settings wrong in between: a pass given before is nothing, also once they are right again', () => {
  const d = device(); const a = d.ask('a'); d.settings(false); assert.equal(d.press('a', a.pass).why, 'late');
  const b = device(); const p = b.ask('a'); b.settings(false); b.settings(true); b.pass(1000); assert.equal(b.press('a', p.pass).why, 'late'); assert.equal(b.ons, 0);
});
ok('an ask or a press with no number of its own: nothing', () => { const d = device(); d.ask(''); d.ask(undefined); d.press('', 'x'); d.press(undefined, undefined); d.send('ask', 'null'); d.send('press', '7'); assert.equal(d.sent.length, 0); assert.equal(d.ons, 0); });
ok('it opens by itself after 1 s', () => { const d = device(); d.press('a', d.ask('a').pass); d.pass(999); assert.equal(d.contact, true); d.pass(1); assert.equal(d.contact, false); });
ok('the contact did not close: told as switch', () => { const d = device(); const a = d.ask('a'); d.broken = true; assert.equal(d.press('a', a.pass).why, 'switch'); });
ok('the third OFF comes 3 s after a press, and never cuts the next one short', () => {
  const d = device({ layers: 1 }); d.press('a', d.ask('a').pass); d.pass(2999); assert.equal(d.contact, true); d.pass(1); assert.equal(d.contact, false);
  d.press('b', d.ask('b').pass); assert.equal(d.contact, true); d.pass(2999); assert.equal(d.contact, true); d.pass(1); assert.equal(d.contact, false); assert.equal(d.run('!jobs.contact'), true);
  for (const i of [0, 600, 1600]) { // each timer of the press before was late
    d.press(`c${i}`, d.ask(`c${i}`).pass); d.move(false, 'x')(); d.pass(i); d.t += 3000 - i; d.press(`e${i}`, d.ask(`e${i}`).pass); d.pass(2999); assert.equal(d.contact, true, String(i)); d.pass(1); assert.equal(d.contact, false);
  }
  const e = device(); e.pass(5000); const rest = e.s.running.get(1).timers.size; e.press('a', e.ask('a').pass); e.pass(499); e.t += 201; e.pass(2300); e.press('b', e.ask('b').pass); assert.equal(e.s.running.get(1).timers.size, rest + 2, 'the old one, still to come, is taken back: one for the contact, one for a status');
});

// ---- the limits, in the hub's order
ok('step-by-step: only while closed, and 60 s after any closing, the button too', () => {
  const d = device({ STEP: true }); let a = d.ask('a'); d.sensor = 'open'; assert.equal(d.press('a', a.pass).why, 'may_be_open');
  d.sensor = 'unknown'; assert.equal(d.press('x', d.ask('x').pass).why, 'may_be_open');
  d.sensor = 'closed'; assert.equal(d.hear(single(1, 1)), 1); d.pass(59000); assert.equal(d.press('b', d.ask('b').pass).why, 'busy'); d.pass(1000); assert.equal(d.press('c', d.ask('c').pass).ok, true);
});
ok('limit before busy before may_be_open, as on the hub', () => {
  const d = device({ STEP: true }); assert.equal(d.hear(single(1, 1)), 1); d.pass(10000); d.sensor = 'open'; assert.equal(d.press('a', d.ask('a').pass).why, 'busy');
  const e = device({ STEP: true }); for (let i = 0; i < 20; i++) { e.pass(60000); assert.equal(e.press('a' + i, e.ask('a' + i).pass).ok, true); }
  e.sensor = 'open'; assert.equal(e.press('z', e.ask('z').pass).why, 'limit');
});
ok('20 an hour each, counted apart', () => {
  const d = device(); for (let i = 0; i < 21; i++) { d.pass(3000); const r = d.press('a' + i, d.ask('a' + i).pass); assert.equal(i < 20 ? r.ok : r.why, i < 20 ? true : 'limit'); }
  for (let i = 0; i < 21; i++) { d.pass(3000); assert.equal(d.hear(single(i, i + 1)), i < 20 ? 1 : 0); } d.pass(3400000); assert.equal(d.press('y', d.ask('y').pass).why, 'limit'); assert.equal(d.hear(single(50, 50)), 0); d.pass(200000); assert.equal(d.press('z', d.ask('z').pass).ok, true); assert.equal(d.run('presses.app.length'), 20);
  const u = device(), from = u.t, one = (n) => { const r = u.press(n, u.ask(n).pass); return r.why ?? r.ok; }; assert.equal(one('a'), true); u.pass(600000); for (let i = 0; i < 19; i++) { assert.equal(one('b' + i), true); u.pass(4000); } u.pass(from + 3599999 - u.t); assert.equal(one('c'), 'limit'); u.pass(1); assert.equal(one('d'), true, 'the hour is that of the oldest of the 20'); assert.equal(one('e'), 'limit');
});
ok('a start counts as a closing: 3 s, and 60 s on a step-by-step gate', () => {
  const d = device({ settled: false }); assert.equal(d.hear(single(1, 1)), 0); d.pass(3000); assert.equal(d.hear(single(2, 2)), 1);
  const e = device({ STEP: true, settled: false }); e.pass(59999); assert.equal(e.press('a', e.ask('a').pass).why, 'busy'); e.pass(1); assert.equal(e.press('b', e.ask('b').pass).ok, true);
});
ok('the running time starts over: the waits and the 20 an hour hold, an old pass is nothing', () => {
  const d = device({ STEP: true, t: 4294900000 }); d.press('a', d.ask('a').pass); const p = d.ask('p'); d.jump(204);
  assert.equal(d.press('p', p.pass).why, 'late'); assert.equal(d.press('b', d.ask('b').pass).why, 'busy'); d.pass(59999); assert.equal(d.press('c', d.ask('c').pass).why, 'busy'); d.pass(1); assert.equal(d.press('d', d.ask('d').pass).ok, true);
  const e = device({ t: 4294800000 }); for (let i = 0; i < 20; i++) { e.pass(3000); e.hear(single(i, i + 1)); } assert.equal(e.ons, 20); e.jump(100); e.pass(3000); assert.equal(e.hear(single(30, 30)), 0); e.pass(3600000); assert.equal(e.hear(single(31, 31)), 1);
});

// ---- the button
ok('on a step-by-step gate each press is the next step, whatever the sensor says, 3 s apart', () => { const d = device({ STEP: true, sensor: 'open' }); assert.equal(d.hear(single(1, 1)), 1); d.pass(2999); assert.equal(d.hear(single(2, 2)), 0); d.pass(1); assert.equal(d.hear(single(3, 3)), 1); });
ok('heard again, older, changed, another key, not encrypted, double press, junk: nothing; a new press works', () => {
  const d = device(); const p = single(7, 100); assert.equal(d.hear(p), 1); d.pass(60000);
  const c = Buffer.from(single(8, 102)); c[3] ^= 1;
  const bad = [p, single(6, 99), c, single(8, 102, { key: '00'.repeat(16) }), Buffer.from('4000093a01000000000000', 'hex'), seal('00093a02', 103)];
  for (let len = 0; len < 24; len++) bad.push(Buffer.alloc(len, 0x41));
  for (const b of bad) assert.equal(d.hear(b), 0); d.run('onButton(undefined); onButton(null); onButton(7)'); assert.equal(d.ons, 1); assert.equal(d.hear(single(10, 104)), 1);
});
ok('a repeat of a press does nothing: next to it, after its status, after a double press, after a restart', () => {
  for (const between of [[], [status(8, 101)], [seal('0164', 101)], [seal('000801643a02', 101)]]) {
    const store = new Map(); const d = device({ store }); assert.equal(d.hear(single(7, 100)), 1); for (const b of between) assert.equal(d.hear(b), 0);
    d.pass(4000); assert.equal(d.hear(single(7, 102)), 0); const e = device({ store }); assert.equal(e.hear(single(7, 103)), 0); assert.equal(e.hear(single(9, 104)), 1);
  }
});
ok('back after days: a new press with the same id opens, one within 256 packets is the same press', () => { const d = device(); assert.equal(d.hear(single(7, 100)), 1); d.pass(64 * 3600000); assert.equal(d.hear(single(7, 300)), 0); assert.equal(d.hear(status(9, 340)), 0); assert.equal(d.hear(single(7, 356)), 1); });
ok('its first packet ever, right after it was set up, and numbers that need more than two bytes', () => { const d = device({ setUp: false }); d.run('setUpButton()'); assert.equal(d.hear(single(0, 0)), 1); for (const [id, c] of [[1, 65535], [2, 65536], [3, 16777215], [4, 16777216], [5, 4294967295]]) { d.pass(4000); assert.equal(d.hear(single(id, c)), 1, String(c)); d.pass(4000); assert.equal(d.hear(single(id + 100, c - 1)), 0); } });
ok('what was sent before its last status counts no more', () => { const d = device(); const missed = single(4, 20); assert.equal(d.hear(status(5, 21)), 0); assert.equal(d.hear(missed), 0); assert.equal(d.hear(single(6, 22)), 1); });
ok('a press while it has to wait is used up, and the next one works', () => { const d = device(); d.press('a', d.ask('a').pass); d.pass(1000); const p = single(1, 1); assert.equal(d.hear(p), 0); d.pass(2000); assert.equal(d.hear(single(1, 2)), 0); assert.equal(d.hear(single(2, 3)), 1); });
ok('its store wiped or spoiled: it does not count until it is set up again', () => { for (const v of [null, '', 'x', 'null', '7', '{}', '{"at":1,"id":1}', '[]']) { const store = new Map(v === null ? [] : [['heard', v]]); const d = device({ store, setUp: false }); assert.equal(d.hear(single(1, 1)), 0); d.run('setUpButton()'); assert.equal(d.hear(single(2, 2)), 1); } });
ok('a press with no id: nothing', () => { assert.equal(device().hear(seal('01643a01', 1)), 0); });
ok('a press the Shelly never heard can be played once', () => { const d = device(); const p = single(3, 50); assert.equal(d.hear(p), 1); d.pass(9000); assert.equal(d.hear(p), 0); });
ok('an empty answer: nothing', () => { const d = device(); d.send('ok', 'null'); assert.equal(d.events.length, 0); });
ok('switched off and on by the server, also through a restart; a press made while it was off stays used up', () => {
  const store = new Map(); const d = device({ store }); d.ok({ button: false }); assert.equal(d.hear(single(1, 1)), 0); const e = device({ store }); assert.equal(e.hear(single(2, 2)), 0);
  e.ok({ button: true }); assert.equal(e.hear(single(2, 3)), 0); assert.equal(e.hear(single(3, 4)), 1); e.ok({}); e.pass(3000); assert.equal(e.hear(single(4, 5)), 1); assert.deepEqual(e.events, ['zg_ok', 'zg_ok']);
});

ok('an answer that says nothing of the button changes nothing: one switched off stays off', () => { const d = device(); d.ok({ button: false }); for (const m of [{}, { no: 3 }, { button: null }, { button: 'true' }, { button: 1 }]) d.ok(m); assert.equal(d.hear(single(1, 1)), 0); d.ok({ button: true }); assert.equal(d.hear(single(2, 2)), 1); });

// ---- the closings
const M2 = 120000, at = 1797366061, N = 'abcdefghijklmnopqrstuv'; // a press's number has 22 characters
const rows = (s) => [...s.rows.values()], list = (d) => d.kept().list.filter((c) => c.by !== 'store');
const told = (s) => rows(s).filter((r) => s.alerts.has(r.id) && r.by !== 'store').length; // closings with an alert
/** A device whose new store the server has heard of. */
const known = (o = {}) => { const d = device(o), s = listener(); d.ok(s.hear(d.closings())); assert.equal(d.kept().list.length, 0); return [d, s]; };
ok('each closing is noted with who closed it, how long after its pass and for how long, whichever the Shelly tells first', () => {
  for (const t of ['before', 'after']) {
    const [d] = known({ told: t }); const a = d.ask(N); d.pass(1200); d.press(N, a.pass); d.pass(5000); d.clock = at; d.hear(single(1, 1)); d.pass(5000); d.strange();
    const k = list(d), ids = new Set(k.map((c) => c.id)); assert.equal(ids.size, 3); assert.equal(k[0].id, N);
    assert.deepEqual(k.map(({ id, ...c }) => c), [{ by: 'app', at: null, after: 1200, ms: 1000 }, { by: 'button', at, ms: 1000 }, { by: 'other', at, from: 'WS_in', ms: 1000 }]);
  }
});
ok('a closing by something else starts the waits too: 60 s on a step-by-step gate', () => { const d = device({ STEP: true }); d.strange(); assert.equal(d.hear(single(1, 1)), 0); d.pass(58999); assert.equal(d.press('a', d.ask('a').pass).why, 'busy'); d.pass(1); assert.equal(d.press('b', d.ask('b').pass).ok, true); });
ok('a press that did not close the contact does not claim the next closing', () => {
  const [d, s] = known(); const a = d.ask('a'); d.broken = true; d.press('a', a.pass); d.broken = false; d.strange(); assert.equal(list(d)[0].by, 'other'); s.hear(d.closings()); assert.equal(told(s), 1);
});
ok('the contact closes a moment after the answer, told or not: the server hears ok, and the closing is the press\'s', () => {
  for (const drops of [() => false, () => true]) for (const lag of [1, 300, 499]) {
    const [d, s] = known({ lag, drops }); const a = d.ask('a'); d.press('a', a.pass); assert.equal(d.sent.at(-1)[0], 'pass', 'no answer before its closing is seen'); d.pass(3000);
    assert.deepEqual(d.sent.at(-1), ['done', { n: 'a', ok: true }]); s.hear(d.closings()); assert.deepEqual(rows(s).slice(1).map((r) => [r.id, r.by]), [['a', 'app']]); assert.ok(rows(s)[1].ms >= 1000 && rows(s)[1].ms <= 1500); assert.equal(told(s), 0);
  }
});
ok('it closes more than half a second after the command: not confirmed, nobody\'s, and told', () => {
  const [d, s] = known({ lag: 501 }); const a = d.ask('a'); d.pass(5000); d.press('a', a.pass); d.pass(3000); assert.deepEqual(d.sent.at(-1), ['done', { n: 'a', why: 'switch' }]); s.hear(d.closings()); assert.deepEqual(rows(s).slice(1).map((r) => [r.by, r.ms]), [['other', 1000]]); assert.equal(told(s), 1);
});
ok('a contact that flaps for an hour doesn\'t fill the memory, and the waits still hold', () => {
  const d = device(); for (let i = 0; i < 1800; i++) { d.strange(); d.pass(1000); } assert.ok(d.run('presses.app.length + presses.button.length') <= 40); assert.equal(d.press('a', d.ask('a').pass).why, 'busy'); d.pass(3000); assert.equal(d.press('b', d.ask('b').pass).ok, true); assert.equal(d.kept().list.length, 8);
});
ok('a button\'s press that doesn\'t close the contact: nobody is told of it, and it doesn\'t claim the next closing', () => { const [d] = known(); d.broken = true; d.hear(single(1, 1)); d.pass(1000); d.broken = false; assert.equal(d.sent.length, 0); d.strange(); assert.deepEqual(list(d).map((c) => c.by), ['other']); });
ok('the end of a closing by something else was not told: the next press is seen and confirmed all the same', () => {
  const [d] = known(); d.pass(5000); d.who = { by: 'other' }; d.move(true, 'WS_in')(); d.pass(1000); d.deaf = true; d.move(false, 'x')(); d.deaf = false; d.pass(2500); assert.equal(d.run('isClosed'), true); assert.equal(d.press('a', d.ask('a').pass).ok, true); d.pass(3000); assert.deepEqual(list(d).map((c) => c.by), ['other', 'app']);
});
ok('something else holds it closed: no press, and the next closing is not claimed', () => {
  const d = device(); d.who = { by: 'other' }; d.move(true, 'WS_in')(); d.pass(4000); assert.equal(d.press('a', d.ask('a').pass).why, 'switch'); assert.equal(d.hear(single(1, 1)), 0);
  d.move(false, 'x')(); d.strange(); assert.deepEqual(list(d).map((c) => c.by), ['other', 'other']);
});
ok('longer than 2.5 s, or stuck: told; while it is stuck each status says so and tells it to open', () => {
  const [l, s] = known({ layers: 1 }); l.press('a', l.ask('a').pass); l.pass(3000); s.hear(l.closings()); assert.equal(rows(s).at(-1).ms, 3000); assert.equal(told(s), 1);
  const [d, w] = known(); d.press('a', d.ask('a').pass); d.ok(w.hear(d.closings())); assert.equal(told(w), 0); d.stuck = true; d.pass(60000); d.ok(w.hear(d.closings())); assert.equal(told(w), 1, 'while it lasts'); assert.equal(d.contact, true);
  d.stuck = false; d.ok(w.hear(d.closings())); assert.equal(d.contact, false); d.ok(w.hear(d.closings())); assert.equal(rows(w).at(-1).ms, 60000); assert.equal(told(w), 1); assert.equal(rows(w).length, 2);
});
ok('a strange name of the source doesn\'t keep a closing from being stored and told', () => {
  for (const source of ['caf\u00e9', '\u0001"\\\\', '\u0010\u001f', undefined, 7]) { const store = new Map(); let [d, s] = known({ store }); d.strange(source); d = device({ store }); s.hear(d.closings()); assert.equal(told(s), 1); assert.match(rows(s)[1].from, /^\w{1,20}$/); }
});
ok('a status that tells it to open does not leave the timer of the press before, which would cut the next one short', () => {
  const d = device(); d.press('a', d.ask('a').pass); d.stuck = true; d.pass(2600); d.stuck = false; d.closings(); assert.equal(d.contact, false); d.pass(395); assert.equal(d.run('!jobs.contact'), true);
});
ok('a power cut while it is closed: its length is not known, and that is told once', () => { const store = new Map(); let [d, s] = known({ store }); d.press('a', d.ask('a').pass); d.ok(s.hear(d.closings())); d = device({ store }); d.ok(s.hear(d.closings())); assert.equal(rows(s).at(-1).ms, null); assert.equal(told(s), 1); d = device({ store }); d.ok(s.hear(d.closings())); assert.equal(told(s), 1); });
ok('closed already when the program starts: a closing like any other, told, with its length, and the waits count it', () => {
  for (const down of [0, 900000]) {
    const [d, s] = known(); d.stop(); d.pass(down); d.who = { by: 'other' }; d.move(true, 'x'); d.pass(10000); d.start();
    d.ok(s.hear(d.closings())); assert.equal(told(s), 1, 'at the first status'); assert.equal(d.press('a', d.ask('a').pass).why, 'busy'); d.pass(5000); d.ok(s.hear(d.closings())); d.ok(s.hear(d.closings())); assert.equal(d.contact, false, 'told to open');
    const r = rows(s).at(-1); assert.equal(r.from, 'found closed'); assert.ok(r.ms > 0); assert.equal(told(s), 1);
  }
  const [e, w] = known(); e.stop(); e.who = { by: 'other' }; e.move(true, 'x'); e.start(); e.pass(1000); e.move(false, 'x')(); w.hear(e.closings()); assert.equal(told(w), 1, 'also when it opens before the first status'); assert.equal(rows(w).at(-1).ms, 1000);
});
ok('the program stops in the middle of a press and is started again: nobody saw the end of it; still closed, it is noted a second time', () => {
  const [d, s] = known(); d.press('a', d.ask('a').pass); d.pass(500); d.stop(); d.pass(30000); d.start(); d.ok(s.hear(d.closings())); assert.deepEqual(rows(s).slice(1).map((r) => [r.by, r.ms]), [['app', null]]); assert.equal(told(s), 1);
  const [e, w] = known(); e.press('a', e.ask('a').pass); e.pass(500); e.stop(); e.start(); e.pass(500); e.ok(w.hear(e.closings())); assert.deepEqual(rows(w).slice(1).map((r) => [r.by, r.ms]), [['app', null], ['other', 500]]);
});
ok('the Shelly tells nothing of our own presses: each is still noted, with who and how long', () => {
  for (const [layers, ms] of [[3, 1500], [1, 3000]]) { const [d] = known({ layers, drops: () => true }); for (let i = 1; i < 4; i++) { d.press('a' + i, d.ask('a' + i).pass); d.pass(3000); d.hear(single(i, i)); d.pass(3000); } assert.deepEqual(list(d).map((c) => [c.by, c.by === 'app' ? c.id : null, c.ms]), [1, 2, 3].flatMap((i) => [['app', 'a' + i, ms], ['button', null, ms]])); }
});
ok('it did not tell of a closing by something else: a status finds it if it is still closed', () => { const [d] = known(); d.who = { by: 'other' }; d.deaf = true; d.move(true, 'x'); assert.equal(d.closings().list.length, 1); assert.equal(list(d)[0].by, 'other'); d.pass(1000); d.move(false, 'x'); d.closings(); assert.equal(list(d)[0].ms, 1000); });
ok('its own count began again with the Shelly, and the program stopped before its first status: one it missed is still found', () => {
  const own = { n: 0, lasts: false }, store = new Map(), [d, s] = known({ own, store }); d.strange(); d.strange(); d.pass(4000); d.ok(s.hear(d.closings())); d.s.disconnect(); d.s.reboot(); d.pass(4000); assert.equal(d.hear(single(1, 1)), 1); d.pass(4000);
  d.stop(); d.strange(); d.start(); d.s.connect(); d.pass(3000); d.ok(s.hear(d.closings())); assert.deepEqual(rows(s).filter((r) => r.from === 'its own count').map((r) => r.many), [1]);
});
ok('the Shelly\'s own count: one that came and went while the program was down, or untold, is found and told once', () => {
  for (const lasts of [true, false]) {
    const own = { n: 41, lasts }; let store = new Map(), [d, s] = known({ store, own }); assert.equal(told(s), 0, 'the first time it only takes the count over');
    d.stop(); d.strange(); d.strange(); d.start(); d.ok(s.hear(d.closings())); assert.deepEqual(rows(s).slice(1).map((r) => [r.by, r.from, r.many, r.odd]), [['other', 'its own count', 2, 2]]); d.pass(60000); d.ok(s.hear(d.closings())); assert.equal(told(s), 1);
    d.deaf = true; d.strange(); d.deaf = false; d.hear(single(1, 1)); d.pass(3900); s.hear(d.closings()); assert.equal(told(s), 1, 'not compared while it has just moved'); d.pass(60000); d.ok(s.hear(d.closings())); d.ok(s.hear(d.closings())); assert.equal(told(s), 2); assert.equal(rows(s).at(-1).many, 1);
    d = device({ store, own, settled: false }); d.ok(s.hear(d.closings())); d.pass(4000); d.hear(single(2, 2)); d.pass(60000); d.ok(s.hear(d.closings())); assert.equal(told(s), 2, 'no false alarm after a restart');
    own.n++; if (lasts) { d = device({ store, own }); d.ok(s.hear(d.closings())); assert.equal(told(s), 3, 'one while the Shelly started'); }
    const before = told(s); own.n -= 2; d = device({ store, own }); d.ok(s.hear(d.closings())); assert.equal(told(s), before, 'it lost its last few with the power: that is no closing');
    d.stop(); d.strange(); d.start(); d.ok(s.hear(d.closings())); assert.equal(told(s), before + 1, 'and from there it counts on');
    own.n -= 2; d.pass(60000); d.closings(); d.stop(); d.strange(); d.strange(); d.start(); d.ok(s.hear(d.closings())); assert.equal(told(s), before + 2, 'also when it was reset while the program ran');
  }
  const own = { n: 5, lasts: true }, [f, v] = known({ own }); f.deaf = true; f.strange(); f.deaf = false; f.press('a', f.ask('a').pass); f.pass(500); f.stop(); f.start(); f.pass(70000); f.ok(v.hear(f.closings())); f.pass(5000); f.ok(v.hear(f.closings()));
  assert.equal(rows(v).filter((r) => r.from === 'its own count').reduce((sum, r) => sum + r.many, 0), 1, 'one that came untold is not hidden by one found closed at the start');
  const [e, w] = known(); e.stop(); e.strange(); e.start(); e.ok(w.hear(e.closings())); assert.equal(told(w), 0, 'a model with no count of its own can\'t know');
  const c = device({ own: { n: 41, lasts: true }, settled: false }), u = listener(); c.stop(); c.store.delete('closings'); c.who = { by: 'other' }; c.move(true, 'x'); c.start(); c.pass(1000); c.move(false, 'x')(); c.pass(500); c.strange(); c.pass(M2); c.ok(u.hear(c.closings())); c.strange(); c.pass(M2); c.ok(u.hear(c.closings())); assert.equal(rows(u).filter((r) => r.many > 0).length, 0, 'closed already at its first start ever: the count it finds later isn\'t taken for closings');
  const odd = { n: 5, lasts: true }, [g, v2] = known({ own: odd }); odd.n = undefined; g.hear(single(1, 1)); g.pass(M2); g.ok(v2.hear(g.closings())); assert.equal(told(v2), 0, 'a count with no number in it'); assert.equal(g.ons, 1);
});
ok('an outage: one nobody asked for, then 14 presses of the button and two restarts: all known, the last seven one by one, in one stored value', () => {
  const store = new Map(); let [d, s] = known({ store }); d.clock = at; d.strange('x'.repeat(300)); let c = 0;
  for (const presses of [5, 5, 4]) { for (let i = 0; i < presses; i++) { d.pass(4000); c++; assert.equal(d.hear(single(c, c)), 1); } d.pass(4000); d = device({ store }); d.clock = at; }
  const k = d.closings().list; assert.equal(k.length, 8); assert.deepEqual([k[0].many, k[0].odd], [8, 1]); assert.ok(k.slice(1).every((l) => l.by === 'button' && l.ms === 1000));
  d.ok(s.hear(d.closings())); assert.equal(s.alerts.get(k[0].id), 1); assert.equal(d.kept().list.length, 0);
  let most = 0; const big = (f) => { for (let i = 0; i < 9; i++) { f(i); most = Math.max(most, store.get('closings').length); } assert.equal(d.closings().stored, true); };
  big((i) => { d.pass(4000); const n = N.slice(1) + i, a = d.ask(n); d.pass(4999); d.stuck = true; d.press(n, a.pass); d.pass(86400000); d.stuck = false; d.closings(); });
  d = device({ store, t: 99999999999 }); d.clock = at; big(() => { d.pass(4000); d.who = { by: 'other' }; d.move(true, 'x'.repeat(300))(); d.pass(86400000); d.move(false, 'x')(); });
  assert.ok(most <= 850, String(most)); // of 1,024 console.log(`   the biggest stored value: ${most} bytes`);
});
ok('in a sum: how many of them weren\'t right. One that lasted too long, one whose end nobody saw, one that nobody asked for', () => {
  for (const [first, odd] of [[(d) => { d.hear(single(1, 1)); }, 0], [(d) => { d.stuck = true; d.hear(single(1, 1)); d.pass(2600); d.stuck = false; }, 1], [(d, store) => { d.hear(single(1, 1)); return device({ store }); }, 1], [(d) => { d.strange(); }, 1]]) {
    const store = new Map(); let [d] = known({ store }); d = first(d, store) ?? d; for (let i = 2; i < 10; i++) { d.pass(4000); assert.equal(d.hear(single(i, i)), 1, String(i)); } const l = d.closings().list; assert.deepEqual([l.length, l[0].many, l[0].odd], [8, 2, odd], String(first));
  }
});
ok('a status carries a closing until its length is written down; a lost status or answer loses nothing and doubles nothing', () => {
  const store = new Map(); let [d, s] = known({ store }); d.press('a', d.ask('a').pass); d.ok(s.hear(d.closings())); assert.equal(rows(s)[1].ms, undefined); d.pass(1000); d.ok(s.hear(d.closings())); assert.equal(rows(s)[1].ms, 1000); assert.equal(s.rows.size, 2);
  d.pass(4000); d.hear(single(1, 1)); d.pass(4000); d.strange(); d.pass(4000); assert.equal(d.closings().list.length, 2); const answer = s.hear(d.closings()); s.hear(d.closings()); assert.equal(s.rows.size, 4); assert.equal(told(s), 1);
  d = device({ store }); assert.equal(d.closings().list.length, 2, 'a restart before the answer'); d.ok(answer); assert.equal(d.closings().list.length, 0); assert.equal(JSON.parse(store.get('closings')).list.length, 0); d.hear(single(2, 2)); d.pass(1000); d.ok(answer); assert.equal(d.closings().list.length, 1, 'an old answer takes nothing else');
  d = device({ store }); assert.equal(d.closings().list.length, 1); d.ok(s.hear(d.closings())); assert.equal(s.rows.size, 5); assert.equal(told(s), 1);
});
ok('a store that was wiped, or an old copy of it, never hides a new closing', () => {
  for (const how of ['wiped', 'old']) {
    const store = new Map(); let [d, s] = known({ store }); d.strange(); d.ok(s.hear(d.closings())); const old = store.get('closings'); d.pass(4000); d.strange(); d.pass(1000); d.ok(s.hear(d.closings())); assert.equal(told(s), 2);
    if (how === 'old') store.set('closings', old); else store.delete('closings'); d = device({ store }); d.strange(); d.pass(1000); d.ok(s.hear(d.closings())); assert.equal(told(s), 3); assert.equal(rows(s).filter((r) => r.by === 'store').length, how === 'old' ? 1 : 2, 'a new store is told');
  }
});
ok('the power goes within a second of a write, and it did not last: what comes after it is told all the same', () => {
  const store = new Map(), own = { n: 3, lasts: true }; let [d, s] = known({ store, own }); d.strange(); d.ok(s.hear(d.closings())); d.pass(5000); d.who = { by: 'other' }; d.move(true, 'x')(); d.pass(500); lose(store, 'closings', d.now());
  d = device({ store, own }); d.ok(s.hear(d.closings())); assert.equal(told(s), 2, 'the Shelly\'s own count has the one that went'); d.strange(); d.ok(s.hear(d.closings())); assert.equal(told(s), 3);
});
ok('a store that can\'t be written: the app still opens, the button doesn\'t, and the status says so', () => {
  for (const how of ['loud', 'silent']) {
    const [d, s] = known(); d.store.fails = { k: 'closings', how }; assert.equal(d.press('a', d.ask('a').pass).ok, true); d.pass(4000); assert.equal(d.closings().stored, false); d.ok(s.hear(d.closings())); assert.equal(rows(s).at(-1).ms, 1000);
    d.store.fails = { k: 'heard', how }; const p = single(1, 1); try { assert.equal(d.hear(p), 0); } catch (e) { assert.match(e.message, /no space/); } assert.equal(d.ons, 1); d.store.fails = null; assert.equal(d.hear(p), 0); assert.equal(d.hear(single(2, 2)), 1);
  }
});
ok('a press the server never sent is told', () => { const d = device(), s = listener(['a']); for (const n of ['a', 'b']) { d.press(n, d.ask(n).pass); d.pass(4000); d.ok(s.hear(d.closings())); } assert.deepEqual([...s.alerts.keys()].filter((i) => i.length < 5), ['b']); });
ok('a contact that flaps for two hours: the server takes 100 new entries an hour at most, the rest come as sums, and none is lost', () => {
  const d = device(), s = listener(null, d.now); let many = 0, before = 0;
  for (let m = 1; m <= 240; m++) { if (m <= 120) for (let i = 0; i < 15; i++) { d.strange(); d.pass(3000); many++; } else d.pass(60000); d.ok(s.hear(d.closings())); if (m % 60 === 0) { assert.ok(s.rows.size - before <= 100); before = s.rows.size; } }
  assert.equal(d.kept().list.length, 0); assert.equal(rows(s).reduce((sum, r) => sum + (r.many ?? 1), 0), many); assert.equal([...s.alerts.values()].reduce((sum, odd) => sum + odd, 0), many + 1);
});
ok('seen while it went on, then gone with the power, its entry too: told, as nobody saw its end', () => {
  const store = new Map(); let [d, s] = known({ store }); d.press('a', d.ask('a').pass); d.pass(200); d.ok(s.hear(d.closings())); d.stop(); lose(store, 'closings', d.now()); d = device({ store }); d.ok(s.hear(d.closings())); assert.equal(rows(s)[1].ms, null); assert.equal(told(s), 1);
});
ok('a list with things in it that aren\'t entries, or no list: those are not written and not named, the others are, and that is told', () => {
  const right = { id: 'a-1', by: 'button', at: null, ms: 1000 }, s = listener();
  for (const junk of [null, 7, 'x', [], {}, { id: 7, by: 'app' }, { id: 'x'.repeat(41), by: 'app', ms: 5 }, { id: 'b', by: 'me', ms: 5 }, { id: 'b', by: 'app', ms: 'long' }, { id: 'b', many: 1e20, odd: 0 }, { id: 'b', many: 2, odd: -5 }, right]) { const before = s.settings; assert.deepEqual(s.hear({ starts: 1, stored: true, closed: 0, list: [right, junk] }).got, ['a-1']); assert.equal(s.settings, before + 1); }
  for (const all of [undefined, null, 7, 'x', {}]) assert.deepEqual(s.hear({ starts: 1, stored: true, closed: 3000, list: all }).got, []); assert.equal(s.rows.size, 1); assert.equal(s.alerts.size, 0);
});
ok('seen while it went on, and in a sum by the next status: no false alarm', () => { const [d, s] = known(); d.hear(single(1, 1)); s.hear(d.closings()); for (let i = 2; i < 12; i++) { d.pass(4000); assert.equal(d.hear(single(i, i)), 1); } d.pass(4000); d.ok(s.hear(d.closings())); assert.equal(told(s), 0); assert.equal(s.alerts.size, 0); assert.equal(rows(s)[1].unknown, true); });
ok('the running time starts over in the middle of a press, or while nothing happens: lengths and waits stay right', () => {
  const [d, s] = known({ t: 4294960000, settled: true, lag: 200 }); d.press('a', d.ask('a').pass); d.pass(100); d.jump(5); d.pass(5000); d.ok(s.hear(d.closings())); assert.deepEqual(rows(s).slice(1).map((r) => [r.id, r.after, r.ms]), [['a', 0, 1000]]); assert.equal(told(s), 0);
  const e = device(), at = e.t, a = e.ask('a'); e.jump(1); e.closings(); e.pass(at + 999); assert.equal(e.press('a', a.pass).why, 'late', 'also when the old pass would look fresh again');
});
ok('a number that isn\'t one of ours: nothing, and what comes after it is noted as ever', () => {
  for (const n of [N + 'w', '\u00e9'.repeat(22), '', 7, null, '"']) { const [d] = known(); d.ask(n); d.press(n, 'x'); assert.equal(d.sent.length, 0); d.strange(); assert.equal(d.closings().stored && list(d).length, 1); }
});
ok('news of its temperature while it is closed: the closing goes on', () => { const [d] = known(); d.press('a', d.ask('a').pass); d.pass(400); d.s.tell('switch:0', { id: 0, temperature: { tC: 40, tF: 104 } }); d.pass(4000); assert.equal(list(d)[0].ms, 1000); });
ok('told twice, or of something else: not a closing', () => { const [d] = known(); d.run("onStatus(); onStatus({}); onStatus({ component: 'switch:0' })"); for (const [what, delta] of [['switch:0', { id: 0, temperature: { tC: 40 } }], ['input:0', { id: 0, output: true }], ['switch:0', { id: 0, output: false }]]) d.s.tell(what, delta); assert.equal(list(d).length, 0); d.press('a', d.ask('a').pass); d.s.tell('switch:0', { id: 0, output: true }); assert.equal(list(d).length, 1); });
ok('its store spoiled: a new one, and that is told; an answer that makes no sense changes nothing', () => {
  for (const v of ['', 'x', '7', 'null', '{}', '{"list":[]}', '{"list":"abc","starts":1}', '{"starts":3}', '[]']) { const [, s] = known(), d = device({ store: new Map([['closings', v]]) }); d.strange(); for (const got of [undefined, null, 5, 'x', [], ['x'], {}]) d.ok({ got }); assert.equal(d.kept().list.length, 2); d.ok(s.hear(d.closings())); assert.equal(s.alerts.size, 2); assert.equal(d.kept().list.length, 0); }
});
ok('how often the program has started goes up with each start', () => { const store = new Map(); for (let i = 1; i < 4; i++) { const d = device({ store }); assert.equal(d.closings().starts, 2 * i - 1); d.stop(); d.start(); assert.equal(d.closings().starts, 2 * i); } assert.deepEqual(Object.keys(JSON.parse(store.get('closings')).list[0]).sort(), ['by', 'id', 'many', 'odd'], 'a sum has no end'); });

// ---- the guard
const H = 3600000, M = 60000;
ok('guard: all well for a day: it does nothing', () => { const g = guarded(); g.pass(24 * H); assert.equal(g.boots + g.starts, 0); });
ok('guard: a stopped program runs again within 35 seconds, every time it happens', () => { const g = guarded(); g.pass(10 * M); for (let i = 1; i <= 5; i++) { g.running = false; g.pass(35000); assert.equal(g.running, true); assert.equal(g.starts, i); g.pass(11 * M); } assert.equal(g.boots, 0); });
ok('guard: one that crashed the Shelly is switched on and started once the Shelly has run for ten minutes', () => { const g = guarded(); g.fall(); g.pass(10 * M); assert.equal(g.starts, 0); g.pass(5000); assert.equal(g.running && g.enabled, true); });
ok('guard: a program that always stops: three starts, then one an hour', () => { const g = guarded(); g.pass(H); g.first = 'stops'; g.running = false; g.pass(2 * M); assert.equal(g.starts, 3); g.pass(5 * H); const starts = g.started; assert.ok(starts.length >= 6, String(starts.length)); for (let i = 3; i < starts.length; i++) assert.ok(starts[i] - starts[i - 1] >= H); });
ok('guard: one that crashes the Shelly each time: ten minutes apart, after three an hour; never into its Safe Mode, also if each crash takes the last write with it', () => {
  for (const loses of [false, true]) {
    const g = guarded({ first: 'crashes', loses }); g.fall(); g.pass(32 * M); assert.equal(g.starts, 3); g.pass(6 * H);
    const starts = g.started; for (let i = 1; i < starts.length; i++) assert.ok(starts[i] - starts[i - 1] >= (i < 3 ? 10 * M : H), String(starts)); assert.ok(starts.length >= 8); assert.equal(g.safe, false);
  }
});
ok('guard: a store that can\'t be written, with an error or without: one start and one restart an hour', () => {
  for (const how of ['loud', 'silent']) {
    const fails = { how }, c = guarded({ first: 'crashes' }); c.store.fails = fails; c.fall(); c.pass(6 * H); assert.ok(c.starts >= 4 && c.starts <= 6, String(c.starts)); assert.equal(c.safe, false);
    const n = guarded({ server: false }); n.store.fails = fails; n.pass(10 * H); assert.ok(n.boots >= 8 && n.boots <= 11, String(n.boots));
    const g = guarded(); g.store.fails = fails; g.pass(2 * H); g.running = false; g.pass(35000); assert.equal(g.running, true); assert.equal(g.starts, 1);
  }
});
ok('guard: a program that was down gets five minutes to reach the server before the Shelly is restarted', () => {
  const g = guarded({ server: false }); g.fall(); g.pass(10 * M + 5000); assert.equal(g.running, true); g.pass(4 * M + 30000); assert.equal(g.boots, 0); g.pass(M); assert.equal(g.boots, 1);
  const e = guarded({ server: false }); e.fall(); e.pass(14 * M); e.server = true; e.pass(H); assert.equal(e.boots, 0);
});
ok('guard: in its Safe Mode nothing runs, the guard neither; after a power cut both do', () => { const g = guarded(); g.fall(); g.fall(); g.pass(5 * H); assert.equal(g.starts + g.boots, 0); assert.equal(g.running, false); g.cut(); g.pass(11 * M); assert.equal(g.running, true); });
ok('guard: no server: a restart after 5 minutes, then at 10 minutes, after three one an hour, also if each restart takes the last write with it', () => {
  for (const loses of [false, true]) {
    const g = guarded({ loses }), gaps = (from) => g.restarted.slice(from).map((t, i, a) => Math.floor((t - (i ? a[i - 1] : off)) / M)); let off;
    g.pass(2 * H); g.server = false; off = g.s.now(); g.pass(4 * M + 30000); assert.equal(g.boots, 0); g.pass(6 * H); assert.deepEqual(gaps(0), [5, 10, 10, 60, 60, 60, 60, 60]);
    g.server = true; g.pass(2 * M); g.server = false; off = g.s.now(); g.pass(3 * H); assert.deepEqual(gaps(8), [g.boots > 8 ? gaps(8)[0] : 0, 10, 10, 60, 60], 'hearing the server sets the count back'); assert.ok(gaps(8)[0] <= 10);
    g.server = true; g.pass(M); g.server = false; g.pass(25 * M); g.server = true; g.pass(M); g.s.cut(); const had = g.boots; g.server = false; off = g.s.now(); g.pass(2 * H); assert.deepEqual(gaps(had), [10, 10, 10, 60], 'also through a power cut');
  }
});
ok('guard: other events, and ones with nothing in them, aren\'t the server', () => { const g = guarded(); g.pass(2 * H); g.server = false; for (let i = 0; i < 24; i++) { g.s.event({ component: 'switch:0', info: { event: 'toggle' } }); g.s.event({ component: 'sys' }); g.s.event({ component: 'script:2', info: { event: 'zg_err', data: { text: 'x' } } }); g.pass(15000); } assert.equal(g.boots, 1); });
ok('guard: the running time starts over: a silent server and a program that is down are still noticed', () => {
  const g = guarded(); g.pass(30 * H); g.s.jump(0); g.server = false; g.pass(11 * M); assert.equal(g.boots, 1);
  const e = guarded(); e.pass(30 * H); for (let i = 0; i < 3; i++) { e.running = false; e.pass(35000); } e.s.jump(0); e.first = 'stops'; e.running = false; e.pass(11 * M); assert.equal(e.boots, 1, 'no start is left, so the Shelly is restarted'); e.pass(2 * H); assert.ok(e.starts >= 4, String(e.starts));
});
ok('guard: faults minutes apart are in a row: three starts, then one an hour; after ten good minutes three again, also through a power cut', () => {
  for (const apart of [2, 7]) { const g = guarded(); g.pass(H); for (let i = 0; i < 6; i++) { g.running = false; g.pass(apart * M); } assert.equal(g.starts, 3, `${apart} minutes apart`); }
  for (const cut of [false, true]) { const g = guarded(); g.pass(H); g.running = false; g.pass(M); g.running = false; g.pass(12 * M); const had = g.starts; if (cut) { g.cut(); g.running = false; g.pass(10 * M); } for (let i = 0; i < 4; i++) { g.running = false; g.pass(M); } assert.equal(g.starts - had, 3); }
});
ok('guard: how the first program is can\'t be asked: nothing is started, and a silent server still counts', () => { const g = guarded(); g.pass(2 * H); g.s.fails.add('Script.GetStatus'); g.running = false; g.pass(4 * M); assert.equal(g.starts, 0); g.pass(2 * M); assert.equal(g.boots, 1); });
ok('guard: its store spoiled: it begins again', () => { for (const v of ['', 'x', '7', 'null', '{}', '[]', '"a"', '{"starts":9}']) { const g = guarded(); g.store.set('tries', v); g.cut(); g.first = 'crashes'; g.fall(); g.pass(32 * M); assert.equal(g.starts, 3, v); g.pass(H); assert.ok(g.starts <= 5); } });
ok('guard: a link that hangs right after its first start ever: restarted at 10 minutes, three times, then one an hour', () => { const g = guarded({ server: false }); g.pass(10 * M); assert.equal(g.boots, 1); g.pass(3 * H); assert.deepEqual(g.restarted.map((t, i, a) => Math.floor((t - (a[i - 1] ?? 0)) / M)), [10, 10, 10, 60, 60]); });
// ---- the table that the hub and the server run too (rules.json): the past pressed in order, then one press. Every case runs, and
// those that fail are named together at the end.
const rule = (c) => {
  const d = device({ STEP: c.gate === 'step', with: c.sensor === 'none' ? { sensor: null } : {} });
  let presses = 0, packets = 0;
  // Why the button didn't close the contact is told nowhere: what the program's own question of its limits (core.js) gave it is noted.
  d.run('let itsLimits = blocked, theySaid = null; blocked = function (by, t, gap) { return theySaid = itsLimits(by, t, gap); }');
  const press = (by) => {
    if (by === 'button') { packets++; d.run('theySaid = null'); return d.hear(single(packets % 256, packets)) === 1 ? 'ok' : d.run('theySaid') ?? 'not pressed, and nothing says why'; }
    const n = `rule${++presses}`, r = d.press(n, d.ask(n).pass);
    return r.ok ? 'ok' : r.why;
  };
  const end = d.t + (c.past[0]?.ago ?? 0) + M1;   // its start, which counts as a closing, is over a minute before the oldest
  const reads = (sensor) => { if (c.sensor !== 'none') d.sensor = sensor; };
  pressed(c, ({ by, ago, sensor }) => { d.pass(end - ago - d.t); reads(sensor); return press(by); });
  d.pass(end - d.t);
  reads(c.sensor);
  const got = press(c.by);
  assert.ok(got === c.want, `${got}, not ${c.want}${c.note ? ` (${c.note})` : ''}`);
};
const failed = [];
let table = 0;
for (const c of rules('shelly')) {
  if (only && !`rules: ${c.name}`.includes(only)) continue;
  try { rule(c); clean(); console.log('ok rules:', c.name); } catch (e) { made.splice(0); failed.push(`rules: ${c.name}: ${e.message}`); }
  table++;
}
assert.ok(!failed.length, `${failed.length} of ${table} cases of the table fail:\n${failed.join('\n')}`);
n += table;
console.log(table, 'cases of the table (rules.json)');
console.log(n, 'cases pass');
