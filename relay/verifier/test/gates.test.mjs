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
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';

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

test('ZigGate people: a person\'s gates and gate state', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-gates-'));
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
  const v = createVerifier(env, { now: clock, svcPingMs: 0, svcAnswerMs: 600 });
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
    const fake = { home, pings: 0, states: 0, state: 'closed', gates: [] };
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
        fake.onPing?.(); // something happens on the verifier while the hub is asked
        [t, b] = ['pong', { re: msg.n, hub: Date.now(), gates: fake.gates }];
      } else if (msg.t === 'state?') {
        fake.states++;
        const gate = msg.b.gate;
        const known = fake.gates.some((g) => g.key === gate);
        [t, b] = ['state', fake.state === 'unavailable' ? { re: msg.n, gate, unavailable: true }
          : !known ? { re: msg.n, gate, unknownGate: true } : { re: msg.n, gate, state: fake.state }];
      } else return;
      hub.publish(`homes/${home}/svc/s`, signMsg(engine.privateKey, { v: 1, t, at: Date.now(), n: b64(crypto.randomBytes(16)), b }), { qos: 1 });
    });
    await hub.subscribeAsync(`homes/${home}/svc/c`, { qos: 1 });
    return fake;
  };

  const A = await newHome('test-pro-A');
  A.gates = [
    { key: 'g1', name: 'Front gate', input: 'open', autoClose: false, people: true },
    { key: 'g2', name: 'Garage', input: 'toggle', autoClose: false, people: false },
  ];
  const B = await newHome('test-pro-B', { listen: false }); // its hub away
  const C = await newHome('test-pro-C');
  C.gates = [{ key: 'c1', name: 'Other gate', input: 'open', autoClose: true, people: true }];

  const member = signUp('+972500000011');
  v.people.addToHome(member.person.id, A.home, 'member');
  v.people.addToHome(member.person.id, B.home, 'member');
  const owner = signUp('+972500000012');
  assert.equal(v.people.claimOwner(owner.person.id, A.home), 'ok');
  const stranger = signUp('+972500000013');
  assert.equal(v.people.claimOwner(stranger.person.id, C.home), 'ok');

  const byHome = (r) => Object.fromEntries(r.body.homes.map((h) => [h.home, h]));

  await t.test('a member sees only the People gates of their own Homes; a hub away is offline', async () => {
    const r = await get(member, '/v1/people/home');
    assert.equal(r.status, 200);
    assert.deepEqual(byHome(r), {
      [A.home]: { home: A.home, role: 'member', gates: [{ key: 'g1', name: 'Front gate' }] },
      [B.home]: { home: B.home, role: 'member', gates: [], offline: true },
    });
    assert.equal(r.body.homes.length, 2, 'nothing of another Home');
    const theirs = await get(stranger, '/v1/people/home');
    assert.deepEqual(theirs.body, { homes: [{ home: C.home, role: 'owner', gates: [{ key: 'c1', name: 'Other gate' }] }] });
  });

  await t.test('the list comes from the last pong for 60 s, then from a new ping', async () => {
    await sleep(1100); // past the Engine's 1 s ping gap
    const pings = A.pings;
    A.gates = [...A.gates, { key: 'g3', name: 'Side door', input: 'open', autoClose: false, people: true }];
    offset += 30000;
    assert.deepEqual(byHome(await get(member, '/v1/people/home'))[A.home].gates, [{ key: 'g1', name: 'Front gate' }]);
    assert.equal(A.pings, pings, 'no ping within 60 s');
    offset += 31000;
    assert.deepEqual(byHome(await get(member, '/v1/people/home'))[A.home].gates,
      [{ key: 'g1', name: 'Front gate' }, { key: 'g3', name: 'Side door' }]);
    assert.equal(A.pings, pings + 1);
  });

  await t.test('a Home with People off is offline', async () => {
    const D = await newHome('test-pro-D');
    D.gates = [{ key: 'd1', name: 'D', input: 'open', autoClose: false, people: true }];
    v.people.addToHome(member.person.id, D.home, 'member');
    v.svc.dropHome(D.home);
    const before = D.pings;
    assert.deepEqual(byHome(await get(member, '/v1/people/home'))[D.home], { home: D.home, role: 'member', gates: [], offline: true });
    assert.equal(D.pings, before);
    v.db.prepare('delete from people_homes where home = ?').run(D.home);
  });

  await t.test('the Engine\'s state is passed through', async () => {
    for (const state of ['open', 'closed', 'unknown', 'unavailable']) {
      offset += 10000;
      A.state = state;
      const states = A.states;
      assert.deepEqual(await get(member, stateUrl(A.home, 'g1')), { status: 200, body: { state } }, state);
      assert.equal(A.states, states + 1);
    }
  });

  await t.test('an offline Home is unavailable', async () => {
    offset += 10000;
    assert.deepEqual(await get(member, stateUrl(B.home, 'b1')), { status: 200, body: { state: 'unavailable' } });
  });

  await t.test('a gate not for People, of another Home, or gone is refused', async () => {
    A.state = 'closed';
    const states = A.states;
    offset += 10000;
    assert.deepEqual(await get(member, stateUrl(A.home, 'g2')), { status: 403, body: { error: 'not a gate for people' } });
    offset += 10000;
    assert.deepEqual(await get(member, stateUrl(A.home, 'nope')), { status: 403, body: { error: 'not a gate for people' } });
    assert.equal(A.states, states, 'the Engine isn\'t asked');
    offset += 10000;
    const c = C.states;
    assert.deepEqual(await get(member, stateUrl(C.home, 'c1')), { status: 403, body: { error: 'not a member' } });
    assert.equal(C.states, c);
    // Gone from the Engine since the last pong.
    offset += 10000;
    A.gates = A.gates.filter((g) => g.key !== 'g3');
    assert.deepEqual(await get(member, stateUrl(A.home, 'g3')), { status: 403, body: { error: 'not a gate for people' } });
    offset += 10000;
    assert.equal((await get(member, '/v1/people/state?home=nothex&gate=g1')).status, 400);
    assert.equal((await get(member, `/v1/people/state?home=${A.home}`)).status, 400);
  });

  await t.test('one state ask per person every 10 s', async () => {
    offset += 10000;
    assert.equal((await get(member, stateUrl(A.home, 'g1'))).status, 200);
    offset += 4000;
    const states = A.states;
    assert.deepEqual(await get(member, stateUrl(A.home, 'g1')), { status: 429, body: { error: 'too many', retry_after: 6 } });
    assert.equal(A.states, states, 'the Engine isn\'t asked');
    assert.equal((await get(owner, stateUrl(A.home, 'g1'))).status, 200, 'another person asks on their own count');
    offset += 6000;
    assert.equal((await get(member, stateUrl(A.home, 'g1'))).status, 200);
  });

  await t.test('a pending phone sees its Homes as pending and opens nothing; a revoked one is refused', async () => {
    const pending = signUp('+972500000014', { approve: false });
    v.people.addToHome(pending.person.id, A.home, 'member');
    offset += 10000;
    assert.deepEqual(await get(pending, stateUrl(A.home, 'g1')), { status: 401, body: { error: 'pending' } });
    assert.deepEqual(await get(pending, '/v1/people/home'), { status: 200, body: { homes: [], pending: 1 } },
      'pending everywhere: how many Homes it waits on, not which');
    v.people.revokePhone(owner.phone.id);
    for (const p of ['/v1/people/home', stateUrl(A.home, 'g1')]) {
      assert.deepEqual(await get(owner, p), { status: 401, body: { error: 'revoked' } }, p);
    }
    assert.equal((await api('GET', '/v1/people/home')).status, 401, 'unsigned');
  });

  await t.test('checked again after the hub\'s wait: removed or signed out meanwhile sees nothing', async () => {
    const E = await newHome('test-pro-E');
    E.gates = [{ key: 'e1', name: 'Yard', input: 'open', autoClose: false, people: true }];
    // /home: removed from E while its hub is asked: E is left out.
    const gone = signUp('+972500000016');
    v.people.addToHome(gone.person.id, E.home, 'member');
    E.onPing = () => v.people.removeFromHome(gone.person.id, E.home);
    const listed = await get(gone, '/v1/people/home');
    assert.equal(listed.status, 200);
    assert.equal(byHome(listed)[E.home], undefined);
    // Approved in one Home, pending in another: removed from the approved one meanwhile → pending everywhere, untold which.
    const I = await newHome('test-pro-I');
    const J = await newHome('test-pro-J');
    const both = signUp('+972500000020', { approve: false });
    v.people.addToHome(both.person.id, I.home, 'member');
    v.people.addToHome(both.person.id, J.home, 'member');
    v.people.approvePhone(both.phone.id, I.home);
    I.onPing = () => v.people.removeFromHome(both.person.id, I.home);
    assert.deepEqual(await get(both, '/v1/people/home'), { status: 200, body: { homes: [], pending: 1 } });
    // A pending Home left meanwhile is no longer listed as pending (approved in J, pending in I, I left while J is asked).
    const two = signUp('+972500000021', { approve: false });
    v.people.addToHome(two.person.id, I.home, 'member');
    v.people.addToHome(two.person.id, J.home, 'member');
    v.people.approvePhone(two.phone.id, J.home);
    J.onPing = () => v.people.removeFromHome(two.person.id, I.home);
    const r = await get(two, '/v1/people/home');
    assert.equal(r.status, 200);
    assert.deepEqual(r.body.homes.map((h) => [h.home, !!h.pending]), [[J.home, false]]);
    // A pending Home's role is read again too (made owner of I while J is asked).
    const promoted = signUp('+972500000023', { approve: false });
    v.people.addToHome(promoted.person.id, I.home, 'member');
    v.people.addToHome(promoted.person.id, J.home, 'member');
    v.people.approvePhone(promoted.phone.id, J.home);
    offset += 61000; // J's pong is old again, and past the Engine's 1 s ping gap: J is asked
    await new Promise((r) => setTimeout(r, 1100));
    J.onPing = () => v.db.prepare("update people_homes set role = 'owner' where person = ? and home = ?").run(promoted.person.id, I.home);
    const p = await get(promoted, '/v1/people/home');
    assert.deepEqual(p.body.homes.map((h) => [h.home, h.role, !!h.pending]), [[J.home, 'member', false], [I.home, 'owner', true]]);
    // state: removed meanwhile → 403 not a member, no state asked.
    const F = await newHome('test-pro-F');
    F.gates = [{ key: 'f1', name: 'Yard', input: 'open', autoClose: false, people: true }];
    const left = signUp('+972500000017');
    v.people.addToHome(left.person.id, F.home, 'member');
    F.onPing = () => v.people.removeFromHome(left.person.id, F.home);
    const states = F.states;
    assert.deepEqual(await get(left, stateUrl(F.home, 'f1')), { status: 403, body: { error: 'not a member' } });
    assert.equal(F.states, states, 'the gate\'s state never asked');
    // Signed out meanwhile → 401 revoked, for both routes.
    const G = await newHome('test-pro-G');
    G.gates = [{ key: 'h1', name: 'Yard', input: 'open', autoClose: false, people: true }];
    const out = signUp('+972500000018');
    v.people.addToHome(out.person.id, G.home, 'member');
    G.onPing = () => v.db.prepare('update people_sessions set revoked_at = ? where phone = ?').run(Date.now(), out.phone.id);
    assert.deepEqual(await get(out, stateUrl(G.home, 'h1')), { status: 401, body: { error: 'revoked' } });
    const H = await newHome('test-pro-H');
    const out2 = signUp('+972500000019');
    v.people.addToHome(out2.person.id, H.home, 'member');
    H.onPing = () => v.db.prepare('update people_sessions set revoked_at = ? where phone = ?').run(Date.now(), out2.phone.id);
    assert.deepEqual(await get(out2, '/v1/people/home'), { status: 401, body: { error: 'revoked' } });
  });

  await t.test('past a phone\'s 30 signed requests a minute: 429 too_many, not 401', async () => {
    const busy = signUp('+972500000015');
    for (let i = 0; i < 30; i++) assert.equal((await get(busy, '/v1/people/home')).status, 200, `request ${i + 1}`);
    assert.deepEqual(await get(busy, '/v1/people/home'), { status: 429, body: { error: 'too_many' } });
  });
});
