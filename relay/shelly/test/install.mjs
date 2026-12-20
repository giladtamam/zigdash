// node relay/shelly/test/install.mjs : our installer on a new Shelly, on one that has our programs already, and when something goes
// wrong halfway.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';
import { button, check, install, talk } from '../install.mjs';
import { build } from '../build.mjs';
import { flash, shelly, sha256 } from '../fake/shelly.mjs';
import { certificate, serve } from '../fake/http.mjs';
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
    for (const part of ['cloud', 'matter', 'zigbee', 'modbus', 'knx', 'ws']) assert.equal(c[part].enable, false, part); // all of them were on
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
    [(d) => { d.stop(2); }, ['guard: not running']], [(d) => { d.stop(1); }, ['press: not running']], [(d) => { d.stop(2); d.kept.scripts.get(2).errors = ['out_of_memory', 'x']; }, ['guard: not running (out_of_memory, x)']],
    [(d) => { d.kept.scripts.delete(2); d.running.delete(2); }, ['our programs aren\'t on it']], [(d) => { d.kept.scripts.delete(1); d.running.delete(1); }, ['our programs aren\'t on it']], [(d) => { d.rpc('Mqtt.SetConfig', { config: { client_id: 'y' } }); }, ['it has settings that count only after a restart']],
    [(d) => { d.version = '2.1.9'; }, ['its firmware 2.1.9 is older than 2.2.0']], [(d) => { d.run(build({ ...full() }).press.short("err = 'TypeError: x'")); }, ['press: TypeError: x']],
    [(d) => { d.kept.hooks.push({ id: 7 }); d.clock.pass(3600000); }, ['press finds wrong: Webhook.List 7']], [(d) => { d.silent.add('Webhook.List'); d.run(build(full()).press.short('readSettings()')); d.run(build(full()).press.short('bad = null')); }, ['press: it has not read the settings yet']],
  ]) { const f = fresh(); await go(f); f.d.online = false; change(f.d); f.d.asked = []; const bad = await look(f); assert.deepEqual(bad, want); if (/not the program|press: not running|aren't on it/.test(want[0])) assert.ok(!f.d.asked.includes('Script.Eval'), 'another program, or one that rests, is asked nothing'); }
});
await ok('right after its start, while it still reads its settings: waited for; and whichever way it answers', async () => {
  for (const quotes of [true, false]) { const f = fresh(); await go(f); f.d.quotes = quotes; f.d.slow = 1500; f.d.reboot(); const from = f.d.now(); assert.deepEqual(await look(f), []); assert.ok(f.d.now() - from >= 6000); f.d.run(build(full()).press.short("err = 'x'")); assert.deepEqual(await look(f), ['press: x']); }
});
await ok('which firmware is too old', async () => {
  for (const [version, old] of [['2.2.0', false], ['2.2.0-beta1', false], ['2.2.1', false], ['2.10.0', false], ['3.0.0', false], ['10.1.0', false], ['2.1.9', true], ['2.1.10', true], ['1.9.9', true], ['0.14.1', true]]) { const f = fresh(); f.d.version = version; if (old) await assert.rejects(go(f), /update it/, version); else assert.deepEqual(await go(f), [], version); }
});
await ok('a Shelly with a count of its own, and with a switch for the certificate\'s dates: both on', async () => {
  const f = fresh(); f.d.kept.config['switch:0'].counts = { enable: false, power_thr: 100 }; f.d.kept.config.sys.device.tls_check_cert_validity_time = false; assert.deepEqual(await go(f), []);
  assert.deepEqual([f.d.kept.config['switch:0'].counts, f.d.kept.config.sys.device.tls_check_cert_validity_time], [{ enable: true, power_thr: 100 }, true]); f.d.kept.config['switch:0'].counts.enable = false; assert.deepEqual(await look(f), ['Switch counts.enable']);
});
await ok('a part that this firmware doesn\'t have is as good as off; one that must be there is named', async () => {
  const f = fresh(); for (const x of ['matter', 'modbus', 'ws', 'cloud']) delete f.d.kept.config[x]; assert.deepEqual(await go(f), []);
  delete f.d.kept.config.ble; assert.deepEqual((await look(f)).slice(0, 1), ['BLE isn\'t there']);
  const later = fresh(); delete later.d.kept.config.sys.device.tls_check_cert_validity_time; assert.deepEqual(await go(later), []); assert.ok(!('tls_check_cert_validity_time' in later.d.kept.config.sys.device)); // the docs say that this switch is to go
  const none = fresh(); delete none.d.kept.config['input:0'].factory_reset; assert.deepEqual(await go(none), []); assert.ok(!('factory_reset' in none.d.kept.config['input:0'])); // and that this one is there "if applicable"
});
await ok('refused before anything is written: old firmware, a box\'s file without a password or a login, or no Wi-Fi to reach it on afterwards', async () => {
  for (const [version, b, why, ip] of [['2.1.0', {}, /update it/], ['2.2.1', { password: '' }, /needs password and server/], ['2.2.1', { server: null }, /needs password and server/], ...['host', 'user', 'pass'].map((k) => ['2.2.1', { server: { ...SERVER, [k]: '' } }, /needs password and server/]), ['2.2.1', {}, /it is on no Wi-Fi/, null]]) {
    const f = fresh(), before = JSON.stringify(f.d.kept.config); f.d.version = version; if (ip === null) f.d.ip = null; await assert.rejects(go(f, full(b)), why); assert.equal(JSON.stringify(f.d.kept.config), before); assert.equal(f.d.kept.scripts.size, 0); assert.equal(f.d.kept.auth, null);
  }
  const f = fresh(); f.d.ip = null; assert.deepEqual(await go(f, full({ wifi: { ssid: 'a stick', pass: 'its key' } })), [], 'it gets one');
});
await ok('it stops halfway: an error, no program of ours runs, the contact stays open; and a second run mends it', async () => {
  for (const method of ['Switch.SetConfig', 'Mqtt.SetConfig', 'Script.PutCode', 'Script.SetConfig', 'Shelly.SetAuth', 'Shelly.Reboot']) {
    const f = fresh(); await go(f); const { d } = f, { call } = f; f.call = async (m, p) => { if (m === method) throw new Error('the line broke'); return call(m, p); };
    await assert.rejects(go(f), /the line broke/, method); assert.equal(d.running.size, 0, method); d.clock.pass(600000); assert.equal(d.running.size, 0, method); assert.equal(d.contact, false);
    f.call = call; assert.deepEqual(await go(f), [], method);
  }
});
await ok('a program that the other one starts again is stopped again; one that can\'t be stopped: an error, and nothing is written', async () => {
  const f = fresh(); await go(f); const { d, call } = f; let again = 2; f.call = async (m, p) => { const r = await call(m, p); if (m === 'Script.Stop' && again) { again--; d.start(p.id === 1 ? 2 : 1); d.start(p.id); } return r; }; assert.deepEqual(await go(f), []); assert.equal(again, 0);
  for (const id of [1, 2]) { let stops = 0, looks = 0; f.call = async (m, p) => { const r = await call(m, p); if (m === 'Script.Stop') { stops++; looks = 0; } else if (m === 'Script.GetStatus' && stops === 2 && ++looks === 2) d.start(id); return r; }; assert.deepEqual(await go(f), []); assert.equal(stops, 3, 'it was on its way when none ran'); }
  f.call = async (m, p) => (m === 'Script.Stop' ? { was_running: true } : call(m, p)); const before = JSON.stringify(d.kept.config); d.kept.config.cloud.enable = true; await assert.rejects(go(f), /do not stop/); d.kept.config.cloud.enable = false; assert.equal(JSON.stringify(d.kept.config), before);
});
await ok('a program that doesn\'t arrive whole is noticed', async () => {
  const f = fresh(), { call } = f; let k = 0; f.call = async (m, p) => call(m, m === 'Script.PutCode' && ++k === 3 ? { ...p, code: p.code.slice(1) } : p); await assert.rejects(go(f), /not what was sent/); assert.equal([...f.d.kept.scripts.values()].some((s) => s.enable), false);
});
await ok('each program is sent in pieces of 1,024 bytes at most', async () => { const f = fresh(), { call } = f, sizes = []; f.call = async (m, p) => { if (m === 'Script.PutCode') sizes.push(p.code.length); return call(m, p); }; await go(f); assert.ok(sizes.length > 8 && sizes.every((s) => s <= 1024 && s > 0)); });
await ok('it doesn\'t come back at this address: told after two minutes. One that says no, or is another one: at once', async () => {
  for (const [code, why, least, most] of [[undefined, /does not answer at this address/, 120000, 124000], [401, /no answer/, 3000, 3000], ['certificate', /no answer/, 3000, 3000]]) {
    const f = fresh(), { call } = f; let gone = null; f.call = async (m, p) => { if (gone !== null && m !== 'Wifi.SetConfig') throw Object.assign(new Error('no answer'), code && { code }); if (m === 'Shelly.Reboot') gone = f.d.now(); return call(m, p); };
    await assert.rejects(go(f), why); const took = f.d.now() - gone; assert.ok(took >= least && took <= most, `${code}: ${took}`);
  }
});
await ok('our own list for the certificate is put on it, in pieces', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-ca-')), file = path.join(dir, 'ca.pem'), list = `-----BEGIN CERTIFICATE-----\n${'MIIB'.repeat(700)}\n-----END CERTIFICATE-----\n`; fs.writeFileSync(file, list);
  try { const f = fresh(), b = full({ ca: 'user_ca.pem', caFile: file }); assert.deepEqual(await go(f, b), []); assert.equal(f.d.kept.ca, list); assert.equal(f.d.kept.config.mqtt.ssl_ca, 'user_ca.pem'); fs.writeFileSync(file, list.slice(0, 1500)); assert.deepEqual(await go(f, b), []); assert.equal(f.d.kept.ca, list.slice(0, 1500), 'another one takes its place'); } finally { fs.rmSync(dir, { recursive: true }); }
});
await ok('the button counts only once it is set up by hand, with the programs that this makes', async () => {
  const f = fresh(); await go(f); const { d } = f; assert.ok(f.said.some((s) => /does not count yet/.test(s))); d.connect(); d.clock.pass(60000); d.radio(ADDR, single(1, 1)); assert.equal(d.ons, 0); await button(f.call, full()); d.radio(ADDR, single(2, 2)); assert.equal(d.ons, 1);
  f.said.length = 0; await look(f); assert.ok(!f.said.some((s) => /does not count yet/.test(s))); await assert.rejects(button(f.call, full({ button: null })), /no button/); await assert.rejects(button(f.call, full({ button: { addr: ADDR, key: KEY.replace('2', '3') } })), /first install/); await assert.rejects(button(fresh().call, full()), /first install/);
  const g = fresh(); await go(g); await assert.rejects(button(async (m, p) => (p?.code === 'setUpButton()' ? { result: 'undefined' } : g.call(m, p)), full()), /not set up/);
});

// ---- over its web address
const listens = async (d, f, o) => { const server = await serve(d, o); try { return await f(`127.0.0.1:${server.port}`, server); } finally { server.close(); } };
await ok('over HTTP: a new Shelly, then one with its password; a restart has made the last answer worth nothing', async () => {
  const f = fresh(), reboot = f.d.reboot; f.d.reboot = () => { f.d.forgetNonces(); reboot(); };
  await listens(f.d, async (at) => {
    f.call = talk(at, full().password); assert.deepEqual(await go(f), []); assert.deepEqual(await look(f), []); assert.deepEqual(await go(f), []);
    await assert.rejects(talk(at, 'another')('Sys.GetStatus'), (e) => e.code === 401 && /isn't it/.test(e.message)); await assert.rejects(talk(at)('Sys.GetStatus'), /isn't it/); await assert.rejects(f.call('Switch.Set', { id: 3, on: true }), (e) => e.code === -103); await assert.rejects(f.call('No.Such'), (e) => e.code === 404);
  });
});
await ok('a Shelly that speaks only HTTPS: over HTTP it gets one command, which has no secret, and then nothing more', async () => {
  for (const sends of [301, 302, 307, 308]) {
    const f = fresh(), reboot = f.d.reboot, came = { false: [], true: [] }, o = { secure: certificate(), sends, heard: (over, text) => came[over].push(text) }; f.d.reboot = () => { f.d.forgetNonces(); reboot(); };
    await listens(f.d, async (at, { web }) => {
      f.call = talk(at, full().password); assert.deepEqual(await go(f), []); assert.deepEqual(await look(f), []); assert.deepEqual(came.false, ['{"id":1,"method":"Shelly.GetDeviceInfo","params":{}}']); assert.ok(came.true.length > 50);
      for (const wrong of ['another', undefined]) await assert.rejects(talk(at, wrong)('Sys.GetStatus'), /isn't it/); assert.deepEqual(came.false.splice(1).length, 2);
      const told = `https://127.0.0.1:${web.address().port}`; assert.equal((await talk(told, full().password)('Sys.GetStatus')).restart_required, false); assert.equal(came.false.length, 1, 'told to: nothing over HTTP'); // and with no redirect
    }, o);
  }
});
await ok('its certificate changes on the way: nothing is sent to the other one', async () => {
  const f = fresh(), came = [], one = certificate(), other = certificate(); await listens(f.d, async (at, { web }) => {
    const call = talk(at, full().password), b = full(); let n = 0; f.call = async (m, p) => { if (m === 'Mqtt.SetConfig') { web.setSecureContext({ key: other, cert: other }); n = came.length; } return call(m, p); };
    await assert.rejects(go(f, b), (e) => e.code === 'certificate' && /not the certificate/.test(e.message)); assert.equal(came.length, n); assert.ok(!came.join('').includes(SERVER.pass)); await assert.rejects(call('Sys.GetStatus'), /not the certificate/); assert.equal(came.length, n);
    web.setSecureContext({ key: one, cert: one }); f.call = async (m, p) => { const r = await call(m, p); if (m === 'Shelly.Reboot') web.setSecureContext({ key: other, cert: other }); return r; }; await assert.rejects(go(f, b), /not the certificate/); // and it isn't waited for after a restart
  }, { secure: one, heard: (_, text) => came.push(text) });
});
await ok('sent somewhere that isn\'t HTTPS, or sent on once more: an error, and no going round', async () => {
  let asked = 0; for (const location of ['http://127.0.0.1:1/rpc', '/rpc', 'nonsense://', undefined]) {
    const server = http.createServer((q, s) => { asked++; s.writeHead(302, location && { location }); s.end(); }); await new Promise((r) => server.listen(0, '127.0.0.1', r)); await assert.rejects(talk(`127.0.0.1:${server.address().port}`)('Sys.GetStatus'), (e) => e.code === 302); server.close();
  }
  assert.equal(asked, 4); const pem = certificate(), server = https.createServer({ key: pem, cert: pem }, (q, s) => { asked++; s.writeHead(307, { location: 'https://127.0.0.1:1/rpc' }); s.end(); }); await new Promise((r) => server.listen(0, '127.0.0.1', r)); await assert.rejects(talk(`https://127.0.0.1:${server.address().port}`)('Sys.GetStatus'), (e) => e.code === 307); server.close(); assert.equal(asked, 5);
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
      const [code, out] = await run(file, at, 'check'); assert.equal(code, 1); assert.match(out, /NOT RIGHT: Cloud enable\n/); assert.ok(!/all of it is right/.test(out)); for (const x of [full().password, SERVER.pass, KEY]) assert.ok(!out.includes(x)); f.d.kept.config.cloud.enable = false; const [fine, all] = await run(file, at, 'check'); assert.equal(fine, 0); assert.match(all, /all of it is right/);
      const counts = () => f.d.run(build(full()).press.short('heard !== null')); assert.equal(counts(), false); const [set, told] = await run(file, at, 'button'); assert.equal(counts(), true); assert.equal(set, 0); assert.match(told, /^its button counts from now on\n$/); assert.ok(!f.d.contact); assert.equal((await run(file, at, 'buton'))[0], 2);
      const [nobody, reason] = await run(file, '127.0.0.1:1', 'check'); assert.equal(nobody, 1); assert.match(reason, /^Shelly.GetDeviceInfo: no answer from 127.0.0.1:1 \(ECONNREFUSED\)\n$/);
      fs.mkdirSync(path.join(dir, '.git')); const [no, why] = await run(file, at, 'check'); assert.equal(no, 1); assert.match(why, /git checkout/);
    });
    assert.equal(spawnSync(process.execPath, [tool, file]).status, 2);
  } finally { fs.rmSync(dir, { recursive: true }); }
});
console.log(`${n} cases of the installer pass`);
