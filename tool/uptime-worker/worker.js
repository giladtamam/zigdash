// The relay's external uptime check (docs/design/people-release.md, A5). Every
// 5 minutes it fetches the verifier's health route: at most one Telegram
// message an hour while it fails (but after a "recovered", 3 failing runs in a
// row alert again at once); "recovered" after two passes in a row following an
// alert; a daily "alive" message at 09:00 Israel time. The monitor on the VPS
// (relay/deploy/monitor.sh) does the same from inside; this one also sees the
// whole VPS being down.

const QUIET_MS = 60 * 60 * 1000;
const REALERT_FAILS = 3; // failing runs in a row that re-alert after a recovery
const ALIVE_HOUR = 9;
const TZ = 'Asia/Jerusalem';
// One KV key, "health", holding the state below; written once per run and only
// when it changed (KV's free tier caps writes).
const KEY = 'health';
const EMPTY = { last: 0, down: false, passes: 0, fails: 0, recovered: false, aliveDay: '' };

async function healthy(url, retryMs) {
  for (let i = 0; i < 2; i++) { // one retry, so a single blip doesn't alert
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(10_000), cf: { cacheTtl: 0 } });
      if (res.status === 200) return true;
    } catch {}
    if (i === 0) await new Promise((r) => setTimeout(r, retryMs));
  }
  return false;
}

async function send(env, text) {
  try {
    const res = await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ chat_id: env.TELEGRAM_CHAT_ID, text }),
      signal: AbortSignal.timeout(15_000),
    });
    const body = await res.json().catch(() => ({}));
    console.log(`telegram ok=${body.ok === true} message_id=${body.result?.message_id ?? '-'}`);
    return body.ok === true;
  } catch {
    console.log('telegram ok=false (no answer)');
    return false;
  }
}

// The state in KV, or the empty state when it can't be read or parsed (so a KV
// problem never silences an alert).
async function load(env) {
  try {
    const raw = await env.STATE.get(KEY);
    return { ...EMPTY, ...(raw ? JSON.parse(raw) : {}) };
  } catch (e) {
    console.log(`state unreadable (${e?.message ?? e}); starting empty`);
    return { ...EMPTY };
  }
}

const parts = (now) => Object.fromEntries(new Intl.DateTimeFormat('en-CA', {
  timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', hourCycle: 'h23',
}).formatToParts(new Date(now)).map((p) => [p.type, p.value]));

/** One run; returns what it did (for logs and tests). */
export async function check(env, now = Date.now(), { retryMs = 5_000 } = {}) {
  const ok = await healthy(env.HEALTH_URL, retryMs);
  const s = await load(env);
  const next = { ...s };
  let result;
  if (ok) {
    next.fails = 0;
    if (!s.down) result = 'ok';
    else if (s.passes + 1 < 2) { next.passes = s.passes + 1; result = 'ok (1 pass after alert)'; }
    else if (await send(env, 'ZigDash relay (external check): health recovered.')) {
      Object.assign(next, { down: false, passes: 0, recovered: true });
      result = 'recovered';
    } else result = 'ok (recovered not sent)';
  } else {
    next.passes = 0;
    next.fails = s.fails + 1;
    const due = now - s.last >= QUIET_MS || (s.recovered && next.fails >= REALERT_FAILS);
    if (!due) result = 'failed (quiet)';
    else if (await send(env, `ZigDash relay (external check): health failed. ${env.HEALTH_URL} does not answer 200 (VPS or Caddy down?).`)) {
      Object.assign(next, { last: now, down: true, recovered: false });
      result = 'failed (alerted)';
    } else result = 'failed (alert not sent)';
  }
  const p = parts(now);
  const day = `${p.year}-${p.month}-${p.day}`;
  if (Number(p.hour) === ALIVE_HOUR && s.aliveDay !== day) {
    const status = ok ? 'health ok' : 'health failing';
    if (await send(env, `ZigDash relay external check alive (${status}).`)) { next.aliveDay = day; result += ', alive sent'; }
  }
  if (JSON.stringify(next) !== JSON.stringify(s)) {
    try { await env.STATE.put(KEY, JSON.stringify(next)); } catch (e) { console.log(`state not saved (${e?.message ?? e})`); }
  }
  return result;
}

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(check(env).then((r) => console.log(`health ${r}`)));
  },
};
