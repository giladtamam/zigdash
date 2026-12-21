// ZigGate people: the verifier's side of the signed channel to each Home's
// Engine (hub/src/people.js has the Engine's side; its header is the format).
//
//   homes/<id>/svc/c  down: press, ping, state?, notice  signed with the Home's service key
//   homes/<id>/svc/s  up:   pong, result, state, gates    signed with the Engine's key
// Each is {m, s}: m = base64url of the JSON {v:1, t, at, n, b}, s = the Ed25519
// signature over m's bytes; `at` is this verifier's ms, `n` a fresh nonce.
// Never retained, QoS 1. An up message is taken only when the Home's stored
// enginePub signed it, its type answers the one sent, and b.re is a nonce
// this verifier sent and still waits for; anything else is dropped. The one
// unasked up message is `gates` {gates} (no `re`): the Engine's gates changed.
// It replaces the gates of the cached pong (never its hub or at, which press
// timing reads; with no cached pong nothing is made) when the Engine key
// signed it, its `at` is within 10 minutes of now and newer than the last
// push or pong taken, so a replayed old one changes nothing. A pong older
// than the last push keeps the pushed gates. A notice's body is support.mjs's:
// {kind: "owner_move", masked, effective}, {kind: "owner_phone", effective}
// or {kind: "move_cancelled", masked?, effective}; the Engine drops anything
// else.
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
//                              old one, and the Engine's key, dropped); 409
//                              people_not_offered for a Home not marked for People
//                              (server.mjs's peopleOk), asked last
//   POST   /v1/people/engine   {home, enginePub} -> {home}; 409 people off
//   DELETE /v1/people/service  {home} -> {deleted}: People off here (keys dropped)
//   401 refused signature or not a phone of this home, 403 not the owner or
//   pending (the owner's phone not approved for the Home yet), 400 home
//   missing | enginePub, 503 people key missing (no PEOPLE_KEY_FILE).
//
// PEOPLE_KEY_FILE holds 32 random bytes as hex or base64 (e.g. `openssl rand
// -base64 32`), mode 600 or 400, owned by the verifier's user; without it (or
// open to group or others, or not exactly 32 bytes) the routes answer 503 and
// the relay client stays off.
//
// Start never blocks the verifier: the login and the relay client are retried
// with backoff until the broker takes them, and the svc/c deny pass on Home
// roles runs alongside. Up messages are limited per Home (UP_PER_S a second)
// before their signature is checked, so one Home can't crowd out the others.

import crypto from 'node:crypto';
import fs from 'node:fs';
import mqtt from 'mqtt';
import { devicePublicKey, readBody } from './people.mjs';

export const SVC_ROLE = 'zigdash-svc';
export const PING_MS = 5 * 60000;
const ANSWER_MS = 5000;
const CONNECT_MS = 10000;
const RETRY_FIRST_MS = 1000; // the wait between start attempts, doubling
const RETRY_MAX_MS = 60000;
const UP_PER_S = 20;
const PING_GAP_MS = 1000; // the Engine ignores a ping this soon after the last (hub/src/people.js)
const ROLES_PER_CALL = 100;
const UP_MAX_BYTES = 65536;
const GATES_AGE_MS = 10 * 60000; // a gates push's `at` this far from now at most (the Engine's own window)
const HOME_RE = /^[0-9a-f]{16}$/;
const UP_TOPIC_RE = /^homes\/([0-9a-f]{16})\/svc\/s$/;
// What each down type waits for.
const ANSWERS = { ping: 'pong', 'state?': 'state', press: 'result' };

/** The ACL that keeps a Home's own logins (hub, full-home phones) off its svc/c. */
export const svcDeny = (home) => ({ acltype: 'publishClientSend', topic: `homes/${home}/svc/c`, priority: 10, allow: false });

/**
 * The 32-byte key in [file]: 64 hex digits, or 44 base64 characters (one '=' at the end;
 * base64url without it too). Null, with a log line, when the file is missing, open to
 * group or others (like PEOPLE_EMAIL_KEY_FILE and the VAPID key), or isn't one.
 */
export function readPeopleKey(file, log = console.error) {
  if (!file) return null;
  try {
    if (fs.statSync(file).mode & 0o077) throw new Error('open to group or others; chmod 600 it');
    const text = fs.readFileSync(file, 'utf8').trim();
    if (/^[0-9a-fA-F]{64}$/.test(text)) return Buffer.from(text, 'hex');
    if (/^[A-Za-z0-9+/]{43}=$/.test(text)) return Buffer.from(text, 'base64');
    if (/^[A-Za-z0-9_-]{43}$/.test(text)) return Buffer.from(text, 'base64url');
    throw new Error('not 32 bytes in hex or base64');
  } catch (e) {
    log(`verifier: PEOPLE_KEY_FILE unreadable (${e.code ?? e.message}); the svc routes stay off`);
    return null;
  }
}

const b64 = (buf) => Buffer.from(buf).toString('base64url');
const nonce = () => b64(crypto.randomBytes(16));

/**
 * The svc channel on [db]. [people] is createPeople's; [control] and [settle]
 * are server.mjs's dynamic-security calls; [key] the PEOPLE_KEY_FILE key (or
 * null); [mqttUrl] the broker; [pingMs] how often People-on Homes are pinged;
 * [onLink] told when the relay client's connection comes up (true) or is lost (false).
 */
export function createSvc(db, people, { key, control, settle, mqttUrl, log = console.error, now = Date.now, pingMs = PING_MS, answerMs, onLink = () => {} } = {}) {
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
  let trying = null; // the client of a start attempt not yet connected
  let pingTimer = null;
  const retryTimers = new Set();
  let stopped = true;
  let ready = null;
  const endWaiting = new Set(); // settles start's retried steps when stopped first
  const waiting = new Map(); // nonce -> {home, want, resolve, reject, timer}
  const pongs = new Map(); // home -> {hub, gates, at}
  const gatesAt = new Map(); // home -> the Engine's `at` of the newest gates taken (a push or a pong)
  const pinging = new Map(); // home -> the ping in flight
  const buckets = new Map(); // home -> {tokens, at}: up messages allowed

  /** Stops waiting for a Home's answers (its keys changed or went). */
  function forget(home) {
    for (const [n, w] of waiting) {
      if (w.home !== home) continue;
      waiting.delete(n);
      clearTimeout(w.timer);
      w.reject(Object.assign(new Error('people off'), { code: 'off' }));
    }
  }

  /**
   * One down message on homes/<home>/svc/c, signed with the Home's service key
   * ([der], its private half as takeKey gave it, when the row is gone already).
   */
  async function publishDown(home, t, b, n, der = null) {
    const r = der ? null : row(home);
    if (!der && !r) throw Object.assign(new Error('people off'), { code: 'off' });
    if (!client || !client.connected) throw Object.assign(new Error('relay away'), { code: 'away' });
    const priv = crypto.createPrivateKey({ key: der ?? unseal(home, r.service_priv), format: 'der', type: 'pkcs8' });
    // Real time, not the [now] hook: the Engine checks `at` against the hub's clock.
    const m = Buffer.from(JSON.stringify({ v: 1, t, at: Date.now(), n, b }));
    const payload = JSON.stringify({ m: b64(m), s: b64(crypto.sign(null, m, priv)) });
    await client.publishAsync(`homes/${home}/svc/c`, payload, { qos: 1, retain: false });
  }

  /** svc.ask's work: the answer's b and the Engine's `at` on it, {b, at}. */
  async function askAt(home, t, b) {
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
    // Both handled now: the timer can fire while the publish still waits for its
    // PUBACK, and the publish can fail after that; the timeout ends the ask either way.
    answer.catch(() => {});
    const sent = publishDown(home, t, b, n);
    sent.catch(() => {});
    try {
      await Promise.race([sent, answer]);
    } catch (e) {
      waiting.delete(n);
      clearTimeout(w.timer);
      throw e;
    }
    return answer;
  }

  /** True when the Engine's [at] is a real time within GATES_AGE_MS of now (real time: the hub's clock). */
  const fresh = (at) => typeof at === 'number' && Number.isFinite(at) && Math.abs(Date.now() - at) <= GATES_AGE_MS;

  /** A ping sent now, or the one already in flight to [home]. */
  function sendPing(home) {
    if (pinging.has(home)) return pinging.get(home);
    const p = askAt(home, 'ping', {}).then(({ b, at }) => {
      let gates = Array.isArray(b.gates) ? b.gates : [];
      const last = pongs.get(home);
      const pushed = gatesAt.get(home);
      // Sent before the last push taken (in flight across it): the pushed gates are newer.
      if (last && pushed !== undefined && typeof at === 'number' && at < pushed) gates = last.gates;
      else if (fresh(at) && (pushed === undefined || at > pushed)) gatesAt.set(home, at);
      // `got` in real time, as the Engine's gap is.
      pongs.set(home, { hub: b.hub, gates, at: now(), got: Date.now() });
      return { hub: b.hub, gates };
    }).finally(() => pinging.delete(home));
    pinging.set(home, p);
    return p;
  }

  /** False when [home] has sent more than UP_PER_S up messages a second (a burst of as many allowed). */
  function take(home) {
    const t = Date.now();
    const b = buckets.get(home) ?? { tokens: UP_PER_S, at: t };
    b.tokens = Math.min(UP_PER_S, b.tokens + ((t - b.at) / 1000) * UP_PER_S);
    b.at = t;
    buckets.set(home, b);
    if (b.tokens < 1) return false;
    b.tokens--;
    return true;
  }

  /** Throws once stop has run, so a start attempt sends nothing more. */
  const alive = () => { if (stopped) throw new Error('stopped'); };

  /** [step] until it works, waiting RETRY_FIRST_MS, then twice as long each time up to RETRY_MAX_MS; settles on stop too. */
  function retried(name, step) {
    return new Promise((resolve) => {
      endWaiting.add(resolve);
      const done = () => { endWaiting.delete(resolve); resolve(); };
      const attempt = (wait) => step().then(done, (e) => {
        if (stopped) return done();
        log(`verifier svc: ${name}: ${e.message}; again in ${wait / 1000} s`);
        const timer = setTimeout(() => { retryTimers.delete(timer); attempt(Math.min(wait * 2, RETRY_MAX_MS)); }, wait);
        timer.unref();
        retryTimers.add(timer);
      });
      attempt(RETRY_FIRST_MS);
    });
  }

  /** One start attempt: the role and login, then (with the key) the relay client, connected. */
  async function join() {
    const acls = [
      { acltype: 'publishClientSend', topic: 'homes/+/svc/c', priority: 0, allow: true },
      { acltype: 'subscribeLiteral', topic: 'homes/+/svc/s', priority: 0, allow: true },
      { acltype: 'publishClientReceive', topic: 'homes/+/svc/s', priority: 0, allow: true },
      { acltype: 'publishClientReceive', topic: '#', priority: -1, allow: false },
    ];
    await settle([{ command: 'createRole', rolename: SVC_ROLE }]);
    alive();
    await settle(acls.map((a) => ({ command: 'addRoleACL', rolename: SVC_ROLE, ...a })));
    alive();
    const password = crypto.randomBytes(24).toString('base64url');
    const [made] = await control([{ command: 'createClient', username: SVC_ROLE, password, roles: [{ rolename: SVC_ROLE }] }]);
    if (made?.error) {
      // There from an earlier start: a new password, enabled, and the role in case it was taken off.
      if (!/already exists/i.test(made.error)) throw new Error(made.error);
      alive();
      await settle([{ command: 'setClientPassword', username: SVC_ROLE, password }, { command: 'enableClient', username: SVC_ROLE }]);
      alive();
      const [r] = await control([{ command: 'getClient', username: SVC_ROLE }]);
      alive();
      if (!r?.data?.client?.roles?.some((x) => x.rolename === SVC_ROLE)) await settle([{ command: 'addClientRole', username: SVC_ROLE, rolename: SVC_ROLE }]);
    }
    alive();
    if (!key) return;
    const c = mqtt.connect(mqttUrl, { username: SVC_ROLE, password, clientId: `zigdash-svc-${crypto.randomBytes(8).toString('hex')}`, protocolVersion: 5 });
    trying = c;
    c.on('error', (e) => log('verifier svc mqtt:', e.message));
    // Subscribed on every connect (clean sessions), the first one too.
    c.on('connect', () => {
      if (c === trying || c === client) onLink(true);
      c.subscribe('homes/+/svc/s', { qos: 1 }, (e) => { if (e) log('verifier svc: subscribe:', e.message); });
    });
    c.on('close', () => { if (c === trying || c === client) onLink(false); });
    c.on('message', (topic, payload, packet) => {
      try { svc.onUp(topic, payload, packet); } catch (e) { log('verifier svc:', e.message); }
    });
    // The first connect, or the attempt fails (refused, dropped, ended by stop, or too slow) and the client is ended.
    await new Promise((resolve, reject) => {
      const off = () => { clearTimeout(timer); c.off('connect', ok); for (const e of ['error', 'close', 'end']) c.off(e, fail); };
      const fail = (why) => { off(); reject(new Error(`relay client: ${why?.message || 'connection closed'}`)); };
      const ok = () => { off(); resolve(); };
      const timer = setTimeout(() => fail(new Error('could not reach the broker')), CONNECT_MS);
      timer.unref();
      c.once('connect', ok);
      for (const e of ['error', 'close', 'end']) c.once(e, fail);
    }).catch((e) => { c.end(true); throw e; }).finally(() => { trying = null; });
    if (stopped) return c.end(true);
    client = c;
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
      gatesAt.delete(home);
      buckets.delete(home);
      return pub;
    },
    /** False while People is off for [home]. */
    setEnginePub: (home, enginePub) =>
      db.prepare('update people_svc set engine_pub = ? where home = ?').run(enginePub, home).changes === 1,
    /** People off for [home] here: its keys and last pong dropped. */
    dropHome(home) {
      db.prepare('delete from people_svc where home = ?').run(home);
      svc.forgetHome(home);
    },
    /**
     * People off for [home] inside a caller's transaction (an owner's deletion): its keys'
     * row deleted, and the private half handed back (DER), or null when it had none or
     * it can't be read; forgetHome once the transaction is committed.
     */
    takeKey(home) {
      const r = row(home);
      if (!r) return null;
      db.prepare('delete from people_svc where home = ?').run(home);
      try { return key ? unseal(home, r.service_priv) : null; } catch { return null; }
    },
    /** What this verifier holds in memory for [home] (waiting answers, the last pong, its bucket), dropped. */
    forgetHome(home) {
      forget(home);
      pongs.delete(home);
      gatesAt.delete(home);
      buckets.delete(home);
    },
    isOn: (home) => !!row(home),

    /** Sends [t] and waits for the Engine's answer to it (its b); rejects with code 'timeout' after 5 s, even with the publish still unacknowledged. */
    ask: async (home, t, b) => (await askAt(home, t, b)).b,

    /**
     * {hub, gates} from the Engine's pong (also kept for lastPong). The Engine
     * ignores a ping within PING_GAP_MS of the last, so the one in flight, or a
     * pong that recent, is the answer.
     */
    async ping(home) {
      const last = pongs.get(home);
      if (last && Date.now() - last.got < PING_GAP_MS) return { hub: last.hub, gates: last.gates };
      return sendPing(home);
    },
    /** The Engine's state answer for [gate]. */
    stateOf: (home, gate) => svc.ask(home, 'state?', { gate }),
    /** The Engine's result answer for a press. */
    press: (home, body) => svc.ask(home, 'press', body),
    /** A notice; the Engine doesn't answer. */
    notice: (home, body) => publishDown(home, 'notice', body, nonce()),
    /** A notice signed with [der], a service key takeKey took (People is off there now). */
    noticeWith: (home, der, body) => publishDown(home, 'notice', body, nonce(), der),
    /** The last pong's {hub, gates, at} for [home], or null. */
    lastPong: (home) => {
      const p = pongs.get(home);
      return p ? { hub: p.hub, gates: p.gates, at: p.at } : null;
    },
    /** Pings every People-on Home whose Engine key is known; failures (a hub away) are only counted. */
    async pingAll() {
      if (!client?.connected) return { pinged: 0, answered: 0 };
      const homes = db.prepare('select home from people_svc where engine_pub is not null').all().map((r) => r.home);
      const done = await Promise.allSettled(homes.map((h) => svc.ping(h)));
      return { pinged: homes.length, answered: done.filter((d) => d.status === 'fulfilled').length };
    },

    /** An up message from homes/<id>/svc/s: matched to a waiting ask, else dropped. */
    onUp(topic, payload, packet) {
      const home = UP_TOPIC_RE.exec(topic)?.[1];
      if (!home || packet?.retain || payload.length > UP_MAX_BYTES) return;
      // Before any lookup. Every login of the Home may post here, so one of its
      // phones can use up its bucket: that Home's answers only, a known trade-off.
      if (!take(home)) return;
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
      if (msg.t === 'gates' && msg.b.re === undefined) {
        // Unasked: the Engine's gates changed. Only newer than the last taken, so an old one can't undo a new one.
        const last = gatesAt.get(home);
        if (!fresh(msg.at) || (last !== undefined && msg.at <= last) || !Array.isArray(msg.b.gates)) return;
        gatesAt.set(home, msg.at);
        const p = pongs.get(home);
        if (p) pongs.set(home, { ...p, gates: msg.b.gates });
        return;
      }
      const w = typeof msg.b.re === 'string' ? waiting.get(msg.b.re) : null;
      if (!w || w.home !== home || w.want !== msg.t) return;
      waiting.delete(msg.b.re);
      clearTimeout(w.timer);
      w.resolve({ b: msg.b, at: msg.at });
    },

    /**
     * At verifier start, without blocking it: the svc/c deny on every Home
     * role lacking it; alongside, the zigdash-svc role and login (a new
     * password each attempt) and the relay client (only with the key); each
     * retried with backoff until it works. And the 5-minute pings.
     */
    start(homes) {
      stopped = false;
      // Apart, so a broker refusing the login doesn't hold up the deny pass.
      ready = Promise.all([retried('deny pass', () => svc.denyOnHomes(homes)), retried('login', join)]).then(() => {});
      if (key && pingMs > 0) {
        pingTimer = setInterval(() => svc.pingAll().catch((e) => log(`verifier svc: ping: ${e.message}`)), pingMs);
        pingTimer.unref();
      }
    },
    /** Once start's deny pass is done and the relay client is up (or, without the key, the login made), or stop ran. */
    ready: () => ready,
    /** The svc/c deny on each of [homes]' roles that lacks it, ROLES_PER_CALL roles a call; how many got it. */
    async denyOnHomes(homes) {
      let added = 0;
      for (let i = 0; i < homes.length && !stopped; i += ROLES_PER_CALL) {
        const part = homes.slice(i, i + ROLES_PER_CALL);
        const roles = await control(part.map((home) => ({ command: 'getRole', rolename: `home-${home}` })));
        if (stopped) break;
        const missing = part.filter((home) => {
          const acls = roles.find((r) => r.data?.role?.rolename === `home-${home}`)?.data.role.acls;
          if (!Array.isArray(acls)) return false; // no role (being deleted)
          const deny = svcDeny(home);
          return !acls.some((a) => a.acltype === deny.acltype && a.topic === deny.topic && a.allow === false);
        });
        await settle(missing.map((home) => ({ command: 'addRoleACL', rolename: `home-${home}`, ...svcDeny(home) })));
        added += missing.length;
      }
      if (added) log(`verifier svc: svc/c denied on ${added} Home role(s)`);
      return added;
    },
    stop() {
      stopped = true;
      clearInterval(pingTimer);
      for (const timer of retryTimers) clearTimeout(timer);
      retryTimers.clear();
      for (const end of [...endWaiting]) end();
      for (const home of new Set([...waiting.values()].map((w) => w.home))) forget(home);
      trying?.end(true);
      client?.end(true);
      trying = client = null;
    },

    /** The /v1/people/ service routes. [send] and [phoneOf] are server.mjs's. False when the request isn't for one of them. */
    async handle(req, res, { send, phoneOf, planEnded = () => false, peopleOk = () => true }) {
      const route = `${req.method} ${new URL(req.url, 'http://x').pathname}`;
      if (!['POST /v1/people/service', 'DELETE /v1/people/service', 'POST /v1/people/engine'].includes(route)) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      if (!key) return send(res, 503, { error: 'people key missing' });
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      const home = json && typeof json.home === 'string' && HOME_RE.test(json.home) ? json.home : null;
      if (!home) return send(res, 400, { error: 'home missing' });
      if (!(await phoneOf(req, home))) return send(res, 401, { error: 'not a phone of this home' });
      // Read after the login's check (off the event loop), not from verify()'s snapshot.
      const role = people.roleNow(signed, home);
      if (!people.stillSigned(signed)) return send(res, 401, { error: 'revoked' });
      if (role === 'pending' && people.membership(signed.person.id, home)?.role === 'owner') return send(res, 403, { error: 'pending' });
      if (role !== 'owner') return send(res, 403, { error: 'not the owner' });

      // A plus Home whose plan ended gets no new service or Engine key; turning People off still works.
      if (route !== 'DELETE /v1/people/service' && planEnded(home)) return send(res, 402, { error: 'plan_ended' });
      // A new service key turns People on: only for a Home marked for it. Turning off and the Engine's key never ask.
      if (route === 'POST /v1/people/service' && !peopleOk(home)) return send(res, 409, { error: 'people_not_offered' });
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
