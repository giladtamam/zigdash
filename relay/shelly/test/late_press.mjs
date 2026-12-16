// How late can a press reach a device when its link freezes? (why there is a pass: ../README.md)
// A real Mosquitto with the relay's queue settings (relay/deploy/mosquitto.conf) and a TCP proxy
// that freezes like a stalled 4G link. Needs `mosquitto` and the verifier's packages:
//   MQTT_FROM="$PWD/relay/verifier/node_modules" node tool/late_press.mjs "$(mktemp -d)"
// Takes about 80 s; everything on 127.0.0.1.
import net from 'node:net';
import fs from 'node:fs';
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
const require = createRequire(process.env.MQTT_FROM + '/');
const mqtt = require('mqtt');
const dir = process.argv[2], B = 18977, P = 18978;
fs.mkdirSync(dir + '/data', { recursive: true });
fs.writeFileSync(dir + '/m.conf', `listener ${B} 127.0.0.1\nallow_anonymous true\npersistence true\npersistence_location ${dir}/data/\nmax_inflight_messages 20\nmax_queued_messages 200\n`);
const broker = spawn('mosquitto', ['-c', dir + '/m.conf'], { stdio: 'ignore' });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
await wait(800);
let frozen = false; const pairs = new Set();
const proxy = net.createServer((c) => {
  const s = net.connect(B, '127.0.0.1'); const pair = { c, s }; pairs.add(pair);
  const pipe = (a, b) => { a.on('data', (d) => b.write(d)); a.on('end', () => b.end()); a.on('error', () => {}); a.on('close', () => { if (!frozen) { b.destroy(); pairs.delete(pair); } else pair.closed = true; }); };
  pipe(c, s); pipe(s, c); if (frozen) { c.pause(); s.pause(); }
}).listen(P, '127.0.0.1');
const freeze = (on) => { frozen = on; for (const { c, s } of pairs) { if (on) { c.pause(); s.pause(); } else { c.resume(); s.resume(); } } };
const pub = mqtt.connect(`mqtt://127.0.0.1:${B}`, { clientId: 'server' });
await new Promise((r) => pub.once('connect', r));
const device = (opts) => new Promise((r) => {
  const d = mqtt.connect(`mqtt://127.0.0.1:${P}`, { clientId: 'shelly', reconnectPeriod: 0, protocolVersion: 4, ...opts });
  d.got = []; d.on('error', () => {}); d.on('message', (t, m) => d.got.push({ ...JSON.parse(m), late: Date.now() - JSON.parse(m).at }));
  d.once('connect', () => d.subscribe('c', { qos: 1 }, () => r(d)));
});
const press = (id, o = {}) => pub.publish('c', JSON.stringify({ id, at: Date.now() }), { qos: 0, retain: false, ...o });
const say = (what, d) => console.log(what.padEnd(74), d.got.length ? d.got.map((g) => `${g.id}: arrived ${(g.late / 1000).toFixed(1)} s late`).join(', ') : 'nothing arrived');

let d = await device({ keepalive: 60, clean: true });
press('normal'); await wait(300); say('link fine, QoS 0', d); d.got = [];
freeze(true); await wait(500); press('frozen40'); await wait(40000); freeze(false); await wait(1500);
say('link frozen 40 s, keep-alive 60 s, QoS 0', d); d.end(true); await wait(500);

d = await device({ keepalive: 10, clean: true });
freeze(true); await wait(500); press('frozen25'); await wait(25000); freeze(false); await wait(1500);
say('link frozen 25 s, keep-alive 10 s (broker drops it at 15 s), QoS 0', d); d.end(true); await wait(500);

for (const clean of [true, false]) {
  d = await device({ keepalive: 60, clean }); d.end(true); await wait(500);
  press('off-q0'); press('off-q1', { qos: 1 }); await wait(5000);
  d = await device({ keepalive: 60, clean }); await wait(1000);
  say(`device away 5 s, clean session ${clean}, sent at QoS 0 and QoS 1`, d); d.end(true); await wait(500);
}
press('kept', { retain: true }); await wait(3000);
d = await device({ keepalive: 60, clean: true }); await wait(800); say('retained press, device connects 3 s later', d); d.end(true); await wait(300);
d = await device({ keepalive: 60, clean: true }); await wait(800); say('the same retained press at the next connect', d); d.end(true);
pub.end(true); proxy.close(); broker.kill(); process.exit(0);
