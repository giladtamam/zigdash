// node relay/trial/probe.test.mjs : the first hour's questions (probe.mjs), put to the stand-in for a Shelly, set up as ours are. What it
// answers is known here, so each answer has to be in what the probe says.
import assert from 'node:assert/strict';
import { button, install } from '../shelly/install.mjs';
import { ADDR, KEY, single } from '../shelly/fake/bthome.mjs';
import { flash, lose, shelly } from '../shelly/fake/shelly.mjs';
import { probe } from './probe.mjs';

const BOX = { id: '0123456789abcdef', step: false, sensor: 'wired', locked: false, button: { addr: ADDR, key: KEY }, password: 'its own', server: { host: 'broker.example:8884', user: 'box', pass: 'a login' } };
let n = 0;
const ok = async (name, f) => { await f(); n++; console.log('ok', name); };
/** A Shelly with our programs on it. [meanwhile](d, ms): what is done to it by hand while the probe waits. */
async function set(o = {}, meanwhile = () => {}) {
  const d = shelly({ kept: flash(), online: false, up: 5000, own: { n: 0, lasts: true }, ...o }), said = [], call = async (method, params) => d.rpc(method, params), wait = async (ms) => { meanwhile(d, ms); d.clock.pass(ms); };
  assert.deepEqual(await install(call, BOX, { wait: async (ms) => d.clock.pass(ms), now: () => d.now() }), []); await button(call, BOX); d.clock.pass(60000);
  return { d, said, call, async ask(what, by = call) { await probe(by, BOX, what, { say: (x) => said.push(x), wait }); assert.deepEqual([...d.kept.scripts.values()].map((s) => s.name), ['press', 'guard'], 'it is taken away again'); assert.deepEqual([d.faults, d.uncaught], [[], []]); return said.join('\n'); } };
}

await ok('all: each of its lists, also where one isn\'t known', async () => { const text = await (await set()).ask('all'); assert.match(text, /== Shelly.GetDeviceInfo\n\{[^]*"S1G4"[^]*== Shelly.GetStatus\n.*No handler[^]*== Script.List\n[^]*"press"/); });
await ok('contact: what was told first, when it was read closed and open, and its own count', async () => {
  for (const [o, want] of [[{ told: 'before' }, /0 ms asked 1; 0 ms told true; 0 ms answered 0; 10 ms read true; 1000 ms told false; \d+ ms read false/], [{ told: 'after', lag: 70 }, /0 ms asked 1; 0 ms answered 0; 70 ms told true; \d+ ms read true; 1070 ms told false/]]) {
    const { ask, d } = await set(o), text = await ask('contact'); assert.match(text.split('\n')[0], want); assert.match(text, /only auto_off: 0 ms asked 0; .*20[07]0 ms told false/); assert.match(text, /its own count: 0 before, 5 after 5/); assert.equal(d.ons, 5);
  }
  assert.match(await (await set({ own: null })).ask('contact'), /its own count: none/);
});
await ok('input: the wire touched quickly, and whether the contact moves', async () => {
  const wires = (close) => { let i = 0; return (d, ms) => { if (ms !== 2000 || ++i > 4) return; d.wire(i % 2 === 0); if (close && i === 4) { d.move(true, 'bthomecontrol')(); d.clock.pass(300); d.move(false, 'bthomecontrol')(); } }; };
  const calm = await (await set({}, wires(false))).ask('input'); assert.match(calm, /input:0 \{"id":0,"state":false\}[^]*the input changed 4 times. The contact stayed open/); assert.match(await (await set({}, wires(true))).ask('input'), /the input changed 4 times. THE CONTACT CLOSED/);
});
await ok('power: what its store has against the last number read, five times, and after a restart', async () => {
  for (const [lost, lasts] of [[false, true], [true, false]]) {
    const { ask, d, call } = await set({ own: { n: 7, lasts } }); let asked = 0, cuts = 0;
    const by = async (method, p) => { // the power goes after forty questions, each a tenth of a second
      if (method === 'Script.Eval' && cuts < 5) { d.clock.pass(100); if (/uptime/i.test(p.code) && ++asked % 20 === 0) { cuts++; if (lost) lose(d.kept.scripts.get(3).store, 'n', d.now()); d.cut(); throw new Error('no answer'); } }
      return call(method, p);
    };
    const lines = (await ask('power', by)).split('\n'), found = lines.filter((x) => /last number/.test(x)); assert.equal(found.length, 5); assert.equal(cuts, 5);
    for (const x of found) { const k = Number(/: (\d+) lost/.exec(x)[1]); assert.ok(lost ? k >= 8 && k <= 11 : k <= 1, x); assert.match(x, /Math.random began with 0\.\d+/); assert.match(x, lasts ? /count: 7 before, 7 now/ : /count: \d before, 0 now/); }
    assert.match(lines.at(-1), /a restart instead: \d+ was read/);
  }
});
await ok('button: each packet as it is, read with its key and with another one', async () => {
  let i = 0; const { ask } = await set({}, (d, ms) => { if (ms === 2000 && ++i <= 3) d.radio(ADDR, single(i, 100 + i)); }), text = await ask('button');
  assert.equal(text.match(/with its key: \[.*"objID":58.*\]/g).length, 3, text.slice(0, 600)); assert.equal(text.match(/with another key: null/g).length, 3);
});
console.log(`${n} cases pass`);
