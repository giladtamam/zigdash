// ---------- ZigGate: the Engine owns the gates (C6a: setup; C6b: guards and presses) ----------
//
// Appended to hub/src/engine.js by hub/build.mjs (before chat.js); it shares
// that file's scope (ROOT, ZigDashEngine) and adds itself by wrapping a few of
// the class's methods, as chat.js does. Spec: docs/design/gate-press.md §3.1–
// §3.4b; what each step builds: the C6a scope (v3.1) and the C6b scope (v2).
//
// The file zigdash-gates.json in the data folder is the truth:
//   {v:1, gates:{<ieee>: gate}, removed:{<ieee>: rev}, pin:{salt, iter, hash}|null}
//   (a gate also keeps `from`, the phone that set it up, in the file only)
// and the Engine publishes read-only retained copies of it:
//   zigdash/gates/<ieee>   {v:1, rev, ieee, endpoint?, name, input, kind, sensor, pressSeconds, by, at}
//                          or a tombstone {v:1, rev, removed:true}
//   zigdash/gate/pinhash   {v:1, salt, iter, hash} (base64) or {v:1, none:true}
//   zigdash/gate/<id>/state  a Shelly gate's {v:1, output, input, online, at}
//                          (each true, false or null until heard; `at` hub ms of
//                          the last change), cleared when it is no longer a gate
// Phones ask:
//   zigdash/gate/pin           {id, old?, new}        -> zigdash/gate/pin/result        at home only
//   zigdash/gate/<ieee>/mark   {id, gate|removed, pin} -> zigdash/gate/<ieee>/result     at home only
//   zigdash/gate/<ieee>/press  {id, at, expect, check?, from?} -> zigdash/gate/<ieee>/result
//   zigdash/gate/ping          {id, from}             -> zigdash/gate/pong {id, hub}
//   zigdash/gate/phones/set    {id, from, n?, alerts?, notify?} -> zigdash/gate/phones/result  at home only
// Answers are {id, ok:true} or {id, why} (a press's with `hub`, the hub's
// clock), never retained, never mirrored; a request that came sealed through
// the relay is answered sealed (remoteSendLive), a /mark or /pin with not_home.
// A press is pressed only through the Engine's own path (§3.3): every other
// way to a gate is refused, whatever sends it: sealed /set (remoteDown),
// rules (loaded and at run time), Chat. Only a phone on the home network
// sending the relay's /set itself gets past (layers 1 and 3 still end it).
//
// Every change is written to the file first and taken into memory only once
// the write succeeded, so what is published is always what a restart loads.
// Nothing here counts toward CRASH_LIMIT: a gate problem never stops the rules.
//
// A gate's key is a Zigbee ieee, or for kind `shelly` (a Shelly 1 Gen4 on the
// same broker, Gen2+ RPC over MQTT) the Shelly's id: a press is Switch.Set
// {id:0, on:true, toggle_after: pressSeconds} on zg/<id>/rpc at QoS 0, never
// retained, answered on zigdash/gate/shelly/rpc (the request's `src`). Its
// sensor is its own input:0, heard only from the Shelly: Input.GetStatus
// replies (polled every 60 s, as it notifies only on a change) and
// NotifyStatus on zg/<id>/events/rpc; zg/<id>/online (its Last Will) false
// means every press answers cant_reach, and a press in flight `unconfirmed`.
// It must never stay on: until its Switch.GetConfig {id:0} has been read
// since this Engine started and says auto_off true, auto_off_delay =
// pressSeconds, initial_state "off" and in_mode "detached", every press
// answers why the gate is out of service (shelly_unchecked, or the first
// field that drifted: shelly_auto_off, shelly_auto_off_delay,
// shelly_initial_state, shelly_in_mode). Read with it, every time, and
// checked in this order after it: nothing else may switch the Shelly or
// reach it (Cloud.GetConfig enable false, BLE.GetConfig rpc.enable false,
// Matter.GetConfig enable false, MQTT.GetConfig enable_control false;
// Script.List, Schedule.List and Webhook.List empty), else shelly_cloud,
// shelly_ble, shelly_matter, shelly_mqtt_control, shelly_scripts,
// shelly_schedules or shelly_webhooks. The Engine writes auto_off_delay
// alone (Switch.SetConfig), only when a mark gives the gate a new press
// length; a field that drifted, or anything above, is never put right by
// the Engine. Its sensor is always its input:0: a mark's or a copy's
// sensor ieee and property are replaced (only closedValue, a boolean, is kept).
// The app can't see a Shelly in Zigbee2MQTT's device list: its /state (above)
// says what the hub last heard, published on every change of its output
// (NotifyStatus switch:0), input or online, and mirrored like every copy. It
// is only ever written: a /state heard on the broker (ours or not) is dropped.
//
// History and notices (H1, docs/design/ziggate-history.md; the part below the
// guards): the last 300 gate events in zigdash-gate-log.json, published
// retained (and mirrored) as
//   zigdash/gate/log      {v:1, at, e:[entry]}  oldest first, in the order written
//   zigdash/gate/phones   {<phone id>: {n?, alerts?, notify, seen}}
// and gate notices through the Alerts flow's push, one phone at a time.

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
const GATE_LATE_MS = 10000; // a press whose `at` (hub time) is older than this is late
const GATE_AHEAD_MS = 2000; // ...and one this far ahead of the hub's clock too
const GATE_IV_KEEP_MS = 10 * 60000; // sealed commands' IVs, against replays
const GATE_IV_MAX = 5000;
const GATE_PINGS_PER_SECOND = 10; // in all; one a second per phone (`from`)
const GATE_SENSOR_MS = 3 * 3600000; // a sensor is fresh this long after the hub last heard it (DIY)
// Approved sensor models: Zigbee2MQTT model id -> fresh window in ms (2x the
// check-in interval H0 measures for each). Empty until H0 has measured them.
const GATE_SENSOR_WINDOWS = {};
const GATE_LOG_FILE = 'zigdash-gate-log.json';
const GATE_LOG_MAX = 300;
const GATE_LOG_WRITE_MS = 60000; // the file at most once a minute (and on stop): SMHUB flash
const GATE_LOG_PUBLISH_MS = 2000; // the retained log at most every 2 s
const GATE_LOG_PASS_EVERY = 10; // the unchanged log in every 10th 30 s pass (~5 min); a change or a broker connect sends it at once
const GATE_LOG_LATE_MS = 10000; // a copy from before that comes this long after the 2 s window is still taken back
const GATE_REFUSED_ROW_MS = 10000; // one may_be_open row per gate and phone in this long
const GATE_STOP_WRITE_MS = 3000; // stop() waits this long at most for a batched write in flight (a hung fsync)
const GATE_LOG_SEALED_MAX = 60 * 1024; // the retained log once sealed: under the relay's 64 KB
const GATE_OPENED_BY_MS = 60000; // an opening this soon after a press is that press's
const GATE_LEFT_OPEN_MS = 5 * 60000; // D3: fixed
const GATE_OPENED_NOTICE_MS = 30000; // one gateOpened per gate (a photocell re-opens)
const GATE_PHONES_MAX = 50;
const GATE_NAME_MAX = 24;
const GATE_PHONE_RE = /^[A-Za-z0-9_-]{1,64}$/; // a gate phone id, and a phone's id in the Alerts config
const GATE_HOW_RE = /^[a-z_]{1,16}$/; // app, widget, qs, nfc, shortcut, controls, car (the app names them)
const GATE_LOG_KINDS = new Set(['p', 'x', 'o', 'c', 'l']);
const GATE_SHELLY_RE = /^shelly[a-z0-9]+-[0-9a-f]{12}$/; // a Shelly's id: <model>-<mac>
const GATE_SHELLY_BASE = 'zg'; // a Shelly gate's MQTT topic_prefix is zg/<id>
const GATE_SHELLY_SRC = `${ROOT}/gate/shelly`; // the Engine's RPC `src`: answers come on <src>/rpc
const GATE_SHELLY_SWITCH = 'switch:0'; // a Shelly gate's key in the OFF timers (Shelly's component name)
const GATE_SHELLY_INPUT = 'input:0'; // a Shelly gate's sensor: its own wired input (Shelly's component name)
const GATE_SHELLY_POLL_MS = 60000; // Input.GetStatus: a Shelly notifies its input only on a change
const GATE_SHELLY_SENSOR_MS = 3 * 60000; // its input is fresh this long after its last reply or notice
const GATE_SHELLY_ONLINE_MAX = 200; // Shellies whose online is kept, gate or not yet (its retained copy comes once, at subscribe)
// What a Shelly gate's Switch.GetConfig {id:0} must say, besides auto_off_delay = pressSeconds.
const GATE_SHELLY_CONFIG = { auto_off: true, initial_state: 'off', in_mode: 'detached' };
// What else a Shelly gate's check reads, in the order a drift is reported:
// [method, why, drifted(result)]: true, false, or undefined when unreadable.
const gateFlag = (v) => (typeof v === 'boolean' ? v : undefined);
const gateAny = (v) => (Array.isArray(v) ? v.length > 0 : undefined);
const GATE_SHELLY_HARDENING = [
  ['Cloud.GetConfig', 'shelly_cloud', (r) => gateFlag(r.enable)],
  ['BLE.GetConfig', 'shelly_ble', (r) => gateFlag(r.rpc && r.rpc.enable)],
  ['Matter.GetConfig', 'shelly_matter', (r) => gateFlag(r.enable)],
  ['MQTT.GetConfig', 'shelly_mqtt_control', (r) => gateFlag(r.enable_control)],
  ['Script.List', 'shelly_scripts', (r) => gateAny(r.scripts)],
  ['Schedule.List', 'shelly_schedules', (r) => gateAny(r.jobs)],
  ['Webhook.List', 'shelly_webhooks', (r) => gateAny(r.hooks)],
];
// Every read of a Shelly gate's check, in the order its verdict is taken.
const GATE_SHELLY_READS = ['Switch.GetConfig', ...GATE_SHELLY_HARDENING.map(([method]) => method)];
// A config_changed of these components has the check read again.
const GATE_SHELLY_WATCHED = new Set([GATE_SHELLY_SWITCH, 'cloud', 'ble', 'matter', 'mqtt']);
const GATE_SHELLY_SUBS = [`${GATE_SHELLY_BASE}/+/online`, `${GATE_SHELLY_BASE}/+/events/rpc`];

const gateBase = {
  start: ZigDashEngine.prototype.start,
  stop: ZigDashEngine.prototype.stop,
  onMqtt: ZigDashEngine.prototype.onMqtt,
  onDevice: ZigDashEngine.prototype.onDevice,
  onPublished: ZigDashEngine.prototype.onPublished,
  command: ZigDashEngine.prototype.command,
  send: ZigDashEngine.prototype.send,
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
      // ieee -> the last press that sent an ON, {i, at, from, n, h, a, e, used}:
      // ziggate-history.md's `lastPress` (the map above is the busy check's).
      lastPressRec: new Map(),
      hist: {
        e: [], // the log, oldest first
        i: 0, // the last press counter given out
        phones: new Map(), // phone id -> {n?, alerts?, notify, seen}
        at: 0, // hub ms of the log's last change
        loaded: 0, // entries from the file (the retained copy's newer ones go after them)
        fileLast: null, // the file's last entry (JSON), to find it in the retained copy
        taken: { log: false, phones: false }, // the retained copies from before were taken back
        dirty: false,
        writeTimer: null,
        pubTimer: null,
        pubAt: 0,
        leftOpen: new Map(), // ieee -> timer
        // ieee -> {key, v}: the sensor value history compares against, apart
        // from the guards' (g.sensors), so a re-mark can drop it alone.
        base: new Map(),
        openedAt: new Map(), // ieee -> time of its last gateOpened notice
        refusedAt: new Map(), // `${ieee}|${phone}` -> time of its last x row
        foreign: false,
        stopped: false, // stop() began: nothing here arms a timer or sends any more
        version: 0, // counts changes, so a write knows whether one came in meanwhile
        writing: null, // the async write in flight (stop waits for it)
        renaming: null, // its rename, once issued: stop always lets it land before its own write
        writes: 0, // numbers each async write's own temp file
        gen: 0, // a batched write renames only if this is unchanged since it began (start and stop's last write move it on)
        takenBy: { log: null, phones: null }, // 'copy' or 'timer'
        lateUntil: 0, // taken by the timer: a copy from before still merges until then
        passes: 0,
      },
      lastOff: new Map(), // ieee -> time the hub last sent OFF
      // The last Shelly RPC request id; a random start, so an answer from before a restart matches no press.
      rpcId: require('crypto').randomInt(2 ** 30),
      shellyOnline: new Map(), // shelly id -> its zg/<id>/online, true or false (also before it is a gate)
      shellySeen: new Map(), // shelly id -> when the hub last heard its input (a reply or a NotifyStatus)
      shellyPolls: new Map(), // rpc id -> {id, at, method}: an Input.GetStatus or Switch.GetStatus waiting for its reply
      shellyPoll: null, // the next poll's timer
      // shelly id -> {why, delay, from, reads, read}: why its gate is out of
      // service (null: its config was read and is safe), whether its
      // auto_off_delay is still to be written (its press length changed, and
      // no SetConfig was answered yet), the first RPC id whose reply counts
      // (older ones may predate a change), each read's verdict since then
      // (method -> why or null), and the last verdict (for the log).
      shellyConfig: new Map(),
      shellyAsks: new Map(), // rpc id -> {id, method, at}: a config read or Switch.SetConfig waiting for its reply
      shellyState: new Map(), // shelly id -> {output, input, online, at}: what its zigdash/gate/<id>/state says
      checks: new Map(), // ieee -> times of ok check presses
      pending: new Map(), // ieee -> the press waiting for its report
      offTimers: new Map(), // ieee -> {timer, key}: the hub's OFF for the last press
      watch: new Map(), // `${ieee}|${key}` -> {on, timer, tries}
      startedAt: 0, // a press sealed (`at`) before this Engine started is late
      stopping: false, // stop() began (gatesStopBegin): presses and phones/set answer stopped
      ivs: new Map(), // IV (hex) of every sealed command opened -> when, oldest first
      pings: [], // {at, from} answered in the last second
      sensors: new Map(), // `${ieee}|${property}` -> a gate sensor's last value
      refused: new Map(), // rule id -> a rule kept out because it sends to a gate
      timers: [],
      queue: Promise.resolve(), // /pin and /mark one at a time
    };
  }
  return engine.gates;
}

ZigDashEngine.prototype.start = async function () {
  const g = gatesState(this);
  g.startedAt = Date.now();
  g.stopping = false;
  // Every Shelly gate's config is read again after a start (a press length still to be written stays so).
  for (const c of g.shellyConfig.values()) this.gatesShellyUnknown(c); // a reply to a read from before the stop no longer counts
  try { this.gatesReadLog(); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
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
  for (const filter of [`${ROOT}/gates/#`, `${ROOT}/gate/#`, ...GATE_SHELLY_SUBS]) {
    const sub = this.mqtt.subscribe(filter);
    if (sub && typeof sub.catch === 'function') sub.catch((e) => this.log('warning', `gates: subscribe: ${e && e.message}`));
  }
  // The broker hands the retained log and phones over with the subscribe;
  // ours go out once those were taken back, or after the same 2 s.
  g.timers.push(this.gatesTimeout(() => this.gatesHistoryTake(), GATE_REQUEST_QUIET_MS));
  if (g.ready) {
    this.gatesSeedWatch();
    this.gatesShellyPollAll();
    this.gatesShellyCheckAll();
  }
};

// Everything up to the first await is synchronous: the OFFs, then every
// timer, then history's (gatesHaltHistory); the last file write waits until
// after the unsubscribes, at most 3 s for a write in flight.
ZigDashEngine.prototype.stop = async function () {
  const g = gatesState(this);
  this.gatesStopBegin(); // chat.js's stop() already did, before its own await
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
  clearTimeout(g.shellyPoll);
  g.shellyPoll = null;
  // A press still waiting for its relay's report gets its answer now (its
  // OFF went out above), before history halts, so its row is logged.
  for (const p of [...g.pending.values()]) {
    try { p.answer('not_pressed'); } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
  }
  g.pending.clear();
  try { this.gatesHaltHistory(); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
  for (const filter of [`${ROOT}/gates/#`, `${ROOT}/gate/#`, ...GATE_SHELLY_SUBS]) {
    try { await this.mqtt.unsubscribe(filter); } catch (_) {}
  }
  try { await this.gatesStopHistory(); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
  return gateBase.stop.call(this);
};

ZigDashEngine.prototype.onMqtt = function (data) {
  if (data && typeof data.topic === 'string' &&
      (data.topic.startsWith(`${ROOT}/gates/`) || data.topic.startsWith(`${ROOT}/gate/`))) {
    try { return this.gatesOnMqtt(data.topic, data.message); } catch (e) { this.log('warning', `gates: ${e && e.message}`); return undefined; }
  }
  // A Shelly gate's online and notices; the base still sees them, as before.
  if (data && typeof data.topic === 'string' && data.topic.startsWith(`${GATE_SHELLY_BASE}/`)) {
    try { this.gatesOnShelly(data.topic, data.message); } catch (e) { this.log('warning', `gates: ${e && e.message}`); }
  }
  const out = gateBase.onMqtt.call(this, data);
  // A rule the base just loaded that sends to a gate is kept out (validateRule
  // is a module function with no Engine to ask). A bad rule threw above and
  // changed nothing.
  const rules = `${ROOT}/${PREFIX}/rules/`;
  if (data && typeof data.topic === 'string' && data.topic.startsWith(rules)) {
    try { this.gatesCheckRule(data.topic.slice(rules.length)); } catch (e) { this.log('warning', `gates: rule: ${e && e.message}`); }
  }
  return out;
};

// The guards on the way to Zigbee2MQTT: rules (send() and command(), their
// offAfter timers too) and Chat's set_device (command()). A command to a gate
// is never sent; during the no-file settle nothing is (dropped, not held: a
// late delivery is worse than a lost one). The run counts it unsent.
ZigDashEngine.prototype.command = function (ieee, payload) {
  if (this.gatesRefuseLog({ ieee }, `command to ${ieee}`)) return false;
  return gateBase.command.call(this, ieee, payload);
};

ZigDashEngine.prototype.send = function (c) {
  if (c && !c.ieee && this.gatesRefuseLog({ topic: c.topic }, `command to ${c.topic}`)) return false;
  return gateBase.send.call(this, c); // by ieee: through command() above
};

/**
 * A sealed command from a phone away, with the gate checks in front of
 * engine.js's own (gate-press.md §3.3): a replayed seal, a hub seal fed back,
 * the hub-time ping (exempt from the 5-minute age check: it changes nothing),
 * gate requests decided right here, then the guards on /set. Anything that
 * passes goes on as before. A check that throws drops the command.
 */
ZigDashEngine.prototype.remoteDown = function (payload) {
  const msg = unseal(this.remote.key, payload);
  if (!msg || typeof msg !== 'object') return;
  let go = false;
  try { go = this.gatesDown(msg, payload); } catch (e) { this.log('warning', `gates: remote: ${e && e.message}`); }
  if (go) this.remoteApply(msg);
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
  /**
   * The very start of stop() (chat.js's stop() calls it before its first
   * await): from here a press or a phones/set is answered `stopped`, never
   * acted on, while stop() still awaits its unsubscribes and the listeners
   * are still there.
   */
  gatesStopBegin() {
    gatesState(this).stopping = true;
  },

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
    this.gatesRecheckRules();
  },

  gatesLoad(j) {
    const g = gatesState(this);
    for (const [ieee, gate] of Object.entries(j.gates || {})) {
      // `from` came after v:1 (the format stays 1: older Engines load v === 1 only).
      if (!gate || typeof gate !== 'object') continue;
      const sensor = gate.kind === 'shelly' ? gateShellySensor(ieee, gate.sensor) : gate.sensor;
      g.gates.set(ieee, { ...gate, sensor, from: gatePhoneId(gate.from) || null });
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
   * never a plain switch. A Shelly gate stays one (its key a Shelly id), with
   * the copy's name and no endpoint.
   */
  gateAdopted(ieee, raw, rev) {
    const c = gateParse(raw);
    const readable = c && typeof c === 'object' ? c : {};
    const shelly = readable.kind === 'shelly' && GATE_SHELLY_RE.test(ieee);
    const entity = shelly ? null : this.gatesEntity(ieee);
    const endpoint = !shelly && typeof readable.endpoint === 'string' && GATE_ENDPOINT_RE.test(readable.endpoint) &&
      readable.endpoint !== 'default' ? readable.endpoint : undefined;
    return {
      rev,
      ieee,
      ...(endpoint ? { endpoint } : {}),
      name: entity ? entity.name : (typeof readable.name === 'string' ? readable.name : ''),
      input: 'step',
      kind: shelly ? 'shelly' : readable.kind === 'trigger' ? 'trigger' : 'relay',
      sensor: shelly ? gateShellySensor(ieee, readable.sensor) : gateSensor(readable.sensor),
      pressSeconds: gatePressSeconds(readable.pressSeconds),
      by: null,
      from: null,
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
    this.gatesShellyPollAll();
    this.gatesShellyCheckAll();
    this.gatesRecheckRules(); // the rules loaded during the settle
    this.publishState();
  },

  // ----- the copies -----

  /** The gate's Zigbee device, or null. A Shelly gate has none: its id must never resolve as a friendly name. */
  gatesEntity(ieee) {
    const gate = gatesState(this).gates.get(ieee);
    if (gate && gate.kind === 'shelly') return null;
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

  /**
   * Publishes one retained copy with skipReceive off (else Zigbee2MQTT would
   * drop every later message on it), and mirrors it to away phones: only our
   * own copies (never one heard from someone else), only when it changed (the
   * 30 s pass doesn't resend it), kept in `mirrored` so a reconnect does.
   */
  gatesPut(topic, payload) {
    const g = gatesState(this);
    g.current.set(topic, payload);
    const now = Date.now();
    const recent = (g.recent.get(topic) || []).filter((r) => now - r.at < GATE_ECHO_MS);
    recent.push({ h: gateHash(payload), at: now }); // a hash: the log is ~25 KB a copy
    g.recent.set(topic, recent);
    this.publishFull(topic, payload, true, true);
    if (this.mirrored.get(topic) !== payload) {
      this.mirrored.set(topic, payload);
      this.remoteForward(topic, payload);
    }
  },

  /**
   * Every gate, tombstone and the PIN hash; [full] republishes even what
   * hasn't changed (the 30 s pass and each broker connect: a broker that
   * restarted lost its retained messages and tells the Engine nothing).
   */
  publishGates(full, pass = false) {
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
    this.gatesPublishShellyStates(full);
    try {
      const topic = `${ROOT}/gate/pinhash`;
      const payload = this.gatePinCopy();
      if (full || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
    } catch (e) { this.log('warning', `gates: pinhash: ${e && e.message}`); }
    this.gatesPublishHistory(full, pass);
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
    // A Shelly's config_changed sent while the hub's broker was away was lost: read every config again.
    if (g.ready) this.gatesShellyCheckAll();
  },

  /** True when [message] on [topic] is one of our own copies of the last minute, heard back. */
  gatesOurEcho(topic, message) {
    const now = Date.now();
    const recent = gatesState(this).recent.get(topic);
    if (!recent) return false;
    const h = gateHash(String(message || ''));
    return recent.some((r) => now - r.at < GATE_ECHO_MS && r.h === h);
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
    if (this.gatesOurEcho(topic, message)) return; // our echo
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

  /** A request from a phone at home (or one of our own answers and copies, heard back). */
  gatesOnMqtt(topic, message) {
    if (topic === `${GATE_SHELLY_SRC}/rpc`) return this.gatesShellyAnswer(message);
    if (/^zigdash\/gate\/[^/]+\/state$/.test(topic)) return undefined; // only ever written (ours, or a forgery)
    if (topic.startsWith(`${ROOT}/gates/`) || topic === `${ROOT}/gate/pinhash`) return this.gatesOnCopy(topic, message);
    if (topic === `${ROOT}/gate/log` || topic === `${ROOT}/gate/phones`) return this.gatesOnHistoryCopy(topic, message);
    if (topic === `${ROOT}/gate/ping`) return this.gatesPing(message, false);
    return this.gatesAsk(topic, message, false);
  },

  /** /pin, /mark, /press and phones/set, at home or [sealed] through the relay (where all but /press answer not_home). */
  gatesAsk(topic, message, sealed) {
    const opts = { sealed };
    if (topic === `${ROOT}/gate/pin`) {
      return this.gatesRequest(topic, `${ROOT}/gate/pin/result`, message, (r) => (sealed ? 'not_home' : this.gatesPin(r)), opts);
    }
    if (topic === `${ROOT}/gate/phones/set`) {
      return this.gatesRequest(topic, `${ROOT}/gate/phones/result`, message, (r) => (sealed ? 'not_home' : this.gatesPhonesSet(r)), opts);
    }
    const m = /^zigdash\/gate\/([^/]+)\/(mark|press)$/.exec(topic);
    if (!m) return undefined; // results and pongs (ours) and anything else
    const ieee = m[1];
    const answerTopic = `${ROOT}/gate/${ieee}/result`;
    if (m[2] === 'mark') return this.gatesRequest(topic, answerTopic, message, (r) => (sealed ? 'not_home' : this.gatesMark(ieee, r)), opts);
    return this.gatesRequest(topic, answerTopic, message, (r, answer) => this.gatesPress(ieee, r, answer, sealed), { ...opts, sync: true, hub: true });
  },

  /**
   * One request: answered once per id (a QoS 1 repeat gets the first answer
   * again, the way the repeat came), /pin and /mark one at a time. A handler
   * that throws answers `blocked`. In the quiet window after a (re)subscribe
   * a request at home is a retained one handed over again, not a tap: dropped,
   * its id kept so the same request played later still does nothing. Sealed
   * requests are never retained and skip it; their answers go back sealed.
   * [hub]: answers carry the hub's clock (press results).
   */
  gatesRequest(topic, answerTopic, message, handle, { sync = false, sealed = false, hub = false } = {}) {
    const g = gatesState(this);
    const now = Date.now();
    const r = gateParse(message);
    if (!r || typeof r.id !== 'string' || !r.id || r.id.length > 64) return undefined;
    for (const [id, e] of g.ids) if (now - e.at > GATE_ID_KEEP_MS) g.ids.delete(id);
    const reply = (to, body) => (sealed ? this.remoteSendLive(to, body) : this.publishFull(to, body, false));
    const seen = g.ids.get(r.id);
    // A clock set back would leave `quietUntil` far ahead: the window is never longer than its 2 s.
    if (!sealed && now < g.quietUntil && g.quietUntil - now <= GATE_REQUEST_QUIET_MS) {
      if (!seen) g.ids.set(r.id, { at: now, topic: answerTopic, answer: null });
      return undefined;
    }
    if (seen) {
      if (seen.answer) reply(seen.topic, seen.answer);
      return undefined;
    }
    const entry = { at: now, topic: answerTopic, answer: null };
    g.ids.set(r.id, entry);
    const answer = (why) => {
      if (entry.answer) return;
      const body = why ? { id: r.id, why } : { id: r.id, ok: true };
      if (hub) body.hub = Date.now();
      entry.answer = JSON.stringify(body);
      reply(answerTopic, entry.answer);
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

  /**
   * zigdash/gate/pin {id, old, new}: a change of the Home's PIN with the old
   * one. v1 sets no PIN and has no way to: a first PIN is refused, or any
   * client on the home broker could set one and lock the owner out.
   */
  async gatesPin(r) {
    const g = gatesState(this);
    if (!g.ready || this.gatesLocked()) return 'not_ready';
    if (this.stoppedSelf || g.stopping) return 'stopped';
    if (!g.pin) return 'blocked';
    if (typeof r.new !== 'string' || !GATE_PIN_RE.test(r.new)) return 'blocked';
    if (r.old == null) return 'pin_exists';
    if (!(await this.gatesPinMatches(r.old))) { this.gatesWrongPin(); return 'wrong_pin'; }
    const salt = require('crypto').randomBytes(16);
    const hash = await gatePbkdf2(r.new, salt, GATE_PIN_ITER);
    if (this.stoppedSelf || g.stopping) return 'stopped';
    this.gatesCommit((s) => { s.pin = { salt: salt.toString('base64'), iter: GATE_PIN_ITER, hash: hash.toString('base64') }; });
    this.log('info', 'gates: gate PIN set');
    return null;
  },

  /** zigdash/gate/<ieee>/mark {id, gate | removed:true, pin?}: pin when the Home has one. */
  async gatesMark(ieee, r) {
    const g = gatesState(this);
    if (!g.ready || this.gatesLocked()) return 'not_ready';
    if (this.stoppedSelf || g.stopping) return 'stopped';
    // v1 sets no gate PIN: with none, marks need none. A PIN set earlier
    // is always asked: none sent says the Home has one (no strike, it is
    // no guess); a wrong one counts toward the lockout.
    if (g.pin) {
      if (r.pin == null) return 'pin_exists';
      if (!(await this.gatesPinMatches(r.pin))) {
        this.gatesWrongPin();
        return 'wrong_pin';
      }
    }
    if (this.stoppedSelf || g.stopping) return 'stopped';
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
        try { this.gatesForgetHistory(ieee); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
        // A Shelly's input is heard again once it is a gate again (its online is the device's, kept).
        if (existing.kind === 'shelly') {
          g.sensors.delete(gateSensorKey(existing));
          g.shellySeen.delete(ieee);
          g.shellyConfig.delete(ieee);
        }
        this.log('info', `gates: ${existing.name || ieee} is no longer a gate`);
      }
      return null;
    }
    const asked = r.gate;
    if (!asked || typeof asked !== 'object') return 'blocked';
    // A Shelly gate: keyed by its id, one switch, no Zigbee device (rules and
    // groups only reach Zigbee2MQTT, so there is nothing for gatesUsedBy).
    const shelly = asked.kind === 'shelly';
    const entity = shelly ? null : this.gatesEntity(ieee);
    if (shelly ? !GATE_SHELLY_RE.test(ieee) : !entity) return 'blocked';
    const endpoint = asked.endpoint == null ? undefined : asked.endpoint;
    if (endpoint !== undefined && (shelly || typeof endpoint !== 'string' || !GATE_ENDPOINT_RE.test(endpoint) || endpoint === 'default')) return 'blocked';
    // One gate per device: another gang of a gate's device is refused.
    if (existing && (existing.endpoint || undefined) !== endpoint) return 'blocked';
    if (existing && (existing.kind === 'shelly') !== shelly) return 'blocked';
    if (asked.kind != null && asked.kind !== 'relay' && !shelly) return 'blocked'; // trigger controllers: C6b
    const name = shelly ? gateName(asked.name) || (existing && existing.name) || ieee : entity.name;
    if (!shelly && this.gatesUsedBy(ieee, name)) return 'blocked';
    const input = asked.input === 'open' ? 'open' : 'step';
    // OPEN only after the guided check pair, and only when the gate isn't
    // OPEN already (a new gate asked OPEN is refused, never stored as step
    // and answered ok); OPEN → step never needs it.
    if (input === 'open' && (!existing || existing.input !== 'open')) {
      const now = Date.now();
      const ok = (g.checks.get(ieee) || []).filter((t) => now - t < GATE_PAIR_MS);
      if (ok.length < 2) return 'check_expired';
    }
    const sensor = shelly ? gateShellySensor(ieee, asked.sensor) : gateSensor(asked.sensor);
    const pressSeconds = gatePressSeconds(asked.pressSeconds);
    // A Shelly gate's own press length: new, or changed by this mark.
    const delay = shelly && (!existing || existing.pressSeconds !== pressSeconds);
    const reset = !existing || existing.input !== input || JSON.stringify(gateCanonical(existing.sensor || null)) !== JSON.stringify(gateCanonical(sensor));
    this.gatesCommit((s) => {
      s.gates.set(ieee, {
        rev: this.gatesNextRev(ieee, s),
        ieee,
        ...(endpoint ? { endpoint } : {}),
        name,
        input,
        kind: shelly ? 'shelly' : 'relay',
        sensor,
        pressSeconds,
        by: typeof r.from === 'string' ? r.from.slice(0, 64) : null,
        // The phone that set it up: a re-mark keeps it (a gate from before `from` takes the re-marking phone's).
        from: (existing && existing.from) || gatePhoneId(r.from) || null,
        at: this.clock().toISOString(),
      });
      s.removed.delete(ieee);
    });
    if (reset) {
      try { this.gatesResetHistory(ieee); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
    }
    // History's baseline and left open come from the cache only when the
    // re-mark reset them: a plain one would arm a second left open.
    this.gatesSeedWatch(ieee, reset);
    if (shelly) {
      this.gatesShellyPoll(ieee);
      if (delay) this.gatesShellyConfigEntry(ieee).delay = true;
      this.gatesShellyCheck(ieee, { unknown: delay });
    }
    this.log('info', `gates: ${name} marked (${input})`);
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

  /**
   * zigdash/gate/<ieee>/press {id, at, expect, check?}: a tile press, or the
   * setup's guided check (`check: true`, at home only). Refusals in order
   * (gate-press.md §3.3; the quiet window and a repeated id came before):
   * not_ready (the no-file settle), stopped, blocked (not a relay or Shelly gate),
   * late (`at` in hub time: older than 10 s, over 2 s ahead, or before this
   * Engine started), cant_reach (a Shelly gate whose zg/<id>/online is false),
   * shelly_* (a Shelly gate out of service: gatesShellyConfigWhy),
   * busy (a press on this gate < 3 s ago), may_be_open.
   * Only `expect: 'any'` skips the sensor check (the app sends it for a hold,
   * the car's confirm and the guided check; the Engine can't tell them from
   * a tap); anything else, or none, counts as 'closed'. On an OPEN-input gate
   * a press only opens, so `expect` isn't checked there.
   */
  gatesPress(ieee, r, answer, sealed) {
    const g = gatesState(this);
    // History (ziggate-history.md §2.1): the answer is wrapped once, here. The
    // reply goes out first; the row is written after it, once, in its own
    // try, so the log never delays or changes a reply.
    const reply = answer;
    let rec = null;
    let logged = false;
    answer = (why) => {
      reply(why);
      if (logged) return;
      logged = true;
      try { this.gatesLogPress(ieee, r, why, rec, sealed); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
    };
    const check = r.check === true;
    if (check && sealed) return answer('not_home');
    if (!g.ready) return answer('not_ready');
    if (this.stoppedSelf || g.stopping) return answer('stopped');
    const gate = g.gates.get(ieee);
    if (!gate || (gate.kind !== 'relay' && gate.kind !== 'shelly')) return answer('blocked');
    const shelly = gate.kind === 'shelly';
    const entity = shelly ? null : this.gatesEntity(ieee);
    if (shelly ? !GATE_SHELLY_RE.test(ieee) : !entity) return answer('blocked');
    const now = Date.now();
    const at = r.at;
    // Before this Engine started is late, unless the hub clock itself has
    // since been set back (NTP correcting a fast clock): then `now` is
    // before the start too, and only the age rules apply.
    const beforeStart = at < g.startedAt && now >= g.startedAt;
    if (typeof at !== 'number' || !Number.isFinite(at) || now - at > GATE_LATE_MS || at - now > GATE_AHEAD_MS || beforeStart) return answer('late');
    if (shelly && g.shellyOnline.get(ieee) === false) return answer('cant_reach');
    if (shelly) {
      const why = this.gatesShellyConfigWhy(ieee);
      if (why) {
        this.gatesShellyCheck(ieee); // read again, so the next press goes once it is put right
        return answer(why);
      }
    }
    const sinceLast = now - (g.lastPress.get(ieee) || 0);
    if (sinceLast >= 0 && sinceLast < GATE_BUSY_MS) return answer('busy');
    if (r.expect !== 'any' && gate.input !== 'open') {
      const why = this.gatesSensorWhy(gate);
      if (why) return answer(why);
    }
    // Only an accepted press counts for busy: a may_be_open tap followed by a hold presses.
    g.lastPress.set(ieee, now);
    const key = shelly ? GATE_SHELLY_SWITCH : gate.endpoint ? `state_${gate.endpoint}` : 'state';
    // A press still waiting (3.0–3.5 s old) gets its answer now.
    const old = g.pending.get(ieee);
    if (old) old.answer('not_pressed');
    const pending = {
      offSent: false,
      answer: (why) => {
        clearTimeout(pending.timer);
        if (g.pending.get(ieee) === pending) g.pending.delete(ieee);
        if (!why && check) {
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
    // History's record of the press, just before the ON: a sensor may
    // report the opening before the relay's report answers.
    try { rec = this.gatesPressRecord(ieee, r, sealed, now); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
    if (shelly) {
      // The Shelly ends the press itself (toggle_after); its answer to this
      // id is the press's (gatesShellyAnswer). Layer 3's OFF still goes out.
      pending.rpc = ++g.rpcId;
      this.gatesShellyRpc(ieee, pending.rpc, { id: 0, on: true, toggle_after: gate.pressSeconds });
    } else {
      // Its own path, not send(): the rule guards (C6b) never block a press.
      // Plain ON: on_time waits for the bench (layers 1 and 3 end the press).
      this.mqtt.onMessage(`${this.base()}/${entity.name}/set`, Buffer.from(JSON.stringify({ [key]: 'ON' })));
    }
    this.log('info', `gates: ${shelly ? gate.name || ieee : entity.name} pressed${check ? ' (guided check)' : ''}${sealed ? ' from away' : ''}`);
    return undefined;
  },

  /** Why a press expecting a closed step-by-step gate can't go now, or null: the sensor reads closed and is fresh. */
  gatesSensorWhy(gate) {
    const s = gate.sensor;
    if (!s) return 'may_be_open';
    const v = gatesState(this).sensors.get(gateSensorKey(gate));
    if (v === undefined || v === null || v !== s.closedValue) return 'may_be_open';
    if (!this.gatesSensorFresh(gate)) return 'may_be_open';
    return null;
  },

  /**
   * True when the hub heard the gate's sensor within its window: 0 <= now -
   * lastSeen <= window. A Zigbee sensor's lastSeen is Zigbee2MQTT's own
   * (every message the hub receives from it); a Shelly gate's is when its
   * input last reported (gatesShellyInput), 3 min. A clock that jumped back,
   * or no lastSeen, reads stale.
   */
  gatesSensorFresh(gate) {
    if (gate.kind === 'shelly') {
      const last = gatesState(this).shellySeen.get(gate.ieee);
      if (typeof last !== 'number') return false;
      const age = Date.now() - last;
      return age >= 0 && age <= GATE_SHELLY_SENSOR_MS;
    }
    const ieee = gate.sensor.ieee;
    let entity = null;
    try { entity = this.zigbee.resolveEntity(ieee); } catch (_) { return false; }
    const last = entity && entity.zh ? entity.zh.lastSeen : undefined;
    if (typeof last !== 'number' || !Number.isFinite(last)) return false;
    const model = entity.definition && typeof entity.definition.model === 'string' ? entity.definition.model : null;
    const windowMs = model && Object.prototype.hasOwnProperty.call(GATE_SENSOR_WINDOWS, model) ? GATE_SENSOR_WINDOWS[model] : GATE_SENSOR_MS;
    const age = Date.now() - last;
    return age >= 0 && age <= windowMs;
  },

  /** zigdash/gate/ping {id, from}: the hub's clock, at once, also in the quiet window (it changes nothing). */
  gatesPing(message, sealed) {
    const g = gatesState(this);
    const r = gateParse(message);
    if (!r || typeof r.id !== 'string' || !r.id || r.id.length > 64) return;
    const now = Date.now();
    g.pings = g.pings.filter((p) => now - p.at < 1000 && now >= p.at); // a clock set back clears the window
    if (g.pings.length >= GATE_PINGS_PER_SECOND) return;
    const from = typeof r.from === 'string' && r.from ? r.from.slice(0, 64) : null;
    if (from && g.pings.some((p) => p.from === from)) return;
    g.pings.push({ at: now, from });
    const body = JSON.stringify({ id: r.id, hub: now });
    if (sealed) this.remoteSendLive(`${ROOT}/gate/pong`, body);
    else this.publishFull(`${ROOT}/gate/pong`, body, false);
  },

  // ----- away -----

  /**
   * The gate part of a sealed command (see remoteDown above); true when it
   * goes on to engine.js's remoteApply. Every IV that opens is kept 10 min
   * (at most 5,000, oldest out) before anything is decided, so a seal played
   * again is dropped whatever happened to the first copy.
   */
  gatesDown(msg, payload) {
    const g = gatesState(this);
    const now = Date.now();
    const iv = Buffer.from(payload).subarray(0, 12).toString('hex');
    for (const [k, at] of g.ivs) {
      if (now - at <= GATE_IV_KEEP_MS) break; // kept oldest first
      g.ivs.delete(k);
    }
    if (g.ivs.has(iv)) { this.log('warning', 'gates: a sealed command played again, dropped'); return false; }
    g.ivs.set(iv, now);
    while (g.ivs.size > GATE_IV_MAX) g.ivs.delete(g.ivs.keys().next().value);
    if (msg.dir === 's') return false; // a hub seal fed back in
    const topic = msg.topic;
    if (typeof topic !== 'string') return false;
    const body = typeof msg.payload === 'string' ? msg.payload : JSON.stringify(msg.payload ?? '');
    if (topic === `${ROOT}/gate/ping`) { this.gatesPing(body, true); return false; }
    if (typeof msg.at !== 'number' || Math.abs(now - msg.at) > REMOTE_MAX_AGE_MS) return false;
    // A phone's notices are set at home only: answered not_home (gatesAsk).
    if (topic === `${ROOT}/gate/phones/set`) { this.gatesAsk(topic, body, true); return false; }
    if (topic.startsWith(`${ROOT}/gate/`) || topic.startsWith(`${ROOT}/gates/`)) {
      // Decided here, never republished on the home broker. A press needs a phone's seal.
      if (/^zigdash\/gate\/[^/]+\/press$/.test(topic) && msg.dir !== 'c') {
        this.log('warning', 'gates: a sealed press without dir c, dropped');
        return false;
      }
      this.gatesAsk(topic, body, true);
      return false;
    }
    const base = this.base();
    if (topic.startsWith(`${base}/`)) {
      const t = gateTopic(base, topic);
      if (!g.ready && !(t && t.type === 'get')) {
        this.log('warning', `gates: not ready yet, sealed command to ${topic} dropped`);
        return false;
      }
      if (this.gatesHit(topic)) {
        this.log('warning', `gates: sealed command to a gate refused (${topic})`);
        return false;
      }
    }
    return true;
  },

  // ----- the guards -----

  /** True when [ieee] is a gate (any case). */
  gatesIsGate(ieee) {
    return !!this.gatesOf(ieee);
  },

  /** The gate's ieee as the file keeps it, for an address in any case, or null. */
  gatesOf(ieee) {
    if (typeof ieee !== 'string') return null;
    const lower = ieee.toLowerCase();
    for (const k of gatesState(this).gates.keys()) if (k.toLowerCase() === lower) return k;
    return null;
  },

  /** Any gate: what a hit that can't name one (bridge requests, unreadable groups) returns. */
  gatesAny() {
    return gatesState(this).gates.keys().next().value || null;
  },

  /**
   * The gate a Zigbee2MQTT entity would switch: a device that is a gate (any
   * key: one gate per device), or a group with a gate among its members. A
   * group whose members can't be read is a hit (fails closed).
   */
  gatesEntityHit(entity) {
    if (!entity || typeof entity !== 'object') return null;
    if (typeof entity.isDevice === 'function' && entity.isDevice()) return this.gatesOf(entity.ieeeAddr);
    try {
      const members = entity.zh && entity.zh.members;
      if (!Array.isArray(members)) return this.gatesAny();
      for (const ep of members) {
        const ieee = typeof ep.getDevice === 'function' ? ep.getDevice().ieeeAddr : ep.deviceIeeeAddress;
        if (typeof ieee !== 'string') return this.gatesAny();
        const hit = this.gatesOf(ieee);
        if (hit) return hit;
      }
    } catch (_) { return this.gatesAny(); }
    return null;
  },

  /** zigbee.resolveEntity: an entity, null when there is none, or gateResolveFailed when it threw. */
  gatesResolve(id) {
    try { return this.zigbee.resolveEntity(id) || null; } catch (_) { return gateResolveFailed; }
  },

  /**
   * The gate a command on [topic] would switch, or null, read as Zigbee2MQTT
   * reads it: the first /set or /get wins (so `<base>/Gate/set/x/get` is a
   * set); a set's entity is resolved like resolveEntityAndEndpoint (the
   * whole, else all but the last segment, the last being the endpoint, named
   * or numeric). Anything unresolvable isn't a hit (Zigbee2MQTT drops it too).
   * A bridge request (any case, anywhere under the base) is a hit whenever
   * there is a gate: 2.x's bridge/request/action names a device by ieee,
   * 1.x's bind and group requests re-route one.
   */
  gatesHit(topic) {
    if (!gatesState(this).gates.size) return null;
    const t = gateTopic(this.base(), topic);
    if (!t) return null;
    if (t.bridge) return this.gatesAny();
    if (t.type !== 'set') return null;
    let entity = this.gatesResolve(t.id);
    if (!entity && t.id.includes('/')) entity = this.gatesResolve(t.id.slice(0, t.id.lastIndexOf('/')));
    if (entity === gateResolveFailed) return this.gatesAny();
    return this.gatesEntityHit(entity);
  },

  /** The gate a rule or Chat command ({ieee} (a name or group id too) or {topic}) would switch, or null. */
  gatesCommandHit(c) {
    if (!c || typeof c !== 'object' || !gatesState(this).gates.size) return null;
    // send() takes any truthy `ieee` (command() → resolveEntity, which also
    // resolves a number as a group id and an object as its device), so
    // every truthy `ieee` is resolved here too, not only strings.
    if (c.ieee) {
      const hit = typeof c.ieee === 'string' ? this.gatesOf(c.ieee) : null;
      if (hit) return hit;
      const entity = this.gatesResolve(c.ieee);
      if (entity === gateResolveFailed) return this.gatesAny();
      if (entity) return this.gatesEntityHit(entity);
    }
    return typeof c.topic === 'string' ? this.gatesHit(c.topic) : null;
  },

  /** Why [c] must not be sent: 'settle' (the no-file settle), 'gate', or null. */
  gatesRefuse(c) {
    if (!gatesState(this).ready) return 'settle';
    return this.gatesCommandHit(c) ? 'gate' : null;
  },

  /** gatesRefuse, logged; never throws (a check that fails refuses). */
  gatesRefuseLog(c, what) {
    let why;
    try { why = this.gatesRefuse(c); } catch (e) { why = 'gate'; this.log('warning', `gates: ${e && e.message}`); }
    if (why === 'settle') this.log('warning', `gates: not ready yet, ${what} dropped`);
    else if (why) this.log('warning', `gates: ${what} refused: it reaches a gate`);
    return why || null;
  },

  /** True when one of [rule]'s commands reaches a gate. */
  gatesRuleHits(rule) {
    const commands = rule && rule.action && Array.isArray(rule.action.commands) ? rule.action.commands : [];
    return commands.some((c) => this.gatesCommandHit(c));
  },

  /** A rule the base just loaded, changed or deleted: kept out (unknown, `gate`) when it sends to a gate. */
  gatesCheckRule(id) {
    const g = gatesState(this);
    g.refused.delete(id); // a new version or a delete replaces what was kept out
    const rule = this.rules.get(id);
    if (!g.ready || !rule || !this.gatesRuleHits(rule)) return;
    this.rules.delete(id);
    this.unknown[id] = 'gate';
    g.refused.set(id, rule);
    this.log('warning', `gates: rule ${id} sends to a gate, not loaded`);
    this.publishState();
  },

  /**
   * Every loaded rule again (after a mark, an unmark, the adopt and a late
   * adopt): one that now reaches a gate is kept out; one kept out that no
   * longer does comes back.
   */
  gatesRecheckRules() {
    const g = gatesState(this);
    if (!g.ready) return;
    let changed = false;
    for (const [id, rule] of [...this.rules]) {
      if (!this.gatesRuleHits(rule)) continue;
      this.rules.delete(id);
      this.unknown[id] = 'gate';
      g.refused.set(id, rule);
      this.log('warning', `gates: rule ${id} sends to a gate, not loaded`);
      changed = true;
    }
    for (const [id, rule] of [...g.refused]) {
      if (this.rules.has(id) || this.unknown[id] !== 'gate') { g.refused.delete(id); continue; }
      if (this.gatesRuleHits(rule)) continue;
      g.refused.delete(id);
      delete this.unknown[id];
      this.rules.set(id, rule);
      this.seedLastValues(rule);
      changed = true;
    }
    if (changed) this.publishState();
  },

  /**
   * Switches [key] of the gate's device; an OFF is remembered so its report
   * isn't taken for a press. A Shelly gate's key is its switch, and only
   * ever switched OFF here (its ON is the press's): also after an unmark, so
   * the OFF of a press before it still goes out.
   */
  gatesSend(ieee, key, value) {
    if (key === GATE_SHELLY_SWITCH) {
      if (value === 'OFF' && GATE_SHELLY_RE.test(ieee)) this.gatesShellyRpc(ieee, ++gatesState(this).rpcId, { id: 0, on: false });
      return;
    }
    const entity = this.gatesEntity(ieee);
    if (!entity) return;
    if (value === 'OFF') gatesState(this).lastOff.set(ieee, Date.now());
    this.mqtt.onMessage(`${this.base()}/${entity.name}/set`, Buffer.from(JSON.stringify({ [key]: value })));
  },

  /** An RPC (Switch.Set unless [method]) to a Shelly gate on zg/<id>/rpc: QoS 0, never retained (a late or replayed press is worse than a lost one). */
  gatesShellyRpc(id, rpc, params, method = 'Switch.Set') {
    const body = JSON.stringify({ id: rpc, src: GATE_SHELLY_SRC, method, params });
    try {
      const p = this.mqtt.publish(`${id}/rpc`, body, { clientOptions: { retain: false, qos: 0 }, baseTopic: GATE_SHELLY_BASE });
      if (p && typeof p.catch === 'function') p.catch((e) => this.log('warning', `gates: ${id}: ${e && e.message}`));
    } catch (e) { this.log('warning', `gates: ${id}: ${e && e.message}`); }
  },

  /**
   * A Shelly's answer on <src>/rpc: {id, src: <shelly id>, result | error}.
   * The reply to an Input.GetStatus the hub sent that Shelly is its input,
   * to a Switch.GetStatus its output (for its /state only),
   * to a Switch.GetConfig or SetConfig its config check's (gatesShellyConfigAnswer).
   * Only the answer to the waiting press's own request answers it: a result
   * is pressed, an error not_pressed. Anything else is dropped.
   */
  gatesShellyAnswer(message) {
    const g = gatesState(this);
    const r = gateParse(message);
    if (!r || typeof r !== 'object' || typeof r.src !== 'string') return;
    const poll = g.shellyPolls.get(r.id);
    if (poll && poll.id === r.src) {
      g.shellyPolls.delete(r.id);
      if (!r.result || typeof r.result !== 'object' || r.result.id !== 0) return;
      if (poll.method === 'Switch.GetStatus') {
        if (typeof r.result.output === 'boolean') this.gatesShellyStateSet(r.src, { output: r.result.output });
      } else this.gatesShellyInput(r.src, r.result.state);
      return;
    }
    const ask = g.shellyAsks.get(r.id);
    if (ask && ask.id === r.src) {
      g.shellyAsks.delete(r.id);
      this.gatesShellyConfigAnswer(ask, r);
      return;
    }
    const gate = g.gates.get(r.src);
    const p = g.pending.get(r.src);
    if (!gate || gate.kind !== 'shelly' || !p || p.rpc === undefined || r.id !== p.rpc) return;
    if (r.error) {
      const e = typeof r.error === 'object' ? `${r.error.code} ${r.error.message}` : String(r.error);
      this.log('warning', `gates: ${gate.name || r.src}: Switch.Set refused (${e})`);
      p.answer('not_pressed');
    } else if ('result' in r) p.answer(null);
  },

  /**
   * zg/<id>/online and zg/<id>/events/rpc of a Shelly gate; any other topic
   * under zg/ is dropped. online is kept for any Shelly id, a gate or not
   * yet: its retained copy comes only at subscribe, before an adopt or a
   * mark makes it a gate. online false: every press answers cant_reach, and
   * the press in flight `unconfirmed` (its QoS 0 Switch.Set may have landed,
   * and a second press on a step-by-step gate would stop it). online true:
   * its input and config are asked at once. A NotifyStatus with input:0 is its
   * input; a NotifyEvent config_changed of switch:0, cloud, ble, matter or mqtt
   * has its config read again.
   */
  gatesOnShelly(topic, message) {
    const g = gatesState(this);
    const m = /^zg\/([^/]+)\/(online|events\/rpc)$/.exec(topic);
    if (!m) return;
    const id = m[1];
    if (!GATE_SHELLY_RE.test(id)) return;
    const gate = g.gates.get(id);
    const isGate = !!gate && gate.kind === 'shelly';
    if (m[2] === 'online') {
      const v = String(message == null ? '' : message).trim();
      if (v !== 'true' && v !== 'false') return;
      const was = g.shellyOnline.get(id);
      // Full: an online true of a Shelly that is no gate goes first, oldest
      // first; a false is never pushed out (a flood of made-up ids can't
      // undo a cant_reach), so a newcomer that is no gate is not kept then.
      if (!g.shellyOnline.has(id) && g.shellyOnline.size >= GATE_SHELLY_ONLINE_MAX) {
        for (const [k, on] of g.shellyOnline) if (on && !g.gates.has(k)) { g.shellyOnline.delete(k); break; }
        if (g.shellyOnline.size >= GATE_SHELLY_ONLINE_MAX && !isGate) return;
      }
      g.shellyOnline.delete(id); // newest last
      g.shellyOnline.set(id, v === 'true');
      if (!isGate) return;
      this.gatesShellyStateSet(id, { online: v === 'true' });
      if (v === 'true') {
        if (was !== true) {
          this.gatesShellyPoll(id);
          // And its config: it may have changed while the hub couldn't hear (a press length still to be written goes now).
          this.gatesShellyCheck(id, { unknown: true });
        }
        return;
      }
      const p = g.pending.get(id);
      if (p && p.rpc !== undefined) {
        this.log('warning', `gates: ${gate.name || id}: went offline during a press, not confirmed`);
        p.answer('unconfirmed');
      }
      return;
    }
    if (!isGate) return;
    const n = gateParse(message);
    if (!n || n.src !== id || !n.params || typeof n.params !== 'object') return;
    if (n.method === 'NotifyEvent') {
      // Its switch, cloud, BLE, Matter or MQTT config changed (the Shelly app,
      // its web page, or us): out of service until it is read again; read
      // only, never written back.
      const events = Array.isArray(n.params.events) ? n.params.events : [];
      if (events.some((e) => e && e.event === 'config_changed' && GATE_SHELLY_WATCHED.has(e.component))) this.gatesShellyCheck(id, { unknown: true, write: false });
      return;
    }
    if (n.method !== 'NotifyStatus') return;
    // Its output and input in one /state when one notice carries both.
    const sw = n.params[GATE_SHELLY_SWITCH];
    const output = sw && typeof sw === 'object' && typeof sw.output === 'boolean' ? { output: sw.output } : {};
    const input = n.params[GATE_SHELLY_INPUT];
    if (input && typeof input === 'object' && typeof input.state === 'boolean') this.gatesShellyInput(id, input.state, output);
    else if ('output' in output) this.gatesShellyStateSet(id, output);
  },

  /**
   * A Shelly gate's input, from its own reply or notice: the gate's sensor
   * value and when the hub last heard it, then history's rows (as a Zigbee
   * sensor's report). Only a boolean counts. [also]: more for its /state
   * (its output, from the same notice).
   */
  gatesShellyInput(id, state, also = {}) {
    const g = gatesState(this);
    const gate = g.gates.get(id);
    if (!gate || gate.kind !== 'shelly' || typeof state !== 'boolean') return;
    const key = gateSensorKey(gate);
    g.sensors.set(key, state);
    g.shellySeen.set(id, Date.now());
    this.gatesShellyStateSet(id, { ...also, input: state });
    try { this.gatesSensorHistory([{ gate, key, after: state }]); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
  },

  /** A Shelly gate's /state record, made on first use: its online if already heard, the rest unknown. */
  gatesShellyStateOf(id) {
    const g = gatesState(this);
    let st = g.shellyState.get(id);
    if (!st) {
      const online = g.shellyOnline.get(id);
      st = { output: null, input: null, online: online === undefined ? null : online, at: Date.now() };
      g.shellyState.set(id, st);
    }
    return st;
  },

  /** [patch] into a Shelly gate's /state: published (and mirrored) at once when a value changed. */
  gatesShellyStateSet(id, patch) {
    const g = gatesState(this);
    const gate = g.gates.get(id);
    if (!g.ready || !gate || gate.kind !== 'shelly') return;
    const st = this.gatesShellyStateOf(id);
    if (Object.keys(patch).every((k) => st[k] === patch[k])) return;
    Object.assign(st, patch, { at: Date.now() });
    try {
      this.gatesPut(`${ROOT}/gate/${id}/state`, JSON.stringify({ v: 1, ...st }));
    } catch (e) { this.log('warning', `gates: ${id}: state: ${e && e.message}`); }
  },

  /**
   * Every Shelly gate's /state, [full] even unchanged (publishGates); the
   * /state of one that is no longer a Shelly gate is cleared, at home and
   * on the relay.
   */
  gatesPublishShellyStates(full) {
    const g = gatesState(this);
    for (const [id, gate] of g.gates) {
      if (gate.kind !== 'shelly') continue;
      try {
        const topic = `${ROOT}/gate/${id}/state`;
        const payload = JSON.stringify({ v: 1, ...this.gatesShellyStateOf(id) });
        if (full || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
      } catch (e) { this.log('warning', `gates: ${id}: state: ${e && e.message}`); }
    }
    for (const id of [...g.shellyState.keys()]) {
      const gate = g.gates.get(id);
      if (gate && gate.kind === 'shelly') continue;
      g.shellyState.delete(id);
      // gatesPut's steps for an empty copy: '' never stays in `mirrored` (a reconnect would send it again).
      const topic = `${ROOT}/gate/${id}/state`;
      g.current.delete(topic);
      g.recent.delete(topic);
      try {
        this.publishFull(topic, '', true, true);
        this.mirrored.delete(topic);
        this.remoteForward(topic, '');
      } catch (e) { this.log('warning', `gates: ${id}: state: ${e && e.message}`); }
    }
  },

  /** Input.GetStatus and Switch.GetStatus {id:0} to one Shelly gate (not one known offline: it would be lost). */
  gatesShellyPoll(id) {
    const g = gatesState(this);
    if (g.stopping || !GATE_SHELLY_RE.test(id) || g.shellyOnline.get(id) === false) return;
    const now = Date.now();
    for (const [rpc, p] of g.shellyPolls) if (now - p.at > GATE_SHELLY_POLL_MS || now < p.at) g.shellyPolls.delete(rpc);
    for (const method of ['Input.GetStatus', 'Switch.GetStatus']) {
      const rpc = ++g.rpcId;
      g.shellyPolls.set(rpc, { id, at: now, method });
      this.gatesShellyRpc(id, rpc, { id: 0 }, method);
    }
  },

  /** Every Shelly gate's input, now and every 60 s (one timer, re-armed by each round); in those rounds an unread config too. */
  gatesShellyPollAll(round = false) {
    const g = gatesState(this);
    clearTimeout(g.shellyPoll);
    g.shellyPoll = null;
    if (g.stopping) return;
    for (const [id, gate] of g.gates) {
      if (gate.kind !== 'shelly') continue;
      this.gatesShellyPoll(id);
      // A config read whose reply was lost: asked again (one still unread after a change, too).
      if (round && this.gatesShellyConfigWhy(id) === 'shelly_unchecked') this.gatesShellyCheck(id);
    }
    g.shellyPoll = this.gatesTimeout(() => this.gatesShellyPollAll(true), GATE_SHELLY_POLL_MS);
  },

  // ----- a Shelly gate's config: it must never stay on -----

  /** A Shelly gate's config check, made on first use: out of service until read. */
  gatesShellyConfigEntry(id) {
    const g = gatesState(this);
    let c = g.shellyConfig.get(id);
    if (!c) {
      c = { why: 'shelly_unchecked', delay: false, from: 0, reads: new Map(), read: undefined };
      g.shellyConfig.set(id, c);
    }
    return c;
  },

  /** Its config may have changed: out of service until every read is answered again, and earlier replies no longer count. */
  gatesShellyUnknown(c) {
    c.why = 'shelly_unchecked';
    c.from = gatesState(this).rpcId + 1;
    c.reads.clear();
  },

  /** Why the Shelly gate [id] is out of service, or null: its config was read since this Engine started, and is safe. */
  gatesShellyConfigWhy(id) {
    const c = gatesState(this).shellyConfig.get(id);
    return c ? c.why : 'shelly_unchecked';
  },

  /**
   * Reads a Shelly gate's Switch.GetConfig {id:0} and everything in
   * GATE_SHELLY_HARDENING; the switch reply writes auto_off_delay when its
   * press length changed, the Shelly's differs and [write] allows it.
   * [unknown]: its config may have changed, so it is out of service until
   * every read is answered, and replies to earlier reads no longer count.
   * Not sent to a Shelly known offline (it would be lost): its online true
   * asks again.
   */
  gatesShellyCheck(id, { unknown = false, write = true } = {}) {
    const g = gatesState(this);
    const gate = g.gates.get(id);
    if (!gate || gate.kind !== 'shelly') return;
    const c = this.gatesShellyConfigEntry(id);
    if (unknown) this.gatesShellyUnknown(c);
    if (g.stopping || !GATE_SHELLY_RE.test(id) || g.shellyOnline.get(id) === false) return;
    this.gatesShellyAsk(id, 'Switch.GetConfig', { id: 0 }, write);
    for (const [method] of GATE_SHELLY_HARDENING) this.gatesShellyAsk(id, method);
  },

  /** Every Shelly gate's config, read again (an Engine start, an adopt, the hub's broker back). */
  gatesShellyCheckAll() {
    for (const [id, gate] of gatesState(this).gates) if (gate.kind === 'shelly') this.gatesShellyCheck(id, { unknown: true });
  },

  /** One config RPC to a Shelly gate, its reply awaited in shellyAsks (a minute at most). */
  gatesShellyAsk(id, method, params, write = false) {
    const g = gatesState(this);
    const now = Date.now();
    for (const [rpc, a] of g.shellyAsks) if (now - a.at > GATE_SHELLY_POLL_MS || now < a.at) g.shellyAsks.delete(rpc);
    const rpc = ++g.rpcId;
    g.shellyAsks.set(rpc, { id, method, at: now, write });
    this.gatesShellyRpc(id, rpc, params, method);
  },

  /**
   * A Shelly gate's reply to its config check, unless a change came after
   * it was asked. Switch.GetConfig: its switch's verdict (gateShellyDrift);
   * when its press length changed and the Shelly's auto_off_delay differs,
   * that is written first (Switch.SetConfig, out of service meanwhile).
   * Switch.SetConfig, answered either way: written once, read it all now.
   * Any other read: its verdict (GATE_SHELLY_HARDENING); refused, or a
   * reply without the field or list, is unchecked. Once every read has a
   * verdict, the gate's is the first that is not null.
   */
  gatesShellyConfigAnswer(ask, r) {
    const g = gatesState(this);
    const gate = g.gates.get(ask.id);
    const c = g.shellyConfig.get(ask.id);
    if (!gate || gate.kind !== 'shelly' || !c) return;
    const name = gate.name || ask.id;
    const failed = r.error ? (typeof r.error === 'object' ? `${r.error.code} ${r.error.message}` : String(r.error)) : null;
    if (ask.method === 'Switch.SetConfig') {
      // Answered, so written once: refused, the read below keeps the gate out of service (never retried on its own).
      c.delay = false;
      if (failed) this.log('warning', `gates: ${name}: Switch.SetConfig refused (${failed})`);
      this.gatesShellyCheck(ask.id, { write: false });
      return;
    }
    if (r.id < c.from) return;
    if (failed) this.log('warning', `gates: ${name}: ${ask.method} refused (${failed})`);
    const result = !failed && r.result && typeof r.result === 'object' ? r.result : null;
    if (ask.method === 'Switch.GetConfig') {
      if (result && result.auto_off_delay === gate.pressSeconds) c.delay = false;
      if (result && c.delay && ask.write) {
        this.gatesShellyUnknown(c); // the reads after the write
        this.gatesShellyAsk(ask.id, 'Switch.SetConfig', { id: 0, config: { auto_off_delay: gate.pressSeconds } });
        return;
      }
      c.reads.set(ask.method, gateShellyDrift(result, gate.pressSeconds));
    } else {
      const h = GATE_SHELLY_HARDENING.find(([method]) => method === ask.method);
      if (!h) return;
      const drifted = result ? h[2](result) : undefined;
      c.reads.set(ask.method, drifted === undefined ? 'shelly_unchecked' : drifted ? h[1] : null);
    }
    if (GATE_SHELLY_READS.some((method) => !c.reads.has(method))) return; // unchecked until every read is in
    const why = GATE_SHELLY_READS.map((method) => c.reads.get(method)).find((v) => v) || null;
    // Logged when the verdict read changes (a re-read after a change is no news).
    if (why && why !== c.read) this.log('warning', `gates: ${name}: out of service (${why})`);
    else if (!why && c.read) this.log('info', `gates: ${name}: back in service`);
    c.why = why;
    c.read = why;
  },

  // ----- device reports -----

  /**
   * The keys of [gate]'s switch: `state_<ep>`, or `state` and every `state_*`
   * for a whole device. None for a Shelly gate: it answers over RPC, never
   * in Zigbee2MQTT's state.
   */
  gateKeys(gate, payload) {
    if (gate.kind === 'shelly') return [];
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
    const payload = data.payload;
    if (!payload || typeof payload !== 'object') return;
    const moved = this.gatesNoteSensor(entity.ieeeAddr, payload);
    // History's rows and timers, in their own try: a throw there never skips
    // a press's answer or the watchdog below.
    if (moved.length) {
      try { this.gatesSensorHistory(moved); } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
    }
    const gate = g.gates.get(entity.ieeeAddr);
    if (!gate || gate.kind === 'shelly') return; // a Zigbee report never answers a Shelly press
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

  /**
   * A gate sensor's report: its value is kept (from the event payload, what
   * this report says). Returns [{gate, key, after}] for history.
   */
  gatesNoteSensor(ieee, values) {
    const g = gatesState(this);
    const moved = [];
    for (const gate of g.gates.values()) {
      const s = gate.sensor;
      // A Shelly gate's sensor is its own input, never a Zigbee report.
      if (!s || gate.kind === 'shelly' || s.ieee !== ieee || !(s.property in values)) continue;
      const key = `${s.ieee}|${s.property}`;
      g.sensors.set(key, values[s.property]);
      moved.push({ gate, key, after: values[s.property] });
    }
    return moved;
  },

  /**
   * From Zigbee2MQTT's state cache (at start, adopt, mark): a gate key
   * already ON starts the watchdog, and each gate sensor's last value is
   * taken (the cache is at least as new as any report seen), so a one-tap
   * press works at once after a restart when the sensor is fresh. With
   * [history] (not a plain re-mark) it is history's baseline too.
   */
  gatesSeedWatch(only, history = true) {
    const g = gatesState(this);
    for (const [ieee, gate] of g.gates) {
      if (only && ieee !== only) continue;
      const s = gate.sensor;
      if (s && gate.kind !== 'shelly') { // a Shelly gate's input comes from its own replies only
        let seen;
        try {
          const sensor = this.zigbee.resolveEntity(s.ieee);
          if (sensor && this.stateCache && typeof this.stateCache.get === 'function') seen = this.stateCache.get(sensor);
        } catch (_) { seen = undefined; }
        if (seen && typeof seen === 'object' && s.property in seen) {
          g.sensors.set(`${s.ieee}|${s.property}`, seen[s.property]);
          // Not a report, so no row: it is history's baseline, and a gate
          // found open still gets its left open.
          try {
            if (history) {
              g.hist.base.set(ieee, { key: `${s.ieee}|${s.property}`, v: seen[s.property] });
              if (gateHasSensor(gate) && seen[s.property] != null && seen[s.property] !== s.closedValue) this.gatesArmLeftOpen(ieee);
            }
          } catch (e) { this.log('warning', `gates: history: ${e && e.message}`); }
        }
      }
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

// ---------- history and notices (H1, docs/design/ziggate-history.md) ----------
//
// Entries, in the order they were written (never sorted by `t`: an SMHUB
// without a clock has a wrong `t` until NTP sets it). `t` is hub ms, `g` the
// gate's ieee, `f` the phone id, `n` the name the phone sent, `h` how it
// pressed, `a: 1` from away:
//   {t, g, k:'p', i, f?, n?, h?, a?, w?}  a press that sent an ON; w 'no_answer': the relay never confirmed
//   {t, g, k:'x', w:'may_be_open', f?, n?, h?, a?}  refused, the gate may be open (no other refusal is logged)
//   {t, g, k:'o', r | z:1}  the sensor saw it open; r: the `i` of the press in the 60 s before
//   {t, g, k:'c'}  closed
//   {t, g, k:'l'}  open for 5 minutes
// Nothing here may delay, block or change a press: every hook runs after the
// press's own work (or in its own try before it), and the file, the retained
// copies and the notices all go out from timers.

Object.assign(ZigDashEngine.prototype, {
  gatesLogPath() {
    const path = require('path');
    return path.join(process.env.ZIGBEE2MQTT_DATA || path.join(__dirname, '..'), GATE_LOG_FILE);
  },

  /** The file into memory, at start. An unreadable one starts empty, with one log line (the next write replaces it). */
  gatesReadLog() {
    const fs = require('fs');
    const h = gatesState(this).hist;
    const file = this.gatesLogPath();
    let j = null;
    let found = false;
    // Temp files of batched writes that never renamed (a power cut, or one
    // stop gave up on): nobody reads them.
    try {
      const path = require('path');
      const dir = path.dirname(file);
      for (const f of fs.readdirSync(dir)) {
        if (f.startsWith(`${GATE_LOG_FILE}.tmp-w-`)) fs.unlinkSync(path.join(dir, f));
      }
    } catch (_) {}
    try {
      if (fs.existsSync(file)) {
        found = true;
        j = gateParse(fs.readFileSync(file, 'utf8'));
      }
    } catch (_) { j = null; }
    h.e = [];
    h.i = 0;
    h.phones = new Map();
    if (found && !(j && j.v === 1 && Array.isArray(j.e))) {
      this.log('warning', `gates: ${GATE_LOG_FILE} unreadable, the gate history starts empty`);
    } else if (j) {
      h.e = j.e.map(gateEntry).filter(Boolean).slice(-GATE_LOG_MAX);
      h.i = Number.isSafeInteger(j.i) && j.i > 0 ? j.i : 0;
      gatePhonesMerge(h.phones, j.phones);
    }
    h.i = gateLastI(h.e, h.i);
    h.at = Date.now();
    h.loaded = h.e.length;
    h.fileLast = h.e.length ? JSON.stringify(h.e[h.e.length - 1]) : null;
    h.taken = { log: false, phones: false };
    h.takenBy = { log: null, phones: null };
    h.lateUntil = 0;
    h.dirty = false;
    h.version = 0;
    h.writing = null;
    h.passes = 0;
    h.refusedAt.clear();
    h.foreign = false;
    h.stopped = false;
    h.gen += 1;
  },

  gateLogBody() {
    const h = gatesState(this).hist;
    return JSON.stringify({ v: 1, i: h.i, e: h.e, phones: Object.fromEntries(h.phones) });
  },

  /**
   * Temp file, fsync, rename, as the gates file, synchronously: only on stop
   * (after any write in flight ended). Never throws: a failed write is logged.
   */
  gatesWriteLog() {
    const h = gatesState(this).hist;
    if (!h.dirty) return;
    const fs = require('fs');
    const file = this.gatesLogPath();
    const tmp = `${file}.tmp`;
    const version = h.version;
    try {
      const body = this.gateLogBody();
      const fd = fs.openSync(tmp, 'w', 0o600);
      try {
        fs.writeSync(fd, body);
        fs.fsyncSync(fd);
      } finally {
        fs.closeSync(fd);
      }
      fs.renameSync(tmp, file);
      if (h.version === version) h.dirty = false;
    } catch (e) { this.log('warning', `gates: ${GATE_LOG_FILE} not written: ${e && e.message}`); }
  },

  /**
   * The batched write, off the event loop (an fsync on slow flash would
   * stall it): temp file, fsync, rename, one at a time. A change during the
   * write keeps the log dirty for the next one. Never rejects.
   */
  gatesWriteLogLater() {
    const h = gatesState(this).hist;
    const run = async () => {
      if (h.stopped || !h.dirty) return;
      const fsp = require('fs').promises;
      const file = this.gatesLogPath();
      // Its own temp file: a write stop gave up on never touches stop's, nor a later write's.
      h.writes += 1;
      const tmp = `${file}.tmp-w-${h.writes}`;
      const version = h.version;
      const gen = h.gen;
      const body = this.gateLogBody();
      const fd = await fsp.open(tmp, 'w', 0o600);
      try {
        await fd.writeFile(body);
        await fd.sync();
      } finally {
        await fd.close();
      }
      // A write that hung past stop's 3 s wakes after the final write (or
      // after a new start): dropped, never renamed over the newer file.
      if (h.gen !== gen) { await fsp.unlink(tmp).catch(() => {}); return; }
      // Checked and issued in one turn: stop moves the generation on before
      // it waits for this rename, so none can be issued after its check.
      const renaming = fsp.rename(tmp, file);
      h.renaming = renaming;
      try {
        await renaming;
      } finally {
        if (h.renaming === renaming) h.renaming = null;
      }
      if (h.version === version) h.dirty = false;
    };
    const writing = (h.writing || Promise.resolve()).then(run).catch((e) => this.log('warning', `gates: ${GATE_LOG_FILE} not written: ${e && e.message}`));
    h.writing = writing;
    writing.then(() => { if (h.writing === writing) h.writing = null; });
    return writing;
  },

  /** The log or phones changed: the retained copies within 2 s, the file within a minute ([write]), both from timers. */
  gatesHistoryChanged(write = true) {
    const h = gatesState(this).hist;
    if (h.stopped) return; // stop() began: no timer may outlive it
    if (write) {
      h.dirty = true;
      h.version += 1;
      if (!h.writeTimer) {
        h.writeTimer = this.gatesTimeout(() => {
          h.writeTimer = null;
          if (!h.stopped) this.gatesWriteLogLater();
        }, GATE_LOG_WRITE_MS);
      }
    }
    if (!h.pubTimer) {
      // A clock set back leaves pubAt ahead: never longer than the 2 s.
      const wait = Math.min(GATE_LOG_PUBLISH_MS, Math.max(0, h.pubAt + GATE_LOG_PUBLISH_MS - Date.now()));
      h.pubTimer = this.gatesTimeout(() => {
        h.pubTimer = null;
        if (!h.stopped) this.gatesPublishHistory(false);
      }, wait);
    }
  },

  /** One entry (made by gateEntry), the oldest out past 300. */
  gatesLogAdd(entry) {
    const h = gatesState(this).hist;
    if (!entry || h.stopped) return;
    h.e.push(entry);
    const over = h.e.length - GATE_LOG_MAX;
    if (over > 0) {
      h.e.splice(0, over);
      h.loaded = Math.max(0, h.loaded - over);
    }
    h.at = Date.now();
    this.gatesHistoryChanged();
  },

  /** The retained log: the newest entries that fit the relay once sealed (all 300 at household names and ids). */
  gateLogCopy() {
    const h = gatesState(this).hist;
    let e = h.e;
    let body = JSON.stringify({ v: 1, at: h.at, e });
    while (e.length && gateSealedSize(`${ROOT}/gate/log`, body) > GATE_LOG_SEALED_MAX) {
      e = e.slice(Math.max(1, Math.ceil(e.length / 20)));
      body = JSON.stringify({ v: 1, at: h.at, e });
    }
    return body;
  },

  gatePhonesCopy() {
    return JSON.stringify(Object.fromEntries(gatesState(this).hist.phones));
  },

  /**
   * The log and the phones map through gatesPut (mirrored to away phones
   * only when changed); [full] republishes them unchanged too: each broker
   * connect, and the 30 s pass ([pass]), where the ~25 KB log goes only
   * every 10th time (~5 min; the small phones map every time). Not before
   * the copies from before were taken back: ours would replace them on the
   * broker unread.
   */
  gatesPublishHistory(full, pass = false) {
    const g = gatesState(this);
    const h = g.hist;
    if (h.stopped) return;
    h.pubAt = Date.now();
    if (full && pass) h.passes += 1;
    const logToo = !(full && pass) || h.passes % GATE_LOG_PASS_EVERY === 0;
    const copies = [['log', `${ROOT}/gate/log`, () => this.gateLogCopy(), logToo], ['phones', `${ROOT}/gate/phones`, () => this.gatePhonesCopy(), true]];
    for (const [what, topic, copy, again] of copies) {
      if (!h.taken[what]) continue;
      try {
        const payload = copy();
        if ((full && again) || g.current.get(topic) !== payload) this.gatesPut(topic, payload);
      } catch (e) { this.log('warning', `gates: ${topic}: ${e && e.message}`); }
    }
  },

  /** 2 s after the subscribe: whatever the broker didn't hand over, there was none of. Ours go out. */
  gatesHistoryTake() {
    const h = gatesState(this).hist;
    if (h.taken.log && h.taken.phones) return;
    for (const what of ['log', 'phones']) {
      if (h.taken[what]) continue;
      h.taken[what] = true;
      h.takenBy[what] = 'timer';
    }
    // A slow broker may still hand the copy from before over: it merges for 10 s more.
    h.lateUntil = Date.now() + GATE_LOG_LATE_MS;
    this.gatesHistoryChanged(false);
  },

  /**
   * A retained log or phones copy on the broker. The first one after start
   * is the copy from before: after a power cut the file can be up to a
   * minute behind it, so the entries after the file's last one are taken
   * back (all of them when the file had none; none when the file's last
   * isn't in it, an older copy), and each phone newer than the file's. When
   * the 2 s window ran out first, a copy that isn't ours still merges for 10
   * s more (a slow broker). After that it is our echo, or someone else's
   * write, left alone: ours goes out again with the next change or pass.
   */
  gatesOnHistoryCopy(topic, message) {
    const h = gatesState(this).hist;
    const what = topic === `${ROOT}/gate/log` ? 'log' : 'phones';
    if (h.stopped) return;
    if (h.taken[what]) {
      const ours = this.gatesOurEcho(topic, message);
      const some = message && String(message).length;
      if (!ours && some && h.takenBy[what] === 'timer' && Date.now() < h.lateUntil) {
        this.log('info', `gates: ${topic} from before came late; taken back`);
      } else {
        if (!ours && some && !h.foreign) {
          h.foreign = true;
          this.log('warning', `gates: ${topic} was written by another client; ours goes out again with the next change`);
        }
        return;
      }
    }
    h.taken[what] = true;
    h.takenBy[what] = 'copy';
    const j = gateParse(message);
    let changed = false;
    if (what === 'log') {
      const theirs = j && j.v === 1 && Array.isArray(j.e) ? j.e.map(gateEntry).filter(Boolean) : [];
      let from = h.fileLast === null ? 0 : -1;
      for (let k = theirs.length - 1; from < 0 && k >= 0; k--) if (JSON.stringify(theirs[k]) === h.fileLast) from = k + 1;
      const back = from < 0 ? [] : theirs.slice(from);
      if (back.length) {
        h.e.splice(h.loaded, 0, ...back);
        h.loaded += back.length;
        if (h.e.length > GATE_LOG_MAX) h.e.splice(0, h.e.length - GATE_LOG_MAX);
        h.i = gateLastI(back, h.i);
        h.at = Date.now();
        changed = true;
        this.log('info', `gates: ${back.length} gate history entries taken back from the broker`);
      }
    } else {
      const before = this.gatePhonesCopy();
      gatePhonesMerge(h.phones, j);
      changed = this.gatePhonesCopy() !== before;
    }
    this.gatesHistoryChanged(changed);
  },

  /** A press about to send its ON: ziggate-history.md's `lastPress` {i, at, from, n, h, a, e}. */
  gatesPressRecord(ieee, r, sealed, at) {
    const g = gatesState(this);
    g.hist.i += 1;
    const rec = { i: g.hist.i, at, from: gatePhoneId(r.from), n: gateName(r.n), h: gateHow(r.h), a: !!sealed, e: r.expect === 'any' ? 'any' : 'closed', used: false };
    g.lastPressRec.set(ieee, rec);
    return rec;
  },

  /**
   * After a press's answer (never before it, never changing it): a press that
   * sent an ON gets its `p` row (`no_answer` unless the relay confirmed), a
   * may_be_open refusal its `x` row; nothing else is logged. The phone's
   * `seen` moves on, and a sensorless gate's confirmed press is noticed.
   */
  gatesLogPress(ieee, r, why, rec, sealed) {
    const g = gatesState(this);
    if (rec) {
      this.gatesLogAdd(gateEntry({ t: rec.at, g: ieee, k: 'p', i: rec.i, f: rec.from, n: rec.n, h: rec.h, a: rec.a ? 1 : undefined, w: why ? 'no_answer' : undefined }));
      this.gatesPhoneSeen(rec.from);
      const gate = g.gates.get(ieee);
      if (!why && gate && !gateHasSensor(gate)) this.gatesNotice('gatePressed', gate, rec);
    } else if (why === 'may_be_open') {
      const from = gatePhoneId(r.from);
      // One row per gate and phone in 10 s: a phone tapping on can't push the real rows out.
      const now = Date.now();
      const key = `${ieee}|${from || ''}`;
      const last = g.hist.refusedAt.get(key);
      if (last !== undefined && now - last >= 0 && now - last < GATE_REFUSED_ROW_MS) return;
      for (const [k, at] of g.hist.refusedAt) if (now - at >= GATE_REFUSED_ROW_MS || now < at) g.hist.refusedAt.delete(k);
      g.hist.refusedAt.set(key, now);
      this.gatesLogAdd(gateEntry({ t: Date.now(), g: ieee, k: 'x', w: why, f: from, n: gateName(r.n), h: gateHow(r.h), a: sealed ? 1 : undefined }));
      this.gatesPhoneSeen(from);
    }
  },

  gatesPhoneSeen(id) {
    const p = id ? gatesState(this).hist.phones.get(id) : null;
    if (!p) return;
    p.seen = Date.now();
    this.gatesHistoryChanged();
  },

  /**
   * Sensor changes from a report (gatesNoteSensor): `o` and `c` only on a
   * change to or from the learnt closedValue, against this gate's own
   * baseline (the last value of the sensor it has now). The first value
   * since start or since a re-mark changed the sensor or input (none in the
   * state cache) makes no row, but an open gate still gets its left open. A
   * sensor whose closedValue isn't learnt makes none.
   */
  gatesSensorHistory(moved) {
    const h = gatesState(this).hist;
    for (const { gate, key, after } of moved) {
      const b = h.base.get(gate.ieee);
      const before = b && b.key === key ? b.v : undefined;
      h.base.set(gate.ieee, { key, v: after });
      if (!gateHasSensor(gate) || after === undefined || after === null) continue;
      const closed = gate.sensor.closedValue;
      const open = after !== closed;
      if (before === undefined || before === null) {
        if (open) this.gatesArmLeftOpen(gate.ieee);
        else this.gatesClearLeftOpen(gate.ieee);
        continue;
      }
      if ((before !== closed) === open) continue;
      if (open) {
        this.gatesOpened(gate);
      } else {
        this.gatesClearLeftOpen(gate.ieee);
        this.gatesLogAdd(gateEntry({ t: Date.now(), g: gate.ieee, k: 'c' }));
      }
    }
  },

  /**
   * An opening: the press in the 60 s before explains it (`r`; one opening
   * per press), else it was the gate's own remote or button (`z`, D4: no
   * notice). Left open is armed again for this opening.
   */
  gatesOpened(gate) {
    const g = gatesState(this);
    const now = Date.now();
    const rec = g.lastPressRec.get(gate.ieee);
    const by = rec && !rec.used && now - rec.at >= 0 && now - rec.at <= GATE_OPENED_BY_MS ? rec : null;
    if (by) by.used = true;
    this.gatesLogAdd(gateEntry({ t: now, g: gate.ieee, k: 'o', r: by ? by.i : undefined, z: by ? undefined : 1 }));
    this.gatesArmLeftOpen(gate.ieee, true);
    if (!by) return;
    const last = g.hist.openedAt.get(gate.ieee);
    if (last !== undefined && now - last >= 0 && now - last < GATE_OPENED_NOTICE_MS) return;
    g.hist.openedAt.set(gate.ieee, now);
    this.gatesNotice('gateOpened', gate, by);
  },

  /** Left open: one timer per gate, armed on an opening ([again]: a new opening re-arms it), cleared on closed. */
  gatesArmLeftOpen(ieee, again = false) {
    const h = gatesState(this).hist;
    if (h.stopped) return;
    if (h.leftOpen.has(ieee)) {
      if (!again) return;
      clearTimeout(h.leftOpen.get(ieee));
    }
    h.leftOpen.set(ieee, this.gatesTimeout(() => {
      h.leftOpen.delete(ieee);
      if (h.stopped) return;
      const g = gatesState(this);
      const gate = g.gates.get(ieee);
      if (!gate || !gateHasSensor(gate)) return;
      const v = g.sensors.get(gateSensorKey(gate));
      if (v === undefined || v === null || v === gate.sensor.closedValue) return;
      // A sensor not heard from lately (a dead one whose cached "open" armed
      // this at start) says nothing about the gate now.
      if (!this.gatesSensorFresh(gate)) {
        this.log('info', `gates: ${gate.name || ieee}: left open not logged, its sensor has not reported lately`);
        return;
      }
      this.gatesLogAdd(gateEntry({ t: Date.now(), g: ieee, k: 'l' }));
      this.gatesNotice('gateLeftOpen', gate, null);
    }, GATE_LEFT_OPEN_MS));
  },

  gatesClearLeftOpen(ieee) {
    const h = gatesState(this).hist;
    if (!h.leftOpen.has(ieee)) return;
    clearTimeout(h.leftOpen.get(ieee));
    h.leftOpen.delete(ieee);
  },

  /** An unmarked gate: its timers, baseline and last press go; its rows stay. */
  gatesForgetHistory(ieee) {
    const g = gatesState(this);
    this.gatesClearLeftOpen(ieee);
    g.hist.base.delete(ieee);
    g.lastPressRec.delete(ieee);
    g.hist.openedAt.delete(ieee);
  },

  /**
   * A re-mark that changed the gate's sensor or input: nothing the old one
   * saw may make a row or a notice, so its baseline and left open go (the
   * seed that follows takes the new sensor's cached value, and arms left
   * open if it reads open).
   */
  gatesResetHistory(ieee) {
    this.gatesClearLeftOpen(ieee);
    gatesState(this).hist.base.delete(ieee);
  },

  /**
   * A gate notice (§2.2) to every phone that turned them on, as an alerts
   * event the phone reads, through the Alerts flow's push for one phone at
   * a time (onlyPhone keeps ntfy and Pushover out). Never to the presser's
   * own phone; left open has no presser and goes to every phone. `by` is the
   * phones map's name, then the press's, else null (the phone says "a
   * phone" in its language). Sent from a timer; with the alerts flow
   * passive (a Node-RED copy runs, or its first 40 s) or no Alerts config
   * on the hub, skipped with a log line.
   */
  gatesNotice(kind, gate, rec) {
    const h = gatesState(this).hist;
    if (h.stopped) return;
    const presser = rec && rec.from ? h.phones.get(rec.from) : null;
    const skip = new Set(presser && presser.alerts ? [presser.alerts] : []);
    const to = [];
    for (const [id, p] of h.phones) {
      if (!p.notify || !p.alerts || (rec && id === rec.from) || skip.has(p.alerts)) continue;
      skip.add(p.alerts);
      to.push(p.alerts);
    }
    if (!to.length) return;
    const by = rec ? (presser && presser.n) || rec.n || null : null;
    const device = gate.ieee;
    const name = gate.name;
    this.gatesTimeout(() => {
      if (h.stopped) return;
      const f = this.flowState && this.flowState.alerts;
      if (!f || !f.active) {
        this.log('info', `gates: ${kind} for ${name || device} not sent: the alerts flow is passive (a Node-RED copy runs, or it just started)`);
        return;
      }
      const cfg = f.store.cfg;
      if (!cfg) {
        this.log('info', `gates: ${kind} for ${name || device} not sent: Alerts are not set up on this hub`);
        return;
      }
      const payload = {
        v: 1, kind, connection: cfg.connection || null, home: cfg.home, device, name,
        cleared: false, value: null, at: this.clock().toISOString(), by,
      };
      for (const onlyPhone of to) {
        try { this.deliver('alerts', 'push', { onlyPhone, payload }); } catch (e) { this.log('warning', `gates: ${kind}: ${e && e.message}`); }
      }
    }, 0);
  },

  /**
   * zigdash/gate/phones/set {id, from, n?, alerts?, notify?}: the sender's
   * own entry (`from`), at home only. `alerts` is this phone's id in the
   * Home's Alerts config (null clears it); notify needs one. A new phone in
   * a full map makes room by the oldest `seen`.
   */
  gatesPhonesSet(r) {
    const h = gatesState(this).hist;
    if (gatesState(this).stopping) return 'stopped';
    const from = gatePhoneId(r.from);
    if (!from) return 'blocked';
    if (r.n !== undefined && typeof r.n !== 'string') return 'blocked';
    if (r.alerts !== undefined && r.alerts !== null && !gatePhoneId(r.alerts)) return 'blocked';
    if (r.notify !== undefined && typeof r.notify !== 'boolean') return 'blocked';
    const old = h.phones.get(from) || { notify: false };
    const n = r.n === undefined ? old.n : gateName(r.n);
    const alerts = r.alerts === undefined ? old.alerts : r.alerts || undefined;
    const notify = r.notify === undefined ? old.notify : r.notify;
    if (notify && !alerts) return 'blocked';
    h.phones.set(from, { ...(n ? { n } : {}), ...(alerts ? { alerts } : {}), notify, seen: Date.now() });
    gatePhonesBound(h.phones, from);
    this.gatesHistoryChanged();
    return null;
  },

  /**
   * Stop's synchronous part: from here on nothing in history arms a timer,
   * adds a row, writes or sends (a report can still come while stop()
   * awaits the unsubscribes), and its timers end.
   */
  gatesHaltHistory() {
    const h = gatesState(this).hist;
    h.stopped = true;
    clearTimeout(h.pubTimer);
    clearTimeout(h.writeTimer);
    h.pubTimer = null;
    h.writeTimer = null;
    h.leftOpen.forEach((t) => clearTimeout(t));
    h.leftOpen.clear();
  },

  /**
   * Stop's last part: the write in flight is awaited (3 s at most: a hung
   * fsync never hangs stop), then the file is written if anything changed
   * since. A write still in flight after that never renames over it.
   */
  async gatesStopHistory() {
    const h = gatesState(this).hist;
    this.gatesHaltHistory();
    if (h.writing) {
      let timer;
      const late = new Promise((resolve) => { timer = setTimeout(() => resolve('late'), GATE_STOP_WRITE_MS); });
      if (timer && typeof timer.unref === 'function') timer.unref();
      const won = await Promise.race([h.writing.then(() => 'done'), late]);
      clearTimeout(timer);
      if (won === 'late') {
        this.log('warning', `gates: ${GATE_LOG_FILE}: the write in flight did not end in 3 s; written again`);
        h.writing = null; // given up: a second stop() never waits for it again
      }
    }
    h.gen += 1; // a write in flight that wakes later never renames over this one
    // A rename already issued lands first, then this write goes over it.
    if (h.renaming) await h.renaming.catch(() => {});
    this.gatesWriteLog();
  },
});

/**
 * Why a Shelly gate's Switch.GetConfig {id:0} result [c] could leave its
 * switch on, or null: auto_off after [pressSeconds], off at power-up, its
 * input detached from the switch. The first field that drifted.
 */
function gateShellyDrift(c, pressSeconds) {
  if (!c || c.id !== 0) return 'shelly_unchecked';
  if (c.auto_off !== GATE_SHELLY_CONFIG.auto_off) return 'shelly_auto_off';
  if (c.auto_off_delay !== pressSeconds) return 'shelly_auto_off_delay';
  if (c.initial_state !== GATE_SHELLY_CONFIG.initial_state) return 'shelly_initial_state';
  if (c.in_mode !== GATE_SHELLY_CONFIG.in_mode) return 'shelly_in_mode';
  return null;
}

/**
 * A Shelly gate's sensor: always its own input:0, whatever ieee and property
 * a mark or copy says; only a boolean closedValue is kept (its input is one).
 */
function gateShellySensor(id, s) {
  if (!s || typeof s !== 'object') return null;
  return { ieee: id, property: GATE_SHELLY_INPUT, closedValue: typeof s.closedValue === 'boolean' ? s.closedValue : null };
}

/** Where a gate's sensor value is kept (g.sensors): a Shelly gate's own input, else the sensor's property. */
function gateSensorKey(gate) {
  return gate.kind === 'shelly' ? `${gate.ieee}|${GATE_SHELLY_INPUT}` : `${gate.sensor.ieee}|${gate.sensor.property}`;
}

/** A gate with a sensor whose closed value was learnt: the only kind with Opened, Closed and Left open. */
function gateHasSensor(gate) {
  return !!(gate && gate.sensor && gate.sensor.closedValue !== null && gate.sensor.closedValue !== undefined);
}

/** A phone id (gate or Alerts) as the app makes them, or undefined. */
function gatePhoneId(s) {
  return typeof s === 'string' && GATE_PHONE_RE.test(s) ? s : undefined;
}

/** A phone's name: no control characters, at most 24 UTF-16 units (a pair is never split), or undefined. */
function gateName(s) {
  if (typeof s !== 'string') return undefined;
  let n = s.replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/g, '').trim();
  if (n.length > GATE_NAME_MAX) {
    n = n.slice(0, GATE_NAME_MAX);
    if (/[\ud800-\udbff]$/.test(n)) n = n.slice(0, -1);
    n = n.trim();
  }
  return n || undefined;
}

function gateHow(s) {
  return typeof s === 'string' && GATE_HOW_RE.test(s) ? s : undefined;
}

/** A log entry with only its known keys, in one order (so two copies compare as JSON), or null. */
function gateEntry(e) {
  if (!e || typeof e !== 'object' || typeof e.t !== 'number' || !Number.isFinite(e.t)) return null;
  if (typeof e.g !== 'string' || !e.g || e.g.length > 64 || !GATE_LOG_KINDS.has(e.k)) return null;
  const out = { t: e.t, g: e.g, k: e.k };
  if (Number.isSafeInteger(e.i) && e.i > 0) out.i = e.i;
  if (gatePhoneId(e.f)) out.f = e.f;
  const n = gateName(e.n);
  if (n) out.n = n;
  if (gateHow(e.h)) out.h = e.h;
  if (e.a === 1) out.a = 1;
  if (typeof e.w === 'string' && GATE_HOW_RE.test(e.w)) out.w = e.w;
  if (Number.isSafeInteger(e.r) && e.r > 0) out.r = e.r;
  if (e.z === 1) out.z = 1;
  return out;
}

/** The highest press counter in [entries] (`i`, or an opening's `r`) and [i]. */
function gateLastI(entries, i) {
  let max = i;
  for (const e of entries) max = Math.max(max, e.i || 0, e.r || 0);
  return max;
}

/** A phones map entry, cleaned, or null. */
function gatePhone(e) {
  if (!e || typeof e !== 'object') return null;
  const n = gateName(e.n);
  const alerts = gatePhoneId(e.alerts);
  const seen = typeof e.seen === 'number' && Number.isFinite(e.seen) ? e.seen : 0;
  return { ...(n ? { n } : {}), ...(alerts ? { alerts } : {}), notify: e.notify === true && !!alerts, seen };
}

/** [raw] ({id: entry}) into [map]: each phone the newer of the two by `seen`, then bounded. */
function gatePhonesMerge(map, raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return;
  for (const [id, e] of Object.entries(raw)) {
    const p = gatePhoneId(id) ? gatePhone(e) : null;
    if (!p) continue;
    const mine = map.get(id);
    if (!mine || p.seen > mine.seen) map.set(id, p);
  }
  gatePhonesBound(map);
}

/** At most 50 phones: the oldest `seen` makes room (never [keep], the one just set). */
function gatePhonesBound(map, keep) {
  while (map.size > GATE_PHONES_MAX) {
    let oldest = null;
    for (const [id, p] of map) if (id !== keep && (oldest === null || p.seen < map.get(oldest).seen)) oldest = id;
    if (oldest === null) return;
    map.delete(oldest);
  }
}

/** A short hash of a published copy, to know our echo without keeping the copy. */
function gateHash(s) {
  return require('crypto').createHash('sha1').update(String(s)).digest('base64');
}

/** The bytes [payload] on [topic] takes on the relay once sealed (remoteSend: iv, JSON, tag). */
function gateSealedSize(topic, payload) {
  return 12 + Buffer.byteLength(JSON.stringify({ topic, payload, at: Date.now(), dir: 's' })) + 16;
}

/** What gatesResolve returns when resolveEntity threw (a hit: fails closed). */
const gateResolveFailed = Symbol('resolve failed');

/**
 * Zigbee2MQTT's reading of [topic]: {bridge: true} for a bridge request (any
 * case, any segment under the base), {type: 'get'|'set', id} for a device or
 * group command (its topic regex, `^<base>/(?!bridge)(.+?)/(get|set)(?:/(.+))?$`),
 * or null for anything it doesn't take as a command.
 */
function gateTopic(base, topic) {
  if (typeof topic !== 'string' || !topic.startsWith(`${base}/`)) return null;
  const rest = topic.slice(base.length + 1);
  if (rest.split('/').some((part) => part.toLowerCase() === 'bridge')) return { bridge: true };
  const m = /^(?!bridge)(.+?)\/(get|set)(?:\/(.+))?$/.exec(rest);
  return m ? { type: m[2], id: m[1] } : null;
}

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

ZigDashEngine.gates = { GATES_FILE, GATE_LOG_FILE, GATE_SENSOR_WINDOWS, gateCanonical, gateEntry, gateName, gateOnline, gatePbkdf2, gateSealedSize, gateTopic };
