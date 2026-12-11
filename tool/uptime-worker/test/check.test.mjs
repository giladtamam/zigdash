// node --test tool/uptime-worker/test/check.test.mjs : check() with a fake KV, fetch and clock.
import test from 'node:test';
import assert from 'node:assert/strict';
import { check } from '../worker.js';

// 2026-12-06 00:00 UTC (02:00 in Israel): far from the 09:00 alive message.
const T0 = Date.UTC(2026, 11, 6, 0, 0);

function rig() {
  const kv = new Map();
  const sent = [];
  const o = { up: true, telegramOk: true, kvBroken: false, puts: 0 };
  globalThis.fetch = async (url, init) => {
    if (String(url).includes('api.telegram.org')) {
      if (!o.telegramOk) return new Response(JSON.stringify({ ok: false }), { status: 502 });
      sent.push(JSON.parse(init.body).text);
      return new Response(JSON.stringify({ ok: true, result: { message_id: sent.length } }));
    }
    return new Response('{}', { status: o.up ? 200 : 503 });
  };
  const env = {
    HEALTH_URL: 'https://relay.example/v1/health',
    TELEGRAM_BOT_TOKEN: 't', TELEGRAM_CHAT_ID: '1',
    STATE: {
      get: async (k) => { if (o.kvBroken) throw new Error('kv down'); return kv.get(k) ?? null; },
      put: async (k, v) => { o.puts++; kv.set(k, v); },
    },
  };
  const run = (min, base = T0) => check(env, base + min * 60_000, { retryMs: 0 });
  return { sent, run, o, kv };
}

test('one alert, quiet, recovered after two passes, silent after', async () => {
  const { sent, run, o } = rig();
  assert.equal(await run(0), 'ok');
  assert.equal(o.puts, 0); // nothing changed, nothing written
  o.up = false;
  assert.equal(await run(5), 'failed (alerted)');
  assert.equal(await run(10), 'failed (quiet)');
  o.up = true;
  assert.equal(await run(15), 'ok (1 pass after alert)'); // no recovered yet
  assert.equal(sent.length, 1);
  assert.equal(await run(20), 'recovered');
  assert.equal(await run(25), 'ok');
  assert.deepEqual(sent.map((t) => /failed/.test(t) ? 'failed' : 'recovered'), ['failed', 'recovered']);
});

test('flapping: at most one alert an hour, no recovered after a single pass', async () => {
  const { sent, run, o } = rig();
  for (let m = 5; m <= 60; m += 5) { o.up = m % 10 !== 0; await run(m); } // fail every other run
  assert.equal(sent.filter((t) => /failed/.test(t)).length, 1);
  assert.equal(sent.filter((t) => /recovered/.test(t)).length, 0);
  o.up = false;
  assert.equal(await run(70), 'failed (alerted)'); // an hour after the first alert
});

test('after a recovery, 3 failing runs in a row alert inside the quiet hour', async () => {
  const { sent, run, o } = rig();
  o.up = false; await run(0);
  o.up = true; await run(5); await run(10); // recovered
  o.up = false;
  assert.equal(await run(15), 'failed (quiet)');
  assert.equal(await run(20), 'failed (quiet)');
  assert.equal(await run(25), 'failed (alerted)');
  assert.equal(await run(30), 'failed (quiet)');
  assert.equal(sent.length, 3);
});

test('a failed send leaves the state unchanged, so the next run retries', async () => {
  const { sent, run, o, kv } = rig();
  o.up = false; o.telegramOk = false;
  assert.equal(await run(0), 'failed (alert not sent)');
  assert.equal(JSON.parse(kv.get('health')).last, 0);
  o.telegramOk = true;
  assert.equal(await run(5), 'failed (alerted)');
  assert.equal(sent.length, 1);
});

test('KV unreadable: starts empty and still alerts', async () => {
  const { sent, run, o } = rig();
  o.up = false; await run(0); // alerted, stamp saved
  o.kvBroken = true;
  assert.equal(await run(5), 'failed (alerted)');
  assert.equal(sent.length, 2);
});

test('alive message once a day at 09:00 Israel time', async () => {
  const { sent, run } = rig();
  const nine = Date.UTC(2026, 11, 6, 7, 0); // 09:00 in Israel (UTC+2)
  assert.equal(await run(0, nine), 'ok, alive sent');
  assert.equal(await run(5, nine), 'ok');
  assert.equal(await run(0, nine + 86_400_000), 'ok, alive sent');
  assert.equal(sent.length, 2);
  assert.match(sent[0], /alive \(health ok\)/);
});
