// The page door (hub/src/door.js, docs/design/plus-all-z2m.md §1 and §2b) on a
// fake Zigbee2MQTT. The same door inside the real Zigbee2MQTT: hub/test/z2m/
// zigdash-door.body.ts; its get against a real broker: hub/test/z2m/door-get.broker.js.
// Run: node --test hub/test/
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');
const { EventEmitter } = require('events');

process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-door-'));
const Engine = require('../zigdash-engine.js');

const BASE = 'zigbee2mqtt';
const IN = `${BASE}/zigdash/in`;
const OUT = `${BASE}/bridge/zigdash/out`;
const DAY = 'zigdash/history/0x00124b0000000001/temperature/2026-12-20';
const DAY2 = 'zigdash/history/0x00124b0000000001/temperature/2026-12-21';

/** A fake Zigbee2MQTT whose broker echoes what is published with skipReceive off, as a real one does. */
function fakeZ2m({ connected = true, echo = true, mqttSettings = {}, EngineClass = Engine } = {}) {
  for (const f of fs.readdirSync(process.env.ZIGBEE2MQTT_DATA)) fs.rmSync(path.join(process.env.ZIGBEE2MQTT_DATA, f), { force: true });
  fs.writeFileSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-gates.json'), JSON.stringify({ v: 1, gates: {}, removed: {}, pin: null }));
  const listeners = { mqtt: [], entity: [], published: [] };
  const z = { published: [], subscribed: [], out: [], logged: [], connected, echo };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
    // As Zigbee2MQTT's event bus: every listener hears it, the Engine's own included.
    emitMQTTMessagePublished: (data) => {
      if (data.topic === OUT) z.out.push(JSON.parse(data.payload));
      listeners.published.forEach((cb) => cb(data));
    },
  };
  const mqtt = {
    isConnected: () => z.connected,
    publish: (topic, payload, options) => {
      const full = `${options.baseTopic}/${topic}`;
      z.published.push({ topic: full, payload, options });
      if (z.echo && options.skipReceive === false) queueMicrotask(() => z.mqttIn(full, payload));
      return Promise.resolve();
    },
    subscribe: (topic) => { z.subscribed.push(topic); return Promise.resolve(); },
    unsubscribe: () => Promise.resolve(),
    onMessage: () => {},
  };
  const settings = { get: () => ({ mqtt: { base_topic: BASE, server: 'mqtt://127.0.0.1:1', ...mqttSettings } }) };
  const logger = {};
  for (const level of ['info', 'warning', 'error', 'debug']) logger[level] = (m) => z.logged.push(`${level}: ${m}`);
  z.engine = new EngineClass({ resolveEntity: () => undefined }, mqtt, {}, null, eventBus, null, null, null, settings, logger);
  z.engine.mqttConnect = () => { throw new Error('no broker in this test'); };
  z.mqttIn = (topic, message) => listeners.mqtt.forEach((cb) => cb({ topic, message }));
  z.z2mPublished = (topic, payload) => listeners.published.forEach((cb) => cb({ topic, payload, options: { meta: {} } }));
  z.frame = (f) => z.mqttIn(IN, typeof f === 'string' ? f : JSON.stringify(f));
  z.answers = (id) => z.out.filter((f) => f.id === id);
  z.live = () => z.out.filter((f) => f.id === undefined);
  z.at = (topic) => z.published.filter((p) => p.topic === topic);
  return z;
}

const tick = () => new Promise((resolve) => setImmediate(resolve));
const RULE = JSON.stringify({ v: 1, enabled: true, conditions: [], trigger: { type: 'time', at: '07:00' }, action: { type: 'device', commands: [{ ieee: '0xlight', payload: { state: 'ON' } }] } });

test('the list: which topics the door takes, keeps and tells', () => {
  const row = Engine.helpers.doorRow;
  assert.deepEqual(row('zigdash/automations/rules/r1'), { in: 'B', snapshot: true, live: true });
  assert.deepEqual(row('zigdash/automations/meta'), { in: 'B', snapshot: true, live: true });
  assert.deepEqual(row('zigdash/automations/control'), { in: 'B', snapshot: false, live: false });
  assert.deepEqual(row('zigdash/automations/state'), { in: null, snapshot: true, live: true });
  assert.deepEqual(row('zigdash/automations/recent'), { in: null, snapshot: true, live: true });
  assert.deepEqual(row('zigdash/remote/set'), { in: 'P', snapshot: false, live: false });
  assert.deepEqual(row('zigdash/history/config'), { in: 'B', snapshot: true, live: true });
  assert.deepEqual(row('zigdash/history/bridge/state'), { in: null, snapshot: true, live: true });
  for (const t of ['zigdash/people/set', 'zigdash/gates/0x1', 'zigdash/gate/0x1/press', 'zigdash/alerts/config', 'zigdash/chat/clients/a',
    'zigdash/backup/x', 'zigdash/automations/rules/a/b', 'zigdash/automations/rules/+', 'zigdash/automations/rules/#', 'zigdash/automations/rules/',
    `${BASE}/Lamp/set`, DAY, '', null, 7]) {
    assert.equal(row(t), null, String(t));
  }
  const day = Engine.helpers.DOOR_DAY_RE;
  assert.ok(day.test(DAY));
  for (const t of ['zigdash/history/+/temperature/2026-12-20', 'zigdash/history/#', 'zigdash/history/0x1/+/2026-12-20', 'zigdash/history/bridge/state',
    'zigdash/history/config', 'zigdash/history/tally/0x1/energy/2026-12-20', 'zigdash/history/tally/0x1/2026-12-20', 'zigdash/history/0x1/temperature/+',
    'zigdash/history/0x1/temperature/2026-12-20/x', 'zigdash/people/0x1/a/2026-12-20', 'zigdash/gates/#']) {
    assert.equal(day.test(t), false, t);
  }
});

test('hello: the whole cache with the id and r true, then the ack with the version', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.mqttIn('zigdash/automations/rules/r1', RULE);
  z.mqttIn('zigdash/automations/meta', '{"timezone":"Europe/Berlin"}');
  z.mqttIn('zigdash/history/config', '{"v":1,"readings":[]}');
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', hello: 1 });
  const got = z.answers('aaaaaaaa');
  assert.deepEqual(got.at(-1), { id: 'aaaaaaaa', ack: 1, engine: Engine.ENGINE_VERSION });
  const rows = got.slice(0, -1);
  assert.ok(rows.every((f) => f.r === true && f.id === 'aaaaaaaa'));
  assert.deepEqual(rows.map((f) => f.t).sort(), ['zigdash/automations/meta', 'zigdash/automations/rules/r1', 'zigdash/automations/state', 'zigdash/history/config']);
  assert.equal(rows.find((f) => f.t === 'zigdash/automations/rules/r1').p, RULE);
  assert.equal(JSON.parse(rows.find((f) => f.t === 'zigdash/automations/state').p).rules_loaded, 1);
  assert.equal(z.out.length, got.length, 'a hello sends nothing else');
  // A second one inside a second is answered from the same cache.
  z.frame({ id: 'bbbbbbbb', hello: 1 });
  assert.equal(z.answers('bbbbbbbb').length, got.length);
  await z.engine.stop();
});

test('a removed rule is gone from the cache; a retained recent from before a restart is in it', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.mqttIn('zigdash/automations/recent', '[{"id":"r9","at":"2026-12-20T10:00:00.000Z","commands":1}]');
  z.mqttIn('zigdash/automations/rules/r1', RULE);
  z.mqttIn('zigdash/automations/rules/r1', '');
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', hello: 1 });
  const topics = z.answers('aaaaaaaa').map((f) => f.t).filter(Boolean);
  assert.ok(!topics.includes('zigdash/automations/rules/r1'));
  assert.equal(z.answers('aaaaaaaa').find((f) => f.t === 'zigdash/automations/recent').p, '[{"id":"r9","at":"2026-12-20T10:00:00.000Z","commands":1}]');
  await z.engine.stop();
});

test('live frames: no id, r false; rules, meta, state and history config', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.out.length = 0;
  z.mqttIn('zigdash/automations/rules/r1', RULE); // a broker phone saved it
  z.mqttIn('zigdash/automations/meta', '{"timezone":"Europe/Berlin"}');
  z.mqttIn('zigdash/history/config', '{"v":1}');
  z.mqttIn('zigdash/automations/rules/r1', '');
  const live = z.live();
  assert.ok(live.every((f) => f.r === false && !('id' in f)));
  assert.deepEqual(live.map((f) => f.t), [
    'zigdash/automations/rules/r1', 'zigdash/automations/state', 'zigdash/automations/meta', 'zigdash/history/config',
    'zigdash/automations/rules/r1', 'zigdash/automations/state',
  ]);
  assert.equal(live[4].p, '');
  await z.engine.stop();
});

test('the recorder beat: one live frame a beat, none before the flow runs, offline at stop', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const z = fakeZ2m();
  await z.engine.start();
  const beats = () => z.live().filter((f) => f.t === 'zigdash/history/bridge/state');
  // The retained beat of the run before, handed over with the subscribe: not ours, not fresh.
  z.mqttIn('zigdash/history/bridge/state', 'online');
  t.mock.timers.tick(31000);
  assert.deepEqual(beats(), [], 'still watching for another recorder');
  z.frame({ id: 'aaaaaaaa', hello: 1 });
  assert.ok(!z.answers('aaaaaaaa').some((f) => f.t === 'zigdash/history/bridge/state'));
  t.mock.timers.tick(30000); // took over at 45 s, beat at 61 s
  await Promise.resolve();
  assert.deepEqual(beats(), [{ t: 'zigdash/history/bridge/state', p: 'online', r: false }], 'its own echo adds no second frame');
  z.frame({ id: 'bbbbbbbb', hello: 1 });
  assert.equal(z.answers('bbbbbbbb').find((f) => f.t === 'zigdash/history/bridge/state').p, 'online');
  await z.engine.stop();
  assert.deepEqual(beats().at(-1), { t: 'zigdash/history/bridge/state', p: 'offline', r: false });
  assert.deepEqual(z.live().at(-1), { t: 'zigdash/automations/state', p: '', r: false });
});

test('an out frame is the Engine\'s own: no relay upload, no flow input, no second frame', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const sealed = [];
  z.engine.remote = { connected: true, client: { publish: (...a) => sealed.push(a), disconnecting: false, end() {} }, key: Buffer.alloc(32, 1), prefix: 'homes/h', sent: new Set(), pending: new Map() };
  const delivered = [];
  const deliver = z.engine.deliver;
  z.engine.deliver = function (...a) { delivered.push(a); return deliver.apply(this, a); };
  z.out.length = 0;
  const before = z.published.length;
  z.engine.doorOut({ t: 'zigdash/automations/recent', p: '[]', r: false });
  assert.equal(z.out.length, 1);
  assert.deepEqual(delivered, []);
  assert.deepEqual(sealed, []);
  assert.equal(z.published.length, before);
  // The contrast: a device's state on the same bus does reach the flows and the relay.
  z.z2mPublished(`${BASE}/Lamp`, '{"state":"ON"}');
  assert.ok(delivered.length > 0);
  assert.equal(sealed.length, 1);
  z.engine.remote = null;
  await z.engine.stop();
});

test('a broker row: published once with the plan\'s options, ok on the echo, handled exactly once', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', t: 'zigdash/automations/rules/r1', p: RULE, r: true });
  assert.deepEqual(z.answers('aaaaaaaa'), [], 'no ok before the echo');
  const sent = z.at('zigdash/automations/rules/r1');
  assert.equal(sent.length, 1);
  assert.equal(sent[0].payload, RULE);
  assert.deepEqual(sent[0].options, { clientOptions: { retain: true, qos: 1 }, baseTopic: 'zigdash', skipReceive: false, skipLog: true });
  await tick();
  assert.deepEqual(z.answers('aaaaaaaa'), [{ id: 'aaaaaaaa', ok: 1 }]);
  assert.equal(z.engine.rules.size, 1);
  // One live frame for the rule, ahead of the ok.
  assert.deepEqual(z.out.map((f) => f.t || 'answer'), ['zigdash/automations/rules/r1', 'zigdash/automations/state', 'answer']);
  // A one-off is not retained.
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/automations/control', p: '{"cmd":"start"}', r: false });
  assert.equal(z.at('zigdash/automations/control')[0].options.clientOptions.retain, false);
  await tick();
  assert.deepEqual(z.answers('bbbbbbbb'), [{ id: 'bbbbbbbb', ok: 1 }]);
  // A delete.
  z.frame({ id: 'cccccccc', t: 'zigdash/automations/rules/r1', p: '', r: true });
  await tick();
  assert.deepEqual(z.answers('cccccccc'), [{ id: 'cccccccc', ok: 1 }]);
  assert.equal(z.engine.rules.size, 0);
  await z.engine.stop();
});

test('a broker row with the broker away: err at once and nothing published; no echo: err after 3 s', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const z = fakeZ2m({ connected: false });
  await z.engine.start();
  const before = z.published.length;
  z.frame({ id: 'aaaaaaaa', t: 'zigdash/automations/rules/r1', p: RULE, r: true });
  assert.deepEqual(z.answers('aaaaaaaa'), [{ id: 'aaaaaaaa', err: 'broker' }]);
  assert.equal(z.published.length, before, 'Zigbee2MQTT would keep a retained publish for its reconnect');
  z.connected = true;
  z.echo = false;
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/history/config', p: '{"v":1}', r: true });
  t.mock.timers.tick(2900);
  assert.deepEqual(z.answers('bbbbbbbb'), []);
  t.mock.timers.tick(200);
  assert.deepEqual(z.answers('bbbbbbbb'), [{ id: 'bbbbbbbb', err: 'broker' }]);
  // The echo of a later write is not taken for it.
  z.mqttIn('zigdash/history/config', '{"v":1}');
  assert.equal(z.answers('bbbbbbbb').length, 1);
  await z.engine.stop();
});

test('remote/set: to the handler in this process, never published, its payload never logged, ok after it', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const connects = [];
  z.engine.mqttConnect = (url, options) => { connects.push({ url, options }); const c = new EventEmitter(); c.publish = () => {}; c.subscribe = () => {}; c.end = () => {}; return c; };
  const cfg = { url: 'wss://relay.example.test', homeId: 'home-test-1', username: 'u-test', password: 'S3CRET-PASS', key: Buffer.alloc(32, 7).toString('base64') };
  const before = z.published.length;
  z.logged.length = 0;
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', t: 'zigdash/remote/set', p: JSON.stringify(cfg), r: false });
  assert.equal(connects.length, 1);
  assert.equal(connects[0].options.password, 'S3CRET-PASS');
  assert.deepEqual(z.answers('aaaaaaaa'), [{ id: 'aaaaaaaa', ok: 1 }]);
  const all = JSON.stringify([z.published.slice(before), z.out, z.logged]);
  assert.ok(!all.includes('S3CRET-PASS') && !all.includes(cfg.key));
  assert.ok(!z.published.slice(before).some((p) => p.topic.includes('remote')));
  // Off.
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/remote/set', p: '{"off":true}', r: false });
  assert.deepEqual(z.answers('bbbbbbbb'), [{ id: 'bbbbbbbb', ok: 1 }]);
  assert.equal(z.engine.remote, null);
  // A handler that throws: never ok, an err at once (the app waits 2 s for nothing
  // otherwise), and not one of the Engine's three errors. The answer quotes nothing.
  z.logged.length = 0;
  z.out.length = 0;
  z.frame({ id: 'cccccccc', t: 'zigdash/remote/set', p: '{not json S3CRET', r: false });
  assert.deepEqual(z.out, [{ id: 'cccccccc', err: 'frame' }]);
  assert.equal(z.engine.crashTimes.length, 0);
  assert.deepEqual(z.logged.filter((l) => !l.startsWith('debug:')), []);
  await z.engine.stop();
});

test('remote/set through the door: one info line when Remote changes (on, off, another relay), with no secret in it', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.engine.mqttConnect = () => { const c = new EventEmitter(); c.publish = () => {}; c.subscribe = () => {}; c.end = () => {}; return c; };
  const cfg = { url: 'wss://U-IN-URL:P-IN-URL@relay.example.test:8443/PATH-TOKEN?token=Q-TOKEN', homeId: 'home-test-1', username: 'u-test', password: 'S3CRET-PASS', key: Buffer.alloc(32, 7).toString('base64') };
  const secrets = [cfg.key, cfg.password, cfg.username, cfg.homeId, 'U-IN-URL', 'P-IN-URL', 'PATH-TOKEN', 'Q-TOKEN', 'token'];
  const info = () => z.logged.filter((l) => l.startsWith('info:'));
  const set = (id, body) => { z.logged.length = 0; z.frame({ id, t: 'zigdash/remote/set', p: JSON.stringify(body), r: false }); return info(); };
  const clean = (lines) => { for (const l of lines) for (const s of secrets) assert.ok(!l.includes(s), `${s} in: ${l}`); };

  let lines = set('aaaaaaaa', cfg);
  assert.deepEqual(lines, ["info: ZigDash engine: remote control turned on, relay relay.example.test, asked through Zigbee2MQTT's page"]);
  clean(lines);
  // The same again: nothing changed, nothing said.
  assert.deepEqual(set('bbbbbbbb', cfg), []);
  // Another relay.
  lines = set('cccccccc', { ...cfg, url: 'wss://other.example.test/PATH-TOKEN' });
  assert.deepEqual(lines, ["info: ZigDash engine: remote control relay changed to other.example.test, asked through Zigbee2MQTT's page"]);
  clean(lines);
  // Another home on the same relay: said, without the home's id (the old
  // one or the new one).
  lines = set('c2c2c2c2', { ...cfg, url: 'wss://other.example.test/PATH-TOKEN', homeId: 'home-test-2' });
  assert.deepEqual(lines, ["info: ZigDash engine: remote control home changed, relay other.example.test, asked through Zigbee2MQTT's page"]);
  clean(lines);
  for (const l of lines) assert.ok(!l.includes('home-test'), l);
  // The same home again: nothing said.
  assert.deepEqual(set('c3c3c3c3', { ...cfg, url: 'wss://other.example.test/PATH-TOKEN', homeId: 'home-test-2' }), []);
  // Off, and off again.
  lines = set('dddddddd', { off: true });
  assert.deepEqual(lines, ["info: ZigDash engine: remote control turned off, asked through Zigbee2MQTT's page"]);
  assert.deepEqual(set('eeeeeeee', { off: true }), []);
  // An address that can't be read is not quoted.
  lines = set('ffffffff', { ...cfg, url: 'S3CRET-NOT-A-URL' });
  assert.deepEqual(lines, ["info: ZigDash engine: remote control turned on, relay unknown, asked through Zigbee2MQTT's page"]);
  // Off again, then garbage: it changes nothing and says nothing.
  assert.deepEqual(set('gggggggg', { off: true }).length, 1);
  z.logged.length = 0;
  z.frame({ id: 'hhhhhhhh', t: 'zigdash/remote/set', p: '{not json', r: false });
  assert.deepEqual(info(), []);
  // From the broker (a phone on the home's broker), as before: no line.
  z.logged.length = 0;
  z.mqttIn('zigdash/remote/set', JSON.stringify(cfg));
  assert.ok(z.engine.remote);
  assert.deepEqual(info(), []);
  z.mqttIn('zigdash/remote/set', '{"off":true}');
  assert.deepEqual(info(), []);
  await z.engine.stop();
});

test('refused frames: unknown topic, 64 KB, bad shapes; garbage never counts as an Engine error', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const before = z.published.length;
  z.out.length = 0;
  for (const t of ['zigdash/people/set', 'zigdash/gates/0x1', 'zigdash/gate/0x1/press', 'zigdash/alerts/config', 'zigdash/automations/state',
    'zigdash/automations/recent', 'zigdash/history/bridge/state', DAY, 'zigdash/automations/rules/+', `${BASE}/Lamp/set`, 7]) {
    z.out.length = 0;
    z.frame({ id: 'aaaaaaaa', t, p: '{}', r: true });
    assert.deepEqual(z.out, [{ id: 'aaaaaaaa', err: 'topic' }], String(t));
  }
  z.out.length = 0;
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/automations/rules/r1', p: 'x'.repeat(64 * 1024 + 1), r: true });
  z.frame({ id: 'cccccccc', t: 'zigdash/automations/rules/r1', p: { v: 1 }, r: true });
  z.frame({ id: 'dddddddd' });
  assert.deepEqual(z.out, [{ id: 'bbbbbbbb', err: 'size' }, { id: 'cccccccc', err: 'frame' }, { id: 'dddddddd', err: 'frame' }]);
  // A broker row that is not a JSON object is never published: it would stay on the broker and throw at every start.
  z.out.length = 0;
  for (const p of ['y'.repeat(100), '{not json', 'null', '[1]', '7', '"text"']) {
    for (const t of ['zigdash/automations/rules/r1', 'zigdash/automations/meta', 'zigdash/automations/control', 'zigdash/history/config']) z.frame({ id: 'gggggggg', t, p, r: true });
  }
  assert.equal(z.out.length, 24);
  assert.ok(z.out.every((f) => f.id === 'gggggggg' && f.err === 'frame'));
  assert.equal(z.published.length, before);
  // Exactly 64 KB passes.
  z.frame({ id: 'eeeeeeee', t: 'zigdash/automations/meta', p: `{"a":"${'y'.repeat(64 * 1024 - 8)}"}`, r: true });
  await tick();
  assert.deepEqual(z.answers('eeeeeeee'), [{ id: 'eeeeeeee', ok: 1 }]);
  // Nobody to answer: dropped.
  z.out.length = 0;
  for (const bad of ['', 'not json', '[]', 'null', '7', '{"t":"zigdash/automations/rules/r1","p":"{}"}', '{"id":7,"hello":1}', `{"id":"${'i'.repeat(65)}","hello":1}`]) z.frame(bad);
  assert.deepEqual(z.out, []);
  assert.equal(z.engine.crashTimes.length, 0);
  assert.equal(z.published.length, before + 1);
  await z.engine.stop();
});

test('an Engine that stopped itself still answers hello and takes Start through the door', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.engine.stoppedSelf = true;
  z.engine.publishState();
  z.frame({ id: 'aaaaaaaa', hello: 1 });
  const state = z.answers('aaaaaaaa').find((f) => f.t === 'zigdash/automations/state');
  assert.equal(JSON.parse(state.p).stopped_self, true);
  assert.equal(z.answers('aaaaaaaa').at(-1).ack, 1);
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/automations/control', p: '{"cmd":"start"}', r: false });
  await tick();
  assert.deepEqual(z.answers('bbbbbbbb'), [{ id: 'bbbbbbbb', ok: 1 }]);
  assert.equal(z.engine.stoppedSelf, false);
  await z.engine.stop();
});

test('a home on its broker: the door adds no publish and no subscribe', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const z = fakeZ2m();
  await z.engine.start();
  t.mock.timers.tick(120000);
  await Promise.resolve();
  assert.ok(!z.subscribed.some((s) => s.includes('zigdash/in') || s.includes('zigdash/out') || s.startsWith(BASE)));
  assert.ok(!z.published.some((p) => p.topic.includes('zigdash/in') || p.topic.includes('zigdash/out') || p.topic.startsWith(BASE)));
  assert.ok(z.published.every((p) => p.options.skipLog === undefined), 'only door rows set skipLog');
  await z.engine.stop();
});

// "Old and new together" (plus-all-z2m.md): the Engine of ZigDash 3.19.0, the last
// release without the door, taken from git. Skipped where the tag is not fetched.
test('an Engine from before the door hears a page frame and does nothing: no answer, no publish, no error', async (t) => {
  const { spawnSync } = require('child_process');
  const old = spawnSync('git', ['show', 'v3.19.0:hub/zigdash-engine.js'], { cwd: __dirname, encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (old.status !== 0 || !old.stdout) return t.skip('no v3.19.0 in this checkout');
  assert.ok(!old.stdout.includes('zigdash/in'), 'the old Engine has no door');
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-old-engine-')), 'zigdash-engine.js');
  fs.writeFileSync(file, old.stdout);
  const z = fakeZ2m({ EngineClass: require(file) });
  await z.engine.start();
  z.mqttIn('zigdash/automations/rules/r1', RULE);
  const before = z.published.length;
  z.logged.length = 0;
  // What the new app sends on a page home: its hello, a save, a remote/set, a get.
  z.frame({ id: 'aaaaaaaa', hello: 1 });
  z.frame({ id: 'bbbbbbbb', t: 'zigdash/automations/rules/r2', p: RULE, r: true });
  z.frame({ id: 'cccccccc', t: 'zigdash/remote/set', p: '{"off":true}', r: false });
  z.frame({ id: 'dddddddd', get: [DAY] });
  await tick();
  assert.deepEqual(z.out, [], 'nothing on the out topic: the app waits its 5 s and shows Update');
  assert.equal(z.published.length, before, 'nothing published');
  assert.equal(z.engine.rules.size, 1, 'the rule it had still runs; the frame added none');
  assert.equal(z.engine.crashTimes.length, 0);
  assert.equal(z.engine.stoppedSelf, false);
  assert.deepEqual(z.logged.filter((l) => !l.startsWith('debug:')), []);
  // And a phone on the broker still works with it.
  z.mqttIn('zigdash/automations/rules/r2', RULE);
  assert.equal(z.engine.rules.size, 2);
  await z.engine.stop();
});

// ---------- get, on a fake broker client (the real broker: hub/test/z2m/door-get.broker.js) ----------

function fakeBroker(z, records = {}) {
  const clients = [];
  z.engine.mqttConnect = (url, options) => {
    const c = new EventEmitter();
    Object.assign(c, { url, options, ended: false, subscribed: null });
    c.end = (force) => { c.ended = true; c.force = force; queueMicrotask(() => c.emit('close')); };
    c.subscribe = (topics, opts, cb) => {
      c.subscribed = topics;
      cb(null, topics.map((topic) => ({ topic, qos: 1 })));
      for (const t of topics) if (records[t]) c.emit('message', t, Buffer.from(records[t]), { retain: true });
    };
    clients.push(c);
    return c;
  };
  return clients;
}

test('get: refused lists never open a connection', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  const clients = fakeBroker(z);
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', get: [DAY, 'zigdash/history/+/temperature/2026-12-20'] });
  z.frame({ id: 'bbbbbbbb', get: ['zigdash/gates/#'] });
  z.frame({ id: 'cccccccc', get: ['zigdash/history/config'] });
  z.frame({ id: 'dddddddd', get: [] });
  z.frame({ id: 'eeeeeeee', get: DAY });
  z.frame({ id: 'ffffffff', get: Array.from({ length: 65 }, (_, i) => `zigdash/history/0x${i}/temperature/2026-12-20`) });
  assert.deepEqual(z.out, [
    { id: 'aaaaaaaa', err: 'topic' }, { id: 'bbbbbbbb', err: 'topic' }, { id: 'cccccccc', err: 'topic' },
    { id: 'dddddddd', err: 'frame' }, { id: 'eeeeeeee', err: 'frame' }, { id: 'ffffffff', err: 'size' },
  ]);
  assert.equal(clients.length, 0);
  await z.engine.stop();
});

test('get: Zigbee2MQTT\'s broker settings, a client id of its own, records then done, always ended', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const ca = path.join(process.env.ZIGBEE2MQTT_DATA, '..', `zigdash-door-ca-${process.pid}.pem`);
  fs.writeFileSync(ca, 'made-up-ca');
  const z = fakeZ2m({ mqttSettings: { server: 'mqtts://broker.example.test:8883', user: 'u-test', password: 'p-test', client_id: 'z2m-own', version: 5, keepalive: 30, ca, reject_unauthorized: false, server_name: 'broker.example.test' } });
  await z.engine.start();
  const clients = fakeBroker(z, { [DAY]: '{"v":1,"unit":"C","b":[1,2]}' });
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', get: [DAY, DAY2, DAY] });
  const c = clients[0];
  assert.equal(c.url, 'mqtts://broker.example.test:8883');
  assert.match(c.options.clientId, /^zigdash-get-[0-9a-f]{12}$/);
  assert.deepEqual({ ...c.options, clientId: undefined, ca: String(c.options.ca) }, {
    clientId: undefined, reconnectPeriod: 0, connectTimeout: 5000, clean: true, protocolVersion: 5, keepalive: 30,
    ca: 'made-up-ca', username: 'u-test', password: 'p-test', rejectUnauthorized: false, servername: 'broker.example.test',
  });
  assert.ok(!('will' in c.options));
  c.emit('connect');
  assert.deepEqual(c.subscribed, [DAY, DAY2]);
  assert.deepEqual(z.out, [{ t: DAY, p: '{"v":1,"unit":"C","b":[1,2]}', r: true, id: 'aaaaaaaa' }]);
  t.mock.timers.tick(299);
  assert.equal(z.out.length, 1);
  t.mock.timers.tick(2);
  assert.deepEqual(z.out.at(-1), { id: 'aaaaaaaa', done: 1 }, '300 ms after the last record');
  assert.equal(c.ended, true);
  // No record at all: 1.5 s after the acknowledgement.
  z.out.length = 0;
  z.frame({ id: 'bbbbbbbb', get: [DAY2] });
  clients[1].emit('connect');
  // A live write in the window is not a retained record.
  clients[1].emit('message', DAY2, Buffer.from('{"v":1}'), { retain: false });
  t.mock.timers.tick(1499);
  assert.deepEqual(z.out, []);
  t.mock.timers.tick(2);
  assert.deepEqual(z.out, [{ id: 'bbbbbbbb', done: 1 }]);
  // Every topic answered: done at once.
  z.out.length = 0;
  z.frame({ id: 'cccccccc', get: [DAY] });
  clients[2].emit('connect');
  assert.deepEqual(z.out.at(-1), { id: 'cccccccc', done: 1 });
  assert.ok(clients.every((x) => x.ended));
  fs.rmSync(ca, { force: true });
  await z.engine.stop();
});

test('get: a failure is err broker and never one of the Engine\'s errors', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const z = fakeZ2m({ mqttSettings: { ca: path.join(process.env.ZIGBEE2MQTT_DATA, 'no-such-ca.pem') } });
  await z.engine.start();
  const clients = fakeBroker(z);
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', get: [DAY] });
  assert.deepEqual(z.out, [{ id: 'aaaaaaaa', err: 'broker' }], 'an unreadable certificate file');
  assert.equal(clients.length, 0);
  await z.engine.stop();

  const y = fakeZ2m();
  await y.engine.start();
  const cs = fakeBroker(y);
  y.out.length = 0;
  y.frame({ id: 'bbbbbbbb', get: [DAY] });
  cs[0].emit('error', Object.assign(new Error('Connection refused: Not authorized'), { code: 5 }));
  assert.deepEqual(y.out, [{ id: 'bbbbbbbb', err: 'broker' }]);
  assert.equal(cs[0].ended, true);
  // Never connects: 5 s.
  y.frame({ id: 'cccccccc', get: [DAY] });
  t.mock.timers.tick(4999);
  assert.equal(y.answers('cccccccc').length, 0);
  t.mock.timers.tick(2);
  assert.deepEqual(y.answers('cccccccc'), [{ id: 'cccccccc', err: 'broker' }]);
  assert.equal(cs[1].ended, true);
  // A refused subscribe.
  y.frame({ id: 'dddddddd', get: [DAY] });
  cs[2].subscribe = (topics, opts, cb) => cb(null, topics.map((topic) => ({ topic, qos: 128 })));
  cs[2].emit('connect');
  assert.deepEqual(y.answers('dddddddd'), [{ id: 'dddddddd', err: 'broker' }]);
  // A connect function that throws.
  y.engine.mqttConnect = () => { throw new Error('no mqtt module'); };
  y.frame({ id: 'eeeeeeee', get: [DAY] });
  assert.deepEqual(y.answers('eeeeeeee'), [{ id: 'eeeeeeee', err: 'broker' }]);
  // The connection drops after a record: the get fails, it is not half an answer called done.
  const more = fakeBroker(y, { [DAY]: '{"v":1}' });
  y.frame({ id: 'ffffffff', get: [DAY, DAY2] });
  more[0].emit('connect');
  more[0].emit('close');
  assert.deepEqual(y.answers('ffffffff').at(-1), { id: 'ffffffff', err: 'broker' });
  assert.equal(y.engine.crashTimes.length + z.engine.crashTimes.length, 0);
  await y.engine.stop();
});

test('get: two at a time, more wait; stop ends the connections and drops the rest', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'setInterval', 'Date'] });
  const z = fakeZ2m();
  await z.engine.start();
  const clients = fakeBroker(z, { [DAY]: '{"v":1}' });
  z.out.length = 0;
  for (const id of ['aaaaaaaa', 'bbbbbbbb', 'cccccccc', 'dddddddd']) z.frame({ id, get: [DAY, DAY2] });
  assert.equal(clients.length, 2);
  clients[0].emit('connect');
  clients[1].emit('connect');
  // Each record carries its own asker's id.
  assert.deepEqual(z.out.map((f) => f.id), ['aaaaaaaa', 'bbbbbbbb']);
  t.mock.timers.tick(301);
  assert.deepEqual(z.out.filter((f) => f.done).map((f) => f.id), ['aaaaaaaa', 'bbbbbbbb']);
  assert.equal(clients.length, 4, 'the waiting two start');
  clients[2].emit('connect');
  const before = z.out.length;
  await z.engine.stop();
  assert.ok(clients.every((c) => c.ended), 'every connection ended');
  t.mock.timers.tick(10000);
  assert.deepEqual(z.out.slice(before).filter((f) => f.id), [], 'no answer after stop');
});

test('a broker row whose handler throws is answered err, never ok', async () => {
  const z = fakeZ2m();
  await z.engine.start();
  z.engine.seedLastValues = () => { throw new Error('made-up failure'); };
  z.out.length = 0;
  z.frame({ id: 'aaaaaaaa', t: 'zigdash/automations/rules/r1', p: RULE, r: true });
  await tick();
  assert.deepEqual(z.answers('aaaaaaaa'), [{ id: 'aaaaaaaa', err: 'frame' }]);
  assert.equal(z.engine.crashTimes.length, 1, 'counted as the same write from a broker phone is');
  await z.engine.stop();
});
