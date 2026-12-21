// ---------- the page door (docs/design/plus-all-z2m.md §1, §2b) ----------
//
// Appended after chat.js by hub/build.mjs, so its onMqtt and onPublished are
// the outermost. It serves a home whose app is connected through
// Zigbee2MQTT's page (the frontend's WebSocket) instead of the MQTT broker.
//
// In: a page frame on <base>/zigdash/in. The frontend hands it to
// mqtt.onMessage, so it reaches this extension and is never published.
//   {"id", "hello": 1}                       -> the snapshot, then {"id", "ack": 1, "engine"}
//   {"id", "t", "p", "r"}                    -> {"id", "ok": 1} or {"id", "err"}
//   {"id", "get": [history day topics]}      -> the records, then {"id", "done": 1} or {"id", "err"}
//
// Out: eventBus.emitMQTTMessagePublished on <base>/bridge/zigdash/out. Only
// the frontend listens: the frame reaches every open page and never the
// broker, the log or Zigbee2MQTT's retained list.
//   {"t", "p", "r": false}                   live, no id
//   {"t", "p", "r": true, "id"}              snapshot or get, for the asker only
//
// err is "topic" (not on the list), "broker" (the broker did not take it, or
// could not be read), "size" (p over 64 KB, more than 64 topics in a get) or
// "frame" (anything else wrong with the frame: p not a string, a broker row
// that is not a JSON object, a handler that threw).
//
// The door answers also when the Engine has stopped itself. With no page
// open it costs nothing on the broker: no publish and no subscribe of its own.

const DOOR_IN = 'zigdash/in';
const DOOR_OUT = 'bridge/zigdash/out';
const DOOR_MAX_P = 64 * 1024;
const DOOR_MAX_ID = 64;
const DOOR_ECHO_MS = 3000;
const DOOR_GET_MAX = 64;
const DOOR_GET_AT_ONCE = 2;
const DOOR_GET_WAITING = 16;
const DOOR_GET_CONNECT_MS = 5000;
const DOOR_GET_QUIET_MS = 300;
const DOOR_GET_END_MS = 1500;

const DOOR_RULE_RE = /^zigdash\/automations\/rules\/[A-Za-z0-9_-]+$/;
// One reading's day: zigdash/history/<ieee>/<attr>/<date>. Exact topics only,
// and never the recorder's own (bridge/state, config, tally).
const DOOR_DAY_RE = /^zigdash\/history\/(?!bridge\/|tally\/)[^/+#\u0000]+\/[^/+#\u0000]+\/\d{4}-\d{2}-\d{2}$/;

/**
 * The door's list. `in`: 'B' is published at the real topic on the broker,
 * 'P' goes to the Engine's handler in this process only. `snapshot`: kept for
 * a hello. `live`: told to open pages as it passes. null: refused.
 */
function doorRow(topic) {
  if (typeof topic !== 'string') return null;
  if (DOOR_RULE_RE.test(topic)) return { in: 'B', snapshot: true, live: true };
  switch (topic) {
    // Live as well, beyond the plan's "(rules)": a hello sent right after an
    // install can beat the broker's retained copy, which then has to follow.
    case 'zigdash/automations/meta': return { in: 'B', snapshot: true, live: true };
    case 'zigdash/automations/control': return { in: 'B', snapshot: false, live: false };
    case 'zigdash/automations/state':
    case 'zigdash/automations/recent': return { in: null, snapshot: true, live: true };
    case 'zigdash/remote/set': return { in: 'P', snapshot: false, live: false };
    case 'zigdash/history/config': return { in: 'B', snapshot: true, live: true };
    case 'zigdash/history/bridge/state': return { in: null, snapshot: true, live: true };
    default: return null;
  }
}

function doorIsObject(text) {
  try {
    const v = JSON.parse(text);
    return !!v && typeof v === 'object' && !Array.isArray(v);
  } catch (_) {
    return false;
  }
}

const doorBase = {
  start: ZigDashEngine.prototype.start,
  stop: ZigDashEngine.prototype.stop,
  onMqtt: ZigDashEngine.prototype.onMqtt,
  onPublished: ZigDashEngine.prototype.onPublished,
};

function doorState(engine) {
  if (!engine.door) {
    engine.door = {
      cache: new Map(), // topic -> the last payload of each snapshot row
      echoes: [], // B rows waiting to come back from the broker: {id, topic, payload, timer}
      gets: new Set(), // History gets that hold a broker connection
      waiting: [], // gets behind them
      stopped: false,
    };
  }
  return engine.door;
}

ZigDashEngine.prototype.start = async function () {
  doorState(this).stopped = false;
  return doorBase.start.call(this);
};

ZigDashEngine.prototype.stop = async function () {
  const d = doorState(this);
  d.stopped = true;
  for (const e of d.echoes.splice(0)) clearTimeout(e.timer);
  d.waiting = [];
  for (const job of [...d.gets]) this.doorGetEnd(job, null);
  try {
    return await doorBase.stop.call(this);
  } finally {
    d.cache.clear();
  }
};

/** The out frames are the Engine's own: no relay upload, no flow input, nothing else. */
ZigDashEngine.prototype.onPublished = function (data) {
  if (data && data.topic === `${this.base()}/${DOOR_OUT}`) return undefined;
  return doorBase.onPublished.call(this, data);
};

ZigDashEngine.prototype.onMqtt = function (data) {
  if (!data || typeof data.topic !== 'string') return doorBase.onMqtt.call(this, data);
  if (data.topic === `${this.base()}/${DOOR_IN}`) {
    // Never through the guard: a bad frame from a page is not an Engine error.
    try { this.doorIn(data.message); } catch (e) { this.log('debug', `door: ${e && e.message}`); }
    return undefined;
  }
  // A B row coming back through Zigbee2MQTT's subscription: answered once
  // the handler has run (§2b, "The Engine's answers").
  const d = doorState(this);
  const message = data.message == null ? '' : String(data.message);
  const at = d.echoes.findIndex((e) => e.topic === data.topic && e.payload === message);
  if (at < 0) return doorBase.onMqtt.call(this, data);
  const [echo] = d.echoes.splice(at, 1);
  clearTimeout(echo.timer);
  // ok only when the handler returned: it is the app's one proof of a save.
  let out;
  try {
    out = doorBase.onMqtt.call(this, data);
  } catch (e) {
    this.doorOut({ id: echo.id, err: 'frame' });
    throw e; // counted by the guard, as the same write from a broker phone is
  }
  this.doorOut({ id: echo.id, ok: 1 });
  return out;
};

/** One frame to every open page. Never throws. */
ZigDashEngine.prototype.doorOut = function (frame) {
  try {
    if (!this.eventBus || typeof this.eventBus.emitMQTTMessagePublished !== 'function') return;
    this.eventBus.emitMQTTMessagePublished({
      topic: `${this.base()}/${DOOR_OUT}`,
      payload: JSON.stringify(frame),
      options: { meta: {}, clientOptions: {} },
    });
  } catch (_) { /* a page that cannot be told is not the Engine's error */ }
};

/** A row of the list passed: kept for the next hello, and told to open pages. */
ZigDashEngine.prototype.doorSee = function (topic, payload) {
  try {
    const row = doorRow(topic);
    if (!row || !row.snapshot) return;
    const p = payload == null ? '' : Buffer.isBuffer(payload) || typeof payload === 'string' ? String(payload) : JSON.stringify(payload);
    const d = doorState(this);
    if (p) d.cache.set(topic, p);
    else d.cache.delete(topic);
    // A live frame says r: false, whatever the broker topic's retain flag.
    if (row.live) this.doorOut({ t: topic, p, r: false });
  } catch (_) { /* never into the caller's guard */ }
};

/** A frame from a page. */
ZigDashEngine.prototype.doorIn = function (message) {
  let f;
  try { f = JSON.parse(message); } catch (_) { return; }
  if (!f || typeof f !== 'object' || Array.isArray(f)) return;
  const id = f.id;
  // Without an id there is nobody to answer.
  if (typeof id !== 'string' || !id || id.length > DOOR_MAX_ID) return;
  if (doorState(this).stopped) return;
  if ('hello' in f) return this.doorHello(id);
  if ('get' in f) return this.doorGet(id, f.get);
  if (!('t' in f)) return this.doorOut({ id, err: 'frame' });
  const row = doorRow(f.t);
  if (!row || !row.in) return this.doorOut({ id, err: 'topic' });
  if (typeof f.p !== 'string') return this.doorOut({ id, err: 'frame' });
  if (Buffer.byteLength(f.p) > DOOR_MAX_P) return this.doorOut({ id, err: 'size' });
  if (row.in === 'P') return this.doorProcess(id, f.t, f.p);
  // Every broker row is a JSON object or empty (a delete). Anything else
  // would be kept on the broker and throw in the handler at every start.
  if (f.p && !doorIsObject(f.p)) return this.doorOut({ id, err: 'frame' });
  return this.doorBroker(id, f.t, f.p, f.r === true);
};

/** The whole cache for the asker, then the ack. */
ZigDashEngine.prototype.doorHello = function (id) {
  for (const [t, p] of doorState(this).cache) this.doorOut({ t, p, r: true, id });
  this.doorOut({ id, ack: 1, engine: ENGINE_VERSION });
};

/**
 * The process row (zigdash/remote/set): straight to the Engine's handler,
 * never published. `ok` follows the handler; when it throws the answer is
 * `err: frame`, so the app does not sit out its 2 s. `ok` says the handler
 * returned, not that Remote runs: a login with a field missing is dropped
 * without an error, as on a broker home.
 */
ZigDashEngine.prototype.doorProcess = function (id, topic, payload) {
  const before = doorRelayNow(this);
  try {
    doorBase.onMqtt.call(this, { topic, message: payload });
  } catch (e) {
    // The error's text can quote the payload: not logged, not sent back.
    this.log('debug', `door: ${topic}: refused`);
    this.doorNoteRelay(before);
    this.doorOut({ id, err: 'frame' });
    return;
  }
  this.doorNoteRelay(before);
  this.doorOut({ id, ok: 1 });
};

/**
 * The relay's host name while Remote is set, '' when it is set with an
 * address that can't be read, null when it is off. Only the host: the
 * address's login, path and query, the home's id and its key stay out.
 */
function doorRelayHost(engine) {
  const r = engine.remote;
  if (!r || r.stopped || !r.config) return null;
  try { return new URL(r.config.url).hostname; } catch (_) { return ''; }
}

/**
 * Where Remote stands, to tell a change by: the relay's host and the home's
 * id. The id is only compared, never logged or sent.
 */
function doorRelayNow(engine) {
  const host = doorRelayHost(engine);
  const r = engine.remote;
  return { host, home: host === null || !r || !r.config ? null : r.config.homeId };
}

/**
 * One info line when a remote/set that came through the door changed Remote:
 * on, off, another relay, or another home on the same relay (which is not
 * named). An unprotected page lets anyone on the network
 * send it, so the owner finds it in Zigbee2MQTT's log. Nothing secret is in
 * the line, which the same page can read.
 */
ZigDashEngine.prototype.doorNoteRelay = function (before) {
  const now = doorRelayNow(this);
  const after = now.host;
  if (after === before.host && now.home === before.home) return;
  const what = after === null ? 'turned off'
    : before.host === null ? `turned on, relay ${after || 'unknown'}`
    : after !== before.host ? `relay changed to ${after || 'unknown'}`
    : `home changed, relay ${after || 'unknown'}`;
  this.log('info', `remote control ${what}, asked through Zigbee2MQTT's page`);
};

/**
 * A broker row: published at the real topic. skipReceive off keeps the topic
 * out of Zigbee2MQTT's publishedTopics, so it comes back to the Engine's
 * normal handler and a later write by a broker phone is still heard; skipLog
 * keeps it out of the info log and bridge/logging. Zigbee2MQTT's publish
 * never throws, so `ok` waits for that echo.
 */
ZigDashEngine.prototype.doorBroker = function (id, topic, payload, retain) {
  // Asked first: Zigbee2MQTT keeps a retained publish for its reconnect even
  // when it is not connected.
  if (typeof this.mqtt.isConnected === 'function' && !this.mqtt.isConnected()) return this.doorOut({ id, err: 'broker' });
  const d = doorState(this);
  const echo = { id, topic, payload };
  const fail = () => {
    try {
      const at = d.echoes.indexOf(echo);
      if (at < 0) return;
      d.echoes.splice(at, 1);
      clearTimeout(echo.timer);
      this.doorOut({ id, err: 'broker' });
    } catch (_) { /* a timer: never throws */ }
  };
  echo.timer = setTimeout(fail, DOOR_ECHO_MS);
  d.echoes.push(echo);
  try {
    const sent = this.mqtt.publish(topic.slice(ROOT.length + 1), payload, {
      clientOptions: { retain, qos: 1 }, baseTopic: ROOT, skipReceive: false, skipLog: true,
    });
    if (sent && typeof sent.catch === 'function') sent.catch(fail);
  } catch (_) {
    fail();
  }
};

// ----- get, for History -----

/**
 * The retained day records of [topics], read over the Engine's own short
 * connection to the home broker: Zigbee2MQTT's shared one drops every history
 * topic the Engine has published since Zigbee2MQTT started.
 */
ZigDashEngine.prototype.doorGet = function (id, topics) {
  if (!Array.isArray(topics) || topics.length === 0) return this.doorOut({ id, err: 'frame' });
  if (topics.length > DOOR_GET_MAX) return this.doorOut({ id, err: 'size' });
  if (topics.some((t) => typeof t !== 'string' || !DOOR_DAY_RE.test(t))) return this.doorOut({ id, err: 'topic' });
  const d = doorState(this);
  const job = { id, topics: [...new Set(topics)] };
  if (d.gets.size < DOOR_GET_AT_ONCE) return this.doorGetRun(job);
  if (d.waiting.length >= DOOR_GET_WAITING) return this.doorOut({ id, err: 'broker' });
  d.waiting.push(job);
  return undefined;
};

/** Zigbee2MQTT's broker settings, read the way its lib/mqtt.ts reads them. */
ZigDashEngine.prototype.doorBrokerOptions = function () {
  const fs = require('fs');
  const s = this.settings.get().mqtt;
  const options = {
    // Its own id: Zigbee2MQTT's would throw Zigbee2MQTT off the broker.
    clientId: `zigdash-get-${require('crypto').randomBytes(6).toString('hex')}`,
    reconnectPeriod: 0,
    connectTimeout: DOOR_GET_CONNECT_MS,
    clean: true,
  };
  if (s.version) options.protocolVersion = s.version;
  if (s.keepalive) options.keepalive = s.keepalive;
  if (s.ca) options.ca = fs.readFileSync(s.ca);
  if (s.key && s.cert) {
    options.key = fs.readFileSync(s.key);
    options.cert = fs.readFileSync(s.cert);
  }
  if (s.user) {
    options.username = s.user;
    if (s.password) options.password = s.password;
  }
  if (s.reject_unauthorized !== undefined && !s.reject_unauthorized) options.rejectUnauthorized = false;
  if (s.server_name) options.servername = s.server_name;
  return { server: s.server, options };
};

ZigDashEngine.prototype.doorGetRun = function (job) {
  const d = doorState(this);
  d.gets.add(job);
  const want = new Set(job.topics);
  const answered = new Set();
  // Nothing here goes through the guard: a broker that cannot be read is
  // `err: broker`, never one of the Engine's three errors.
  const safe = (fn) => (...args) => {
    try { return fn(...args); } catch (_) { this.doorGetEnd(job, { err: 'broker' }); return undefined; }
  };
  const failed = safe(() => this.doorGetEnd(job, { err: 'broker' }));
  const done = safe(() => this.doorGetEnd(job, { done: 1 }));
  try {
    const { server, options } = this.doorBrokerOptions();
    // Connect and the subscribe's acknowledgement, together.
    job.limit = setTimeout(failed, DOOR_GET_CONNECT_MS);
    const client = this.mqttConnect(server, options);
    job.client = client;
    // An mqtt client without an error listener would crash Zigbee2MQTT.
    client.on('error', failed);
    client.on('close', failed);
    client.on('message', safe((topic, payload, packet) => {
      if (job.ended || !packet || !packet.retain || !want.has(topic) || answered.has(topic)) return;
      answered.add(topic);
      this.doorOut({ t: topic, p: payload == null ? '' : payload.toString(), r: true, id: job.id });
      if (answered.size === want.size) return done();
      if (!job.acked) return undefined;
      clearTimeout(job.quiet);
      job.quiet = setTimeout(done, DOOR_GET_QUIET_MS);
      return undefined;
    }));
    client.on('connect', safe(() => {
      if (job.ended) return;
      client.subscribe([...want], { qos: 1 }, safe((error, granted) => {
        if (job.ended) return;
        if (error || !Array.isArray(granted) || granted.length < want.size || granted.some((g) => !g || g.qos > 2)) return failed();
        job.acked = true;
        clearTimeout(job.limit);
        // A day with no record never answers.
        job.limit = setTimeout(done, DOOR_GET_END_MS);
        if (answered.size) job.quiet = setTimeout(done, DOOR_GET_QUIET_MS);
        return undefined;
      }));
    }));
  } catch (_) {
    failed();
  }
};

/** Ends a get: its connection always closed, its answer sent (none at stop), the next one started. */
ZigDashEngine.prototype.doorGetEnd = function (job, answer) {
  if (job.ended) return;
  job.ended = true;
  const d = doorState(this);
  clearTimeout(job.limit);
  clearTimeout(job.quiet);
  d.gets.delete(job);
  try { if (job.client) job.client.end(true); } catch (_) { /* already gone */ }
  if (!answer || d.stopped) return;
  this.doorOut({ id: job.id, ...answer });
  while (d.gets.size < DOOR_GET_AT_ONCE && d.waiting.length) this.doorGetRun(d.waiting.shift());
};

ZigDashEngine.helpers.doorRow = doorRow;
ZigDashEngine.helpers.DOOR_DAY_RE = DOOR_DAY_RE;
