// ZigGate people: notices to people's phones (notices.mjs) through the fake
// push service (fakepush.mjs), which decrypts each as the phone would. No
// broker: the verifier's routes are served here without start(); the Engine
// (svc) and the press path are stubbed. The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { expectContact } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeEmail, fakeSms } from '../signin.mjs';
import { pushEndpoint, NOTICES_PER_DAY } from '../notices.mjs';
import { phoneKeys, fakePushService } from './fakepush.mjs';

const DAY = 86400000;
// What each kind may carry: never a gate's state or a phone number.
const FIELDS = {
  phone_waiting: ['at', 'home', 'kind', 'model', 'name', 'v'],
  invite_accepted: ['at', 'home', 'kind', 'name', 'v'],
  link_used: ['at', 'gate', 'home', 'kind', 'label', 'result', 'v'],
  move_pending: ['at', 'effective', 'home', 'kind', 'move', 'v'],
};

test('pushEndpoint: https on a known push service only', () => {
  assert.ok(pushEndpoint('https://fcm.googleapis.com/fcm/send/abc'));
  assert.ok(pushEndpoint('https://updates.push.services.mozilla.com/wpush/v2/abc'));
  for (const bad of ['http://fcm.googleapis.com/fcm/send/abc', 'https://fcm.googleapis.com:8443/fcm/send/abc',
    'https://evil.example/fcm/send/abc', 'https://fcm.googleapis.com.evil.example/x', 'https://user:pw@fcm.googleapis.com/x',
    'https://127.0.0.1/x', 'https://ntfy.sh/topic', 'fcm.googleapis.com/x', `https://fcm.googleapis.com/${'a'.repeat(1024)}`, 7, null]) {
    assert.equal(pushEndpoint(bad), null, String(bad).slice(0, 80));
  }
});

/** A verifier on 127.0.0.1 with [env], its routes served without start(). */
async function serve(env, hooks) {
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms', ...env }, hooks);
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  return { v, base, stop: async () => { await new Promise((r) => server.close(r)); await v.stop(); } };
}

test('ZigGate people: notices to people\'s phones', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-notices-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const vapidFile = path.join(dir, 'vapid.json');
  fs.writeFileSync(vapidFile, JSON.stringify(crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey.export({ format: 'jwk' })), { mode: 0o600 });

  let clock = Date.UTC(2026, 11, 4, 12);
  const sms = fakeSms(), email = fakeEmail();
  const logged = [];
  const keys = new Map(); // subscription path -> the phone's push keys
  const service = await fakePushService((p) => keys.get(p));
  let hold = null;
  t.after(service.close);
  const { v, base, stop } = await serve({ PEOPLE_VAPID_FILE: vapidFile }, {
    // [hold], when set, keeps every push from leaving until it settles.
    now: () => clock, sms, email, log: (...a) => logged.push(a.join(' ')), pushFetch: async (u, i) => { await hold; return service.fetch(u, i); },
    control: async (commands) => commands.map((c) => ({ command: c.command })),
  });
  t.after(stop);
  const people = v.people;
  v.svc.isOn = () => true;
  v.svc.ping = async () => ({ hub: 'hub', gates: [] });
  v.svc.notice = async () => {};

  let ips = 0;
  const call = async (method, p, { body, headers = {} } = {}) => {
    const res = await fetch(base + p, {
      method, headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `198.51.100.${++ips % 250}`, ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  /** A request signed by [who] ({phone, key}). */
  const as = (who, method, p, json) => {
    const raw = json === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(json));
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, p, time, nonce, raw)), who.key.privateKey).toString('base64url');
    return call(method, p, { body: json, headers: { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig } });
  };
  /** Signs [number] in by SMS on a new device, or on [device] ({publicKey, privateKey}) again: {person, phone, key, pending}. */
  const signIn = async (number, model = 'Pixel 9', device = crypto.generateKeyPairSync('ed25519')) => {
    v.db.prepare('delete from people_signin_starts').run();
    const { publicKey, privateKey } = device;
    const devicePub = publicKey.export({ format: 'jwk' }).x;
    expectContact(v, { number });
    assert.equal((await call('POST', '/v1/people/signin/start', { body: { number, devicePub, model, notice: NOTICE.version } })).status, 200);
    const r = await call('POST', '/v1/people/signin/verify', { body: { number, code: sms.lastCode(number), devicePub } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key: { privateKey } };
  };
  /** Registers [who]'s subscription ([suffix] /404, /410 or /503 for one the service answers so). */
  const register = async (who, suffix = '') => {
    const push = phoneKeys();
    keys.set(`/fcm/send/${who.phone}${suffix}`, push);
    const r = await as(who, 'POST', '/v1/people/push', { endpoint: `https://fcm.googleapis.com/fcm/send/${who.phone}${suffix}`, p256dh: push.p256dh, auth: push.auth });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return who;
  };
  let homes = 0;
  /** A new Home owned by [who]. */
  const ownedHome = (who) => {
    const home = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, `t${++homes}`, clock);
    assert.equal(people.claimOwner(who.person, home), 'ok');
    return home;
  };
  /** The pushes since [from], as {phone, payload}, each checked: decrypted, VAPID for FCM, only its kind's fields. */
  const pushed = async (from) => {
    await v.notices.idle();
    return service.got.slice(from).map((g) => {
      assert.equal(g.error, undefined, g.error);
      assert.equal(g.vapid.aud, 'https://fcm.googleapis.com');
      assert.deepEqual(Object.keys(g.payload).sort(), FIELDS[g.payload.kind], g.payload.kind);
      assert.equal(g.payload.v, 1);
      assert.doesNotMatch(JSON.stringify(g.payload), /\+972|"0?5\d{8}"|may_be_open|busy|late/, 'no phone number or gate state');
      return { phone: /\/fcm\/send\/([0-9a-f]{16})/.exec(g.url)[1], payload: g.payload };
    });
  };

  await t.test('registration: one subscription per phone, on known push services only', async () => {
    const a = await signIn('+972501000001');
    const push = phoneKeys();
    const body = (endpoint, k = push) => ({ endpoint, p256dh: k.p256dh, auth: k.auth });
    assert.deepEqual(await call('POST', '/v1/people/push', { body: body('https://fcm.googleapis.com/fcm/send/x') }), { status: 401, body: { error: 'headers' } }, 'unsigned');
    for (const endpoint of ['http://fcm.googleapis.com/fcm/send/x', 'https://evil.example/x', 'https://fcm.googleapis.com.evil.example/x', 'https://127.0.0.1:8787/x']) {
      assert.deepEqual(await as(a, 'POST', '/v1/people/push', body(endpoint)), { status: 400, body: { error: 'endpoint' } }, endpoint);
    }
    assert.deepEqual(await as(a, 'POST', '/v1/people/push', { endpoint: 'https://fcm.googleapis.com/fcm/send/x', p256dh: 'AAAA', auth: push.auth }),
      { status: 400, body: { error: 'keys' } });
    assert.deepEqual(await as(a, 'POST', '/v1/people/push', { endpoint: 'https://fcm.googleapis.com/fcm/send/x', p256dh: push.p256dh, auth: 'short' }),
      { status: 400, body: { error: 'keys' } });
    assert.equal(v.notices.subscription(a.phone), null);

    assert.deepEqual(await as(a, 'POST', '/v1/people/push', body('https://fcm.googleapis.com/fcm/send/one')), { status: 200, body: { registered: true } });
    assert.deepEqual(await as(a, 'POST', '/v1/people/push', body('https://updates.push.services.mozilla.com/wpush/v2/two', phoneKeys())), { status: 200, body: { registered: true } });
    assert.equal(v.db.prepare('select count(*) as n from people_push where phone = ?').get(a.phone).n, 1, 'one per phone: the last');
    assert.equal(v.notices.subscription(a.phone).endpoint, 'https://updates.push.services.mozilla.com/wpush/v2/two');
    assert.deepEqual(await as(a, 'DELETE', '/v1/people/push'), { status: 200, body: { deleted: true } });
    assert.deepEqual(await as(a, 'DELETE', '/v1/people/push'), { status: 200, body: { deleted: false } });

    // A pending phone registers too.
    const second = await signIn('+972501000001', 'Galaxy');
    assert.equal(second.pending, true);
    await register(second);
    assert.ok(v.notices.subscription(second.phone));

    const key = await call('GET', '/v1/people/push/key');
    assert.equal(key.status, 200);
    assert.match(key.body.publicKey, /^B[A-Za-z0-9_-]{86}$/);
  });

  await t.test('revoking or deleting a phone removes its subscription', async () => {
    const a1 = await register(await signIn('+972501000101'));
    const a2 = await register(await signIn('+972501000101'));
    people.revokePhone(a1.phone);
    assert.equal(v.notices.subscription(a1.phone), null, 'the revoked phone\'s');
    assert.ok(v.notices.subscription(a2.phone), 'the other phone\'s kept');
    people.revokePerson(a2.person);
    assert.equal(v.notices.subscription(a2.phone), null, 'a revoked person\'s');

    const b = await register(await signIn('+972501000102'));
    assert.equal((await as(b, 'DELETE', '/v1/people/me')).status, 200);
    assert.equal(v.db.prepare('select count(*) as n from people_push where phone = ?').get(b.phone).n, 0, 'a deleted person\'s');
  });

  await t.test('signing out removes the phone\'s subscription; a phone without a live session is sent nothing', async () => {
    const out = await register(await signIn('+972501000108'));
    assert.deepEqual((await as(out, 'POST', '/v1/people/signout')).body, { signed_out: true });
    assert.equal(v.notices.subscription(out.phone), null, 'gone with the sign-out');

    // An owner whose session ended without a sign-out (expired, or revoked by sign-in elsewhere): kept, not sent to.
    const owner = await register(await signIn('+972501000109'));
    const home = ownedHome(owner);
    const live = await register(await signIn('+972501000109'));
    people.approvePhone(live.phone, home);
    v.db.prepare('update people_sessions set revoked_at = ? where phone = ?').run(clock, owner.phone);
    await v.notices.idle(); // the second phone's phone_waiting, sent while the first was signed in
    const from = service.got.length;
    people.addToHome((await signIn('+972501000110')).person, home, 'member', 'Avi');
    v.notices.inviteAccepted(owner.person, home, 'Avi');
    const got = await pushed(from);
    assert.deepEqual(got.map((g) => [g.phone === live.phone ? 'live' : g.phone === owner.phone ? 'owner' : g.phone, g.payload.kind]), [['live', 'invite_accepted']], 'only the phone signed in now');
    assert.ok(v.notices.subscription(owner.phone), 'the subscription kept for its next sign-in');
  });

  await t.test('phone_waiting: to the Home\'s owner\'s phones only', async () => {
    const owner = await register(await signIn('+972501000201'));
    await register(await signIn('+972501000201')); // the owner's own later phone: not approved anywhere
    const elsewhere = await register(await signIn('+972501000201')); // approved for the owner's other Home only
    const home = ownedHome(owner);
    people.approvePhone(elsewhere.phone, ownedHome(owner));
    const other = await register(await signIn('+972501000202'));
    ownedHome(other); // another Home's owner
    const member = await register(await signIn('+972501000203'));
    people.addToHome(member.person, home, 'member', 'Mom');
    people.approvePhone(member.phone, home);

    const from = service.got.length;
    const device = crypto.generateKeyPairSync('ed25519');
    const next = await register(await signIn('+972501000203', 'Galaxy S24', device));
    assert.equal(next.pending, true);
    const got = await pushed(from);
    assert.deepEqual(got.map((g) => g.phone), [owner.phone], 'the owner\'s approved phone: not another Home\'s, not the member\'s, not a pending one');
    assert.equal(got[0].payload.kind, 'phone_waiting');
    assert.equal(got[0].payload.home, home);
    assert.equal(got[0].payload.name, 'Mom', 'the owner\'s name for them');
    assert.equal(got[0].payload.model, 'Galaxy S24');
    assert.equal(got[0].payload.at, clock);

    // Signing in again on a phone already waiting tells nobody again.
    const before = service.got.length;
    const again = await signIn('+972501000203', 'Galaxy S24', device);
    assert.equal(again.phone, next.phone);
    assert.equal(again.pending, true);
    assert.deepEqual(await pushed(before), []);
  });

  await t.test('invite_accepted: to the inviting owner; a pending phone that accepts also waits', async () => {
    const owner = await register(await signIn('+972501000301'));
    const home = ownedHome(owner);
    await register(await signIn('+972501000302')); // in no Home: told nothing
    const invite = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Avi', number: '+972501000303' });
    assert.equal(invite.status, 200, JSON.stringify(invite.body));
    const token = /\/i\/([A-Za-z0-9_-]{22})$/.exec(sms.sent.at(-1).text)[1];
    const avi = await register(await signIn('+972501000303'));
    const from = service.got.length;
    assert.equal((await as(avi, 'POST', '/v1/people/invites/accept', { token })).status, 200);
    const got = await pushed(from);
    assert.deepEqual(got.map((g) => [g.phone, g.payload.kind, g.payload.name]), [[owner.phone, 'invite_accepted', 'Avi']],
      'his first phone is approved: nothing waits');

    // A second invite, accepted by a phone left pending (a later phone of someone already signed in).
    await signIn('+972501000304');
    const dana = await register(await signIn('+972501000304', 'iPad'));
    assert.equal(dana.pending, true);
    assert.equal((await as(owner, 'POST', '/v1/people/invites', { home, name: 'Dana', number: '+972501000304' })).status, 200);
    const token2 = /\/i\/([A-Za-z0-9_-]{22})$/.exec(sms.sent.at(-1).text)[1];
    const from2 = service.got.length;
    assert.equal((await as(dana, 'POST', '/v1/people/invites/accept', { token: token2 })).status, 200);
    const got2 = await pushed(from2);
    assert.deepEqual(got2.map((g) => [g.phone, g.payload.kind, g.payload.name]).sort(),
      [[owner.phone, 'invite_accepted', 'Dana'], [owner.phone, 'phone_waiting', 'Dana']].sort());
    assert.equal(got2.find((g) => g.payload.kind === 'phone_waiting').payload.model, 'iPad');
  });

  await t.test('link_used: to the link\'s creator, once a minute per link at most, no gate state', async () => {
    const owner = await register(await signIn('+972501000401'));
    const elsewhere = await register(await signIn('+972501000401')); // approved for the creator's other Home only
    const home = ownedHome(owner);
    people.approvePhone(elsewhere.phone, ownedHome(owner));
    const member = await register(await signIn('+972501000402'));
    people.addToHome(member.person, home, 'member', 'Mom');
    v.svc.lastPong = () => ({ at: clock, gates: [{ key: 'g1', name: 'Front gate', people: true }] });
    let answer = { ok: true };
    v.press.lastAt = () => null;
    v.press.pressAs = async () => answer;
    const made = await as(owner, 'POST', '/v1/people/links', { home, gate: 'g1', label: 'Courier', days: 1, presses: 10 });
    assert.equal(made.status, 200, JSON.stringify(made.body));
    const pagePath = new URL(made.body.url).pathname;
    const press = async () => {
      const ip = `203.0.113.${++ips % 250}`;
      const html = await (await fetch(base + pagePath, { headers: { 'X-Forwarded-For': ip } })).text();
      const nonce = /name="nonce" value="([^"]+)"/.exec(html)[1];
      const r = await fetch(`${base}${pagePath}/press`, {
        method: 'POST', headers: { 'X-Forwarded-For': ip, 'Content-Type': 'application/x-www-form-urlencoded' }, body: `nonce=${nonce}`,
      });
      assert.equal(r.status, 200);
    };

    let from = service.got.length;
    await press();
    let got = await pushed(from);
    assert.deepEqual(got.map((g) => g.phone), [owner.phone], 'the creator\'s phone for this Home only');
    assert.deepEqual({ ...got[0].payload, at: 0 }, { v: 1, kind: 'link_used', home, at: 0, label: 'Courier', gate: 'Front gate', result: 'ok' });

    from = service.got.length;
    clock += 30000;
    await press();
    assert.deepEqual(await pushed(from), [], 'within the minute: dropped');
    clock += 31000;
    answer = { why: 'may_be_open' };
    await press();
    got = await pushed(from);
    assert.equal(got.length, 1);
    assert.equal(got[0].payload.result, 'refused', 'the Engine\'s why (the gate\'s state) never goes out');
    clock += 61000;
    answer = { why: 'not_pressed' };
    await press();
    assert.equal((await pushed(from)).at(-1).payload.result, 'unconfirmed');

    // A creator who no longer owns the Home is told nothing.
    from = service.got.length;
    clock += 61000;
    v.db.prepare("update people_homes set role = 'member' where person = ? and home = ?").run(owner.person, home);
    v.notices.linkUsed(v.db.prepare('select * from people_links where home = ?').get(home), 'Front gate', 'ok');
    assert.deepEqual(await pushed(from), []);

    // The Home deleted while the hub was asked: the link is gone, nobody is told, and the page still answers.
    v.db.prepare("update people_homes set role = 'owner' where person = ? and home = ?").run(owner.person, home);
    clock += 61000;
    v.press.pressAs = async () => { v.links.dropHome(home); return { ok: true }; };
    const ip = `203.0.113.${++ips % 250}`;
    const html = await (await fetch(base + pagePath, { headers: { 'X-Forwarded-For': ip } })).text();
    const nonce = /name="nonce" value="([^"]+)"/.exec(html)[1];
    const r = await fetch(`${base}${pagePath}/press`, {
      method: 'POST', headers: { 'X-Forwarded-For': ip, 'Content-Type': 'application/x-www-form-urlencoded' }, body: `nonce=${nonce}`,
    });
    assert.notEqual(r.status, 500);
    assert.deepEqual(await pushed(from), []);
  });

  await t.test('move_pending: the current owner\'s phones and the new owner\'s', async () => {
    const owner = await register(await signIn('+972501000501'));
    const home = ownedHome(owner);
    const next = await register(await signIn('+972501000502'));
    ownedHome(await register(await signIn('+972501000503'))); // another Home's owner
    const from = service.got.length;
    const [status, answer] = await v.command({ op: 'people move-owner', args: { home, to: '+972501000502' }, by: 'installer' });
    assert.equal(status, 200, JSON.stringify(answer));
    const got = await pushed(from);
    assert.deepEqual(got.map((g) => g.phone).sort(), [owner.phone, next.phone].sort(), 'not a stranger\'s');
    for (const g of got) assert.deepEqual(g.payload, { v: 1, kind: 'move_pending', home, at: clock, move: 'owner', effective: answer.result.effective });

    // An owner-phone move: the owner's approved phones and the new phone.
    const owner2 = await register(await signIn('+972501000511'));
    const home2 = ownedHome(owner2);
    const lost = await register(await signIn('+972501000511'));
    const from2 = service.got.length;
    const [s2] = await v.command({ op: 'people owner-phone', args: { home: home2, phone: lost.phone }, by: 'installer' });
    assert.equal(s2, 200);
    const got2 = await pushed(from2);
    assert.deepEqual(got2.map((g) => g.phone).sort(), [owner2.phone, lost.phone].sort());
    for (const g of got2) assert.deepEqual(g.payload, { v: 1, kind: 'move_pending', home: home2, at: clock, move: 'phone', effective: g.payload.effective });
    assert.equal(typeof got2[0].payload.effective, 'number');
  });

  await t.test('move_pending: not for a move cancelled while the Engine was told', async () => {
    const owner = await register(await signIn('+972501000521'));
    const home = ownedHome(owner);
    const notice = v.svc.notice;
    v.svc.notice = async (h) => { v.db.prepare('update people_moves set finished_at = ? where home = ? and finished_at is null').run(clock, h); };
    try {
      const from = service.got.length;
      const [status] = await v.command({ op: 'people move-owner', args: { home, to: '+972501000522' }, by: 'installer' });
      assert.equal(status, 200);
      assert.deepEqual(await pushed(from), []);
    } finally { v.svc.notice = notice; }
  });

  await t.test('at most 30 a day per receiving phone', async () => {
    const owner = await register(await signIn('+972501000601'));
    const home = ownedHome(owner);
    const from = service.got.length;
    for (let i = 0; i < NOTICES_PER_DAY + 5; i++) v.notices.inviteAccepted(owner.person, home, `P${i}`);
    assert.equal((await pushed(from)).length, NOTICES_PER_DAY);
    assert.ok(logged.some((l) => /invite_accepted notice dropped/.test(l)));
    clock += DAY;
    const from2 = service.got.length;
    v.notices.inviteAccepted(owner.person, home, 'Next day');
    assert.equal((await pushed(from2)).length, 1, 'a day later');
  });

  await t.test('a 404 or 410 from the push service deletes that subscription', async () => {
    for (const code of ['404', '410']) {
      const owner = await register(await signIn(`+97250100070${code === '404' ? 1 : 2}`), `/${code}`);
      const home = ownedHome(owner);
      v.notices.inviteAccepted(owner.person, home, 'Avi');
      await v.notices.idle();
      assert.equal(v.notices.subscription(owner.phone), null, code);
    }
    // Registered anew while a push to the old one was answered 410: the new one is kept.
    const moved = await register(await signIn('+972501000704'), '/410');
    const movedHome = ownedHome(moved);
    let release;
    hold = new Promise((r) => { release = r; });
    v.notices.inviteAccepted(moved.person, movedHome, 'Avi');
    await register(moved);
    release();
    hold = null;
    await v.notices.idle();
    assert.equal(service.got.at(-1).url, `https://fcm.googleapis.com/fcm/send/${moved.phone}/410`);
    assert.equal(service.got.at(-1).error, undefined, 'the old one was read, and answered 410');
    assert.equal(v.notices.subscription(moved.phone).endpoint, `https://fcm.googleapis.com/fcm/send/${moved.phone}`);

    // The same endpoint registered anew with new keys meanwhile: kept too.
    const same = await register(await signIn('+972501000705'), '/410');
    const sameHome = ownedHome(same);
    hold = new Promise((r) => { release = r; });
    v.notices.inviteAccepted(same.person, sameHome, 'Avi');
    const fresh = phoneKeys(); // the service still reads the old keys: it answers the old push 410
    assert.equal((await as(same, 'POST', '/v1/people/push', { endpoint: `https://fcm.googleapis.com/fcm/send/${same.phone}/410`, p256dh: fresh.p256dh, auth: fresh.auth })).status, 200);
    release();
    hold = null;
    await v.notices.idle();
    assert.equal(service.got.at(-1).error, undefined);
    assert.equal(v.notices.subscription(same.phone)?.p256dh, fresh.p256dh);

    // Any other answer keeps it, and is logged.
    const kept = await register(await signIn('+972501000703'), '/503');
    v.notices.inviteAccepted(kept.person, ownedHome(kept), 'Avi');
    await v.notices.idle();
    assert.ok(v.notices.subscription(kept.phone));
    assert.ok(logged.some((l) => /answered 503 to a invite_accepted notice/.test(l)));
  });

  await t.test('a sign-in that joins: invite_accepted to each inviting owner once; a later phone waits once per Home no invite let it into', async () => {
    /** Signs [address] in by email on [device] (a new one unless given): {person, phone, key, pending, device}. */
    const signInEmail = async (address, model = 'iPhone', device = crypto.generateKeyPairSync('ed25519')) => {
      v.db.prepare('delete from people_signin_starts').run();
      const devicePub = device.publicKey.export({ format: 'jwk' }).x;
      expectContact(v, { email: address });
      assert.equal((await call('POST', '/v1/people/signin/start', { body: { email: address, devicePub, model, notice: NOTICE.version } })).status, 200);
      const r = await call('POST', '/v1/people/signin/verify', { body: { email: address, code: email.lastCode(address), devicePub } });
      assert.equal(r.status, 200, JSON.stringify(r.body));
      return { ...r.body, key: { privateKey: device.privateKey }, device };
    };
    /** An owner signed in by SMS, registered for pushes, with a Home of theirs: {o, home}. */
    const ownerOf = async (number) => {
      const o = await register(await signIn(number));
      return { o, home: ownedHome(o) };
    };
    const inviteTo = async (x, name, address) =>
      assert.equal((await as(x.o, 'POST', '/v1/people/invites', { home: x.home, name, email: address })).status, 200);
    const seen = async (from) => (await pushed(from)).map((g) => [g.phone, g.payload.kind, g.payload.name, g.payload.home]).sort();

    // A new person: one invite_accepted, and nothing waits (a first phone).
    const A = await ownerOf('+972501000801'), B = await ownerOf('+972501000802'), C = await ownerOf('+972501000803');
    await inviteTo(A, 'Avi', 'avi@example.com');
    let from = service.got.length;
    const avi = await register(await signInEmail('avi@example.com'));
    assert.equal(avi.pending, false);
    assert.deepEqual(await seen(from), [[A.o.phone, 'invite_accepted', 'Avi', A.home]]);
    // Its link afterwards: the same answer, and nobody is told again.
    const m = email.sent.filter((x) => x.to === 'avi@example.com' && x.text.includes('/i/')).at(-1);
    const token = /\/i\/([A-Za-z0-9_-]{22})(?![A-Za-z0-9_-])/.exec(m.text)[1];
    from = service.got.length;
    assert.equal((await as(avi, 'POST', '/v1/people/invites/accept', { token })).status, 200);
    assert.deepEqual(await pushed(from), []);

    // A later phone of someone in A, invited to B and C: A's owner hears from sign-in's own
    // loop, B's and C's from the join; one phone_waiting per Home, none twice.
    const tal = await signInEmail('tal@example.com', 'Pixel 9');
    people.addToHome(tal.person, A.home, 'member', 'Tal');
    await inviteTo(B, 'Tal', 'tal@example.com');
    await inviteTo(C, 'Tal', 'tal@example.com');
    from = service.got.length;
    const pad = await signInEmail('tal@example.com', 'iPad');
    assert.equal(pad.pending, false, 'let into B and C by their invites');
    assert.deepEqual(await seen(from), [
      [A.o.phone, 'phone_waiting', 'Tal', A.home],
      [B.o.phone, 'invite_accepted', 'Tal', B.home],
      [C.o.phone, 'invite_accepted', 'Tal', C.home],
    ].sort());

    // That phone signs out and in again with a new open invite: its owner hears once, and nothing waits.
    const D = await ownerOf('+972501000804');
    await inviteTo(D, 'Tal', 'tal@example.com');
    assert.equal((await as(pad, 'POST', '/v1/people/signout')).status, 200);
    from = service.got.length;
    const again = await signInEmail('tal@example.com', 'iPad', pad.device);
    assert.equal(again.phone, pad.phone);
    assert.deepEqual(await seen(from), [[D.o.phone, 'invite_accepted', 'Tal', D.home]]);

    // Someone with a number too: their address's invites let no phone in, so a later phone of
    // theirs in E, invited to F and G, waits in each, and each owner hears it once.
    const E = await ownerOf('+972501000805'), F = await ownerOf('+972501000806'), G = await ownerOf('+972501000807');
    people.createPerson({ email: 'noa@example.com', phoneNumber: '+972501000808' });
    const noa = await signInEmail('noa@example.com', 'Pixel 9');
    people.addToHome(noa.person, E.home, 'member', 'Noa');
    await inviteTo(F, 'Noa', 'noa@example.com');
    await inviteTo(G, 'Noa', 'noa@example.com');
    from = service.got.length;
    const noaPad = await signInEmail('noa@example.com', 'iPad');
    assert.equal(noaPad.pending, true);
    assert.deepEqual(await seen(from), [
      [E.o.phone, 'phone_waiting', 'Noa', E.home],
      [F.o.phone, 'invite_accepted', 'Noa', F.home],
      [F.o.phone, 'phone_waiting', 'Noa', F.home],
      [G.o.phone, 'invite_accepted', 'Noa', G.home],
      [G.o.phone, 'phone_waiting', 'Noa', G.home],
    ].sort());
  });
});

test('without PEOPLE_VAPID_FILE nothing is sent, said once', async (t) => {
  const sent = [];
  const logged = [];
  const { v, stop } = await serve({}, { log: (...a) => logged.push(a.join(' ')), pushFetch: async (u) => { sent.push(u); return new Response(null, { status: 201 }); } });
  t.after(stop);
  const person = v.people.createPerson({ phoneNumber: '+972501000801' });
  const { publicKey } = crypto.generateKeyPairSync('ed25519');
  const phone = v.people.addPhone(person.id, { publicKey: publicKey.export({ format: 'jwk' }).x, model: 'Pixel' });
  v.people.approvePhone(phone.id);
  v.people.createSession(phone.id);
  assert.equal(v.people.claimOwner(person.id, 'aaaaaaaaaaaaaaaa'), 'ok');
  const push = phoneKeys();
  v.db.prepare('insert into people_push (phone, endpoint, p256dh, auth, created) values (?, ?, ?, ?, ?)')
    .run(phone.id, 'https://fcm.googleapis.com/fcm/send/x', push.p256dh, push.auth, Date.now());
  v.notices.inviteAccepted(person.id, 'aaaaaaaaaaaaaaaa', 'Avi');
  v.notices.inviteAccepted(person.id, 'aaaaaaaaaaaaaaaa', 'Dana');
  await v.notices.idle();
  assert.deepEqual(sent, []);
  assert.equal(logged.filter((l) => /push is off/.test(l)).length, 1);
});
