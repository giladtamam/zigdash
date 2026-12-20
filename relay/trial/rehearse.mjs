// node relay/trial/rehearse.mjs [rounds] : the whole trial on this computer, in real time: the trial's broker and program, the freezing
// link, and a simulated Shelly (../shelly/fake/live.mjs) with the real programs, put on it by the real installer over HTTPS, which is all
// that a new one speaks. Then what its contact did, written down as the witness does, is held against the server's list. Needs
// mosquitto and openssl. One round takes about 4 minutes.
import assert from 'node:assert/strict';
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { trial } from './trial.mjs';
import { compare, report, witnessed } from './compare.mjs';
import { ADDR, KEY } from '../shelly/fake/bthome.mjs';

const mqtt = createRequire(new URL('../verifier/package.json', import.meta.url))('mqtt');
const here = path.dirname(fileURLToPath(import.meta.url)), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zg-trial-')), rounds = Number(process.argv[2] ?? 1);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms)), port = () => new Promise((r) => { const s = net.createServer(); s.listen(0, '127.0.0.1', () => { const { port: p } = s.address(); s.close(() => r(p)); }); });
const until = async (what, f, ms = 30000) => { for (const end = performance.now() + ms; performance.now() < end; await sleep(50)) if (await f()) return; throw new Error(`waited ${ms / 1000} s for: ${what}`); };
const say = (x) => console.log(new Date().toISOString().slice(11, 23), x), children = [];
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
let t = null;
try {
  // A certificate of our own making, which the Shelly checks with the list we put on it.
  const ssl = (...a) => execFileSync('openssl', a, { cwd: dir, stdio: 'ignore' });
  ssl('req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-keyout', 'ca.key', '-out', 'ca.pem', '-days', '2', '-subj', '/CN=rehearsal');
  ssl('req', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-keyout', 'server.key', '-out', 'server.csr', '-subj', '/CN=localhost');
  fs.writeFileSync(path.join(dir, 'ext'), 'subjectAltName=DNS:localhost\n'); ssl('x509', '-req', '-in', 'server.csr', '-CA', 'ca.pem', '-CAkey', 'ca.key', '-CAcreateserial', '-out', 'server.crt', '-days', '2', '-extfile', 'ext');
  const [plain, tls, web] = [await port(), await port(), await port()], admin = 'rehearsal';
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', admin]).status, 0);
  fs.mkdirSync(path.join(dir, 'kept'));
  fs.writeFileSync(path.join(dir, 'mosquitto.conf'), fs.readFileSync(path.join(here, 'mosquitto.conf'), 'utf8').replace('/mosquitto/data/\n', `${dir}/kept/\n`).replace('/usr/lib/mosquitto_dynamic_security.so', plugin).replace('/mosquitto/data/dynsec.json', `${dir}/dynsec.json`)
    .replace('listener 1883 0.0.0.0', `listener ${plain} 127.0.0.1`).replace('listener 8883 0.0.0.0', `listener ${tls} 127.0.0.1`).replace('/certs/relay.zigdash.app.crt', `${dir}/server.crt`).replace('/certs/relay.zigdash.app.key', `${dir}/server.key`));
  const broker = async () => { const b = spawn('mosquitto', ['-c', path.join(dir, 'mosquitto.conf')], { stdio: ['ignore', 'inherit', 'inherit'] }); children.push(b); await until('the broker', () => new Promise((r) => { const s = net.connect(plain, '127.0.0.1', () => { s.destroy(); r(true); }); s.on('error', () => r(false)); })); return b; };
  let b = await broker();
  const limits = { hour: Infinity, day: Infinity }, linkPort = await port(), start = () => trial({ mqttUrl: `mqtt://127.0.0.1:${plain}`, admin, linkTo: { host: '127.0.0.1', port: tls }, linkPort, linkHost: '127.0.0.1', db: path.join(dir, 'trial.db'), everyMs: 12000, frozenEach: 1, lengths: [1.5, 3, 6, 10], delay: 60, limits, log: (...a) => say(a.slice(1).join(' ') || a[0]) });
  t = await start(); await until('our line', t.boxlink.isUp); await t.ready;

  const began = Date.now(), made = await t.command(['box', 'desk', 'wired', 'button']), file = path.join(dir, 'box.json');
  fs.writeFileSync(file, JSON.stringify({ id: made.id, step: false, sensor: 'wired', button: { addr: ADDR, key: KEY }, ca: 'user_ca.pem', caFile: path.join(dir, 'ca.pem'), password: 'its own', server: { host: `localhost:${linkPort}`, user: made.user, pass: made.pass } }));
  const shelly = spawn(process.execPath, [path.join(here, '../shelly/fake/live.mjs'), path.join(dir, 'shelly'), String(web)], { stdio: ['ignore', 'pipe', 'inherit'], env: { ...process.env, KEEPALIVE: '20', SECURE: '1' } }); children.push(shelly); shelly.stdout.on('data', (x) => say(`  the Shelly: ${x.toString().trim().replace(/^\S+Z /gm, '')}`));
  const play = async (o) => (await fetch(`http://127.0.0.1:${web}/play`, { method: 'POST', body: JSON.stringify(o) })).json(), installer = (...a) => new Promise((ok) => { const p = spawn(process.execPath, [path.join(here, '../shelly/install.mjs'), file, `127.0.0.1:${web}`, ...a]); let text = ''; p.stdout.on('data', (x) => { text += x; }); p.stderr.on('data', (x) => { text += x; }); p.on('close', (code) => ok([code, text.trim()])); });
  await until('its web address', () => play({ do: 'look' }).then(() => true, () => false)); await sleep(4000); await play({ do: 'wire', state: 'closed' });
  const [code, text] = await installer(); say(text); assert.equal(code, 0); await until('it is heard', () => t.boxlink.boxes.list()[0].on); assert.equal((await installer('button'))[0], 0); await sleep(3500); // a start counts as a closing
  const one = () => t.boxlink.boxes.list()[0], back = async (at) => { await until('it is back', () => one().connected && one().heard_at > at && one().status.up < Date.now() - at, 60000); await sleep(3100); }, cut = async (o = {}) => { const at = Date.now(); await play({ do: 'cut', ...o }); await back(at); };

  const pressed = async (...a) => { const x = await t.command(a); await sleep(3200); return x.answer; };
  /** Notes that it was us, from [at] until now. */
  const ours = (at, what) => t.command(['hand', new Date(at).toISOString(), String((Date.now() - at) / 60000), ...what.split(' ')]);
  // The owner's login, as ZigDash comes with it: it may ask for all that is under trial/, and nothing but the answer comes.
  const login = await t.command(['owner']), phone = mqtt.connect(`mqtt://127.0.0.1:${plain}`, { username: login.user, password: login.password, protocolVersion: 4 }), came = []; children.push({ kill: () => phone.end(true) });
  phone.on('message', (topic, p) => came.push(`${topic} ${p}`)); await until('the owner\'s phone', () => phone.connected); const may = (topic) => phone.subscribeAsync(topic).then(([g]) => g.qos < 3, () => false);
  assert.deepEqual([await may('trial/#'), await may('trial/last'), await may('trial/press'), await may('zg/#'), await may('#')], [true, true, false, false, false]);
  await until('the first answer', () => came.length); assert.deepEqual([...new Set(came)], ['trial/last no press yet']); came.length = 0;
  phone.publish('trial/press', 'PRESS'); await until('the answer', () => came.length); await sleep(3200); assert.ok(came.every((x) => /^trial\/last ok \d/.test(x)), came.join()); phone.end(true);
  for (let round = 0; round < rounds; round++) {
    for (let i = 0; i < 3; i++) assert.equal(await pressed('press'), 'ok');
    // Each point, each side, and what comes of it: what was frozen for long can't have pressed and say so, or the other way round.
    let n = 0;
    for (const point of [1, 2, 3, 4]) for (const side of ['both', 'up', 'down']) {
      if (++n % 5 === 0) await cut(); // its own limit of 20 an hour begins again
      const secs = [1.5, 4, 7, 12][(n + round) % 4], answer = await pressed('frozen', point, side, secs); await until('it goes on', () => !t.link.frozen().length); await sleep(1000);
      if (point < 3 && side !== 'down' && secs > 3) assert.equal(answer, 'offline'); if (point === 1 && side === 'down' && secs > 3) assert.equal(answer, 'offline'); if (point === 3 && side !== 'up' && secs > 5) assert.ok(['late', 'not_pressed'].includes(answer), answer); if (point === 4 && side !== 'down' && secs > 8.5) assert.equal(answer, 'not_pressed');
    }
    await cut(); await play({ do: 'button' }); await sleep(3500); assert.equal(t.boxlink.boxes.closings(made.id)[0].by, 'button');
    // With the link held: the button, then the power. The Shelly remembers it.
    await t.command(['freeze', 'both', 12]); await play({ do: 'button' }); await sleep(2000); await play({ do: 'cut' }); await until('the button\'s closing is told all the same', () => t.boxlink.boxes.closings(made.id).filter((c) => c.by === 'button').length === 2 + 2 * round, 60000); await sleep(3200);
    // The broker goes and comes back; then the trial program itself, and meanwhile the Shelly's power.
    b.kill(); await until('our line is down', () => !t.boxlink.isUp()); assert.equal((await t.command(['press'])).answer, 'offline'); b = await broker(); await until('all of it is back', () => t.boxlink.isUp() && one().connected && Date.now() - one().heard_at < 5000, 60000); await sleep(3200); assert.equal(await pressed('press'), 'ok');
    const { starts } = one().status; await t.stop(); await play({ do: 'cut' }); await sleep(1000); t = await start(); await until('our line', t.boxlink.isUp); await until('it is heard', () => one().status.starts > starts && one().connected && Date.now() - one().heard_at < 3000, 90000); await sleep(3200);
    assert.ok(t.data().lines.some((l) => l.what === `its program has started ${starts + 1} times, ${starts} when last heard; the Shelly has started anew too`)); assert.equal(await pressed('press'), 'ok');
  }
  // The robot by itself, for five turns, each with a frozen one in between. It waits while something is noted as ours.
  await cut(); say(await ours(began, 'putting it on the Shelly, and the rounds')); await t.command(['robot', 'on']); await sleep(65000); await t.command(['robot', 'off']); await sleep(14000); t.link.thaw(); await sleep(3000);
  const tried = () => t.data().tries.filter((x) => x.who === 'robot').length, before = tried(); await t.command(['hand', 'now', '0.25', 'nothing at all']); await t.command(['robot', 'on']); await sleep(13000); await t.command(['robot', 'off']); assert.equal(tried(), before, 'the robot waits');
  await sleep(3000); limits.hour = 5; await t.command(['robot', 'on']); await sleep(13000); await t.command(['robot', 'off']); limits.hour = Infinity; assert.equal(tried(), before, 'the robot leaves its turn out when the hour is full');
  const look = () => { const data = t.data(), text = fs.readFileSync(path.join(dir, 'shelly/contact.log'), 'utf8'); return { data, seen: witnessed(text).closings, own: report(data), both: compare(data, text) }; };
  const { data, seen, own, both } = look(), state = await play({ do: 'look' }), [again, what] = await installer('check');
  console.log(`\n${own.text}\n\n${both.text}\n\n${what}\n${JSON.stringify(state)}`);
  assert.deepEqual(both.bad, []); assert.deepEqual(own.bad, []); assert.equal(again, 0); assert.deepEqual([state.faults, state.uncaught], [[], []]); assert.equal(seen.length, state.ons); assert.ok(data.tries.filter((x) => x.who === 'robot').length >= 8);
  // And the button, with nothing noted: both sides have it, and it isn't right until someone says that it was us.
  await sleep(4000); const at = Date.now(); await play({ do: 'button' }); await sleep(4000); const un = look(); console.log(un.own.text.split('\n').at(-1)); assert.deepEqual(un.both.bad, []); assert.equal(un.own.bad.length, 1); await ours(at, 'the button'); assert.deepEqual(look().own.bad, []);
  // Dropped: its login too, and nothing is left of it for the next one.
  assert.ok(un.data.bytes.since > began + 60000 && un.data.bytes.up > 0, 'counted since the robot began'); await t.command(['drop']); await sleep(3000); const left = t.data(); assert.deepEqual([left.box, left.tries, left.presses, left.closings, left.lines, left.days, left.hands], [null, [], [], [], [], [], []]); assert.equal((await play({ do: 'look' })).online, false);
  console.log('\nthe rehearsal went well');
} catch (e) { console.error(e); process.exitCode = 1; } finally { await t?.stop(); for (const c of children) c.kill(); fs.rmSync(dir, { recursive: true, force: true }); }
