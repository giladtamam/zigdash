// The assistant's limiter (docs/design/help-chat-fixes.md, W2).
//
// Pure and synchronous: every function takes a store with synchronous
// get/put/delete/list, so a call runs whole. In the Worker the store is a
// SQLite-backed Durable Object's ctx.storage.kv inside transactionSync
// (entry.mjs); in tests it is memoryStore() below. No imports, so
// `node --test` loads it as it is.
//
// Keys (one Durable Object per mode, so no mode in the keys):
//   s:<slot id>                 a call in flight {ip, day, month, amount, expires}
//   h:<hour, 10 digits>:<ip>    calls from one address in that UTC hour
//   d:<YYYY-MM-DD>              money spent that UTC day, integer microdollars
//   m:<YYYY-MM>                 money spent that UTC month, integer microdollars
//
// Money is integer microdollars ($1 = 1,000,000) so sums never drift.

export const RESERVE_MICROS = 250_000; // $0.25: the worst single call (plan W2).
export const LEASE_MS = 40_000; // The Worker gives up on the model at 25 s.
export const MAX_IN_FLIGHT = 3; // per mode
export const DEFAULT_PER_HOUR_IP = 10;

/// What `settle` does with a reservation.
///   { usageMicros: n }  the model answered: the real cost replaces it
///   { unbilled: true }  Anthropic refused before billing: back to 0
///   anything else       kept whole (timeout, abort, 5xx, no usage)
export function reserve(store, now, req) {
  const { ip, slot, perHourIp = DEFAULT_PER_HOUR_IP, dayStopMicros, monthStopMicros } = req;
  const hour = hourOf(now);
  const day = dayOf(now);
  const month = monthOf(now);
  prune(store, now, hour, day, month);

  let live = 0;
  for (const [, s] of [...store.list({ start: 's:', end: 's;' })]) {
    live++;
    if (s.ip === ip) return { ok: false, reason: 'resting' };
  }
  if (live >= MAX_IN_FLIGHT) return { ok: false, reason: 'resting' };

  const hourKey = `h:${pad(hour)}:${ip}`;
  const calls = store.get(hourKey) ?? 0;
  if (calls >= perHourIp) return { ok: false, reason: 'resting' };

  const dayKey = `d:${day}`;
  const monthKey = `m:${month}`;
  const spentDay = store.get(dayKey) ?? 0;
  const spentMonth = store.get(monthKey) ?? 0;
  if (spentDay + RESERVE_MICROS > dayStopMicros) return { ok: false, reason: 'budget' };
  if (spentMonth + RESERVE_MICROS > monthStopMicros) return { ok: false, reason: 'budget' };

  store.put(hourKey, calls + 1);
  store.put(dayKey, spentDay + RESERVE_MICROS);
  store.put(monthKey, spentMonth + RESERVE_MICROS);
  store.put(`s:${slot}`, { ip, day, month, amount: RESERVE_MICROS, expires: now + LEASE_MS });
  return { ok: true, slot };
}

/// Settles one slot. Idempotent: a missing or expired slot changes nothing
/// (its reservation stays counted). Adjusts the slot's own day and month,
/// not today's.
export function settle(store, now, slot, outcome) {
  const key = `s:${slot}`;
  const s = store.get(key);
  if (!s) return { ok: true, settled: false };
  if (s.expires <= now) {
    store.delete(key);
    return { ok: true, settled: false };
  }
  let actual = s.amount;
  if (outcome && Number.isInteger(outcome.usageMicros) && outcome.usageMicros >= 0) {
    actual = outcome.usageMicros;
  } else if (outcome && outcome.unbilled === true) {
    actual = 0;
  }
  const delta = actual - s.amount;
  if (delta !== 0) {
    for (const k of [`d:${s.day}`, `m:${s.month}`]) {
      const v = store.get(k);
      // A bucket already pruned (a slot settled long after its day) is left
      // alone rather than brought back.
      if (v !== undefined) store.put(k, Math.max(0, v + delta));
    }
  }
  store.delete(key);
  return { ok: true, settled: true, micros: actual };
}

/// Drops expired slots, past hours, and days and months the stops no longer
/// read (older than yesterday and last month), a few keys per call.
function prune(store, now, hour, day, month) {
  const drop = [];
  for (const [k, s] of [...store.list({ start: 's:', end: 's;' })]) {
    if (s.expires <= now) drop.push(k);
  }
  for (const [k] of [...store.list({ start: 'h:', end: `h:${pad(hour)}` })]) drop.push(k);
  for (const [k] of [...store.list({ start: 'd:', end: `d:${dayOf(now - 86_400_000)}` })]) drop.push(k);
  for (const [k] of [...store.list({ start: 'm:', end: `m:${monthOf(lastMonthStart(now))}` })]) drop.push(k);
  for (const k of drop) store.delete(k);
}

export function hourOf(now) {
  return Math.floor(now / 3_600_000);
}

export function dayOf(now) {
  return new Date(now).toISOString().slice(0, 10);
}

export function monthOf(now) {
  return new Date(now).toISOString().slice(0, 7);
}

function lastMonthStart(now) {
  const d = new Date(now);
  return Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - 1, 1);
}

function pad(hour) {
  return String(hour).padStart(10, '0');
}

/// A Map with the store's interface, sorted like the real one (by key).
/// `list` takes {start, end} with end exclusive.
export function memoryStore(map = new Map()) {
  return {
    map,
    get: (k) => map.get(k),
    put: (k, v) => void map.set(k, structuredClone(v)),
    delete: (k) => map.delete(k),
    list: ({ start = '', end } = {}) =>
      [...map.entries()]
        .filter(([k]) => k >= start && (end === undefined || k < end))
        .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)),
  };
}
