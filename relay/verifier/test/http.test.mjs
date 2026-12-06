// The public routes' JSON bodies (server.mjs readJson): a body over 32 KiB, or
// a client gone before the end, still settles the handler. No broker needed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { PassThrough } from 'node:stream';
import http from 'node:http';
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

  await t.test('over a real socket: a 40 KB body ends that connection, and the server goes on', async () => {
    let settled = 0;
    const server = http.createServer((req, res) => { v.handle(req, res).finally(() => settled++); });
    await new Promise((r) => server.listen(0, '127.0.0.1', r));
    t.after(() => new Promise((r) => server.close(r)));
    const { port } = server.address();
    const big = await new Promise((resolve) => {
      const req = http.request({ port, host: '127.0.0.1', method: 'POST', path: '/v1/homes', headers: { 'Content-Type': 'application/json' } }, (res) => {
        res.resume();
        res.on('end', () => resolve(res.statusCode));
      });
      req.on('error', () => resolve('dropped'));
      req.end(JSON.stringify({ purchaseToken: 'x'.repeat(40000) }));
    });
    assert.ok(big === 'dropped' || big === 400, String(big));
    const next = await fetch(`http://127.0.0.1:${port}/v1/homes`, { method: 'POST', body: '{"purchaseToken":"free-user"}' });
    assert.equal(next.status, 402);
    assert.equal(settled, 2);
  });

  await t.test('a whole body is read as before', async () => {
    const { req, res } = fake('POST', '/v1/homes');
    const done = v.handle(req, res);
    req.end('{"purchaseToken":"free-user"}');
    await done;
    assert.equal(res.status, 402);
  });
});
