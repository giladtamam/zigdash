'use strict';
// The table that the server and the Shelly run too (relay/shelly/test/rules.json), for the Engine: the app's press as a signed
// service press (hub/src/people.js), the button's as a click of an approved button (gatesButton in hub/src/gates.js). Its past
// pressed in order, on the mocked clock, then one press. The stand-ins are those of people.test.js and gates.test.js.
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { EventEmitter } = require('events');
const { pressed, rules } = require('../../relay/shelly/test/rules.mjs');

const cases = rules('hub'); // before anything is made: a wrong table throws here
const first = process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-rules-'));
test.after(() => fs.rmSync(first, { recursive: true, force: true }));
const Engine = require('../zigdash-engine.js');
const H = Engine.helpers;
const P = Engine.people;
const G = Engine.gates;

const T0 = Date.UTC(2026, 11, 4, 12, 0, 0);
const M = 60000;
const AT = '2026-12-04T12:00:00.000Z';
const BTN = '0x00124b0000000b01';
const SENSOR = { ieee: '0xdoor', property: 'contact', closedValue: true };
const SENSOR_MS = 3 * 3600000; // the Engine's own window for a fresh sensor (GATE_SENSOR_MS)
const homeKey = crypto.randomBytes(32);
const remoteCfg = { url: 'mqtts://relay.example:8883', homeId: 'h1', username: 'hub-h1', password: 'pw', key: homeKey.toString('base64') };
const service = crypto.generateKeyPairSync('ed25519');
const servicePub = service.publicKey.export({ format: 'der', type: 'spki' }).subarray(P.PEOPLE_SPKI.length).toString('base64url');
let nonces = 0;

/** A started Engine with People on, at home and connected, and one gate as the case has it, with its button. */
async function hub(t, c) {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: T0 });
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-rules-'));
  process.env.ZIGBEE2MQTT_DATA = dir;
  const gate = { rev: 1, ieee: '0xgate', name: 'Gate', input: c.gate === 'step' ? 'step' : 'open', kind: 'relay', sensor: c.sensor === 'none' ? null : SENSOR, pressSeconds: 1, by: null, at: AT, buttons: [BTN] };
  fs.writeFileSync(path.join(dir, G.GATES_FILE), JSON.stringify({ v: 1, gates: { '0xgate': gate }, removed: {}, pin: null }));
  const listeners = { mqtt: [], entity: [], published: [] };
  const device = (ieee, name, extra = {}) => ({ name, ieeeAddr: ieee, isDevice: () => true, isGroup: () => false, ...extra });
  const devices = {
    '0xgate': device('0xgate', 'Gate'),
    '0xdoor': device('0xdoor', 'Gate sensor', { zh: {}, definition: { model: 'SNZB-04' } }),
    [BTN]: device(BTN, 'Gate button', { definition: { model: 'SNZB-01P' } }),
  };
  const ons = [];
  const published = [];
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
  };
  const mqtt = {
    publish: (topic, payload, options) => { published.push({ topic: `${options.baseTopic}/${topic}`, payload: String(payload) }); return Promise.resolve(); },
    subscribe: () => Promise.resolve(),
    unsubscribe: () => Promise.resolve(),
    onMessage: (topic, buf) => { if (JSON.parse(buf.toString()).state === 'ON') ons.push(topic); },
  };
  const zigbee = {
    resolveEntity: (k) => (k && typeof k === 'object' ? devices[k.ieeeAddr] : undefined) || devices[k] || Object.values(devices).find((d) => d.name === k),
    groupsIterator: () => [],
  };
  const logger = { info() {}, warning() {}, error() {}, debug() {} };
  const engine = new Engine(zigbee, mqtt, { get: () => undefined }, null, eventBus, null, null, null, { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt' } }) }, logger);
  t.after(async () => { await engine.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
  const relay = new EventEmitter();
  relay.published = [];
  relay.publish = (topic, payload) => relay.published.push({ topic, payload });
  relay.subscribe = () => {};
  relay.unsubscribe = () => {};
  relay.end = () => {};
  engine.mqttConnect = () => relay;
  await engine.start();
  t.mock.timers.tick(2001);
  const mqttIn = (topic, message) => listeners.mqtt.forEach((cb) => cb({ topic, message }));
  const report = (ieee, payload) => listeners.entity.forEach((cb) => cb({ entity: devices[ieee], message: payload, payload }));
  let lastSet = 0;
  const set = (obj) => { lastSet = Math.max(lastSet + 1, Date.now()); mqttIn('zigdash/people/set', H.seal(homeKey, { ...obj, at: lastSet, dir: 'c' }).toString('base64')); };
  mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('connect');
  set({ servicePub });
  set({ autoClose: { gate: '0xgate', on: true } }); // the owner's word that it closes by itself, also where there is no sensor: that alone must be what refuses

  const h = { engine };
  /** The sensor tells what it reads now; [ago]: it was last heard that long ago, and nothing since. */
  h.sensor = (reads, ago = 0) => {
    if (!gate.sensor) return;
    report('0xdoor', { contact: reads === 'closed' });
    devices['0xdoor'].zh.lastSeen = Date.now() - ago;
  };
  h.to = (at) => t.mock.timers.tick(at - Date.now());
  /** A press from the app: a press of the service's, signed, and the relay's report of the ON. */
  h.app = () => {
    const before = ons.length, k = ++nonces;
    const signed = P.peopleSign(service.privateKey, { v: 1, t: 'press', at: Date.now(), n: `nonce-${String(k).padStart(10, '0')}`, b: { gate: '0xgate', id: `p${k}`, at: Date.now(), person: 'dana1', name: 'Dana' } });
    relay.emit('message', 'homes/h1/svc/c', Buffer.from(signed), { retain: false });
    if (ons.length > before) report('0xgate', { state: 'ON' });
    const enginePub = JSON.parse(published.filter((p) => p.topic === 'zigdash/people/state').at(-1).payload).enginePub;
    const got = relay.published.filter((p) => p.topic === 'homes/h1/svc/s').map((p) => P.peopleOpen(enginePub, p.payload)).filter((u) => u.t === 'result').at(-1).b;
    assert.equal(got.id, `p${k}`);
    return got.ok ? 'ok' : got.why;
  };
  /** A single click of the gate's button. A refusal is told only in its history row. */
  h.button = () => {
    const before = ons.length, rows = engine.gates.hist.e.length;
    report(BTN, { action: 'single' });
    if (ons.length > before) { report('0xgate', { state: 'ON' }); return 'ok'; }
    const row = engine.gates.hist.e.slice(rows).find((e) => e.h === 'button' && e.k === 'x');
    return !row ? 'no row' : row.w === 'too_many' ? 'limit' : row.w;
  };
  return h;
}

test('the table, for the hub', async (t) => {
  let ran = 0;
  for (const c of cases) {
    await t.test(c.name, async (t) => {
      ran++;
      const h = await hub(t, c);
      const end = Date.now() + (c.past[0] ? c.past[0].ago : 0) + M;
      pressed(c, ({ by, ago, sensor }) => { h.to(end - ago); h.sensor(sensor); return h[by](); });
      h.to(end);
      if (c.sensor === 'unknown') h.sensor('closed', SENSOR_MS + 1); else h.sensor(c.sensor, SENSOR_MS); // just too old, or just not
      assert.equal(h[c.by](), c.want, c.note);
    });
  }
  assert.equal(ran, cases.length);
  t.diagnostic(`${ran} cases of the table (rules.json)`);
});
