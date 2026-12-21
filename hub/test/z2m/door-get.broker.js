// The page door's History get (hub/src/door.js, docs/design/plus-all-z2m.md §1)
// against a REAL broker: two Mosquittos on 127.0.0.1 (one open, one with a
// login), the real mqtt.js that Zigbee2MQTT ships, the built Engine on a fake
// Zigbee2MQTT shell. Real time, no fake timers.
//
// Run by hub/test/z2m/run.sh, or by hand:
//   ZIGDASH_MQTT=~/.cache/zigdash/z2m-2.14.4/node_modules/mqtt node --test hub/test/z2m/door-get.broker.js
// Needs mosquitto and mosquitto_passwd on the PATH. Not part of CI's hub/test/*.test.js.
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');
const { spawn, execFileSync } = require('child_process');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-door-get-'));
process.env.ZIGBEE2MQTT_DATA = path.join(tmp, 'data');
fs.mkdirSync(process.env.ZIGBEE2MQTT_DATA);
const Engine = require(process.env.ZIGDASH_ENGINE || '../../zigdash-engine.js');
const mqtt = require(process.env.ZIGDASH_MQTT || 'mqtt');

const OPEN_PORT = 18931;
const LOGIN_PORT = 18932;
const USER = 'hub-test';
const PASS = 'made-up-pass';
const IEEE = '0x00124b0000000001';
const day = (attr, date) => `zigdash/history/${IEEE}/${attr}/${date}`;
const BEFORE = day('temperature', '2026-12-19');
const OWN = day('temperature', '2026-12-21');
const ABSENT = day('temperature', '2026-12-01');
// A day record as the history flow writes it: [slot, average, min, max] per quarter hour.
const record = (n) => JSON.stringify({ v: 1, unit: '°C', b: Array.from({ length: n }, (_, i) => [i, 20 + i / 10, 19.5, 21.5]) });

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const brokers = [];

async function mosquitto(name, port, lines) {
  const conf = path.join(tmp, `${name}.conf`);
  const log = path.join(tmp, `${name}.log`);
  fs.writeFileSync(conf, [`listener ${port} 127.0.0.1`, 'persistence false', `log_dest file ${log}`, 'log_type all', 'connection_messages true', ...lines].join('\n') + '\n');
  const child = spawn('mosquitto', ['-c', conf], { stdio: 'ignore' });
  brokers.push(child);
  // Up when a client gets in.
  for (let i = 0; i < 50; i++) {
    const ok = await new Promise((resolve) => {
      const c = mqtt.connect(`mqtt://127.0.0.1:${port}`, { reconnectPeriod: 0, connectTimeout: 500, username: USER, password: PASS });
      c.on('connect', () => { c.end(true); resolve(true); });
      c.on('error', () => { c.end(true); resolve(false); });
    });
    if (ok) return log;
    await sleep(100);
  }
  throw new Error(`mosquitto ${name} did not start`);
}

/** A phone or a recorder on the broker: publishes retained, waits for the broker's acknowledgement. */
async function writeRetained(port, topic, payload, login = {}) {
  const c = mqtt.connect(`mqtt://127.0.0.1:${port}`, { reconnectPeriod: 0, ...login });
  await new Promise((resolve, reject) => { c.on('connect', resolve); c.on('error', reject); });
  await new Promise((resolve, reject) => c.publish(topic, payload, { qos: 1, retain: true }, (e) => (e ? reject(e) : resolve())));
  await new Promise((resolve) => c.end(false, {}, resolve));
}

/** The Engine on a fake Zigbee2MQTT whose own broker link is a real client on [port]. */
async function hub(port, mqttSettings = {}) {
  const listeners = { mqtt: [] };
  const h = { out: [], clients: [], most: 0, publishedTopics: new Set(), warnings: [] };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: () => {},
    onMQTTMessagePublished: () => {},
    removeListeners: () => { listeners.mqtt = []; },
    emitMQTTMessagePublished: (data) => { if (data.topic === 'zigbee2mqtt/bridge/zigdash/out') h.out.push({ at: Date.now(), ...JSON.parse(data.payload) }); },
  };
  // Zigbee2MQTT's shared connection, with its publishedTopics rule: what it
  // published itself it never hears again.
  const shared = mqtt.connect(`mqtt://127.0.0.1:${port}`, { reconnectPeriod: 0, username: mqttSettings.user, password: mqttSettings.realPassword || mqttSettings.password });
  await new Promise((resolve, reject) => { shared.on('connect', resolve); shared.on('error', reject); });
  shared.on('message', (topic, message) => {
    if (h.publishedTopics.has(topic)) return;
    listeners.mqtt.forEach((cb) => cb({ topic, message: message.toString() }));
  });
  const z2mMqtt = {
    isConnected: () => shared.connected,
    publish: (topic, payload, options) => {
      const full = `${options.baseTopic}/${topic}`;
      if (options.skipReceive !== false) h.publishedTopics.add(full);
      return new Promise((resolve) => shared.publish(full, payload, options.clientOptions, () => resolve()));
    },
    subscribe: (topic) => new Promise((resolve) => shared.subscribe(topic, () => resolve())),
    unsubscribe: (topic) => new Promise((resolve) => shared.unsubscribe(topic, () => resolve())),
    onMessage: () => {},
  };
  const { realPassword, ...asSettings } = mqttSettings;
  const settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt', server: `mqtt://127.0.0.1:${port}`, ...asSettings } }) };
  const logger = { info() {}, warning(m) { h.warnings.push(m); }, error(m) { h.warnings.push(m); }, debug() {} };
  fs.writeFileSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-gates.json'), JSON.stringify({ v: 1, gates: {}, removed: {}, pin: null }));
  h.engine = new Engine({ resolveEntity: () => undefined }, z2mMqtt, {}, null, eventBus, null, null, null, settings, logger);
  h.engine.mqttConnect = (url, options) => {
    const c = mqtt.connect(url, options);
    h.clients.push(c);
    const open = () => h.clients.filter((x) => x.connected).length;
    c.on('connect', () => { h.most = Math.max(h.most, open()); });
    return c;
  };
  await h.engine.start();
  h.frame = (f) => listeners.mqtt.forEach((cb) => cb({ topic: 'zigbee2mqtt/zigdash/in', message: JSON.stringify(f) }));
  /** Sends a get and resolves with its frames once done or err arrived. */
  h.get = async (id, topics, limitMs = 8000) => {
    const sentAt = Date.now();
    h.frame({ id, get: topics });
    for (;;) {
      const mine = h.out.filter((f) => f.id === id);
      const end = mine.find((f) => f.done || f.err);
      if (end) return { records: mine.filter((f) => f.t), end, ms: end.at - sentAt };
      if (Date.now() - sentAt > limitMs) throw new Error(`get ${id} never ended`);
      await sleep(10);
    }
  };
  h.stop = async () => {
    // Whatever else a case checks: nothing in it was an Engine error.
    assert.deepEqual(h.warnings, []);
    assert.equal(h.engine.crashTimes.length, 0);
    await h.engine.stop();
    await new Promise((resolve) => shared.end(false, {}, resolve));
  };
  /** Every connection a get opened is closed, on the client's side. */
  h.allClosed = async () => {
    for (let i = 0; i < 50 && h.clients.some((c) => !c.disconnected); i++) await sleep(20);
    return h.clients.length > 0 && h.clients.every((c) => c.disconnected && !c.connected);
  };
  return h;
}

/** The broker's own word: every get client that came in also left. */
function brokerSawThemLeave(log) {
  const text = fs.readFileSync(log, 'utf8');
  const came = [...text.matchAll(/New client connected from [^\n]* as (zigdash-get-[0-9a-f]+)/g)].map((m) => m[1]);
  const left = came.filter((id) => new RegExp(`Client ${id}[^\\n]*(disconnected|closed its connection)`).test(text));
  return { came: came.length, left: left.length };
}

let openLog;
let loginLog;

test.before(async () => {
  const passwd = path.join(tmp, 'passwd');
  execFileSync('mosquitto_passwd', ['-b', '-c', passwd, USER, PASS], { stdio: 'ignore' });
  fs.chmodSync(passwd, 0o600);
  openLog = await mosquitto('open', OPEN_PORT, ['allow_anonymous true']);
  loginLog = await mosquitto('login', LOGIN_PORT, ['allow_anonymous false', `password_file ${passwd}`]);
  // A day the recorder wrote before this Zigbee2MQTT started.
  await writeRetained(OPEN_PORT, BEFORE, record(40));
  await writeRetained(LOGIN_PORT, BEFORE, record(40), { username: USER, password: PASS });
});

test.after(async () => {
  for (const b of brokers) b.kill('SIGTERM');
  await sleep(200);
  fs.rmSync(tmp, { recursive: true, force: true });
});

test('open broker: a day written before start, in full, then done', async () => {
  const h = await hub(OPEN_PORT);
  const got = await h.get('aaaaaaaa', [BEFORE]);
  assert.deepEqual(got.records.map(({ at, ...f }) => f), [{ t: BEFORE, p: record(40), r: true, id: 'aaaaaaaa' }]);
  assert.deepEqual({ id: got.end.id, done: got.end.done }, { id: 'aaaaaaaa', done: 1 });
  assert.ok(got.ms < 1000, `every topic answered: done at once (${got.ms} ms)`);
  assert.ok(await h.allClosed());
  await h.stop();
});

test('open broker: a day the Engine itself wrote this run, which Zigbee2MQTT\'s own connection never hears', async () => {
  const h = await hub(OPEN_PORT);
  // As the history flow publishes a day record (flowPublish -> publishFull).
  h.engine.publishFull(OWN, record(12), true);
  await sleep(150);
  assert.ok(h.publishedTopics.has(OWN), 'the shared connection drops this topic from now on');
  const got = await h.get('aaaaaaaa', [OWN, BEFORE]);
  assert.deepEqual(got.records.map((f) => [f.t, f.p]).sort(), [[BEFORE, record(40)], [OWN, record(12)]].sort());
  assert.equal(got.end.done, 1);
  // Rewritten 15 minutes later: the next get reads the new one.
  h.engine.publishFull(OWN, record(13), true);
  await sleep(150);
  const again = await h.get('bbbbbbbb', [OWN]);
  assert.deepEqual(again.records.map((f) => f.p), [record(13)]);
  assert.ok(await h.allClosed());
  await h.stop();
});

test('open broker: an absent day ends the get 300 ms after the last record; only absent days, 1.5 s', async () => {
  const h = await hub(OPEN_PORT);
  const got = await h.get('aaaaaaaa', [BEFORE, ABSENT]);
  assert.deepEqual(got.records.map((f) => f.t), [BEFORE]);
  assert.equal(got.end.done, 1);
  const after = got.end.at - got.records[0].at;
  assert.ok(after >= 250 && after <= 600, `done ${after} ms after the last record`);
  const none = await h.get('bbbbbbbb', [ABSENT, day('humidity', '2026-12-02')]);
  assert.deepEqual(none.records, []);
  assert.equal(none.end.done, 1);
  assert.ok(none.ms >= 1400 && none.ms <= 2500, `done after ${none.ms} ms`);
  assert.ok(await h.allClosed());
  await h.stop();
});

test('open broker: two gets at once, a third and fourth wait; each asker gets its own records', async () => {
  const h = await hub(OPEN_PORT);
  const all = await Promise.all([
    h.get('aaaaaaaa', [BEFORE, ABSENT]),
    h.get('bbbbbbbb', [BEFORE]),
    h.get('cccccccc', [OWN, BEFORE]),
    h.get('dddddddd', [ABSENT]),
  ]);
  assert.deepEqual(all.map((g) => g.end.done), [1, 1, 1, 1]);
  assert.deepEqual(all.map((g) => g.records.map((f) => f.t).sort()), [[BEFORE], [BEFORE], [BEFORE, OWN].sort(), []]);
  assert.ok(all.every((g) => g.records.every((f) => f.id === g.end.id && f.r === true)));
  assert.equal(h.clients.length, 4, 'a connection each');
  assert.ok(h.most <= 2, `never more than two connections at a time (saw ${h.most})`);
  assert.ok(await h.allClosed());
  await h.stop();
});

test('a broker with a login: the right one reads, a wrong one is err broker and no Engine error', async () => {
  const good = await hub(LOGIN_PORT, { user: USER, password: PASS, version: 5 });
  const got = await good.get('aaaaaaaa', [BEFORE]);
  assert.deepEqual(got.records.map((f) => f.p), [record(40)]);
  assert.equal(got.end.done, 1);
  assert.ok(await good.allClosed());
  await good.stop();

  // Zigbee2MQTT's own link is up (realPassword); the settings the get reads hold a wrong password.
  const bad = await hub(LOGIN_PORT, { user: USER, password: 'wrong-pass', realPassword: PASS });
  const refused = await bad.get('bbbbbbbb', [BEFORE]);
  assert.deepEqual(refused.records, []);
  assert.equal(refused.end.err, 'broker');
  assert.ok(refused.ms < 5000);
  assert.equal(bad.engine.crashTimes.length, 0);
  assert.equal(bad.engine.stoppedSelf, false);
  assert.ok(await bad.allClosed());
  await bad.stop();
});

test('an unreadable certificate file and a broker that is not there: err broker, no Engine error', async () => {
  const h = await hub(OPEN_PORT, { ca: path.join(tmp, 'no-such-ca.pem') });
  const got = await h.get('aaaaaaaa', [BEFORE]);
  assert.equal(got.end.err, 'broker');
  assert.equal(h.clients.length, 0, 'no connection was opened');
  // A file that is there but cannot be read.
  const locked = path.join(tmp, 'locked.pem');
  fs.writeFileSync(locked, 'made-up');
  fs.chmodSync(locked, 0o000);
  const key = await hub(OPEN_PORT, { key: locked, cert: locked });
  if (process.getuid && process.getuid() !== 0) assert.equal((await key.get('bbbbbbbb', [BEFORE])).end.err, 'broker');
  assert.equal(h.engine.crashTimes.length + key.engine.crashTimes.length, 0);
  await key.stop();
  await h.stop();

  const gone = await hub(OPEN_PORT);
  gone.engine.settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt', server: 'mqtt://127.0.0.1:18939' } }) };
  const none = await gone.get('cccccccc', [BEFORE]);
  assert.equal(none.end.err, 'broker');
  assert.equal(gone.engine.crashTimes.length, 0);
  assert.ok(await gone.allClosed());
  await gone.stop();
});

test('stop in the middle of a get closes its connection and answers nothing', async () => {
  const h = await hub(OPEN_PORT);
  h.frame({ id: 'aaaaaaaa', get: [ABSENT] });
  h.frame({ id: 'bbbbbbbb', get: [ABSENT] });
  h.frame({ id: 'cccccccc', get: [ABSENT] }); // waits behind the two
  await sleep(200);
  assert.equal(h.clients.length, 2);
  await h.stop();
  assert.ok(await h.allClosed());
  await sleep(1800);
  assert.deepEqual(h.out.filter((f) => f.id), []);
  assert.equal(h.clients.length, 2, 'the waiting get never started');
});

test('the brokers saw every get connection leave', async () => {
  await sleep(300);
  for (const log of [openLog, loginLog]) {
    const seen = brokerSawThemLeave(log);
    assert.ok(seen.came > 0, `get clients in ${path.basename(log)}`);
    assert.equal(seen.left, seen.came, path.basename(log));
  }
});
