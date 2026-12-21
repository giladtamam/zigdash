// ZigDash Plus (docs/design/pro-subscription.md, "Server"): what Google Play
// says about a subscription, read into the few facts the verifier acts on; the
// key the stored tokens are encrypted with; how often a plan is asked about
// again; and the answers VERIFY=fake gives. No database and no network here:
// server.mjs holds the `plans` table and asks Play.
//
// Play's answer is purchases.subscriptionsv2.get's (SubscriptionPurchaseV2):
// subscriptionState (SUBSCRIPTION_STATE_ACTIVE …), lineItems[].productId and
// .expiryTime, startTime, acknowledgementState, linkedPurchaseToken. The names
// are read here and nowhere else; the stage 0 checks confirm them against a
// licence tester's real answers.

import crypto from 'node:crypto';
import fs from 'node:fs';

export const HOUR = 3600000;
export const DAY = 86400000;
export const SLACK_MS = 3 * DAY;      // a valid plan stays on this long past its paid end (a store outage)
export const ACK_MS = 3 * DAY;        // a purchase not acknowledged yet counts while younger than this
export const HOURLY_FOR_MS = 30 * DAY; // an ended plan is asked about every hour this long
export const DAILY_WITHIN_MS = 4 * DAY;
export const EARLY_MS = 10 * 60000;   // a plan is due this much before its interval: the sweep's timer is the same hour
export const CHAIN_MAX = 5;           // linked tokens followed back from a new one

/** The 32-byte key of PLAN_KEY_FILE (hex or base64, mode 600), or null: Plus requests then answer 503. */
export function readPlanKey(file, log = console.error) {
  if (!file) return null;
  try {
    if (fs.statSync(file).mode & 0o077) throw new Error('open to group or others; chmod 600 it');
    const text = fs.readFileSync(file, 'utf8').trim();
    if (/^[0-9a-fA-F]{64}$/.test(text)) return Buffer.from(text, 'hex');
    if (/^[A-Za-z0-9+/]{43}=$/.test(text)) return Buffer.from(text, 'base64');
    if (/^[A-Za-z0-9_-]{43}$/.test(text)) return Buffer.from(text, 'base64url');
    throw new Error('not 32 bytes in hex or base64');
  } catch (e) {
    log(`verifier: PLAN_KEY_FILE unreadable (${e.code ?? e.message}); Plus requests answer 503`);
    return null;
  }
}

/** A Home's purchase token, encrypted with [key] and bound to the Home (AES-256-GCM), as text. */
export function sealToken(key, home, token) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', key, iv);
  c.setAAD(Buffer.from(`zigdash-plan:${home}`));
  const ct = Buffer.concat([c.update(token, 'utf8'), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), ct]).toString('base64url');
}
/** sealToken's token again; throws with another key, another Home or a changed text. */
export function openToken(key, home, text) {
  const b = Buffer.from(String(text), 'base64url');
  const d = crypto.createDecipheriv('aes-256-gcm', key, b.subarray(0, 12));
  d.setAAD(Buffer.from(`zigdash-plan:${home}`));
  d.setAuthTag(b.subarray(12, 28));
  return Buffer.concat([d.update(b.subarray(28)), d.final()]).toString('utf8');
}

const STATES = {
  ACTIVE: 'active', IN_GRACE_PERIOD: 'grace', CANCELED: 'canceled', ON_HOLD: 'hold', PAUSED: 'paused',
  EXPIRED: 'expired', PENDING: 'pending',
};
const time = (text) => { const t = Date.parse(text); return Number.isFinite(t) ? t : null; };

/**
 * Play's answer [j] for a token (null: Play knows no such purchase), read at
 * [now] for the subscription [product]:
 *   state   active | grace | canceled | hold | paused | expired | pending |
 *           unacknowledged | other (another product, a state not known here,
 *           no end date) | gone (null)
 *   valid   the plan counts: active or grace, or canceled and paid until a
 *           time still ahead; acknowledged, or bought less than 3 days ago
 *   ended   Play says it is over or stopped (hold, paused, expired, canceled
 *           past its end): the Home's end is set to now. Neither valid nor
 *           ended (pending, unacknowledged, other, gone) moves nothing: the
 *           plan runs out at the end it already had.
 *   expiry  the paid period's end (ms) or null; linked: the token this one
 *           replaced, or null
 */
export function readPlan(j, { product, now }) {
  const none = { state: 'gone', valid: false, ended: false, expiry: null, linked: null };
  if (!j || typeof j !== 'object') return none;
  const linked = typeof j.linkedPurchaseToken === 'string' && j.linkedPurchaseToken ? j.linkedPurchaseToken : null;
  const item = (Array.isArray(j.lineItems) ? j.lineItems : []).find((i) => i && i.productId === product);
  if (!item) return { ...none, state: 'other', linked };
  const expiry = time(item.expiryTime);
  const state = STATES[String(j.subscriptionState || '').replace(/^SUBSCRIPTION_STATE_/, '')] || 'other';
  const ahead = expiry != null && expiry > now;
  let valid = ((state === 'active' || state === 'grace') && expiry != null) || (state === 'canceled' && ahead);
  const ended = state === 'hold' || state === 'paused' || state === 'expired' || (state === 'canceled' && expiry != null && !ahead);
  if ((state === 'active' || state === 'grace') && expiry == null) return { state: 'other', valid: false, ended: false, expiry, linked };
  if (valid && j.acknowledgementState !== 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED') {
    const started = time(j.startTime);
    if (started == null || now - started >= ACK_MS) return { state: 'unacknowledged', valid: false, ended: false, expiry, linked };
  }
  return { state, valid, ended, expiry, linked };
}

/**
 * A plan's own end after Play's answer [plan] (readPlan's) at [now]; [before]
 * is the end it had (null for a new one). Valid: the paid end plus 3 days
 * (never behind now for an active or grace plan: Play's word counts, not a
 * late date). Ended: now, or the earlier end it already had, so it is set once
 * and later answers never move it. Otherwise unchanged.
 */
export function planEnd(plan, before, now) {
  if (plan.valid) return (plan.state === 'canceled' ? plan.expiry : Math.max(plan.expiry, now)) + SLACK_MS;
  if (plan.ended) return Math.min(before ?? now, now);
  return before ?? now;
}

/**
 * Whether the sweep asks Play about a plan row now: every hour in grace, on
 * hold or ended less than 30 days ago; once a day within 4 days of its end;
 * once a week otherwise. A row never asked about is due.
 */
export function planDue(row, now) {
  if (row.checked_at == null) return true;
  const ended = row.expires_at <= now;
  const every = row.state === 'grace' || row.state === 'hold' || (ended && now - row.expires_at < HOURLY_FOR_MS) ? HOUR
    : Math.abs(row.expires_at - now) <= DAILY_WITHIN_MS ? DAY : 7 * DAY;
  return now - row.checked_at >= every - EARLY_MS;
}

export const FAKE_STATES = ['active', 'grace', 'canceled', 'hold', 'paused', 'expired', 'pending', 'unacked', 'down'];
const FAKE_RE = /^test-plus-(active|grace|canceled|hold|paused|expired|pending|unacked|down|until(\d{1,12}))-/;

/** Whether [state] is one `plans fake` takes: FAKE_STATES' or until<unix seconds>. */
export const fakeState = (state) => FAKE_STATES.includes(state) || /^until\d{1,12}$/.test(String(state));

/**
 * VERIFY=fake's Play for a subscription token (server.mjs's header has the
 * table): test-plus-<state>-<anything>[~<linked token>]. [states] holds the
 * states `plans fake` set for single tokens. Null for any other token; throws
 * for `down`, as an outage does.
 */
export function fakeSubscription(token, { product, now, states = new Map() }) {
  const m = FAKE_RE.exec(token);
  if (!m) return null;
  const state = states.get(token) ?? m[1];
  if (state === 'down') throw new Error('play 503 (fake)');
  const cut = token.indexOf('~');
  const iso = (t) => new Date(t).toISOString();
  const until = /^until(\d+)$/.exec(state);
  const [name, expiry, started, acked] = until
    ? (Number(until[1]) * 1000 > now ? ['ACTIVE', Number(until[1]) * 1000, now - 10 * DAY, true] : ['EXPIRED', Number(until[1]) * 1000, now - 40 * DAY, true])
    : {
      active: ['ACTIVE', now + 30 * DAY, now - 10 * DAY, true],
      grace: ['IN_GRACE_PERIOD', now + 3 * DAY, now - 31 * DAY, true],
      canceled: ['CANCELED', now + 10 * DAY, now - 20 * DAY, true],
      hold: ['ON_HOLD', now - DAY, now - 40 * DAY, true],
      paused: ['PAUSED', now - DAY, now - 40 * DAY, true],
      expired: ['EXPIRED', now - DAY, now - 40 * DAY, true],
      pending: ['PENDING', now + 30 * DAY, now, false],
      unacked: ['ACTIVE', now + 26 * DAY, now - 4 * DAY, false],
    }[state];
  return {
    kind: 'androidpublisher#subscriptionPurchaseV2',
    subscriptionState: `SUBSCRIPTION_STATE_${name}`,
    startTime: iso(started),
    acknowledgementState: acked ? 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED' : 'ACKNOWLEDGEMENT_STATE_PENDING',
    lineItems: [{ productId: product, expiryTime: iso(expiry) }],
    ...(cut >= 0 && cut < token.length - 1 ? { linkedPurchaseToken: token.slice(cut + 1) } : {}),
  };
}
