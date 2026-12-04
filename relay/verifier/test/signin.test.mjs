// ZigGate people: SMS sign-in (signin.mjs) with the fake SMS provider. No
// broker and nothing sent anywhere: the verifier's public routes are served
// here without start(). The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeSms } from '../signin.mjs';

const MINUTE = 60000, HOUR = 3600000;

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

test('SMS sign-in', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' }, { now: () => clock, sms });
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
    assert.equal(v.db.prepare('select count(*) as n from people_codes where number = ?').get(number).n, 0);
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
    for (const number of ['+15550000001', '0500000001', '+972', 42]) {
      const r = await start(number, deviceKey());
      assert.equal(r.status, 400, String(number));
      assert.equal(r.body.error, 'number');
    }
    assert.equal(sms.sent.length, sent);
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
    assert.equal(v.db.prepare('select count(*) as n from people_codes where number = ?').get(number).n, 0);
  });

  await t.test('without a provider, sign-in is off', async () => {
    const off = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' }, { now: () => clock });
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

  await t.test('PEOPLE_SMS_PREFIXES sets the prefixes', () => {
    const other = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_SMS_PREFIXES: '+972, +44' });
    assert.deepEqual(other.cfg.smsPrefixes, ['+972', '+44']);
    assert.deepEqual(v.cfg.smsPrefixes, ['+972'], 'the default');
    return other.stop();
  });
});
