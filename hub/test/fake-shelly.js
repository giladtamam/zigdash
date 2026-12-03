// A fake Shelly 1 Gen4 for the Engine's tests: Shelly's Gen2+ RPC over MQTT,
// built only from the published API docs (https://shelly-api-docs.shelly.cloud/gen2):
// General/RPCProtocol, General/RPCChannels (MQTT), General/Notifications,
// General/CommonErrors and the component pages it names below.
//
// - Requests arrive on <prefix>/rpc ({id, src, method, params}); the reply goes
//   to <src>/rpc as {id, src: <device id>, dst: <src>, result | error}.
// - Status changes go to <prefix>/events/rpc as NotifyStatus (MQTT rpc_ntf), and
//   the whole component status to <prefix>/status/<component> (status_ntf).
// - <prefix>/online: true once connected, false from the broker as the Last Will.
//
// No broker: what the device publishes is kept in `published` (and passed to
// `publish` if given), and `mqttIn` is the broker handing it a message.
'use strict';

const ERR = { invalid: -103, notFound: -105 }; // General/CommonErrors

class RpcError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}

const clone = (v) => JSON.parse(JSON.stringify(v));
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const now = () => Math.round(Date.now() / 10) / 100; // unix seconds, as `ts`

// momentary and cycle need a stateless input (type button); this one has a state.
const IN_MODES = ['follow', 'flip', 'detached', 'activate'];
const INITIAL_STATES = ['off', 'on', 'restore_last', 'match_input'];

function fakeShelly({ mac = 'A1B2C3D4E5F6', output = false, input = false, publish } = {}) {
  const id = `shelly1g4-${mac.toLowerCase()}`;
  const published = [];

  // ---------- config (each component's GetConfig, as in its docs page) ----------
  const config = {
    sys: { // Sys.GetConfig
      device: { name: null, mac, fw_id: '20260101-000000/2.0.0-g0000000', eco_mode: false, discoverable: false, tls_check_cert_validity_time: true, enhanced_security: false },
      location: { tz: 'Asia/Jerusalem', lat: 32.794, lon: 34.989 },
      debug: { mqtt: { enable: false }, websocket: { enable: false }, udp: { addr: null } },
      ui_data: {},
      rpc_udp: { dst_addr: null, listen_port: null },
      sntp: { server: 'time.google.com' },
      cfg_rev: 0,
    },
    cloud: { enable: false, server: 'iot.shelly.cloud:6012/jrpc' }, // Cloud.GetConfig
    ble: { rpc: { enable: true } }, // BLE.GetConfig (2.0.0: no top-level enable)
    matter: { enable: true }, // Matter.GetConfig
    mqtt: { // MQTT.GetConfig
      enable: true, server: 'broker.local:1883', client_id: null, user: null, ssl_ca: null, topic_prefix: id,
      rpc_ntf: true, status_ntf: false, use_client_cert: false, enable_rpc: true, enable_control: true,
    },
    switch: { // Switch.GetConfig, without the power metering keys a Shelly 1 does not have
      id: 0, name: null, in_mode: 'follow', in_locked: false, initial_state: 'match_input',
      auto_on: false, auto_on_delay: 60, auto_off: false, auto_off_delay: 60,
      power_restore_delay_enable: false, power_restore_delay: 60,
    },
  };
  const readOnly = new Set(['sys.device.mac', 'sys.device.fw_id', 'sys.cfg_rev', 'switch.id']);
  const restartRequired = { mqtt: true, ble: true }; // the SetConfig examples; the rest say false
  const writeOnly = new Set(['mqtt.pass']); // set with user, never shown in GetConfig
  const defaults = { 'switch.power_restore_delay': 60 }; // null resets it
  const secrets = {};
  const scripts = []; // Script.List: {id, name, enable, running}
  const schedules = { jobs: [], rev: 0 }; // Schedule.List
  const webhooks = { hooks: [], rev: 0 }; // Webhook.List

  // ---------- state ----------
  const st = { powered: true, online: false, output, input, source: 'init', tag: null, timer: null };
  let mqttLive = clone(config.mqtt); // MQTT config takes effect at boot (restart_required)
  const prefix = () => mqttLive.topic_prefix || id;

  const send = (topic, payload, retain = false) => {
    const m = { topic, payload: typeof payload === 'string' ? payload : JSON.stringify(payload), retain };
    published.push(m);
    if (publish) publish(m.topic, m.payload, m.retain);
  };
  const fromDevice = (topic, payload, retain) => { if (st.online) send(topic, payload, retain); };

  const switchStatus = () => {
    const s = { id: 0, source: st.source, tag: st.tag, output: st.output, temperature: { tC: 41.2, tF: 106.2 } };
    return st.timer ? { ...s, ...timerFields() } : s;
  };
  const inputStatus = () => ({ id: 0, state: st.input });
  const fullStatus = { 'switch:0': switchStatus, 'input:0': inputStatus }; // status_ntf components

  const notifyEvent = (params) => {
    if (mqttLive.rpc_ntf) fromDevice(`${prefix()}/events/rpc`, { src: id, dst: `${prefix()}/events`, method: 'NotifyEvent', params });
  };

  /** NotifyStatus with what changed (General/Notifications), and the whole status with status_ntf. */
  const notify = (changes) => {
    if (mqttLive.rpc_ntf) fromDevice(`${prefix()}/events/rpc`, { src: id, dst: `${prefix()}/events`, method: 'NotifyStatus', params: { ts: now(), ...changes } });
    if (mqttLive.status_ntf) for (const k of Object.keys(changes)) if (fullStatus[k]) fromDevice(`${prefix()}/status/${k}`, fullStatus[k]());
  };

  // ---------- the switch ----------
  // One timer at a time (Switch status: timer_type toggle_after, auto_off, auto_on or power_restore_delay).
  const timerFields = () => ({ timer_started_at: st.timer.started_at, timer_duration: st.timer.duration, timer_type: st.timer.type });
  const startTimer = (type, seconds, fire) => {
    st.timer = { type, started_at: now(), duration: seconds, handle: setTimeout(fire, seconds * 1000) };
  };
  const clearTimer = () => { if (st.timer) { clearTimeout(st.timer.handle); st.timer = null; } };

  /**
   * Sets the output, starting toggle_after's flip-back or the auto_on / auto_off timer.
   * Any command cancels the running timer, a power_restore_delay countdown included.
   */
  const setOutput = (on, source, toggleAfter, tag = null) => {
    const was = st.output;
    const hadTimer = !!st.timer;
    const hadTag = st.tag;
    clearTimer();
    st.output = on;
    st.source = source;
    st.tag = tag;
    const sw = config.switch;
    const type = toggleAfter ? 'toggle_after' : on ? sw.auto_off && 'auto_off' : sw.auto_on && 'auto_on';
    if (type) startTimer(type, toggleAfter || sw[`${type}_delay`], () => setOutput(!on, 'timer'));
    if (was !== on || hadTimer || st.timer) {
      // Keys that leave the status are notified as null (General/Notifications).
      const timer = st.timer ? timerFields() : hadTimer ? { timer_started_at: null, timer_duration: null, timer_type: null } : {};
      notify({ 'switch:0': { id: 0, output: on, source, ...(tag !== hadTag ? { tag } : {}), ...timer } });
    }
    return was;
  };

  /** The physical input changed: Input status, then the Switch per in_mode. */
  const setInput = (state) => {
    if (st.input === state) return;
    st.input = state;
    if (!st.powered) return;
    notify({ 'input:0': inputStatus() });
    const sw = config.switch;
    if (sw.in_locked) return;
    if (sw.in_mode === 'follow') setOutput(state, 'button');
    else if (sw.in_mode === 'flip') setOutput(!st.output, 'button');
    else if (sw.in_mode === 'activate' && state) setOutput(true, 'button'); // restarts auto_off
  };

  // ---------- config changes ----------
  const typeOk = (cur, v) => {
    if (cur === null || typeof cur === 'string') return v === null || typeof v === 'string';
    return typeof v === typeof cur;
  };

  /** Checks a SetConfig `config` against the current one: known keys, same types, enums. */
  const check = (cur, patch, path) => {
    if (!isObj(patch)) throw new RpcError(ERR.invalid, `Invalid argument '${path}'`);
    for (const [k, v] of Object.entries(patch)) {
      const p = `${path}.${k}`;
      if (writeOnly.has(p) && (v === null || typeof v === 'string')) continue;
      if (v === null && p in defaults) continue;
      if (!(k in cur) || readOnly.has(p)) throw new RpcError(ERR.invalid, `Invalid argument '${p}'`);
      if (isObj(cur[k])) {
        if (Object.keys(cur[k]).length) check(cur[k], v, p);
        else if (!isObj(v)) throw new RpcError(ERR.invalid, `Invalid argument '${p}'`);
        continue;
      }
      if (!typeOk(cur[k], v)) throw new RpcError(ERR.invalid, `Invalid argument '${p}'`);
    }
  };
  const merge = (cur, patch, path) => {
    for (const [k, v] of Object.entries(patch)) {
      const p = `${path}.${k}`;
      if (writeOnly.has(p)) secrets[p] = v;
      else if (v === null && p in defaults) cur[k] = defaults[p];
      else if (isObj(cur[k]) && Object.keys(cur[k]).length) merge(cur[k], v, p);
      else cur[k] = clone(v);
    }
  };

  /** The SetConfig of one component; the device notes the new cfg_rev (General/Notifications, ex. 3). */
  const setConfig = (component, patch) => {
    check(config[component], patch, component);
    if (component === 'switch') {
      if (patch.in_mode !== undefined && !IN_MODES.includes(patch.in_mode)) throw new RpcError(ERR.invalid, "Invalid argument 'switch.in_mode'");
      if (patch.initial_state !== undefined && !INITIAL_STATES.includes(patch.initial_state)) throw new RpcError(ERR.invalid, "Invalid argument 'switch.initial_state'");
      for (const k of ['auto_on_delay', 'auto_off_delay']) if (typeof patch[k] === 'number' && !(patch[k] > 0)) throw new RpcError(ERR.invalid, `Invalid argument 'switch.${k}'`);
      const d = patch.power_restore_delay;
      if (typeof d === 'number' && !(d >= 1 && d <= 600)) throw new RpcError(ERR.invalid, "Invalid argument 'switch.power_restore_delay'");
    }
    const restart = !!restartRequired[component];
    if (!Object.keys(patch).length) return { restart_required: restart };
    merge(config[component], patch, component);
    config.sys.cfg_rev++;
    notify({ sys: { cfg_rev: config.sys.cfg_rev } });
    // The common config_changed event (General/Notifications).
    const ts = now();
    const event = component === 'switch' ? { component: 'switch:0', id: 0 } : { component };
    notifyEvent({ ts, events: [{ ...event, event: 'config_changed', restart_required: restart, ts, cfg_rev: config.sys.cfg_rev }] });
    return { restart_required: restart };
  };

  // ---------- methods ----------
  const switchId = (p) => {
    if (p.id === undefined) throw new RpcError(ERR.invalid, "Missing required 'id'");
    if (p.id !== 0) throw new RpcError(ERR.notFound, `Bad id=${p.id}`);
  };
  const configOf = (p) => {
    if (p.config === undefined) throw new RpcError(ERR.invalid, "Missing required 'config'");
    return p.config;
  };

  const methods = {
    'shelly.getdeviceinfo': () => ({ // Shelly.GetDeviceInfo
      id, mac, model: 'S4SW-001X16EU', gen: 4,
      fw_id: config.sys.device.fw_id, ver: config.sys.device.fw_id.split('/')[1].split('-')[0], app: 'S1G4',
      auth_en: false, auth_domain: null, discoverable: config.sys.device.discoverable, enhanced_security: config.sys.device.enhanced_security,
    }),
    'switch.set': (p) => {
      switchId(p);
      if (typeof p.on !== 'boolean') throw new RpcError(ERR.invalid, "Missing required 'on'");
      if (p.toggle_after !== undefined && !(typeof p.toggle_after === 'number' && p.toggle_after > 0)) throw new RpcError(ERR.invalid, "Invalid argument 'toggle_after'");
      if (p.tag !== undefined && p.tag !== null && !(typeof p.tag === 'string' && p.tag.length <= 20)) throw new RpcError(ERR.invalid, "Invalid argument 'tag'");
      return { was_on: setOutput(p.on, 'MQTT', p.toggle_after, p.tag ?? null) };
    },
    'switch.getstatus': (p) => { switchId(p); return switchStatus(); },
    'switch.getconfig': (p) => { switchId(p); return clone(config.switch); },
    'switch.setconfig': (p) => { switchId(p); return setConfig('switch', configOf(p)); },
    'input.getstatus': (p) => {
      if (p.id === undefined) throw new RpcError(ERR.invalid, "Missing required 'id'");
      if (p.id !== 0) throw new RpcError(ERR.notFound, `Bad id=${p.id}`);
      return inputStatus();
    },
    'wifi.getstatus': () => ({ sta_ip: '192.168.1.60', status: 'got ip', ssid: 'Home', channel: 6, rssi: -58, ap_client_count: 0 }),
    'script.list': () => ({ scripts: clone(scripts) }),
    'schedule.list': () => clone(schedules),
    'webhook.list': () => clone(webhooks),
  };
  for (const c of ['sys', 'cloud', 'ble', 'matter', 'mqtt']) {
    methods[`${c}.getconfig`] = () => clone(config[c]);
    methods[`${c}.setconfig`] = (p) => setConfig(c, configOf(p));
  }

  /** One request frame on <prefix>/rpc. Docs write both MQTT.GetConfig and Mqtt.GetConfig: names are matched without case. */
  const rpc = (message) => {
    let req;
    try { req = JSON.parse(String(message)); } catch { return; }
    if (!isObj(req) || typeof req.src !== 'string' || !req.src) return; // nowhere to answer
    const reply = { id: req.id, src: id, dst: req.src };
    try {
      if (req.id === undefined) throw new RpcError(ERR.invalid, "Missing required 'id'");
      const fn = typeof req.method === 'string' && methods[req.method.toLowerCase()];
      if (!fn) throw new RpcError(404, `No handler for ${req.method}`); // not in CommonErrors: what devices answer
      reply.result = fn(isObj(req.params) ? req.params : {});
    } catch (e) {
      if (!(e instanceof RpcError)) throw e;
      reply.error = { code: e.code, message: e.message };
    }
    fromDevice(`${req.src}/rpc`, reply);
  };

  // ---------- the connection and power ----------
  const goOnline = () => {
    if (!st.powered || st.online || !mqttLive.enable) return;
    st.online = true;
    send(`${prefix()}/online`, 'true', true);
  };
  /** The connection drops: the broker publishes the Last Will. */
  const goOffline = () => {
    if (!st.online) return;
    st.online = false;
    send(`${prefix()}/online`, 'false', true);
  };

  /**
   * Boots after a power loss: initial_state applies, after power_restore_delay when
   * that is on and could turn the output on. The Switch docs list match_input as such
   * a case whatever the input is at boot: it reads the input when the delay ends.
   */
  const boot = () => {
    st.powered = true;
    mqttLive = clone(config.mqtt);
    const sw = config.switch;
    const last = st.output;
    const resolved = () => ({ off: false, on: true, restore_last: last, match_input: st.input })[sw.initial_state];
    st.output = false;
    st.source = 'init';
    goOnline();
    if (sw.power_restore_delay_enable && (sw.initial_state === 'match_input' || resolved())) {
      startTimer('power_restore_delay', sw.power_restore_delay, () => setOutput(resolved(), 'power_restore_delay'));
    } else if (resolved()) setOutput(true, 'init'); // starts auto_off if set
  };
  const powerOff = () => {
    goOffline();
    clearTimer();
    st.powered = false;
  };

  goOnline();

  const deliver = (message) => { if (st.online && mqttLive.enable_rpc) rpc(message); };
  const all = (topic) => published.filter((p) => p.topic === topic);
  let nextId = 1;
  return {
    id, published, scripts, schedules, webhooks,
    get prefix() { return prefix(); },
    get online() { return st.online; },
    get output() { return st.output; },
    get input() { return st.input; },
    /** The broker hands the device a message (only <prefix>/rpc is subscribed, only while online). */
    mqttIn: (topic, message) => { if (topic === `${prefix()}/rpc`) deliver(message); },
    /** A request as the Engine sends it; returns the reply frame, or undefined if none came. */
    call: (method, params, src = 'zigdash-test') => {
      const rid = nextId++;
      const req = { id: rid, src, method };
      if (params !== undefined) req.params = params;
      const before = published.length;
      deliver(JSON.stringify(req));
      const m = published.slice(before).find((p) => p.topic === `${src}/rpc` && JSON.parse(p.payload).id === rid);
      return m && JSON.parse(m.payload);
    },
    all,
    at: (topic) => { const m = all(topic).at(-1); return m && m.payload; },
    /** NotifyStatus params sent so far. */
    notifications: () => all(`${prefix()}/events/rpc`).map((p) => JSON.parse(p.payload)).filter((f) => f.method === 'NotifyStatus').map((f) => f.params),
    goOffline,
    goOnline,
    powerOff,
    powerOn: boot,
    /** Power goes and comes back; `during` runs while it is off (e.g. flip the input). */
    powerCut: (during) => { powerOff(); if (during) during(); boot(); },
    setInput,
    /** A config change the Engine did not make (the Shelly app, the web UI): same checks as SetConfig. */
    configure: (component, patch) => {
      try { return setConfig(component, patch); } catch (e) { throw e instanceof RpcError ? new Error(e.message) : e; }
    },
    config: (component) => clone(config[component]),
    stop: clearTimer,
  };
}

module.exports = { fakeShelly };
