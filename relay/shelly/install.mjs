// Puts a box's settings and its two programs onto the Shelly, over the Shelly's own web address, and reads it all back:
//   node relay/shelly/install.mjs <box.json> <address>          writes, restarts it, and looks
//   node relay/shelly/install.mjs <box.json> <address> check    only looks
//   node relay/shelly/install.mjs <box.json> <address> button   from now on its button counts: at the gate, with a newly made key
// Beside what build.mjs takes from it, the box's file (never in a git checkout) has:
//   "password": "…"                                            the Shelly's own, for its web page
//   "server": { "host": "…:8883", "user": "…", "pass": "…" }   our broker, and this box's login there
//   "wifi": { "ssid": "…", "pass": "…" }                       left out: it stays on the network it is on
//   "caFile": "…"                                              with "ca": "user_ca.pem": the list our server is checked with
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build, inCheckout, readBox } from './build.mjs';

/** What the Shelly has to be set to, as its own commands: [method, params, what is set only if this model knows it].
 * [b]: the box's file as readBox() gives it. */
export function settings(b) {
  return [
    // In any other mode the gate's own movement would switch the contact; and an input toggled five times in the first minute after a
    // start would reset the Shelly. With no wired sensor the input is off and locked: nothing can come in there.
    ['Switch.SetConfig', { id: 0, config: { in_mode: 'detached', in_locked: b.locked, initial_state: 'off', auto_on: false, auto_off: true, auto_off_delay: 2 } }, { counts: { enable: true } }],
    ['Input.SetConfig', { id: 0, config: { type: 'switch', invert: false, factory_reset: false, enable: b.sensor === 'wired' } }],
    ['BLE.SetConfig', { config: { enable: true, rpc: { enable: false } } }],
    ['Cloud.SetConfig', { config: { enable: false } }],
    ['Matter.SetConfig', { config: { enable: false } }],
    ['Zigbee.SetConfig', { config: { enable: false } }],
    ['Modbus.SetConfig', { config: { enable: false } }],
    ['Ws.SetConfig', { config: { enable: false } }],
    ['Sys.SetConfig', { config: { debug: { mqtt: { enable: false }, websocket: { enable: false }, udp: { addr: null } }, rpc_udp: { dst_addr: null, listen_port: null } } }, { device: { tls_check_cert_validity_time: true } }],
    ['Mqtt.SetConfig', { config: { enable: true, ssl_ca: b.ca, topic_prefix: `zg/${b.id}`, rpc_ntf: false, status_ntf: false, enable_rpc: false, enable_control: false } }],
    ['Wifi.SetConfig', { config: { ap: { enable: false } } }], // last: whoever is connected over it is cut off
  ];
}

const LEAST = '2.2.0'; // since then each program has memory of its own (changelog)
const CHUNK = 1024;    // as Shelly's own tool uploads
const NAMES = ['press', 'guard'];
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');

/** Commands to the Shelly at [address], with its password once it asks for one (a SHA-256 digest; docs, Authentication). An error has
 * a code if the Shelly said no, and none if no answer came. */
export function talk(address, password) {
  let ask = null, nc = 0;
  return async (method, params = {}) => {
    for (let again = false; ; again = true) {
      const headers = { 'content-type': 'application/json' };
      if (ask) {
        const count = (++nc).toString(16).padStart(8, '0'), mine = crypto.randomBytes(8).toString('hex');
        const answer = sha(`${sha(`admin:${ask.realm}:${password}`)}:${ask.nonce}:${count}:${mine}:auth:${sha('POST:/rpc')}`);
        headers.authorization = `Digest username="admin", realm="${ask.realm}", nonce="${ask.nonce}", uri="/rpc", algorithm=SHA-256, qop=auth, nc=${count}, cnonce="${mine}", response="${answer}"`;
      }
      let res, text;
      try { res = await fetch(`http://${address}/rpc`, { method: 'POST', headers, body: JSON.stringify({ id: 1, method, params }), signal: AbortSignal.timeout(15000) }); text = await res.text(); } catch (e) { throw new Error(`${method}: no answer from ${address} (${e.cause?.code ?? e.name})`); }
      if (res.status === 401) {        // the first time, or its restart has made the last one worth nothing
        if (again || !password) throw Object.assign(new Error('the Shelly has a password, and the one in the box\'s file isn\'t it'), { code: 401 });
        const part = (k) => new RegExp(`${k}="([^"]*)"`).exec(res.headers.get('www-authenticate') ?? '')?.[1];
        ask = { realm: part('realm'), nonce: part('nonce') }; nc = 0;
        continue;
      }
      let b = null; try { b = JSON.parse(text); } catch { /* below */ }
      const error = b?.error ?? (res.ok && b ? null : { code: res.status, message: text.slice(0, 200) || res.statusText });
      if (error) throw Object.assign(new Error(`${method}: ${error.message}`), { code: error.code });
      return b.result;
    }
  };
}

/** The names of what is not as [want] says, in [is]. */
const differs = (want, is, at = '') => Object.entries(want).flatMap(([k, v]) => (v && typeof v === 'object' ? differs(v, is?.[k] ?? {}, `${at}${k}.`) : is?.[k] === v ? [] : [`${at}${k}`]));
/** What of [only] is there at all in [is]. */
const known = (only, is) => Object.fromEntries(Object.entries(only ?? {}).filter(([k]) => is && k in is).map(([k, v]) => [k, v && typeof v === 'object' ? known(v, is[k]) : v]));
const lower = (a, b) => { const [x, y] = [a, b].map((v) => v.split(/[.-]/).map(Number)); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return !(x[i] > y[i]); return false; };

/** Each of the settings with what the Shelly has: {part, want, is}; is: null when this model or this firmware has no such part. */
async function read(call, b, server) {
  const out = [], there = new Set((await call('Shelly.ListMethods')).methods.map((m) => m.toLowerCase()));
  for (const [method, { config, ...which }, only] of settings(b)) {
    const part = method.split('.')[0], is = there.has(method.toLowerCase()) ? await call(`${part}.GetConfig`, which) : null;
    const want = { ...config, ...known(only, is), ...(part === 'Mqtt' && server ? { server: server.host, user: server.user } : {}) };
    out.push({ part, which, want, is });
  }
  return out;
}
/** A part that isn't there is as good as one that is off. */
const wrong = ({ part, want, is }) => (is ? differs(want, is).map((k) => `${part} ${k}`) : differs(want, { enable: false }).map(() => `${part} isn't there`));

async function codeOn(call, id) {
  for (let code = ''; ;) {
    const { data, left } = await call('Script.GetCode', { id, offset: code.length, len: CHUNK });
    code += data;
    if (!left || !data) return code;
  }
}
/** The numbers of our two programs on it, by their names; null: it isn't there. */
async function numbers(call) {
  const { scripts } = await call('Script.List');
  return Object.fromEntries(NAMES.map((name) => [name, scripts.find((s) => s.name === name)?.id ?? null]));
}

/** What isn't right on it, in words; nothing: all of it is. [say] gets what is worth knowing. */
export async function check(call, box, { say = () => {}, wait = (ms) => new Promise((r) => setTimeout(r, ms)) } = {}) {
  const b = readBox(box), bad = [], info = await call('Shelly.GetDeviceInfo'), ids = await numbers(call);
  say(`${info.app} (${info.model}), firmware ${info.ver}, ${info.id}`);
  if (lower(info.ver, LEAST)) bad.push(`its firmware ${info.ver} is older than ${LEAST}`);
  for (const s of await read(call, b, box.server)) bad.push(...wrong(s));
  if (!info.auth_en) bad.push('no password');
  if (box.wifi && (await call('Wifi.GetConfig')).sta?.ssid !== box.wifi.ssid) bad.push('Wifi sta.ssid');
  if ((await call('Sys.GetStatus')).restart_required) bad.push('it has settings that count only after a restart');
  if (!ids.press || !ids.guard) return [...bad, 'our programs aren\'t on it'];
  const built = build({ ...box, ...ids });
  let same = true;
  for (const name of NAMES) {
    const { enable } = await call('Script.GetConfig', { id: ids[name] }), s = await call('Script.GetStatus', { id: ids[name] });
    if (await codeOn(call, ids[name]) !== built[name].code) { bad.push(`${name}: not the program this makes`); same = false; }
    if (!enable) bad.push(`${name}: switched off`);
    if (!s.running) bad.push(`${name}: not running${s.errors?.length ? ` (${s.errors.join(', ')}${s.error_msg ? `: ${s.error_msg}` : ''})` : ''}`);
    else say(`${name}: ${built[name].code.length} bytes, uses ${s.mem_used} bytes of memory, ${s.mem_peak} at most, ${s.mem_free} free`);
  }
  if (same && (await call('Script.GetStatus', { id: ids.press })).running) {
    // What the program itself has found: the settings it reads at its start.
    const ask = async () => { const { result } = await call('Script.Eval', { id: ids.press, code: built.press.short('JSON.stringify([bad,err])') }), x = JSON.parse(result); return typeof x === 'string' ? JSON.parse(x) : x; };
    let [theirs, err] = await ask();
    for (let i = 0; i < 10 && theirs === null; i++) { await wait(1000); [theirs, err] = await ask(); }
    if (theirs === null) bad.push('press: it has not read the settings yet');
    else bad.push(...theirs.map((x) => `press finds wrong: ${x}`));
    if (err) bad.push(`press: ${err}`);
    if (b.button) { const { result } = await call('Script.Eval', { id: ids.press, code: 'heard === null' }); if (`${result}` === 'true') say('its button does not count yet: run "button" at the gate, with a newly made key'); }
  }
  return bad;
}

/** Writes all of it, restarts the Shelly, and looks. Returns what isn't right (nothing: all of it is). Throws if it stops halfway:
 * then no program of ours runs on it (unless it was at the Wi-Fi, the last step), and it can be run again. */
export async function install(call, box, { say = () => {}, wait = (ms) => new Promise((r) => setTimeout(r, ms)), now = () => performance.now() } = {}) {
  const b = readBox(box), info = await call('Shelly.GetDeviceInfo');
  if (lower(info.ver, LEAST)) throw new Error(`its firmware is ${info.ver}; update it to ${LEAST} or later first`);
  if (!box.password || !box.server?.host || !box.server.user || !box.server.pass) throw new Error('the box\'s file needs password and server {host, user, pass}');
  const list = b.ca === 'user_ca.pem' ? fs.readFileSync(box.caFile, 'utf8') : null;
  const ids = await numbers(call);
  for (const name of NAMES) ids[name] ??= (await call('Script.Create', { name })).id;

  // The programs stop first: each starts the other one again, so until none runs at a second look.
  for (let quiet = 0, i = 0; quiet < 2; i++) {
    if (i > 9) throw new Error('our programs do not stop');
    quiet++;
    for (const name of NAMES) if ((await call('Script.GetStatus', { id: ids[name] })).running) { await call('Script.Stop', { id: ids[name] }); quiet = 0; }
  }
  const all = await read(call, b, box.server);
  for (const s of all) {
    if (s.part === 'Wifi' || !s.is) continue;
    await call(`${s.part}.SetConfig`, { ...s.which, config: { ...s.want, ...(s.part === 'Mqtt' ? { pass: box.server.pass } : {}) } });
  }
  if (list !== null) for (let i = 0; i < list.length; i += CHUNK) await call('Shelly.PutUserCA', { data: list.slice(i, i + CHUNK), append: i > 0 });
  say('settings written');

  const built = build({ ...box, ...ids });
  for (const name of NAMES) {
    const { code } = built[name], id = ids[name];
    for (let i = 0; i < code.length; i += CHUNK) await call('Script.PutCode', { id, code: code.slice(i, i + CHUNK), append: i > 0 });
    if (await codeOn(call, id) !== code) throw new Error(`${name}: what is on the Shelly is not what was sent`);
  }
  for (const name of NAMES) await call('Script.SetConfig', { id: ids[name], config: { name, enable: true } });
  say('programs written');

  await call('Shelly.SetAuth', { user: 'admin', realm: info.id, ha1: sha(`admin:${info.id}:${box.password}`) });
  // The Wi-Fi last, its own network with it. It counts a second later (docs): from then on the Shelly may have another address, and
  // whoever is connected over its own network is cut off. So the restart is asked for before; and if no answer comes, what it has is
  // read afterwards.
  const asked = now();
  await call('Shelly.Reboot', { delay_ms: 5000 });
  try { await call('Wifi.SetConfig', { config: { ...(box.wifi && { sta: { ssid: box.wifi.ssid, pass: box.wifi.pass, enable: true } }), ap: { enable: false } } }); } catch (e) { if (e.code) throw e; }
  for (let up = false; !up;) {
    await wait(3000);
    if (now() - asked > 120000) throw new Error('it does not answer at this address after its restart. With another Wi-Fi it has another one: run "check" with that');
    try { up = (await call('Sys.GetStatus')).uptime * 1000 < now() - asked; } catch (e) { if (e.code === 401) throw e; } // its running time began after we asked
  }
  say('restarted');
  return check(call, box, { say, wait });
}

/** From now on the button counts. Every press recorded before with the same key would open the gate again, so only with a new one. */
export async function button(call, box) {
  const ids = await numbers(call);
  if (!readBox(box).button) throw new Error('the box\'s file has no button');
  if (ids.press === null || await codeOn(call, ids.press) !== build({ ...box, ...ids }).press.code) throw new Error('first install: the program on it is not the one this makes');
  await call('Script.Eval', { id: ids.press, code: 'setUpButton()' });
  const { result } = await call('Script.Eval', { id: ids.press, code: 'heard !== null && heard.n === -1' });
  if (`${result}` !== 'true') throw new Error('it was not set up');
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [file, address, what = 'install'] = process.argv.slice(2);
  if (!file || !address || !['install', 'check', 'button'].includes(what)) { console.error('node relay/shelly/install.mjs <box.json> <address> [check|button]'); process.exit(2); }
  if (inCheckout(path.resolve(file))) { console.error(`${file} is in a git checkout; it holds the box's secrets`); process.exit(1); }
  const box = JSON.parse(fs.readFileSync(file, 'utf8')), call = talk(address, box.password), say = (s) => console.log(s);
  try {
    if (what === 'button') { await button(call, box); console.log('its button counts from now on'); } else {
      const bad = await (what === 'check' ? check : install)(call, box, { say });
      for (const x of bad) console.log(`NOT RIGHT: ${x}`);
      if (!bad.length) console.log('all of it is right');
      process.exitCode = bad.length ? 1 : 0;
    }
  } catch (e) { console.error(e.message); process.exitCode = 1; }
}
