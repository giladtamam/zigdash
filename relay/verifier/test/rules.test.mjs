// The table that the hub and the Shelly run too (../../shelly/test/rules.json), for the server's part of a gate with no hub (box.mjs):
// createBoxes on a clock moved by hand, the Shelly's part played by the test. Its past pressed in order, then one press from the app.
// This Shelly always closes the contact: what a closing that it refuses does to the counts is in box.test.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { createBoxes } from '../box.mjs';
import { handTime } from '../../shelly/fake/shelly.mjs';
import { pressed, rules } from '../../shelly/test/rules.mjs';

const ID = '0123456789abcdef', M = 60000;
const cases = rules('server');

/** A gate that is on, with the Shelly's answers: a pass with what [sensor]() reads, and its closing. */
function gate(c) {
  const clock = handTime(1.7e12), sent = [], logged = [];
  const boxes = createBoxes(new DatabaseSync(':memory:'), { clock: { ...clock, mono: clock.now }, log: (e) => logged.push(e), send: (id, what, m) => { sent.push([what, m]); return true; } });
  boxes.line(true);
  boxes.add({ id: ID, name: 'Our gate', step: c.gate === 'step', sensor: c.sensor === 'none' ? null : 'wired', button: true });
  const g = { clock, logged, sensor: 'closed', closings: 0 };
  const up = (what, m) => boxes.up(`zg/${ID}/up/${what}`, Buffer.from(JSON.stringify(m)));
  /** Its status, as each minute and soon after each change, with the closings it has to tell. */
  g.alive = (list = []) => up('alive', { v: 1, fw: '2.2.1', up: 1, from: 900, starts: 1, guard: true, err: null, sensor: c.sensor === 'none' ? null : g.sensor, batteries: {}, button: true, bad: [], stored: true, closed: 0, tC: 40, rssi: -60, mem: 9000, list });
  /** The time moves on, with a status each minute. */
  g.to = (t) => { while (clock.now() < t) { clock.pass(Math.min(M, t - clock.now())); g.alive(); } };
  /** A press of the app, all the way: the ask, the pass, the press and its closing. */
  g.app = () => {
    let answer = null; const from = sent.length;
    boxes.press(ID, { person: 'p', name: 'N' }, (a) => { answer = a; });
    const ask = sent.slice(from).find(([what]) => what === 'ask');
    if (ask) up('pass', { n: ask[1].n, pass: `1-${from}`, sensor: c.sensor === 'none' ? null : g.sensor });
    if (sent.slice(from).some(([what]) => what === 'press')) up('done', { n: ask[1].n, ok: true });
    return answer?.ok ? 'ok' : answer?.why;
  };
  /** A press of the gate's own button that the Shelly took, as it tells it: a closing in its next status. */
  g.button = () => { g.alive([{ id: `b-${++g.closings}`, by: 'button', at: null, ms: 1000 }]); return 'ok'; };
  g.alive(); up('online', 'true');
  return g;
}

let ran = 0;
for (const c of cases) {
  test(`the table: ${c.name}`, () => {
    ran++;
    const g = gate(c), end = g.clock.now() + (c.past[0]?.ago ?? 0) + M;
    pressed(c, ({ by, ago, sensor }) => { g.to(end - ago); g.sensor = sensor; return g[by](); });
    g.sensor = c.sensor; // told in its statuses too, as the Shelly does
    g.to(end);
    assert.equal(g.app(), c.want, c.note);
    assert.deepEqual(g.logged, []);
  });
}
test('each case of the table ran', (t) => { assert.equal(ran, cases.length); t.diagnostic(`${ran} cases of the table (rules.json)`); });
