// Run: node --test hub/test/
// ZigGate C6a: the Engine owns the gates (hub/src/gates.js, appended to
// hub/zigdash-engine.js): file, retained copies, gate PIN, marking, the
// setup's guided-check press, the watchdog. C6b (below the C6a tests): the
// guards on every other way to a gate, hub time, tile presses, away.
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-gates-'));
const Engine = require('../zigdash-engine.js');
const G = Engine.gates;
const H = Engine.helpers;
const { EventEmitter } = require('events');

const T0 = Date.UTC(2026, 10, 30, 12, 0, 0);

// ---------- a fake Zigbee2MQTT ----------
//
// Like Zigbee2MQTT, it stops passing the extension a topic once the
// extension published on it with skipReceive on (mqtt.ts), and its retained
// broker hands a subscriber what is kept there.

function fakeZ2m(t, { file, cache = {}, groups = [], retained = {} } = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-gates-'));
  process.env.ZIGBEE2MQTT_DATA = dir;
  if (file !== undefined) fs.writeFileSync(path.join(dir, G.GATES_FILE), typeof file === 'string' ? file : JSON.stringify(file));
  const listeners = { mqtt: [], entity: [], published: [] };
  const published = [];
  const injected = [];
  const subscribed = [];
  const skipped = new Set(); // topics Zigbee2MQTT no longer passes on
  const broker = new Map(Object.entries(retained)); // retained topic -> payload
  const echoes = []; // what the broker sends back to the Engine's own subscriptions
  const logs = [];
  const device = (ieee, name, extra = {}) => ({ name, ieeeAddr: ieee, isDevice: () => true, isGroup: () => false, ...extra });
  const devices = {
    '0xgate': device('0xgate', 'Gate'),
    '0xtwo': device('0xtwo', 'Two gang'),
    '0xdoor': device('0xdoor', 'Gate sensor', { zh: {}, definition: { model: 'SNZB-04' } }),
    '0xlamp': device('0xlamp', 'Lamp'),
    '0xyard': device('0xyard', 'Yard/Gate'),
  };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
  };
  const deliver = (topic, message) => {
    if (skipped.has(topic)) return;
    listeners.mqtt.forEach((cb) => cb({ topic, message }));
  };
  const mqtt = {
    publish: (topic, payload, options) => {
      const full = `${options.baseTopic}/${topic}`;
      const receive = options.skipReceive === false;
      if (!receive) skipped.add(full);
      const retain = !!options.clientOptions.retain;
      published.push({ topic: full, payload: String(payload), retain, receive });
      if (retain) { if (String(payload) === '') broker.delete(full); else broker.set(full, String(payload)); }
      if (subscribed.some((f) => (f.endsWith('#') ? full.startsWith(f.slice(0, -1)) : full === f))) echoes.push([full, String(payload)]);
      return Promise.resolve();
    },
    subscribe: (filter) => {
      subscribed.push(filter);
      const prefix = filter.endsWith('#') ? filter.slice(0, -1) : null;
      for (const [topic, payload] of broker) {
        if (prefix ? topic.startsWith(prefix) : topic === filter) deliver(topic, payload);
      }
      return Promise.resolve();
    },
    unsubscribe: () => Promise.resolve(),
    onMessage: (topic, buf) => injected.push({ topic, payload: JSON.parse(buf.toString()) }),
  };
  const zigbee = {
    // Names, ieee addresses and group ids, as Zigbee2MQTT's resolveEntity.
    resolveEntity: (k) => devices[k] || Object.values(devices).find((d) => d.name === k) ||
      (Array.isArray(groups) ? groups.find((g) => g.name === k || String(g.ID) === String(k)) : undefined),
    groupsIterator: () => groups,
  };
  const settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt' } }) };
  const logger = {
    info: (m) => logs.push(m), warning: (m) => logs.push(m), error: (m) => logs.push(m), debug() {},
  };
  const state = { get: (entity) => cache[entity.ieeeAddr] };
  const engine = new Engine(zigbee, mqtt, state, null, eventBus, null, null, null, settings, logger);
  t.after(() => engine.stop());
  const all = (topic) => published.filter((p) => p.topic === topic);
  const z = {
    engine, published, injected, subscribed, devices, logs, dir, broker, skipped,
    file: () => JSON.parse(fs.readFileSync(path.join(dir, G.GATES_FILE), 'utf8')),
    mqttIn: (topic, message) => deliver(topic, message),
    device: (ieee, payload, message) => listeners.entity.forEach((cb) => cb({ entity: devices[ieee], message: message || payload, payload })),
    z2mPublished: (topic, payload) => listeners.published.forEach((cb) => cb({ topic, payload })),
    all,
    at: (topic) => { const m = all(topic).at(-1); return m && m.payload; },
    copy: (ieee) => { const m = all(`zigdash/gates/${ieee}`).at(-1); return m && JSON.parse(m.payload); },
    /** A request; resolves once /pin and /mark are answered (they run one at a time). */
    ask: async (topic, body) => {
      deliver(topic, JSON.stringify(body));
      await engine.gates.queue;
    },
    answers: (topic) => all(topic).map((p) => JSON.parse(p.payload)),
    answer: (topic) => { const m = all(topic).at(-1); return m && JSON.parse(m.payload); },
    /** Our own retained copies come back to us, as the broker sends them to every subscriber. */
    echo: (topic) => deliver(topic, all(topic).at(-1).payload),
    /** Delivers every echo the broker owes the Engine, until none is left; returns how many. */
    flush: () => {
      let n = 0;
      while (echoes.length && n < 1000) { const [topic, payload] = echoes.shift(); deliver(topic, payload); n++; }
      return n;
    },
  };
  return z;
}

const EMPTY = { v: 1, gates: {}, removed: {}, pin: null };

function mocked(t) {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: T0 });
}

/** A started Engine with a file, past the 2 s request quiet window. */
async function ready(t, opts = {}) {
  mocked(t);
  const z = fakeZ2m(t, { file: EMPTY, ...opts });
  await z.engine.start();
  t.mock.timers.tick(2001);
  return z;
}

async function withPin(t, opts) {
  const z = await ready(t, opts);
  await z.ask('zigdash/gate/pin', { id: 'p1', new: '2468' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p1', ok: true });
  return z;
}

async function withGate(t, opts) {
  const z = await withPin(t, opts);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step', kind: 'relay', sensor: null, pressSeconds: 1 } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm1', ok: true });
  return z;
}

const press = (z, id, extra = {}) => z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id, at: Date.now(), expect: 'any', check: true, ...extra }));
/** The last answer on the gate's result topic, without a press answer's hub clock (C6b checks it on its own). */
const result = (z) => { const a = z.answer('zigdash/gate/0xgate/result'); if (!a) return a; const { hub, ...rest } = a; return rest; };
const sets = (z) => z.injected.filter((i) => i.topic === 'zigbee2mqtt/Gate/set').map((i) => i.payload);

// ---------- the PIN ----------

test('pin: the hash is the one the app checks (gate_pin_test.dart vectors)', async () => {
  const salt = Buffer.from('AAECAwQFBgcICQoLDA0ODw==', 'base64');
  assert.equal((await G.gatePbkdf2('2468', salt, 20000)).toString('base64'), 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=');
  assert.equal((await G.gatePbkdf2('135790', salt, 20000)).toString('base64'), 'HeWVzVDpBdVP0na31E/kAn11BnZttIW0AVJSyL+3iPk=');
});

test('pin: a first PIN is set and published in the format the app reads; a second first PIN is refused', async (t) => {
  const z = await withPin(t);
  const ph = JSON.parse(z.at('zigdash/gate/pinhash'));
  assert.equal(ph.v, 1);
  assert.equal(ph.iter, 20000);
  assert.equal(Buffer.from(ph.salt, 'base64').length, 16);
  assert.equal(Buffer.from(ph.hash, 'base64').length, 32);
  assert.equal(crypto.pbkdf2Sync('2468', Buffer.from(ph.salt, 'base64'), 20000, 32, 'sha256').toString('base64'), ph.hash);
  assert.equal(z.all('zigdash/gate/pinhash').at(-1).receive, true, 'skipReceive off');
  assert.deepEqual(z.file().pin, { salt: ph.salt, iter: 20000, hash: ph.hash });
  await z.ask('zigdash/gate/pin', { id: 'p2', new: '1357' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p2', why: 'pin_exists' });
});

test('pin: a change needs the old PIN; a bad new PIN is refused', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/pin', { id: 'p2', old: '1111', new: '1357' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p2', why: 'wrong_pin' });
  await z.ask('zigdash/gate/pin', { id: 'p3', old: '2468', new: '12' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p3', why: 'blocked' });
  await z.ask('zigdash/gate/pin', { id: 'p4', old: '2468', new: '135790' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p4', ok: true });
  const ph = JSON.parse(z.at('zigdash/gate/pinhash'));
  assert.equal(crypto.pbkdf2Sync('135790', Buffer.from(ph.salt, 'base64'), 20000, 32, 'sha256').toString('base64'), ph.hash);
});

test('pin: five wrong PINs (pin and mark together) lock checks for 60 s, answered as not ready', async (t) => {
  const z = await withPin(t);
  for (let i = 0; i < 3; i++) await z.ask('zigdash/gate/pin', { id: `w${i}`, old: '0000', new: '1357' });
  for (let i = 0; i < 2; i++) await z.ask('zigdash/gate/0xgate/mark', { id: `mw${i}`, pin: '0000', gate: { input: 'step' } });
  // The real owner, right PIN, during the lock: "no answer", never "wrong PIN".
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm-ok', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm-ok', why: 'not_ready' });
  t.mock.timers.tick(60001);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm-ok2', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm-ok2', ok: true });
});

test('requests: a repeated id gets the first answer again and is never acted on twice', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/pin', { id: 'p1', new: '1357' });
  assert.deepEqual(z.answers('zigdash/gate/pin/result'), [{ id: 'p1', ok: true }, { id: 'p1', ok: true }]);
  const ph = JSON.parse(z.at('zigdash/gate/pinhash'));
  assert.equal(crypto.pbkdf2Sync('2468', Buffer.from(ph.salt, 'base64'), 20000, 32, 'sha256').toString('base64'), ph.hash, 'still the first PIN');
  assert.ok(z.all('zigdash/gate/pin/result').every((p) => !p.retain), 'answers are never retained');
});

test('requests: dropped for 2 s after the subscribe and after each broker reconnect, both bridge/state formats', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { file: EMPTY });
  await z.engine.start();
  await z.ask('zigdash/gate/pin', { id: 'early', new: '2468' });
  assert.equal(z.all('zigdash/gate/pin/result').length, 0, 'a retained request at subscribe is not a tap');
  t.mock.timers.tick(2001);
  for (const [i, online] of [JSON.stringify({ state: 'online' }), 'online'].entries()) {
    z.z2mPublished('zigbee2mqtt/bridge/state', online);
    await z.ask('zigdash/gate/pin', { id: `re${i}`, new: '2468' });
    assert.equal(z.all('zigdash/gate/pin/result').length, 0, 'replayed on resubscribe');
    t.mock.timers.tick(2001);
  }
  await z.ask('zigdash/gate/pin', { id: 'late', new: '2468' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'late', ok: true });
});

// ---------- marking ----------

test('mark: a gate is stored as step with a new rev, its copy retained with skipReceive off', async (t) => {
  const z = await withGate(t);
  const c = z.copy('0xgate');
  assert.deepEqual({ ...c, at: undefined }, {
    v: 1, rev: 1, ieee: '0xgate', name: 'Gate', input: 'step', kind: 'relay', sensor: null, pressSeconds: 1, by: null, at: undefined,
  });
  const last = z.all('zigdash/gates/0xgate').at(-1);
  assert.ok(last.retain && last.receive);
  assert.equal(z.file().gates['0xgate'].rev, 1);
  assert.equal(JSON.parse(z.at('zigdash/automations/state')).gates, 1);
});

test('mark: refusals in order (no PIN, wrong PIN, device, endpoint, kind, rules, groups)', async (t) => {
  const groups = [{ name: 'Outside', zh: { members: [{ getDevice: () => ({ ieeeAddr: '0xlamp' }) }] } }];
  const z = await ready(t, { groups });
  const mark = async (ieee, body) => { await z.ask(`zigdash/gate/${ieee}/mark`, { id: crypto.randomUUID(), pin: '2468', ...body }); return z.answer(`zigdash/gate/${ieee}/result`).why; };
  assert.equal(await mark('0xgate', { gate: { input: 'step' } }), 'wrong_pin', 'no PIN set yet');
  await z.ask('zigdash/gate/pin', { id: 'p1', new: '2468' });
  assert.equal(await mark('0xgate', { pin: '9999', gate: { input: 'step' } }), 'wrong_pin');
  assert.equal(await mark('0xnone', { gate: { input: 'step' } }), 'blocked', 'not a device');
  assert.equal(await mark('0xtwo', { gate: { input: 'step', endpoint: '1' } }), 'blocked', 'numeric endpoint');
  assert.equal(await mark('0xtwo', { gate: { input: 'step', endpoint: 'default' } }), 'blocked');
  assert.equal(await mark('0xgate', { gate: { input: 'step', kind: 'trigger' } }), 'blocked', 'trigger: C6b');
  assert.equal(await mark('0xlamp', { gate: { input: 'step' } }), 'blocked', 'in a group');
  for (const command of [{ ieee: '0xgate' }, { topic: 'zigbee2mqtt/Gate/set' }, { topic: 'zigbee2mqtt/Gate/l1/set' }, { topic: 'zigbee2mqtt/0xgate/set' }]) {
    z.mqttIn('zigdash/automations/rules/r1', JSON.stringify({ v: 1, enabled: true, conditions: [], trigger: { type: 'time', at: '07:00' }, action: { type: 'device', commands: [{ ...command, payload: { state: 'ON' } }] } }));
    assert.equal(await mark('0xgate', { gate: { input: 'step' } }), 'blocked', JSON.stringify(command));
  }
  z.mqttIn('zigdash/automations/rules/r1', '');
  assert.equal(await mark('0xgate', { gate: { input: 'step' } }), undefined, 'ok once the rule is gone');
  // One gate per device: another gang of it is refused.
  assert.equal(await mark('0xgate', { gate: { input: 'step', endpoint: 'l2' } }), 'blocked');
  z.engine.stoppedSelf = true;
  assert.equal(await mark('0xgate', { gate: { input: 'step' } }), 'stopped');
});

test('mark: OPEN needs two ok check presses in 10 min, only from step; a new gate asked OPEN is refused', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm0', pin: '2468', gate: { input: 'open' } });
  assert.deepEqual(result(z), { id: 'm0', why: 'check_expired' });
  assert.equal(z.copy('0xgate'), undefined, 'nothing stored');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step' } });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'open' } });
  assert.deepEqual(result(z), { id: 'm2', why: 'check_expired' });
  for (const id of ['c1', 'c2']) {
    press(z, id);
    z.device('0xgate', { state: 'ON' });
    assert.deepEqual(result(z), { id, ok: true });
    t.mock.timers.tick(4000);
  }
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm3', pin: '2468', gate: { input: 'open' } });
  assert.deepEqual(result(z), { id: 'm3', ok: true });
  assert.equal(z.copy('0xgate').input, 'open');
  // The sensor step long after: the gate is OPEN already, no pair needed.
  t.mock.timers.tick(11 * 60000);
  const sensor = { ieee: '0xdoor', property: 'contact', closedValue: true };
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm4', pin: '2468', gate: { input: 'open', sensor } });
  assert.deepEqual(result(z), { id: 'm4', ok: true });
  assert.deepEqual(z.copy('0xgate').sensor, sensor);
  // Back to step never needs it.
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm5', pin: '2468', gate: { input: 'step', sensor } });
  assert.deepEqual(result(z), { id: 'm5', ok: true });
  assert.equal(z.copy('0xgate').rev, 4);
});

test('mark: an unmark needs only the PIN, works for a device that is gone, and forgets the pair', async (t) => {
  const z = await withGate(t);
  for (const id of ['c1', 'c2']) { press(z, id); z.device('0xgate', { state: 'ON' }); t.mock.timers.tick(4000); }
  delete z.devices['0xgate'];
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', pin: '2468', removed: true });
  assert.deepEqual(result(z), { id: 'u1', ok: true });
  assert.deepEqual(z.copy('0xgate'), { v: 1, rev: 2, removed: true });
  assert.deepEqual(z.file().gates, {});
  assert.equal(z.file().removed['0xgate'], 2);
  z.devices['0xgate'] = { name: 'Gate', ieeeAddr: '0xgate', isDevice: () => true };
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step' } });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm3', pin: '2468', gate: { input: 'open' } });
  assert.deepEqual(result(z), { id: 'm3', why: 'check_expired' }, 'the pair went with the unmark');
});

// ---------- the copies ----------

test('copies: our echo changes nothing; a different copy is put right with rev above all seen, saved', async (t) => {
  const z = await withGate(t);
  const n = z.all('zigdash/gates/0xgate').length;
  z.echo('zigdash/gates/0xgate');
  assert.equal(z.all('zigdash/gates/0xgate').length, n, 'echo');
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...z.copy('0xgate'), rev: 9, input: 'open' }));
  assert.equal(z.copy('0xgate').rev, 10);
  assert.equal(z.copy('0xgate').input, 'step');
  assert.equal(z.file().gates['0xgate'].rev, 10, 'kept in the file');
  // Same content, higher rev: taken; the next mark goes above it.
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...z.copy('0xgate'), rev: 20 }));
  assert.equal(z.copy('0xgate').rev, 20, 'taken, so a republish never goes under it');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step', pressSeconds: 2 } });
  assert.equal(z.copy('0xgate').rev, 21);
  // Cleared by someone: ours again.
  z.mqttIn('zigdash/gates/0xgate', '');
  assert.equal(z.copy('0xgate').rev, 22);
});

test('copies: two quick publishes and their late echoes do not ping-pong', async (t) => {
  const z = await withGate(t);
  const first = z.at('zigdash/gates/0xgate');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step', pressSeconds: 2 } });
  const second = z.at('zigdash/gates/0xgate');
  const n = z.all('zigdash/gates/0xgate').length;
  z.mqttIn('zigdash/gates/0xgate', first);
  z.mqttIn('zigdash/gates/0xgate', second);
  assert.equal(z.all('zigdash/gates/0xgate').length, n);
});

test('copies: a live copy of a gate the file does not have gets a tombstone; a pinhash written by others is put back', async (t) => {
  const z = await withPin(t);
  z.mqttIn('zigdash/gates/0xlamp', JSON.stringify({ v: 1, rev: 3, ieee: '0xlamp', name: 'Lamp', input: 'open' }));
  assert.deepEqual(z.copy('0xlamp'), { v: 1, rev: 4, removed: true });
  assert.equal(z.file().removed['0xlamp'], 4);
  const ours = z.at('zigdash/gate/pinhash');
  z.mqttIn('zigdash/gate/pinhash', JSON.stringify({ v: 1, none: true }));
  assert.equal(z.at('zigdash/gate/pinhash'), ours);
});

test('copies: gates go out right before the state on the 30 s pass and on each broker connect', async (t) => {
  const z = await withGate(t);
  const order = () => z.published.slice(-3).map((p) => p.topic);
  t.mock.timers.tick(30000);
  assert.deepEqual(order(), ['zigdash/gates/0xgate', 'zigdash/gate/pinhash', 'zigdash/automations/state']);
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  assert.deepEqual(order(), ['zigdash/gates/0xgate', 'zigdash/gate/pinhash', 'zigdash/automations/state']);
});

test('copies: a rename in Zigbee2MQTT is published with a new rev and saved; a device that is gone keeps its name, never throws', async (t) => {
  const z = await withGate(t);
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  assert.equal(z.copy('0xgate').name, 'Front gate');
  assert.equal(z.copy('0xgate').rev, 2);
  assert.equal(z.file().gates['0xgate'].name, 'Front gate');
  delete z.devices['0xgate'];
  t.mock.timers.tick(30000);
  assert.equal(z.copy('0xgate').name, 'Front gate');
  assert.deepEqual(z.engine.crashTimes, []);
});

// ---------- the file ----------

test('file: no file: requests wait, then the retained copies are adopted as step, the PIN never', async (t) => {
  mocked(t);
  const retained = {
    'zigdash/gates/0xgate': JSON.stringify({ v: 1, rev: 5, ieee: '0xgate', endpoint: 'l1', name: 'Gate', input: 'open', kind: 'relay', sensor: { ieee: '0xdoor', property: 'contact', closedValue: true }, pressSeconds: 2 }),
    'zigdash/gates/0xtwo': JSON.stringify({ v: 7, whatever: true }),
    'zigdash/gates/0xlamp': JSON.stringify({ v: 1, rev: 2, removed: true }),
    'zigdash/gate/pinhash': JSON.stringify({ v: 1, salt: 'AAECAwQFBgcICQoLDA0ODw==', iter: 20000, hash: 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=' }),
  };
  const z = fakeZ2m(t, { retained });
  await z.engine.start();
  assert.equal(z.all('zigdash/gates/0xgate').length, 0, 'nothing put right before the adopt');
  t.mock.timers.tick(2001);
  await z.ask('zigdash/gate/pin', { id: 'p1', new: '1357' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p1', why: 'not_ready' });
  t.mock.timers.tick(3000);
  const gate = z.copy('0xgate');
  assert.equal(gate.input, 'step', 'OPEN needs the guided check again');
  assert.equal(gate.endpoint, 'l1');
  assert.deepEqual(gate.sensor, { ieee: '0xdoor', property: 'contact', closedValue: true });
  assert.equal(gate.pressSeconds, 2);
  assert.equal(gate.rev, 6);
  const newer = z.copy('0xtwo');
  assert.equal(newer.endpoint, undefined, 'unreadable: the whole device is the gate');
  assert.equal(newer.name, 'Two gang');
  assert.deepEqual(z.copy('0xlamp'), { v: 1, rev: 3, removed: true });
  assert.equal(z.at('zigdash/gate/pinhash'), JSON.stringify({ v: 1, none: true }));
  assert.equal(z.file().pin, null);
  assert.deepEqual(Object.keys(z.file().gates).sort(), ['0xgate', '0xtwo']);
  await z.ask('zigdash/gate/pin', { id: 'p2', new: '1357' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p2', ok: true }, 'a first PIN again');
});

test('file: an unreadable or newer file is kept aside, never overwritten; the write leaves no temp file', async (t) => {
  for (const bad of ['{not json', JSON.stringify({ v: 2, gates: {}, more: 'x' })]) {
    mocked(t);
    const z = fakeZ2m(t, { file: bad });
    await z.engine.start();
    t.mock.timers.tick(5001);
    const names = fs.readdirSync(z.dir);
    const aside = names.filter((n) => n.startsWith(`${G.GATES_FILE}.bad-`));
    assert.equal(aside.length, 1, names.join());
    assert.equal(fs.readFileSync(path.join(z.dir, aside[0]), 'utf8'), bad);
    assert.deepEqual(z.file(), EMPTY);
    assert.ok(!names.includes(`${G.GATES_FILE}.tmp`));
    await z.engine.stop();
    t.mock.timers.reset();
  }
});

test('file: gates come back after a restart, before any state', async (t) => {
  const z = await withGate(t);
  const saved = fs.readFileSync(path.join(z.dir, G.GATES_FILE), 'utf8');
  await z.engine.stop();
  t.mock.timers.reset();
  mocked(t);
  const z2 = fakeZ2m(t, { file: saved });
  await z2.engine.start();
  const first = z2.published.findIndex((p) => p.topic === 'zigdash/automations/state');
  const gate = z2.published.findIndex((p) => p.topic === 'zigdash/gates/0xgate');
  assert.ok(gate >= 0 && gate < first, 'gates before the first state');
  assert.equal(z2.copy('0xgate').rev, 1);
});

// ---------- the guided check press ----------

test('press: answered on the relay report in the event payload, ON late in the window', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  assert.deepEqual(sets(z), [{ state: 'ON' }], 'plain ON, no on_time');
  t.mock.timers.tick(1500);
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(result(z), { id: 'c1', ok: true });
  t.mock.timers.tick(500);
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }], "the hub's OFF at pressSeconds + 1 s");
});

test('press: an OFF before our OFF answers (an inching relay already ended it); our OFF echo alone never does', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  z.device('0xgate', { state: 'OFF' });
  assert.deepEqual(result(z), { id: 'c1', ok: true });
  t.mock.timers.tick(4000);
  press(z, 'c2');
  t.mock.timers.tick(2000); // our OFF goes out
  z.device('0xgate', { state: 'OFF' });
  assert.equal(result(z).id, 'c1', 'no answer yet');
  t.mock.timers.tick(1500);
  assert.deepEqual(result(z), { id: 'c2', why: 'not_pressed' });
});

test('press: the cached state alone (power, linkquality reports) never answers', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  z.device('0xgate', { linkquality: 120 }, { state: 'ON', linkquality: 120 });
  t.mock.timers.tick(3500);
  assert.deepEqual(result(z), { id: 'c1', why: 'not_pressed' });
});

test('press: busy within 3 s; a repeated id is not pressed again; not a gate', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  press(z, 'c2');
  assert.deepEqual(result(z), { id: 'c2', why: 'busy' });
  press(z, 'c1');
  assert.equal(sets(z).length, 1, 'pressed once');
  z.mqttIn('zigdash/gate/0xlamp/press', JSON.stringify({ id: 'x1', check: true, expect: 'any', at: Date.now() }));
  assert.equal(z.answer('zigdash/gate/0xlamp/result').why, 'blocked');
});

test('press: one OFF per gate, replaced by the next press', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step', pressSeconds: 3 } });
  press(z, 'c1'); // OFF due at 4 s
  t.mock.timers.tick(3100);
  press(z, 'c2'); // replaces it: OFF at 3.1 + 4 s
  t.mock.timers.tick(1000);
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'ON' }], 'the first OFF never cut the second press short');
  t.mock.timers.tick(3000);
  assert.deepEqual(sets(z).at(-1), { state: 'OFF' });
});

test('press: an unmark drops the waiting answer; its OFF still fires', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', pin: '2468', removed: true });
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(z.answers('zigdash/gate/0xgate/result').slice(-2).map(({ hub, ...a }) => a), [{ id: 'c1', why: 'not_pressed' }, { id: 'u1', ok: true }]);
  t.mock.timers.tick(2000);
  assert.deepEqual(sets(z).at(-1), { state: 'OFF' });
});

// ---------- the watchdog ----------

test('watchdog: an ON from elsewhere is ended at pressSeconds + 2 s; a repeated ON does not restart it', async (t) => {
  const z = await withGate(t);
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(2000);
  z.device('0xgate', { state: 'ON', power: 3 });
  t.mock.timers.tick(1000);
  assert.deepEqual(sets(z), [{ state: 'OFF' }]);
  assert.ok(z.logs.some((l) => l.includes('press stuck, ended by the hub')));
});

test('watchdog: an OFF clears it; it runs on a self-stopped Engine; a gang key of a two-gang gate', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/0xtwo/mark', { id: 'm1', pin: '2468', gate: { input: 'step', endpoint: 'l2' } });
  z.engine.stoppedSelf = true;
  z.device('0xtwo', { state_l1: 'ON', state_l2: 'ON' });
  t.mock.timers.tick(1000);
  z.device('0xtwo', { state_l2: 'OFF' });
  t.mock.timers.tick(5000);
  assert.deepEqual(z.injected, [], 'cleared');
  z.device('0xtwo', { state_l2: 'ON' });
  t.mock.timers.tick(3000);
  assert.deepEqual(z.injected, [{ topic: 'zigbee2mqtt/Two gang/set', payload: { state_l2: 'OFF' } }], 'only the gate gang');
});

test('watchdog: a gate already ON in the state cache at start is ended too', async (t) => {
  const z = await withGate(t);
  const saved = fs.readFileSync(path.join(z.dir, G.GATES_FILE), 'utf8');
  await z.engine.stop();
  t.mock.timers.reset();
  mocked(t);
  const z2 = fakeZ2m(t, { file: saved, cache: { '0xgate': { state: 'ON', linkquality: 100 } } });
  await z2.engine.start();
  t.mock.timers.tick(3000);
  assert.deepEqual(sets(z2), [{ state: 'OFF' }]);
});

// ---------- review 1 (C6a 7/10) ----------

test('requests: a retained request already on the broker at start is not a tap', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { file: EMPTY, retained: { 'zigdash/gate/pin': JSON.stringify({ id: 'old', new: '2468' }) } });
  await z.engine.start();
  await z.engine.gates.queue;
  assert.equal(z.all('zigdash/gate/pin/result').length, 0);
  assert.equal(z.engine.gates.pin, null);
});

test('requests: a handler that throws answers blocked and never counts toward the self-stop', async (t) => {
  const z = await withPin(t);
  z.engine.gatesUsedBy = () => { throw new Error('boom'); };
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(result(z), { id: 'm1', why: 'blocked' });
  z.engine.gatesEntity = () => { throw new Error('boom'); };
  press(z, 'c1');
  z.mqttIn('zigdash/gates/0xlamp', JSON.stringify({ v: 1, rev: 1, ieee: '0xlamp', name: 'Lamp' }));
  assert.deepEqual(z.engine.crashTimes, []);
  assert.equal(z.engine.stoppedSelf, false);
});

test('file: a write that fails changes nothing: refused, nothing published, the next pass neither', async (t) => {
  const z = await withPin(t);
  const n = z.published.length;
  // A full or read-only disk (a stub: chmod means nothing to root in CI).
  z.engine.gatesWriteFile = () => { throw new Error('ENOSPC'); };
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(result(z), { id: 'm1', why: 'blocked' });
  assert.equal(z.engine.gates.gates.size, 0);
  const ph = z.at('zigdash/gate/pinhash');
  await z.ask('zigdash/gate/pin', { id: 'p2', old: '2468', new: '1357' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p2', why: 'blocked' });
  t.mock.timers.tick(30000);
  assert.equal(z.copy('0xgate'), undefined);
  assert.equal(z.at('zigdash/gate/pinhash'), ph, 'the old PIN still');
  assert.ok(z.published.slice(n).every((p) => p.topic !== 'zigdash/gates/0xgate'));
});

test('mark: groups that cannot be read refuse (never "in no group")', async (t) => {
  const groups = { [Symbol.iterator]() { throw new Error('zigbee busy'); } };
  const z = await withPin(t, { groups });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(result(z), { id: 'm1', why: 'blocked' });
});

test('watchdog: a lost OFF is sent again until the relay reports OFF, at most 5 times', async (t) => {
  const z = await withGate(t);
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(3000);
  z.device('0xgate', { state: 'ON' }); // the OFF was lost
  t.mock.timers.tick(3000);
  assert.equal(sets(z).length, 2);
  for (let i = 0; i < 20; i++) t.mock.timers.tick(3000);
  assert.equal(sets(z).length, 5);
  z.device('0xgate', { state: 'OFF' });
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(3000);
  assert.equal(sets(z).length, 6, 'a new ON starts over');
});

test('stop: a press the hub has not ended yet gets its OFF', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  await z.engine.stop();
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }]);
});

test('stop: a gate left ON gets its OFF', async (t) => {
  const z = await withGate(t);
  z.device('0xgate', { state: 'ON' });
  await z.engine.stop();
  assert.deepEqual(sets(z), [{ state: 'OFF' }]);
});

test('press: the OFF of a previous press never answers the next one', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(3000); // c1's OFF went out at 2 s, its report comes late
  press(z, 'c2');
  t.mock.timers.tick(100);
  z.device('0xgate', { state: 'OFF' });
  t.mock.timers.tick(3500);
  assert.deepEqual(result(z), { id: 'c2', why: 'not_pressed' });
});

test('press: a press still waiting gets its answer when the next one replaces it', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  t.mock.timers.tick(3200);
  press(z, 'c2');
  assert.deepEqual(z.answers('zigdash/gate/0xgate/result').slice(-1).map(({ hub, ...a }) => a), [{ id: 'c1', why: 'not_pressed' }]);
});

test('file: no file: a copy the broker hands over late is adopted for a minute, then tombstoned', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  t.mock.timers.tick(5001);
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 4, ieee: '0xgate', name: 'Gate', input: 'open', kind: 'relay', sensor: null, pressSeconds: 1 }));
  assert.equal(z.copy('0xgate').input, 'step');
  assert.equal(z.copy('0xgate').rev, 5);
  assert.ok(z.file().gates['0xgate']);
  t.mock.timers.tick(60000);
  z.mqttIn('zigdash/gates/0xtwo', JSON.stringify({ v: 1, rev: 2, ieee: '0xtwo', name: 'Two gang', input: 'step' }));
  assert.deepEqual(z.copy('0xtwo'), { v: 1, rev: 3, removed: true });
});

test('copies: a higher rev with the same content is taken and saved; a restart never goes back under it', async (t) => {
  const z = await withGate(t);
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...z.copy('0xgate'), rev: 20 }));
  assert.equal(z.file().gates['0xgate'].rev, 20);
  t.mock.timers.tick(30000);
  assert.equal(z.copy('0xgate').rev, 20);
});

test('copies: with the broker echoing everything back, passes and marks stay bounded', async (t) => {
  const z = await withGate(t);
  z.flush();
  const n = z.published.length;
  for (let i = 0; i < 4; i++) { t.mock.timers.tick(30000); z.flush(); }
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step', pressSeconds: 2 } });
  z.flush();
  // 4 passes x (gate, pinhash) + the mark's copy and answer: no echo is answered.
  const gateTopics = z.published.slice(n).filter((p) => p.topic.startsWith('zigdash/gate')).map((p) => p.topic);
  assert.equal(gateTopics.length, 4 * 2 + 2, JSON.stringify(gateTopics));
  assert.equal(z.copy('0xgate').rev, 2);
});

test('copies: a second writer that keeps overwriting is answered at most 10 times a minute', async (t) => {
  const z = await withGate(t);
  const n = z.all('zigdash/gates/0xgate').length;
  for (let i = 0; i < 30; i++) z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 100 + i, ieee: '0xgate', name: 'Gate', input: 'open' }));
  assert.equal(z.all('zigdash/gates/0xgate').length - n, 10);
  assert.ok(z.logs.some((l) => l.includes('keeps being overwritten')));
});

test('copies: a topic below a gate topic is not a gate', async (t) => {
  const z = await withPin(t);
  z.mqttIn('zigdash/gates/0xgate/extra', JSON.stringify({ v: 1, rev: 1, name: 'x' }));
  assert.equal(z.all('zigdash/gates/0xgate/extra').length, 0);
  assert.deepEqual(z.file().removed, {});
});

// ---------- review 2 (C6a 8/10) ----------

test('watchdog: out of tries, the next ON report (a relay back on the mesh) starts over', async (t) => {
  const z = await withGate(t);
  z.device('0xgate', { state: 'ON' });
  for (let i = 0; i < 20; i++) t.mock.timers.tick(3000);
  assert.equal(sets(z).length, 5);
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(3000);
  assert.equal(sets(z).length, 6);
});

test('copies: an absurd or far-off rev is never taken or counted from', async (t) => {
  const z = await withGate(t);
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...z.copy('0xgate'), rev: 1e300 }));
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...z.copy('0xgate'), rev: 5000 }));
  assert.equal(z.file().gates['0xgate'].rev, 1);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step', pressSeconds: 2 } });
  assert.equal(z.copy('0xgate').rev, 5001, 'above the sane rev seen');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm3', pin: '2468', gate: { input: 'step', pressSeconds: 1 } });
  assert.equal(z.copy('0xgate').rev, 5002, 'still counting');
});

test('stop: a whole-device gate with one press pending still gets OFF on its other gang left ON', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/0xtwo/mark', { id: 'm1', pin: '2468', gate: { input: 'step' } });
  z.device('0xtwo', { state_l2: 'ON' });
  z.mqttIn('zigdash/gate/0xtwo/press', JSON.stringify({ id: 'c1', check: true, expect: 'any', at: Date.now() }));
  await z.engine.stop();
  const two = z.injected.filter((i) => i.topic === 'zigbee2mqtt/Two gang/set').map((i) => i.payload);
  assert.deepEqual(two, [{ state: 'ON' }, { state: 'OFF' }, { state_l2: 'OFF' }]);
});

test('file: no file: a broker that connects only later still gets a minute of late adopts', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  t.mock.timers.tick(5001);
  t.mock.timers.tick(90000); // broker still away
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 4, ieee: '0xgate', name: 'Gate', input: 'step' }));
  assert.equal(z.copy('0xgate').input, 'step');
  assert.ok(z.file().gates['0xgate']);
});

test('file: no file, broker already connected: a reconnect days later opens no adopt window', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  t.mock.timers.tick(5001);
  t.mock.timers.tick(120000);
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 4, ieee: '0xgate', name: 'Gate', input: 'step' }));
  assert.deepEqual(z.copy('0xgate'), { v: 1, rev: 5, removed: true });
});
