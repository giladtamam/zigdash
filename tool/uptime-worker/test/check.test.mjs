// node --test tool/uptime-worker/test/check.test.mjs : check() with a fake KV, fetch and clock.
import test from 'node:test';
import assert from 'node:assert/strict';
import { check } from '../worker.js';

function rig() {
  const kv = new Map();
  const sent = [];
  let up = true;
  globalThis.fetch = async (url, init) => {
    if (String(url).includes('api.telegram.org')) {
      sent.push(JSON.parse(init.body).text);
      return new Response(JSON.stringify({ ok: true, result: { message_id: sent.length } }));
    }
    return new Response('{}', { status: up ? 200 : 503 });
  };
  const env = {
    HEALTH_URL: 'https://relay.example/v1/health',
    TELEGRAM_BOT_TOKEN: 't', TELEGRAM_CHAT_ID: '1',
    STATE: { get: async (k) => kv.get(k) ?? null, put: async (k, v) => void kv.set(k, v) },
  };
  const run = (min) => check(env, 1.8e12 + min * 60_000, { retryMs: 0 });
  return { sent, run, setUp: (v) => { up = v; } };
}

test('one alert, quiet, recovered after two passes, silent after', async () => {
  const { sent, run, setUp } = rig();
  assert.equal(await run(0), 'ok');
  setUp(false);
  assert.equal(await run(5), 'failed (alerted)');
  assert.equal(await run(10), 'failed (quiet)');
  setUp(true);
  assert.equal(await run(15), 'ok (1 pass after alert)');
  assert.equal(await run(20), 'recovered');
  assert.equal(await run(25), 'ok');
  assert.equal(sent.length, 2);
  assert.match(sent[0], /failed/);
  assert.match(sent[1], /recovered/);
});

test('flapping: at most one alert an hour, no recovered after a single pass', async () => {
  const { sent, run, setUp } = rig();
  for (let m = 5; m <= 60; m += 5) { setUp(m % 10 !== 0); await run(m); } // fail every other run
  assert.deepEqual(sent.filter((t) => /failed/.test(t)).length, 1);
  assert.equal(sent.filter((t) => /recovered/.test(t)).length, 0);
  setUp(false);
  assert.equal(await run(70), 'failed (alerted)'); // an hour after the first alert
});
