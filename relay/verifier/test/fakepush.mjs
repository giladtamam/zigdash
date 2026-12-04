// A fake push service for the tests: phones' subscription keys, made here, and
// an HTTP server on 127.0.0.1 that decrypts what it gets as a phone would
// (RFC 8291) and checks its VAPID token. A fetch for the verifier sends every
// push service's URL to it.
import http from 'node:http';
import crypto from 'node:crypto';

const b64 = (buf) => Buffer.from(buf).toString('base64url');

/** A phone's push keys: {p256dh, auth} for the verifier, {ecdh, authRaw} to decrypt. */
export function phoneKeys() {
  const ecdh = crypto.createECDH('prime256v1');
  ecdh.generateKeys();
  const authRaw = crypto.randomBytes(16);
  return { ecdh, authRaw, p256dh: b64(ecdh.getPublicKey()), auth: b64(authRaw) };
}

/** [body] (one aes128gcm record) decrypted with the phone's [keys] (phoneKeys's), as a Buffer; throws when it can't be. */
export function decrypt(body, { ecdh, authRaw }) {
  const salt = body.subarray(0, 16);
  const rs = body.readUInt32BE(16);
  const idLen = body[20];
  const asPub = body.subarray(21, 21 + idLen);
  const data = body.subarray(21 + idLen);
  if (data.length > rs) throw new Error('more than one record');
  const uaPub = ecdh.getPublicKey();
  const shared = ecdh.computeSecret(asPub);
  const ikm = Buffer.from(crypto.hkdfSync('sha256', shared, authRaw, Buffer.concat([Buffer.from('WebPush: info\0'), uaPub, asPub]), 32));
  const cek = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: aes128gcm\0'), 16));
  const nonce = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: nonce\0'), 12));
  const d = crypto.createDecipheriv('aes-128-gcm', cek, nonce);
  d.setAuthTag(data.subarray(data.length - 16));
  const padded = Buffer.concat([d.update(data.subarray(0, data.length - 16)), d.final()]);
  let end = padded.length - 1;
  while (end >= 0 && padded[end] === 0) end--;
  if (padded[end] !== 2) throw new Error('not the last record');
  return padded.subarray(0, end);
}

/** The VAPID header's parts, its token checked against its own key: {aud, exp, sub, k}; throws when it doesn't verify. */
export function checkVapid(header) {
  const m = /^vapid t=([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+),k=([A-Za-z0-9_-]{87})$/.exec(header ?? '');
  if (!m) throw new Error(`not a VAPID header: ${header}`);
  const [h, p, s] = m[1].split('.');
  const head = JSON.parse(Buffer.from(h, 'base64url'));
  if (head.typ !== 'JWT' || head.alg !== 'ES256') throw new Error('not ES256');
  const raw = Buffer.from(m[2], 'base64url');
  const key = crypto.createPublicKey({ key: { kty: 'EC', crv: 'P-256', x: b64(raw.subarray(1, 33)), y: b64(raw.subarray(33)) }, format: 'jwk' });
  if (!crypto.verify('sha256', Buffer.from(`${h}.${p}`), { key, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url'))) {
    throw new Error('the token doesn\'t verify');
  }
  return { ...JSON.parse(Buffer.from(p, 'base64url')), k: m[2] };
}

/**
 * The fake push service. [keysOf] (the subscription's path) gives the phone's
 * keys; a path ending in /404, /410 or /503 is answered so. Each push it got is in
 * [got]: {url, headers, vapid, payload} (payload the decrypted JSON).
 */
export async function fakePushService(keysOf) {
  const got = [];
  const server = http.createServer((req, res) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => {
      const url = req.headers['x-push-url'];
      const gone = /\/(404|410|503)$/.exec(url)?.[1];
      try {
        const payload = JSON.parse(decrypt(Buffer.concat(chunks), keysOf(new URL(url).pathname)).toString());
        got.push({ url, headers: req.headers, vapid: checkVapid(req.headers.authorization), payload });
        res.writeHead(gone ? Number(gone) : 201);
      } catch (e) {
        got.push({ url, error: e.message });
        res.writeHead(400);
      }
      res.end();
    });
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  return {
    got,
    /** The verifier's fetch: any push service's URL goes here, the real one kept in X-Push-URL. */
    fetch: (url, init) => fetch(base + new URL(url).pathname, { ...init, headers: { ...init.headers, 'X-Push-URL': url } }),
    close: () => new Promise((r) => server.close(r)),
  };
}
