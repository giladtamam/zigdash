// ZigGate people: a person's gates and gate state (gates.mjs) against a real
// Mosquitto with dynamic security, started here on a free local port (skipped
// when mosquitto isn't installed), and fake Engines as in svc.test.mjs. Every
// key is made here.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import mqtt from 'mqtt';
import { expectContact } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeSms } from '../signin.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const b64 = (buf) => Buffer.from(buf).toString('base64url');
const SPKI = Buffer.from('302a300506032b6570032100', 'hex');
const pubKey = (raw) => crypto.createPublicKey({ key: Buffer.concat([SPKI, Buffer.from(raw, 'base64url')]), format: 'der', type: 'spki' });

function keyPair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}
const signMsg = (privateKey, msg) => {
  const m = Buffer.from(JSON.stringify(msg));
  return JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, privateKey)) });
};
const openMsg = (pub, payload) => {
  try {
    const env = JSON.parse(payload.toString());
    const m = Buffer.from(env.m, 'base64url');
    return crypto.verify(null, m, pubKey(pub), Buffer.from(env.s, 'base64url')) ? JSON.parse(m.toString()) : null;
  } catch { return null; }
};

test('ZigGate people: a person\'s press', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-press-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const adminPw = crypto.randomBytes(12).toString('hex');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', adminPw]).status, 0);
  const port = await freePort();
  fs.writeFileSync(path.join(dir, 'mosquitto.conf'),
    `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const broker = spawn('mosquitto', ['-c', path.join(dir, 'mosquitto.conf')], { stdio: 'ignore' });
  t.after(() => broker.kill());
  await sleep(600);

  const url = `mqtt://127.0.0.1:${port}`;
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  const env = { VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: url, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw, HUB_URL: url, PHONE_URL: url, DB: path.join(dir, 'verifier.db'), PEOPLE_KEY_FILE: keyFile, PEOPLE_CONTACTS: 'email,sms' };
  // The verifier's clock, moved forward by the tests; requests are signed in it.
  let offset = 0;
  const clock = () => Date.now() + offset;
  const sms = fakeSms();
  const v = createVerifier(env, { now: clock, sms, svcPingMs: 0, svcAnswerMs: 600 });
  const httpPort = await v.start();
  t.after(() => v.stop());
  await v.svc.ready();

  const clients = [];
  t.after(() => { for (const c of clients) c.end(true); });
  const connect = (c, id) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: id, protocolVersion: 5, reconnectPeriod: 0 });
    clients.push(client);
    client.once('connect', () => resolve(client));
    client.once('error', (e) => { client.end(true); resolve({ error: e.code || e.message }); });
  });
  const api = async (method, p, { headers = {} } = {}) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${p}`, { method, headers });
    return { status: res.status, body: await res.json() };
  };
  const signUp = (number, { approve = true } = {}) => {
    const person = v.people.createPerson({ name: 'Dana', phoneNumber: number });
    const key = keyPair();
    const phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    if (approve) v.people.approvePhone(phone.id);
    v.people.createSession(phone.id);
    return { person, phone, key };
  };
  /** A GET signed by [who]'s device key, in the verifier's clock. */
  const get = (who, p) => {
    const time = String(Math.floor(clock() / 1000));
    const n = b64(crypto.randomBytes(12));
    const sig = crypto.sign(null, Buffer.from(signedText('GET', p, time, n, Buffer.alloc(0))), who.key.privateKey);
    return api('GET', p, { headers: { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig) } });
  };
  const stateUrl = (home, gate) => `/v1/people/state?home=${home}&gate=${encodeURIComponent(gate)}`;

  /** A Home with People on and its Engine's key known; [listen] starts a fake Engine for it. */
  const newHome = async (token, { listen = true } = {}) => {
    const made = await fetch(`http://127.0.0.1:${httpPort}/v1/homes`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ purchaseToken: token }),
    }).then((r) => r.json());
    const home = made.homeId;
    const servicePub = v.svc.makeServiceKey(home);
    const engine = keyPair();
    assert.equal(v.svc.setEnginePub(home, engine.publicKey), true);
    const fake = { home, pings: 0, states: 0, state: 'closed', gates: [], presses: [], press: 'ok', hubSkew: 0, delay: 0, pongDelay: 0 };
    if (!listen) return fake;
    // As hub/src/people.js answers ping and state?.
    const hub = await connect(made.hub, `engine-${home}`);
    assert.ok(!hub.error, hub.error);
    hub.on('message', (topic, payload) => {
      const msg = openMsg(servicePub, payload);
      if (!msg) return;
      let t, b;
      if (msg.t === 'ping') {
        fake.pings++;
        [t, b] = ['pong', { re: msg.n, hub: Date.now() + fake.hubSkew, gates: fake.gates }];
        if (fake.pongDelay) {
          const out = signMsg(engine.privateKey, { v: 1, t, at: Date.now(), n: b64(crypto.randomBytes(16)), b });
          setTimeout(() => hub.publish(`homes/${home}/svc/s`, out, { qos: 1 }), fake.pongDelay);
          return;
        }
      } else if (msg.t === 'state?') {
        fake.states++;
        const gate = msg.b.gate;
        const known = fake.gates.some((g) => g.key === gate);
        [t, b] = ['state', fake.state === 'unavailable' ? { re: msg.n, gate, unavailable: true }
          : !known ? { re: msg.n, gate, unknownGate: true } : { re: msg.n, gate, state: fake.state }];
      } else if (msg.t === 'press') {
        fake.presses.push(msg.b);
        if (fake.press === 'silent') return;
        [t, b] = ['result', fake.press === 'ok' ? { re: msg.n, id: msg.b.id, ok: true, hub: Date.now() } : { re: msg.n, id: msg.b.id, why: fake.press }];
        if (fake.delay) {
          const out = signMsg(engine.privateKey, { v: 1, t, at: Date.now(), n: b64(crypto.randomBytes(16)), b });
          setTimeout(() => hub.publish(`homes/${home}/svc/s`, out, { qos: 1 }), fake.delay);
          return;
        }
      } else return;
      hub.publish(`homes/${home}/svc/s`, signMsg(engine.privateKey, { v: 1, t, at: Date.now(), n: b64(crypto.randomBytes(16)), b }), { qos: 1 });
    });
    await hub.subscribeAsync(`homes/${home}/svc/c`, { qos: 1 });
    return fake;
  };

  /** A POST signed by [who]'s device key. */
  const post = (who, p, json) => {
    const raw = Buffer.from(JSON.stringify(json));
    const time = String(Math.floor(clock() / 1000));
    const n = b64(crypto.randomBytes(12));
    const sig = crypto.sign(null, Buffer.from(signedText('POST', p, time, n, raw)), who.key.privateKey);
    return fetch(`http://127.0.0.1:${httpPort}${p}`, { method: 'POST', body: raw, headers: { 'Content-Type': 'application/json', 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig) } })
      .then(async (r) => ({ status: r.status, body: await r.json() }));
  };
  let ids = 0;
  const press = (who, home, gate, id = `p${++ids}`) => post(who, '/v1/people/press', { home, gate, id });

  const A = await newHome('test-pro-A');
  A.gates = [
    { key: 'g1', name: 'Front gate', input: 'open', autoClose: false, people: true },
    { key: 'g2', name: 'Garage', input: 'step', autoClose: false, people: false },
  ];
  const B = await newHome('test-pro-B', { listen: false }); // its hub away
  const C = await newHome('test-pro-C');
  C.gates = [{ key: 'c1', name: 'Other gate', input: 'open', autoClose: true, people: true }];

  const member = signUp('+972500000021');
  v.people.addToHome(member.person.id, A.home, 'member');
  v.people.addToHome(member.person.id, B.home, 'member');
  v.people.renameInHome(member.person.id, A.home, 'Dana');
  const owner = signUp('+972500000022');
  assert.equal(v.people.claimOwner(owner.person.id, A.home), 'ok');
  const other = signUp('+972500000023');
  assert.equal(v.people.claimOwner(other.person.id, C.home), 'ok');
  const advance = (ms) => { offset += ms; };

  await t.test('a member presses a People gate: the Engine gets the hub time, a verifier id, the person and the owner\'s name for them', async () => {
    const r = await press(member, A.home, 'g1', 'tap-1');
    assert.deepEqual(r, { status: 200, body: { ok: true } });
    const sent = A.presses.at(-1);
    assert.equal(sent.gate, 'g1');
    assert.equal(sent.expect, 'closed');
    assert.equal(sent.person, member.person.id);
    assert.equal(sent.name, 'Dana');
    assert.notEqual(sent.id, 'tap-1', 'the Engine never sees the phone\'s id');
    assert.ok(Math.abs(sent.at - Date.now()) < 2000);
    const row = v.press.logOf(A.home)[0];
    assert.deepEqual([row.gate, row.person, row.phone, row.why], ['g1', member.person.id, member.phone.id, 'ok']);
  });

  await t.test('the same id again gets the first answer and never a second press', async () => {
    advance(4000);
    const n = A.presses.length;
    const r = await press(member, A.home, 'g1', 'tap-1');
    assert.deepEqual(r.body, { ok: true });
    assert.equal(A.presses.length, n);
  });

  await t.test('the Engine\'s refusal is passed on; a hub that never answers is not_pressed; a hub away is offline', async () => {
    advance(4000);
    A.press = 'may_be_open';
    assert.deepEqual((await press(member, A.home, 'g1')).body, { why: 'may_be_open' });
    advance(4000);
    A.press = 'silent';
    assert.deepEqual((await press(member, A.home, 'g1')).body, { why: 'not_pressed' }, 'no answer in time: it may have gone out');
    A.press = 'ok';
    advance(4000);
    assert.deepEqual((await press(member, B.home, 'b1')).body, { why: 'offline' }, 'a hub away');
  });

  await t.test('a gate not for People, another Home, a pending phone: refused before the hub is asked', async () => {
    advance(4000);
    const n = A.presses.length;
    assert.equal((await press(member, A.home, 'g2')).status, 403);
    advance(4000);
    assert.equal((await press(member, C.home, 'c1')).status, 403, 'not a member');
    const fresh = signUp('+972500000024', { approve: false });
    v.people.addToHome(fresh.person.id, A.home, 'member');
    const r = await press(fresh, A.home, 'g1');
    assert.equal(r.status, 401, 'pending everywhere: refused by the signature check');
    assert.equal(A.presses.length, n);
  });

  await t.test('one press per 3 s and 30 an hour per person, refused ones counted', async () => {
    advance(4000);
    assert.equal((await press(member, A.home, 'g1')).status, 200);
    const soon = await press(member, A.home, 'g1');
    assert.equal(soon.status, 429);
    assert.ok(soon.body.retry_after >= 1);
    const used = v.db.prepare('select count(*) as n from people_presses where person = ? and at > ?').get(member.person.id, clock() - 3600000).n;
    for (let i = used; i < 30; i++) { advance(3100); assert.equal((await press(member, A.home, i % 2 ? 'g1' : 'g2')).status === 429, false); }
    advance(3100);
    assert.equal((await press(member, A.home, 'g1')).status, 429, 'the hour is full');
    advance(3600000);
    assert.equal((await press(member, A.home, 'g1')).status, 200);
  });

  await t.test('`at` is the hub\'s own clock: from a fresh pong, and from a new ping when the pong is stale', async () => {
    A.hubSkew = 3600000; // the hub runs an hour ahead of the verifier
    advance(61000); // the last pong is stale: a ping first
    await sleep(1100); // past the Engine's 1 s ping gap
    assert.equal((await press(owner, A.home, 'g1')).status, 200);
    assert.ok(Math.abs(A.presses.at(-1).at - (Date.now() + 3600000)) < 2000, 'from the new ping');
    advance(3100); // the pong is still fresh
    assert.equal((await press(owner, A.home, 'g1')).status, 200);
    assert.ok(Math.abs(A.presses.at(-1).at - (Date.now() + 3600000 + 3100)) < 2000, 'from the fresh pong, moved on by the verifier clock');
    A.hubSkew = 0;
  });

  await t.test('races: the same id twice at once presses once; a repeat while in flight waits for it; two ids at once, one 429', async () => {
    advance(61000);
    await sleep(1100);
    A.delay = 300;
    const n = A.presses.length;
    const [a, b] = await Promise.all([press(owner, A.home, 'g1', 'race-1'), press(owner, A.home, 'g1', 'race-1')]);
    assert.deepEqual([a, b], [{ status: 200, body: { ok: true } }, { status: 200, body: { ok: true } }]);
    assert.equal(A.presses.length, n + 1, 'one Engine press');
    advance(4000);
    const first = press(owner, A.home, 'g1', 'race-2');
    await sleep(100);
    const again = await press(owner, A.home, 'g1', 'race-2');
    assert.deepEqual([await first, again].map((r) => r.body), [{ ok: true }, { ok: true }]);
    assert.equal(A.presses.length, n + 2);
    advance(4000);
    const both = await Promise.all([press(owner, A.home, 'g1', 'race-3'), press(owner, A.home, 'g1', 'race-4')]);
    assert.deepEqual(both.map((r) => r.status).sort(), [200, 429]);
    A.delay = 0;
  });

  await t.test('a phone approved for one Home and pending for another: 403 pending there', async () => {
    advance(4000);
    const two = signUp('+972500000025', { approve: false });
    v.people.addToHome(two.person.id, A.home, 'member');
    v.people.addToHome(two.person.id, C.home, 'member');
    v.people.approvePhone(two.phone.id, C.home);
    assert.deepEqual(await press(two, A.home, 'g1'), { status: 403, body: { error: 'pending' } });
  });

  await t.test('a repeat of a refused press keeps its status', async () => {
    advance(4000);
    assert.equal((await press(owner, A.home, 'g2', 'nope-1')).status, 403);
    advance(4000);
    assert.equal((await press(owner, A.home, 'g2', 'nope-1')).status, 403);
  });

  await t.test('removed while the hub clock is fetched: no press', async () => {
    advance(61000); // a stale pong: the press waits for a ping
    await sleep(1100);
    const gone = signUp('+972500000026');
    v.people.addToHome(gone.person.id, A.home, 'member');
    A.pongDelay = 300; // the hub's clock takes a while to come
    const n = A.presses.length;
    const pending = press(gone, A.home, 'g1');
    await sleep(100);
    v.people.removeFromHome(gone.person.id, A.home);
    const r = await pending;
    A.pongDelay = 0;
    assert.equal(r.status, 403);
    assert.equal(A.presses.length, n, 'the Engine never got it');
  });

  await t.test('signed out while the hub clock is fetched: 401 revoked, no press', async () => {
    advance(61000);
    await sleep(1100);
    const out = signUp('+972500000027');
    v.people.addToHome(out.person.id, A.home, 'member');
    A.pongDelay = 300;
    const n = A.presses.length;
    const pending = press(out, A.home, 'g1');
    await sleep(100);
    v.db.prepare('update people_sessions set revoked_at = ? where phone = ?').run(Date.now(), out.phone.id); // its sign-out
    const r = await pending;
    A.pongDelay = 0;
    assert.deepEqual([r.status, r.body], [401, { error: 'revoked' }]);
    assert.equal(A.presses.length, n, 'the Engine never got it');
  });

  await t.test('no answer in time is not_pressed (couldn\'t confirm), never offline', async () => {
    advance(4000);
    A.press = 'silent';
    assert.deepEqual((await press(owner, A.home, 'g1')).body, { why: 'not_pressed' });
    A.press = 'ok';
  });

  await t.test('the log holds the hub\'s gate key only, never the phone\'s text', async () => {
    advance(4000);
    const junk = '\u202e' + 'x'.repeat(150);
    await press(owner, A.home, junk);
    const row = v.db.prepare('select gate from people_presses where person = ? order by at desc limit 1').get(owner.person.id);
    assert.equal(row.gate, null);
  });

  await t.test('the same id after a verifier restart (the cache gone) never presses again', async () => {
    advance(4000);
    assert.deepEqual((await press(owner, A.home, 'g1', 'restart-1')).body, { ok: true });
    const n = A.presses.length;
    v.press._forgetCache?.();
    advance(4000);
    assert.deepEqual((await press(owner, A.home, 'g1', 'restart-1')).body, { ok: true });
    assert.equal(A.presses.length, n);
  });

  await t.test('bad bodies: 400; a deleted person keeps their presses logged without them; a deleted Home drops its log', async () => {
    advance(4000);
    assert.equal((await post(member, '/v1/people/press', { home: A.home, gate: 'g1' })).status, 400);
    assert.equal((await post(member, '/v1/people/press', { home: 'nope', gate: 'g1', id: 'x' })).status, 400);
    assert.equal((await post(member, '/v1/people/press', { home: A.home, gate: '', id: 'x' })).status, 400);
    const before = v.press.logOf(A.home).length;
    assert.equal(v.people.deletePerson(member.person.id), 'deleted');
    const rows = v.press.logOf(A.home);
    assert.equal(rows.length, before);
    assert.ok(rows.every((r) => r.person !== member.person.id && r.phone !== member.phone.id));
    v.press.dropHome(A.home);
    assert.equal(v.press.logOf(A.home).length, 0);
  });

  await t.test('a deleted person\'s number signed in again (a swapped SIM): no press until the owner approves the phone', async () => {
    advance(4000);
    const number = member.person.phone_number;
    const key = keyPair();
    const call = (p, body) => fetch(`http://127.0.0.1:${httpPort}${p}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      .then(async (r) => ({ status: r.status, body: await r.json() }));
    expectContact(v, { number }); // as the owner's new invite would
    assert.equal((await call('/v1/people/signin/start', { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version })).status, 200);
    const code = /#(\d{6})$/.exec(sms.sent.at(-1).text)[1];
    const signed = await call('/v1/people/signin/verify', { number, code, devicePub: key.publicKey });
    assert.equal(signed.status, 200);
    assert.equal(signed.body.pending, true, 'not a first phone');
    const swapped = { person: { id: signed.body.person }, phone: { id: signed.body.phone }, key };
    v.people.addToHome(swapped.person.id, A.home, 'member');
    const n = A.presses.length;
    assert.deepEqual(await press(swapped, A.home, 'g1'), { status: 401, body: { error: 'pending' } });
    assert.equal(A.presses.length, n);
    v.people.approvePhone(swapped.phone.id, A.home);
    assert.deepEqual((await press(swapped, A.home, 'g1')).body, { ok: true });
  });
});
