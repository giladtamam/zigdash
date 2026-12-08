// ZigGate people: invites, members and phone approvals (invites.mjs) with the
// fake SMS provider. No broker and nothing sent anywhere: the verifier's
// public routes are served here without start(). The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { expectContact } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { cleanModel, signedText } from '../people.mjs';
import { INVITE_BASE, INVITE_EMAIL, INVITE_LINK, INVITE_TEXT, LOG_LINE, NOTICE, fakeEmail, fakeSms } from '../signin.mjs';
import { cleanName, maskNumber, senderName } from '../invites.mjs';

const HOUR = 3600000, DAY = 86400000;

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

/** A verifier on 127.0.0.1 with [env], and calls against it. */
async function serve(env, hooks) {
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms', ...env }, hooks);
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  let lastIp = 0;
  const call = async (method, path, { body, headers = {} } = {}) => {
    const res = await fetch(`http://127.0.0.1:${port}${path}`, {
      method, headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `198.51.100.${++lastIp % 250}`, ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  return { v, call, stop: async () => { await new Promise((r) => server.close(r)); await v.stop(); } };
}

test('ZigGate invites, members and approvals', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const { v, call, stop } = await serve({}, { now: () => clock, sms });
  t.after(stop);
  const people = v.people;

  /** A request signed by [who] ({phone, key}) in the verifier's clock, with any [headers] (a client address). */
  const as = (who, method, path, body, headers = {}) => {
    const raw = body === undefined ? '' : JSON.stringify(body);
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, path, time, nonce, Buffer.from(raw))), who.key.privateKey);
    return call(method, path, { body, headers: { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url'), ...headers } });
  };
  /** Signs [number] in on a new device by SMS, as the app does: {person, phone, key, pending}. */
  const signIn = async (number, model = 'Pixel 9') => {
    // Sign-in's own 3 codes an hour per number; these tests aren't about that limit.
    v.db.prepare('delete from people_signin_starts where key = ?').run(`number:${number}`);
    const key = deviceKey();
    expectContact(v, { number });
    const s = await call('POST', '/v1/people/signin/start', { body: { number, devicePub: key.publicKey, model, notice: NOTICE.version } });
    assert.equal(s.status, 200, JSON.stringify(s.body));
    const r = await call('POST', '/v1/people/signin/verify', { body: { number, code: sms.lastCode(number), devicePub: key.publicKey } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key };
  };
  let homes = 0;
  /** A new Home owned by a person signed in on [number], named [name]. */
  const ownedHome = async (number, name = 'Gilad') => {
    const home = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, `t${++homes}`, clock);
    const owner = people.personByNumber(number) ? null : await signIn(number);
    const id = owner?.person ?? people.personByNumber(number).id;
    if (name) v.db.prepare('update people set name = ? where id = ?').run(name, id);
    assert.equal(people.claimOwner(id, home), 'ok');
    return { home, owner };
  };
  /** The token from the last invite SMS to [number]. */
  const tokenTo = (number) => /\/i\/([A-Za-z0-9_-]{22})$/.exec(sms.sent.filter((s) => s.number === number && s.text.includes('/i/')).at(-1).text)[1];
  const membersOf = async (owner, home) => (await as(owner, 'GET', `/v1/people/members?home=${home}`)).body.members;

  const { home, owner } = await ownedHome('+972501000001');

  await t.test('invite: one SMS with the link, then sign-in with that number and accept makes a member', async () => {
    const number = '+972501000002';
    const sent = sms.sent.length;
    const r = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Mom', number: '050-100-0002' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.match(r.body.id, /^[0-9a-f]{16}$/);
    assert.equal(r.body.expires, clock + 48 * HOUR);
    assert.equal(sms.sent.length, sent + 1, 'one SMS');
    const token = tokenTo(number);
    assert.equal(sms.sent.at(-1).text, `Gilad invited you to open the gate with ZigDash: https://zigdash.app/i/${token}`);
    assert.equal(sms.sent.at(-1).text, INVITE_TEXT('Gilad', token));
    assert.ok(!JSON.stringify(v.db.prepare('select * from people_invites').all()).includes(token), 'only a hash of the token is kept');

    const listed = await as(owner, 'GET', `/v1/people/invites?home=${home}`);
    assert.deepEqual(listed.body, { invites: [{ id: r.body.id, name: 'Mom', contact_masked: '+97250*****02', expires: r.body.expires }] });

    const mom = await signIn(number);
    assert.equal(mom.pending, false, 'a first phone stays approved');
    const a = await as(mom, 'POST', '/v1/people/invites/accept', { token });
    assert.deepEqual(a, { status: 200, body: { home, role: 'member' } });
    assert.deepEqual(people.homesOf(mom.person).map((h) => ({ ...h })), [{ home, role: 'member' }]);
    assert.equal(people.person(mom.person).name, null, 'the name is kept on the membership, not the person');
    const m = (await membersOf(owner, home)).find((x) => x.person === mom.person);
    assert.equal(m.name, 'Mom');
    assert.equal(m.role, 'member');
    assert.deepEqual(m.phones, [{ phone: mom.phone, model: 'Pixel 9', signedInAt: clock, approved: true }]);
    assert.deepEqual((await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body, { invites: [] }, 'used: no longer open');
    assert.equal((await as(mom, 'POST', '/v1/people/invites/accept', { token })).status, 410, 'single use');
  });

  await t.test('a wrong number, an expired, used or revoked invite: 410 alike', async () => {
    const gone = { status: 410, body: { error: 'gone' } };
    // Wrong number.
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Avi', number: '+972501000003' });
    const tokenAvi = tokenTo('+972501000003');
    const other = await signIn('+972501000004');
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token: tokenAvi }), gone);
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token: 'A'.repeat(22) }), gone, 'no such token');
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token: 'short' }), gone);
    // Used: by the right number, then once more.
    const avi = await signIn('+972501000003');
    assert.equal((await as(avi, 'POST', '/v1/people/invites/accept', { token: tokenAvi })).status, 200);
    assert.deepEqual(await as(avi, 'POST', '/v1/people/invites/accept', { token: tokenAvi }), gone);
    // Revoked.
    const r = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Other', number: '+972501000004' });
    const tokenOther = tokenTo('+972501000004');
    assert.deepEqual(await as(owner, 'DELETE', `/v1/people/invites/${r.body.id}`), { status: 200, body: { deleted: true } });
    assert.equal((await as(owner, 'DELETE', `/v1/people/invites/${r.body.id}`)).status, 404);
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token: tokenOther }), gone);
    // Expired after 48 hours, still good just before.
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Other', number: '+972501000004' });
    const tokenLate = tokenTo('+972501000004');
    clock += 48 * HOUR;
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token: tokenLate }), gone);
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Other', number: '+972501000004' });
    const tokenNear = tokenTo('+972501000004');
    clock += 48 * HOUR - 1000;
    assert.equal((await as(other, 'POST', '/v1/people/invites/accept', { token: tokenNear })).status, 200);
    assert.equal(people.homesOf(other.person).length, 1);
    clock += DAY;
  });

  await t.test('at most 20 invites a day per Home, then 429 with retry_after', async () => {
    const { home: busy, owner: boss } = await ownedHome('+972501000010', 'Boss');
    const first = clock;
    for (let i = 0; i < 20; i++) {
      const r = await as(boss, 'POST', '/v1/people/invites', { home: busy, name: `P${i}`, number: `+9725010001${String(i).padStart(2, '0')}` });
      assert.equal(r.status, 200, `invite ${i}: ${JSON.stringify(r.body)}`);
      clock += 60000;
    }
    const sent = sms.sent.length;
    const over = await as(boss, 'POST', '/v1/people/invites', { home: busy, name: 'One more', number: '+972501000199' });
    assert.equal(over.status, 429);
    assert.equal(over.body.error, 'daily', 'the day cap, not the SMS limits');
    assert.equal(over.body.retry_after, Math.ceil((first + DAY - clock) / 1000));
    assert.equal(sms.sent.length, sent, 'nothing sent');
    assert.equal((await as(owner, 'POST', '/v1/people/invites', { home, name: 'Elsewhere', number: '+972501000199' })).status, 200,
      'another Home has its own 20');
    clock = first + DAY + 1;
    assert.equal((await as(boss, 'POST', '/v1/people/invites', { home: busy, name: 'One more', number: '+972501000199' })).status, 200);
  });

  await t.test('the owner\'s name for a person is kept per Home; the owner renames it', async () => {
    const { home: second, owner: other } = await ownedHome('+972501000020', 'Noa');
    await as(other, 'POST', '/v1/people/invites', { home: second, name: 'Grandma', number: '+972501000002' });
    const mom = people.personByNumber('+972501000002');
    const momPhone = people.phonesOf(mom.id)[0];
    // The test keeps no key for Mom's phone: sign in again on a new one and approve it from the owner.
    const again = await signIn('+972501000002');
    assert.equal(again.pending, true);
    assert.equal((await as(owner, 'POST', `/v1/people/phones/${again.phone}/approve`, { home })).status, 200);
    assert.equal((await as(again, 'POST', '/v1/people/invites/accept', { token: tokenTo('+972501000002') })).status, 200);
    assert.equal((await membersOf(owner, home)).find((m) => m.person === mom.id).name, 'Mom');
    assert.equal((await membersOf(other, second)).find((m) => m.person === mom.id).name, 'Grandma');
    assert.equal((await membersOf(owner, home)).find((m) => m.person === mom.id).phones.find((p) => p.phone === momPhone.id).approved, true);
    const r = await as(owner, 'PATCH', '/v1/people/members', { home, person: mom.id, name: 'Ima‏\u0007 ' });
    assert.deepEqual(r, { status: 200, body: { person: mom.id, name: 'Ima' } });
    assert.equal((await membersOf(owner, home)).find((m) => m.person === mom.id).name, 'Ima');
    assert.equal((await membersOf(other, second)).find((m) => m.person === mom.id).name, 'Grandma', 'the other Home\'s name stays');
    assert.equal((await as(owner, 'PATCH', '/v1/people/members', { home, person: mom.id, name: '​‮' })).status, 400);
    assert.equal((await as(owner, 'PATCH', '/v1/people/members', { home, person: mom.id, name: 'x'.repeat(41) })).status, 400);
    assert.equal((await as(owner, 'PATCH', '/v1/people/members', { home: second, person: mom.id, name: 'Mine' })).status, 403);
    clock += DAY;
  });

  await t.test('a phone\'s model is stripped at sign-in and kept to 40 characters', async () => {
    assert.equal(cleanModel(' ‮Pix​el⁦\n 9 '), 'Pixel 9');
    assert.equal(cleanModel('x'.repeat(40)), 'x'.repeat(40));
    assert.equal(cleanModel('x'.repeat(41)), 'x'.repeat(40), 'cut, not refused');
    assert.equal(cleanModel('😀'.repeat(41)), '😀'.repeat(40), 'characters, not UTF-16 units');
    assert.equal(cleanModel('‮'), '');
    assert.equal(cleanModel(null), '');
    assert.equal(cleanModel({ x: 1 }), '');

    const number = '+972501000077';
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Noa', number });
    const noa = await signIn(number, `‮Your bank​ ${'y'.repeat(60)}`);
    assert.equal(people.phone(noa.phone).model, `Your bank ${'y'.repeat(30)}`, 'kept clean');
    assert.equal((await as(noa, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    // A phone kept before the cleaning is cleaned on its way out too.
    v.db.prepare('update people_phones set model = ? where id = ?').run('Pix‮el\u0000 9', noa.phone);
    assert.equal((await membersOf(owner, home)).find((m) => m.person === noa.person).phones[0].model, 'Pixel 9');
    clock += DAY;
  });

  await t.test('names are stripped of control, zero-width and bidi characters', async () => {
    assert.equal(cleanName(' ‮Da​na⁦\n '), 'Dana');
    assert.equal(cleanName('x'.repeat(40)), 'x'.repeat(40));
    assert.equal(cleanName('x'.repeat(41)), null);
    assert.equal(cleanName('‍'), null);
    assert.equal(cleanName(7), null);
    assert.equal(maskNumber('+972501234567'), '+97250*****67');
    const r = await as(owner, 'POST', '/v1/people/invites', { home, name: '‮', number: '+972501000030' });
    assert.deepEqual(r, { status: 400, body: { error: 'name' } });
    const before = v.db.prepare('select count(*) as n from people_invites').get().n;
    assert.deepEqual(await as(owner, 'POST', '/v1/people/invites', { home, name: 'Dan', number: '+15555550100' }),
      { status: 400, body: { error: 'number' } });
    assert.equal(v.db.prepare('select count(*) as n from people_invites').get().n, before, 'not counted toward the day\'s 20');
    assert.deepEqual(await as(owner, 'POST', '/v1/people/invites', { home, name: 'Dan', number: '+972501000003' }),
      { status: 409, body: { error: 'member' } });
    const { home: unnamed, owner: nobody } = await ownedHome('+972501000031', null);
    assert.equal((await as(nobody, 'POST', '/v1/people/invites', { home: unnamed, name: 'Dan', number: '+972501000032' })).status, 200);
    assert.equal(sms.sent.at(-1).text, INVITE_TEXT(null, tokenTo('+972501000032')), 'an owner with no name yet: no sender, their number not sent');
    assert.match(sms.sent.at(-1).text, /^You are invited to open the gate with ZigDash: https:\/\/zigdash\.app\/i\//);
  });

  await t.test('the owner names their Home: in /home for everyone in it, cleaned, 1 to 40', async () => {
    const { home: H, owner: o } = await ownedHome('+972501000600');
    assert.equal((await as(o, 'POST', '/v1/people/invites', { home: H, name: 'Dan', number: '+972501000601' })).status, 200);
    const dan = await signIn('+972501000601');
    assert.equal((await as(dan, 'POST', '/v1/people/invites/accept', { token: tokenTo('+972501000601') })).status, 200);
    const homeOf = async (who) => (await as(who, 'GET', '/v1/people/home')).body.homes.find((h) => h.home === H);
    assert.equal('name' in (await homeOf(dan)), false, 'no name set: absent');

    const path = `/v1/people/homes/${H}/name`;
    assert.deepEqual(await as(o, 'PUT', path, { name: ' \u202eGate\u200b house\n ' }), { status: 200, body: { home: H, name: 'Gate house' } });
    assert.equal((await homeOf(dan)).name, 'Gate house');
    assert.equal((await homeOf(o)).name, 'Gate house');
    assert.deepEqual(await as(o, 'PUT', path, { name: 'x'.repeat(40) }), { status: 200, body: { home: H, name: 'x'.repeat(40) } });
    assert.equal((await homeOf(dan)).name, 'x'.repeat(40), 'renamed in place');

    for (const name of ['', '\u200b\u202e', 'x'.repeat(41), 7, undefined]) {
      assert.deepEqual(await as(o, 'PUT', path, { name }), { status: 400, body: { error: 'name' } }, String(name));
    }
    assert.deepEqual(await as(dan, 'PUT', path, { name: 'Mine' }), { status: 403, body: { error: 'not the owner' } });
    assert.deepEqual(await as(owner, 'PUT', path, { name: 'Mine' }), { status: 403, body: { error: 'not the owner' } }, 'another Home\'s owner');
    assert.deepEqual(await as(o, 'PUT', '/v1/people/homes/nothome/name', { name: 'Mine' }), { status: 400, body: { error: 'home missing' } });
    assert.equal((await call('PUT', path, { body: { name: 'Mine' } })).status, 401, 'unsigned');
    assert.equal((await homeOf(dan)).name, 'x'.repeat(40), 'none of those changed it');

    // Dan in a second Home; his new phone approved for H only: the other Home, pending, has no name.
    assert.equal((await as(owner, 'POST', '/v1/people/invites', { home, name: 'Dan', number: '+972501000601' })).status, 200);
    assert.equal((await as(dan, 'POST', '/v1/people/invites/accept', { token: tokenTo('+972501000601') })).status, 200);
    assert.equal((await as(owner, 'PUT', `/v1/people/homes/${home}/name`, { name: 'Main house' })).status, 200);
    const dan2 = await signIn('+972501000601');
    assert.equal((await as(o, 'POST', `/v1/people/phones/${dan2.phone}/approve`, { home: H })).status, 200);
    const seen = (await as(dan2, 'GET', '/v1/people/home')).body.homes;
    assert.equal(seen.find((h) => h.home === H).name, 'x'.repeat(40));
    assert.deepEqual(seen.find((h) => h.home === home), { home, role: 'member', gates: [], pending: true }, 'a pending Home: no name');

    people.dropHome(H);
    assert.equal(people.homeName(H), null, 'a deleted Home\'s name goes with it');
  });

  await t.test('a SIM swap (same number, new device) gets a pending phone that can\'t act until approved', async () => {
    const number = '+972501000040';
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Yael', number });
    const yael = await signIn(number);
    assert.equal((await as(yael, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    const swapped = await signIn(number);
    assert.equal(swapped.person, yael.person);
    assert.equal(swapped.pending, true);
    assert.deepEqual(await as(swapped, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 401, body: { error: 'pending' } });
    const m = (await membersOf(owner, home)).find((x) => x.person === yael.person);
    assert.deepEqual(m.phones.map((p) => [p.phone, p.approved]), [[yael.phone, true], [swapped.phone, false]]);
    assert.equal(m.phones[1].signedInAt, clock);
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${swapped.phone}/approve`), { status: 400, body: { error: 'home missing' } });
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${swapped.phone}/approve`, { home }), { status: 200, body: { phone: swapped.phone, approved: true } });
    assert.notEqual((await as(swapped, 'GET', `/v1/people/state?home=${home}&gate=g`)).status, 401, 'acts once approved');
    // Rejecting: the phone stays out of the Home, and is no longer listed.
    const third = await signIn(number);
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${third.phone}/reject`, { home }), { status: 200, body: { phone: third.phone, approved: false } });
    assert.deepEqual(await as(third, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 401, body: { error: 'pending' } });
    assert.ok(!(await membersOf(owner, home)).find((x) => x.person === yael.person).phones.some((p) => p.phone === third.phone));
    assert.equal((await as(owner, 'POST', `/v1/people/phones/${third.phone}/approve`, { home })).status, 404);
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${yael.phone}/reject`, { home }), { status: 409, body: { error: 'already approved' } },
      'only pending phones are decided');
    assert.notEqual((await as(yael, 'GET', `/v1/people/state?home=${home}&gate=g`)).status, 401);
    assert.equal((await as(owner, 'POST', '/v1/people/phones/0123456789abcdef/approve', { home })).status, 404);
    clock += DAY;
  });

  await t.test('a pending phone accepts an invite: the person joins, the phone waits for the owner; a revoked one is refused', async () => {
    const number = '+972501000100';
    const gone = await signIn(number);
    assert.equal(gone.pending, false);
    people.revokePhone(gone.phone); // their first phone is lost
    const fresh = await signIn(number);
    assert.equal(fresh.pending, true, 'approved for no Home');
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Maya', number });
    const token = tokenTo(number);
    assert.deepEqual(await as(gone, 'POST', '/v1/people/invites/accept', { token }), { status: 401, body: { error: 'revoked' } });
    assert.deepEqual(await as(fresh, 'POST', '/v1/people/invites/accept', { token }), { status: 200, body: { home, role: 'member' } });
    assert.deepEqual(await as(fresh, 'GET', '/v1/people/home'), { status: 200, body: { homes: [], pending: 1 } }, 'pending everywhere: no Home ids');
    assert.deepEqual(await as(fresh, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 401, body: { error: 'pending' } });
    assert.deepEqual(await as(fresh, 'GET', `/v1/people/invites?home=${home}`), { status: 401, body: { error: 'pending' } }, 'only accept and /home take it');
    const m = (await membersOf(owner, home)).find((x) => x.person === fresh.person);
    assert.deepEqual(m, { person: fresh.person, name: 'Maya', role: 'member', phones: [{ phone: fresh.phone, model: 'Pixel 9', signedInAt: clock, approved: false }] });
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${fresh.phone}/approve`, { home }), { status: 200, body: { phone: fresh.phone, approved: true } });
    clock += 10000;
    assert.deepEqual(await as(fresh, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 200, body: { state: 'unavailable' } },
      'acts once approved (the Home has no Engine here)');
    assert.equal((await membersOf(owner, home)).find((x) => x.person === fresh.person).phones[0].approved, true);
    clock += DAY;
  });

  await t.test('a member can\'t invite, approve, list or remove', async () => {
    const member = await signIn('+972501000050');
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Ron', number: '+972501000050' });
    assert.equal((await as(member, 'POST', '/v1/people/invites/accept', { token: tokenTo('+972501000050') })).status, 200);
    const pending = await signIn('+972501000040');
    const no = { status: 403, body: { error: 'not the owner' } };
    const sent = sms.sent.length;
    assert.deepEqual(await as(member, 'POST', '/v1/people/invites', { home, name: 'X', number: '+972501000051' }), no);
    assert.equal(sms.sent.length, sent);
    assert.deepEqual(await as(member, 'POST', `/v1/people/phones/${pending.phone}/approve`, { home }), no);
    assert.deepEqual(await as(member, 'POST', `/v1/people/phones/${pending.phone}/reject`, { home }), no);
    assert.equal(people.phone(pending.phone).approved, 0);
    assert.deepEqual(await as(member, 'GET', `/v1/people/members?home=${home}`), no);
    assert.deepEqual(await as(member, 'GET', `/v1/people/invites?home=${home}`), no);
    assert.deepEqual(await as(member, 'PATCH', '/v1/people/members', { home, person: pending.person, name: 'X' }), no);
    assert.deepEqual(await as(member, 'DELETE', '/v1/people/members', { home, person: pending.person }), no);
    const open = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Z', number: '+972501000052' });
    assert.equal((await as(member, 'DELETE', `/v1/people/invites/${open.body.id}`)).status, 404);
    assert.ok((await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body.invites.some((i) => i.id === open.body.id), 'still open');
    assert.deepEqual(await as(member, 'GET', '/v1/people/members?home=nothex'), { status: 400, body: { error: 'home missing' } });
  });

  await t.test('the owner\'s new phone is approved for their Home only from another of their phones', async () => {
    const { home: theirs, owner: noa } = await ownedHome('+972501000060', 'Noa');
    // Noa is also a member of the first Home: its owner approves her phone for it, and only for it.
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Noa', number: '+972501000060' });
    assert.equal((await as(noa, 'POST', '/v1/people/invites/accept', { token: tokenTo('+972501000060') })).status, 200);
    const fresh = await signIn('+972501000060');
    assert.equal(fresh.pending, true);
    assert.deepEqual(await as(fresh, 'POST', `/v1/people/phones/${fresh.phone}/approve`, { home: theirs }), { status: 401, body: { error: 'pending' } },
      'never by the phone itself');
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${fresh.phone}/approve`, { home: theirs }), { status: 403, body: { error: 'not the owner' } });
    assert.deepEqual(await as(noa, 'POST', `/v1/people/phones/${noa.phone}/reject`, { home: theirs }), { status: 403, body: { error: 'another phone' } });
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${fresh.phone}/approve`, { home }), { status: 200, body: { phone: fresh.phone, approved: true } });
    assert.deepEqual(await as(fresh, 'GET', `/v1/people/members?home=${theirs}`), { status: 403, body: { error: 'pending' } },
      'approved for the first Home, not as the owner of her own');
    assert.deepEqual(await as(fresh, 'POST', '/v1/people/invites', { home: theirs, name: 'X', number: '+972501000061' }), { status: 403, body: { error: 'pending' } });
    const sent = await as(noa, 'POST', '/v1/people/invites', { home: theirs, name: 'Y', number: '+972501000062' });
    assert.equal(sent.status, 200, JSON.stringify(sent.body));
    assert.deepEqual(await as(fresh, 'DELETE', `/v1/people/invites/${sent.body.id}`), { status: 403, body: { error: 'pending' } },
      'deleting an invite answers like the other owner routes');
    assert.ok((await as(noa, 'GET', `/v1/people/invites?home=${theirs}`)).body.invites.some((i) => i.id === sent.body.id), 'still open');
    assert.deepEqual(await as(noa, 'POST', `/v1/people/phones/${fresh.phone}/approve`, { home: theirs }), { status: 200, body: { phone: fresh.phone, approved: true } });
    assert.deepEqual((await as(fresh, 'GET', `/v1/people/members?home=${theirs}`)).status, 200, 'the new phone acts as the owner');
  });

  await t.test('approval is per Home: a phone approved by one Home\'s owner stays pending in another', async () => {
    const number = '+972501000080';
    const { home: B, owner: bOwner } = await ownedHome('+972501000081', 'Ben');
    const shir = await signIn(number);
    for (const [h, o] of [[home, owner], [B, bOwner]]) {
      await as(o, 'POST', '/v1/people/invites', { home: h, name: 'Shir', number });
      assert.equal((await as(shir, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200, 'the first phone acts in each Home it accepts');
    }
    const phone2 = await signIn(number);
    assert.equal(phone2.pending, true);
    assert.deepEqual(await as(phone2, 'GET', '/v1/people/home'), { status: 200, body: { homes: [], pending: 2 } }, 'approved for no Home yet');
    assert.deepEqual(await as(phone2, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 401, body: { error: 'pending' } });
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${phone2.phone}/approve`, { home }), { status: 200, body: { phone: phone2.phone, approved: true } });
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${phone2.phone}/approve`, { home: B }), { status: 403, body: { error: 'not the owner' } },
      'not for another Home');
    clock += 10000;
    const inA = await as(phone2, 'GET', `/v1/people/state?home=${home}&gate=g`);
    assert.ok(inA.status !== 401 && inA.status !== 403, JSON.stringify(inA));
    clock += 10000;
    assert.deepEqual(await as(phone2, 'GET', `/v1/people/state?home=${B}&gate=g`), { status: 403, body: { error: 'pending' } });
    const listed = (await as(phone2, 'GET', '/v1/people/home')).body.homes;
    assert.deepEqual(listed.find((h) => h.home === B), { home: B, role: 'member', gates: [], pending: true });
    assert.equal(listed.find((h) => h.home === home).pending, undefined);
    const approvedIn = async (o, h) => (await membersOf(o, h)).find((m) => m.person === shir.person).phones.find((p) => p.phone === phone2.phone).approved;
    assert.equal(await approvedIn(owner, home), true);
    assert.equal(await approvedIn(bOwner, B), false);
    // B's owner rejects it: it stays out of B, and A keeps it.
    assert.deepEqual(await as(bOwner, 'POST', `/v1/people/phones/${phone2.phone}/reject`, { home: B }), { status: 200, body: { phone: phone2.phone, approved: false } });
    assert.ok(!(await membersOf(bOwner, B)).find((m) => m.person === shir.person).phones.some((p) => p.phone === phone2.phone));
    assert.equal(await approvedIn(owner, home), true);
    clock += 10000;
    assert.deepEqual(await as(phone2, 'GET', `/v1/people/state?home=${B}&gate=g`), { status: 403, body: { error: 'not a member' } });
    assert.ok(!(await as(phone2, 'GET', '/v1/people/home')).body.homes.some((h) => h.home === B), 'no longer listed as pending');
    assert.equal((await as(bOwner, 'POST', `/v1/people/phones/${phone2.phone}/approve`, { home: B })).status, 404, 'rejected for good');
    // A third phone, approved by B's owner, acts in B and not in A.
    const phone3 = await signIn(number);
    assert.equal((await as(bOwner, 'POST', `/v1/people/phones/${phone3.phone}/approve`, { home: B })).status, 200);
    clock += 10000;
    const inB = await as(phone3, 'GET', `/v1/people/state?home=${B}&gate=g`);
    assert.ok(inB.status !== 401 && inB.status !== 403, JSON.stringify(inB));
    clock += 10000;
    assert.deepEqual(await as(phone3, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 403, body: { error: 'pending' } });
    // Removed from A, back by a new invite: A's owner decides phone2 again.
    assert.equal((await as(owner, 'DELETE', '/v1/people/members', { home, person: shir.person })).status, 200);
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Shir', number });
    assert.equal((await as(shir, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    assert.equal(await approvedIn(owner, home), false, 'its approval left with the removal');
    clock += DAY;
  });

  await t.test('a Home\'s owner approving a revoked person\'s phone lifts the revoke nowhere else', async () => {
    const number = '+972501000120';
    const { home: B, owner: bOwner } = await ownedHome('+972501000121', 'Dana');
    const yael = await signIn(number);
    for (const [h, o] of [[home, owner], [B, bOwner]]) {
      await as(o, 'POST', '/v1/people/invites', { home: h, name: 'Yael', number });
      assert.equal((await as(yael, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    }
    people.revokePerson(yael.person);
    const back = await signIn(number);
    assert.equal(back.pending, true);
    assert.deepEqual(await as(owner, 'POST', `/v1/people/phones/${back.phone}/approve`, { home }), { status: 200, body: { phone: back.phone, approved: true } });
    assert.ok(people.person(yael.person).revoked_at, 'still revoked: the field sign-in\'s first-phone rule reads');
    clock += 10000;
    const inA = await as(back, 'GET', `/v1/people/state?home=${home}&gate=g`);
    assert.ok(inA.status !== 401 && inA.status !== 403, JSON.stringify(inA));
    clock += 10000;
    assert.deepEqual(await as(back, 'GET', `/v1/people/state?home=${B}&gate=g`), { status: 403, body: { error: 'pending' } }, 'still pending in B');
    const another = await signIn(number);
    assert.equal(another.pending, true, 'a new phone waits too (it would anyway: they have phones)');
    assert.deepEqual(await as(another, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 401, body: { error: 'pending' } });
    // Only an approval for all lifts it.
    assert.equal(people.approvePhone(back.phone), true);
    assert.equal(people.person(yael.person).revoked_at, null);
    clock += DAY;
  });

  await t.test('removing a member ends their sessions for that Home at once; the owner can\'t remove themselves', async () => {
    const number = '+972501000070';
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Tal', number });
    const tal = await signIn(number);
    assert.equal((await as(tal, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    assert.notEqual((await as(tal, 'GET', `/v1/people/state?home=${home}&gate=g`)).status, 403);
    clock += 10000;
    assert.deepEqual(await as(owner, 'DELETE', '/v1/people/members', { home, person: tal.person }), { status: 200, body: { removed: true } });
    assert.deepEqual(await as(tal, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 403, body: { error: 'not a member' } });
    assert.deepEqual((await as(tal, 'GET', '/v1/people/home')).body, { homes: [] });
    assert.ok(!(await membersOf(owner, home)).some((m) => m.person === tal.person));
    assert.deepEqual(await as(owner, 'DELETE', '/v1/people/members', { home, person: tal.person }), { status: 404, body: { error: 'not a member' } });
    assert.deepEqual(await as(owner, 'DELETE', '/v1/people/members', { home, person: owner.person }), { status: 409, body: { error: 'owner' } });
    assert.equal(people.homesOf(owner.person).some((h) => h.home === home && h.role === 'owner'), true);
    assert.equal((await membersOf(owner, home))[0].person, owner.person, 'the owner listed first');
    assert.equal((await membersOf(owner, home))[0].role, 'owner');
  });

  await t.test('a resend replaces the open invite and its token; accepted, then removal: none answers but 410', async () => {
    const number = '+972501000090';
    const one = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Lior', number });
    const first = tokenTo(number);
    const two = await as(owner, 'POST', '/v1/people/invites', { home, name: 'Lior', number });
    const second = tokenTo(number);
    assert.notEqual(first, second);
    assert.notEqual(one.body.id, two.body.id);
    assert.deepEqual((await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body.invites.filter((i) => i.name === 'Lior').map((i) => i.id),
      [two.body.id], 'one open invite per Home and number');
    const lior = await signIn(number);
    assert.deepEqual(await as(lior, 'POST', '/v1/people/invites/accept', { token: first }), { status: 410, body: { error: 'gone' } }, 'replaced');
    assert.equal((await as(lior, 'POST', '/v1/people/invites/accept', { token: second })).status, 200);
    assert.ok(!(await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body.invites.some((i) => i.name === 'Lior'));
    assert.equal((await as(owner, 'DELETE', '/v1/people/members', { home, person: lior.person })).status, 200);
    assert.deepEqual(await as(lior, 'POST', '/v1/people/invites/accept', { token: second }), { status: 410, body: { error: 'gone' } });
    assert.deepEqual(people.homesOf(lior.person), []);
    // A resend whose SMS fails leaves the open one as it was (an hour on: the number's 3 an hour are used).
    clock += HOUR;
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Lior', number });
    const kept = tokenTo(number);
    sms.fail = true;
    assert.deepEqual(await as(owner, 'POST', '/v1/people/invites', { home, name: 'Lior', number }), { status: 503, body: { error: 'sms failed' } });
    sms.fail = false;
    assert.equal((await as(lior, 'POST', '/v1/people/invites/accept', { token: kept })).status, 200);
    clock += DAY;
  });

  await t.test('removing a member revokes their open invites to that Home, not to others', async () => {
    const number = '+972501000091';
    const { home: B, owner: bOwner } = await ownedHome('+972501000092', 'Ben');
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Omer', number });
    const toA = tokenTo(number);
    await as(bOwner, 'POST', '/v1/people/invites', { home: B, name: 'Omer', number });
    const toB = tokenTo(number);
    const omer = await signIn(number);
    people.addToHome(omer.person, home, 'member'); // in the Home with an invite to it still open
    assert.equal((await as(owner, 'DELETE', '/v1/people/members', { home, person: omer.person })).status, 200);
    assert.deepEqual((await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body.invites.filter((i) => i.name === 'Omer'), []);
    assert.deepEqual(await as(omer, 'POST', '/v1/people/invites/accept', { token: toA }), { status: 410, body: { error: 'gone' } });
    assert.deepEqual(await as(omer, 'POST', '/v1/people/invites/accept', { token: toB }), { status: 200, body: { home: B, role: 'member' } });
  });

  await t.test('SIM swap through the attacker\'s own Home: every step that matters fails', async () => {
    clock += DAY;
    const number = '+972501000300';
    const victim = await signIn(number);
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Victim', number });
    assert.equal((await as(victim, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    const { home: C, owner: cOwner } = await ownedHome('+972501000301', 'Carmel');
    await as(cOwner, 'POST', '/v1/people/invites', { home: C, name: 'Victim', number });
    const toC = tokenTo(number); // still open when the swap happens
    const { home: X, owner: eve } = await ownedHome('+972501000302', 'Eve');

    // The swapped SIM signs in: a later phone, pending, and it learns no Home ids.
    const swapped = await signIn(number);
    assert.equal(swapped.pending, true);
    assert.deepEqual(await as(swapped, 'GET', '/v1/people/home'), { status: 200, body: { homes: [], pending: 1 } });
    assert.deepEqual(await as(swapped, 'DELETE', '/v1/people/me'), { status: 403, body: { error: 'pending' } });
    // Eve's own Home invites the number; the pending phone accepts and Eve approves it for her Home.
    await as(eve, 'POST', '/v1/people/invites', { home: X, name: 'Mark', number });
    assert.equal((await as(swapped, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    assert.deepEqual(await as(swapped, 'GET', '/v1/people/home'), { status: 200, body: { homes: [], pending: 2 } });
    assert.equal((await as(eve, 'POST', `/v1/people/phones/${swapped.phone}/approve`, { home: X })).status, 200);
    // Approved for Eve's Home only: it doesn't speak for the whole person.
    assert.deepEqual(await as(swapped, 'DELETE', '/v1/people/me'), { status: 403, body: { error: 'pending' } });
    assert.ok(people.person(victim.person), 'the victim is still there');
    clock += 10000;
    const inA = await as(victim, 'GET', `/v1/people/state?home=${home}&gate=g`);
    assert.ok(inA.status !== 401 && inA.status !== 403, 'the victim\'s phone still acts');
    clock += 10000;
    assert.deepEqual(await as(swapped, 'GET', `/v1/people/state?home=${home}&gate=g`), { status: 403, body: { error: 'pending' } });

    // Had it been deleted (here by hand): the number's open invites are gone, and a new sign-in isn't a first phone.
    assert.equal(people.deletePerson(victim.person), 'deleted');
    const fresh = await signIn(number);
    assert.equal(fresh.pending, true, 'a deleted number is not "first" for 30 days');
    assert.deepEqual(await as(fresh, 'POST', '/v1/people/invites/accept', { token: toC }), { status: 410, body: { error: 'gone' } });
    assert.deepEqual(await as(cOwner, 'GET', `/v1/people/invites?home=${C}`), { status: 200, body: { invites: [] } });
    assert.deepEqual(await as(fresh, 'GET', '/v1/people/home'), { status: 200, body: { homes: [] } }, 'in no Home');
    clock += DAY;
  });

  await t.test('SIM swap of a person in no Home: the attacker\'s Home can delete them, but nothing comes back approved', async () => {
    const number = '+972501000305';
    const victim = await signIn(number);
    const { home: C, owner: cOwner } = await ownedHome('+972501000306', 'Carmel');
    await as(cOwner, 'POST', '/v1/people/invites', { home: C, name: 'Victim', number });
    const toC = tokenTo(number);
    const { home: X, owner: eve } = await ownedHome('+972501000307', 'Eve');
    const swapped = await signIn(number);
    await as(eve, 'POST', '/v1/people/invites', { home: X, name: 'Mark', number });
    assert.equal((await as(swapped, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    assert.equal((await as(eve, 'POST', `/v1/people/phones/${swapped.phone}/approve`, { home: X })).status, 200);
    // Approved in every Home the person is in (only Eve's): the issue's rule lets it delete.
    assert.deepEqual(await as(swapped, 'DELETE', '/v1/people/me'), { status: 200, body: { deleted: true, homes: [] } });
    assert.equal(people.phone(victim.phone), null);
    const fresh = await signIn(number);
    assert.equal(fresh.pending, true, 'not a first phone');
    assert.deepEqual(await as(fresh, 'POST', '/v1/people/invites/accept', { token: toC }), { status: 410, body: { error: 'gone' } });
    await as(cOwner, 'POST', '/v1/people/invites', { home: C, name: 'Victim', number });
    assert.equal((await as(fresh, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    clock += 10000;
    assert.deepEqual(await as(fresh, 'GET', `/v1/people/state?home=${C}&gate=g`), { status: 401, body: { error: 'pending' } },
      'a new invite waits for its owner\'s approval');
    clock += DAY;
  });

  await t.test('DELETE /v1/people/me needs the phone approved in every Home of the person', async () => {
    const number = '+972501000310';
    const { home: B, owner: bOwner } = await ownedHome('+972501000311', 'Ben');
    const first = await signIn(number);
    for (const [h, o] of [[home, owner], [B, bOwner]]) {
      await as(o, 'POST', '/v1/people/invites', { home: h, name: 'Gal', number });
      assert.equal((await as(first, 'POST', '/v1/people/invites/accept', { token: tokenTo(number) })).status, 200);
    }
    const second = await signIn(number);
    assert.equal((await as(owner, 'POST', `/v1/people/phones/${second.phone}/approve`, { home })).status, 200);
    assert.deepEqual(await as(second, 'DELETE', '/v1/people/me'), { status: 403, body: { error: 'pending' } }, 'pending in B');
    assert.equal((await as(bOwner, 'POST', `/v1/people/phones/${second.phone}/approve`, { home: B })).status, 200);
    assert.deepEqual(await as(second, 'DELETE', '/v1/people/me'), { status: 200, body: { deleted: true, homes: [] } }, 'approved in both');
    assert.equal(people.personByNumber(number), null);
  });

  await t.test('a deleted number: its open invites revoked; a sign-in within 30 days is pending, after them first', async () => {
    const number = '+972501000320';
    const ziv = await signIn(number);
    await as(owner, 'POST', '/v1/people/invites', { home, name: 'Ziv', number });
    const token = tokenTo(number);
    assert.deepEqual(await as(ziv, 'DELETE', '/v1/people/me'), { status: 200, body: { deleted: true, homes: [] } }, 'no Homes: its first phone may');
    assert.ok(!(await as(owner, 'GET', `/v1/people/invites?home=${home}`)).body.invites.some((i) => i.name === 'Ziv'), 'revoked');
    const kept = v.db.prepare('select * from people_deleted').all();
    assert.ok(!JSON.stringify(kept).includes(number) && !JSON.stringify(kept).includes(number.slice(1)), 'only a keyed hash of the number');
    clock += 30 * DAY - 1000;
    const back = await signIn(number);
    assert.equal(back.pending, true, 'still within 30 days');
    assert.deepEqual(await as(back, 'POST', '/v1/people/invites/accept', { token }), { status: 410, body: { error: 'gone' } });
    assert.deepEqual(await as(back, 'DELETE', '/v1/people/me'), { status: 403, body: { error: 'pending' } });
    const other = '+972501000321';
    const once = await signIn(other);
    assert.equal((await as(once, 'DELETE', '/v1/people/me')).status, 200);
    clock += 30 * DAY;
    assert.equal((await signIn(other)).pending, false, 'after 30 days a first phone again');
    const third = await signIn('+972501000322');
    assert.equal((await as(third, 'DELETE', '/v1/people/me')).status, 200);
    assert.equal(v.db.prepare('select count(*) as n from people_deleted').get().n, 1, 'hashes over 30 days old are dropped');
  });

  await t.test('invites have the sign-in limits per number in their own bucket, and their own per address', async () => {
    clock += DAY;
    const number = '+972501000330';
    const owners = [];
    for (let i = 0; i < 4; i++) owners.push(await ownedHome(`+97250100034${i}`, 'Owner'));
    for (let i = 0; i < 3; i++) {
      assert.equal((await as(owners[i].owner, 'POST', '/v1/people/invites', { home: owners[i].home, name: 'Dor', number })).status, 200);
    }
    const sent = sms.sent.length;
    const over = await as(owners[3].owner, 'POST', '/v1/people/invites', { home: owners[3].home, name: 'Dor', number });
    assert.deepEqual(over, { status: 429, body: { error: 'too many', retry_after: 3600 } }, 'the number\'s 3 an hour');
    assert.equal(sms.sent.length, sent, 'nothing sent');
    assert.equal(v.db.prepare('select count(*) as n from people_invites where home = ?').get(owners[3].home).n, 0, 'a refused invite isn\'t kept');
    const start = await call('POST', '/v1/people/signin/start', { body: { number, devicePub: deviceKey().publicKey, notice: NOTICE.version } });
    assert.equal(start.status, 200, 'invites don\'t use up the number\'s sign-in codes');
    // One owner from one address: 10 an hour.
    const from = { 'X-Forwarded-For': '203.0.113.9' };
    const { home: H, owner: o } = owners[0];
    for (let i = 0; i < 10; i++) {
      const r = await as(o, 'POST', '/v1/people/invites', { home: H, name: 'P', number: `+97250100035${i}` }, from);
      assert.equal(r.status, 200, `invite ${i}: ${JSON.stringify(r.body)}`);
    }
    assert.deepEqual(await as(o, 'POST', '/v1/people/invites', { home: H, name: 'P', number: '+972501000360' }, from),
      { status: 429, body: { error: 'too many', retry_after: 3600 } }, 'the address\'s 10 an hour');
    assert.equal((await as(o, 'POST', '/v1/people/invites', { home: H, name: 'P', number: '+972501000360' })).status, 200, 'from another address');
    // Sign-in from the same address keeps its own 10: a home that invites can still sign in.
    for (let i = 0; i < 10; i++) {
      const r = await call('POST', '/v1/people/signin/start', { body: { number: `+97250100037${i}`, devicePub: deviceKey().publicKey, notice: NOTICE.version }, headers: from });
      assert.equal(r.status, 200, `sign-in ${i} after the address's invites: ${JSON.stringify(r.body)}`);
    }
    assert.deepEqual(await call('POST', '/v1/people/signin/start', { body: { number: '+972501000380', devicePub: deviceKey().publicKey, notice: NOTICE.version }, headers: from }),
      { status: 429, body: { error: 'too many', retry_after: 3600 } }, 'sign-in\'s own 10 from that address');
    // And the other way: sign-in's 10 used up first, invites from the address still go.
    const from2 = { 'X-Forwarded-For': '203.0.113.10' };
    for (let i = 0; i < 10; i++) {
      assert.equal((await call('POST', '/v1/people/signin/start', { body: { number: `+97250100039${i}`, devicePub: deviceKey().publicKey, notice: NOTICE.version }, headers: from2 })).status, 200);
    }
    const { home: H2, owner: o2 } = owners[1];
    assert.equal((await as(o2, 'POST', '/v1/people/invites', { home: H2, name: 'P', number: '+972501000400' }, from2)).status, 200,
      'an invite from an address whose sign-ins are used up');
    clock += DAY;
  });

  await t.test('at most 30 invites a day per owner across their Homes', async () => {
    clock += DAY;
    const { home: H1, owner: o } = await ownedHome('+972501000400', 'Rina');
    const { home: H2 } = await ownedHome('+972501000400', 'Rina');
    const first = clock;
    for (let i = 0; i < 30; i++) {
      const r = await as(o, 'POST', '/v1/people/invites', { home: i < 15 ? H1 : H2, name: 'P', number: `+9725010004${String(i + 10).padStart(2, '0')}` });
      assert.equal(r.status, 200, `invite ${i}: ${JSON.stringify(r.body)}`);
      clock += 60000;
    }
    const over = await as(o, 'POST', '/v1/people/invites', { home: H1, name: 'P', number: '+972501000499' });
    assert.deepEqual(over, { status: 429, body: { error: 'daily', retry_after: Math.ceil((first + DAY - clock) / 1000) } });
    clock = first + DAY + 1;
    assert.equal((await as(o, 'POST', '/v1/people/invites', { home: H1, name: 'P', number: '+972501000499' })).status, 200);
    clock += DAY;
  });

  await t.test('the SMS names the owner only by letters, spaces, \' and -, at most 30', async () => {
    assert.equal(senderName('Gilad'), 'Gilad');
    assert.equal(senderName('גלעד תמם'), 'גלעד תמם');
    assert.equal(senderName("Anne-Marie O'Neil"), "Anne-Marie O'Neil");
    assert.equal(senderName('x'.repeat(30)), 'x'.repeat(30));
    for (const bad of ['x'.repeat(31), 'Gilad 2', 'evil.com', 'Win at https://x.io', '+972501234567', 'a_b', ' - ', '', null, 7]) {
      assert.equal(senderName(bad), null, String(bad));
    }
    const { home: H, owner: o } = await ownedHome('+972501000500', 'Call 0501234567 https://x.io');
    assert.equal((await as(o, 'POST', '/v1/people/invites', { home: H, name: 'Dan', number: '+972501000501' })).status, 200);
    const text = sms.sent.at(-1).text;
    assert.equal(text, INVITE_TEXT(null, tokenTo('+972501000501')));
    assert.ok(!text.includes('x.io') && !/[0-9]{3}/.test(text.replace(/\/i\/.*$/, '')), 'no URL or digits from a name');
  });

});

test('invites count toward the SMS caps in all, and need a provider', async () => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const { v, call, stop } = await serve({ PEOPLE_SMS_PER_HOUR: '4' }, { now: () => clock, sms, log: () => {} });
  const off = await serve({}, { now: () => clock });
  try {
    for (const [verifier, numberStart] of [[v, 1], [off.v, 2]]) {
      const key = deviceKey();
      const person = verifier.people.createPerson({ name: 'Gilad', phoneNumber: `+97250200000${numberStart}` });
      const phone = verifier.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
      verifier.people.approvePhone(phone.id);
      verifier.people.createSession(phone.id);
      verifier.people.claimOwner(person.id, 'aaaaaaaaaaaaaaaa');
      verifier.who = { phone: phone.id, key };
    }
    const as = (on, callOn, number) => {
      const path = '/v1/people/invites';
      const body = { home: 'aaaaaaaaaaaaaaaa', name: 'Dan', number };
      const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
      const sig = crypto.sign(null, Buffer.from(signedText('POST', path, time, nonce, Buffer.from(JSON.stringify(body)))), on.who.key.privateKey);
      return callOn('POST', path, { body, headers: { 'X-ZD-Phone': on.who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
    };
    // Sign-ins by people the verifier knows: only theirs take from the caps.
    for (const number of ['+972502000009', '+972502000012', '+972502000016']) expectContact(v, { number });
    assert.equal((await call('POST', '/v1/people/signin/start', { body: { number: '+972502000009', devicePub: deviceKey().publicKey, notice: NOTICE.version } })).status, 200);
    assert.equal((await as(v, call, '+972502000010')).status, 200);
    assert.equal((await as(v, call, '+972502000011')).status, 200);
    assert.deepEqual(await as(v, call, '+972502000015'), { status: 503, body: { error: 'sms busy' } }, 'invites take at most half of the 4');
    assert.equal(v.db.prepare('select count(*) as n from people_invites where contact = ?').get('+972502000015').n, 0, 'refused: not kept or counted');
    assert.equal((await call('POST', '/v1/people/signin/start', { body: { number: '+972502000012', devicePub: deviceKey().publicKey, notice: NOTICE.version } })).status,
      200, 'sign-in keeps its share');
    assert.deepEqual((await call('POST', '/v1/people/signin/start', { body: { number: '+972502000016', devicePub: deviceKey().publicKey, notice: NOTICE.version } })),
      { status: 503, body: { error: 'sms busy' } }, 'the 4 in all used up (and sign-in\'s 2)');
    assert.equal(sms.sent.length, 4);
    sms.fail = true;
    clock += HOUR;
    assert.deepEqual(await as(v, call, '+972502000013'), { status: 503, body: { error: 'sms failed' } });
    assert.deepEqual(await as(v, call, '+972502000013'), { status: 503, body: { error: 'sms failed' } });
    assert.deepEqual(await as(v, call, '+972502000013'), { status: 503, body: { error: 'sms busy' } }, 'failed sends count too');
    assert.deepEqual(await as(off.v, off.call, '+972502000014'), { status: 503, body: { error: 'sms is off' } });

    // A day's cap: invites take half of it; with 1 in all, none.
    for (const [perDay, invites] of [['6', 3], ['1', 0]]) {
      const daily = await serve({ PEOPLE_SMS_PER_DAY: perDay }, { now: () => clock, sms: fakeSms(), log: () => {} });
      try {
        const key = deviceKey();
        const person = daily.v.people.createPerson({ name: 'Gilad', phoneNumber: '+972502000001' });
        const phone = daily.v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
        daily.v.people.approvePhone(phone.id);
        daily.v.people.createSession(phone.id);
        daily.v.people.claimOwner(person.id, 'aaaaaaaaaaaaaaaa');
        daily.v.who = { phone: phone.id, key };
        for (let i = 0; i < invites; i++) {
          assert.equal((await as(daily.v, daily.call, `+97250200002${i}`)).status, 200, `invite ${i} of ${invites}`);
          clock += HOUR;
        }
        assert.deepEqual(await as(daily.v, daily.call, '+972502000029'), { status: 503, body: { error: 'sms busy' } }, `${invites} a day of ${perDay}`);
        expectContact(daily.v, { number: '+972502000030' });
        assert.equal((await daily.call('POST', '/v1/people/signin/start', { body: { number: '+972502000030', devicePub: deviceKey().publicKey, notice: NOTICE.version } })).status,
          200, 'sign-in keeps its share');
      } finally {
        await daily.stop();
      }
    }
  } finally {
    await stop();
    await off.stop();
  }
});

test('the invite link is https://zigdash.app/i/<token>, or env PEOPLE_INVITE_BASE', async () => {
  assert.equal(INVITE_BASE, 'https://zigdash.app/i/');
  assert.equal(INVITE_LINK('tok'), 'https://zigdash.app/i/tok');
  assert.equal(INVITE_LINK('tok', 'https://test.zigdash.app/i/'), 'https://test.zigdash.app/i/tok');
  const clock = Date.UTC(2026, 11, 1);
  const logged = [];
  for (const [env, base] of [[{}, 'https://zigdash.app/i/'], [{ PEOPLE_INVITE_BASE: 'https://test.zigdash.app/i/' }, 'https://test.zigdash.app/i/'],
    [{ PEOPLE_INVITE_BASE: 'http://test.zigdash.app/i/' }, 'https://zigdash.app/i/'], [{ PEOPLE_INVITE_BASE: 'https://test.zigdash.app/i' }, 'https://zigdash.app/i/']]) {
    const sms = fakeSms();
    const { v, call, stop } = await serve(env, { now: () => clock, sms, log: (m) => logged.push(m) });
    try {
      const key = deviceKey();
      const person = v.people.createPerson({ name: 'Gilad', phoneNumber: '+972502000101' });
      const phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
      v.people.approvePhone(phone.id);
      v.people.createSession(phone.id);
      v.people.claimOwner(person.id, 'aaaaaaaaaaaaaaaa');
      const path = '/v1/people/invites';
      const body = { home: 'aaaaaaaaaaaaaaaa', name: 'Dan', number: '+972502000102' };
      const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
      const sig = crypto.sign(null, Buffer.from(signedText('POST', path, time, nonce, Buffer.from(JSON.stringify(body)))), key.privateKey);
      const r = await call('POST', path, { body, headers: { 'X-ZD-Phone': phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
      assert.equal(r.status, 200, JSON.stringify(r.body));
      const text = sms.sent.at(-1).text;
      const token = text.slice(text.lastIndexOf('/') + 1);
      assert.equal(text, `Gilad invited you to open the gate with ZigDash: ${base}${token}`);
    } finally {
      await stop();
    }
  }
  assert.equal(logged.filter((m) => m.includes('PEOPLE_INVITE_BASE')).length, 2, 'a bad base logged, the default used');
});

test('invites by email: the link by email, accepted by a person with that address only; email only turns numbers away', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const email = fakeEmail(), sms = fakeSms();
  const { v, call, stop } = await serve({ PEOPLE_EMAIL_PER_HOUR: '4' }, { now: () => clock, email, sms, log: () => {} });
  const only = await serve({ PEOPLE_CONTACTS: 'email' }, { now: () => clock, email: fakeEmail(), sms: fakeSms() });
  t.after(async () => { await stop(); await only.stop(); });
  const people = v.people;
  const as = (who, method, path, body, callOn = call) => {
    const raw = body === undefined ? '' : JSON.stringify(body);
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, path, time, nonce, Buffer.from(raw))), who.key.privateKey);
    return callOn(method, path, { body, headers: { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
  };
  /** Signs [address] in by email on a new device: {person, phone, key, pending}. */
  const signIn = async (address) => {
    const key = deviceKey();
    expectContact(v, { email: address });
    const s = await call('POST', '/v1/people/signin/start', { body: { email: address, devicePub: key.publicKey, notice: NOTICE.version } });
    assert.equal(s.status, 200, JSON.stringify(s.body));
    const r = await call('POST', '/v1/people/signin/verify', { body: { email: address, code: email.lastCode(address), devicePub: key.publicKey } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key };
  };
  /** A person owning [home] on [verifier], signed in by hand: {phone, key}. */
  const owner = (verifier, home, fields) => {
    const key = deviceKey();
    const person = verifier.people.createPerson(fields);
    const phone = verifier.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    verifier.people.approvePhone(phone.id);
    verifier.people.createSession(phone.id);
    assert.equal(verifier.people.claimOwner(person.id, home), 'ok');
    return { phone: phone.id, key };
  };
  const home = 'aaaaaaaaaaaaaaaa';
  const gilad = owner(v, home, { name: 'Gilad', email: 'gilad@example.com' });
  const tokenIn = (m) => /\/i\/([A-Za-z0-9_-]{22})(?![A-Za-z0-9_-])/.exec(m.text)[1];

  await t.test('one email with the link, Hebrew first, then English; listed masked', async () => {
    const r = await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Noa', email: ' Noa@Gmail.com ' });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(email.sent.length, 1);
    const m = email.sent.at(-1);
    assert.equal(m.to, 'noa@gmail.com');
    const token = tokenIn(m);
    assert.deepEqual({ subject: m.subject, text: m.text }, INVITE_EMAIL('Gilad', token));
    assert.equal(m.subject, 'הזמנה לפתוח שער ב-ZigGate / You\'re invited to open a gate in ZigGate');
    assert.equal(m.text, `קיבלת הזמנה מ-Gilad לפתוח שער ב-ZigGate: https://zigdash.app/i/${token}\n${LOG_LINE.he}\n\n` +
      `Gilad invited you to open a gate in ZigGate: https://zigdash.app/i/${token}\n${LOG_LINE.en}`);
    assert.match(m.text, /work in the home or are a guest/);
    assert.ok(m.text.indexOf('קיבלת') < m.text.indexOf('invited'), 'Hebrew first');
    assert.equal(sms.sent.length, 0, 'no SMS');
    assert.equal(v.db.prepare('select contact from people_invites where id = ?').get(r.body.id).contact, 'email:noa@gmail.com');
    assert.deepEqual((await as(gilad, 'GET', `/v1/people/invites?home=${home}`)).body,
      { invites: [{ id: r.body.id, name: 'Noa', contact_masked: 'n***@g***.com', expires: r.body.expires }] });

    const other = await signIn('noa@gmail.co.il');
    assert.deepEqual(await as(other, 'POST', '/v1/people/invites/accept', { token }), { status: 410, body: { error: 'gone' } },
      'a person whose contacts don\'t include it');
    const byNumber = owner(v, 'bbbbbbbbbbbbbbbb', { phoneNumber: '+972501700001' });
    assert.equal((await as(byNumber, 'POST', '/v1/people/invites/accept', { token })).status, 410, 'nor by a number');
    const noa = await signIn('noa@gmail.com');
    assert.deepEqual(await as(noa, 'POST', '/v1/people/invites/accept', { token }), { status: 200, body: { home, role: 'member' } });
    assert.deepEqual((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Noa', email: 'noa@gmail.com' })).body, { error: 'member' });
  });

  await t.test('a person with both contacts accepts an invite to either', async () => {
    const both = people.createPerson({ email: 'dan@example.com', phoneNumber: '+972501700002' });
    const key = deviceKey();
    const phone = people.addPhone(both.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    people.approvePhone(phone.id);
    people.createSession(phone.id);
    assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Dan', number: '+972501700002' })).status, 200);
    clock += HOUR; // each hour's email caps apart: the tests below count them
    assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Dan', email: 'dan@example.com' })).status, 200);
    const byEmail = tokenIn(email.sent.at(-1));
    assert.equal((await as({ phone: phone.id, key }, 'POST', '/v1/people/invites/accept', { token: tokenIn(sms.sent.at(-1)) })).status, 200);
    assert.equal((await as({ phone: phone.id, key }, 'POST', '/v1/people/invites/accept', { token: byEmail })).status, 410,
      'accepting one revokes their invite to the other contact');
    clock += HOUR;
    assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Dan', email: 'dan@example.com' })).status, 409, 'a member by either contact');
  });

  await t.test('the email names the owner only by senderName; a name with a link names nobody', async () => {
    const H = 'cccccccccccccccc';
    const evil = owner(v, H, { name: 'Win at https://x.io', email: 'evil@example.com' });
    assert.equal((await as(evil, 'POST', '/v1/people/invites', { home: H, name: 'Go to https://y.io', email: 'tal@example.com' })).status, 200);
    const m = email.sent.at(-1);
    assert.deepEqual({ subject: m.subject, text: m.text }, INVITE_EMAIL(null, tokenIn(m)));
    assert.ok(m.text.startsWith('קיבלת הזמנה לפתוח שער ב-ZigGate: '));
    assert.ok(m.text.includes('\n\nYou\'re invited to open a gate in ZigGate: '));
    assert.ok(!m.text.includes('x.io') && !m.text.includes('y.io') && !m.subject.includes('io'), 'no owner-typed text');
  });

  await t.test('invites by email: their own invite-email: bucket, half of the email caps, failures', async () => {
    const t0 = v.db.prepare("select count(*) as n from people_signin_starts where key = 'invite-email:tal@example.com'").get().n;
    assert.equal(t0, 1, 'counted in invite-email:<address>');
    // 4 emails an hour in all, at most 2 of them invites: Tal's and this one.
    assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Rina', email: 'rina@example.com' })).status, 200);
    assert.deepEqual(await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Rina', email: 'rina@example.com' }),
      { status: 503, body: { error: 'email busy' } });
    clock += HOUR;
    for (const status of [200, 200, 503]) {
      assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Rina', email: 'rina@example.com' })).status, status);
    }
    const key = deviceKey();
    assert.equal((await call('POST', '/v1/people/signin/start', { body: { email: 'rina@example.com', devicePub: key.publicKey, notice: NOTICE.version } })).status,
      200, 'invites don\'t use up the address\'s sign-in codes');
    clock += 2 * HOUR;
    email.fail = true;
    assert.deepEqual(await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Avi', email: 'avi@example.com' }),
      { status: 503, body: { error: 'email failed' } });
    email.fail = false;
    for (const [body, error] of [[{ email: 'a..b@x.com' }, 'email'], [{}, 'contact'], [{ email: 'a@x.com', number: '+972501700009' }, 'contact']]) {
      assert.deepEqual(await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Avi', ...body }), { status: 400, body: { error } });
    }
    // Anonymous sign-in starts take at most two thirds of the 4 (2): the owners' invites keep theirs.
    clock += HOUR;
    for (const [address, status] of [['s1@x.com', 200], ['s2@x.com', 200], ['s3@x.com', 503]]) {
      expectContact(v, { email: address });
      assert.equal((await call('POST', '/v1/people/signin/start', { body: { email: address, devicePub: deviceKey().publicKey, notice: NOTICE.version } })).status,
        status, address);
    }
    assert.equal((await as(gilad, 'POST', '/v1/people/invites', { home, name: 'Avi', email: 'avi@example.com' })).status, 200, 'an invite still goes');
  });

  await t.test('with email only, an invite by number is 400 contact and no SMS goes', async () => {
    const o = owner(only.v, home, { name: 'Gilad', email: 'gilad@example.com' });
    assert.deepEqual(await as(o, 'POST', '/v1/people/invites', { home, name: 'Dan', number: '+972501700003' }, only.call),
      { status: 400, body: { error: 'contact' } });
    for (let i = 0; i < 3; i++) {
      assert.equal((await as(o, 'POST', '/v1/people/invites', { home, name: 'Dan', email: 'dan@example.com' }, only.call)).status, 200);
    }
    assert.deepEqual(await as(o, 'POST', '/v1/people/invites', { home, name: 'Dan', email: 'dan@example.com' }, only.call),
      { status: 429, body: { error: 'too many', retry_after: 3600 } }, 'the address\'s 3 invites an hour');
  });

  await t.test('without an email provider: 503 email is off', async () => {
    const off = await serve({}, { now: () => clock, sms: fakeSms() });
    try {
      const o = owner(off.v, home, { name: 'Gilad', phoneNumber: '+972501700004' });
      assert.deepEqual(await as(o, 'POST', '/v1/people/invites', { home, name: 'Dan', email: 'dan@example.com' }, off.call),
        { status: 503, body: { error: 'email is off' } });
    } finally { await off.stop(); }
  });

  await t.test('deleting an email-only person revokes their open invites', async () => {
    const H = 'dddddddddddddddd';
    const o = owner(v, H, { name: 'Gilad', phoneNumber: '+972501700005' });
    clock += DAY;
    assert.equal((await as(o, 'POST', '/v1/people/invites', { home: H, name: 'Lia', email: 'lia@example.com' })).status, 200);
    clock += DAY; // the person's sign-in after the invite email
    const lia = await signIn('lia@example.com');
    assert.equal((await as(lia, 'DELETE', '/v1/people/me')).status, 200);
    assert.equal(v.db.prepare("select count(*) as n from people_invites where contact = 'email:lia@example.com' and revoked_at is null").get().n, 0);
  });
});
