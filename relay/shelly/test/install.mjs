// node relay/shelly/test/install.mjs : our installer on a new Shelly, on one that has our programs already, and when something goes
// wrong halfway.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { button, check, install, talk } from '../install.mjs';
import { build } from '../build.mjs';
import { flash, shelly, sha256 } from '../fake/shelly.mjs';
import { serve } from '../fake/http.mjs';
import { ADDR, DOWN, ID, KEY, UP, box, single } from './fake.mjs';

let n = 0;
const ok = async (name, f) => { await f(); n++; console.log('ok', name); };
const SERVER = { host: 'broker.example:8883', user: `box-${ID}`, pass: 'a login' };
const full = (o = {}) => ({ ...box(), password: 'its own password', server: SERVER, ...o });
/** A Shelly as it comes out of its box, and how the installer reaches it. */
function fresh(o = {}) {
  const sent = [], said = [], d = shelly({ kept: flash(), online: false, up: 5000, out: (topic, text) => sent.push([topic, JSON.parse(text)]), ...o });
  d.sensor = true;
  const call = async (method, params) => { d.asked = [...(d.asked ?? []), method]; return d.rpc(method, params); };
  return { d, sent, said, call, with: { say: (s) => said.push(s), wait: async (ms) => d.clock.pass(ms), now: () => d.now() } };
}
const go = (f, b = full()) => install(f.call, b, f.with), look = (f, b = full()) => check(f.call, b, f.with);

await ok('a new Shelly: afterwards all of it is right, and it gives a pass and closes its contact', async () => {
  for (const o of [{}, { sensor: null, button: null }, { step: true }]) {
    const f = fresh(), b = full(o); assert.deepEqual(await go(f, b), []);
    const { d } = f, c = d.kept.config;
    assert.deepEqual([c.mqtt.enable, c.mqtt.server, c.mqtt.user, d.kept.secrets['mqtt.pass'], c.mqtt.topic_prefix, c.mqtt.ssl_ca], [true, SERVER.host, SERVER.user, SERVER.pass, `zg/${ID}`, 'ca.pem']);
    assert.equal(d.kept.auth.ha1, sha256(`admin:${d.rpc('Shelly.GetDeviceInfo').id}:its own password`)); assert.equal(c.wifi.ap.enable, false);
    assert.deepEqual([...d.kept.scripts.values()].map((s) => [s.name, s.enable, d.running.has(s.id)]), [['press', true, true], ['guard', true, true]]); assert.equal(d.restarts, 1);
    d.connect(); d.clock.pass(60000); d.message(`${DOWN}ask`, '{"n":"a"}'); const [, p] = f.sent.at(-1); assert.ok(p.pass, JSON.stringify(p)); d.message(`${DOWN}press`, JSON.stringify({ n: 'a', pass: p.pass })); assert.deepEqual(f.sent.at(-1), [`${UP}done`, { n: 'a', ok: true }]);
    assert.deepEqual(await look(f, b), []); assert.deepEqual([d.faults, d.uncaught], [[], []]);
  }
});
await ok('its Wi-Fi only if the box\'s file has one, and as the last thing: the restart is asked for before, since that may cut us off', async () => {
  const f = fresh(), b = full({ wifi: { ssid: 'a stick', pass: 'its key' } }); assert.deepEqual(await go(f, b), []); assert.deepEqual([f.d.kept.config.wifi.sta.ssid, f.d.kept.config.wifi.sta.enable, f.d.kept.secrets['wifi.sta.pass']], ['a stick', true, 'its key']);
  const order = f.d.asked.filter((m) => /SetConfig|SetAuth|Reboot/.test(m)); assert.deepEqual(order.slice(-3), ['Shelly.SetAuth', 'Shelly.Reboot', 'Wifi.SetConfig']); assert.equal(order.filter((m) => m === 'Wifi.SetConfig').length, 1);
  f.d.kept.config.wifi.sta.ssid = 'another'; assert.deepEqual(await look(f, b), ['Wifi sta.ssid']); assert.equal(fresh().d.kept.config.wifi.sta.ssid, null);
  // Cut off by it, with or without its having arrived: what it has is read after the restart. And a Shelly that says no to it.
  const at = (arrives, error) => { const c = fresh(), { call } = c; c.call = async (m, p) => { if (m !== 'Wifi.SetConfig') return call(m, p); if (arrives) await call(m, p); throw error; }; return c; }, cut = new Error('no answer');
  const one = at(true, cut); assert.deepEqual(await go(one, b), []); assert.deepEqual([one.d.restarts, one.d.running.size], [1, 2]); assert.deepEqual(await go(at(false, cut), b), ['Wifi ap.enable', 'Wifi sta.ssid', 'press finds wrong: wifi.ap.enable']);
  await assert.rejects(go(at(false, Object.assign(new Error('invalid'), { code: -103 })), b), /invalid/);
});
await ok('again, with our programs running on it: they stop, and what they have stored stays', async () => {
  const f = fresh(); await go(f); await button(f.call, full()); const { d } = f; d.connect(); d.clock.pass(60000); d.unixtime = 1797366061; d.radio(ADDR, single(1, 77)); assert.equal(d.ons, 1); d.clock.pass(5000);
  const ids = [...d.kept.scripts.keys()]; assert.deepEqual(await go(f), []); assert.deepEqual([...d.kept.scripts.keys()], ids); assert.equal(JSON.parse(d.kept.scripts.get(1).store.get('heard')).n, 77);
  d.connect(); d.clock.pass(60000); d.radio(ADDR, single(1, 77)); assert.equal(d.ons, 1, 'the press from before'); d.radio(ADDR, single(2, 78)); assert.equal(d.ons, 2);
});
await ok('our programs on other numbers: each is built to look after the right one', async () => {
  const f = fresh(); f.call('Script.Create', { name: 'something' }); f.call('Script.Create', { name: 'else' }); assert.deepEqual(await go(f), []); assert.deepEqual([...f.d.kept.scripts.values()].map((s) => s.name), ['something', 'else', 'press', 'guard']);
  f.d.stop(3); f.d.clock.pass(11 * 60000); assert.ok(f.d.running.has(3), 'the guard has started it again');
});
await ok('each of these is named: a setting, the password, a program changed, switched off, stopped or gone, an error of its own', async () => {
  for (const [change, want] of [
    [(d) => { d.kept.config['switch:0'].in_mode = 'follow'; }, ['Switch in_mode']], [(d) => { d.kept.config.mqtt.server = 'x'; }, ['Mqtt server']], [(d) => { d.kept.config.mqtt.user = 'x'; }, ['Mqtt user']], [(d) => { d.kept.config.sys.debug.udp.addr = '192.0.2.5:514'; }, ['Sys debug.udp.addr']],
    [(d) => { d.kept.auth = null; }, ['no password']], [(d) => { d.kept.scripts.get(1).code += '//'; }, ['press: not the program this makes']], [(d) => { d.kept.scripts.get(2).enable = false; }, ['guard: switched off']],
    [(d) => { d.stop(2); }, ['guard: not running']], [(d) => { d.kept.scripts.delete(2); d.running.delete(2); }, ['our programs aren\'t on it']], [(d) => { d.rpc('Mqtt.SetConfig', { config: { client_id: 'y' } }); }, ['it has settings that count only after a restart']],
    [(d) => { d.version = '2.1.9'; }, ['its firmware 2.1.9 is older than 2.2.0']], [(d) => { d.run(build({ ...full() }).press.short("err = 'TypeError: x'")); }, ['press: TypeError: x']],
    [(d) => { d.kept.hooks.push({ id: 7 }); d.clock.pass(3600000); }, ['press finds wrong: Webhook.List 7']], [(d) => { d.silent.add('Webhook.List'); d.run(build(full()).press.short('readSettings()')); d.run(build(full()).press.short('bad = null')); }, ['press: it has not read the settings yet']],
  ]) { const f = fresh(); await go(f); f.d.online = false; change(f.d); const bad = await look(f); assert.deepEqual(bad, want); }
});
await ok('a Shelly with a count of its own, and with a switch for the certificate\'s dates: both on', async () => {
  const f = fresh(); f.d.kept.config['switch:0'].counts = { enable: false, power_thr: 100 }; f.d.kept.config.sys.device.tls_check_cert_validity_time = false; assert.deepEqual(await go(f), []);
  assert.deepEqual([f.d.kept.config['switch:0'].counts, f.d.kept.config.sys.device.tls_check_cert_validity_time], [{ enable: true, power_thr: 100 }, true]); f.d.kept.config['switch:0'].counts.enable = false; assert.deepEqual(await look(f), ['Switch counts.enable']);
});
await ok('a part that this firmware doesn\'t have is as good as off; one that must be there is named', async () => {
  const f = fresh(); for (const x of ['matter', 'modbus', 'ws', 'cloud']) delete f.d.kept.config[x]; assert.deepEqual(await go(f), []);
  delete f.d.kept.config.ble; assert.deepEqual((await look(f)).slice(0, 1), ['BLE isn\'t there']);
});
await ok('refused before anything is written: old firmware, or a box\'s file without a password or a login', async () => {
  for (const [version, b, why] of [['2.1.0', {}, /update it/], ['2.2.1', { password: '' }, /needs password and server/], ['2.2.1', { server: null }, /needs password and server/], ['2.2.1', { server: { ...SERVER, pass: '' } }, /needs password and server/]]) {
    const f = fresh(), before = JSON.stringify(f.d.kept.config); f.d.version = version; await assert.rejects(go(f, full(b)), why); assert.equal(JSON.stringify(f.d.kept.config), before); assert.equal(f.d.kept.scripts.size, 0); assert.equal(f.d.kept.auth, null);
  }
});
await ok('it stops halfway: an error, no program of ours runs, the contact stays open; and a second run mends it', async () => {
  for (const method of ['Switch.SetConfig', 'Mqtt.SetConfig', 'Script.PutCode', 'Script.SetConfig', 'Shelly.SetAuth', 'Shelly.Reboot']) {
    const f = fresh(); await go(f); const { d } = f, { call } = f; f.call = async (m, p) => { if (m === method) throw new Error('the line broke'); return call(m, p); };
    await assert.rejects(go(f), /the line broke/, method); assert.equal(d.running.size, 0, method); d.clock.pass(600000); assert.equal(d.running.size, 0, method); assert.equal(d.contact, false);
    f.call = call; assert.deepEqual(await go(f), [], method);
  }
});
await ok('a program that doesn\'t arrive whole is noticed', async () => {
  const f = fresh(), { call } = f; let k = 0; f.call = async (m, p) => call(m, m === 'Script.PutCode' && ++k === 3 ? { ...p, code: p.code.slice(1) } : p); await assert.rejects(go(f), /not what was sent/); assert.equal([...f.d.kept.scripts.values()].some((s) => s.enable), false);
});
await ok('each program is sent in pieces of 1,024 bytes at most', async () => { const f = fresh(), { call } = f, sizes = []; f.call = async (m, p) => { if (m === 'Script.PutCode') sizes.push(p.code.length); return call(m, p); }; await go(f); assert.ok(sizes.length > 8 && sizes.every((s) => s <= 1024 && s > 0)); });
await ok('it doesn\'t come back at this address: told, not waited for for ever', async () => { const f = fresh(), { call } = f; let gone = false; f.call = async (m, p) => { if (gone) throw new Error('no answer'); if (m === 'Shelly.Reboot') gone = true; return call(m, p); }; await assert.rejects(go(f), /does not answer at this address/); });
await ok('our own list for the certificate is put on it, in pieces', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-ca-')), file = path.join(dir, 'ca.pem'), list = `-----BEGIN CERTIFICATE-----\n${'MIIB'.repeat(700)}\n-----END CERTIFICATE-----\n`; fs.writeFileSync(file, list);
  try { const f = fresh(); assert.deepEqual(await go(f, full({ ca: 'user_ca.pem', caFile: file })), []); assert.equal(f.d.kept.ca, list); assert.equal(f.d.kept.config.mqtt.ssl_ca, 'user_ca.pem'); } finally { fs.rmSync(dir, { recursive: true }); }
});
await ok('the button counts only once it is set up by hand, with the programs that this makes', async () => {
  const f = fresh(); await go(f); const { d } = f; assert.ok(f.said.some((s) => /does not count yet/.test(s))); d.connect(); d.clock.pass(60000); d.radio(ADDR, single(1, 1)); assert.equal(d.ons, 0); await button(f.call, full()); d.radio(ADDR, single(2, 2)); assert.equal(d.ons, 1);
  f.said.length = 0; await look(f); assert.ok(!f.said.some((s) => /does not count yet/.test(s))); await assert.rejects(button(f.call, full({ button: null })), /no button/); await assert.rejects(button(f.call, full({ button: { addr: ADDR, key: KEY.replace('2', '3') } })), /first install/); await assert.rejects(button(fresh().call, full()), /first install/);
});

// ---- over its web address
const listens = async (d, f) => { const server = await serve(d); try { return await f(`127.0.0.1:${server.address().port}`); } finally { server.closeAllConnections(); server.close(); } };
await ok('over HTTP: a new Shelly, then one with its password; a restart has made the last answer worth nothing', async () => {
  const f = fresh(), reboot = f.d.reboot; f.d.reboot = () => { f.d.forgetNonces(); reboot(); };
  await listens(f.d, async (at) => {
    f.call = talk(at, full().password); assert.deepEqual(await go(f), []); assert.deepEqual(await look(f), []); assert.deepEqual(await go(f), []);
    await assert.rejects(talk(at, 'another')('Sys.GetStatus'), /isn't it/); await assert.rejects(talk(at)('Sys.GetStatus'), /isn't it/); await assert.rejects(f.call('Switch.Set', { id: 3, on: true }), (e) => e.code === -103); await assert.rejects(f.call('No.Such'), (e) => e.code === 404);
  });
});
await ok('over HTTP: no answer, whether nobody is there or it breaks off, is told apart from a no', async () => {
  const none = (e) => e.code === undefined && /^Sys.GetStatus: no answer from 127.0.0.1:\d+ \(\w+\)$/.test(e.message), server = http.createServer((q, s) => { if (q.url === '/rpc') { s.writeHead(200, { 'content-length': 100 }); s.write('{"id":1,'); setTimeout(() => s.destroy(), 20); } });
  await new Promise((r) => server.listen(0, '127.0.0.1', r)); const at = `127.0.0.1:${server.address().port}`; await assert.rejects(talk(at)('Sys.GetStatus'), none); server.closeAllConnections(); await new Promise((r) => server.close(r)); await assert.rejects(talk(at)('Sys.GetStatus'), none);
});
await ok('from the command line: a box\'s file in a git checkout is refused, what is wrong is named, and nothing secret is shown', async () => {
  const f = fresh(), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-box-')), file = path.join(dir, 'box.json'), tool = new URL('../install.mjs', import.meta.url).pathname; await go(f); f.d.kept.config.cloud.enable = true; fs.writeFileSync(file, JSON.stringify(full()));
  const { spawn } = await import('node:child_process'), run = (...args) => new Promise((done) => { let out = ''; const p = spawn(process.execPath, [tool, ...args]); p.stdout.on('data', (x) => { out += x; }); p.stderr.on('data', (x) => { out += x; }); p.on('close', (code) => done([code, out])); });
  try {
    await listens(f.d, async (at) => {
      const [code, out] = await run(file, at, 'check'); assert.equal(code, 1); assert.match(out, /NOT RIGHT: Cloud enable\n/); for (const x of [full().password, SERVER.pass, KEY]) assert.ok(!out.includes(x)); f.d.kept.config.cloud.enable = false; const [fine, all] = await run(file, at, 'check'); assert.equal(fine, 0); assert.match(all, /all of it is right/);
      fs.mkdirSync(path.join(dir, '.git')); const [no, why] = await run(file, at, 'check'); assert.equal(no, 1); assert.match(why, /git checkout/);
    });
    assert.equal(spawnSync(process.execPath, [tool, file]).status, 2);
  } finally { fs.rmSync(dir, { recursive: true }); }
});
console.log(`${n} cases of the installer pass`);
