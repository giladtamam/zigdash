// Web Push from the verifier: RFC 8291 message encryption (aes128gcm, RFC
// 8188) and VAPID (RFC 8292, ES256), built-in crypto only. Ported from the
// hub's Alerts flow (node-red/alerts/push.js), which does the same.
//
// The VAPID key pair is a P-256 private JWK in the file PEOPLE_VAPID_FILE
// (mode 600: refused when group or others may read it). Its public key, raw
// and base64url, is what phones register with.

import crypto from 'node:crypto';
import fs from 'node:fs';

const b64 = (buf) => Buffer.from(buf).toString('base64url');
const RECORD_SIZE = 4096;
export const JWT_HOURS = 12;   // a VAPID token's life (at most 24 h, RFC 8292)
export const SUBJECT = 'mailto:alerts@zigdash.app';

/**
 * The VAPID key pair from [file] (a P-256 private JWK): {privateKey, publicKey}
 * (publicKey the raw point, base64url), or null when there is no file or it
 * isn't one; [log] says why.
 */
export function readVapid(file, log = console.error) {
  if (!file) return null;
  try {
    if (fs.statSync(file).mode & 0o077) throw new Error('open to group or others; chmod 600 it');
    const jwk = JSON.parse(fs.readFileSync(file, 'utf8'));
    if (jwk?.kty !== 'EC' || jwk.crv !== 'P-256' || typeof jwk.d !== 'string') throw new Error('not a P-256 private JWK');
    const privateKey = crypto.createPrivateKey({ key: jwk, format: 'jwk' });
    const pub = crypto.createPublicKey(privateKey).export({ format: 'jwk' });
    const publicKey = b64(Buffer.concat([Buffer.from([4]), Buffer.from(pub.x, 'base64url'), Buffer.from(pub.y, 'base64url')]));
    return { privateKey, publicKey };
  } catch (e) {
    log(`verifier: PEOPLE_VAPID_FILE unreadable (${e.message}); no push notices`);
    return null;
  }
}

/** A phone's P-256 public key (p256dh, base64url) as raw bytes, or null when it isn't a point on the curve. */
export function uaPublicKey(p256dh) {
  if (typeof p256dh !== 'string' || !/^[A-Za-z0-9_-]{87}$/.test(p256dh)) return null;
  const raw = Buffer.from(p256dh, 'base64url');
  if (raw.length !== 65 || raw[0] !== 4) return null;
  try {
    crypto.createPublicKey({ key: { kty: 'EC', crv: 'P-256', x: b64(raw.subarray(1, 33)), y: b64(raw.subarray(33)) }, format: 'jwk' });
    return raw;
  } catch { return null; }
}

/** A phone's auth secret (16 bytes, base64url) as raw bytes, or null. */
export function authSecret(auth) {
  if (typeof auth !== 'string' || !/^[A-Za-z0-9_-]{22}$/.test(auth)) return null;
  const raw = Buffer.from(auth, 'base64url');
  return raw.length === 16 ? raw : null;
}

/**
 * [plain] encrypted for the phone ([p256dh], [auth], base64url) as one
 * aes128gcm record (RFC 8291 §4): salt, record size, the server's public key,
 * the ciphertext. [salt] and [serverKey] (an ECDH private key, raw) are fresh
 * unless given (the RFC's test vector gives them).
 */
export function encrypt(plain, p256dh, auth, { salt = crypto.randomBytes(16), serverKey = null } = {}) {
  const uaPub = uaPublicKey(p256dh), secret = authSecret(auth);
  if (!uaPub || !secret) throw new Error('bad subscription keys');
  const ecdh = crypto.createECDH('prime256v1');
  if (serverKey) ecdh.setPrivateKey(serverKey); else ecdh.generateKeys();
  const asPub = ecdh.getPublicKey();
  const shared = ecdh.computeSecret(uaPub);
  const ikm = Buffer.from(crypto.hkdfSync('sha256', shared, secret, Buffer.concat([Buffer.from('WebPush: info\0'), uaPub, asPub]), 32));
  const cek = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: aes128gcm\0'), 16));
  const nonce = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: nonce\0'), 12));
  const c = crypto.createCipheriv('aes-128-gcm', cek, nonce);
  // One record, the last: the padding delimiter 2 (RFC 8188 §2).
  const body = Buffer.concat([c.update(Buffer.concat([Buffer.from(plain), Buffer.from([2])])), c.final(), c.getAuthTag()]);
  if (body.length + 86 > RECORD_SIZE) throw new Error('payload too large');
  const rs = Buffer.alloc(4);
  rs.writeUInt32BE(RECORD_SIZE);
  return Buffer.concat([salt, rs, Buffer.from([asPub.length]), asPub, body]);
}

/**
 * VAPID's Authorization header for [endpoint]'s push service. Tokens are kept
 * per origin and reused until an hour before they end. [now] in ms.
 */
export function createVapid({ privateKey, publicKey }, { now = Date.now } = {}) {
  const tokens = new Map(); // origin -> {jwt, exp}
  return {
    publicKey,
    header(endpoint) {
      const origin = new URL(endpoint).origin;
      const t = Math.floor(now() / 1000);
      const kept = tokens.get(origin);
      if (kept && kept.exp - t > 3600) return `vapid t=${kept.jwt},k=${publicKey}`;
      const enc = (o) => b64(JSON.stringify(o));
      const exp = t + JWT_HOURS * 3600;
      const unsigned = `${enc({ typ: 'JWT', alg: 'ES256' })}.${enc({ aud: origin, exp, sub: SUBJECT })}`;
      const sig = crypto.sign('sha256', Buffer.from(unsigned), { key: privateKey, dsaEncoding: 'ieee-p1363' });
      const jwt = `${unsigned}.${b64(sig)}`;
      tokens.set(origin, { jwt, exp });
      return `vapid t=${jwt},k=${publicKey}`;
    },
  };
}

/**
 * Sends [payload] (an object, as JSON) to [sub] ({endpoint, p256dh, auth})
 * with [vapid] (createVapid's) over [fetch]: the push service's status. No
 * redirect is followed; 10 s at most.
 */
export async function sendPush(sub, payload, vapid, { fetch = globalThis.fetch, ttl = 86400, timeoutMs = 10000 } = {}) {
  const body = encrypt(Buffer.from(JSON.stringify(payload)), sub.p256dh, sub.auth);
  const res = await fetch(sub.endpoint, {
    method: 'POST',
    redirect: 'manual',
    signal: AbortSignal.timeout(timeoutMs),
    headers: {
      'Content-Encoding': 'aes128gcm',
      'Content-Type': 'application/octet-stream',
      TTL: String(ttl),
      Urgency: 'normal',
      Authorization: vapid.header(sub.endpoint),
    },
    body,
  });
  await res.arrayBuffer().catch(() => {});
  return res.status;
}
