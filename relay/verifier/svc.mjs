// ZigGate people: the verifier's side of the signed channel to each Home's
// Engine (hub/src/people.js has the Engine's side; its header is the format).
//
//   homes/<id>/svc/c  down: press, ping, state?, notice  signed with the Home's service key
//   homes/<id>/svc/s  up:   pong, result, state           signed with the Engine's key
// Each is {m, s}: m = base64url of the JSON {v:1, t, at, n, b}, s = the Ed25519
// signature over m's bytes; `at` is this verifier's ms, `n` a fresh nonce.
// Never retained, QoS 1. An up message is taken only when the Home's stored
// enginePub signed it, its type answers the one sent, and b.re is a nonce
// this verifier sent and still waits for; anything else is dropped.
//
// Per Home, while People is on: an Ed25519 service pair (the private half
// AES-256-GCM encrypted with the key in PEOPLE_KEY_FILE, bound to the Home)
// and the Engine's public key. The relay client has its own login and
// dynamic-security role (zigdash-svc): it may publish homes/+/svc/c and read
// homes/+/svc/s, nothing else. Each Home role is denied publishing
// homes/<id>/svc/c (priority 10, above its allow at 5), so only this
// verifier can post there.
//
// Routes (server.mjs mounts them under /v1/people/), each signed by the
// Home's owner (people.mjs) and with the Home's relay phone login (Basic):
//   POST   /v1/people/service  {home} -> {servicePub}: a new service pair (the
//                              old one, and the Engine's key, dropped)
//   POST   /v1/people/engine   {home, enginePub} -> {home}; 409 people off
//   DELETE /v1/people/service  {home} -> {deleted}: People off here (keys dropped)
//   401 refused signature or not a phone of this home, 403 not the owner,
//   400 home missing | enginePub, 503 people key missing (no PEOPLE_KEY_FILE).
//
// PEOPLE_KEY_FILE holds 32 random bytes as hex or base64 (e.g. `openssl rand
// -base64 32`); without it the routes answer 503 and the relay client stays off.

import crypto from 'node:crypto';
import fs from 'node:fs';
import mqtt from 'mqtt';
import { devicePublicKey, readBody } from './people.mjs';

export const SVC_ROLE = 'zigdash-svc';
export const PING_MS = 5 * 60000;
const ANSWER_MS = 5000;
const UP_MAX_BYTES = 65536;
const HOME_RE = /^[0-9a-f]{16}$/;
const UP_TOPIC_RE = /^homes\/([0-9a-f]{16})\/svc\/s$/;
// What each down type waits for.
const ANSWERS = { ping: 'pong', 'state?': 'state', press: 'result' };

/** The ACL that keeps a Home's own logins (hub, full-home phones) off its svc/c. */
export const svcDeny = (home) => ({ acltype: 'publishClientSend', topic: `homes/${home}/svc/c`, priority: 10, allow: false });

/** The 32-byte key in [file] (hex or base64), or null when the file is missing or isn't one. */
export function readPeopleKey(file) {
  if (!file || !fs.existsSync(file)) return null;
  const text = fs.readFileSync(file, 'utf8').trim();
  const key = /^[0-9a-fA-F]{64}$/.test(text) ? Buffer.from(text, 'hex') : Buffer.from(text, 'base64');
  return key.length === 32 ? key : null;
}

const b64 = (buf) => Buffer.from(buf).toString('base64url');
const nonce = () => b64(crypto.randomBytes(16));

/**
 * The svc channel on [db]. [people] is createPeople's; [control] and [settle]
 * are server.mjs's dynamic-security calls; [key] the PEOPLE_KEY_FILE key (or
 * null); [mqttUrl] the broker; [pingMs] how often People-on Homes are pinged.
 */
export function createSvc(db, people, { key, control, settle, mqttUrl, log = console.error, now = Date.now, pingMs = PING_MS, answerMs } = {}) {
  db.exec(`
    create table if not exists people_svc (home text primary key, service_pub text, service_priv blob, engine_pub text, created integer);
  `);
  const row = (home) => db.prepare('select * from people_svc where home = ?').get(home);
  const aad = (home) => Buffer.from(`zigdash-svc:${home}`);

  function seal(home, plain) {
    const iv = crypto.randomBytes(12);
    const c = crypto.createCipheriv('aes-256-gcm', key, iv);
    c.setAAD(aad(home));
    const ct = Buffer.concat([c.update(plain), c.final()]);
    return Buffer.concat([iv, c.getAuthTag(), ct]);
  }
  function unseal(home, blob) {
    const b = Buffer.from(blob);
    const d = crypto.createDecipheriv('aes-256-gcm', key, b.subarray(0, 12));
    d.setAAD(aad(home));
    d.setAuthTag(b.subarray(12, 28));
    return Buffer.concat([d.update(b.subarray(28)), d.final()]);
  }

  let client = null;
  let pingTimer = null;
  const waiting = new Map(); // nonce -> {home, want, resolve, reject, timer}
  const pongs = new Map(); // home -> {hub, gates, at}

  /** Stops waiting for a Home's answers (its keys changed or went). */
  function forget(home) {
    for (const [n, w] of waiting) {
      if (w.home !== home) continue;
      waiting.delete(n);
      clearTimeout(w.timer);
      w.reject(Object.assign(new Error('people off'), { code: 'off' }));
    }
  }

  /** One down message on homes/<home>/svc/c, signed with the Home's service key. */
  async function publishDown(home, t, b, n) {
    const r = row(home);
    if (!r) throw Object.assign(new Error('people off'), { code: 'off' });
    if (!client || !client.connected) throw Object.assign(new Error('relay away'), { code: 'away' });
    const priv = crypto.createPrivateKey({ key: unseal(home, r.service_priv), format: 'der', type: 'pkcs8' });
    // Real time, not the [now] hook: the Engine checks `at` against the hub's clock.
    const m = Buffer.from(JSON.stringify({ v: 1, t, at: Date.now(), n, b }));
    const payload = JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, priv)) });
    await client.publishAsync(`homes/${home}/svc/c`, payload, { qos: 1, retain: false });
  }

  const svc = {
    /** A new service pair for [home] (the last one and the Engine's key dropped); its public half, raw base64url. */
    makeServiceKey(home) {
      if (!key) throw new Error('people key missing');
      const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
      const pub = publicKey.export({ format: 'jwk' }).x;
      const priv = seal(home, privateKey.export({ format: 'der', type: 'pkcs8' }));
      db.prepare('insert or replace into people_svc (home, service_pub, service_priv, engine_pub, created) values (?, ?, ?, null, ?)')
        .run(home, pub, priv, now());
      forget(home);
      pongs.delete(home);
      return pub;
    },
    /** False while People is off for [home]. */
    setEnginePub: (home, enginePub) =>
      db.prepare('update people_svc set engine_pub = ? where home = ?').run(enginePub, home).changes === 1,
    /** People off for [home] here: its keys and last pong dropped. */
    dropHome(home) {
      db.prepare('delete from people_svc where home = ?').run(home);
      forget(home);
      pongs.delete(home);
    },
    isOn: (home) => !!row(home),

    /** Sends [t] and waits for the Engine's answer to it (its b); rejects with code 'timeout' after 5 s. */
    async ask(home, t, b) {
      const r = row(home);
      if (r && !r.engine_pub) throw Object.assign(new Error('engine unknown'), { code: 'engine' });
      const n = nonce();
      let w;
      // Waiting before the publish, so a quick answer isn't missed.
      const answer = new Promise((resolve, reject) => {
        const timer = setTimeout(() => { waiting.delete(n); reject(Object.assign(new Error('timeout'), { code: 'timeout' })); }, answerMs ?? ANSWER_MS);
        w = { home, want: ANSWERS[t], resolve, reject, timer };
        waiting.set(n, w);
      });
      try {
        await publishDown(home, t, b, n);
      } catch (e) {
        waiting.delete(n);
        clearTimeout(w.timer);
        answer.catch(() => {});
        throw e;
      }
      return answer;
    },

    /** {hub, gates} from the Engine's pong (also kept for lastPong). */
    async ping(home) {
      const b = await svc.ask(home, 'ping', {});
      const pong = { hub: b.hub, gates: Array.isArray(b.gates) ? b.gates : [], at: now() };
      pongs.set(home, pong);
      return { hub: pong.hub, gates: pong.gates };
    },
    /** The Engine's state answer for [gate]. */
    stateOf: (home, gate) => svc.ask(home, 'state?', { gate }),
    /** The Engine's result answer for a press. */
    press: (home, body) => svc.ask(home, 'press', body),
    /** A notice; the Engine doesn't answer. */
    notice: (home, body) => publishDown(home, 'notice', body, nonce()),
    /** The last pong's {hub, gates, at} for [home], or null. */
    lastPong: (home) => pongs.get(home) ?? null,
    /** Pings every People-on Home whose Engine key is known; failures (a hub away) are only counted. */
    async pingAll() {
      const homes = db.prepare('select home from people_svc where engine_pub is not null').all().map((r) => r.home);
      const done = await Promise.allSettled(homes.map((h) => svc.ping(h)));
      return { pinged: homes.length, answered: done.filter((d) => d.status === 'fulfilled').length };
    },

    /** An up message from homes/<id>/svc/s: matched to a waiting ask, else dropped. */
    onUp(topic, payload, packet) {
      const home = UP_TOPIC_RE.exec(topic)?.[1];
      if (!home || packet?.retain || payload.length > UP_MAX_BYTES) return;
      const enginePub = row(home)?.engine_pub;
      const pub = enginePub && devicePublicKey(enginePub);
      if (!pub) return;
      let msg;
      try {
        const env = JSON.parse(payload.toString());
        if (typeof env?.m !== 'string' || typeof env?.s !== 'string') return;
        const m = Buffer.from(env.m, 'base64url');
        const s = Buffer.from(env.s, 'base64url');
        if (s.length !== 64 || !crypto.verify(null, m, pub, s)) return;
        msg = JSON.parse(m.toString());
      } catch { return; }
      if (!msg || msg.v !== 1 || !msg.b || typeof msg.b !== 'object' || Array.isArray(msg.b)) return;
      const w = typeof msg.b.re === 'string' ? waiting.get(msg.b.re) : null;
      if (!w || w.home !== home || w.want !== msg.t) return;
      waiting.delete(msg.b.re);
      clearTimeout(w.timer);
      w.resolve(msg.b);
    },

    /**
     * At verifier start: the zigdash-svc role and login (a new password each
     * start), the svc/c deny on every Home role lacking it, then the relay
     * client (only with the key) and the 5-minute pings.
     */
    async start(homes) {
      const acls = [
        { acltype: 'publishClientSend', topic: 'homes/+/svc/c', priority: 0, allow: true },
        { acltype: 'subscribeLiteral', topic: 'homes/+/svc/s', priority: 0, allow: true },
        { acltype: 'publishClientReceive', topic: 'homes/+/svc/s', priority: 0, allow: true },
        { acltype: 'publishClientReceive', topic: '#', priority: -1, allow: false },
      ];
      await settle([{ command: 'createRole', rolename: SVC_ROLE }]);
      await settle(acls.map((a) => ({ command: 'addRoleACL', rolename: SVC_ROLE, ...a })));
      const password = crypto.randomBytes(24).toString('base64url');
      const [made] = await control([{ command: 'createClient', username: SVC_ROLE, password, roles: [{ rolename: SVC_ROLE }] }]);
      if (made?.error) {
        // There from an earlier start: a new password, and the role in case it was taken off.
        if (!/already exists/i.test(made.error)) throw new Error(made.error);
        await settle([{ command: 'setClientPassword', username: SVC_ROLE, password }]);
        const [r] = await control([{ command: 'getClient', username: SVC_ROLE }]);
        if (!r?.data?.client?.roles?.some((x) => x.rolename === SVC_ROLE)) await settle([{ command: 'addClientRole', username: SVC_ROLE, rolename: SVC_ROLE }]);
      }
      await svc.denyOnHomes(homes);
      if (!key) return;
      client = mqtt.connect(mqttUrl, { username: SVC_ROLE, password, clientId: `zigdash-svc-${crypto.randomBytes(4).toString('hex')}`, protocolVersion: 5 });
      client.on('error', (e) => log('verifier svc mqtt:', e.message));
      // Subscribed on every connect (clean sessions), the first one too.
      client.on('connect', () => client.subscribe('homes/+/svc/s', { qos: 1 }, (e) => { if (e) log('verifier svc: subscribe:', e.message); }));
      client.on('message', (topic, payload, packet) => {
        try { svc.onUp(topic, payload, packet); } catch (e) { log('verifier svc:', e.message); }
      });
      await new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error('svc: could not reach the broker')), 10000);
        client.once('connect', () => { clearTimeout(timer); resolve(); });
      });
      if (pingMs > 0) {
        pingTimer = setInterval(() => svc.pingAll().catch((e) => log(`verifier svc: ping: ${e.message}`)), pingMs);
        pingTimer.unref();
      }
    },
    /** The svc/c deny on each of [homes]' roles that lacks it; how many got it. */
    async denyOnHomes(homes) {
      let added = 0;
      for (const home of homes) {
        const [r] = await control([{ command: 'getRole', rolename: `home-${home}` }]);
        const acls = r?.data?.role?.acls;
        if (!Array.isArray(acls)) continue; // no role (being deleted)
        const deny = svcDeny(home);
        if (acls.some((a) => a.acltype === deny.acltype && a.topic === deny.topic && a.allow === false)) continue;
        await settle([{ command: 'addRoleACL', rolename: `home-${home}`, ...deny }]);
        added++;
      }
      if (added) log(`verifier svc: svc/c denied on ${added} Home role(s)`);
      return added;
    },
    stop() {
      clearInterval(pingTimer);
      for (const home of new Set([...waiting.values()].map((w) => w.home))) forget(home);
      client?.end(true);
      client = null;
    },

    /** The /v1/people/ service routes. [send] and [phoneOf] are server.mjs's. False when the request isn't for one of them. */
    async handle(req, res, { send, phoneOf }) {
      const route = `${req.method} ${new URL(req.url, 'http://x').pathname}`;
      if (!['POST /v1/people/service', 'DELETE /v1/people/service', 'POST /v1/people/engine'].includes(route)) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      if (!key) return send(res, 503, { error: 'people key missing' });
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body });
      if (!signed.ok) return send(res, 401, { error: signed.reason });
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      const home = json && typeof json.home === 'string' && HOME_RE.test(json.home) ? json.home : null;
      if (!home) return send(res, 400, { error: 'home missing' });
      if (!phoneOf(req, home)) return send(res, 401, { error: 'not a phone of this home' });
      if (!signed.homes.some((h) => h.home === home && h.role === 'owner')) return send(res, 403, { error: 'not the owner' });

      if (route === 'POST /v1/people/service') return send(res, 200, { servicePub: svc.makeServiceKey(home) });
      if (route === 'DELETE /v1/people/service') {
        svc.dropHome(home);
        return send(res, 200, { deleted: true });
      }
      if (!devicePublicKey(json.enginePub)) return send(res, 400, { error: 'enginePub' });
      if (!svc.setEnginePub(home, json.enginePub)) return send(res, 409, { error: 'people off' });
      return send(res, 200, { home });
    },
  };
  return svc;
}
