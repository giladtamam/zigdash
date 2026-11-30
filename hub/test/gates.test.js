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
    resolveEntity: (k) => (k && typeof k === 'object' ? devices[k.ieeeAddr] : undefined) ||
      devices[k] || Object.values(devices).find((d) => d.name === k) ||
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

/** The gate PIN 2468 (gate_pin_test.dart's vector), as a file keeps it. */
const PIN_2468 = { salt: 'AAECAwQFBgcICQoLDA0ODw==', iter: 20000, hash: 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=' };

/** A started Engine whose Home has the gate PIN 2468, set before v1 (which sets none). */
async function withPin(t, opts) {
  return ready(t, { file: { ...EMPTY, pin: PIN_2468 }, ...opts });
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

test('pin: v1 has no way to set a PIN: a first one is refused, pinhash stays none', async (t) => {
  const z = await ready(t);
  for (const [id, body] of [['p1', { new: '2468' }], ['p2', { old: '1357', new: '2468' }]]) {
    await z.ask('zigdash/gate/pin', { id, ...body });
    assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id, why: 'blocked' });
  }
  assert.deepEqual(JSON.parse(z.at('zigdash/gate/pinhash')), { v: 1, none: true });
  assert.equal(z.file().pin, null);
  t.mock.timers.tick(30000);
  assert.deepEqual(JSON.parse(z.at('zigdash/gate/pinhash')), { v: 1, none: true });
});

test('pin: a PIN set earlier is published in the format the app reads; a first PIN over it is refused', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/pin', { id: 'p1', old: '2468', new: '2468' });
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p1', ok: true });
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
  await z.ask('zigdash/gate/pin', { id: 'p1', old: '2468', new: '1357' });
  await z.ask('zigdash/gate/pin', { id: 'p1', old: '1357', new: '9999' });
  assert.deepEqual(z.answers('zigdash/gate/pin/result'), [{ id: 'p1', ok: true }, { id: 'p1', ok: true }]);
  const ph = JSON.parse(z.at('zigdash/gate/pinhash'));
  assert.equal(crypto.pbkdf2Sync('1357', Buffer.from(ph.salt, 'base64'), 20000, 32, 'sha256').toString('base64'), ph.hash, 'changed once');
  assert.ok(z.all('zigdash/gate/pin/result').every((p) => !p.retain), 'answers are never retained');
});

test('requests: dropped for 2 s after the subscribe and after each broker reconnect, both bridge/state formats', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { file: { ...EMPTY, pin: PIN_2468 } });
  await z.engine.start();
  await z.ask('zigdash/gate/pin', { id: 'early', old: '2468', new: '2468' });
  assert.equal(z.all('zigdash/gate/pin/result').length, 0, 'a retained request at subscribe is not a tap');
  t.mock.timers.tick(2001);
  for (const [i, online] of [JSON.stringify({ state: 'online' }), 'online'].entries()) {
    z.z2mPublished('zigbee2mqtt/bridge/state', online);
    await z.ask('zigdash/gate/pin', { id: `re${i}`, old: '2468', new: '2468' });
    assert.equal(z.all('zigdash/gate/pin/result').length, 0, 'replayed on resubscribe');
    t.mock.timers.tick(2001);
  }
  await z.ask('zigdash/gate/pin', { id: 'late', old: '2468', new: '2468' });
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

test('mark: no PIN set, mark and unmark need none', async (t) => {
  const z = await ready(t);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm1', ok: true });
  assert.equal(z.file().gates['0xgate'].input, 'step');
  assert.deepEqual(JSON.parse(z.at('zigdash/gate/pinhash')), { v: 1, none: true });
  // Whatever pin comes along is ignored while the Home has none.
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', pin: '9999', removed: true });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'u1', ok: true });
  assert.deepEqual(z.file().gates, {});
});

test('mark: a PIN set: mark and unmark without it, or with a wrong one, are refused', async (t) => {
  const z = await withPin(t);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm1', why: 'pin_exists' });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '1357', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm2', why: 'wrong_pin' });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm3', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'm3', ok: true });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', removed: true });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'u1', why: 'pin_exists' });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u2', pin: '0000', removed: true });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'u2', why: 'wrong_pin' });
  assert.equal(z.file().gates['0xgate'].input, 'step', 'still a gate');
});

test('mark: no pin sent while a PIN is set: pin_exists, never a strike toward the lockout', async (t) => {
  const z = await withPin(t);
  for (let i = 0; i < 6; i++) {
    await z.ask('zigdash/gate/0xgate/mark', { id: `n${i}`, gate: { input: 'step' } });
    assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: `n${i}`, why: 'pin_exists' });
  }
  await z.ask('zigdash/gate/0xgate/mark', { id: 'ok', pin: '2468', gate: { input: 'step' } });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'ok', ok: true }, 'not locked');
  // A wrong pin still strikes: five lock.
  for (let i = 0; i < 5; i++) await z.ask('zigdash/gate/0xgate/mark', { id: `w${i}`, pin: '0000', removed: true });
  await z.ask('zigdash/gate/0xgate/mark', { id: 'right', pin: '2468', removed: true });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'right', why: 'not_ready' });
});

test('mark: refusals in order (wrong PIN, device, endpoint, kind, rules, groups)', async (t) => {
  const groups = [{ name: 'Outside', zh: { members: [{ getDevice: () => ({ ieeeAddr: '0xlamp' }) }] } }];
  const z = await withPin(t, { groups });
  const mark = async (ieee, body) => { await z.ask(`zigdash/gate/${ieee}/mark`, { id: crypto.randomUUID(), pin: '2468', ...body }); return z.answer(`zigdash/gate/${ieee}/result`).why; };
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
  assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'p2', why: 'blocked' }, 'no first PIN in v1');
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

// ---------- C6b: the guards, hub time, tile presses, away ----------

const AT = '2026-11-30T12:00:00.000Z';
const gateRow = (ieee, name, over = {}) => ({ rev: 1, ieee, name, input: 'step', kind: 'relay', sensor: null, pressSeconds: 1, by: null, at: AT, ...over });
const SENSOR = { ieee: '0xdoor', property: 'contact', closedValue: true };
const member = (ieee) => ({ getDevice: () => ({ ieeeAddr: ieee }) });
const group = (name, ID, members) => ({ name, ID, isDevice: () => false, isGroup: () => true, zh: { members } });

/** A started Engine whose file already holds [gates] (ieee -> row), past the quiet window. */
async function withGates(t, gates, opts = {}) {
  return ready(t, { file: { v: 1, gates, removed: {}, pin: null }, ...opts });
}

const ruleWith = (command, trigger = { type: 'time', at: '07:00' }) => JSON.stringify({
  v: 1, enabled: true, conditions: [], trigger, action: { type: 'device', commands: [{ ...command, payload: { state: 'ON' } }] },
});
const state = (z) => JSON.parse(z.at('zigdash/automations/state'));
const tile = (z, id, extra = {}) => z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id, at: Date.now(), expect: 'closed', ...extra }));
const why = (z) => result(z).why;

// ----- the resolver -----

test('resolver: name, ieee, endpoint forms, a name with a slash, set/x/get; get and unknown names are not hits', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate'), '0xtwo': gateRow('0xtwo', 'Two gang', { endpoint: 'l2' }), '0xyard': gateRow('0xyard', 'Yard/Gate') });
  const hit = (topic) => z.engine.gatesHit(topic);
  assert.equal(hit('zigbee2mqtt/Gate/set'), '0xgate', 'name');
  assert.equal(hit('zigbee2mqtt/0xgate/set'), '0xgate', 'ieee');
  assert.equal(hit('zigbee2mqtt/Gate/set/state'), '0xgate', 'an attribute after set');
  assert.equal(hit('zigbee2mqtt/Two gang/l2/set'), '0xtwo', 'named endpoint');
  assert.equal(hit('zigbee2mqtt/Two gang/l1/set'), '0xtwo', 'any key: one gate per device');
  assert.equal(hit('zigbee2mqtt/Two gang/1/set'), '0xtwo', 'numeric endpoint');
  assert.equal(hit('zigbee2mqtt/Yard/Gate/set'), '0xyard', 'a name with a slash');
  assert.equal(hit('zigbee2mqtt/Yard/Gate/l1/set'), '0xyard', 'a name with a slash, and an endpoint');
  assert.equal(hit('zigbee2mqtt/Gate/set/x/get'), '0xgate', 'the first set or get wins');
  assert.equal(hit('zigbee2mqtt/Gate/get'), null);
  assert.equal(hit('zigbee2mqtt/Gate/get/x/set'), null, 'a get, as Zigbee2MQTT reads it');
  assert.equal(hit('zigbee2mqtt/Lamp/set'), null);
  assert.equal(hit('zigbee2mqtt/Nobody/set'), null, 'Zigbee2MQTT drops it too');
  assert.equal(hit('other/Gate/set'), null, 'not under the base');
});

test('resolver: a group with a gate and an unreadable group hit; bridge requests hit only while there are gates', async (t) => {
  const groups = [group('Outside', 7, [member('0xlamp'), member('0xGATE')]), group('Lamps', 8, [member('0xlamp')]),
    group('Broken', 9, undefined), group('Throws', 10, [{ getDevice: () => { throw new Error('gone'); } }])];
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') }, { groups });
  const hit = (topic) => z.engine.gatesHit(topic);
  assert.equal(hit('zigbee2mqtt/Outside/set'), '0xgate', 'a member in another case');
  assert.equal(hit('zigbee2mqtt/7/set'), '0xgate', 'by group id');
  assert.equal(hit('zigbee2mqtt/Lamps/set'), null);
  assert.equal(hit('zigbee2mqtt/Broken/set'), '0xgate', 'members unreadable: fails closed');
  assert.equal(hit('zigbee2mqtt/Throws/set'), '0xgate');
  for (const topic of ['zigbee2mqtt/bridge/request/action', 'zigbee2mqtt/Bridge/request/device/rename', 'zigbee2mqtt/BRIDGE/bind/x/set', 'zigbee2mqtt/Gate/bridge/set']) {
    assert.equal(hit(topic), '0xgate', topic);
  }
  z.engine.gates.gates.clear();
  assert.equal(hit('zigbee2mqtt/bridge/request/action'), null, 'no gates: nothing to guard');
});

test('resolver: a rule or Chat command {ieee} given as a name, a group id or in another case', async (t) => {
  const groups = [group('Outside', 7, [member('0xgate')])];
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') }, { groups });
  const hit = (c) => z.engine.gatesCommandHit(c);
  assert.equal(hit({ ieee: '0xgate' }), '0xgate');
  assert.equal(hit({ ieee: '0xGATE' }), '0xgate');
  assert.equal(hit({ ieee: 'Gate' }), '0xgate', 'a name');
  assert.ok(hit({ ieee: 7 }), 'a group id: send() resolves it through resolveEntity');
  assert.ok(hit({ ieee: { ieeeAddr: '0xgate' } }), 'an object: resolveEntity takes it as that device');
  assert.equal(hit({ ieee: '7' }), '0xgate', 'a group id');
  assert.equal(hit({ ieee: 'Outside' }), '0xgate', 'a group name');
  assert.equal(hit({ ieee: '0xlamp' }), null);
  assert.equal(hit({ topic: 'zigbee2mqtt/Gate/set' }), '0xgate');
  assert.equal(hit({ topic: 'zigbee2mqtt/bridge/request/action' }), '0xgate');
});

// ----- the guards -----

test('guards: a rule that sends to a gate is not loaded and is listed (every form); an unmark brings it back', async (t) => {
  const groups = [group('Outside', 7, [])];
  const z = await withGate(t, { groups });
  groups[0].zh.members.push(member('0xgate')); // after the mark, which refuses a relay in a group
  const forms = [{ ieee: '0xgate' }, { ieee: 'Gate' }, { ieee: '7' }, { topic: 'zigbee2mqtt/Gate/set' }, { topic: 'zigbee2mqtt/Gate/l1/set' },
    { topic: 'zigbee2mqtt/Outside/set' }, { topic: 'zigbee2mqtt/bridge/request/action' }];
  for (const [i, command] of forms.entries()) z.mqttIn(`zigdash/automations/rules/r${i}`, ruleWith(command));
  z.mqttIn('zigdash/automations/rules/ok', ruleWith({ ieee: '0xlamp' }));
  assert.deepEqual([...z.engine.rules.keys()], ['ok']);
  assert.deepEqual(state(z).rules_unknown.sort(), forms.map((_, i) => `r${i}`).sort());
  assert.equal(z.engine.unknown.r0, 'gate');
  assert.ok(z.logs.some((l) => l.includes('rule r0 sends to a gate')));
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', pin: '2468', removed: true });
  assert.equal(z.engine.rules.size, forms.length + 1, 'no gate any more: loaded again');
  assert.deepEqual(state(z).rules_unknown, []);
  // A deleted rule stays deleted.
  z.mqttIn('zigdash/automations/rules/r0', '');
  assert.equal(z.engine.rules.has('r0'), false);
});

test('guards: a rule loaded during the no-file settle is re-checked (moved to unknown) at the adopt', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { retained: { 'zigdash/gates/0xgate': JSON.stringify(gateRow('0xgate', 'Gate', { v: 1 })) } });
  await z.engine.start();
  z.mqttIn('zigdash/automations/rules/r1', ruleWith({ ieee: '0xgate' }));
  assert.equal(z.engine.rules.size, 1, 'no gates known yet');
  t.mock.timers.tick(5001);
  assert.equal(z.engine.rules.size, 0);
  assert.equal(z.engine.unknown.r1, 'gate');
  assert.deepEqual(state(z).rules_unknown, ['r1']);
});

test('guards: a rule re-checked on a late adopt', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  t.mock.timers.tick(5001);
  z.mqttIn('zigdash/automations/rules/r1', ruleWith({ topic: 'zigbee2mqtt/Gate/set' }));
  assert.equal(z.engine.rules.size, 1);
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, ...gateRow('0xgate', 'Gate', { rev: 3 }) }));
  assert.equal(z.engine.unknown.r1, 'gate');
});

test('guards: send() at run time drops a command to a group a gate joined after the rule loaded; the run counts it unsent', async (t) => {
  const groups = [group('Outside', 7, [member('0xlamp')])];
  const z = await withGate(t, { groups });
  z.mqttIn('zigdash/automations/rules/r1', JSON.stringify({ v: 1, enabled: true, conditions: [],
    trigger: { type: 'device', ieee: '0xdoor', property: 'contact', equals: false },
    action: { type: 'scene', commands: [{ topic: 'zigbee2mqtt/Outside/set', payload: { state: 'ON' } }, { ieee: '0xlamp', payload: { state: 'ON' } }] } }));
  assert.equal(z.engine.rules.size, 1, 'no gate in the group yet');
  groups[0].zh.members.push(member('0xgate'));
  z.device('0xdoor', { contact: false });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Lamp/set']);
  assert.equal(JSON.parse(z.at('zigdash/automations/recent'))[0].commands, 1);
  assert.ok(z.logs.some((l) => l.includes('command to zigbee2mqtt/Outside/set refused')));
});

test('guards: command() (rules by ieee, offAfter, Chat) never reaches a gate, also on a self-stopped Engine', async (t) => {
  const z = await withGate(t);
  z.engine.stoppedSelf = true;
  assert.equal(z.engine.command('0xgate', { state: 'ON' }), false);
  assert.equal(z.engine.command('Gate', { state: 'ON' }), false);
  assert.equal(z.engine.send({ topic: 'zigbee2mqtt/Gate/set', payload: { state: 'ON' } }), false);
  assert.equal(z.engine.command('0xlamp', { state: 'ON' }), true);
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Lamp/set']);
});

test('guards: the no-file settle drops rule commands (not held), then they go again', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  z.mqttIn('zigdash/automations/rules/r1', JSON.stringify({ v: 1, enabled: true, conditions: [],
    trigger: { type: 'device', ieee: '0xdoor', property: 'contact', equals: false }, action: { type: 'device', commands: [{ ieee: '0xlamp', payload: { state: 'ON' } }] } }));
  z.device('0xdoor', { contact: false });
  assert.deepEqual(z.injected, []);
  assert.ok(z.logs.some((l) => l.includes('not ready yet, command to 0xlamp dropped')));
  t.mock.timers.tick(5001);
  assert.deepEqual(z.injected, [], 'dropped, never delivered late');
  z.device('0xdoor', { contact: true });
  z.device('0xdoor', { contact: false });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Lamp/set']);
});

// ----- hub time -----

test('ping: answered at once with the hub clock, never retained, also in the quiet window', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { file: EMPTY });
  await z.engine.start();
  z.mqttIn('zigdash/gate/ping', JSON.stringify({ id: 'k1', from: 'phone-a' }));
  assert.deepEqual(z.answer('zigdash/gate/pong'), { id: 'k1', hub: T0 });
  assert.equal(z.all('zigdash/gate/pong')[0].retain, false);
  z.mqttIn('zigdash/gate/ping', '{not json');
  z.mqttIn('zigdash/gate/ping', JSON.stringify({ from: 'phone-b' }));
  assert.equal(z.all('zigdash/gate/pong').length, 1, 'no id: no answer');
});

test('ping: one answer a second per phone, ten a second in all', async (t) => {
  const z = await ready(t);
  const ping = (id, from) => z.mqttIn('zigdash/gate/ping', JSON.stringify(from ? { id, from } : { id }));
  const pongs = () => z.answers('zigdash/gate/pong').map((p) => p.id);
  ping('a1', 'a');
  ping('a2', 'a');
  assert.deepEqual(pongs(), ['a1']);
  t.mock.timers.tick(1000);
  ping('a3', 'a');
  assert.deepEqual(pongs(), ['a1', 'a3']);
  t.mock.timers.tick(1000);
  for (let i = 0; i < 3; i++) ping(`n${i}`);
  assert.equal(pongs().length, 5, 'no from: only the cap');
  for (let i = 0; i < 12; i++) ping(`p${i}`, `phone${i}`);
  assert.equal(pongs().length, 12, '10 in a second in all');
  t.mock.timers.tick(1000);
  ping('p99', 'phone0');
  assert.equal(pongs().at(-1), 'p99');
});

// ----- tile presses -----

test('tile press: refusals in order: not_ready, stopped, blocked, late, busy, may_be_open; a repeated id first', async (t) => {
  // not_ready (the settle) before late; its id answers the same once ready.
  mocked(t);
  const z0 = fakeZ2m(t, { retained: { 'zigdash/gates/0xgate': JSON.stringify(gateRow('0xgate', 'Gate', { v: 1 })) } });
  await z0.engine.start();
  t.mock.timers.tick(2001);
  tile(z0, 's1', { at: 'late' });
  assert.equal(why(z0), 'not_ready');
  t.mock.timers.tick(3000);
  tile(z0, 's1', { expect: 'any' });
  assert.deepEqual(z0.answers('zigdash/gate/0xgate/result').map((a) => a.why), ['not_ready', 'not_ready'], 'the first answer again');
  assert.equal(sets(z0).length, 0);
  t.mock.timers.reset();

  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }), '0xtrig': gateRow('0xtrig', 'Trigger', { kind: 'trigger' }) });
  z.engine.stoppedSelf = true;
  tile(z, 'a1', { at: 0 });
  assert.equal(why(z), 'stopped');
  z.engine.stoppedSelf = false;
  z.mqttIn('zigdash/gate/0xlamp/press', JSON.stringify({ id: 'a2', at: 0 }));
  assert.equal(z.answer('zigdash/gate/0xlamp/result').why, 'blocked', 'not a gate, before late');
  z.mqttIn('zigdash/gate/0xtrig/press', JSON.stringify({ id: 'a3', at: Date.now(), expect: 'any' }));
  assert.equal(z.answer('zigdash/gate/0xtrig/result').why, 'blocked', 'trigger gates: not in C6b');
  delete z.devices['0xgate'];
  tile(z, 'a4', { at: 0 });
  assert.equal(why(z), 'blocked', 'the device is gone');
  z.devices['0xgate'] = { name: 'Gate', ieeeAddr: '0xgate', isDevice: () => true, isGroup: () => false };
  for (const [i, at] of [undefined, 'now', Date.now() - 10001, Date.now() + 2001, T0 - 1, NaN].entries()) {
    tile(z, `l${i}`, { at, expect: 'any' });
    assert.equal(why(z), 'late', String(at));
  }
  t.mock.timers.tick(20000);
  tile(z, 'ok1', { at: Date.now() - 10000, expect: 'any' });
  assert.equal(sets(z).length, 1, '10 s old is still on time');
  tile(z, 'l9', { at: 0 });
  assert.equal(why(z), 'late', 'late before busy');
  tile(z, 'b1', { at: Date.now() + 2000 });
  assert.equal(why(z), 'busy', 'busy before may_be_open');
  t.mock.timers.tick(3000);
  tile(z, 'm1');
  assert.equal(why(z), 'may_be_open', 'the sensor never reported');
  tile(z, 'm2', { expect: 'any' });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result(z).ok, true, 'a may_be_open refusal is not a press: the hold right after it is not busy');
});

test('tile press: answers carry the hub clock; repeated ids get the first answer with its clock', async (t) => {
  const z = await withGate(t);
  tile(z, 'h1', { expect: 'any' });
  z.device('0xgate', { state: 'ON' });
  const first = z.answer('zigdash/gate/0xgate/result');
  assert.deepEqual(first, { id: 'h1', ok: true, hub: Date.now() });
  t.mock.timers.tick(500);
  tile(z, 'h1', { expect: 'any' });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), first);
  tile(z, 'h2', { expect: 'any' });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 'h2', why: 'busy', hub: Date.now() });
  assert.ok(z.all('zigdash/gate/0xgate/result').every((p) => !p.retain));
});

test('tile press: a step gate presses on expect closed only with the sensor closed and fresh', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) });
  const door = z.devices['0xdoor'];
  let n = 0;
  // A tap, then the relay's report (it answers a press; a refusal has none waiting).
  const tap = (extra) => {
    t.mock.timers.tick(3001);
    tile(z, `t${n++}`, extra);
    z.device('0xgate', { state: 'ON' });
    z.device('0xgate', { state: 'OFF' });
    return result(z).ok ? 'pressed' : why(z);
  };
  door.zh.lastSeen = Date.now();
  assert.equal(tap(), 'may_be_open', 'value unknown');
  z.device('0xdoor', { contact: false });
  assert.equal(tap(), 'may_be_open', 'open');
  z.device('0xdoor', { battery: 90 }, { battery: 90, contact: true });
  assert.equal(tap(), 'may_be_open', "the cached state isn't a report");
  z.device('0xdoor', { contact: true });
  door.zh.lastSeen = Date.now();
  assert.equal(tap(), 'pressed', 'closed and fresh');
  door.zh.lastSeen = Date.now();
  assert.equal(tap({ expect: 'whatever' }), 'pressed', 'anything but any counts as closed');
  door.zh.lastSeen = Date.now() - 3 * 3600000;
  assert.equal(tap({ expect: undefined }), 'may_be_open', 'over 3 h: stale (no expect counts as closed)');
  door.zh.lastSeen = Date.now() - 3 * 3600000 + 3002;
  assert.equal(tap(), 'pressed', 'just inside 3 h');
  door.zh.lastSeen = Date.now() + 60000;
  assert.equal(tap(), 'may_be_open', 'lastSeen in the future (a clock that jumped back): stale');
  delete door.zh.lastSeen;
  assert.equal(tap(), 'may_be_open', 'no lastSeen');
  assert.equal(tap({ expect: 'any' }), 'pressed', 'a hold skips the check');
  // An approved model has its own window.
  G.GATE_SENSOR_WINDOWS['SNZB-04'] = 60000;
  t.after(() => { delete G.GATE_SENSOR_WINDOWS['SNZB-04']; });
  door.zh.lastSeen = Date.now() - 3001 - 60001;
  assert.equal(tap(), 'may_be_open', 'outside the model window');
  door.zh.lastSeen = Date.now();
  assert.equal(tap(), 'pressed');
});

test('tile press: a step gate without a sensor refuses expect closed; an OPEN gate ignores expect', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate'), '0xtwo': gateRow('0xtwo', 'Two gang', { input: 'open', endpoint: 'l2' }) });
  tile(z, 's1');
  assert.equal(why(z), 'may_be_open');
  z.mqttIn('zigdash/gate/0xtwo/press', JSON.stringify({ id: 'o1', at: Date.now(), expect: 'closed' }));
  assert.equal(z.answer('zigdash/gate/0xtwo/result'), undefined, 'waiting for the report');
  z.device('0xtwo', { state_l2: 'ON' });
  assert.equal(z.answer('zigdash/gate/0xtwo/result').ok, true);
  assert.deepEqual(z.injected[0], { topic: 'zigbee2mqtt/Two gang/set', payload: { state_l2: 'ON' } });
});

test('tile press: the sensor seeded from the state cache at start presses at once', async (t) => {
  const cache = { '0xdoor': { contact: true, battery: 80 } };
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, { cache });
  z.devices['0xdoor'].zh.lastSeen = Date.now() - 60000;
  tile(z, 'c1');
  z.device('0xgate', { state: 'ON' });
  assert.equal(result(z).ok, true);
});

test('tile press: tile presses never count toward the OPEN pair', async (t) => {
  const z = await withGate(t);
  for (const id of ['t1', 't2']) { tile(z, id, { expect: 'any' }); z.device('0xgate', { state: 'ON' }); t.mock.timers.tick(4000); }
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'open' } });
  assert.deepEqual(result(z), { id: 'm2', why: 'check_expired' });
});

test('check press: late too', async (t) => {
  const z = await withGate(t);
  press(z, 'c1', { at: Date.now() - 10001 });
  assert.equal(why(z), 'late');
  press(z, 'c2', { at: undefined });
  assert.equal(why(z), 'late');
  assert.equal(sets(z).length, 0);
});

test('press: a press dropped in the quiet window is not pressed when its id comes again later', async (t) => {
  const z = await withGate(t);
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online'); // a reconnect: retained requests come again
  tile(z, 'q1', { expect: 'any' });
  assert.equal(z.all('zigdash/gate/0xgate/result').filter((p) => JSON.parse(p.payload).id === 'q1').length, 0);
  t.mock.timers.tick(2001);
  tile(z, 'q1', { expect: 'any' });
  assert.equal(sets(z).length, 0, 'never pressed');
  assert.equal(z.all('zigdash/gate/0xgate/result').filter((p) => JSON.parse(p.payload).id === 'q1').length, 0, 'and never answered');
});

// ----- away -----

function fakeRelay() {
  const client = new EventEmitter();
  client.published = [];
  client.subscribed = [];
  client.publish = (topic, payload, opts) => client.published.push({ topic, payload, opts });
  client.subscribe = (topic, opts) => client.subscribed.push({ topic, opts });
  client.end = () => { client.ended = true; };
  return client;
}

const homeKey = crypto.randomBytes(32);
const remoteCfg = { url: 'mqtts://relay.example:8883', homeId: 'h1', username: 'hub-h1', password: 'pw', key: homeKey.toString('base64') };

/** Remote on for [z]'s Engine; returns the relay and helpers to send sealed commands and read what went up. */
function withRelay(z) {
  const relay = fakeRelay();
  z.engine.mqttConnect = () => relay;
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('connect');
  const sealedOf = (obj) => H.seal(homeKey, { at: Date.now(), dir: 'c', ...obj });
  return {
    relay,
    sealedOf,
    /** Sends a sealed command (or an already sealed buffer) down; returns the buffer. */
    down: (objOrBuf) => { const buf = Buffer.isBuffer(objOrBuf) ? objOrBuf : sealedOf(objOrBuf); relay.emit('message', 'homes/h1/c', buf); return buf; },
    /** What went up on [topic]'s opaque id, opened. */
    up: (topic) => relay.published.filter((p) => p.topic === `homes/h1/s/${H.opaqueId(homeKey, topic)}` && p.payload && p.payload.length)
      .map((p) => ({ ...H.unseal(homeKey, p.payload), retain: p.opts.retain })),
  };
}

test('away: a sealed /set to a gate is dropped in every form; /get and other devices pass', async (t) => {
  const groups = [group('Outside', 7, [member('0xgate')]), group('Broken', 9, undefined)];
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate'), '0xtwo': gateRow('0xtwo', 'Two gang', { endpoint: 'l2' }), '0xyard': gateRow('0xyard', 'Yard/Gate') }, { groups });
  const { down } = withRelay(z);
  const forms = ['zigbee2mqtt/Gate/set', 'zigbee2mqtt/0xgate/set', 'zigbee2mqtt/Two gang/l2/set', 'zigbee2mqtt/Two gang/1/set',
    'zigbee2mqtt/Yard/Gate/set', 'zigbee2mqtt/Gate/set/x/get', 'zigbee2mqtt/Outside/set', 'zigbee2mqtt/7/set', 'zigbee2mqtt/Broken/set',
    'zigbee2mqtt/Bridge/request/action/set'];
  for (const topic of forms) down({ topic, payload: { state: 'ON' } });
  assert.deepEqual(z.injected, []);
  assert.equal(z.logs.filter((l) => l.includes('sealed command to a gate refused')).length, forms.length);
  down({ topic: 'zigbee2mqtt/Gate/get', payload: { state: '' } });
  down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' } });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Gate/get', 'zigbee2mqtt/Lamp/set']);
});

test('away: the no-file settle drops sealed /set (not held), lets /get through', async (t) => {
  mocked(t);
  const z = fakeZ2m(t);
  await z.engine.start();
  const { down } = withRelay(z);
  down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' } });
  down({ topic: 'zigbee2mqtt/Lamp/get', payload: { state: '' } });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Lamp/get']);
  t.mock.timers.tick(5001);
  assert.equal(z.injected.length, 1, 'never delivered late');
  down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' } });
  assert.equal(z.injected.at(-1).topic, 'zigbee2mqtt/Lamp/set');
});

test('away: a replayed seal (same IV) is dropped, whatever the first copy did', async (t) => {
  const z = await withGate(t);
  const { down, sealedOf } = withRelay(z);
  const buf = down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' } });
  down(buf);
  assert.equal(z.injected.length, 1);
  // A seal refused the first time is not pressed when played again.
  const refused = sealedOf({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'r1', at: Date.now() - 20000, expect: 'any' } });
  down(refused);
  assert.equal(z.engine.gates.ids.get('r1') && JSON.parse(z.engine.gates.ids.get('r1').answer).why, 'late');
  z.engine.gates.ids.clear(); // the id alone would catch it too: the IV must
  down(refused);
  assert.equal(z.engine.gates.ids.has('r1'), false);
  assert.equal(sets(z).length, 0);
  assert.ok(z.logs.some((l) => l.includes('played again')));
});

test('away: the IV store keeps 10 minutes and at most 5,000, oldest out', async (t) => {
  const z = await withGate(t);
  const { down, sealedOf } = withRelay(z);
  const first = down({ topic: 'zigbee2mqtt/Lamp/get', payload: {} });
  for (let i = 0; i < 5000; i++) down({ topic: 'zigdash/gate/ping', payload: { id: `p${i}` } });
  assert.equal(z.engine.gates.ivs.size, 5000);
  down(first);
  assert.equal(z.injected.length, 2, 'pushed out: the outer age check is what stops it now');
  const later = sealedOf({ topic: 'zigbee2mqtt/Lamp/get', payload: {} });
  t.mock.timers.tick(10 * 60000 + 1);
  down({ topic: 'zigdash/gate/ping', payload: { id: 'x' } });
  assert.equal(z.engine.gates.ivs.size, 1, 'older than 10 min: gone');
  down(later); // over 5 min old: the age check drops it
  assert.equal(z.injected.length, 2);
});

test("away: a sealed press needs dir 'c'; a seal with dir 's' (a hub copy fed back) is dropped", async (t) => {
  const z = await withGate(t);
  const { down, up } = withRelay(z);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'n1', at: Date.now(), expect: 'any' }, dir: undefined });
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'n2', at: Date.now(), expect: 'any' }, dir: 's' });
  down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' }, dir: 's' });
  down({ topic: 'zigdash/automations/rules/a1', payload: ruleWith({ ieee: '0xlamp' }), dir: 's' });
  assert.deepEqual(z.injected, []);
  assert.equal(up('zigdash/gate/0xgate/result').length, 0);
  assert.equal(z.all('zigdash/automations/rules/a1').length, 0);
  // No dir: still taken for other commands (old phones).
  down({ topic: 'zigbee2mqtt/Lamp/set', payload: { state: 'ON' }, dir: undefined });
  assert.equal(z.injected.length, 1);
});

test('away: a sealed press is decided here, answered sealed and never retained, never on the home broker', async (t) => {
  const z = await withGate(t);
  const { down, up, relay } = withRelay(z);
  const n = z.published.length;
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'w1', at: Date.now(), expect: 'any' } });
  assert.deepEqual(sets(z), [{ state: 'ON' }]);
  z.device('0xgate', { state: 'ON' });
  const answers = up('zigdash/gate/0xgate/result');
  assert.equal(answers.length, 1);
  assert.deepEqual(JSON.parse(answers[0].payload), { id: 'w1', ok: true, hub: Date.now() });
  assert.equal(answers[0].retain, false);
  assert.equal(answers[0].dir, 's');
  assert.ok(!z.published.slice(n).some((p) => p.topic.startsWith('zigdash/gate/0xgate/')), 'nothing republished at home');
  // A repeated id: the first answer again, sealed.
  t.mock.timers.tick(4000);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'w1', at: Date.now(), expect: 'any' } });
  assert.equal(up('zigdash/gate/0xgate/result').length, 2);
  assert.equal(sets(z).filter((s) => s.state === 'ON').length, 1);
  // Not pending: an answer while the relay is away is lost, never sent on reconnect.
  t.mock.timers.tick(4000);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'w2', at: Date.now(), expect: 'any' } });
  relay.emit('close');
  z.device('0xgate', { state: 'ON' });
  relay.emit('connect');
  assert.equal(up('zigdash/gate/0xgate/result').length, 2);
  assert.equal(z.engine.remote.pending.size, 0);
  assert.ok(!z.engine.mirrored.has('zigdash/gate/0xgate/result'));
});

test('away: a sealed ping is answered sealed and non-retained, even with an old outer at', async (t) => {
  const z = await withGate(t);
  const { down, up } = withRelay(z);
  down({ topic: 'zigdash/gate/ping', payload: { id: 'k1', from: 'phone-a' }, at: Date.now() - 60 * 60000 });
  const pong = up('zigdash/gate/pong');
  assert.equal(pong.length, 1);
  assert.deepEqual(JSON.parse(pong[0].payload), { id: 'k1', hub: Date.now() });
  assert.equal(pong[0].retain, false);
  assert.equal(z.all('zigdash/gate/pong').length, 0, 'not on the home broker');
  down({ topic: 'zigdash/gate/ping', payload: { id: 'k2', from: 'phone-a' } });
  assert.equal(up('zigdash/gate/pong').length, 1, 'one a second per phone, sealed or not');
});

test('away: a sealed /mark or /pin answers not_home and changes nothing; a sealed check press is refused', async (t) => {
  const z = await withGate(t);
  const { down, up } = withRelay(z);
  const rev = z.copy('0xgate').rev;
  down({ topic: 'zigdash/gate/0xgate/mark', payload: { id: 'm9', pin: '2468', gate: { input: 'step', pressSeconds: 3 } } });
  down({ topic: 'zigdash/gate/pin', payload: { id: 'p9', old: '2468', new: '1357' } });
  await z.engine.gates.queue;
  assert.deepEqual(JSON.parse(up('zigdash/gate/0xgate/result')[0].payload), { id: 'm9', why: 'not_home' });
  assert.deepEqual(JSON.parse(up('zigdash/gate/pin/result')[0].payload), { id: 'p9', why: 'not_home' });
  assert.equal(z.copy('0xgate').rev, rev);
  assert.equal(z.file().gates['0xgate'].pressSeconds, 1);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'c9', at: Date.now(), expect: 'any', check: true } });
  assert.equal(JSON.parse(up('zigdash/gate/0xgate/result').at(-1).payload).why, 'not_home');
  assert.equal(sets(z).length, 0);
});

test("away: the Engine's own gate copies go up on change only, and again on reconnect; a foreign copy never", async (t) => {
  const z = await withGate(t);
  const { up, relay } = withRelay(z);
  const copies = () => up('zigdash/gates/0xgate');
  assert.equal(copies().length, 1, 'sent on connect');
  assert.equal(copies()[0].retain, true);
  assert.equal(copies()[0].dir, 's');
  assert.equal(JSON.parse(copies()[0].payload).rev, 1);
  assert.equal(up('zigdash/gate/pinhash').length, 1);
  t.mock.timers.tick(30000);
  t.mock.timers.tick(30000);
  assert.equal(copies().length, 1, 'the 30 s pass resends nothing unchanged');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', pin: '2468', gate: { input: 'step', pressSeconds: 2 } });
  assert.equal(copies().length, 2);
  assert.equal(JSON.parse(copies()[1].payload).pressSeconds, 2);
  relay.emit('close');
  relay.emit('connect');
  assert.equal(copies().length, 3, 'a reconnect sends them again');
  // Someone else's copy: never forwarded (ours, a tombstone, goes up instead).
  const foreign = JSON.stringify({ v: 1, rev: 3, ieee: '0xlamp', name: 'Lamp', input: 'open' });
  z.mqttIn('zigdash/gates/0xlamp', foreign);
  assert.deepEqual(up('zigdash/gates/0xlamp').map((c) => JSON.parse(c.payload)), [{ v: 1, rev: 4, removed: true }]);
  assert.ok(!relay.published.some((p) => p.payload && p.payload.length && (H.unseal(homeKey, p.payload) || {}).payload === foreign));
});

test('away: hub seals say dir s', async (t) => {
  const z = await withGate(t);
  const { up } = withRelay(z);
  assert.equal(up('zigdash/automations/state').at(-1).dir, 's');
});

test('away: remoteCommandAllowed takes a press and the ping, never /mark, /pin or results', () => {
  assert.equal(H.remoteCommandAllowed('zigbee2mqtt', 'zigdash/gate/0xgate/press'), true);
  assert.equal(H.remoteCommandAllowed('zigbee2mqtt', 'zigdash/gate/ping'), true);
  for (const topic of ['zigdash/gate/0xgate/mark', 'zigdash/gate/pin', 'zigdash/gate/0xgate/result', 'zigdash/gate/pong', 'zigdash/gates/0xgate', 'zigdash/gate/+/press']) {
    assert.equal(H.remoteCommandAllowed('zigbee2mqtt', topic), false, topic);
  }
});

// ---------- review (C6b 8/10) ----------

test('guards: a rule naming the gate by a group id number or a device object is refused and never sent', async (t) => {
  const groups = [group('Outside', 7, [member('0xgate')])];
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') }, { groups });
  for (const [id, ieee] of [['r1', 7], ['r2', { ieeeAddr: '0xgate' }]]) {
    z.mqttIn(`zigdash/automations/rules/${id}`, JSON.stringify({ v: 1, enabled: true, conditions: [], trigger: { type: 'time', at: '07:00' }, action: { type: 'device', commands: [{ ieee, payload: { state: 'ON' } }] } }));
    assert.equal(z.engine.unknown[id], 'gate', id);
    assert.ok(!z.engine.rules.has(id), id);
    assert.equal(z.engine.send({ ieee, payload: { state: 'ON' } }), false, `${id}: send() refuses too`);
  }
  assert.deepEqual(z.injected.filter((i) => i.payload && i.payload.state === 'ON'), []);
});

test('press: a hub clock set back after the start (NTP) neither makes every press late nor busy', async (t) => {
  const z = await withGate(t);
  press(z, 'c1');
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(5000);
  // The hub clock jumps back 10 minutes.
  t.mock.timers.setTime(Date.now() - 10 * 60000);
  z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id: 'p2', at: Date.now(), expect: 'any', from: 'phone' }));
  z.device('0xgate', { state: 'ON' });
  const { hub, ...answer } = result(z);
  assert.deepEqual(answer, { id: 'p2', ok: true }, 'pressed, not late or busy');
});

// ---------- the contract shared with the app (C7) ----------
//
// test/fixtures/gate_contract.json is read by the app's tests too
// (test/features/gates/gate_press_client_test.dart): topics, fields and the
// why strings a press can be answered with, each mapped by the app.

const CONTRACT = JSON.parse(fs.readFileSync(path.join(__dirname, '../../test/fixtures/gate_contract.json'), 'utf8'));

test('contract: every why a press can be answered with is one the app maps (older ones may stay in the map)', () => {
  const src = fs.readFileSync(path.join(__dirname, '../src/gates.js'), 'utf8');
  const body = (head) => {
    const i = src.indexOf(head);
    assert.ok(i >= 0, head);
    return src.slice(i, src.indexOf('\n  },', i));
  };
  const whys = new Set();
  // A press's own refusals, the request wrapper's (a throwing handler), the sensor check's.
  for (const part of [body('gatesPress(ieee, r, answer, sealed) {'), body('gatesRequest(topic, answerTopic, message, handle'), body('gatesSensorWhy(gate) {')]) {
    for (const m of part.matchAll(/answer\('([a-z_]+)'\)|return '([a-z_]+)'/g)) whys.add(m[1] || m[2]);
  }
  assert.ok(whys.size >= 7, [...whys].join());
  // The fixture may also name answers only older Engines send (unsupported).
  for (const w of whys) assert.ok(Object.prototype.hasOwnProperty.call(CONTRACT.why, w), `${w} is not in the app's map`);
});

test('contract: topics and fields as the app sends and reads them', async (t) => {
  const z = await withGate(t);
  const of = (topic) => topic.replace('<ieee>', '0xgate');
  z.mqttIn(CONTRACT.topics.ping, JSON.stringify({ id: 'k1', from: 'phone-a' }));
  assert.deepEqual(CONTRACT.fields.ping.slice().sort(), ['from', 'id']);
  assert.deepEqual(Object.keys(z.answer(CONTRACT.topics.pong)).sort(), CONTRACT.fields.pong.slice().sort());
  const sent = { id: 't1', at: Date.now(), expect: 'any', from: 'phone-a' };
  assert.deepEqual(Object.keys(sent).sort(), CONTRACT.fields.press.slice().sort());
  assert.ok(CONTRACT.expect.includes(sent.expect) && CONTRACT.expect.includes('closed'));
  z.mqttIn(of(CONTRACT.topics.press), JSON.stringify(sent));
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(Object.keys(z.answer(of(CONTRACT.topics.result))).sort(), CONTRACT.fields.result_ok.slice().sort());
  z.mqttIn(of(CONTRACT.topics.press), JSON.stringify({ ...sent, id: 't2' }));
  const busy = z.answer(of(CONTRACT.topics.result));
  assert.equal(busy.why, 'busy');
  assert.deepEqual(Object.keys(busy).sort(), CONTRACT.fields.result_why.slice().sort());
  assert.deepEqual(CONTRACT.dir, { phone: 'c', hub: 's' });
});
