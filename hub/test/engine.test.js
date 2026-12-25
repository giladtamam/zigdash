// Run: node --test hub/test/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');

process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-engine-'));
const Engine = require('../zigdash-engine.js');
const H = Engine.helpers;

// ---------- a fake Zigbee2MQTT ----------

function fakeZ2m({ cache } = {}) {
  // An Engine with a gates file (no gates): without one, ZigGate's 5 s no-file
  // settle drops every rule command and Chat write (hub/test/gates.test.js).
  fs.writeFileSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-gates.json'), JSON.stringify({ v: 1, gates: {}, removed: {}, pin: null }));
  const listeners = { mqtt: [], entity: [], published: [] };
  const published = [];
  const subscribed = [];
  const injected = [];
  const devices = {
    '0xmotion': { name: 'Hallway motion', ieeeAddr: '0xmotion', isDevice: () => true },
    '0xlight': { name: 'Hallway light', ieeeAddr: '0xlight', isDevice: () => true },
    '0xbutton': { name: 'Bedroom button', ieeeAddr: '0xbutton', isDevice: () => true },
    '0xtemp': { name: 'Balcony', ieeeAddr: '0xtemp', isDevice: () => true },
    '0xdoor': { name: 'Front door', ieeeAddr: '0xdoor', isDevice: () => true },
  };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
  };
  const mqtt = {
    publish: (topic, payload, options) => { published.push({ topic: `${options.baseTopic}/${topic}`, payload, retain: options.clientOptions.retain, receive: options.skipReceive === false }); return Promise.resolve(); },
    subscribe: (topic) => { subscribed.push(topic); return Promise.resolve(); },
    unsubscribe: () => Promise.resolve(),
    onMessage: (topic, buf) => injected.push({ topic, payload: JSON.parse(buf.toString()) }),
  };
  const zigbee = { resolveEntity: (k) => devices[k] };
  const settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt' } }) };
  const logger = { info() {}, warning() {}, error() {}, debug() {} };
  const state = cache ? { get: (entity) => cache[entity.ieeeAddr] } : {};
  const engine = new Engine(zigbee, mqtt, state, null, eventBus, null, null, null, settings, logger);
  return {
    engine, published, injected, devices, subscribed,
    rule: (id, rule) => listeners.mqtt.forEach((cb) => cb({ topic: `zigdash/automations/rules/${id}`, message: rule ? JSON.stringify({ v: 1, enabled: true, conditions: [], ...rule }) : '' })),
    meta: (m) => listeners.mqtt.forEach((cb) => cb({ topic: 'zigdash/automations/meta', message: JSON.stringify(m) })),
    control: (m) => listeners.mqtt.forEach((cb) => cb({ topic: 'zigdash/automations/control', message: JSON.stringify(m) })),
    mqttIn: (topic, message) => listeners.mqtt.forEach((cb) => cb({ topic, message })),
    z2mPublished: (topic, payload) => listeners.published.forEach((cb) => cb({ topic, payload: JSON.stringify(payload) })),
    at: (topic) => { const m = published.filter((p) => p.topic === topic).at(-1); return m && m.payload; },
    device: (ieee, message) => listeners.entity.forEach((cb) => cb({ entity: devices[ieee], message, payload: message })),
    last: (sub) => { const m = published.filter((p) => p.topic === `zigdash/automations/${sub}`).at(-1); return m && (m.payload ? JSON.parse(m.payload) : ''); },
  };
}

const lightOn = { type: 'device', commands: [{ ieee: '0xlight', payload: { state: 'ON' } }] };

// ---------- helpers ----------

test('hours windows, including across midnight', () => {
  assert.equal(H.withinHours('19:00', '18:00', '07:00'), true);
  assert.equal(H.withinHours('03:00', '18:00', '07:00'), true);
  assert.equal(H.withinHours('12:00', '18:00', '07:00'), false);
  assert.equal(H.withinHours('09:00', '08:00', '17:00'), true);
  assert.equal(H.withinHours('17:00', '08:00', '17:00'), false);
});

test('sunrise and sunset in Haifa on the solstice, within 3 minutes of published times', () => {
  // timeanddate.com, Haifa 2026-06-21: sunrise 05:31, sunset 19:49 (IDT, UTC+3)
  const meta = { lat: 32.794, lon: 34.989, timezone: 'Asia/Jerusalem' };
  const parts = { year: 2026, month: 6, day: 21 };
  const near = (hhmm, want) => Math.abs(H.toMinutes(hhmm) - H.toMinutes(want)) <= 3;
  const rise = H.triggerTime({ sun: 'sunrise', offset: 0 }, parts, meta);
  const set = H.triggerTime({ sun: 'sunset', offset: 0 }, parts, meta);
  assert.ok(near(rise, '05:31'), rise);
  assert.ok(near(set, '19:49'), set);
  assert.ok(near(H.triggerTime({ sun: 'sunset', offset: -30 }, parts, meta), '19:19'));
});

test('no sunrise in the polar night', () => {
  assert.equal(H.sunTimeUtc('sunrise', 2026, 12, 21, 78.2, 15.6), null);
});

test('rules the engine does not know are reported, not run', () => {
  assert.equal(H.validateRule({ v: 2 }), 'schema v2');
  assert.equal(H.validateRule({ v: 1, trigger: { type: 'geofence' }, action: lightOn }), 'unknown trigger');
  assert.equal(H.validateRule({ v: 1, trigger: { type: 'time' }, action: { type: 'device', commands: [] } }), 'no commands');
  assert.equal(H.validateRule({ v: 1, trigger: { type: 'time' }, conditions: [], action: lightOn }), null);
});

// ---------- the extension ----------

test('start publishes a retained state at the zigdash root', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const s = z.published.find((p) => p.topic === 'zigdash/automations/state');
  assert.ok(s.retain);
  assert.equal(JSON.parse(s.payload).running_on, 'hub');
  await z.engine.stop();
  assert.equal(z.last('state'), '');
});

test('motion turns the hallway light on, once per change', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('r1', { trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true }, action: lightOn });
  assert.equal(z.last('state').rules_loaded, 1);
  z.device('0xmotion', { occupancy: true });
  z.device('0xmotion', { occupancy: true, battery: 90 }); // repeat: no second run
  z.device('0xmotion', { occupancy: false });
  z.device('0xmotion', { occupancy: true });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Hallway light/set', 'zigbee2mqtt/Hallway light/set']);
  assert.equal(z.last('recent').length, 2);
  await z.engine.stop();
});

test('after a restart, a trigger value that already held does not fire again', async () => {
  // Zigbee2MQTT's state cache says the door is already open and the light is on.
  const z = fakeZ2m({ cache: { '0xdoor': { contact: false, battery: 80 }, '0xlight': { state: 'ON' } } });
  await z.engine.start();
  z.rule('r1', { trigger: { type: 'device', ieee: '0xdoor', property: 'contact', equals: false }, action: lightOn });
  z.device('0xdoor', { contact: false, battery: 80 }); // routine report, nothing changed
  assert.deepEqual(z.injected, []);
  z.device('0xdoor', { contact: true });
  z.device('0xdoor', { contact: false }); // a real open
  assert.equal(z.injected.length, 1);
  // A condition on a device that has not reported since the restart reads the cache too.
  z.rule('r2', { trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true }, conditions: [{ type: 'device', ieee: '0xlight', property: 'state', equals: 'ON' }], action: lightOn });
  z.device('0xmotion', { occupancy: true });
  assert.equal(z.injected.length, 2);
  // A property the cache does not hold keeps the old behaviour: the first matching report fires.
  z.rule('r3', { trigger: { type: 'device', ieee: '0xtemp', property: 'temperature', above: 25 }, action: lightOn });
  z.device('0xtemp', { temperature: 27 });
  assert.equal(z.injected.length, 3);
  await z.engine.stop();
});

test('a button fires on every press', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('b', { trigger: { type: 'device', ieee: '0xbutton', property: 'action', equals: 'single' }, action: lightOn });
  z.device('0xbutton', { action: 'single' });
  z.device('0xbutton', { action: 'single' });
  z.device('0xbutton', { action: 'double' });
  assert.equal(z.injected.length, 2);
  await z.engine.stop();
});

test('a reading crossing a threshold fires once', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('t', { trigger: { type: 'device', ieee: '0xtemp', property: 'temperature', above: 25 }, action: lightOn });
  z.device('0xtemp', { temperature: 24 });
  z.device('0xtemp', { temperature: 26 });
  z.device('0xtemp', { temperature: 27 });
  assert.equal(z.injected.length, 1);
  await z.engine.stop();
});

test('conditions: hours and another device', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'UTC' });
  z.engine.clock = () => new Date('2026-10-22T12:00:00Z');
  z.rule('c', {
    trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true },
    conditions: [{ type: 'hours', from: '18:00', to: '07:00' }],
    action: lightOn,
  });
  z.device('0xmotion', { occupancy: true });
  assert.equal(z.injected.length, 0, 'noon is outside 18:00-07:00');
  z.engine.clock = () => new Date('2026-10-22T22:00:00Z');
  z.device('0xmotion', { occupancy: false });
  z.device('0xmotion', { occupancy: true });
  assert.equal(z.injected.length, 1);

  z.rule('d', {
    trigger: { type: 'device', ieee: '0xbutton', property: 'action', equals: 'single' },
    conditions: [{ type: 'device', ieee: '0xdoor', property: 'contact', equals: true }],
    action: lightOn,
  });
  z.device('0xbutton', { action: 'single' });
  assert.equal(z.injected.length, 1, 'door state unknown');
  z.device('0xdoor', { contact: true });
  z.device('0xbutton', { action: 'single' });
  assert.equal(z.injected.length, 2);
  await z.engine.stop();
});

test('a clock-time trigger fires once on its minute, on its days only', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'Asia/Jerusalem' });
  z.rule('m', { trigger: { type: 'time', at: '06:30', days: [1, 2, 3, 4, 5] }, action: lightOn });
  // 2026-10-22 is a Thursday; 06:30 in Jerusalem (UTC+3) is 03:30 UTC
  z.engine.clock = () => new Date('2026-10-22T03:30:05Z');
  z.engine.onTick();
  z.engine.clock = () => new Date('2026-10-22T03:30:25Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  z.engine.clock = () => new Date('2026-10-24T03:30:05Z'); // Saturday
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  await z.engine.stop();
});

test('a time rule moved to a later time today runs again at the new time', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'Asia/Jerusalem' });
  z.rule('m', { trigger: { type: 'time', at: '08:30' }, action: lightOn });
  z.engine.clock = () => new Date('2026-10-22T05:30:05Z'); // 08:30 in Jerusalem
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  z.engine.clock = () => new Date('2026-10-22T05:35:00Z');
  z.rule('m', { trigger: { type: 'time', at: '08:45' }, action: lightOn });
  z.engine.clock = () => new Date('2026-10-22T05:45:05Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 2, 'the new time runs the same day');
  z.engine.clock = () => new Date('2026-10-22T05:45:25Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 2, 'and only once');
  await z.engine.stop();
});

test('a time rule handed over again or renamed in its minute does not run twice', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'Asia/Jerusalem' });
  z.rule('m', { name: 'Tree', trigger: { type: 'time', at: '08:30' }, action: lightOn });
  z.engine.clock = () => new Date('2026-10-22T05:30:05Z');
  z.engine.onTick();
  z.rule('m', { name: 'Tree', trigger: { type: 'time', at: '08:30' }, action: lightOn }); // a reconnect
  z.rule('m', { name: 'Christmas tree', trigger: { type: 'time', at: '08:30', days: [1, 2, 3, 4, 5, 6, 7] }, action: lightOn });
  z.engine.clock = () => new Date('2026-10-22T05:30:35Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  await z.engine.stop();
});

test('a time rule deleted and made again, or moved away and back, keeps to once per time', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'Asia/Jerusalem' });
  const at = (hhmm) => ({ trigger: { type: 'time', at: hhmm }, action: lightOn });
  z.rule('m', at('08:30'));
  z.engine.clock = () => new Date('2026-10-22T05:30:05Z'); // 08:30 in Jerusalem
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  // moved away and back inside the same minute: not a second run
  z.rule('m', at('08:45'));
  z.rule('m', at('08:30'));
  z.engine.clock = () => new Date('2026-10-22T05:30:35Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  // deleted, then made again with a new time: runs at the new time today
  z.rule('m', null);
  z.rule('m', at('08:45'));
  z.engine.clock = () => new Date('2026-10-22T05:45:05Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 2);
  // the next day it runs again at the same time
  z.engine.clock = () => new Date('2026-10-23T05:45:05Z');
  z.engine.onTick();
  assert.equal(z.injected.length, 3);
  await z.engine.stop();
});

test('a local minute that comes twice (clocks go back) runs a time rule once', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.meta({ timezone: 'America/New_York' });
  z.rule('m', { trigger: { type: 'time', at: '01:30' }, action: lightOn });
  z.engine.clock = () => new Date('2026-11-01T05:30:05Z'); // 01:30 EDT
  z.engine.onTick();
  z.engine.clock = () => new Date('2026-11-01T06:30:05Z'); // 01:30 EST, an hour later
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  await z.engine.stop();
});

test('a sunset rule given a later offset after it ran runs again at the new time', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const meta = { timezone: 'Asia/Jerusalem', lat: 32.08, lon: 34.78 };
  z.meta(meta);
  const { triggerTime, localParts } = Engine.helpers;
  const noon = new Date('2026-10-22T09:00:00Z');
  const parts = localParts(noon, meta.timezone);
  const utcOf = (hhmm, s) => new Date(`2026-10-22T${hhmm}:${s}+03:00`);
  const sunset = { type: 'time', sun: 'sunset', offset: 0 };
  const later = { type: 'time', sun: 'sunset', offset: 15 };
  z.rule('m', { trigger: sunset, action: lightOn });
  z.engine.clock = () => utcOf(triggerTime(sunset, parts, meta), '05');
  z.engine.onTick();
  assert.equal(z.injected.length, 1);
  z.rule('m', { trigger: later, action: lightOn });
  z.engine.clock = () => utcOf(triggerTime(later, parts, meta), '05');
  z.engine.onTick();
  z.engine.clock = () => utcOf(triggerTime(later, parts, meta), '25');
  z.engine.onTick();
  assert.equal(z.injected.length, 2);
  await z.engine.stop();
});

test('turn off again after N minutes', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval'] });
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('o', { trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true }, action: { ...lightOn, offAfter: 5 } });
  z.device('0xmotion', { occupancy: true });
  t.mock.timers.tick(5 * 60000);
  assert.deepEqual(z.injected.map((i) => i.payload.state), ['ON', 'OFF']);
  await z.engine.stop();
});

test('scene commands: by IEEE address, or a raw /set topic under the base only', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('s', {
    trigger: { type: 'device', ieee: '0xbutton', property: 'action', equals: 'single' },
    action: { type: 'scene', commands: [
      { ieee: '0xlight', payload: { state: 'ON', brightness: 120 } },
      { topic: 'zigbee2mqtt/Old name/set', payload: { state: 'OFF' } },
      { topic: 'elsewhere/thing/set', payload: { state: 'ON' } },
    ] },
  });
  z.device('0xbutton', { action: 'single' });
  assert.deepEqual(z.injected.map((i) => i.topic), ['zigbee2mqtt/Hallway light/set', 'zigbee2mqtt/Old name/set']);
  assert.equal(z.last('recent')[0].commands, 2);
  await z.engine.stop();
});

test('a disabled or deleted rule does nothing', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('x', { enabled: false, trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true }, action: lightOn });
  z.device('0xmotion', { occupancy: true });
  z.rule('y', { trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: false }, action: lightOn });
  z.rule('y', null);
  z.device('0xmotion', { occupancy: false });
  assert.equal(z.injected.length, 0);
  assert.equal(z.last('state').rules_loaded, 1);
  await z.engine.stop();
});

test('unknown rules are listed in state', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('future', { v: 2, trigger: { type: 'device' }, action: lightOn });
  assert.deepEqual(z.last('state').rules_unknown, ['future']);
  await z.engine.stop();
});

test('three errors in an hour stop the engine until the app starts it again', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.rule('r', { trigger: { type: 'device', ieee: '0xmotion', property: 'occupancy', equals: true }, action: lightOn });
  z.engine.zigbee.resolveEntity = () => { throw new Error('boom'); };
  for (const v of [true, false, true, false, true]) z.device('0xmotion', { occupancy: v }); // errors are caught
  assert.equal(z.last('state').stopped_self, true);
  assert.ok(fs.existsSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-engine-stopped')));
  z.engine.zigbee.resolveEntity = (k) => z.devices[k];
  z.device('0xmotion', { occupancy: false });
  z.device('0xmotion', { occupancy: true });
  assert.equal(z.injected.length, 0, 'stopped: no rules run');

  // the flag survives a restart
  await z.engine.stop();
  const z2 = fakeZ2m();
  await z2.engine.start();
  assert.equal(z2.last('state').stopped_self, true);
  z2.control({ cmd: 'start' });
  assert.equal(z2.last('state').stopped_self, false);
  assert.ok(!fs.existsSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-engine-stopped')));
  await z2.engine.stop();
});

test('a malformed rule payload is caught, not thrown into Zigbee2MQTT', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  assert.doesNotThrow(() => z.engine.guard('x', z.engine.onMqtt)({ topic: 'zigdash/automations/rules/bad', message: '{not json' }));
  await z.engine.stop();
  fs.rmSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-engine-stopped'), { force: true });
});


// ---------- alerts and history flows ----------

const crypto = require('crypto');

function alertsConfig() {
  const vapid = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const jwk = vapid.publicKey.export({ format: 'jwk' });
  const phone = crypto.createECDH('prime256v1'); phone.generateKeys();
  return {
    home: 'Home', base: 'zigbee2mqtt', timeZone: 'UTC',
    vapid: {
      privateJwk: vapid.privateKey.export({ format: 'jwk' }),
      publicKey: Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64url'),
    },
    phones: [{ id: 'p1', name: 'Phone', endpoint: 'https://fcm.googleapis.com/fcm/send/abc',
      p256dh: phone.getPublicKey().toString('base64url'), auth: crypto.randomBytes(16).toString('base64url') }],
    alerts: [{ id: 'a1', kind: 'leak', enabled: true, devices: [{ topic: 'zigbee2mqtt/Bathroom leak', ieee: '0xleak', name: 'Bathroom leak' }] }],
    text: { leak: '{name}: leak' },
  };
}

const flush = () => new Promise((r) => setImmediate(r));

test('alerts: with no Node-RED, the Engine takes over, sends a leak push and keeps Recent alerts', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  t.mock.timers.tick(46000); // the observe window passes with no foreign heartbeat
  assert.equal(z.last('state').flows.alerts, 'active');
  assert.equal(z.at('zigdash/alerts/bridge/state'), 'online');
  assert.ok(z.published.find((p) => p.topic === 'zigdash/alerts/bridge/state').receive, 'the beat must come back to tell Node-RED apart');

  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: false });
  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: true });
  await flush();
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://fcm.googleapis.com/fcm/send/abc');
  assert.equal(calls[0].init.headers['Content-Encoding'], 'aes128gcm');
  assert.equal(JSON.parse(z.at('zigdash/alerts/recent'))[0].kind, 'leak');
  await z.engine.stop();
  assert.equal(z.at('zigdash/alerts/bridge/state'), 'offline');
});

test('alerts: a Node-RED copy still beating keeps the Engine passive, then it takes over', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url) => { calls.push(url); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/bridge/state', 'online'); // the retained copy on subscribe: ignored
  for (let i = 0; i < 4; i++) { t.mock.timers.tick(30000); z.mqttIn('zigdash/alerts/bridge/state', 'online'); }
  assert.equal(z.last('state').flows.alerts, 'passive');
  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: false });
  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: true });
  await flush();
  assert.equal(calls.length, 0, 'passive: Node-RED sends this one');
  assert.equal(z.at('zigdash/alerts/recent'), undefined);

  t.mock.timers.tick(95000); // Node-RED's beats stopped
  assert.equal(z.last('state').flows.alerts, 'active');
  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: false });
  await flush();
  assert.equal(calls.length, 1, 'the all-clear is sent by the Engine now: memory was kept while passive');
  await z.engine.stop();
});

test('alerts v2: Engine reports alerts=2 and alerts_runner transitions (starting -> node_red -> engine), fires CO and limit pushes', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  assert.equal(z.last('state').alerts, 2);
  assert.equal(z.last('state').alerts_runner, 'starting');

  // Foreign Node-RED heartbeat during observe window immediately publishes alerts_runner='node_red'.
  t.mock.timers.tick(5000);
  z.mqttIn('zigdash/alerts/bridge/state', 'online');
  assert.equal(z.last('state').alerts_runner, 'node_red');

  // Node-RED stops beating -> Engine takes over after takeover window.
  t.mock.timers.tick(95000);
  assert.equal(z.last('state').alerts_runner, 'engine');

  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', JSON.stringify({
    version: 2,
    text: { co: 'CO {name}', limitAbove: '{name} {reading} {value} > {limit}' },
    alerts: [
      { id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] },
      { id: 'l1', kind: 'limit', enabled: true, property: 'voc', reading: 'VOC', direction: 'above', limit: 50, unit: 'ppb',
        devices: [{ topic: 'zigbee2mqtt/Air sensor', ieee: '0xair', name: 'Air sensor' }] },
    ],
  }));

  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: false });
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 35 });
  z.z2mPublished('zigbee2mqtt/Air sensor', { voc: 40 });
  z.z2mPublished('zigbee2mqtt/Air sensor', { voc: 65 });
  await flush();
  assert.equal(calls.length, 2);
  assert.equal(calls[0].init.headers.Urgency, 'high');
  assert.equal(calls[0].init.headers['Content-Encoding'], 'aes128gcm');
  assert.equal(calls[1].init.headers.Urgency, 'high');
  const recent = JSON.parse(z.at('zigdash/alerts/recent'));
  assert.equal(recent[0].kind, 'limit');
  assert.equal(recent[0].property, 'voc');
  assert.equal(recent[0].value, 65);
  assert.equal(recent[1].kind, 'co');
  assert.equal(recent[1].value, 35);
  assert.equal(recent[1].cleared, false);
  await z.engine.stop();
});

test('alerts v2: a CO alarm during the 40 s startup observe window flushes on takeover (never lost)', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  }));

  // Alarm fires at t=10s while alerts_runner is still 'starting'.
  t.mock.timers.tick(10000);
  assert.equal(z.last('state').alerts_runner, 'starting');
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: false });
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 50 });
  await flush();
  assert.equal(calls.length, 0, 'held during observe window');

  // Observe window ends with no foreign Node-RED beat -> Engine takes over and flushes the CO alarm!
  t.mock.timers.tick(36000);
  await flush();
  assert.equal(z.last('state').alerts_runner, 'engine');
  assert.equal(calls.length, 1, 'buffered CO alarm is delivered on takeover');
  const recent = JSON.parse(z.at('zigdash/alerts/recent'));
  assert.equal(recent[0].kind, 'co');
  assert.equal(recent[0].value, 50);
  await z.engine.stop();
});

test('alerts v2: a foreign Node-RED beat during observe window replays buffered inputs passively (no pushes)', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  }));

  t.mock.timers.tick(10000);
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 50 });
  // Node-RED beats at t=15s -> buffered push dropped; Node-RED already sent it.
  t.mock.timers.tick(5000);
  z.mqttIn('zigdash/alerts/bridge/state', 'online');
  assert.equal(z.last('state').alerts_runner, 'node_red');

  // Even when Node-RED later stops and Engine takes over, the old startup push is not re-sent.
  t.mock.timers.tick(95000);
  await flush();
  assert.equal(z.last('state').alerts_runner, 'engine');
  assert.equal(calls.length, 0);
  // Subsequent clear still fires because memory was kept.
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: false });
  await flush();
  assert.equal(calls.length, 1);
  await z.engine.stop();
});

test('alerts v2: Z2M restart burst arriving before retained state never duplicates alarm or wipes mem', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  t.mock.timers.tick(4000);

  const rules = JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  });
  const retainedState = JSON.stringify({
    mem: { 'zigbee2mqtt/Bathroom leak': { leak: false } },
    mem2: { 'c1\0zigbee2mqtt/Hallway CO': { active: true } },
    dead: {},
  });

  // Race order: config + rules + startup device burst BEFORE retained state arrives.
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', rules);
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 50 });
  // Chatty air sensor publishes 20 readings during startup burst too: must not evict CO or break state.
  for (let i = 0; i < 20; i++) z.z2mPublished('zigbee2mqtt/Air sensor', { voc: 10 + i });
  z.mqttIn('zigdash/alerts/state', retainedState);

  t.mock.timers.tick(45000);
  await flush();
  assert.equal(z.last('state').alerts_runner, 'engine');
  assert.equal(calls.length, 0, 'already-active CO alarm from retained state is not re-sent');
  assert.equal(z.published.filter((p) => p.topic === 'zigdash/alerts/state').length, 0, 'retained state is not overwritten');
  // Bathroom leak memory from retained state is intact: a new leak fires cleanly.
  z.z2mPublished('zigbee2mqtt/Bathroom leak', { water_leak: true });
  await flush();
  assert.equal(calls.length, 1);
  const saved = JSON.parse(z.at('zigdash/alerts/state'));
  assert.equal(saved.mem['zigbee2mqtt/Bathroom leak'].leak, true);
  assert.equal(saved.mem2['c1\0zigbee2mqtt/Hallway CO'].active, true);
  await z.engine.stop();
});

test('alerts v2: new alarm arriving before retained state still fires on takeover without wiping other mem', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  t.mock.timers.tick(4000);

  const rules = JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  });
  const retainedState = JSON.stringify({
    mem: { 'zigbee2mqtt/Bathroom leak': { leak: false } },
    mem2: { 'c1\0zigbee2mqtt/Hallway CO': { active: false } },
    dead: {},
  });

  // Real CO alarm arrives before retained state, followed by chatty sensor traffic.
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', rules);
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 75 });
  for (let i = 0; i < 20; i++) z.z2mPublished('zigbee2mqtt/Air sensor', { voc: 10 + i });
  z.mqttIn('zigdash/alerts/state', retainedState);

  t.mock.timers.tick(45000);
  await flush();
  assert.equal(calls.length, 1, 'real CO transition fires on takeover');
  const saved = JSON.parse(z.at('zigdash/alerts/state'));
  assert.equal(saved.mem['zigbee2mqtt/Bathroom leak'].leak, false, 'other devices in retained mem are preserved');
  assert.equal(saved.mem2['c1\0zigbee2mqtt/Hallway CO'].active, true);
  await z.engine.stop();
});

test('alerts v2: a big home\'s startup burst keeps every device\'s latest message (CO first is never dropped)', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  t.mock.timers.tick(4000);
  const rules = JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  });
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', rules);
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 75 });
  // 150 other devices, two readings each, and their availability lines: past the 200 cap.
  for (let r = 0; r < 2; r++) {
    for (let i = 0; i < 150; i++) {
      z.z2mPublished(`zigbee2mqtt/Plug ${i}`, { power: r * 1000 + i });
      z.z2mPublished(`zigbee2mqtt/Plug ${i}/availability`, { state: 'online' });
    }
  }
  const pending = z.engine.flowState.alerts.pendingDevices;
  assert.ok(pending.length <= 200);
  assert.equal(pending.filter((e) => e.msg.topic.endsWith('/availability')).length, 0, 'availability is never held');
  assert.ok(pending.some((e) => e.msg.topic === 'zigbee2mqtt/Hallway CO'), 'the CO alarm survives the burst');
  for (let i = 0; i < 150; i++) {
    const own = pending.filter((e) => e.msg.topic === `zigbee2mqtt/Plug ${i}`);
    assert.ok(own.length >= 1, `Plug ${i} keeps a message`);
    assert.equal(JSON.parse(own[own.length - 1].msg.payload).power, 1000 + i, `Plug ${i} keeps its latest`);
  }
  z.mqttIn('zigdash/alerts/state', JSON.stringify({ mem: {}, mem2: {}, dead: {} }));
  t.mock.timers.tick(45000);
  await flush();
  assert.equal(calls.length, 1, 'the CO alarm fires on takeover');
  await z.engine.stop();
});

test('alerts v2: 200 distinct devices fill the buffer, a second reading never evicts the lone CO alarm', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: 1_800_000_000_000 });
  const z = fakeZ2m();
  const calls = [];
  z.engine.fetch = async (url, init) => { calls.push({ url, init }); return { status: 201, text: async () => '' }; };
  await z.engine.start();
  t.mock.timers.tick(4000);
  const rules = JSON.stringify({
    version: 2,
    text: { co: 'CO {name}' },
    alerts: [{ id: 'c1', kind: 'co', enabled: true, devices: [{ topic: 'zigbee2mqtt/Hallway CO', ieee: '0xco', name: 'Hallway CO' }] }],
  });
  z.mqttIn('zigdash/alerts/config', JSON.stringify(alertsConfig()));
  z.mqttIn('zigdash/alerts/rules', rules);
  z.z2mPublished('zigbee2mqtt/Hallway CO', { carbon_monoxide: true, co: 75 });
  for (let i = 0; i < 199; i++) z.z2mPublished(`zigbee2mqtt/Plug ${i}`, { power: i });
  const pending = z.engine.flowState.alerts.pendingDevices;
  assert.equal(pending.length, 200);
  // Every slot holds a different device: a second reading replaces its own first one.
  z.z2mPublished('zigbee2mqtt/Plug 7', { power: 1007 });
  assert.equal(pending.length, 200);
  assert.ok(pending.some((e) => e.msg.topic === 'zigbee2mqtt/Hallway CO'), 'the CO alarm stays');
  const plug7 = pending.filter((e) => e.msg.topic === 'zigbee2mqtt/Plug 7');
  assert.equal(plug7.length, 1);
  assert.equal(JSON.parse(plug7[0].msg.payload).power, 1007);
  z.mqttIn('zigdash/alerts/state', JSON.stringify({ mem: {}, mem2: {}, dead: {} }));
  t.mock.timers.tick(45000);
  await flush();
  assert.equal(calls.length, 1, 'the CO alarm fires on takeover');
  await z.engine.stop();
});

test('alerts v2: malformed JSON on zigdash/alerts/rules never trips stoppedSelf', async (t) => {
  const z = fakeZ2m();
  await z.engine.start();
  for (let i = 0; i < 5; i++) z.mqttIn('zigdash/alerts/rules', '{bad json ' + i);
  for (let i = 0; i < 5; i++) z.mqttIn('zigdash/alerts/config', '{bad json ' + i);
  assert.equal(z.engine.crashTimes.length, 0);
  assert.equal(z.engine.stoppedSelf, false);
  await z.engine.stop();
});

test('history: records a reading and publishes its day record when the slot closes', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: Date.UTC(2026, 9, 22, 12, 0, 30) });
  const z = fakeZ2m();
  await z.engine.start();
  z.mqttIn('zigdash/history/config', JSON.stringify({ v: 1, timeZone: 'UTC',
    readings: [{ topic: 'zigbee2mqtt/Balcony', ieee: '0xtemp', attr: 'temperature', path: 'temperature', unit: '°C' }] }));
  t.mock.timers.tick(46000);
  assert.equal(z.last('state').flows.history, 'active');
  z.z2mPublished('zigbee2mqtt/Balcony', { temperature: 21.5 });
  t.mock.timers.tick(16 * 60000);
  const day = z.published.filter((p) => p.topic === 'zigdash/history/0xtemp/temperature/2026-10-22');
  assert.ok(day.length >= 1, 'a day record was published');
  assert.ok(day.at(-1).retain);
  assert.deepEqual(JSON.parse(day.at(-1).payload).b[0], [48, 21.5, 21.5, 21.5]);
  await z.engine.stop();
});

test('history: tallies a lamp\'s switch-ons and minutes on', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'], now: Date.UTC(2026, 9, 22, 12, 0, 30) });
  const z = fakeZ2m();
  await z.engine.start();
  z.mqttIn('zigdash/history/config', JSON.stringify({ v: 1, timeZone: 'UTC', readings: [],
    tallies: [{ topic: 'zigbee2mqtt/Lamp', ieee: '0xlamp', attr: 'state', path: 'state', kind: 'on' }] }));
  t.mock.timers.tick(46000);
  z.z2mPublished('zigbee2mqtt/Lamp', { state: 'OFF' });
  z.z2mPublished('zigbee2mqtt/Lamp', { state: 'ON' });
  const minutes = (n) => { for (let i = 0; i < n; i++) t.mock.timers.tick(60000); };
  minutes(10);
  z.z2mPublished('zigbee2mqtt/Lamp', { state: 'ON', linkquality: 40 });
  minutes(10);
  const topic = 'zigdash/history/tally/0xlamp/state/2026-10-22';
  const recs = z.published.filter((p) => p.topic === topic);
  assert.ok(recs.length >= 1, 'a tally record was published');
  const rec = JSON.parse(recs.at(-1).payload);
  assert.equal(rec.last, true);
  assert.deepEqual(rec.b.map((b) => b[1]), [1], 'one switch-on, the repeat not counted');
  assert.ok(rec.b[0][2] >= 13 && rec.b[0][2] <= 15, `minutes on in the 12:00 slot: ${rec.b[0][2]}`);
  assert.ok(!z.published.some((p) => p.topic.startsWith('zigdash/history/0xlamp/')), 'no reading record for a tally');
  await z.engine.stop();
});

test('hub/zigdash-engine.js is built from the current sources', () => {
  const r = require('child_process').spawnSync(process.execPath, [path.join(__dirname, '..', 'build.mjs'), '--check']);
  assert.equal(r.status, 0, String(r.stderr));
});

// ---------- remote (3.1) ----------

const { EventEmitter } = require('events');

function fakeRelay() {
  const client = new EventEmitter();
  client.published = [];
  client.subscribed = [];
  client.publish = (topic, payload, opts) => client.published.push({ topic, payload, opts });
  client.subscribe = (topic, opts) => client.subscribed.push({ topic, opts });
  client.end = () => { client.ended = true; };
  return client;
}

const remoteKey = crypto.randomBytes(32);
const remoteCfg = { url: 'mqtts://relay.example:8883', homeId: 'h1', username: 'hub-h1', password: 'pw', key: remoteKey.toString('base64') };

// Only device states (zigbee2mqtt/...), not the Engine's own mirrored topics (3.1.7).
const deviceUps = (relay) => relay.published.filter((p) => {
  if (!p.topic.startsWith('homes/h1/s/') || !p.payload || !p.payload.length) return false;
  const inner = H.unseal(remoteKey, p.payload);
  return inner && inner.topic.startsWith('zigbee2mqtt/');
});
const sealedUp = (relay, topic) => relay.published.filter((p) => p.topic === `homes/h1/s/${H.opaqueId(remoteKey, topic)}` && p.payload && p.payload.length);

async function withRemote() {
  const z = fakeZ2m();
  const relay = fakeRelay();
  let opened;
  z.engine.mqttConnect = (url, options) => { opened = { url, options }; return relay; };
  z.engine.remoteWipeMs = 10;
  await z.engine.start();
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('connect');
  return { z, relay, opened: () => opened };
}

test('the Engine subscribes to everything the app sends it, the relay login included', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  // 3.7.0: Chat, dormant, listens only for a client's config (hub/test/chat.test.js).
  // 3.10.0: ZigGate's copies and requests (hub/test/gates.test.js).
  // ZigGate people: only People on/off at home (hub/test/people.test.js).
  assert.deepEqual(z.subscribed.sort(), ['zigdash/alerts/#', 'zigdash/automations/#', 'zigdash/chat/clients/+', 'zigdash/gate/#', 'zigdash/gates/#', 'zigdash/history/#', 'zigdash/people/set', 'zigdash/remote/set']);
  await z.engine.stop();
});

test('remote: connects with the will, announces the hub, subscribes to commands without echo', async () => {
  const { z, relay, opened } = await withRemote();
  assert.equal(opened().url, 'mqtts://relay.example:8883');
  assert.deepEqual(opened().options.will.topic, 'homes/h1/hub');
  assert.equal(opened().options.protocolVersion, 5);
  assert.deepEqual(relay.published[0], { topic: 'homes/h1/hub', payload: 'online', opts: { qos: 1, retain: true } });
  assert.deepEqual(relay.subscribed[0], { topic: 'homes/h1/c', opts: { qos: 1, nl: true } });
  assert.equal(z.last('state').remote.connected, true);
  assert.ok(fs.existsSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-remote.json')));
  assert.ok(!z.published.some((p) => String(p.payload).includes('pw')), 'the password is never published locally');
  await z.engine.stop();
  assert.ok(relay.ended);
  assert.deepEqual(relay.published.at(-1), { topic: 'homes/h1/hub', payload: 'offline', opts: { qos: 1, retain: true } });
});

test('remote: device states go up sealed under an opaque id; bridge topics never leave', async () => {
  const { z, relay } = await withRemote();
  z.z2mPublished('zigbee2mqtt/Kitchen lamp', { state: 'ON', brightness: 120 });
  z.z2mPublished('zigbee2mqtt/bridge/devices', [{ big: true }]);
  z.z2mPublished('zigbee2mqtt/Kitchen lamp/set', { state: 'OFF' });
  const up = deviceUps(relay);
  assert.equal(up.length, 1);
  assert.ok(!up[0].topic.includes('Kitchen'), 'the relay never sees a device name');
  assert.equal(up[0].opts.retain, true);
  assert.ok(!up[0].payload.toString('latin1').includes('Kitchen'));
  const inside = H.unseal(remoteKey, up[0].payload);
  assert.equal(inside.topic, 'zigbee2mqtt/Kitchen lamp');
  assert.deepEqual(JSON.parse(inside.payload), { state: 'ON', brightness: 120 });
  assert.equal(up[0].topic, `homes/h1/s/${H.opaqueId(remoteKey, 'zigbee2mqtt/Kitchen lamp')}`);
  await z.engine.stop();
});

test('remote: changes while the relay is unreachable go up on reconnect, latest only', async () => {
  const { z, relay } = await withRemote();
  const lamp = `homes/h1/s/${H.opaqueId(remoteKey, 'zigbee2mqtt/Kitchen lamp')}`;
  const ups = () => deviceUps(relay);
  relay.emit('close');
  z.z2mPublished('zigbee2mqtt/Kitchen lamp', { state: 'ON' });
  z.z2mPublished('zigbee2mqtt/Kitchen lamp', { state: 'OFF' });
  z.z2mPublished('zigbee2mqtt/bridge/devices', [{ big: true }]);
  assert.equal(ups().length, 0, 'nothing is sent while disconnected');
  relay.emit('connect');
  assert.equal(ups().length, 1, 'one per device, the bridge never');
  assert.equal(ups()[0].topic, lamp);
  assert.deepEqual(JSON.parse(H.unseal(remoteKey, ups()[0].payload).payload), { state: 'OFF' });
  relay.emit('close');
  relay.emit('connect');
  assert.equal(ups().length, 1, 'nothing is sent twice');
  await z.engine.stop();
});

test('remote: sealed commands reach Zigbee2MQTT; anything else is dropped', async () => {
  const { z, relay } = await withRemote();
  const send = (obj, key = remoteKey) => relay.emit('message', 'homes/h1/c', H.seal(key, obj));
  send({ topic: 'zigbee2mqtt/Hallway light/set', payload: { state: 'ON' }, at: Date.now() });
  send({ topic: 'zigbee2mqtt/bridge/request/restart', payload: {}, at: Date.now() }); // not allowed
  send({ topic: 'zigbee2mqtt/Hallway light/set', payload: { state: 'OFF' }, at: Date.now() - 10 * 60000 }); // too old
  send({ topic: 'zigbee2mqtt/Hallway light/set', payload: { state: 'OFF' }, at: Date.now() }, crypto.randomBytes(32)); // wrong key
  relay.emit('message', 'homes/h1/c', Buffer.from('{"topic":"zigbee2mqtt/x/set"}')); // not sealed
  send({ topic: 'zigdash/automations/rules/a1', payload: '{"v":1}', at: Date.now() });
  assert.deepEqual(z.injected.map((i) => [i.topic, i.payload.state]), [['zigbee2mqtt/Hallway light/set', 'ON']]);
  const rule = z.published.find((p) => p.topic === 'zigdash/automations/rules/a1');
  assert.ok(rule && rule.retain);
  await z.engine.stop();
});

test('remote: a phone away can switch remote off through the relay, but never set a login', async () => {
  const { z, relay } = await withRemote();
  relay.emit('message', 'homes/h1/c', H.seal(remoteKey, { topic: 'zigdash/remote/set', payload: JSON.stringify({ ...remoteCfg, url: 'mqtts://evil.example:8883' }), at: Date.now() }));
  assert.equal(z.engine.remote.config.url, 'mqtts://relay.example:8883', 'a new login is refused');
  relay.emit('message', 'homes/h1/c', H.seal(remoteKey, { topic: 'zigdash/remote/set', payload: '{"off":true}', at: Date.now() }));
  assert.equal(z.engine.remote, null);
  await new Promise((r) => setTimeout(r, 30));
  assert.ok(relay.ended);
  assert.ok(!fs.existsSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-remote.json')));
  await z.engine.stop();
});

test('remote: turning off deletes the sealed copies on the relay, older ones included', async () => {
  const { z, relay } = await withRemote();
  z.z2mPublished('zigbee2mqtt/Kitchen lamp', { state: 'ON' });
  const lamp = `homes/h1/s/${H.opaqueId(remoteKey, 'zigbee2mqtt/Kitchen lamp')}`;
  relay.published.length = 0;
  z.mqttIn('zigdash/remote/set', JSON.stringify({ off: true }));
  const cleared = () => relay.published.filter((p) => p.payload === '' && p.opts.retain).map((p) => p.topic);
  const state = `homes/h1/s/${H.opaqueId(remoteKey, 'zigdash/automations/state')}`;
  const pinhash = `homes/h1/s/${H.opaqueId(remoteKey, 'zigdash/gate/pinhash')}`; // ZigGate's copies go up too (3.10.0)
  assert.deepEqual(cleared().sort(), ['homes/h1/hub', lamp, state, pinhash].sort());
  assert.ok(relay.subscribed.some((s) => s.topic === 'homes/h1/s/#'));
  assert.ok(!relay.ended, 'stays a moment to hear older copies');
  // An older copy from before a restart comes back retained: deleted too.
  relay.emit('message', 'homes/h1/s/0123456789abcdef01234567', Buffer.from('sealed'), { retain: true });
  relay.emit('message', 'homes/h1/s/0123456789abcdef01234567', Buffer.alloc(0), { retain: true }); // our own delete echoing
  assert.ok(cleared().includes('homes/h1/s/0123456789abcdef01234567'));
  assert.equal(cleared().filter((t) => t === 'homes/h1/s/0123456789abcdef01234567').length, 1);
  await new Promise((r) => setTimeout(r, 30));
  assert.ok(relay.ended);
  assert.ok(!z.injected.length, 'nothing reaches Zigbee2MQTT while wiping');
  await z.engine.stop();
});

test('remote: the saved config reconnects after a restart; off removes it', async () => {
  const { z } = await withRemote();
  await z.engine.stop();
  const z2 = fakeZ2m();
  const relay2 = fakeRelay();
  let reopened = false;
  z2.engine.mqttConnect = () => { reopened = true; return relay2; };
  await z2.engine.start();
  assert.ok(reopened);
  z2.mqttIn('zigdash/remote/set', JSON.stringify({ off: true }));
  assert.ok(!fs.existsSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-remote.json')));
  assert.equal(z2.last('state').remote, undefined);
  await z2.engine.stop();
});

// mqtt.js 5: a publish on a client that is ending emits 'error' "client
// disconnecting" at once (no callback). 2026-12-05: the owner's Engine was
// reloaded while its relay link was still opening; the late 'connect' made
// it "connected", each state went up the ending link, its error published a
// new state, and Zigbee2MQTT ran out of stack.
test('remote: a relay link that connects after the Engine stopped does not loop on its error', async () => {
  const z = fakeZ2m();
  const relay = fakeRelay();
  relay.publish = (topic, payload, opts) => {
    relay.published.push({ topic, payload, opts });
    if (relay.ended) relay.emit('error', new Error('client disconnecting'));
  };
  z.engine.mqttConnect = () => relay;
  await z.engine.start();
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  await z.engine.stop(); // the old copy, while its link still opens
  const before = z.published.length;
  let depth = 0;
  let deepest = 0;
  const emit = relay.emit.bind(relay);
  relay.emit = (...a) => { depth++; deepest = Math.max(deepest, depth); try { if (depth > 50) throw new RangeError('runaway'); return emit(...a); } finally { depth--; } };
  relay.emit('connect');
  relay.emit('error', new Error('client disconnecting'));
  assert.ok(deepest < 5, `relay events nested ${deepest} deep`);
  assert.ok(z.published.length - before < 5, `${z.published.length - before} publishes after stop`);
});

test('remote: the same relay error twice publishes one state; after a reconnect it is reported again', async () => {
  const { z, relay } = await withRemote();
  const states = () => z.published.filter((p) => p.topic === 'zigdash/automations/state').length;
  const n0 = states();
  relay.emit('error', new Error('client disconnecting'));
  relay.emit('error', new Error('client disconnecting'));
  assert.equal(states() - n0, 1);
  relay.emit('connect');
  assert.equal(z.last('state').remote.error, undefined);
  relay.emit('error', new Error('client disconnecting'));
  assert.equal(z.last('state').remote.error, 'client disconnecting');
  await z.engine.stop();
});

test('remote: nothing goes up a link that is ending', async () => {
  const { z, relay } = await withRemote();
  relay.disconnecting = true;
  const n0 = relay.published.length;
  z.engine.remoteSend(z.engine.remote, 'zigdash/automations/state', '{}');
  z.engine.remoteSendLive('zigdash/gate/x', '{}');
  z.engine.peopleUp('pong', {});
  z.engine.chatReply('c1', { relay: { res: 'homes/h1/x/res' } }, 'hi');
  assert.equal(relay.published.length, n0);
  relay.disconnecting = false;
  await z.engine.stop();
});

test('remote: after stop, late relay messages reach neither People nor Chat', async () => {
  const { z, relay } = await withRemote();
  let people = 0;
  let chat = 0;
  let peopleSubs = 0;
  let chatSubs = 0;
  z.engine.peopleDown = () => { people++; };
  z.engine.chatRequest = () => { chat++; };
  z.engine.peopleSubscribe = () => { peopleSubs++; };
  z.engine.chatRelaySubscribeAll = () => { chatSubs++; };
  // A linked Chat client's request topic, as chatRelaySubscribeAll keeps it.
  z.engine.chat.relay.set('homes/h1/x/req1', { id: 'c1', res: 'homes/h1/x/res1', revoked: false });
  // Live, both answer (so the checks below are not vacuous).
  relay.emit('message', 'homes/h1/svc/c', Buffer.from('{}'), { retain: false });
  relay.emit('message', 'homes/h1/x/req1', Buffer.from('{}'), { retain: false });
  relay.emit('connect');
  assert.deepEqual([people, chat, peopleSubs, chatSubs], [1, 1, 1, 1]);
  await z.engine.stop();
  relay.emit('message', 'homes/h1/svc/c', Buffer.from('{}'), { retain: false });
  relay.emit('message', 'homes/h1/x/req1', Buffer.from('{}'), { retain: false });
  relay.emit('connect');
  assert.deepEqual([people, chat, peopleSubs, chatSubs], [1, 1, 1, 1]);
});

test('remote: a connect on an ending client does not count as connected', async () => {
  const { z, relay } = await withRemote();
  relay.emit('close');
  relay.disconnecting = true;
  relay.emit('connect');
  assert.equal(z.engine.remote.connected, false);
  relay.disconnecting = false;
  await z.engine.stop();
});

test('Zigbee2MQTT\'s own log lines never reach the relay or the flows', async () => {
  const { z } = await withRemote();
  let ups = 0;
  let flows = 0;
  const up = z.engine.remoteUp.bind(z.engine);
  z.engine.remoteUp = (...a) => { ups++; return up(...a); };
  const deliver = z.engine.deliver.bind(z.engine);
  z.engine.deliver = (...a) => { flows++; return deliver(...a); };
  z.z2mPublished('zigbee2mqtt/bridge/logging', { message: 'Cannot send message', level: 'error' });
  assert.equal(ups, 0);
  assert.equal(flows, 0);
  z.z2mPublished('zigbee2mqtt/Hallway light', { state: 'ON' });
  assert.equal(ups, 1);
  await z.engine.stop();
});

test('remote: an error from the relay connection is caught and reported, never thrown', async () => {
  const { z, relay } = await withRemote();
  assert.doesNotThrow(() => relay.emit('error', Object.assign(new Error('nope'), { code: 'ECONNREFUSED' })));
  assert.equal(z.last('state').remote.error, 'ECONNREFUSED');
  await z.engine.stop();
});

// ---------- remote: what an away phone needs from the Engine (3.1.7) ----------

const ruleA = JSON.stringify({ v: 1, id: 'a1', name: 'Morning', enabled: true, trigger: { type: 'time', at: '07:00' }, conditions: [], action: { type: 'device', commands: [{ ieee: '0xlight', payload: { state: 'ON' } }] } });

test('remote: the rules, the Engine state and last runs go up sealed; the relay login never', async () => {
  const { z, relay } = await withRemote();
  assert.ok(sealedUp(relay, 'zigdash/automations/state').length >= 1, 'state on connect');
  z.mqttIn('zigdash/automations/rules/a1', ruleA);
  const rule = sealedUp(relay, 'zigdash/automations/rules/a1');
  assert.equal(rule.length, 1);
  assert.equal(rule[0].opts.retain, true);
  assert.equal(H.unseal(remoteKey, rule[0].payload).payload, ruleA);
  // A cleared rule clears on the relay too.
  z.mqttIn('zigdash/automations/rules/a1', '');
  const cleared = sealedUp(relay, 'zigdash/automations/rules/a1').map((p) => H.unseal(remoteKey, p.payload).payload);
  assert.deepEqual(cleared, [ruleA, '']);
  for (const p of relay.published.filter((x) => x.topic.startsWith('homes/h1/s/') && x.payload && x.payload.length)) {
    const inner = H.unseal(remoteKey, p.payload);
    assert.ok(!inner.topic.startsWith('zigdash/remote'), 'never the relay login');
    assert.ok(!inner.topic.startsWith('zigdash/alerts') && !inner.topic.startsWith('zigdash/history'));
  }
  await z.engine.stop();
});

test('remote: a phone that connects later finds the rules and state; each reconnect sends them again', async () => {
  const z = fakeZ2m();
  const relay = fakeRelay();
  z.engine.mqttConnect = () => relay;
  await z.engine.start();
  z.mqttIn('zigdash/automations/rules/a1', ruleA);
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  assert.equal(sealedUp(relay, 'zigdash/automations/rules/a1').length, 0, 'not before the relay answers');
  relay.emit('connect');
  assert.equal(sealedUp(relay, 'zigdash/automations/rules/a1').length, 1);
  assert.ok(sealedUp(relay, 'zigdash/automations/state').length >= 1);
  relay.emit('close');
  relay.emit('connect');
  assert.equal(sealedUp(relay, 'zigdash/automations/rules/a1').length, 2, 'sent again after an outage');
  await z.engine.stop();
});

test('remote: Start again works from away and is not kept', async () => {
  const { z, relay } = await withRemote();
  relay.emit('message', 'homes/h1/c', H.seal(remoteKey, { topic: 'zigdash/automations/control', payload: '{"cmd":"start"}', at: Date.now() }));
  const control = z.published.find((p) => p.topic === 'zigdash/automations/control');
  assert.ok(control, 'reaches the hub');
  assert.ok(!control.retain, 'a one-off, never retained');
  await z.engine.stop();
});

test('remote: the last runs found on the broker at start go up before any new run', async () => {
  const z = fakeZ2m();
  const relay = fakeRelay();
  z.engine.mqttConnect = () => relay;
  await z.engine.start();
  const recent = '[{"id":"a1","at":"2026-10-24T04:00:07.988Z","commands":1}]';
  z.mqttIn('zigdash/automations/recent', recent);
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('connect');
  const up = sealedUp(relay, 'zigdash/automations/recent');
  assert.equal(up.length, 1);
  assert.equal(H.unseal(remoteKey, up[0].payload).payload, recent);
  await z.engine.stop();
});


// ---------- a refused relay login (3.7.1, docs/design/founders-pass.md) ----------

const refusal = (code) => Object.assign(new Error('Connection refused: Not authorized'), { code });

test('remote: a refused login backs off 15 s doubling to 5 minutes, says "refused", and resets once connected', async () => {
  const z = fakeZ2m();
  const relay = fakeRelay();
  z.engine.mqttConnect = (url, options) => { relay.options = { ...options }; return relay; };
  await z.engine.start();
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  assert.equal(relay.options.reconnectPeriod, 15000);
  assert.equal(relay.options.reconnectOnConnackError, true, 'mqtt.js 5 would otherwise stop after the first refusal');
  const periods = [];
  for (let i = 0; i < 7; i++) {
    relay.emit('error', refusal(135));
    periods.push(relay.options.reconnectPeriod);
  }
  assert.deepEqual(periods, [15000, 30000, 60000, 120000, 240000, 300000, 300000]);
  assert.deepEqual(z.last('state').remote, { connected: false, error: 'refused' });

  relay.emit('connect');
  assert.equal(relay.options.reconnectPeriod, 15000);
  assert.deepEqual(z.last('state').remote, { connected: true });
  relay.emit('close');
  relay.emit('error', refusal(134));
  assert.equal(relay.options.reconnectPeriod, 15000, 'starts again at 15 s after a success');
  relay.emit('error', refusal(134));
  assert.equal(relay.options.reconnectPeriod, 30000);
  await z.engine.stop();
});

test('remote: MQTT 3.1.1 refusals (4, 5) count; other errors keep the period and say what they were', async () => {
  const z = fakeZ2m();
  const relay = fakeRelay();
  z.engine.mqttConnect = (url, options) => { relay.options = { ...options }; return relay; };
  await z.engine.start();
  z.mqttIn('zigdash/remote/set', JSON.stringify(remoteCfg));
  relay.emit('error', Object.assign(new Error('connect ECONNREFUSED'), { code: 'ECONNREFUSED' }));
  assert.equal(relay.options.reconnectPeriod, 15000);
  assert.equal(z.last('state').remote.error, 'ECONNREFUSED');
  relay.emit('error', refusal(4));
  relay.emit('error', refusal(5));
  assert.equal(relay.options.reconnectPeriod, 30000);
  assert.equal(z.last('state').remote.error, 'refused');
  relay.emit('error', refusal(136)); // server unavailable: not about the login
  assert.equal(relay.options.reconnectPeriod, 30000);
  assert.equal(z.last('state').remote.error, '136');
  await z.engine.stop();
});

test('remote: a refused login on a client without options still reports, and connecting again clears it', async () => {
  const { z, relay } = await withRemote();
  relay.emit('close');
  relay.emit('error', refusal(135));
  assert.deepEqual(z.last('state').remote, { connected: false, error: 'refused' });
  relay.emit('connect');
  assert.deepEqual(z.last('state').remote, { connected: true });
  await z.engine.stop();
});
