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

function fakeZ2m(t, { file, log, cache = {}, groups = [], retained = {} } = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-gates-'));
  process.env.ZIGBEE2MQTT_DATA = dir;
  if (file !== undefined) fs.writeFileSync(path.join(dir, G.GATES_FILE), typeof file === 'string' ? file : JSON.stringify(file));
  if (log !== undefined) fs.writeFileSync(path.join(dir, G.GATE_LOG_FILE), typeof log === 'string' ? log : JSON.stringify(log));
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
  assert.equal(JSON.parse(z.at('zigdash/automations/state')).gates, 2, 'gates: 2: history and notices');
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
  const order = (n) => z.published.slice(-n).map((p) => p.topic);
  t.mock.timers.tick(30000);
  // The unchanged log only every 10th pass (history), the rest every time.
  assert.deepEqual(order(4), ['zigdash/gates/0xgate', 'zigdash/gate/pinhash', 'zigdash/gate/phones', 'zigdash/automations/state']);
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  assert.deepEqual(order(5), ['zigdash/gates/0xgate', 'zigdash/gate/pinhash', 'zigdash/gate/log', 'zigdash/gate/phones', 'zigdash/automations/state']);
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
  // 4 passes x (gate, pinhash, phones) + the mark's copy and answer: no echo is answered.
  const gateTopics = z.published.slice(n).filter((p) => p.topic.startsWith('zigdash/gate')).map((p) => p.topic);
  assert.equal(gateTopics.length, 4 * 3 + 2, JSON.stringify(gateTopics));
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

// ---------- H1: gate history and notices (docs/design/ziggate-history.md) ----------

const LOG = 'zigdash/gate/log';
const PHONES = 'zigdash/gate/phones';
const MIN5 = 5 * 60000;
/** The retained log's entries, without `t` unless asked. */
const logOf = (z, { t: keepT = false } = {}) => {
  const m = z.at(LOG);
  if (!m) return undefined;
  return JSON.parse(m).e.map((e) => { if (keepT) return e; const { t: _t, ...rest } = e; return rest; });
};
const phonesOf = (z) => { const m = z.at(PHONES); return m ? JSON.parse(m) : undefined; };
const logPath = (z) => path.join(z.dir, G.GATE_LOG_FILE);
const logFile = (z) => JSON.parse(fs.readFileSync(logPath(z), 'utf8'));
/** The batched write runs async from its timer: wait for the one in flight. */
const written = async (z) => { await z.engine.gates.hist.writing; };
/** The retained copies go out within 2 s of a change. */
const pub = (t) => t.mock.timers.tick(2000);

/** A step gate with the door sensor (closed = contact true). */
async function withSensorGate(t, opts = {}) {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, opts);
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  return z;
}
const door = (z, contact) => { z.devices['0xdoor'].zh.lastSeen = Date.now(); z.device('0xdoor', { contact }); };
/** A hold-style press from Dana's phone, by widget. */
const tap = (z, id, extra = {}) => tile(z, id, { expect: 'any', from: 'phone-a', n: 'Dana', h: 'widget', ...extra });
const relayOn = (z) => z.device('0xgate', { state: 'ON' });

let setN = 0;
/** zigdash/gate/phones/set from [from]; resolves to its answer. */
async function phoneSet(z, from, body = {}) {
  const id = `set${setN++}`;
  await z.ask('zigdash/gate/phones/set', { id, from, ...body });
  const a = z.answer('zigdash/gate/phones/result');
  assert.equal(a.id, id);
  return a;
}

/** An Alerts config (real VAPID and phone keys) with three phones, ntfy and Pushover. */
function alertsConfig() {
  const vapid = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const jwk = vapid.publicKey.export({ format: 'jwk' });
  const phone = (id) => {
    const ecdh = crypto.createECDH('prime256v1');
    ecdh.generateKeys();
    return { id, name: id, endpoint: `https://fcm.googleapis.com/fcm/send/${id}`, p256dh: ecdh.getPublicKey().toString('base64url'), auth: crypto.randomBytes(16).toString('base64url') };
  };
  return {
    home: 'Home', connection: 'c1', base: 'zigbee2mqtt', timeZone: 'UTC',
    vapid: {
      privateJwk: vapid.privateKey.export({ format: 'jwk' }),
      publicKey: Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64url'),
    },
    phones: [phone('p1'), phone('p2'), phone('p3')],
    ntfy: { topic: 'zigdash-test' },
    pushover: { user: 'u', token: 'k' },
    alerts: [],
  };
}

/**
 * Alerts on the hub and running in the Engine, and four phones: Dana
 * (phone-a, Alerts p1, notices on), phone-b (p2, on), phone-c (p3, off),
 * phone-d (no Alerts). Returns what reached push and the web.
 */
async function withNotices(z) {
  const pushes = [];
  const fetched = [];
  const deliver = z.engine.deliver;
  z.engine.deliver = function (flow, fn, msg) {
    if (flow === 'alerts' && fn === 'push') pushes.push(msg);
    return deliver.call(this, flow, fn, msg);
  };
  z.engine.fetch = async (url) => { fetched.push(url); return { status: 201, text: async () => '' }; };
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.engine.flowState.alerts.active = true;
  assert.equal((await phoneSet(z, 'phone-a', { n: 'Dana', alerts: 'p1', notify: true })).ok, true);
  assert.equal((await phoneSet(z, 'phone-b', { n: 'Eli', alerts: 'p2', notify: true })).ok, true);
  assert.equal((await phoneSet(z, 'phone-c', { n: 'Noa', alerts: 'p3', notify: false })).ok, true);
  assert.equal((await phoneSet(z, 'phone-d', { n: 'Tal' })).ok, true);
  return {
    pushes,
    fetched,
    /** Runs the notice timers and the web calls; returns [{to, kind, by}] since the last call. */
    sent: async (t) => {
      t.mock.timers.tick(1);
      await new Promise((r) => setImmediate(r));
      const out = pushes.splice(0).map((m) => ({ to: m.onlyPhone, kind: m.payload.kind, by: m.payload.by }));
      return out;
    },
  };
}

// ----- the log -----

test('history: an opening before the press answer still names the press (r); rows in the order written', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  tap(z, 'h1');
  door(z, false); // the sensor before the relay's report
  relayOn(z);
  assert.equal(result(z).ok, true);
  pub(t);
  assert.deepEqual(logOf(z), [
    { g: '0xgate', k: 'o', r: 1 },
    { g: '0xgate', k: 'p', i: 1, f: 'phone-a', n: 'Dana', h: 'widget' },
  ]);
  const [o, p] = logOf(z, { t: true });
  assert.equal(p.t, T0 + 2001, 'a press row has the press time');
  assert.equal(o.t, T0 + 2001);
  assert.equal(z.all(LOG).at(-1).retain, true);
});

test('history: a press the relay never confirmed is logged no_answer, and an opening after it still has r', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  tap(z, 'n1', { h: 'nfc', n: undefined });
  t.mock.timers.tick(3500);
  assert.equal(why(z), 'not_pressed');
  door(z, false);
  pub(t);
  assert.deepEqual(logOf(z), [
    { g: '0xgate', k: 'p', i: 1, f: 'phone-a', h: 'nfc', w: 'no_answer' },
    { g: '0xgate', k: 'o', r: 1 },
  ]);
});

test('history: an opening with no press in the 60 s before is z; one press explains one opening', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  door(z, true);
  tap(z, 'o1');
  relayOn(z);
  door(z, false);
  door(z, true);
  door(z, false); // the same press again: not this opening's
  door(z, true);
  tap(z, 'o2', { at: Date.now() });
  t.mock.timers.tick(3000);
  tap(z, 'o3');
  relayOn(z);
  t.mock.timers.tick(60001);
  door(z, false); // over 60 s after the press
  pub(t);
  assert.deepEqual(logOf(z).map((e) => `${e.k}${e.i || e.r || ''}${e.z ? 'z' : ''}`), ['oz', 'c', 'p1', 'o1', 'c', 'oz', 'c', 'p2', 'oz']);
});

test('history: only may_be_open refusals are logged (x, with who and how); late, busy, stopped, blocked and repeats are not', async (t) => {
  const z = await withSensorGate(t);
  door(z, false); // the first value since start: no row
  tile(z, 'x1', { from: 'phone-a', n: 'Dana', h: 'qs' });
  assert.equal(why(z), 'may_be_open');
  tile(z, 'x1', { from: 'phone-a', n: 'Dana', h: 'qs' }); // a repeated id: the first answer again
  tile(z, 'x2', { at: 0 });
  assert.equal(why(z), 'late');
  z.engine.stoppedSelf = true;
  tile(z, 'x3');
  assert.equal(why(z), 'stopped');
  z.engine.stoppedSelf = false;
  z.mqttIn('zigdash/gate/0xlamp/press', JSON.stringify({ id: 'x4', at: Date.now() }));
  tap(z, 'x5');
  relayOn(z);
  tap(z, 'x6');
  assert.equal(why(z), 'busy');
  pub(t);
  assert.deepEqual(logOf(z), [
    { g: '0xgate', k: 'x', f: 'phone-a', n: 'Dana', h: 'qs', w: 'may_be_open' },
    { g: '0xgate', k: 'p', i: 1, f: 'phone-a', n: 'Dana', h: 'widget' },
  ]);
});

test('history: a sealed press is from away (a: 1); a bad name, how or phone id is dropped, a long name cut to 24', async (t) => {
  const z = await withSensorGate(t);
  const { down } = withRelay(z);
  door(z, true);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'w1', at: Date.now(), expect: 'any', from: 'phone-a', n: 'Dana', h: 'app' } });
  relayOn(z);
  t.mock.timers.tick(3000);
  tap(z, 'w2', { from: 'not a phone id!', n: `  ${'x'.repeat(30)}\u0007 `, h: 'Widget' });
  relayOn(z);
  t.mock.timers.tick(3000);
  tap(z, 'w3', { n: `${'a'.repeat(23)}\u{1F600}`, h: 7 });
  relayOn(z);
  pub(t);
  assert.deepEqual(logOf(z), [
    { g: '0xgate', k: 'p', i: 1, f: 'phone-a', n: 'Dana', h: 'app', a: 1 },
    { g: '0xgate', k: 'p', i: 2, n: 'x'.repeat(24) },
    { g: '0xgate', k: 'p', i: 3, f: 'phone-a', n: 'a'.repeat(23) },
  ]);
});

test('history: the state cache at start logs nothing; a report of the same value neither', async (t) => {
  const z = await withSensorGate(t, { cache: { '0xdoor': { contact: true } } });
  door(z, true);
  t.mock.timers.tick(MIN5);
  pub(t);
  assert.deepEqual(logOf(z), []);
  door(z, false);
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xgate', k: 'o', z: 1 }]);
});

test('history: a start with the sensor open arms left open (no o row), once', async (t) => {
  const z = await withSensorGate(t, { cache: { '0xdoor': { contact: false } } });
  door(z, false);
  t.mock.timers.tick(MIN5 - 2001);
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xgate', k: 'l' }]);
  t.mock.timers.tick(3 * MIN5);
  pub(t);
  assert.equal(logOf(z).length, 1);
});

test('history: left open fires once per opening, 5 min after it; closing first clears it', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  t.mock.timers.tick(MIN5 - 1);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o', 'l'], 'at 5 min');
  t.mock.timers.tick(4 * MIN5);
  door(z, false); // a repeated open report
  t.mock.timers.tick(MIN5);
  door(z, true);
  door(z, false);
  t.mock.timers.tick(MIN5 - 1000);
  door(z, true);
  t.mock.timers.tick(MIN5);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o', 'l', 'c', 'o', 'c']);
});

test('history: a first report since start (no cache) makes no row; an open one still arms left open', async (t) => {
  const z = await withSensorGate(t);
  door(z, false);
  t.mock.timers.tick(MIN5);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['l']);
});

test('history: a sensor whose closed value is not learnt makes no rows; a two-gate shared sensor logs both', async (t) => {
  const z = await withGates(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: { ieee: '0xdoor', property: 'contact', closedValue: null } }),
    '0xtwo': gateRow('0xtwo', 'Two gang', { endpoint: 'l2', sensor: SENSOR }),
    '0xyard': gateRow('0xyard', 'Yard/Gate', { sensor: SENSOR }),
  });
  door(z, true);
  door(z, false);
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xtwo', k: 'o', z: 1 }, { g: '0xyard', k: 'o', z: 1 }]);
});

test('history: 300 entries at most; the retained copy fits the relay sealed (all 300 at household sizes)', async (t) => {
  const z = await withSensorGate(t);
  const add = (n, row) => { for (let i = 1; i <= n; i++) z.engine.gatesLogAdd(G.gateEntry(row(i))); };
  const sealed = () => H.seal(homeKey, { topic: LOG, payload: z.at(LOG), at: Date.now(), dir: 's' }).length;
  add(400, (i) => ({ t: T0 + i, g: '0x00124b0012345678', k: 'p', i, f: '0123456789abcdef', n: 'Galaxy S24 FE', h: 'controls' }));
  assert.equal(z.engine.gates.hist.e.length, 300);
  assert.equal(z.engine.gates.hist.e[0].i, 101, 'the oldest out');
  pub(t);
  assert.equal(logOf(z).length, 300);
  assert.ok(sealed() < 64 * 1024, String(sealed()));
  // The worst a phone can send: the longest id, a name that escapes twice.
  add(300, (i) => ({ t: T0 + i, g: '0x00124b0012345678', k: 'p', i: 1e6 + i, f: 'f'.repeat(64), n: '"\\'.repeat(12), h: 'controls', a: 1, w: 'no_answer' }));
  pub(t);
  const e = logOf(z, { t: true });
  assert.ok(sealed() < 64 * 1024, String(sealed()));
  assert.ok(e.length > 100 && e.length < 300, String(e.length));
  assert.equal(e.at(-1).i, 1e6 + 300, 'the newest kept');
  assert.equal(z.engine.gates.hist.e.length, 300, 'the file keeps all 300');
});

test('history: writes are batched (a minute) and flushed on stop', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  t.mock.timers.tick(59000);
  assert.equal(fs.existsSync(logPath(z)), false);
  t.mock.timers.tick(1000);
  await written(z);
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o']);
  door(z, true);
  t.mock.timers.tick(10000);
  door(z, false);
  assert.equal(logFile(z).e.length, 1, 'still the first write');
  await z.engine.stop();
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o', 'c', 'o']);
  assert.equal(fs.existsSync(`${logPath(z)}.tmp`), false);
});

test('history: an unreadable file starts empty with one log line; the next write replaces it', async (t) => {
  const z = await withSensorGate(t, { log: '{not json' });
  assert.equal(z.logs.filter((l) => l.includes(G.GATE_LOG_FILE) && l.includes('unreadable')).length, 1);
  assert.deepEqual(logOf(z), []);
  door(z, true);
  door(z, false);
  t.mock.timers.tick(60000);
  await written(z);
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o']);
});

test('history: the press counter carries on after a restart (an old r never names a new press)', async (t) => {
  const z = await withSensorGate(t, { log: { v: 1, i: 7, e: [{ t: T0 - 5, g: '0xgate', k: 'p', i: 5 }, { t: T0 - 4, g: '0xgate', k: 'o', r: 5 }], phones: {} } });
  door(z, true);
  tap(z, 'c1');
  relayOn(z);
  pub(t);
  assert.equal(logOf(z).at(-1).i, 8);
});

test('history: a file behind the retained copy takes the newer entries back; an older copy is not taken', async (t) => {
  const A = { t: T0 - 30, g: '0xgate', k: 'p', i: 4 };
  const B = { t: T0 - 20, g: '0xgate', k: 'o', r: 4 };
  const C = { t: T0 - 10, g: '0xgate', k: 'c' };
  const D = { t: T0 - 5, g: '0xgate', k: 'p', i: 9, f: 'phone-a' };
  const retainedLog = (e) => ({ [LOG]: JSON.stringify({ v: 1, at: T0 - 5, e }) });
  // Behind: C and D come back, after the file's own entries; the counter follows.
  const z = await withSensorGate(t, { log: { v: 1, i: 4, e: [A, B], phones: {} }, retained: retainedLog([A, B, C, D]) });
  pub(t);
  assert.deepEqual(logOf(z, { t: true }), [A, B, C, D]);
  door(z, true);
  tap(z, 'k1');
  relayOn(z);
  pub(t);
  assert.equal(logOf(z).at(-1).i, 10);
  t.mock.timers.tick(60000);
  await written(z);
  assert.equal(logFile(z).e.length, 5, 'what came back is written');
  t.mock.timers.reset();
  // An older copy (the file's last isn't in it): nothing taken.
  const z2 = await withSensorGate(t, { log: { v: 1, i: 4, e: [A, B, C], phones: {} }, retained: retainedLog([A, B]) });
  pub(t);
  assert.deepEqual(logOf(z2, { t: true }), [A, B, C]);
  t.mock.timers.reset();
  // No file (or an unreadable one): all of it.
  const z3 = await withSensorGate(t, { log: 'garbage', retained: retainedLog([A, B, C, D]) });
  pub(t);
  assert.deepEqual(logOf(z3, { t: true }), [A, B, C, D]);
});

test('history: an event before the retained copy arrives goes after the entries taken back', async (t) => {
  const A = { t: T0 - 30, g: '0xgate', k: 'p', i: 4 };
  mocked(t);
  const z = fakeZ2m(t, { file: { v: 1, gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, removed: {}, pin: null } });
  await z.engine.start();
  door(z, true);
  door(z, false); // before the broker hands the copy over
  assert.equal(z.at(LOG), undefined, 'ours waits for the copy from before');
  z.mqttIn(LOG, JSON.stringify({ v: 1, at: T0 - 30, e: [A] }));
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xgate', k: 'p', i: 4 }, { g: '0xgate', k: 'o', z: 1 }]);
  // From then on a copy is our echo or someone else's, never taken.
  z.mqttIn(LOG, JSON.stringify({ v: 1, at: 1, e: [] }));
  z.mqttIn(LOG, JSON.stringify({ v: 1, at: 2, e: [] }));
  pub(t);
  assert.equal(logOf(z).length, 2);
  assert.equal(z.logs.filter((l) => l.includes('written by another client')).length, 1);
});

test('history: the log and phones are republished on the 30 s pass and each broker connect, mirrored only when changed', async (t) => {
  const z = await withSensorGate(t);
  await phoneSet(z, 'phone-a', { n: 'Dana' });
  pub(t);
  const { up, relay } = withRelay(z);
  assert.equal(up(LOG).length, 1, 'sent on connect');
  assert.equal(up(PHONES).length, 1);
  assert.equal(up(LOG)[0].retain, true);
  const home = z.all(LOG).length;
  const phones = z.all(PHONES).length;
  t.mock.timers.tick(30000);
  t.mock.timers.tick(30000);
  assert.equal(z.all(PHONES).length, phones + 2, 'the small phones map every pass');
  assert.equal(z.all(LOG).length, home, 'the unchanged log not on every pass');
  for (let i = 0; i < 8; i++) t.mock.timers.tick(30000);
  assert.equal(z.all(LOG).length, home + 1, 'on every 10th (~5 min)');
  assert.equal(up(LOG).length, 1, 'the relay only on a change');
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  assert.equal(z.all(LOG).length, home + 2, 'each broker connect');
  assert.equal(z.all(PHONES).at(-1).receive, true, 'skipReceive off, as every gatesPut');
  door(z, true);
  door(z, false);
  pub(t);
  assert.equal(up(LOG).length, 2);
  assert.deepEqual(JSON.parse(up(LOG)[1].payload).e.map((e) => e.k), ['o']);
  assert.equal(up(PHONES).length, 1);
  relay.emit('close');
  relay.emit('connect');
  assert.equal(up(LOG).length, 3, 'a reconnect sends it again');
});

test('history: the retained log goes out at most every 2 s while events come in', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  const before = z.all(LOG).length;
  for (let i = 0; i < 10; i++) { door(z, i % 2 === 0 ? false : true); t.mock.timers.tick(500); }
  pub(t);
  const n = z.all(LOG).length - before;
  assert.ok(n >= 2 && n <= 3, String(n));
  assert.equal(logOf(z).length, 10);
});

// ----- phones -----

test('phones/set: the sender\'s own entry only, bounded; notify needs an Alerts id; bad requests are blocked', async (t) => {
  const z = await withSensorGate(t);
  assert.equal((await phoneSet(z, 'phone-a', { n: 'Dana', alerts: 'p1', notify: true })).ok, true);
  const a = { n: 'Dana', alerts: 'p1', notify: true, seen: Date.now() };
  pub(t);
  assert.deepEqual(phonesOf(z), { 'phone-a': a });
  assert.equal((await phoneSet(z, 'phone-b', { notify: true })).why, 'blocked', 'notify needs an Alerts id');
  assert.equal((await phoneSet(z, 'phone-b', { n: `  ${'b'.repeat(40)}` })).ok, true);
  const b = { n: 'b'.repeat(24), notify: false, seen: Date.now() };
  for (const [from, body] of [[undefined, {}], ['', {}], ['bad id!', {}], ['phone-b', { n: 5 }], ['phone-b', { alerts: 'no spaces' }], ['phone-b', { notify: 'yes' }], ['phone-a', { alerts: null }]]) {
    assert.equal((await phoneSet(z, from, body)).why, 'blocked', JSON.stringify([from, body]));
  }
  pub(t);
  assert.deepEqual(phonesOf(z), { 'phone-a': a, 'phone-b': b }, "phone-b never touched phone-a's entry");
  assert.equal((await phoneSet(z, 'phone-a', { alerts: null, notify: false })).ok, true);
  assert.equal((await phoneSet(z, 'phone-a', { n: '' })).ok, true, 'an empty name clears it');
  const seen = Date.now();
  pub(t);
  assert.deepEqual(phonesOf(z)['phone-a'], { notify: false, seen });
  assert.ok(z.all('zigdash/gate/phones/result').every((p) => !p.retain));
  t.mock.timers.tick(60000);
  await written(z);
  assert.deepEqual(logFile(z).phones, phonesOf(z), 'kept in the file');
});

test('phones/set: sealed through the relay is not_home and changes nothing', async (t) => {
  const z = await withSensorGate(t);
  await phoneSet(z, 'phone-a', { n: 'Dana' });
  pub(t);
  const before = z.at(PHONES);
  const { down, up } = withRelay(z);
  down({ topic: 'zigdash/gate/phones/set', payload: { id: 's9', from: 'phone-a', n: 'Mallory', alerts: 'p1', notify: true } });
  await z.engine.gates.queue;
  pub(t);
  const answers = up('zigdash/gate/phones/result');
  assert.equal(answers.length, 1);
  assert.deepEqual(JSON.parse(answers[0].payload), { id: 's9', why: 'not_home' });
  assert.equal(answers[0].retain, false);
  assert.equal(z.at(PHONES), before);
});

test('phones: a full map makes room by the oldest seen; a press keeps a phone fresh', async (t) => {
  const z = await withSensorGate(t);
  for (let i = 0; i < 50; i++) { await phoneSet(z, `phone-${i}`, { n: `P${i}` }); t.mock.timers.tick(10); }
  door(z, true);
  tap(z, 'f1', { from: 'phone-0' }); // phone-0's seen moves on
  relayOn(z);
  await phoneSet(z, 'phone-new', { n: 'New' });
  pub(t);
  const ids = Object.keys(phonesOf(z));
  assert.equal(ids.length, 50);
  assert.ok(ids.includes('phone-0') && ids.includes('phone-new') && !ids.includes('phone-1'), ids.join());
  assert.equal(phonesOf(z)['phone-0'].seen, T0 + 2001 + 500);
});

test('phones: a file behind the retained copy takes each newer phone back', async (t) => {
  const retained = { [PHONES]: JSON.stringify({ 'phone-a': { n: 'Dana 2', notify: false, seen: T0 - 10 }, 'phone-b': { n: 'Eli', notify: false, seen: T0 - 50 }, 'phone-c': { n: 'Noa', alerts: 'p3', notify: true, seen: T0 - 5 } }) };
  const log = { v: 1, i: 0, e: [], phones: { 'phone-a': { n: 'Dana', notify: false, seen: T0 - 20 }, 'phone-b': { n: 'Eli 2', notify: false, seen: T0 - 1 } } };
  const z = await withSensorGate(t, { log, retained });
  pub(t);
  assert.deepEqual(phonesOf(z), {
    'phone-a': { n: 'Dana 2', notify: false, seen: T0 - 10 },
    'phone-b': { n: 'Eli 2', notify: false, seen: T0 - 1 },
    'phone-c': { n: 'Noa', alerts: 'p3', notify: true, seen: T0 - 5 },
  });
});

// ----- notices -----

test('notices: an opening a press explains goes to every phone with notify, never the presser, never ntfy or Pushover', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  door(z, true);
  tap(z, 'n1');
  relayOn(z);
  assert.deepEqual(await n.sent(t), [], 'a press on a gate with a sensor waits for the opening');
  door(z, false);
  assert.deepEqual(await n.sent(t), [{ to: 'p2', kind: 'gateOpened', by: 'Dana' }]);
  assert.deepEqual(n.fetched, ['https://fcm.googleapis.com/fcm/send/p2'], 'web push to that phone only: no ntfy, no Pushover');
});

test('notices: the event is built the way the phone reads alerts', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  door(z, true);
  tap(z, 'e1');
  relayOn(z);
  door(z, false);
  t.mock.timers.tick(1);
  assert.deepEqual(n.pushes[0].payload, {
    v: 1, kind: 'gateOpened', connection: 'c1', home: 'Home', device: '0xgate', name: 'Gate',
    cleared: false, value: null, at: new Date(Date.now()).toISOString(), by: 'Dana',
  });
});

test('notices: none for an opening by the gate\'s own remote or button (z), D4', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  door(z, true);
  door(z, false);
  assert.deepEqual(await n.sent(t), []);
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xgate', k: 'o', z: 1 }], 'logged all the same');
});

test('notices: left open goes to every phone with notify, the presser too', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  door(z, true);
  tap(z, 'l1');
  relayOn(z);
  door(z, false);
  await n.sent(t);
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), [{ to: 'p1', kind: 'gateLeftOpen', by: null }, { to: 'p2', kind: 'gateLeftOpen', by: null }]);
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), [], 'once per opening');
});

test('notices: gatePressed for a sensorless gate\'s confirmed press only', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') });
  const n = await withNotices(z);
  tap(z, 'g1');
  assert.deepEqual(await n.sent(t), [], 'not before the relay confirmed');
  relayOn(z);
  assert.deepEqual(await n.sent(t), [{ to: 'p2', kind: 'gatePressed', by: 'Dana' }]);
  t.mock.timers.tick(3000);
  tap(z, 'g2');
  t.mock.timers.tick(3500);
  assert.equal(why(z), 'not_pressed');
  assert.deepEqual(await n.sent(t), [], 'never for a press the relay did not confirm');
  t.mock.timers.tick(3000);
  tile(z, 'g3');
  assert.equal(why(z), 'may_be_open');
  assert.deepEqual(await n.sent(t), []);
});

test('notices: by is the phones map name, then the press name, else null (the phone says "a phone")', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') });
  const n = await withNotices(z);
  const press = async (id, extra) => { t.mock.timers.tick(3000); tap(z, id, extra); relayOn(z); return (await n.sent(t))[0].by; };
  assert.equal(await press('b1', { n: 'Dana from the press' }), 'Dana', 'the map over the press');
  assert.equal(await press('b2', { from: 'phone-x', n: 'Guest' }), 'Guest');
  assert.equal(await press('b3', { from: 'phone-x', n: undefined }), null);
  assert.equal(await press('b4', { from: undefined, n: undefined }), null);
  await phoneSet(z, 'phone-d', { n: '' });
  assert.equal(await press('b5', { from: 'phone-d', n: 'Tal' }), 'Tal', 'a map entry with no name');
});

test('notices: one gateOpened per gate per 30 s', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  const cycle = async (id) => { door(z, true); tap(z, id); relayOn(z); door(z, false); return (await n.sent(t)).length; };
  assert.equal(await cycle('r1'), 1);
  t.mock.timers.tick(10000);
  assert.equal(await cycle('r2'), 0, 'a photocell re-opening 10 s later');
  t.mock.timers.tick(20000);
  assert.equal(await cycle('r3'), 1);
  pub(t);
  assert.deepEqual(logOf(z).filter((e) => e.k === 'o').map((e) => e.r), [1, 2, 3], 'every opening is logged');
});

test('notices: a passive alerts flow (a Node-RED copy) skips them with a log line; no Alerts config too', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  z.engine.flowState.alerts.active = false;
  door(z, true);
  tap(z, 'q1');
  relayOn(z);
  door(z, false);
  assert.deepEqual(await n.sent(t), []);
  assert.deepEqual(n.fetched, []);
  assert.equal(z.logs.filter((l) => l.includes('gateOpened') && l.includes('passive')).length, 1);
  z.engine.flowState.alerts.active = true;
  z.mqttIn('zigdash/alerts/config', '');
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), []);
  assert.equal(z.logs.filter((l) => l.includes('gateLeftOpen') && l.includes('not set up')).length, 1);
});

test('notices: a phone whose Alerts id another entry shares (a reinstall) gets one, and never the presser\'s', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate') });
  const n = await withNotices(z);
  await phoneSet(z, 'phone-a2', { n: 'Dana again', alerts: 'p1', notify: true });
  await phoneSet(z, 'phone-b2', { n: 'Eli again', alerts: 'p2', notify: true });
  tap(z, 'd1');
  relayOn(z);
  assert.deepEqual((await n.sent(t)).map((s) => s.to), ['p2']);
});

// ----- safety -----

test('safety: a throw in the history never changes or delays a press, its OFF or the watchdog', async (t) => {
  const z = await withGates(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: { ieee: '0xgate', property: 'contact', closedValue: true } }) });
  const boom = () => { throw new Error('boom'); };
  z.engine.gatesLogPress = boom;
  z.engine.gatesSensorHistory = boom;
  z.engine.gatesPressRecord = boom;
  z.device('0xgate', { contact: true });
  tap(z, 's1');
  assert.deepEqual(sets(z), [{ state: 'ON' }], 'the ON went out');
  // The gate is its own sensor: the history hook runs in the same report that answers.
  z.device('0xgate', { state: 'ON', contact: false });
  assert.deepEqual(z.answer('zigdash/gate/0xgate/result'), { id: 's1', ok: true, hub: Date.now() });
  t.mock.timers.tick(2000);
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }], 'its OFF');
  t.mock.timers.tick(1000);
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }, { state: 'OFF' }], 'the watchdog, armed by the report that answered');
  assert.ok(z.logs.some((l) => l.includes('history: boom')));
  assert.equal(z.engine.stoppedSelf, false);
  assert.equal(state(z).stopped_self, false);
});

test('safety: a press is answered before its row is written, and answered once', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  const order = [];
  const log = z.engine.gatesLogPress;
  z.engine.gatesLogPress = function (...args) { order.push(['row', z.all('zigdash/gate/0xgate/result').length]); return log.apply(this, args); };
  tap(z, 'a1');
  t.mock.timers.tick(3000);
  tap(z, 'a2'); // replaces a1, still waiting: a1 is answered not_pressed
  relayOn(z);
  t.mock.timers.tick(3500); // a2's timeout after its answer: nothing more
  assert.deepEqual(order, [['row', 1], ['row', 2]]);
  assert.deepEqual(z.answers('zigdash/gate/0xgate/result').map((a) => a.why || 'ok'), ['not_pressed', 'ok']);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => `${e.k}${e.i}${e.w || ''}`), ['p1no_answer', 'p2']);
});

test('history: an unmark forgets the gate\'s timers and last press; its rows stay', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'u1', removed: true });
  assert.equal(result(z).ok, true);
  t.mock.timers.tick(MIN5);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o']);
  assert.equal(z.engine.gates.hist.leftOpen.size, 0);
});

test('history: a re-mark that changes the sensor or input drops the old baseline and left open; one that does not keeps them', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  const remark = (id, gate) => z.ask('zigdash/gate/0xgate/mark', { id, gate: { input: 'step', kind: 'relay', sensor: SENSOR, pressSeconds: 1, ...gate } });
  door(z, true);
  door(z, false); // opened: left open armed
  t.mock.timers.tick(60000);
  await remark('r1', { pressSeconds: 2 }); // nothing history reads changed
  assert.equal(z.engine.gates.hist.leftOpen.size, 1, 'kept');
  t.mock.timers.tick(60000);
  // The owner re-learnt the sensor: contact false is closed now.
  await remark('r2', { sensor: { ...SENSOR, closedValue: false } });
  assert.equal(result(z).ok, true);
  assert.equal(z.engine.gates.hist.leftOpen.size, 0, 'the old left open is gone');
  door(z, true); // open under the new value, but the first since the re-mark: no row
  t.mock.timers.tick(3 * 60000); // past the old opening's 5 min: no stale left open
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o']);
  assert.deepEqual(await n.sent(t), []);
  door(z, false);
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o', 'c'], 'rows again from the new sensor');
  // Another sensor device altogether, while the gate reads open on the old one.
  z.devices['0xdoor2'] = { name: 'Gate sensor 2', ieeeAddr: '0xdoor2', isDevice: () => true, isGroup: () => false, zh: { lastSeen: Date.now() } };
  door(z, true);
  t.mock.timers.tick(60000);
  await remark('r3', { sensor: { ieee: '0xdoor2', property: 'contact', closedValue: true } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 0);
  door(z, false); // the old sensor: no longer this gate's
  z.device('0xdoor2', { contact: true });
  t.mock.timers.tick(MIN5);
  z.device('0xdoor2', { contact: false });
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o', 'c', 'o', 'o']);
  // An input change resets too (OPEN to step needs no check pair).
  t.mock.timers.tick(1000);
  assert.equal(z.engine.gates.hist.leftOpen.size, 1);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'r4', gate: { input: 'step', kind: 'relay', sensor: { ieee: '0xdoor2', property: 'contact', closedValue: true }, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 1, 'same input and sensor: kept');
  z.engine.gates.gates.get('0xgate').input = 'open'; // as if it had been OPEN
  await z.ask('zigdash/gate/0xgate/mark', { id: 'r5', gate: { input: 'step', kind: 'relay', sensor: { ieee: '0xdoor2', property: 'contact', closedValue: true }, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 0, 'input changed: reset');
  z.device('0xdoor2', { contact: true });
  pub(t);
  assert.deepEqual(logOf(z).map((e) => e.k), ['o', 'c', 'o', 'o'], 'the first value after the reset makes no row');
});

// ----- review (H1 8/10) -----

test('stop: a sensor report while stop() awaits arms no history timer and sends nothing later', async (t) => {
  const z = await withSensorGate(t);
  const n = await withNotices(z);
  door(z, true);
  const h = z.engine.gates.hist;
  const orig = z.engine.mqtt.unsubscribe;
  let release = null;
  // The gates' own unsubscribe hangs a while: history has stopped, the listeners are still there.
  z.engine.mqtt.unsubscribe = (filter) => (filter === 'zigdash/gates/#' ? new Promise((r) => { release = r; }) : orig(filter));
  const stopping = z.engine.stop();
  try {
    for (let i = 0; i < 20 && !release; i++) await new Promise((r) => setImmediate(r));
    assert.ok(release, 'stop() is awaiting the gates\' unsubscribe');
    door(z, false); // Zigbee2MQTT still delivers events meanwhile
    tap(z, 'st1');
    relayOn(z);
    assert.deepEqual({ leftOpen: h.leftOpen.size, writeTimer: !!h.writeTimer, pubTimer: !!h.pubTimer }, { leftOpen: 0, writeTimer: false, pubTimer: false });
  } finally {
    z.engine.mqtt.unsubscribe = orig;
    if (release) release();
  }
  await stopping;
  const file = fs.readFileSync(logPath(z), 'utf8');
  fs.writeFileSync(logPath(z), 'the next Engine instance wrote this');
  const before = z.published.length;
  t.mock.timers.tick(MIN5 + 61000);
  await written(z);
  assert.deepEqual(z.published.slice(before).filter((p) => p.topic.startsWith('zigdash/gate/')).map((p) => p.topic), []);
  assert.equal(fs.readFileSync(logPath(z), 'utf8'), 'the next Engine instance wrote this', 'never overwritten by the stopped one');
  assert.deepEqual(await n.sent(t), []);
  assert.deepEqual(JSON.parse(file).e, [], 'nothing from after the stop began');
});

test('stop: a batched write in flight is awaited before the last write; a change made during it is kept', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  t.mock.timers.tick(60000); // the async write starts
  assert.ok(z.engine.gates.hist.writing);
  door(z, true); // changed while it runs
  await z.engine.stop();
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o', 'c']);
  assert.equal(z.engine.gates.hist.dirty, false);
  assert.deepEqual(fs.readdirSync(z.dir).filter((f) => f.includes('.tmp')), [], 'no temp file left');
});

test('left open: a sensor not heard from lately (a dead one whose cached open armed it at start) logs and sends nothing', async (t) => {
  const z = await withSensorGate(t, { cache: { '0xdoor': { contact: false } } });
  z.devices['0xdoor'].zh.lastSeen = Date.now() - 24 * 3600000; // dead for a day
  const n = await withNotices(z);
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), []);
  pub(t);
  assert.deepEqual(logOf(z), []);
  assert.equal(z.logs.filter((l) => l.includes('left open not logged')).length, 1);
});

test('left open: a fresh sensor found open at start still notifies', async (t) => {
  const z = await withSensorGate(t, { cache: { '0xdoor': { contact: false } } });
  const n = await withNotices(z);
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), [{ to: 'p1', kind: 'gateLeftOpen', by: null }, { to: 'p2', kind: 'gateLeftOpen', by: null }]);
  pub(t);
  assert.deepEqual(logOf(z), [{ g: '0xgate', k: 'l' }]);
});

test('history: one may_be_open row per gate and phone in 10 s: refused taps never push the real rows out', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  for (let i = 0; i < 320; i++) {
    tile(z, `s${i}`, { from: 'phone-a', n: 'Dana', h: 'app' });
    if (i % 40 === 0) tile(z, `b${i}`, { from: 'phone-b', n: 'Eli', h: 'app' });
    t.mock.timers.tick(100);
  }
  pub(t);
  const rows = logOf(z);
  assert.equal(rows[0].k, 'o', 'the opening is kept');
  assert.equal(rows.filter((e) => e.k === 'x' && e.f === 'phone-a').length, 4, '32 s of taps: one row each 10 s');
  assert.equal(rows.filter((e) => e.k === 'x' && e.f === 'phone-b').length, 3, 'another phone has its own (a tap every 4 s: rows at 0, 12 and 24 s)');
  assert.equal(z.answers('zigdash/gate/0xgate/result').filter((a) => a.why === 'may_be_open').length, 328, 'every tap is still answered');
});

test('history: a plain re-mark after left open fired never arms a second one; a re-mark that changed the sensor does', async (t) => {
  const z = await withSensorGate(t, { cache: { '0xdoor': { contact: true } } });
  const n = await withNotices(z);
  door(z, false);
  t.mock.timers.tick(MIN5);
  assert.equal((await n.sent(t)).length, 2);
  z.engine.stateCache.get = (e) => (e.ieeeAddr === '0xdoor' ? { contact: false } : undefined);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm1', gate: { input: 'step', sensor: SENSOR, pressSeconds: 2 } });
  assert.equal(result(z).ok, true);
  assert.equal(z.engine.gates.hist.leftOpen.size, 0);
  t.mock.timers.tick(MIN5);
  assert.deepEqual(await n.sent(t), [], 'no second left open');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm2', gate: { input: 'step', sensor: { ...SENSOR, property: 'contact', closedValue: true, ieee: '0xdoor' }, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 0, 'the same sensor: still nothing to reset');
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm3', gate: { input: 'step', sensor: { ...SENSOR, closedValue: false }, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 0, 'the cache reads closed under the new value');
  z.engine.stateCache.get = (e) => (e.ieeeAddr === '0xdoor' ? { contact: true } : undefined);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm4', gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 0, 'changed back: closed');
  z.engine.stateCache.get = (e) => (e.ieeeAddr === '0xdoor' ? { contact: false } : undefined);
  await z.ask('zigdash/gate/0xgate/mark', { id: 'm5', gate: { input: 'step', sensor: { ...SENSOR, closedValue: 'closed' }, pressSeconds: 1 } });
  assert.equal(z.engine.gates.hist.leftOpen.size, 1, 'a changed sensor reading open is armed from the cache');
});

test('history: a copy from before that a slow broker hands over after the 2 s window still merges for 10 s; later it is foreign', async (t) => {
  mocked(t);
  const A = { t: T0 - 5000, g: '0xgate', k: 'c' };
  const z = fakeZ2m(t, { file: { v: 1, gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, removed: {}, pin: null } });
  await z.engine.start();
  t.mock.timers.tick(2500);
  assert.deepEqual(logOf(z), [], 'ours went out at 2 s');
  z.mqttIn(LOG, JSON.stringify({ v: 1, at: 1, e: [A] }));
  pub(t);
  assert.deepEqual(logOf(z, { t: true }), [A]);
  z.mqttIn(PHONES, JSON.stringify({ 'phone-a': { n: 'Dana', notify: false, seen: T0 - 9 } }));
  pub(t);
  assert.deepEqual(phonesOf(z), { 'phone-a': { n: 'Dana', notify: false, seen: T0 - 9 } });
  z.mqttIn(LOG, JSON.stringify({ v: 1, at: 2, e: [{ t: T0 - 1, g: '0xgate', k: 'o', z: 1 }] }));
  pub(t);
  assert.deepEqual(logOf(z, { t: true }), [A], 'only one copy from before is taken');
  t.mock.timers.reset();
  mocked(t);
  const z2 = fakeZ2m(t, { file: { v: 1, gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, removed: {}, pin: null } });
  await z2.engine.start();
  t.mock.timers.tick(2000); // the window ends (its timer reads the clock at the end of a tick)
  t.mock.timers.tick(10001);
  z2.mqttIn(LOG, JSON.stringify({ v: 1, at: 1, e: [A] }));
  pub(t);
  assert.deepEqual(logOf(z2), [], 'past the 10 s: someone else\'s');
  assert.equal(z2.logs.filter((l) => l.includes('written by another client')).length, 1);
});

test('copies: our echoes are known by a hash, never kept as whole copies', async (t) => {
  const z = await withSensorGate(t);
  for (let i = 0; i < 300; i++) z.engine.gatesLogAdd(G.gateEntry({ t: T0 + i, g: '0xgate', k: 'o', z: 1 }));
  pub(t);
  z.flush();
  const recent = z.engine.gates.recent.get(LOG);
  assert.ok(recent.length >= 1);
  for (const r of recent) assert.deepEqual(Object.keys(r).sort(), ['at', 'h']);
  assert.ok(recent.every((r) => r.h.length < 40));
  assert.equal(z.logs.filter((l) => l.includes('another client')).length, 0, 'our echo is known');
});

// ----- re-review (H1 9/10) -----

/** Starts stop() with the unsubscribe of [filter] held; resolves to {release, stopping} once stop() waits on it. */
async function stopHeldAt(z, filter) {
  const orig = z.engine.mqtt.unsubscribe;
  let release = null;
  z.engine.mqtt.unsubscribe = (f) => (f === filter ? new Promise((r) => { release = r; }) : orig(f));
  const stopping = z.engine.stop();
  for (let i = 0; i < 20 && !release; i++) await new Promise((r) => setImmediate(r));
  z.engine.mqtt.unsubscribe = orig;
  assert.ok(release, `stop() is awaiting ${filter}`);
  return { release, stopping };
}

for (const [where, filter] of [["chat's unsubscribe, the very start", 'zigdash/chat/clients/+'], ["the gates' unsubscribe", 'zigdash/gates/#']]) {
  test(`stop: a press, a guided check and a phones/set while stop() awaits ${where} are answered stopped, never pressed; a mark and a PIN change are refused stopped`, async (t) => {
    const z = await withGate(t);
    const { release, stopping } = await stopHeldAt(z, filter);
    try {
      tile(z, 'sp1', { expect: 'any' });
      assert.equal(why(z), 'stopped');
      press(z, 'sp2');
      assert.equal(why(z), 'stopped', 'a guided check press too');
      await z.ask('zigdash/gate/phones/set', { id: 'sp3', from: 'phone-a', n: 'Dana' });
      assert.deepEqual(z.answer('zigdash/gate/phones/result'), { id: 'sp3', why: 'stopped' });
      await z.ask('zigdash/gate/0xgate/mark', { id: 'sp4', pin: '2468', gate: { input: 'open', kind: 'relay', sensor: null, pressSeconds: 2 } });
      assert.equal(why(z), 'stopped', 'a mark too');
      await z.ask('zigdash/gate/pin', { id: 'sp5', old: '2468', new: '1357' });
      assert.deepEqual(z.answer('zigdash/gate/pin/result'), { id: 'sp5', why: 'stopped' });
      assert.deepEqual(sets(z), [], 'no ON');
    } finally {
      release();
    }
    await stopping;
    t.mock.timers.tick(10000);
    assert.deepEqual(sets(z), []);
    assert.equal(z.file().gates['0xgate'].input, 'step', 'the mark changed nothing');
    assert.deepEqual(z.file().pin, PIN_2468, 'nor the PIN');
  });
}

test('stop: a mark still checking its PIN when stop() begins is answered stopped and changes nothing', async (t) => {
  const z = await withGate(t);
  z.mqttIn('zigdash/gate/0xgate/mark', JSON.stringify({ id: 'pm1', pin: '2468', gate: { input: 'open', kind: 'relay', sensor: null, pressSeconds: 2 } }));
  const stopping = z.engine.stop();
  await z.engine.gates.queue;
  await stopping;
  assert.equal(why(z), 'stopped');
  assert.equal(z.file().gates['0xgate'].input, 'step');
});

test('stop: the OFFs go out before stop() awaits anything of its own', async (t) => {
  const z = await withGate(t);
  tile(z, 'o1', { expect: 'any' });
  relayOn(z);
  const { release, stopping } = await stopHeldAt(z, 'zigdash/gates/#');
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }]);
  assert.equal(z.engine.gates.offTimers.size, 0);
  assert.equal(z.engine.gates.timers.length, 0);
  release();
  await stopping;
});

test('stop: a batched write that hangs is given up after 3 s; the file is written all the same', async (t) => {
  const z = await withSensorGate(t);
  door(z, true);
  door(z, false);
  const h = z.engine.gates.hist;
  h.writing = new Promise(() => {}); // an fsync that never returns
  const gen = h.gen;
  const stopping = z.engine.stop();
  let done = false;
  stopping.then(() => { done = true; });
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
  assert.equal(done, false, 'waiting for the write in flight');
  t.mock.timers.tick(3000);
  await stopping;
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o']);
  assert.ok(h.gen > gen, 'a write that wakes later never renames over it');
  assert.equal(z.logs.filter((l) => l.includes('did not end in 3 s')).length, 1);
});

/** Real file I/O under mocked timers: spins the event loop until [done] or 2000 turns. */
async function until(done) {
  for (let i = 0; i < 2000 && !done(); i++) await new Promise((r) => setImmediate(r));
  assert.ok(done());
}

test('history: each batched write has its own temp file; one that wakes after stop gave up on it never renames over the last write', async (t) => {
  const z = await withSensorGate(t);
  const h = z.engine.gates.hist;
  const fsp = fs.promises;
  const open = fsp.open;
  const temps = [];
  let wake = null;
  // The second batched write hangs in its fsync until woken.
  fsp.open = async (p, ...rest) => {
    temps.push(path.basename(p));
    const fd = await open(p, ...rest);
    if (temps.length === 2) {
      const sync = fd.sync.bind(fd);
      const held = new Promise((r) => { wake = r; });
      fd.sync = async () => { await held; return sync(); };
    }
    return fd;
  };
  t.after(() => { fsp.open = open; });
  door(z, true);
  door(z, false);
  t.mock.timers.tick(60000);
  await written(z);
  door(z, true);
  t.mock.timers.tick(60000);
  await until(() => wake);
  const hung = h.writing;
  const stopping = z.engine.stop();
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r)); // stop() waits for the write in flight
  t.mock.timers.tick(3000);
  await stopping;
  const last = fs.readFileSync(logPath(z), 'utf8');
  assert.deepEqual(JSON.parse(last).e.map((e) => e.k), ['o', 'c'], 'stop wrote the last one');
  wake();
  await hung;
  assert.equal(fs.readFileSync(logPath(z), 'utf8'), last, 'the write that woke later is dropped');
  assert.deepEqual(temps, [`${G.GATE_LOG_FILE}.tmp-w-1`, `${G.GATE_LOG_FILE}.tmp-w-2`]);
  assert.deepEqual(fs.readdirSync(z.dir).filter((f) => f.includes('.tmp')), [], 'its temp file is removed');
});

test('stop: a press still waiting for its report is answered not_pressed and logged, after its OFF', async (t) => {
  const z = await withSensorGate(t);
  tap(z, 'w1');
  assert.equal(z.engine.gates.pending.size, 1);
  await z.engine.stop();
  assert.deepEqual(result(z), { id: 'w1', why: 'not_pressed' });
  assert.deepEqual(sets(z), [{ state: 'ON' }, { state: 'OFF' }]);
  assert.equal(z.engine.gates.pending.size, 0);
  assert.deepEqual(logFile(z).e.map(({ t: _t, ...e }) => e), [{ g: '0xgate', k: 'p', i: 1, f: 'phone-a', n: 'Dana', h: 'widget', w: 'no_answer' }]);
});

test('history: a rename issued before stop lands first; stop\'s write goes over it, never under it', async (t) => {
  const z = await withSensorGate(t);
  const h = z.engine.gates.hist;
  const fsp = fs.promises;
  const rename = fsp.rename;
  let release = null;
  // The batched write's rename is slow to land.
  fsp.rename = (...args) => new Promise((resolve, reject) => { release = () => rename(...args).then(resolve, reject); });
  t.after(() => { fsp.rename = rename; });
  door(z, true);
  door(z, false);
  t.mock.timers.tick(60000);
  await until(() => release);
  door(z, true); // after the batched write took its body
  const hung = h.writing;
  const stopping = z.engine.stop();
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
  t.mock.timers.tick(3000); // stop gives up waiting for the write
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
  assert.ok(h.renaming, 'stop waits for the rename it can\'t take back');
  release();
  await stopping;
  await hung;
  assert.deepEqual(logFile(z).e.map((e) => e.k), ['o', 'c'], 'the last write is stop\'s');
});

test('history: temp files left by batched writes are removed at start', async (t) => {
  mocked(t);
  const z = fakeZ2m(t, { file: EMPTY, log: { v: 1, i: 0, e: [] } });
  for (const f of [`${G.GATE_LOG_FILE}.tmp-w-3`, `${G.GATE_LOG_FILE}.tmp-w-12`]) fs.writeFileSync(path.join(z.dir, f), '{}');
  fs.writeFileSync(path.join(z.dir, 'other.tmp-w-1'), 'not ours');
  await z.engine.start();
  assert.deepEqual(fs.readdirSync(z.dir).filter((f) => f.includes('.tmp')).sort(), ['other.tmp-w-1']);
});

test('state: gates 2 (history and notices)', async (t) => {
  const z = await withSensorGate(t);
  assert.equal(state(z).gates, 2);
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
  // A press's own refusals, the request wrapper's (a throwing handler), the
  // sensor check's, a Shelly gate's press in flight when it goes offline.
  for (const part of [body('gatesPress(ieee, r, answer, sealed) {'), body('gatesRequest(topic, answerTopic, message, handle'), body('gatesSensorWhy(gate) {'), body('gatesOnShelly(topic, message) {')]) {
    for (const m of part.matchAll(/answer\('([a-z_]+)'\)|return '([a-z_]+)'/g)) whys.add(m[1] || m[2]);
  }
  assert.ok(whys.has('unconfirmed'));
  // A Shelly gate out of service: every shelly_* the Engine names.
  const shelly = new Set([...src.matchAll(/'(shelly_[a-z_]+)'/g)].map((m) => m[1]));
  assert.ok(shelly.size >= 12, [...shelly].join());
  for (const w of shelly) whys.add(w);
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
  const sent = { id: 't1', at: Date.now(), expect: 'any', from: 'phone-a', n: 'Dana', h: 'app' };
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

// ----- H1: the history part of the contract (H2 tests the app against it) -----

/** The day the fixture's example log was written by the Engine (below): rows for the app's history screen. */
async function exampleHistory(t) {
  const z = await withGates(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xtwo': gateRow('0xtwo', 'Two gang', { endpoint: 'l2', input: 'open' }),
  });
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  const n = await withNotices(z);
  const { down } = withRelay(z);
  const pressTwo = (id, extra) => z.mqttIn('zigdash/gate/0xtwo/press', JSON.stringify({ id, at: Date.now(), expect: 'closed', ...extra }));
  door(z, true);
  // Day 1: Dana opens it from a widget; it closes; the remote opens it and it is left open.
  tap(z, 'x1');
  relayOn(z);
  t.mock.timers.tick(4000);
  door(z, false);
  t.mock.timers.tick(1);
  const notice = n.pushes[0].payload;
  t.mock.timers.tick(40000);
  door(z, true);
  t.mock.timers.tick(10 * 60000);
  door(z, false);
  t.mock.timers.tick(MIN5);
  t.mock.timers.tick(120000);
  door(z, true);
  // Day 2: Eli opens it from away; Dana's NFC press gets no answer; a tap
  // while the remote has it open is refused; Dana presses the sensorless gate from the car.
  t.mock.timers.tick(24 * 3600000);
  down({ topic: 'zigdash/gate/0xgate/press', payload: { id: 'x2', at: Date.now(), expect: 'any', from: 'phone-b', n: 'Eli', h: 'app' } });
  relayOn(z);
  door(z, false);
  t.mock.timers.tick(30000);
  door(z, true);
  t.mock.timers.tick(60000);
  tap(z, 'x3', { h: 'nfc' });
  t.mock.timers.tick(3500);
  t.mock.timers.tick(60000);
  door(z, false);
  t.mock.timers.tick(5000);
  tile(z, 'x4', { from: 'phone-b', n: 'Eli', h: 'qs' });
  door(z, true);
  t.mock.timers.tick(60000);
  pressTwo('x5', { from: 'phone-a', n: 'Dana', h: 'car' });
  z.device('0xtwo', { state_l2: 'ON' });
  await n.sent(t);
  pub(t);
  return { z, notice };
}

test('contract: the history topics and fields as the app reads and sends them', async (t) => {
  const { z, notice } = await exampleHistory(t);
  const f = CONTRACT.fields;
  const log = JSON.parse(z.at(CONTRACT.topics.log));
  assert.deepEqual(Object.keys(log).sort(), f.log.slice().sort());
  assert.equal(log.v, CONTRACT.log.v);
  for (const e of log.e) {
    assert.ok(CONTRACT.log.kinds[e.k], e.k);
    for (const k of Object.keys(e)) assert.ok(CONTRACT.log.kinds[e.k].includes(k), `${e.k}.${k}`);
    if (e.w) assert.ok(CONTRACT.log.w[e.k].includes(e.w), `${e.k}.w ${e.w}`);
    if (e.h) assert.ok(CONTRACT.how.includes(e.h), e.h);
  }
  for (const k of Object.keys(CONTRACT.log.kinds)) assert.ok(log.e.some((e) => e.k === k), `the example has a ${k}`);
  const phones = JSON.parse(z.at(CONTRACT.topics.phones));
  for (const p of Object.values(phones)) for (const k of Object.keys(p)) assert.ok(f.phones_entry.includes(k), k);
  const set = { id: 'c1', from: 'phone-a', n: 'Dana', alerts: 'p1', notify: true };
  assert.deepEqual(Object.keys(set).sort(), f.phones_set.slice().sort());
  await z.ask(CONTRACT.topics.phones_set, set);
  assert.deepEqual(Object.keys(z.answer(CONTRACT.topics.phones_result)).sort(), f.phones_result_ok.slice().sort());
  await z.ask(CONTRACT.topics.phones_set, { id: 'c2', from: 'phone-a', notify: 'yes' });
  const refused = z.answer(CONTRACT.topics.phones_result);
  assert.deepEqual(Object.keys(refused).sort(), f.phones_result_why.slice().sort());
  assert.ok(CONTRACT.phones_why.includes(refused.why));
  assert.deepEqual(Object.keys(notice).sort(), f.notice.slice().sort());
  assert.ok(CONTRACT.notice_kinds.includes(notice.kind));
  assert.ok(f.press.includes('n') && f.press.includes('h'));
  assert.equal(state(z).gates, CONTRACT.capability.gates);
});

test('contract: every phones/set answer and notice kind the Engine can give is in the fixture; the limits are the Engine\'s', () => {
  const src = fs.readFileSync(path.join(__dirname, '../src/gates.js'), 'utf8');
  const body = (head) => { const i = src.indexOf(head); assert.ok(i >= 0, head); return src.slice(i, src.indexOf('\n  },', i)); };
  const whys = new Set(['not_home']);
  for (const m of body('gatesPhonesSet(r) {').matchAll(/return '([a-z_]+)'/g)) whys.add(m[1]);
  assert.deepEqual([...whys].sort(), CONTRACT.phones_why.slice().sort());
  const kinds = new Set([...src.matchAll(/gatesNotice\('([A-Za-z]+)'/g)].map((m) => m[1]));
  assert.deepEqual([...kinds].sort(), CONTRACT.notice_kinds.slice().sort());
  const constant = (name) => Number(new Function(`return ${new RegExp(`const ${name} = ([^;]+);`).exec(src)[1]}`)());
  assert.deepEqual(CONTRACT.limits, {
    log: constant('GATE_LOG_MAX'), phones: constant('GATE_PHONES_MAX'), name: constant('GATE_NAME_MAX'),
    left_open_ms: constant('GATE_LEFT_OPEN_MS'), opened_by_ms: constant('GATE_OPENED_BY_MS'),
  });
});

test('contract: the example log, phones and notice in the fixture are what the Engine writes', async (t) => {
  const { z, notice } = await exampleHistory(t);
  const got = { log: JSON.parse(z.at(CONTRACT.topics.log)), phones: JSON.parse(z.at(CONTRACT.topics.phones)), notice };
  if (process.env.GATE_CONTRACT_PRINT) console.log(JSON.stringify(got));
  assert.deepEqual(got, CONTRACT.example);
});

// ---------- kind shelly: a Shelly 1 Gen4 on the same broker (fake-shelly.js) ----------

const { fakeShelly } = require('./fake-shelly.js');
const SHELLY = 'shelly1g4-a1b2c3d4e5f6';
const SHELLY_ANSWERS = 'zigdash/gate/shelly/rpc';
// What a Shelly gate's check reads besides its switch config, in the order a drift is reported.
const SHELLY_READS = ['Cloud.GetConfig', 'BLE.GetConfig', 'Matter.GetConfig', 'MQTT.GetConfig', 'Script.List', 'Schedule.List', 'Webhook.List'];

/**
 * The fake Shelly on the fake broker, its topic_prefix zg/<id>, its switch
 * set up as a gate must be (auto_off after [pressSeconds], off at power-up,
 * input detached; BLE RPC, Matter and MQTT control off, as cloud already is):
 * what the Engine publishes under zg/ reaches it (kept with its QoS and
 * retain: its Switch.Set in `sent`, its Input.GetStatus polls in `polls`
 * (their Switch.GetStatus in `outputs`), its Switch.GetConfig and SetConfig
 * in `configs`, its other reads in `reads`); what it sends
 * the Engine (answers, notices, online) waits until flush(), as a broker's
 * delivery would, or is lost with lose(). The config check's replies come at once unless [hold].
 */
function shellyOnBroker(t, z, { pressSeconds = 1, hold = false } = {}) {
  const out = [];
  const asks = new Set(); // the config check's RPC ids
  const s = fakeShelly({
    publish: (topic, payload) => {
      if (!hold && topic === SHELLY_ANSWERS && asks.has(JSON.parse(payload).id)) return z.mqttIn(topic, payload);
      if (topic.startsWith('zigdash/') || topic.startsWith('zg/')) out.push([topic, payload]);
    },
  });
  t.after(() => s.stop());
  s.configure('mqtt', { topic_prefix: `zg/${s.id}`, enable_control: false });
  s.configure('switch', { auto_off: true, auto_off_delay: pressSeconds, initial_state: 'off', in_mode: 'detached' });
  s.configure('ble', { rpc: { enable: false } });
  s.configure('matter', { enable: false });
  s.powerCut(); // MQTT config takes effect at boot
  out.length = 0; // its notices of that setup
  const sent = [];
  const polls = [];
  const configs = [];
  const reads = [];
  const outputs = [];
  const publish = z.engine.mqtt.publish;
  z.engine.mqtt.publish = (topic, payload, options) => {
    const full = `${options.baseTopic}/${topic}`;
    if (full.startsWith('zg/')) {
      const frame = { topic: full, payload: JSON.parse(payload), qos: options.clientOptions.qos, retain: options.clientOptions.retain };
      const method = frame.payload.method;
      if (method === 'Switch.GetConfig' || method === 'Switch.SetConfig') { configs.push(frame); asks.add(frame.payload.id); } else if (SHELLY_READS.includes(method)) { reads.push(frame); asks.add(frame.payload.id); } else (method === 'Input.GetStatus' ? polls : method === 'Switch.GetStatus' ? outputs : sent).push(frame);
      s.mqttIn(full, payload);
    }
    return publish(topic, payload, options);
  };
  return {
    s, sent, polls, configs, reads, outputs,
    flush: () => { for (const [topic, payload] of out.splice(0)) z.mqttIn(topic, payload); },
    lose: () => { out.length = 0; }, // what it sent never reaches the Engine
  };
}

/** A started Engine with a Shelly gate marked by phone p1 (pressSeconds 2). */
async function withShelly(t, opts) {
  const z = await ready(t, opts);
  const b = shellyOnBroker(t, z);
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'sm1', from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor: null, pressSeconds: 2 } });
  assert.deepEqual(z.answer(`zigdash/gate/${SHELLY}/result`), { id: 'sm1', ok: true });
  return { z, ...b };
}

const shellyPress = (z, id, extra = {}) => z.mqttIn(`zigdash/gate/${SHELLY}/press`, JSON.stringify({ id, at: Date.now(), expect: 'any', ...extra }));
/** The last answer to request [id] on the Shelly gate's result topic, without the hub clock. */
const shellyResult = (z, id) => { const a = z.answers(`zigdash/gate/${SHELLY}/result`).filter((x) => x.id === id).at(-1); if (!a) return a; const { hub, ...rest } = a; return rest; };

test('shelly: marked by its id, the copy says kind shelly, the file keeps the phone that set it up', async (t) => {
  const { z } = await withShelly(t);
  assert.deepEqual({ ...z.copy(SHELLY), at: undefined }, {
    v: 1, rev: 1, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 2, by: 'p1', at: undefined,
  });
  assert.equal(z.file().v, 1, 'the format stays 1');
  assert.equal(z.file().gates[SHELLY].from, 'p1');
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'sm2', from: 'p2', gate: { input: 'step', kind: 'shelly', sensor: null, pressSeconds: 2 } });
  assert.deepEqual(z.answer(`zigdash/gate/${SHELLY}/result`), { id: 'sm2', ok: true });
  assert.equal(z.file().gates[SHELLY].from, 'p1', 'a re-mark keeps it');
  assert.equal(z.copy(SHELLY).name, 'Gate', 'no name sent: the one it had');
});

test('shelly: a press is Switch.Set with toggle_after = pressSeconds on zg/<id>/rpc, QoS 0, not retained; its answer on <src>/rpc answers it', async (t) => {
  const { z, s, sent, flush } = await withShelly(t);
  shellyPress(z, 'sp1');
  assert.equal(sent.length, 1);
  const req = sent[0];
  assert.equal(req.topic, `zg/${SHELLY}/rpc`);
  assert.equal(req.qos, 0);
  assert.equal(req.retain, false);
  assert.deepEqual({ ...req.payload, id: undefined }, { id: undefined, src: 'zigdash/gate/shelly', method: 'Switch.Set', params: { id: 0, on: true, toggle_after: 2 } });
  assert.ok(z.all(`zg/${SHELLY}/rpc`).every((p) => !p.retain));
  assert.equal(s.output, true);
  assert.deepEqual(z.injected, [], 'nothing to Zigbee2MQTT');
  assert.equal(shellyResult(z, 'sp1'), undefined, 'not before its answer');
  // The Shelly answered on the Engine's own <src>/rpc.
  assert.equal(JSON.parse(s.at(SHELLY_ANSWERS)).id, req.payload.id);
  flush();
  assert.deepEqual(shellyResult(z, 'sp1'), { id: 'sp1', ok: true });
  t.mock.timers.tick(2000);
  assert.equal(s.output, false, 'the Shelly ended it itself');
  t.mock.timers.tick(1000);
  assert.equal(sent.length, 2, "layer 3's OFF still goes out");
  assert.deepEqual(sent[1].payload.params, { id: 0, on: false });
  assert.equal(sent[1].qos, 0);
  assert.equal(sent[1].retain, false);
  assert.equal(s.output, false);
});

test('shelly: only the answer to its own request answers it; an error or none is not_pressed', async (t) => {
  const { z, s, sent, flush } = await withShelly(t);
  shellyPress(z, 'a1');
  const id = sent.at(-1).payload.id;
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: id + 1, src: SHELLY, dst: 'zigdash/gate/shelly', result: { was_on: false } }));
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id, src: 'shelly1g4-000000000000', dst: 'zigdash/gate/shelly', result: { was_on: false } }));
  z.mqttIn(SHELLY_ANSWERS, 'not json');
  assert.equal(shellyResult(z, 'a1'), undefined);
  flush();
  assert.deepEqual(shellyResult(z, 'a1'), { id: 'a1', ok: true });

  t.mock.timers.tick(5000);
  shellyPress(z, 'a2');
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: sent.at(-1).payload.id, src: SHELLY, dst: 'zigdash/gate/shelly', error: { code: -103, message: "Invalid argument 'toggle_after'" } }));
  assert.deepEqual(shellyResult(z, 'a2'), { id: 'a2', why: 'not_pressed' });
  flush(); // its real answer, too late
  assert.deepEqual(shellyResult(z, 'a2'), { id: 'a2', why: 'not_pressed' });

  t.mock.timers.tick(5000);
  shellyPress(z, 'a3');
  assert.equal(shellyResult(z, 'a3'), undefined);
  t.mock.timers.tick(3500);
  assert.deepEqual(shellyResult(z, 'a3'), { id: 'a3', why: 'not_pressed' }, 'no answer at all');
});

test('shelly: a press in flight gets its OFF at stop', async (t) => {
  const { z, sent } = await withShelly(t);
  shellyPress(z, 'st1');
  await z.engine.stop();
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: false });
  assert.equal(sent.at(-1).qos, 0);
});

test('shelly: a Zigbee device named like its id is not the gate', async (t) => {
  const { z, sent } = await withShelly(t);
  z.devices['0xfake'] = { name: SHELLY, ieeeAddr: '0xfake', isDevice: () => true, isGroup: () => false };
  z.engine.publishGates(true);
  assert.equal(z.copy(SHELLY).name, 'Gate', 'not renamed after it');
  shellyPress(z, 'n1');
  assert.equal(sent.length, 1);
  assert.deepEqual(z.injected, []);
  z.device('0xfake', { state: 'ON' });
  assert.equal(shellyResult(z, 'n1'), undefined, 'its report answers nothing');
});

test('shelly: marks refused (a Zigbee address, an endpoint, a relay at a Shelly gate, a Shelly at a relay gate)', async (t) => {
  const { z } = await withShelly(t);
  const mark = async (key, gate) => {
    const id = crypto.randomUUID();
    await z.ask(`zigdash/gate/${key}/mark`, { id, gate: { input: 'step', sensor: null, pressSeconds: 1, ...gate } });
    return z.answer(`zigdash/gate/${key}/result`).why;
  };
  assert.equal(await mark('0xgate', { kind: 'shelly' }), 'blocked');
  assert.equal(await mark('shelly1g4-a1b2c3d4e5f7', { kind: 'shelly', endpoint: 'l1' }), 'blocked');
  assert.equal(await mark(SHELLY, { kind: 'relay' }), 'blocked');
  assert.equal(await mark('0xgate', { kind: 'relay' }), undefined);
  assert.equal(await mark('0xgate', { kind: 'shelly' }), 'blocked');
  assert.equal(z.file().gates[SHELLY].kind, 'shelly');
  assert.equal(z.file().gates['0xgate'].kind, 'relay');
});

test('shelly: re-adopted from its retained copy as a Shelly gate, step-by-step, no endpoint; a press works', async (t) => {
  mocked(t);
  const retained = {
    [`zigdash/gates/${SHELLY}`]: JSON.stringify({ v: 1, rev: 3, ieee: SHELLY, endpoint: 'l1', name: 'Gate', input: 'open', kind: 'shelly', sensor: null, pressSeconds: 2 }),
    'zigdash/gates/0xgate': JSON.stringify({ v: 1, rev: 2, ieee: '0xgate', name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 1 }),
  };
  const z = fakeZ2m(t, { retained });
  const { sent, configs, flush } = shellyOnBroker(t, z, { pressSeconds: 2 });
  await z.engine.start();
  t.mock.timers.tick(5001);
  assert.deepEqual(configs.map((f) => f.payload.method), ['Switch.GetConfig'], 'adopted: its config read, nothing written');
  assert.deepEqual({ ...z.copy(SHELLY), at: undefined }, {
    v: 1, rev: 4, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 2, by: null, at: undefined,
  });
  assert.equal(z.copy('0xgate').kind, 'relay', 'not a Shelly id: a relay, as before');
  assert.equal(z.file().gates[SHELLY].from, null);
  shellyPress(z, 'ad1');
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 2 });
  flush();
  assert.deepEqual(shellyResult(z, 'ad1'), { id: 'ad1', ok: true });
});

test('file: an older gates file (v 1, gates without from) loads; written back still v 1', async (t) => {
  const older = {
    v: 1,
    gates: {
      '0xgate': { rev: 1, ieee: '0xgate', name: 'Gate', input: 'step', kind: 'relay', sensor: null, pressSeconds: 1, by: null, at: AT },
      [SHELLY]: { rev: 2, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 1, by: 'p9', at: AT },
    },
    removed: {},
    pin: null,
  };
  mocked(t);
  const z = fakeZ2m(t, { file: older });
  const { sent, flush } = shellyOnBroker(t, z);
  await z.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(z.copy('0xgate').kind, 'relay');
  assert.equal(z.copy(SHELLY).kind, 'shelly');
  tile(z, 'o1', { expect: 'any' });
  assert.deepEqual(z.injected.at(-1), { topic: 'zigbee2mqtt/Gate/set', payload: { state: 'ON' } });
  shellyPress(z, 'o2');
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 1 });
  flush();
  assert.deepEqual(shellyResult(z, 'o2'), { id: 'o2', ok: true });
  await z.ask('zigdash/gate/0xtwo/mark', { id: 'o3', from: 'p1', gate: { input: 'step', kind: 'relay', sensor: null, pressSeconds: 1 } });
  const file = z.file();
  assert.equal(file.v, 1);
  assert.equal(file.gates['0xgate'].from, null);
  assert.equal(file.gates[SHELLY].from, null, '`by` is not taken for it');
  assert.equal(file.gates['0xtwo'].from, 'p1');
});

test('shelly: a file gate of kind shelly under a key that is no Shelly id is never pressed', async (t) => {
  const z = await withGates(t, { '0xabc': gateRow('0xabc', 'Gate', { kind: 'shelly' }) });
  const sent = [];
  const publish = z.engine.mqtt.publish;
  z.engine.mqtt.publish = (topic, payload, options) => { if (options.baseTopic === 'zg') sent.push(topic); return publish(topic, payload, options); };
  z.mqttIn('zigdash/gate/0xabc/press', JSON.stringify({ id: 'k1', at: Date.now(), expect: 'any' }));
  assert.equal(z.answer('zigdash/gate/0xabc/result').why, 'blocked');
  assert.deepEqual(sent, []);
  assert.deepEqual(z.injected, []);
});

// ---------- kind shelly: its sensor, freshness and offline (#11) ----------

/** A Shelly gate marked step-by-step with its own input as the sensor, closed when the input is off. */
async function withShellySensor(t, sensor = { ieee: SHELLY, property: 'input', closedValue: false }) {
  const z = await ready(t);
  const b = shellyOnBroker(t, z);
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'ss1', from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor, pressSeconds: 1 } });
  assert.deepEqual(z.answer(`zigdash/gate/${SHELLY}/result`), { id: 'ss1', ok: true });
  return { z, ...b };
}
/** A tile press expecting a closed gate; its answer, without the hub clock. */
const closedPress = (z, id) => { shellyPress(z, id, { expect: 'closed' }); return shellyResult(z, id); };

test('shelly sensor: its value and freshness come from its Input.GetStatus reply; a NotifyStatus of input:0 moves it', async (t) => {
  const { z, s, sent, polls, flush } = await withShellySensor(t);
  assert.equal(polls.length, 1, 'asked when marked');
  assert.equal(polls[0].topic, `zg/${SHELLY}/rpc`);
  assert.deepEqual({ ...polls[0].payload, id: undefined }, { id: undefined, src: 'zigdash/gate/shelly', method: 'Input.GetStatus', params: { id: 0 } });
  assert.equal(polls[0].qos, 0);
  assert.equal(polls[0].retain, false);
  assert.deepEqual(closedPress(z, 'r1'), { id: 'r1', why: 'may_be_open' }, 'no reply yet');
  flush();
  t.mock.timers.tick(3000);
  assert.equal(closedPress(z, 'r2'), undefined, 'closed and fresh: pressed');
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 1 });
  flush();
  assert.deepEqual(shellyResult(z, 'r2'), { id: 'r2', ok: true });
  // The gate opens: the Shelly notifies its input.
  t.mock.timers.tick(3000);
  s.setInput(true);
  flush();
  assert.deepEqual(closedPress(z, 'r3'), { id: 'r3', why: 'may_be_open' });
  t.mock.timers.tick(3000);
  s.setInput(false);
  flush();
  assert.equal(closedPress(z, 'r4'), undefined);
  flush();
  assert.deepEqual(shellyResult(z, 'r4'), { id: 'r4', ok: true });
});

test('shelly sensor: polled every 60 s; stale after 3 min without a reply blocks a press that needs it, as for Zigbee gates', async (t) => {
  const { z, polls, flush } = await withShellySensor(t);
  flush(); // its reply, and its retained online true (asked again: it had not been heard online)
  const asked = polls.length;
  t.mock.timers.tick(60000);
  assert.equal(polls.length, asked + 1, 'asked again within 60 s');
  t.mock.timers.tick(60000);
  assert.equal(polls.length, asked + 2);
  // Its replies stop reaching the Engine (left unflushed): 3 min after the
  // last one heard, the input is stale.
  t.mock.timers.tick(59999);
  assert.equal(closedPress(z, 's1'), undefined, 'heard 2:59.999 ago: fresh');
  t.mock.timers.tick(3002);
  assert.deepEqual(closedPress(z, 's2'), { id: 's2', why: 'may_be_open' }, 'over 3 min: stale');
  shellyPress(z, 's3'); // a hold (expect any) skips the sensor, as for Zigbee gates
  assert.equal(shellyResult(z, 's3'), undefined, 'pressed, waiting for its answer');
  flush(); // the replies arrive: fresh again
  t.mock.timers.tick(3000);
  assert.equal(closedPress(z, 's4'), undefined);
});

test('shelly sensor: a published /state, a forged notice or a Zigbee report never changes it or a press', async (t) => {
  const { z, s, flush } = await withShellySensor(t, { ieee: '0xdoor', property: 'contact', closedValue: false });
  flush(); // its input: off (false), closed
  const key = `${SHELLY}|input:0`;
  assert.equal(z.engine.gates.sensors.get(key), false);
  s.setInput(true);
  flush(); // open
  const seen = z.engine.gates.shellySeen.get(SHELLY);
  t.mock.timers.tick(1000);
  z.mqttIn(`zigdash/gate/${SHELLY}/state`, JSON.stringify({ v: 1, input: false, state: false, closed: true, at: Date.now() }));
  z.mqttIn(`zigdash/gate/${SHELLY}/state`, 'false');
  // A notice from another device on its topic, a wrong method, a non-boolean, another topic.
  z.mqttIn(`zg/${SHELLY}/events/rpc`, JSON.stringify({ src: 'shelly1g4-000000000000', method: 'NotifyStatus', params: { 'input:0': { id: 0, state: false } } }));
  z.mqttIn(`zg/${SHELLY}/events/rpc`, JSON.stringify({ src: SHELLY, method: 'NotifyEvent', params: { 'input:0': { id: 0, state: false } } }));
  z.mqttIn(`zg/${SHELLY}/events/rpc`, JSON.stringify({ src: SHELLY, method: 'NotifyStatus', params: { 'input:0': { id: 0, state: 'off' } } }));
  z.mqttIn(`zg/${SHELLY}/status/input:0`, JSON.stringify({ id: 0, state: false }));
  // A Zigbee sensor named as its sensor reports closed.
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  z.device('0xdoor', { contact: false });
  // An Input.GetStatus reply the hub never asked for.
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: 12345, src: SHELLY, dst: 'zigdash/gate/shelly', result: { id: 0, state: false } }));
  assert.equal(z.engine.gates.sensors.get(key), true, 'still open');
  assert.equal(z.engine.gates.shellySeen.get(SHELLY), seen, 'its lastSeen unchanged');
  assert.deepEqual(closedPress(z, 'f1'), { id: 'f1', why: 'may_be_open' });
  // And the other way: closed, a /state saying open changes nothing either.
  s.setInput(false);
  flush();
  t.mock.timers.tick(3000);
  z.mqttIn(`zigdash/gate/${SHELLY}/state`, JSON.stringify({ v: 1, input: true, state: true, closed: false }));
  z.device('0xdoor', { contact: true });
  assert.equal(z.engine.gates.sensors.get(key), false);
  assert.equal(closedPress(z, 'f2'), undefined, 'pressed');
});

test('shelly offline: online false answers cant_reach to every press, also a hold; back online it is asked again and presses go', async (t) => {
  const { z, s, sent, polls, flush } = await withShellySensor(t);
  flush();
  s.goOffline();
  flush();
  t.mock.timers.tick(5000);
  const before = sent.length;
  assert.deepEqual(closedPress(z, 'c1'), { id: 'c1', why: 'cant_reach' });
  shellyPress(z, 'c2'); // expect any
  assert.deepEqual(shellyResult(z, 'c2'), { id: 'c2', why: 'cant_reach' });
  assert.equal(sent.length, before, 'nothing sent');
  const asked = polls.length;
  t.mock.timers.tick(120000);
  assert.equal(polls.length, asked, 'not polled while offline');
  s.goOnline();
  flush();
  assert.equal(polls.length, asked + 1, 'asked at once when back');
  flush();
  assert.equal(closedPress(z, 'c3'), undefined);
  flush();
  assert.deepEqual(shellyResult(z, 'c3'), { id: 'c3', ok: true });
});

test('shelly offline: a press in flight when it goes offline answers unconfirmed, never not_pressed; its late answer changes nothing', async (t) => {
  const { z, s, sent, flush } = await withShellySensor(t);
  flush();
  t.mock.timers.tick(3000);
  shellyPress(z, 'd1');
  assert.equal(s.output, true, 'the Switch.Set landed');
  // The connection drops before its answer reaches the Engine: the broker's
  // Last Will comes first.
  s.goOffline();
  z.mqttIn(`zg/${SHELLY}/online`, 'false');
  assert.deepEqual(shellyResult(z, 'd1'), { id: 'd1', why: 'unconfirmed' });
  flush(); // its answer, after all
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: sent.at(-1).payload.id, src: SHELLY, dst: 'zigdash/gate/shelly', result: { was_on: false } }));
  t.mock.timers.tick(5000);
  assert.deepEqual(shellyResult(z, 'd1'), { id: 'd1', why: 'unconfirmed' }, 'answered once');
  assert.equal(z.answers(`zigdash/gate/${SHELLY}/result`).filter((a) => a.id === 'd1').length, 1);
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: false }, "layer 3's OFF still went out");
  const row = z.engine.gates.hist.e.filter((e) => e.k === 'p').at(-1);
  assert.equal(row.w, 'no_answer', 'history: not confirmed');
});

test('shelly offline: its retained online false, handed over before it is a gate (marked later, or adopted), still answers cant_reach', async (t) => {
  const z = await ready(t);
  const b = shellyOnBroker(t, z);
  z.mqttIn(`zg/${SHELLY}/online`, 'false'); // retained, at subscribe
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'm1', from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor: null, pressSeconds: 1 } });
  assert.equal(b.polls.length, 0, 'not asked: known offline');
  shellyPress(z, 'm2');
  assert.deepEqual(shellyResult(z, 'm2'), { id: 'm2', why: 'cant_reach' });
  assert.equal(b.sent.length, 0);
  // A flood of made-up Shellies (online true and false) never pushes its false out.
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'm4', removed: true });
  for (let i = 0; i < 500; i++) z.mqttIn(`zg/shelly1g4-${i.toString(16).padStart(12, '0')}/online`, i % 2 ? 'true' : 'false');
  assert.ok(z.engine.gates.shellyOnline.size <= 200);
  assert.equal(z.engine.gates.shellyOnline.get(SHELLY), false);
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'm5', from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor: null, pressSeconds: 1 } });
  t.mock.timers.tick(5000);
  shellyPress(z, 'm6');
  assert.deepEqual(shellyResult(z, 'm6'), { id: 'm6', why: 'cant_reach' });

  // No file: the gate is adopted after the 5 s settle, its online came before.
  const retained = { [`zigdash/gates/${SHELLY}`]: JSON.stringify({ v: 1, rev: 3, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 2 }) };
  const z2 = fakeZ2m(t, { retained });
  const b2 = shellyOnBroker(t, z2);
  await z2.engine.start();
  z2.mqttIn(`zg/${SHELLY}/online`, 'false');
  t.mock.timers.tick(5001);
  assert.equal(z2.copy(SHELLY).kind, 'shelly');
  shellyPress(z2, 'm3');
  assert.deepEqual(shellyResult(z2, 'm3'), { id: 'm3', why: 'cant_reach' });
  assert.equal(b2.sent.length, 0);
});

test('shelly sensor: its input makes history rows as a Zigbee sensor does; a repeated poll none; unmarked, it is forgotten', async (t) => {
  const { z, s, flush } = await withShellySensor(t);
  const rows = () => z.engine.gates.hist.e.filter((e) => e.k === 'o' || e.k === 'c' || e.k === 'l').map((e) => e.k);
  flush(); // the first value (closed): a baseline, no row
  t.mock.timers.tick(60000);
  flush(); // the same again: no row
  assert.deepEqual(rows(), []);
  s.setInput(true);
  flush();
  assert.deepEqual(rows(), ['o']);
  t.mock.timers.tick(60000);
  flush();
  assert.deepEqual(rows(), ['o'], 'a poll of the same value: no row');
  for (let i = 0; i < 4; i++) { t.mock.timers.tick(60000); flush(); } // polled and answered each minute: fresh at 5 min
  assert.deepEqual(rows(), ['o', 'l']);
  s.setInput(false);
  flush();
  assert.deepEqual(rows(), ['o', 'l', 'c']);
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'u1', removed: true });
  assert.equal(z.engine.gates.sensors.has(`${SHELLY}|input:0`), false);
  assert.equal(z.engine.gates.shellySeen.has(SHELLY), false);
});

test('shelly offline: online false for another Shelly or a Zigbee gate changes nothing', async (t) => {
  const { z, flush } = await withShellySensor(t);
  flush();
  z.mqttIn('zg/shelly1g4-000000000000/online', 'false');
  z.mqttIn('zg/0xgate/online', 'false');
  t.mock.timers.tick(3000);
  assert.equal(closedPress(z, 'o1'), undefined);
});

// ---------- kind shelly: its config, so it never stays on (#12) ----------

/** A started Engine whose file has a Shelly gate (pressSeconds 2); the Shelly's switch config changed by [drift], and [harden] run on it, before. */
async function shellyFromFile(t, { drift, hold, harden, sensor = null } = {}) {
  const file = { v: 1, gates: { [SHELLY]: { rev: 1, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor, pressSeconds: 2, by: null, at: AT } }, removed: {}, pin: null };
  const z = fakeZ2m(t, { file });
  const b = shellyOnBroker(t, z, { pressSeconds: 2, hold });
  if (drift) b.s.configure('switch', drift);
  if (harden) harden(b.s);
  b.flush(); // before the Engine listens
  await z.engine.start();
  t.mock.timers.tick(2001);
  return { z, ...b };
}
const setConfigs = (configs) => configs.filter((f) => f.payload.method === 'Switch.SetConfig');
const shellyMark = (z, id, pressSeconds) => z.ask(`zigdash/gate/${SHELLY}/mark`, { id, from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor: null, pressSeconds } });

test('shelly config: read at every start (Switch.GetConfig {id:0}, QoS 0, not retained); a safe one lets presses go', async (t) => {
  mocked(t);
  const { z, configs, sent, flush } = await shellyFromFile(t);
  assert.equal(configs.length, 1);
  assert.deepEqual({ ...configs[0].payload, id: undefined }, { id: undefined, src: 'zigdash/gate/shelly', method: 'Switch.GetConfig', params: { id: 0 } });
  assert.equal(configs[0].qos, 0);
  assert.equal(configs[0].retain, false);
  shellyPress(z, 'g1');
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 2 });
  flush();
  assert.deepEqual(shellyResult(z, 'g1'), { id: 'g1', ok: true });
  // Stopped and started again: read again before the next press.
  await z.engine.stop();
  t.mock.timers.tick(5000);
  await z.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(configs.length, 2);
  shellyPress(z, 'g2');
  flush();
  assert.deepEqual(shellyResult(z, 'g2'), { id: 'g2', ok: true });
});

test('shelly config: each field drifted on its own takes the gate out of service with its reason; nothing is written back', async (t) => {
  mocked(t);
  const drifts = [
    [{ auto_off: false }, 'shelly_auto_off'],
    [{ auto_off_delay: 5 }, 'shelly_auto_off_delay'],
    [{ initial_state: 'on' }, 'shelly_initial_state'],
    [{ initial_state: 'restore_last' }, 'shelly_initial_state'],
    [{ initial_state: 'match_input' }, 'shelly_initial_state'],
    [{ in_mode: 'follow' }, 'shelly_in_mode'],
    [{ in_mode: 'flip' }, 'shelly_in_mode'],
    [{ in_mode: 'activate' }, 'shelly_in_mode'],
  ];
  for (const [drift, why] of drifts) {
    const { z, s, sent, configs } = await shellyFromFile(t, { drift });
    const what = JSON.stringify(drift);
    shellyPress(z, 'd1'); // a hold: no sensor check, still refused
    assert.deepEqual(shellyResult(z, 'd1'), { id: 'd1', why }, what);
    shellyPress(z, 'd2', { expect: 'closed' });
    assert.deepEqual(shellyResult(z, 'd2'), { id: 'd2', why }, what);
    assert.equal(sent.length, 0, `${what}: never pressed`);
    assert.equal(s.output, false);
    assert.equal(setConfigs(configs).length, 0, `${what}: never written`);
    assert.ok(configs.length >= 2, `${what}: read again on a refused press`);
    const [k, v] = Object.entries(drift)[0];
    assert.equal(s.config('switch')[k], v, `${what}: left as it is`);
    assert.ok(z.logs.some((m) => m.includes(`out of service (${why})`)), what);
    await z.engine.stop();
  }
});

test('shelly config: unchecked until its reply after a start; a drift while running (config_changed) is caught, and put right by hand it presses again', async (t) => {
  mocked(t);
  const { z, s, sent, configs, flush } = await shellyFromFile(t, { hold: true });
  shellyPress(z, 'u1');
  assert.deepEqual(shellyResult(z, 'u1'), { id: 'u1', why: 'shelly_unchecked' });
  assert.equal(sent.length, 0);
  flush(); // the replies (and its online true)
  shellyPress(z, 'u2');
  flush();
  assert.deepEqual(shellyResult(z, 'u2'), { id: 'u2', ok: true });
  // The Shelly app sets its input to flip: the Shelly says config_changed.
  t.mock.timers.tick(5000);
  s.configure('switch', { in_mode: 'flip' });
  flush(); // its notice: read again
  shellyPress(z, 'u3');
  assert.deepEqual(shellyResult(z, 'u3'), { id: 'u3', why: 'shelly_unchecked' }, 'not before it is read');
  flush();
  shellyPress(z, 'u4');
  assert.deepEqual(shellyResult(z, 'u4'), { id: 'u4', why: 'shelly_in_mode' });
  // A reply to a read sent before the change no longer counts; a notice from another Shelly reads nothing.
  const reads = configs.length;
  z.mqttIn(`zg/${SHELLY}/events/rpc`, JSON.stringify({ src: 'shelly1g4-000000000000', method: 'NotifyEvent', params: { events: [{ component: 'switch:0', event: 'config_changed' }] } }));
  assert.equal(configs.length, reads);
  flush();
  assert.equal(s.config('switch').in_mode, 'flip', 'never written back');
  assert.equal(setConfigs(configs).length, 0);
  s.configure('switch', { in_mode: 'detached' });
  flush();
  flush();
  shellyPress(z, 'u5');
  flush();
  assert.deepEqual(shellyResult(z, 'u5'), { id: 'u5', ok: true });
  assert.ok(z.logs.some((m) => m.includes('Gate: back in service')));
});

test('shelly config: a new press length rewrites auto_off_delay alone; the same length writes nothing', async (t) => {
  const { z, s, sent, configs, flush } = await withShelly(t); // pressSeconds 2, its auto_off_delay was 1
  assert.equal(setConfigs(configs).length, 1);
  const set = setConfigs(configs)[0];
  assert.deepEqual({ ...set.payload, id: undefined }, { id: undefined, src: 'zigdash/gate/shelly', method: 'Switch.SetConfig', params: { id: 0, config: { auto_off_delay: 2 } } });
  assert.equal(set.qos, 0);
  assert.equal(set.retain, false);
  assert.equal(configs.at(-1).payload.method, 'Switch.GetConfig', 'then read');
  assert.equal(s.config('switch').auto_off_delay, 2);
  flush();
  shellyPress(z, 'l1');
  flush();
  assert.deepEqual(shellyResult(z, 'l1'), { id: 'l1', ok: true });
  // The same length again: nothing written.
  await shellyMark(z, 'l2', 2);
  assert.equal(setConfigs(configs).length, 1);
  // Another field drifts; a new length is written alone, the drift stays.
  s.configure('switch', { initial_state: 'on' });
  flush();
  await shellyMark(z, 'l3', 3);
  assert.equal(setConfigs(configs).length, 2);
  assert.deepEqual(setConfigs(configs)[1].payload.params, { id: 0, config: { auto_off_delay: 3 } });
  assert.equal(s.config('switch').auto_off_delay, 3);
  assert.equal(s.config('switch').initial_state, 'on');
  flush();
  t.mock.timers.tick(5000);
  shellyPress(z, 'l4');
  assert.deepEqual(shellyResult(z, 'l4'), { id: 'l4', why: 'shelly_initial_state' });
  assert.equal(setConfigs(configs).length, 2, 'a refused press writes nothing');
  s.configure('switch', { initial_state: 'off' });
  flush();
  shellyPress(z, 'l5');
  assert.deepEqual(sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 3 });
  flush();
  assert.deepEqual(shellyResult(z, 'l5'), { id: 'l5', ok: true });
  // auto_off_delay changed by hand: out of service, not written back.
  s.configure('switch', { auto_off_delay: 9 });
  flush();
  t.mock.timers.tick(5000);
  shellyPress(z, 'l6');
  assert.deepEqual(shellyResult(z, 'l6'), { id: 'l6', why: 'shelly_auto_off_delay' });
  assert.equal(s.config('switch').auto_off_delay, 9);
  assert.equal(setConfigs(configs).length, 2);
});

test('shelly config: a new press length set while it is offline is written once it is back', async (t) => {
  const z = await ready(t);
  const { s, configs, flush } = shellyOnBroker(t, z);
  s.goOffline();
  flush();
  await shellyMark(z, 'w1', 3);
  assert.equal(configs.length, 0, 'not sent to a Shelly known offline');
  shellyPress(z, 'w2');
  assert.deepEqual(shellyResult(z, 'w2'), { id: 'w2', why: 'cant_reach' });
  s.goOnline();
  flush();
  assert.deepEqual(setConfigs(configs).map((f) => f.payload.params), [{ id: 0, config: { auto_off_delay: 3 } }]);
  assert.equal(s.config('switch').auto_off_delay, 3);
  flush();
  shellyPress(z, 'w3');
  flush();
  assert.deepEqual(shellyResult(z, 'w3'), { id: 'w3', ok: true });
});

test('shelly config: a power cut during a press, or after an ON from anyone else, leaves the output off', async (t) => {
  const { z, s, flush } = await withShelly(t); // pressSeconds 2
  flush();
  shellyPress(z, 'p1');
  assert.equal(s.output, true);
  s.powerCut();
  assert.equal(s.output, false, 'initial_state off');
  flush(); // online false, then true: read again
  t.mock.timers.tick(10000);
  assert.equal(s.output, false);
  shellyPress(z, 'p2');
  flush();
  assert.deepEqual(shellyResult(z, 'p2'), { id: 'p2', ok: true });
  t.mock.timers.tick(10000);
  // An ON with no toggle_after (the Shelly app, its web page): auto_off ends it.
  s.call('Switch.Set', { id: 0, on: true });
  t.mock.timers.tick(1999);
  assert.equal(s.output, true);
  t.mock.timers.tick(1);
  assert.equal(s.output, false);
  // ...and a power cut in between leaves it off too.
  s.call('Switch.Set', { id: 0, on: true });
  s.powerCut();
  t.mock.timers.tick(10000);
  assert.equal(s.output, false);
});

test('shelly config: unmarked, its check is forgotten; a Zigbee relay gate is never asked for one', async (t) => {
  const { z, configs, flush } = await withShelly(t);
  flush();
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'x1', removed: true });
  assert.equal(z.engine.gates.shellyConfig.has(SHELLY), false);
  const asked = configs.length;
  await z.ask('zigdash/gate/0xgate/mark', { id: 'x2', from: 'p1', gate: { input: 'step', kind: 'relay', sensor: null, pressSeconds: 1 } });
  tile(z, 'x3', { expect: 'any' });
  assert.deepEqual(z.injected.at(-1), { topic: 'zigbee2mqtt/Gate/set', payload: { state: 'ON' } });
  assert.equal(configs.length, asked);
});

test('shelly config: back online, out of service until read again (a change it made offline goes unheard)', async (t) => {
  mocked(t);
  const { z, s, sent, flush } = await shellyFromFile(t, { hold: true });
  flush();
  s.goOffline();
  flush();
  s.configure('switch', { initial_state: 'on' }); // its notice is lost: it is offline
  s.goOnline();
  flush(); // online true: a read goes out, its reply held
  t.mock.timers.tick(5000);
  shellyPress(z, 'b1');
  assert.deepEqual(shellyResult(z, 'b1'), { id: 'b1', why: 'shelly_unchecked' }, 'not on the verdict from before');
  assert.equal(sent.length, 0);
  flush();
  shellyPress(z, 'b2');
  assert.deepEqual(shellyResult(z, 'b2'), { id: 'b2', why: 'shelly_initial_state' });
});

test('shelly config: two fields drifted report the first; a refused SetConfig is not retried on its own', async (t) => {
  mocked(t);
  const { z } = await shellyFromFile(t, { drift: { auto_off: false, in_mode: 'follow' } });
  shellyPress(z, 'm1');
  assert.deepEqual(shellyResult(z, 'm1'), { id: 'm1', why: 'shelly_auto_off' });
  await z.engine.stop();

  const z2 = fakeZ2m(t, { file: EMPTY });
  await z2.engine.start();
  t.mock.timers.tick(2001);
  const b = shellyOnBroker(t, z2);
  // This Shelly refuses the write.
  const deliver = b.s.mqttIn;
  b.s.mqttIn = (topic, message) => {
    const f = JSON.parse(message);
    if (f.method !== 'Switch.SetConfig') return deliver(topic, message);
    return z2.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: f.id, src: SHELLY, dst: f.src, error: { code: -103, message: "Invalid argument 'switch.auto_off_delay'" } }));
  };
  await shellyMark(z2, 'r1', 2);
  assert.equal(setConfigs(b.configs).length, 1);
  assert.ok(z2.logs.some((m) => m.includes('Switch.SetConfig refused')));
  assert.equal(b.configs.at(-1).payload.method, 'Switch.GetConfig', 'read after it');
  assert.equal(b.s.config('switch').auto_off_delay, 1);
  shellyPress(z2, 'r2');
  assert.deepEqual(shellyResult(z2, 'r2'), { id: 'r2', why: 'shelly_auto_off_delay' });
  b.s.goOffline();
  b.flush();
  b.s.goOnline();
  b.flush();
  assert.equal(setConfigs(b.configs).length, 1, 'not written again: a refused press, back online');
});

test('shelly config: a new gate whose Shelly already has its press length is only read; a lost write is sent again on a refused press', async (t) => {
  const z = await ready(t);
  const b = shellyOnBroker(t, z, { pressSeconds: 2 });
  await shellyMark(z, 'n1', 2);
  assert.deepEqual(b.configs.map((f) => f.payload.method), ['Switch.GetConfig'], 'nothing to write');
  b.flush();
  shellyPress(z, 'n2');
  b.flush();
  assert.deepEqual(shellyResult(z, 'n2'), { id: 'n2', ok: true });
  // A new length whose write is lost on the way (QoS 0).
  const deliver = b.s.mqttIn;
  let drop = true;
  b.s.mqttIn = (topic, message) => { if (drop && JSON.parse(message).method === 'Switch.SetConfig') return undefined; return deliver(topic, message); };
  await shellyMark(z, 'n3', 3);
  assert.equal(setConfigs(b.configs).length, 1);
  assert.equal(b.s.config('switch').auto_off_delay, 2);
  t.mock.timers.tick(5000);
  shellyPress(z, 'n4');
  assert.deepEqual(shellyResult(z, 'n4'), { id: 'n4', why: 'shelly_unchecked' });
  assert.equal(setConfigs(b.configs).length, 2, 'read, still to be written: written again');
  drop = false;
  shellyPress(z, 'n5');
  assert.deepEqual(shellyResult(z, 'n5'), { id: 'n5', why: 'shelly_unchecked' });
  assert.equal(setConfigs(b.configs).length, 3);
  assert.equal(b.s.config('switch').auto_off_delay, 3);
  b.flush();
  shellyPress(z, 'n6');
  assert.deepEqual(b.sent.at(-1).payload.params, { id: 0, on: true, toggle_after: 3 });
  b.flush();
  assert.deepEqual(shellyResult(z, 'n6'), { id: 'n6', ok: true });
  // Answered: never written again.
  b.s.configure('switch', { auto_off_delay: 7 });
  b.flush();
  t.mock.timers.tick(5000);
  shellyPress(z, 'n7');
  assert.deepEqual(shellyResult(z, 'n7'), { id: 'n7', why: 'shelly_auto_off_delay' });
  assert.equal(setConfigs(b.configs).length, 3);
});

test('shelly config: a lost read is asked again by the 60 s poll; the hub\'s broker back reads every config again', async (t) => {
  mocked(t);
  const { z, s, configs, flush, lose } = await shellyFromFile(t, { hold: true });
  lose(); // the start's read: its reply lost
  shellyPress(z, 'q0');
  lose(); // and the refused press's
  assert.deepEqual(shellyResult(z, 'q0'), { id: 'q0', why: 'shelly_unchecked' });
  const reads = configs.length;
  t.mock.timers.tick(60000);
  assert.equal(configs.length, reads + 1, 'read again in the poll round');
  flush();
  shellyPress(z, 'q1');
  flush();
  assert.deepEqual(shellyResult(z, 'q1'), { id: 'q1', ok: true });
  t.mock.timers.tick(60000);
  assert.equal(configs.length, reads + 1, 'read and safe: not polled');
  // The hub's broker goes and comes back; the Shelly's config_changed meanwhile never reached it.
  s.configure('switch', { auto_off: false });
  lose(); // its notice
  z.z2mPublished('zigbee2mqtt/bridge/state', 'online');
  t.mock.timers.tick(2001); // the quiet window after a reconnect
  shellyPress(z, 'q2');
  assert.deepEqual(shellyResult(z, 'q2'), { id: 'q2', why: 'shelly_unchecked' });
  flush();
  t.mock.timers.tick(5000);
  shellyPress(z, 'q3');
  assert.deepEqual(shellyResult(z, 'q3'), { id: 'q3', why: 'shelly_auto_off' });
});

// ---------- kind shelly: nothing else may switch it or reach it (#14) ----------

/** Each item of the hardening recheck: how it drifts on the Shelly, how it is put right by hand, whether it is drifted, the reason a press answers. */
const HARDENING = [
  ['cloud', (s) => s.configure('cloud', { enable: true }), (s) => s.configure('cloud', { enable: false }), (s) => s.config('cloud').enable, 'shelly_cloud'],
  ['ble', (s) => s.configure('ble', { rpc: { enable: true } }), (s) => s.configure('ble', { rpc: { enable: false } }), (s) => s.config('ble').rpc.enable, 'shelly_ble'],
  ['matter', (s) => s.configure('matter', { enable: true }), (s) => s.configure('matter', { enable: false }), (s) => s.config('matter').enable, 'shelly_matter'],
  ['mqtt', (s) => s.configure('mqtt', { enable_control: true }), (s) => s.configure('mqtt', { enable_control: false }), (s) => s.config('mqtt').enable_control, 'shelly_mqtt_control'],
  ['scripts', (s) => s.scripts.push({ id: 1, name: 'open', enable: false, running: false }), (s) => s.scripts.splice(0), (s) => s.scripts.length > 0, 'shelly_scripts'],
  ['schedules', (s) => s.schedules.jobs.push({ id: 1, enable: true, timespec: '0 0 7 * * *', calls: [{ method: 'Switch.Set', params: { id: 0, on: true } }] }), (s) => s.schedules.jobs.splice(0), (s) => s.schedules.jobs.length > 0, 'shelly_schedules'],
  ['webhooks', (s) => s.webhooks.hooks.push({ id: 1, cid: 0, enable: true, event: 'input.toggle_on', name: 'x', urls: ['http://x'] }), (s) => s.webhooks.hooks.splice(0), (s) => s.webhooks.hooks.length > 0, 'shelly_webhooks'],
];
/** What the Engine sent the Shelly that only reads. */
const SHELLY_READ_ONLY = new Set(['Switch.GetConfig', 'Input.GetStatus', 'Switch.GetStatus', ...SHELLY_READS]);
const rpcMethods = (z) => z.all(`zg/${SHELLY}/rpc`).map((p) => JSON.parse(p.payload).method);

test('shelly hardening: read at every start with its switch config (QoS 0, not retained, no params); a clean Shelly stays in service', async (t) => {
  mocked(t);
  const { z, reads, flush } = await shellyFromFile(t);
  assert.deepEqual(reads.map((f) => f.payload.method), SHELLY_READS);
  for (const f of reads) {
    assert.equal(f.topic, `zg/${SHELLY}/rpc`);
    assert.equal(f.qos, 0);
    assert.equal(f.retain, false);
    assert.deepEqual({ ...f.payload, id: undefined }, { id: undefined, src: 'zigdash/gate/shelly', method: f.payload.method });
  }
  shellyPress(z, 'h1');
  flush();
  assert.deepEqual(shellyResult(z, 'h1'), { id: 'h1', ok: true });
  t.mock.timers.tick(60000);
  assert.equal(reads.length, SHELLY_READS.length, 'read and clean: not polled');
  await z.engine.stop();
  t.mock.timers.tick(5000);
  await z.engine.start();
  t.mock.timers.tick(2001);
  assert.deepEqual(reads.map((f) => f.payload.method), [...SHELLY_READS, ...SHELLY_READS], 'read again at the next start');
  shellyPress(z, 'h2');
  flush();
  assert.deepEqual(shellyResult(z, 'h2'), { id: 'h2', ok: true });
});

test('shelly hardening: each item drifted on its own takes the gate out of service with its reason; never put right by the Engine; put right by hand it presses again', async (t) => {
  mocked(t);
  for (const [what, drift, fix, drifted, why] of HARDENING) {
    const { z, s, sent, flush } = await shellyFromFile(t, { harden: drift });
    shellyPress(z, 'd1'); // a hold: no sensor check, still refused
    assert.deepEqual(shellyResult(z, 'd1'), { id: 'd1', why }, what);
    shellyPress(z, 'd2', { expect: 'closed' });
    assert.deepEqual(shellyResult(z, 'd2'), { id: 'd2', why }, what);
    assert.equal(sent.length, 0, `${what}: never pressed`);
    assert.equal(s.output, false);
    assert.deepEqual(rpcMethods(z).filter((m) => !SHELLY_READ_ONLY.has(m)), [], `${what}: only read`);
    assert.ok(z.logs.some((m) => m.includes(`out of service (${why})`)), what);
    assert.equal(drifted(s), true, `${what}: left as it is`);
    // Put right in the Shelly app: read again on its config_changed, or (a
    // list, which says none) on the next refused press; the one after goes.
    fix(s);
    flush();
    shellyPress(z, 'd3');
    flush();
    t.mock.timers.tick(5000);
    shellyPress(z, 'd4');
    flush();
    assert.deepEqual(shellyResult(z, 'd4'), { id: 'd4', ok: true }, `${what}: back in service`);
    assert.ok(z.logs.some((m) => m.includes('Gate: back in service')), what);
    await z.engine.stop();
  }
});

test('shelly hardening: several drifts report the first (its switch, then cloud, BLE, Matter, MQTT, scripts, schedules, webhooks)', async (t) => {
  mocked(t);
  const all = (s) => HARDENING.forEach(([, drift]) => drift(s));
  let { z } = await shellyFromFile(t, { drift: { in_mode: 'follow' }, harden: all });
  shellyPress(z, 'f1');
  assert.deepEqual(shellyResult(z, 'f1'), { id: 'f1', why: 'shelly_in_mode' });
  await z.engine.stop();
  const drift = (...whats) => (s) => whats.forEach((what) => HARDENING.find(([w]) => w === what)[1](s));
  ({ z } = await shellyFromFile(t, { harden: drift('webhooks', 'scripts', 'matter') }));
  shellyPress(z, 'f2');
  assert.deepEqual(shellyResult(z, 'f2'), { id: 'f2', why: 'shelly_matter' });
});

test('shelly hardening: a refused or unreadable read keeps it unchecked; one reply missing keeps it unchecked', async (t) => {
  mocked(t);
  const { z, s, sent, flush } = await shellyFromFile(t, { hold: true });
  // This Shelly has no Matter (an older firmware): No handler.
  const deliver = s.mqttIn;
  s.mqttIn = (topic, message) => {
    const f = JSON.parse(message);
    if (f.method !== 'Matter.GetConfig') return deliver(topic, message);
    return z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: f.id, src: SHELLY, dst: f.src, error: { code: 404, message: 'No handler for Matter.GetConfig' } }));
  };
  z.mqttIn(`zg/${SHELLY}/online`, 'false');
  z.mqttIn(`zg/${SHELLY}/online`, 'true'); // read again, through the refusing Shelly
  flush();
  t.mock.timers.tick(5000);
  shellyPress(z, 'e1');
  assert.deepEqual(shellyResult(z, 'e1'), { id: 'e1', why: 'shelly_unchecked' });
  assert.ok(z.logs.some((m) => m.includes('Matter.GetConfig refused (404 No handler for Matter.GetConfig)')));
  // An answer that is no config counts as unchecked too.
  s.mqttIn = (topic, message) => {
    const f = JSON.parse(message);
    if (f.method !== 'Webhook.List') return deliver(topic, message);
    return z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: f.id, src: SHELLY, dst: f.src, result: { rev: 0 } }));
  };
  flush();
  shellyPress(z, 'e2');
  flush();
  shellyPress(z, 'e3');
  assert.deepEqual(shellyResult(z, 'e3'), { id: 'e3', why: 'shelly_unchecked' });
  // Every reply but one: still unchecked.
  s.mqttIn = (topic, message) => (JSON.parse(message).method === 'Schedule.List' ? undefined : deliver(topic, message));
  z.mqttIn(`zg/${SHELLY}/online`, 'false');
  z.mqttIn(`zg/${SHELLY}/online`, 'true');
  flush();
  shellyPress(z, 'e4');
  assert.deepEqual(shellyResult(z, 'e4'), { id: 'e4', why: 'shelly_unchecked' });
  assert.equal(sent.length, 0);
  s.mqttIn = deliver;
  shellyPress(z, 'e5');
  flush();
  shellyPress(z, 'e6');
  flush();
  assert.deepEqual(shellyResult(z, 'e6'), { id: 'e6', ok: true });
});

test('shelly hardening: a cloud, BLE, Matter or MQTT config_changed while running is caught; never written back', async (t) => {
  mocked(t);
  for (const [what, drift, fix, drifted, why] of HARDENING.slice(0, 4)) {
    const { z, s, sent, flush } = await shellyFromFile(t, { hold: true });
    flush();
    shellyPress(z, 'c1');
    flush();
    assert.deepEqual(shellyResult(z, 'c1'), { id: 'c1', ok: true }, what);
    t.mock.timers.tick(5000);
    const pressed = sent.length;
    drift(s);
    flush(); // its config_changed: read again
    shellyPress(z, 'c2');
    assert.deepEqual(shellyResult(z, 'c2'), { id: 'c2', why: 'shelly_unchecked' }, `${what}: not before it is read`);
    flush();
    shellyPress(z, 'c3');
    assert.deepEqual(shellyResult(z, 'c3'), { id: 'c3', why }, what);
    assert.equal(sent.length, pressed, `${what}: not pressed`);
    assert.deepEqual(rpcMethods(z).filter((m) => !SHELLY_READ_ONLY.has(m) && m !== 'Switch.Set'), [], `${what}: only read`);
    assert.equal(drifted(s), true, `${what}: left as it is`);
    fix(s);
    await z.engine.stop();
  }
});

test('shelly sensor: a mark\'s, a file\'s or a copy\'s sensor ieee and property become its own input:0; only a boolean closedValue is kept', async (t) => {
  const z = await ready(t);
  shellyOnBroker(t, z);
  const mark = async (id, sensor) => {
    await z.ask(`zigdash/gate/${SHELLY}/mark`, { id, from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor, pressSeconds: 1 } });
    assert.deepEqual(z.answer(`zigdash/gate/${SHELLY}/result`), { id, ok: true });
  };
  await mark('n1', { ieee: '0xdoor', property: 'contact', closedValue: false });
  assert.deepEqual(z.copy(SHELLY).sensor, { ieee: SHELLY, property: 'input:0', closedValue: false });
  assert.deepEqual(z.file().gates[SHELLY].sensor, { ieee: SHELLY, property: 'input:0', closedValue: false });
  await mark('n2', { closedValue: true });
  assert.deepEqual(z.copy(SHELLY).sensor, { ieee: SHELLY, property: 'input:0', closedValue: true });
  await mark('n3', { ieee: SHELLY, property: 'input', closedValue: 'OFF' });
  assert.deepEqual(z.copy(SHELLY).sensor, { ieee: SHELLY, property: 'input:0', closedValue: null });
  await mark('n4', null);
  assert.equal(z.copy(SHELLY).sensor, null);
  await z.engine.stop();

  const f = await shellyFromFile(t, { sensor: { ieee: '0xdoor', property: 'contact', closedValue: true } });
  assert.deepEqual(f.z.copy(SHELLY).sensor, { ieee: SHELLY, property: 'input:0', closedValue: true }, 'from the file');
  await f.z.engine.stop();

  const retained = { [`zigdash/gates/${SHELLY}`]: JSON.stringify({ v: 1, rev: 3, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: { ieee: '0xdoor', property: 'contact', closedValue: false }, pressSeconds: 1 }) };
  const a = fakeZ2m(t, { retained });
  await a.engine.start();
  t.mock.timers.tick(5001);
  assert.deepEqual(a.copy(SHELLY).sensor, { ieee: SHELLY, property: 'input:0', closedValue: false }, 'adopted');
  // A Zigbee relay gate's sensor is left as it was.
  await a.ask('zigdash/gate/0xgate/mark', { id: 'n5', from: 'p1', gate: { input: 'step', kind: 'relay', sensor: SENSOR, pressSeconds: 1 } });
  assert.deepEqual(a.copy('0xgate').sensor, SENSOR);
});

test('shelly hardening: a reply to a read sent before a press length write, or before a restart, does not count', async (t) => {
  const z = await ready(t);
  const b = shellyOnBroker(t, z);
  // One request of each kind below is kept from the Shelly: its reply is made up and sent late.
  const kept = [];
  const deliver = b.s.mqttIn;
  let keep = null;
  b.s.mqttIn = (topic, message) => {
    const f = JSON.parse(message);
    if (f.method === keep) { keep = null; kept.push(f.id); return undefined; }
    return deliver(topic, message);
  };
  keep = 'Cloud.GetConfig';
  await shellyMark(z, 'w1', 2); // a new length: read, auto_off_delay written, read again
  assert.equal(setConfigs(b.configs).length, 1);
  b.flush();
  shellyPress(z, 'w2');
  b.flush();
  assert.deepEqual(shellyResult(z, 'w2'), { id: 'w2', ok: true }, 'the reads after the write decide');
  // The first batch's Cloud.GetConfig answered now, saying "on": sent before the write, it no longer counts.
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: kept[0], src: SHELLY, dst: 'zigdash/gate/shelly', result: { enable: true } }));
  t.mock.timers.tick(5000);
  shellyPress(z, 'w3');
  b.flush();
  assert.deepEqual(shellyResult(z, 'w3'), { id: 'w3', ok: true });

  // A Script.List sent just before a stop, answered after the next start's reads.
  keep = 'Script.List';
  z.engine.gatesShellyAsk(SHELLY, 'Script.List');
  await z.engine.stop();
  t.mock.timers.tick(5000);
  await z.engine.start();
  t.mock.timers.tick(2001);
  b.flush();
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: kept[1], src: SHELLY, dst: 'zigdash/gate/shelly', result: { scripts: [{ id: 1, name: 'open', enable: false, running: false }] } }));
  shellyPress(z, 'w4');
  b.flush();
  assert.deepEqual(shellyResult(z, 'w4'), { id: 'w4', ok: true }, 'from before the start: no longer counts');
});

// ----- a Shelly gate's /state: what the app can't see in Zigbee2MQTT's device list -----

const SHELLY_STATE = `zigdash/gate/${SHELLY}/state`;
/** Every /state the Engine published at home, as [output, input, online]. */
const shellyStates = (z) => z.all(SHELLY_STATE).map((p) => { const j = JSON.parse(p.payload); return [j.output, j.input, j.online]; });

test('contract: a Shelly gate\'s /state topic and fields are the ones the app reads', async (t) => {
  const { z } = await withShelly(t);
  assert.equal(CONTRACT.topics.state.replace('<ieee>', SHELLY), SHELLY_STATE);
  assert.deepEqual(Object.keys(JSON.parse(z.at(SHELLY_STATE))).sort(), CONTRACT.fields.state.slice().sort());
});

test('shelly state: published retained on every output, input and online change, mirrored to the relay; cleared when unmarked', async (t) => {
  const z = await ready(t);
  const { up, relay } = withRelay(z);
  const b = shellyOnBroker(t, z);
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'm1', from: 'p1', gate: { input: 'step', kind: 'shelly', name: 'Gate', sensor: null, pressSeconds: 1 } });
  assert.deepEqual(JSON.parse(z.at(SHELLY_STATE)), { v: 1, output: null, input: null, online: null, at: Date.now() }, 'nothing heard yet');
  t.mock.timers.tick(1000);
  assert.deepEqual(b.outputs.map((f) => ({ ...f.payload, id: undefined, qos: f.qos, retain: f.retain })),
    [{ id: undefined, src: 'zigdash/gate/shelly', method: 'Switch.GetStatus', params: { id: 0 }, qos: 0, retain: false }], 'its output asked with its input');
  b.flush(); // its Input.GetStatus reply (closed), then its Switch.GetStatus reply (off): no press needed to know it
  assert.deepEqual(JSON.parse(z.at(SHELLY_STATE)), { v: 1, output: false, input: false, online: null, at: Date.now() });
  z.mqttIn(`zg/${SHELLY}/online`, 'true');
  b.flush();
  t.mock.timers.tick(3000);
  shellyPress(z, 'p1');
  b.flush(); // its answer and NotifyStatus output true
  t.mock.timers.tick(1000);
  b.flush(); // toggle_after: output false
  b.s.setInput(true);
  b.flush();
  b.s.goOffline();
  b.flush();
  assert.deepEqual(shellyStates(z), [
    [null, null, null], [null, false, null], [false, false, null], [false, false, true], [true, false, true], [false, false, true], [false, true, true], [false, true, false],
  ]);
  // Each change went up to the relay too, retained, as at home.
  b.s.goOnline();
  b.flush();
  const away = up(SHELLY_STATE);
  assert.deepEqual(away.map((m) => m.payload), z.all(SHELLY_STATE).map((p) => p.payload));
  assert.ok(away.every((m) => m.retain));
  // Unchanged: its poll replies say the same input again; the 30 s passes
  // republish it at home (a broker that restarted lost it), never to the relay.
  const last = z.at(SHELLY_STATE);
  t.mock.timers.tick(60000);
  b.flush();
  assert.ok(z.all(SHELLY_STATE).length > away.length);
  assert.equal(z.at(SHELLY_STATE), last);
  assert.equal(up(SHELLY_STATE).length, away.length);
  relay.emit('close');
  relay.emit('connect');
  assert.equal(up(SHELLY_STATE).at(-1).payload, last, 'a relay reconnect sends it again');
  // One notice with both its output and its input: one /state.
  const one = z.all(SHELLY_STATE).length;
  z.mqttIn(`zg/${SHELLY}/events/rpc`, JSON.stringify({ src: SHELLY, method: 'NotifyStatus', params: { 'switch:0': { id: 0, output: true }, 'input:0': { id: 0, state: false } } }));
  assert.equal(z.all(SHELLY_STATE).length, one + 1);
  assert.deepEqual(shellyStates(z).at(-1), [true, false, true]);
  // A reply it was never asked for changes nothing.
  z.mqttIn(SHELLY_ANSWERS, JSON.stringify({ id: 99999, src: SHELLY, dst: 'zigdash/gate/shelly', result: { id: 0, output: false } }));
  assert.equal(z.all(SHELLY_STATE).length, one + 1);
  assert.ok(z.all(SHELLY_STATE).every((p) => p.retain && p.receive), 'retained, skipReceive off');
  assert.ok(z.all(`zg/${SHELLY}/rpc`).every((p) => !p.retain));
  // No longer a gate: cleared at home and away.
  await z.ask(`zigdash/gate/${SHELLY}/mark`, { id: 'm2', removed: true });
  assert.equal(z.at(SHELLY_STATE), '');
  assert.ok(!z.broker.has(SHELLY_STATE));
  assert.equal(up(SHELLY_STATE).at(-1).payload, '');
  assert.ok(!z.engine.mirrored.has(SHELLY_STATE));
  b.s.setInput(false);
  b.flush();
  t.mock.timers.tick(30000);
  assert.equal(z.at(SHELLY_STATE), '', 'not published again');
});

test('shelly state: its own echo, a forged /state at home or sealed from away change nothing; the 30 s pass puts it back', async (t) => {
  const { z, s, flush } = await withShellySensor(t);
  flush();
  s.setInput(true);
  flush();
  const ours = z.at(SHELLY_STATE);
  const n = z.all(SHELLY_STATE).length;
  const { down } = withRelay(z);
  z.flush(); // our own copies, heard back
  t.mock.timers.tick(1000);
  z.mqttIn(SHELLY_STATE, JSON.stringify({ v: 1, output: false, input: false, online: true, at: Date.now() }));
  down({ topic: SHELLY_STATE, payload: { v: 1, output: false, input: false, online: true, at: Date.now() } });
  z.mqttIn(SHELLY_STATE, '');
  assert.equal(z.all(SHELLY_STATE).length, n, 'not answered');
  assert.equal(z.engine.gates.sensors.get(`${SHELLY}|input:0`), true, 'still open');
  assert.deepEqual(closedPress(z, 'f1'), { id: 'f1', why: 'may_be_open' });
  assert.deepEqual(z.injected, []);
  t.mock.timers.tick(30000);
  assert.equal(z.at(SHELLY_STATE), ours, 'the full pass republishes ours, unchanged');
});

test('shelly state: a gate from the file has its /state at start; a Zigbee gate has none', async (t) => {
  mocked(t);
  const shelly = { rev: 3, ieee: SHELLY, name: 'Gate', input: 'step', kind: 'shelly', sensor: null, pressSeconds: 1, by: 'p1', at: '2026-01-01T00:00:00.000Z' };
  const z = fakeZ2m(t, { file: { ...EMPTY, gates: { [SHELLY]: shelly, '0xgate': gateRow('0xgate', 'Gate') } } });
  await z.engine.start();
  assert.deepEqual(JSON.parse(z.at(SHELLY_STATE)), { v: 1, output: null, input: null, online: null, at: Date.now() }, 'nothing heard since the start');
  t.mock.timers.tick(1000);
  z.mqttIn(`zg/${SHELLY}/online`, 'true'); // its retained online, at subscribe
  assert.deepEqual(JSON.parse(z.at(SHELLY_STATE)), { v: 1, output: null, input: null, online: true, at: Date.now() });
  assert.deepEqual(z.published.filter((p) => /^zigdash\/gate\/[^/]+\/state$/.test(p.topic)).map((p) => p.topic).filter((x, i, a) => a.indexOf(x) === i), [SHELLY_STATE]);
});
