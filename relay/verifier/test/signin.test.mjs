// ZigGate people: SMS sign-in (signin.mjs) with the fake SMS provider. No
// broker and nothing sent anywhere: the verifier's public routes are served
// here without start(). The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, SMS_TEXT, contactOf, fakeSms, normaliseNumber } from '../signin.mjs';

const MINUTE = 60000, HOUR = 3600000;

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

/** Another verifier with [env] on 127.0.0.1, and a sign-in start against it from [ip] (X-Forwarded-For). */
async function serve(env, hooks) {
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms', ...env }, hooks);
  const srv = http.createServer((req, res) => { v.handle(req, res); });
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const start = async (number, ip) => {
    const res = await fetch(`http://127.0.0.1:${srv.address().port}/v1/people/signin/start`, {
      method: 'POST', headers: ip ? { 'X-Forwarded-For': ip } : {},
      body: JSON.stringify({ number, devicePub: deviceKey().publicKey, notice: NOTICE.version }),
    });
    return { status: res.status, body: await res.json() };
  };
  return { v, start, port: srv.address().port, stop: async () => { await new Promise((r) => srv.close(r)); await v.stop(); } };
}

test('SMS sign-in', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms' }, { now: () => clock, sms });
  const people = v.people;
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  const port = server.address().port;

  let lastIp = 0;
  const someIp = () => `198.51.100.${++lastIp}`;
  const call = async (method, path, body, ip = someIp()) => {
    const res = await fetch(`http://127.0.0.1:${port}${path}`, {
      method, headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': ip }, body: body ? JSON.stringify(body) : undefined,
    });
    return { status: res.status, body: await res.json() };
  };
  const start = (number, key, o = {}) =>
    call('POST', '/v1/people/signin/start', { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version, ...o.body }, o.ip);
  const verify = (number, code, key) => call('POST', '/v1/people/signin/verify', { number, code, devicePub: key.publicKey });
  const wrong = (code) => String((Number(code) + 1) % 1000000).padStart(6, '0');
  /** A signed request checked the way the signed routes do. */
  const check = (phoneId, key) => {
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText('POST', '/v1/people/check', time, nonce, Buffer.alloc(0))), key.privateKey);
    return people.verify({ method: 'POST', path: '/v1/people/check', body: Buffer.alloc(0),
      headers: { 'x-zd-phone': phoneId, 'x-zd-time': time, 'x-zd-nonce': nonce, 'x-zd-sig': sig.toString('base64url') } });
  };

  await t.test('GET /v1/people/notice gives the text and its version', async () => {
    const r = await call('GET', '/v1/people/notice');
    assert.equal(r.status, 200);
    assert.deepEqual(r.body, { text: NOTICE.text, version: NOTICE.version });
  });

  await t.test('the code arrives by SMS and signs in; the first phone is approved', async () => {
    const number = '+972500000001', key = deviceKey();
    const s = await start(number, key);
    assert.deepEqual(s, { status: 200, body: { ok: true } });
    const code = sms.lastCode(number);
    assert.match(code, /^[0-9]{6}$/);
    assert.equal(sms.sent.at(-1).number, number);
    assert.equal(sms.sent.at(-1).text, `ZigGate code ${code}. Never share it.\n@relay.zigdash.app #${code}`);
    assert.equal(sms.sent.at(-1).text, SMS_TEXT(code));
    const r = await verify(number, code, key);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.pending, false);
    const person = people.personByNumber(number);
    assert.equal(r.body.person, person.id);
    assert.equal(people.phone(r.body.phone).person, person.id);
    assert.equal(check(r.body.phone, key).ok, true, 'the session signs requests');
    const stored = v.db.prepare('select * from people_codes').all();
    assert.ok(stored.every((c) => !JSON.stringify(c).includes(code)), 'only a hash of the code is kept');
  });

  await t.test('a second phone of the same person is pending', async () => {
    const number = '+972500000001', key = deviceKey();
    await start(number, key);
    const r = await verify(number, sms.lastCode(number), key);
    assert.equal(r.status, 200);
    assert.equal(r.body.pending, true);
    assert.equal(r.body.person, people.personByNumber(number).id);
    assert.equal(check(r.body.phone, key).reason, 'pending');
    assert.equal(people.phonesOf(r.body.person).length, 2);
  });

  await t.test('the same phone signing in again keeps its phone', async () => {
    const number = '+972500000002', key = deviceKey();
    await start(number, key);
    const first = await verify(number, sms.lastCode(number), key);
    await start(number, key);
    const again = await verify(number, sms.lastCode(number), key);
    assert.equal(again.status, 200);
    assert.deepEqual(again.body, first.body);
  });

  await t.test('a code is single use', async () => {
    const number = '+972500000003', key = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    assert.equal((await verify(number, code, key)).status, 200);
    const reuse = await verify(number, code, key);
    assert.equal(reuse.status, 401);
    assert.equal(reuse.body.error, 'code');
  });

  await t.test('five wrong codes kill the code', async () => {
    const number = '+972500000004', key = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    for (let i = 0; i < 4; i++) assert.equal((await verify(number, wrong(code), key)).status, 401);
    assert.equal((await verify(number, '12345', key)).status, 401, 'not six digits: a wrong try too');
    const dead = await verify(number, code, key);
    assert.equal(dead.status, 401);
    assert.equal(dead.body.error, 'code');
    assert.equal(people.personByNumber(number), null);
  });

  await t.test('four wrong codes leave the right one working', async () => {
    const number = '+972500000005', key = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    for (let i = 0; i < 4; i++) assert.equal((await verify(number, wrong(code), key)).status, 401);
    assert.equal((await verify(number, code, key)).status, 200);
  });

  await t.test('a code expires after 10 minutes', async () => {
    const number = '+972500000006', key = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    clock += 10 * MINUTE;
    const r = await verify(number, code, key);
    assert.equal(r.status, 401);
    assert.equal(r.body.error, 'code');
    await start(number, key);
    clock += 10 * MINUTE - 1000;
    assert.equal((await verify(number, sms.lastCode(number), key)).status, 200, 'just within 10 minutes');
  });

  await t.test('a new start replaces the last code', async () => {
    const number = '+972500000007', key = deviceKey();
    await start(number, key);
    const old = sms.lastCode(number);
    let fresh;
    do { await start(number, key); fresh = sms.lastCode(number); } while (fresh === old); // 1 in a million
    assert.equal((await verify(number, old, key)).status, 401);
    assert.equal((await verify(number, fresh, key)).status, 200);
    clock += HOUR;
  });

  await t.test('verify needs the devicePub given at start', async () => {
    const number = '+972500000008', key = deviceKey(), other = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    const r = await verify(number, code, other);
    assert.equal(r.status, 401);
    assert.equal(r.body.error, 'code', 'the same answer as a wrong code: a guess learns nothing');
    assert.equal(people.personByNumber(number), null);
    assert.equal((await verify(number, code, key)).status, 200, 'the code stays for the phone that asked');
  });

  await t.test('another devicePub uses up a try: five kill the code', async () => {
    const number = '+972500000020', key = deviceKey(), other = deviceKey();
    await start(number, key);
    const code = sms.lastCode(number);
    for (let i = 0; i < 5; i++) assert.equal((await verify(number, code, other)).status, 401);
    assert.equal((await verify(number, code, key)).status, 401);
    clock += HOUR;
  });

  await t.test('a device key in use by another person is refused', async () => {
    const a = '+972500000009', b = '+972500000010', key = deviceKey();
    await start(a, key);
    assert.equal((await verify(a, sms.lastCode(a), key)).status, 200);
    await start(b, key);
    const r = await verify(b, sms.lastCode(b), key);
    assert.equal(r.status, 409);
    assert.equal(r.body.error, 'device in use');
    assert.equal(people.personByNumber(b), null, 'nobody is created');
  });

  await t.test('a revoked key is refused; a new phone after a revoke is pending', async () => {
    const number = '+972500000017', key = deviceKey();
    await start(number, key);
    const first = await verify(number, sms.lastCode(number), key);
    people.revokePhone(first.body.phone);
    await start(number, key);
    const again = await verify(number, sms.lastCode(number), key);
    assert.equal(again.status, 409);
    assert.equal(again.body.error, 'device revoked');
    const next = deviceKey();
    await start(number, next);
    const r = await verify(number, sms.lastCode(number), next);
    assert.equal(r.status, 200);
    assert.equal(r.body.pending, true);
    clock += HOUR;
  });

  await t.test('expired codes are not kept', async () => {
    const number = '+972500000018', key = deviceKey();
    await start(number, key);
    clock += 10 * MINUTE;
    await start('+972500000019', deviceKey());
    assert.equal(v.db.prepare('select count(*) as n from people_codes where contact = ?').get(number).n, 0);
  });

  await t.test('a number per hour: 3 codes, then 429 with retry_after', async () => {
    const number = '+972500000011', key = deviceKey();
    for (let i = 0; i < 3; i++) assert.equal((await start(number, key)).status, 200);
    const sent = sms.sent.length;
    const r = await start(number, key);
    assert.equal(r.status, 429);
    assert.equal(r.body.retry_after, 3600);
    assert.equal(sms.sent.length, sent, 'no SMS over the limit');
    clock += 30 * MINUTE;
    assert.equal((await start(number, key)).body.retry_after, 1800);
    clock += 30 * MINUTE;
    assert.equal((await start(number, key)).status, 200, 'an hour later');
  });

  await t.test('a number per day: 10 codes, then 429 until a day after the first', async () => {
    const number = '+972500000012', key = deviceKey();
    const first = clock;
    for (let i = 0; i < 10; i++) {
      assert.equal((await start(number, key)).status, 200, `code ${i + 1}`);
      clock += 21 * MINUTE; // 3 an hour at most
    }
    const r = await start(number, key);
    assert.equal(r.status, 429);
    assert.equal(r.body.retry_after, Math.ceil((first + 24 * HOUR - clock) / 1000));
    clock = first + 24 * HOUR;
    assert.equal((await start(number, key)).status, 200);
  });

  await t.test('a client address: 10 starts an hour, then 429 with retry_after', async () => {
    clock += 24 * HOUR; // every number's own limits clear
    const ip = '203.0.113.7', key = deviceKey();
    for (let i = 0; i < 10; i++) assert.equal((await start(`+97250000000${i}`, key, { ip })).status, 200);
    const r = await start('+972500000000', key, { ip });
    assert.equal(r.status, 429);
    assert.equal(r.body.retry_after, 3600);
    assert.equal((await start('+972500000000', key)).status, 200, 'another address');
    clock += HOUR;
    assert.equal((await start('+972500000001', key, { ip })).status, 200, 'an hour later');
  });

  await t.test('a number outside the prefixes is refused, and nothing is sent', async () => {
    const sent = sms.sent.length;
    for (const number of ['+15550000001', '0400000001', '+972', 42, '+972400000001', '+97250000001', '+9725000000011',
      '+972-3-5000000', '972500000001', '+44500000001']) {
      const r = await start(number, deviceKey());
      assert.equal(r.status, 400, String(number));
      assert.equal(r.body.error, 'number');
    }
    assert.equal(sms.sent.length, sent);
  });

  await t.test('local and +972 0 numbers are read as +9725…', async () => {
    assert.equal(normaliseNumber('0500000021'), '+972500000021');
    assert.equal(normaliseNumber('+972 050-000-0022'), '+972500000022');
    assert.equal(normaliseNumber('+97205 0000 0023'), '+972500000023');
    assert.equal(normaliseNumber('+972500000024'), '+972500000024');
    assert.equal(normaliseNumber('0300000001'), null, 'a landline');
    const key = deviceKey();
    assert.equal((await start('050-000-0021', key)).status, 200);
    assert.equal(sms.sent.at(-1).number, '+972500000021');
    const r = await verify('0500000021', sms.lastCode('+972500000021'), key);
    assert.equal(r.status, 200);
    assert.equal(people.person(r.body.person).phone_number, '+972500000021');
    assert.equal((await verify('+1555', '123456', key)).status, 401, 'a number that can\'t be one: the same answer as a wrong code');
  });

  await t.test('a removed person signs in again pending: the same phone and a new one', async () => {
    const number = '+972500000025', key = deviceKey();
    await start(number, key);
    const first = await verify(number, sms.lastCode(number), key);
    assert.equal(first.body.pending, false);
    assert.equal(check(first.body.phone, key).ok, true);
    people.revokePerson(first.body.person);
    assert.equal(check(first.body.phone, key).reason, 'revoked');
    await start(number, key);
    const again = await verify(number, sms.lastCode(number), key);
    assert.equal(again.status, 200);
    assert.deepEqual(again.body, { ...first.body, pending: true });
    assert.equal(check(again.body.phone, key).reason, 'pending', 'can\'t act until approved');
    const next = deviceKey();
    await start(number, next);
    const other = await verify(number, sms.lastCode(number), next);
    assert.equal(other.body.pending, true);
    assert.equal(check(other.body.phone, next).reason, 'pending');
    assert.equal(people.approvePhone(again.body.phone), true);
    assert.equal(check(again.body.phone, key).ok, true, 'once approved');
    assert.equal(people.person(first.body.person).revoked_at, null);
    clock += HOUR;
  });

  await t.test('an IPv6 client is counted by its /64', async () => {
    const key = deviceKey();
    for (let i = 0; i < 10; i++) {
      assert.equal((await start(`+97250000003${i}`, key, { ip: `2001:db8:1:2::${i + 1}` })).status, 200);
    }
    const r = await start('+972500000040', key, { ip: '2001:db8:1:2:ffff:1:2:3' });
    assert.equal(r.status, 429, 'another address in the same /64');
    assert.equal((await start('+972500000040', key, { ip: '2001:db8:1:3::1' })).status, 200, 'another /64');
    clock += HOUR;
  });

  await t.test('a notice version other than the current one is refused', async () => {
    for (const notice of ['0', undefined, Number(NOTICE.version)]) {
      const r = await start('+972500000013', deviceKey(), { body: { notice } });
      assert.equal(r.status, 400);
      assert.equal(r.body.error, 'notice');
    }
  });

  await t.test('a bad devicePub is refused', async () => {
    const r = await start('+972500000013', { publicKey: 'AAAA' });
    assert.equal(r.status, 400);
    assert.equal(r.body.error, 'devicePub');
  });

  await t.test('known and unknown numbers answer the same at start', async () => {
    const known = people.personByNumber('+972500000001');
    assert.ok(known);
    const a = await start('+972500000001', deviceKey());
    const b = await start('+972500000014', deviceKey());
    assert.deepEqual(a, b);
    assert.equal(people.personByNumber('+972500000014'), null, 'start creates nobody');
  });

  await t.test('a provider failure answers 503 and leaves no code', async () => {
    const number = '+972500000015', key = deviceKey();
    sms.fail = true;
    try {
      const r = await start(number, key);
      assert.equal(r.status, 503);
      assert.equal(r.body.error, 'sms failed');
    } finally { sms.fail = false; }
    assert.equal(v.db.prepare('select count(*) as n from people_codes where contact = ?').get(number).n, 0);
  });

  await t.test('without a provider, sign-in is off', async () => {
    const off = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms' }, { now: () => clock });
    const srv = http.createServer((req, res) => { off.handle(req, res); });
    await new Promise((r) => srv.listen(0, '127.0.0.1', r));
    try {
      const res = await fetch(`http://127.0.0.1:${srv.address().port}/v1/people/signin/start`, {
        method: 'POST', body: JSON.stringify({ number: '+972500000016', devicePub: deviceKey().publicKey, notice: NOTICE.version }),
      });
      assert.equal(res.status, 503);
    } finally {
      await new Promise((r) => srv.close(r));
      await off.stop();
    }
  });

  await t.test('codes in all: over PEOPLE_SMS_PER_HOUR or _PER_DAY, 503 and one log line an hour', async () => {
    let at = clock;
    const logged = [];
    const capped = await serve({ PEOPLE_SMS_PER_HOUR: '3', PEOPLE_SMS_PER_DAY: '5' }, { now: () => at, sms: fakeSms(), log: (m) => logged.push(m) });
    try {
      let n = 50;
      const next = () => capped.start(`+9725000000${n++}`, `203.0.113.${n}`);
      for (let i = 0; i < 3; i++) assert.equal((await next()).status, 200);
      const over = await next();
      assert.deepEqual(over, { status: 503, body: { error: 'sms busy' } });
      assert.equal((await next()).status, 503);
      assert.equal(logged.length, 1, 'once an hour');
      assert.match(logged[0], /sign-in SMS/);
      at += HOUR;
      for (let i = 0; i < 2; i++) assert.equal((await next()).status, 200);
      assert.equal((await next()).status, 503, 'five a day');
      assert.equal(logged.length, 2, 'an hour after the last line');
    } finally { await capped.stop(); }
    assert.equal(v.cfg.smsPerHour, 100);
    assert.equal(v.cfg.smsPerDay, 500);
  });

  await t.test('X-Forwarded-For counts only from a trusted proxy, and only its last entry', async () => {
    // From 127.0.0.1, which TRUSTED_PROXIES leaves out: every forged header is the socket's address.
    const direct = await serve({ TRUSTED_PROXIES: '10.1.2.3' }, { now: () => clock, sms: fakeSms() });
    try {
      for (let i = 0; i < 10; i++) assert.equal((await direct.start(`+97250000006${i}`, `198.51.100.${200 + i}`)).status, 200);
      assert.equal((await direct.start('+972500000070', '198.51.100.250')).status, 429);
    } finally { await direct.stop(); }
    // From the trusted proxy (loopback by default): entries before the last are the client's own.
    const proxied = await serve({}, { now: () => clock, sms: fakeSms() });
    try {
      for (let i = 0; i < 10; i++) {
        assert.equal((await proxied.start(`+97250000006${i}`, `198.51.100.${200 + i}, 203.0.113.99`)).status, 200);
      }
      assert.equal((await proxied.start('+972500000070', '198.51.100.250, 203.0.113.99')).status, 429);
      assert.equal((await proxied.start('+972500000070', '203.0.113.99, 203.0.113.98')).status, 200);
    } finally { await proxied.stop(); }
  });

  await t.test('a bad TRUSTED_PROXIES entry or SMS cap is logged and left out', async () => {
    const logged = [];
    const bad = await serve({ TRUSTED_PROXIES: '127.0.0.1/,nope', PEOPLE_SMS_PER_HOUR: 'x', PEOPLE_SMS_PER_DAY: '0' },
      { now: () => clock, sms: fakeSms(), log: (m) => logged.push(m) });
    try {
      assert.equal(logged.length, 4, logged.join('\n'));
      assert.deepEqual([bad.v.cfg.smsPerHour, bad.v.cfg.smsPerDay], [100, 500]);
      for (let i = 0; i < 10; i++) assert.equal((await bad.start(`+97250000008${i}`, `198.51.100.${210 + i}`)).status, 200);
      assert.equal((await bad.start('+972500000090', '198.51.100.251')).status, 429, 'nobody trusted: the header is ignored');
    } finally { await bad.stop(); }
  });

  await t.test('PEOPLE_SMS_PREFIXES sets the prefixes', () => {
    const other = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_SMS_PREFIXES: '+972, +44' });
    assert.deepEqual(other.cfg.smsPrefixes, ['+972', '+44']);
    assert.deepEqual(v.cfg.smsPrefixes, ['+972'], 'the default');
    return other.stop();
  });
});

test('contactOf: one email or number, of a kind that is on', () => {
  const both = { kinds: ['email', 'sms'] };
  assert.deepEqual(contactOf({ email: ' Noa@Gmail.com' }), { kind: 'email', value: 'noa@gmail.com', key: 'email:noa@gmail.com' });
  assert.deepEqual(contactOf({ number: '050-123 4567' }, both), { kind: 'sms', value: '+972501234567', key: '+972501234567' });
  assert.equal(contactOf({}), 'contact', 'neither');
  assert.equal(contactOf({ email: null, number: null }, both), 'contact', 'null is neither');
  assert.equal(contactOf({ email: 'noa@gmail.com', number: '0501234567' }, both), 'contact', 'both');
  assert.equal(contactOf({ number: '0501234567' }), 'contact', 'sms is off by default');
  assert.equal(contactOf({ email: 'noa@gmail.com' }, { kinds: ['sms'] }), 'contact', 'email off');
  for (const bad of ['a..b@x.com', '.a@x.com', 'a.@x.com', 'a@x..com', 42]) assert.equal(contactOf({ email: bad }), 'email', String(bad));
  assert.equal(contactOf({ number: '+15551234567' }, both), 'number');
  assert.equal(contactOf({ number: '+972501234567' }, { ...both, prefixes: ['+44'] }), 'number', 'outside the prefixes');
  assert.equal(contactOf({ email: 'noa@gmail.com' }, { prefixes: ['+44'] }).kind, 'email', 'the prefixes are for numbers only');
});

test('PEOPLE_CONTACTS: email by default; sms answers 400 contact and sends nothing', async () => {
  const sms = fakeSms(), logged = [];
  const only = await serve({ PEOPLE_CONTACTS: '' }, { sms, log: (m) => logged.push(m) });
  try {
    assert.deepEqual(only.v.cfg.contacts, ['email']);
    assert.deepEqual(await only.start('+972500000099'), { status: 400, body: { error: 'contact' } });
    const r = await fetch(`http://127.0.0.1:${only.port}/v1/people/signin/verify`, {
      method: 'POST', body: JSON.stringify({ number: '+972500000099', code: '123456', devicePub: deviceKey().publicKey }),
    });
    assert.deepEqual([r.status, await r.json()], [400, { error: 'contact' }]);
    assert.equal(sms.sent.length, 0);
  } finally { await only.stop(); }
  const odd = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'sms, fax' }, { log: (m) => logged.push(m) });
  assert.deepEqual(odd.cfg.contacts, ['sms']);
  assert.match(logged.at(-1), /PEOPLE_CONTACTS has fax/);
  await odd.stop();
});
