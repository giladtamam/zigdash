// ZigGate people (people.mjs): the store, signed requests and sessions, and
// the /v1/people/ routes. No broker needed: the verifier's public routes are
// served here without start(), a Home and its relay phone login written
// straight into its database. The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { EMAIL_RE, contact, contactKey, contactsOf, maskContact, normaliseEmail, signedText } from '../people.mjs';

const DAY = 86400000;
const nonce = () => crypto.randomBytes(12).toString('base64url');

/** A device key pair: the raw public key in base64url, and a signer. */
function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

test('ZigGate people', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms' }, { now: () => clock });
  const people = v.people;
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  const port = server.address().port;

  // A Home with one relay phone login, as /v1/homes leaves them.
  const home = crypto.randomBytes(8).toString('hex');
  const login = { username: `phone-${home}-abcdef`, password: crypto.randomBytes(24).toString('base64url') };
  const salt = crypto.randomBytes(16);
  v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, 'x', clock);
  offerPeople(v, home);
  v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
    .run(login.username, home, `${salt.toString('hex')}:${crypto.scryptSync(login.password, salt, 32).toString('hex')}`, clock);
  const basic = (c) => ({ Authorization: `Basic ${Buffer.from(`${c.username}:${c.password}`).toString('base64')}` });

  /** A signed person with one approved phone and a session. */
  const signUp = (number, name = 'Dana') => {
    const person = people.createPerson({ name, phoneNumber: number });
    const key = deviceKey();
    const phone = people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    people.approvePhone(phone.id);
    const session = people.createSession(phone.id);
    return { person, phone, key, session };
  };
  const sign = (who, method, path, body = '', o = {}) => {
    const time = String(o.time ?? Math.floor(clock / 1000));
    const n = o.nonce ?? nonce();
    const sig = crypto.sign(null, Buffer.from(signedText(method, path, time, n, Buffer.from(body))), (o.key ?? who.key).privateKey);
    return { 'X-ZD-Phone': who.phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': n, 'X-ZD-Sig': sig.toString('base64url') };
  };
  const call = async (method, path, { body = '', headers = {} } = {}) => {
    const res = await fetch(`http://127.0.0.1:${port}${path}`, { method, headers: { 'Content-Type': 'application/json', ...headers }, body: body || undefined });
    return { status: res.status, body: await res.json() };
  };
  /** Checks a request the way the routes do, without one. */
  const check = (headers, method = 'POST', path = '/v1/people/check', body = '') =>
    people.verify({ method, path, body: Buffer.from(body), headers: Object.fromEntries(Object.entries(headers).map(([k, x]) => [k.toLowerCase(), x])) });

  await t.test('a valid signed request gives the person, phone and Homes', () => {
    const a = signUp('+972500000001');
    people.addToHome(a.person.id, home, 'member');
    const r = check(sign(a, 'POST', '/v1/people/check', '{"x":1}'), 'POST', '/v1/people/check', '{"x":1}');
    assert.equal(r.ok, true, r.reason);
    assert.equal(r.person.id, a.person.id);
    assert.equal(r.phone.id, a.phone.id);
    assert.deepEqual(r.homes.map((h) => ({ ...h })), [{ home, role: 'member' }]);
  });

  await t.test('a signature by another phone\'s key is refused', () => {
    const a = signUp('+972500000002');
    const other = deviceKey();
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { key: other })).reason, 'signature');
  });

  await t.test('a body changed after signing is refused; so are another path or method', () => {
    const a = signUp('+972500000003');
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '{"x":1}'), 'POST', '/v1/people/check', '{"x":2}').reason, 'signature');
    assert.equal(check(sign(a, 'POST', '/v1/people/other')).reason, 'signature');
    assert.equal(check(sign(a, 'DELETE', '/v1/people/check')).reason, 'signature');
  });

  await t.test('a time more than 60 s off is refused, either way', () => {
    const a = signUp('+972500000004');
    const s = Math.floor(clock / 1000);
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { time: s - 61 })).reason, 'time');
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { time: s + 61 })).reason, 'time');
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { time: s - 59 })).ok, true);
  });

  await t.test('a nonce seen in the last 5 minutes is refused; another phone may use it', () => {
    const a = signUp('+972500000005');
    const b = signUp('+972500000006');
    const n = nonce();
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { nonce: n })).ok, true);
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { nonce: n })).reason, 'replay');
    clock += 30000;
    assert.equal(check(sign(a, 'POST', '/v1/people/check', '', { nonce: n })).reason, 'replay');
    assert.equal(check(sign(b, 'POST', '/v1/people/check', '', { nonce: n })).ok, true);
  });

  await t.test('bad headers and an unknown phone are refused', () => {
    const a = signUp('+972500000007');
    assert.equal(check({ ...sign(a, 'POST', '/v1/people/check'), 'X-ZD-Nonce': 'short' }).reason, 'headers');
    assert.equal(check({}).reason, 'headers');
    assert.equal(check({ ...sign(a, 'POST', '/v1/people/check'), 'X-ZD-Phone': '0123456789abcdef' }).reason, 'unknown_phone');
  });

  await t.test('a pending phone is refused until approved', () => {
    const person = people.createPerson({ name: 'Noa', phoneNumber: '+972500000008' });
    const key = deviceKey();
    const phone = people.addPhone(person.id, { publicKey: key.publicKey, model: 'iPhone' });
    people.createSession(phone.id);
    const who = { phone, key };
    assert.equal(check(sign(who, 'POST', '/v1/people/check')).reason, 'pending');
    assert.equal(people.approvePhone(phone.id), true);
    assert.equal(check(sign(who, 'POST', '/v1/people/check')).ok, true);
  });

  await t.test('a session ends 90 days after its last use, and is renewed on use', () => {
    const a = signUp('+972500000009');
    clock += 89 * DAY;
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true, 'day 89');
    clock += 89 * DAY;
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true, 'renewed: 89 days after the last use');
    clock += 90 * DAY + 1000;
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'expired');
    assert.equal(people.renewSession(a.session.id), false, 'an expired session is not renewed');
    people.createSession(a.phone.id);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true, 'a new sign-in');
  });

  await t.test('revoking a phone ends its sessions at once; the person\'s other phones go on', () => {
    const a = signUp('+972500000010');
    const key = deviceKey();
    const tablet = people.addPhone(a.person.id, { publicKey: key.publicKey, model: 'Tab' });
    people.approvePhone(tablet.id);
    people.createSession(tablet.id);
    const b = { phone: tablet, key };
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true);
    assert.equal(people.revokePhone(a.phone.id), true);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'revoked');
    const oldKey = deviceKey();
    const old = people.addPhone(a.person.id, { publicKey: oldKey.publicKey, model: 'Old phone' });
    people.revokePhone(old.id);
    const gone = people.phone(old.id);
    assert.equal(gone.model, null, 'the model goes');
    assert.equal(gone.public_key, old.public_key, 'the key stays, so the device is refused at sign-in');
    assert.equal(people.phoneByKey(oldKey.publicKey).id, old.id);
    assert.equal(check(sign(b, 'POST', '/v1/people/check')).ok, true);
    assert.throws(() => people.createSession(a.phone.id), /no such phone/);
    assert.equal(people.approvePhone(a.phone.id), false);
  });

  await t.test('revoking a person ends all their sessions', () => {
    const a = signUp('+972500000011');
    const key = deviceKey();
    const tablet = people.addPhone(a.person.id, { publicKey: key.publicKey, model: 'Tab' });
    people.approvePhone(tablet.id);
    people.createSession(tablet.id);
    const b = { phone: tablet, key };
    assert.equal(people.revokePerson(a.person.id), 2);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'revoked');
    assert.equal(check(sign(b, 'POST', '/v1/people/check')).reason, 'revoked');
  });

  await t.test('signing in twice in the same millisecond keeps the newer session', () => {
    const a = signUp('+972500000019');
    people.createSession(a.phone.id);
    people.createSession(a.phone.id);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true);
  });

  await t.test('signout ends the signing phone\'s session only, pending phones too', async () => {
    const a = signUp('+972500009021');
    const other = people.addPhone(a.person.id, { publicKey: deviceKey().publicKey, model: 'Tab' });
    people.approvePhone(other.id);
    const otherSession = people.createSession(other.id);
    const r = await call('POST', '/v1/people/signout', { headers: sign(a, 'POST', '/v1/people/signout') });
    assert.deepEqual(r, { status: 200, body: { signed_out: true } });
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'revoked');
    assert.equal(v.db.prepare('select revoked_at from people_sessions where id = ?').get(otherSession.id).revoked_at, null, 'the other phone stays');
    assert.deepEqual(await call('POST', '/v1/people/signout', { headers: sign(a, 'POST', '/v1/people/signout') }), { status: 401, body: { error: 'revoked' } });
    assert.equal((await call('POST', '/v1/people/signout')).status, 401, 'unsigned');
    const p = people.createPerson({ name: 'Pen', phoneNumber: '+972500009022' });
    const key = deviceKey();
    const phone = people.addPhone(p.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    const session = people.createSession(phone.id);
    const pending = { person: p, phone, key, session };
    assert.equal((await call('POST', '/v1/people/signout', { headers: sign(pending, 'POST', '/v1/people/signout') })).status, 200, 'a pending phone');
  });

  await t.test('a body over 32 KiB answers 413', async () => {
    const a = signUp('+972500000020');
    const body = JSON.stringify({ home, pad: 'x'.repeat(40000) });
    const r = await call('POST', '/v1/people/owner', { body, headers: sign(a, 'POST', '/v1/people/owner', body) });
    assert.equal(r.status, 413);
  });

  await t.test('a revoked session and a phone without one are refused', () => {
    const a = signUp('+972500000012');
    assert.equal(people.revokeSession(a.session.id), true);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'revoked');
    const key = deviceKey();
    const phone = people.addPhone(a.person.id, { publicKey: key.publicKey, model: 'Tab' });
    people.approvePhone(phone.id);
    assert.equal(check(sign({ phone, key }, 'POST', '/v1/people/check')).reason, 'no_session');
  });

  await t.test('the store refuses bad people and keys', () => {
    assert.throws(() => people.createPerson({ name: 'X', phoneNumber: '0500000000' }), /E\.164/);
    assert.throws(() => people.createPerson({ name: '', phoneNumber: '+972500000013' }), /name/);
    assert.throws(() => people.createPerson({ name: 'X', phoneNumber: '+972500000001' }), /taken/);
    const p = people.createPerson({ name: 'Ori', phoneNumber: '+972500000013' });
    assert.throws(() => people.addPhone(p.id, { publicKey: 'AAAA', model: 'x' }), /Ed25519/);
    const key = deviceKey();
    people.addPhone(p.id, { publicKey: key.publicKey, model: 'x' });
    assert.throws(() => people.addPhone(p.id, { publicKey: key.publicKey, model: 'x' }), /in use/);
    assert.throws(() => people.addToHome(p.id, home, 'admin'), /role/);
  });

  await t.test('POST /v1/people/owner: needs the Home\'s phone login, works once', async () => {
    const owner = signUp('+972500000014');
    const other = signUp('+972500000015');
    const body = JSON.stringify({ home });
    const unsigned = await call('POST', '/v1/people/owner', { body, headers: basic(login) });
    assert.equal(unsigned.status, 401);
    const noLogin = await call('POST', '/v1/people/owner', { body, headers: sign(owner, 'POST', '/v1/people/owner', body) });
    assert.equal(noLogin.status, 401);
    assert.equal(noLogin.body.error, 'not a phone of this home');
    const wrongLogin = await call('POST', '/v1/people/owner', { body, headers: { ...sign(owner, 'POST', '/v1/people/owner', body), ...basic({ ...login, password: 'wrong' }) } });
    assert.equal(wrongLogin.status, 401);
    assert.deepEqual(people.homesOf(owner.person.id), []);

    const claimed = await call('POST', '/v1/people/owner', { body, headers: { ...sign(owner, 'POST', '/v1/people/owner', body), ...basic(login) } });
    assert.equal(claimed.status, 200);
    assert.deepEqual(people.homesOf(owner.person.id).map((h) => ({ ...h })), [{ home, role: 'owner' }]);

    const again = await call('POST', '/v1/people/owner', { body, headers: { ...sign(other, 'POST', '/v1/people/owner', body), ...basic(login) } });
    assert.equal(again.status, 409);
    assert.equal(again.body.error, 'owned');
    const twice = await call('POST', '/v1/people/owner', { body, headers: { ...sign(owner, 'POST', '/v1/people/owner', body), ...basic(login) } });
    assert.equal(twice.status, 409);
    assert.deepEqual(people.homesOf(other.person.id), []);
    assert.throws(() => people.addToHome(owner.person.id, home, 'member'), /owner/, 'an owner is not quietly demoted');

    const badBody = JSON.stringify({ home: 'nope' });
    assert.equal((await call('POST', '/v1/people/owner', { body: badBody, headers: { ...sign(other, 'POST', '/v1/people/owner', badBody), ...basic(login) } })).status, 400);
  });

  await t.test('DELETE /v1/people/me: a member is deleted with everything', async () => {
    const a = signUp('+972500000016');
    people.addToHome(a.person.id, home, 'member');
    const headers = sign(a, 'DELETE', '/v1/people/me');
    const gone = await call('DELETE', '/v1/people/me', { headers });
    assert.equal(gone.status, 200);
    assert.equal(people.person(a.person.id), null);
    assert.equal(people.phone(a.phone.id), null);
    assert.deepEqual(people.homesOf(a.person.id), []);
    const left = (table, column, value) => v.db.prepare(`select count(*) as n from ${table} where ${column} = ?`).get(value).n;
    assert.equal(left('people_sessions', 'phone', a.phone.id), 0);
    assert.equal(left('people_nonces', 'phone', a.phone.id), 0);
    assert.equal(left('people_homes', 'person', a.person.id), 0);
    const after = await call('DELETE', '/v1/people/me', { headers: sign(a, 'DELETE', '/v1/people/me') });
    assert.equal(after.status, 401);
    assert.equal(after.body.error, 'unknown_phone');
  });

  await t.test('a number deleted lately signs in pending, and still claims its Home with the Home\'s login', async () => {
    const a = signUp('+972500000025');
    assert.equal((await call('DELETE', '/v1/people/me', { headers: sign(a, 'DELETE', '/v1/people/me') })).status, 200);
    assert.equal(people.deletedLately('+972500000025'), true);
    // Back as sign-in leaves them: a new person, their phone pending, in no Home.
    const person = people.createPerson({ phoneNumber: '+972500000025' });
    const key = deviceKey();
    const phone = people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    people.createSession(phone.id);
    const back = { person, phone, key };
    assert.deepEqual(await call('DELETE', '/v1/people/me', { headers: sign(back, 'DELETE', '/v1/people/me') }), { status: 403, body: { error: 'pending' } });
    const theirs = crypto.randomBytes(8).toString('hex');
    const theirLogin = { username: `phone-${theirs}-abcdef`, password: crypto.randomBytes(24).toString('base64url') };
    const s = crypto.randomBytes(16);
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(theirs, 'y', clock);
    offerPeople(v, theirs);
    v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
      .run(theirLogin.username, theirs, `${s.toString('hex')}:${crypto.scryptSync(theirLogin.password, s, 32).toString('hex')}`, clock);
    const body = JSON.stringify({ home: theirs });
    assert.equal((await call('POST', '/v1/people/owner', { body, headers: sign(back, 'POST', '/v1/people/owner', body) })).status, 401, 'not without the login');
    const claimed = await call('POST', '/v1/people/owner', { body, headers: { ...sign(back, 'POST', '/v1/people/owner', body), ...basic(theirLogin) } });
    assert.deepEqual(claimed, { status: 200, body: { home: theirs, role: 'owner' } });
    assert.equal(people.phoneIn(people.phone(phone.id), theirs), 'approved');
    // A pending phone of a person in a Home waits for that Home's owner, login or not.
    const member = signUp('+972500000026');
    people.addToHome(member.person.id, home, 'member');
    const k2 = deviceKey();
    const later = { phone: people.addPhone(member.person.id, { publicKey: k2.publicKey, model: 'Tab' }), key: k2 };
    people.createSession(later.phone.id);
    assert.deepEqual(await call('POST', '/v1/people/owner', { body, headers: { ...sign(later, 'POST', '/v1/people/owner', body), ...basic(theirLogin) } }),
      { status: 401, body: { error: 'pending' } });
    assert.deepEqual(people.verify({ method: 'POST', path: '/x', body: Buffer.alloc(0),
      headers: Object.fromEntries(Object.entries(sign(back, 'POST', '/x')).map(([k, x]) => [k.toLowerCase(), x])) }).whole, true);
  });

  await t.test('a signed route refuses a replayed request', async () => {
    const a = signUp('+972500000017');
    // Taken (its nonce kept), then refused for its body: the same request again is a replay.
    const body = JSON.stringify({});
    const headers = sign(a, 'POST', '/v1/people/owner', body);
    assert.equal((await call('POST', '/v1/people/owner', { body, headers })).status, 400);
    const replay = await call('POST', '/v1/people/owner', { body, headers });
    assert.equal(replay.status, 401);
    assert.equal(replay.body.error, 'replay');
  });

  await t.test('a deleted Home takes its memberships with it', async () => {
    const other = crypto.randomBytes(8).toString('hex');
    const a = signUp('+972500000018');
    people.addToHome(a.person.id, other, 'member');
    people.dropHome(other);
    assert.deepEqual(people.homesOf(a.person.id), []);
  });

  await t.test('revoking a person makes their phones pending; a new session waits for approval', () => {
    const a = signUp('+972500000021');
    assert.equal(people.revokePerson(a.person.id), 1);
    assert.ok(people.person(a.person.id).revoked_at, 'marked revoked');
    assert.equal(people.phone(a.phone.id).approved, 0);
    people.createSession(a.phone.id);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'pending');
    assert.equal(people.approvePhone(a.phone.id), true);
    assert.equal(people.person(a.person.id).revoked_at, null, 'approving lifts the revoke');
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true);
  });

  await t.test('revoking a phone leaves it unapproved', () => {
    const a = signUp('+972500000022');
    people.revokePhone(a.phone.id);
    assert.equal(people.phone(a.phone.id).approved, 0);
  });

  await t.test('a pending or revoked phone stores no nonce, and its request may be sent again', () => {
    const a = signUp('+972500000023');
    const key = deviceKey();
    const b = { phone: people.addPhone(a.person.id, { publicKey: key.publicKey, model: 'Tab' }), key };
    people.createSession(b.phone.id);
    const nonces = () => v.db.prepare('select count(*) as n from people_nonces where phone in (?, ?)').get(a.phone.id, b.phone.id).n;
    const pending = sign(b, 'POST', '/v1/people/check');
    assert.equal(check(pending).reason, 'pending');
    assert.equal(nonces(), 0);
    people.approvePhone(b.phone.id);
    assert.equal(check(pending).ok, true, 'the same request once approved');
    people.revokePhone(a.phone.id);
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).reason, 'revoked');
    assert.equal(nonces(), 1, 'only the accepted one');
  });

  await t.test('a phone may sign 30 requests a minute, then 429', async () => {
    const a = signUp('+972500000024');
    for (let i = 0; i < 30; i++) assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true, `request ${i + 1}`);
    const over = check(sign(a, 'POST', '/v1/people/check'));
    assert.deepEqual([over.ok, over.status, over.reason], [false, 429, 'too_many']);
    const r = await call('DELETE', '/v1/people/me', { headers: sign(a, 'DELETE', '/v1/people/me') });
    assert.deepEqual(r, { status: 429, body: { error: 'too_many' } });
    assert.ok(people.person(a.person.id), 'nothing done');
    clock += 60000;
    assert.equal(check(sign(a, 'POST', '/v1/people/check')).ok, true, 'a minute later');
  });
});

test('contacts: emails, keys, masks', () => {
  for (const ok of ['noa@gmail.com', 'a.b+c_d%e-f@x.co.il', 'a@b-c.io', '1@2.3a']) assert.equal(normaliseEmail(ok), ok, ok);
  assert.equal(normaliseEmail('  Noa@GMail.com '), 'noa@gmail.com', 'lower-cased and trimmed');
  assert.equal(normaliseEmail('n.o.a@gmail.com'), 'n.o.a@gmail.com', 'no Gmail dot rewriting');
  for (const bad of ['a..b@x.com', '.a@x.com', 'a.@x.com', 'a@x..com', 'a@x', 'a@-x.com', 'a@x-.com', '@x.com', 'a b@x.com',
    'a@x.com.', `${'a'.repeat(65)}@x.com`, `a@${'b'.repeat(64)}.com`, 'a"b@x.com', 'a@x.com\nb', 42, null]) {
    assert.equal(normaliseEmail(bad), null, String(bad));
  }
  const long = `${'a'.repeat(64)}@${['b'.repeat(63), 'c'.repeat(63), 'd'.repeat(59)].join('.')}.io`;
  assert.equal(long.length, 255);
  assert.ok(EMAIL_RE.test(long), 'the regex takes it');
  assert.equal(normaliseEmail(long), null, 'longer than 254');
  assert.equal(normaliseEmail(long.slice(1)), long.slice(1), '254');

  assert.equal(contactKey({ kind: 'email', value: 'noa@gmail.com' }), 'email:noa@gmail.com');
  assert.equal(contactKey({ kind: 'sms', value: '+972501234567' }), '+972501234567', 'a number is its own key');
  assert.deepEqual(contactsOf({ email: 'noa@gmail.com', phone_number: '+972501234567' }).map((c) => c.key),
    ['email:noa@gmail.com', '+972501234567']);
  assert.deepEqual(contactsOf({ email: null, phone_number: '+972501234567' }).map((c) => c.kind), ['sms']);

  assert.equal(maskContact(contact('email', 'noa@gmail.com')), 'n***@g***.com');
  assert.equal(maskContact(contact('email', '_x@1mail.co.il')), '****@1***.il');
  assert.equal(maskContact(contact('email', 'a@b.c.org')), 'a***@b***.org');
  assert.equal(maskContact(contact('email', '%a@x.com')), '****@x***.com', 'not a letter or digit: *');
  assert.equal(maskContact(contact('sms', '+972501234567'), (n) => `${n.slice(0, 6)}*`), '+97250*', 'a number by the site\'s mask');
});

test('a person by email: made, found, deleted', () => {
  let clock = Date.UTC(2026, 11, 1);
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' }, { now: () => clock });
  const people = v.people;
  assert.throws(() => people.createPerson({}), /a phone number or an email address/);
  assert.throws(() => people.createPerson({ email: 'Noa@gmail.com' }), /email/, 'normalised first');
  assert.throws(() => people.createPerson({ email: 'a..b@x.com' }), /email/);
  const noa = people.createPerson({ email: 'noa@gmail.com' });
  assert.equal(noa.phone_number, null);
  assert.throws(() => people.createPerson({ email: 'noa@gmail.com' }), /email taken/);
  assert.equal(people.personByContact(contact('email', 'noa@gmail.com')).id, noa.id);
  assert.equal(people.personByContact(contact('email', 'dan@gmail.com')), null);
  // Both, and two without an email: the unique index takes many nulls.
  const both = people.createPerson({ email: 'dan@gmail.com', phoneNumber: '+972501111111' });
  people.createPerson({ phoneNumber: '+972501111112' });
  people.createPerson({ phoneNumber: '+972501111113' });
  assert.equal(people.personByContact(contact('sms', '+972501111111')).id, both.id);
  assert.equal(people.personByContact(contact('email', 'dan@gmail.com')).id, both.id);

  // Deleted with every onDelete hook in place (invites, moves and the audit, presses, links).
  people.addToHome(noa.id, 'aaaaaaaaaaaaaaaa', 'member');
  assert.equal(people.deletePerson(noa.id), 'deleted');
  assert.equal(people.personByContact(contact('email', 'noa@gmail.com')), null);
  assert.equal(people.deletedLately('email:noa@gmail.com'), true, 'deleted lately by email');
  assert.equal(people.deletedLately('noa@gmail.com'), false, 'by its key only');
  assert.equal(v.db.prepare('select count(*) as n from people_deleted').get().n, 1, 'one hash, none for the missing number');
  assert.equal(people.deletePerson(both.id), 'deleted');
  assert.equal(v.db.prepare('select count(*) as n from people_deleted').get().n, 3, 'one per contact');
  assert.equal(people.deletedLately('+972501111111'), true);
  assert.equal(people.deletedLately('email:dan@gmail.com'), true);
  clock += 31 * DAY;
  assert.equal(people.deletedLately('email:noa@gmail.com'), false, 'after 30 days');
  return v.stop();
});
