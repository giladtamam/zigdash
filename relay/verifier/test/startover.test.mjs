// A second Remote setup for a purchase (docs/design/remote-setup-fix.md):
// the phone limit is checked before the hub's login is renewed, and
// `start_over` says whether the person was asked. Against a real Mosquitto
// with dynamic security, started here on a free local port (skipped when
// mosquitto isn't installed).
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import http from 'node:http';
import mqtt from 'mqtt';
import { createVerifier } from '../server.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const nonce = () => crypto.randomBytes(12).toString('base64url');
const MAX = 3;

test('a second setup for a purchase', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-startover-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const adminPw = crypto.randomBytes(12).toString('hex');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', adminPw]).status, 0);
  const port = await freePort();
  fs.writeFileSync(path.join(dir, 'mosquitto.conf'),
    `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const broker = spawn('mosquitto', ['-c', path.join(dir, 'mosquitto.conf')], { stdio: 'ignore' });
  t.after(() => broker.kill());
  await new Promise((r) => setTimeout(r, 600));

  const url = `mqtt://127.0.0.1:${port}`;
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  fs.writeFileSync(path.join(dir, 'pass-secret'), `${crypto.randomBytes(32).toString('base64url')}\n`, { mode: 0o600 });
  const v = createVerifier({
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: url, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw, HUB_URL: url, PHONE_URL: url,
    DB: path.join(dir, 'verifier.db'), PEOPLE_KEY_FILE: keyFile, PASS_SECRET_FILE: path.join(dir, 'pass-secret'),
    MAX_PHONES: String(MAX), PAIR_PER_HOUR: '1000', SWEEP_MS: '0',
  }, { svcPingMs: 0 });
  const httpPort = await v.start();
  t.after(() => v.stop());

  const api = async (method, p, body, auth) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${p}`, {
      method,
      headers: { 'Content-Type': 'application/json', ...(auth ? { Authorization: `Basic ${Buffer.from(`${auth.username}:${auth.password}`).toString('base64')}` } : {}) },
      body: body ? JSON.stringify(body) : undefined,
    });
    return { status: res.status, body: await res.json() };
  };
  const setUp = (token, extra = {}) => api('POST', '/v1/homes', { purchaseToken: token, ...extra });
  const redeem = (code, n = nonce()) => api('POST', '/v1/homes', { store: 'founder', purchaseToken: code, redeem_nonce: n });
  const canConnect = (c) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: `c-${crypto.randomBytes(6).toString('hex')}`, protocolVersion: 5, reconnectPeriod: 0 });
    client.once('connect', () => { client.end(true); resolve(true); });
    client.once('error', () => { client.end(true); resolve(false); });
  });
  const phones = (home) => v.db.prepare('select username from phones where home = ?').all(home).map((p) => p.username);
  const peopleOn = (home) => !!v.db.prepare('select 1 from people_svc where home = ?').get(home);
  /** A Home with [n] phones; its hub login and every phone login. */
  const homeWith = async (token, n) => {
    const first = await setUp(token);
    assert.equal(first.status, 200);
    const logins = [first.body.phone];
    while (logins.length < n) {
      const more = await api('POST', `/v1/homes/${first.body.homeId}/phones`, null, first.body.phone);
      assert.equal(more.status, 200);
      logins.push(more.body.phone);
    }
    return { home: first.body.homeId, hub: first.body.hub, logins };
  };

  await t.test('an old app at the limit is refused, and the hub keeps its login', async () => {
    const h = await homeWith('test-pro-FULL', MAX);
    const r = await setUp('test-pro-FULL');
    assert.equal(r.status, 409);
    assert.equal(r.body.error, 'phone limit reached');
    assert.ok(await canConnect(h.hub), 'the hub\'s password still works');
    assert.equal(phones(h.home).length, MAX);
  });

  await t.test('an old app under the limit gets what it got before', async () => {
    const h = await homeWith('test-pro-OLD', 1);
    const r = await setUp('test-pro-OLD');
    assert.equal(r.status, 200);
    assert.equal(r.body.homeId, h.home);
    // kind and expires_at since Plus (docs/design/pro-subscription.md, R5): null for a purchase of Pro; an old app ignores them.
    assert.deepEqual(Object.keys(r.body).sort(), ['expires_at', 'homeId', 'hub', 'kind', 'phone']);
    assert.deepEqual([r.body.kind, r.body.expires_at], [null, null]);
    assert.equal(await canConnect(h.hub), false, 'the hub got a new login, as before');
    assert.ok(await canConnect(r.body.hub));
    assert.ok(await canConnect(h.logins[0]), 'the first phone is still a phone');
    assert.equal(phones(h.home).length, 2);
    // Anything but a boolean is an old app's request.
    const odd = await setUp('test-pro-OLD', { start_over: 'true' });
    assert.equal(odd.status, 200);
    assert.equal(phones(h.home).length, 3);
  });

  await t.test('start_over false: a Home with a phone is refused and nothing is touched', async () => {
    for (const n of [1, MAX]) {
      const h = await homeWith(`test-pro-ASK${n}`, n);
      v.svc.makeServiceKey(h.home);
      const r = await setUp(`test-pro-ASK${n}`, { start_over: false });
      assert.equal(r.status, 409, `${n} phones`);
      assert.equal(r.body.error, 'home_in_use', `${n} phones: the question, not the limit`);
      assert.ok(await canConnect(h.hub), 'the hub\'s password still works');
      for (const login of h.logins) assert.ok(await canConnect(login));
      assert.equal(phones(h.home).length, n);
      assert.ok(peopleOn(h.home));
    }
  });

  await t.test('start_over true: the Home is cleared, then set up', async () => {
    const h = await homeWith('test-pro-OVER', MAX);
    v.svc.makeServiceKey(h.home);
    assert.ok(peopleOn(h.home));
    const r = await setUp('test-pro-OVER', { start_over: true });
    assert.equal(r.status, 200);
    assert.equal(r.body.homeId, h.home, 'the same Home');
    assert.deepEqual(phones(h.home), [r.body.phone.username], 'one phone');
    for (const login of h.logins) {
      assert.equal(await canConnect(login), false, 'a removed phone cannot connect');
      assert.equal((await api('GET', `/v1/homes/${h.home}/phones`, null, login)).status, 401, 'or call');
    }
    assert.equal(await canConnect(h.hub), false, 'the hub got a new login');
    assert.ok(await canConnect(r.body.hub));
    assert.ok(await canConnect(r.body.phone));
    assert.equal(peopleOn(h.home), false, 'the People service key is gone');
    assert.equal((await api('GET', `/v1/homes/${h.home}/phones`, null, r.body.phone)).body.length, 1);
  });

  await t.test('start_over on a new Home, either way, is a plain setup', async () => {
    for (const flag of [false, true]) {
      const r = await setUp(`test-pro-NEW${flag}`, { start_over: flag });
      assert.equal(r.status, 200);
      assert.ok(await canConnect(r.body.hub));
      assert.ok(await canConnect(r.body.phone));
      assert.equal(phones(r.body.homeId).length, 1);
    }
  });

  await t.test('start_over false after the last phone left is a plain setup', async () => {
    const h = await homeWith('test-pro-LEFT', 1);
    assert.equal((await api('DELETE', `/v1/homes/${h.home}/phones/${h.logins[0].username}`, null, h.logins[0])).status, 200);
    const r = await setUp('test-pro-LEFT', { start_over: false });
    assert.equal(r.status, 200);
    assert.equal(r.body.homeId, h.home);
  });

  await t.test('an App Store purchase follows the same rules', async () => {
    const first = await setUp('test-pro-IOS', { store: 'apple' });
    assert.equal(first.status, 200);
    const asked = await setUp('test-pro-IOS', { store: 'apple', start_over: false });
    assert.equal(asked.body.error, 'home_in_use');
    const over = await setUp('test-pro-IOS', { store: 'apple', start_over: true });
    assert.equal(over.status, 200);
    assert.deepEqual(phones(first.body.homeId), [over.body.phone.username]);
  });

  await t.test('two start overs at once leave one phone, and the last answer\'s logins work', async () => {
    const h = await homeWith('test-pro-TWICE', 2);
    const [a, b] = await Promise.all([setUp('test-pro-TWICE', { start_over: true }), setUp('test-pro-TWICE', { start_over: true })]);
    assert.deepEqual([a.status, b.status], [200, 200]);
    const left = phones(h.home);
    assert.equal(left.length, 1);
    const last = [a, b].find((r) => r.body.phone.username === left[0]);
    assert.ok(await canConnect(last.body.hub));
    assert.ok(await canConnect(last.body.phone));
  });

  await t.test('a phone removed by a start over cannot act behind it', async () => {
    const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
    const h = await homeWith('test-pro-BEHIND', 2);
    const old = h.logins[0];
    // The Home's lock is held here, so the order is certain: the start over
    // queues first, then the old phone's two calls, which passed their login
    // check while it was still a phone.
    let open;
    const held = v.withLock(h.home, () => new Promise((r) => { open = r; }));
    const over = setUp('test-pro-BEHIND', { start_over: true });
    await sleep(150);
    const hub = api('POST', `/v1/homes/${h.home}/hub`, null, old);
    const more = api('POST', `/v1/homes/${h.home}/phones`, null, old);
    await sleep(400);
    open();
    await held;
    const r = await over;
    assert.equal(r.status, 200);
    assert.equal((await hub).status, 401, 'no new hub login for a removed phone');
    assert.equal((await more).status, 401, 'and no new phone');
    assert.deepEqual(phones(h.home), [r.body.phone.username]);
    assert.ok(await canConnect(r.body.hub), 'the start over\'s hub login works');
  });

  await t.test('a founder\'s code ignores start_over', async () => {
    const [code] = (await v.ops['passes new']({ count: 1 })).codes;
    const first = await redeem(code);
    assert.equal(first.status, 200);
    const home = first.body.homeId;
    // A reissued code joins the Home, which has a phone: neither value changes that.
    for (const flag of [false, true]) {
      const re = await v.ops['passes reissue']({ home });
      const before = phones(home).length;
      const r = await api('POST', '/v1/homes', { store: 'founder', purchaseToken: re.code, redeem_nonce: nonce(), start_over: flag });
      assert.equal(r.status, 200, `start_over ${flag}`);
      assert.equal(phones(home).length, before + 1, 'no phone was removed');
      assert.ok(await canConnect(first.body.phone));
    }
  });

  await t.test('a reissued founder\'s code at the limit is not used up, and the hub keeps its login', async () => {
    const [code] = (await v.ops['passes new']({ count: 1 })).codes;
    const first = await redeem(code);
    assert.equal(first.status, 200);
    const home = first.body.homeId;
    const added = [];
    while (phones(home).length < MAX) {
      const more = await api('POST', `/v1/homes/${home}/phones`, null, first.body.phone);
      assert.equal(more.status, 200);
      added.push(more.body.phone);
    }
    const re = await v.ops['passes reissue']({ home });
    const full = await redeem(re.code);
    assert.equal(full.status, 409);
    assert.equal(full.body.error, 'phone limit reached');
    assert.ok(await canConnect(first.body.hub), 'the hub\'s password still works');
    const unused = () => v.db.prepare('select count(*) as n from passes where home = ? and redeemed_at is null').get(home).n;
    assert.equal(unused(), 1, 'the code was not claimed');
    // With room again the same code works, with another nonce.
    assert.equal((await api('DELETE', `/v1/homes/${home}/phones/${added[0].username}`, null, first.body.phone)).status, 200);
    const n = nonce();
    const ok = await redeem(re.code, n);
    assert.equal(ok.status, 200);
    assert.equal(ok.body.homeId, home);
    assert.equal(phones(home).length, MAX);
    // The answer was lost and the Home is full again: the retry leaves the new hub login alone.
    const retry = await redeem(re.code, n);
    assert.equal(retry.status, 409);
    assert.equal(retry.body.error, 'phone limit reached');
    assert.ok(await canConnect(ok.body.hub), 'the hub\'s password still works');
  });
});

// Without a broker: its answers are made here, so one can fail.
test('start over: the broker fails half way', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-startover-fail-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  const sent = [];
  const live = new Set(); // the logins the broker knows
  let failOn = null;
  const control = async (commands) => commands.map((c) => {
    sent.push(c);
    if (c.command === 'deleteClient' && c.username === failOn) return { command: c.command, error: 'Internal error' };
    if (c.command === 'createClient') live.add(c.username);
    if (c.command === 'deleteClient') live.delete(c.username);
    return { command: c.command };
  });
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_KEY_FILE: keyFile, MAX_PHONES: String(MAX), PAIR_PER_HOUR: '1000', SWEEP_MS: '0' }, { control, svcPingMs: 0 });
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  const setUp = async (extra = {}) => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/homes`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ purchaseToken: 'test-pro-FAIL', ...extra }) });
    return { status: res.status, body: await res.json() };
  };
  const phones = (home) => v.db.prepare('select username from phones where home = ?').all(home).map((p) => p.username);
  const brokerPhones = () => [...live].filter((u) => u.startsWith('phone-'));

  const home = (await setUp()).body.homeId;
  assert.equal((await setUp()).status, 200);
  v.svc.makeServiceKey(home);
  const before = phones(home);
  assert.equal(before.length, 2);
  failOn = before[1];
  sent.length = 0;
  const r = await setUp({ start_over: true });
  assert.ok(r.status >= 500, 'a failure, whatever the listener makes of it');
  assert.equal(sent.some((c) => c.command === 'setClientPassword'), false, 'the hub\'s login is untouched');
  for (const u of brokerPhones()) assert.ok(phones(home).includes(u), 'no login is left on the broker without its row');
  assert.ok(v.db.prepare('select 1 from people_svc where home = ?').get(home), 'People stays on after a failed request');

  failOn = null;
  const again = await setUp({ start_over: true });
  assert.equal(again.status, 200, 'asking again finishes it');
  assert.deepEqual(phones(home), [again.body.phone.username]);
  assert.deepEqual(brokerPhones(), [again.body.phone.username]);
  assert.equal(v.db.prepare('select 1 from people_svc where home = ?').get(home), undefined);
});
