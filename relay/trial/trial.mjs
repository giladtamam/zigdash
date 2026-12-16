// The trial on the desk of a gate with no hub (README.md): the server's part as it is (../verifier/box.mjs, boxlink.mjs) on a broker
// of its own, the freezing link (link.mjs) in front of that broker, and a robot that presses.
//   node trial.mjs                  runs, until it is stopped. Its settings are in docker-compose.yml.
//   node trial.mjs <command> …      tells the one that runs; without a right one it says which there are
//
// The robot presses every 10 minutes, and every 20th time once more in between, with the link frozen at one of the four points of a
// press: before the ask, right after it, right before the press, right after it. Each try is kept with its answer and how long it
// took; what the server's part knows of it (box_presses) is found by the try's number, which stands in for the person.
// What we do ourselves (a power cut, the button, its web page) is noted by `hand`: then the robot waits, and compare.mjs knows that it
// was us. Whatever happens outside those times has to be explained by a press.

import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';
import { createRequire } from 'node:module';
import { createBoxLink } from '../verifier/boxlink.mjs';
import { createLink } from './link.mjs';
import { report } from './compare.mjs';
const mqtt = createRequire(new URL('../verifier/package.json', import.meta.url))('mqtt'); // the one library of ours, where it is installed

const POINTS = ['before the ask', 'after the ask', 'before the press', 'after the press'], LENGTHS = [5, 12, 25, 40, 60], SIDES = ['both', 'up', 'down'];
const AFTER_MS = 25; // a message is past the link by then, and its answer isn't back yet

export async function trial({ mqttUrl, admin, linkTo, linkPort, linkHost = '0.0.0.0', db: file, everyMs = 600000, frozenEach = 20, limits = { hour: 12, day: Infinity }, lengths = LENGTHS, delay = 0, log = console.log }) {
  const db = new DatabaseSync(file);
  db.exec('pragma busy_timeout = 2000; create table if not exists tries (id integer primary key, at integer, who text, frozen text, answer text, ms integer); create table if not exists lines (at integer, what text); create table if not exists kept (k text primary key, v text); create table if not exists days (day text primary key, statuses integer, cold real, warm real, mem integer, rssi integer, first integer, last integer); create table if not exists hands (at integer, until integer, what text)');
  const keep = (k, v) => db.prepare('insert or replace into kept (k, v) values (?, ?)').run(k, JSON.stringify(v)), kept = (k, or) => { const r = db.prepare('select v from kept where k = ?').get(k); return r ? JSON.parse(r.v) : or; };
  const note = (what) => { db.prepare('insert into lines (at, what) values (?, ?)').run(Date.now(), what); log(new Date().toISOString(), what); };

  // ---- the broker's logins, as server.mjs speaks to it
  const ctl = mqtt.connect(mqttUrl, { username: 'admin', password: admin, clientId: `trial-admin-${crypto.randomBytes(4).toString('hex')}`, protocolVersion: 5 });
  const asked = new Map();
  ctl.on('error', (e) => log(`admin: ${e.message}`));
  ctl.on('connect', () => ctl.subscribe('$CONTROL/dynamic-security/v1/response'));
  ctl.on('message', (_, p) => { for (const r of JSON.parse(p.toString()).responses ?? []) { const a = asked.get(String(r.correlationData).split('-')[0]); if (a) { a.got.push(r); if (a.got.length === a.count) a.done(a.got); } } });
  const control = (commands) => new Promise((ok, no) => {
    if (!ctl.connected) return no(new Error('no connection to the broker'));
    const tag = crypto.randomBytes(8).toString('hex'), late = setTimeout(() => { asked.delete(tag); no(new Error('the broker did not answer')); }, 8000);
    asked.set(tag, { count: commands.length, got: [], done(got) { clearTimeout(late); asked.delete(tag); ok(got); } });
    return ctl.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: commands.map((c, i) => ({ ...c, correlationData: `${tag}-${i}` })) }));
  });
  const settle = async (commands) => { const bad = (await control(commands)).filter((r) => r.error && !/already exists|not found/i.test(r.error)); if (bad.length) throw new Error(bad[0].error); };

  // ---- the server's part, and the link
  const link = createLink(linkTo, { delay, log }), port = await link.listen(linkPort, linkHost);
  let freeze = null; // {point, side, ms}: for the press that goes out next
  const before = (what) => {
    const i = POINTS.indexOf(freeze?.point); if (i < 1 || what !== (i === 1 ? 'ask' : 'press')) return;
    const { side, ms } = freeze, f = () => link.freeze(side, ms); freeze = null;
    if (i === 2) f(); else setTimeout(f, AFTER_MS);
  };
  const boxlink = createBoxLink(db, { mqttUrl, control, settle, limits, log, before }), { boxes } = boxlink;
  boxlink.start();
  const one = () => boxes.list().find((b) => b.ended === null);

  /** One press; [how]: the freeze it is to meet. */
  function press(who, how = null) {
    const b = one(); if (!b) return Promise.resolve({ why: 'no box yet' });
    const id = Number(db.prepare('insert into tries (at, who, frozen) values (?, ?, ?)').run(Date.now(), who, how && `${how.point}, ${how.side}, ${how.ms / 1000} s`).lastInsertRowid), t = performance.now();
    if (how?.point === POINTS[0]) link.freeze(how.side, how.ms); else if (how) freeze = how;
    return new Promise((ok) => {
      boxes.press(b.id, { person: String(id), name: who }, (a) => {
        if (freeze === how) freeze = null; // it came to nothing before its point
        const ms = Math.round(performance.now() - t), answer = a.ok ? 'ok' : a.why;
        db.prepare('update tries set answer = ?, ms = ? where id = ?').run(answer, ms, id);
        log(new Date().toISOString(), `${who}: ${answer}, ${(ms / 1000).toFixed(2)} s${how ? ` (frozen ${how.point}, ${how.side}, ${how.ms / 1000} s)` : ''}`);
        ok({ answer, ms });
      });
    });
  }

  // ---- the robot
  let turns = null, between = null;
  const byUs = () => db.prepare('select 1 from hands where ? between at and until').get(Date.now()) !== undefined;
  // The owner's tile and our own presses take from the same 12 an hour. With none left the robot leaves its turn out: "limit" would
  // say nothing of the link, and spoil its 98%.
  const full = () => { const b = one(); return Boolean(b) && boxes.presses(b.id).filter((p) => p.counts && p.at > Date.now() - 3600000).length >= limits.hour; };
  const turn = () => {
    if (byUs() || full()) return;
    const n = kept('n', 0) + 1; keep('n', n); press('robot');
    if (n % frozenEach === 0) { const i = n / frozenEach - 1; between = setTimeout(() => { if (!byUs() && !full()) press('robot', { point: POINTS[i % POINTS.length], side: SIDES[i % SIDES.length], ms: lengths[i % lengths.length] * 1000 }); }, everyMs / 2); }
  };
  const robot = (on) => { clearInterval(turns); clearTimeout(between); keep('robot', on); if (on) turns = setInterval(turn, everyMs); };
  robot(kept('robot', false));

  // ---- what there is to see: connected or not, whether its program is heard, its starts (also one while this program was down), new
  // alerts, the bytes; and of each day how warm it was, its least free memory (one that gets less and less would end at a gate), its
  // weakest signal, its program's starts
  const least = (k, f) => `${k} = coalesce(${f}(${k}, excluded.${k}), ${k}, excluded.${k})`;
  const day = db.prepare(`insert into days (day, statuses, cold, warm, mem, rssi, first, last) values (?, 1, ?, ?, ?, ?, ?, ?) on conflict (day) do update set statuses = statuses + 1, ${least('cold', 'min')}, ${least('warm', 'max')}, ${least('mem', 'min')}, ${least('rssi', 'min')}, last = excluded.last`);
  const heard = ({ status: s, heard_at: at }, before) => {
    day.run(new Date(at).toISOString().slice(0, 10), ...[s.tC, s.tC, s.mem, s.rssi, s.starts, s.starts].map((x) => x ?? null));
    if (before && s.starts !== before.starts) note(`its program has started ${s.starts} times, ${before.starts} when last heard; ${s.up < before.up ? 'the Shelly has started anew too' : 'the Shelly went on'}`);
  };
  let was = one() ?? {}; const told = new Set(boxes.alerts().map((a) => a.id)), bytes = kept('bytes', { up: 0, down: 0, pieces: 0, connections: 0, since: Date.now() }), from = { ...bytes };
  const countAnew = () => { for (const k of Object.keys(link.count)) { from[k] = -link.count[k]; bytes[k] = 0; } bytes.since = Date.now(); keep('bytes', bytes); };
  const look = setInterval(() => {
    const b = one(); for (const k of Object.keys(link.count)) bytes[k] = from[k] + link.count[k];
    if (b) { for (const [k, what] of [['connected', ['it is connected', 'it is not connected']], ['on', ['it is heard', 'it is not heard']]]) if (b[k] !== null && was[k] !== b[k]) note(what[b[k] ? 0 : 1]); if (b.status && b.heard_at !== was.heard_at) heard(b, was.status); was = b; } // null: never yet
    for (const a of boxes.alerts()) if (!told.has(a.id)) { told.add(a.id); note(`ALERT ${a.kind}: ${a.text}`); }
  }, 1000), saving = setInterval(() => keep('bytes', bytes), 60000);

  // ---- the owner's tile: a login of its own, which may only press and see the answer. ZigDash keeps a home only where it finds a device:
  // it asks for all that is under the home's base topic, trial/#, and takes `last` for one. So there is an answer from the start.
  const tile = { pass: crypto.randomBytes(18).toString('base64url'), client: null };
  let stopped = false;
  const role = async () => {
    const acl = (topic, ...types) => types.map((acltype) => ({ command: 'addRoleACL', acltype, topic, priority: 1, allow: true }));
    for (const [rolename, acls] of [['trial-server', [...acl('trial/press', 'subscribePattern', 'publishClientReceive'), ...acl('trial/last', 'publishClientSend')]], ['trial-owner', [...acl('trial/press', 'publishClientSend'), ...acl('trial/#', 'subscribeLiteral'), ...acl('trial/last', 'subscribePattern', 'publishClientReceive', 'unsubscribePattern')]]]) {
      await settle([{ command: 'createRole', rolename }]); await settle([...acls, { command: 'addRoleACL', acltype: 'publishClientReceive', topic: '#', priority: 0, allow: false }].map((a) => ({ ...a, rolename })));
    }
    await settle([{ command: 'deleteClient', username: 'trial-server' }]); await settle([{ command: 'createClient', username: 'trial-server', password: tile.pass, roles: [{ rolename: 'trial-server' }] }]);
    tile.client = mqtt.connect(mqttUrl, { username: 'trial-server', password: tile.pass, clientId: 'trial-server', protocolVersion: 5, queueQoSZero: false });
    tile.client.on('error', (e) => log(`tile: ${e.message}`)); tile.client.on('connect', () => tile.client.subscribe('trial/press')); tile.client.once('connect', () => tile.client.publish('trial/last', 'no press yet', { retain: true }));
    tile.client.on('message', async (_, p, { retain }) => { if (retain) return; const a = await press('tile'); tile.client.publish('trial/last', `${a.answer ?? a.why} ${((a.ms ?? 0) / 1000).toFixed(1)} s`, { retain: true }); });
  };
  const ready = (async () => { for (;;) { try { await role(); return; } catch (e) { if (stopped) return; log(`trial: ${e.message}`); await new Promise((r) => setTimeout(r, 2000)); } } })();

  const data = () => { const id = boxes.list()[0]?.id; return { now: Date.now(), everyMs, box: boxes.list()[0] ?? null, tries: db.prepare('select * from tries order by id').all(), presses: id ? boxes.presses(id) : [], closings: id ? boxes.closings(id) : [], alerts: id ? db.prepare('select * from box_alerts order by id').all() : [], lines: db.prepare('select * from lines order by at').all(), days: db.prepare('select * from days order by day').all(), hands: db.prepare('select * from hands order by at').all(), bytes }; };
  const time = (x) => { const t = x === 'now' ? Date.now() : Date.parse(/z$/i.test(x) ? x : `${x}Z`); if (!(t > 0)) throw new Error('now, or a time as the report writes it: 2026-12-21T14:05'); return t; };
  const COMMANDS = {
    box: ['box <name> [step] [wired|bluetooth] [button]   a new box: what its file for the installer needs', async (name, ...o) => { if (one()) throw new Error('there is one already: drop it first'); return boxlink.add({ name: name ?? 'desk', step: o.includes('step'), sensor: o.find((x) => x === 'wired' || x === 'bluetooth') ?? null, button: o.includes('button') }); }],
    owner: ['owner                        a new login for the owner\'s own tile (topics trial/press and trial/last)', async () => { const password = crypto.randomBytes(18).toString('base64url'); await settle([{ command: 'deleteClient', username: 'owner' }]); await settle([{ command: 'createClient', username: 'owner', password, roles: [{ rolename: 'trial-owner' }] }]); return { user: 'owner', password }; }],
    press: ['press                        one press, now', () => press('hand')],
    hand: ['hand now|<time> <minutes> <what>   what we do ourselves from then on, for so long: the robot waits. <time>: as the report writes it, 2026-12-21T14:05', (from, minutes, ...what) => {
      const at = time(from), until = Math.round(at + Number(minutes) * 60000); if (!(until > at) || !what.length) throw new Error('the minutes, and what it is');
      db.prepare('insert into hands (at, until, what) values (?, ?, ?)').run(at, until, what.join(' ')); return `by our hand from ${new Date(at).toISOString()} to ${new Date(until).toISOString()}: ${what.join(' ')}`;
    }],
    robot: ['robot on|off                 the bytes are counted anew from "on"', (x) => { if (!['on', 'off'].includes(x)) throw new Error('on or off'); robot(x === 'on'); if (x === 'on') countAnew(); note(`the robot is ${x}`); return x; }],
    freeze: ['freeze both|up|down <seconds>', (side, s) => { if (!SIDES.includes(side) || !(Number(s) > 0)) throw new Error('both, up or down, and the seconds'); link.freeze(side, Number(s) * 1000); note(`frozen by hand: ${side}, ${s} s`); return link.frozen(); }],
    frozen: ['frozen <point 1-4> both|up|down <seconds>   one press with the link frozen at that point', (i, side, s) => { if (!POINTS[i - 1] || !SIDES.includes(side) || !(Number(s) > 0)) throw new Error(`1 to 4 (${POINTS.join(', ')}), both, up or down, and the seconds`); return press('hand', { point: POINTS[i - 1], side, ms: Number(s) * 1000 }); }],
    button: ['button on|off                 whether the gate\'s own button counts', (x) => boxes.button(one()?.id, x === 'on')],
    alerts: ['alerts                       those that nobody has marked seen', () => boxes.alerts()],
    seen: ['seen <kind>', (kind) => boxes.seen(one()?.id, kind)],
    look: ['look                         the box, and its last status', () => one() ?? null],
    report: ['report [<time>]               how it stands against the marks of the week; from that time on', (from) => report(data(), from && time(from)).text],
    data: ['data                         all of it, for compare.mjs', data],
    renew: ['renew                        a new password for the box', () => boxlink.renew(one().id)],
    drop: ['drop                         the box and its login go, and all that was noted here', async () => { await boxlink.drop(one().id); db.exec('delete from tries; delete from lines; delete from days; delete from hands'); keep('n', 0); was = {}; told.clear(); return 'gone'; }],
  };
  return {
    port, link, boxlink, data, ready,
    async command([name, ...args]) { const c = COMMANDS[name]; if (!c) return Object.values(COMMANDS).map(([text]) => text).join('\n'); return c[1](...args); },
    async stop() { stopped = true; clearInterval(look); clearInterval(saving); clearInterval(turns); clearTimeout(between); keep('bytes', bytes); boxlink.stop(); tile.client?.end(true); ctl.end(true); link.close(); db.close(); },
  };
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const e = process.env, socketPath = e.SOCKET ?? '/tmp/trial.sock', args = process.argv.slice(2);
  if (args.length) {
    const req = http.request({ socketPath, method: 'POST', path: '/' }, async (res) => { let text = ''; for await (const x of res) text += x; const { out, error } = JSON.parse(text); if (error) { console.error(error); process.exitCode = 1; } else console.log(typeof out === 'string' ? out : JSON.stringify(out, null, 1)); });
    req.on('error', (x) => { console.error(`the trial isn't running here: ${x.message}`); process.exitCode = 1; }); req.end(JSON.stringify(args));
  } else {
    const [host, port] = e.LINK_TO.split(':'), t = await trial({ mqttUrl: e.MQTT_URL, admin: e.ADMIN_PASSWORD, linkTo: { host, port: Number(port) }, linkPort: Number(e.LINK_PORT), db: e.DB });
    fs.rmSync(socketPath, { force: true });
    http.createServer(async (req, res) => { let text = ''; for await (const x of req) text += x; let a; try { a = { out: (await t.command(JSON.parse(text))) ?? null }; } catch (x) { a = { error: x.message }; } res.end(JSON.stringify(a)); }).listen(socketPath);
    console.log(`the trial runs; the Shelly's address is on port ${t.port}`);
    for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, async () => { await t.stop(); process.exit(0); });
  }
}
