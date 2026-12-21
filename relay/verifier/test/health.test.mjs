// The private deep check, `health check` (health.mjs; docs/design/people-polish.md,
// change 6): the 30 s rule on its own clock, the CLI, and the command against a
// real Mosquitto with dynamic security (skipped when mosquitto isn't installed),
// every verifier connection through a proxy that can cut and refuse them.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import { createVerifier } from '../server.mjs';
import { createClientWatch, DOWN_AFTER_MS } from '../health.mjs';
import { commandOf, format } from '../cli.mjs';
import { fileURLToPath } from 'node:url';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const CLI = fileURLToPath(new URL('../cli.mjs', import.meta.url));

test('a client counts as down only 30 s after losing its connection, or 30 s after start without one', () => {
  assert.equal(DOWN_AFTER_MS, 30000);
  let t = 1_000_000;
  const links = createClientWatch(['admin', 'svc'], { now: () => t });
  assert.deepEqual(links.report(), { admin: true, svc: true }, 'just started');
  t += 10000;
  assert.deepEqual(links.report(), { admin: true, svc: true }, 'never connected, 10 s after start');
  links.set('admin', true);
  t += 30000;
  assert.deepEqual(links.report(), { admin: true, svc: false }, 'svc never connected, 40 s after start');
  links.set('admin', false);
  t += 10000;
  assert.equal(links.report().admin, true, 'down for 10 s');
  links.set('admin', false); // reconnect attempts refused: the same again moves nothing
  t += 30000;
  assert.equal(links.report().admin, false, 'down for 40 s');
  links.set('admin', true);
  assert.equal(links.report().admin, true, 'back');
  links.set('admin', false);
  t += 29999;
  assert.equal(links.report().admin, true, 'a new loss counts from itself');
  links.set('nobody', true); // a name it doesn't keep: ignored
  assert.deepEqual(Object.keys(links.report()), ['admin', 'svc']);
  links.start();
  t += 10000;
  assert.deepEqual(links.report(), { admin: true, svc: true }, 'start counts every client again from now');
});

test('cli: health check', () => {
  assert.deepEqual(commandOf(['health', 'check']), { op: 'health check', args: {} });
  assert.deepEqual(commandOf(['health', 'check', '--json']), { op: 'health check', args: {}, json: true });
  const up = { ok: true, db: true, mqtt: { admin: true, svc: true, presence: true }, people_key: true };
  assert.equal(format('health check', up),
    'ok\ndatabase: ok\nmqtt admin: connected\nmqtt svc: connected\nmqtt presence: connected\nPeople key: loaded');
  const down = { ok: false, db: false, mqtt: { admin: true, presence: false }, people_key: false };
  assert.equal(format('health check', down),
    'NOT ok\ndatabase: NOT answering\nmqtt admin: connected\nmqtt presence: NOT connected (30 s or more)\nPeople key: NOT loaded');
});

test('health check against a real broker', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-health-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const adminPw = crypto.randomBytes(12).toString('hex');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', adminPw]).status, 0);
  const port = await freePort();
  fs.writeFileSync(path.join(dir, 'mosquitto.conf'),
    `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const broker = spawn('mosquitto', ['-c', path.join(dir, 'mosquitto.conf')], { stdio: 'ignore' });
  t.after(() => broker.kill());
  await sleep(600);

  // Every verifier connection: refused in mode 'refuse'; all cut by cut().
  const proxy = { mode: 'pass', sockets: new Set() };
  const proxyServer = net.createServer((inc) => {
    if (proxy.mode === 'refuse') return inc.destroy();
    const out = net.connect(port, '127.0.0.1');
    for (const sock of [inc, out]) {
      proxy.sockets.add(sock);
      sock.on('error', () => {});
      sock.on('close', () => { proxy.sockets.delete(sock); inc.destroy(); out.destroy(); });
    }
    inc.pipe(out);
    out.pipe(inc);
  });
  await new Promise((r) => proxyServer.listen(0, '127.0.0.1', r));
  t.after(() => { for (const sock of proxy.sockets) sock.destroy(); proxyServer.close(); });
  const cut = () => { for (const sock of proxy.sockets) sock.destroy(); };

  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  const url = `mqtt://127.0.0.1:${proxyServer.address().port}`;
  const env = {
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: url, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw,
    HUB_URL: url, PHONE_URL: url, DB: path.join(dir, 'verifier.db'), SWEEP_MS: '0', PEOPLE_KEY_FILE: keyFile,
    ADMIN_SOCKET: path.join(dir, 'admin.sock'), PLAN_KEY_FILE: keyFile,
  };
  const logged = [];
  const DOWN = 1500; // the 30 s, shortened
  const v = createVerifier(env, { healthDownMs: DOWN, svcPingMs: 0, log: (...a) => logged.push(a.join(' ')) });
  await v.start();
  t.after(() => v.stop());
  await v.svc.ready();
  await v.presence.ready();

  /** The check's answer without its time of the last plan sweep (a number: set when the database was made, then by each sweep). */
  const timeless = ({ last_plan_sweep_ok: swept, ...r }) => { assert.equal(typeof swept, 'number'); return r; };
  const UP = { ok: true, db: true, mqtt: { admin: true, svc: true, presence: true }, people_key: true, plus: true, plan_key: true };
  /** The command as cli.mjs sends it over the admin socket. */
  const check = async () => {
    const [status, answer] = await v.command({ op: 'health check', args: {}, by: 'monitor' });
    assert.equal(status, 200, JSON.stringify(answer));
    return answer.result;
  };
  const until = async (what, fn, ms = 8000) => {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(40)) if (await fn()) return;
    assert.fail(`waited ${ms} ms for: ${what}\n${logged.join('\n')}`);
  };
  const audits = (op) => v.db.prepare('select count(*) as n from people_audit where op = ?').get(op).n;

  await t.test('it reports the database, each MQTT client and the key', async () => {
    await until('every client connected', async () => (await check()).ok);
    await sleep(DOWN + 300); // past the time a client that never connected still counts as up
    assert.deepEqual(timeless(await check()), UP);
  });

  await t.test('cli.mjs health check: --json is the one line the monitor reads; the text without it', async () => {
    // Not spawnSync: it would block this process, which is the verifier the CLI asks.
    const cli = (...args) => new Promise((resolve) => {
      const child = spawn(process.execPath, [CLI, ...args], { env: { PATH: process.env.PATH, ADMIN_SOCKET: env.ADMIN_SOCKET } });
      let stdout = '', stderr = '';
      child.stdout.on('data', (d) => { stdout += d; });
      child.stderr.on('data', (d) => { stderr += d; });
      child.on('close', (code) => resolve({ status: code, stdout, stderr }));
    });
    const json = await cli('health', 'check', '--json');
    assert.equal(json.status, 0, json.stderr);
    assert.match(json.stdout, /^\{.*\}\n$/, 'exactly one line');
    const r = JSON.parse(json.stdout);
    assert.deepEqual(Object.keys(r), ['ok', 'db', 'mqtt', 'people_key', 'plus', 'plan_key', 'last_plan_sweep_ok']);
    assert.deepEqual(timeless(r), UP);
    const text = await cli('health', 'check');
    assert.equal(text.status, 0, text.stderr);
    assert.match(text.stdout, /^ok\ndatabase: ok\nmqtt admin: connected\nmqtt svc: connected\nmqtt presence: connected\nPeople key: loaded\nPlan key: loaded\nPlans last swept with Play answering: \d{4}-\d\d-\d\d \d\d:\d\d\n$/);
    assert.equal(audits('health check'), 0);
  });

  await t.test('it writes nothing to people_audit; a command that is audited still is', async () => {
    await check();
    assert.equal(audits('health check'), 0);
    const [status] = await v.command({ op: 'people moves', args: {}, by: 'installer' });
    assert.equal(status, 200);
    assert.equal(audits('people moves'), 1);
  });

  await t.test('PRAGMA busy_timeout reads 2000', () => {
    assert.deepEqual({ ...v.db.prepare('pragma busy_timeout').get() }, { timeout: 2000 });
  });

  await t.test('a database that does not answer fails it, logged', () => {
    v.db.prepare = () => { throw new Error('disk I/O error'); };
    let r;
    try { r = v.ops['health check'](); } finally { delete v.db.prepare; }
    assert.equal(r.db, false);
    assert.equal(r.ok, false);
    assert.ok(logged.some((l) => l === 'verifier: health check: database: disk I/O error'), logged.join('\n'));
    assert.equal(v.ops['health check']().db, true);
  });

  await t.test('the broker away: up at first, every client down once the time is out, all up again after', async () => {
    proxy.mode = 'refuse';
    cut();
    await sleep(100);
    assert.deepEqual(timeless(await check()), UP, 'a short loss counts as up');
    await until('every client down', async () => {
      const r = await check();
      return !r.ok && !r.mqtt.admin && !r.mqtt.svc && !r.mqtt.presence && r.db && r.people_key;
    });
    proxy.mode = 'pass';
    await until('every client back', async () => (await check()).ok);
  });
});

test('health check without the People key: no svc client kept, and not ok', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-health-'));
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
  const env = { VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: url, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw, HUB_URL: url, PHONE_URL: url, SWEEP_MS: '0' };
  const DOWN = 300; // the 30 s, shortened
  const v = createVerifier(env, { healthDownMs: DOWN, svcPingMs: 0, log: () => {} });
  await v.start();
  t.after(() => v.stop());
  await v.presence.ready();
  for (const end = Date.now() + 8000; Date.now() < end && !v.presence.status().connected; await sleep(40));
  await sleep(DOWN + 200); // past the time a client that never connected still counts as up
  const { last_plan_sweep_ok: swept, ...r } = v.ops['health check']();
  assert.equal(typeof swept, 'number');
  assert.deepEqual(r, { ok: false, db: true, mqtt: { admin: true, presence: true }, people_key: false, plus: true, plan_key: false });
});
