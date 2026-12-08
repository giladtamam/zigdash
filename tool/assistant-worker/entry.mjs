// wrangler's `main` (docs/design/help-chat-fixes.md, W2/W6): the Worker's
// handler from worker.js, plus the Limiter Durable Object. This is the only
// file that imports cloudflare:workers, so the tests import worker.js and
// limiter.mjs under plain Node.

import { DurableObject } from 'cloudflare:workers';
import worker from './worker.js';
import { reserve, settle } from './limiter.mjs';

export default worker;

/// One per mode (idFromName('setup' | 'home')), SQLite-backed. Each request
/// runs the synchronous limiter inside one storage transaction over the
/// synchronous KV API, so a reserve or settle is never interleaved.
export class Limiter extends DurableObject {
  async fetch(request) {
    if (request.method !== 'POST') return new Response('POST only', { status: 405 });
    const { pathname } = new URL(request.url);
    let body;
    try {
      body = await request.json();
    } catch {
      return new Response('bad json', { status: 400 });
    }
    const kv = this.ctx.storage.kv;
    const now = Date.now();
    let result;
    if (pathname === '/reserve') {
      result = this.ctx.storage.transactionSync(() => reserve(kv, now, body));
    } else if (pathname === '/settle') {
      result = this.ctx.storage.transactionSync(() => settle(kv, now, body.slot, body.outcome));
    } else {
      return new Response('not here', { status: 404 });
    }
    return Response.json(result);
  }
}
