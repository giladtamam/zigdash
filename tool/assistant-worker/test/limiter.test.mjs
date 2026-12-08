// The assistant's limiter (help-chat-fixes.md W2) over an in-memory store.
// Run: env -u NODE_OPTIONS node --test tool/assistant-worker/test/*.test.mjs

import test from 'node:test';
import assert from 'node:assert/strict';
import {
  reserve, settle, memoryStore, RESERVE_MICROS, LEASE_MS, dayOf, monthOf,
} from '../limiter.mjs';

const T0 = Date.UTC(2026, 11, 6, 12, 0, 0); // 2026-12-06 12:00 UTC
const STOPS = { dayStopMicros: 3_000_000, monthStopMicros: 30_000_000 };
let n = 0;
const req = (ip, over = {}) => ({ ip, slot: `slot${++n}`, ...STOPS, ...over });

test('only 3 calls are in flight at once, from 50 addresses', () => {
  const store = memoryStore();
  const granted = Array.from({ length: 50 }, (_, i) => reserve(store, T0, req(`ip${i}`))).filter((r) => r.ok);
  assert.equal(granted.length, 3);
});

test('one address has one call in flight', () => {
  const store = memoryStore();
  assert.equal(reserve(store, T0, req('a')).ok, true);
  assert.deepEqual(reserve(store, T0, req('a')), { ok: false, reason: 'resting' });
  assert.equal(reserve(store, T0, req('b')).ok, true);
});

test('the 11th call from one address in an hour rests', () => {
  const store = memoryStore();
  for (let i = 0; i < 10; i++) {
    const r = reserve(store, T0 + i, req('a'));
    assert.equal(r.ok, true, `call ${i + 1}`);
    settle(store, T0 + i, r.slot, { usageMicros: 1000 });
  }
  assert.deepEqual(reserve(store, T0 + 20, req('a')), { ok: false, reason: 'resting' });
  // The next hour starts again.
  assert.equal(reserve(store, T0 + 3_600_000, req('a')).ok, true);
});

test('a reservation that would pass the month stop is refused', () => {
  const store = memoryStore();
  store.put(`m:${monthOf(T0)}`, 29_800_000);
  assert.deepEqual(reserve(store, T0, req('a')), { ok: false, reason: 'budget' });
});

test('a reservation that would pass the day stop is refused', () => {
  const store = memoryStore();
  store.put(`d:${dayOf(T0)}`, 2_800_000);
  assert.deepEqual(reserve(store, T0, req('a')), { ok: false, reason: 'budget' });
});

test('three parallel reservations never pass a full month', () => {
  const store = memoryStore();
  store.put(`m:${monthOf(T0)}`, 29_500_000);
  const ok = ['a', 'b', 'c'].map((ip) => reserve(store, T0, req(ip))).filter((r) => r.ok);
  assert.equal(ok.length, 2);
  assert.ok(store.get(`m:${monthOf(T0)}`) <= 30_000_000);
});

test('a slot left by a crashed call frees after its lease and keeps its money', () => {
  const store = memoryStore();
  for (const ip of ['a', 'b', 'c']) assert.equal(reserve(store, T0, req(ip)).ok, true);
  assert.equal(reserve(store, T0 + 1000, req('d')).ok, false);
  assert.equal(reserve(store, T0 + LEASE_MS + 1, req('d')).ok, true);
  assert.equal(store.get(`m:${monthOf(T0)}`), 4 * RESERVE_MICROS);
});

test('settle: a 200 takes the usage cost, a 429 releases, a timeout keeps', () => {
  const store = memoryStore();
  const day = `d:${dayOf(T0)}`;
  const a = reserve(store, T0, req('a'));
  settle(store, T0 + 10, a.slot, { usageMicros: 12_345 });
  assert.equal(store.get(day), 12_345);
  const b = reserve(store, T0 + 20, req('b'));
  settle(store, T0 + 30, b.slot, { unbilled: true });
  assert.equal(store.get(day), 12_345);
  const c = reserve(store, T0 + 40, req('c'));
  settle(store, T0 + 50, c.slot, {});
  assert.equal(store.get(day), 12_345 + RESERVE_MICROS);
  assert.equal(store.get(`m:${monthOf(T0)}`), 12_345 + RESERVE_MICROS);
});

test('settle is idempotent and a missing or expired slot changes nothing', () => {
  const store = memoryStore();
  const a = reserve(store, T0, req('a'));
  settle(store, T0 + 10, a.slot, { usageMicros: 5000 });
  settle(store, T0 + 11, a.slot, { usageMicros: 1 });
  assert.equal(store.get(`d:${dayOf(T0)}`), 5000);
  assert.deepEqual(settle(store, T0, 'nope', { unbilled: true }), { ok: true, settled: false });
  const b = reserve(store, T0 + 20, req('b'));
  assert.deepEqual(settle(store, T0 + 20 + LEASE_MS, b.slot, { unbilled: true }), { ok: true, settled: false });
  assert.equal(store.get(`d:${dayOf(T0)}`), 5000 + RESERVE_MICROS);
});

test('a settle just after midnight UTC adjusts the slot\'s own day', () => {
  const store = memoryStore();
  const late = Date.UTC(2026, 11, 6, 23, 59, 50);
  const a = reserve(store, late, req('a'));
  settle(store, late + 20_000, a.slot, { usageMicros: 1000 });
  assert.equal(store.get('d:2026-12-06'), 1000);
  assert.equal(store.get('d:2026-12-07'), undefined);
});

test('past hours, old days and old months are pruned on the next reserve', () => {
  const store = memoryStore();
  store.put('h:0000000001:x', 3);
  store.put('d:2026-12-01', 5);
  store.put('m:2026-10', 5);
  store.put(`d:${dayOf(T0 - 86_400_000)}`, 7); // yesterday stays
  store.put('m:2026-11', 7); // last month stays
  reserve(store, T0, req('a'));
  assert.equal(store.get('h:0000000001:x'), undefined);
  assert.equal(store.get('d:2026-12-01'), undefined);
  assert.equal(store.get('m:2026-10'), undefined);
  assert.equal(store.get(`d:${dayOf(T0 - 86_400_000)}`), 7);
  assert.equal(store.get('m:2026-11'), 7);
});

test('a new day and a new month start at 0', () => {
  const store = memoryStore();
  store.put(`d:${dayOf(T0)}`, 3_000_000);
  assert.equal(reserve(store, T0, req('a')).ok, false);
  assert.equal(reserve(store, T0 + 86_400_000, req('a')).ok, true);
  store.put('m:2027-01', 30_000_000);
  assert.equal(reserve(store, Date.UTC(2027, 0, 5), req('z')).ok, false);
  assert.equal(reserve(store, Date.UTC(2027, 1, 1), req('z')).ok, true);
});

test('a new store over the same data keeps the totals', () => {
  const map = new Map();
  const a = reserve(memoryStore(map), T0, req('a'));
  settle(memoryStore(map), T0 + 5, a.slot, { usageMicros: 777 });
  assert.equal(memoryStore(map).get(`m:${monthOf(T0)}`), 777);
});

test('1,000 reserve/settle pairs sum exactly and never go below 0', () => {
  const store = memoryStore();
  let expected = 0;
  for (let i = 0; i < 1000; i++) {
    const t = T0 + i * 4000; // spreads over ~66 minutes, under the hour cap per address
    const r = reserve(store, t, { ...req(`ip${i}`), dayStopMicros: 1e12, monthStopMicros: 1e12 });
    assert.equal(r.ok, true);
    const cost = (i * 7919) % 250_000;
    expected += cost;
    settle(store, t + 1, r.slot, { usageMicros: cost });
  }
  assert.equal(store.get(`m:${monthOf(T0)}`), expected);
  assert.ok(Number.isInteger(store.get(`m:${monthOf(T0)}`)));
});
