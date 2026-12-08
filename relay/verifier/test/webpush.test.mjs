// Web Push (webpush.mjs): RFC 8291's test vector, a round trip through the
// fake push service's decryption, VAPID's header, and the key file.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { encrypt, createVapid, readVapid, sendPush, uaPublicKey, authSecret, SUBJECT } from '../webpush.mjs';
import { phoneKeys, decrypt, checkVapid, fakePushService } from './fakepush.mjs';

const B = (s) => Buffer.from(s, 'base64url');

test('RFC 8291 Appendix A: the same message, byte for byte', () => {
  const body = encrypt(Buffer.from('When I grow up, I want to be a watermelon'),
    'BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4', 'BTBZMqHH6r4Tts7J_aSIgg',
    { salt: B('DGv6ra1nlYgDCS1FRnbzlw'), serverKey: B('yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw') });
  assert.equal(body.toString('base64url'),
    'DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_' +
    'yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN');
  // And the phone's side of the vector reads it back.
  const ecdh = crypto.createECDH('prime256v1');
  ecdh.setPrivateKey(B('q1dXpw3UpT5VOmu_cf_v6ih07Aems3njxI-JWgLcM94'));
  assert.equal(decrypt(body, { ecdh, authRaw: B('BTBZMqHH6r4Tts7J_aSIgg') }).toString(), 'When I grow up, I want to be a watermelon');
});

test('encrypt: fresh keys each time, readable by the phone only', () => {
  const phone = phoneKeys();
  const a = encrypt(Buffer.from('{"v":1}'), phone.p256dh, phone.auth);
  const b = encrypt(Buffer.from('{"v":1}'), phone.p256dh, phone.auth);
  assert.notDeepEqual(a.subarray(0, 16), b.subarray(0, 16), 'a fresh salt');
  assert.notDeepEqual(a.subarray(21, 86), b.subarray(21, 86), 'a fresh server key');
  assert.equal(decrypt(a, phone).toString(), '{"v":1}');
  assert.throws(() => decrypt(a, phoneKeys()), 'another phone can\'t');
  assert.throws(() => encrypt(Buffer.alloc(4096), phone.p256dh, phone.auth), /too large/);
  assert.throws(() => encrypt(Buffer.from('x'), 'nope', phone.auth), /keys/);
});

test('subscription keys: a point on P-256 and 16 bytes', () => {
  const phone = phoneKeys();
  assert.ok(uaPublicKey(phone.p256dh));
  assert.equal(uaPublicKey(B(phone.p256dh).fill(7, 1).toString('base64url')), null, 'not on the curve');
  assert.equal(uaPublicKey(phone.p256dh.slice(1)), null);
  assert.equal(uaPublicKey(123), null);
  assert.ok(authSecret(phone.auth));
  assert.equal(authSecret(`${phone.auth}AA`), null);
  assert.equal(authSecret(null), null);
});

test('VAPID: an ES256 token for the push service\'s origin, kept until an hour before it ends', () => {
  let t = Date.UTC(2026, 11, 4);
  const { privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwk = crypto.createPublicKey(privateKey).export({ format: 'jwk' });
  const publicKey = Buffer.concat([Buffer.from([4]), B(jwk.x), B(jwk.y)]).toString('base64url');
  const vapid = createVapid({ privateKey, publicKey }, { now: () => t });
  const h1 = vapid.header('https://fcm.googleapis.com/fcm/send/abc');
  const claims = checkVapid(h1);
  assert.equal(claims.aud, 'https://fcm.googleapis.com');
  assert.equal(claims.sub, SUBJECT);
  assert.equal(claims.k, publicKey);
  assert.equal(claims.exp, t / 1000 + 12 * 3600);
  assert.equal(vapid.header('https://fcm.googleapis.com/fcm/send/other'), h1, 'the same origin: the same token');
  assert.equal(checkVapid(vapid.header('https://updates.push.services.mozilla.com/wpush/v2/x')).aud, 'https://updates.push.services.mozilla.com');
  t += 10 * 3600000;
  assert.equal(vapid.header('https://fcm.googleapis.com/fcm/send/abc'), h1, '2 h left: kept');
  t += 1.5 * 3600000;
  const h2 = vapid.header('https://fcm.googleapis.com/fcm/send/abc');
  assert.notEqual(h2, h1, 'under an hour left: a new one');
  assert.equal(checkVapid(h2).exp, Math.floor(t / 1000) + 12 * 3600);
});

test('readVapid: a P-256 private JWK; nothing without one', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-vapid-'));
  try {
    const logged = [];
    const log = (m) => logged.push(m);
    assert.equal(readVapid(undefined, log), null);
    assert.equal(logged.length, 0, 'not set: nothing to say here');
    assert.equal(readVapid(path.join(dir, 'missing.json'), log), null);
    assert.match(logged.pop(), /unreadable/);
    const bad = path.join(dir, 'bad.json');
    fs.writeFileSync(bad, JSON.stringify({ kty: 'OKP', crv: 'Ed25519', x: 'AA' }), { mode: 0o600 });
    assert.equal(readVapid(bad, log), null);
    assert.match(logged.pop(), /not a P-256 private JWK/);

    const { privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const file = path.join(dir, 'vapid.json');
    fs.writeFileSync(file, JSON.stringify(privateKey.export({ format: 'jwk' })), { mode: 0o600 });
    const pair = readVapid(file, log);
    assert.equal(logged.length, 0);
    const jwk = privateKey.export({ format: 'jwk' });
    assert.equal(pair.publicKey, Buffer.concat([Buffer.from([4]), B(jwk.x), B(jwk.y)]).toString('base64url'));
    fs.chmodSync(file, 0o644);
    assert.equal(readVapid(file, log), null, 'refused: others may read it');
    assert.match(logged.pop(), /chmod 600/);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('sendPush: to the fake push service, decrypted there; no redirect followed', async (t) => {
  const phone = phoneKeys();
  const service = await fakePushService(() => phone);
  t.after(service.close);
  const { privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwk = crypto.createPublicKey(privateKey).export({ format: 'jwk' });
  const vapid = createVapid({ privateKey, publicKey: Buffer.concat([Buffer.from([4]), B(jwk.x), B(jwk.y)]).toString('base64url') });
  const sub = { endpoint: 'https://fcm.googleapis.com/fcm/send/abc', ...phone };
  assert.equal(await sendPush(sub, { v: 1, kind: 'test' }, vapid, { fetch: service.fetch }), 201);
  const [got] = service.got;
  assert.deepEqual(got.payload, { v: 1, kind: 'test' });
  assert.equal(got.headers['content-encoding'], 'aes128gcm');
  assert.equal(got.headers.ttl, '86400');
  assert.equal(got.vapid.aud, 'https://fcm.googleapis.com');
  let init;
  await sendPush(sub, { v: 1 }, vapid, { fetch: async (u, i) => { init = i; return new Response(null, { status: 201 }); } });
  assert.equal(init.redirect, 'manual');
  assert.equal(init.method, 'POST');
});
