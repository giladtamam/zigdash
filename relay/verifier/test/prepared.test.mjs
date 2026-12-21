// People only on prepared hubs (docs/design/people-prepared-hubs.md, "Server"):
// homes.people_ok and its backfill, the installer's commands that set it, the
// 409 people_not_offered on the three routes that turn People on, and `people`
// in a Home's status. No broker: the public routes are served without start(),
// the broker's dynamic security is a hook, the clock is a hook, emails go to
// signin.mjs's fake. `homes status --json` against a real broker is in
// presence.test.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { expectContact, offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeEmail } from '../signin.mjs';

const DAY = 86400000;
const here = path.dirname(fileURLToPath(import.meta.url));

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

/** A verifier with the People key and a pass secret, its public routes on 127.0.0.1 without start(). */
async function serve(t, env = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-prepared-'));
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  const s = { clock: Date.UTC(2026, 11, 21), email: fakeEmail(), logs: [] };
  const v = createVerifier({
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_KEY_FILE: keyFile, PASS_SECRET: 'a test pass secret', PAIR_PER_HOUR: '500',
    SWEEP_MS: '0', ...env,
  }, {
    now: () => s.clock, email: s.email, log: (...a) => s.logs.push(a.join(' ')), signinUnexpectedMs: 0,
    control: async (commands) => commands.map((c) => ({ command: c.command })),
  });
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  let closed = false;
  /** Stops it (once): a test that starts another on the same database closes this one first. */
  const close = async () => {
    if (closed) return;
    closed = true;
    await new Promise((r) => server.close(r));
    await v.stop();
    fs.rmSync(dir, { recursive: true, force: true });
  };
  t.after(close);
  let ip = 0;
  const basic = (c) => ({ Authorization: `Basic ${Buffer.from(`${c.username}:${c.password}`).toString('base64')}` });
  const call = async (method, route, { body, headers = {}, auth } = {}) => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}${route}`, {
      method,
      headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `198.51.${Math.floor(++ip / 250) % 250}.${ip % 250}`, ...(auth ? basic(auth) : {}), ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  /** A request signed by [who] ({phone, key}); [auth] adds a Home's phone login. */
  const as = (who, method, route, body, auth) => {
    const text = body === undefined ? '' : JSON.stringify(body);
    const time = String(Math.floor(s.clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, route, time, nonce, Buffer.from(text))), who.key.privateKey);
    return call(method, route, { body, auth, headers: { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
  };
  /** A new purchase Home as POST /v1/homes answers it: {homeId, hub, phone, kind, expires_at}. */
  const pair = async (name, extra = {}) => {
    const r = await call('POST', '/v1/homes', { body: { purchaseToken: `test-pro-${name}`, ...extra } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return r.body;
  };
  /** Starts a sign-in for [address] on [key]; with [home] and [auth] as an owner turning People on does. */
  const start = (address, key, { home, auth } = {}) => call('POST', '/v1/people/signin/start', {
    auth, body: { email: address, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version, ...(home ? { home } : {}) },
  });
  const verify = async (address, key) => {
    const r = await call('POST', '/v1/people/signin/verify', { body: { email: address, code: s.email.lastCode(address), devicePub: key.publicKey } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key };
  };
  /** A command as cli.mjs sends it over the admin socket: [status, answer]. */
  const command = (op, args = {}) => v.command({ op, args, by: 'installer' });
  const run = async (op, args) => {
    const [status, answer] = await command(op, args);
    if (status !== 200) throw new Error(answer.error);
    return answer.result;
  };
  const ok = (home) => v.db.prepare('select people_ok from homes where id = ?').get(home)?.people_ok;
  const count = (table) => v.db.prepare(`select count(*) as n from ${table}`).get().n;
  return Object.assign(s, { v, call, as, pair, start, verify, command, run, ok, count, close });
}

test('a fresh database starts with the column and no Home marked', async (t) => {
  const s = await serve(t);
  assert.ok(s.v.db.prepare('pragma table_info(homes)').all().some((c) => c.name === 'people_ok' && c.type.toLowerCase() === 'integer'));
  assert.deepEqual(await s.run('homes people'), { homes: [] });
  const made = await s.pair('FRESH');
  assert.equal(s.ok(made.homeId), null, 'a new Home is not marked');
  assert.ok(!('people' in made), 'and its answer has no people key');
  assert.deepEqual((await s.call('GET', `/v1/homes/${made.homeId}`, { auth: made.phone })).body, { kind: null, expires_at: null, ended: false });
});

test('an upgraded database marks exactly the Homes with People on, with an owner or installed; a second start changes nothing', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-prepared-db-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const DB = path.join(dir, 'verifier.db');
  // test/fixtures/pre-plus.sql: a database the verifier made before this column (three Homes, People's tables empty).
  const old = new DatabaseSync(DB);
  old.exec(fs.readFileSync(path.join(here, 'fixtures', 'pre-plus.sql'), 'utf8'));
  const [on, installed, neither] = old.prepare('select id from homes order by id').all().map((h) => h.id);
  const both = 'aaaaaaaaaaaaaaaa';
  old.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(both, 'both', 1);
  for (const home of [on, both, 'ffffffffffffffff']) { // the last: a row left for a Home that is gone
    old.prepare('insert into people_svc (home, service_pub, service_priv, engine_pub, created) values (?, ?, ?, null, ?)').run(home, 'pub', Buffer.from('x'), 1);
  }
  for (const home of [installed, both]) old.prepare('insert into installed_homes (home, since, state, changed_at) values (?, 1, null, null)').run(home);
  // People was on once and a start over turned it off: the owner's row is all that is left. And a
  // Home with a member's row only (it never had an owner here): not marked.
  const owned = 'bbbbbbbbbbbbbbbb', memberOnly = 'cccccccccccccccc';
  old.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(owned, 'owned', 1);
  old.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(memberOnly, 'member-only', 1);
  old.prepare("insert into people_homes (person, home, role, name) values ('p-owner', ?, 'owner', null)").run(owned);
  old.prepare("insert into people_homes (person, home, role, name) values ('p-member', ?, 'member', null)").run(owned);
  old.prepare("insert into people_homes (person, home, role, name) values ('p-member', ?, 'member', null)").run(memberOnly);
  old.prepare("insert into people_homes (person, home, role, name) values ('p-owner', 'ffffffffffffffff', 'owner', null)").run(); // a Home that is gone
  assert.ok(!old.prepare('pragma table_info(homes)').all().some((c) => c.name === 'people_ok'));
  const before = old.prepare('select * from homes order by id').all().map((h) => ({ ...h }));
  old.close();

  const marks = (v) => Object.fromEntries(v.db.prepare('select id, people_ok from homes order by id').all().map((h) => [h.id, h.people_ok]));
  let v = createVerifier({ DB, VERIFY: 'fake' });
  assert.deepEqual(marks(v), { [on]: 1, [installed]: 1, [neither]: null, [both]: 1, [owned]: 1, [memberOnly]: null });
  assert.deepEqual(v.db.prepare('select * from homes order by id').all().map(({ people_ok: _, ...h }) => h), before, 'every other column as it was');
  assert.deepEqual((await v.ops['homes people']()).homes, [
    { home: on, people_ok: true, people_on: true, installed: false },
    { home: installed, people_ok: true, people_on: false, installed: true },
    { home: both, people_ok: true, people_on: true, installed: true },
    { home: owned, people_ok: true, people_on: false, installed: false },
  ].sort((a, b) => (a.home < b.home ? -1 : 1)));
  // By hand, between the starts: two marks cleared, People on for an unmarked Home (as during a rollback).
  v.db.prepare('update homes set people_ok = null where id in (?, ?)').run(on, owned);
  v.db.prepare('insert into people_svc (home, service_pub, service_priv, engine_pub, created) values (?, ?, ?, null, ?)').run(neither, 'pub', Buffer.from('x'), 1);
  await v.stop();

  v = createVerifier({ DB, VERIFY: 'fake' });
  assert.deepEqual(marks(v), { [on]: null, [installed]: 1, [neither]: null, [both]: 1, [owned]: null, [memberOnly]: null }, 'no backfill once the column is there');
  // All three show in the list, so the installer sees a Home with People on that is not marked,
  // and one whose owner is locked out (an owner, no mark, People off). A member's row lists nothing.
  assert.deepEqual((await v.ops['homes people']()).homes.filter((h) => !h.people_ok), [
    { home: on, people_ok: false, people_on: true, installed: false },
    { home: neither, people_ok: false, people_on: true, installed: false },
    { home: owned, people_ok: false, people_on: false, installed: false },
  ].sort((a, b) => (a.home < b.home ? -1 : 1)));
  await v.stop();
});

test('a Home marked by the backfill, not by hand: a new service key, and People on again after a start over', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-prepared-rekey-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const DB = path.join(dir, 'verifier.db');
  const keyFile = path.join(dir, 'people.key');
  fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  const env = { DB, PEOPLE_KEY_FILE: keyFile };

  // Before the column: People on for one Home (R); on, then off again by a start over, for another (S).
  let s = await serve(t, env);
  const r = await s.pair('REKEY'), so = await s.pair('STARTED-OVER');
  const R = r.homeId, S = so.homeId;
  offerPeople(s.v, R, S);
  const key = deviceKey();
  assert.equal((await s.start('owner@example.com', key, { home: R, auth: r.phone })).status, 200);
  const owner = await s.verify('owner@example.com', key);
  for (const [home, auth] of [[R, r.phone], [S, so.phone]]) {
    assert.equal((await s.as(owner, 'POST', '/v1/people/owner', { home }, auth)).status, 200);
    assert.equal((await s.as(owner, 'POST', '/v1/people/service', { home }, auth)).status, 200);
  }
  const over = await s.pair('STARTED-OVER', { start_over: true });
  assert.equal(over.homeId, S);
  assert.equal(s.v.svc.isOn(S), false, 'a start over turns People off');
  assert.deepEqual(s.v.people.membersOf(S).map((m) => m.role), ['owner'], 'and keeps the owner');
  await s.close();
  const old = new DatabaseSync(DB);
  old.exec('alter table homes drop column people_ok');
  old.close();

  s = await serve(t, env);
  assert.deepEqual([s.ok(R), s.ok(S)], [1, 1], 'People on marks R, the owner\'s row marks S');
  assert.deepEqual((await s.run('homes people')).homes, [
    { home: R, people_ok: true, people_on: true, installed: false },
    { home: S, people_ok: true, people_on: false, installed: false },
  ].sort((a, b) => (a.home < b.home ? -1 : 1)));
  // R: a new service key (People turned on again from the app) goes through.
  const before = s.v.db.prepare('select service_pub from people_svc where home = ?').get(R).service_pub;
  const again = await s.as(owner, 'POST', '/v1/people/service', { home: R }, r.phone);
  assert.equal(again.status, 200, JSON.stringify(again.body));
  assert.notEqual(again.body.servicePub, before);
  // S: the owner turns People on again, with the login the start over gave.
  assert.deepEqual(await s.as(owner, 'POST', '/v1/people/owner', { home: S }, so.phone), { status: 401, body: { error: 'not a phone of this home' } }, 'the old login is gone');
  assert.deepEqual(await s.as(owner, 'POST', '/v1/people/owner', { home: S }, over.phone), { status: 409, body: { error: 'owned' } }, 'theirs already, which the app goes on from');
  const back = await s.as(owner, 'POST', '/v1/people/service', { home: S }, over.phone);
  assert.equal(back.status, 200, JSON.stringify(back.body));
  assert.equal(s.v.svc.isOn(S), true);
});

test('turning People on for a Home that is not marked: 409 people_not_offered, nothing sent, nothing made', async (t) => {
  const s = await serve(t);
  const u = await s.pair('UNMARKED');
  const U = u.homeId;
  // Someone with an account already (invited somewhere once), in no Home: /owner's question.
  const guest = deviceKey();
  expectContact(s.v, { email: 'guest@example.com' });
  assert.deepEqual(await s.start('guest@example.com', guest), { status: 200, body: { ok: true } }, 'a sign-in without a Home is not touched');
  const person = await s.verify('guest@example.com', guest);

  await t.test('signin/start with the Home and its login: refused before a code is made, counted or sent', async () => {
    const before = [s.count('people'), s.count('people_codes'), s.count('people_signin_starts'), s.email.sent.length];
    const r = await s.start('new-owner@example.com', deviceKey(), { home: U, auth: u.phone });
    assert.deepEqual(r, { status: 409, body: { error: 'people_not_offered' } });
    // A known address is refused the same way: the Home decides, not the contact.
    assert.deepEqual(await s.start('guest@example.com', deviceKey(), { home: U, auth: u.phone }), r);
    assert.deepEqual([s.count('people'), s.count('people_codes'), s.count('people_signin_starts'), s.email.sent.length], before);
    assert.equal(s.email.lastCode('new-owner@example.com'), null);
    assert.equal(s.v.db.prepare('select count(*) as n from people_signin_starts where key = ?').get(`hub-start:${U}`).n, 0, 'not even the Home\'s own count');
  });

  await t.test('only a valid login is told: a wrong one, or none, gets the answer every stranger gets', async () => {
    const sent = s.email.sent.length;
    const wrong = await s.start('stranger1@example.com', deviceKey(), { home: U, auth: { ...u.phone, password: 'wrong' } });
    assert.deepEqual(wrong, { status: 200, body: { ok: true } });
    assert.deepEqual(await s.start('stranger2@example.com', deviceKey(), { home: U }), { status: 200, body: { ok: true } });
    assert.equal(s.email.sent.length, sent, 'and is sent nothing');
  });

  await t.test('a sign-in without a Home works on the same server', async () => {
    const key = deviceKey();
    expectContact(s.v, { email: 'invited@example.com' });
    assert.deepEqual(await s.start('invited@example.com', key), { status: 200, body: { ok: true } });
    assert.ok(s.email.lastCode('invited@example.com'));
    assert.match((await s.verify('invited@example.com', key)).phone, /^[0-9a-f]+$/);
  });

  await t.test('POST /v1/people/owner: after the signature and the login, before anyone owns it', async () => {
    assert.deepEqual(await s.as(person, 'POST', '/v1/people/owner', { home: U }), { status: 401, body: { error: 'not a phone of this home' } });
    assert.deepEqual(await s.as(person, 'POST', '/v1/people/owner', { home: U }, { ...u.phone, password: 'wrong' }), { status: 401, body: { error: 'not a phone of this home' } });
    assert.deepEqual(await s.as(person, 'POST', '/v1/people/owner', { home: U }, u.phone), { status: 409, body: { error: 'people_not_offered' } });
    assert.deepEqual(s.v.people.homesOf(person.person), []);
    assert.deepEqual(s.v.people.membersOf(U), []);
  });

  await t.test('an ended plan is still said first', async () => {
    const e = await s.pair('ENDED-PLAN');
    s.v.db.prepare("update homes set kind = 'plus', expires_at = ? where id = ?").run(s.clock - DAY, e.homeId);
    assert.deepEqual(await s.as(person, 'POST', '/v1/people/owner', { home: e.homeId }, e.phone), { status: 402, body: { error: 'plan_ended' } });
    // And an ended Home's login starts no owner's sign-in at all, as before: the stranger's answer.
    assert.deepEqual(await s.start('late@example.com', deviceKey(), { home: e.homeId, auth: e.phone }), { status: 200, body: { ok: true } });
    assert.equal(s.email.lastCode('late@example.com'), null);
  });

  await t.test('marked: the same three requests go through', async () => {
    assert.deepEqual(await s.run('homes people', { home: U, people: 'on' }), { home: U, people_ok: true, people_on: false, installed: false });
    const key = deviceKey();
    assert.deepEqual(await s.start('new-owner@example.com', key, { home: U, auth: u.phone }), { status: 200, body: { ok: true } });
    assert.ok(s.email.lastCode('new-owner@example.com'), 'the code is sent');
    const owner = await s.verify('new-owner@example.com', key);
    assert.deepEqual(await s.as(owner, 'POST', '/v1/people/owner', { home: U }, u.phone), { status: 200, body: { home: U, role: 'owner' } });
    const made = await s.as(owner, 'POST', '/v1/people/service', { home: U }, u.phone);
    assert.equal(made.status, 200, JSON.stringify(made.body));
    assert.match(made.body.servicePub, /^[A-Za-z0-9_-]{43}$/);
    assert.deepEqual((await s.run('homes people')).homes, [{ home: U, people_ok: true, people_on: true, installed: false }]);
    s.owner = owner;
  });

  await t.test('the mark cleared by hand on a Home with People on: it runs until its owner turns it off', async () => {
    const { owner } = s;
    // A member invited while the Home was marked.
    assert.equal((await s.as(owner, 'POST', '/v1/people/invites', { home: U, name: 'Guest', email: 'member@example.com' })).status, 200);
    const mKey = deviceKey();
    assert.equal((await s.start('member@example.com', mKey)).status, 200);
    const member = await s.verify('member@example.com', mKey);
    const asked = async () => [
      await s.as(member, 'GET', '/v1/people/home'),
      await s.as(member, 'POST', '/v1/people/press', { home: U, gate: 'gate-1', id: crypto.randomBytes(6).toString('hex') }),
      await s.as(owner, 'GET', `/v1/people/members?home=${U}`),
    ];
    const marked = await asked();
    assert.deepEqual(marked[0].body.homes.map((h) => [h.home, h.role]), [[U, 'member']]);
    assert.equal(marked[1].status, 200);

    assert.deepEqual(await s.run('homes people', { home: U, people: 'off' }), { home: U, people_ok: false, people_on: true, installed: false });
    assert.deepEqual((await s.run('homes people')).homes, [{ home: U, people_ok: false, people_on: true, installed: false }], 'still listed: People is on');
    assert.ok(!('people' in (await s.call('GET', `/v1/homes/${U}`, { auth: u.phone })).body));

    // Every invited person's route, and the owner's own routes for a Home that is on, answer as before.
    s.clock += 60000; // past the wait between two presses of one gate
    assert.deepEqual(await asked(), marked);
    assert.equal((await s.as(owner, 'POST', '/v1/people/invites', { home: U, name: 'Next', email: 'next@example.com' })).status, 200, 'a new invite');
    const nKey = deviceKey();
    assert.equal((await s.start('next@example.com', nKey)).status, 200, 'and its invited sign-in');
    const next = await s.verify('next@example.com', nKey);
    assert.deepEqual((await s.as(next, 'GET', '/v1/people/home')).body.homes.map((h) => [h.home, h.role]), [[U, 'member']], 'who joins');
    const engine = await s.as(owner, 'POST', '/v1/people/engine', { home: U, enginePub: deviceKey().publicKey }, u.phone);
    assert.deepEqual(engine, { status: 200, body: { home: U } }, 'the Engine\'s key is still taken');
    assert.equal(s.v.svc.isOn(U), true);

    // Only a new turn-on asks: a new service key, and an owner's sign-in with the Home.
    assert.deepEqual(await s.as(owner, 'POST', '/v1/people/service', { home: U }, u.phone), { status: 409, body: { error: 'people_not_offered' } });
    assert.equal(s.v.svc.isOn(U), true, 'the refusal dropped no key');
    assert.deepEqual(await s.start('new-owner@example.com', deviceKey(), { home: U, auth: u.phone }), { status: 409, body: { error: 'people_not_offered' } });
    // Turning off is never refused.
    assert.deepEqual(await s.as(owner, 'DELETE', '/v1/people/service', { home: U }, u.phone), { status: 200, body: { deleted: true } });
    assert.equal(s.v.svc.isOn(U), false);
    assert.deepEqual((await s.run('homes people')).homes, [{ home: U, people_ok: false, people_on: false, installed: false }],
      'neither marked nor on, with an owner: still listed, so a Home that is locked out is seen');
    assert.deepEqual(await s.as(owner, 'POST', '/v1/people/service', { home: U }, u.phone), { status: 409, body: { error: 'people_not_offered' } }, 'and not back on');
  });

  await t.test('a start over on a marked Home with People on: People goes off, the mark stays, and it is turned on again', async () => {
    const { owner } = s;
    await s.run('homes people', { home: U, people: 'on' });
    assert.equal((await s.as(owner, 'POST', '/v1/people/service', { home: U }, u.phone)).status, 200);
    assert.equal(s.v.svc.isOn(U), true);
    const over = await s.pair('UNMARKED', { start_over: true });
    assert.deepEqual([over.homeId, over.people], [U, true]);
    assert.equal(s.v.svc.isOn(U), false, 'People is off');
    assert.equal(s.ok(U), 1);
    assert.deepEqual((await s.run('homes people')).homes, [{ home: U, people_ok: true, people_on: false, installed: false }]);
    // The steps again, with the new login: the sign-in with the Home, the claim (theirs already), the key.
    assert.deepEqual(await s.start('new-owner@example.com', owner.key, { home: U, auth: u.phone }), { status: 200, body: { ok: true } }, 'the old login: the stranger\'s answer');
    assert.deepEqual(await s.start('new-owner@example.com', owner.key, { home: U, auth: over.phone }), { status: 200, body: { ok: true } });
    assert.deepEqual(await s.as(owner, 'POST', '/v1/people/owner', { home: U }, over.phone), { status: 409, body: { error: 'owned' } });
    const made = await s.as(owner, 'POST', '/v1/people/service', { home: U }, over.phone);
    assert.equal(made.status, 200, JSON.stringify(made.body));
    assert.equal(s.v.svc.isOn(U), true);
    // With the mark cleared first, the same start over ends People for good (until it is marked).
    await s.run('homes people', { home: U, people: 'off' });
    const last = await s.pair('UNMARKED', { start_over: true });
    assert.ok(!('people' in last));
    assert.deepEqual(await s.as(owner, 'POST', '/v1/people/service', { home: U }, last.phone), { status: 409, body: { error: 'people_not_offered' } });
    assert.deepEqual((await s.run('homes people')).homes, [{ home: U, people_ok: false, people_on: false, installed: false }]);
  });
});

test('homes install marks, uninstall keeps; homes people on, off and the list', async (t) => {
  const s = await serve(t);
  const [A, B, C] = [(await s.pair('A')).homeId, (await s.pair('B')).homeId, (await s.pair('C')).homeId];
  const audits = () => s.v.db.prepare('select op, args, outcome from people_audit order by id').all().map((a) => [a.op, JSON.parse(a.args), a.outcome]);

  await t.test('install marks the Home, also one installed before; uninstall leaves the mark', async () => {
    assert.deepEqual(await s.run('homes install', { home: A }), { home: A, outcome: 'installed' });
    assert.equal(s.ok(A), 1);
    // B was installed by the verifier before this change, and missed by the backfill (a rollback): no mark yet.
    s.v.db.prepare('insert into installed_homes (home, since, state, changed_at) values (?, ?, null, null)').run(B, s.clock);
    s.v.presence.reload();
    assert.equal(s.ok(B), null);
    assert.deepEqual(await s.run('homes install', { home: B }), { home: B, outcome: 'already installed' });
    assert.equal(s.ok(B), 1);
    assert.deepEqual(await s.run('homes uninstall', { home: A }), { home: A, outcome: 'uninstalled' });
    assert.equal(s.ok(A), 1, 'a Home marked once keeps the mark');
    // homes status: the installed Homes only, each with the mark as a boolean.
    assert.deepEqual((await s.run('homes status')).homes, [{ home: B, state: null, changed_at: null, people: true }]);
    s.v.db.prepare('update homes set people_ok = 0 where id = ?').run(B);
    assert.deepEqual((await s.run('homes status')).homes, [{ home: B, state: null, changed_at: null, people: false }], 'anything but 1 is not marked');
    s.v.db.prepare('update homes set people_ok = 1 where id = ?').run(B);
  });

  await t.test('homes people <id> on|off, and the list: booleans', async () => {
    assert.deepEqual(await s.run('homes people', { home: C, people: 'on' }), { home: C, people_ok: true, people_on: false, installed: false });
    assert.equal(s.ok(C), 1);
    assert.deepEqual(await s.run('homes people', { home: C, people: 'on' }), { home: C, people_ok: true, people_on: false, installed: false }, 'again: the same');
    const want = [
      { home: A, people_ok: true, people_on: false, installed: false },
      { home: B, people_ok: true, people_on: false, installed: true },
      { home: C, people_ok: true, people_on: false, installed: false },
    ].sort((x, y) => (x.home < y.home ? -1 : 1));
    assert.deepEqual(await s.run('homes people'), { homes: want });
    assert.deepEqual(await s.run('homes people', { home: C, people: 'off' }), { home: C, people_ok: false, people_on: false, installed: false });
    assert.equal(s.ok(C), null);
    assert.deepEqual((await s.run('homes people')).homes, want.filter((h) => h.home !== C));
    // Off for an installed Home: still in `homes status` (the monitor's list), not marked.
    await s.run('homes people', { home: B, people: 'off' });
    assert.deepEqual((await s.run('homes status')).homes, [{ home: B, state: null, changed_at: null, people: false }]);
    await s.run('homes people', { home: B, people: 'on' });
  });

  await t.test('an unknown or deleted Home, a bad id and anything but on or off are refused', async () => {
    const gone = '00000000000000dd';
    s.v.db.prepare('insert into tombstones (home, deleted_at) values (?, ?)').run(gone, s.clock);
    await assert.rejects(s.run('homes people', { home: '00000000000000aa', people: 'on' }), /no such Home/);
    await assert.rejects(s.run('homes people', { home: gone, people: 'on' }), /that Home was deleted/);
    await assert.rejects(s.run('homes people', { home: gone, people: 'off' }), /that Home was deleted/);
    await assert.rejects(s.run('homes people', { home: 'nope', people: 'on' }), /16 hex characters/);
    await assert.rejects(s.run('homes people', { home: '', people: 'on' }), /16 hex characters/, 'an empty id is not the list');
    await assert.rejects(s.run('homes people', { home: C, people: 'maybe' }), /on or off/);
    await assert.rejects(s.run('homes people', { home: C }), /on or off/);
    assert.equal(s.ok(C), null, 'nothing changed');
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, 3, 'and no row made');
  });

  await t.test('on and off are audit rows, a refused one too; the list is not', async () => {
    const rows = audits().filter(([op]) => op === 'homes people');
    assert.ok(rows.every(([, args]) => typeof args.home === 'string'), 'no row for a list');
    assert.deepEqual(rows[0], ['homes people', { home: C, people: 'on' }, 'ok']);
    assert.ok(rows.some(([, args, outcome]) => args.home === '00000000000000aa' && outcome === 'error: no such Home'));
    assert.ok(rows.some(([, args, outcome]) => args.home === '' && /16 hex/.test(outcome)));
    const before = audits().length;
    for (let i = 0; i < 3; i++) assert.equal((await s.command('homes people'))[0], 200);
    assert.equal(audits().length, before);
  });

  await t.test('marking waits for the Home\'s lock, like install', async () => {
    const order = [];
    const held = s.v.withLock(C, async () => { await new Promise((r) => setTimeout(r, 50)); order.push('held'); });
    const marked = s.run('homes people', { home: C, people: 'on' }).then(() => order.push('marked'));
    await Promise.all([held, marked]);
    assert.deepEqual(order, ['held', 'marked']);
  });
});

test('a Home\'s status carries people: true only when it is marked: every answer with kind and expires_at', async (t) => {
  const s = await serve(t);
  const redeem = (code, nonce = crypto.randomBytes(12).toString('base64url')) =>
    s.call('POST', '/v1/homes', { body: { store: 'founder', purchaseToken: code, redeem_nonce: nonce } });
  const status = async (home, auth) => (await s.call('GET', `/v1/homes/${home}`, { auth })).body;

  await t.test('a purchase Home: POST /v1/homes and GET', async () => {
    const p = await s.pair('STATUS');
    assert.deepEqual(Object.keys(p).sort(), ['expires_at', 'homeId', 'hub', 'kind', 'phone']);
    assert.deepEqual(await status(p.homeId, p.phone), { kind: null, expires_at: null, ended: false });
    offerPeople(s.v, p.homeId);
    assert.deepEqual(await status(p.homeId, p.phone), { kind: null, expires_at: null, ended: false, people: true });
    const again = await s.pair('STATUS'); // the same purchase pairs the same Home
    assert.equal(again.homeId, p.homeId);
    assert.deepEqual([again.kind, again.expires_at, again.people], [null, null, true]);
    s.v.db.prepare('update homes set people_ok = 0 where id = ?').run(p.homeId);
    assert.deepEqual(await status(p.homeId, p.phone), { kind: null, expires_at: null, ended: false }, 'only 1 is a mark');
  });

  await t.test('a founder\'s code, the same answer asked again, a reissued pass, and the upgrade', async () => {
    const [code] = (await s.run('passes new', { count: 1, days: 30 })).codes;
    const nonce = crypto.randomBytes(12).toString('base64url');
    const first = await redeem(code, nonce);
    assert.equal(first.status, 200, JSON.stringify(first.body));
    const F = first.body.homeId;
    assert.deepEqual(Object.keys(first.body).sort(), ['expires_at', 'homeId', 'hub', 'kind', 'phone'], 'the fields it had, no people');
    assert.deepEqual([first.body.kind, first.body.expires_at], ['founder', s.clock + 30 * DAY]);
    await s.run('homes people', { home: F, people: 'on' });
    // The lost answer asked for again (the same nonce): the Home's status as it is now.
    const retry = await redeem(code, nonce);
    assert.deepEqual([retry.status, retry.body.homeId, retry.body.kind, retry.body.expires_at, retry.body.people], [200, F, 'founder', s.clock + 30 * DAY, true]);
    assert.ok(retry.body.hub.password && retry.body.phone.password, 'with its logins, as before');
    // A reissued pass joins the same Home.
    const again = await redeem((await s.run('passes reissue', { home: F })).code);
    assert.deepEqual([again.status, again.body.homeId, again.body.kind, again.body.expires_at, again.body.people], [200, F, 'founder', s.clock + 30 * DAY, true]);
    assert.deepEqual(await status(F, again.body.phone), { kind: 'founder', expires_at: s.clock + 30 * DAY, ended: false, people: true });
    // /upgrade (and /plan) answer statusOf too.
    assert.deepEqual(await s.call('POST', `/v1/homes/${F}/upgrade`, { auth: again.body.phone, body: { store: 'play', purchaseToken: 'test-pro-UPGRADE' } }),
      { status: 200, body: { kind: null, expires_at: null, people: true } });
    assert.equal(s.ok(F), 1, 'the mark stays through the upgrade');
  });
});
