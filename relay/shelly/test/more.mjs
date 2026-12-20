// node relay/shelly/test/more.mjs : what the cases in run.mjs leave out: the settings, the statuses, the line to the server, the
// sensor on the closed gate, and both programs together on one Shelly.
import assert from 'node:assert/strict';
import { build, readBox } from '../build.mjs';
import { shelly, flash, script } from '../fake/shelly.mjs';
import { advert, door as doorPacket } from '../fake/bthome.mjs';
import { ADDR, DOWN, ID, KEY, UP, box, clean, device, made, programs, ready, seal, single, status } from './fake.mjs';

let n = 0;
const only = process.argv[2];
const ok = (name, f) => { if (only && !name.includes(only)) return; f(); clean(); n++; console.log('ok', name); };
const S = 1000, M = 60 * S, H = 60 * M;
const SENSOR = { addr: '54:48:e6:8f:80:a6', key: '00112233445566778899aabbccddeeff' };
const opened = (o, id, n0) => doorPacket(o, id, n0, SENSOR);

// ---- the settings. This list is the test's own, not read from the code: [component, path, what it has to be, what is wrong]
const WANT = [
  ['switch:0', 'in_mode', 'detached', ['follow', 'flip', 'momentary', 'activate', null]], ['switch:0', 'in_locked', false, [true]],
  ['switch:0', 'initial_state', 'off', ['on', 'restore_last', 'match_input']], ['switch:0', 'auto_on', false, [true]], ['switch:0', 'auto_off', true, [false]], ['switch:0', 'auto_off_delay', 2, [60, 1, 20, 0]],
  ['input:0', 'type', 'switch', ['button', 'analog']], ['input:0', 'factory_reset', false, [true]], ['input:0', 'invert', false, [true]], ['input:0', 'enable', true, [false]],
  ['mqtt', 'topic_prefix', `zg/${ID}`, ['zg/0123456789abcdee', 'shelly1g4', null]], ['mqtt', 'ssl_ca', 'ca.pem', [null, '*', 'user_ca.pem']],
  ['mqtt', 'enable_rpc', false, [true]], ['mqtt', 'enable_control', false, [true]], ['mqtt', 'rpc_ntf', false, [true]], ['mqtt', 'status_ntf', false, [true]],
  ['ble', 'rpc.enable', false, [true]], ['wifi', 'ap.enable', false, [true]], ['cloud', 'enable', false, [true]], ['matter', 'enable', false, [true]],
  ['zigbee', 'enable', false, [true]], ['modbus', 'enable', false, [true]], ['knx', 'enable', false, [true]], ['ws', 'enable', false, [true]],
  ['sys', 'rpc_udp.listen_port', null, [1010]], ['sys', 'debug.mqtt.enable', false, [true]], ['sys', 'debug.websocket.enable', false, [true]], ['sys', 'debug.udp.addr', null, ['192.0.2.5:514']],
];
const MAYBE = ['cloud', 'matter', 'zigbee', 'modbus', 'knx', 'ws', 'sys']; // a model that doesn't have one of these is fine
const at = (o, path) => path.split('.').reduce((x, k) => x?.[k], o);
const put = (o, path, v) => { const k = path.split('.'), last = k.pop(); k.reduce((x, i) => x[i], o)[last] = v; };
ok('our installer leaves a new Shelly with exactly these settings, and the program finds them right, for each kind of gate', () => {
  for (const [parts, change] of [
    [{}, {}], [{ sensor: 'wired', locked: true }, { 'switch:0 in_locked': true }], [{ sensor: null }, { 'switch:0 in_locked': true, 'input:0 enable': false }],
    [{ sensor: null, button: null }, { 'switch:0 in_locked': true, 'input:0 enable': false }], [{ sensor: SENSOR }, { 'switch:0 in_locked': true, 'input:0 enable': false }], [{ ca: 'user_ca.pem' }, { 'mqtt ssl_ca': 'user_ca.pem' }],
  ]) {
    const d = device({ with: parts }); assert.deepEqual(d.alive.bad, []); assert.ok(d.ask('a').pass);
    for (const [part, path, right] of WANT) assert.deepEqual(at(d.s.kept.config[part], path), change[`${part} ${path}`] ?? right, `${part}.${path}`);
  }
});
ok('each setting on its own: wrong, it is named, and there are no passes and no button; right again, both work', () => {
  for (const [part, path, right, wrongs] of WANT) for (const wrong of [...wrongs, undefined]) {
    if (wrong === undefined && (MAYBE.includes(part) || path === 'factory_reset')) continue;
    const d = device(), config = d.s.kept.config[part], old = d.ask('old').pass; put(config, path, wrong); d.run('readSettings()');
    assert.deepEqual(d.alive && d.closings().bad, [`${part}.${path}`], `${part}.${path} = ${wrong}`);
    assert.deepEqual(d.ask('a'), { n: 'a', bad: [`${part}.${path}`] }); assert.equal(d.press('old', old).why, 'late'); assert.equal(d.hear(single(1, 1)), 0); assert.equal(d.ons, 0);
    put(config, path, right); d.pass(31 * S); assert.ok(d.ask('b').pass, 'read again at the next beat'); assert.equal(d.hear(single(2, 2)), 1); assert.deepEqual(d.closings().bad, []);
  }
});
ok('a component or a setting this model doesn\'t have: fine for what has to be off, wrong for what has to be set', () => {
  { const d = device(); delete d.s.kept.config['input:0'].factory_reset; d.run('readSettings()'); assert.ok(d.ask('a').pass); }
  for (const part of MAYBE) { const d = device(); delete d.s.kept.config[part]; d.run('readSettings()'); assert.ok(d.ask('a').pass, part); }
  for (const part of ['switch:0', 'input:0', 'mqtt', 'ble', 'wifi']) { const d = device(); delete d.s.kept.config[part]; d.run('readSettings()'); assert.ok(d.ask('a').bad.length, part); }
});
ok('no password, a schedule, a webhook, another program, a virtual or Bluetooth component: named', () => {
  for (const [name, spoil] of [
    ['password', (k) => { k.auth = null; }], ['Schedule.List 1', (k) => k.jobs.push({ id: 1, enable: true, timespec: '0 0 7 * * *', calls: [] })], ['Webhook.List 3', (k) => k.hooks.push({ id: 3, enable: false, event: 'input.toggle_on' })],
    ['Shelly.GetComponents bthomedevice:200', (k) => k.extra.push({ key: 'bthomedevice:200' })], ['Shelly.GetComponents boolean:200', (k) => k.extra.push({ key: 'boolean:200' })],
    ['Script.List 3', (k) => k.scripts.set(3, script(3, 'third', '', true))],
  ]) { const d = device(); spoil(d.s.kept); d.run('readSettings()'); assert.deepEqual(d.ask('a').bad, [name]); }
  const long = device(); long.s.kept.extra.push({ key: 'x'.repeat(100) }); long.run('readSettings()'); assert.equal(long.ask('a').bad[0].length, 'Shelly.GetComponents '.length + 30);
  const d = device(); d.s.kept.scripts.set(3, script(3, 'third', '', false)); d.run('readSettings()'); assert.ok(d.ask('a').pass, 'one that is switched off and not running may lie there');
  d.s.kept.scripts.get(3).enable = true; d.s.start(3); d.s.kept.scripts.get(3).enable = false; d.run('readSettings()'); assert.deepEqual(d.ask('a').bad, ['Script.List 3'], 'running');
});
ok('a list that can\'t be read, or whose answer never comes: named, no passes; later it is read again', () => {
  for (const list of ['Schedule.List', 'Webhook.List', 'Script.List', 'Shelly.GetComponents']) for (const how of ['fails', 'silent']) {
    const d = device(); d.s[how].add(list); d.run('readSettings()');
    if (how === 'silent') { assert.ok(d.ask('a').pass, 'what was right goes on until the next beat'); d.settings(false); d.pass(31 * S); }
    assert.deepEqual(d.ask('a').bad, [list]); d.s[how].clear(); d.settings(true); d.pass(61 * S); assert.ok(d.ask('b').pass, `${list} ${how}`);
  }
});
ok('a list that never answers, from the first start on: named at the next beat, and the statuses go on', () => { const d = device({ settled: false }); d.s.silent.add('Webhook.List'); d.stop(); d.start(); d.pass(100); assert.equal(d.alive.bad, null); d.pass(2 * M); assert.deepEqual(d.alive.bad, ['Webhook.List']); assert.ok(d.statuses >= 3); });
ok('a late answer of a reading that was given up changes nothing', () => {
  const d = device(); d.s.slow = 40 * S; d.settings(false); d.pass(31 * S); d.s.slow = 0; d.settings(true); d.pass(5 * M); assert.ok(d.ask('a').pass);
  const e = device(); e.run("asked = -1"); e.run("onList({ jobs: [{ id: 1 }] }, 0)"); assert.ok(e.ask('a').pass); assert.deepEqual(e.closings().bad, []);
});
ok('read at the start and each hour, and at each beat while something is wrong; before the first time there are no passes', () => {
  const d = device({ settled: false }); d.s.slow = S; d.stop(); d.start(); assert.deepEqual(d.ask('a'), { n: 'a', bad: ['not read yet'] }); assert.equal(d.closings().bad, null); assert.equal(d.hear(single(1, 1)), 0);
  d.pass(3999); assert.ok(d.ask('b').bad); d.pass(1); assert.ok(d.ask('c').pass);
  const e = device(); e.s.kept.config.mqtt.enable_rpc = true; let m = 0; while (e.ask(`a${m}`).pass) { e.pass(M); m++; } assert.ok(m >= 50 && m <= 60, `${m} minutes`); assert.equal(e.closings().bad.length, 1);
  e.s.kept.config.mqtt.enable_rpc = false; e.pass(30 * S); assert.ok(e.ask('z').pass);
  const g = device(), a = g.ask('a'); g.run('readSettings()'); assert.equal(g.press('a', a.pass).ok, true, 'a reading that finds all right leaves the pass');
});
ok('a Shelly straight from the box: eight names at most, and a status that gets through', () => {
  const kept = flash(); kept.config.mqtt.enable = true; const p = programs(); kept.scripts.set(1, script(1, 'press', p.press.code)); kept.scripts.set(2, script(2, 'guard', p.guard.code)); const sent = [];
  const s = shelly({ kept, hooks: { 1: { noted: () => {}, summed: () => {} } }, out: (t, x) => sent.push(x) }); made.push({ s }); s.clock.pass(M); assert.equal(JSON.parse(sent.at(-1)).bad.length, 8); assert.ok(sent.at(-1).length < 1024);
});

// ---- the statuses
ok('a status at once, each minute, and soon after a change, but not more than one in 2 s', () => {
  const d = device({ settled: false }); d.pass(100); assert.equal(d.statuses, 1); d.pass(10 * M); assert.equal(d.statuses, 11); d.pass(5 * S);
  d.sensor = 'open'; d.pass(100); assert.equal(d.statuses, 12); assert.equal(d.alive.sensor, 'open'); d.sensor = 'closed'; d.pass(1000); assert.equal(d.statuses, 12); d.pass(1000); assert.equal(d.statuses, 13); assert.equal(d.alive.sensor, 'closed');
  d.pass(5 * S); const before = d.statuses; for (let i = 0; i < 100; i++) { d.sensor = i % 2 ? 'closed' : 'open'; d.pass(200); } d.pass(3 * S); const more = d.statuses - before; assert.ok(more >= 9 && more <= 13, String(more)); assert.equal(d.alive.sensor, 'closed');
  d.pass(M); d.press('a', d.ask('a').pass); d.pass(100); assert.equal(d.alive.list.at(-1).ms, undefined); d.pass(2 * S); assert.equal(d.alive.list.at(-1).ms, 1000);
});
ok('what a status says', () => {
  const d = device({ t: 5000, settled: false }); d.s.sensor = true; d.s.tC = 55.5; d.s.rssi = -70; d.s.memory = 4321; d.pass(M); d.hear(single(1, 1)); d.pass(5 * S); const { list, ...a } = d.closings();
  assert.deepEqual(a, { v: 1, step: false, fw: '2.2.1', up: 70000, from: 5000, starts: 1, guard: true, err: null, sensor: 'closed', batteries: { button: 100 }, button: true, bad: [], stored: true, closed: 0, tC: 55.5, rssi: -70, mem: 4321 });
  assert.deepEqual(list.map((c) => c.by), ['store', 'button']);
  const e = device({ with: { sensor: null, button: null } }).alive; assert.equal(e.sensor, null); assert.equal(e.button, null); assert.deepEqual(e.batteries, {});
});
ok('a Shelly that says nothing of its warmth, its signal and its memory: a status all the same', () => { const d = device(); d.s.bare = true; const { tC, rssi, mem, sensor } = d.closings(); assert.deepEqual([tC, rssi, mem, sensor], [null, null, null, 'closed']); });
ok('a status that waits has nothing more to say once the minute\'s own has gone; changes of other things are no reason for one', () => {
  const d = device(); d.pass(58500); d.sensor = 'open'; d.pass(500); d.sensor = 'closed'; const before = d.statuses; d.pass(1000); assert.equal(d.statuses, before + 1, 'the minute\'s own'); d.pass(1900); assert.equal(d.statuses, before + 1);
  d.pass(5 * S); for (const [what, delta] of [['wifi', { rssi: -50 }], ['sys', { uptime: 5 }], ['mqtt', { connected: true }]]) d.s.tell(what, delta); d.pass(3 * S); assert.equal(d.statuses, before + 1);
});
ok('how the button stands: it counts, it is switched off, or it has to be set up again', () => {
  const d = device(); assert.equal(d.closings().button, true); d.ok({ button: false }); assert.equal(d.closings().button, false);
  const e = device({ setUp: false }); assert.equal(e.closings().button, 'lost'); e.run('setUpButton()'); assert.equal(e.closings().button, true); e.store.fails = { k: 'heard', how: 'silent' }; e.hear(single(1, 1)); assert.equal(e.closings().button, 'lost'); assert.equal(e.ons, 0);
  e.store.fails = null; e.hear(single(2, 2)); assert.equal(e.closings().button, true); assert.equal(e.ons, 1);
});
ok('an error that the program caught is told until the server has answered, and what comes after it goes on', () => {
  const d = device(); d.errs = true; d.run('fire(null)'); d.pass(M); const told = d.alive.err; assert.match(told, /^[\x20-\x7a]{5,80}$/); d.pass(M); assert.equal(d.alive.err, told); d.ok({}); d.pass(M); assert.equal(d.alive.err, null); assert.ok(d.ask('a').pass);
  d.run("failed('caf\\u00e9 \\\\ \"\\u001f {}' + 'x'.repeat(200))"); assert.match(d.closings().err, /^caf_ _ __ _+x+$/); assert.equal(d.alive.err.length, 80);
  d.run("failed('one')"); d.closings(); d.run("failed('two')"); d.ok({}); assert.equal(d.closings().err, 'two', 'one that came after the status isn\'t told yet');
});
ok('an error in each way in is caught and told, and the program goes on: a change, an answer, a packet, a message, a connection, a timer', () => {
  for (const [name, f] of [['onContact', (d) => { d.s.move(true, 'x')(); d.s.move(false, 'x')(); }], ['judge', (d) => d.run('readSettings()')], ['onPacket', (d) => d.hear(single(1, 1))], ['onAsk', (d) => d.ask('a')], ['subscribe', (d) => { d.s.disconnect(); d.s.connect(); }], ['status', (d) => d.pass(M)], ['watch', (d) => { d.sensor = 'open'; d.pass(3 * S); }]]) {
    const d = device(); d.errs = true; const was = `_${name}`; d.run(`var ${was} = ${name}; ${name} = null`); f(d); assert.match(d.run('err'), /TypeError/, name); d.run(`${name} = ${was}`); d.settings(true); d.s.disconnect(); d.s.connect(); d.pass(M + 3 * S); assert.ok(d.ask('b').pass, name); assert.match(d.alive.err, /TypeError/);
  }
});
ok('the guard is found stopped just after a status: the server\'s answer to that status doesn\'t count as told', () => { const d = device(); d.closings(); d.run('down = true'); d.ok({}); assert.equal(d.closings().guard, false); d.ok({}); assert.equal(d.closings().guard, true); });
ok('one thing that fails at a beat doesn\'t stop the others', () => {
  const d = device(); d.errs = true; d.run("lookAfter = null; BLE.Scanner.isRunning = function () { throw new Error('no radio'); }"); const before = d.statuses; d.pass(10 * M); assert.equal(d.statuses - before, 10); assert.equal(d.alive.err, 'Error: no radio');
});
ok('what comes over the line and isn\'t for it: nothing', () => {
  const d = device(); d.errs = true; for (const [what, m] of [['ask', 'x'], ['ask', '{"n":'], ['ask', '[]'], ['press', '"a"'], ['ok', 'nope'], ['else', '{"n":"a"}'], ['ask/x', '{"n":"a"}'], ['', '{}']]) d.send(what, m); assert.equal(d.sent.length, 0); assert.deepEqual(d.events, []); assert.ok(d.ask('a').pass);
});

// ---- the line to the server
ok('each ask is answered once, however often the line broke, whatever the Shelly does with its subscriptions', () => {
  for (const second of ['adds', 'replaces', 'refuses']) for (const keeps of [true, false]) {
    const d = device({ second, keeps }); for (let i = 0; i < 4; i++) { const before = d.sent.length; assert.ok(d.ask(`a${i}`).pass, `${second} ${keeps}`); assert.equal(d.sent.length, before + 1); d.s.disconnect(); d.pass(10 * S); const was = d.statuses; d.s.connect(); d.pass(3 * S); assert.ok(d.statuses > was, 'a status at each connection'); }
    assert.deepEqual(d.s.topics(), [`${DOWN}#`]);
  }
});
ok('started with no line: it hears as soon as there is one', () => { const d = device({ online: false }); d.pass(10 * M); assert.equal(d.statuses, 0); d.s.connect(); assert.ok(d.ask('a').pass); d.pass(2100); assert.equal(d.statuses, 1); });
ok('started again by the guard while the line is there: it hears at once', () => { const d = device(); d.stop(); d.pass(M); d.start(); assert.ok(d.ask('a').pass); d.pass(100); assert.equal(d.alive.from, d.run('from')); assert.ok(d.alive.from > 20000); });
ok('with no line the button works, and what it closed is told when the line is back', () => { const d = device(); d.ok({ got: d.closings().list.map((c) => c.id) }); d.s.disconnect(); for (let i = 1; i < 4; i++) { assert.equal(d.hear(single(i, i)), 1); d.pass(10 * S); } const was = d.statuses; d.s.connect(); d.pass(3 * S); assert.ok(d.statuses > was); assert.deepEqual(d.alive.list.map((c) => c.by), ['button', 'button', 'button']); });
ok('answers that take 3 s and timers that end before or after their work: never more timers or calls than the Shelly allows', () => {
  for (const frees of ['before', 'after']) for (const slow of [0, 3 * S, 20 * S]) {
    const d = device({ frees, STEP: false }); d.s.slow = slow; d.settings(false); d.settings(true); d.pass(2 * M);
    for (let i = 0; i < 30; i++) { if (i % 3 === 0) d.s.stop(2); const a = d.ask(`a${i}`); if (a.pass) d.press(`a${i}`, a.pass); d.sensor = i % 2 ? 'open' : 'closed'; d.pass(1500); d.hear(single(i, i + 1)); d.pass(2000 + 137 * i); }
  }
});

// ---- the sensor on the closed gate
ok('wired: closed, open, and unknown while the Shelly has no reading; a change is told at once', () => {
  const d = device(); for (const s of ['open', 'closed', 'unknown']) { d.sensor = s; assert.equal(d.ask('a').sensor, s); d.pass(2100); assert.equal(d.alive.sensor, s); }
});
ok('by Bluetooth: open and closed as it says, told at once; unknown after three minutes of silence; it is no permission on a step-by-step gate', () => {
  for (const numbers of [false, true]) for (const STEP of [false, true]) {
    const d = device({ with: { sensor: SENSOR }, numbers, STEP }); let c = 0; const say = (open) => d.s.radio(SENSOR.addr, opened(open, c & 255, ++c));
    assert.equal(d.ask('a').sensor, 'unknown'); say(true); assert.equal(d.ask('b').sensor, 'open'); d.pass(2100); assert.equal(d.alive.sensor, 'open'); assert.deepEqual(d.alive.batteries, { sensor: 85 });
    d.pass(M); say(false); assert.equal(d.ask('c').sensor, 'closed'); const r = d.press('c', d.ask('c').pass); assert.deepEqual(r, STEP ? { n: 'c', why: 'may_be_open' } : { n: 'c', ok: true });
    d.pass(179 * S); assert.equal(d.ask('d').sensor, 'closed'); d.pass(S); assert.equal(d.ask('e').sensor, 'unknown'); say(false); assert.equal(d.ask('f').sensor, 'closed');
  }
});
ok('its packets: an older one, one with another key, one that is changed or not encrypted says nothing; after a restart neither does one from over an hour before', () => {
  const store = new Map(), d = device({ with: { sensor: SENSOR }, store }); const old = opened(true, 1, 10); d.s.radio(SENSOR.addr, opened(false, 2, 11)); assert.equal(d.ask('a').sensor, 'closed');
  const c = Buffer.from(opened(true, 3, 12)); c[4] ^= 1;
  for (const p of [old, doorPacket(true, 3, 12, { key: KEY, addr: SENSOR.addr }), c, Buffer.from('40002d01', 'hex'), Buffer.alloc(0)]) { d.s.radio(SENSOR.addr, p); assert.equal(d.ask('b').sensor, 'closed'); }
  d.s.radio(ADDR, opened(true, 3, 12)); assert.equal(d.ask('c').sensor, 'closed', 'sent by another device'); d.pass(61 * M); const e = device({ with: { sensor: SENSOR }, store }); e.s.radio(SENSOR.addr, opened(true, 2, 11)); assert.equal(e.ask('a').sensor, 'unknown'); e.s.radio(SENSOR.addr, opened(true, 3, 12)); assert.equal(e.ask('b').sensor, 'open');
});
ok('a packet with its status only, or with no window in it: the last word stands', () => { const d = device({ with: { sensor: SENSOR } }); d.s.radio(SENSOR.addr, opened(true, 1, 1)); d.s.radio(SENSOR.addr, seal('00020132', 2, SENSOR)); assert.equal(d.ask('a').sensor, 'open'); d.pass(M + S); assert.deepEqual(d.alive.batteries, { sensor: 50 }); });
ok('it speaks every minute: that is no status of its own, and it is stored once an hour', () => { const d = device({ with: { sensor: SENSOR } }); d.s.radio(SENSOR.addr, opened(false, 1, 1)); d.pass(5 * S); const before = d.statuses, writes = d.store.writes; for (let i = 2; i < 602; i++) { d.s.radio(SENSOR.addr, opened(false, i & 255, i)); d.pass(M); } assert.equal(d.statuses - before, 600); assert.equal(d.store.writes - writes, 10); });
ok('listening that ends is begun again, and one that can\'t begin is told', () => {
  const d = device(); d.pass(10 * M); assert.equal(d.s.scans, 1); d.s.scanEnds(); assert.equal(d.hear(single(1, 1)), 0); d.pass(31 * S); assert.equal(d.hear(single(1, 2)), 1);
  const e = device(); e.errs = true; e.s.fails.add('BLE'); e.s.scanEnds(); e.pass(2 * M); assert.equal(e.alive.err, 'Bluetooth does not listen'); e.s.fails.clear(); e.pass(M); assert.equal(e.hear(single(1, 1)), 1);
});
ok('a button alone, a Bluetooth sensor alone, and neither: each listens only to what it has, and the rest of the code isn\'t there', () => {
  const p = (o) => programs(o).press.code; assert.ok(!/BLE.GAP|BTHome/.test(p({ button: null }))); assert.ok(!/function onButton/.test(p({ button: null, sensor: SENSOR }))); assert.ok(!/0x2d/.test(p({}))); assert.ok(p({ button: null }).length < 8700);
  const b = device({ with: { sensor: null } }); assert.deepEqual(b.s.running.get(1).scan, { duration_ms: -1, active: false, filters: [{ addrs: [ADDR, ADDR.toUpperCase()] }] }); assert.equal(b.hear(single(1, 1)), 1); assert.equal(b.alive.sensor, null);
  const s = device({ with: { sensor: SENSOR, button: null } }); assert.deepEqual(s.s.running.get(1).scan.filters, [{ addrs: [SENSOR.addr, SENSOR.addr.toUpperCase()] }]); const both = device({ with: { sensor: SENSOR } }); assert.deepEqual(both.s.running.get(1).scan.filters, [{ addrs: [ADDR, SENSOR.addr].flatMap((x) => [x, x.toUpperCase()]) }]); assert.equal(both.hear(single(1, 1)), 1);
  const none = device({ with: { sensor: null, button: null } }); assert.equal(none.s.running.get(1).scan, null); assert.deepEqual(none.press('a', none.ask('a').pass), { n: 'a', ok: true }); const step = device({ STEP: true, with: { sensor: null, button: null } }); assert.equal(step.press('a', step.ask('a').pass).why, 'may_be_open');
});
ok('a Shelly that writes addresses in small letters, or in capital ones, and compares them so: both are heard', () => {
  for (const capitals of [false, true]) { const d = device({ with: { sensor: SENSOR } }); d.s.capitals = capitals; assert.equal(d.hear(single(1, 1)), 1); d.s.radio(SENSOR.addr, opened(true, 1, 1)); assert.equal(d.ask('a').sensor, 'open'); }
});
ok('a Shelly that hands on every packet, whatever it was told to listen to: one sealed right but sent by another device is nothing', () => {
  const d = device({ with: { sensor: SENSOR } }); d.s.filters = false; assert.equal(d.hear(single(1, 1), '00:11:22:33:44:55'), 0); assert.equal(d.hear(single(1, 1), SENSOR.addr), 0); d.s.radio('00:11:22:33:44:55', opened(true, 1, 1)); assert.equal(d.ask('a').sensor, 'unknown'); assert.equal(d.hear(single(1, 1), ADDR.toUpperCase()), 1); d.s.radio(SENSOR.addr, opened(true, 1, 1)); assert.equal(d.ask('b').sensor, 'open');
  for (const parts of [{ sensor: SENSOR, button: null }, {}]) { const e = device({ with: parts }); e.s.filters = false; e.s.radio(ADDR, single(1, 1)); e.s.radio(SENSOR.addr, opened(true, 1, 1)); e.s.radio('00:11:22:33:44:55', single(2, 2)); assert.equal(e.ons, parts.button === null ? 0 : 1); }
});
ok('the button\'s battery is told, and junk on the air stops nothing', () => {
  const d = device(); d.s.radio(ADDR, seal('00020114', 1)); assert.deepEqual(d.closings().batteries, { button: 20 }); d.s.radio(ADDR, seal('00033a02', 2)); assert.deepEqual(d.closings().batteries, { button: 20 }, 'one that says nothing of it');
  for (const adv of ['', '\x02', '\x02\x01', advert(Buffer.alloc(0)), advert(Buffer.alloc(31, 0xff)), advert(single(9, 9), '1c18'), '\xff'.repeat(31)]) d.s.radio(ADDR, null, adv); d.run("onPacket(null); onPacket({}); onPacket({ addr: 'x' }); onScan(0, null); onScan(1, null); onScan(2, null)"); assert.equal(d.ons, 0); assert.equal(d.hear(single(4, 4)), 1);
});

// ---- both programs on one Shelly
/** Both real programs, a server that answers, and what it was told. */
function both({ server = true, parts = {}, ...o } = {}) {
  const kept = ready(parts), g = { server, told: [], stops: false, errors: [], errs: false };
  const out = (topic, text) => { if (topic !== `${UP}alive`) return; const m = JSON.parse(text); g.told.push(m); if (m.err) g.errors.push(m.err); if (g.server) s.clock.at(50, () => s.message(`${DOWN}ok`, JSON.stringify({ button: true, got: m.list.filter((c) => c.ms !== undefined || c.many !== undefined).map((c) => c.id) }))); };
  const s = shelly({ kept, up: 0, hold: true, hooks: { 1: { noted: () => {}, summed: () => {} } }, out, ...o });
  made.push({ s, d: g }); s.boot(); g.s = s; g.pass = (ms) => s.clock.pass(ms); g.runs = () => [1, 2].map((id) => s.running.has(id));
  return g;
}
ok('both: a quiet week: nothing is started or restarted, a status a minute, and hardly anything is written', () => { const g = both({ own: { n: 3, lasts: true } }); g.pass(H); g.s.event({ component: 'sys' }); g.s.event({ component: 'input:0', info: { event: 'toggle' } }); g.pass(7 * 24 * H - H); for (const id of [1, 2]) assert.ok(g.s.kept.scripts.get(id).store.writes <= 6, `program ${id}: ${g.s.kept.scripts.get(id).store.writes} writes`); assert.equal(g.s.restarts + (g.s.starts ?? []).length, 0); assert.ok(Math.abs(g.told.length - 7 * 24 * 60) < 3); assert.equal(g.told.at(-1).starts, 1); });
ok('both: the first program is stopped: it runs again within 35 s, says since when, and its passes are new', () => { const g = both(); g.pass(H); g.s.stop(1); g.pass(35 * S); assert.deepEqual(g.runs(), [true, true]); g.pass(S); assert.ok(g.told.at(-1).from > 20000); assert.equal(g.told.at(-1).starts, 2); assert.equal(g.told.at(-1).bad.length, 0); });
ok('both: the guard is stopped: the first program starts it within 35 s, and tells it until the server has answered', () => {
  const g = both(); g.pass(H); g.server = false; g.s.stop(2); g.pass(35 * S); assert.deepEqual(g.runs(), [true, true]); g.pass(2 * M); assert.equal(g.told.at(-1).guard, false); g.server = true; g.pass(2 * M); assert.equal(g.told.at(-1).guard, true); assert.ok(g.told.filter((m) => !m.guard).length >= 2);
});
ok('both: both are stopped at once: nothing runs until the Shelly starts again, and then both do', () => { const g = both(); g.pass(H); g.s.stop(1); g.s.stop(2); const before = g.told.length; g.pass(3 * H); assert.equal(g.told.length, before, 'the server hears nothing: its alert `silent`'); g.s.cut(); g.pass(M); assert.deepEqual(g.runs(), [true, true]); });
ok('both: the guard crashes the Shelly each time: it is started ten minutes apart, after three an hour, and never into the Safe Mode', () => {
  for (const says of [true, false]) { // also if its status doesn't say that it crashed the Shelly
    const g = both({ says }); g.stops = true; g.pass(H); g.s.kept.scripts.get(2).code = 'crash();'; g.s.crash(2); g.pass(6 * H); const t = g.s.starts.filter((x) => x.id === 2).map((x) => x.t);
    assert.ok(t.length >= 8, String(t.length)); for (let i = 1; i < t.length; i++) assert.ok(t[i] - t[i - 1] >= (i < 3 ? 10 * M : H) - 100, `${says}: ${t}`); assert.equal(g.s.safe, false); assert.equal(g.s.running.has(1), true);
    g.s.kept.scripts.get(2).code = programs().guard.code; g.pass(H + M); assert.deepEqual(g.runs(), [true, true]); g.pass(5 * M); assert.equal(g.told.at(-1).guard, true);
  }
});
ok('both: how the guard is can\'t be asked: told like one that is stopped, and nothing is started', () => { const g = both(); g.pass(H); g.s.fails.add('Script.GetStatus'); g.s.stop(2); g.pass(3 * M); assert.equal(g.told.at(-1).guard, false); assert.equal((g.s.starts ?? []).length, 0); g.s.fails.clear(); g.pass(2 * M); assert.deepEqual(g.runs(), [true, true]); });
ok('both: an error that the guard caught reaches the server', () => { const g = both(); g.pass(H); g.errs = true; g.s.run(programs().guard.short("failed(new Error('something'))"), 2); g.pass(M); assert.equal(g.told.at(-1).err, 'guard: Error: something'); g.pass(M); assert.equal(g.told.at(-1).err, null); });
ok('both: a first program that has lost its subscription counts as silence: the Shelly is restarted, and it hears again', () => {
  const g = both(); g.pass(H); g.s.running.get(1).subs = []; g.pass(6 * M); assert.equal(g.s.restarts, 1); g.pass(M); assert.ok(g.s.topics().length); g.pass(H); assert.equal(g.s.restarts, 1);
});
ok('both: a night without the stick: about ten restarts, the button works all the time, and both run in the morning', () => {
  const g = both(); let c = 0, opens = 0; g.s.kept.scripts.get(1).store.set('heard', '{"n":-1,"at":-1,"id":-1}'); g.s.reboot(); const start = g.s.restarts; g.pass(H); g.server = false; g.s.disconnect();
  for (let h = 0; h < 10; h++) { g.pass(H - 7 * S); const before = g.s.ons; g.s.radio(ADDR, single(++c & 255, c)); opens += g.s.ons - before; g.pass(7 * S); } g.server = true; g.s.connect(); g.pass(2 * M);
  assert.ok(g.s.restarts - start >= 9 && g.s.restarts - start <= 13, String(g.s.restarts - start)); assert.equal(opens, 10); assert.deepEqual(g.runs(), [true, true]); assert.equal(g.told.at(-1).list.length, 0);
});

// ---- the build
ok('the box\'s file: what is missing or wrong is said', () => {
  const good = { id: ID, step: false }; assert.equal(readBox(good).locked, true); assert.equal(readBox({ ...good, sensor: 'wired' }).locked, false); assert.equal(readBox({ ...good, button: { addr: ADDR.toUpperCase(), key: KEY.toUpperCase() } }).button.addr, ADDR);
  for (const bad of [null, {}, { id: ID }, { ...good, id: ID.toUpperCase() }, { ...good, id: `${ID}0` }, { ...good, step: 'no' }, { ...good, sensor: 'magnet' }, { ...good, sensor: { addr: ADDR } }, { ...good, button: true }, { ...good, button: { addr: 'x', key: KEY } }, { ...good, locked: false }, { ...good, ca: '*' }, { ...good, press: 1, guard: 1 }, { ...good, press: 0 }]) assert.throws(() => build(bad), /the box's file/, JSON.stringify(bad));
});
ok('the build refuses what the Shelly\'s JavaScript doesn\'t know', () => {
  for (const line of ['const f = (x) => x;', 'let s = `a`;', 'let s = "a";', 'let a = b?.c;', 'let a = b ?? 1;', 'let a = [...b];', 'let { a } = b;', 'for (let x of y) up(x);', 'let r = /a/;', 'class A { }', 'function f() { let g = function () { }; }', 'let a = [1].splice(0);', "let s = 'café';", 'function f() { Timer.clear(1); }', 'let x = parseFloat(1);', 'var x = 1;'])
    assert.throws(() => build(box(), (f) => (f === 'sensor.js' ? `${line}\n` : '\n')), /can't read|only stop/, line);
});
ok('short names: the program\'s own and those inside a function, never a part of a thing, a name in {name: value} or a text', () => {
  const src = "let total = { total: 1, other: 2 };\nfunction addUp(first, second) { let total2 = total.total + first; return { total: total2, first: first, text: 'total first', pick: first ? second : total }; }\nfunction onButton(packet) { for (let key in packet) addUp(key, packet[key]); }\n";
  const { code, short } = build(box(), (f) => (f === 'shared.js' ? src : '\n')).press, body = code.split('\n').slice(1).join('\n');
  const f = new Function(`${body}; return [${short('addUp')}(1, 'b'), ${short('total')}, typeof onButton]`)(); assert.deepEqual(f, [{ total: 2, first: 1, text: 'total first', pick: 'b' }, { total: 1, other: 2 }, 'function']); assert.ok(!/addUp|total2|second|packet/.test(body));
});
console.log(n, 'more cases pass');
