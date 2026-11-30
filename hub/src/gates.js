// ---------- ZigGate: the Engine owns the gates (C6a: setup) ----------
//
// Appended to hub/src/engine.js by hub/build.mjs (before chat.js); it shares
// that file's scope (ROOT, ZigDashEngine) and adds itself by wrapping a few of
// the class's methods, as chat.js does. Spec: docs/design/gate-press.md §3.1–
// §3.4b; what this step builds and leaves to C6b: the C6a scope (v3.1).
//
// The file zigdash-gates.json in the data folder is the truth:
//   {v:1, gates:{<ieee>: gate}, removed:{<ieee>: rev}, pin:{salt, iter, hash}|null}
// and the Engine publishes read-only retained copies of it:
//   zigdash/gates/<ieee>   {v:1, rev, ieee, endpoint?, name, input, kind, sensor, pressSeconds, by, at}
//                          or a tombstone {v:1, rev, removed:true}
//   zigdash/gate/pinhash   {v:1, salt, iter, hash} (base64) or {v:1, none:true}
// Phones ask, at home only (remoteDown never forwards zigdash/gate/*):
//   zigdash/gate/pin           {id, old?, new}        -> zigdash/gate/pin/result
//   zigdash/gate/<ieee>/mark   {id, gate|removed, pin} -> zigdash/gate/<ieee>/result
//   zigdash/gate/<ieee>/press  {id, at, expect, check} -> zigdash/gate/<ieee>/result
// Answers are {id, ok:true} or {id, why}, never retained, never mirrored.
// C6a presses only the setup's guided check (check: true); the tile's presses,
// hub time, the sensor checks and the guards on /set and rules come in C6b/C7.
//
// Every change is written to the file first and taken into memory only once
// the write succeeded, so what is published is always what a restart loads.
// Nothing here counts toward CRASH_LIMIT: a gate problem never stops the rules.

const GATES_FILE = 'zigdash-gates.json';
const GATE_SETTLE_MS = 5000; // no file at start: wait for the retained copies
const GATE_LATE_ADOPT_MS = 60000; // ...and keep adopting late ones this long
const GATE_REQUEST_QUIET_MS = 2000; // after a (re)subscribe: retained requests are not taps
const GATE_ID_KEEP_MS = 60000;
const GATE_ECHO_MS = 60000;
const GATE_BUMPS_MAX = 10; // reconcile republishes per copy per minute (a second writer)
const GATE_BUSY_MS = 3000;
const GATE_ANSWER_MS = 3500; // the app waits 5 s
const GATE_OWN_OFF_MS = 1500; // an OFF report this soon after the hub's own OFF is its echo
const GATE_PAIR_MS = 10 * 60000;
const GATE_WATCH_TRIES = 5;
const GATE_PIN_ITER = 20000;
const GATE_PIN_TRIES = 5;
const GATE_PIN_LOCK_MS = 60000;
const GATE_ENDPOINT_RE = /^[a-z][a-z0-9_]*$/;
const GATE_PIN_RE = /^[0-9]{4,6}$/;

const gateBase = {
  start: ZigDashEngine.prototype.start,
  stop: ZigDashEngine.prototype.stop,
  onMqtt: ZigDashEngine.prototype.onMqtt,
  onDevice: ZigDashEngine.prototype.onDevice,
  onPublished: ZigDashEngine.prototype.onPublished,
};

/** [obj] with its keys sorted at every level, so two copies compare by content. */
function gateCanonical(obj) {
  if (Array.isArray(obj)) return obj.map(gateCanonical);
  if (obj && typeof obj === 'object') {
    const out = {};
    for (const k of Object.keys(obj).sort()) out[k] = gateCanonical(obj[k]);
    return out;
  }
  return obj;
}

function gateParse(message) {
  try { return message ? JSON.parse(String(message)) : null; } catch (_) { return null; }
}

/** A copy's content without its rev, for comparing. */
function gateContent(parsed) {
  if (!parsed || typeof parsed !== 'object') return null;
  const { rev, ...rest } = parsed;
  return JSON.stringify(gateCanonical(rest));
}

function gatesState(engine) {
  if (!engine.gates) {
    engine.gates = {
      ready: false, // the file is loaded (or the settle's adopt is done)
      gates: new Map(), // ieee -> gate (incl. rev)
      removed: new Map(), // ieee -> rev of its tombstone
      pin: null, // {salt, iter, hash}
      seenRev: new Map(), // topic -> highest rev seen on the broker
      current: new Map(), // topic -> the payload we last published
      recent: new Map(), // topic -> [{s, at}] our payloads of the last minute
      bumps: new Map(), // topic -> times reconcile republished it
      adopt: new Map(), // no-file settle: ieee -> retained copy seen
      adoptUntil: 0, // no-file start: late copies are adopted, not tombstoned, until then
      quietUntil: 0,
      ids: new Map(), // request id -> {at, topic, answer}
      wrongPins: [],
      lockedUntil: 0,
      lastPress: new Map(), // ieee -> time of the last accepted press
      lastOff: new Map(), // ieee -> time the hub last sent OFF
      checks: new Map(), // ieee -> times of ok check presses
      pending: new Map(), // ieee -> the press waiting for its report
      offTimers: new Map(), // ieee -> {timer, key}: the hub's OFF for the last press
      watch: new Map(), // `${ieee}|${key}` -> {on, timer, tries}
      timers: [],
      queue: Promise.resolve(), // /pin and /mark one at a time
    };
  }
  return engine.gates;
}

ZigDashEngine.prototype.start = async function () {
  const g = gatesState(this);
  // The gates come from the file before anything is subscribed, so nothing
  // reaches a gate before the Engine knows it is one (gate-press.md §3.3).
  const loaded = this.gatesReadFile();
  if (loaded) {
    this.gatesLoad(loaded);
    g.ready = true;
    // Gates before the first state, in Zigbee2MQTT's republish list too.
    this.publishGates(true);
  } else {
    // No file: wait for the retained copies and adopt them. The first state
    // is not held back: any copies a phone needs are still retained on the
    // broker from before, and when the broker lost them there is nothing to
    // adopt. What keeps "gates before state" afterwards is gatesReconnected:
    // on every broker (re)connect it publishes the gates, then a fresh state.
    g.timers.push(this.gatesTimeout(() => this.gatesAdopt(), GATE_SETTLE_MS));
  }
  await gateBase.start.call(this);
  // Before the subscribe: the broker hands retained requests over at once.
  g.quietUntil = Date.now() + GATE_REQUEST_QUIET_MS;
  for (const filter of [`${ROOT}/gates/#`, `${ROOT}/gate/#`]) {
    const sub = this.mqtt.subscribe(filter);
    if (sub && typeof sub.catch === 'function') sub.catch((e) => this.log('warning', `gates: subscribe: ${e && e.message}`));
  }
  if (g.ready) this.gatesSeedWatch();
};

ZigDashEngine.prototype.stop = async function () {
  const g = gatesState(this);
  // Zigbee2MQTT stops its extensions before the Zigbee stack: a press the
  // hub hasn't ended yet, or a gate left ON, gets its OFF now.
  try {
    for (const [ieee, off] of g.offTimers) { clearTimeout(off.timer); this.gatesSend(ieee, off.key, 'OFF'); }
    for (const [id, w] of g.watch) {
      clearTimeout(w.timer);
      const [ieee, key] = id.split('|');
      const off = g.offTimers.get(ieee);
      if (w.on && !(off && off.key === key)) this.gatesSend(ieee, key, 'OFF');
    }
  } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
  g.offTimers.clear();
  g.watch.clear();
  g.timers.forEach((t) => clearTimeout(t));
  g.timers = [];
  g.pending.forEach((p) => clearTimeout(p.timer));
  g.pending.clear();
  for (const filter of [`${ROOT}/gates/#`, `${ROOT}/gate/#`]) {
    try { await this.mqtt.unsubscribe(filter); } catch (_) {}
  }
  return gateBase.stop.call(this);
};

ZigDashEngine.prototype.onMqtt = function (data) {
  if (data && typeof data.topic === 'string' &&
      (data.topic.startsWith(`${ROOT}/gates/`) || data.topic.startsWith(`${ROOT}/gate/`))) {
    try { return this.gatesOnMqtt(data.topic, data.message); } catch (e) { this.log('warning', `gates: ${e && e.message}`); return undefined; }
  }
  return gateBase.onMqtt.call(this, data);
};

// The gate parts run before the base, whose stoppedSelf return would skip
// them: the watchdog keeps ending presses on a self-stopped Engine.
ZigDashEngine.prototype.onDevice = function (data) {
  try { this.gatesOnDevice(data); } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
  return gateBase.onDevice.call(this, data);
};

ZigDashEngine.prototype.onPublished = function (data) {
  try {
    if (data && data.topic === `${this.base()}/bridge/state` && gateOnline(data.payload)) this.gatesReconnected();
  } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
  return gateBase.onPublished.call(this, data);
};

/** Zigbee2MQTT's bridge/state: `{"state":"online"}` (2.x) or `online` (1.x). */
function gateOnline(payload) {
  const s = String(payload == null ? '' : payload).trim();
  if (s === 'online') return true;
  const j = gateParse(s);
  return !!(j && j.state === 'online');
}

Object.assign(ZigDashEngine.prototype, {
  /** setTimeout that never keeps the process alive and never counts as a crash. */
  gatesTimeout(fn, ms) {
    const t = setTimeout(() => {
      try { fn(); } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
    }, ms);
    if (t && typeof t.unref === 'function') t.unref();
    return t;
  },

  // ----- the file -----

  gatesFilePath() {
    const path = require('path');
    return path.join(process.env.ZIGBEE2MQTT_DATA || path.join(__dirname, '..'), GATES_FILE);
  },

  /** The file's content, or null for none, unreadable or a newer format (kept aside before the first write). */
  gatesReadFile() {
    const fs = require('fs');
    const file = this.gatesFilePath();
    let raw;
    try {
      if (!fs.existsSync(file)) return null;
      raw = fs.readFileSync(file, 'utf8');
    } catch (_) { raw = null; }
    const j = gateParse(raw);
    if (j && j.v === 1 && j.gates && typeof j.gates === 'object') return j;
    this.log('warning', `gates: ${GATES_FILE} unreadable or newer, kept aside; gates adopted from the broker`);
    gatesState(this).badFile = true;
    return null;
  },

  /** Temp file, fsync, rename: a power cut mid-write leaves the old file. Throws when it can't. */
  gatesWriteFile(s) {
    const fs = require('fs');
    const g = gatesState(this);
    const file = this.gatesFilePath();
    if (g.badFile) {
      try { if (fs.existsSync(file)) fs.renameSync(file, `${file}.bad-${Date.now()}`); } catch (_) {}
      g.badFile = false;
    }
    const body = JSON.stringify({ v: 1, gates: Object.fromEntries(s.gates), removed: Object.fromEntries(s.removed), pin: s.pin });
    const tmp = `${file}.tmp`;
    const fd = fs.openSync(tmp, 'w', 0o600);
    try {
      fs.writeSync(fd, body);
      fs.fsyncSync(fd);
    } finally {
      fs.closeSync(fd);
    }
    fs.renameSync(tmp, file);
  },

  /**
   * One change: [mutate] works on a copy, the copy is written, and only then
   * becomes the Engine's; then what changed is published. Throws (nothing
   * changed) when the file can't be written.
   */
  gatesCommit(mutate) {
    const g = gatesState(this);
    const next = {
      gates: new Map([...g.gates].map(([k, v]) => [k, { ...v }])),
      removed: new Map(g.removed),
      pin: g.pin,
    };
    mutate(next);
    this.gatesWriteFile(next);
    g.gates = next.gates;
    g.removed = next.removed;
    g.pin = next.pin;
    this.publishGates(false);
  },

  gatesLoad(j) {
    const g = gatesState(this);
    for (const [ieee, gate] of Object.entries(j.gates || {})) {
      if (gate && typeof gate === 'object') g.gates.set(ieee, gate);
    }
    for (const [ieee, rev] of Object.entries(j.removed || {})) {
      if (Number.isInteger(rev) && !g.gates.has(ieee)) g.removed.set(ieee, rev);
    }
    const p = j.pin;
    g.pin = p && typeof p.salt === 'string' && typeof p.hash === 'string' && Number.isInteger(p.iter) ? p : null;
  },

  /**
   * A retained copy as an adopted gate: step-by-step (OPEN needs the guided
   * check again), unreadable and newer copies too. A copy with no readable
   * endpoint is a whole-device gate: every gang is the gate, the safe side
   * on a multi-gang relay. A gone device with an unreadable copy keeps an
   * empty name, which the app reads as "a gate, presses off" (gate.dart):
   * never a plain switch.
   */
  gateAdopted(ieee, raw, rev) {
    const c = gateParse(raw);
    const entity = this.gatesEntity(ieee);
    const readable = c && typeof c === 'object' ? c : {};
    const endpoint = typeof readable.endpoint === 'string' && GATE_ENDPOINT_RE.test(readable.endpoint) &&
      readable.endpoint !== 'default' ? readable.endpoint : undefined;
    return {
      rev,
      ieee,
      ...(endpoint ? { endpoint } : {}),
      name: entity ? entity.name : (typeof readable.name === 'string' ? readable.name : ''),
      input: 'step',
      kind: readable.kind === 'trigger' ? 'trigger' : 'relay',
      sensor: gateSensor(readable.sensor),
      pressSeconds: gatePressSeconds(readable.pressSeconds),
      by: null,
      at: this.clock().toISOString(),
    };
  },

  /**
   * The end of the no-file settle: every retained gate copy seen is adopted;
   * the PIN never is (deleting the file is the PIN reset, gate-press.md
   * §3.4b). Copies that come later (a broker still starting) are adopted
   * too for a minute, never tombstoned.
   */
  gatesAdopt() {
    const g = gatesState(this);
    if (g.ready) return;
    const next = { gates: new Map(), removed: new Map(), pin: null };
    for (const [ieee, raw] of g.adopt) {
      const c = gateParse(raw);
      const rev = (g.seenRev.get(`${ROOT}/gates/${ieee}`) || 0) + 1;
      if (c && c.v === 1 && c.removed === true) next.removed.set(ieee, rev);
      else next.gates.set(ieee, this.gateAdopted(ieee, raw, rev));
    }
    try { this.gatesWriteFile(next); } catch (e) { this.log('warning', `gates: file not written: ${e && e.message}`); }
    g.gates = next.gates;
    g.removed = next.removed;
    g.pin = null;
    g.adopt.clear();
    g.checks.clear();
    g.ready = true;
    g.adoptUntil = Date.now() + GATE_LATE_ADOPT_MS;
    // A broker not connected yet gets its minute when it connects; one that
    // already was needs nothing more (the file is the truth after that).
    g.adoptOnline = !g.sawOnline;
    if (g.gates.size) this.log('info', `gates: adopted ${g.gates.size} gate(s) from the broker as step-by-step, no PIN`);
    this.publishGates(true);
    this.gatesSeedWatch();
    this.publishState();
  },

  // ----- the copies -----

  gatesEntity(ieee) {
    try {
      const e = this.zigbee.resolveEntity(ieee);
      return e && typeof e.isDevice === 'function' && e.isDevice() ? e : null;
    } catch (_) { return null; }
  },

  gateCopy(gate) {
    const c = {
      v: 1, rev: gate.rev, ieee: gate.ieee,
      ...(gate.endpoint ? { endpoint: gate.endpoint } : {}),
      name: gate.name, input: gate.input, kind: gate.kind, sensor: gate.sensor || null,
      pressSeconds: gate.pressSeconds, by: gate.by == null ? null : gate.by, at: gate.at,
    };
    return JSON.stringify(c);
  },

  gatePinCopy() {
    const p = gatesState(this).pin;
    return JSON.stringify(p ? { v: 1, salt: p.salt, iter: p.iter, hash: p.hash } : { v: 1, none: true });
  },

  /** The next rev for [ieee] in state [s]: above its own and anything seen on the broker. */
  gatesNextRev(ieee, s = gatesState(this)) {
    const g = gatesState(this);
    const own = s.gates.has(ieee) ? s.gates.get(ieee).rev : s.removed.get(ieee);
    return Math.max(Number.isInteger(own) ? own : 0, g.seenRev.get(`${ROOT}/gates/${ieee}`) || 0) + 1;
  },

  /** Publishes one retained copy with skipReceive off (else Zigbee2MQTT would drop every later message on it). */
  gatesPut(topic, payload) {
    const g = gatesState(this);
    g.current.set(topic, payload);
    const now = Date.now();
    const recent = (g.recent.get(topic) || []).filter((r) => now - r.at < GATE_ECHO_MS);
    recent.push({ s: payload, at: now });
    g.recent.set(topic, recent);
    this.publishFull(topic, payload, true, true);
  },

  /**
   * Every gate, tombstone and the PIN hash; [full] republishes even what
   * hasn't changed (the 30 s pass and each broker connect: a broker that
   * restarted lost its retained messages and tells the Engine nothing).
   */
  publishGates(full) {
    const g = gatesState(this);
    if (!g.ready) return;
    // A rename in Zigbee2MQTT: stored with a new rev (a device that is gone keeps its last name).
    const renamed = [...g.gates].filter(([ieee, gate]) => {
      const entity = this.gatesEntity(ieee);
      return entity && entity.name !== gate.name;
    });
    if (renamed.length) {
      try {
        this.gatesCommit((s) => {
          for (const [ieee] of renamed) {
            const gate = s.gates.get(ieee);
            gate.name = this.gatesEntity(ieee).name;
            gate.rev = this.gatesNextRev(ieee, s);
          }
        });
        if (!full) return; // gatesCommit published what changed
      } catch (e) { this.log('warning', `gates: rename not saved: ${e && e.message}`); }
    }
    for (const [ieee, gate] of g.gates) {
      try {
        const topic = `${ROOT}/gates/${ieee}`;
        const payload = this.gateCopy(gate);
        if (full || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
      } catch (e) { this.log('warning', `gates: ${ieee}: ${e && e.message}`); }
    }
    for (const [ieee, rev] of g.removed) {
      try {
        const topic = `${ROOT}/gates/${ieee}`;
        const payload = JSON.stringify({ v: 1, rev, removed: true });
        if (full || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
      } catch (e) { this.log('warning', `gates: ${ieee}: ${e && e.message}`); }
    }
    try {
      const topic = `${ROOT}/gate/pinhash`;
      const payload = this.gatePinCopy();
      if (full || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
    } catch (e) { this.log('warning', `gates: pinhash: ${e && e.message}`); }
  },

  /** Each broker (re)connect: retained requests come again (not taps), and the copies go out before the state. */
  gatesReconnected() {
    const g = gatesState(this);
    g.quietUntil = Date.now() + GATE_REQUEST_QUIET_MS;
    g.sawOnline = true;
    if (g.adoptOnline) {
      g.adoptOnline = false;
      g.adoptUntil = Math.max(g.adoptUntil, Date.now() + GATE_LATE_ADOPT_MS);
    }
    this.publishGates(true);
    this.publishState();
  },

  /** True while reconcile may still republish [topic] (a second writer would otherwise loop forever). */
  gatesMayBump(topic) {
    const g = gatesState(this);
    const now = Date.now();
    const times = (g.bumps.get(topic) || []).filter((t) => now - t < 60000);
    if (times.length >= GATE_BUMPS_MAX) {
      if (times.length === GATE_BUMPS_MAX) this.log('warning', `gates: ${topic} keeps being overwritten by another client`);
      times.push(now);
      g.bumps.set(topic, times);
      return false;
    }
    times.push(now);
    g.bumps.set(topic, times);
    return true;
  },

  /** A retained copy on the broker: ours, or one to put right. */
  gatesOnCopy(topic, message) {
    const g = gatesState(this);
    const parsed = gateParse(message);
    let ieee = null;
    if (topic.startsWith(`${ROOT}/gates/`)) {
      ieee = topic.slice(`${ROOT}/gates/`.length);
      if (!ieee || ieee.includes('/')) return; // not a gate topic
    }
    // Only revs that +1 keeps counting (a rev of 1e300 would make every
    // later rev the same, and phones confirm a change by a new rev).
    if (parsed && gateRevOk(parsed.rev)) {
      g.seenRev.set(topic, Math.max(g.seenRev.get(topic) || 0, parsed.rev));
    }
    if (!g.ready) {
      // The settle collects what to adopt; nothing is put right before that.
      if (ieee && message && String(message).length) g.adopt.set(ieee, String(message));
      else if (ieee) g.adopt.delete(ieee);
      return;
    }
    const now = Date.now();
    if ((g.recent.get(topic) || []).some((r) => now - r.at < GATE_ECHO_MS && r.s === String(message || ''))) return; // our echo
    if (topic === `${ROOT}/gate/pinhash`) {
      const ours = g.current.get(topic);
      if (ours !== undefined && gateContent(parsed) !== gateContent(gateParse(ours)) && this.gatesMayBump(topic)) this.gatesPut(topic, ours);
      return;
    }
    if (!g.gates.has(ieee) && !g.removed.has(ieee)) {
      // A gate the file doesn't have. A tombstone or an empty message
      // changes nothing. A live copy: soon after a no-file start it is one
      // the broker was slow to hand over, adopted; otherwise it was written
      // by someone else, or left from before a reset: a tombstone.
      if (!parsed || parsed.removed === true) return;
      const late = now < g.adoptUntil;
      try {
        this.gatesCommit((s) => {
          if (late) s.gates.set(ieee, this.gateAdopted(ieee, message, this.gatesNextRev(ieee, s)));
          else s.removed.set(ieee, this.gatesNextRev(ieee, s));
        });
        if (late) { this.log('info', `gates: adopted ${ieee} (late copy) as step-by-step`); this.gatesSeedWatch(ieee); }
      } catch (e) { this.log('warning', `gates: ${ieee}: not saved: ${e && e.message}`); }
      return;
    }
    const ours = g.current.get(topic);
    if (ours === undefined) return;
    if (parsed && gateContent(parsed) === gateContent(gateParse(ours))) {
      // Same content, a higher rev: taken, so a republish never goes back
      // under it (a sane one only, and as rarely as any other put-right).
      const own = gateParse(ours).rev || 0;
      if (gateRevOk(parsed.rev) && parsed.rev > own && parsed.rev <= own + 1000 && this.gatesMayBump(topic)) {
        try {
          this.gatesCommit((s) => {
            if (s.gates.has(ieee)) s.gates.get(ieee).rev = parsed.rev; else s.removed.set(ieee, parsed.rev);
          });
        } catch (e) { this.log('warning', `gates: ${ieee}: not saved: ${e && e.message}`); }
      }
      return;
    }
    // Different, or cleared: ours again, with a rev above everything seen.
    if (!this.gatesMayBump(topic)) return;
    try {
      this.gatesCommit((s) => {
        const rev = this.gatesNextRev(ieee, s);
        if (s.gates.has(ieee)) s.gates.get(ieee).rev = rev; else s.removed.set(ieee, rev);
      });
    } catch (e) { this.log('warning', `gates: ${ieee}: not saved: ${e && e.message}`); }
  },

  // ----- requests -----

  gatesOnMqtt(topic, message) {
    if (topic.startsWith(`${ROOT}/gates/`) || topic === `${ROOT}/gate/pinhash`) return this.gatesOnCopy(topic, message);
    if (topic === `${ROOT}/gate/pin`) return this.gatesRequest(topic, `${ROOT}/gate/pin/result`, message, (r) => this.gatesPin(r));
    const m = /^zigdash\/gate\/([^/]+)\/(mark|press)$/.exec(topic);
    if (!m) return undefined; // results (ours), ping (C7) and anything else
    const ieee = m[1];
    const answerTopic = `${ROOT}/gate/${ieee}/result`;
    if (m[2] === 'mark') return this.gatesRequest(topic, answerTopic, message, (r) => this.gatesMark(ieee, r));
    return this.gatesRequest(topic, answerTopic, message, (r, answer) => this.gatesPress(ieee, r, answer), { sync: true });
  },

  /**
   * One request: dropped in the quiet window after a (re)subscribe, answered
   * once per id (a QoS 1 repeat gets the first answer again), /pin and /mark
   * one at a time. A handler that throws answers `blocked`.
   */
  gatesRequest(topic, answerTopic, message, handle, { sync = false } = {}) {
    const g = gatesState(this);
    const now = Date.now();
    if (now < g.quietUntil) return undefined;
    const r = gateParse(message);
    if (!r || typeof r.id !== 'string' || !r.id || r.id.length > 64) return undefined;
    for (const [id, e] of g.ids) if (now - e.at > GATE_ID_KEEP_MS) g.ids.delete(id);
    const seen = g.ids.get(r.id);
    if (seen) {
      if (seen.answer) this.publishFull(seen.topic, seen.answer, false);
      return undefined;
    }
    const entry = { at: now, topic: answerTopic, answer: null };
    g.ids.set(r.id, entry);
    const answer = (why) => {
      if (entry.answer) return;
      entry.answer = JSON.stringify(why ? { id: r.id, why } : { id: r.id, ok: true });
      this.publishFull(answerTopic, entry.answer, false);
    };
    const failed = (e) => { this.log('warning', `gates: ${topic}: ${e && e.message}`); answer('blocked'); };
    if (sync) {
      try { handle(r, answer); } catch (e) { failed(e); }
      return undefined;
    }
    const run = () => Promise.resolve().then(() => handle(r)).then((why) => answer(why), failed);
    g.queue = g.queue.then(run, run);
    return g.queue;
  },

  /** Wrong PINs from /pin and /mark together: 5 in 60 s lock checks for 60 s. */
  gatesLocked() {
    return Date.now() < gatesState(this).lockedUntil;
  },

  gatesWrongPin() {
    const g = gatesState(this);
    const now = Date.now();
    g.wrongPins = g.wrongPins.filter((t) => now - t < GATE_PIN_LOCK_MS);
    g.wrongPins.push(now);
    if (g.wrongPins.length >= GATE_PIN_TRIES) {
      g.lockedUntil = now + GATE_PIN_LOCK_MS;
      g.wrongPins = [];
    }
  },

  async gatesPinMatches(pin) {
    const p = gatesState(this).pin;
    if (!p || typeof pin !== 'string' || !GATE_PIN_RE.test(pin)) return false;
    const want = Buffer.from(p.hash, 'base64');
    const got = await gatePbkdf2(pin, Buffer.from(p.salt, 'base64'), p.iter);
    return want.length === got.length && require('crypto').timingSafeEqual(want, got);
  },

  /** zigdash/gate/pin {id, old?, new}: a first PIN, or a change with the old one. */
  async gatesPin(r) {
    const g = gatesState(this);
    if (!g.ready || this.gatesLocked()) return 'not_ready';
    if (this.stoppedSelf) return 'stopped';
    if (typeof r.new !== 'string' || !GATE_PIN_RE.test(r.new)) return 'blocked';
    if (g.pin) {
      if (r.old == null) return 'pin_exists';
      if (!(await this.gatesPinMatches(r.old))) { this.gatesWrongPin(); return 'wrong_pin'; }
    } else if (r.old != null) {
      return 'wrong_pin';
    }
    const salt = require('crypto').randomBytes(16);
    const hash = await gatePbkdf2(r.new, salt, GATE_PIN_ITER);
    if (this.stoppedSelf) return 'stopped';
    this.gatesCommit((s) => { s.pin = { salt: salt.toString('base64'), iter: GATE_PIN_ITER, hash: hash.toString('base64') }; });
    this.log('info', 'gates: gate PIN set');
    return null;
  },

  /** zigdash/gate/<ieee>/mark {id, gate | removed:true, pin}. */
  async gatesMark(ieee, r) {
    const g = gatesState(this);
    if (!g.ready || this.gatesLocked()) return 'not_ready';
    if (this.stoppedSelf) return 'stopped';
    if (!g.pin || !(await this.gatesPinMatches(r.pin))) {
      if (g.pin) this.gatesWrongPin();
      return 'wrong_pin';
    }
    if (this.stoppedSelf) return 'stopped';
    const existing = g.gates.get(ieee);
    if (r.removed === true) {
      // The safe direction: stored even when the device is gone or renamed.
      if (existing) {
        this.gatesCommit((s) => {
          const rev = this.gatesNextRev(ieee, s); // before the delete: above the gate's own rev
          s.gates.delete(ieee);
          s.removed.set(ieee, rev);
        });
        g.checks.delete(ieee);
        // The press waiting for an answer gets not_pressed now (the pair
        // is gone anyway); its OFF still fires (always the safe direction).
        const p = g.pending.get(ieee);
        if (p) p.answer('not_pressed');
        this.gatesStopWatch(ieee);
        this.log('info', `gates: ${existing.name || ieee} is no longer a gate`);
      }
      return null;
    }
    const asked = r.gate;
    if (!asked || typeof asked !== 'object') return 'blocked';
    const entity = this.gatesEntity(ieee);
    if (!entity) return 'blocked';
    const endpoint = asked.endpoint == null ? undefined : asked.endpoint;
    if (endpoint !== undefined && (typeof endpoint !== 'string' || !GATE_ENDPOINT_RE.test(endpoint) || endpoint === 'default')) return 'blocked';
    // One gate per device: another gang of a gate's device is refused.
    if (existing && (existing.endpoint || undefined) !== endpoint) return 'blocked';
    if (asked.kind != null && asked.kind !== 'relay') return 'blocked'; // trigger controllers: C6b
    if (this.gatesUsedBy(ieee, entity.name)) return 'blocked';
    const input = asked.input === 'open' ? 'open' : 'step';
    // OPEN only after the guided check pair, and only when the gate isn't
    // OPEN already (a new gate asked OPEN is refused, never stored as step
    // and answered ok); OPEN → step never needs it.
    if (input === 'open' && (!existing || existing.input !== 'open')) {
      const now = Date.now();
      const ok = (g.checks.get(ieee) || []).filter((t) => now - t < GATE_PAIR_MS);
      if (ok.length < 2) return 'check_expired';
    }
    this.gatesCommit((s) => {
      s.gates.set(ieee, {
        rev: this.gatesNextRev(ieee, s),
        ieee,
        ...(endpoint ? { endpoint } : {}),
        name: entity.name,
        input,
        kind: 'relay',
        sensor: gateSensor(asked.sensor),
        pressSeconds: gatePressSeconds(asked.pressSeconds),
        by: typeof r.from === 'string' ? r.from.slice(0, 64) : null,
        at: this.clock().toISOString(),
      });
      s.removed.delete(ieee);
    });
    this.gatesSeedWatch(ieee);
    this.log('info', `gates: ${entity.name} marked (${input})`);
    return null;
  },

  /**
   * True when a loaded rule sends to the device, by ieee or by a /set topic
   * under its name or ieee (with or without an endpoint), or a Zigbee group
   * contains it. Marking waits until they are removed. Groups that can't be
   * read count as "in a group" (blocked), never as "none".
   */
  gatesUsedBy(ieee, name) {
    const base = this.base();
    const lower = String(ieee).toLowerCase();
    const targets = (topic) => {
      if (typeof topic !== 'string' || !topic.endsWith('/set')) return false;
      for (const who of [name, ieee]) {
        const prefix = `${base}/${who}/`;
        if (topic === `${prefix}set`) return true;
        if (topic.startsWith(prefix) && !topic.slice(prefix.length, -'/set'.length).includes('/')) return true;
      }
      return false;
    };
    for (const rule of this.rules.values()) {
      const commands = rule && rule.action && Array.isArray(rule.action.commands) ? rule.action.commands : [];
      for (const c of commands) {
        if (c && typeof c.ieee === 'string' && c.ieee.toLowerCase() === lower) return true;
        if (c && targets(c.topic)) return true;
      }
    }
    try {
      const it = this.zigbee && typeof this.zigbee.groupsIterator === 'function' ? this.zigbee.groupsIterator() : [];
      for (const group of it) {
        if (gateGroupMembers(group).some((m) => String(m).toLowerCase() === lower)) return true;
      }
    } catch (e) {
      this.log('warning', `gates: groups unreadable: ${e && e.message}`);
      return true;
    }
    return false;
  },

  /** zigdash/gate/<ieee>/press: C6a takes the setup's guided check only. */
  gatesPress(ieee, r, answer) {
    const g = gatesState(this);
    if (r.check !== true) return answer('unsupported');
    if (!g.ready) return answer('not_ready');
    if (this.stoppedSelf) return answer('stopped');
    const gate = g.gates.get(ieee);
    if (!gate || gate.kind !== 'relay') return answer('blocked');
    const entity = this.gatesEntity(ieee);
    if (!entity) return answer('blocked');
    const now = Date.now();
    if (now - (g.lastPress.get(ieee) || 0) < GATE_BUSY_MS) return answer('busy');
    g.lastPress.set(ieee, now);
    const key = gate.endpoint ? `state_${gate.endpoint}` : 'state';
    // A press still waiting (3.0–3.5 s old) gets its answer now.
    const old = g.pending.get(ieee);
    if (old) old.answer('not_pressed');
    const pending = {
      offSent: false,
      answer: (why) => {
        clearTimeout(pending.timer);
        if (g.pending.get(ieee) === pending) g.pending.delete(ieee);
        if (!why) {
          const checks = (g.checks.get(ieee) || []).filter((t) => Date.now() - t < GATE_PAIR_MS);
          checks.push(Date.now());
          g.checks.set(ieee, checks);
        }
        answer(why);
      },
    };
    pending.timer = this.gatesTimeout(() => pending.answer('not_pressed'), GATE_ANSWER_MS);
    g.pending.set(ieee, pending);
    // Layer 3: one OFF per gate, replaced by each press, whatever the answer.
    const prev = g.offTimers.get(ieee);
    if (prev) clearTimeout(prev.timer);
    g.offTimers.set(ieee, {
      key,
      timer: this.gatesTimeout(() => {
        g.offTimers.delete(ieee);
        pending.offSent = true;
        this.gatesSend(ieee, key, 'OFF');
      }, (gate.pressSeconds + 1) * 1000),
    });
    // Its own path, not send(): the rule guards (C6b) never block a press.
    // Plain ON: on_time waits for the bench (layers 1 and 3 end the press).
    this.mqtt.onMessage(`${this.base()}/${entity.name}/set`, Buffer.from(JSON.stringify({ [key]: 'ON' })));
    this.log('info', `gates: ${entity.name} pressed (guided check)`);
    return undefined;
  },

  /** Switches [key] of the gate's device; an OFF is remembered so its report isn't taken for a press. */
  gatesSend(ieee, key, value) {
    const entity = this.gatesEntity(ieee);
    if (!entity) return;
    if (value === 'OFF') gatesState(this).lastOff.set(ieee, Date.now());
    this.mqtt.onMessage(`${this.base()}/${entity.name}/set`, Buffer.from(JSON.stringify({ [key]: value })));
  },

  // ----- device reports -----

  /** The keys of [gate]'s switch: `state_<ep>`, or `state` and every `state_*` for a whole device. */
  gateKeys(gate, payload) {
    if (gate.endpoint) return [`state_${gate.endpoint}`];
    return Object.keys(payload).filter((k) => k === 'state' || k.startsWith('state_'));
  },

  /**
   * Presses' answers and the watchdog, from the event's `payload` (what this
   * report or command set). Never `message`: with cache_state on (the
   * default) it is the whole cached state, which every power or linkquality
   * report repeats (Zigbee2MQTT 2.x controller.ts publishEntityState).
   */
  gatesOnDevice(data) {
    const g = gatesState(this);
    const entity = data && data.entity;
    if (!entity || typeof entity.isDevice !== 'function' || !entity.isDevice()) return;
    const gate = g.gates.get(entity.ieeeAddr);
    const payload = data.payload;
    if (!gate || !payload || typeof payload !== 'object') return;
    const keys = this.gateKeys(gate, payload).filter((k) => k in payload);
    if (!keys.length) return;
    const p = g.pending.get(entity.ieeeAddr);
    if (p) {
      const values = keys.map((k) => String(payload[k]).toUpperCase());
      // ON at any time; OFF only before this press's own OFF went out and
      // not right after any hub OFF (a previous press's, or the watchdog's),
      // so the echo of an OFF never answers a press that didn't land.
      const ownOffEcho = Date.now() - (g.lastOff.get(entity.ieeeAddr) || -Infinity) < GATE_OWN_OFF_MS;
      if (values.includes('ON') || (values.includes('OFF') && !p.offSent && !ownOffEcho)) p.answer(null);
    }
    for (const k of keys) this.gatesWatch(gate, k, String(payload[k]).toUpperCase());
  },

  /**
   * Layer 3 for every ON: a change to ON starts one timer (a repeated ON
   * doesn't restart it); OFF clears it. When it fires the hub sends OFF and
   * keeps sending it, every pressSeconds + 2 s, until an OFF report comes
   * (an OFF lost on a busy mesh is sent again), up to 5 times; after that
   * the next ON report starts it all again.
   */
  gatesWatch(gate, key, value) {
    const g = gatesState(this);
    const id = `${gate.ieee}|${key}`;
    const w = g.watch.get(id) || { on: false, timer: null, tries: 0 };
    g.watch.set(id, w);
    const every = (gate.pressSeconds + 2) * 1000;
    const fire = () => {
      w.timer = null;
      const now = g.gates.get(gate.ieee);
      if (!now || !w.on) return;
      w.tries += 1;
      this.log('warning', `gates: ${now.name || gate.ieee}: press stuck, ended by the hub${w.tries > 1 ? ` (try ${w.tries})` : ''}`);
      this.gatesSend(gate.ieee, key, 'OFF');
      if (w.tries < GATE_WATCH_TRIES) w.timer = this.gatesTimeout(fire, every);
      else w.on = false; // out of tries: the next ON report (a relay back on the mesh) starts over
    };
    if (value === 'ON') {
      if (w.on) return; // a repeated ON doesn't restart it
      w.on = true;
      w.tries = 0;
      w.timer = this.gatesTimeout(fire, every);
    } else if (value === 'OFF') {
      w.on = false;
      w.tries = 0;
      clearTimeout(w.timer);
      w.timer = null;
    }
  },

  gatesStopWatch(ieee) {
    const g = gatesState(this);
    for (const [id, w] of g.watch) {
      if (id.startsWith(`${ieee}|`)) { clearTimeout(w.timer); g.watch.delete(id); }
    }
  },

  /** A gate key already ON in Zigbee2MQTT's state cache starts the watchdog (at start, adopt, mark). */
  gatesSeedWatch(only) {
    const g = gatesState(this);
    for (const [ieee, gate] of g.gates) {
      if (only && ieee !== only) continue;
      let cached;
      try {
        const entity = this.gatesEntity(ieee);
        if (entity && this.stateCache && typeof this.stateCache.get === 'function') cached = this.stateCache.get(entity);
      } catch (_) { cached = undefined; }
      if (!cached || typeof cached !== 'object') continue;
      for (const k of this.gateKeys(gate, cached)) {
        if (k in cached) this.gatesWatch(gate, k, String(cached[k]).toUpperCase());
      }
    }
  },
});

/** IEEE addresses of a Zigbee2MQTT group's member devices (throws when the group can't be read). */
function gateGroupMembers(group) {
  const out = [];
  const members = group && group.zh && Array.isArray(group.zh.members) ? group.zh.members : [];
  for (const ep of members) {
    const ieee = typeof ep.getDevice === 'function' ? ep.getDevice().ieeeAddr : ep.deviceIeeeAddress;
    if (typeof ieee === 'string' && !out.includes(ieee)) out.push(ieee);
  }
  return out;
}

/** A rev that +1 still changes: a safe integer well below 2^53. */
function gateRevOk(rev) {
  return Number.isSafeInteger(rev) && rev >= 0 && rev < 2 ** 52;
}

function gateSensor(s) {
  if (!s || typeof s !== 'object' || typeof s.ieee !== 'string' || typeof s.property !== 'string') return null;
  const v = s.closedValue;
  return { ieee: s.ieee, property: s.property, closedValue: v === undefined ? null : v };
}

function gatePressSeconds(v) {
  return typeof v === 'number' && Number.isFinite(v) ? Math.min(3, Math.max(0.5, v)) : 1;
}

/** PBKDF2-HMAC-SHA256, 32 bytes, off the event loop. */
function gatePbkdf2(pin, salt, iter) {
  return new Promise((resolve, reject) => {
    require('crypto').pbkdf2(pin, salt, iter, 32, 'sha256', (e, key) => (e ? reject(e) : resolve(key)));
  });
}

ZigDashEngine.gates = { GATES_FILE, gateCanonical, gateOnline, gatePbkdf2 };
