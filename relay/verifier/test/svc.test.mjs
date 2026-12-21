// ZigGate people: the svc channel (svc.mjs) against a real Mosquitto with
// dynamic security, started here on a free local port (skipped when mosquitto
// isn't installed), and a fake Engine that signs with its own key. Every key
// is made here.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import mqtt from 'mqtt';
import { offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { PING_MS, SVC_ROLE, readPeopleKey } from '../svc.mjs';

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
/** {m, s} as the Engine signs it. */
const signMsg = (privateKey, msg) => {
  const m = Buffer.from(JSON.stringify(msg));
  return JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, privateKey)) });
};
/** The message when [pub] signed it, else null (as hub/src/people.js's peopleOpen). */
const openMsg = (pub, payload) => {
  try {
    const env = JSON.parse(payload.toString());
    const m = Buffer.from(env.m, 'base64url');
    return crypto.verify(null, m, pubKey(pub), Buffer.from(env.s, 'base64url')) ? JSON.parse(m.toString()) : null;
  } catch { return null; }
};

test('ZigGate people: PEOPLE_KEY_FILE is used only when private and exactly 32 bytes', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-svc-key-'));
  try {
    const file = path.join(dir, 'people.key');
    const raw = crypto.randomBytes(32);
    const logged = [];
    const read = () => readPeopleKey(file, (m) => logged.push(m));
    for (const text of [raw.toString('hex'), raw.toString('hex').toUpperCase(), raw.toString('base64'), raw.toString('base64url'), `${raw.toString('base64')}\n`]) {
      fs.writeFileSync(file, text, { mode: 0o600 });
      fs.chmodSync(file, 0o600);
      assert.deepEqual(read(), raw, text);
    }
    fs.chmodSync(file, 0o400);
    assert.deepEqual(read(), raw, 'read-only for the owner');
    assert.deepEqual(logged, []);
    for (const mode of [0o640, 0o604, 0o644]) {
      fs.chmodSync(file, mode);
      assert.equal(read(), null, mode.toString(8));
    }
    assert.equal(logged.length, 3);
    assert.match(logged[0], /open to group or others/);
    assert.doesNotMatch(logged.join('\n'), new RegExp(raw.toString('hex')), 'never the key');
    fs.chmodSync(file, 0o600);
    // Not 32 bytes: short, long, loose base64 that Buffer would half-read.
    for (const text of [crypto.randomBytes(31).toString('hex'), crypto.randomBytes(33).toString('base64'), `${raw.toString('base64').slice(0, 40)}!!!=`,
      raw.toString('base64').replace(/=$/, '==='), `${raw.toString('hex')} x`, '']) {
      fs.writeFileSync(file, text);
      assert.equal(read(), null, JSON.stringify(text));
    }
    assert.match(logged.at(-1), /not 32 bytes/);
    assert.equal(readPeopleKey(path.join(dir, 'none'), (m) => logged.push(m)), null);
    assert.equal(readPeopleKey(undefined), null);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('ZigGate people: the svc channel', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-svc-'));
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
  // The verifier reaches the broker through this proxy, which can refuse the
  // svc login's connections or hold what the broker sends them (PUBACKs too).
  const proxy = { mode: 'pass', held: [], sockets: new Set() };
  const proxyServer = net.createServer((inc) => {
    const out = net.connect(port, '127.0.0.1');
    let isSvc = null;
    for (const sock of [inc, out]) {
      proxy.sockets.add(sock);
      sock.on('error', () => {});
      sock.on('close', () => { proxy.sockets.delete(sock); inc.destroy(); out.destroy(); });
    }
    inc.on('data', (d) => {
      isSvc ??= d.includes(SVC_ROLE); // the CONNECT carries the username (one chunk on localhost)
      if (isSvc && proxy.mode === 'refuse') return inc.destroy();
      out.write(d);
    });
    out.on('data', (d) => { if (isSvc && proxy.mode === 'hold') proxy.held.push([inc, d]); else inc.write(d); });
  });
  await new Promise((r) => proxyServer.listen(0, '127.0.0.1', r));
  t.after(() => { for (const sock of proxy.sockets) sock.destroy(); proxyServer.close(); });
  const release = () => {
    proxy.mode = 'pass';
    for (const [sock, d] of proxy.held.splice(0)) if (!sock.destroyed) sock.write(d);
  };
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  const env = { VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: `mqtt://127.0.0.1:${proxyServer.address().port}`, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw, HUB_URL: url, PHONE_URL: url, DB: path.join(dir, 'verifier.db'), PEOPLE_CONTACTS: 'email,sms' };
  const clients = [];
  t.after(() => { for (const c of clients) c.end(true); });
  const connect = (c, id) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: id, protocolVersion: 5, reconnectPeriod: 0 });
    clients.push(client);
    client.once('connect', () => resolve(client));
    client.once('error', (e) => { client.end(true); resolve({ error: e.code || e.message }); });
  });
  // The test's own dynamic-security commands, as the broker's admin.
  const admin = await connect({ username: 'admin', password: adminPw }, 'test-admin');
  await admin.subscribeAsync('$CONTROL/dynamic-security/v1/response');
  const ctl = (command) => new Promise((resolve) => {
    const correlationData = crypto.randomBytes(6).toString('hex');
    const on = (_t, p) => {
      const r = JSON.parse(p.toString()).responses?.find((x) => x.correlationData === correlationData);
      if (r) { admin.off('message', on); resolve(r); }
    };
    admin.on('message', on);
    admin.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: [{ ...command, correlationData }] }));
  });
  const denies = async (home) => (await ctl({ command: 'getRole', rolename: `home-${home}` })).data.role.acls
    .filter((a) => a.acltype === 'publishClientSend' && a.topic === `homes/${home}/svc/c` && a.allow === false);

  // A Home made before this task: its role lacks the svc/c deny (taken off here), and no People key.
  let v = createVerifier(env);
  let httpPort = await v.start();
  await v.svc.ready();
  const api = async (method, p, { body, headers = {} } = {}) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${p}`, { method, headers: { 'Content-Type': 'application/json', ...headers }, body });
    return { status: res.status, body: await res.json() };
  };
  const old = (await api('POST', '/v1/homes', { body: JSON.stringify({ purchaseToken: 'test-pro-OLD' }) })).body;
  assert.equal((await denies(old.homeId)).length, 1, 'a new Home role has the deny');
  assert.equal((await ctl({ command: 'removeRoleACL', rolename: `home-${old.homeId}`, acltype: 'publishClientSend', topic: `homes/${old.homeId}/svc/c` })).error, undefined);
  assert.equal((await denies(old.homeId)).length, 0);
  assert.equal((await api('POST', '/v1/people/service', { body: JSON.stringify({ home: old.homeId }) })).status, 503, 'no PEOPLE_KEY_FILE, no route');
  await v.stop();

  // The svc login turned off, and its connections refused, while the next verifier starts.
  assert.equal((await ctl({ command: 'disableClient', username: SVC_ROLE })).error, undefined);
  assert.equal((await ctl({ command: 'getClient', username: SVC_ROLE })).data.client.disabled, true);
  proxy.mode = 'refuse';
  const logged = [];
  v = createVerifier({ ...env, PEOPLE_KEY_FILE: keyFile }, { svcPingMs: 400, svcAnswerMs: 800, log: (...a) => logged.push(a.join(' ')) });
  httpPort = await v.start();
  t.after(() => v.stop());

  await t.test('a refused svc login holds up neither /v1/health nor Pro routes, and is retried', async () => {
    assert.deepEqual(await api('GET', '/v1/health'), { status: 200, body: { ok: true } });
    const pro = await api('POST', '/v1/homes', { body: JSON.stringify({ purchaseToken: 'test-pro-WHILE-REFUSED' }) });
    assert.equal(pro.status, 200);
    assert.match(pro.body.homeId, /^[0-9a-f]{16}$/);
    // Refused by the proxy, as a broker refusing the login would; the disabled login is what start fixes.
    for (let i = 0; i < 40 && !logged.some((l) => /again in/.test(l)); i++) await sleep(100);
    assert.ok(logged.some((l) => /verifier svc: login: relay client: .*again in 1 s/.test(l)), logged.join('\n'));
    proxy.mode = 'pass';
    await v.svc.ready(); // the next attempt, 1 s later
    assert.ok(!(await ctl({ command: 'getClient', username: SVC_ROLE })).data.client.disabled, 'the login is enabled again');
  });

  await t.test('a Home login using the old fixed clientId doesn\'t take over the admin connection', async () => {
    // Under one clientId, the verifier's admin connection and this one would kick each other in turn.
    const squatter = await connect(old.phone, 'zigdash-verifier');
    assert.ok(!squatter.error, squatter.error);
    let closed = false;
    squatter.on('close', () => { closed = true; });
    await sleep(1500);
    assert.equal(closed, false);
    assert.equal((await api('POST', '/v1/homes', { body: JSON.stringify({ purchaseToken: 'test-pro-SQUAT' }) })).status, 200);
    squatter.end(true);
  });

  await t.test('at start, the deny is added to an existing Home role, once', async () => {
    assert.equal((await denies(old.homeId)).length, 1);
    assert.equal(await v.svc.denyOnHomes([old.homeId]), 0, 'a second pass adds nothing');
    assert.equal((await denies(old.homeId)).length, 1);
  });

  const made = (await api('POST', '/v1/homes', { body: JSON.stringify({ purchaseToken: 'test-pro-H' }) })).body;
  const H = made.homeId;
  offerPeople(v, H); // People is turned on only for a marked Home
  const basic = (c) => ({ Authorization: `Basic ${Buffer.from(`${c.username}:${c.password}`).toString('base64')}` });
  const signUp = (number) => {
    const person = v.people.createPerson({ name: 'Dana', phoneNumber: number });
    const key = keyPair();
    const phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    v.people.approvePhone(phone.id);
    v.people.createSession(phone.id);
    return { person, phone, key };
  };
  const owner = signUp('+972500000001');
  assert.equal(v.people.claimOwner(owner.person.id, H), 'ok');
  const member = signUp('+972500000002');
  v.people.addToHome(member.person.id, H, 'member');
  /** A request signed by [who] and with the Home's phone login unless [login] is false. */
  const call = (who, method, p, json, { login = made.phone } = {}) => {
    const body = JSON.stringify(json);
    const time = String(Math.floor(Date.now() / 1000));
    const n = b64(crypto.randomBytes(12));
    const sig = crypto.sign(null, Buffer.from(signedText(method, p, time, n, Buffer.from(body))), who.key.privateKey);
    const headers = { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig), ...(login ? basic(login) : {}) };
    return api(method, p, { body, headers });
  };

  await t.test('the service key is refused without the owner session, the phone login, or for a member', async () => {
    assert.equal((await api('POST', '/v1/people/service', { body: JSON.stringify({ home: H }), headers: basic(made.phone) })).status, 401);
    const noLogin = await call(owner, 'POST', '/v1/people/service', { home: H }, { login: false });
    assert.deepEqual([noLogin.status, noLogin.body.error], [401, 'not a phone of this home']);
    const otherLogin = await call(owner, 'POST', '/v1/people/service', { home: H }, { login: old.phone });
    assert.equal(otherLogin.status, 401, 'another Home\'s phone login');
    const asMember = await call(member, 'POST', '/v1/people/service', { home: H });
    assert.deepEqual([asMember.status, asMember.body.error], [403, 'not the owner']);
    // The owner's new phone, approved in another Home of theirs but still pending for this one.
    const key = keyPair();
    const fresh = { phone: v.people.addPhone(owner.person.id, { publicKey: key.publicKey, model: 'Pixel 9' }), key };
    v.people.createSession(fresh.phone.id);
    v.people.addToHome(owner.person.id, old.homeId, 'member');
    v.people.approvePhone(fresh.phone.id, old.homeId);
    const asPending = await call(fresh, 'POST', '/v1/people/service', { home: H });
    assert.deepEqual([asPending.status, asPending.body.error], [403, 'pending'], 'as invites.mjs answers it');
    assert.equal(v.people.removeFromHome(owner.person.id, old.homeId), 'removed');
    v.people.revokePhone(fresh.phone.id);
    assert.equal(v.svc.isOn(H), false);
  });

  let servicePub;
  await t.test('the owner gets a service key, encrypted at rest', async () => {
    const r = await call(owner, 'POST', '/v1/people/service', { home: H });
    assert.equal(r.status, 200);
    assert.match(r.body.servicePub, /^[A-Za-z0-9_-]{43}$/);
    servicePub = r.body.servicePub;
    const row = v.db.prepare('select * from people_svc where home = ?').get(H);
    const blob = Buffer.from(row.service_priv);
    // Decrypted with the file's key, it is the pair's private half; the row holds none of it in clear.
    const key = Buffer.from(fs.readFileSync(keyFile, 'utf8'), 'base64');
    const d = crypto.createDecipheriv('aes-256-gcm', key, blob.subarray(0, 12));
    d.setAAD(Buffer.from(`zigdash-svc:${H}`));
    d.setAuthTag(blob.subarray(12, 28));
    const der = Buffer.concat([d.update(blob.subarray(28)), d.final()]);
    const priv = crypto.createPrivateKey({ key: der, format: 'der', type: 'pkcs8' });
    assert.equal(crypto.createPublicKey(priv).export({ format: 'jwk' }).x, servicePub);
    const seed = der.subarray(der.length - 32);
    const everything = Buffer.from(JSON.stringify(row) + blob.toString('latin1'), 'latin1');
    for (const clear of [seed, der, Buffer.from(seed.toString('base64')), Buffer.from(seed.toString('base64url')), Buffer.from(seed.toString('hex'))]) {
      assert.equal(everything.includes(clear), false);
    }
  });

  await t.test('a second call rotates it', async () => {
    const r = await call(owner, 'POST', '/v1/people/service', { home: H });
    assert.equal(r.status, 200);
    assert.notEqual(r.body.servicePub, servicePub);
    servicePub = r.body.servicePub;
    assert.equal(v.db.prepare('select count(*) as n from people_svc where home = ?').get(H).n, 1);
  });

  const engine = keyPair();
  await t.test('the Engine\'s key is stored (owner and phone login; People on first)', async () => {
    assert.equal((await call(member, 'POST', '/v1/people/engine', { home: H, enginePub: engine.publicKey })).status, 403);
    assert.equal((await call(owner, 'POST', '/v1/people/engine', { home: H, enginePub: 'nope' })).status, 400);
    const r = await call(owner, 'POST', '/v1/people/engine', { home: H, enginePub: engine.publicKey });
    assert.deepEqual([r.status, r.body], [200, { home: H }]);
    assert.equal(v.db.prepare('select engine_pub from people_svc where home = ?').get(H).engine_pub, engine.publicKey);
  });

  // The fake Engine: the hub's login on svc/c, answering as hub/src/people.js does.
  const down = [];
  let mode = 'right';
  let lastPing = 0;
  const hub = await connect(made.hub, 'fake-engine');
  assert.ok(!hub.error, hub.error);
  hub.on('message', (topic, payload, packet) => {
    if (topic !== `homes/${H}/svc/c`) return;
    const msg = openMsg(servicePub, payload);
    down.push({ msg, packet, payload: payload.toString() });
    if (!msg) return;
    const answer = { ping: 'pong', 'state?': 'state', press: 'result' }[msg.t];
    if (!answer) return;
    if (msg.t === 'ping') {
      // As the Engine: a ping within 1 s of the last is ignored.
      if (Date.now() - lastPing < 1000) return;
      lastPing = Date.now();
    }
    const b = msg.t === 'ping' ? { re: msg.n, hub: 1234, gates: [{ key: 'g1', name: 'Gate', input: 'open', people: true }] }
      : msg.t === 'state?' ? { re: msg.n, gate: msg.b.gate, state: 'closed' }
        : { re: msg.n, id: msg.b.id, why: 'not_ready' };
    const up = (key, t, body, at = Date.now()) => hub.publish(`homes/${H}/svc/s`, signMsg(key, { v: 1, t, at, n: b64(crypto.randomBytes(16)), b: body }), { qos: 1 });
    if (mode === 'right') up(engine.privateKey, answer, b);
    if (mode === 'old pong') up(engine.privateKey, answer, b, Date.now() - 60000); // sent a minute ago, as one in flight across a push
    // 'silent': no answer, so the cached pong stays as it is.
    if (mode === 'forged') up(keyPair().privateKey, answer, b);
    if (mode === 'unrequested') up(engine.privateKey, answer, { ...b, re: b64(crypto.randomBytes(16)) });
    if (mode === 'wrong type') up(engine.privateKey, answer === 'pong' ? 'state' : 'pong', b);
    if (mode === 'flood') for (let i = 0; i < 60; i++) up(engine.privateKey, answer, { ...b, re: b64(crypto.randomBytes(16)) });
    if (mode === 'flood') up(engine.privateKey, answer, b);
    if (mode === 'unsigned') hub.publish(`homes/${H}/svc/s`, JSON.stringify({ v: 1, t: answer, b }), { qos: 1 });
  });
  await hub.subscribeAsync(`homes/${H}/svc/c`, { qos: 1 });
  /** Until no earlier ping can still be answered, and the last pong is 1 s old: a ping now goes out. */
  const pongStale = async () => {
    await sleep(100);
    while (Date.now() - (v.svc.lastPong(H)?.at ?? 0) < 1000) await sleep(50);
  };
  await sleep(900); // a 400 ms ping sent before the fake Engine listened has timed out

  await t.test('pong, state and result come back matched by nonce', async () => {
    await pongStale();
    const pong = await v.svc.ping(H);
    const before = down.length; // the ping may be a 400 ms one already sent
    assert.deepEqual(pong, { hub: 1234, gates: [{ key: 'g1', name: 'Gate', input: 'open', people: true }] });
    assert.equal(v.svc.lastPong(H).hub, 1234);
    // Pings run every 400 ms here too: each answer is matched to the last message of its own type.
    const last = (t) => down.findLast((d) => d.msg?.t === t).msg.n;
    assert.deepEqual(await v.svc.stateOf(H, 'g1'), { re: last('state?'), gate: 'g1', state: 'closed' });
    assert.deepEqual(await v.svc.press(H, { id: 'p1', gate: 'g1' }), { re: last('press'), id: 'p1', why: 'not_ready' });
    assert.ok(down.length >= before + 2);
  });

  await t.test('a ping right after another gets the one in flight, or its pong', async () => {
    await pongStale();
    const again = await Promise.all([v.svc.ping(H), v.svc.ping(H)]);
    again.push(await v.svc.ping(H));
    assert.deepEqual(again.map((p) => p.hub), [1234, 1234, 1234]);
  });

  await t.test('a publish still unacknowledged after the answer time is a timeout, not a crash', async () => {
    const unhandled = [];
    const onUnhandled = (e) => unhandled.push(e);
    process.on('unhandledRejection', onUnhandled);
    try {
      proxy.mode = 'hold';
      await sleep(1000); // the last pong goes stale, so the 400 ms pings go out too
      await assert.rejects(v.svc.stateOf(H, 'g1'), { code: 'timeout' });
      await assert.rejects(v.svc.press(H, { id: 'p2', gate: 'g1' }), { code: 'timeout' });
      await assert.rejects(v.svc.ping(H), { code: 'timeout' });
      await sleep(500);
    } finally {
      release();
    }
    await sleep(300);
    process.off('unhandledRejection', onUnhandled);
    assert.deepEqual(unhandled, []);
    assert.equal((await v.svc.stateOf(H, 'g1')).state, 'closed', 'answers again once the broker does');
  });

  await t.test('a Home sending more than 20 up messages a second has the rest dropped', async () => {
    mode = 'flood';
    await assert.rejects(v.svc.stateOf(H, 'g1'), { code: 'timeout' });
    mode = 'right';
    await sleep(1100);
    assert.equal((await v.svc.stateOf(H, 'g1')).state, 'closed');
  });

  await t.test('a down message is signed with servicePub, as the Engine reads it', async () => {
    await v.svc.notice(H, { kind: 'owner_move', masked: '+97250****01', effective: 1 });
    await sleep(200);
    const got = down.find((d) => d.msg?.t === 'notice');
    assert.ok(got, 'the fake Engine verified a notice with servicePub');
    assert.deepEqual(Object.keys(got.msg).sort(), ['at', 'b', 'n', 't', 'v']);
    assert.equal(got.msg.v, 1);
    assert.match(got.msg.n, /^[A-Za-z0-9_-]{16,64}$/);
    assert.ok(Math.abs(Date.now() - got.msg.at) < 5000);
    assert.equal(got.packet.retain, false);
    assert.equal(got.packet.qos, 1);
    const types = new Set(down.map((d) => d.msg?.t));
    for (const t of types) assert.ok(['press', 'ping', 'state?', 'notice'].includes(t), t);
    assert.ok(down.every((d) => d.msg), 'every down message checks with servicePub');
  });

  for (const m of ['forged', 'unrequested', 'wrong type', 'unsigned']) {
    await t.test(`${m} answers are dropped`, async () => {
      mode = m;
      await pongStale();
      const pong = v.svc.lastPong(H);
      await assert.rejects(v.svc.ping(H), { code: 'timeout' });
      await assert.rejects(v.svc.stateOf(H, 'g1'), { code: 'timeout' });
      assert.deepEqual(v.svc.lastPong(H), pong, 'no pong taken');
      mode = 'right';
    });
  }

  await t.test('the Home\'s own logins can\'t publish on svc/c; the verifier can', async () => {
    const phone = await connect(made.phone, 'phone-h');
    const seen = [];
    hub.on('message', (topic, p) => { if (topic === `homes/${H}/svc/c`) seen.push(p.toString()); });
    await phone.subscribeAsync(`homes/${H}/svc/c`, { qos: 1 });
    phone.on('message', (topic, p) => seen.push(p.toString()));
    const forged = (who) => JSON.stringify({ m: 'from-' + who, s: 'x' });
    // MQTT 5 answers a refused QoS 1 publish with "not authorized"; either way it must not arrive.
    await hub.publishAsync(`homes/${H}/svc/c`, forged('hub'), { qos: 1 }).catch(() => {});
    await phone.publishAsync(`homes/${H}/svc/c`, forged('phone'), { qos: 1 }).catch(() => {});
    await sleep(400);
    assert.equal(seen.filter((s) => s.includes('from-')).length, 0);
    await v.svc.notice(H, { kind: 'owner_move', masked: '+97250****02', effective: 2 });
    await sleep(300);
    assert.ok(seen.some((s) => openMsg(servicePub, s)?.b?.masked === '+97250****02'), 'the verifier\'s message reaches the Home');
    phone.end(true);
  });

  await t.test('the svc login reads only svc/s and posts only svc/c', async () => {
    // A probe login with the same role (changing the verifier's own password would kick its client).
    const pw = crypto.randomBytes(12).toString('hex');
    assert.equal((await ctl({ command: 'createClient', username: 'svc-probe', password: pw, roles: [{ rolename: SVC_ROLE }] })).error, undefined);
    const svcLogin = await connect({ username: 'svc-probe', password: pw }, 'svc-probe');
    assert.ok(!svcLogin.error, svcLogin.error);
    const watch = await connect(made.phone, 'phone-watch');
    const seen = [];
    watch.on('message', (topic) => seen.push(topic));
    await watch.subscribeAsync(`homes/${H}/state`, { qos: 1 });
    await svcLogin.publishAsync(`homes/${H}/state`, 'x', { qos: 1 }).catch(() => {});
    await assert.rejects(svcLogin.subscribeAsync(`homes/${H}/#`), /Not authorized/);
    await sleep(300);
    assert.deepEqual(seen, [], 'a publish outside svc/c is refused');
    svcLogin.end(true); watch.end(true);
    assert.equal((await ctl({ command: 'getClient', username: SVC_ROLE })).data.client.roles[0].rolename, SVC_ROLE);
    const acls = (await ctl({ command: 'getRole', rolename: SVC_ROLE })).data.role.acls;
    assert.deepEqual(acls.filter((a) => a.allow).map((a) => `${a.acltype} ${a.topic}`).sort(),
      ['publishClientReceive homes/+/svc/s', 'publishClientSend homes/+/svc/c', 'subscribeLiteral homes/+/svc/s']);
  });

  await t.test('pings every 5 minutes, for People-on Homes only', async () => {
    assert.equal(PING_MS, 5 * 60000);
    const offHub = await connect(old.hub, 'off-hub');
    assert.ok(!offHub.error, offHub.error);
    const off = [];
    offHub.on('message', (topic) => off.push(topic));
    await offHub.subscribeAsync(`homes/${old.homeId}/svc/c`, { qos: 1 });
    const pings = () => down.filter((d) => d.msg?.t === 'ping').length;
    const before = pings();
    const at = v.svc.lastPong(H).at;
    await sleep(2600); // every 400 ms here, sent once the last pong is 1 s old
    assert.ok(pings() - before >= 2, `${pings() - before} pings`);
    assert.ok(v.svc.lastPong(H).at > at, 'the last pong is kept');
    assert.equal(off.length, 0, 'a Home with People off is not pinged');
  });

  // The Engine's unasked gates push, handed to onUp as the relay client would.
  const G1 = [{ key: 'g1', name: 'Gate', input: 'open', people: true }];
  const G2 = [{ key: 'g1', name: 'Gate', input: 'open', people: true }, { key: 'g2', name: 'Side gate', input: 'open', people: true }];
  const G3 = [{ key: 'g3', name: 'Back gate', input: 'open', people: true }];
  const gatesUp = (b, { at = Date.now(), key = engine.privateKey, t = 'gates' } = {}) =>
    v.svc.onUp(`homes/${H}/svc/s`, Buffer.from(signMsg(key, { v: 1, t, at, n: b64(crypto.randomBytes(16)), b })), { retain: false });
  let pushedAt;
  /** A ping that gets its pong: one the silent Engine left waiting, or one within its 1 s gap, times out first. */
  const pingAnswered = async () => {
    for (let i = 0; ; i++) {
      try { return await v.svc.ping(H); } catch (e) { if (e.code !== 'timeout' || i === 4) throw e; }
    }
  };

  await t.test('gates push: a signed one replaces the cached gates, and leaves hub and at alone', async () => {
    mode = 'silent';
    await sleep(300); // a pong already on its way lands first
    const before = v.svc.lastPong(H);
    assert.deepEqual(before.gates, G1);
    pushedAt = Date.now();
    gatesUp({ gates: G2 }, { at: pushedAt });
    assert.deepEqual(v.svc.lastPong(H), { ...before, gates: G2 });
  });

  await t.test('gates push: an older or 10-minute-old at is dropped', async () => {
    gatesUp({ gates: G3 }, { at: pushedAt }); // the same at again: a replay
    gatesUp({ gates: G3 }, { at: pushedAt - 1 });
    gatesUp({ gates: G3 }, { at: Date.now() - 10 * 60000 - 1000 });
    gatesUp({ gates: G3 }, { at: Date.now() + 10 * 60000 + 1000 });
    gatesUp({ gates: G3 }, { at: Number.NaN });
    gatesUp({ gates: G3 }, { at: String(Date.now() + 1) });
    gatesUp({ gates: 'g3' }, { at: Date.now() + 1 }); // gates not a list
    assert.deepEqual(v.svc.lastPong(H).gates, G2);
  });

  await t.test('gates push: an unsigned or wrongly signed one is dropped', async () => {
    await sleep(1100); // a fresh bucket for this Home
    gatesUp({ gates: G3 }, { key: keyPair().privateKey });
    const m = Buffer.from(JSON.stringify({ v: 1, t: 'gates', at: Date.now(), n: b64(crypto.randomBytes(16)), b: { gates: G3 } }));
    v.svc.onUp(`homes/${H}/svc/s`, Buffer.from(JSON.stringify({ m: b64(m) })), { retain: false });
    v.svc.onUp(`homes/${H}/svc/s`, Buffer.from(JSON.stringify({ m: b64(m), s: b64(Buffer.alloc(64)) })), { retain: false });
    // A signed message changed after signing.
    const signed = JSON.parse(signMsg(engine.privateKey, { v: 1, t: 'gates', at: Date.now(), n: b64(crypto.randomBytes(16)), b: { gates: G2 } }));
    v.svc.onUp(`homes/${H}/svc/s`, Buffer.from(JSON.stringify({ ...signed, m: b64(m) })), { retain: false });
    assert.deepEqual(v.svc.lastPong(H).gates, G2);
  });

  await t.test('gates push: one with re is still treated as an answer (and none waits for gates)', async () => {
    gatesUp({ re: b64(crypto.randomBytes(16)), gates: G3 });
    const waiting = down.findLast((d) => d.msg?.t === 'ping').msg.n; // a ping the silent Engine left waiting, or a spent one
    gatesUp({ re: waiting, gates: G3 });
    assert.deepEqual(v.svc.lastPong(H).gates, G2);
  });

  await t.test('gates push: one older than the last pong is dropped', async () => {
    mode = 'right';
    const pong = await pingAnswered();
    assert.deepEqual(pong.gates, G1, 'a newer pong takes its own gates');
    mode = 'silent';
    await sleep(300);
    gatesUp({ gates: G3 }, { at: Date.now() - 5000 });
    assert.deepEqual(v.svc.lastPong(H).gates, G1);
  });

  await t.test('gates push: a pong older than the last push keeps the push\'s gates', async () => {
    await sleep(1100); // a fresh bucket, and the last pong 1 s old
    gatesUp({ gates: G3 });
    const at = v.svc.lastPong(H).at;
    mode = 'old pong';
    await pongStale();
    const pong = await pingAnswered();
    assert.deepEqual(pong, { hub: 1234, gates: G3 });
    assert.deepEqual(v.svc.lastPong(H).gates, G3);
    assert.ok(v.svc.lastPong(H).at > at, 'the pong itself is taken');
    mode = 'silent';
    await sleep(300);
  });

  await t.test('gates push: with no cached pong nothing is made; a new service key starts the order again', async () => {
    servicePub = v.svc.makeServiceKey(H); // the fake Engine follows the new key
    assert.equal(v.svc.setEnginePub(H, engine.publicKey), true);
    assert.equal(v.svc.lastPong(H), null);
    gatesUp({ gates: G2 }, { at: Date.now() - 120000 });
    assert.equal(v.svc.lastPong(H), null);
    mode = 'old pong';
    const pong = await pingAnswered(); // a minute old: newer than that push
    assert.deepEqual(pong.gates, G1);
    mode = 'silent';
    await sleep(300);
    // Older than the pushes before the new key, newer than this key's pong: taken.
    gatesUp({ gates: G3 }, { at: Date.now() - 30000 });
    assert.deepEqual(v.svc.lastPong(H).gates, G3);
    mode = 'right';
  });

  await t.test('a key taken for an owner\'s deletion still signs a notice the Engine reads with servicePub', async () => {
    const from = down.length;
    v.db.exec('begin');
    const der = v.svc.takeKey(H);
    assert.equal(v.svc.isOn(H), false, 'the row is gone inside the deletion');
    v.db.exec('rollback'); // this test's Home stays on for the next ones
    assert.ok(Buffer.isBuffer(der) && der.length > 0);
    await v.svc.noticeWith(H, der, { kind: 'move_cancelled', masked: '+97250****03', effective: 3 });
    await sleep(200);
    const got = down.slice(from).find((d) => d.msg?.t === 'notice');
    assert.ok(got, 'verified with servicePub by the fake Engine');
    assert.deepEqual(got.msg.b, { kind: 'move_cancelled', masked: '+97250****03', effective: 3 });
  });

  await t.test('People off drops the keys; asks fail at once', async () => {
    assert.equal((await call(member, 'DELETE', '/v1/people/service', { home: H })).status, 403);
    v.people.setHomeName(H, 'Beach house');
    const r = await call(owner, 'DELETE', '/v1/people/service', { home: H });
    assert.deepEqual([r.status, r.body], [200, { deleted: true }]);
    // The name stays with the members for People on again; it goes with the Home or its owner.
    assert.equal(v.people.homeName(H), 'Beach house');
    assert.equal(v.svc.isOn(H), false);
    assert.equal(v.svc.lastPong(H), null);
    await assert.rejects(v.svc.ping(H), { code: 'off' });
    assert.equal((await call(owner, 'POST', '/v1/people/engine', { home: H, enginePub: engine.publicKey })).status, 409);
  });

  await t.test('deleting a Home drops its invites and its phones\' approvals for it, not other Homes\'', async () => {
    const D = (await api('POST', '/v1/homes', { body: JSON.stringify({ purchaseToken: 'test-pro-DEL' }) })).body.homeId;
    const dov = signUp('+972500000003');
    assert.equal(v.people.claimOwner(dov.person.id, D, dov.phone.id), 'ok');
    // A member of D and H with a second phone approved in both, and an open invite to each.
    const ella = signUp('+972500000004');
    const phone2 = v.people.addPhone(ella.person.id, { publicKey: keyPair().publicKey, model: 'Pixel 9' });
    for (const home of [D, H]) {
      v.people.addToHome(ella.person.id, home, 'member');
      assert.equal(v.people.approvePhone(phone2.id, home), true);
      v.db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at) values (?, ?, ?, ?, ?, ?, ?)')
        .run(crypto.randomBytes(8).toString('hex'), home, crypto.randomBytes(32).toString('hex'), '+972500000005', 'Dan', Date.now(), Date.now() + 86400000);
    }
    const rows = (table, home) => v.db.prepare(`select count(*) as n from ${table} where home = ?`).get(home).n;
    assert.deepEqual([rows('people_invites', D), rows('people_phone_homes', D)], [1, 2], 'the claim\'s approval and phone2\'s');
    const kept = [rows('people_invites', H), rows('people_phone_homes', H)];
    assert.equal(await v.deleteHome(D), 'deleted');
    assert.deepEqual([rows('people_invites', D), rows('people_phone_homes', D), v.people.membersOf(D).length], [0, 0, 0]);
    assert.deepEqual([rows('people_invites', H), rows('people_phone_homes', H)], kept, 'H keeps its own');
    assert.equal(v.people.phoneIn(v.people.phone(phone2.id), H), 'approved');
  });

  await t.test('a later start adds no second deny', async () => {
    await v.stop();
    v = createVerifier({ ...env, PEOPLE_KEY_FILE: keyFile });
    httpPort = await v.start();
    await v.svc.ready();
    assert.equal((await denies(old.homeId)).length, 1);
    assert.equal((await denies(H)).length, 1);
  });
});
