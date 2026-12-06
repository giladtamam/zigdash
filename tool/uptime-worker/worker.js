// The relay's external uptime check (docs/design/people-release.md, A5). Every
// 5 minutes it fetches the verifier's health route; on failure one Telegram
// message to the owner, then quiet for an hour; a short "recovered" message
// when it answers again after an alert. The monitor on the VPS
// (relay/deploy/monitor.sh) does the same from inside; this one also sees the
// whole VPS being down.

const QUIET_MS = 60 * 60 * 1000;
const KEY = 'health-alerted'; // the time of the last alert, ms; absent when healthy

async function healthy(url) {
  for (let i = 0; i < 2; i++) { // one retry, so a single blip doesn't alert
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(10_000), cf: { cacheTtl: 0 } });
      if (res.status === 200) return true;
    } catch {}
    if (i === 0) await new Promise((r) => setTimeout(r, 5_000));
  }
  return false;
}

async function send(env, text) {
  const res = await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ chat_id: env.TELEGRAM_CHAT_ID, text }),
    signal: AbortSignal.timeout(15_000),
  });
  const body = await res.json().catch(() => ({}));
  console.log(`telegram ok=${body.ok === true} message_id=${body.result?.message_id ?? '-'}`);
  return body.ok === true;
}

export async function check(env, now = Date.now()) {
  const ok = await healthy(env.HEALTH_URL);
  const last = Number(await env.STATE.get(KEY)) || 0;
  if (ok) {
    if (last && await send(env, 'ZigDash relay (external check): health recovered.')) await env.STATE.delete(KEY);
    return console.log(`health ok${last ? ' (was alerted)' : ''}`);
  }
  if (now - last < QUIET_MS) return console.log('health failed (quiet)');
  console.log('health failed (alerting)');
  if (await send(env, `ZigDash relay (external check): health failed. ${env.HEALTH_URL} does not answer 200 (VPS or Caddy down?).`)) {
    await env.STATE.put(KEY, String(now));
  }
}

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(check(env));
  },
};
