// ---------- ZigGate people: the svc channel (P1) ----------
//
// Appended to hub/src/engine.js by hub/build.mjs after gates.js (before
// chat.js); it shares that scope (ROOT, ZigDashEngine, seal, unseal,
// gatesState, gateHasSensor) and wraps a few of the class's methods, as
// gates.js and chat.js do. Spec: docs/design/ziggate-features.md §4.1–§4.4
// and §10 (P1).
//
// People are phones that open a gate through our server (the verifier),
// never holding the Home key. The verifier speaks to this Engine only on
//   homes/<id>/svc/c  down: press, ping, state?, notice  signed with the service key
//   homes/<id>/svc/s  up:   pong, result, state           signed with the Engine's key
// Each is {m, s}: m = base64url of the message JSON {v:1, t, at, n, b}, s =
// the Ed25519 signature over m's bytes. A down message is taken only when
// its signature checks with the service public key, its type is one of the
// four, it isn't retained, `at` is within 10 minutes of the hub's clock and
// its nonce `n` wasn't seen in the last 20. Everything else is dropped
// without an answer: junk on svc/* (the hub and full-home phones may post
// there) can only deny service, never press.
//
// Turning People on is done at home: a full-home phone publishes, on the
// home broker only, zigdash/people/set sealed with the Home key:
//   {servicePub, at, dir:"c"}  People on with that service key
//   {off:true, at, dir:"c"}    People off
// The Engine keeps zigdash-people.json {v:1, servicePub} (on) and its own
// Ed25519 pair in zigdash-people-key.json (mode 600, made once), and answers
// with the retained zigdash/people/state {v:1, on, enginePub?} for the
// phone to register the Engine's key with the verifier.
//
// What a hacked verifier can learn is bounded here, not there: `state?` is
// answered freely only for 60 s after a service press this Engine accepted
// (P2 sets people.lastPressAt); otherwise at most 50 answers a day and one
// per 10 s, each kept in people.stateLog for the daily digest (P3), and past
// that "unavailable". Presses (P2) and notices (P3) arrive through the
// peoplePress and peopleNotice hooks below.

const PEOPLE_FILE = 'zigdash-people.json';
const PEOPLE_KEY_FILE = 'zigdash-people-key.json';
const PEOPLE_SET = `${ROOT}/people/set`;
const PEOPLE_STATE = `${ROOT}/people/state`;
const PEOPLE_MAX_AGE_MS = 10 * 60000;
const PEOPLE_NONCE_KEEP_MS = 20 * 60000;
const PEOPLE_NONCE_MAX = 5000;
const PEOPLE_PING_GAP_MS = 1000;
const PEOPLE_STATE_FREE_MS = 60000;
const PEOPLE_STATE_GAP_MS = 10000;
const PEOPLE_STATE_PER_DAY = 50;
const PEOPLE_DAY_MS = 24 * 3600000;
const PEOPLE_DOWN = new Set(['press', 'ping', 'state?', 'notice']);
const PEOPLE_NONCE_RE = /^[A-Za-z0-9_-]{16,64}$/;
const PEOPLE_KEY_RE = /^[A-Za-z0-9_-]{43}$/; // 32 bytes, base64url without padding
const PEOPLE_MASKED_RE = /^\+?[0-9*]{4,16}$/;
const PEOPLE_MAX_BYTES = 4096;
// DER header of an Ed25519 SubjectPublicKeyInfo; the raw 32-byte key follows.
const PEOPLE_SPKI = Buffer.from('302a300506032b6570032100', 'hex');

const peopleBase = {
  start: ZigDashEngine.prototype.start,
  onMqtt: ZigDashEngine.prototype.onMqtt,
  startRemote: ZigDashEngine.prototype.startRemote,
};

function peopleState(engine) {
  if (!engine.people) {
    engine.people = {
      servicePub: null, // the service's public key (raw, base64url) while People is on
      pair: null, // {pub, priv}: the Engine's own (pub raw base64url, priv a KeyObject)
      nonces: new Map(), // nonce -> when, oldest first
      lastPing: 0,
      lastPressAt: 0, // P2: when this Engine last accepted a service press
      stateLog: [], // when each limited state answer went up (the last 24 h), for P3's digest
      notices: [], // P3: notices taken, newest last
      dropped: 0, // down messages refused, for the log
    };
  }
  return engine.people;
}

function peopleB64(buf) {
  return Buffer.from(buf).toString('base64url');
}

function peoplePublicKey(raw) {
  const crypto = require('crypto');
  return crypto.createPublicKey({ key: Buffer.concat([PEOPLE_SPKI, Buffer.from(raw, 'base64url')]), format: 'der', type: 'spki' });
}

/** {m, s} for [msg], signed with [privKey]. */
function peopleSign(privKey, msg) {
  const crypto = require('crypto');
  const m = Buffer.from(JSON.stringify(msg));
  return JSON.stringify({ m: peopleB64(m), s: peopleB64(crypto.sign(null, m, privKey)) });
}

/** The message inside an {m, s} payload when [pubRaw] signed it, else null. */
function peopleOpen(pubRaw, payload) {
  try {
    const crypto = require('crypto');
    const raw = Buffer.isBuffer(payload) ? payload : Buffer.from(String(payload));
    if (raw.length > PEOPLE_MAX_BYTES) return null;
    const env = JSON.parse(raw.toString());
    if (!env || typeof env.m !== 'string' || typeof env.s !== 'string') return null;
    const m = Buffer.from(env.m, 'base64url');
    const s = Buffer.from(env.s, 'base64url');
    if (s.length !== 64 || !crypto.verify(null, m, peoplePublicKey(pubRaw), s)) return null;
    const msg = JSON.parse(m.toString());
    return msg && typeof msg === 'object' && !Array.isArray(msg) ? msg : null;
  } catch (_) {
    return null;
  }
}

ZigDashEngine.prototype.start = async function () {
  const p = peopleState(this);
  const kept = this.peopleReadJson(PEOPLE_FILE);
  p.servicePub = kept && kept.v === 1 && PEOPLE_KEY_RE.test(kept.servicePub || '') ? kept.servicePub : null;
  await peopleBase.start.call(this);
  const sub = this.mqtt.subscribe(PEOPLE_SET);
  if (sub && typeof sub.catch === 'function') sub.catch((e) => this.caught('subscribe', e));
  this.peoplePublishState();
};

ZigDashEngine.prototype.onMqtt = function (data) {
  if (data && data.topic === PEOPLE_SET) {
    try { this.peopleSet(data.message); } catch (e) { this.log('warning', `people: set: ${e && e.message}`); }
    return undefined;
  }
  return peopleBase.onMqtt.call(this, data);
};

ZigDashEngine.prototype.startRemote = function (cfg) {
  peopleBase.startRemote.call(this, cfg);
  const remote = this.remote;
  if (!remote || !remote.client) return;
  const current = () => this.remote === remote;
  remote.client.on('connect', this.guard('people relay connect', () => { if (current()) this.peopleSubscribe(); }));
  remote.client.on('message', (topic, payload, packet) => {
    try {
      if (current() && topic === `${remote.prefix}/svc/c`) this.peopleDown(payload, packet);
    } catch (e) { this.log('warning', `people: ${e && e.message}`); }
  });
};

Object.assign(ZigDashEngine.prototype, {
  peopleFilePath(name) {
    const path = require('path');
    return path.join(process.env.ZIGBEE2MQTT_DATA || path.join(__dirname, '..'), name);
  },

  peopleReadJson(name) {
    try {
      const fs = require('fs');
      const file = this.peopleFilePath(name);
      return fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : null;
    } catch (_) {
      return null;
    }
  },

  /** The Engine's own pair, made once and kept (mode 600). */
  peoplePair() {
    const p = peopleState(this);
    if (p.pair) return p.pair;
    const crypto = require('crypto');
    const fs = require('fs');
    const kept = this.peopleReadJson(PEOPLE_KEY_FILE);
    if (kept && kept.v === 1 && PEOPLE_KEY_RE.test(kept.pub || '') && typeof kept.priv === 'string') {
      try {
        const priv = crypto.createPrivateKey({ key: Buffer.from(kept.priv, 'base64'), format: 'der', type: 'pkcs8' });
        p.pair = { pub: kept.pub, priv };
        return p.pair;
      } catch (_) { /* unreadable: make a new pair */ }
    }
    const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
    const pub = peopleB64(publicKey.export({ format: 'der', type: 'spki' }).subarray(PEOPLE_SPKI.length));
    const priv = privateKey.export({ format: 'der', type: 'pkcs8' }).toString('base64');
    fs.writeFileSync(this.peopleFilePath(PEOPLE_KEY_FILE), JSON.stringify({ v: 1, pub, priv }), { mode: 0o600 });
    p.pair = { pub, priv: privateKey };
    return p.pair;
  },

  /**
   * zigdash/people/set at home, sealed with the Home key: People on with a
   * service key, or off. Never through the relay (remoteApply doesn't allow
   * it), so turning People on needs the home network and the Home key.
   */
  peopleSet(message) {
    const r = this.remote;
    if (!r || !r.key) return; // People needs the relay pairing (remote)
    const msg = unseal(r.key, message);
    if (!msg || msg.dir !== 'c' || typeof msg.at !== 'number' || Math.abs(Date.now() - msg.at) > REMOTE_MAX_AGE_MS) return;
    const p = peopleState(this);
    const fs = require('fs');
    if (msg.off === true) {
      try { fs.unlinkSync(this.peopleFilePath(PEOPLE_FILE)); } catch (_) {}
      p.servicePub = null;
      this.log('info', 'people: off');
    } else {
      if (!PEOPLE_KEY_RE.test(msg.servicePub || '')) return;
      try { peoplePublicKey(msg.servicePub); } catch (_) { return; }
      this.peoplePair();
      fs.writeFileSync(this.peopleFilePath(PEOPLE_FILE), JSON.stringify({ v: 1, servicePub: msg.servicePub }), { mode: 0o600 });
      p.servicePub = msg.servicePub;
      p.nonces.clear();
      this.log('info', 'people: on');
      this.peopleSubscribe();
    }
    this.peoplePublishState();
  },

  peoplePublishState() {
    const p = peopleState(this);
    const body = p.servicePub ? { v: 1, on: true, enginePub: this.peoplePair().pub } : { v: 1, on: false };
    this.publishFull(PEOPLE_STATE, JSON.stringify(body), true, false);
  },

  peopleSubscribe() {
    const r = this.remote;
    if (r && r.client && r.connected && peopleState(this).servicePub) r.client.subscribe(`${r.prefix}/svc/c`, { qos: 1, nl: true });
  },

  /** A message on homes/<id>/svc/c: checked, then handed on, else dropped. */
  peopleDown(payload, packet) {
    const p = peopleState(this);
    const drop = (why) => {
      p.dropped++;
      this.log('debug', `people: dropped (${why})`);
    };
    if (!p.servicePub) return drop('off');
    if (packet && packet.retain) return drop('retained');
    const msg = peopleOpen(p.servicePub, payload);
    if (!msg) return drop('signature');
    if (msg.v !== 1 || !PEOPLE_DOWN.has(msg.t)) return drop('type');
    const now = Date.now();
    if (typeof msg.at !== 'number' || !Number.isFinite(msg.at) || Math.abs(now - msg.at) > PEOPLE_MAX_AGE_MS) return drop('age');
    if (typeof msg.n !== 'string' || !PEOPLE_NONCE_RE.test(msg.n)) return drop('nonce');
    for (const [n, at] of p.nonces) {
      if (now - at <= PEOPLE_NONCE_KEEP_MS && p.nonces.size <= PEOPLE_NONCE_MAX) break;
      p.nonces.delete(n);
    }
    if (p.nonces.has(msg.n)) return drop('replay');
    p.nonces.set(msg.n, now);
    const body = msg.b && typeof msg.b === 'object' && !Array.isArray(msg.b) ? msg.b : {};
    if (msg.t === 'ping') return this.peoplePing(msg.n);
    if (msg.t === 'state?') return this.peopleStateAsk(msg.n, body);
    if (msg.t === 'notice') return this.peopleNoticeIn(body);
    return this.peoplePress(body, (answer) => this.peopleUp('result', { re: msg.n, ...answer }));
  },

  /** Up on homes/<id>/svc/s, signed with the Engine's key; never retained, dropped while the relay is away. */
  peopleUp(type, body) {
    const r = this.remote;
    if (!r || !r.client || !r.connected) return;
    const crypto = require('crypto');
    const msg = { v: 1, t: type, at: Date.now(), n: peopleB64(crypto.randomBytes(16)), b: body };
    r.client.publish(`${r.prefix}/svc/s`, peopleSign(this.peoplePair().priv, msg), { qos: 1, retain: false });
  },

  peoplePing(nonce) {
    const p = peopleState(this);
    const now = Date.now();
    if (now - p.lastPing < PEOPLE_PING_GAP_MS) return;
    p.lastPing = now;
    this.peopleUp('pong', { re: nonce, hub: now, gates: this.peopleGates() });
  },

  /** The gates the verifier may offer: key, name, input and whether People can take it (a sensor or an OPEN input). */
  peopleGates() {
    const out = [];
    for (const [key, gate] of gatesState(this).gates) {
      out.push({ key, name: gate.name, input: gate.input, people: gate.input === 'open' || gateHasSensor(gate) });
    }
    return out;
  },

  /**
   * state? {gate}: open, closed or unknown, within the limits at the top of
   * this part; past them {unavailable: true}.
   */
  peopleStateAsk(nonce, body) {
    const p = peopleState(this);
    const key = typeof body.gate === 'string' ? body.gate : null;
    const gate = key ? gatesState(this).gates.get(key) : null;
    if (!gate) return this.peopleUp('state', { re: nonce, gate: key, unknownGate: true });
    const now = Date.now();
    const free = p.lastPressAt && now - p.lastPressAt >= 0 && now - p.lastPressAt <= PEOPLE_STATE_FREE_MS;
    if (!free) {
      p.stateLog = p.stateLog.filter((at) => now - at < PEOPLE_DAY_MS);
      const last = p.stateLog[p.stateLog.length - 1];
      if (p.stateLog.length >= PEOPLE_STATE_PER_DAY || (last !== undefined && now - last < PEOPLE_STATE_GAP_MS)) {
        return this.peopleUp('state', { re: nonce, gate: key, unavailable: true });
      }
      p.stateLog.push(now);
    }
    this.peopleUp('state', { re: nonce, gate: key, state: this.peopleGateState(gate) });
  },

  /** open, closed or unknown, from the gate's sensor as the guards see it (fresh or not). */
  peopleGateState(gate) {
    if (!gateHasSensor(gate)) return 'unknown';
    const s = gate.sensor;
    const v = gatesState(this).sensors.get(`${s.ieee}|${s.property}`);
    if (v === undefined || v === null || !this.gatesSensorFresh(s.ieee)) return 'unknown';
    return v === s.closedValue ? 'closed' : 'open';
  },

  /** notice: fixed fields only (an ownership move); free text is refused, so it can't carry a message to phish with. */
  peopleNoticeIn(body) {
    const keys = Object.keys(body).sort().join(',');
    if (keys !== 'effective,kind,masked' || body.kind !== 'owner_move' || !PEOPLE_MASKED_RE.test(String(body.masked)) ||
        typeof body.effective !== 'number' || !Number.isFinite(body.effective)) {
      peopleState(this).dropped++;
      return;
    }
    this.peopleNotice({ kind: body.kind, masked: body.masked, effective: body.effective });
  },

  /** P3 delivers notices to full-home phones; until then they are kept and logged. */
  peopleNotice(notice) {
    const p = peopleState(this);
    p.notices.push({ ...notice, at: Date.now() });
    if (p.notices.length > 20) p.notices.shift();
    this.log('info', `people: notice ${notice.kind}`);
  },

  /** P2 decides service presses; until then every one is refused. */
  peoplePress(_body, answer) {
    answer({ id: typeof _body.id === 'string' ? _body.id : null, why: 'not_ready' });
  },
});

ZigDashEngine.people = { PEOPLE_FILE, PEOPLE_KEY_FILE, PEOPLE_SPKI, peopleSign, peopleOpen, peoplePublicKey };
