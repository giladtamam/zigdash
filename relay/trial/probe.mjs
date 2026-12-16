// What the first hour with a real Shelly has to find out (README.md), asked of it by small programs of their own. Nothing is wired to
// its contact but the witness. Set it up with install.mjs first: what is tried here is tried with our settings.
//   node relay/trial/probe.mjs <box.json> <address> all      everything it says of itself, to read: what it has, its settings, its status
//   node relay/trial/probe.mjs <box.json> <address> contact  how soon the contact follows, what is told first, how long it stays closed,
//                                                            and whether auto_off (2 s) opens it while a toggle_after (5 s) still runs
//   node relay/trial/probe.mjs <box.json> <address> input    a minute in which the sensor's wire is touched quickly: does the contact move
//   node relay/trial/probe.mjs <box.json> <address> power    the power cut by hand, five times: which stored values last, its own count
//   node relay/trial/probe.mjs <box.json> <address> button   two minutes of the button's packets, as they are and as the Shelly reads them
// While one runs, our own program finds a third one on the Shelly, so it gives no passes and the server says so. It is taken away in the
// end; if this was stopped halfway, run it once more.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { inside, talk } from '../shelly/install.mjs';
import { inCheckout, readBox } from '../shelly/build.mjs';

const NAME = 'probe', sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Runs [code] on the Shelly for as long as [f](ask) takes. ask(x): what x is in there. */
async function within(call, code, wait, f) {
  for (const s of (await call('Script.List')).scripts) if (s.name === NAME) await call('Script.Delete', { id: s.id }); // of one that was stopped halfway
  const { id } = await call('Script.Create', { name: NAME });
  try {
    for (let i = 0; i < code.length; i += 1024) await call('Script.PutCode', { id, code: code.slice(i, i + 1024), append: i > 0 });
    await call('Script.SetConfig', { id, config: { enable: true } });
    await call('Script.Start', { id }); await wait(500);
    return await f((x) => inside(call, id, x));
  } finally { await call('Script.Stop', { id }).catch(() => {}); await call('Script.Delete', { id }); }
}

const LOG = `let log = [], was = null;
function t() { return Shelly.getUptimeMs(); }
function note(a, b) { if (log.length < 60) log.push([t(), a, b]); }
function take() { let l = log; log = []; return l; }
function look() { let o = Shelly.getComponentStatus('switch', 0).output; if (o !== was) { was = o; note('read', o); } }
`;
const CONTACT = `${LOG}function told(s) { if (s.component === 'switch:0' && s.delta.output !== undefined) note('told', s.delta.output); }
function answered(r, code) { note('answered', code); }
function go(after) { let p = { id: 0, on: true }; if (after) p.toggle_after = after; log = []; note('asked', after); Shelly.call('Switch.Set', p, answered); return 1; }
Shelly.addStatusHandler(told);
Timer.set(10, true, look);
`;
const INPUT = `${LOG}function told(s) { note(s.component, s.delta); }
function event(e) { if (e.info) note(e.info.component, e.info.event); }
Shelly.addStatusHandler(told);
Shelly.addEventHandler(event);
Timer.set(20, true, look);
`;
// was: what its store had at its start; first: Math.random then; at: how long after the Shelly's own start it began.
const POWER = `let was = Script.storage.getItem('n'), first = Math.random(), at = Shelly.getUptimeMs(), n = +was || 0;
function count() { n++; Script.storage.setItem('n', '' + n); }
Timer.set(100, true, count);
`;
const RADIO = `let log = [];
function take() { let l = log; log = []; return l; }
function heard(ev, r) {
  if (!r || !r.advData) return;
  let d = BLE.GAP.parseServiceData(r.advData, 'fcd2'), hex = '';
  if (typeof d !== 'string') return;
  for (let i = 0; i < d.length; i++) { let k = d.charCodeAt(i); hex += (k < 16 ? '0' : '') + k.toString(16); }
  let o = { at: Shelly.getUptimeMs(), hex: hex, rssi: r.rssi, read: null, other: null };
  if (d.length >= 10) { o.read = BTHome.parseData(d, ADDR, KEY); o.other = BTHome.parseData(d, ADDR, OTHER); }
  if (log.length < 10) log.push(o);
}
BLE.Scanner.subscribe(heard);
let runs = BLE.Scanner.isRunning();
if (!runs) BLE.Scanner.start({ duration_ms: BLE.Scanner.INFINITE_SCAN, active: false });
`;

const counts = async (call) => (await call('Switch.GetStatus', { id: 0 })).counts?.switch_on ?? null;
const told = (list) => { const at = list[0][0]; return list.map(([t, a, b]) => `${t - at} ms ${a} ${typeof b === 'string' ? b : JSON.stringify(b)}`).join('; '); };

export const PROBES = {
  async all(call, _, { say }) {
    for (const [method, params] of [['Shelly.GetDeviceInfo'], ['Shelly.ListMethods'], ['Shelly.GetConfig'], ['Shelly.GetStatus'], ['Shelly.GetComponents', { dynamic_only: true }], ['Schedule.List'], ['Webhook.List'], ['Script.List']]) {
      say(`== ${method}`); try { say(JSON.stringify(await call(method, params), null, 1)); } catch (e) { say(e.message); }
    }
  },
  contact: (call, _, { say, wait }) => within(call, CONTACT, wait, async (ask) => {
    const before = await counts(call);
    for (const after of [1, 1, 1, 0, 0, 5]) { await ask(`go(${after})`); await wait(after === 5 ? 6500 : 3500); say(`${after ? `toggle_after ${after}` : 'only auto_off'}: ${told(await ask('take()'))}`); }
    say(`its own count: ${before === null ? 'none' : `${before} before, ${await counts(call)} after 6`}`);
  }),
  input: (call, _, { say, wait }) => within(call, INPUT, wait, async (ask) => {
    say('touch the sensor\'s wire now: 4 times quickly, a pause; 5 times, a pause; then 10 times. One minute'); await ask('take()');
    const all = []; for (let i = 0; i < 30; i++) { await wait(2000); all.push(...(await ask('take()')) ?? []); }
    for (const [t, a, b] of all) say(`${t} ${a} ${JSON.stringify(b)}`);
    say(`the input changed ${all.filter(([, a, b]) => a === 'input:0' && b?.state !== undefined).length} times. ${all.some(([, a]) => a === 'read') ? 'THE CONTACT MOVED: no wired sensor on any gate' : 'The contact stayed open'}`);
  }),
  power: (call, _, { say, wait, until }) => within(call, POWER, wait, async (ask) => {
    for (let i = 1; i <= 5; i++) {
      const own = await counts(call); say(`${i} of 5: cut its power now, and give it back after a few seconds`);
      let n = 0, at = 0; try { for (;;) { n = await ask('n'); at = await ask('Shelly.getUptimeMs()'); } } catch { /* it is gone */ }
      await until(async () => (await ask('Shelly.getUptimeMs()')) < at); await wait(1000);
      const [was, first, began] = await ask('[was, first, at]');
      say(`  the last number read was ${n}, its store has ${was}: ${Math.max(0, n - was)} lost, at 10 a second. The program began ${began} ms after the Shelly. Math.random began with ${first}. Its own count: ${own} before, ${await counts(call)} now`);
    }
    await call('Shelly.Reboot', { delay_ms: 500 }); const n = await ask('n'); await wait(3000); await until(async () => (await ask('Shelly.getUptimeMs()')) < 60000); const [was, first] = await ask('[was, first]');
    say(`a restart instead: ${n} was read half a second before it, its store has ${was}. Math.random began with ${first}`);
  }),
  button: (call, box, { say, wait }) => {
    const { button: b } = readBox(box); if (!b) throw new Error('the box\'s file has no button');
    const other = b.key.replace(/^./, (c) => (c === '0' ? '1' : '0')), code = `const ADDR = '${b.addr}', KEY = '${b.key}', OTHER = '${other}';\n${RADIO.replace('active: false }', 'active: false, filters: [{ addrs: [ADDR, ADDR.toUpperCase()] }] }')}`;
    return within(call, code, wait, async (ask) => {
      say('press the button now and then, once, twice, long. Two minutes');
      for (let i = 0; i < 60; i++) { await wait(2000); for (const x of await ask('take()')) say(`${x.at} ${x.rssi} dBm ${x.hex}\n   with its key: ${JSON.stringify(x.read)}\n   with another key: ${JSON.stringify(x.other)}`); }
    });
  },
};

/** [what]: one of PROBES. [say] gets what it finds, line by line; [wait]: how time passes. */
export async function probe(call, box, what, { say = console.log, wait = sleep } = {}) {
  const until = async (f) => { for (let i = 0; i < 200; i++) { try { if (await f()) return; } catch { /* not yet */ } await wait(1000); } throw new Error('it did not come back'); };
  return PROBES[what](call, box, { say, wait, until });
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [file, address, what] = process.argv.slice(2);
  if (!file || !address || !PROBES[what]) { console.error(`node relay/trial/probe.mjs <box.json> <address> ${Object.keys(PROBES).join('|')}`); process.exit(2); }
  if (inCheckout(path.resolve(file))) { console.error(`${file} is in a git checkout; it holds the box's secrets`); process.exit(1); }
  const box = JSON.parse(fs.readFileSync(file, 'utf8'));
  try { await probe(talk(address, box.password), box, what); } catch (e) { console.error(e.message); process.exitCode = 1; }
}
