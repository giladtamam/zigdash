// Installed Homes (presence.mjs; docs/design/installer-support.md, 4.4) against
// a real Mosquitto with dynamic security, started here on a free local port
// (skipped when mosquitto isn't installed). The verifier reaches the broker
// through a proxy that can refuse or cut the presence login's connections and
// keeps what that login sends; hubs and the test's own logins connect directly.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import mqtt from 'mqtt';
import { createVerifier } from '../server.mjs';
import { PRESENCE_ACLS, PRESENCE_ROLE, SWEEP_MS } from '../presence.mjs';
import { commandOf, format } from '../cli.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const CLI = fileURLToPath(new URL('../cli.mjs', import.meta.url));

test('cli: the installed Homes commands', () => {
  assert.deepEqual(commandOf(['homes', 'install', '0123456789abcdef']), { op: 'homes install', args: { home: '0123456789abcdef' } });
  assert.deepEqual(commandOf(['homes', 'uninstall', '0123456789abcdef']), { op: 'homes uninstall', args: { home: '0123456789abcdef' } });
  assert.deepEqual(commandOf(['homes', 'status']), { op: 'homes status', args: {} });
  assert.deepEqual(commandOf(['homes', 'status', '--json']), { op: 'homes status', args: {}, json: true });
  assert.throws(() => commandOf(['homes', 'install']), /usage/);
  const at = Date.UTC(2026, 11, 7, 10, 30);
  const text = format('homes status', { connected: true, connected_since: at, now: at, homes: [
    { home: '0123456789abcdef', state: 'offline', changed_at: at, people: true }, { home: 'fedcba9876543210', state: null, changed_at: null, people: false },
  ] });
  assert.match(text, /^presence client connected since 2026-12-07 10:30 UTC\nhome\s+state\s+since\s+people\n0123456789abcdef\s+offline\s+2026-12-07 10:30\s+yes\nfedcba9876543210\s+unknown\s+-\s+no$/);
  // A verifier from before the mark answers no `people`: a dash, not a wrong "no".
  assert.match(format('homes status', { connected: true, connected_since: at, now: at, homes: [{ home: '0123456789abcdef', state: 'online', changed_at: at }] }),
    /\n0123456789abcdef\s+online\s+2026-12-07 10:30\s+-$/);
  // People only on prepared hubs: the list, and the mark by hand.
  assert.deepEqual(commandOf(['homes', 'people']), { op: 'homes people', args: {} });
  assert.deepEqual(commandOf(['homes', 'people', '--json']), { op: 'homes people', args: {}, json: true });
  assert.deepEqual(commandOf(['homes', 'people', '0123456789abcdef', 'on']), { op: 'homes people', args: { home: '0123456789abcdef', people: 'on' } });
  assert.deepEqual(commandOf(['homes', 'people', '0123456789abcdef', 'off']), { op: 'homes people', args: { home: '0123456789abcdef', people: 'off' } });
  assert.throws(() => commandOf(['homes', 'people', '0123456789abcdef']), /usage/, 'a Home without on or off');
  assert.throws(() => commandOf(['homes', 'people', '0123456789abcdef', 'maybe']), /usage/);
  // An empty id (an unset shell variable) is a mistake, never the list.
  assert.throws(() => commandOf(['homes', 'people', '', 'on']), /usage/);
  assert.throws(() => commandOf(['homes', 'people', '', 'off']), /usage/);
  assert.throws(() => commandOf(['homes', 'people', '']), /usage/);
  assert.throws(() => commandOf(['homes', 'people', '', '--json']), /usage/);
  // As run: usage on stderr and a non-zero exit, before the verifier is asked (no socket here).
  const env = { ...process.env, ADMIN_SOCKET: path.join(os.tmpdir(), 'zd-no-such-verifier.sock') };
  delete env.NODE_OPTIONS;
  const ran = spawnSync(process.execPath, [CLI, 'homes', 'people', '', 'on'], { env, encoding: 'utf8' });
  assert.equal(ran.status, 1);
  assert.match(ran.stderr, /^usage:/);
  assert.equal(ran.stdout, '');
  let usage = '';
  try { commandOf(['homes', 'nonsense']); } catch (e) { usage = e.message; }
  assert.match(usage, /homes people \[--json\]\n\s+node cli\.mjs homes people <home id> on\|off/);
  const list = format('homes people', { homes: [
    { home: '0123456789abcdef', people_ok: true, people_on: false, installed: true }, { home: 'fedcba9876543210', people_ok: false, people_on: true, installed: false },
  ] });
  assert.match(list, /^home\s+people may be turned on\s+people on\s+installed\n0123456789abcdef\s+yes\s+no\s+yes\nfedcba9876543210\s+no\s+yes\s+no$/);
  assert.equal(format('homes people', { homes: [] }), 'no Home is marked for People, has People on or has an owner');
  assert.match(format('homes people', { home: '0123456789abcdef', people_ok: true, people_on: false, installed: false }), /\n0123456789abcdef\s+yes\s+no\s+no$/, 'on and off print the Home\'s row');
  assert.match(format('homes status', { connected: false, connected_since: null, now: at, homes: [] }), /NOT connected.*\nno installed Homes$/);
  assert.equal(format('homes install', { home: '0123456789abcdef', outcome: 'installed' }), 'Home 0123456789abcdef: installed');
});

test('installed Homes: presence against a real broker', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-pres-'));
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
  // The presence login's connections: refused in mode 'refuse'; cut by cut(); what the login sent kept in `sent`.
  const proxy = { mode: 'pass', sockets: new Set(), presence: new Set(), sent: [] };
  const proxyServer = net.createServer((inc) => {
    const out = net.connect(port, '127.0.0.1');
    let isPresence = null;
    for (const sock of [inc, out]) {
      proxy.sockets.add(sock);
      sock.on('error', () => {});
      sock.on('close', () => { proxy.sockets.delete(sock); proxy.presence.delete(inc); inc.destroy(); out.destroy(); });
    }
    inc.on('data', (d) => {
      if (isPresence === null) { // the CONNECT carries the username (one chunk on localhost)
        isPresence = d.includes(PRESENCE_ROLE);
        if (isPresence) proxy.presence.add(inc);
      }
      if (isPresence && proxy.mode === 'refuse') return inc.destroy();
      if (isPresence) proxy.sent.push(d);
      out.write(d);
    });
    out.on('data', (d) => inc.write(d));
  });
  await new Promise((r) => proxyServer.listen(0, '127.0.0.1', r));
  t.after(() => { for (const sock of proxy.sockets) sock.destroy(); proxyServer.close(); });
  const cut = () => { for (const sock of proxy.presence) sock.destroy(); };
  /** How many packets of [type] (the first byte) naming [topic] the presence login sent. */
  const sentPackets = (type, topic) => {
    const all = Buffer.concat(proxy.sent);
    let n = 0;
    for (let i = all.indexOf(topic); i !== -1; i = all.indexOf(topic, i + 1)) {
      // type, length, packet id (2), properties length, topic length (2), topic
      if (i >= 7 && all[i - 7] === type) n++;
    }
    return n;
  };
  const SUBSCRIBE = 0x82, UNSUBSCRIBE = 0xa2;

  const socket = path.join(dir, 'admin.sock');
  const env = {
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: `mqtt://127.0.0.1:${proxyServer.address().port}`, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw,
    HUB_URL: url, PHONE_URL: url, DB: path.join(dir, 'verifier.db'), PAIR_PER_HOUR: '100', SWEEP_MS: '0', ADMIN_SOCKET: socket,
  };
  const SWEEP = 700; // the 60 s, shortened
  const logged = [];
  const live = new Set();
  t.after(async () => { for (const x of live) await x.stop(); });
  const clients = [];
  t.after(() => { for (const c of clients) c.end(true); });
  const connect = (c, id = `t-${crypto.randomBytes(6).toString('hex')}`) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: id, protocolVersion: 5, reconnectPeriod: 0 });
    clients.push(client);
    client.once('connect', () => resolve(client));
    client.once('error', (e) => { client.end(true); resolve({ error: e.code || e.message }); });
  });
  // The test's own dynamic-security commands and its view of every topic, as the broker's admin.
  const admin = await connect({ username: 'admin', password: adminPw }, 'test-admin');
  await admin.subscribeAsync('$CONTROL/dynamic-security/v1/response');
  const ctl = (command) => new Promise((resolve) => {
    const correlationData = crypto.randomBytes(6).toString('hex');
    const on = (topic, p) => {
      if (!topic.startsWith('$CONTROL')) return;
      const r = JSON.parse(p.toString()).responses?.find((x) => x.correlationData === correlationData);
      if (r) { admin.off('message', on); resolve(r); }
    };
    admin.on('message', on);
    admin.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: [{ ...command, correlationData }] }));
  });

  // The presence login refused while the verifier starts.
  proxy.mode = 'refuse';
  let v = createVerifier(env, { presenceSweepMs: SWEEP, clearQuietMs: 300, log: (...a) => logged.push(a.join(' ')) });
  live.add(v);
  let httpPort = await v.start();
  const api = async (method, p, body) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${p}`, { method, headers: { 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
    return { status: res.status, body: await res.json() };
  };
  /** A command as cli.mjs sends it over the admin socket. */
  const run = async (op, args = {}) => {
    const [status, answer] = await v.command({ op, args, by: 'installer' });
    if (status !== 200) throw new Error(answer.error);
    return answer.result;
  };
  const status = () => run('homes status');
  const stateOf = async (home) => (await status()).homes.find((h) => h.home === home);
  const rowOf = (home) => v.db.prepare('select * from installed_homes where home = ?').get(home);
  const until = async (what, fn, ms = 8000) => {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(40)) if (await fn()) return;
    assert.fail(`waited ${ms} ms for: ${what}\n${logged.join('\n')}`);
  };
  const untilConnected = () => until('the presence client connected', async () => (await status()).connected);
  let made = 0;
  /** A new Home with its hub connected: {id, say(text)} publishes its retained homes/<id>/hub. */
  const newHome = async () => {
    const r = await api('POST', '/v1/homes', { purchaseToken: `test-pro-P${++made}` });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    const hub = await connect(r.body.hub);
    assert.ok(!hub.error, hub.error);
    const id = r.body.homeId;
    return { id, hub, say: (text, opts = { retain: true }) => hub.publishAsync(`homes/${id}/hub`, text, { qos: 1, ...opts }) };
  };
  const audits = (op) => v.db.prepare('select count(*) as n from people_audit where op = ?').get(op).n;

  await t.test('the presence login failing to sign in leaves /v1/health at 200 and connected false', async () => {
    assert.deepEqual(await api('GET', '/v1/health'), { status: 200, body: { ok: true } });
    await until('a retry', () => logged.some((l) => /verifier presence: login: client: .*again in 1 s/.test(l)), 6000);
    const s = await status();
    assert.equal(s.connected, false);
    assert.equal(s.connected_since, null);
    assert.deepEqual(s.homes, []);
    assert.deepEqual(await api('GET', '/v1/health'), { status: 200, body: { ok: true } });
    proxy.mode = 'pass';
    await v.presence.ready(); // the next attempt
    await untilConnected();
    const up = await status();
    assert.ok(Number.isInteger(up.connected_since) && up.connected_since <= up.now && up.now - up.connected_since < 5000, JSON.stringify(up));
  });

  await t.test('the role has exactly the five ACLs, without the People key', async () => {
    const key = (a) => `${a.acltype} ${a.topic} ${a.allow} ${a.priority}`;
    const want = [
      'subscribePattern homes/+/hub true 0', 'publishClientReceive homes/+/hub true 0', 'publishClientReceive # false -1',
      'publishClientSend # false -1', 'unsubscribePattern homes/+/hub true 0',
    ].sort();
    assert.deepEqual(PRESENCE_ACLS.map(key).sort(), want);
    assert.deepEqual((await ctl({ command: 'getRole', rolename: PRESENCE_ROLE })).data.role.acls.map(key).sort(), want);
    const login = (await ctl({ command: 'getClient', username: PRESENCE_ROLE })).data.client;
    assert.deepEqual(login.roles.map((r) => r.rolename), [PRESENCE_ROLE]);
    assert.equal(v.cfg.peopleKey, null);
  });

  const A = await newHome(), B = await newHome();

  await t.test('stored for an installed Home; dropped for another: no row, no log line', async () => {
    assert.deepEqual(await run('homes install', { home: A.id }), { home: A.id, outcome: 'installed' });
    assert.deepEqual(await stateOf(A.id), { home: A.id, state: null, changed_at: null, people: true }, 'no retained message yet: unknown');
    assert.ok(rowOf(A.id).since > 0);
    const before = logged.length;
    await B.say('online');
    await A.say('online');
    await until('A online', async () => (await stateOf(A.id)).state === 'online');
    await sleep(200);
    const a = await stateOf(A.id);
    assert.ok(Number.isInteger(a.changed_at) && Math.abs(Date.now() - a.changed_at) < 5000);
    assert.deepEqual(v.db.prepare('select home from installed_homes').all().map((r) => r.home), [A.id]);
    assert.deepEqual(logged.slice(before), [], 'nothing logged');
    assert.doesNotMatch(logged.join('\n'), new RegExp(B.id));
    assert.equal(v.presence.isInstalled(B.id), false);
    await A.say('offline');
    await until('A offline', async () => (await stateOf(A.id)).state === 'offline');
    assert.ok((await stateOf(A.id)).changed_at >= a.changed_at);
  });

  await t.test('the presence role can publish nowhere and read nothing but homes/+/hub', async () => {
    // A second login in the same role: the real one's password is known to the verifier only.
    const spyLogin = { username: 'presence-spy', password: crypto.randomBytes(12).toString('hex') };
    assert.equal((await ctl({ command: 'createClient', ...spyLogin, roles: [{ rolename: PRESENCE_ROLE }] })).error, undefined);
    const spy = await connect(spyLogin);
    assert.ok(!spy.error, spy.error);
    for (const filter of ['homes/+/s/#', 'homes/+/c', 'homes/+/svc/#', `homes/${A.id}/s/#`, `homes/${A.id}/svc/s`, 'homes/#', '#', '$CONTROL/#']) {
      await assert.rejects(spy.subscribeAsync(filter, { qos: 1 }), /Not authorized/, filter);
    }
    const got = [];
    spy.on('message', (topic) => got.push(topic));
    await spy.subscribeAsync('homes/+/hub', { qos: 1 });
    await until('A\'s retained message', () => got.includes(`homes/${A.id}/hub`));
    await spy.subscribeAsync(`homes/${A.id}/hub`, { qos: 1 }); // an install's literal subscription
    await spy.unsubscribeAsync(`homes/${A.id}/hub`);
    // What the broker carries, seen by the admin: nothing the spy publishes arrives.
    const seen = [];
    const watch = (topic, p) => { if (topic.startsWith('homes/') || topic === 'anything') seen.push(`${topic} ${p}`); };
    admin.on('message', watch);
    await admin.subscribeAsync(['homes/#', 'anything'], { qos: 1 });
    await until('the admin\'s retained messages', () => seen.length >= 2);
    seen.length = got.length = 0;
    const before = await stateOf(A.id);
    for (const topic of [`homes/${A.id}/hub`, `homes/${A.id}/s/x`, `homes/${A.id}/c`, `homes/${A.id}/svc/c`, `homes/${B.id}/hub`, 'anything']) {
      for (const retain of [false, true]) await spy.publishAsync(topic, 'online', { qos: 1, retain }).catch(() => {});
    }
    // And of what a hub says, only its presence reaches the role.
    await A.hub.publishAsync(`homes/${A.id}/s/x`, 'sealed', { qos: 1 });
    await A.hub.publishAsync(`homes/${A.id}/c`, 'sealed', { qos: 1 });
    await A.say('offline');
    await until('the hub\'s messages', () => seen.length >= 3);
    await sleep(300);
    assert.deepEqual(seen.sort(), [`homes/${A.id}/c sealed`, `homes/${A.id}/hub offline`, `homes/${A.id}/s/x sealed`]);
    assert.deepEqual(got, [`homes/${A.id}/hub`]);
    assert.deepEqual(await stateOf(A.id), before);
    admin.off('message', watch);
    await admin.unsubscribeAsync(['homes/#', 'anything']);
    spy.end(true);
    assert.equal((await ctl({ command: 'deleteClient', username: spyLogin.username })).error, undefined);
  });

  const C = await newHome(), D = await newHome(), E = await newHome();

  await t.test('install: an online hub is online at once, an offline one offline, one without a retained message unknown', async () => {
    await C.say('online');
    await D.say('offline');
    await sleep(200);
    const since = (await status()).connected_since;
    assert.equal(sentPackets(SUBSCRIBE, `homes/${C.id}/hub`), 0);
    assert.deepEqual(await run('homes install', { home: C.id }), { home: C.id, outcome: 'installed' });
    const c = await stateOf(C.id);
    assert.equal(c.state, 'online', 'when the command returns');
    assert.ok(Number.isInteger(c.changed_at));
    await run('homes install', { home: D.id });
    assert.equal((await stateOf(D.id)).state, 'offline');
    await run('homes install', { home: E.id });
    assert.deepEqual(await stateOf(E.id), { home: E.id, state: null, changed_at: null, people: true });
    assert.equal((await status()).connected_since, since, 'without a reconnect');
    // No literal subscription left: each was taken off again, with or without a retained message.
    for (const h of [C, D, E]) {
      assert.equal(sentPackets(SUBSCRIBE, `homes/${h.id}/hub`), 1, 'subscribed once');
      assert.equal(sentPackets(UNSUBSCRIBE, `homes/${h.id}/hub`), 1, 'and unsubscribed');
    }
    // The standing subscription still carries E.
    await E.say('online');
    await until('E online', async () => (await stateOf(E.id)).state === 'online');
  });

  await t.test('install again changes nothing; a bad, unknown or deleted Home is refused', async () => {
    const before = { ...rowOf(C.id) };
    await sleep(20);
    assert.deepEqual(await run('homes install', { home: C.id }), { home: C.id, outcome: 'already installed' });
    assert.deepEqual({ ...rowOf(C.id) }, before);
    assert.equal(sentPackets(SUBSCRIBE, `homes/${C.id}/hub`), 1, 'not asked for again');
    for (const bad of ['', 'xyz', C.id.toUpperCase(), `${C.id}0`, `${C.id.slice(0, 15)}+`, '#']) {
      await assert.rejects(run('homes install', { home: bad }), /16 hex characters/, bad);
      await assert.rejects(run('homes uninstall', { home: bad }), /16 hex characters/, bad);
    }
    await assert.rejects(run('homes install', { home: '00000000000000aa' }), /no such Home/);
    assert.equal(rowOf('00000000000000aa'), undefined);
  });

  await t.test('a reconnect with the same retained state keeps changed_at', async () => {
    const before = await status();
    await sleep(30);
    cut();
    await until('disconnected', async () => !(await status()).connected);
    assert.equal((await status()).connected_since, null, 'cleared together');
    await until('connected again', async () => (await status()).connected);
    const after = await status();
    assert.ok(after.connected_since > before.connected_since);
    await sleep(SWEEP + 300); // past the sweep: seen on this connection, so kept
    assert.deepEqual((await status()).homes, before.homes);
    assert.equal((await stateOf(C.id)).state, 'online');
  });

  await t.test('an empty payload means unknown; junk and oversized payloads are ignored', async () => {
    const d = await stateOf(D.id);
    assert.equal(d.state, 'offline');
    for (const junk of ['banana', 'ONLINE', 'online ', ' offline', '{"state":"online"}', 'x'.repeat(17), 'online'.padEnd(4096, ' '), Buffer.from([0, 1, 2])]) {
      await D.say(junk, { retain: false });
    }
    await sleep(300);
    assert.deepEqual(await stateOf(D.id), d);
    assert.equal((await stateOf(C.id)).state, 'online');
    await C.say(''); // what the Engine publishes when Remote control is turned off
    await until('C unknown', async () => (await stateOf(C.id)).state === null);
    assert.deepEqual(await stateOf(C.id), { home: C.id, state: null, changed_at: null, people: true }, 'no time kept');
    await C.say('online');
    await until('C online again', async () => (await stateOf(C.id)).state === 'online');
  });

  await t.test('a Home with no retained message after a reconnect becomes unknown once the sweep delay has passed', async () => {
    const e = await stateOf(E.id);
    assert.equal((await stateOf(D.id)).state, 'offline');
    proxy.mode = 'refuse';
    cut();
    await until('disconnected', async () => !(await status()).connected);
    await D.say(''); // gone while the verifier could not see it
    await sleep(100);
    assert.equal((await stateOf(D.id)).state, 'offline', 'the stored state, while disconnected');
    proxy.mode = 'pass';
    await untilConnected();
    await until('D unknown', async () => (await stateOf(D.id)).state === null, SWEEP + 3000);
    const s = await status();
    assert.ok(s.now - s.connected_since >= SWEEP - 20, 'not before the delay (a timer may fire a few ms early)');
    assert.deepEqual(await stateOf(D.id), { home: D.id, state: null, changed_at: null, people: true });
    assert.deepEqual(await stateOf(E.id), e, 'a Home seen on this connection is kept');
  });

  await t.test('homes status is not written to the audit; install and uninstall are', async () => {
    const before = v.db.prepare('select count(*) as n from people_audit').get().n;
    for (let i = 0; i < 5; i++) await status();
    assert.equal(v.db.prepare('select count(*) as n from people_audit').get().n, before);
    assert.equal(audits('homes status'), 0);
    const installs = audits('homes install');
    assert.ok(installs >= 5);
    await run('homes install', { home: B.id });
    await assert.rejects(run('homes install', { home: 'nope' }));
    assert.equal(audits('homes install'), installs + 2, 'a refused one too');
    const last = v.db.prepare("select * from people_audit where op = 'homes install' and outcome = 'ok' order by id desc").get();
    assert.equal(last.actor, 'installer');
    assert.match(last.args, new RegExp(B.id));
  });

  await t.test('uninstall removes the row; afterwards the Home is dropped as any other', async () => {
    assert.deepEqual(await run('homes uninstall', { home: B.id }), { home: B.id, outcome: 'uninstalled' });
    assert.equal(rowOf(B.id), undefined);
    assert.equal(await stateOf(B.id), undefined);
    assert.deepEqual(await run('homes uninstall', { home: B.id }), { home: B.id, outcome: 'not installed' });
    assert.equal(audits('homes uninstall'), 2 + 6, 'each one audited (with the six refused ids above)');
    await B.say('offline');
    await sleep(200);
    assert.equal(rowOf(B.id), undefined);
  });

  await t.test('--json: one line, the agreed shape, no contact data; the table without it', async () => {
    // Not spawnSync: it would block this process, which is the verifier the CLI asks.
    const cliAt = (sock, ...args) => new Promise((resolve) => {
      const child = spawn(process.execPath, [CLI, ...args], { env: { PATH: process.env.PATH, ADMIN_SOCKET: sock } });
      let stdout = '', stderr = '';
      child.stdout.on('data', (d) => { stdout += d; });
      child.stderr.on('data', (d) => { stderr += d; });
      child.on('close', (code) => resolve({ status: code, stdout, stderr }));
    });
    const cliAsync = (...args) => cliAt(socket, ...args);
    let before = v.db.prepare('select count(*) as n from people_audit').get().n;
    const out = await cliAsync('homes', 'status', '--json');
    assert.equal(out.status, 0, out.stderr);
    assert.match(out.stdout, /^\{.*\}\n$/, 'exactly one line');
    const s = JSON.parse(out.stdout);
    assert.deepEqual(Object.keys(s), ['connected', 'connected_since', 'now', 'homes']);
    assert.equal(s.connected, true);
    assert.ok(Number.isInteger(s.connected_since) && Number.isInteger(s.now) && s.now > 1.7e12, 'epoch milliseconds');
    assert.deepEqual(s.homes.map((h) => h.home), [A.id, C.id, D.id, E.id].sort());
    for (const h of s.homes) {
      assert.deepEqual(Object.keys(h), ['home', 'state', 'changed_at', 'people']);
      assert.equal(h.people, true, 'a boolean: an installed Home is marked for People');
      assert.ok(h.state === null ? h.changed_at === null : ['online', 'offline'].includes(h.state) && Number.isInteger(h.changed_at), JSON.stringify(h));
    }
    assert.equal(s.homes.find((h) => h.home === D.id).state, null);
    // Nothing but ids, states and times: no login, address, name, email or number.
    assert.doesNotMatch(out.stdout, /@|hub-|phone-|password|name|email|\+\d{6}/);
    const table = await cliAsync('homes', 'status');
    assert.equal(table.status, 0, table.stderr);
    assert.match(table.stdout, /^presence client connected since .* UTC\nhome\s+state\s+since\s+people\n/);
    assert.match(table.stdout, new RegExp(`${D.id}\\s+unknown\\s+-\\s+yes\\n`));
    assert.match(table.stdout, new RegExp(`${E.id}\\s+online\\s+20\\d\\d-\\d\\d-\\d\\d \\d\\d:\\d\\d\\s+yes\\n`));
    // The mark cleared by hand: the Home stays listed (still installed), people false; then back.
    await cliAsync('homes', 'people', D.id, 'off');
    const cleared = JSON.parse((await cliAsync('homes', 'status', '--json')).stdout).homes.find((h) => h.home === D.id);
    assert.deepEqual(cleared, { home: D.id, state: null, changed_at: null, people: false });
    const listed = await cliAsync('homes', 'people', '--json');
    assert.equal(listed.status, 0, listed.stderr);
    assert.match(listed.stdout, /^\{.*\}\n$/, 'exactly one line');
    assert.ok(!JSON.parse(listed.stdout).homes.some((h) => h.home === D.id), 'neither marked nor on: not in the People list');
    assert.equal((await cliAsync('homes', 'people', D.id, 'on')).stdout.trim().split('\n').at(-1).replace(/\s+/g, ' '), `${D.id} yes no yes`);
    assert.deepEqual(JSON.parse((await cliAsync('homes', 'people', '--json')).stdout).homes.find((h) => h.home === D.id), { home: D.id, people_ok: true, people_on: false, installed: true });
    assert.equal(v.db.prepare('select count(*) as n from people_audit').get().n, before + 2, 'on and off are audited, the two lists and the statuses not');
    before += 2;
    assert.equal(v.db.prepare('select count(*) as n from people_audit').get().n, before, 'neither is audited');
    // Without ZIGDASH_ADMIN: only people commands need it.
    const again = await cliAsync('homes', 'install', A.id);
    assert.equal(again.status, 0, again.stderr);
    assert.equal(again.stdout, `Home ${A.id}: already installed\n`);
    // What the monitor relies on: a failure exits non-zero with nothing on stdout.
    const away = await cliAt(path.join(dir, 'none.sock'), 'homes', 'status', '--json');
    assert.notEqual(away.status, 0);
    assert.equal(away.stdout, '');
    assert.match(away.stderr, /could not reach the verifier/);
  });

  await t.test('deleting a Home removes its row; a later message stores nothing', async () => {
    assert.ok(rowOf(A.id));
    assert.deepEqual(await run('homes delete', { home: A.id }), { home: A.id, outcome: 'deleted' });
    assert.equal(rowOf(A.id), undefined);
    assert.equal(v.presence.isInstalled(A.id), false);
    assert.equal(await stateOf(A.id), undefined);
    await assert.rejects(run('homes install', { home: A.id }), /that Home was deleted/);
    assert.equal(rowOf(A.id), undefined);
  });

  await t.test('install racing a deletion leaves no row, in either order', async () => {
    const F = await newHome(), G = await newHome();
    await F.say('online');
    await G.say('online');
    const first = await Promise.all([v.command({ op: 'homes install', args: { home: F.id }, by: 'x' }), v.command({ op: 'homes delete', args: { home: F.id }, by: 'x' })]);
    assert.deepEqual(first.map(([code]) => code), [200, 200]);
    assert.equal(first[1][1].result.outcome, 'deleted');
    const second = await Promise.all([v.command({ op: 'homes delete', args: { home: G.id }, by: 'x' }), v.command({ op: 'homes install', args: { home: G.id }, by: 'x' })]);
    assert.equal(second[0][1].result.outcome, 'deleted');
    assert.deepEqual(second[1], [400, { error: 'that Home was deleted' }]);
    for (const h of [F, G]) {
      assert.equal(rowOf(h.id), undefined);
      assert.equal(v.presence.isInstalled(h.id), false);
    }
    assert.deepEqual((await status()).homes.map((h) => h.home), [C.id, D.id, E.id].sort());
  });

  await t.test('after a restart: changed_at kept; homes status sweeps by itself when the 60 s have passed and the timer has not fired', async () => {
    const H = await newHome();
    await H.say('online');
    await run('homes install', { home: H.id });
    const before = await status();
    assert.equal(before.homes.find((h) => h.home === H.id).state, 'online');
    await v.stop();
    live.delete(v);
    await H.say(''); // H's retained message goes while the verifier is down
    // The real 60 s this time, and a clock the test moves.
    let skew = 0;
    v = createVerifier(env, { now: () => Date.now() + skew, log: (...a) => logged.push(a.join(' ')) });
    live.add(v);
    httpPort = await v.start();
    await untilConnected();
    await sleep(300);
    assert.deepEqual((await status()).homes, before.homes, 'a restart moves no changed_at; H not swept yet');
    skew = SWEEP_MS - 2000;
    assert.equal((await stateOf(H.id)).state, 'online', 'not before the 60 s');
    skew = SWEEP_MS + 1000;
    const after = await status();
    assert.deepEqual(after.homes.find((h) => h.home === H.id), { home: H.id, state: null, changed_at: null, people: true });
    assert.deepEqual(after.homes.filter((h) => h.home !== H.id), before.homes.filter((h) => h.home !== H.id), 'the Homes seen are kept');
    assert.equal(rowOf(H.id).state, null);
  });
});
