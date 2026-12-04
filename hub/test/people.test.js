'use strict';
// ZigGate people, P1: the svc channel (hub/src/people.js,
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
function fakeZ2m(t, { gates = {}, dir } = {}) {
  dir = dir || fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-people-'));
  process.env.ZIGBEE2MQTT_DATA = dir;
  if (!fs.existsSync(path.join(dir, G.GATES_FILE))) {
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

/** People on, at home: zigdash/people/set sealed with the Home key. */
function turnOn(z, over = {}) {
  z.mqttIn('zigdash/people/set', H.seal(homeKey, { servicePub, at: Date.now(), dir: 'c', ...over }));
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
  assert.deepEqual(JSON.parse(fs.readFileSync(file, 'utf8')), { v: 1, servicePub });
  assert.equal(fs.statSync(file).mode & 0o777, 0o600);
  assert.equal(fs.statSync(keyFile).mode & 0o777, 0o600);
  assert.equal(JSON.parse(fs.readFileSync(keyFile, 'utf8')).pub, st.enginePub);
  assert.ok(relay.subscribed.some((s) => s.topic === 'homes/h1/svc/c'));
});

test('People on is refused unsealed, with another key, too old, from the hub side, with a bad key, or without remote', async (t) => {
  const { z } = await ready(t);
  z.mqttIn('zigdash/people/set', JSON.stringify({ servicePub, at: Date.now(), dir: 'c' }));
  z.mqttIn('zigdash/people/set', H.seal(crypto.randomBytes(32), { servicePub, at: Date.now(), dir: 'c' }));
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
  relay.emit('message', 'homes/h1/c', H.seal(homeKey, { topic: 'zigdash/people/set', payload: H.seal(homeKey, { servicePub, at: Date.now(), dir: 'c' }).toString('base64'), at: Date.now(), dir: 'c' }));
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
    { key: '0xgate', name: 'Gate', input: 'step', people: true },
    { key: '0xside', name: 'Side gate', input: 'step', people: false },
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
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }), '0xside': gateRow('0xside', 'Side gate') } });
  turnOn(z);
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
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250***1234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250***1234', effective, text: 'Call us at …' }));
  send(relay, down('notice', { kind: 'message', masked: '+97250***1234', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: 'call 0500000000 now', effective }));
  send(relay, down('notice', { kind: 'owner_move', masked: '+97250***1234', effective: 'tomorrow' }));
  assert.deepEqual(z.engine.people.notices.map(({ at, ...n }) => n), [{ kind: 'owner_move', masked: '+97250***1234', effective }]);
  assert.equal(relay.published.filter((p) => p.topic === 'homes/h1/svc/s').length, 0);
});

test('press: refused as not_ready until P2, answered with the request nonce and id', async (t) => {
  const { z, relay } = await ready(t, { gates: { '0xgate': gateRow('0xgate', 'Gate', { sensor: SENSOR }) } });
  turnOn(z);
  const press = down('press', { gate: '0xgate', id: 'p1', expect: 'closed' });
  send(relay, press);
  const [res] = ups(z, relay);
  assert.equal(res.t, 'result');
  assert.deepEqual(res.b, { re: JSON.parse(Buffer.from(JSON.parse(press).m, 'base64url')).n, id: 'p1', why: 'not_ready' });
});

test('off at home: the file goes, the state says off, svc messages are dropped; the Engine key stays for next time', async (t) => {
  const { z, relay } = await ready(t);
  turnOn(z);
  const pub = JSON.parse(z.at('zigdash/people/state')).enginePub;
  z.mqttIn('zigdash/people/set', H.seal(homeKey, { off: true, at: Date.now(), dir: 'c' }));
  assert.deepEqual(JSON.parse(z.at('zigdash/people/state')), { v: 1, on: false });
  assert.equal(fs.existsSync(path.join(z.dir, P.PEOPLE_FILE)), false);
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
  assert.deepEqual(JSON.parse(z2.at('zigdash/people/state')), { v: 1, on: true, enginePub: pub });
  assert.ok(relay2.subscribed.some((s) => s.topic === 'homes/h1/svc/c'));
});
