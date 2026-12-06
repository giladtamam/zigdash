// The relay's external uptime check (docs/design/people-release.md, A5). Every
// 5 minutes it fetches the verifier's health route: at most one Telegram
// message an hour while it fails; a short "recovered" message after two passes
// in a row following an alert. The monitor on the VPS (relay/deploy/monitor.sh)
// does the same from inside; this one also sees the whole VPS being down.

const QUIET_MS = 60 * 60 * 1000;
// One KV key, {last, down, passes}: last = time of the last alert (kept across
// recoveries, so a flapping check alerts at most once an hour), down = alerted
// and not yet recovered, passes = passes in a row while down. Written only
// when it changes (KV's free tier caps writes).
const KEY = 'health';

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

/** One run; returns what it did (for logs and tests). */
export async function check(env, now = Date.now(), { retryMs = 5_000 } = {}) {
  const ok = await healthy(env.HEALTH_URL, retryMs);
  const raw = await env.STATE.get(KEY);
  const s = { last: 0, down: false, passes: 0, ...(raw ? JSON.parse(raw) : {}) };
  const save = (next) => env.STATE.put(KEY, JSON.stringify(next));
  if (ok) {
    if (!s.down) return 'ok';
    if (s.passes + 1 < 2) { await save({ ...s, passes: s.passes + 1 }); return 'ok (1 pass after alert)'; }
    if (await send(env, 'ZigDash relay (external check): health recovered.')) {
      await save({ last: s.last, down: false, passes: 0 });
      return 'recovered';
    }
    return 'ok (recovered not sent)';
  }
  if (s.passes) await save({ ...s, passes: 0 });
  if (now - s.last < QUIET_MS) return 'failed (quiet)';
  if (await send(env, `ZigDash relay (external check): health failed. ${env.HEALTH_URL} does not answer 200 (VPS or Caddy down?).`)) {
    await save({ last: now, down: true, passes: 0 });
    return 'failed (alerted)';
  }
  return 'failed (alert not sent)';
}

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(check(env).then((r) => console.log(`health ${r}`)));
  },
};
