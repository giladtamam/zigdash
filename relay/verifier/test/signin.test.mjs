// ZigGate people: SMS sign-in (signin.mjs) with the fake SMS provider. No
// broker and nothing sent anywhere: the verifier's public routes are served
// here without start(). The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { expectContact, offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { CODE_EMAIL, INVITE_EMAIL, INVITE_TEXT, LOG_LINE, NOTICE, NOTICE_TEXT, SMS_TEXT, contactOf, fakeEmail, fakeSms, normaliseNumber, readEmailKey, resendEmail } from '../signin.mjs';
import { MOVE_EMAIL, MOVE_TEXT } from '../support.mjs';

const MINUTE = 60000, HOUR = 3600000, DAY = 86400000;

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
    expectContact(v, { number });
    const res = await fetch(`http://127.0.0.1:${srv.address().port}/v1/people/signin/start`, {
      method: 'POST', headers: ip ? { 'X-Forwarded-For': ip } : {},
      body: JSON.stringify({ number, devicePub: deviceKey().publicKey, notice: NOTICE.version }),
    });
    return { status: res.status, body: await res.json() };
  };
  return { v, start, port: srv.address().port, stop: async () => { await new Promise((r) => srv.close(r)); await v.stop(); } };
}

test('one name outside the app: every text a person gets says ZigDash, never ZigGate; the notice stays version 3', () => {
  assert.equal(NOTICE.version, '3', 'only the product\'s name changed, not what is agreed to');
  assert.ok(NOTICE_TEXT.en.startsWith('To open gates with ZigDash, sign in with your email address. '));
  assert.ok(NOTICE_TEXT.he.startsWith('כדי לפתוח שערים עם ZigDash, נכנסים עם כתובת המייל. '));
  assert.deepEqual(CODE_EMAIL('123456', 'en'), {
    subject: 'Your ZigDash code: 123456',
    text: 'Your ZigDash code is 123456. It works for 10 minutes. Never share it. If you didn\'t ask for it, ignore this email.',
  });
  assert.deepEqual(CODE_EMAIL('123456', 'he'), {
    subject: 'קוד ZigDash שלך: 123456',
    text: 'קוד ZigDash שלך הוא 123456. הוא תקף ל-10 דקות. אין לשתף אותו. אם לא ביקשת אותו, אפשר להתעלם מהמייל הזה.',
  });
  assert.equal(SMS_TEXT('123456'), 'ZigDash code 123456. Never share it.\n@relay.zigdash.app #123456');
  assert.equal(INVITE_EMAIL(null, 'T').subject, 'הזמנה לפתוח שער ב-ZigDash / You\'re invited to open a gate in ZigDash');
  const texts = [
    ...Object.values(NOTICE_TEXT), SMS_TEXT('123456'), INVITE_TEXT('Dana', 'T'), INVITE_TEXT(null, 'T'),
    ...['en', 'he'].flatMap((lang) => Object.values(CODE_EMAIL('123456', lang))),
    ...[null, 'Dana'].flatMap((name) => Object.values(INVITE_EMAIL(name, 'T'))),
    ...['owner', 'phone'].flatMap((kind) => [MOVE_TEXT(kind, '****', 0, 'T'),
      ...['en', 'he', null].flatMap((lang) => Object.values(MOVE_EMAIL(kind, '****', 0, 'T', lang)))]),
  ];
  for (const text of texts) assert.ok(text.includes('ZigDash') && !text.includes('ZigGate'), text);
});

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
  // A contact the verifier expects (a person's, as an invite or an owner's relay login would let in), unless [o.unexpected].
  const start = (number, key, o = {}) => {
    if (!o.unexpected) expectContact(v, { number, ...o.body });
    return call('POST', '/v1/people/signin/start', { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version, ...o.body }, o.ip);
  };
  const verify = (number, code, key) => call('POST', '/v1/people/signin/verify', { number, code, devicePub: key.publicKey });
  const wrong = (code) => String((Number(code) + 1) % 1000000).padStart(6, '0');
  /** A signed request checked the way the signed routes do. */
  const check = (phoneId, key) => {
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText('POST', '/v1/people/check', time, nonce, Buffer.alloc(0))), key.privateKey);
    return people.verify({ method: 'POST', path: '/v1/people/check', body: Buffer.alloc(0),
      headers: { 'x-zd-phone': phoneId, 'x-zd-time': time, 'x-zd-nonce': nonce, 'x-zd-sig': sig.toString('base64url') } });
  };

  await t.test('GET /v1/people/notice gives the text and its version, Hebrew for lang=he, else English', async () => {
    const r = await call('GET', '/v1/people/notice');
    assert.equal(r.status, 200);
    assert.deepEqual(r.body, { text: NOTICE.text, version: NOTICE.version });
    assert.deepEqual((await call('GET', '/v1/people/notice?lang=he')).body, { text: NOTICE_TEXT.he, version: NOTICE.version });
    assert.deepEqual((await call('GET', '/v1/people/notice?lang=en')).body, { text: NOTICE_TEXT.en, version: NOTICE.version });
    assert.deepEqual((await call('GET', '/v1/people/notice?lang=fr')).body, { text: NOTICE_TEXT.en, version: NOTICE.version }, 'English for any other');
  });

  await t.test('the code arrives by SMS and signs in; the first phone is approved', async () => {
    const number = '+972500000001', key = deviceKey();
    const s = await start(number, key);
    assert.deepEqual(s, { status: 200, body: { ok: true } });
    const code = sms.lastCode(number);
    assert.match(code, /^[0-9]{6}$/);
    assert.equal(sms.sent.at(-1).number, number);
    assert.equal(sms.sent.at(-1).text, `ZigDash code ${code}. Never share it.\n@relay.zigdash.app #${code}`);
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

  await t.test('a client address: 20 starts a day, then 429 until the first is a day old', async () => {
    clock += 24 * HOUR;
    const ip = '203.0.113.8', key = deviceKey();
    const first = clock;
    for (let i = 0; i < 20; i++) {
      if (i === 10) clock += HOUR; // past the hour's 10
      assert.equal((await start(`+9725000001${String(i).padStart(2, '0')}`, key, { ip })).status, 200, `start ${i}`);
    }
    const sent = sms.sent.length;
    // Over the hour's 10 and the day's 20 at once: the day's wait wins.
    let r = await start('+972500000199', key, { ip });
    assert.deepEqual(r, { status: 429, body: { error: 'too many', retry_after: 23 * 3600 } });
    clock += HOUR;
    r = await start('+972500000199', key, { ip });
    assert.deepEqual(r, { status: 429, body: { error: 'too many', retry_after: 22 * 3600 } });
    clock = first + DAY - 1000;
    assert.equal((await start('+972500000199', key, { ip })).body.retry_after, 1, 'a second before the first is a day old');
    assert.equal(sms.sent.length, sent, 'nothing sent while over');
    assert.equal((await start('+972500000198', key)).status, 200, 'another address meanwhile');
    clock = first + DAY;
    assert.equal((await start('+972500000199', key, { ip })).status, 200, 'once the first is a day old');
    const columns = v.db.prepare("select name from pragma_index_info('people_signin_starts_at')").all().map((x) => x.name);
    assert.deepEqual(columns, ['at'], 'an index on the time, for the expiry delete');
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
      // Sign-in codes take two thirds (rounded down) of the caps: 2 of 3 an hour, 3 of 5 a day.
      for (let i = 0; i < 2; i++) assert.equal((await next()).status, 200);
      const over = await next();
      assert.deepEqual(over, { status: 503, body: { error: 'sms busy' } });
      assert.equal((await next()).status, 503);
      assert.equal(logged.length, 1, 'once an hour');
      assert.match(logged[0], /sign-in SMS/);
      at += HOUR;
      assert.equal((await next()).status, 200);
      assert.equal((await next()).status, 503, 'three of five a day');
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

test('email sign-in', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const email = fakeEmail(), sms = fakeSms(), logged = [];
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_EMAIL_PER_HOUR: '20', PEOPLE_EMAIL_PER_DAY: '24' },
    { now: () => clock, email, sms, log: (m) => logged.push(m) });
  const people = v.people;
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  const port = server.address().port;
  let lastIp = 0;
  const call = async (path, body, ip = `198.51.100.${++lastIp}`) => {
    const res = await fetch(`http://127.0.0.1:${port}${path}`, { method: 'POST', headers: { 'X-Forwarded-For': ip }, body: JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  // A contact the verifier expects (a person's), unless [o.unexpected].
  const start = (address, key = deviceKey(), o = {}) => {
    if (!o.unexpected) expectContact(v, { email: address, ...o.body });
    return call('/v1/people/signin/start', { email: address, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version, ...o.body }, o.ip);
  };
  const verify = (address, code, key) => call('/v1/people/signin/verify', { email: address, code, devicePub: key.publicKey });

  await t.test('the code arrives by email and signs in a new person by their address', async () => {
    const key = deviceKey();
    assert.deepEqual(await start(' Noa@Gmail.com ', key), { status: 200, body: { ok: true } });
    const code = email.lastCode('noa@gmail.com');
    assert.match(code, /^[0-9]{6}$/);
    assert.deepEqual(email.sent.at(-1), { to: 'noa@gmail.com', ...CODE_EMAIL(code) });
    assert.equal(sms.sent.length, 0, 'no SMS with email only');
    assert.equal(v.db.prepare('select contact from people_codes').get().contact, 'email:noa@gmail.com');
    const r = await verify('noa@gmail.com', code, key);
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.pending, false, 'the first phone');
    const person = people.person(r.body.person);
    assert.deepEqual([person.email, person.phone_number], ['noa@gmail.com', null]);
    const next = deviceKey();
    await start('noa@gmail.com', next);
    const again = await verify('NOA@gmail.com', email.lastCode('noa@gmail.com'), next);
    assert.deepEqual([again.body.person, again.body.pending], [person.id, true], 'the same person; a second phone waits');
  });

  await t.test('a wrong code, or another address, is 401 code', async () => {
    const key = deviceKey();
    await start('dan@x.com', key);
    const code = email.lastCode('dan@x.com');
    assert.equal((await verify('dan2@x.com', code, key)).status, 401);
    assert.equal((await verify('dan@x.com', code === '000000' ? '000001' : '000000', key)).status, 401);
    assert.deepEqual(await verify('dan..@x.com', code, key), { status: 401, body: { error: 'code' } });
    assert.equal((await verify('dan@x.com', code, key)).status, 200);
  });

  await t.test('neither, both, or a bad address is 400', async () => {
    const key = deviceKey();
    assert.deepEqual(await start(undefined, key), { status: 400, body: { error: 'contact' } });
    assert.deepEqual(await start('a@x.com', key, { body: { number: '0501234567' } }), { status: 400, body: { error: 'contact' } });
    for (const bad of ['a..b@x.com', '.a@x.com', 'a.@x.com', 'a@x..com']) {
      assert.deepEqual(await start(bad, key), { status: 400, body: { error: 'email' } }, bad);
    }
    assert.deepEqual(await call('/v1/people/signin/verify', { code: '123456', devicePub: key.publicKey }), { status: 400, body: { error: 'contact' } });
  });

  await t.test('an unknown address answers as a known one and creates nobody', async () => {
    const a = await start('noa@gmail.com');
    const b = await start('nobody@gmail.com');
    assert.deepEqual(a, b);
    assert.equal(people.personByContact({ kind: 'email', value: 'nobody@gmail.com' }), null);
    assert.equal(v.db.prepare('select count(*) as n from people where email = ?').get('nobody@gmail.com').n, 0);
    clock += DAY;
  });

  await t.test('per address 3 codes an hour and 10 a day; per client address 10 starts an hour', async () => {
    for (let i = 0; i < 3; i++) assert.equal((await start('lim@x.com')).status, 200);
    const over = await start('lim@x.com');
    assert.equal(over.status, 429);
    assert.ok(over.body.retry_after > 0 && over.body.retry_after <= 3600);
    assert.equal((await start('LIM@x.com')).status, 429, 'the same address in capitals');
    for (let h = 0; h < 3; h++) {
      clock += HOUR;
      for (let i = 0; i < 3 && 3 * (h + 1) + i < 10; i++) assert.equal((await start('lim@x.com')).status, 200);
    }
    clock += HOUR;
    assert.equal((await start('lim@x.com')).status, 429, 'ten a day');
    // One client address, SMS and email alike.
    clock += DAY;
    const ip = '203.0.113.7';
    for (let i = 0; i < 10; i++) assert.equal((await start(`ip${i}@x.com`, deviceKey(), { ip })).status, 200);
    assert.equal((await start('ip10@x.com', deviceKey(), { ip })).status, 429);
    clock += DAY;
  });

  await t.test('per mailbox: a +tag, or a Gmail address\'s dots, are the same address\'s 3 an hour; the given one is kept', async () => {
    assert.equal((await start('A.Bc+one@gmail.com')).status, 200);
    assert.equal((await start('abc+two@googlemail.com')).status, 200);
    assert.equal((await start('a.b.c@gmail.com')).status, 200);
    assert.equal((await start('abc@gmail.com')).status, 429);
    assert.equal((await start('abc+x@gmail.com')).status, 429);
    assert.equal(v.db.prepare('select count(*) as n from people_codes where contact = ?').get('email:a.bc+one@gmail.com').n, 1, 'kept as given');
    assert.ok(email.lastCode('a.bc+one@gmail.com'), 'sent to the address given');
    // Elsewhere dots are the address's own; a +tag is not.
    assert.equal((await start('d.an+1@x.com')).status, 200);
    assert.equal((await start('d.an+2@x.com')).status, 200);
    assert.equal((await start('d.an@x.com')).status, 200);
    assert.equal((await start('d.an+3@x.com')).status, 429);
    assert.equal((await start('dan2@x.com')).status, 200, 'another address');
    clock += DAY;
  });

  await t.test('emails in all: over PEOPLE_EMAIL_PER_HOUR or _PER_DAY, 503 email busy and one log line an hour', async () => {
    assert.deepEqual([v.cfg.emailPerHour, v.cfg.emailPerDay], [20, 24]);
    // Sign-in codes take two thirds of the caps (13 of 20 an hour, 16 of 24 a day): the rest is the owners' invites'.
    for (let i = 0; i < 13; i++) assert.equal((await start(`cap${i}@x.com`)).status, 200, `email ${i + 1}`);
    assert.deepEqual(await start('cap20@x.com'), { status: 503, body: { error: 'email busy' } });
    assert.equal((await start('cap21@x.com')).status, 503);
    assert.equal(logged.filter((m) => /sign-in and invite emails over 20 an hour or 24 a day/.test(m)).length, 1);
    clock += HOUR;
    for (let i = 0; i < 3; i++) assert.equal((await start(`cap${30 + i}@x.com`)).status, 200);
    assert.equal((await start('cap40@x.com')).status, 503, '16 of 24 a day');
    clock += DAY;
  });

  await t.test('a provider failure answers 503 email failed and leaves no code', async () => {
    email.fail = true;
    try {
      assert.deepEqual(await start('fail@x.com'), { status: 503, body: { error: 'email failed' } });
    } finally { email.fail = false; }
    assert.equal(v.db.prepare('select count(*) as n from people_codes where contact = ?').get('email:fail@x.com').n, 0);
  });

  await t.test('deleting an email-only person keeps their hash; signing in again waits', async () => {
    const key = deviceKey();
    await start('gone@x.com', key);
    const first = await verify('gone@x.com', email.lastCode('gone@x.com'), key);
    assert.equal(people.deletePerson(first.body.person), 'deleted');
    assert.equal(people.deletedLately('email:gone@x.com'), true);
    const next = deviceKey();
    await start('gone@x.com', next);
    const back = await verify('gone@x.com', email.lastCode('gone@x.com'), next);
    assert.equal(back.status, 200);
    assert.notEqual(back.body.person, first.body.person);
    assert.equal(back.body.pending, true, 'deleted lately by email: not a first phone');
  });
});

test('email off and its settings', async () => {
  const off = await serve({ PEOPLE_CONTACTS: '' }, {});
  try {
    const r = await fetch(`http://127.0.0.1:${off.port}/v1/people/signin/start`, {
      method: 'POST', body: JSON.stringify({ email: 'a@x.com', devicePub: deviceKey().publicKey, notice: NOTICE.version }),
    });
    assert.deepEqual([r.status, await r.json()], [503, { error: 'email is off' }]);
    assert.deepEqual([off.v.cfg.emailFrom, off.v.cfg.emailPerHour, off.v.cfg.emailPerDay], ['ZigDash <codes@zigdash.app>', 30, 90]);
  } finally { await off.stop(); }

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-email-'));
  const file = path.join(dir, 'resend.key');
  fs.writeFileSync(file, 're_test_0123456789abcdef\n', { mode: 0o644 });
  const logged = [];
  assert.equal(readEmailKey(file, (m) => logged.push(m)), null, 'open to others');
  assert.match(logged[0], /chmod 600/);
  fs.chmodSync(file, 0o600);
  assert.equal(readEmailKey(file), 're_test_0123456789abcdef');
  assert.equal(readEmailKey(undefined), null);
  assert.equal(readEmailKey(path.join(dir, 'none'), (m) => logged.push(m)), null);
  assert.doesNotMatch(logged.join('\n'), /re_test/, 'never the key');
  const before = logged.length;
  const on = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_EMAIL_KEY_FILE: file }, { log: (m) => logged.push(m) });
  assert.equal(logged.length, before, 'a readable key logs nothing');
  await on.stop();
  // Email turned off by PEOPLE_CONTACTS: 400 contact, nothing sent.
  const email = fakeEmail();
  const smsOnly = await serve({ PEOPLE_CONTACTS: 'sms' }, { email, sms: fakeSms() });
  try {
    const res = await fetch(`http://127.0.0.1:${smsOnly.port}/v1/people/signin/start`, {
      method: 'POST', body: JSON.stringify({ email: 'a@x.com', devicePub: deviceKey().publicKey, notice: NOTICE.version }),
    });
    assert.deepEqual([res.status, await res.json()], [400, { error: 'contact' }]);
    assert.equal(email.sent.length, 0);
    assert.equal((await smsOnly.start('+972500000098')).status, 200, 'a number is on');
  } finally { await smsOnly.stop(); }
  fs.rmSync(dir, { recursive: true });
});

test('resendEmail: a bearer POST to /emails; the log has the status only', async () => {
  const key = 're_secret_key_123', calls = [], logged = [];
  let answer = { status: 200 };
  const fetch = async (url, init) => {
    calls.push({ url, init });
    if (answer.throw) throw answer.throw;
    return new Response(JSON.stringify({ message: 'bad to: noa@gmail.com' }), { status: answer.status });
  };
  const mail = resendEmail({ key, from: 'ZigDash <codes@zigdash.app>', base: 'https://mail.test', fetch, log: (m) => logged.push(m) });
  await mail.send('noa@gmail.com', 'Your ZigDash code: 123456', 'text');
  assert.equal(calls[0].url, 'https://mail.test/emails');
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.headers.Authorization, `Bearer ${key}`);
  assert.deepEqual(JSON.parse(calls[0].init.body), { from: 'ZigDash <codes@zigdash.app>', to: ['noa@gmail.com'], subject: 'Your ZigDash code: 123456', text: 'text' });
  assert.ok(calls[0].init.signal instanceof AbortSignal, 'a timeout');
  await mail.send('noa@gmail.com', 's', 't');
  answer = { status: 202 };
  await mail.send('noa@gmail.com', 's', 't');
  assert.equal(logged.length, 0, 'a 2xx is accepted');
  answer = { status: 422 };
  await assert.rejects(mail.send('noa@gmail.com', 's', 't'));
  answer = { status: 500 };
  await assert.rejects(mail.send('noa@gmail.com', 's', 't'));
  answer = { throw: Object.assign(new Error(`connect failed with ${key}`), { name: 'TypeError' }) };
  await assert.rejects(mail.send('noa@gmail.com', 's', 't'));
  answer = { throw: new DOMException('timed out', 'TimeoutError') };
  await assert.rejects(mail.send('noa@gmail.com', 's', 't'));
  assert.deepEqual(logged, ['verifier: email refused (422)', 'verifier: email refused (500)',
    'verifier: email not sent (no answer)', 'verifier: email not sent (timed out)']);
  assert.doesNotMatch(logged.join('\n'), /re_secret|noa@|bad to/, 'never the key, the address or the answer');
});

test('the code email\'s language: start\'s lang, kept by verify', async () => {
  const email = fakeEmail();
  const s = await serve({}, { email });
  const call = async (path, body) => {
    if (path.endsWith('/start')) expectContact(s.v, body);
    const res = await fetch(`http://127.0.0.1:${s.port}${path}`, { method: 'POST', body: JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  try {
    const key = deviceKey();
    assert.equal((await call('/v1/people/signin/start', { email: 'he@x.com', devicePub: key.publicKey, notice: NOTICE.version, lang: 'he' })).status, 200);
    const code = email.lastCode('he@x.com');
    assert.deepEqual(email.sent.at(-1), { to: 'he@x.com', ...CODE_EMAIL(code, 'he') });
    assert.equal(email.sent.at(-1).subject, `קוד ZigDash שלך: ${code}`);
    assert.match(email.sent.at(-1).text, /10 דקות/);
    // An unknown address: no person, and the lang only in the code's row.
    assert.equal(s.v.db.prepare('select count(*) as n from people').get().n, 0, 'start creates nobody');
    assert.deepEqual(s.v.db.prepare('select lang from people_codes').all().map((r) => r.lang), ['he']);
    const r = await call('/v1/people/signin/verify', { email: 'he@x.com', code, devicePub: key.publicKey });
    assert.equal(r.status, 200);
    assert.equal(s.v.people.person(r.body.person).lang, 'he', 'verify keeps it');

    for (const [lang, kept] of [[undefined, null], ['fr', null], ['en', 'en']]) {
      const address = `en-${lang}@x.com`, k = deviceKey();
      await call('/v1/people/signin/start', { email: address, devicePub: k.publicKey, notice: NOTICE.version, lang });
      const c = email.lastCode(address);
      assert.deepEqual(email.sent.at(-1), { to: address, ...CODE_EMAIL(c) }, `English for ${lang}`);
      assert.equal(email.sent.at(-1).subject, `Your ZigDash code: ${c}`);
      const v = await call('/v1/people/signin/verify', { email: address, code: c, devicePub: k.publicKey });
      assert.equal(s.v.people.person(v.body.person).lang, kept);
    }
    // Signing in again without a lang keeps the one there is.
    const again = deviceKey();
    await call('/v1/people/signin/start', { email: 'he@x.com', devicePub: again.publicKey, notice: NOTICE.version });
    await call('/v1/people/signin/verify', { email: 'he@x.com', code: email.lastCode('he@x.com'), devicePub: again.publicKey });
    assert.equal(s.v.people.person(r.body.person).lang, 'he');
  } finally { await s.stop(); }
});

test('codes go only to expected contacts; any other is answered alike, sent nothing, and spends no cap', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const email = fakeEmail();
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_EMAIL_PER_HOUR: '3', PEOPLE_EMAIL_PER_DAY: '30' },
    { now: () => clock, email, log: () => {}, signinUnexpectedMs: 0 });
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  let ip = 0;
  const start = async (address, { headers = {}, home, from = `198.51.100.${++ip}` } = {}) => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/people/signin/start`, {
      method: 'POST', headers: { 'X-Forwarded-For': from, ...headers },
      body: JSON.stringify({ email: address, devicePub: deviceKey().publicKey, notice: NOTICE.version, ...(home ? { home } : {}) }),
    });
    return { status: res.status, body: await res.json() };
  };
  const codes = () => v.db.prepare('select count(*) as n from people_codes').get().n;

  // Unknown addresses: {ok:true} as for a sent code, nothing sent or kept, the caps in all (2 of 3 an hour for sign-in) untouched.
  for (let i = 0; i < 6; i++) assert.deepEqual(await start(`stranger${i}@x.com`), { status: 200, body: { ok: true } });
  assert.equal(email.sent.length, 0);
  assert.equal(codes(), 0);
  // Still counted per client address and per address.
  for (let i = 0; i < 2; i++) assert.equal((await start('stranger0@x.com')).status, 200);
  assert.equal((await start('stranger0@x.com')).status, 429, 'the address\'s 3 an hour');
  for (let i = 0; i < 10; i++) assert.equal((await start(`burst${i}@x.com`, { from: '203.0.113.50' })).status, 200);
  assert.equal((await start('burst10@x.com', { from: '203.0.113.50' })).status, 429, 'the client address\'s 10 an hour');

  // A person's address gets its code.
  v.people.createPerson({ email: 'noa@x.com' });
  assert.deepEqual(await start('noa@x.com'), { status: 200, body: { ok: true } });
  assert.ok(email.lastCode('noa@x.com'));
  // An owner turning People on: the Home's relay phone login (Basic) with its home lets a new address in; a wrong one does not.
  const home = crypto.randomBytes(8).toString('hex');
  const login = { username: `phone-${home}-abcdef`, password: 'pw-1234567890' };
  const salt = crypto.randomBytes(16);
  v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, `t-${home}`, clock);
  offerPeople(v, home); // People may be turned on for it: its login lets a new address in
  v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
    .run(login.username, home, `${salt.toString('hex')}:${crypto.scryptSync(login.password, salt, 32).toString('hex')}`, clock);
  const basic = (pw) => ({ Authorization: `Basic ${Buffer.from(`${login.username}:${pw}`).toString('base64')}` });
  assert.deepEqual(await start('newowner@x.com', { home, headers: basic('wrong') }), { status: 200, body: { ok: true } });
  assert.equal(email.lastCode('newowner@x.com'), null, 'a wrong login: not expected');
  assert.deepEqual(await start('newowner@x.com', { home, headers: basic(login.password) }), { status: 200, body: { ok: true } });
  assert.ok(email.lastCode('newowner@x.com'), 'with the Home\'s login');
  // Sign-in's share is used up (2 of 3): a stranger now hears the same 503 as an expected contact.
  assert.deepEqual(await start('stranger9@x.com'), { status: 503, body: { error: 'email busy' } });
  v.people.createPerson({ email: 'dan@x.com' });
  assert.deepEqual(await start('dan@x.com'), { status: 503, body: { error: 'email busy' } });
  // An open invite, and a pending ownership move to the address, are expected too.
  clock += 3600000;
  expectContact(v, { email: 'invited@x.com' });
  assert.equal((await start('invited@x.com')).status, 200);
  assert.ok(email.lastCode('invited@x.com'));
  v.db.prepare("insert into people_moves (id, home, kind, from_person, to_contact, created, effective_at) values (?, ?, 'owner', 'p', ?, ?, ?)")
    .run('mv1', home, 'email:heir@x.com', clock, clock + 86400000);
  assert.equal((await start('heir@x.com')).status, 200);
  assert.ok(email.lastCode('heir@x.com'));
});

test('a Home\'s relay login lets new contacts in only while the Home has no owner, 3 an hour per Home', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const email = fakeEmail();
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_EMAIL_PER_HOUR: '30', PEOPLE_EMAIL_PER_DAY: '90' },
    { now: () => clock, email, log: () => {}, signinUnexpectedMs: 0 });
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  let ip = 0;
  const homeWithLogin = () => {
    const home = crypto.randomBytes(8).toString('hex');
    const login = { username: `phone-${home}-${crypto.randomBytes(8).toString('hex')}`, password: crypto.randomBytes(12).toString('hex') };
    const salt = crypto.randomBytes(16);
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, `t-${home}`, clock);
    offerPeople(v, home);
    v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
      .run(login.username, home, `${salt.toString('hex')}:${crypto.scryptSync(login.password, salt, 32).toString('hex')}`, clock);
    return { home, auth: { Authorization: `Basic ${Buffer.from(`${login.username}:${login.password}`).toString('base64')}` } };
  };
  const start = async (address, { home, auth }) => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/people/signin/start`, {
      method: 'POST', headers: { 'X-Forwarded-For': `198.51.100.${++ip}`, ...auth },
      body: JSON.stringify({ email: address, devicePub: deviceKey().publicKey, notice: NOTICE.version, home }),
    });
    return { status: res.status, body: await res.json() };
  };
  const counted = () => v.db.prepare("select count(*) as n from people_signin_starts where key in ('email', 'emailSignins')").get().n;

  // A Home with an owner: its login lets nobody new in (the owner is a person already).
  const owned = homeWithLogin();
  v.people.claimOwner(v.people.createPerson({ email: 'owner@x.com' }).id, owned.home);
  assert.deepEqual(await start('newcomer@x.com', owned), { status: 200, body: { ok: true } });
  assert.equal(email.lastCode('newcomer@x.com'), null, 'nothing sent');
  assert.equal(counted(), 0, 'not counted in all');
  assert.equal(v.db.prepare('select count(*) as n from people_signin_starts where key = ?').get(`hub-start:${owned.home}`).n, 1,
    'the Home\'s count, as for any start with its login');

  // A Home without one: sent.
  const fresh = homeWithLogin();
  for (let i = 0; i < 3; i++) {
    assert.deepEqual(await start(`try${i}@x.com`, fresh), { status: 200, body: { ok: true } });
    assert.ok(email.lastCode(`try${i}@x.com`), `sent ${i + 1}`);
  }
  assert.equal(counted(), 6, 'each in the caps in all and sign-in\'s share');

  // The Home's 3 an hour: the 4th start is 429 for a known and an unknown address alike, nothing sent.
  v.people.createPerson({ email: 'known@x.com' });
  for (const address of ['known@x.com', 'try3@x.com']) {
    const over = await start(address, fresh);
    assert.equal(over.status, 429, address);
    assert.ok(over.body.retry_after > 0);
    assert.equal(email.lastCode(address), null, address);
  }
  // The client address still paid for those tries.
  assert.equal(v.db.prepare("select count(*) as n from people_signin_starts where key like 'ip:%'").get().n, 6);

  // An ended founder pass: its login sends no code, same answer.
  const ended = homeWithLogin();
  v.db.prepare("update homes set kind = 'founder', expires_at = ? where id = ?").run(clock - 1, ended.home);
  assert.deepEqual(await start('late@x.com', ended), { status: 200, body: { ok: true } });
  assert.equal(email.lastCode('late@x.com'), null, 'nothing sent');
  assert.equal(v.db.prepare('select count(*) as n from people_signin_starts where key = ?').get(`hub-start:${ended.home}`).n, 0);

  // Owned and unowned Homes, known and unknown addresses: the same answers in the same order.
  const statuses = async (h) => {
    const out = [];
    for (const address of ['a@y.com', 'known@x.com', 'b@y.com', 'known@x.com', 'c@y.com']) out.push((await start(address, h)).status);
    return out;
  };
  const owned2 = homeWithLogin();
  v.people.claimOwner(v.people.createPerson({ email: 'owner2@x.com' }).id, owned2.home);
  clock += 3600000;
  assert.deepEqual(await statuses(owned2), [200, 200, 200, 429, 429]);
  assert.deepEqual(await statuses(homeWithLogin()), [200, 200, 200, 429, 429]);
  assert.equal((await start('try4@x.com', fresh)).status, 200, 'the first Home, the next hour');
  assert.ok(email.lastCode('try4@x.com'));
});

test('the notice speaks of an email address, and says truly what is kept', () => {
  assert.equal(NOTICE.version, '3', 'bumped: everyone agrees to the new text');
  assert.equal(NOTICE.text, NOTICE_TEXT.en);
  assert.match(NOTICE.text, /sign in with your email address/);
  assert.doesNotMatch(NOTICE.text, /number/);
  assert.doesNotMatch(NOTICE.text, /everything above is deleted/, 'presses and a hash outlive the account');
  for (const lang of ['en', 'he']) {
    assert.ok(NOTICE_TEXT[lang].includes(LOG_LINE[lang]), `${lang}: who is in the gate log`);
    assert.match(NOTICE_TEXT[lang], /12/);
    assert.match(NOTICE_TEXT[lang], /30/);
  }
  assert.match(NOTICE_TEXT.en, /without your name for 12 months/);
  assert.match(NOTICE_TEXT.en, /for 30 days a scrambled copy of your address/);
  assert.match(NOTICE_TEXT.en, /work in the home or are a guest/);
  assert.match(NOTICE_TEXT.he, /בלי שמך/);
  assert.match(NOTICE_TEXT.he, /אורח/);
});
