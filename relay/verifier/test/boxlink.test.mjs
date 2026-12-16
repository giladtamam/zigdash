// The gates with no hub on a real Mosquitto with dynamic security, started here on a free local port (skipped when mosquitto isn't
// installed): who reaches which topic, and our own line when the broker is away. Each box is an MQTT client of the test's.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import net from 'node:net';
import crypto from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import mqtt from 'mqtt';
import { BOX_ACLS, BOX_ROLE, boxAcls, createBoxLink } from '../boxlink.mjs';

const have = (bin) => spawnSync('which', [bin]).status === 0;
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, () => { const p = s.address().port; s.close(() => r(p)); }); });
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (what, f, ms = 8000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (await f()) return; assert.fail(`waited ${ms} ms for: ${what}`); };

/** The broker, and its dynamic-security commands as server.mjs sends them. */
async function broker(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-boxlink-')), port = await freePort(), password = crypto.randomBytes(12).toString('hex'), conf = path.join(dir, 'mosquitto.conf');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', password]).status, 0);
  fs.writeFileSync(conf, `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const b = { port, url: `mqtt://127.0.0.1:${port}`, run: null };
  b.start = async () => { b.run = spawn('mosquitto', ['-c', conf], { stdio: 'ignore' }); await until('the broker', () => new Promise((r) => { const s = net.connect(port, '127.0.0.1', () => { s.destroy(); r(true); }); s.on('error', () => r(false)); })); };
  b.stop = () => new Promise((r) => { b.run.once('exit', r); b.run.kill(); });
  const clients = [];
  b.connect = (username, pass, o = {}) => new Promise((resolve) => {
    const c = mqtt.connect(b.url, { username, password: pass, clientId: `${username}-${clients.length}`, protocolVersion: 4, reconnectPeriod: 0, ...o }); clients.push(c); c.got = []; c.on('message', (topic, m, packet) => c.got.push([topic, m.toString(), packet.retain]));
    c.once('connect', () => resolve(c)); c.once('error', (e) => { c.end(true); resolve({ error: e.code ?? e.message }); });
  });
  await b.start();
  let admin = null; // connected again after a restart of the broker
  b.control = async (commands) => {
    if (!admin?.connected) { admin = await b.connect('admin', password, { protocolVersion: 5 }); if (admin.error) throw new Error('no broker'); await admin.subscribeAsync('$CONTROL/dynamic-security/v1/response'); }
    const tag = crypto.randomBytes(6).toString('hex'), got = [];
    return new Promise((resolve, reject) => {
      const late = setTimeout(() => reject(new Error('no answer')), 3000), on = (_, p) => { got.push(...JSON.parse(p.toString()).responses.filter((r) => r.correlationData?.startsWith(tag))); if (got.length === commands.length) { clearTimeout(late); admin.off('message', on); resolve(got); } };
      admin.on('message', on); admin.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: commands.map((c, i) => ({ ...c, correlationData: `${tag}-${i}` })) }));
    });
  };
  b.settle = async (commands) => { const bad = (await b.control(commands)).filter((r) => r.error && !/already exists|not found/i.test(r.error)); if (bad.length) throw new Error(bad[0].error); };
  t.after(async () => { for (const c of clients) c.end(true); if (b.run.exitCode === null) await b.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
  return b;
}
const open = (t, b, o = {}) => { const logged = [], link = createBoxLink(o.db ?? new DatabaseSync(':memory:'), { mqttUrl: b.url, control: b.control, settle: b.settle, log: (e) => logged.push(e), retryMs: 50, ...o }); t.after(() => link.stop()); return Object.assign(link, { logged }); };
/** A box on the broker: it answers as the Shelly's program does when all is well. */
async function box(b, { id, user, pass }, o = {}) {
  const c = await b.connect(user, pass, { will: { topic: `zg/${id}/online`, payload: 'false', retain: true, qos: 0 }, ...o }); assert.ok(!c.error, c.error);
  c.say = (what, m) => c.publishAsync(`zg/${id}/up/${what}`, JSON.stringify(m)); c.alive = (m = {}) => c.say('alive', { starts: 1, from: 900, sensor: 'closed', bad: [], stored: true, guard: true, list: [], ...m });
  c.on('message', (topic, m) => { let n, p; try { ({ n, pass: p } = JSON.parse(m)); } catch { return; } if (topic.endsWith('/ask')) c.say('pass', { n, pass: '5-1', sensor: 'closed' }); else if (topic.endsWith('/press')) { c.pressed = [...(c.pressed ?? []), n]; assert.equal(p, '5-1'); c.say('done', { n, ok: true }); } });
  await c.subscribeAsync(`zg/${id}/down/#`); await c.publishAsync(`zg/${id}/online`, 'true', { retain: true }); await c.alive(); return c;
}
const press = (link, id) => new Promise((r) => { link.boxes.press(id, { person: 'p', name: 'N' }, r); });

test('boxlink: a press through a real broker, and each box only on its own topics', { skip }, async (t) => {
  const b = await broker(t), link = open(t, b); link.start(); await until('our line', link.isUp);
  const one = await link.add({ name: 'One', sensor: 'wired', button: true }), two = await link.add({ name: 'Two' }); assert.match(one.id, /^[0-9a-f]{16}$/); assert.equal(one.user, `box-${one.id}`); assert.notEqual(one.pass, two.pass); assert.ok(one.pass.length >= 32);
  assert.deepEqual(await press(link, one.id), { why: 'offline' }, 'not heard of yet'); const c1 = await box(b, one), c2 = await box(b, two); await until('both heard', () => link.boxes.list().every((x) => x.on && x.connected));
  assert.deepEqual(await press(link, one.id), { ok: true }); assert.equal(c1.pressed.length, 1); assert.equal(c2.pressed, undefined); await until('ok', () => c1.got.some(([topic]) => topic === `zg/${one.id}/down/ok`)); assert.deepEqual(JSON.parse(c1.got.find(([topic]) => topic.endsWith('/ok'))[1]), { button: true, got: [] });

  // A box reads only its own `down`, and writes only its own `up` and `online`. The same for what isn't a box's at all.
  for (const topic of ['#', 'zg/#', 'zg/+/down/#', 'zg/+/up/#', `zg/${two.id}/down/#`, `zg/${two.id}/down/press`, `zg/${one.id}/up/#`, `zg/${one.id}/online`, `zg/${one.id}/#`, 'homes/#', '$SYS/#', '$CONTROL/#', '$CONTROL/dynamic-security/v1/response']) await assert.rejects(c1.subscribeAsync(topic), topic);
  await b.settle([{ command: 'createRole', rolename: 'sees', acls: ['subscribePattern', 'publishClientReceive', 'publishClientSend'].map((acltype) => ({ acltype, topic: '#', priority: 1, allow: true })) }, { command: 'createClient', username: 'sees', password: 'x', roles: [{ rolename: 'sees' }] }]);
  const sees = await b.connect('sees', 'x'); await sees.subscribeAsync('#'); sees.got.length = 0; const heard = async (c, topic) => { const before = sees.got.length, mark = crypto.randomBytes(4).toString('hex'); c.publish(topic, mark); await sleep(60); return sees.got.slice(before).some(([, m]) => m === mark); };
  for (const topic of [`zg/${two.id}/up/pass`, `zg/${two.id}/up/alive`, `zg/${two.id}/online`, `zg/${one.id}/down/ask`, `zg/${two.id}/down/ask`, `zg/${one.id}/x`, 'homes/x/hub', 'x', '$CONTROL/dynamic-security/v1']) assert.equal(await heard(c1, topic), false, topic); assert.ok(c1.connected, 'a refused one doesn\'t throw it out'); assert.equal(await heard(c1, `zg/${one.id}/up/x`), true); assert.equal(await heard(c1, `zg/${one.id}/online`), true);

  // Nobody else's login reaches a box: a hub's here.
  await b.settle([{ command: 'createRole', rolename: 'home-x', acls: ['publishClientSend', 'publishClientReceive', 'subscribePattern', 'unsubscribePattern'].map((acltype) => ({ acltype, topic: 'homes/x/#', priority: 5, allow: true })) }, { command: 'createClient', username: 'hub-x', password: 'x', roles: [{ rolename: 'home-x' }] }]);
  const hub = await b.connect('hub-x', 'x'); for (const topic of ['zg/#', `zg/${one.id}/down/#`, `zg/${one.id}/online`, '#']) await assert.rejects(hub.subscribeAsync(topic), topic); for (const topic of [`zg/${one.id}/down/press`, `zg/${one.id}/up/alive`, `zg/${one.id}/online`]) assert.equal(await heard(hub, topic), false, topic);

  // Our own login: the boxes' topics, and nothing of the homes'.
  const ours = await (async () => { const pass = 'ours'; await b.settle([{ command: 'createClient', username: 'ours', password: pass, roles: [{ rolename: BOX_ROLE }] }]); return b.connect('ours', pass); })();
  for (const topic of ['#', 'homes/#', 'homes/+/hub', 'zg/#', 'zg/+/down/#', '$SYS/#', '$CONTROL/#']) await assert.rejects(ours.subscribeAsync(topic), topic); await ours.subscribeAsync(['zg/+/up/#', 'zg/+/online']); for (const topic of ['homes/x/hub', 'homes/x/svc/c', `zg/${one.id}/up/alive`, 'x']) assert.equal(await heard(ours, topic), false, topic); assert.equal(await heard(ours, `zg/${one.id}/down/ok`), true);
  assert.deepEqual(link.logged, []); assert.equal(BOX_ACLS.filter((a) => a.allow).length, 8); assert.equal(boxAcls('x').filter((a) => a.allow).length, 5);
});

test('boxlink: connected or not, by its will; a second connection of the same box', { skip }, async (t) => {
  const b = await broker(t), link = open(t, b); link.start(); await until('our line', link.isUp); const one = await link.add({ name: 'One' }), is = () => link.boxes.list()[0].connected; assert.equal(is(), null);
  const c = await box(b, one, { clientId: 'the-shelly' }); await until('connected', () => is() === true); c.stream.destroy(); await until('gone', () => is() === false); const d = await box(b, one, { clientId: 'the-shelly' }); await until('back', () => is() === true); const e = await box(b, one, { clientId: 'the-shelly' }); await until('the older one out', () => !d.connected); await sleep(100); assert.equal(is(), true, 'the will of the older one came first'); assert.deepEqual(await press(link, one.id), { ok: true }); assert.equal(e.pressed.length, 1);
});

test('boxlink: the broker away: at the start, in the middle, and nothing goes out late', { skip }, async (t) => {
  const b = await broker(t), db = new DatabaseSync(':memory:'); await b.stop(); const link = open(t, b, { db }); link.start(); await sleep(300); assert.equal(link.isUp(), false); assert.ok(link.logged.length >= 2); await assert.rejects(link.add({ name: 'One' })); await b.start(); await until('our line', link.isUp, 15000);
  const one = await link.add({ name: 'Two' }), c = await box(b, one); await until('on', () => link.boxes.svc.lastPong(one.id)); assert.deepEqual(await press(link, one.id), { ok: true }); await b.stop(); await until('our line down', () => !link.isUp()); assert.deepEqual(await press(link, one.id), { why: 'offline' }); for (let i = 0; i < 5; i++) assert.deepEqual(await press(link, one.id), { why: 'offline' });
  await b.start(); await until('our line again', link.isUp, 15000); const d = await box(b, one); await sleep(200); assert.deepEqual(d.got.filter(([topic]) => !topic.endsWith('/ok')), [], 'none of the presses from while it was away'); await sleep(3000); assert.deepEqual(await press(link, one.id), { ok: true }); assert.equal(c.pressed.length, 1);
  // The box that couldn't be made is ended, and goes with the next round.
  const left = link.boxes.list().filter((x) => x.ended); assert.equal(left.length, 1); await link.drop(left[0].id); assert.equal(link.boxes.list().length, 1);
});

test('boxlink: our own login changed, switched off or without its role while we are there: it begins again by itself', { skip }, async (t) => {
  const b = await broker(t), link = open(t, b); link.start(); await until('our line', link.isUp); const one = await link.add({ name: 'One' }); await box(b, one); await until('on', () => link.boxes.svc.lastPong(one.id));
  for (const command of [{ command: 'setClientPassword', username: BOX_ROLE, password: 'another' }, { command: 'disableClient', username: BOX_ROLE }, { command: 'deleteRole', rolename: BOX_ROLE }]) {
    await b.settle([command]); await until(`down: ${command.command}`, () => !link.isUp()); await until(`up again: ${command.command}`, link.isUp, 15000);
  }
  assert.deepEqual(await press(link, one.id), { ok: true });
});

test('boxlink: a restart of our own: a new password, the same boxes, and what the broker kept', { skip }, async (t) => {
  const b = await broker(t), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-boxdb-')), file = path.join(dir, 'x.db'); t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const first = open(t, b, { db: new DatabaseSync(file) }); first.start(); await until('our line', first.isUp); const one = await first.add({ name: 'One', step: true, sensor: 'wired' }), c = await box(b, one); await until('on', () => first.boxes.svc.lastPong(one.id)); assert.deepEqual(await press(first, one.id), { ok: true }); first.stop();
  const second = open(t, b, { db: new DatabaseSync(file) }); second.start(); await until('our line', second.isUp); await until('kept', () => second.boxes.list()[0].connected === true); assert.deepEqual(await press(second, one.id), { why: 'busy' }); assert.equal(c.pressed.length, 1);
  // Its own password: a new one, and the old one doesn't work any more.
  const again = await second.renew(one.id); await until('out', () => !c.connected); assert.ok((await b.connect(one.user, one.pass)).error); assert.ok(!(await b.connect(again.user, again.pass)).error);
  // The broker sends no will for the one it cut off, so it is said for it; one that was never heard stays unknown.
  await until('gone', () => second.boxes.list()[0].connected === false);
  // Also when we don't know yet that it came back: what the broker keeps of it is what counts.
  const last = await second.renew(one.id), d = await box(b, last); await until('back', () => second.boxes.list()[0].connected === true); second.boxes.up(`zg/${one.id}/online`, Buffer.from('false'), { retain: true }); assert.equal(second.boxes.list()[0].connected, false); await second.renew(one.id); await until('out', () => !d.connected);
  await b.settle([{ command: 'createClient', username: 'sees', password: 'x', roles: [{ rolename: BOX_ROLE }] }]); const sees = await b.connect('sees', 'x'); await sees.subscribeAsync('zg/+/online'); await until('what is kept', () => sees.got.length); assert.deepEqual(sees.got, [[`zg/${one.id}/online`, 'false', true]]);
  const two = await second.add({ name: 'Two' }); await second.renew(two.id); await sleep(100); assert.equal(second.boxes.list().find((x) => x.id === two.id).connected, null);
});

test('boxlink: a dropped box: out at once, its login, role and kept message gone; or it is tried again', { skip }, async (t) => {
  const b = await broker(t), link = open(t, b); link.start(); await until('our line', link.isUp); const one = await link.add({ name: 'One' }), two = await link.add({ name: 'Two' }), c = await box(b, one), d = await box(b, two); await until('on', () => link.boxes.list().every((x) => x.on));
  await link.drop(one.id); assert.deepEqual(link.boxes.list().map((x) => x.id), [two.id]); await until('out', () => !c.connected); assert.ok((await b.connect(one.user, one.pass)).error); const names = async (what) => (await b.control([{ command: what }]))[0].data; assert.ok(!(await names('listClients')).clients.includes(one.user)); assert.ok(!(await names('listRoles')).roles.includes(one.user)); assert.deepEqual(await press(link, one.id), { why: 'offline' });
  await b.settle([{ command: 'createRole', rolename: 'sees', acls: ['subscribePattern', 'publishClientReceive'].map((acltype) => ({ acltype, topic: '#', priority: 1, allow: true })) }, { command: 'createClient', username: 'sees', password: 'x', roles: [{ rolename: 'sees' }] }]); const sees = await b.connect('sees', 'x'); await sees.subscribeAsync('#'); await sleep(100); assert.deepEqual(sees.got.map(([topic, m, kept]) => [topic, m, kept]), [[`zg/${two.id}/online`, 'true', true]]);
  const broke = link.boxes.list()[0].id; await b.stop(); await until('down', () => !link.isUp()); await assert.rejects(link.drop(broke)); assert.notEqual(link.boxes.list()[0].ended, null); await b.start(); await until('up', link.isUp, 15000); await link.drop(broke); assert.deepEqual(link.boxes.list(), []); assert.equal(d.connected, false);
});
