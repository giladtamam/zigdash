'use strict';
// ZigGate people, P1–P3: the svc channel, the service press, the notices (hub/src/people.js,
// docs/design/ziggate-features.md §4.1–§4.4, §10).
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { EventEmitter } = require('events');

process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-people-'));
const Engine = require('../zigdash-engine.js');
const H = Engine.helpers;
const P = Engine.people;
const G = Engine.gates;

const T0 = Date.UTC(2026, 11, 4, 12, 0, 0);
const homeKey = crypto.randomBytes(32);
const remoteCfg = { url: 'mqtts://relay.example:8883', homeId: 'h1', username: 'hub-h1', password: 'pw', key: homeKey.toString('base64') };
const AT = '2026-12-04T12:00:00.000Z';
const SENSOR = { ieee: '0xdoor', property: 'contact', closedValue: true };
const gateRow = (ieee, name, over = {}) => ({ rev: 1, ieee, name, input: 'step', kind: 'relay', sensor: null, pressSeconds: 1, by: null, at: AT, ...over });

/** A Zigbee2MQTT stand-in with just what the Engine needs here; [dir] keeps the data folder across a restart. */
/** [noFile]: no gates file is written when there is none (the no-file settle). */
function fakeZ2m(t, { gates = {}, dir, noFile = false } = {}) {
  dir = dir || fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-people-'));
  process.env.ZIGBEE2MQTT_DATA = dir;
  if (!noFile && !fs.existsSync(path.join(dir, G.GATES_FILE))) {
    fs.writeFileSync(path.join(dir, G.GATES_FILE), JSON.stringify({ v: 1, gates, removed: {}, pin: null }));
  }
  const listeners = { mqtt: [], entity: [], published: [] };
  const published = [];
  const subscribed = [];
  const logs = [];
  const device = (ieee, name, extra = {}) => ({ name, ieeeAddr: ieee, isDevice: () => true, isGroup: () => false, ...extra });
  const devices = {
    '0xgate': device('0xgate', 'Gate'),
    '0xside': device('0xside', 'Side gate'),
    '0xdoor': device('0xdoor', 'Gate sensor', { zh: {}, definition: { model: 'SNZB-04' } }),
  };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
  };
  const mqtt = {
    publish: (topic, payload, options) => {
      published.push({ topic: `${options.baseTopic}/${topic}`, payload: String(payload), retain: !!options.clientOptions.retain });
      return Promise.resolve();
    },
    subscribe: (filter) => { subscribed.push(filter); return Promise.resolve(); },
    unsubscribe: () => Promise.resolve(),
    onMessage: () => {},
  };
  const zigbee = {
    resolveEntity: (k) => (k && typeof k === 'object' ? devices[k.ieeeAddr] : undefined) || devices[k] || Object.values(devices).find((d) => d.name === k),
    groupsIterator: () => [],
  };
  const settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt' } }) };
  const logger = { info: (m) => logs.push(m), warning: (m) => logs.push(m), error: (m) => logs.push(m), debug: (m) => logs.push(m) };
  const engine = new Engine(zigbee, mqtt, { get: () => undefined }, null, eventBus, null, null, null, settings, logger);
  t.after(() => engine.stop());
  const all = (topic) => published.filter((p) => p.topic === topic);
  return {
    engine, published, subscribed, logs, dir, devices,
    mqttIn: (topic, message) => listeners.mqtt.forEach((cb) => cb({ topic, message })),
    device: (ieee, payload) => listeners.entity.forEach((cb) => cb({ entity: devices[ieee], message: payload, payload })),
    at: (topic) => { const m = all(topic).at(-1); return m && m.payload; },
    all,
  };
}

function fakeRelay() {
  const client = new EventEmitter();
  client.published = [];
  client.subscribed = [];
  client.publish = (topic, payload, opts) => client.published.push({ topic, payload, opts });
  client.subscribe = (topic, opts) => client.subscribed.push({ topic, opts });
  client.unsubscribe = (topic) => { client.unsubscribed = [...(client.unsubscribed || []), topic]; };
  client.end = () => { client.ended = true; };
  return client;
}

/** A started Engine with remote on and connected, past the gates' quiet window. */
async function ready(t, opts = {}) {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: T0 });
  const z = fakeZ2m(t, opts);
  const relay = fakeRelay();
  z.engine.mqttConnect = () => relay;
  await z.engine.start();
  t.mock.timers.tick(2001);
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('connect');
  return { z, relay };
}

// The verifier's side: a service key pair and its signed messages.
const service = crypto.generateKeyPairSync('ed25519');
const servicePub = service.publicKey.export({ format: 'der', type: 'spki' }).subarray(P.PEOPLE_SPKI.length).toString('base64url');
const stranger = crypto.generateKeyPairSync('ed25519');
let nonces = 0;
const nonce = () => `nonce-${String(++nonces).padStart(10, '0')}`;
const down = (t, b = {}, over = {}, key = service.privateKey) =>
  P.peopleSign(key, { v: 1, t, at: Date.now(), n: nonce(), b, ...over });

/** zigdash/people/set as a phone sends it: base64 of a seal with the Home key (Zigbee2MQTT hands the Engine text). */
const setMsg = (obj, key = homeKey) => H.seal(key, obj).toString('base64');
let lastSet = 0;
/** A fresh `at` for each set: sets need a newer `at` than the last applied (within this test's clock). */
const setAt = () => {
  const now = Date.now();
  lastSet = lastSet >= now && lastSet - now < 1000 ? lastSet + 1 : now;
  return lastSet;
};
/** People on, at home. */
function turnOn(z, over = {}) {
  z.mqttIn('zigdash/people/set', setMsg({ servicePub, at: setAt(), dir: 'c', ...over }));
}
function turnOff(z, over = {}) {
  z.mqttIn('zigdash/people/set', setMsg({ off: true, at: setAt(), dir: 'c', ...over }));
}

/** What went up on svc/s, opened with the Engine's published key (null for a bad signature). */
function ups(z, relay) {
  const st = JSON.parse(z.at('zigdash/people/state'));
  return relay.published.filter((p) => p.topic === 'homes/h1/svc/s').map((p) => ({ ...P.peopleOpen(st.enginePub, p.payload), opts: p.opts }));
}

const send = (relay, payload, packet = { retain: false }) => relay.emit('message', 'homes/h1/svc/c', Buffer.from(payload), packet);

test('off by default: the state says so, nothing is subscribed on the relay, svc messages get no answer', async (t) => {
  const { z, relay } = await ready(t);
  assert.deepEqual(JSON.parse(z.at('zigdash/people/state')), { v: 1, on: false });
  assert.equal(relay.subscribed.some((s) => s.topic === 'homes/h1/svc/c'), false);
  send(relay, down('ping'));
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
});

test('turned on at home: files kept (mode 600), the Engine key published, svc/c subscribed', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const st = JSON.parse(z.at('zigdash/people/state'));
  assert.equal(st.on, true);
  assert.match(st.enginePub, /^[A-Za-z0-9_-]{43}$/);
  assert.equal(z.all('zigdash/people/state').at(-1).retain, true);
  const file = path.join(z.dir, P.PEOPLE_FILE);
  const keyFile = path.join(z.dir, P.PEOPLE_KEY_FILE);
  const kept = JSON.parse(fs.readFileSync(file, 'utf8'));
  assert.deepEqual({ ...kept, at: typeof kept.at }, { v: 1, on: true, servicePub, at: 'number', home: P.peopleHomeHash(homeKey), settingsAt: 0, caps: { hour: 12, day: 60 }, autoClose: {}, presses: {} });
  // The Engine's key also sealed with the Home key, for the phone to trust.
  assert.equal(H.unseal(homeKey, Buffer.from(st.sealed, 'base64')).enginePub, st.enginePub);
  assert.equal(fs.statSync(file).mode & 0o777, 0o600);
  assert.equal(fs.statSync(keyFile).mode & 0o777, 0o600);
  assert.equal(JSON.parse(fs.readFileSync(keyFile, 'utf8')).pub, st.enginePub);
  assert.ok(relay.subscribed.some((s) => s.topic === 'homes/h1/svc/c'));
});

test('People on is refused unsealed, with another key, too old, from the hub side, with a bad key, or without remote', async (t) => {
  const { z } = await ready(t);
  z.mqttIn('zigdash/people/set', JSON.stringify({ servicePub, at: Date.now(), dir: 'c' }));
  z.mqttIn('zigdash/people/set', setMsg({ servicePub, at: Date.now(), dir: 'c' }, crypto.randomBytes(32)));
  z.mqttIn('zigdash/people/set', H.seal(homeKey, { servicePub, at: Date.now(), dir: 'c' })); // raw bytes, not base64
  turnOn(z, { at: Date.now() - 6 * 60000 });
  turnOn(z, { dir: 's' });
  turnOn(z, { servicePub: 'short' });
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
  assert.equal(fs.existsSync(path.join(z.dir, P.PEOPLE_FILE)), false);

  const z2 = fakeZ2m(t);
  await z2.engine.start();
  turnOn(z2);
  assert.equal(JSON.parse(z2.at('zigdash/people/state')).on, false);
});

test('People on never comes through the relay: a sealed command for zigdash/people/set is not applied', async (t) => {
  const { z, relay } = await ready(t);
  relay.emit('message', 'homes/h1/c', H.seal(homeKey, { topic: 'zigdash/people/set', payload: setMsg({ servicePub, at: Date.now(), dir: 'c' }), at: Date.now(), dir: 'c' }));
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
});

test('ping: a pong signed with the Engine key, with the hub clock and the gates People may take', async (t) => {
  const gates = {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xside': gateRow('0xside', 'Side gate'),
  };
  const { z, relay } = await ready(t, { gates });
  turnOn(z);
  const ping = down('ping');
  send(relay, ping);
  const [pong] = ups(z, relay);
  assert.equal(pong.t, 'pong');
  assert.equal(pong.b.re, JSON.parse(Buffer.from(JSON.parse(ping).m, 'base64url')).n);
  assert.equal(pong.b.hub, Date.now());
  assert.deepEqual(pong.b.gates, [
    { key: '0xgate', name: 'Gate', input: 'step', autoClose: false, people: false }, // a sensor, auto-close not confirmed yet
    { key: '0xside', name: 'Side gate', input: 'step', autoClose: false, people: false },
  ]);
  assert.deepEqual(pong.opts, { qos: 1, retain: false });
  // A second ping within a second gets no answer.
  send(relay, down('ping'));
  assert.equal(ups(z, relay).length, 1);
});

test('dropped without an answer: another key, a changed message, an unknown type, retained, old, ahead, replayed, a bad nonce, too big, junk', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const before = z.engine.people.dropped;
  send(relay, down('ping', {}, {}, stranger.privateKey));
  const good = JSON.parse(down('ping'));
  send(relay, JSON.stringify({ m: Buffer.from(JSON.stringify({ v: 1, t: 'ping', at: Date.now(), n: nonce(), b: { x: 1 } })).toString('base64url'), s: good.s }));
  send(relay, down('open'));
  send(relay, down('pong'));
  send(relay, down('ping', {}, { v: 2 }));
  send(relay, down('ping'), { retain: true });
  send(relay, down('ping', {}, { at: Date.now() - 11 * 60000 }));
  send(relay, down('ping', {}, { at: Date.now() + 11 * 60000 }));
  send(relay, down('ping', {}, { n: 'short' }));
  send(relay, down('ping', {}, { n: 'x'.repeat(65) }));
  send(relay, down('ping', { pad: 'x'.repeat(5000) }));
  send(relay, 'not json');
  send(relay, '');
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
  assert.equal(z.engine.people.dropped - before, 13);

  const replay = down('ping');
  send(relay, replay);
  t.mock.timers.tick(5000);
  send(relay, replay);
  assert.equal(ups(z, relay).length, 1);
});

test('a nonce is remembered 20 minutes: after that the 10-minute age check still refuses the message', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const old = down('ping');
  send(relay, old);
  t.mock.timers.tick(21 * 60000);
  send(relay, old);
  assert.equal(ups(z, relay).length, 1);
});

test('state?: open, closed or unknown from the gate sensor; an unknown gate says so', async (t) => {
  // Both People may take: a sensor with auto-close confirmed, and an OPEN input.
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }), '0xside': gateRow('0xside', 'Side gate', { input: 'open' }) } });
  turnOn(z);
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  z.engine.people.lastPressAt = Date.now(); // inside the free window: no limits here
  const ask = (gate) => { send(relay, down('state?', { gate })); return ups(z, relay).at(-1).b; };
  assert.equal(ask('0xgate').state, 'unknown'); // never heard
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  z.device('0xdoor', { contact: true });
  assert.equal(ask('0xgate').state, 'closed');
  z.device('0xdoor', { contact: false });
  assert.equal(ask('0xgate').state, 'open');
  assert.equal(ask('0xside').state, 'unknown'); // no sensor
  assert.equal(ask('0xnone').unknownGate, true);
});

test('state? limits: free for 60 s after an accepted press, otherwise one per 10 s and 50 a day, then unavailable', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) } });
  turnOn(z);
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  const ask = () => { send(relay, down('state?', { gate: '0xgate' })); return ups(z, relay).at(-1).b; };
  const p = z.engine.people;

  p.lastPressAt = Date.now();
  for (let i = 0; i < 5; i++) assert.equal(ask().state, 'unknown');
  assert.equal(p.stateLog.length, 0); // free answers aren't counted

  t.mock.timers.tick(61000);
  assert.equal(ask().state, 'unknown');
  assert.equal(ask().unavailable, true); // within 10 s of the last limited one
  t.mock.timers.tick(10000);
  assert.equal(ask().state, 'unknown');
  assert.equal(p.stateLog.length, 2);

  for (let i = 0; i < 48; i++) { t.mock.timers.tick(10000); assert.equal(ask().state, 'unknown'); }
  assert.equal(p.stateLog.length, 50);
  t.mock.timers.tick(10000);
  assert.equal(ask().unavailable, true);
  t.mock.timers.tick(24 * 3600000);
  assert.equal(ask().state, 'unknown');
});

test('notice: only an ownership move with fixed fields is taken; free text and extra fields are refused', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective, text: 'Call us at …' }));
  send(relay, down('notice', { kind: 'message', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: 'call 0500000000 now', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+972500000001', effective })); // a whole number
  send(relay, down('notice', { kind: 'owner_move', masked: ['+97250****234'], effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective: 'tomorrow' }));
  assert.deepEqual(z.engine.people.notices.map(({ at, ...n }) => n), [{ kind: 'owner_move', masked: '+97250****234', effective }]);
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
});

test('notice: a masked email is taken; a whole address or a half-masked one never is', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const effective = Date.now() + 48 * 3600000;
  for (const masked of ['noa@gmail.com', 'n***@gmail.com', 'noa@g***.com', 'n***@g***.co.il', 'N***@G***.COM', 'no***@g***.com', 'n***@g***.']) {
    send(relay, down('notice', { kind: 'owner_move', masked, effective }));
  }
  assert.deepEqual(z.engine.people.notices, [], 'none taken');
  send(relay, down('notice', { kind: 'owner_move', masked: 'n***@g***.com', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '****@****.il', effective: effective + 1 }));
  assert.deepEqual(z.engine.people.notices.map(({ at, ...n }) => n),
    [{ kind: 'owner_move', masked: 'n***@g***.com', effective }, { kind: 'owner_move', masked: '****@****.il', effective: effective + 1 }]);
});

/** A setting at home: zigdash/people/set sealed, with a fresh `at`. */
const setting = (z, obj) => z.mqttIn('zigdash/people/set', setMsg({ ...obj, at: setAt(), dir: 'c' }));
/** A sealed command from a full-home phone away, through the relay. */
const away = (relay, payload) => relay.emit('message', 'homes/h1/c', H.seal(homeKey, { topic: 'zigdash/people/set', payload, at: setAt(), dir: 'c' }));
const nonceOf = (signed) => JSON.parse(Buffer.from(JSON.parse(signed).m, 'base64url')).n;

/** A People-ready Engine: a step-by-step gate with a sensor, auto-close confirmed, the sensor closed and fresh. */
async function peopleReady(t, gates) {
  const r = await ready(t, { gates: gates || { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) } });
  turnOn(r.z);
  setting(r.z, { autoClose: { gate: '0xgate', on: true } });
  r.z.devices['0xdoor'].zh.lastSeen = Date.now();
  r.z.device('0xdoor', { contact: true });
  r.press = (b = {}) => {
    const m = down('press', { gate: '0xgate', id: `p${nonces}`, at: Date.now(), person: 'dana1', name: 'Dana', ...b });
    send(r.relay, m);
    return nonceOf(m);
  };
  r.result = () => ups(r.z, r.relay).filter((u) => u.t === 'result').at(-1).b;
  return r;
}

test('a service press on a closed gate: pressed through the gate path, answered ok with the hub time, logged via People', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const re = press({ id: 'a1' });
  z.device('0xgate', { state: 'ON' });
  const r = result();
  assert.equal(r.re, re);
  assert.equal(r.id, 'a1');
  assert.equal(r.ok, true);
  assert.equal(r.hub, Date.now());
  assert.equal(z.engine.people.lastPressAt, Date.now());
  const row = z.engine.gates.hist.e.at(-1);
  assert.deepEqual([row.h, row.n, row.f, row.a], ['people', 'Dana', 'p_dana1', 1]);
});

test('a People press and a refused People row are marked p in the history, and the mark survives the file', async (t) => {
  const { z, press, result } = await peopleReady(t);
  z.device('0xdoor', { contact: false });
  press();
  assert.equal(result().why, 'may_be_open');
  const refused = z.engine.gates.hist.e.at(-1);
  assert.deepEqual([refused.k, refused.p], ['x', 1]);
  z.device('0xdoor', { contact: true });
  t.mock.timers.tick(30000);
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  const row = z.engine.gates.hist.e.filter((e) => e.k === 'p').at(-1);
  assert.deepEqual([row.k, row.p, row.n], ['p', 1, 'Dana']);
  assert.deepEqual(G.gateEntry(JSON.parse(JSON.stringify(row))), row, 'kept through the file and the broker copy');
  assert.equal('p' in G.gateEntry({ ...row, p: true }), false, 'only p: 1');
  t.mock.timers.tick(60000);
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.deepEqual(z2.engine.gates.hist.e.filter((e) => e.p === 1).map((e) => e.k), ['x', 'p']);
});

test('a phone\'s press never gets p, whatever its body says', async (t) => {
  const { z } = await peopleReady(t);
  z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id: 'own1', at: Date.now(), expect: 'closed', p: 1, people: true, h: 'people' }));
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(60000);
  z.device('0xdoor', { contact: false });
  t.mock.timers.tick(1000);
  z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id: 'own2', at: Date.now(), expect: 'closed', p: 1, people: true, h: 'people' }));
  const rows = z.engine.gates.hist.e.filter((e) => e.k === 'p' || e.k === 'x');
  assert.deepEqual(rows.map((e) => [e.k, e.h]), [['p', 'people'], ['x', 'people']], 'both written, h as the phone said');
  assert.ok(rows.every((e) => !('p' in e)));
});

test('refused: expect other than closed, no id, a gate People may not take, an open or stale sensor, late, busy', async (t) => {
  const { z, relay, press, result } = await peopleReady(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xside': gateRow('0xside', 'Side gate'),
  });
  press({ expect: 'any' });
  assert.equal(result().why, 'refused');
  press({ id: 'bad id!' });
  assert.equal(result().why, 'bad');
  press({ gate: '0xside' }); // step-by-step without a sensor
  assert.equal(result().why, 'not_people');
  setting(z, { autoClose: { gate: '0xgate', on: false } });
  press();
  assert.equal(result().why, 'not_people'); // auto-close withdrawn
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  z.device('0xdoor', { contact: false });
  press();
  assert.equal(result().why, 'may_be_open');
  z.device('0xdoor', { contact: true });
  press({ at: Date.now() - 11000 });
  assert.equal(result().why, 'late');
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  press();
  assert.equal(result().why, 'busy');
  assert.equal(z.engine.people.presses.get('0xgate').length, 1); // refused presses aren't counted
  void relay;
});

test('an OPEN-input gate takes People without a sensor', async (t) => {
  const { z, press, result } = await peopleReady(t, { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
});

test('caps: accepted presses an hour and a day per gate; at the cap "limit", noted for the owner; set at home', async (t) => {
  const { z, press, result } = await peopleReady(t);
  setting(z, { caps: { hour: 2, day: 3 } });
  const ok = () => { press(); z.device('0xgate', { state: 'ON' }); return result(); };
  assert.equal(ok().ok, true);
  t.mock.timers.tick(61000);
  assert.equal(ok().ok, true);
  t.mock.timers.tick(61000);
  press();
  assert.equal(result().why, 'limit');
  assert.equal(z.engine.people.capHits.length, 1);
  t.mock.timers.tick(3600000);
  assert.equal(ok().ok, true); // a new hour, the third of the day
  t.mock.timers.tick(61000);
  press();
  assert.equal(result().why, 'limit'); // the day's cap
  t.mock.timers.tick(24 * 3600000);
  z.devices['0xdoor'].zh.lastSeen = Date.now(); // the sensor checked in meanwhile
  assert.equal(ok().ok, true);
});

test('from away only the safe direction: lower caps, withdraw auto-close, off; never raise, confirm or turn on', async (t) => {
  const { z, relay, press, result } = await peopleReady(t);
  away(relay, { caps: { hour: 30, day: 100 } }); // a raise
  assert.deepEqual(z.engine.people.caps, { hour: 12, day: 60 });
  away(relay, { caps: { hour: 1, day: 5 } });
  assert.deepEqual(z.engine.people.caps, { hour: 1, day: 5 });
  setting(z, { autoClose: { gate: '0xgate', on: false } });
  away(relay, { autoClose: { gate: '0xgate', on: true } });
  press();
  assert.equal(result().why, 'not_people');
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  away(relay, { autoClose: { gate: '0xgate', on: false } });
  press();
  assert.equal(result().why, 'not_people');
  away(relay, { servicePub, at: Date.now() });
  away(relay, { off: true });
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
  away(relay, { servicePub });
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
});

test('settings survive a restart', async (t) => {
  const { z } = await peopleReady(t);
  setting(z, { caps: { hour: 3, day: 9 } });
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.deepEqual(z2.engine.people.caps, { hour: 3, day: 9 });
  assert.deepEqual(z2.engine.people.autoClose, { '0xgate': 1 }); // the gate's rev when confirmed
  const st = JSON.parse(z2.at('zigdash/people/state'));
  assert.deepEqual([st.caps, st.autoClose], [{ hour: 3, day: 9 }, ['0xgate']]);
});

test('off at home: the file goes, the state says off, svc messages are dropped; the Engine key stays for next time', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const pub = JSON.parse(z.at('zigdash/people/state')).enginePub;
  turnOff(z);
  assert.deepEqual(JSON.parse(z.at('zigdash/people/state')), { v: 1, on: false });
  assert.equal(JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')).on, false);
  assert.deepEqual(relay.unsubscribed, ['homes/h1/svc/c']);
  send(relay, down('ping'));
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
  turnOn(z);
  assert.equal(JSON.parse(z.at('zigdash/people/state')).enginePub, pub);
});

test('a restart keeps People on and the same Engine key, and subscribes svc/c on connect', async (t) => {
  const { z } = await ready(t);
  turnOn(z);
  const pub = JSON.parse(z.at('zigdash/people/state')).enginePub;
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  relay2.emit('connect');
  const st = JSON.parse(z2.at('zigdash/people/state'));
  assert.deepEqual([st.on, st.enginePub], [true, pub]);
  assert.ok(relay2.subscribed.some((s) => s.topic === 'homes/h1/svc/c'));
});

test('a copied "on" is never replayed after an "off", nor an older one taken; a restart remembers the last', async (t) => {
  const { z } = await ready(t);
  const on = setMsg({ servicePub, at: Date.now(), dir: 'c' });
  z.mqttIn('zigdash/people/set', on);
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, true);
  t.mock.timers.tick(1000);
  turnOff(z);
  z.mqttIn('zigdash/people/set', on); // replayed within the 5 minutes
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  z2.mqttIn('zigdash/people/set', on); // a retained copy after a restart
  assert.equal(JSON.parse(z2.at('zigdash/people/state')).on, false);
});

test('remote off turns People off too, and a later remote on never brings back the old service key', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  z.mqttIn('zigdash/remote/set', JSON.stringify({ off: true }));
  t.mock.timers.tick(5000);
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
  const relay2 = fakeRelay();
  z.engine.mqttConnect = () => relay2;
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay2.emit('connect');
  assert.equal(relay2.subscribed.some((s) => s.topic === 'homes/h1/svc/c'), false);
  assert.ok(relay.ended);
});

test('state? for an unknown gate counts toward the limits too', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const ask = (gate) => { send(relay, down('state?', { gate })); return ups(z, relay).at(-1).b; };
  assert.equal(ask('0xnone').unknownGate, true);
  assert.equal(ask('0xnone').unavailable, true);
  assert.equal(z.engine.people.stateLog.length, 1);
});

test('turned on while the relay is away: svc/c is subscribed on connect, and again on every reconnect', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: T0 });
  const z = fakeZ2m(t);
  const relay = fakeRelay();
  z.engine.mqttConnect = () => relay;
  await z.engine.start();
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  turnOn(z);
  assert.equal(relay.subscribed.some((s) => s.topic === 'homes/h1/svc/c'), false);
  relay.emit('connect');
  assert.equal(relay.subscribed.filter((s) => s.topic === 'homes/h1/svc/c').length, 1);
  relay.emit('close');
  relay.emit('connect');
  assert.equal(relay.subscribed.filter((s) => s.topic === 'homes/h1/svc/c').length, 2);
});

test('an unreadable key file is replaced by a new pair; the key files are mode 600 also when they existed', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-people-'));
  fs.writeFileSync(path.join(dir, P.PEOPLE_KEY_FILE), 'not json', { mode: 0o644 });
  const { z } = await ready(t, { dir });
  turnOn(z);
  const kept = JSON.parse(fs.readFileSync(path.join(dir, P.PEOPLE_KEY_FILE), 'utf8'));
  assert.equal(kept.pub, JSON.parse(z.at('zigdash/people/state')).enginePub);
  assert.equal(fs.statSync(path.join(dir, P.PEOPLE_KEY_FILE)).mode & 0o777, 0o600);
});

test('the nonce memory is bounded: past 5000 the oldest are let go', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  for (let i = 0; i < 5100; i++) { t.mock.timers.tick(50); send(relay, down('notice', { kind: 'owner_move', masked: '+9725****', effective: 1 })); }
  assert.equal(z.engine.people.notices.length, 20);
  assert.ok(z.engine.people.nonces.size <= 5001);
});

test('a flood is cut before any signature check: 40 at once, then 20 a second', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const before = z.engine.people.dropped;
  for (let i = 0; i < 100; i++) send(relay, down('ping', {}, {}, stranger.privateKey));
  assert.equal(z.logs.filter((l) => l.includes('dropped (rate)')).length, 60);
  assert.equal(z.engine.people.dropped - before, 100);
  t.mock.timers.tick(1000);
  send(relay, down('ping'));
  assert.equal(ups(z, relay).length, 1);
});

test('after a restart, a message sent before the Engine started is refused; a press must be under 60 s old', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const captured = down('notice', { kind: 'owner_move', masked: '+9725****', effective: 1 });
  t.mock.timers.tick(30000);
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  relay2.emit('connect');
  send(relay2, captured);
  assert.equal(z2.engine.people.notices.length, 0);
  send(relay2, down('press', { gate: '0xgate', id: 'old' }, { at: Date.now() - 61000 }));
  assert.equal(relay2.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
  send(relay2, down('press', { gate: '0xgate', id: 'new' }));
  assert.equal(relay2.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 1);
});

test('People on with another Home key (a restored backup, a new pairing) starts off', async (t) => {
  const { z } = await ready(t);
  turnOn(z);
  await z.engine.stop();
  const other = { ...remoteCfg, key: crypto.randomBytes(32).toString('base64') };
  fs.writeFileSync(path.join(z.dir, 'zigdash-remote.json'), JSON.stringify(other));
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.equal(JSON.parse(z2.at('zigdash/people/state')).on, false);
  assert.equal(JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')).on, false);
});

test('re-paired with another Home key while running: People goes off', async (t) => {
  const { z } = await ready(t);
  turnOn(z);
  z.engine.mqttConnect = () => fakeRelay();
  z.mqttIn('zigdash/remote/set', JSON.stringify({ ...remoteCfg, key: crypto.randomBytes(32).toString('base64') }));
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
});

test('a clock stepped back never stops the channel', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  z.engine.people.tokensAt = Date.now() + 3600000; // as if the clock had been an hour ahead
  send(relay, down('ping'));
  assert.equal(ups(z, relay).length, 1);
});

test('a press answered not_pressed (the ON went out, no report in time) counts toward the caps', async (t) => {
  const { z, press, result } = await peopleReady(t);
  setting(z, { caps: { hour: 1, day: 5 } });
  press();
  t.mock.timers.tick(4000); // no relay report
  assert.equal(result().why, 'not_pressed');
  press();
  assert.equal(result().why, 'limit');
});

test('the same press id asked again gets the first answer, never a second press', async (t) => {
  const { z, press, result, relay } = await peopleReady(t);
  press({ id: 'same' });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  t.mock.timers.tick(5000);
  press({ id: 'same' });
  assert.equal(result().ok, true);
  assert.equal(z.engine.people.presses.get('0xgate').length, 1);
  assert.equal(z.engine.gates.hist.e.filter((e) => e.k === 'p').length, 1);
  void relay;
});

test('settings are all or nothing; a fast-clocked setting never blocks a later off', async (t) => {
  const { z, relay } = await peopleReady(t);
  setting(z, { caps: { hour: 5, day: 50 }, autoClose: { gate: '0xnone', on: true } });
  assert.deepEqual(z.engine.people.caps, { hour: 12, day: 60 });
  relay.emit('message', 'homes/h1/c', H.seal(homeKey, { topic: 'zigdash/people/set', payload: { caps: { hour: 1, day: 1 } }, at: Date.now() + 4 * 60000, dir: 'c' }));
  away(relay, { off: true });
  assert.equal(JSON.parse(z.at('zigdash/people/state')).on, false);
});

test('a gate set up again (a new rev) needs the owner to confirm auto-close again', async (t) => {
  const { z, press, result } = await peopleReady(t);
  z.engine.gates.gates.set('0xgate', { ...z.engine.gates.gates.get('0xgate'), rev: 2 });
  press();
  assert.equal(result().why, 'not_people');
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
});

test('a step-by-step gate takes no People press within 60 s of any press, the owner own press too', async (t) => {
  const { z, press, result } = await peopleReady(t);
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  t.mock.timers.tick(3500); // past the gate's own 3 s busy window
  press();
  assert.equal(result().why, 'busy');
  t.mock.timers.tick(60000);
  z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id: 'own1', at: Date.now(), expect: 'closed' })); // the owner, at home
  z.device('0xgate', { state: 'ON' });
  t.mock.timers.tick(5000);
  press();
  assert.equal(result().why, 'busy');
});

test('refused People presses write one history row per gate a minute, whatever person they claim', async (t) => {
  const { z, press, result } = await peopleReady(t);
  z.device('0xdoor', { contact: false });
  const before = z.engine.gates.hist.e.length;
  for (let i = 0; i < 30; i++) { t.mock.timers.tick(100); press({ person: `x${i}` }); }
  assert.equal(z.engine.gates.hist.e.length - before, 1);
  void result;
});

test('refusals that tell the state spend the state budget; past it the answer is just refused', async (t) => {
  const { z, press, result } = await peopleReady(t);
  z.device('0xdoor', { contact: false });
  press();
  assert.equal(result().why, 'may_be_open');
  press(); // within 10 s of the last state answer
  assert.equal(result().why, 'refused');
  assert.equal(z.engine.people.stateLog.length, 1);
});

test('the caps survive a restart', async (t) => {
  const { z, press, result } = await peopleReady(t);
  setting(z, { caps: { hour: 1, day: 5 } });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.equal(z2.engine.people.presses.get('0xgate').length, 1);
});

test('a name loses control, zero-width and direction characters', async (t) => {
  const { z, press, result } = await peopleReady(t);
  press({ name: '\u202eDana\u200b\u0007' });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.equal(z.engine.gates.hist.e.at(-1).n, 'Dana');
});

test('a long name is cut to the press log\'s 24 units, a pair never split; a blank one is none', async (t) => {
  const { z, press, result } = await peopleReady(t);
  press({ name: `${'x'.repeat(23)}\u{1F600}${'y'.repeat(300)}` });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.equal(z.engine.gates.hist.e.at(-1).n, 'x'.repeat(23));
  t.mock.timers.tick(61000);
  z.device('0xgate', { state: 'OFF' });
  press({ name: '\u200b \u0007' });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.equal(z.engine.gates.hist.e.at(-1).n, undefined);
});

test('a People press that sent an ON is always in the history, even right after a refused row', async (t) => {
  const { z, press, result } = await peopleReady(t);
  z.device('0xdoor', { contact: false });
  press();
  assert.equal(result().why, 'may_be_open');
  z.device('0xdoor', { contact: true });
  t.mock.timers.tick(30000);
  press();
  t.mock.timers.tick(4000); // no relay report: not_pressed, but the ON went out
  assert.equal(result().why, 'not_pressed');
  assert.equal(z.engine.gates.hist.e.filter((e) => e.k === 'p').length, 1);
});

test('a gate without a rev is never taken as confirmed', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const g = { ...z.engine.gates.gates.get('0xgate') };
  delete g.rev;
  z.engine.gates.gates.set('0xgate', g);
  z.engine.people.autoClose['0xgate'] = undefined;
  press();
  assert.equal(result().why, 'not_people');
});

test('a late refusal uses no history minute: a press right after that sent an ON is written', async (t) => {
  const { z, press, result } = await peopleReady(t);
  press({ at: Date.now() - 20000 });
  assert.equal(result().why, 'late');
  t.mock.timers.tick(5000);
  press();
  t.mock.timers.tick(4000);
  assert.equal(result().why, 'not_pressed');
  assert.equal(z.engine.gates.hist.e.filter((e) => e.k === 'p').length, 1);
});

test('past the state budget, "still open" answers take cap slots', async (t) => {
  const { z, press, result } = await peopleReady(t);
  setting(z, { caps: { hour: 3, day: 10 } });
  z.device('0xdoor', { contact: false });
  press();
  assert.equal(result().why, 'may_be_open'); // from the budget
  for (let i = 0; i < 3; i++) { press(); assert.equal(result().why, 'refused'); }
  press();
  assert.equal(result().why, 'limit');
});

// ----- P3: notices -----

/**
 * Alerts set up on the hub and running in the Engine, and three phones in
 * the gate phones map: phone-a (Alerts p1, notices on), phone-b (p2, on),
 * phone-c (p3, off). sent() runs the notice timers and returns what reached
 * the Alerts push since the last call.
 */
async function withNotices(t, z) {
  const pushes = [];
  z.engine.deliver = (flow, fn, msg) => { if (flow === 'alerts' && fn === 'push') pushes.push(msg); };
  z.engine.flowState.alerts.active = true;
  z.engine.flowState.alerts.store.cfg = { home: 'Home', connection: 'c1', phones: [] };
  /** zigdash/gate/phones/set at home, answered (the gates queue it). */
  const phone = async (from, body) => {
    z.mqttIn('zigdash/gate/phones/set', JSON.stringify({ id: `s-${from}-${nonces++}`, from, ...body }));
    await z.engine.gates.queue;
    assert.equal(JSON.parse(z.at('zigdash/gate/phones/result')).ok, true);
  };
  await phone('phone-a', { n: 'Avi', alerts: 'p1', notify: true });
  await phone('phone-b', { n: 'Bea', alerts: 'p2', notify: true });
  await phone('phone-c', { n: 'Cal', alerts: 'p3', notify: false });
  return {
    phone,
    sent: () => {
      t.mock.timers.tick(1);
      return pushes.splice(0).map((m) => ({ to: m.onlyPhone, ...m.payload }));
    },
  };
}

const kinds = (list) => list.map((m) => `${m.to}:${m.kind}`);

test('a press notice for every service press that sent an ON, sensor gates too, never ntfy or Pushover', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  press({ name: '‮Dana' });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:gateOpenedByPerson', 'p2:gateOpenedByPerson'], 'one phone at a time, phone-c has them off');
  const { to, at, ...payload } = sent[0];
  assert.deepEqual(payload, { v: 1, kind: 'gateOpenedByPerson', connection: 'c1', home: 'Home', device: '0xgate', name: 'Gate', cleared: false, value: null, by: 'Dana', via: 'people' });
  assert.equal(sent.some((m) => m.kind === 'gatePressed'), false, 'a sensor gate gets no gatePressed');
  t.mock.timers.tick(61000);
  press();
  t.mock.timers.tick(4000); // no relay report: not_pressed, but the ON went out
  assert.equal(result().why, 'not_pressed');
  assert.deepEqual(kinds(n.sent()), ['p1:gateOpenedByPerson', 'p2:gateOpenedByPerson']);
  z.device('0xdoor', { contact: false });
  t.mock.timers.tick(61000);
  press();
  assert.equal(result().why, 'may_be_open');
  assert.deepEqual(n.sent(), [], 'no ON, no notice');
});

test('a sensorless gate gets the press notice instead of gatePressed; a phone\'s own press marked "people" keeps its gatePressed', async (t) => {
  const { z, press, result } = await peopleReady(t, { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) });
  const n = await withNotices(t, z);
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.deepEqual(kinds(n.sent()), ['p1:gateOpenedByPerson', 'p2:gateOpenedByPerson']);
  t.mock.timers.tick(5000);
  z.mqttIn('zigdash/gate/0xgate/press', JSON.stringify({ id: 'own1', at: Date.now(), expect: 'closed', from: 'phone-a', h: 'people' }));
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(kinds(n.sent()), ['p2:gatePressed'], 'the gates\' own notice, never to the presser');
});

test('a sensor gate opening after a People press: no gateOpened (it tells the sensor), the opening still logged as that press\'s', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  z.device('0xdoor', { contact: false });
  assert.deepEqual(kinds(n.sent()), ['p1:gateOpenedByPerson', 'p2:gateOpenedByPerson']);
  const press0 = z.engine.gates.hist.e.filter((e) => e.k === 'p').at(-1);
  const opened = z.engine.gates.hist.e.filter((e) => e.k === 'o').at(-1);
  assert.equal(opened.r, press0.i);
});

test('a muted person presses without a notice; mute is set at home or from away, either way, all or nothing', async (t) => {
  const { z, relay, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  setting(z, { mute: { person: 'dana1', on: true } });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.deepEqual(n.sent(), []);
  t.mock.timers.tick(61000);
  press({ person: 'eli2', name: 'Eli' });
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(n.sent().map((m) => m.by), ['Eli', 'Eli'], 'only that person is muted');
  away(relay, { mute: { person: 'dana1', on: false } });
  t.mock.timers.tick(61000);
  press();
  z.device('0xgate', { state: 'ON' });
  assert.deepEqual(n.sent().map((m) => m.by), ['Dana', 'Dana']);
  away(relay, { mute: { person: 'dana1', on: true } });
  assert.deepEqual([...z.engine.people.muted], ['dana1']);
  setting(z, { mute: { person: 'dana1', on: false }, caps: { hour: 999, day: 1 } }); // a bad cap: nothing taken
  setting(z, { mute: { person: 'bad id!', on: true } });
  setting(z, { mute: { person: 'eli2', on: 'yes' } });
  assert.deepEqual([...z.engine.people.muted], ['dana1']);
  // Kept across a restart.
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.deepEqual([...z2.engine.people.muted], ['dana1']);
});

test('the cap notice: at most one per gate an hour, never muted', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  setting(z, { caps: { hour: 1, day: 10 }, mute: { person: 'dana1', on: true } });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  press();
  assert.equal(result().why, 'limit');
  const firstAt = Date.now();
  const [first] = n.sent();
  assert.deepEqual([first.kind, first.device, first.name, first.by], ['peopleCapReached', '0xgate', 'Gate', undefined]);
  for (let i = 0; i < 5; i++) { t.mock.timers.tick(10 * 60000 - 1); press(); assert.equal(result().why, 'limit'); }
  assert.deepEqual(n.sent(), [], 'not again within the hour');
  t.mock.timers.tick(firstAt + 3600000 - Date.now()); // an hour after the first cap notice
  z.engine.people.presses.set('0xgate', [Date.now()]); // the cap still holds
  press();
  assert.equal(result().why, 'limit');
  assert.deepEqual(kinds(n.sent()), ['p1:peopleCapReached', 'p2:peopleCapReached']);
});

/** The Home's time zone for the Engine (as the app publishes it). */
const zone = (z, timezone) => z.mqttIn('zigdash/automations/meta', JSON.stringify({ timezone, lat: 32.8, lon: 35 }));

test('the digest: once a day at the Home\'s 20:00, with presses and cap refusals per gate and state answers; never muted', async (t) => {
  const { z, relay, press, result } = await peopleReady(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xside': gateRow('0xside', 'Side gate', { input: 'open' }),
  });
  const n = await withNotices(t, z);
  zone(z, 'Asia/Jerusalem'); // 12:00 UTC is 14:00 there; 20:00 there is 18:00 UTC
  setting(z, { caps: { hour: 1, day: 10 }, mute: { person: 'dana1', on: true } });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  press();
  press();
  press({ gate: '0xside' });
  z.device('0xside', { state: 'ON' });
  assert.equal(result().ok, true);
  t.mock.timers.tick(61000);
  send(relay, down('state?', { gate: '0xgate' })); // past the free minute: from the budget
  n.sent();
  t.mock.timers.tick(Date.UTC(2026, 11, 4, 17, 59, 0) - Date.now());
  assert.deepEqual(n.sent(), [], 'not before 20:00 local');
  t.mock.timers.tick(60000);
  const digest = n.sent();
  assert.deepEqual(kinds(digest), ['p1:peopleDigest', 'p2:peopleDigest']);
  const { to, at, ...payload } = digest[0];
  assert.deepEqual(payload, {
    v: 1, kind: 'peopleDigest', connection: 'c1', home: 'Home', device: null, name: null, cleared: false, value: null,
    gates: [{ device: '0xgate', name: 'Gate', presses: 1, capHits: 2 }, { device: '0xside', name: 'Side gate', presses: 1, capHits: 0 }],
    stateAnswers: 1,
  });
  t.mock.timers.tick(3 * 3600000);
  assert.deepEqual(n.sent(), [], 'once that day');
  assert.equal(JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')).digestOn, '2026-12-04');

  // A restart the same evening sends it no second time; the next day's 20:00 does.
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001); // past the gates' quiet window
  const n2 = await withNotices(t, z2);
  zone(z2, 'Asia/Jerusalem');
  t.mock.timers.tick(60000);
  assert.deepEqual(n2.sent(), [], 'not twice the same day after a restart');
  assert.deepEqual(z2.engine.people.sent.map(([g]) => g), ['0xgate', '0xside'], 'the presses are kept in the file');
  t.mock.timers.tick(Date.UTC(2026, 11, 5, 12, 0, 0) - Date.now());
  assert.equal(z2.engine.peopleStateSpend(), true); // a limited state answer the next day
  t.mock.timers.tick(Date.UTC(2026, 11, 5, 17, 59, 0) - Date.now());
  assert.deepEqual(n2.sent(), []);
  t.mock.timers.tick(90000);
  const next = n2.sent();
  assert.deepEqual(kinds(next), ['p1:peopleDigest', 'p2:peopleDigest'], 'the next day\'s 20:00');
  assert.deepEqual([next[0].gates, next[0].stateAnswers], [[], 1], 'yesterday\'s presses are over 24 h old');
});

test('a digest due while it can\'t go out (Alerts not set up yet) goes out once it can, the same evening', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  zone(z, 'UTC');
  send(relay, down('state?', { gate: '0xgate' }));
  const cfg = z.engine.flowState.alerts.store.cfg;
  z.engine.flowState.alerts.store.cfg = null;
  t.mock.timers.tick(Date.UTC(2026, 11, 4, 20, 0, 30) - Date.now());
  assert.deepEqual(n.sent(), []);
  z.engine.flowState.alerts.store.cfg = cfg;
  t.mock.timers.tick(20000);
  assert.deepEqual(kinds(n.sent()), ['p1:peopleDigest', 'p2:peopleDigest']);
  t.mock.timers.tick(60000);
  assert.deepEqual(n.sent(), []);
});

test('cap refusals, state answers and the hourly cap notice are kept across a restart', async (t) => {
  const { z, relay, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  zone(z, 'UTC');
  setting(z, { caps: { hour: 0, day: 10 } });
  press();
  assert.equal(result().why, 'limit');
  t.mock.timers.tick(61000);
  send(relay, down('state?', { gate: '0xgate' }));
  assert.deepEqual(kinds(n.sent()), ['p1:peopleCapReached', 'p2:peopleCapReached']);
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  t.mock.timers.tick(2001);
  relay2.emit('connect');
  const n2 = await withNotices(t, z2);
  zone(z2, 'UTC');
  send(relay2, down('press', { gate: '0xgate', id: 'after', at: Date.now(), person: 'dana1' }));
  assert.equal(ups(z2, relay2).at(-1).b.why, 'limit');
  assert.deepEqual(n2.sent(), [], 'no second cap notice within the hour');
  t.mock.timers.tick(Date.UTC(2026, 11, 4, 20, 0, 30) - Date.now());
  const [digest] = n2.sent();
  assert.deepEqual([digest.kind, digest.gates, digest.stateAnswers], ['peopleDigest', [{ device: '0xgate', name: 'Gate', presses: 0, capHits: 2 }], 1]);
});

test('no digest on a day without any service press, cap refusal or state answer', async (t) => {
  const { z } = await peopleReady(t);
  const n = await withNotices(t, z);
  zone(z, 'UTC');
  t.mock.timers.tick(9 * 3600000);
  assert.deepEqual(n.sent(), []);
});

test('the ownership move: fixed fields only, to every phone with notices on, never muted, the same move once', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  setting(z, { mute: { person: 'dana1', on: true } });
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective, text: 'Call us' }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective })); // the same move again
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:peopleOwnerMove', 'p2:peopleOwnerMove']);
  const { to, at, ...payload } = sent[0];
  assert.deepEqual(payload, { v: 1, kind: 'peopleOwnerMove', connection: 'c1', home: 'Home', device: null, name: null, cleared: false, value: null, masked: '+97250****234', effective });
  assert.equal(z.engine.people.notices.length, 2, 'both moves kept and logged; the one with free text refused');
  t.mock.timers.tick(3600000);
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  assert.deepEqual(n.sent(), [], 'the same move again, even after the hour');
});

test('a different ownership move within the hour still notifies: a harmless one can\'t hide a real one', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****111', effective })); // the decoy
  assert.deepEqual(n.sent().map((m) => m.masked), ['+97250****111', '+97250****111']);
  t.mock.timers.tick(60000);
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****999', effective })); // the real one
  assert.deepEqual(kinds(n.sent()), ['p1:peopleOwnerMove', 'p2:peopleOwnerMove']);
  t.mock.timers.tick(1000);
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****999', effective: effective + 1 })); // the same number, another date
  assert.deepEqual(n.sent().map((m) => m.effective), [effective + 1, effective + 1]);
});

test('People\'s state lists the phones with gate notices on, and follows the phones map', async (t) => {
  const { z } = await peopleReady(t);
  const n = await withNotices(t, z);
  const phones = () => JSON.parse(z.at('zigdash/people/state')).phones;
  assert.deepEqual(phones(), [{ id: 'phone-a', n: 'Avi' }, { id: 'phone-b', n: 'Bea' }]);
  await n.phone('phone-c', { notify: true });
  assert.deepEqual(phones(), [{ id: 'phone-a', n: 'Avi' }, { id: 'phone-b', n: 'Bea' }, { id: 'phone-c', n: 'Cal' }]);
  await n.phone('phone-a', { notify: false });
  assert.deepEqual(phones(), [{ id: 'phone-b', n: 'Bea' }, { id: 'phone-c', n: 'Cal' }]);
  const count = z.all('zigdash/people/state').length;
  await n.phone('phone-b', { n: 'Bea' }); // nothing People shows changed
  assert.equal(z.all('zigdash/people/state').length, count);
});

test('an ownership move received while the alerts flow is passive waits, and is sent once it is active', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() }); // a Node-RED copy runs it
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective })); // sent again while it waits
  t.mock.timers.tick(60000);
  assert.deepEqual(n.sent(), []);
  assert.equal(z.engine.flowState.alerts.active, false);
  assert.equal(z.logs.filter((l) => l.includes('peopleOwnerMove') && l.includes('waits')).length, 1, 'logged once, not each tick');
  t.mock.timers.tick(60000); // the copy is gone: the Engine takes the flow over
  assert.equal(z.engine.flowState.alerts.active, true);
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:peopleOwnerMove', 'p2:peopleOwnerMove'], 'once, from the tick');
  assert.deepEqual([sent[0].masked, sent[0].effective], ['+97250****234', effective]);
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  t.mock.timers.tick(20000);
  assert.deepEqual(n.sent(), [], 'told now, so the same move again tells nobody');
});

test('an ownership move waiting for the alerts flow is kept across a restart', async (t) => {
  const { z, relay } = await peopleReady(t);
  await withNotices(t, z);
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() }); // a Node-RED copy runs it
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  t.mock.timers.tick(2001);
  relay2.emit('connect');
  const n2 = await withNotices(t, z2);
  t.mock.timers.tick(20000);
  const sent = n2.sent();
  assert.deepEqual(kinds(sent), ['p1:peopleOwnerMove', 'p2:peopleOwnerMove']);
  assert.deepEqual([sent[0].masked, sent[0].effective], ['+97250****234', effective]);
  assert.deepEqual(z2.engine.people.movePending, [], 'told, so no longer waiting');
});

test('past 50 notices waiting, the oldest is dropped with a warning', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() });
  const effective = Date.now() + 48 * 3600000;
  for (let i = 0; i <= 50; i++) { t.mock.timers.tick(1000); send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective: effective + i })); }
  assert.equal(z.engine.people.movePending.length, 50);
  assert.equal(z.engine.people.movePending[0].effective, effective + 1);
  assert.equal(z.logs.filter((l) => l.includes('50 notices waiting') && l.includes('dropped')).length, 1);
  assert.deepEqual(n.sent(), []);
});

test('an owner-phone move: {effective} only, told once as peopleOwnerPhone', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_phone', effective, masked: '+97250****234' })); // no number for this kind
  send(relay, down('notice', { kind: 'owner_phone', effective: 'tomorrow' }));
  send(relay, down('notice', { kind: 'owner_phone', effective }));
  send(relay, down('notice', { kind: 'owner_phone', effective })); // the same move again
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:peopleOwnerPhone', 'p2:peopleOwnerPhone']);
  const { to, at, ...payload } = sent[0];
  assert.deepEqual(payload, { v: 1, kind: 'peopleOwnerPhone', connection: 'c1', home: 'Home', device: null, name: null, cleared: false, value: null, effective });
  assert.equal(z.engine.people.notices.length, 2, 'the two good ones kept; the bad ones refused');
});

test('a move\'s cancel is told for a move that was told, with the move\'s fields, once', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_phone', effective: effective + 1 }));
  n.sent();
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective, text: 'Call us' }));
  send(relay, down('notice', { kind: 'move_cancelled', masked: 'call 0500000000', effective }));
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective })); // the same cancel again
  send(relay, down('notice', { kind: 'move_cancelled', effective: effective + 1 }));
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:peopleMoveCancelled', 'p2:peopleMoveCancelled', 'p1:peopleMoveCancelled', 'p2:peopleMoveCancelled']);
  const { to, at, ...payload } = sent[0];
  assert.deepEqual(payload, { v: 1, kind: 'peopleMoveCancelled', connection: 'c1', home: 'Home', device: null, name: null, cleared: false, value: null, masked: '+97250****234', effective });
  assert.equal('masked' in sent[2], false, 'an owner-phone move\'s cancel has no number');
  assert.equal(sent[2].effective, effective + 1);
});

test('a cancel for an unknown move is ignored; one for a move still waiting drops it and tells nobody', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'move_cancelled', effective }));
  assert.deepEqual(n.sent(), []);
  assert.deepEqual(z.engine.people.movePending, []);
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() }); // a Node-RED copy runs it
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_phone', effective: effective + 1 }));
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective }));
  assert.deepEqual(z.engine.people.movePending, [{ kind: 'phone', effective: effective + 1 }]);
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')).movePending, [{ kind: 'phone', effective: effective + 1 }]);
  t.mock.timers.tick(120000); // the copy is gone: the Engine takes the flow over
  assert.deepEqual(kinds(n.sent()), ['p1:peopleOwnerPhone', 'p2:peopleOwnerPhone'], 'the cancelled move never told, nor its cancel');
});

test('moves and cancels waiting go out in the order they came, a cancel after its move', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****111', effective }));
  n.sent();
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() });
  t.mock.timers.tick(1000);
  send(relay, down('notice', { kind: 'owner_phone', effective: effective + 1 }));
  t.mock.timers.tick(1000);
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****111', effective }));
  t.mock.timers.tick(1000);
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****222', effective: effective + 2 }));
  assert.deepEqual(z.engine.people.movePending.map((m) => m.kind), ['phone', 'cancel', 'move']);
  t.mock.timers.tick(120000);
  const sent = n.sent().filter((m) => m.to === 'p1');
  assert.deepEqual(sent.map((m) => [m.kind, m.masked ?? null, m.effective]), [
    ['peopleOwnerPhone', null, effective + 1],
    ['peopleMoveCancelled', '+97250****111', effective],
    ['peopleOwnerMove', '+97250****222', effective + 2],
  ]);
});

test('the waiting queue keeps each entry\'s kind across a restart; an old file\'s pairs load as owner moves', async (t) => {
  const { z, relay } = await peopleReady(t);
  await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****111', effective }));
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() });
  send(relay, down('notice', { kind: 'owner_phone', effective: effective + 1 }));
  send(relay, down('notice', { kind: 'move_cancelled', masked: '+97250****111', effective }));
  await z.engine.stop();
  const file = path.join(z.dir, P.PEOPLE_FILE);
  const kept = JSON.parse(fs.readFileSync(file, 'utf8'));
  assert.deepEqual(kept.movePending, [{ kind: 'phone', effective: effective + 1 }, { kind: 'cancel', masked: '+97250****111', effective }]);
  // Before cancels: [masked, effective] pairs; junk entries dropped.
  kept.movePending = [['+97250****234', effective + 2], ...kept.movePending, ['+972500000001', 1], { kind: 'move', effective: 3 }, { kind: 'phone', masked: '+97250****234', effective: 4 }, 'junk'];
  fs.writeFileSync(file, JSON.stringify(kept));
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  assert.deepEqual(z2.engine.people.movePending, [
    { kind: 'move', masked: '+97250****234', effective: effective + 2 },
    { kind: 'phone', effective: effective + 1 },
    { kind: 'cancel', masked: '+97250****111', effective },
  ]);
  t.mock.timers.tick(2001);
  relay2.emit('connect');
  const n2 = await withNotices(t, z2);
  t.mock.timers.tick(20000);
  assert.deepEqual(kinds(n2.sent()).filter((k) => k.startsWith('p1:')), ['p1:peopleOwnerMove', 'p1:peopleOwnerPhone', 'p1:peopleMoveCancelled']);
});

/** A new Engine on [z]'s data folder, connected, with the same phones' notices on. */
async function restarted(t, z) {
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  t.mock.timers.tick(2001);
  relay2.emit('connect');
  const n2 = await withNotices(t, z2);
  return { z2, relay2, n2 };
}

test('the moves and cancels told are kept across a restart: a later cancel is told once, a repeat tells nobody', async (t) => {
  const { z, relay } = await peopleReady(t);
  const n = await withNotices(t, z);
  const effective = Date.now() + 48 * 3600000;
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250****234', effective }));
  send(relay, down('notice', { kind: 'owner_phone', effective: effective + 1 }));
  assert.deepEqual(kinds(n.sent()).filter((k) => k.startsWith('p1:')), ['p1:peopleOwnerMove', 'p1:peopleOwnerPhone']);
  const kept = JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8'));
  assert.deepEqual(kept.moveTold.map(([key]) => key), [`+97250****234|${effective}`, `phone|${effective + 1}`]);

  const { z2, relay2, n2 } = await restarted(t, z);
  send(relay2, down('notice', { kind: 'owner_move', masked: '+97250****234', effective })); // the same move again
  send(relay2, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective }));
  send(relay2, down('notice', { kind: 'move_cancelled', effective: effective + 1 }));
  send(relay2, down('notice', { kind: 'move_cancelled', effective: effective + 1 })); // the same cancel again
  const sent = n2.sent().filter((m) => m.to === 'p1');
  assert.deepEqual(sent.map((m) => [m.kind, m.masked ?? null, m.effective]), [
    ['peopleMoveCancelled', '+97250****234', effective],
    ['peopleMoveCancelled', null, effective + 1],
  ]);

  // And the cancels told too: one more restart, the same cancel tells nobody.
  const { relay2: relay3, n2: n3 } = await restarted(t, z2);
  send(relay3, down('notice', { kind: 'move_cancelled', masked: '+97250****234', effective }));
  assert.deepEqual(n3.sent(), []);
});

test('the told lists load known keys only, junk dropped, the last 20 each', async (t) => {
  const { z } = await peopleReady(t);
  await z.engine.stop();
  const file = path.join(z.dir, P.PEOPLE_FILE);
  const kept = JSON.parse(fs.readFileSync(file, 'utf8'));
  const good = Array.from({ length: 25 }, (_, i) => [`+97250****234|${1000 + i}`, 5]);
  kept.moveTold = [
    ['+972500000001|1', 5], // a whole number
    ['call me|1', 5],
    ['phone|tomorrow', 5],
    ['phone|1e3', 5], // not as written
    ['phone|7', 'now'],
    ['phone|8'],
    'junk',
    ['phone|9', 5],
    ...good,
  ];
  kept.cancelTold = { 'phone|1': 5 };
  fs.writeFileSync(file, JSON.stringify(kept));
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  assert.deepEqual([...z2.engine.people.moveTold.keys()], good.slice(5).map(([key]) => key));
  assert.equal(z2.engine.people.cancelTold.size, 0);
});

test('an old file\'s "****" pair, the old verifier\'s owner-phone move, loads as one, so its cancel matches', async (t) => {
  const { z } = await peopleReady(t);
  await z.engine.stop();
  const effective = Date.now() + 48 * 3600000;
  const file = path.join(z.dir, P.PEOPLE_FILE);
  const kept = JSON.parse(fs.readFileSync(file, 'utf8'));
  kept.movePending = [['****', effective], ['+97250****234', effective + 1]];
  fs.writeFileSync(file, JSON.stringify(kept));
  const z2 = fakeZ2m(t, { dir: z.dir });
  const relay2 = fakeRelay();
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  assert.deepEqual(z2.engine.people.movePending, [
    { kind: 'phone', effective },
    { kind: 'move', masked: '+97250****234', effective: effective + 1 },
  ]);
  t.mock.timers.tick(2001);
  relay2.emit('connect');
  send(relay2, down('notice', { kind: 'move_cancelled', effective })); // the new verifier's cancel for it
  assert.deepEqual(z2.engine.people.movePending, [{ kind: 'move', masked: '+97250****234', effective: effective + 1 }], 'still waiting, so dropped');
});

test('a press notice is skipped with a log line while the alerts flow is passive', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() });
  press();
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.deepEqual(n.sent(), []);
  assert.equal(z.logs.filter((l) => l.includes('gateOpenedByPerson') && l.includes('passive')).length, 1);
});

test('a cap notice that can\'t go out (the alerts flow passive) is not taken as told: the next refusal tells', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const n = await withNotices(t, z);
  setting(z, { caps: { hour: 0, day: 10 } });
  Object.assign(z.engine.flowState.alerts, { active: false, foreignAt: Date.now() }); // a Node-RED copy runs it
  press();
  assert.equal(result().why, 'limit');
  t.mock.timers.tick(60000);
  assert.deepEqual(n.sent(), []);
  t.mock.timers.tick(60000); // the copy is gone: the Engine takes the flow over
  assert.equal(z.engine.flowState.alerts.active, true);
  assert.deepEqual(n.sent(), [], 'a cap notice is not retried from the tick');
  press();
  assert.equal(result().why, 'limit');
  assert.deepEqual(kinds(n.sent()), ['p1:peopleCapReached', 'p2:peopleCapReached']);
  t.mock.timers.tick(60000);
  press();
  assert.deepEqual(n.sent(), [], 'then one an hour, as before');
});

// The gates push (docs/design/people-broker-login.md, "New link appears right away").

/** The `gates` pushes that went up, opened with the Engine key [pub] (taken while People is on). */
const pushes = (relay, pub) => relay.published.filter((p) => p.topic === 'homes/h1/svc/s')
  .map((p) => P.peopleOpen(pub, p.payload)).filter((m) => m && m.t === 'gates');
const enginePubOf = (z) => JSON.parse(z.at('zigdash/people/state')).enginePub;
const addGate = (z, ieee, name, over) => z.engine.gatesCommit((s) => { s.gates.set(ieee, gateRow(ieee, name, over)); });

test('gates push: one change goes up at once, unasked and signed, with the pong\'s gates', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) } });
  turnOn(z);
  const pub = enginePubOf(z);
  assert.deepEqual(pushes(relay, pub), [], 'turning on pushes nothing');
  addGate(z, '0xside', 'Side gate', { input: 'open' });
  const [push] = pushes(relay, pub);
  assert.equal(push.at, Date.now());
  assert.equal(push.b.re, undefined);
  assert.deepEqual(push.b.gates, [
    { key: '0xgate', name: 'Gate', input: 'step', autoClose: false, people: false },
    { key: '0xside', name: 'Side gate', input: 'open', autoClose: false, people: true },
  ]);
  assert.deepEqual(push.b.gates, z.engine.peopleGates());
  // Auto-close confirmed (peopleSettings), past the 2 s: at once again.
  t.mock.timers.tick(2000);
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  assert.equal(pushes(relay, pub).length, 2);
  assert.equal(pushes(relay, pub)[1].b.gates[0].people, true);
});

test('gates push: two more changes within 2 s go out as one push when the 2 s end', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) } });
  turnOn(z);
  const pub = enginePubOf(z);
  addGate(z, '0xside', 'Side gate', { input: 'open' });
  assert.equal(pushes(relay, pub).length, 1);
  t.mock.timers.tick(500);
  z.engine.gatesCommit((s) => { s.gates.set('0xside', { ...s.gates.get('0xside'), input: 'step', rev: 2 }); }); // set up again
  t.mock.timers.tick(500);
  z.engine.gatesCommit((s) => { s.gates.delete('0xgate'); });
  assert.equal(pushes(relay, pub).length, 1, 'held until the 2 s end');
  t.mock.timers.tick(999);
  assert.equal(pushes(relay, pub).length, 1);
  t.mock.timers.tick(1);
  const all = pushes(relay, pub);
  assert.equal(all.length, 2);
  assert.deepEqual(all[1].b.gates, [{ key: '0xside', name: 'Side gate', input: 'step', autoClose: false, people: false }]);
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, 2, 'nothing more');
});

test('gates push: a device renamed in Zigbee2MQTT pushes the new name (the 30 s pass commits it)', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xside': gateRow('0xside', 'Side gate', { input: 'open' }) } });
  turnOn(z);
  const pub = enginePubOf(z);
  z.devices['0xside'].name = 'Back gate';
  t.mock.timers.tick(30000);
  const all = pushes(relay, pub);
  assert.equal(all.length, 1);
  assert.deepEqual(all[0].b.gates, [{ key: '0xside', name: 'Back gate', input: 'open', autoClose: false, people: true }]);
});

test('gates push: a PIN, caps or mute change sends none', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) } });
  turnOn(z);
  const pub = enginePubOf(z);
  z.engine.gatesCommit((s) => { s.pin = { salt: 'c2FsdA==', iter: 1000, hash: 'aGFzaA==' }; });
  setting(z, { caps: { hour: 5, day: 20 } });
  setting(z, { mute: { person: 'dana1', on: true } });
  assert.equal(z.engine.people.caps.hour, 5);
  assert.ok(z.engine.people.muted.has('dana1'));
  t.mock.timers.tick(5000);
  assert.deepEqual(pushes(relay, pub), []);
});

test('gates push: nothing is sent while People is off', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) } });
  addGate(z, '0xside', 'Side gate', { input: 'open' }); // never on yet
  turnOn(z);
  turnOff(z);
  addGate(z, '0xback', 'Back gate', { input: 'open' });
  t.mock.timers.tick(5000);
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
});

test('gates push: a push waiting for the 2 s is dropped by People off and by stop()', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { input: 'open' }) } });
  turnOn(z);
  const pub = enginePubOf(z);
  addGate(z, '0xside', 'Side gate', { input: 'open' });
  addGate(z, '0xback', 'Back gate', { input: 'open' });
  assert.ok(z.engine.people.pushTimer, 'one waiting');
  turnOff(z);
  assert.equal(z.engine.people.pushTimer, null);
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, 1);

  turnOn(z);
  addGate(z, '0xpool', 'Pool gate', { input: 'open' });
  addGate(z, '0xyard', 'Yard gate', { input: 'open' });
  assert.equal(pushes(relay, pub).length, 2);
  assert.ok(z.engine.people.pushTimer, 'one waiting');
  await z.engine.stop();
  assert.equal(z.engine.people.pushTimer, null);
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, 2);
});

test('state? on a gate People may not take answers unknownGate, as for no gate', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }), '0xside': gateRow('0xside', 'Side gate') } });
  turnOn(z);
  z.engine.people.lastPressAt = Date.now(); // inside the free window: no limits here
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  z.device('0xdoor', { contact: false });
  const ask = (gate) => { send(relay, down('state?', { gate })); return ups(z, relay).at(-1).b; };
  const sensorOnly = ask('0xgate');
  assert.deepEqual(sensorOnly, { re: sensorOnly.re, gate: '0xgate', unknownGate: true }, 'a sensor, auto-close not confirmed: no state');
  assert.deepEqual(ask('0xside').unknownGate, true, 'a step gate with no sensor');
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  assert.equal(ask('0xgate').state, 'open');
});

test('peopleUp: two ups in the same millisecond get strictly increasing `at`', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const before = ups(z, relay).length;
  z.engine.peopleUp('gates', { gates: [] });
  z.engine.peopleUp('pong', { re: 'x', hub: Date.now(), gates: [] });
  z.engine.peopleUp('gates', { gates: [] });
  const ats = ups(z, relay).slice(before).map((m) => m.at);
  assert.equal(ats.length, 3);
  assert.ok(ats[0] >= Date.now(), 'not before the clock');
  assert.ok(ats[0] < ats[1] && ats[1] < ats[2], `increasing: ${ats}`);
});

// docs/design/people-invite-simple.md step A4: the owner's "closes by itself" confirmation moves
// with a gate whose rev changed while nothing it rests on did; a setup step asks it again.

const SENSOR2 = { ieee: '0xdoor2', property: 'contact', closedValue: true };
const CARRY = JSON.parse(fs.readFileSync(path.join(__dirname, '../../test/fixtures/people_carry.json'), 'utf8'));
/** A gate confirmed as closing by itself, People on: {z, relay, pub}. */
async function confirmed(t, gates = { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) }, keys = ['0xgate']) {
  const { z, relay } = await ready(t, { gates });
  turnOn(z);
  for (const gate of keys) setting(z, { autoClose: { gate, on: true } });
  for (const key of keys) assert.equal(z.engine.peopleGates().find((g) => g.key === key).people, true, `${key} confirmed`);
  return { z, relay, pub: enginePubOf(z) };
}
/** zigdash/gate/<ieee>/mark at home; resolves with the answer once it is given. */
async function markGate(z, ieee, body) {
  const id = crypto.randomUUID();
  z.mqttIn(`zigdash/gate/${ieee}/mark`, JSON.stringify({ id, ...body }));
  await z.engine.gates.queue;
  return JSON.parse(z.at(`zigdash/gate/${ieee}/result`));
}
const peopleOf = (z, key) => z.engine.peopleGates().find((g) => g.key === key)?.people;
const revOf = (z, key) => z.engine.gates.gates.get(key).rev;
const stateList = (z) => JSON.parse(z.at('zigdash/people/state')).autoClose;
const keptAutoClose = (z) => JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')).autoClose;

test('carry: peopleCarries answers every case in test/fixtures/people_carry.json', () => {
  assert.ok(CARRY.cases.length >= 15);
  for (const c of CARRY.cases) assert.equal(P.peopleCarries(c.old, c.new, c.setup), c.carries, c.why);
});

test('carry: a step gate with a sensor, auto-close confirmed, stays People\'s after a rename in Zigbee2MQTT', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  const states = z.all('zigdash/people/state').length;
  const pushed = pushes(relay, pub).length;
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000); // publishGates' 30 s pass takes the new name
  const [gate] = z.engine.peopleGates();
  assert.equal(gate.name, 'Front gate', 'the rename reached the gate');
  assert.equal(gate.people, true, 'still People\'s after the rename');
  assert.equal(z.engine.people.autoClose['0xgate'], revOf(z, '0xgate'), 'moved to the new rev');
  assert.equal(keptAutoClose(z)['0xgate'], revOf(z, '0xgate'), 'and kept in the file');
  assert.deepEqual(stateList(z), ['0xgate']);
  assert.equal(z.all('zigdash/people/state').length, states, 'the same list: the retained state isn\'t sent again');
  const after = pushes(relay, pub).slice(pushed);
  assert.equal(after.length, 1, 'the verifier hears the new name once');
  assert.deepEqual(after[0].b.gates, [{ key: '0xgate', name: 'Front gate', input: 'step', autoClose: true, people: true }]);
});

test('carry: both put-rights of a gate\'s copy keep it', async (t) => {
  const { z } = await confirmed(t);
  const copy = () => JSON.parse(z.at('zigdash/gates/0xgate'));
  // Different: ours again, with a rev above all seen.
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...copy(), rev: 9, input: 'open' }));
  assert.equal(copy().rev, 10);
  assert.equal(copy().input, 'step');
  assert.equal(peopleOf(z, '0xgate'), true, 'put right: still People\'s');
  // The same content, a higher rev: taken.
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...copy(), rev: 20 }));
  assert.equal(copy().rev, 20);
  assert.equal(peopleOf(z, '0xgate'), true, 'taken: still People\'s');
  assert.equal(keptAutoClose(z)['0xgate'], 20);
});

test('carry: a Buttons save keeps it; a setup step\'s mark, with the same answers too, asks again', async (t) => {
  const { z } = await confirmed(t);
  const r0 = revOf(z, '0xgate');
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1, buttons: [] } })).ok, true);
  assert.ok(revOf(z, '0xgate') > r0, 'a new rev');
  assert.equal(peopleOf(z, '0xgate'), true, 'a mark that names buttons: still People\'s');
  assert.deepEqual(stateList(z), ['0xgate']);
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  assert.equal(peopleOf(z, '0xgate'), false, 'set up again: the owner confirms again');
  assert.deepEqual(stateList(z), [], 'the retained state no longer lists it');
});

test('carry: a mark that names buttons but changes the press, the sensor, or OPEN to step drops it', async (t) => {
  const { z } = await confirmed(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xside': gateRow('0xside', 'Side gate', { sensor: SENSOR2 }),
    '0xback': gateRow('0xback', 'Back gate', { input: 'open', sensor: SENSOR2 }),
  }, ['0xgate', '0xside', '0xback']);
  z.devices['0xback'] = { name: 'Back gate', ieeeAddr: '0xback', isDevice: () => true, isGroup: () => false };
  assert.deepEqual(stateList(z), ['0xgate', '0xside', '0xback']);
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 2, buttons: [] } })).ok, true);
  assert.equal(peopleOf(z, '0xgate'), false, 'a longer press');
  assert.equal((await markGate(z, '0xside', { gate: { input: 'step', sensor: { ...SENSOR2, closedValue: false }, pressSeconds: 1, buttons: [] } })).ok, true);
  assert.equal(peopleOf(z, '0xside'), false, 'the sensor read the other way');
  assert.equal((await markGate(z, '0xback', { gate: { input: 'step', sensor: SENSOR2, pressSeconds: 1, buttons: [] } })).ok, true);
  assert.equal(peopleOf(z, '0xback'), false, 'OPEN to step-by-step');
  assert.deepEqual(stateList(z), []);
});

test('carry: a setup step\'s mark of one gate while another has a rename pending: the marked one asks again, the other keeps it', async (t) => {
  const { z } = await confirmed(t, {
    '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
    '0xside': gateRow('0xside', 'Side gate', { sensor: SENSOR2 }),
  }, ['0xgate', '0xside']);
  z.devices['0xside'].name = 'Back gate'; // pending until the next publish
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  assert.equal(z.engine.gates.gates.get('0xside').name, 'Back gate', 'the rename went in with the mark');
  assert.equal(peopleOf(z, '0xgate'), false, 'the marked gate asks again');
  assert.equal(peopleOf(z, '0xside'), true, 'the renamed one keeps it');
  assert.deepEqual(stateList(z), ['0xside']);
  assert.equal(z.engine.people.commitDepth, 0);
  assert.equal(z.engine.people.commitMarked.size, 0);
});

test('carry: a removed gate drops it; the retained state no longer lists it', async (t) => {
  const { z } = await confirmed(t);
  assert.equal((await markGate(z, '0xgate', { removed: true })).ok, true);
  assert.equal(z.engine.gates.gates.has('0xgate'), false);
  assert.deepEqual(stateList(z), []);
  assert.deepEqual(z.engine.peopleGates(), []);
  assert.equal(z.engine.people.autoClose['0xgate'], undefined, 'nothing kept for it');
  assert.equal(keptAutoClose(z)['0xgate'], undefined);
});

test('carry: a setup step\'s mark, then a rename: still asked again, nothing kept for the old rev', async (t) => {
  const { z } = await confirmed(t);
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  assert.equal(peopleOf(z, '0xgate'), false, 'set up again');
  assert.equal(z.engine.people.autoClose['0xgate'], undefined, 'dropped');
  assert.equal(keptAutoClose(z)['0xgate'], undefined, 'and from the file');
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate', 'renamed');
  assert.equal(peopleOf(z, '0xgate'), false, 'a rename brings no confirmation back');
  assert.deepEqual(stateList(z), []);
});

test('carry: a confirmation at a rev the gate no longer has never moves to its next one', async (t) => {
  const { z } = await confirmed(t);
  z.engine.people.autoClose['0xgate'] = revOf(z, '0xgate') - 1; // as a file from before a change
  assert.equal(peopleOf(z, '0xgate'), false);
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate', 'renamed');
  assert.equal(peopleOf(z, '0xgate'), false, 'not moved to the new rev');
  assert.equal(z.engine.people.autoClose['0xgate'], undefined, 'dropped');
});

test('carry: a gate set up from scratch after its history was lost never lands on the confirmed rev', async (t) => {
  const { z } = await confirmed(t);
  assert.equal(revOf(z, '0xgate'), 1);
  await z.engine.stop();
  // Its history lost (a gates file from before it was set up, an empty broker); People's file kept.
  fs.writeFileSync(path.join(z.dir, G.GATES_FILE), JSON.stringify({ v: 1, gates: {}, removed: {}, pin: null }));
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(z2.engine.people.autoClose['0xgate'], 1, 'People\'s file still has it');
  assert.equal((await markGate(z2, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  assert.equal(revOf(z2, '0xgate'), 2, 'above the confirmed rev');
  assert.equal(peopleOf(z2, '0xgate'), false, 'the owner confirms again');
  assert.equal(z2.engine.people.autoClose['0xgate'], undefined);
});

test('carry: a same-content put-right that lands on a stale confirmed rev drops it', async (t) => {
  const { z } = await confirmed(t);
  await z.engine.stop();
  // People's file newer than the gates file: confirmed at 5, the gate kept at 1.
  const file = path.join(z.dir, P.PEOPLE_FILE);
  fs.writeFileSync(file, JSON.stringify({ ...JSON.parse(fs.readFileSync(file, 'utf8')), autoClose: { '0xgate': 5 } }));
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(revOf(z2, '0xgate'), 1);
  // The broker hands over our copy as it is, at rev 5: taken as it is.
  z2.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...JSON.parse(z2.at('zigdash/gates/0xgate')), rev: 5 }));
  assert.equal(revOf(z2, '0xgate'), 5, 'the put-right took the broker\'s rev');
  assert.equal(peopleOf(z2, '0xgate'), false);
  assert.equal(z2.engine.people.autoClose['0xgate'], undefined);
});

test('carry: a gate new in a commit drops a confirmation at its rev too', async (t) => {
  const { z } = await confirmed(t);
  // As if the gate had gone without a commit, its confirmation left.
  z.engine.gates.gates.delete('0xgate');
  assert.equal(z.engine.people.autoClose['0xgate'], 1);
  addGate(z, '0xgate', 'Gate', { sensor: SENSOR });
  assert.equal(revOf(z, '0xgate'), 1);
  assert.equal(peopleOf(z, '0xgate'), false);
  assert.equal(z.engine.people.autoClose['0xgate'], undefined);
});

test('carry: a confirmation at a rev too big to count from leaves the gate\'s revs as they were', async (t) => {
  const { z } = await confirmed(t);
  await z.engine.stop();
  const file = path.join(z.dir, P.PEOPLE_FILE);
  fs.writeFileSync(file, JSON.stringify({ ...JSON.parse(fs.readFileSync(file, 'utf8')), autoClose: { '0xgate': 2 ** 53 } }));
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.equal((await markGate(z2, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  assert.equal(revOf(z2, '0xgate'), 2);
});

test('carry: a no-file start adopts every gate unconfirmed', async (t) => {
  const { z } = await confirmed(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR, rev: 2 }) });
  assert.equal(z.engine.people.autoClose['0xgate'], 2);
  await z.engine.stop();
  fs.unlinkSync(path.join(z.dir, G.GATES_FILE)); // the PIN reset
  const z2 = fakeZ2m(t, { dir: z.dir, noFile: true });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  // The broker's copy is one rev behind (a publish lost): adopted above the confirmed rev all the same.
  z2.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 1, ieee: '0xgate', name: 'Gate', input: 'step', kind: 'relay', sensor: SENSOR, pressSeconds: 2 }));
  t.mock.timers.tick(5001);
  assert.equal(revOf(z2, '0xgate'), 3, 'above the confirmed rev');
  assert.equal(z2.engine.gates.gates.get('0xgate').sensor.ieee, '0xdoor', 'with its sensor');
  assert.equal(peopleOf(z2, '0xgate'), false, 'the owner confirms again');
  assert.deepEqual(z2.engine.peopleHeld(), []);
  assert.deepEqual(z2.engine.people.autoClose, {});
  assert.deepEqual(keptAutoClose(z2), {});
  assert.deepEqual(stateList(z2), []);
});

test('carry: a no-file adopt whose People save fails stays unconfirmed after a restart', async (t) => {
  const { z } = await confirmed(t, { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR, rev: 2 }) });
  await z.engine.stop();
  fs.unlinkSync(path.join(z.dir, G.GATES_FILE));
  const z2 = fakeZ2m(t, { dir: z.dir, noFile: true });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  z2.engine.peopleSave = () => { throw new Error('disk full'); };
  z2.mqttIn('zigdash/gates/0xgate', JSON.stringify({ v: 1, rev: 1, ieee: '0xgate', name: 'Gate', input: 'step', kind: 'relay', sensor: SENSOR, pressSeconds: 2 }));
  t.mock.timers.tick(5001);
  assert.ok(z2.logs.some((l) => /people: save: disk full/.test(l)));
  assert.equal(keptAutoClose(z2)['0xgate'], 2, 'the file kept the confirmation');
  await z2.engine.stop();
  const z3 = fakeZ2m(t, { dir: z.dir });
  z3.engine.mqttConnect = () => fakeRelay();
  await z3.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(revOf(z3, '0xgate'), 3);
  assert.equal(peopleOf(z3, '0xgate'), false, 'never the confirmed rev');
});

test('carry: a People save that fails at a carry keeps it until a restart, then the owner confirms again', async (t) => {
  const { z } = await confirmed(t);
  const save = z.engine.peopleSave;
  z.engine.peopleSave = () => { throw new Error('disk full'); };
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  z.engine.peopleSave = save;
  assert.ok(z.logs.some((l) => /people: save: disk full/.test(l)));
  assert.equal(peopleOf(z, '0xgate'), true, 'carried in memory');
  assert.equal(keptAutoClose(z)['0xgate'], 1, 'the file kept the old rev');
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.devices['0xgate'].name = 'Front gate';
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(peopleOf(z2, '0xgate'), false, 'fails closed');
});

test('carry: a People save that fails at a drop still tells the state and the list; after a restart the gate stays off People', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  t.mock.timers.tick(2000);
  const pushed = pushes(relay, pub).length;
  const save = z.engine.peopleSave;
  z.engine.peopleSave = () => { throw new Error('disk full'); };
  assert.equal((await markGate(z, '0xgate', { gate: { input: 'step', sensor: SENSOR, pressSeconds: 1 } })).ok, true);
  z.engine.peopleSave = save;
  assert.ok(z.logs.some((l) => /people: save: disk full/.test(l)));
  assert.equal(peopleOf(z, '0xgate'), false);
  assert.deepEqual(stateList(z), [], 'the state told without it');
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, pushed + 1, 'the list told');
  assert.equal(keptAutoClose(z)['0xgate'], 1, 'the file kept the old rev');
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.ok(revOf(z2, '0xgate') > 1);
  assert.equal(peopleOf(z2, '0xgate'), false, 'the old rev holds for no gate');
});

test('carry: a rename made while the Engine was stopped carries at the next start', async (t) => {
  const { z } = await confirmed(t);
  const r0 = revOf(z, '0xgate');
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.devices['0xgate'].name = 'Front gate';
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  t.mock.timers.tick(30000);
  assert.equal(z2.engine.gates.gates.get('0xgate').name, 'Front gate', 'renamed after the start');
  assert.ok(revOf(z2, '0xgate') > r0);
  assert.equal(z2.engine.people.autoClose['0xgate'], revOf(z2, '0xgate'), 'moved to the new rev');
  assert.equal(peopleOf(z2, '0xgate'), true);
  assert.deepEqual(stateList(z2), ['0xgate']);
});

test('carry: People\'s reads throwing never stop a gate commit; the state and the list are told again after it', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  t.mock.timers.tick(2000);
  const pushed = pushes(relay, pub).length;
  const states = z.all('zigdash/people/state').length;
  const key = z.engine.peopleGatesKey;
  let calls = 0;
  z.engine.peopleGatesKey = function () {
    calls += 1;
    if (calls === 1) throw new Error('boom');
    return key.call(this);
  };
  z.engine.gatesCommit((s) => { s.pin = { salt: 'c2FsdA==', iter: 1000, hash: 'aGFzaA==' }; });
  assert.equal(z.engine.gates.pin.hash, 'aGFzaA==', 'the commit went in');
  assert.ok(z.logs.some((l) => /people: gates: boom/.test(l)));
  assert.equal(z.engine.people.commitDepth, 0);
  assert.equal(z.engine.people.commitMarked.size, 0);
  assert.equal(z.all('zigdash/people/state').length, states + 1, 'the state told again');
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, pushed + 1, 'the list told again');
  assert.equal(peopleOf(z, '0xgate'), true);
});

test('carry: kept across an Engine restart', async (t) => {
  const { z } = await confirmed(t);
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  const rev = revOf(z, '0xgate');
  await z.engine.stop();
  const z2 = fakeZ2m(t, { dir: z.dir });
  z2.devices['0xgate'].name = 'Front gate';
  z2.engine.mqttConnect = () => fakeRelay();
  await z2.engine.start();
  t.mock.timers.tick(2001);
  assert.equal(z2.engine.people.autoClose['0xgate'], rev);
  assert.equal(peopleOf(z2, '0xgate'), true);
  assert.deepEqual(stateList(z2), ['0xgate']);
});

test('carry: a rename while People is off keeps it for when People is on again', async (t) => {
  const { z } = await confirmed(t);
  turnOff(z);
  z.devices['0xgate'].name = 'Front gate';
  t.mock.timers.tick(30000);
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate');
  assert.equal(z.engine.people.autoClose['0xgate'], revOf(z, '0xgate'), 'carried while off');
  turnOn(z);
  assert.equal(peopleOf(z, '0xgate'), true);
  assert.deepEqual(stateList(z), ['0xgate']);
});

test('carry: a PIN set with a rename pending keeps it (the rename commits inside the PIN\'s)', async (t) => {
  const { z } = await confirmed(t);
  const r0 = revOf(z, '0xgate');
  z.devices['0xgate'].name = 'Front gate';
  z.engine.gatesCommit((s) => { s.pin = { salt: 'c2FsdA==', iter: 1000, hash: 'aGFzaA==' }; });
  assert.ok(revOf(z, '0xgate') > r0, 'renamed inside');
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate');
  assert.equal(peopleOf(z, '0xgate'), true);
  assert.equal(z.engine.people.commitDepth, 0);
});

test('carry: a put-right with a rename pending keeps it, and the verifier gets one push, never people: false', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  t.mock.timers.tick(2000); // past the confirmation's push
  const pushed = pushes(relay, pub).length;
  const copy = () => JSON.parse(z.at('zigdash/gates/0xgate'));
  z.devices['0xgate'].name = 'Front gate';
  z.mqttIn('zigdash/gates/0xgate', JSON.stringify({ ...copy(), rev: 9, pressSeconds: 3 }));
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate');
  assert.equal(z.engine.gates.gates.get('0xgate').pressSeconds, 1, 'put right');
  assert.equal(peopleOf(z, '0xgate'), true);
  t.mock.timers.tick(5000);
  const after = pushes(relay, pub).slice(pushed);
  assert.equal(after.length, 1);
  assert.deepEqual(after[0].b.gates, [{ key: '0xgate', name: 'Front gate', input: 'step', autoClose: true, people: true }]);
});

test('carry: a nested rename whose write fails leaves the depth at 0; the next rename carries and goes up', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  t.mock.timers.tick(2000);
  const pushed = pushes(relay, pub).length;
  const write = z.engine.gatesWriteFile;
  let writes = 0;
  z.engine.gatesWriteFile = function (next) {
    writes += 1;
    if (writes === 2) throw new Error('disk full'); // the nested rename's
    return write.call(this, next);
  };
  z.devices['0xgate'].name = 'Front gate';
  z.engine.gatesCommit((s) => { s.pin = { salt: 'c2FsdA==', iter: 1000, hash: 'aGFzaA==' }; });
  assert.equal(writes, 2);
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Gate', 'the rename wasn\'t saved');
  assert.equal(z.engine.people.commitDepth, 0, 'back to 0');
  const states = z.all('zigdash/people/state').length;
  t.mock.timers.tick(30000); // the 30 s pass tries the rename again
  assert.equal(z.engine.gates.gates.get('0xgate').name, 'Front gate');
  assert.equal(peopleOf(z, '0xgate'), true, 'carried');
  assert.equal(z.all('zigdash/people/state').length, states, 'the same list: not republished');
  const after = pushes(relay, pub).slice(pushed);
  assert.equal(after.length, 1);
  assert.equal(after[0].b.gates[0].name, 'Front gate');
});

test('carry: peoplePublishState throwing doesn\'t turn a saved mark into a failed one', async (t) => {
  const { z } = await confirmed(t);
  z.engine.peoplePublishState = () => { throw new Error('boom'); };
  const answer = await markGate(z, '0xgate', { removed: true });
  assert.equal(answer.ok, true);
  assert.equal(z.engine.gates.gates.has('0xgate'), false);
  assert.ok(z.logs.some((l) => /people: state: boom/.test(l)));
});

test('carry: a throw in publishGates after the swap still carries', async (t) => {
  const { z } = await confirmed(t);
  const publish = z.engine.publishGates;
  z.engine.publishGates = () => { throw new Error('boom'); };
  assert.throws(() => z.engine.gatesCommit((s) => { const g = s.gates.get('0xgate'); g.name = 'Front gate'; g.rev += 1; }), /boom/);
  z.engine.publishGates = publish;
  assert.equal(z.engine.people.autoClose['0xgate'], revOf(z, '0xgate'));
  assert.equal(peopleOf(z, '0xgate'), true);
  assert.equal(z.engine.people.commitDepth, 0);
});

test('carry: a commit that throws before the swap changes nothing and tells nobody', async (t) => {
  const { z, relay, pub } = await confirmed(t);
  t.mock.timers.tick(2000);
  const pushed = pushes(relay, pub).length;
  const states = z.all('zigdash/people/state').length;
  z.engine.gatesWriteFile = () => { throw new Error('disk full'); };
  assert.throws(() => z.engine.gatesCommit((s) => { s.gates.delete('0xgate'); }), /disk full/);
  assert.equal(peopleOf(z, '0xgate'), true);
  assert.equal(z.all('zigdash/people/state').length, states);
  t.mock.timers.tick(5000);
  assert.equal(pushes(relay, pub).length, pushed);
  assert.equal(z.engine.people.commitDepth, 0);
});

// ---------- a press is late from the tap; a step-by-step gate with no sensor ----------

test('late counts from the tap: 10 s after it the relay closes no more, however late the message itself was sent', async (t) => {
  const { z, press, result } = await peopleReady(t);
  const tapped = Date.now();
  t.mock.timers.tick(10001);
  press({ at: tapped });
  assert.equal(result().why, 'late');
  press({ at: tapped + 1 });
  z.device('0xgate', { state: 'ON' });
  assert.equal(result().ok, true, 'just at 10 s');
  t.mock.timers.tick(61000);
  press({ at: Date.now() + 2001 });
  assert.equal(result().why, 'late', 'over 2 s ahead');
});

const TAPS = {
  '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }),
  '0xside': gateRow('0xside', 'Side gate'),
};
/** Every ON that 0xside is sent. */
const sideOns = (z) => {
  const ons = [];
  z.engine.mqtt.onMessage = (topic, buf) => { if (/Side gate/.test(topic) && /ON/.test(buf.toString())) ons.push(topic); };
  return ons;
};

test('tap: a step-by-step gate with no sensor is told as tap, with people false, and only to a verifier that asks', async (t) => {
  const { z, relay } = await ready(t, { gates: {
    ...TAPS,
    '0xopen': gateRow('0xopen', 'Open', { input: 'open' }),
    '0xnew': gateRow('0xnew', 'New', { sensor: { ...SENSOR, closedValue: null } }), // a sensor not learnt yet
    '0xlost': gateRow('0xlost', ''), // adopted from a copy that couldn't be read
    '0xtrig': gateRow('0xtrig', 'Trigger', { kind: 'trigger' }),
  } });
  turnOn(z);
  const pong = (b) => { t.mock.timers.tick(1000); send(relay, down('ping', b)); return ups(z, relay).filter((u) => u.t === 'pong').at(-1).b.gates; };
  assert.deepEqual(pong({}).filter((g) => 'tap' in g), [], 'an older verifier');
  const asked = pong({ taps: true });
  assert.deepEqual(asked.filter((g) => 'tap' in g), [{ key: '0xside', name: 'Side gate', input: 'step', autoClose: false, people: false, tap: true }]);
  assert.equal(asked.length, 6);
  assert.deepEqual(pong({ taps: 1 }).filter((g) => 'tap' in g), [], 'only true');
});

test('tap: a push follows the last ping, and one goes up when the gate gets a sensor', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xside': TAPS['0xside'] } });
  turnOn(z);
  const pub = enginePubOf(z);
  send(relay, down('ping', { taps: true }));
  assert.equal(ups(z, relay).at(-1).b.gates[0].tap, true);
  t.mock.timers.tick(3000);
  z.engine.gatesCommit((s) => { s.gates.set('0xside', { ...s.gates.get('0xside'), sensor: SENSOR, rev: 2 }); });
  assert.deepEqual(pushes(relay, pub).at(-1).b.gates, [{ key: '0xside', name: 'Side gate', input: 'step', autoClose: false, people: false }]);
  t.mock.timers.tick(3000);
  z.engine.gatesCommit((s) => { s.gates.set('0xside', { ...s.gates.get('0xside'), sensor: null, rev: 3 }); });
  assert.equal(pushes(relay, pub).at(-1).b.gates[0].tap, true);
});

test('tap: pressed with expect any, again after 3 s and not 60, never with closed', async (t) => {
  const { z, press, result } = await peopleReady(t, TAPS);
  const ons = sideOns(z);
  press({ gate: '0xside' });
  assert.equal(result().why, 'not_people', 'closed: what an older verifier and a pass send');
  const tap = (b) => { press({ gate: '0xside', expect: 'any', ...b }); z.device('0xside', { state: 'ON' }); return result(); };
  assert.equal(tap().ok, true);
  t.mock.timers.tick(2999);
  assert.equal(tap().why, 'busy');
  t.mock.timers.tick(1);
  assert.equal(tap().ok, true);
  assert.equal(ons.length, 2);
  t.mock.timers.tick(3000);
  assert.equal(tap({ at: Date.now() - 10001 }).why, 'late');
  assert.equal(tap({ id: 'one' }).ok, true);
  assert.equal(tap({ id: 'one' }).ok, true, 'its answer again');
  assert.equal(ons.length, 3, 'and no second press');
  const row = z.engine.gates.hist.e.filter((e) => e.k === 'p').at(-1);
  assert.deepEqual([row.h, row.p, row.n], ['people', 1, 'Dana']);
});

test('tap: its notice says pressed, not opened, once to each phone, and a mute holds', async (t) => {
  const { z, press, result } = await peopleReady(t, { ...TAPS, '0xopen': gateRow('0xopen', 'Open', { input: 'open' }) });
  const n = await withNotices(t, z);
  press({ gate: '0xside', expect: 'any' });
  z.device('0xside', { state: 'ON' });
  assert.equal(result().ok, true);
  const sent = n.sent();
  assert.deepEqual(kinds(sent), ['p1:gatePressed', 'p2:gatePressed']);
  assert.deepEqual([sent[0].device, sent[0].name, sent[0].by, sent[0].via], ['0xside', 'Side gate', 'Dana', 'people']);
  t.mock.timers.tick(4000);
  press({ gate: '0xside', expect: 'any' });
  t.mock.timers.tick(4000); // no answer from the relay: it may have moved
  assert.equal(result().why, 'not_pressed');
  assert.deepEqual(kinds(n.sent()), ['p1:gatePressed', 'p2:gatePressed']);
  setting(z, { mute: { person: 'dana1', on: true } });
  t.mock.timers.tick(4000);
  press({ gate: '0xside', expect: 'any' });
  z.device('0xside', { state: 'ON' });
  assert.equal(result().ok, true);
  assert.deepEqual(n.sent(), []);
});

test('gate-set.mjs, at an installation: the message that the hub takes at home, and nobody else\'s', async (t) => {
  const { message, main } = await import('../gate-set.mjs');
  const { z, relay } = await telling(t, { tell: false });
  const file = path.join(z.dir, 'zigdash-remote.json');
  const state = () => JSON.parse(z.at('zigdash/people/state'));
  assert.deepEqual([state().tells, state().autoClose], [undefined, []]);
  t.mock.timers.tick(1000);
  const said = main([z.dir, '0xgate', '--tell', 'on', '--closes', 'on']);
  assert.ok(!said.includes(homeKey.toString('base64')) && !said.includes('0xgate'), 'sealed');
  z.mqttIn('zigdash/people/set', said);
  assert.deepEqual([state().tells, state().autoClose], [['0xgate'], ['0xgate']]);
  send(relay, down('ping', { taps: true }));
  assert.deepEqual(ups(z, relay).filter((m) => m.t === 'pong').at(-1).b.gates.map((g) => [g.key, g.people, g.sensor]), [['0xgate', true, true], ['0xside', false, undefined]]);
  t.mock.timers.tick(1000);
  z.mqttIn('zigdash/people/set', main([z.dir, '0xgate', '--closes', 'off']));
  assert.deepEqual([state().tells, state().autoClose], [['0xgate'], []], 'only what was said changes');
  // Another Home's key, and one that waited too long.
  t.mock.timers.tick(1000);
  z.mqttIn('zigdash/people/set', message(crypto.randomBytes(32), { autoClose: { gate: '0xgate', on: true } }));
  const old = message(homeKey, { autoClose: { gate: '0xgate', on: true } });
  t.mock.timers.tick(5 * 60000 + 1);
  z.mqttIn('zigdash/people/set', old);
  assert.deepEqual(state().autoClose, []);
  for (const argv of [[], [z.dir], [z.dir, '0xgate'], [z.dir, '0xgate', '--closes'], [z.dir, '0xgate', '--closes', 'yes'], [z.dir, '0xgate', '--close', 'on'], [z.dir, '0xgate', 'more', '--tell', 'on']]) assert.throws(() => main(argv), /gate-set.mjs/, argv.join(' '));
  assert.throws(() => main([path.dirname(file) + '-none', '0xgate', '--tell', 'on']), /Remote control/);
});

test('gate-set.mjs --tell on says so where Zigbee2MQTT\'s availability is off', async (t) => {
  const { isAvailabilityOn } = await import('../gate-set.mjs');
  const { z } = await telling(t, { tell: false });
  const file = path.join(z.dir, 'configuration.yaml'), run = (...argv) => {
    const { status, stdout, stderr } = require('child_process').spawnSync(process.execPath, [path.join(__dirname, '..', 'gate-set.mjs'), ...argv, z.dir, '0xgate'], { encoding: 'utf8' });
    return [status, stdout.length > 0, /availability is off/.test(stderr)];
  };
  assert.equal(isAvailabilityOn(z.dir), null);
  assert.deepEqual(run('--tell', 'on'), [0, true, false], 'no settings to read: nothing is said');
  for (const [text, on] of [
    ['mqtt:\n  base_topic: zigbee2mqtt\n', false],
    ['availability:\n  enabled: false\nfrontend:\n  enabled: true\n', false],
    ['availability: {}\nfrontend:\n  enabled: true\n', false],
    ["devices:\n  '0xgate':\n    friendly_name: Gate\n    availability:\n      enabled: true\n", false],
    ['frontend:\n  enabled: true\navailability:\n  active:\n    timeout: 10\n  enabled: true\n', true],
  ]) {
    fs.writeFileSync(file, text);
    assert.equal(isAvailabilityOn(z.dir), on, text);
  }
  assert.deepEqual(run('--tell', 'on'), [0, true, false]);
  fs.writeFileSync(file, 'availability:\n  enabled: false\n');
  assert.deepEqual([run('--tell', 'on'), run('--tell', 'off'), run('--closes', 'on')], [[0, true, true], [0, true, false], [0, true, false]]);
});

test('gate-set.mjs: People turned on with the server\'s key, never over an owner\'s, and off again', async (t) => {
  const { main } = await import('../gate-set.mjs');
  const { z } = await ready(t, { gates: TAPS });
  const state = () => JSON.parse(z.at('zigdash/people/state')), other = 'B'.repeat(43);
  assert.throws(() => main([z.dir, '--engine']), /People is off/);
  z.mqttIn('zigdash/people/set', main([z.dir, '--people', servicePub]));
  assert.equal(state().on, true);
  assert.equal(main([z.dir, '--engine']), state().enginePub);
  assert.throws(() => main([z.dir, '--people', other]), /its owner turned it on/);
  assert.ok(main([z.dir, '--people', servicePub]), 'the same again');
  t.mock.timers.tick(1000);
  z.mqttIn('zigdash/people/set', main([z.dir, '--people', 'off']));
  assert.equal(state().on, false);
  for (const argv of [[z.dir, '--people'], [z.dir, '--people', 'on'], [z.dir, '--people', servicePub, '--engine'], [z.dir, '0xside', '--people', 'off'], [z.dir, '--people', 'off', '--tell', 'on'], ['--engine']]) assert.throws(() => main(argv), /node gate-set.mjs/, argv.join(' '));
});

test('tap: within the same caps', async (t) => {
  const { z, press, result } = await peopleReady(t, TAPS);
  const ons = sideOns(z);
  for (let i = 0; i < 12; i++) { t.mock.timers.tick(4000); press({ gate: '0xside', expect: 'any' }); z.device('0xside', { state: 'ON' }); assert.equal(result().ok, true); }
  t.mock.timers.tick(4000);
  press({ gate: '0xside', expect: 'any' });
  assert.equal(result().why, 'limit');
  assert.equal(ons.length, 12);
});

test('tap: any is refused on every other gate, also one that got its sensor after the verifier heard of it', async (t) => {
  const { z, press, result } = await peopleReady(t, { ...TAPS, '0xopen': gateRow('0xopen', 'Open', { input: 'open' }) });
  const ons = sideOns(z);
  for (const gate of ['0xgate', '0xopen', '0xnone']) { press({ gate, expect: 'any' }); assert.equal(result().why, 'refused', gate); }
  z.engine.gatesCommit((s) => { s.gates.set('0xside', { ...s.gates.get('0xside'), sensor: SENSOR, rev: 2 }); });
  press({ gate: '0xside', expect: 'any' });
  assert.equal(result().why, 'refused');
  assert.equal(ons.length, 0);
});

// ---------- a gate that we installed tells when it opens or closes (`states`, issue #83 of ZigGate) ----------

/** The time moves on in small steps: a timer set while it does is due from then, as a real one. */
const pass = (t, ms) => { for (let left = ms, by = ms > 60001 ? 1000 : 1; left > 0; left -= by) t.mock.timers.tick(Math.min(left, by)); };
const told = (z, relay) => ups(z, relay).filter((m) => m && m.t === 'states');
/** The sensor's report, heard now; [cached]: what Zigbee2MQTT has of it besides. */
const report = (z, closed, cached) => {
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  if (cached !== undefined) z.cached = cached;
  z.device('0xdoor', { contact: closed });
};
/** A hub with one gate with a sensor that reads closed, and one with none; People on, and the first tells unless [tell] is false. */
async function telling(t, { tell = true, over = {}, retained = {}, ...opts } = {}) {
  const got = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR, ...over }), '0xside': gateRow('0xside', 'Side gate') }, ...opts });
  wired(got.z);
  got.z.engine.mqtt.retainedMessages = Object.fromEntries(Object.entries(retained).map(([topic, payload]) => [topic, { payload }]));
  report(got.z, true);
  turnOn(got.z);
  if (tell) setting(got.z, { tell: { gate: '0xgate', on: true } });
  return got;
}
/** The stand-in's clock in place of the real one, and its cache. */
function wired(z) {
  z.cached = undefined;
  z.engine.peopleMono = () => Date.now();
  z.engine.stateCache = { get: (d) => (d === z.devices['0xdoor'] ? z.cached : undefined) };
}
const gatesOf = (m) => m.b.gates;
/** Zigbee2MQTT publishes a device's availability: it keeps it, then tells its extensions. */
function available(z, name, payload) {
  const topic = `zigbee2mqtt/${name}/availability`;
  z.engine.mqtt.retainedMessages[topic] = { topic: `${name}/availability`, payload, options: {} };
  z.engine.onPublished({ topic, payload });
}

test('states: a hub that nobody set so tells nothing, and its pong, push, state and file are as before', async (t) => {
  const { z, relay } = await telling(t, { tell: false });
  report(z, false);
  pass(t, 10 * 60000);
  relay.emit('connect');
  z.mqttIn('zigdash/automations/meta', JSON.stringify({ timezone: 'Asia/Jerusalem' }));
  available(z, 'Gate sensor', '{"state":"offline"}');
  setting(z, { autoClose: { gate: '0xgate', on: true } });
  send(relay, down('ping', { taps: true }));
  assert.deepEqual(ups(z, relay).map((m) => m.t), ['gates', 'pong']);
  for (const m of ups(z, relay)) for (const g of m.b.gates) assert.deepEqual(Object.keys(g).filter((k) => ['sensor', 'link', 'tz'].includes(k)), []);
  assert.equal('tells' in JSON.parse(z.at('zigdash/people/state')), false);
  assert.equal('tells' in JSON.parse(fs.readFileSync(path.join(z.dir, P.PEOPLE_FILE), 'utf8')), false);
  assert.equal(z.engine.people.tellTimer, null);
});

test('states: once set, its lists have sensor, link and tz, and it tells: at once, at each change, and every 60 s', async (t) => {
  const { z, relay } = await telling(t);
  assert.deepEqual(told(z, relay).map((m) => [m.v, m.at, gatesOf(m), m.opts]), [[1, told(z, relay)[0].at, [{ key: '0xgate', state: 'closed' }], { qos: 1, retain: false }]]);
  assert.deepEqual(JSON.parse(z.at('zigdash/people/state')).tells, ['0xgate']);
  z.mqttIn('zigdash/automations/meta', JSON.stringify({ timezone: 'Asia/Jerusalem' }));
  pass(t, 2000);
  const push = ups(z, relay).filter((m) => m.t === 'gates').at(-1);
  assert.deepEqual(push.b.gates.map((g) => [g.key, g.sensor, g.link, g.tz]), [['0xgate', true, 'zigbee', 'Asia/Jerusalem'], ['0xside', undefined, undefined, undefined]]);
  send(relay, down('ping', { taps: true }));
  assert.deepEqual(ups(z, relay).at(-1).b.gates, [
    { key: '0xgate', name: 'Gate', input: 'step', autoClose: false, people: false, sensor: true, link: 'zigbee', tz: 'Asia/Jerusalem' },
    { key: '0xside', name: 'Side gate', input: 'step', autoClose: false, people: false, tap: true },
  ]);

  pass(t, 30000);
  assert.equal(told(z, relay).length, 1);
  report(z, false);
  const at = Date.now();
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'open', since: at }]);
  report(z, false);
  pass(t, 59999);
  assert.equal(told(z, relay).length, 2, 'the same again is no change');
  pass(t, 1);
  assert.equal(told(z, relay).length, 3);
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'open', since: at }], 'since the change');
  pass(t, 5 * 60000);
  assert.equal(told(z, relay).length, 8);
  const ats = told(z, relay).map((m) => m.at);
  assert.deepEqual(ats, [...new Set(ats)].sort((a, b) => a - b));
});

test('states: what was offline before this Engine started is told from its first message on', async (t) => {
  const { z, relay } = await telling(t, { retained: { 'zigbee2mqtt/Gate/availability': '{"state":"offline"}', 'zigbee2mqtt/Side gate/availability': 'offline', 'zigbee2mqtt/Gate sensor/availability': '{"state":"online"}' } });
  assert.deepEqual(gatesOf(told(z, relay)[0]), [{ key: '0xgate', state: 'closed', wrong: ['relay'] }]);
  delete z.engine.mqtt.retainedMessages; // a Zigbee2MQTT that has no such list: nothing is known of it
  pass(t, 60000);
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'closed' }]);
});

test('states: several changes within 2 s: the first at once, then the last', async (t) => {
  const { z, relay } = await telling(t);
  pass(t, 10000);
  report(z, false);
  pass(t, 500);
  report(z, true);
  pass(t, 500);
  report(z, false);
  pass(t, 500);
  report(z, true);
  const last = Date.now();
  pass(t, 499);
  assert.equal(told(z, relay).length, 2);
  pass(t, 1);
  assert.deepEqual(told(z, relay).slice(1).map((m) => gatesOf(m)[0].state), ['open', 'closed']);
  assert.equal(gatesOf(told(z, relay).at(-1))[0].since, last);
});

test('states: a sensor that is too old, offline, low or gone: unknown, as soon as that is so; and since only after it was seen again', async (t) => {
  const { z, relay } = await telling(t);
  const state = () => { pass(t, 2000); return gatesOf(told(z, relay).at(-1))[0]; };
  // Too old: 3 hours after it was last heard, to the millisecond, not at the next 60 s.
  pass(t, 30000);
  z.devices['0xdoor'].zh.lastSeen = Date.now() - 3 * 3600000 + 40000;
  z.engine.peopleStatesLook();
  const n = told(z, relay).length;
  pass(t, 29999); // the 60 s message comes meanwhile: still closed
  assert.equal(gatesOf(told(z, relay).at(-1))[0].state, 'closed');
  pass(t, 10001);
  assert.equal(gatesOf(told(z, relay).at(-1))[0].state, 'closed');
  pass(t, 1);
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'unknown' }]);
  assert.equal(told(z, relay).length, n + 2);
  report(z, false);
  assert.deepEqual(state(), { key: '0xgate', state: 'open' }, 'when it opened isn\'t known');

  const say = (payload, name = 'Gate sensor') => available(z, name, payload);
  say('{"state":"offline"}', 'Another');
  assert.deepEqual(state(), { key: '0xgate', state: 'open' });
  say('{"state":"offline"}', 'Gate');
  assert.deepEqual(state(), { key: '0xgate', state: 'open', wrong: ['relay'] }, 'its relay: the sensor still knows');
  say('{"state":"offline"}');
  assert.deepEqual(state(), { key: '0xgate', state: 'unknown', wrong: ['relay', 'sensor'] });
  say('{"state":"online"}', 'Gate');
  assert.deepEqual(state(), { key: '0xgate', state: 'unknown', wrong: ['sensor'] }, 'told though its state is the same');
  say('{"state":"online"}');
  for (const [off, on] of [['{"state":"offline"}', '{"state":"online"}'], ['offline', 'online']]) {
    say(off);
    assert.equal(state().state, 'unknown');
    say(on);
    assert.deepEqual(state(), { key: '0xgate', state: 'open' });
  }

  for (const low of [{ battery: 19 }, { battery_low: true }, { battery: 0 }]) {
    report(z, false, low);
    assert.deepEqual(state(), { key: '0xgate', state: 'unknown', wrong: ['battery'] }, JSON.stringify(low));
    report(z, false, { battery: 20, battery_low: false });
    assert.deepEqual(state(), { key: '0xgate', state: 'open' });
  }

  // Zigbee2MQTT has it no more.
  const door = z.devices['0xdoor'];
  delete z.devices['0xdoor'];
  z.engine.onPublished({ topic: 'zigbee2mqtt/bridge/devices', payload: '[]' });
  assert.equal(state().state, 'unknown');
  z.devices['0xdoor'] = door;
  z.engine.onPublished({ topic: 'zigbee2mqtt/bridge/devices', payload: '[]' });
  assert.equal(state().state, 'open');
  // The hub's clock went back: a sensor heard in the future is not fresh.
  door.zh.lastSeen = Date.now() + 5000;
  z.engine.peopleStatesLook();
  assert.equal(state().state, 'unknown');
});

test('states: nothing is kept for later while the relay is away; on each connection all of it once, with what changed meanwhile', async (t) => {
  const { z, relay } = await telling(t);
  pass(t, 10000);
  relay.emit('close');
  assert.equal(z.engine.remote.connected, false);
  const n = told(z, relay).length;
  report(z, false);
  pass(t, 5000);
  report(z, true);
  pass(t, 5000);
  report(z, false);
  const at = Date.now();
  pass(t, 7 * 60000);
  assert.equal(told(z, relay).length, n);
  relay.emit('connect');
  assert.deepEqual(told(z, relay).slice(n).map(gatesOf), [[{ key: '0xgate', state: 'open', since: at }]]);
  pass(t, 5000);
  relay.emit('connect');
  assert.equal(told(z, relay).length, n + 2, 'though nothing changed');
  relay.emit('connect');
  pass(t, 1999);
  assert.equal(told(z, relay).length, n + 2, 'a line that comes and goes: once in 2 s');
  pass(t, 1);
  assert.equal(told(z, relay).length, n + 3);
});

test('states: the hub\'s own clock is set right meanwhile: since moves with it', async (t) => {
  const { z, relay } = await telling(t);
  let mono = 1000;
  z.engine.peopleMono = () => mono;
  z.engine.people.toldAt = -Infinity;
  report(z, false);
  assert.equal(gatesOf(told(z, relay).at(-1))[0].since, Date.now());
  mono += 60000;
  t.mock.timers.setTime(Date.now() + 5 * 3600000); // the internet came: five hours on, and only a minute went by
  z.devices['0xdoor'].zh.lastSeen = Date.now();
  z.engine.peopleStatesLook();
  assert.equal(gatesOf(told(z, relay).at(-1))[0].since, Date.now() - 60000);
});

test('states: set only at home, for a gate there is, all or nothing; from away only off; and the last word is an empty list', async (t) => {
  const { z, relay } = await telling(t, { tell: false });
  const tells = () => JSON.parse(z.at('zigdash/people/state')).tells;
  for (const tell of [null, 7, {}, { gate: '0xgate' }, { gate: '0xgate', on: 1 }, { gate: '0xnone', on: true }, { gate: 7, on: true }, { on: true }]) setting(z, { tell });
  setting(z, { tell: { gate: '0xgate', on: true }, caps: { hour: -1, day: 0 } });
  z.mqttIn('zigdash/people/set', JSON.stringify({ tell: { gate: '0xgate', on: true }, at: setAt(), dir: 'c' })); // unsealed
  z.mqttIn('zigdash/people/set', setMsg({ tell: { gate: '0xgate', on: true }, at: setAt(), dir: 'c' }, crypto.randomBytes(32)));
  away(relay, { tell: { gate: '0xgate', on: true } });
  assert.equal(tells(), undefined);
  assert.equal(told(z, relay).length, 0);

  setting(z, { tell: { gate: '0xgate', on: true } });
  setting(z, { tell: { gate: '0xside', on: true } });
  assert.deepEqual(tells(), ['0xgate', '0xside']);
  pass(t, 2000);
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'closed' }, { key: '0xside', state: 'unknown' }], 'all that tell, each time');
  const g = ups(z, relay).filter((m) => m.t === 'gates').at(-1).b.gates;
  assert.deepEqual(g.map((x) => [x.key, x.sensor, 'tz' in x]), [['0xgate', true, false], ['0xside', false, false]]);
  pass(t, 5000);
  away(relay, { tell: { gate: '0xgate', on: false } });
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xside', state: 'unknown' }]);
  pass(t, 5000);
  setting(z, { tell: { gate: '0xside', on: false } });
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), []);
  assert.equal(tells(), undefined);
  const n = told(z, relay).length;
  report(z, false);
  pass(t, 10 * 60000);
  relay.emit('connect');
  assert.equal(told(z, relay).length, n);
});

test('states: kept over a restart, when since isn\'t known; off with People and on again with it; a gate that is removed tells no more', async (t) => {
  const { z, relay } = await telling(t);
  pass(t, 10000);
  report(z, false);
  await z.engine.stop();
  const n = relay.published.length;
  pass(t, 10 * 60000);
  assert.equal(relay.published.length, n, 'nothing after stop');

  const z2 = fakeZ2m(t, { dir: z.dir }), relay2 = fakeRelay();
  wired(z2);
  z2.engine.mqttConnect = () => relay2;
  await z2.engine.start();
  report(z2, false);
  z2.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay2.emit('connect');
  assert.deepEqual(told(z2, relay2).map(gatesOf), [[{ key: '0xgate', state: 'open' }]]);

  pass(t, 5000);
  turnOff(z2);
  const svc = () => relay2.published.filter((p) => p.topic === 'homes/h1/svc/s').length, m = svc();
  report(z2, true);
  pass(t, 5 * 60000);
  assert.equal(svc(), m);
  turnOn(z2);
  assert.deepEqual(gatesOf(told(z2, relay2).at(-1)), [{ key: '0xgate', state: 'closed' }]);

  pass(t, 5000);
  z2.engine.gatesCommit((next) => { next.gates.delete('0xgate'); });
  assert.deepEqual(gatesOf(told(z2, relay2).at(-1)), []);
  assert.equal('tells' in JSON.parse(fs.readFileSync(path.join(z2.dir, P.PEOPLE_FILE), 'utf8')), false);
});

test('states: another sensor on the gate, or another word for closed: what it read before is no "since"', async (t) => {
  const { z, relay } = await telling(t);
  pass(t, 5000);
  z.engine.gatesCommit((next) => { next.gates.set('0xgate', { ...next.gates.get('0xgate'), rev: 2, sensor: { ...SENSOR, closedValue: false } }); });
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'open' }]);
  pass(t, 5000);
  z.engine.gatesCommit((next) => { next.gates.set('0xgate', { ...next.gates.get('0xgate'), rev: 3, sensor: null }); });
  assert.deepEqual(gatesOf(told(z, relay).at(-1)), [{ key: '0xgate', state: 'unknown' }]);
  assert.equal(ups(z, relay).filter((m) => m.t === 'gates').at(-1).b.gates[0].sensor, false);
});

test('states: nothing of it stops a report, a press or a gate from being kept', async (t) => {
  const { z, relay } = await telling(t, { over: { input: 'open' } });
  z.engine.peopleStates = () => { throw new Error('broken'); };
  report(z, false);
  z.engine.onPublished({ topic: 'zigbee2mqtt/bridge/devices', payload: '[]' });
  z.engine.gatesCommit((next) => { next.gates.set('0xgate', { ...next.gates.get('0xgate'), rev: 2, pressSeconds: 2 }); });
  assert.equal(JSON.parse(fs.readFileSync(path.join(z.dir, G.GATES_FILE), 'utf8')).gates['0xgate'].pressSeconds, 2);
  pass(t, 61000);
  send(relay, down('ping'));
  assert.equal(ups(z, relay).at(-1).t, 'pong');
  assert.ok(z.logs.some((l) => String(l).includes('people: states: broken')));
});
