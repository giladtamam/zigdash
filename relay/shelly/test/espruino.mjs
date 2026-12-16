// node relay/shelly/test/espruino.mjs <espruino> : the built programs in the kind of interpreter a Shelly runs (Espruino, built for this
// computer: github.com/espruino/Espruino), and in Node, with the same things happening to them. Every message, command and stored value
// must be the same in both, in the same order. With a fresh store, one left by an earlier run (on a Shelly that has run for nearly 25
// days: there its whole numbers of 32 bits end), and spoiled ones; each way in is used.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import { build } from '../build.mjs';
import { install } from '../install.mjs';
import { flash, shelly } from '../fake/shelly.mjs';
import { ADDR, KEY, parse, seal, single, status, door } from '../fake/bthome.mjs';

const [espruino] = process.argv.slice(2); if (!espruino) { console.error('node relay/shelly/test/espruino.mjs <espruino>'); process.exit(2); }
const ID = '0123456789abcdef', DOOR = '54:48:e6:8f:80:a6', dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-espruino-'));
const radio = { addr: ADDR, key: KEY }, sensorAt = { addr: DOOR, key: KEY }, base = { id: ID, step: false };
const text = (d) => `"${[...d].map((b) => `\\x${b.toString(16).padStart(2, '0')}`).join('')}"`;

/** What stands in for the Shelly, in words that both read: nothing newer than the programs use themselves. */
const STAGE = `
var NOW = START, T = [], N = 0, CLOSED = false, ST = [], EV = [], SUB = null, CON = null, WIRE = true, QUEUE = [], OTHERS = true, COUNT = 7, HEARS = null, SAYS = true;
function tell(c, d) { for (var i = 0; i < ST.length; i++) ST[i].f({ component: c, id: 0, delta: d }, ST[i].u); }
function move(on, source) { if (CLOSED === on) return; CLOSED = on; if (on) COUNT++; out('contact ' + on); if (SAYS) tell('switch:0', { id: 0, output: on, source: source }); }
function at(ms, f) { T.push({ h: ++N, at: NOW + ms, ms: ms, rep: false, f: f }); }
function flush() { while (QUEUE.length) { var f = QUEUE[0]; QUEUE.splice(0, 1); f(); } }
function pass(ms) {
  var end = NOW + ms;
  for (;;) {
    var j = -1;
    for (var i = 0; i < T.length; i++) if (T[i].at <= end && (j < 0 || T[i].at < T[j].at)) j = i;
    if (j < 0) break;
    var t = T[j]; if (t.at > NOW) NOW = t.at;
    if (t.rep) t.at = NOW + t.ms; else T.splice(j, 1);
    t.f(t.u); flush();
  }
  NOW = end;
}
var Timer = { set: function (ms, rep, f, u) { T.push({ h: ++N, at: NOW + ms, ms: ms, rep: rep, f: f, u: u }); return N; }, clear: function (h) { for (var i = 0; i < T.length; i++) if (T[i].h === h) { T.splice(i, 1); return true; } out('NO SUCH TIMER'); } };
var Script = { id: SELF, storage: { getItem: function (k) { return STORE[k] === undefined ? null : STORE[k]; }, setItem: function (k, v) { out('store ' + k + ' ' + v); STORE[k] = v; } } };
var Shelly = {
  getUptimeMs: function () { return NOW + 0.37; }, getDeviceInfo: function () { return { ver: '2.2.1', auth_en: true }; },
  getComponentConfig: function (c) { return CONFIG[c] === undefined ? null : CONFIG[c]; },
  getComponentStatus: function (c, i) { return c === 'switch' ? { output: CLOSED, temperature: { tC: 41.5 }, counts: { switch_on: COUNT } } : c === 'input' ? { state: WIRE } : c === 'sys' ? { unixtime: 1797366000 + Math.floor(NOW / 1000) } : c === 'wifi' ? { rssi: -61 } : c === 'script' ? { mem_free: 9000 } : null; },
  addStatusHandler: function (f, u) { ST.push({ f: f, u: u }); }, addEventHandler: function (f, u) { EV.push({ f: f, u: u }); },
  emitEvent: function (n, d) { out('event ' + n + ' ' + JSON.stringify(d)); },
  call: function (m, p, cb, u) {
    out('call ' + m + ' ' + JSON.stringify(p));
    QUEUE.push(function () {
      var r = {}, code = 0;
      if (m === 'Switch.Set') { if (p.on && p.toggle_after) at(p.toggle_after * 1000, function () { move(false, 'timer'); }); move(p.on, 'loopback'); }
      if (m === 'Schedule.List') r = { jobs: [] }; if (m === 'Webhook.List') r = { hooks: [] };
      if (m === 'Script.List') r = { scripts: [{ id: 1, name: 'press', enable: true, running: true }, { id: 2, name: 'guard', enable: true, running: true }] };
      if (m === 'Shelly.GetComponents') r = { components: [{ key: 'script:1' }, { key: 'script:2' }] };
      if (m === 'Script.GetStatus') { if (OTHERS === null) { r = undefined; code = -105; } else r = { id: p.id, running: OTHERS }; }
      if (cb) cb(r, code, '', u);
    });
  }
};
var MQTT = { isConnected: function () { return true; }, subscribe: function (t, f, u) { out('subscribe ' + t); SUB = f; }, unsubscribe: function (t) { return true; }, publish: function (t, x, q, r) { out('publish ' + t + ' ' + x + ' ' + q + ' ' + r); return true; }, setConnectHandler: function (f, u) { CON = { f: f, u: u }; } };
var BLE = { Scanner: { SCAN_RESULT: 2, INFINITE_SCAN: -1, subscribe: function (f, u) { HEARS = f; }, isRunning: function () { return RUNS; }, start: function (o) { out('listen ' + JSON.stringify(o)); RUNS = true; return o; } }, GAP: { parseServiceData: function (d, uuid) { return d === 'none' ? null : d; } } }, RUNS = false;
var BTHome = { parseData: function (d, addr, key) { for (var i = 0; i < PACKETS.length; i++) if (PACKETS[i].d === d) return key === PACKETS[i].key ? PACKETS[i].v : null; return null; } };
function say(what, m) { out('> ' + what + ' ' + m); SUB('zg/${ID}/down/' + what, m); flush(); }
function air(i, from) { out('> packet ' + i); HEARS(2, { addr: from, advData: PACKETS[i].d, rssi: -60 }); flush(); }
function event(e) { for (var i = 0; i < EV.length; i++) EV[i].f(e, EV[i].u); flush(); }
function ask(n) { say('ask', JSON.stringify({ n: n })); return '' + LAST; }
var LAST = '';
function out(x) { var i = x.indexOf('"pass":"'); if (i > 0) LAST = x.slice(i + 8, x.indexOf('"', i + 8)); print(x); }
`;
/** What happens to the first program. */
const PRESS = `
say('ask', '{"n":"early"}'); flush(); pass(40); CON.f(CON.u); flush(); pass(3000);
var p = ask('aaaaaaaaaaaaaaaaaaaaaa'); pass(300); say('press', JSON.stringify({ n: 'aaaaaaaaaaaaaaaaaaaaaa', pass: p })); pass(1500); say('press', JSON.stringify({ n: 'aaaaaaaaaaaaaaaaaaaaaa', pass: p })); pass(200);
p = ask('b'); say('press', JSON.stringify({ n: 'b', pass: p })); pass(70000);
p = ask('c'); pass(5000); say('press', JSON.stringify({ n: 'c', pass: p })); pass(70000); p = ask('d'); pass(5001); say('press', JSON.stringify({ n: 'd', pass: p })); pass(70000);
p = ask('e'); say('press', JSON.stringify({ n: 'f', pass: p })); say('press', JSON.stringify({ n: 'e', pass: 'x' })); say('press', JSON.stringify({ n: 'e', pass: p })); pass(70000);
say('ask', '{"n":'); say('ask', 'null'); say('ask', '7'); say('ask', '{"n":""}'); say('ask', '{"n":7}'); say('ask', '{"n":"${'x'.repeat(23)}"}'); say('other', '{}'); say('press', '{}'); say('ok', '{}'); say('ok', '{"got":7}'); say('ok', '{"button":true,"got":["nobody"]}'); pass(3000);
WIRE = false; tell('input:0', { id: 0, state: false }); pass(70000); p = ask('g'); say('press', JSON.stringify({ n: 'g', pass: p })); pass(70000); WIRE = null; tell('input:0', { id: 0, state: null }); pass(70000); WIRE = true; tell('input:0', { id: 0, state: true }); tell('switch:0', { id: 0, temperature: { tC: 40 } }); tell('sys', null); pass(3000);
move(true, 'HTTP_in'); pass(4000); pass(70000); move(true, 'a "quoted" \\u00e9 source'); pass(300); move(false, 'button'); pass(70000); SAYS = false; move(true, 'x'); pass(500); move(false, 'x'); pass(70000); move(true, 'x'); pass(70000); SAYS = true; pass(60000);
if (HEARS) {
  HEARS(0, null); HEARS(1, null); air(0, '${ADDR}'); pass(5000); setUpButton(); for (var i = 0; i < PACKETS.length; i++) { air(i, PACKETS[i].from); pass(i % 3 === 2 ? 61000 : 4000); } RUNS = false; pass(60000);
  say('ok', '{"button":false,"got":[]}'); air(1, '${ADDR}'); pass(3000); say('ok', '{"button":true,"got":[]}'); pass(200000);
}
for (var i = 0; i < 22; i++) { p = ask('m' + i); say('press', JSON.stringify({ n: 'm' + i, pass: p })); pass(61000); }
event({ component: 'script:2', name: 'script', id: 2, info: { component: 'script:2', id: 2, event: 'zg_err', data: { text: 'it broke' } } }); event({ component: 'sys' }); event({ info: { event: 'x' } }); pass(60000); say('ok', JSON.stringify({ got: ['m10', 'm11'] })); pass(60000);
OTHERS = false; pass(900000); OTHERS = null; pass(700000); OTHERS = true; pass(700000);
NOW = 5000; for (var i = 0; i < T.length; i++) T[i].at = NOW + 100 + i; p = ask('n'); pass(70000); p = ask('o'); say('press', JSON.stringify({ n: 'o', pass: p })); pass(70000);
CONFIG['switch:0'].in_mode = 'follow'; pass(3700000); p = ask('q'); CONFIG['switch:0'].in_mode = 'detached'; pass(60000); p = ask('r'); say('press', JSON.stringify({ n: 'r', pass: p })); pass(70000);
if (HEARS) { onButton('x'); out(JSON.stringify(heard)); } out(JSON.stringify(kept));
`;
/** And to the guard. */
const GUARD = `
flush(); pass(100000); event({ info: { event: 'zg_ok' } }); event({}); event(null); pass(400000); pass(400000); event({ info: { event: 'zg_ok' } }); OTHERS = false; pass(1300000); OTHERS = null; pass(4000000); OTHERS = true; pass(8000000); NOW = 1000; for (var i = 0; i < T.length; i++) T[i].at = NOW + 30000; pass(1000000);
`;

const packets = [[single(1, 500), ADDR], [single(1, 501), ADDR], [single(2, 502), ADDR], [single(2, 502), ADDR], [single(3, 100), ADDR], [seal('000401643a04', 503), ADDR], [status(5, 504), ADDR], [single(6, 505), ADDR], [seal('000701093a01', 506), ADDR], [single(250, 507), 'aa:bb:cc:dd:ee:ff'],
  ...[[true, 1, 10], [true, 2, 11], [false, 3, 12], [false, 3, 12]].map(([open, id, n]) => [door(open, id, n, { addr: DOOR }), DOOR]), [Buffer.from([0x40, 0, 8, 0x3a, 1, 0, 0, 0, 0, 0, 0, 0]), ADDR], [Buffer.from([0x41, 1, 2]), ADDR], [Buffer.from(single(9, 600)).fill(7, 2, 3), ADDR]];
const list = `var PACKETS = [${packets.map(([d, from]) => `{ d: ${text(d)}, from: '${from}', key: '${KEY}', v: ${JSON.stringify(parse(d.toString('latin1'), from, KEY))} }`).join(', ')}];`;
const STORES = {
  fresh: {}, 'from before': { closings: '{"list":[{"id":"1-5-7","by":"other","from":"x","at":null},{"id":"z","by":"app"}],"starts":41,"own":5}', heard: '{"n":499,"at":400,"id":9}', tries: '{"starts":2,"boots":1,"ups":9}', off: '0', door: '9' },
  spoiled: { closings: '{"list":7', heard: 'null', tries: '{"starts":"x"}', off: '"', door: '"x"' }, 'spoiled in another way': { closings: '{"list":7,"starts":1}', heard: '{"n":"x"}', tries: '7', off: '7', door: '{}' },
};
/** The settings as our installer writes them. */
async function config(box) { const d = shelly({ kept: flash(), online: false }); await install(async (m, p) => d.rpc(m, p), { ...box, password: 'x', server: { host: 'a:1', user: 'b', pass: 'c' } }, { wait: async (ms) => d.clock.pass(ms), now: () => d.now() }); const c = { ...d.kept.config }; delete c.zigbee; return c; }
/** The lines, without Espruino's greeting and its prompt, the random part of names, and each one's own words for an error. */
const plain = (out) => { const lines = out.replace(/(\d+-\d+-)\d+/g, '$1R').replace(/(SyntaxError|TypeError|Error): [^"]*/g, 'an error').split('\n').map((l) => l.trim()).filter((l) => l && l !== '>'); return lines.slice(lines.findIndex((l) => l.startsWith('http://espruino.com')) + 1); };

/** What must have happened somewhere in all of it, or the runs say little. */
const HAPPENS = ['"ok":true', '"why":"busy"', '"why":"late"', '"why":"limit"', '"why":"may_be_open"', '"by":"button"', '"by":"other"', '"many":2', '"from":"its own count"', '"from":"found closed"', '"after":5000', '"ms":null', '"on":false', '"err":"guard: it broke"', '"guard":false', 'event zg_ok', 'event zg_err', 'Script.SetConfig', 'Script.Start', 'Shelly.Reboot', 'store heard', 'store door', 'store off 1', 'store off 0', '"button":"lost"', '"button":false', '"button":true', '"sensor":"unknown"', '"sensor":"open"', '"sensor":"closed"', '"bad":["switch:0.in_mode"]', '"bad":["not read yet"]', 'listen {'];

let lines = 0, runs = 0; const seen = new Set();
try {
  for (const [name, box] of Object.entries({ bare: base, wired: { ...base, sensor: 'wired' }, 'step by step': { ...base, step: true, sensor: 'wired', button: radio }, button: { ...base, button: radio }, all: { ...base, sensor: sensorAt, button: radio } })) {
    const { press, guard } = build(box), set = JSON.stringify(await config(box));
    for (const [which, store] of Object.entries(STORES)) for (const [program, code, what, self] of [['press', press.code, PRESS.replace(/\b(setUpButton|onButton|kept|heard)\b/g, (x) => press.short(x)), 1], ['guard', guard.code, GUARD, 2]]) {
      const all = `${list}\nvar START = ${which === 'from before' ? 2 ** 31 - 400000 : 1000}, SELF = ${self}, STORE = ${JSON.stringify(store)}, CONFIG = ${set};\n${STAGE}\n${code}\n${what}\nprint('THE END');\n`, file = path.join(dir, 'x.js'); fs.writeFileSync(file, all); if (process.env.KEEP) fs.writeFileSync(process.env.KEEP, all);
      let theirs; try { theirs = execFileSync(espruino, [file], { encoding: 'utf8', input: '', timeout: 60000, maxBuffer: 1e8 }); } catch (e) { theirs = `${e.stdout}\n${e.stderr}`; }
      const mine = []; vm.runInNewContext(all, { print: (x) => mine.push(String(x)) });
      const a = plain(theirs), b = plain(mine.join('\n')), i = b.findIndex((l, k) => l !== a[k]);
      if (i >= 0 || a.length !== b.length) { console.log(`${name}, ${which} store, ${program}: line ${i + 1} of ${b.length} (there ${a.length})\n  node:     ${b.slice(Math.max(0, i - 2), i + 2).join('\n            ')}\n  espruino: ${a.slice(Math.max(0, i - 2), i + 4).join('\n            ')}`); process.exitCode = 1; continue; }
      assert.equal(b.at(-1), 'THE END'); lines += b.length; runs++;
      const whole = b.join('\n'); for (const x of HAPPENS) if (whole.includes(x)) seen.add(x);
    }
  }
} finally { fs.rmSync(dir, { recursive: true, force: true }); }
if (!process.exitCode) assert.deepEqual(HAPPENS.filter((x) => !seen.has(x)), [], 'this never happened');
console.log(`${runs} runs the same in both, ${lines} lines`);
