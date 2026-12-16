// ZigGate people: one-time links (links.mjs) against a real Mosquitto with
// dynamic security, started here on a free local port (skipped when mosquitto
// isn't installed), and a fake Engine as in press.test.mjs. Every key is made here.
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
import { pageLang, createHits, HIT_KEYS, timeLeft } from '../links.mjs';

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

test('pageLang: Hebrew when it comes first', () => {
  assert.equal(pageLang('he-IL,he;q=0.9,en;q=0.8'), 'he');
  assert.equal(pageLang('iw'), 'he');
  assert.equal(pageLang('en-US,he;q=0.5'), 'en');
  assert.equal(pageLang('en;q=0.4,he;q=0.9'), 'he');
  assert.equal(pageLang(undefined), 'en');
  assert.equal(pageLang('hex'), 'en');
});

test('the page says how long the link still works, rounded down, with each language\'s number forms', () => {
  const min = 60000, hour = 60 * min, day = 24 * hour;
  const en = (ms) => timeLeft(ms, 'en'), he = (ms) => timeLeft(ms, 'he');
  assert.equal(en(2 * day + 23 * hour), 'Works for 2 more days');
  assert.equal(en(day), 'Works for 1 more day');
  assert.equal(en(day - 1), 'Works for 23 more hours');
  assert.equal(en(5 * hour + 59 * min), 'Works for 5 more hours');
  assert.equal(en(hour), 'Works for 1 more hour');
  assert.equal(en(40 * min + 59000), 'Works for 40 more minutes');
  assert.equal(en(min), 'Works for 1 more minute');
  assert.equal(en(min - 1), 'Works for less than a minute');
  assert.equal(en(0), 'Works for less than a minute');
  assert.equal(he(day), 'בתוקף עוד יום אחד');
  assert.equal(he(2 * day), 'בתוקף עוד יומיים');
  assert.equal(he(3 * day), 'בתוקף עוד 3 ימים');
  assert.equal(he(7 * day), 'בתוקף עוד 7 ימים');
  assert.equal(he(hour), 'בתוקף עוד שעה אחת');
  assert.equal(he(2 * hour), 'בתוקף עוד שעתיים');
  assert.equal(he(23 * hour), 'בתוקף עוד 23 שעות');
  assert.equal(he(min), 'בתוקף עוד דקה אחת');
  assert.equal(he(2 * min), 'בתוקף עוד 2 דקות');
  assert.equal(he(40 * min), 'בתוקף עוד 40 דקות');
  assert.equal(he(30000), 'בתוקף עוד פחות מדקה');
});

test('createHits: 20k addresses stay fast and the map bounded; the least recent go first', () => {
  let t = 1e12;
  const hits = createHits(() => t);
  const start = performance.now();
  for (let i = 0; i < 20000; i++) assert.equal(hits.over(`page:10.0.${i >> 8}.${i & 255}`, 30), 0);
  const ms = performance.now() - start;
  assert.ok(ms < 1000, `${ms} ms`);
  assert.ok(hits.size <= HIT_KEYS, `${hits.size} keys`);

  const one = createHits(() => t);
  for (let i = 0; i < 3; i++) assert.equal(one.over('a', 3), 0);
  assert.equal(one.over('a', 3), 3600, 'the 4th within the hour: wait for the first to age out');
  t += 30 * 60000;
  assert.equal(one.over('a', 3), 1800, 'a refused hit isn\'t counted');
  t += 30 * 60000;
  assert.equal(one.over('a', 3), 0, 'an hour later');

  const small = createHits(() => t, 10);
  for (let i = 0; i < 10; i++) small.over(`k${i}`, 1);
  assert.ok(small.over('k0', 1) > 0, 'k0 hit again: now the most recent');
  small.over('k10', 1);
  assert.ok(small.size <= 10);
  assert.ok(small.over('k0', 1) > 0, 'kept');
  assert.equal(small.over('k1', 1), 0, 'the least recent dropped');
});

test('ZigGate people: one-time links', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-links-'));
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
  let offset = 0;
  const clock = () => Date.now() + offset;
  const advance = (ms) => { offset += ms; };
  const logged = [];
  const v = createVerifier(env, { now: clock, svcPingMs: 0, svcAnswerMs: 600, log: (...a) => logged.push(a.join(' ')) });
  const httpPort = await v.start();
  t.after(() => v.stop());
  await v.svc.ready();
  const base = `http://127.0.0.1:${httpPort}`;

  const clients = [];
  t.after(() => { for (const c of clients) c.end(true); });
  const connect = (c, id) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: id, protocolVersion: 5, reconnectPeriod: 0 });
    clients.push(client);
    client.once('connect', () => resolve(client));
    client.once('error', (e) => { client.end(true); resolve({ error: e.code || e.message }); });
  });
  const signUp = (number) => {
    const person = v.people.createPerson({ name: 'Dana', phoneNumber: number });
    const key = keyPair();
    const phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    v.people.approvePhone(phone.id);
    v.people.createSession(phone.id);
    return { person, phone, key };
  };
  /** A request signed by [who]'s device key, in the verifier's clock. */
  const signed = (who, method, p, json) => {
    const raw = json === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(json));
    const time = String(Math.floor(clock() / 1000));
    const n = b64(crypto.randomBytes(12));
    const sig = crypto.sign(null, Buffer.from(signedText(method, p, time, n, raw)), who.key.privateKey);
    const headers = { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig) };
    if (json !== undefined) headers['Content-Type'] = 'application/json';
    return fetch(base + p, { method, headers, body: json === undefined ? undefined : raw })
      .then(async (r) => ({ status: r.status, body: await r.json() }));
  };
  const create = (who, json) => signed(who, 'POST', '/v1/people/links', json);
  const list = (who, home) => signed(who, 'GET', `/v1/people/links?home=${home}`);
  const revoke = (who, id) => signed(who, 'DELETE', `/v1/people/links/${id}`);

  let addresses = 0;
  const nextAddress = () => `203.0.113.${++addresses}`;
  /** The page as a client at [address] (through the trusted proxy on loopback) sees it. */
  const page = async (link, { address = nextAddress(), headers = {} } = {}) => {
    const r = await fetch(link.url.replace('https://relay.zigdash.app', base), { headers: { 'X-Forwarded-For': address, ...headers } });
    const html = await r.text();
    return { status: r.status, html, nonce: /name="nonce" value="([^"]+)"/.exec(html)?.[1] ?? null, headers: r.headers };
  };
  /** The button: a form POST with [nonce]. */
  const tap = async (link, nonce, { address = nextAddress(), headers = {} } = {}) => {
    const r = await fetch(link.url.replace('https://relay.zigdash.app', base) + '/press', {
      method: 'POST', body: nonce == null ? '' : `nonce=${encodeURIComponent(nonce)}`,
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'X-Forwarded-For': address, ...headers },
    });
    return { status: r.status, html: await r.text() };
  };
  /** A page load, then its button. */
  const pressOnce = async (link, opts) => tap(link, (await page(link)).nonce, opts);

  /** A Home with People on and a fake Engine answering ping and press as hub/src/people.js does. */
  const newHome = async (token) => {
    const made = await fetch(`${base}/v1/homes`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ purchaseToken: token }),
    }).then((r) => r.json());
    const home = made.homeId;
    const servicePub = v.svc.makeServiceKey(home);
    const engine = keyPair();
    assert.equal(v.svc.setEnginePub(home, engine.publicKey), true);
    const fake = { home, pings: 0, gates: [], presses: [], press: 'ok' };
    const hub = await connect(made.hub, `engine-${home}`);
    assert.ok(!hub.error, hub.error);
    hub.on('message', (topic, payload) => {
      const msg = openMsg(servicePub, payload);
      if (!msg) return;
      let tt, b;
      if (msg.t === 'ping') {
        fake.pings++;
        fake.onPing?.();
        [tt, b] = ['pong', { re: msg.n, hub: Date.now(), gates: fake.gates }];
      } else if (msg.t === 'press') {
        fake.presses.push(msg.b);
        fake.onPress?.();
        if (fake.press === 'silent') return;
        [tt, b] = ['result', fake.press === 'ok' ? { re: msg.n, id: msg.b.id, ok: true, hub: Date.now() } : { re: msg.n, id: msg.b.id, why: fake.press }];
      } else return;
      hub.publish(`homes/${home}/svc/s`, signMsg(engine.privateKey, { v: 1, t: tt, at: Date.now(), n: b64(crypto.randomBytes(16)), b }), { qos: 1 });
    });
    await hub.subscribeAsync(`homes/${home}/svc/c`, { qos: 1 });
    return fake;
  };

  const A = await newHome('test-pro-A');
  A.gates = [
    { key: 'g1', name: 'Front <gate>', input: 'open', autoClose: false, people: true },
    { key: 'g2', name: 'Garage', input: 'step', autoClose: false, people: false },
  ];
  const owner = signUp('+972500000031');
  assert.equal(v.people.claimOwner(owner.person.id, A.home), 'ok');
  const member = signUp('+972500000032');
  v.people.addToHome(member.person.id, A.home, 'member');
  const tokens = [];
  const make = async (json) => {
    const r = await create(owner, { home: A.home, gate: 'g1', label: 'Courier', days: 1, presses: 3, ...json });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    tokens.push(r.body.url.split('/l/')[1]);
    return r.body;
  };
  /** Past the per-link gap and the Engine's 1 s ping gap, with a pong still fresh. */
  const next = () => advance(3100);

  await t.test('the owner creates, lists and revokes; the token is never listed', async () => {
    const link = await make({ label: 'Pizza 42' });
    assert.match(link.url, /^https:\/\/relay\.zigdash\.app\/l\/[A-Za-z0-9_-]{22}$/);
    assert.match(link.id, /^[0-9a-f]{16}$/);
    assert.ok(Math.abs(link.expires - (clock() + 86400000)) < 2000);
    const listed = await list(owner, A.home);
    assert.equal(listed.status, 200);
    assert.deepEqual(listed.body.links[0], { id: link.id, gate: 'g1', label: 'Pizza 42', expires: link.expires, pressesLeft: 3, revoked: false });
    assert.ok(!JSON.stringify(listed.body).includes(tokens.at(-1)));
    assert.deepEqual(await revoke(owner, link.id), { status: 200, body: { revoked: true } });
    assert.equal((await list(owner, A.home)).body.links[0].revoked, true);
    const gone = await page(link);
    assert.equal(gone.status, 410);
    assert.match(gone.html, /This link no longer works/);
    assert.equal(gone.nonce, null);
  });

  await t.test('a member can\'t; a non-People gate, bad labels, days and presses refused', async () => {
    assert.equal((await create(member, { home: A.home, gate: 'g1', label: 'x', days: 1, presses: 1 })).status, 403);
    assert.equal((await list(member, A.home)).status, 403);
    const someone = (await list(owner, A.home)).body.links[0].id;
    assert.equal((await revoke(member, someone)).status, 404);
    assert.deepEqual(await create(owner, { home: A.home, gate: 'g2', label: 'x', days: 1, presses: 1 }), { status: 403, body: { error: 'not a gate for people' } });
    assert.equal((await create(owner, { home: A.home, gate: 'nope', label: 'x', days: 1, presses: 1 })).status, 403);
    for (const [field, bad] of [['label', ''], ['label', 'x'.repeat(31)], ['label', 'a<b'], ['label', 'a‮b'], ['days', 0], ['days', 8], ['days', 1.5],
      ['presses', 0], ['presses', 11], ['presses', '3']]) {
      const r = await create(owner, { home: A.home, gate: 'g1', label: 'ok', days: 1, presses: 1, [field]: bad });
      assert.deepEqual(r, { status: 400, body: { error: field } }, `${field} ${JSON.stringify(bad)}`);
    }
    assert.equal((await create(owner, { home: A.home, gate: 'g1', label: 'שליח 7', days: 7, presses: 10 })).status, 200, 'Hebrew letters and digits');
    assert.equal((await create(owner, { home: 'nope', gate: 'g1', label: 'x', days: 1, presses: 1 })).status, 400);
  });

  await t.test('a GET never presses, a preview bot\'s neither; it shows the gate, the label, presses left and expiry', async () => {
    const link = await make({ label: 'Visitor' });
    const n = A.presses.length;
    advance(1000); // within the same millisecond it would still be a whole day
    const shown = await page(link);
    assert.equal(shown.status, 200);
    assert.match(shown.html, /Front &#60;gate&#62;/, 'the hub\'s gate name, escaped');
    assert.match(shown.html, /Visitor/);
    assert.match(shown.html, /Open the gate/);
    assert.match(shown.html, /3 presses left/);
    assert.match(shown.html, /Works for 23 more hours/, 'a day\'s link, a moment after it was made');
    assert.ok(!/Until /.test(shown.html), 'no date in Israel\'s clock');
    assert.ok(shown.nonce);
    assert.ok(!/<script/i.test(shown.html));
    assert.equal(shown.headers.get('cache-control'), 'no-store');
    assert.equal(shown.headers.get('referrer-policy'), 'no-referrer');
    for (const ua of ['WhatsApp/2.23.20.0', 'facebookexternalhit/1.1', 'TelegramBot (like TwitterBot)']) {
      assert.equal((await page(link, { headers: { 'User-Agent': ua } })).status, 200);
    }
    assert.equal(A.presses.length, n);
    const he = await page(link, { headers: { 'Accept-Language': 'he-IL,he;q=0.9' } });
    assert.match(he.html, /dir="rtl"/);
    assert.match(he.html, /פתיחת השער/);
    assert.match(he.html, /בתוקף עוד 23 שעות/);
  });

  await t.test('the button presses once as the link; a reused or missing nonce is refused', async () => {
    next();
    const link = await make({ label: 'Courier' });
    const { nonce } = await page(link);
    const n = A.presses.length;
    const r = await tap(link, nonce);
    assert.equal(r.status, 200);
    assert.match(r.html, /Opening/);
    assert.match(r.html, /2 presses left/);
    assert.equal(A.presses.length, n + 1);
    const sent = A.presses.at(-1);
    assert.deepEqual([sent.gate, sent.person, sent.name, sent.expect], ['g1', `l_${link.id}`, 'Courier', 'closed']);
    const row = v.press.logOf(A.home)[0];
    assert.deepEqual([row.person, row.method, row.phone, row.gate, row.why], [`l_${link.id}`, 'link', null, 'g1', 'ok']);
    next();
    const again = await tap(link, nonce);
    assert.equal(again.status, 403, 'a used nonce');
    assert.match(again.html, /name="nonce"/, 'the page again, with a fresh nonce');
    assert.equal((await tap(link, null)).status, 403, 'no nonce');
    assert.equal((await tap(link, 'made-up')).status, 403, 'a made-up nonce');
    const other = await make({ label: 'Other' });
    assert.equal((await tap(other, (await page(link)).nonce)).status, 403, 'another link\'s nonce');
    assert.equal(A.presses.length, n + 1);
  });

  await t.test('a nonce lasts 10 minutes', async () => {
    next();
    const link = await make({});
    const { nonce } = await page(link);
    advance(10 * 60000 + 1000);
    await sleep(1100);
    const n = A.presses.length;
    assert.equal((await tap(link, nonce)).status, 403);
    assert.equal(A.presses.length, n);
    assert.equal((await pressOnce(link)).status, 200);
    assert.equal(A.presses.length, n + 1);
  });

  await t.test('one press per 3 s per link', async () => {
    next();
    const link = await make({});
    const first = await page(link);
    const second = await page(link);
    assert.equal((await tap(link, first.nonce)).status, 200);
    const soon = await tap(link, second.nonce);
    assert.equal(soon.status, 429);
    assert.match(soon.html, /Try again in a moment/);
    assert.match(soon.html, /name="nonce"/, 'the button again, with a fresh nonce');
    next();
    assert.equal((await pressOnce(link)).status, 200);
  });

  await t.test('presses left: an ON counts (not_pressed too); a refusal doesn\'t; the last one ends the link', async () => {
    next();
    const link = await make({ presses: 2 });
    A.press = 'may_be_open';
    assert.match((await pressOnce(link)).html, /The gate seems open/);
    next();
    A.press = 'silent';
    assert.match((await pressOnce(link)).html, /Couldn.t confirm, check the gate/);
    A.press = 'ok';
    assert.equal((await list(owner, A.home)).body.links.find((l) => l.id === link.id).pressesLeft, 1);
    next();
    const last = await pressOnce(link);
    assert.match(last.html, /Opening/);
    assert.ok(!/name="nonce"/.test(last.html), 'no button once used up');
    next();
    assert.equal((await page(link)).status, 410);
    assert.equal((await tap(link, 'x')).status, 410);
  });

  await t.test('the 11th press of a 10-press link is refused', async () => {
    const link = await make({ presses: 10 });
    const n = A.presses.length;
    for (let i = 0; i < 10; i++) { next(); assert.equal((await pressOnce(link)).status, 200, `press ${i + 1}`); }
    assert.equal(A.presses.length, n + 10);
    next();
    assert.equal((await pressOnce(link)).status, 410);
    assert.equal(A.presses.length, n + 10);
  });

  await t.test('expired, revoked and unknown: the same page; revoked between the page and the button: no press', async () => {
    next();
    const link = await make({ days: 1 });
    const unknown = await fetch(`${base}/l/${b64(crypto.randomBytes(16))}`, { headers: { 'X-Forwarded-For': nextAddress() } });
    const want = await unknown.text();
    assert.equal(unknown.status, 410);
    assert.equal((await fetch(`${base}/l/short`, { headers: { 'X-Forwarded-For': nextAddress() } })).status, 410);
    const { nonce } = await page(link);
    assert.equal((await revoke(owner, link.id)).status, 200);
    const n = A.presses.length;
    const r = await tap(link, nonce);
    assert.deepEqual([r.status, r.html], [410, want]);
    assert.equal(A.presses.length, n);
    const later = await make({ days: 1 });
    const before = (await page(later)).nonce;
    advance(86400000 + 1000);
    const expired = await page(later);
    assert.deepEqual([expired.status, expired.html], [410, want]);
    const late = await tap(later, before);
    assert.deepEqual([late.status, late.html], [410, want], 'a nonce from before the expiry');
    assert.equal(A.presses.length, n);
    await sleep(1100); // the next pong is a fresh ping
  });

  await t.test('per client address: 30 page loads and 10 presses an hour', async () => {
    next();
    const link = await make({ presses: 10 });
    const address = nextAddress();
    for (let i = 0; i < 30; i++) assert.equal((await page(link, { address })).status, 200, `load ${i + 1}`);
    const over = await page(link, { address });
    assert.equal(over.status, 429);
    assert.ok(Number(over.headers.get('retry-after')) > 0);
    assert.equal((await page(link)).status, 200, 'another address');

    const presser = nextAddress();
    const other = await make({ presses: 10 });
    for (let i = 0; i < 10; i++) {
      next();
      assert.equal((await tap(i % 2 ? link : other, (await page(i % 2 ? link : other)).nonce, { address: presser })).status, 200, `press ${i + 1}`);
    }
    next();
    const n = A.presses.length;
    assert.equal((await tap(link, (await page(link)).nonce, { address: presser })).status, 429);
    assert.equal(A.presses.length, n);
    advance(3600000);
    await sleep(1100);
    assert.equal((await tap(link, (await page(link)).nonce, { address: presser })).status, 200, 'an hour later');
  });

  await t.test('20 live links a Home', async () => {
    const live = v.db.prepare('select count(*) as n from people_links where home = ? and revoked_at is null and expires_at > ? and used < presses').get(A.home, clock()).n;
    for (let i = live; i < 20; i++) await make({});
    assert.deepEqual(await create(owner, { home: A.home, gate: 'g1', label: 'One more', days: 1, presses: 1 }), { status: 409, body: { error: 'too many' } });
    const any = (await list(owner, A.home)).body.links.find((l) => !l.revoked && l.pressesLeft > 0 && l.expires > clock());
    await revoke(owner, any.id);
    assert.equal((await create(owner, { home: A.home, gate: 'g1', label: 'One more', days: 1, presses: 1 })).status, 200);
  });

  await t.test('creating and revoking: 30 an hour per owner; listing isn\'t counted', async () => {
    advance(3600000);
    await sleep(1100);
    for (let i = 0; i < 30; i++) {
      if (i === 20) advance(61000); // under people.mjs's 30 signed requests a minute
      assert.equal((await create(owner, { home: A.home, gate: 'g1', label: '', days: 1, presses: 1 })).status, 400, `try ${i + 1}`);
    }
    const over = await create(owner, { home: A.home, gate: 'g1', label: 'Late', days: 1, presses: 1 });
    assert.equal(over.status, 429);
    assert.equal(over.body.error, 'too many');
    assert.ok(over.body.retry_after > 0 && over.body.retry_after <= 3600);
    const any = (await list(owner, A.home)).body.links.find((l) => !l.revoked && l.pressesLeft > 0 && l.expires > clock());
    assert.equal((await revoke(owner, any.id)).status, 429);
    assert.equal((await list(owner, A.home)).status, 200);
    advance(3600000);
    await sleep(1100);
    assert.equal((await revoke(owner, any.id)).status, 200, 'an hour later');
  });

  await t.test('the list: live links and those ended in the last 30 days; older ones deleted with their uses', async () => {
    next();
    const old = await make({ label: 'Old' });
    assert.equal((await pressOnce(old)).status, 200);
    assert.equal((await revoke(owner, old.id)).status, 200);
    advance(20 * 86400000);
    await sleep(1100);
    const recent = await make({ label: 'Recent', days: 1 });
    advance(11 * 86400000);
    await sleep(1100);
    const listed = (await list(owner, A.home)).body.links.map((l) => l.id);
    assert.ok(!listed.includes(old.id), 'revoked 31 days ago');
    assert.ok(listed.includes(recent.id), 'expired 10 days ago');
    assert.equal(v.db.prepare('select count(*) as n from people_links where id = ?').get(old.id).n, 0);
    assert.equal(v.links.usesOf(old.id).length, 0);
    assert.equal(v.db.prepare('select count(*) as n from people_links where id = ?').get(recent.id).n, 1);
  });

  await t.test("checked again after the hub's wait, per Home: an owner's phone revoked meanwhile makes no link", async () => {
    const C = await newHome('test-pro-C'); // no pong yet: creating asks the hub
    C.gates = [{ key: 'c1', name: 'Side', input: 'open', autoClose: false, people: true }];
    const who = signUp('+972500000034');
    assert.equal(v.people.claimOwner(who.person.id, C.home), 'ok');
    C.onPing = () => v.people.revokePhone(who.phone.id);
    const pings = C.pings;
    const r = await create(who, { home: C.home, gate: 'c1', label: 'Courier', days: 1, presses: 1 });
    assert.deepEqual([r.status, r.body], [401, { error: 'revoked' }], 'its sessions ended with it');
    assert.equal(C.pings, pings + 1);
    assert.equal(v.db.prepare('select count(*) as n from people_links where home = ?').get(C.home).n, 0);
  });

  await t.test("signed out during the hub's wait: 401 revoked, no link", async () => {
    const Q = await newHome('test-pro-Q');
    Q.gates = [{ key: 'q1', name: 'Side', input: 'open', autoClose: false, people: true }];
    const who = signUp('+972500000039');
    assert.equal(v.people.claimOwner(who.person.id, Q.home), 'ok');
    Q.onPing = () => v.db.prepare('update people_sessions set revoked_at = ? where phone = ?').run(Date.now(), who.phone.id);
    const r = await create(who, { home: Q.home, gate: 'q1', label: 'Courier', days: 1, presses: 1 });
    assert.deepEqual([r.status, r.body], [401, { error: 'revoked' }]);
    assert.equal(v.db.prepare('select count(*) as n from people_links where home = ?').get(Q.home).n, 0);
  });

  await t.test('a deleted creator: their live links revoked, their links and uses keep no trace of them', async () => {
    const B = await newHome('test-pro-B');
    B.gates = [{ key: 'b1', name: 'Back', input: 'open', autoClose: false, people: true }];
    const creator = signUp('+972500000033');
    assert.equal(v.people.claimOwner(creator.person.id, B.home), 'ok');
    const made = await create(creator, { home: B.home, gate: 'b1', label: 'Visitor', days: 2, presses: 3 });
    assert.equal(made.status, 200);
    const link = made.body;
    tokens.push(link.url.split('/l/')[1]);
    const ready = await page(link);
    assert.equal((await tap(link, ready.nonce)).status, 200);
    const fresh = await page(link);
    assert.ok(fresh.nonce);
    assert.equal(v.db.prepare('select count(*) as n from people_link_nonces where link = ?').get(link.id).n, 2, 'its nonces (the press result page and the fresh page)');
    // A deleted owner's Home takes its links with it (owner deletion has its own test); here the
    // creator stops owning B first, so their link outlives them without them.
    v.db.prepare('delete from people_homes where person = ?').run(creator.person.id);
    assert.equal(v.people.deletePerson(creator.person.id), 'deleted');
    const row = v.db.prepare('select * from people_links where id = ?').get(link.id);
    assert.equal(row.creator, null);
    assert.ok(row.revoked_at != null);
    const uses = v.links.usesOf(link.id);
    assert.deepEqual(uses.map((u) => [u.why, u.creator, u.home]), [['ok', null, B.home]]);
    assert.ok(!JSON.stringify([v.db.prepare('select * from people_links').all(), v.db.prepare('select * from people_link_uses').all()])
      .includes(creator.person.id));
    assert.equal(v.db.prepare('select count(*) as n from people_link_nonces where link = ?').get(link.id).n, 0, 'its nonces gone');
    assert.equal((await tap(link, fresh.nonce)).status, 410);
    assert.equal((await page(link)).status, 410);
    assert.equal(B.presses.length, 1);
  });

  await t.test('an owner deleted mid-press: the link use is not kept; then members and links are refused', async () => {
    const D = await newHome('test-pro-D');
    D.gates = [{ key: 'd1', name: 'Gate', input: 'open', autoClose: false, people: true }];
    const boss = signUp('+972500000035');
    assert.equal(v.people.claimOwner(boss.person.id, D.home), 'ok');
    const guest = signUp('+972500000036');
    v.people.addToHome(guest.person.id, D.home, 'member');
    next();
    assert.equal((await signed(guest, 'POST', '/v1/people/press', { home: D.home, gate: 'd1', id: 'before' })).status, 200, 'a member presses before');
    next();
    const made = await create(boss, { home: D.home, gate: 'd1', label: 'Courier', days: 1, presses: 3 });
    assert.equal(made.status, 200);
    const link = made.body;
    tokens.push(link.url.split('/l/')[1]);
    const ready = await page(link);
    const later = await page(link);
    // The owner's account goes while the hub is pressing for the link.
    D.onPress = () => { D.onPress = null; v.people.deletePerson(boss.person.id); };
    await tap(link, ready.nonce);
    assert.equal(v.people.person(boss.person.id), null);
    assert.equal(v.db.prepare('select count(*) as n from people_link_uses where link = ?').get(link.id).n, 0, 'no use without its link');
    assert.equal(v.db.prepare('select count(*) as n from people_link_uses u where not exists (select 1 from people_links l where l.id = u.link)').get().n, 0);
    // After it: the member's press and the link refused, nothing reaches the hub.
    const presses = D.presses.length;
    next();
    assert.deepEqual(await signed(guest, 'POST', '/v1/people/press', { home: D.home, gate: 'd1', id: 'after' }), { status: 403, body: { error: 'not a member' } });
    assert.equal((await page(link)).status, 410);
    assert.equal((await tap(link, later.nonce)).status, 410);
    assert.equal(D.presses.length, presses);
    // The Home's press log keeps the presses, without anyone's id.
    const log = v.db.prepare('select person, phone from people_presses where home = ?').all(D.home);
    assert.ok(log.length >= 2);
    assert.ok(log.every((r) => r.person === null && r.phone === null));
  });

  await t.test('every use recorded for the creator; the token in no list, log row or log line; a deleted Home drops its links', async () => {
    next();
    const room = (await list(owner, A.home)).body.links.find((l) => !l.revoked && l.pressesLeft > 0 && l.expires > clock());
    if (room) await revoke(owner, room.id); // the Home may be at its 20
    const link = await make({});
    await pressOnce(link);
    next();
    A.press = 'may_be_open';
    await pressOnce(link);
    A.press = 'ok';
    const uses = v.links.usesOf(link.id);
    assert.deepEqual(uses.map((u) => [u.why, u.creator, u.home]), [['may_be_open', owner.person.id, A.home], ['ok', owner.person.id, A.home]]);
    const stored = JSON.stringify([
      v.db.prepare('select * from people_links').all(), v.db.prepare('select * from people_link_uses').all(),
      v.db.prepare('select * from people_presses').all(), (await list(owner, A.home)).body, logged,
    ]);
    for (const token of tokens) assert.ok(!stored.includes(token), 'a token kept or logged');
    await v.deleteHome(A.home);
    assert.equal(v.db.prepare('select count(*) as n from people_links where home = ?').get(A.home).n, 0);
    assert.equal(v.links.usesOf(link.id).length, 0);
  });
});
