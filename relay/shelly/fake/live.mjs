// A simulated Shelly in real time, with the same programs on it as a real one:
//   node relay/shelly/fake/live.mjs <folder> [port]
// The first time it is as new. It is set up as a real one is, by our installer, over its web address (127.0.0.1:<port>, 8080 if not
// given), and then it connects to the broker it was told. In the folder (it holds the box's secrets: not in a git checkout):
//   flash.json    what it keeps when its power goes
//   contact.log   each movement of its contact, as the witness writes them (relay/trial/README.md)
//   web.pem       its certificate, with SECURE=1: then it speaks HTTPS, on another port that it tells whoever asks over HTTP
// KEEPALIVE: how often it lets the broker know that it's there, in seconds (60).
// What would be done by hand to a real one, by POST /play: {"do": "cut"} cuts its power, {"do": "cut", "ms": 60000} for that long;
// {"do": "wire", "state": "open"} moves the sensor's wire; {"do": "button"} presses the button.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { ADDR, KEY, single } from './bthome.mjs';
import { certificate, serve } from './http.mjs';
import { flash, shelly, wallTime } from './shelly.mjs';
import { inCheckout } from '../build.mjs';
const mqtt = createRequire(new URL('../../verifier/package.json', import.meta.url))('mqtt');

const START_MS = 3000, JOIN_MS = 1500, AGAIN_MS = 3000; // its start, its Wi-Fi after that, and the time between two tries for the broker

export async function live(folder, { port = 8080, keepalive = 60, secure = false, log = console.log } = {}) {
  fs.mkdirSync(folder, { recursive: true });
  const file = path.join(folder, 'flash.json'), contact = path.join(folder, 'contact.log'), pem = path.join(folder, 'web.pem');
  const kept = flash(), own = { n: 0, lasts: true }, button = { id: 0, number: 1000 };
  if (fs.existsSync(file)) {
    const was = JSON.parse(fs.readFileSync(file, 'utf8'));
    Object.assign(own, was.own); Object.assign(button, was.button);
    Object.assign(kept, was.kept, { scripts: new Map(was.kept.scripts.map((s) => [s.id, { ...s, store: new Map(s.store) }])) });
  }
  let written = '';
  const save = () => {
    const text = JSON.stringify({ own, button, kept: { ...kept, scripts: [...kept.scripts.values()].map((s) => ({ ...s, store: [...s.store] })) } });
    if (text === written) return;
    written = text; fs.writeFileSync(`${file}.new`, text, { mode: 0o600 }); fs.renameSync(`${file}.new`, file);
  };

  const d = shelly({ clock: wallTime, kept, own, online: false, hold: true, out: (topic, text, o) => client?.publish(topic, text, o) });
  Object.defineProperty(d, 'unixtime', { get: () => Math.floor(Date.now() / 1000) });
  d.sensor = kept.sensor ?? false; // the wire on its input: nothing is on it
  d.onContact = (on) => fs.appendFileSync(contact, `${(Date.now() / 1000).toFixed(6)} ${on ? 'closed' : 'open'}\n`);

  let client = null, join = null, off = null, m = null; // [m]: its broker's settings, which count from a start on (docs)
  const topics = () => { const want = d.topics(), { subs } = client; for (const t of want) if (!subs.has(t)) { subs.add(t); client.subscribe(t, { qos: 0 }, (e, g) => { if (e || g?.some((x) => x.qos >= 128)) log(`not allowed: ${t}`); }); } for (const t of subs) if (!want.includes(t)) { subs.delete(t); client.unsubscribe(t); } };
  function connect() {
    if (!m.enable || !m.server) return;
    const online = `${m.topic_prefix}/online`, plain = m.ssl_ca === null;
    const c = client = mqtt.connect(`${plain ? 'mqtt' : 'mqtts'}://${m.server}`, {
      username: m.user, password: m.pass, clientId: m.client_id, protocolVersion: 4, clean: true, resubscribe: false, queueQoSZero: false, keepalive, reconnectPeriod: AGAIN_MS, connectTimeout: 30000,
      will: { topic: online, payload: 'false', retain: true, qos: 0 }, rejectUnauthorized: m.ssl_ca !== '*', ...(m.ssl_ca === 'user_ca.pem' && { ca: kept.ca }),
    });
    c.subs = new Set();
    c.on('connect', () => { if (c !== client) return; log('connected'); c.subs.clear(); c.publish(online, 'true', { retain: true }); d.connect(); topics(); });
    c.on('close', () => { if (c === client && d.online) { log('connection lost'); d.disconnect(); } });
    c.on('error', (e) => log(`mqtt: ${e.message || e.code}`));
    c.on('message', (topic, text) => { if (c === client) d.message(topic, text.toString()); });
  }
  d.onSubs = () => { if (client?.connected) topics(); };
  const { halt, boot } = d;
  /** Its power goes, or it restarts: the connection just stops, with no goodbye. */
  d.halt = () => { halt(); clearTimeout(join); const c = client; client = null; d.online = false; d.away = true; c?.stream?.destroy(); c?.end(true); save(); };
  d.boot = (o) => { clearTimeout(off); off = setTimeout(() => { log('started'); d.away = false; d.forgetNonces?.(); m = { ...kept.config.mqtt, pass: kept.secrets['mqtt.pass'] }; boot(o); join = setTimeout(connect, JOIN_MS); }, START_MS + (d.longer ?? 0)); };

  const play = (b) => {
    if (b.do === 'cut') { d.longer = b.ms ?? 0; d.cut(); d.longer = 0; return 'cut'; }
    if (b.do === 'wire' && ['open', 'closed'].includes(b.state)) { kept.sensor = b.state === 'closed'; d.wire(kept.sensor); return b.state; }
    if (b.do === 'button') { button.id = (button.id + 1) & 255; button.number += 1; d.radio(ADDR, single(button.id, button.number, { key: KEY })); return button.number; }
    if (b.do === 'look') return { online: d.online, contact: d.contact, ons: own.n, faults: d.faults, uncaught: d.uncaught, restarts: d.restarts };
    return 'cut, wire {state}, button or look';
  };
  if (secure && !fs.existsSync(pem)) fs.writeFileSync(pem, certificate(), { mode: 0o600 });
  const server = await serve(d, { port, play, secure: secure && fs.readFileSync(pem, 'utf8') }), saving = setInterval(save, 500);
  d.away = true; d.boot();
  return { d, port: server.port, stop() { clearInterval(saving); clearTimeout(off); d.halt(); clearTimeout(off); server.close(); } };
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [folder, port = '8080'] = process.argv.slice(2);
  if (!folder) { console.error('node relay/shelly/fake/live.mjs <folder> [port]'); process.exit(2); }
  if (inCheckout(path.resolve(folder))) { console.error(`${folder} is in a git checkout; it will hold the box's secrets`); process.exit(1); }
  const s = await live(folder, { port: Number(port), keepalive: Number(process.env.KEEPALIVE || 60), secure: process.env.SECURE === '1', log: (x) => console.log(new Date().toISOString(), x) });
  console.log(`a simulated Shelly on 127.0.0.1:${s.port}`);
  for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => { s.stop(); process.exit(0); });
}
