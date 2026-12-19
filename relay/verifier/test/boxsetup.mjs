// What the tests of gates with no hub share: a real Mosquitto with dynamic security, started here on a free local port (the tests
// skip when it isn't installed), also for boxlink.test.mjs; and for boxhomes.test.mjs, boxadmin.test.mjs and ../../shelly/test/whole.mjs
// the verifier on it, with a clock the test moves, and each box an MQTT client of the test's that answers as the Shelly's program
// does. The verifier's dynamic-security commands go through the test's own admin login, so that they can be read, and so that the
// broker can be stopped in the middle of one.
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
import { fakeEmail, fakeSms } from '../signin.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
/** A free port below those that the system gives out by itself, so it's still free when the broker comes back after a stop. */
export const freePort = async () => {
  for (;;) {
    const port = crypto.randomInt(20000, 32000);
    if (await new Promise((r) => { const s = net.createServer().once('error', () => r(false)).listen(port, '127.0.0.1', () => s.close(() => r(true))); })) return port;
  }
};
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
export const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export const until = async (what, f, ms = 8000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (await f()) return; assert.fail(`waited ${ms} ms for: ${what}`); };
export const b64 = (buf) => Buffer.from(buf).toString('base64url');
const SPKI = Buffer.from('302a300506032b6570032100', 'hex');
const pubKey = (raw) => crypto.createPublicKey({ key: Buffer.concat([SPKI, Buffer.from(raw, 'base64url')]), format: 'der', type: 'spki' });
export function keyPair() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}
export const signMsg = (privateKey, msg) => { const m = Buffer.from(JSON.stringify(msg)); return JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, privateKey)) }); };
export const openMsg = (pub, payload) => {
  try {
    const env = JSON.parse(payload.toString()), m = Buffer.from(env.m, 'base64url');
    return crypto.verify(null, m, pubKey(pub), Buffer.from(env.s, 'base64url')) ? JSON.parse(m.toString()) : null;
  } catch { return null; }
};

/** The broker, and its dynamic-security commands over a login of the test's own. */
export async function broker(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-boxhomes-')), port = await freePort(), password = crypto.randomBytes(12).toString('hex'), conf = path.join(dir, 'mosquitto.conf');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', password]).status, 0);
  fs.writeFileSync(conf, `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const b = { dir, port, password, url: `mqtt://127.0.0.1:${port}` };
  let run = null;
  const gone = () => !run || run.exitCode !== null || run.signalCode !== null;
  b.start = async () => {
    run = spawn('mosquitto', ['-c', conf], { stdio: 'ignore' });
    await until('the broker', () => {
      assert.ok(!gone(), 'the broker stopped at once: is its port taken?');
      return new Promise((r) => { const s = net.connect(port, '127.0.0.1', () => { s.destroy(); r(true); }); s.on('error', () => r(false)); });
    });
  };
  b.stop = () => new Promise((r) => { if (gone()) return r(); run.once('exit', r); run.kill(); }); // one that has gone by itself says so no more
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
  /** As server.mjs sends them: what is there already, or isn't there any more, is done. */
  b.settle = async (commands) => { const bad = (await b.control(commands)).filter((r) => r.error && !/already exists|not found/i.test(r.error)); if (bad.length) throw new Error(bad[0].error); };
  t.after(async () => { for (const c of clients) c.end(true); await b.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
  return b;
}

/**
 * The broker and the verifier on it, up and with the boxes' line connected, and what the tests do with them. Its fields change as
 * the test goes: [v] after a restart, [trap] (it may stop the broker before a command goes), and the clock: [offset] from the real
 * one, or [stand] where it stands still.
 */
export async function boxServer(t) {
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
  const x = { b, env, told, sent: [], trap: null, offset: 0, stand: null, sms: fakeSms(), email: fakeEmail(), logged: [], v: null, httpPort: 0, shellies: [] };
  x.clock = () => x.stand ?? Date.now() + x.offset;
  x.advance = (ms) => { if (x.stand !== null) x.stand += ms; else x.offset += ms; };
  // Every command the verifier sends the broker.
  const control = async (commands) => { x.sent.push(...commands); if (x.trap) await x.trap(commands); return b.control(commands); };
  x.hooks = { now: x.clock, sms: x.sms, email: x.email, control, svcPingMs: 0, svcAnswerMs: 600, healthDownMs: 800, boxRetryMs: 100, log: (...a) => x.logged.push(a.join(' ')) };
  x.start = async () => {
    x.v = createVerifier(env, x.hooks);
    x.httpPort = await x.v.start();
    await x.v.svc.ready();
  };
  /** The verifier stopped and started again on the same database. */
  x.restart = async () => { await x.v.stop(); await x.start(); };
  await x.start();
  t.after(() => x.v.stop());
  await until('the boxes\' line', () => x.v.boxLink.isUp());

  x.api = async (method, p, { headers = {}, body } = {}) => {
    const res = await fetch(`http://127.0.0.1:${x.httpPort}${p}`, { method, headers: { 'Content-Type': 'application/json', ...headers }, body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  /** A request signed by [who]'s device key, in the verifier's clock or at the phone's [time] (in seconds). */
  x.as = (who, method, p, body, { time = Math.floor(x.clock() / 1000) } = {}) => {
    const raw = body === undefined ? '' : JSON.stringify(body), n = b64(crypto.randomBytes(12));
    time = String(time);
    const sig = crypto.sign(null, Buffer.from(signedText(method, p, time, n, Buffer.from(raw))), who.key.privateKey);
    return x.api(method, p, { body, headers: { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': b64(sig) } });
  };
  x.signUp = (contact) => {
    const person = x.v.people.createPerson({ name: 'Gilad', ...contact });
    const key = keyPair(), phone = x.v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    x.v.people.approvePhone(phone.id);
    x.v.people.createSession(phone.id);
    return { person, phone, key };
  };
  /** A command as cli.mjs sends it over the admin socket: [status, answer]. */
  x.command = (op, args) => x.v.command({ op, args, by: 'installer' });
  x.boxHomes = () => x.v.db.prepare("select id from homes where kind = 'box'").all().map((h) => h.id);
  x.boxOf = (id) => x.v.boxLink.boxes.list().find((r) => r.id === id);
  x.homeOf = async (who, home) => (await x.as(who, 'GET', '/v1/people/home')).body.homes.find((h) => h.home === home);
  let ids = 0;
  x.press = (who, home, gate = 'gate', id = `tap-${++ids}`, o = {}) => x.as(who, 'POST', '/v1/people/press', { home, gate, id }, o);

  /** A Shelly for [made] (boxes add's install): it answers asks and presses unless [hold] says 'ask' or 'done'. */
  x.shelly = async ({ id, server: { user, pass } }) => {
    const c = await b.connect(user, pass, { will: { topic: `zg/${id}/online`, payload: 'false', retain: true, qos: 0 } });
    assert.ok(!c.error, c.error);
    Object.assign(c, { id, pressed: [], sensor: 'closed', hold: null, fw: '1.0' }); // [fw]: the same in each status, so no alert of a new one
    c.say = (what, m) => c.publishAsync(`zg/${id}/up/${what}`, JSON.stringify(m));
    c.alive = (m = {}) => c.say('alive', { starts: 1, from: 900, fw: c.fw, sensor: 'closed', bad: [], stored: true, guard: true, list: [], ...m });
    c.downs = () => c.got.filter(([topic]) => /\/down\/(ask|press)$/.test(topic)).length;
    c.on('message', (topic, m) => {
      let msg; try { msg = JSON.parse(m); } catch { return; }
      if (topic.endsWith('/down/ask')) { c.ask = msg.n; if (c.hold !== 'ask') c.say('pass', { n: msg.n, pass: '5-1', sensor: c.sensor }); }
      if (topic.endsWith('/down/press')) { c.pressed.push(msg.n); if (c.hold !== 'done') c.say('done', { n: msg.n, ok: true }); }
    });
    await c.subscribeAsync(`zg/${id}/down/#`);
    await c.publishAsync(`zg/${id}/online`, 'true', { retain: true });
    await c.alive();
    await until('the box heard', () => x.boxOf(id)?.on);
    x.shellies.push(c);
    return c;
  };
  /** Each Shelly's status again, so none is old after the clock moved. */
  x.fresh = async () => { for (const c of x.shellies) if (c.connected) await c.alive({ sensor: c.status ?? 'closed' }); await sleep(60); };
  return x;
}
