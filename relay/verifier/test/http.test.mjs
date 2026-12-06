// The public routes' JSON bodies (server.mjs readJson): a body over 32 KiB, or
// a client gone before the end, still settles the handler. No broker needed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { PassThrough } from 'node:stream';
import { createVerifier } from '../server.mjs';

/** A request stream and a response that records what was sent. */
const fake = (method, url) => {
  const req = new PassThrough();
  Object.assign(req, { method, url, headers: { 'content-type': 'application/json' }, socket: { remoteAddress: '127.0.0.1' } });
  const res = { headersSent: false, status: null, writeHead(s) { this.status = s; this.headersSent = true; }, end() {}, destroy() {}, on() {} };
  return { req, res };
};
const settles = (p) => Promise.race([p.then(() => true), new Promise((r) => setTimeout(() => r(false), 2000))]);

test('readJson always settles', async (t) => {
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' });
  t.after(() => v.stop());

  await t.test('a body over 32 KiB: the handler ends, the connection is dropped', async () => {
    const { req, res } = fake('POST', '/v1/homes');
    const done = v.handle(req, res);
    req.write('{"purchaseToken":"' + 'x'.repeat(40000));
    assert.equal(await settles(done), true);
    assert.equal(req.destroyed, true);
    assert.equal(res.status, 400);
  });

  await t.test('a client gone before the end: the handler ends', async () => {
    const { req, res } = fake('POST', '/v1/homes');
    const done = v.handle(req, res);
    req.write('{"purchaseToken":');
    req.destroy();
    assert.equal(await settles(done), true);
  });

  await t.test('a whole body is read as before', async () => {
    const { req, res } = fake('POST', '/v1/homes');
    const done = v.handle(req, res);
    req.end('{"purchaseToken":"free-user"}');
    await done;
    assert.equal(res.status, 402);
  });
});
