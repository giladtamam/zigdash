// Gates with no hub in the live server (boxhomes.mjs), on a real Mosquitto with dynamic security, started here on a free local port
// (skipped when mosquitto isn't installed). Each box is an MQTT client of the test's that answers as the Shelly's program does, as in
// boxlink.test.mjs; a hub's Home beside them has a fake Engine, as in press.test.mjs. The verifier's dynamic-security commands go
// through this test's own admin login, so that they can be read, and so that the broker can be stopped in the middle of one.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import mqtt from 'mqtt';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeSms } from '../signin.mjs';
import { commandOf, format } from '../cli.mjs';
import { brokerHost } from '../boxhomes.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (what, f, ms = 8000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (await f()) return; assert.fail(`waited ${ms} ms for: ${what}`); };
const b64 = (buf) => Buffer.from(buf).toString('base64url');
const SPKI = Buffer.from('302a300506032b6570032100', 'hex');
const pubKey = (raw) => crypto.createPublicKey({ key: Buffer.concat([SPKI, Buffer.from(raw, 'base64url')]), format: 'der', type: 'spki' });
function keyPair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}
const signMsg = (privateKey, msg) => { const m = Buffer.from(JSON.stringify(msg)); return JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, privateKey)) }); };
const openMsg = (pub, payload) => {
  try {
    const env = JSON.parse(payload.toString()), m = Buffer.from(env.m, 'base64url');
    return crypto.verify(null, m, pubKey(pub), Buffer.from(env.s, 'base64url')) ? JSON.parse(m.toString()) : null;
  } catch { return null; }
};

/** The broker, and its dynamic-security commands over a login of the test's own. */
async function broker(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-boxhomes-')), port = await freePort(), password = crypto.randomBytes(12).toString('hex'), conf = path.join(dir, 'mosquitto.conf');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', password]).status, 0);
  fs.writeFileSync(conf, `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const b = { dir, port, password, url: `mqtt://127.0.0.1:${port}`, run: null };
  b.start = async () => { b.run = spawn('mosquitto', ['-c', conf], { stdio: 'ignore' }); await until('the broker', () => new Promise((r) => { const s = net.connect(port, '127.0.0.1', () => { s.destroy(); r(true); }); s.on('error', () => r(false)); })); };
  b.stop = () => new Promise((r) => { b.run.once('exit', r); b.run.kill(); });
  const clients = [];
  b.connect = (username, pass, o = {}) => new Promise((resolve) => {
    const c = mqtt.connect(b.url, { username, password: pass, clientId: `${username}-${clients.length}`, protocolVersion: 4, reconnectPeriod: 0, ...o });
    clients.push(c);
    c.got = [];
    c.on('message', (topic, m, packet) => c.got.push([topic, m.toString(), packet.retain]));
    c.once('connect', () => resolve(c));
    c.once('error', (e) => { c.end(true); resolve({ error: e.code ?? e.message }); });
  });
  await b.start();
  let admin = null; // connected again after a restart of the broker
  b.control = async (commands) => {
    if (!commands.length) return [];
    if (!admin?.connected) { admin = await b.connect('admin', password, { protocolVersion: 5 }); if (admin.error) throw new Error('no broker'); await admin.subscribeAsync('$CONTROL/dynamic-security/v1/response'); }
    const tag = crypto.randomBytes(6).toString('hex'), got = [];
    return new Promise((resolve, reject) => {
      const on = (_, p) => { got.push(...JSON.parse(p.toString()).responses.filter((r) => r.correlationData?.startsWith(tag))); if (got.length === commands.length) { clearTimeout(late); admin.off('message', on); resolve(got); } };
      const late = setTimeout(() => { admin.off('message', on); reject(new Error('no answer')); }, 3000);
      admin.on('message', on);
      admin.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: commands.map((c, i) => ({ ...c, correlationData: `${tag}-${i}` })) }));
    });
  };
  t.after(async () => { for (const c of clients) c.end(true); if (b.run.exitCode === null) await b.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
  return b;
}

test('gates with no hub in the live server: added, used beside a hub, shut doors, deleted both ways', { skip }, async (t) => {
  const b = await broker(t);
  // The chat service's internal listener: what it is told.
  const told = [];
  const chat = http.createServer((req, res) => { let raw = ''; req.on('data', (c) => { raw += c; }); req.on('end', () => { told.push([req.url, JSON.parse(raw).home_id]); res.end('{}'); }); });
  await new Promise((r) => chat.listen(0, '127.0.0.1', r));
  t.after(() => chat.close());
  const keyFile = path.join(b.dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('base64'), { mode: 0o600 });
  const passFile = path.join(b.dir, 'pass-secret');
  fs.writeFileSync(passFile, 'pass-secret');
  const env = {
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '0', MQTT_URL: b.url, ADMIN_USER: 'admin', ADMIN_PASSWORD: b.password, HUB_URL: 'mqtts://relay.example:8883',
    PHONE_URL: b.url, DB: path.join(b.dir, 'verifier.db'), PEOPLE_KEY_FILE: keyFile, PEOPLE_CONTACTS: 'email,sms', SWEEP_MS: '0',
    PASS_SECRET_FILE: passFile, CHAT_ACL_SECRET: 'acl-secret', CHAT_TICKET_SECRET: 'ticket-secret', CHAT_INTERNAL_URL: `http://127.0.0.1:${chat.address().port}`,
  };
  // Every command the verifier sends the broker; [trap] may stop the broker before one goes.
  const sent = [];
  let trap = null;
  const control = async (commands) => { sent.push(...commands); if (trap) await trap(commands); return b.control(commands); };
  let offset = 0, stand = null; // [stand]: the clock stands still there
  const clock = () => stand ?? Date.now() + offset;
  const advance = (ms) => { if (stand !== null) stand += ms; else offset += ms; };
  const sms = fakeSms(), logged = [];
  const hooks = { now: clock, sms, control, svcPingMs: 0, svcAnswerMs: 600, healthDownMs: 800, boxRetryMs: 100, log: (...a) => logged.push(a.join(' ')) };
  let v = createVerifier(env, hooks);
  let httpPort = await v.start();
  t.after(() => v.stop());
  await v.svc.ready();
  await until('the boxes\' line', () => v.boxLink.isUp());

  const api = async (method, p, { headers = {}, body } = {}) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${p}`, { method, headers: { 'Content-Type': 'application/json', ...headers }, body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  /** A request signed by [who]'s device key, in the verifier's clock or at the phone's [time] (in seconds). */
  const as = (who, method, p, body, { time = Math.floor(clock() / 1000) } = {}) => {
    const raw = body === undefined ? '' : JSON.stringify(body), n = b64(crypto.randomBytes(12));
    time = String(time);
    const sig = crypto.sign(null, Buffer.from(signedText(method, p, time, n, Buffer.from(raw))), who.key.privateKey);
    return api(method, p, { body, headers: { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig) } });
  };
  const signUp = (contact) => {
    const person = v.people.createPerson({ name: 'Gilad', ...contact });
    const key = keyPair(), phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    v.people.approvePhone(phone.id);
    v.people.createSession(phone.id);
    return { person, phone, key };
  };
  const command = (op, args) => v.command({ op, args, by: 'installer' });
  const boxHomes = () => v.db.prepare("select id from homes where kind = 'box'").all().map((h) => h.id);
  const boxOf = (id) => v.boxLink.boxes.list().find((x) => x.id === id);
  const homeOf = async (who, home) => (await as(who, 'GET', '/v1/people/home')).body.homes.find((h) => h.home === home);
  let ids = 0;
  const press = (who, home, gate = 'gate', id = `tap-${++ids}`, o = {}) => as(who, 'POST', '/v1/people/press', { home, gate, id }, o);

  /** A Shelly for [made] (boxes add's install): it answers asks and presses unless [hold] says 'ask' or 'done'. */
  const shellies = [];
  async function shelly({ id, server: { user, pass } }) {
    const c = await b.connect(user, pass, { will: { topic: `zg/${id}/online`, payload: 'false', retain: true, qos: 0 } });
    assert.ok(!c.error, c.error);
    Object.assign(c, { id, pressed: [], sensor: 'closed', hold: null });
    c.say = (what, m) => c.publishAsync(`zg/${id}/up/${what}`, JSON.stringify(m));
    c.alive = (m = {}) => c.say('alive', { starts: 1, from: 900, sensor: 'closed', bad: [], stored: true, guard: true, list: [], ...m });
    c.downs = () => c.got.filter(([topic]) => /\/down\/(ask|press)$/.test(topic)).length;
    c.on('message', (topic, m) => {
      let x; try { x = JSON.parse(m); } catch { return; }
      if (topic.endsWith('/down/ask')) { c.ask = x.n; if (c.hold !== 'ask') c.say('pass', { n: x.n, pass: '5-1', sensor: c.sensor }); }
      if (topic.endsWith('/down/press')) { c.pressed.push(x.n); if (c.hold !== 'done') c.say('done', { n: x.n, ok: true }); }
    });
    await c.subscribeAsync(`zg/${id}/down/#`);
    await c.publishAsync(`zg/${id}/online`, 'true', { retain: true });
    await c.alive();
    await until('the box heard', () => boxOf(id)?.on);
    shellies.push(c);
    return c;
  }
  /** Each Shelly's status again, so none is old after the clock moved. */
  const fresh = async () => { for (const c of shellies) if (c.connected) await c.alive({ sensor: c.status ?? 'closed' }); await sleep(60); };

  const owner = signUp({ email: 'owner@example.com' });
  const owner2 = signUp({ phoneNumber: '+972500000031' });
  const stranger = signUp({ phoneNumber: '+972500000039' });
  let one, two, three, four, c1, c2, c3, member, hubHome;
  let hubSays = { ok: true }; // the Engine's answer to a press

  await t.test('cli.mjs: boxes add as it is sent', () => {
    assert.deepEqual(commandOf(['boxes', 'add', 'a@example.com', 'f'.repeat(16), '--name', 'Gate', '--step', '--sensor', 'wired', '--button']),
      { op: 'boxes add', args: { who: 'a@example.com', phone: 'f'.repeat(16), name: 'Gate', step: true, sensor: 'wired', button: true } });
    assert.deepEqual(commandOf(['boxes', 'add', 'a@example.com', 'f'.repeat(16), '--name=Gate']).args, { who: 'a@example.com', phone: 'f'.repeat(16), name: 'Gate', step: false, sensor: null, button: false });
    // A mistake in typing it is refused: it would record the gate wrongly without a word.
    const good = ['boxes', 'add', 'a@example.com', 'f'.repeat(16), '--name', 'Gate'];
    for (const argv of [good.toSpliced(3, 1), good.slice(0, 4), ...['--steps', '--step=yes', '--button=no', '--sensor', 'wired', '--json'].map((x) => [...good, x])]) {
      assert.throws(() => commandOf(argv), /usage/, argv.join(' '));
    }
  });

  await t.test('adding: the answer, what is printed once, the audit row; what is refused leaves no Home', async () => {
    const [status, r] = await command('boxes add', { who: 'owner@example.com', phone: owner.phone.id, name: ' Parking gate ', sensor: 'wired', button: true });
    assert.equal(status, 200, JSON.stringify(r));
    one = r.result;
    assert.match(one.home, /^[0-9a-f]{16}$/);
    const { pass } = one.install.server;
    assert.ok(pass.length >= 32);
    assert.deepEqual(one, {
      home: one.home, name: 'Parking gate', owner: owner.person.id, phone: owner.phone.id, step: false, sensor: 'wired', button: true, people: true,
      install: { id: one.home, step: false, server: { host: 'relay.example:8883', user: `box-${one.home}`, pass } },
    });
    const printed = format('boxes add', one);
    assert.ok(printed.includes(JSON.stringify(one.install, null, 2)) && /Shown once/.test(printed) && !/can't open/.test(printed), printed);
    assert.ok(printed.includes('Its contact only opens it; sensor: wired; button at the gate: yes.'), printed);
    assert.equal(brokerHost('mqtts://relay.example'), 'relay.example:8883', 'a HUB_URL with no port');
    assert.deepEqual({ ...v.db.prepare('select kind, token_hash from homes where id = ?').get(one.home) }, { kind: 'box', token_hash: null });
    assert.equal(v.people.homeName(one.home), 'Parking gate');
    assert.equal(v.people.membership(owner.person.id, one.home).role, 'owner');
    assert.equal(v.people.phoneIn(v.people.phone(owner.phone.id), one.home), 'approved');
    // The password is kept nowhere: not in any table, not in the log; the email only masked in the audit row.
    for (const { name } of v.db.prepare("select name from sqlite_master where type = 'table'").all()) {
      assert.ok(!JSON.stringify(v.db.prepare(`select * from ${name}`).all()).includes(pass), name);
    }
    assert.ok(!logged.join('\n').includes(pass));
    const audit = v.db.prepare("select * from people_audit where op = 'boxes add'").all();
    assert.equal(audit.length, 1);
    assert.equal(audit[0].outcome, 'ok');
    assert.ok(!audit[0].args.includes('owner@example.com') && /o\*+@/.test(audit[0].args), audit[0].args);

    const revoked = signUp({ phoneNumber: '+972500000032' });
    const spare = v.people.addPhone(revoked.person.id, { publicKey: keyPair().publicKey, model: 'Old' });
    v.people.revokePhone(spare.id);
    const homes = boxHomes().length, made = v.boxLink.boxes.list().length;
    for (const [args, error] of [
      [{ who: 'nobody@example.com', phone: owner.phone.id, name: 'X' }, /no such person/],
      [{ who: 'owner@example.com', phone: stranger.phone.id, name: 'X' }, /not one of theirs/],
      [{ who: revoked.person.id, phone: spare.id, name: 'X' }, /revoked/],
      [{ who: 'owner@example.com', phone: owner.phone.id, name: '  ' }, /name/],
      [{ who: 'owner@example.com', phone: owner.phone.id, name: 'x'.repeat(41) }, /name/],
      [{ who: 'owner@example.com', phone: owner.phone.id, name: 'X', sensor: 'radio' }, /sensor/],
    ]) {
      const [s, e] = await command('boxes add', args);
      assert.equal(s, 400);
      assert.match(e.error, error);
    }
    assert.equal(boxHomes().length, homes);
    assert.equal(v.boxLink.boxes.list().length, made, 'nothing was made');

    // The phone is revoked while the box's own login is being made: no Home, and the box and its login go at once.
    const late = signUp({ phoneNumber: '+972500000034' });
    let login = null;
    trap = async (commands) => {
      login = commands.find((c) => c.command === 'createClient' && c.username?.startsWith('box-'))?.username ?? null;
      if (login) { trap = null; v.people.revokePhone(late.phone.id); }
    };
    assert.deepEqual(await command('boxes add', { who: late.person.id, phone: late.phone.id, name: 'Late' }), [400, { error: 'that phone is not one of theirs, or it is revoked' }]);
    assert.equal(boxHomes().length, homes);
    await until('dropped', () => v.boxLink.boxes.list().length === made);
    assert.ok((await b.control([{ command: 'getClient', username: login }]))[0].error, 'its login is gone');
  });

  await t.test('using it: the owner\'s list, offline before it is heard, its state, a press and its retry, an invited member', async () => {
    assert.deepEqual(await homeOf(owner, one.home), { home: one.home, name: 'Parking gate', role: 'owner', gates: [], offline: true });
    c1 = await shelly(one.install);
    assert.deepEqual(await homeOf(owner, one.home), { home: one.home, name: 'Parking gate', role: 'owner', gates: [{ key: 'gate', name: 'Parking gate' }] });
    const state = () => as(owner, 'GET', `/v1/people/state?home=${one.home}&gate=gate`);
    assert.deepEqual((await state()).body, { state: 'closed' });
    for (const [sensor, want] of [['open', 'open'], [null, 'unknown'], ['closed', 'closed']]) {
      advance(11000);
      c1.status = sensor;
      await c1.alive({ sensor });
      await until('its status', () => boxOf(one.home).status.sensor === sensor);
      assert.deepEqual((await state()).body, { state: want });
    }

    assert.deepEqual(await press(owner, one.home, 'gate', 'tap-a'), { status: 200, body: { ok: true } });
    assert.equal(c1.pressed.length, 1);
    const row = v.press.logOf(one.home)[0];
    assert.deepEqual([row.gate, row.person, row.phone, row.why], ['gate', owner.person.id, owner.phone.id, 'ok']);
    advance(4000);
    assert.deepEqual(await press(owner, one.home, 'gate', 'tap-a'), { status: 200, body: { ok: true } }, 'the same id: the first answer');
    assert.equal(c1.pressed.length, 1, 'and no second press');

    // Invited by the owner, the member signs in with that number and joins.
    const r = await as(owner, 'POST', '/v1/people/invites', { home: one.home, name: 'Mom', number: '050-000-0033' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    const token = /\/i\/([A-Za-z0-9_-]{22})$/.exec(sms.sent.at(-1).text)[1];
    // Signed in by SMS as the app does: the invite is what lets this number sign in.
    const key = keyPair(), number = '+972500000033';
    assert.equal((await api('POST', '/v1/people/signin/start', { body: { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version } })).status, 200);
    const signed = await api('POST', '/v1/people/signin/verify', { body: { number, code: sms.lastCode(number), devicePub: key.publicKey } });
    assert.equal(signed.status, 200, JSON.stringify(signed.body));
    member = { person: { id: signed.body.person }, phone: { id: signed.body.phone }, key };
    assert.deepEqual(await as(member, 'POST', '/v1/people/invites/accept', { token }), { status: 200, body: { home: one.home, role: 'member' } });
    advance(4000);
    assert.deepEqual(await press(member, one.home), { status: 200, body: { ok: true } });
    assert.equal(c1.pressed.length, 2);
    assert.equal((await press(stranger, one.home)).status, 403);
    assert.equal(c1.pressed.length, 2);
  });

  await t.test('its own answers get through: busy, may_be_open; a step-by-step gate without a wired sensor is not for the app', async () => {
    advance(4000);
    await fresh();
    assert.deepEqual(await press(owner, one.home), { status: 200, body: { ok: true } });
    assert.deepEqual(await press(member, one.home), { status: 200, body: { why: 'busy' } }, 'a second person within 3 s');
    assert.equal(c1.pressed.length, 3);

    two = (await command('boxes add', { who: owner.person.id, phone: owner.phone.id, name: 'Garage', step: true, sensor: 'wired' }))[1].result;
    assert.equal(two.people, true);
    c2 = await shelly(two.install);
    c2.sensor = 'open';
    advance(4000);
    assert.deepEqual(await press(owner, two.home), { status: 200, body: { why: 'may_be_open' } });
    assert.deepEqual(c2.pressed, []);

    const [, r] = await command('boxes add', { who: owner.person.id, phone: owner.phone.id, name: 'Yard', step: true, sensor: 'bluetooth' });
    three = r.result;
    assert.equal(three.people, false);
    assert.match(format('boxes add', three), /opens, stops and closes it \(--step\); sensor: bluetooth; button at the gate: none\.\nThe app can't open it/);
    c3 = await shelly(three.install);
    assert.deepEqual(await homeOf(owner, three.home), { home: three.home, name: 'Yard', role: 'owner', gates: [] });
    advance(4000);
    assert.equal((await press(owner, three.home)).status, 403);
    assert.equal(c3.downs(), 0, 'nothing was asked of it');
  });

  await t.test('beside a hub: a Home on an Engine answers as before, and a press reaches only its own gate', async () => {
    const made = await api('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-H' } });
    assert.equal(made.status, 200);
    const home = made.body.homeId, servicePub = v.svc.makeServiceKey(home), engine = keyPair();
    assert.equal(v.svc.setEnginePub(home, engine.publicKey), true);
    assert.equal(v.people.claimOwner(owner.person.id, home), 'ok');
    const presses = [];
    const hub = await b.connect(made.body.hub.username, made.body.hub.password, { clientId: `engine-${home}`, protocolVersion: 5 });
    assert.ok(!hub.error, hub.error);
    hub.on('message', (_, payload) => { // as hub/src/people.js answers
      const msg = openMsg(servicePub, payload);
      const answer = msg?.t === 'ping' ? ['pong', { re: msg.n, hub: Date.now(), gates: [{ key: 'g1', name: 'Front gate', people: true }] }]
        : msg?.t === 'press' ? (presses.push(msg.b), ['result', { re: msg.n, id: msg.b.id, hub: Date.now(), ...hubSays }]) : null;
      if (answer) hub.publish(`homes/${home}/svc/s`, signMsg(engine.privateKey, { v: 1, t: answer[0], at: Date.now(), n: b64(crypto.randomBytes(16)), b: answer[1] }), { qos: 1 });
    });
    await hub.subscribeAsync(`homes/${home}/svc/c`, { qos: 1 });
    hubHome = home;
    advance(4000);
    await fresh();
    assert.deepEqual(await homeOf(owner, home), { home, role: 'owner', gates: [{ key: 'g1', name: 'Front gate' }] });
    assert.deepEqual((await homeOf(owner, one.home)).gates, [{ key: 'gate', name: 'Parking gate' }]);
    const boxed = shellies.map((c) => c.downs());
    assert.deepEqual(await press(owner, home, 'g1'), { status: 200, body: { ok: true } });
    assert.equal(presses.length, 1);
    assert.deepEqual(shellies.map((c) => c.downs()), boxed, 'no box was asked');
    advance(4000);
    assert.deepEqual(await press(owner, one.home), { status: 200, body: { ok: true } });
    assert.equal(presses.length, 1, 'the Engine wasn\'t');
    assert.equal(c1.pressed.length, 4);
    advance(4000);
    assert.deepEqual(await press(owner, one.home, 'g1'), { status: 403, body: { error: 'not a gate for people' } }, 'a hub\'s gate key is no gate of a box');
  });

  // ---------- no press comes late on a box (press.mjs) ----------
  let five, c5;
  const rowsOf = (home) => v.press.logOf(home);
  /** The phone's time [behind] ms behind the verifier's clock, which stands on a whole second. */
  const behindBy = (behind) => ({ time: (clock() - behind) / 1000 });

  await t.test('a box: a tap more than 5 s behind or 2 s ahead is late, kept nowhere, and the next tap opens', async () => {
    five = (await command('boxes add', { who: owner.person.id, phone: owner.phone.id, name: 'Side gate', button: true }))[1].result;
    c5 = await shelly(five.install);
    // The member, invited by the owner as to the first box, and signed in already.
    const r = await as(owner, 'POST', '/v1/people/invites', { home: five.home, name: 'Mom', number: '050-000-0033' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    const token = /\/i\/([A-Za-z0-9_-]{22})$/.exec(sms.sent.at(-1).text)[1];
    assert.deepEqual(await as(member, 'POST', '/v1/people/invites/accept', { token }), { status: 200, body: { home: five.home, role: 'member' } });

    stand = Math.ceil(clock() / 1000) * 1000 + 1000;
    const before = logged.length;
    for (const [behind, opens] of [[4000, true], [5000, true], [-2000, true], [6000, false], [-3000, false]]) {
      advance(4000);
      await fresh();
      const rows = rowsOf(five.home).length, downs = c5.downs();
      const got = await press(member, five.home, 'gate', undefined, behindBy(behind));
      if (opens) {
        assert.deepEqual(got, { status: 200, body: { ok: true } }, `${behind} ms behind`);
        const row = rowsOf(five.home)[0];
        assert.deepEqual([row.why, row.method, row.phone_off], ['ok', 'app', behind]);
        continue;
      }
      assert.deepEqual(got, { status: 200, body: { why: 'late' } }, `${behind} ms behind`);
      await sleep(100);
      assert.equal(c5.downs(), downs, 'the box was sent nothing');
      assert.equal(rowsOf(five.home).length, rows, 'no row');
      assert.deepEqual(await press(member, five.home), { status: 200, body: { ok: true } }, 'the next tap right after it');
    }
    const lines = logged.slice(before).filter((l) => l.startsWith('press:'));
    assert.deepEqual(lines, ['press: a box\'s tap 6000 ms behind our clock: late', 'press: a box\'s tap 3000 ms ahead of our clock: late']);
    assert.ok(!lines.join().includes(five.home) && !lines.join().includes(member.person.id));
  });

  await t.test('a box: the same tap again, 30 s later, gets the first answer and no second press, also after a restart\'s cache', async () => {
    advance(4000);
    await fresh();
    const first = await press(member, five.home, 'gate', 'again');
    assert.deepEqual(first, { status: 200, body: { ok: true } });
    const pressed = c5.pressed.length;
    advance(4000);
    assert.deepEqual(await press(member, five.home, 'gate', 'again', behindBy(30000)), first);
    v.press._forgetCache();
    assert.deepEqual(await press(member, five.home, 'gate', 'again', behindBy(30000)), first);
    assert.equal(c5.pressed.length, pressed);
  });

  await t.test('a box: held up between the two looks, a tap is late and nothing is sent', async () => {
    advance(4000);
    await fresh();
    const downs = c5.downs();
    // The row is written, and the clock jumps 2 s as a write that waited would make it (busy_timeout).
    v.db.function('zd_held_up', () => { advance(2000); return null; });
    v.db.exec('create temp trigger zd_held_up after insert on people_presses begin select zd_held_up(); end');
    let got;
    try { got = await press(member, five.home, 'gate', undefined, behindBy(4000)); } finally { v.db.exec('drop trigger zd_held_up'); }
    assert.deepEqual(got, { status: 200, body: { why: 'late' } });
    await sleep(100);
    assert.equal(c5.downs(), downs, 'the box was sent nothing');
    const row = rowsOf(five.home)[0];
    assert.deepEqual([row.why, row.person, row.phone_off], ['late', member.person.id, 4000]);
  });

  await t.test('a box: no longer allowed while the Shelly is asked, nothing is pressed', async () => {
    const sessionOf = (who) => v.db.prepare('select id from people_sessions where phone = ? order by rowid desc limit 1').get(who.phone.id).id;
    for (const [n, gone, status, error] of [
      ['+972500000041', (w) => v.people.removeFromHome(w.person.id, five.home), 403, 'not a member'],
      ['+972500000042', (w) => v.people.revokeSession(sessionOf(w)), 401, 'revoked'],
      ['+972500000043', (w) => v.people.revokePhone(w.phone.id), 401, 'revoked'],
    ]) {
      const w = signUp({ phoneNumber: n });
      v.people.addToHome(w.person.id, five.home, 'member', 'Guest');
      advance(4000);
      await fresh();
      const asked = c5.ask, pressed = c5.pressed.length;
      c5.hold = 'ask';
      const under = press(w, five.home);
      await until('the Shelly asked', () => c5.ask !== asked);
      gone(w);
      c5.hold = null;
      await c5.say('pass', { n: c5.ask, pass: '5-1', sensor: 'closed' });
      assert.deepEqual(await under, { status, body: { error } }, error);
      await sleep(100);
      assert.equal(c5.pressed.length, pressed, 'no press was sent');
      const row = rowsOf(five.home)[0];
      assert.deepEqual([row.person, row.why], [w.person.id, error]);
    }
  });

  await t.test('beside it, a gate on a hub: a request 50 s old opens as before, and keeps no phone_off', async () => {
    advance(4000);
    await fresh();
    assert.deepEqual(await press(owner, hubHome, 'g1', undefined, behindBy(50000)), { status: 200, body: { ok: true } });
    const row = rowsOf(hubHome)[0];
    assert.deepEqual([row.why, row.phone_off], ['ok', null]);
  });

  await t.test('a hub can\'t answer in the server\'s own words: nobody is signed out by one, nor by the same tap after a restart', async () => {
    for (const [i, says] of [{ gone: 'revoked' }, { gone: false }, { why: 'revoked' }, { why: 'not a member' }, { why: 'ok' }].entries()) {
      advance(4000);
      await fresh();
      hubSays = says;
      for (let k = 0; k < 2; k++) {
        assert.deepEqual(await press(owner, hubHome, 'g1', `says-${i}`), { status: 200, body: { why: 'refused' } }, `${JSON.stringify(says)}, time ${k + 1}`);
        v.press._forgetCache();
      }
      assert.equal(rowsOf(hubHome)[0].why, 'refused');
    }
    hubSays = { ok: true };
  });

  await t.test('the clock moves again from where it stood', () => {
    if (stand !== null) offset = stand - Date.now();
    stand = null;
  });

  await t.test('shut doors: the Home routes, the chat service\'s, a one-time link, a hub to install', async () => {
    const basic = { authorization: `Basic ${Buffer.from(`phone-${one.home}-0:x`).toString('base64')}` };
    for (const [method, p] of [['GET', ''], ['GET', '/phones'], ['POST', '/phones'], ['POST', '/hub'], ['POST', '/chat-ticket'], ['POST', '/upgrade']]) {
      for (const headers of [{}, basic]) assert.equal((await api(method, `/v1/homes/${one.home}${p}`, { headers, body: method === 'POST' ? { purchaseToken: 'test-pro-x' } : undefined })).status, 401, `${method} ${p}`);
    }
    assert.equal(v.entitled(one.home), false);
    const internal = (method, p, body) => fetch(`http://127.0.0.1:${v.internalPort()}${p}`, { method, headers: { 'X-Chat-Acl-Secret': 'acl-secret' }, body: body && JSON.stringify(body) }).then(async (r) => ({ status: r.status, body: await r.json() }));
    assert.deepEqual(await internal('GET', `/v1/internal/home/${one.home}`), { status: 200, body: { entitled: false, ended_at: null } });
    const topic = () => `homes/${one.home}/x/${crypto.randomBytes(12).toString('hex')}`;
    assert.deepEqual(await internal('POST', '/v1/internal/chat-acl', { home_id: one.home, op: 'add', request_topic: topic(), answer_topic: topic() }), { status: 402, body: { error: 'pass_ended' } });
    // None for a box yet: its page can't tell when its button was pressed.
    assert.deepEqual(await as(owner, 'POST', '/v1/people/links', { home: one.home, gate: 'gate', label: 'Courier', days: 1, presses: 1 }), { status: 403, body: { error: 'not a gate for people' } });
    assert.equal(v.db.prepare('select count(*) as n from people_links where home = ?').get(one.home).n, 0);
    for (const op of ['homes install', 'passes reissue']) assert.match((await command(op, { home: one.home }))[1].error, /no hub/, op);
    assert.ok(!sent.some((c) => JSON.stringify(c).includes(`home-${one.home}`)), 'no role home-<id> was ever asked for');
  });

  await t.test('deleting by homes delete: nothing reaches the box afterwards, a press under way ends, its login and kept online go', async () => {
    const sees = await (async () => { await b.control([{ command: 'createRole', rolename: 'sees', acls: ['subscribePattern', 'publishClientReceive'].map((acltype) => ({ acltype, topic: 'zg/#', priority: 1, allow: true })) }, { command: 'createClient', username: 'sees', password: 'x', roles: [{ rolename: 'sees' }] }]); return b.connect('sees', 'x'); })();
    await sees.subscribeAsync('zg/+/online');
    await until('the kept online', () => sees.got.some(([topic, m, kept]) => topic === `zg/${one.home}/online` && m === 'true' && kept));
    // A press under way: the Shelly took it and hasn't said it's done.
    advance(4000);
    await fresh();
    c1.hold = 'done';
    const under = press(member, one.home);
    await until('the press out', () => c1.pressed.length === 5);
    const downs = c1.downs();
    const [status, r] = await command('homes delete', { home: one.home });
    assert.deepEqual([status, r], [200, { ok: true, result: { home: one.home, outcome: 'deleted' } }]);
    assert.notEqual(boxOf(one.home)?.ended ?? 'gone', null, 'ended at once');
    assert.deepEqual((await under).body, { why: 'not_pressed' });
    await c1.say('done', { n: c1.pressed.at(-1), ok: true });
    assert.equal(v.press.logOf(one.home).length, 0, 'its press log went with it');
    await until('dropped', () => !boxOf(one.home));
    await until('out', () => !c1.connected);
    assert.equal(c1.downs(), downs, 'nothing more reached it');
    assert.equal(c1.pressed.length, 5, 'no second closing');
    assert.ok((await b.connect(one.install.server.user, one.install.server.pass)).error, 'its login is refused');
    const fresh2 = await b.connect('sees', 'x', { clientId: 'sees-again' });
    await fresh2.subscribeAsync('zg/+/online');
    await sleep(150);
    assert.ok(!fresh2.got.some(([topic]) => topic === `zg/${one.home}/online`), 'its kept online is gone');
    assert.equal(await homeOf(owner, one.home), undefined);
    assert.equal(await homeOf(member, one.home), undefined);
    assert.equal((await press(member, one.home)).status, 403);
    assert.deepEqual((await command('homes delete', { home: one.home }))[1].result, { home: one.home, outcome: 'already deleted' });
    assert.notEqual(v.db.prepare('select notified_at from tombstones where home = ?').get(one.home).notified_at, null);
    assert.deepEqual(told, [], 'the chat service isn\'t told');
  });

  await t.test('deleting with the owner\'s account: the Home goes too; a deletion that rolls back leaves the box as it was', async () => {
    four = (await command('boxes add', { who: '+972500000031', phone: owner2.phone.id, name: 'Back door' }))[1].result;
    const c4 = await shelly(four.install);
    let fail = true;
    v.people.onDelete(() => { if (fail) { fail = false; throw new Error('the disk is full'); } });
    const [s, e] = await command('people delete', { who: owner2.person.id });
    assert.deepEqual([s, e], [400, { error: 'the disk is full' }]);
    assert.equal(boxOf(four.home).ended, null, 'the box as it was, in memory too');
    assert.deepEqual(boxHomes().filter((h) => h === four.home), [four.home]);
    const downs = c4.downs();
    assert.equal(v.people.deletePerson(owner2.person.id), 'deleted');
    assert.notEqual(boxOf(four.home).ended, null, 'ended right after the commit, before anything is awaited');
    assert.equal(v.db.prepare('select 1 from homes where id = ?').get(four.home), undefined);
    assert.notEqual(v.db.prepare('select notified_at from tombstones where home = ?').get(four.home).notified_at, null);
    await until('dropped', () => !boxOf(four.home));
    await until('out', () => !c4.connected);
    assert.equal(c4.downs(), downs, 'nothing more reached it');
    assert.ok((await b.connect(four.install.server.user, four.install.server.pass)).error);
    const sees = await b.connect('sees', 'x', { clientId: 'sees-four' });
    await sees.subscribeAsync('zg/+/online');
    await sleep(150);
    assert.ok(!sees.got.some(([topic]) => topic === `zg/${four.home}/online`), 'its kept online is gone');
    assert.deepEqual((await command('homes delete', { home: four.home }))[1].result.outcome, 'already deleted');
    assert.deepEqual(told, []);
  });

  await t.test('the broker away: health, adding refused, deleted at once and dropped later, gone in the middle of an add', async () => {
    assert.equal(v.ops['health check']().mqtt.boxes, true);
    await b.stop();
    await until('the line down', () => !v.boxLink.isUp());
    let homes = boxHomes();
    const [s, e] = await command('boxes add', { who: owner.person.id, phone: owner.phone.id, name: 'Late' });
    assert.deepEqual([s, e], [400, { error: 'the broker can\'t be reached: nothing was made' }]);
    assert.deepEqual(boxHomes(), homes);
    await until('health: boxes down', () => v.ops['health check']().mqtt.boxes === false, 3000);

    const at = Date.now();
    assert.deepEqual((await command('homes delete', { home: two.home }))[1].result, { home: two.home, outcome: 'deleted' });
    assert.ok(Date.now() - at < 1000, 'at once');
    assert.notEqual(boxOf(two.home).ended, null);
    await until('the drop logged', () => logged.some((l) => l.startsWith(`boxes: ${two.home} not dropped yet`)), 5000);
    await b.start();
    await until('the line back', () => v.boxLink.isUp(), 15000);
    await v.boxLink.drop(two.home); // boxlink.mjs's hourly round, now (its retrying is boxlink.test.mjs's)
    assert.equal(boxOf(two.home), undefined);
    assert.ok((await b.connect(two.install.server.user, two.install.server.pass)).error);
    await until('health: boxes up', () => v.ops['health check']().mqtt.boxes === true);

    // Gone while the box's own login is being made.
    const before = v.boxLink.boxes.list().map((x) => x.id);
    homes = boxHomes();
    trap = async (commands) => { if (commands.some((c) => c.command === 'createClient' && c.username?.startsWith('box-'))) { trap = null; await b.stop(); } };
    const [s2, e2] = await command('boxes add', { who: owner.person.id, phone: owner.phone.id, name: 'Late' });
    assert.equal(s2, 400);
    assert.match(e2.error, /^the broker can't be reached \(.+\): nothing was made$/);
    assert.deepEqual(boxHomes(), homes, 'no Home');
    const left = v.boxLink.boxes.list().filter((x) => !before.includes(x.id));
    assert.equal(left.length, 1);
    assert.notEqual(left[0].ended, null, 'the box is ended');
    await b.start();
    await until('the line back', () => v.boxLink.isUp(), 15000);
  });

  await t.test('a restart: a box with no Home is ended, and no role is asked for a box\'s Home', async () => {
    const lost = await v.boxLink.add({ name: 'Lost' }); // the server stopped between the box and its Home
    assert.equal(boxOf(lost.id).ended, null);
    await v.stop();
    sent.length = 0;
    v = createVerifier(env, hooks);
    httpPort = await v.start();
    await v.svc.ready();
    assert.notEqual(boxOf(lost.id).ended, null);
    assert.equal(boxOf(three.home).ended, null, 'a box with its Home stays');
    assert.ok(sent.some((c) => c.command === 'getRole' && c.rolename === `home-${hubHome}`), 'the hub\'s Home role was looked at');
    assert.ok(!sent.some((c) => JSON.stringify(c).includes(`home-${three.home}`)), 'the box\'s wasn\'t');
    await until('the boxes\' line', () => v.boxLink.isUp());
    advance(4000);
    await fresh();
    assert.deepEqual(await homeOf(owner, three.home), { home: three.home, name: 'Yard', role: 'owner', gates: [] });
  });

  await t.test('the gate\'s own button: one row for one press, also when the status comes again and after a restart', async () => {
    const c = await shelly(five.install); // the broker was restarted: its Shelly comes again
    const buttons = () => v.db.prepare("select * from people_presses where home = ? and method = 'button'").all(five.home);
    const at = Math.floor(clock() / 1000) - 5;
    const status = async (list) => {
      advance(1000);
      const heard = boxOf(five.home).heard_at;
      await c.alive({ list });
      await until('the status', () => boxOf(five.home).heard_at !== heard);
    };
    await status([{ id: 'b-1', by: 'button', at, ms: 400 }]);
    assert.match(buttons()[0].id, /^[0-9a-f]{16}$/);
    assert.deepEqual(buttons().map(({ id, ...x }) => x), [{ home: five.home, gate: 'gate', person: null, phone: null, at: at * 1000, why: 'ok', method: 'button', client_id: null, phone_off: null }]);
    await status([{ id: 'b-1', by: 'button', at, ms: 400 }]);
    assert.equal(buttons().length, 1, 'the same status again');
    await v.stop();
    v = createVerifier(env, hooks);
    httpPort = await v.start();
    await v.svc.ready();
    await until('the boxes\' line', () => v.boxLink.isUp());
    await status([{ id: 'b-1', by: 'button', at, ms: 400 }, { id: 'b-2', by: 'button', at: at + 2, ms: 300 }]);
    assert.deepEqual(buttons().map((x) => x.at).sort((a, b) => a - b), [at * 1000, (at + 2) * 1000], 'after a restart: only the new one');
  });
});
