// The one stand-in for a Shelly 1 Gen4: what its two programs and our installer see of it, after Shelly's docs (firmware 2.2).
// The tests run it on a clock they move by hand, the simulated Shelly (live.mjs) on the real one. Where the docs leave something
// open it does the less kind thing, or both, by an option. What a program does that it shouldn't (more timers or calls than
// allowed, a timer cleared that is over, a command from inside the contact's own news …) is in [faults].
import vm from 'node:vm';
import crypto from 'node:crypto';
import { parse, serviceData, advert } from './bthome.mjs';

/** Time that passes only when told to. */
export function handTime(t = 0) {
  const due = new Map(); let n = 0;
  return {
    now: () => t,
    at: (ms, f) => { due.set(++n, { at: t + ms, f }); return n; },
    drop: (h) => due.delete(h),
    pass(ms) {
      const end = t + ms;
      for (;;) {
        let h = 0, next = null;
        for (const [k, x] of due) if (x.at <= end && (!next || x.at < next.at)) { h = k; next = x; }
        if (!next) break;
        due.delete(h); t = Math.max(t, next.at); next.f();
      }
      t = end;
    },
    /** It was busy for [ms]: what was due meanwhile comes late. */
    skip: (ms) => { t += ms; },
  };
}
export const wallTime = { now: () => Math.floor(performance.now()), at: (ms, f) => setTimeout(f, ms), drop: (h) => clearTimeout(h) };

const NAME = 'shelly1g4-0123456789ab';
/** What a new Shelly is set to: all on that can be. */
const factory = () => ({
  'switch:0': { id: 0, name: null, in_mode: 'follow', in_locked: false, initial_state: 'match_input', auto_on: false, auto_on_delay: 60, auto_off: false, auto_off_delay: 60 },
  'input:0': { id: 0, name: null, type: 'switch', enable: true, invert: false, factory_reset: true },
  mqtt: { enable: false, server: null, client_id: NAME, user: null, ssl_ca: null, topic_prefix: NAME, rpc_ntf: true, status_ntf: false, use_client_cert: false, enable_rpc: true, enable_control: true },
  ble: { rpc: { enable: true } }, cloud: { enable: true, server: null }, matter: { enable: true }, zigbee: { enable: true }, modbus: { enable: true }, knx: { enable: true, ia: '15.15.255', routing: { addr: '224.0.23.12:3671' } }, ws: { enable: true, server: null, ssl_ca: 'ca.pem' },
  wifi: { ap: { ssid: 'Shelly1G4-0123456789AB', is_open: true, enable: true, range_extender: { enable: false } }, sta: { ssid: null, is_open: true, enable: false, ipv4mode: 'dhcp', ip: null, netmask: null, gw: null, nameserver: null }, sta1: { ssid: null, is_open: true, enable: false, ipv4mode: 'dhcp', ip: null, netmask: null, gw: null, nameserver: null }, roam: { rssi_thr: -80, interval: 60 } },
  sys: { device: { name: null, mac: '0123456789AB', fw_id: '20251120-101010/2.2.1-g0123456', eco_mode: false, discoverable: true, tls_check_cert_validity_time: true, enhanced_security: true }, location: { tz: null, lat: null, lon: null }, debug: { mqtt: { enable: false }, websocket: { enable: false }, udp: { addr: null } }, ui_data: {}, rpc_udp: { dst_addr: null, listen_port: null }, sntp: { server: 'time.google.com' }, cfg_rev: 1 },
});
/** What outlives a restart: its settings and its programs {id, name, enable, code, store, errors}. */
export const flash = () => ({ config: factory(), secrets: {}, ca: null, scripts: new Map(), auth: null, hooks: [], jobs: [], extra: [] });
/** Settings that can be written and are never shown (docs). */
const SECRET = ['mqtt.pass', 'wifi.ap.pass', 'wifi.sta.pass', 'wifi.sta1.pass'];
/** What takes a restart before it counts (docs: their SetConfig says so). */
const LATER = ['mqtt', 'ble', 'matter', 'zigbee', 'modbus', 'knx'];
/** A program's place in it. */
export const script = (id, name, code, enable = true, store = new Map()) => ({ id, name, code, enable, store, errors: [] });

const copy = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)));
/** Shelly's JSON: an error on text that isn't valid (docs). Stricter here: on anything that isn't plain. */
const strict = { parse: JSON.parse, stringify: (x) => { const s = JSON.stringify(x); if (s && /[^\x20-\x7e]/.test(s)) throw new Error('not valid text'); return s; } };
/** As the Shelly reads a program: a function can't be called before its own line (docs). */
const unhoisted = (code) => code.replace(/^function ([\w$]+)\(/gm, 'var $1 = function $1(');
/** A program that was given wrong arguments is aborted, whatever it catches (docs). */
class Abort extends Error {}

/** The power goes at [t] (the clock's time), and what was written of [k] in the second before it doesn't last. */
export function lose(store, k, t) {
  for (const w of (store.log ?? []).filter((w) => w.k === k && t - w.t >= 0 && t - w.t < 1000).reverse()) if (w.was === undefined) store.delete(k); else store.set(k, w.was);
}

/** A Shelly that has been running for [up] ms.
 * [kept]: what outlives a restart. [log]: every real closing of its contact {ms, …who}, kept by the caller through restarts.
 * [own]: its own count of closings {n, lasts}; null: this model has none; lasts false: it starts over with each start.
 * [told]: whether it tells of its contact's change before or after it answers the command. [lag]: the contact follows a command
 * this much later. [toggles], [autoOff]: its first two layers work. [drops]: says of each change whether it forgets to tell it.
 * [second]: what a second subscription to a topic does: 'adds', 'replaces', 'refuses'. [keeps]: a subscription outlives a new
 * connection. [twice]: each message comes twice, whatever makes it so. [hold]: the caller starts it, by boot(). [frees]: a timer that runs once is free 'before' or 'after' its work. [says]: the status of a program that crashed
 * the Shelly says so. [off]: and the Shelly has switched it off. [out](topic, text, {qos, retain}): what goes to the broker. */
export function shelly({
  clock = handTime(), up = 1000, kept = flash(), log = [], own = null, out = () => {}, change = (code) => code, hooks = {},
  told = 'before', lag = 0, toggles = true, autoOff = true, drops = () => false, second = 'adds', keeps = true, twice = false, frees = 'after', says = true, off = true, numbers = false, online = true, hold = false,
} = {}) {
  const d = {
    clock, kept, log, own, out, told, lag, toggles, autoOff, drops, second, keeps, twice, frees, says, off, numbers, online,
    faults: [], uncaught: [], events: [], commands: 0, ons: 0, scans: 0, unixtime: null, sensor: null, tC: 41.3, rssi: -61, memory: 9600,
    version: '2.2.1', bare: false, filters: true,        // bare: no temperature, signal or memory in its statuses; filters: it hears only whom it was told to
    part: 0.37,                                          // of a millisecond, in its running time: the docs say only that it's a number
    quotes: true,                                        // a text that Script.Eval finds comes back in quotes, or without: not said either
    capitals: false,                                     // how it writes a Bluetooth address, and compares it with a filter: not said either
    ip: '192.168.0.101',                                 // in the Wi-Fi that it is on; null: on none
    broken: false, stuck: false, deaf: false, slow: 0, fails: new Set(), silent: new Set(), // what goes wrong on purpose
    safe: false, falls: [], restarts: 0, askedAt: [], who: {}, // askedAt: when a program asked for a restart; who: what stands behind the next command
    running: new Map(), contact: false, source: 'init',
  };
  const fault = (what) => { d.faults.push(what); };
  let bootedAt = 0, shift = 0, dead = false, later = false, inside = null, busy = false, news = false, closedAt = 0, closer = null, toggle = null, auto = null, heardOnAir = new Map();
  const due = [];                      // what the Shelly does once the program's function has ended
  const flush = () => { if (busy || inside) return; busy = true; try { while (due.length) due.shift()(); } finally { busy = false; } };
  d.now = () => clock.now();
  d.up = () => clock.now() - bootedAt + shift;
  /** Its running time starts over at [to]; what it is waiting for goes on. */
  d.jump = (to) => { shift += to - d.up(); };

  // ---- the contact
  const drop = (h) => { if (h !== null) clock.drop(h); return null; };
  /** It changes (or can't). Returns what tells the programs. */
  const move = (on, source, who) => {
    toggle = drop(toggle);
    if (d.contact === on || (d.stuck && !on)) return () => {};
    auto = drop(auto);
    d.contact = on; d.source = source; d.onContact?.(on);
    if (on) { closedAt = clock.now(); closer = { ...who }; log.push(closer); if (own) own.n++; } else closer.ms = clock.now() - closedAt;
    const lost = d.deaf || d.drops(on, closer);
    if (lost) closer.dropped = true;
    return () => { if (!lost) tell('switch:0', { id: 0, output: on, source }); };
  };
  d.closedFor = () => clock.now() - closedAt;
  /** The closing going on counts as [another] one from now on: the program that saw it begin was stopped. */
  d.split = (another) => { closer = another; log.push(another); closedAt = clock.now(); };
  /** Something else than a program moves it. Returns what tells the programs. */
  d.move = (on, source, who = d.who) => { const f = move(on, source, who); if (on && d.contact && d.autoOff === 'all') openAfter(); return () => { f(); flush(); }; };
  const openAfter = () => { const c = kept.config['switch:0']; if (c.auto_off && auto === null) auto = clock.at(c.auto_off_delay * 1000, () => { auto = null; move(false, 'timer')(); flush(); }); };
  const command = ({ id, on, toggle_after: s }, source, who) => {
    if (id !== 0 || typeof on !== 'boolean') return { code: -103, message: 'Invalid argument' };
    if (d.broken) return { code: -109, message: 'the contact does not move' };
    const was = d.contact, go = () => {
      const before = d.contact, f = move(on, source, who);
      if (on && !before && d.contact) d.ons++;
      if (on && d.contact && d.autoOff) openAfter();
      if (s && d.toggles) toggle = clock.at(s * 1000, () => { toggle = null; move(!on, 'timer')(); flush(); });
      return f;
    };
    if (on) d.commands++;
    if (on && d.lag) { clock.at(d.lag, () => { go()(); flush(); }); return { result: { was_on: was } }; }
    return { result: { was_on: was }, tell: go() };
  };
  /** Each change of a component, to every program that listens. */
  const tell = (component, delta) => {
    for (const s of [...d.running.values()]) for (const { f, u } of [...s.statusHandlers]) enter(s, () => { news = component === 'switch:0'; try { f({ component, id: 0, delta: copy(delta) }, u); } finally { news = false; } });
  };
  d.tell = (component, delta) => { tell(component, delta); flush(); };
  /** An event of the Shelly's own, to every program that listens. */
  d.event = (e) => { for (const s of [...d.running.values()]) for (const { f, u } of [...s.eventHandlers]) enter(s, () => f(copy(e), u)); flush(); };
  /** The wire on its input changes. */
  d.wire = (state) => { d.sensor = state; if (kept.config['input:0'].enable) d.tell('input:0', { id: 0, state }); };

  // ---- programs
  const enter = (s, f) => {            // everything that goes into a program
    if (dead || d.running.get(s.meta.id) !== s) return undefined;
    const was = inside; inside = s;
    try { return f(); } catch (e) { if (!(e instanceof Abort)) s.aborted = e; } finally { inside = was; if (s.aborted) end(s, s.aborted); if (s.crashes) { s.crashes = false; due.push(() => d.crash(s.meta.id)); } }
    return undefined;
  };
  const end = (s, why) => {            // it stops: its timers, handlers and subscriptions are gone
    if (d.running.get(s.meta.id) !== s) return;
    d.running.delete(s.meta.id);
    for (const x of s.timers.values()) clock.drop(x.job);
    if (why) { s.meta.errors = ['error']; d.uncaught.push(`${s.meta.name}: ${why.stack ?? why}`); }
  };
  d.stop = (id = 1) => { const s = d.running.get(id); if (s) { s.meta.errors = []; end(s); } };
  d.start = (id = 1) => {
    const meta = kept.scripts.get(id);
    if (!meta || d.running.has(id) || dead) return;
    meta.errors = []; meta.store.log ??= [];
    const s = { meta, timers: new Map(), calls: 0, statusHandlers: [], eventHandlers: [], subs: [], onConnect: null, scan: null, onScan: null, aborted: null };
    d.running.set(id, s);
    s.ctx = vm.createContext({ ...api(s), ...hooks[id] });
    enter(s, () => vm.runInContext(unhoisted(change(meta.code, id)), s.ctx));
    flush();
  };
  /** Runs a piece of code inside a program (Script.Eval), with its errors. */
  d.run = (code, id = 1) => {
    const s = d.running.get(id); if (!s) return undefined;
    const was = inside; inside = s;
    try { return vm.runInContext(code, s.ctx); } finally { inside = was; flush(); }
  };

  function api(s) {
    const abort = (what) => { s.aborted = new Abort(`wrong arguments: ${what}`); throw s.aborted; };
    const need = (right, what) => { if (!right) abort(what); };
    const limit = (right, what) => { if (!right) { fault(`${s.meta.name}: ${what}`); throw new Error(what); } };
    const { store } = s.meta;
    return {
      JSON: strict, print: () => {}, console: { log: () => {} },
      crash: () => { s.crashes = true; throw new Error('crash'); }, // what a program of the tests calls to bring the Shelly down
      Timer: {
        set(ms, repeat, f, u) {
          need(typeof ms === 'number' && ms >= 0 && typeof repeat === 'boolean' && typeof f === 'function', 'Timer.set');
          limit(s.timers.size < 5, 'a sixth timer');
          let h = 1; while (s.timers.has(h)) h++; // the number of one that is over is given again
          const x = { job: null, ms, repeat, at: clock.now() + ms };
          const run = () => {
            if (repeat) { x.job = clock.at(ms, run); x.at = clock.now() + ms; } else if (d.frees === 'before') s.timers.delete(h);
            x.firing = true;
            enter(s, () => f(u));
            x.firing = false;
            if (!repeat && s.timers.get(h) === x) s.timers.delete(h);
            flush();
          };
          x.job = clock.at(ms, run); s.timers.set(h, x);
          return h;
        },
        clear(h) {
          const x = s.timers.get(h);
          if (!x) { fault(`${s.meta.name}: clears a timer that is over`); return undefined; }
          if (x.firing) { fault(`${s.meta.name}: clears the timer that is running (2.2.1 can crash)`); return false; }
          if (clock.now() > x.at) return false; // it was due already, and waits only for what runs now: it still comes
          clock.drop(x.job); s.timers.delete(h);
          return true;
        },
      },
      Script: {
        id: s.meta.id,
        storage: {
          getItem: (k) => store.get(k) ?? null,
          setItem(k, v) {
            if (store.fails && (store.fails.k ?? k) === k) { if (store.fails.how === 'loud') throw new Error('no space'); return; }
            need(typeof k === 'string' && typeof v === 'string', 'setItem');
            limit(v.length <= 1024 && k.length <= 16 && k.length > 0, 'a value of more than 1,024 bytes');
            limit(store.size < 12 || store.has(k), 'a thirteenth value');
            store.log.push({ k, was: store.get(k), t: clock.now() }); if (store.log.length > 500) store.log.splice(0, 250);
            store.set(k, v); store.writes = (store.writes ?? 0) + 1;
          },
        },
      },
      Shelly: {
        getUptimeMs: () => d.up() + d.part,
        getDeviceInfo: () => deviceInfo(),
        getComponentConfig: (type, id) => copy(kept.config[id === undefined ? type : `${type}:${id}`]) ?? null,
        getComponentStatus: (type, id) => status(id === undefined ? type : `${type}:${id}`),
        addStatusHandler(f, u) { need(typeof f === 'function', 'addStatusHandler'); limit(s.statusHandlers.length < 5, 'a sixth handler'); s.statusHandlers.push({ f, u }); },
        addEventHandler(f, u) { need(typeof f === 'function', 'addEventHandler'); limit(s.eventHandlers.length < 5, 'a sixth handler'); s.eventHandlers.push({ f, u }); },
        emitEvent(name, data) {
          need(typeof name === 'string', 'emitEvent'); d.events.push([name, copy(data)]);
          const from = `script:${s.meta.id}`, e = { component: from, name: 'script', id: s.meta.id, now: d.unixtime, info: { component: from, id: s.meta.id, event: name, data: copy(data) } };
          due.push(() => { for (const x of [...d.running.values()]) for (const { f, u } of [...x.eventHandlers]) enter(x, () => f(copy(e), u)); });
        },
        call(method, params, cb, u) {
          need(typeof method === 'string' && (params === null || params === undefined || typeof params === 'object') && (cb === undefined || cb === null || typeof cb === 'function'), `call ${method}`);
          limit(s.calls < 5, 'a sixth call at once');
          if (news && method === 'Switch.Set') fault(`${s.meta.name}: commands the contact from its own handler of the contact's changes`);
          s.calls++;
          const { who } = d, p = copy(params ?? {});
          const go = () => {
            const r = d.fails.has(method) ? { code: -108, message: 'it failed' } : rpc(method, p, 'loopback', who);
            if (d.told === 'before') r.tell?.();
            if (d.silent.has(method)) { s.calls--; r.tell?.(); return; }
            const answer = () => { s.calls--; if (cb) enter(s, () => cb(r.code ? undefined : copy(r.result ?? null), r.code ?? 0, r.message ?? '', u)); if (d.told === 'after') r.tell?.(); flush(); };
            if (d.slow) clock.at(d.slow, answer); else answer();
          };
          due.push(go);
        },
      },
      MQTT: {
        isConnected: () => d.online,
        subscribe(topic, f, u) {
          need(typeof topic === 'string' && typeof f === 'function', 'MQTT.subscribe');
          if (!kept.config.mqtt.enable || !d.online) throw new Error('MQTT is disabled');
          limit(s.subs.length < 10, 'an eleventh topic');
          if (s.subs.some((x) => x.topic === topic)) { if (d.second === 'refuses') throw new Error('already subscribed'); if (d.second === 'replaces') s.subs = s.subs.filter((x) => x.topic !== topic); }
          s.subs.push({ topic, f, u }); d.onSubs?.();
        },
        unsubscribe(topic) { const had = s.subs.length; s.subs = s.subs.filter((x) => x.topic !== topic); if (had !== s.subs.length) d.onSubs?.(); return had !== s.subs.length; },
        publish(topic, text, qos = 0, retain = false) {
          need(typeof topic === 'string' && typeof text === 'string', 'MQTT.publish');
          if (text.length > 4096) fault(`${s.meta.name}: a message of ${text.length} bytes`);
          if (qos !== 0 || retain !== false) fault(`${s.meta.name}: a message that the broker keeps`);
          if (!d.online) return false;
          due.push(() => d.out(topic, text, { qos, retain }));
          return true;
        },
        setConnectHandler(f, u) { need(typeof f === 'function', 'setConnectHandler'); s.onConnect = { f, u }; },
        setDisconnectHandler() {},
      },
      BLE: {
        Scanner: {
          SCAN_START: 0, SCAN_STOP: 1, SCAN_RESULT: 2, INFINITE_SCAN: -1,
          subscribe(f, u) { s.onScan = f && { f, u }; },
          isRunning: () => !!s.scan,
          start(o) {
            need(o && typeof o === 'object' && typeof o.duration_ms === 'number', 'BLE.Scanner.start');
            if (d.fails.has('BLE')) return null;
            s.scan = copy(o); d.scans++; due.push(() => enter(s, () => s.onScan?.f(0, null, s.onScan.u)));
            return copy(o);
          },
        },
        GAP: { parseServiceData(adv, uuid) { need(typeof adv === 'string' && /^[0-9a-f]{4}$/i.test(uuid), 'parseServiceData'); return serviceData(adv, uuid); } },
      },
      BTHome: {
        parseData(data, addr, key) {
          need(typeof data === 'string' && (addr === undefined || /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(addr)) && (key === undefined || /^[0-9a-f]{32}$/i.test(key)) && !(data.charCodeAt(0) & 1 && data.length < 10), 'parseData');
          return parse(data, addr, key, d.numbers);
        },
      },
    };
  }

  const deviceInfo = () => ({ name: null, id: NAME, mac: '0123456789AB', slot: 0, model: 'S4SW-001X16EU', gen: 4, fw_id: '20251120-101010/2.2.1-g0123456', ver: d.version, app: 'S1G4', auth_en: !!kept.auth, auth_domain: kept.auth ? NAME : null, enhanced_security: kept.config.sys?.device.enhanced_security });
  function status(what) {
    if (d.bare && what !== 'switch:0' && what !== 'input:0' && what !== 'sys') return null;
    const s = /^script:(\d+)$/.exec(what)?.[1];
    if (s) { const meta = kept.scripts.get(+s); return meta ? scriptStatus(meta) : null; }
    if (what === 'switch:0') return { id: 0, source: d.source, output: d.contact, ...(!d.bare && { temperature: { tC: d.tC, tF: d.tC * 1.8 + 32 } }), ...(own && { counts: { switch_on: own.n } }) };
    if (what === 'input:0') return { id: 0, state: kept.config['input:0'].enable ? d.sensor : null };
    if (what === 'wifi') return d.ip ? { sta_ip: d.ip, status: 'got ip', ssid: 'a-stick', rssi: d.rssi } : { sta_ip: null, status: 'disconnected', ssid: null };
    if (what === 'sys') return { mac: '0123456789AB', restart_required: later, time: d.unixtime === null ? null : '12:34', unixtime: d.unixtime, uptime: Math.floor(d.up() / 1000), ram_free: 146012, fs_free: 163840, reset_reason: 3 };
    if (what === 'mqtt') return { connected: d.online };
    return null;
  }
  const scriptStatus = (meta) => { const runs = d.running.has(meta.id), errors = d.says ? meta.errors : meta.errors.filter((e) => e !== 'crashed'); return { id: meta.id, running: runs, ...(runs && { mem_used: 25200 - d.memory, mem_peak: 21000, mem_free: d.memory, cpu: 1 }), ...(errors.length && { errors: [...errors], error_msg: '' }) }; };

  // ---- its commands, for the programs (Shelly.call) and for our installer (over HTTP on a real one)
  const merge = (to, from, at) => {
    for (const [k, v] of Object.entries(from)) {
      if (SECRET.includes(`${at}.${k}`)) { secrets[`${at}.${k}`] = v; continue; }
      if (!(k in to)) return false;
      if (v && typeof v === 'object' && !Array.isArray(v) && to[k] && typeof to[k] === 'object') { if (!merge(to[k], v, `${at}.${k}`)) return false; } else to[k] = v;
    }
    return true;
  };
  let secrets = {};
  const NAMES = { Switch: 'switch:0', Input: 'input:0', Mqtt: 'mqtt', BLE: 'ble', Cloud: 'cloud', Matter: 'matter', Zigbee: 'zigbee', Modbus: 'modbus', KNX: 'knx', Ws: 'ws', Wifi: 'wifi', Sys: 'sys' };
  function rpc(method, p = {}, source = 'HTTP_in', who = d.who) {
    const no = (code, message) => ({ code, message }), [part, what] = method.split('.'), meta = kept.scripts.get(p.id);
    if (method === 'Switch.Set') return command(p, source, who);
    if (['Switch', 'Input'].includes(part) && p.id !== 0) return no(-105, `Argument 'id', value ${p.id} not found!`);
    if (method === 'Switch.GetStatus') return { result: status('switch:0') };
    if (NAMES[part] && NAMES[part] in kept.config) {
      if (what === 'GetConfig') return { result: copy(kept.config[NAMES[part]]) };
      if (what === 'GetStatus') return { result: status(NAMES[part]) };
      if (what === 'SetConfig') {
        const name = NAMES[part], next = copy(kept.config[name]); secrets = {};
        if (!p.config || !merge(next, p.config, name)) return no(-103, 'Invalid argument');
        if (name === 'wifi' && p.config.sta?.ssid && !('wifi.sta.pass' in secrets) && !p.config.sta.is_open) return no(-103, 'a network with a password needs it'); // docs
        const changed = JSON.stringify(next) !== JSON.stringify(kept.config[name]) || Object.entries(secrets).some(([k, v]) => kept.secrets[k] !== v);
        if (changed && (LATER.includes(name) || p.config.rpc_udp)) later = true;
        kept.config[name] = next; Object.assign(kept.secrets, secrets); d.onSettings?.(name);
        return { result: { restart_required: later } };
      }
    }
    if (method === 'Shelly.GetDeviceInfo') return { result: deviceInfo() };
    if (method === 'Shelly.ListMethods') return { result: { methods: Object.entries(NAMES).filter(([, name]) => name in kept.config).flatMap(([x]) => ['SetConfig', 'GetConfig', 'GetStatus'].map((m) => `${x}.${m}`)) } };
    if (method === 'Shelly.PutUserCA') { kept.ca = p.data === null ? null : (p.append && kept.ca ? kept.ca : '') + p.data; return { result: { len: kept.ca?.length ?? 0 } }; }
    const known = { 'Schedule.List': [], 'Webhook.List': [], 'Script.List': [], 'Shelly.GetComponents': ['dynamic_only', 'offset', 'include', 'keys'] }[method];
    if (known && Object.keys(p).some((k) => !known.includes(k))) return no(-103, 'Invalid argument');
    if (method === 'Schedule.List') return { result: { jobs: copy(kept.jobs), rev: 1 } };
    if (method === 'Webhook.List') return { result: { hooks: copy(kept.hooks), rev: 1 } };
    if (method === 'Shelly.GetComponents') return { result: { components: [...(p.dynamic_only ? [] : Object.keys(kept.config).map((key) => ({ key }))), ...[...kept.scripts.keys()].map((id) => ({ key: `script:${id}` })), ...copy(kept.extra)], cfg_rev: 1, offset: 0, total: kept.scripts.size + kept.extra.length } };
    if (method === 'Shelly.Reboot') { clock.at(Math.max(500, p.delay_ms ?? 1000), () => { if (!dead) d.reboot(); }); d.askedAt.push(clock.now()); return { result: null }; }
    if (method === 'Shelly.SetAuth') { if (p.user !== 'admin' || (p.ha1 !== null && !/^[0-9a-f]{64}$/.test(p.ha1))) return no(-103, 'Invalid argument'); kept.auth = p.ha1 && { ...p }; return { result: null }; }
    if (method === 'Script.List') return { result: { scripts: [...kept.scripts.values()].map(({ id, name, enable }) => ({ id, name, enable, running: d.running.has(id) })) } };
    if (method === 'Script.Create') { const id = Math.max(0, ...kept.scripts.keys()) + 1; kept.scripts.set(id, script(id, p.name ?? `script_${id}`, '', false)); return { result: { id } }; }
    if (part === 'Script' && !meta) return no(-105, `Argument 'id', value ${p.id} not found!`);
    if (method === 'Script.GetStatus') return { result: scriptStatus(meta) };
    if (method === 'Script.GetConfig') return { result: { id: meta.id, name: meta.name, enable: meta.enable } };
    if (method === 'Script.SetConfig') { if (p.config?.enable !== undefined) meta.enable = p.config.enable; if (p.config?.name !== undefined) meta.name = p.config.name; return { result: { restart_required: false } }; }
    if (method === 'Script.Delete') { d.stop(meta.id); kept.scripts.delete(meta.id); return { result: null }; }
    if (method === 'Script.PutCode') { if (d.running.has(meta.id)) return no(-1, 'it is running'); if (typeof p.code !== 'string' || Buffer.byteLength(p.code) > 1024) return no(-103, 'Invalid argument'); meta.code = (p.append ? meta.code : '') + p.code; return { result: { len: meta.code.length } }; }
    if (method === 'Script.GetCode') { const from = p.offset ?? 0, data = meta.code.slice(from, from + Math.min(p.len ?? 1024, 1024)); return { result: { data, left: meta.code.length - from - data.length } }; }
    // One that is switched off: the docs don't say whether it can be started, so here it can't.
    if (method === 'Script.Start') { const was = d.running.has(meta.id); d.starts ??= []; if (!was && meta.enable) { d.starts.push({ id: meta.id, t: clock.now() }); due.push(() => d.start(meta.id)); } return { result: { was_running: was } }; }
    if (method === 'Script.Stop') { const was = d.running.has(meta.id); due.push(() => d.stop(meta.id)); return { result: { was_running: was } }; }
    if (method === 'Script.Eval') { if (!d.running.has(meta.id)) return no(-1, 'it is not running'); try { const r = d.run(p.code, meta.id); return { result: { result: typeof r === 'string' && d.quotes ? JSON.stringify(r) : String(r) } }; } catch (e) { return no(-1, String(e)); } }
    return no(404, `No handler for ${method}`);
  }
  /** A command from outside. Throws what the Shelly answers with an error. */
  d.rpc = (method, p) => { const r = rpc(method, copy(p)); r.tell?.(); flush(); if (r.code) throw Object.assign(new Error(`${method}: ${r.message}`), { code: r.code }); return r.result; };

  // ---- the broker's side
  const fits = (filter, topic) => { const a = filter.split('/'), b = topic.split('/'); return a.at(-1) === '#' ? b.length >= a.length - 1 && a.slice(0, -1).every((x, i) => x === '+' || x === b[i]) : a.length === b.length && a.every((x, i) => x === '+' || x === b[i]); };
  d.message = (topic, text) => { if (!d.online) return; for (let i = d.twice ? 2 : 1; i; i--) for (const s of [...d.running.values()]) for (const { topic: t, f, u } of [...s.subs]) if (fits(t, topic)) enter(s, () => f(topic, text, u)); flush(); };
  d.topics = () => [...new Set([...d.running.values()].flatMap((s) => s.subs.map((x) => x.topic)))];
  d.connect = () => { if (d.online) return; d.online = true; if (!d.keeps) for (const s of d.running.values()) s.subs = []; for (const s of [...d.running.values()]) if (s.onConnect) enter(s, () => s.onConnect.f(s.onConnect.u)); flush(); };
  d.disconnect = () => { d.online = false; };

  // ---- Bluetooth: a packet on the air; the same one is handed on once in 3 s (docs)
  d.radio = (from, data, adv = advert(data)) => {
    const addr = d.capitals ? from.toUpperCase() : from.toLowerCase();
    const was = heardOnAir.get(addr + adv);
    if (was !== undefined && clock.now() - was < 3000) return;
    if (heardOnAir.size > 200) heardOnAir = new Map([...heardOnAir].filter(([, t]) => clock.now() - t < 3000));
    heardOnAir.set(addr + adv, clock.now());
    for (const s of [...d.running.values()]) {
      const only = (s.scan?.filters ?? []).flatMap((f) => f.addrs ?? []);
      if (s.scan && s.onScan && (!d.filters || !only.length || only.includes(addr))) enter(s, () => s.onScan.f(2, { addr, addr_type: 1, advData: adv, scanRsp: '', rssi: -60 }, s.onScan.u));
    }
    flush();
  };
  d.scanEnds = () => { for (const s of d.running.values()) { s.scan = null; if (s.onScan) enter(s, () => s.onScan.f(1, null, s.onScan.u)); } flush(); };

  // ---- starting and falling
  d.halt = () => {                     // everything in it stops, and its contact opens
    for (const s of [...d.running.values()]) end(s);
    due.length = 0; toggle = drop(toggle); auto = drop(auto);
    if (d.contact) { d.contact = false; d.onContact?.(false); closer.ms = clock.now() - closedAt; }
    dead = true;
  };
  d.boot = ({ up: from = 0, loses = [] } = {}) => {
    for (const [id, k] of loses) lose(kept.scripts.get(id).store, k, clock.now()); // [program, name]: what was written just before didn't last
    for (const meta of kept.scripts.values()) meta.store.log = [];
    bootedAt = clock.now() - from; shift = 0; dead = false; later = false; d.source = 'init'; heardOnAir = new Map();
    if (own && !own.lasts) own.n = 0;
    if (d.safe) return;
    for (const meta of kept.scripts.values()) if (meta.enable) d.start(meta.id);
  };
  d.reboot = (o) => { d.halt(); d.restarts++; d.boot(o ?? d.loses?.()); };
  /** The power is cut and comes back. */
  d.cut = (o) => { d.halt(); d.safe = false; d.falls = []; d.boot(o); };
  /** Program [id] crashes the Shelly, which finds that at its next start and switches it off (docs). After crashes in a row it
   * starts in its Safe Mode: no program is started until its power is cut. The docs don't say how many it takes; here two within
   * ten minutes. */
  d.crash = (id) => {
    const meta = kept.scripts.get(id);
    d.halt();
    meta.errors = ['crashed']; if (d.off) meta.enable = false;
    d.falls = [...d.falls, clock.now()].filter((t) => clock.now() - t < 600000);
    if (d.falls.length >= 2) d.safe = true;
    d.boot(d.loses?.());
  };
  const errors = () => [...kept.scripts.values()].map((m) => m.errors);
  const before = errors();             // a start wipes what its status says; the first one here isn't one after a crash
  if (hold) dead = true; else d.boot({ up });
  if (before.some((e) => e.length)) [...kept.scripts.values()].forEach((m, i) => { if (before[i].length && !d.running.has(m.id)) m.errors = before[i]; });
  return d;
}
/** SHA-256 in hex, as the password's fingerprint is made (docs, Authentication). */
export const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');
