// node relay/trial/probe.test.mjs : the first hour's questions (probe.mjs), put to the stand-in for a Shelly, set up as ours are. What it
// answers is known here, so each answer has to be in what the probe says.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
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

await ok('one that was stopped halfway is taken away first; a Shelly that doesn\'t come back; a box without a button', async () => {
  const { ask, d, call } = await set(); await call('Script.Create', { name: 'probe' }); await ask('contact'); let gone = false;
  await assert.rejects(ask('power', async (m, p) => { if (gone) throw new Error('no answer'); if (/uptime/i.test(p?.code)) gone = true; return call(m, p); }), /no answer/); // it can't take its program away now
  gone = false; const from = d.now(); await assert.rejects(ask('power', async (m, p) => { if (gone && m === 'Script.Eval') throw new Error('no answer'); if (/uptime/i.test(p?.code)) gone = true; return call(m, p); }), /did not come back/); assert.equal(Math.round((d.now() - from) / 1000), 201);
  await assert.rejects(probe(call, { ...BOX, button: null }, 'button', { say: () => {}, wait: async () => {} }), /no button/);
});
await ok('all: each of its lists, also where one isn\'t known', async () => { const text = await (await set()).ask('all'); assert.match(text, /== Shelly.GetDeviceInfo\n\{[^]*"S1G4"[^]*== Shelly.GetStatus\n.*No handler[^]*== Script.List\n[^]*"press"/); });
await ok('contact: what was told first, when it was read closed and open, and its own count', async () => {
  for (const [o, want] of [[{ told: 'before' }, /0 ms asked 1; 0 ms told true; 0 ms answered 0; 10 ms read true; 1000 ms told false; \d+ ms read false/], [{ told: 'after', lag: 70 }, /0 ms asked 1; 0 ms answered 0; 70 ms told true; \d+ ms read true; 1070 ms told false/]]) {
    const { ask, d } = await set(o), text = await ask('contact'); assert.match(text.split('\n')[0], want); assert.match(text, /only auto_off: 0 ms asked 0; .*20[07]0 ms told false/); assert.match(text, /toggle_after 5: 0 ms asked 5; .*20[07]0 ms told false/); assert.match(text, /its own count: 0 before, 6 after 6/); assert.equal(d.ons, 6);
  }
  assert.match(await (await set({ own: null })).ask('contact'), /its own count: none/); assert.match(await (await set({ autoOff: false })).ask('contact'), /toggle_after 5: 0 ms asked 5; .*5000 ms told false/);
});
await ok('input: the wire touched quickly, and whether the contact moves', async () => {
  const wires = (close) => { let i = 0; return (d, ms) => { if (ms !== 2000 || ++i > 4) return; d.wire(i % 2 === 0); d.event({ info: { component: 'input:0', event: 'toggle' } }); if (close && i === 4) { d.move(true, 'bthomecontrol')(); d.clock.pass(300); d.move(false, 'bthomecontrol')(); } }; };
  const calm = await (await set({}, wires(false))).ask('input'); assert.match(calm, /input:0 \{"id":0,"state":false\}[^]*the input changed 4 times. The contact stayed open/); assert.match(await (await set({}, wires(true))).ask('input'), /the input changed 4 times. THE CONTACT MOVED/);
  let on = false; assert.match(await (await set({}, (d, ms) => { if (ms === 2000 && !on) { on = true; d.move(true, 'bthomecontrol')(); } })).ask('input'), /the input changed 0 times. THE CONTACT MOVED/); // and stays so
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
    assert.match(lines.at(-1), /a restart instead: \d+ was read/); assert.equal(d.restarts, 2, 'one by the installer, one by this');
  }
});
await ok('button: each packet as it is, read with its key and with another one, whichever letters its address has', async () => {
  for (const capitals of [false, true]) {
    let i = 0; const { ask } = await set({}, (d, ms) => { d.capitals = capitals; if (ms === 2000 && ++i <= 3) d.radio(ADDR, single(i, 100 + i)); }), text = await ask('button');
    assert.equal(text.match(/with its key: \[.*"objID":58.*\]/g).length, 3, text.slice(0, 600)); assert.equal(text.match(/with another key: null/g).length, 3);
  }
});
await ok('from the command line: what it needs, a box\'s file in a git checkout, nobody there', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'probe-')), file = path.join(dir, 'box.json'), run = (...args) => { const p = spawnSync(process.execPath, [new URL('probe.mjs', import.meta.url).pathname, ...args], { encoding: 'utf8' }); return [p.status, p.stdout + p.stderr]; }; fs.writeFileSync(file, JSON.stringify(BOX));
  try {
    for (const args of [[], [file, 'x'], [file, '127.0.0.1:1', 'nothing']]) { const [code, text] = run(...args); assert.equal(code, 2); assert.match(text, /all\|contact\|input\|power\|button\n$/); }
    assert.deepEqual(run(file, '127.0.0.1:1', 'contact'), [1, 'Script.List: no answer from 127.0.0.1:1 (ECONNREFUSED)\n']); fs.mkdirSync(path.join(dir, '.git')); const [code, text] = run(file, '127.0.0.1:1', 'contact'); assert.equal(code, 1); assert.match(text, /git checkout/);
  } finally { fs.rmSync(dir, { recursive: true }); }
});
console.log(`${n} cases pass`);
