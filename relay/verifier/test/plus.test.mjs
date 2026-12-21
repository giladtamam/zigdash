// ZigDash Plus (docs/design/pro-subscription.md, "Server" and its appendix):
// a Play subscription's Home. Google Play is a hook here (hooks.subscription:
// the answers purchases.subscriptionsv2.get would give), the clock is a hook,
// and the broker's dynamic security is a hook that records its commands, so
// nothing is sent anywhere. The last test runs against a real Mosquitto
// (skipped when it isn't installed): logins really switched off and on, and the
// deletion 90 days after a plan's end. Every key is made here.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import mqtt from 'mqtt';
import { expectContact, offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeSms } from '../signin.mjs';
import { commandOf, format } from '../cli.mjs';
import {
  ACK_MS, CHAIN_MAX, DAILY_WITHIN_MS, EARLY_MS, HOURLY_FOR_MS, SLACK_MS,
  fakeState, fakeSubscription, openToken, planDue, planEnd, readPlan, readPlanKey, sealToken,
} from '../plans.mjs';

const HOUR = 3600000, DAY = 86400000;
const PRODUCT = 'zigdash_plus';
const iso = (t) => new Date(t).toISOString();
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
const here = path.dirname(fileURLToPath(import.meta.url));

/** Play's answer for a subscription in [state] (ACTIVE, ON_HOLD …) paid until [expiry]. */
const sub = (state, expiry, { linked, acked = true, started = expiry - 30 * DAY, product = PRODUCT } = {}) => ({
  kind: 'androidpublisher#subscriptionPurchaseV2',
  subscriptionState: `SUBSCRIPTION_STATE_${state}`,
  startTime: iso(started),
  acknowledgementState: acked ? 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED' : 'ACKNOWLEDGEMENT_STATE_PENDING',
  lineItems: [{ productId: product, expiryTime: iso(expiry) }],
  ...(linked ? { linkedPurchaseToken: linked } : {}),
});

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

/**
 * A verifier with a plan key, its public routes on 127.0.0.1 without start():
 * `play` is Google Play (token -> answer, 'down' for an outage; unknown tokens
 * are no purchase), `asked` the tokens Play was asked about, `sent` the
 * broker's commands, `pushes` what the chat service was told.
 */
async function serve(t, { env = {}, start = Date.UTC(2026, 11, 1), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-')), fake = false } = {}) {
  const s = { clock: start, play: new Map(), asked: [], sent: [], pushes: [], logs: [], dir };
  const keyFile = path.join(dir, 'plan.key');
  if (!fs.existsSync(keyFile)) fs.writeFileSync(keyFile, crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  const chat = http.createServer(async (req, res) => {
    let raw = '';
    for await (const c of req) raw += c;
    s.pushes.push([req.url, JSON.parse(raw).home_id]);
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end('{"ok":true}');
  });
  await new Promise((r) => chat.listen(0, '127.0.0.1', r));
  const hooks = {
    now: () => s.clock, log: (...a) => s.logs.push(a.join(' ')), sms: fakeSms(),
    control: async (commands) => { s.sent.push(...commands); return commands.map((c) => ({ command: c.command })); },
  };
  if (!fake) {
    hooks.subscription = async (token) => {
      s.asked.push(token);
      const a = s.play.get(token);
      if (a === 'down') throw new Error('play 503');
      return a ?? null;
    };
  }
  const v = createVerifier({
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PLAN_KEY_FILE: keyFile, PASS_SECRET: 'a test pass secret', PAIR_PER_HOUR: '200',
    CHAT_TICKET_SECRET: 'a test ticket secret', CHAT_ACL_SECRET: 'a test acl secret', CHAT_INTERNAL_URL: `http://127.0.0.1:${chat.address().port}`,
    PEOPLE_CONTACTS: 'email,sms', SWEEP_MS: '0', ...env,
  }, hooks);
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  let ip = 0;
  const raw = (method, route, { body, headers = {}, auth } = {}) => fetch(`http://127.0.0.1:${server.address().port}${route}`, {
    method,
    headers: {
      'Content-Type': 'application/json', 'X-Forwarded-For': `198.51.${Math.floor(++ip / 250) % 250}.${ip % 250}`,
      ...(auth ? { Authorization: `Basic ${Buffer.from(`${auth.username}:${auth.password}`).toString('base64')}` } : {}), ...headers,
    },
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
  const call = async (method, route, opts) => { const res = await raw(method, route, opts); return { status: res.status, body: await res.json() }; };
  let stopped = false;
  const stop = async () => {
    if (stopped) return;
    stopped = true;
    await new Promise((r) => server.close(r));
    await new Promise((r) => chat.close(r));
    await v.stop();
  };
  t.after(stop);
  const pair = (token, extra = {}) => call('POST', '/v1/homes', { body: { store: 'play', purchaseToken: token, product: PRODUCT, ...extra } });
  const plan = (home, auth, token, extra = {}, route = 'plan') => call('POST', `/v1/homes/${home}/${route}`, { auth, body: { store: 'play', purchaseToken: token, product: PRODUCT, ...extra } });
  const status = async (home, auth) => (await call('GET', `/v1/homes/${home}`, { auth })).body;
  const homeRow = (id) => v.db.prepare('select * from homes where id = ?').get(id);
  const planRow = (id) => v.db.prepare('select * from plans where home = ?').get(id);
  /** The broker's commands since the last look, as "command username". */
  const commands = () => s.sent.splice(0).filter((c) => /able/.test(c.command)).map((c) => `${c.command} ${c.username}`);
  return Object.assign(s, { v, raw, call, pair, plan, status, homeRow, planRow, commands, stop, hooks, keyFile });
}

// ---------- plans.mjs: Play's answer, the end, how often, the key, the fake ----------

test('readPlan: which of Play\'s answers is a valid plan, which ends one, which moves nothing', () => {
  const now = Date.UTC(2026, 11, 1);
  const read = (j) => readPlan(j, { product: PRODUCT, now });
  const ahead = now + 10 * DAY, behind = now - DAY;
  const row = (j) => { const { state, valid, ended } = read(j); return [state, valid, ended]; };
  assert.deepEqual(row(sub('ACTIVE', ahead)), ['active', true, false]);
  assert.deepEqual(row(sub('ACTIVE', behind)), ['active', true, false], 'Play\'s word counts, not a late date');
  assert.deepEqual(row(sub('IN_GRACE_PERIOD', ahead)), ['grace', true, false]);
  assert.deepEqual(row(sub('IN_GRACE_PERIOD', behind)), ['grace', true, false]);
  assert.deepEqual(row(sub('CANCELED', ahead)), ['canceled', true, false], 'cancelled but paid until then');
  assert.deepEqual(row(sub('CANCELED', behind)), ['canceled', false, true]);
  assert.deepEqual(row(sub('ON_HOLD', behind)), ['hold', false, true]);
  assert.deepEqual(row(sub('PAUSED', ahead)), ['paused', false, true]);
  assert.deepEqual(row(sub('EXPIRED', behind)), ['expired', false, true]);
  assert.deepEqual(row(sub('EXPIRED', ahead)), ['expired', false, true], 'a revoked plan reads as expired before its date');
  assert.deepEqual(row(sub('PENDING', ahead)), ['pending', false, false]);
  assert.deepEqual(row(sub('PENDING_PURCHASE_CANCELED', ahead)), ['other', false, false]);
  assert.deepEqual(row(sub('SOMETHING_NEW', ahead)), ['other', false, false], 'a state not known here moves nothing');
  assert.deepEqual(row(null), ['gone', false, false]);
  assert.deepEqual(row('nonsense'), ['gone', false, false]);
  assert.deepEqual(row(sub('ACTIVE', ahead, { product: 'another_product' })), ['other', false, false]);
  assert.deepEqual(row({ ...sub('ACTIVE', ahead), lineItems: [{ productId: PRODUCT }] }), ['other', false, false], 'no end date');
  // The state's name with or without Play's prefix.
  assert.equal(read({ ...sub('ACTIVE', ahead), subscriptionState: 'ACTIVE' }).state, 'active');

  // Acknowledged, or bought less than 3 days ago.
  assert.equal(ACK_MS, 3 * DAY);
  assert.deepEqual(row(sub('ACTIVE', ahead, { acked: false, started: now - 3 * DAY + 1 })), ['active', true, false]);
  assert.deepEqual(row(sub('ACTIVE', ahead, { acked: false, started: now - 3 * DAY })), ['unacknowledged', false, false]);
  assert.deepEqual(row({ ...sub('ACTIVE', ahead, { acked: false }), startTime: undefined }), ['unacknowledged', false, false]);
  assert.deepEqual(row(sub('EXPIRED', behind, { acked: false })), ['expired', false, true], 'only a valid plan is asked for its acknowledgement');

  assert.equal(read(sub('ACTIVE', ahead)).expiry, ahead);
  assert.equal(read(sub('ACTIVE', ahead)).linked, null);
  assert.equal(read(sub('ACTIVE', ahead, { linked: 'the-old-token' })).linked, 'the-old-token');
  assert.equal(read(sub('EXPIRED', behind, { linked: 'the-old-token' })).linked, 'the-old-token');
});

test('planEnd: the paid end plus 3 days while valid; now, once, when it ends; unchanged otherwise', () => {
  const now = Date.UTC(2026, 11, 1);
  assert.equal(SLACK_MS, 3 * DAY);
  const end = (j, before) => planEnd(readPlan(j, { product: PRODUCT, now }), before, now);
  assert.equal(end(sub('ACTIVE', now + 10 * DAY), null), now + 13 * DAY);
  assert.equal(end(sub('ACTIVE', now + 10 * DAY), now - 5 * DAY), now + 13 * DAY, 'valid again: the old end is forgotten');
  assert.equal(end(sub('ACTIVE', now - DAY), null), now + 3 * DAY, 'active with a late date: 3 days from now');
  assert.equal(end(sub('IN_GRACE_PERIOD', now - DAY), null), now + 3 * DAY, 'grace keeps the Home on');
  assert.equal(end(sub('CANCELED', now + 2 * DAY), null), now + 5 * DAY);
  for (const state of ['ON_HOLD', 'PAUSED', 'EXPIRED']) {
    assert.equal(end(sub(state, now + 10 * DAY), now + 13 * DAY), now, `${state}: no slack`);
    assert.equal(end(sub(state, now - 9 * DAY), now - 6 * DAY), now - 6 * DAY, `${state}: set once, never moved later`);
  }
  assert.equal(end(sub('CANCELED', now - DAY), now + 2 * DAY), now);
  for (const j of [sub('PENDING', now + DAY), null, sub('ACTIVE', now + DAY, { product: 'x' }), sub('ACTIVE', now + DAY, { acked: false, started: now - 9 * DAY })]) {
    assert.equal(end(j, now + 2 * DAY), now + 2 * DAY, 'neither valid nor ended: the end it had');
  }
});

test('planDue: hourly in grace, on hold or ended less than 30 days ago; daily within 4 days of the end; weekly otherwise', () => {
  const now = Date.UTC(2026, 11, 1);
  const due = (row, since) => planDue({ ...row, checked_at: now - since }, now);
  assert.equal(HOURLY_FOR_MS, 30 * DAY);
  assert.equal(DAILY_WITHIN_MS, 4 * DAY);
  assert.equal(planDue({ state: 'active', expires_at: now + 20 * DAY, checked_at: null }, now), true, 'never asked');
  const far = { state: 'active', expires_at: now + 20 * DAY };
  assert.equal(due(far, 6 * DAY), false);
  assert.equal(due(far, 7 * DAY - EARLY_MS - 1), false);
  assert.equal(due(far, 7 * DAY - EARLY_MS), true, 'a sweep a few minutes early still counts');
  const near = { state: 'active', expires_at: now + 4 * DAY };
  assert.equal(due(near, 12 * HOUR), false);
  assert.equal(due(near, DAY), true);
  assert.equal(due({ state: 'active', expires_at: now + 4 * DAY + 1 }, DAY), false, 'just outside the 4 days');
  for (const state of ['grace', 'hold']) {
    assert.equal(due({ state, expires_at: now + 2 * DAY }, 30 * 60000), false);
    assert.equal(due({ state, expires_at: now + 2 * DAY }, HOUR), true, state);
    assert.equal(due({ state, expires_at: now - 200 * DAY }, HOUR), true, `${state}, however long ago`);
  }
  const ended = { state: 'expired', expires_at: now - 29 * DAY };
  assert.equal(due(ended, 30 * 60000), false);
  assert.equal(due(ended, HOUR), true);
  const longEnded = { state: 'expired', expires_at: now - 30 * DAY };
  assert.equal(due(longEnded, DAY), false, 'ended 30 days ago: weekly');
  assert.equal(due(longEnded, 7 * DAY), true);
  // An end that passed without Play's word (an outage, a purchase Play forgot): hourly as well.
  assert.equal(due({ state: 'active', expires_at: now - DAY }, HOUR), true);
});

test('the plan key: 32 bytes from a file only its owner reads; a token sealed for one Home opens for no other', (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plan-key-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const logs = [];
  const log = (m) => logs.push(m);
  const write = (name, text, mode = 0o600) => { const f = path.join(dir, name); fs.writeFileSync(f, text, { mode }); return f; };
  const bytes = crypto.randomBytes(32);
  assert.deepEqual(readPlanKey(write('hex', `${bytes.toString('hex')}\n`), log), bytes);
  assert.deepEqual(readPlanKey(write('b64', bytes.toString('base64')), log), bytes);
  assert.deepEqual(readPlanKey(write('b64url', bytes.toString('base64url')), log), bytes);
  assert.equal(readPlanKey(undefined, log), null);
  assert.equal(logs.length, 0);
  assert.equal(readPlanKey(write('open', bytes.toString('hex'), 0o644), log), null);
  assert.equal(readPlanKey(write('short', 'abcd'), log), null);
  assert.equal(readPlanKey(path.join(dir, 'missing'), log), null);
  assert.equal(logs.length, 3);
  assert.ok(logs.every((l) => /PLAN_KEY_FILE unreadable .*Plus requests answer 503/.test(l)), logs.join('\n'));
  assert.ok(!logs.join('\n').includes(bytes.toString('hex')));

  const token = 'a-purchase-token.AO-J1Ow-with_many~characters';
  const sealed = sealToken(bytes, 'aaaaaaaaaaaaaaaa', token);
  assert.ok(!sealed.includes(token) && !Buffer.from(sealed, 'base64url').toString('latin1').includes(token));
  assert.equal(openToken(bytes, 'aaaaaaaaaaaaaaaa', sealed), token);
  assert.notEqual(sealToken(bytes, 'aaaaaaaaaaaaaaaa', token), sealed, 'a fresh nonce each time');
  assert.throws(() => openToken(bytes, 'bbbbbbbbbbbbbbbb', sealed), 'another Home');
  assert.throws(() => openToken(crypto.randomBytes(32), 'aaaaaaaaaaaaaaaa', sealed), 'another key');
  assert.throws(() => openToken(bytes, 'aaaaaaaaaaaaaaaa', `${sealed.slice(0, -2)}AA`), 'changed');
});

test('VERIFY=fake: test-plus-<state>-…[~<linked token>] says what Play would', () => {
  const now = Date.UTC(2026, 11, 1);
  const read = (token, states) => readPlan(fakeSubscription(token, { product: PRODUCT, now, states }), { product: PRODUCT, now });
  const row = (token, states) => { const { state, valid, ended } = read(token, states); return [state, valid, ended]; };
  assert.deepEqual(row('test-plus-active-A'), ['active', true, false]);
  assert.equal(read('test-plus-active-A').expiry, now + 30 * DAY);
  assert.deepEqual(row('test-plus-grace-A'), ['grace', true, false]);
  assert.deepEqual(row('test-plus-canceled-A'), ['canceled', true, false]);
  assert.deepEqual(row('test-plus-hold-A'), ['hold', false, true]);
  assert.deepEqual(row('test-plus-paused-A'), ['paused', false, true]);
  assert.deepEqual(row('test-plus-expired-A'), ['expired', false, true]);
  assert.deepEqual(row('test-plus-pending-A'), ['pending', false, false]);
  assert.deepEqual(row('test-plus-unacked-A'), ['unacknowledged', false, false]);
  const at = Math.floor(now / 1000);
  assert.deepEqual(row(`test-plus-until${at + 60}-A`), ['active', true, false]);
  assert.equal(read(`test-plus-until${at + 60}-A`).expiry, (at + 60) * 1000);
  assert.deepEqual(row(`test-plus-until${at}-A`), ['expired', false, true]);
  assert.throws(() => fakeSubscription('test-plus-down-A', { product: PRODUCT, now }), /play 503/);
  // No subscription: a purchase of Pro, a state that isn't one, nothing after the state.
  for (const token of ['test-pro-A', 'test-plus-nonsense-A', 'test-plus-active', 'free-user']) assert.equal(fakeSubscription(token, { product: PRODUCT, now }), null, token);
  // The token it replaced: everything after the first ~.
  assert.equal(read('test-plus-active-B~test-plus-active-A').linked, 'test-plus-active-A');
  assert.equal(read('test-plus-active-C~test-plus-active-B~test-plus-active-A').linked, 'test-plus-active-B~test-plus-active-A');
  assert.equal(read('test-plus-active-B~').linked, null);
  // `plans fake` changes one token's state, and no other's.
  const states = new Map([['test-plus-active-A', 'hold']]);
  assert.deepEqual(row('test-plus-active-A', states), ['hold', false, true]);
  assert.deepEqual(row('test-plus-active-B', states), ['active', true, false]);
  assert.ok(fakeState('grace') && fakeState('until1800000000') && fakeState('down'));
  assert.ok(!fakeState('clear') && !fakeState('nonsense') && !fakeState(undefined));
});

// ---------- pairing: POST /v1/homes ----------

test('POST /v1/homes with a Plus token: every state Play can answer', async (t) => {
  const s = await serve(t);
  const paid = s.clock + 20 * DAY;

  await t.test('ACTIVE (a free trial too): a plus Home, on until the paid end plus 3 days', async () => {
    s.play.set('tok-active', sub('ACTIVE', paid));
    const r = await s.pair('tok-active');
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.deepEqual(Object.keys(r.body).sort(), ['expires_at', 'homeId', 'hub', 'kind', 'phone']);
    assert.equal(r.body.kind, 'plus');
    assert.equal(r.body.expires_at, paid + 3 * DAY);
    assert.deepEqual(await s.status(r.body.homeId, r.body.phone), { kind: 'plus', expires_at: paid + 3 * DAY, ended: false });
    assert.deepEqual({ ...s.homeRow(r.body.homeId) }, { id: r.body.homeId, token_hash: sha('tok-active'), created: s.clock, kind: 'plus', expires_at: paid + 3 * DAY, disabled_at: null, people_ok: null });
    const p = s.planRow(r.body.homeId);
    assert.deepEqual([p.store, p.linked, p.state, p.expires_at, p.checked_at, p.extend_until], ['play', null, 'active', paid + 3 * DAY, s.clock, null]);
    // The token is kept, encrypted with the plan key: nowhere in the database as it is.
    assert.ok(!JSON.stringify(s.v.db.prepare('select * from plans').all()).includes('tok-active'));
    assert.equal(openToken(readPlanKey(s.keyFile), r.body.homeId, p.token_enc), 'tok-active');
    assert.ok(s.v.entitled(r.body.homeId));
  });

  await t.test('IN_GRACE_PERIOD: admitted, with payment_issue', async () => {
    s.play.set('tok-grace', sub('IN_GRACE_PERIOD', s.clock + 2 * DAY));
    const r = await s.pair('tok-grace');
    assert.equal(r.status, 200);
    assert.equal(r.body.payment_issue, true);
    assert.deepEqual(await s.status(r.body.homeId, r.body.phone), { kind: 'plus', expires_at: s.clock + 5 * DAY, ended: false, payment_issue: true });
  });

  await t.test('CANCELED with its paid end ahead: admitted until then; not acknowledged yet but bought today: admitted', async () => {
    s.play.set('tok-canceled', sub('CANCELED', s.clock + 6 * DAY));
    const r = await s.pair('tok-canceled');
    assert.deepEqual([r.status, r.body.kind, r.body.expires_at, r.body.payment_issue], [200, 'plus', s.clock + 9 * DAY, undefined]);
    s.play.set('tok-new', sub('ACTIVE', s.clock + 7 * DAY, { acked: false, started: s.clock - HOUR }));
    assert.equal((await s.pair('tok-new')).status, 200);
  });

  await t.test('ON_HOLD, PAUSED, EXPIRED, PENDING, CANCELED past its end, not acknowledged after 3 days, another product, unknown: 402 no_plan, no Home', async () => {
    const homes = s.v.db.prepare('select count(*) as n from homes').get().n;
    const cases = [
      ['ON_HOLD', sub('ON_HOLD', s.clock - DAY), 'hold'], ['PAUSED', sub('PAUSED', paid), 'paused'], ['EXPIRED', sub('EXPIRED', s.clock - DAY), 'expired'],
      ['PENDING', sub('PENDING', paid), 'pending'], ['CANCELED', sub('CANCELED', s.clock - 1), 'canceled'],
      ['unacked', sub('ACTIVE', paid, { acked: false, started: s.clock - 4 * DAY }), 'unacknowledged'],
      ['product', sub('ACTIVE', paid, { product: 'zigdash_other' }), 'other'],
    ];
    for (const [name, answer, state] of cases) {
      s.play.set(`tok-${name}`, answer);
      assert.deepEqual(await s.pair(`tok-${name}`), { status: 402, body: { error: 'no_plan', state } }, name);
    }
    assert.deepEqual(await s.pair('tok-nobody-knows'), { status: 402, body: { error: 'no_plan' } });
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, homes);
    assert.equal(s.v.db.prepare('select count(*) as n from plans').get().n, homes);
  });

  await t.test('Play not answering: 503, nothing made', async () => {
    const homes = s.v.db.prepare('select count(*) as n from homes').get().n;
    s.play.set('tok-outage', 'down');
    assert.deepEqual(await s.pair('tok-outage'), { status: 503, body: { error: 'Play did not answer' } });
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, homes);
  });

  await t.test('without `product` a token is a purchase of Pro, as ever: Play is not asked about a subscription', async () => {
    s.asked.length = 0;
    assert.deepEqual(await s.call('POST', '/v1/homes', { body: { store: 'play', purchaseToken: 'tok-active' } }), { status: 402, body: { error: 'no Pro purchase' } });
    assert.deepEqual(await s.call('POST', '/v1/homes', { body: { store: 'play', purchaseToken: 'tok-active', product: 'zigdash_pro' } }), { status: 402, body: { error: 'no Pro purchase' } });
    assert.deepEqual(s.asked, []);
    // And a purchase of Pro sent as Plus is no plan.
    assert.deepEqual(await s.pair('test-pro-NOT-A-PLAN'), { status: 402, body: { error: 'no_plan' } });
    assert.deepEqual(await s.pair('tok-active', { store: 'apple' }), { status: 402, body: { error: 'no_plan' } }, 'no Plus on the App Store before stage 5');
  });

  await t.test('the same token again pairs the same Home, with start_over as for a purchase', async () => {
    const first = s.homeRow(s.v.db.prepare('select id from homes where token_hash = ?').get(sha('tok-active')).id);
    assert.deepEqual(await s.pair('tok-active', { start_over: false }), { status: 409, body: { error: 'home_in_use' } });
    const again = await s.pair('tok-active', { start_over: true });
    assert.equal(again.status, 200);
    assert.equal(again.body.homeId, first.id);
    assert.deepEqual(s.v.db.prepare('select username from phones where home = ?').all(first.id).map((p) => p.username), [again.body.phone.username]);
    assert.equal(s.v.db.prepare('select count(*) as n from homes where token_hash = ?').get(sha('tok-active')).n, 1);
  });

  await t.test('without a plan key: 503, and a purchase of Pro still pairs', async (tt) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-nokey-'));
    const n = await serve(tt, { dir, env: { PLAN_KEY_FILE: path.join(dir, 'missing') } });
    n.play.set('tok-a', sub('ACTIVE', paid));
    assert.deepEqual(await n.pair('tok-a'), { status: 503, body: { error: 'plan key missing' } });
    assert.deepEqual(n.asked, [], 'Play isn\'t asked for a plan that can\'t be kept');
    assert.equal((await n.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-NOKEY' } })).status, 200);
    assert.equal(n.v.ops['health check']().plan_key, false);
  });
});

test('a token that replaced another (month to year) pairs the Home the old one holds, never a second', async (t) => {
  const s = await serve(t);
  const paid = s.clock + 20 * DAY;
  s.play.set('tok-1', sub('ACTIVE', paid));
  const home = (await s.pair('tok-1')).body.homeId;

  // Play ends the old token at once and names it in the new one.
  s.play.set('tok-1', sub('EXPIRED', s.clock));
  s.play.set('tok-2', sub('ACTIVE', s.clock + 365 * DAY, { linked: 'tok-1' }));
  const r = await s.pair('tok-2', { start_over: true });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal(r.body.homeId, home);
  assert.equal(r.body.expires_at, s.clock + 368 * DAY);
  assert.equal(s.homeRow(home).token_hash, sha('tok-2'));
  assert.equal(s.planRow(home).linked, sha('tok-1'), 'the replaced token, as its hash');
  assert.equal(openToken(readPlanKey(s.keyFile), home, s.planRow(home).token_enc), 'tok-2');
  assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, 1);
  assert.deepEqual(await s.pair('tok-1'), { status: 402, body: { error: 'no_plan', state: 'expired' } }, 'the old token is no plan any more');

  await t.test('a chain: each step back that no Home holds is asked from Play', async () => {
    // tok-4 replaced tok-3, which no Home ever saw; tok-3 replaced tok-2.
    s.play.set('tok-3', sub('EXPIRED', s.clock, { linked: 'tok-2' }));
    s.play.set('tok-4', sub('ACTIVE', s.clock + 30 * DAY, { linked: 'tok-3' }));
    s.asked.length = 0;
    const c = await s.pair('tok-4', { start_over: true });
    assert.equal(c.body.homeId, home);
    assert.deepEqual(s.asked, ['tok-4', 'tok-3']);
    assert.equal(s.homeRow(home).token_hash, sha('tok-4'));
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, 1);
  });

  await t.test('Play silent in the middle of the chain: 503, never a second Home', async () => {
    s.play.set('tok-5', 'down');
    s.play.set('tok-6', sub('ACTIVE', s.clock + 30 * DAY, { linked: 'tok-5' }));
    assert.deepEqual(await s.pair('tok-6', { start_over: true }), { status: 503, body: { error: 'Play did not answer' } });
    assert.equal(s.homeRow(home).token_hash, sha('tok-4'));
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, 1);
  });

  await t.test('a chain that leads to no Home within 5 steps: a new Home', async () => {
    assert.equal(CHAIN_MAX, 5);
    for (let i = 1; i <= 7; i++) s.play.set(`old-${i}`, sub('EXPIRED', s.clock, { linked: `old-${i + 1}` }));
    s.play.set('tok-far', sub('ACTIVE', s.clock + 30 * DAY, { linked: 'old-1' }));
    s.asked.length = 0;
    const far = await s.pair('tok-far');
    assert.equal(far.status, 200);
    assert.notEqual(far.body.homeId, home);
    assert.deepEqual(s.asked, ['tok-far', 'old-1', 'old-2', 'old-3', 'old-4'], 'five tokens looked up, four of them asked about');
    assert.equal(s.v.db.prepare('select count(*) as n from homes').get().n, 2);
  });
});

// ---------- /plan ----------

test('POST /v1/homes/<id>/plan: the Home\'s own token, a token that replaced it, and nobody else\'s', async (t) => {
  const s = await serve(t);
  const paid = s.clock + 20 * DAY;
  s.play.set('tok-a', sub('ACTIVE', paid));
  const a = (await s.pair('tok-a')).body;
  const A = a.homeId;
  s.commands();

  await t.test('the phone\'s login is needed', async () => {
    assert.equal((await s.plan(A, null, 'tok-a')).status, 401);
    assert.equal((await s.plan(A, { username: a.phone.username, password: 'wrong' }, 'tok-a')).status, 401);
    assert.equal((await s.call('POST', `/v1/homes/${A}/plan`, { auth: a.phone, body: { product: PRODUCT } })).status, 400);
  });

  await t.test('its own token again: read from Play again, {kind, expires_at}', async () => {
    s.play.set('tok-a', sub('ACTIVE', paid + 30 * DAY));
    s.clock += HOUR;
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a'), { status: 200, body: { kind: 'plus', expires_at: paid + 33 * DAY } });
    assert.equal(s.planRow(A).checked_at, s.clock);
    s.play.set('tok-a', sub('IN_GRACE_PERIOD', s.clock + DAY));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 4 * DAY, payment_issue: true } });
    s.play.set('tok-a', sub('ACTIVE', paid + 30 * DAY));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a', {}, 'upgrade'), { status: 200, body: { kind: 'plus', expires_at: paid + 33 * DAY } }, '/upgrade is the same route');
    assert.deepEqual(s.pushes, [], 'nothing changed for the chat service');
  });

  await t.test('a token that replaced it (linked): the Home is bound to it', async () => {
    s.play.set('tok-a', sub('EXPIRED', s.clock));
    s.play.set('tok-a2', sub('ACTIVE', s.clock + 365 * DAY, { linked: 'tok-a' }));
    s.asked.length = 0;
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a2'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 368 * DAY } });
    assert.deepEqual(s.asked, ['tok-a2'], 'the link is proof: the old token isn\'t asked about');
    assert.equal(s.homeRow(A).token_hash, sha('tok-a2'));
    assert.equal(s.planRow(A).linked, sha('tok-a'));
  });

  await t.test('takeover refused: another plan\'s token while Play still calls this Home\'s own valid is 409 home_has_plan', async () => {
    // A second paired phone with a subscription of its own.
    s.play.set('tok-other', sub('ACTIVE', s.clock + 30 * DAY));
    const before = { home: { ...s.homeRow(A) }, plan: { ...s.planRow(A) } };
    s.asked.length = 0;
    s.clock += HOUR;
    assert.deepEqual(await s.plan(A, a.phone, 'tok-other'), { status: 409, body: { error: 'home_has_plan' } });
    assert.deepEqual(s.asked, ['tok-other', 'tok-a2'], 'Play is asked about the stored token now');
    assert.equal(s.homeRow(A).token_hash, before.home.token_hash);
    assert.equal(s.planRow(A).token_enc, before.plan.token_enc);
    assert.equal(s.planRow(A).checked_at, s.clock, 'what Play just said about the Home\'s own plan is kept');
    // Play silent about the stored token: 503, never a refusal and never a takeover.
    s.play.set('tok-a2', 'down');
    assert.deepEqual(await s.plan(A, a.phone, 'tok-other'), { status: 503, body: { error: 'Play did not answer' } });
    assert.equal(s.homeRow(A).token_hash, before.home.token_hash);
    s.play.set('tok-other', 'down');
    assert.deepEqual(await s.plan(A, a.phone, 'tok-other'), { status: 503, body: { error: 'Play did not answer' } });
    s.play.set('tok-a2', sub('ACTIVE', s.clock + 365 * DAY, { linked: 'tok-a' }));
  });

  await t.test('subscribed again right after an expiry (unlinked): accepted, though the stored end still has its 3 days of slack', async () => {
    s.play.set('tok-b', sub('ACTIVE', s.clock + 2 * DAY));
    const b = (await s.pair('tok-b')).body;
    const B = b.homeId;
    s.clock += 2 * DAY + HOUR; // the paid period is over; the Home is still on (slack) and no sweep ran
    assert.ok(s.v.entitled(B));
    s.play.set('tok-b', sub('EXPIRED', s.clock - HOUR));
    s.play.set('tok-b-again', sub('ACTIVE', s.clock + 30 * DAY));
    s.asked.length = 0;
    assert.deepEqual(await s.plan(B, b.phone, 'tok-b-again'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 33 * DAY } });
    assert.deepEqual(s.asked, ['tok-b-again', 'tok-b']);
    assert.equal(s.homeRow(B).token_hash, sha('tok-b-again'));
    assert.equal(s.planRow(B).linked, null);
    assert.equal(s.homeRow(B).disabled_at, null);
    await s.v.sweep();
    assert.ok(s.v.entitled(B) && s.homeRow(B).disabled_at === null, 'the next sweep leaves it on');
    // A token Play no longer knows at all (long expired) is over as well.
    s.play.delete('tok-b-again');
    s.play.set('tok-b-third', sub('ACTIVE', s.clock + 30 * DAY));
    assert.equal((await s.plan(B, b.phone, 'tok-b-third')).status, 200);
    assert.equal(s.homeRow(B).token_hash, sha('tok-b-third'));
  });

  await t.test('a token another Home holds, or one that replaced another Home\'s: 409 purchase_has_home', async () => {
    s.play.set('tok-c', sub('ACTIVE', s.clock + 30 * DAY));
    const C = (await s.pair('tok-c')).body.homeId;
    assert.deepEqual(await s.plan(A, a.phone, 'tok-c'), { status: 409, body: { error: 'purchase_has_home' } });
    s.play.set('tok-c2', sub('ACTIVE', s.clock + 365 * DAY, { linked: 'tok-c' }));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-c2'), { status: 409, body: { error: 'purchase_has_home' } });
    assert.equal(s.homeRow(A).token_hash, sha('tok-a2'));
    assert.equal(s.homeRow(C).token_hash, sha('tok-c'));
  });

  await t.test('a token that is no plan: 402; the Home\'s own token now on hold ends the Home here, not at the next sweep', async () => {
    assert.deepEqual(await s.plan(A, a.phone, 'tok-nobody-knows'), { status: 402, body: { error: 'no_plan' } });
    s.play.set('tok-held', sub('ON_HOLD', s.clock));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-held'), { status: 402, body: { error: 'no_plan', state: 'hold' } });
    assert.ok(s.v.entitled(A), 'someone else\'s token on hold says nothing about this Home');
    s.commands();
    s.play.set('tok-a2', sub('ON_HOLD', s.clock));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a2'), { status: 402, body: { error: 'no_plan', state: 'hold' } });
    assert.deepEqual(await s.status(A, a.phone), { kind: 'plus', expires_at: s.clock, ended: true, payment_issue: true });
    assert.deepEqual(s.commands(), [`disableClient hub-${A}`, `disableClient ${a.phone.username}`]);
    assert.deepEqual(s.pushes.splice(0), [['/v1/internal/home-changed', A]]);
    // The card fixed: the same token is valid again, and the post brings the Home back at once.
    s.play.set('tok-a2', sub('ACTIVE', s.clock + 30 * DAY, { linked: 'tok-a' }));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a2'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 33 * DAY } });
    assert.deepEqual(s.commands(), [`enableClient hub-${A}`, `enableClient ${a.phone.username}`]);
    assert.deepEqual(s.pushes.splice(0), [['/v1/internal/home-changed', A]]);
  });

  await t.test('an ended Home takes an unlinked token without Play being asked twice about nothing', async () => {
    s.play.set('tok-a2', sub('EXPIRED', s.clock));
    s.clock += 8 * DAY;
    await s.v.sweep();
    assert.ok(!s.v.entitled(A) && s.homeRow(A).disabled_at != null);
    s.commands();
    s.pushes.length = 0;
    s.play.set('tok-a-new', sub('ACTIVE', s.clock + 30 * DAY));
    assert.deepEqual(await s.plan(A, a.phone, 'tok-a-new'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 33 * DAY } });
    assert.deepEqual(s.commands(), [`enableClient hub-${A}`, `enableClient ${a.phone.username}`], 'switched back on');
    assert.deepEqual(s.pushes, [['/v1/internal/home-changed', A]], 'and the chat service is told');
    assert.equal(s.homeRow(A).disabled_at, null);
  });
});

test('a kind-null Home (today\'s Pro) never becomes plus; a founder Home only when asked', async (t) => {
  const s = await serve(t);
  s.play.set('tok-plus', sub('ACTIVE', s.clock + 30 * DAY));
  const pro = (await s.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-OWNER' } })).body;
  const P = pro.homeId;
  const before = { ...s.homeRow(P) };
  assert.deepEqual([pro.kind, pro.expires_at], [null, null]);

  await t.test('a Plus token on an owner\'s Home: 409 home_is_owner, Play not even asked, the row untouched', async () => {
    s.asked.length = 0;
    for (const route of ['plan', 'upgrade']) {
      assert.deepEqual(await s.plan(P, pro.phone, 'tok-plus', { upgrade: true }, route), { status: 409, body: { error: 'home_is_owner' } });
    }
    assert.deepEqual(s.asked, []);
    assert.deepEqual({ ...s.homeRow(P) }, before);
    assert.equal(s.planRow(P), undefined);
    // Its own purchase again: as before, and still no end.
    assert.deepEqual(await s.call('POST', `/v1/homes/${P}/plan`, { auth: pro.phone, body: { purchaseToken: 'test-pro-OWNER' } }), { status: 200, body: { kind: null, expires_at: null } });
    assert.deepEqual(await s.call('POST', `/v1/homes/${P}/upgrade`, { auth: pro.phone, body: { purchaseToken: 'test-pro-ANOTHER' } }), { status: 400, body: { error: 'not a founder home' } });
    s.clock += 400 * DAY;
    assert.deepEqual(await s.v.sweep(), { disabled: 0, enabled: 0, deleted: 0, kept: 0, notified: 0, failed: 0, plans_checked: 0, plans_failed: 0, moves_applied: 0, moves_void: 0 });
    assert.deepEqual({ ...s.homeRow(P) }, before, 'no sweep ever touches it');
    assert.deepEqual(await s.status(P, pro.phone), { kind: null, expires_at: null, ended: false });
    assert.ok(s.v.entitled(P));
    s.clock -= 400 * DAY;
  });

  await t.test('a chat ticket for an owner\'s Home still needs its purchase', async () => {
    assert.equal((await s.call('POST', `/v1/homes/${P}/chat-ticket`, { auth: pro.phone, body: {} })).status, 400);
    assert.equal((await s.call('POST', `/v1/homes/${P}/chat-ticket`, { auth: pro.phone, body: { purchase_token: 'test-pro-OWNER' } })).status, 200);
  });

  const codes = (await s.v.ops['passes new']({ count: 3, days: 90 })).codes;
  const redeem = async (code) => (await s.call('POST', '/v1/homes', { body: { store: 'founder', purchaseToken: code, redeem_nonce: crypto.randomBytes(12).toString('base64url') } })).body;

  await t.test('a founder Home: the automatic post is refused; the asked upgrade makes it plus and keeps the pass\'s days', async () => {
    const f = await redeem(codes[0]);
    const F = f.homeId;
    const passEnd = s.clock + 90 * DAY;
    s.pushes.length = 0;
    assert.deepEqual(await s.plan(F, f.phone, 'tok-plus'), { status: 409, body: { error: 'home_is_founder' } });
    assert.deepEqual(await s.plan(F, f.phone, 'tok-plus', { upgrade: false }), { status: 409, body: { error: 'home_is_founder' } });
    assert.equal(s.homeRow(F).kind, 'founder');
    assert.equal(s.homeRow(F).expires_at, passEnd);
    // Asked: the plan's own end is 33 days away, the pass still has 90: the Home stays on for the 90.
    assert.deepEqual(await s.plan(F, f.phone, 'tok-plus', { upgrade: true }), { status: 200, body: { kind: 'plus', expires_at: passEnd } });
    assert.deepEqual([s.planRow(F).expires_at, s.planRow(F).extend_until], [s.clock + 33 * DAY, passEnd]);
    assert.deepEqual(s.pushes.splice(0), [['/v1/internal/home-changed', F]]);
    assert.equal((await s.v.ops['passes list']()).passes.find((p) => p.home === F).state, 'upgraded');
    // The plan lapses at once: the pass's days still hold.
    s.play.set('tok-plus', sub('EXPIRED', s.clock));
    s.clock += 40 * DAY;
    await s.v.sweep();
    assert.ok(s.v.entitled(F));
    assert.equal(s.homeRow(F).expires_at, passEnd);
    s.clock += 51 * DAY;
    await s.v.sweep();
    assert.ok(!s.v.entitled(F) && s.homeRow(F).disabled_at != null, 'and end with it');
    s.clock -= 91 * DAY;
  });

  await t.test('/upgrade with a Plus token is the asked upgrade; an ended founder Home comes back on with no days kept', async () => {
    const f = await redeem(codes[1]);
    const F = f.homeId;
    await s.v.ops['passes revoke']({ pass: codes[1] });
    assert.ok(!s.v.entitled(F));
    s.commands();
    s.play.set('tok-plus-2', sub('ACTIVE', s.clock + 30 * DAY));
    assert.deepEqual(await s.plan(F, f.phone, 'tok-plus-2', {}, 'upgrade'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 33 * DAY } });
    assert.equal(s.planRow(F).extend_until, null);
    assert.deepEqual(s.commands(), [`enableClient hub-${F}`, `enableClient ${f.phone.username}`]);
    // The founder's commands no longer move this Home.
    await s.v.ops['passes unrevoke']({ pass: codes[1] });
    await s.v.ops['passes extend']({ pass: codes[1], days: 900 });
    assert.equal(s.homeRow(F).expires_at, s.clock + 33 * DAY);
  });

  await t.test('a purchase of Pro on a plus or founder Home makes it an owner\'s for good: no end, no plan row', async () => {
    s.play.set('tok-plus-3', sub('ACTIVE', s.clock + 30 * DAY));
    const p = (await s.pair('tok-plus-3')).body;
    assert.deepEqual(await s.call('POST', `/v1/homes/${p.homeId}/plan`, { auth: p.phone, body: { store: 'play', purchaseToken: 'test-pro-BOUGHT' } }), { status: 200, body: { kind: null, expires_at: null } });
    assert.deepEqual({ ...s.homeRow(p.homeId) }, { id: p.homeId, token_hash: sha('test-pro-BOUGHT'), created: s.clock, kind: null, expires_at: null, disabled_at: null, people_ok: null });
    assert.equal(s.planRow(p.homeId), undefined);
    assert.deepEqual(await s.plan(p.homeId, p.phone, 'tok-plus-3'), { status: 409, body: { error: 'home_is_owner' } }, 'and never back');
    s.clock += 60 * DAY;
    await s.v.sweep();
    assert.ok(s.v.entitled(p.homeId) && s.homeRow(p.homeId).disabled_at === null);
    s.clock -= 60 * DAY;
    const f = await redeem(codes[2]);
    assert.deepEqual(await s.call('POST', `/v1/homes/${f.homeId}/upgrade`, { auth: f.phone, body: { store: 'play', purchaseToken: 'test-pro-FOUNDER' } }), { status: 200, body: { kind: null, expires_at: null } });
    assert.equal(s.homeRow(f.homeId).kind, null);
  });
});

// ---------- lapse and return ----------

test('lapse and return: an ended plan switches the Home off, says plan_ended everywhere, and Play\'s word brings it back', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-'));
  fs.writeFileSync(path.join(dir, 'people.key'), crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  const s = await serve(t, { dir, env: { PEOPLE_KEY_FILE: path.join(dir, 'people.key') } });
  const sms = s.hooks.sms;
  const paid = s.clock + 20 * DAY;
  s.play.set('tok-l', sub('ACTIVE', paid));
  const l = (await s.pair('tok-l')).body;
  const L = l.homeId;

  /** A request signed by [who] ({phone, key}); [auth] adds the Home's phone login. */
  const as = (who, method, route, body, auth) => {
    const text = body === undefined ? '' : JSON.stringify(body);
    const time = String(Math.floor(s.clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, route, time, nonce, Buffer.from(text))), who.key.privateKey);
    return s.call(method, route, { body, auth, headers: { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
  };
  const signIn = async (number) => {
    const key = deviceKey();
    expectContact(s.v, { number });
    assert.equal((await s.call('POST', '/v1/people/signin/start', { body: { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version } })).status, 200);
    const r = await s.call('POST', '/v1/people/signin/verify', { body: { number, code: sms.lastCode(number), devicePub: key.publicKey } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key };
  };
  const owner = await signIn('+972501000001');
  offerPeople(s.v, L); // People is turned on only for a marked Home
  assert.deepEqual(await as(owner, 'POST', '/v1/people/owner', { home: L }, l.phone), { status: 200, body: { home: L, role: 'owner' } });
  // A one-time link made while the plan ran.
  const linkToken = crypto.randomBytes(16).toString('base64url');
  s.v.db.prepare('insert into people_links (id, home, gate, gate_name, label, hash, creator, created, expires_at, presses) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)')
    .run(crypto.randomBytes(8).toString('hex'), L, 'gate-1', 'Gate', 'Courier', sha(linkToken), owner.person, s.clock, s.clock + 400 * DAY, 5);
  const topics = { client_id: 'tg-1', request_topic: `homes/${L}/x/${crypto.randomBytes(12).toString('hex')}`, answer_topic: `homes/${L}/x/${crypto.randomBytes(12).toString('hex')}` };

  await t.test('while the plan runs: a chat ticket needs only the phone\'s login (entitled() is asked, not Play), People works', async () => {
    s.asked.length = 0;
    assert.equal((await s.call('POST', `/v1/homes/${L}/chat-ticket`, { auth: l.phone, body: topics })).status, 200);
    assert.equal((await s.call('POST', `/v1/homes/${L}/chat-ticket`, { auth: l.phone, body: { purchase_token: 'anything', ...topics } })).status, 200, 'a token sent is ignored');
    assert.deepEqual(s.asked, []);
    assert.equal((await s.call('POST', `/v1/homes/${L}/hub`, { auth: l.phone })).status, 200);
    const home = (await as(owner, 'GET', '/v1/people/home')).body.homes[0];
    assert.deepEqual(home, { home: L, role: 'owner', gates: [], offline: true }, 'no hub in this test: offline, as ever');
    assert.equal((await s.raw('GET', `/l/${linkToken}`)).status, 200);
    assert.equal((await as(owner, 'POST', '/v1/people/invites', { home: L, name: 'Mom', number: '+972501000002' })).status, 200);
    assert.equal((await as(owner, 'POST', '/v1/people/service', { home: L }, l.phone)).status, 200);
  });

  await t.test('renewed: the weekly ask reads the new paid end; nothing is switched', async () => {
    s.commands();
    s.clock += 7 * DAY;
    s.play.set('tok-l', sub('ACTIVE', paid + 30 * DAY));
    const out = await s.v.sweep();
    assert.deepEqual([out.plans_checked, out.disabled, out.enabled], [1, 0, 0]);
    assert.equal(s.homeRow(L).expires_at, paid + 33 * DAY);
    assert.deepEqual(s.commands(), []);
  });

  let endedAt;
  await t.test('ON_HOLD: the end is now, with no slack; logins off; ended and payment_issue', async () => {
    s.clock += 7 * DAY;
    s.play.set('tok-l', sub('ON_HOLD', s.clock - HOUR));
    const out = await s.v.sweep();
    endedAt = s.clock;
    assert.deepEqual([out.plans_checked, out.disabled], [1, 1]);
    assert.deepEqual(s.commands(), [`disableClient hub-${L}`, `disableClient ${l.phone.username}`]);
    assert.deepEqual([s.planRow(L).state, s.planRow(L).expires_at, s.homeRow(L).expires_at, s.homeRow(L).disabled_at], ['hold', endedAt, endedAt, endedAt]);
    assert.deepEqual(await s.status(L, l.phone), { kind: 'plus', expires_at: endedAt, ended: true, payment_issue: true, people: true });
    assert.ok(!s.v.entitled(L));
  });

  await t.test('the end is set once: later sweeps never move it', async () => {
    for (const state of ['ON_HOLD', 'EXPIRED', 'EXPIRED']) {
      s.clock += HOUR;
      s.play.set('tok-l', sub(state, endedAt - HOUR));
      assert.equal((await s.v.sweep()).plans_checked, 1);
      assert.deepEqual([s.planRow(L).expires_at, s.homeRow(L).expires_at, s.homeRow(L).disabled_at], [endedAt, endedAt, endedAt]);
    }
    assert.equal(s.planRow(L).state, 'expired');
    assert.deepEqual(await s.status(L, l.phone), { kind: 'plus', expires_at: endedAt, ended: true, people: true }, 'expired: no payment to fix');
    assert.deepEqual(s.commands(), []);
  });

  await t.test('the phone routes: 402 plan_ended (not pass_ended); a ticket without link topics still comes', async () => {
    assert.deepEqual(await s.call('POST', `/v1/homes/${L}/hub`, { auth: l.phone }), { status: 402, body: { error: 'plan_ended' } });
    assert.deepEqual(await s.call('POST', `/v1/homes/${L}/phones`, { auth: l.phone }), { status: 402, body: { error: 'plan_ended' } });
    assert.deepEqual(await s.call('POST', `/v1/homes/${L}/chat-ticket`, { auth: l.phone, body: topics }), { status: 402, body: { error: 'plan_ended' } });
    assert.equal((await s.call('POST', `/v1/homes/${L}/chat-ticket`, { auth: l.phone, body: { client_id: 'tg-1' } })).status, 200, 'to list and remove links');
    assert.equal((await s.call('GET', `/v1/homes/${L}/phones`, { auth: l.phone })).status, 200);
  });

  await t.test('People: no new invites, links or keys (402 plan_ended); the invited are told plan_ended, not offline', async () => {
    const ended = { status: 402, body: { error: 'plan_ended' } };
    assert.deepEqual(await as(owner, 'POST', '/v1/people/invites', { home: L, name: 'Dad', number: '+972501000003' }), ended);
    assert.deepEqual(await as(owner, 'POST', '/v1/people/links', { home: L, gate: 'gate-1', label: 'Courier', days: 1, presses: 1 }), ended);
    assert.deepEqual(await as(owner, 'POST', '/v1/people/service', { home: L }, l.phone), ended);
    assert.deepEqual(await as(owner, 'POST', '/v1/people/engine', { home: L, enginePub: deviceKey().publicKey }, l.phone), ended);
    const other = await signIn('+972501000009');
    assert.deepEqual(await as(other, 'POST', '/v1/people/owner', { home: L }, l.phone), ended);
    // Listing, revoking and turning People off still work.
    assert.equal((await as(owner, 'GET', `/v1/people/invites?home=${L}`)).status, 200);
    assert.equal((await as(owner, 'GET', `/v1/people/links?home=${L}`)).status, 200);
    assert.equal((await as(owner, 'GET', `/v1/people/members?home=${L}`)).status, 200);

    assert.deepEqual((await as(owner, 'GET', '/v1/people/home')).body, { homes: [{ home: L, role: 'owner', gates: [], plan_ended: true }] });
    const presses = s.v.db.prepare('select count(*) as n from people_presses').get().n;
    assert.deepEqual(await as(owner, 'POST', '/v1/people/press', { home: L, gate: 'gate-1', id: 'press-1' }), { status: 200, body: { why: 'plan_ended' } });
    assert.equal(s.v.db.prepare('select count(*) as n from people_presses').get().n, presses, 'nothing logged or counted');
    assert.deepEqual(await as(owner, 'GET', `/v1/people/state?home=${L}&gate=gate-1`), { status: 200, body: { state: 'unavailable' } });

    // The link's page: an ended page, in the visitor's language; the button uses nothing.
    const page = await s.raw('GET', `/l/${linkToken}`);
    assert.equal(page.status, 402);
    const html = await page.text();
    assert.ok(html.includes('This home’s plan has ended. Tell the owner.') && !html.includes('<form'), html);
    assert.ok((await (await s.raw('GET', `/l/${linkToken}`, { headers: { 'Accept-Language': 'he' } })).text()).includes('התוכנית של הבית הזה הסתיימה'));
    const pressed = await s.raw('POST', `/l/${linkToken}/press`, { body: 'nonce=x', headers: { 'Content-Type': 'application/x-www-form-urlencoded' } });
    assert.equal(pressed.status, 402);
    assert.equal(s.v.db.prepare('select used from people_links where home = ?').get(L).used, 0);
    assert.equal((await s.raw('GET', '/l/AAAAAAAAAAAAAAAAAAAAAA')).status, 410, 'a link that never was is still gone');
    await as(owner, 'DELETE', '/v1/people/service', { home: L }, l.phone);
  });

  await t.test('return: Play says ACTIVE again (the card fixed outside the app) and the next hourly sweep switches the Home on', async () => {
    s.pushes.length = 0;
    s.clock += HOUR;
    s.play.set('tok-l', sub('ACTIVE', s.clock + 30 * DAY));
    const out = await s.v.sweep();
    assert.deepEqual([out.plans_checked, out.enabled, out.disabled], [1, 1, 0]);
    assert.deepEqual(s.commands(), [`enableClient hub-${L}`, `enableClient ${l.phone.username}`]);
    assert.deepEqual(s.pushes, [['/v1/internal/home-changed', L]], 'the chat service is told');
    assert.deepEqual(await s.status(L, l.phone), { kind: 'plus', expires_at: s.clock + 33 * DAY, ended: false, people: true });
    assert.equal((await s.call('POST', `/v1/homes/${L}/hub`, { auth: l.phone })).status, 200);
    assert.deepEqual((await as(owner, 'GET', '/v1/people/home')).body.homes[0], { home: L, role: 'owner', gates: [], offline: true });
    assert.equal((await s.raw('GET', `/l/${linkToken}`)).status, 200);
    assert.equal((await as(owner, 'POST', '/v1/people/invites', { home: L, name: 'Dad', number: '+972501000003' })).status, 200);
  });

  await t.test('a founder Home that ended still answers pass_ended, and its People routes are as before', async () => {
    const code = (await s.v.ops['passes new']({ count: 1, days: 1 })).codes[0];
    const f = (await s.call('POST', '/v1/homes', { body: { store: 'founder', purchaseToken: code, redeem_nonce: crypto.randomBytes(12).toString('base64url') } })).body;
    const founder = await signIn('+972501000004');
    offerPeople(s.v, f.homeId);
    assert.equal((await as(founder, 'POST', '/v1/people/owner', { home: f.homeId }, f.phone)).status, 200);
    s.clock += 2 * DAY;
    await s.v.sweep();
    assert.deepEqual(await s.call('POST', `/v1/homes/${f.homeId}/hub`, { auth: f.phone }), { status: 402, body: { error: 'pass_ended' } });
    assert.deepEqual(await s.status(f.homeId, f.phone), { kind: 'founder', expires_at: s.clock - DAY, ended: true, people: true });
    assert.deepEqual((await as(founder, 'GET', '/v1/people/home')).body, { homes: [{ home: f.homeId, role: 'owner', gates: [], offline: true }] });
    assert.deepEqual(await as(founder, 'POST', '/v1/people/press', { home: f.homeId, gate: 'gate-1', id: 'press-2' }), { status: 200, body: { why: 'offline' } });
    assert.equal((await as(founder, 'POST', '/v1/people/invites', { home: f.homeId, name: 'Mom', number: '+972501000005' })).status, 200);
  });
});

test('3 days of slack: a store outage at the renewal leaves the Home on; after it, off until Play answers', async (t) => {
  const s = await serve(t);
  s.play.set('tok-s', sub('ACTIVE', s.clock + 2 * DAY));
  const r = (await s.pair('tok-s')).body;
  const S = r.homeId;
  const before = { ...s.planRow(S) };
  const swept = () => s.v.ops['health check']().last_plan_sweep_ok;
  assert.equal(swept(), s.clock, 'counted from the day the database was made');
  s.play.set('tok-s', 'down');

  s.clock += 4 * DAY; // two days past the paid end
  let out = await s.v.sweep();
  assert.deepEqual([out.plans_checked, out.plans_failed, out.disabled], [0, 1, 0]);
  assert.deepEqual({ ...s.planRow(S) }, before, 'Play not answering changes nothing');
  assert.ok(s.v.entitled(S) && s.homeRow(S).disabled_at === null);
  assert.equal(swept(), s.clock - 4 * DAY, 'and the sweep doesn\'t count as done');
  assert.ok(s.logs.some((l) => l.includes(`the plan of Home ${S} was not checked`)) && !s.logs.join('\n').includes('tok-s'));

  s.clock += DAY + HOUR; // past the paid end plus 3 days
  out = await s.v.sweep();
  assert.deepEqual([out.plans_failed, out.disabled], [1, 1]);
  assert.deepEqual(await s.status(S, r.phone), { kind: 'plus', expires_at: before.expires_at, ended: true });
  assert.deepEqual({ ...s.planRow(S) }, before);

  s.clock += HOUR;
  s.play.set('tok-s', sub('ACTIVE', s.clock + 27 * DAY));
  out = await s.v.sweep();
  assert.deepEqual([out.plans_checked, out.plans_failed, out.enabled], [1, 0, 1]);
  assert.ok(s.v.entitled(S) && s.homeRow(S).disabled_at === null);
  assert.equal(swept(), s.clock);

  await t.test('a valid plan Play suddenly doesn\'t know, or knows under another product (a wrong setting): no answer, not an end', async () => {
    const row = { ...s.planRow(S) }, okAt = swept();
    for (const answer of [undefined, sub('ACTIVE', s.clock + 27 * DAY, { product: 'another_product' })]) {
      if (answer) s.play.set('tok-s', answer); else s.play.delete('tok-s');
      s.clock += 7 * DAY;
      out = await s.v.sweep();
      assert.deepEqual([out.plans_checked, out.plans_failed, out.disabled], [0, 1, 0]);
      assert.deepEqual({ ...s.planRow(S) }, row);
      assert.equal(swept(), okAt, 'the monitor hears of it');
    }
    assert.ok(s.logs.some((l) => /PLAY_PACKAGE and PLAY_PLUS_PRODUCT right\?/.test(l)));
    // The owner's check takes Play's word for the one Home.
    assert.equal((await s.v.ops['plans check']({ home: S })).state, 'other');
    s.clock += 7 * DAY;
    out = await s.v.sweep();
    assert.deepEqual([out.plans_checked, out.plans_failed], [1, 0], 'and from then on it is an answer like any other');
  });
});

test('the sweep asks Play weekly, daily within 4 days of the end, hourly in grace, on hold and for 30 days after the end', async (t) => {
  const s = await serve(t);
  const paid = s.clock + 30 * DAY;
  s.play.set('tok-c', sub('ACTIVE', paid));
  const C = (await s.pair('tok-c')).body.homeId;
  const end = paid + 3 * DAY;
  /** Sweeps after [ms] more; how often Play was asked. */
  const after = async (ms) => { s.clock += ms; s.asked.length = 0; await s.v.sweep(); return s.asked.length; };

  assert.equal(await after(HOUR), 0);
  assert.equal(await after(6 * DAY), 0);
  assert.equal(await after(DAY - HOUR), 1, 'a week after it was bound');
  assert.equal(await after(6 * DAY), 0);
  assert.equal(await after(DAY), 1);
  assert.equal(await after(7 * DAY), 1);
  assert.equal(await after(7 * DAY), 1);
  // Four days before the end (a day before the paid one): daily.
  assert.equal(s.clock, end - 5 * DAY);
  assert.equal(await after(DAY - HOUR), 0, 'asked 23 hours ago, and not yet within the 4 days');
  assert.equal(await after(HOUR), 1);
  assert.equal(await after(12 * HOUR), 0);
  assert.equal(await after(12 * HOUR), 1);
  // The renewal is read, and the plan is weekly again.
  s.play.set('tok-c', sub('ACTIVE', paid + 30 * DAY));
  assert.equal(await after(DAY), 1);
  assert.equal(s.homeRow(C).expires_at, end + 30 * DAY);
  assert.equal(await after(DAY), 0);
  assert.equal(await after(6 * DAY), 1);
  // Grace: hourly.
  s.play.set('tok-c', sub('IN_GRACE_PERIOD', s.clock + 9 * DAY));
  assert.equal(await after(7 * DAY), 1);
  assert.equal(s.planRow(C).state, 'grace');
  assert.equal(await after(30 * 60000), 0);
  assert.equal(await after(30 * 60000), 1);
  assert.equal(await after(HOUR), 1);
  // The hourly timer's own sweep, a moment early, still asks.
  assert.equal(await after(HOUR - 2000), 1);
  // Play unreachable: asked every sweep until it answers, the row as it was.
  const row = { ...s.planRow(C) };
  s.play.set('tok-c', 'down');
  assert.equal(await after(HOUR), 1);
  assert.equal(await after(60000), 1);
  assert.deepEqual({ ...s.planRow(C) }, row);
  // On hold: hourly, also long after.
  s.play.set('tok-c', sub('ON_HOLD', s.clock));
  assert.equal(await after(HOUR), 1);
  const endedAt = s.clock;
  assert.equal(await after(30 * 60000), 0);
  assert.equal(await after(30 * 60000), 1);
  // Expired: hourly for 30 days from the real end, weekly after.
  s.play.set('tok-c', sub('EXPIRED', endedAt));
  assert.equal(await after(HOUR), 1);
  assert.equal(await after(HOUR), 1);
  s.clock = endedAt + 30 * DAY - 2 * HOUR;
  assert.equal(await after(0), 1);
  assert.equal(await after(HOUR), 1, 'the last hourly one');
  assert.equal(await after(HOUR), 0, '30 days after the end');
  assert.equal(await after(6 * DAY), 0);
  assert.equal(await after(DAY), 1);
  assert.equal(s.planRow(C).expires_at, endedAt, 'the end never moved');
});

test('plans extend: on until then whatever Play says; the sweep keeps the date and never writes over it', async (t) => {
  const s = await serve(t);
  s.play.set('tok-e', sub('ACTIVE', s.clock + 10 * DAY));
  const e = (await s.pair('tok-e')).body;
  const E = e.homeId;
  const until = s.clock + 30 * DAY;
  const shown = await s.v.ops['plans extend']({ home: E, days: 30 });
  assert.deepEqual([shown.extend_until, shown.on_until, shown.ends, shown.on], [until, until, s.clock + 13 * DAY, true]);
  assert.equal((await s.v.ops['plans extend']({ home: E, days: 5 })).extend_until, until, 'never earlier than the date it has');

  s.play.set('tok-e', sub('EXPIRED', s.clock));
  s.clock += 8 * DAY;
  let out = await s.v.sweep();
  assert.deepEqual([out.plans_checked, out.disabled], [1, 0]);
  assert.deepEqual([s.planRow(E).state, s.planRow(E).expires_at, s.planRow(E).extend_until, s.homeRow(E).expires_at], ['expired', s.clock, until, until]);
  assert.deepEqual(await s.status(E, e.phone), { kind: 'plus', expires_at: until, ended: false });
  for (let i = 0; i < 3; i++) { s.clock += HOUR; await s.v.sweep(); }
  assert.deepEqual([s.planRow(E).extend_until, s.homeRow(E).expires_at], [until, until]);

  await t.test('a plan valid for longer than the extension counts by itself, and the extension stays', async () => {
    s.clock += HOUR;
    s.play.set('tok-e', sub('ACTIVE', s.clock + 60 * DAY));
    await s.v.sweep();
    assert.deepEqual([s.homeRow(E).expires_at, s.planRow(E).extend_until], [s.clock + 63 * DAY, until]);
    s.play.set('tok-e', sub('EXPIRED', s.clock));
    s.clock += 7 * DAY;
    await s.v.sweep();
    assert.equal(s.homeRow(E).expires_at, until);
    assert.ok(s.v.entitled(E));
  });

  await t.test('a token change keeps the extension', async () => {
    s.play.set('tok-e2', sub('ACTIVE', s.clock + 2 * DAY));
    assert.deepEqual(await s.plan(E, e.phone, 'tok-e2'), { status: 200, body: { kind: 'plus', expires_at: until } });
    assert.equal(s.planRow(E).extend_until, until);
    s.play.set('tok-e2', sub('EXPIRED', s.clock));
  });

  await t.test('past the extension the Home is off; extending again switches it on at once; 0 takes it back', async () => {
    s.clock = until + HOUR;
    out = await s.v.sweep();
    assert.equal(out.disabled, 1);
    assert.ok(!s.v.entitled(E));
    s.commands();
    s.pushes.length = 0;
    const again = await s.v.ops['plans extend']({ home: E, days: 10 });
    assert.deepEqual([again.on, again.on_until, again.disabled_at], [true, s.clock + 10 * DAY, null]);
    assert.deepEqual(s.commands(), [`enableClient hub-${E}`, `enableClient ${e.phone.username}`]);
    assert.deepEqual(s.pushes.splice(0), [['/v1/internal/home-changed', E]]);
    const back = await s.v.ops['plans extend']({ home: E, days: 0 });
    assert.deepEqual([back.on, back.extend_until, back.on_until, back.disabled_at], [false, null, s.planRow(E).expires_at, s.clock]);
    assert.deepEqual(s.commands(), [`disableClient hub-${E}`, `disableClient ${e.phone.username}`]);
  });

  await t.test('only a plus Home has a plan to extend, show or check', async () => {
    const pro = (await s.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-EXT' } })).body.homeId;
    for (const op of ['plans extend', 'plans show', 'plans check']) {
      await assert.rejects(async () => s.v.ops[op]({ home: pro, days: 5 }), /not a plus Home/, op);
      await assert.rejects(async () => s.v.ops[op]({ home: '0000000000000000', days: 5 }), /no such Home/, op);
      await assert.rejects(async () => s.v.ops[op]({ home: 'nonsense', days: 5 }), /16 hex/, op);
    }
    await assert.rejects(async () => s.v.ops['plans extend']({ home: E }), /days/);
    await assert.rejects(async () => s.v.ops['plans extend']({ home: E, days: -1 }), /days/);
    assert.equal(s.v.db.prepare('select kind, expires_at from homes where id = ?').get(pro).kind, null);
  });
});

test('the owner\'s commands: plans list, show, check; cli.mjs', async (t) => {
  const s = await serve(t);
  s.play.set('tok-1', sub('ACTIVE', s.clock + 10 * DAY));
  s.play.set('tok-2', sub('ACTIVE', s.clock + 20 * DAY + 1000, { linked: 'tok-0' }));
  const one = (await s.pair('tok-1')).body;
  s.clock += 1000;
  const two = (await s.pair('tok-2')).body;
  await s.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-LIST' } });

  const list = (await s.v.ops['plans list']()).plans;
  assert.deepEqual(list.map((p) => p.home), [one.homeId, two.homeId], 'plus Homes only, oldest first');
  assert.deepEqual(list[1], {
    home: two.homeId, store: 'play', state: 'active', ends: s.clock + 23 * DAY, on_until: s.clock + 23 * DAY, extend_until: null,
    checked_at: s.clock, token: sha('tok-2').slice(0, 12), replaced: sha('tok-0').slice(0, 12), on: true, disabled_at: null,
  });
  assert.deepEqual(await s.v.ops['plans show']({ home: one.homeId }), list[0]);
  assert.ok(!JSON.stringify(list).includes('tok-1'), 'never the token');

  await t.test('check asks Play now and switches the Home accordingly', async () => {
    s.commands();
    s.clock += HOUR;
    s.play.set('tok-1', sub('EXPIRED', s.clock));
    s.asked.length = 0;
    const r = await s.v.ops['plans check']({ home: one.homeId });
    assert.deepEqual(s.asked, ['tok-1']);
    assert.deepEqual([r.state, r.ends, r.on, r.disabled_at, r.checked_at], ['expired', s.clock, false, s.clock, s.clock]);
    assert.deepEqual(s.commands(), [`disableClient hub-${one.homeId}`, `disableClient ${one.phone.username}`]);
    s.play.set('tok-1', 'down');
    await assert.rejects(async () => s.v.ops['plans check']({ home: one.homeId }), /Play did not answer; nothing changed/);
    assert.equal((await s.v.ops['plans show']({ home: one.homeId })).state, 'expired');
    assert.equal(s.v.ops['plans fake'], undefined, 'no fake command when Play is a hook or real');
  });

  await t.test('every command is an audit row, without a token', async () => {
    const [status, answer] = await s.v.command({ op: 'plans extend', args: { home: two.homeId, days: 3 }, by: 'tester' });
    assert.equal(status, 200, JSON.stringify(answer));
    const row = s.v.db.prepare("select * from people_audit where op = 'plans extend'").get();
    assert.equal(row.actor, 'tester');
    assert.equal(row.outcome, 'ok');
  });

  await t.test('cli.mjs: the commands and what they print', () => {
    assert.deepEqual(commandOf(['plans', 'list']), { op: 'plans list', args: {} });
    assert.deepEqual(commandOf(['plans', 'show', one.homeId]), { op: 'plans show', args: { home: one.homeId } });
    assert.deepEqual(commandOf(['plans', 'check', one.homeId]), { op: 'plans check', args: { home: one.homeId } });
    assert.deepEqual(commandOf(['plans', 'extend', one.homeId, '30']), { op: 'plans extend', args: { home: one.homeId, days: 30 } });
    assert.deepEqual(commandOf(['plans', 'fake', 'test-plus-active-A', 'hold']), { op: 'plans fake', args: { token: 'test-plus-active-A', state: 'hold' } });
    for (const bad of [['plans', 'show'], ['plans', 'extend', one.homeId], ['plans', 'extend', one.homeId, 'soon'], ['plans', 'fake', 'x'], ['plans', 'nonsense']]) {
      assert.throws(() => commandOf(bad), /usage:/, bad.join(' '));
    }
    assert.equal(format('plans list', { plans: [] }), 'no plans');
    const at = Date.UTC(2026, 11, 20, 10, 30);
    const p = { home: 'aaaaaaaaaaaaaaaa', store: 'play', state: 'hold', ends: at, on_until: at + DAY, extend_until: at + DAY, checked_at: at, token: 'abcdef012345', replaced: null, on: false, disabled_at: at };
    const text = format('plans show', p);
    assert.equal(text, [
      'home              state  on       plan ends         on until          extended to       asked Play        token         replaced',
      'aaaaaaaaaaaaaaaa  hold   no, off  2026-12-20 10:30  2026-12-21 10:30  2026-12-21 10:30  2026-12-20 10:30  abcdef012345  -',
    ].join('\n'));
    assert.equal(format('plans list', { plans: [p, { ...p, on: true, disabled_at: null }] }).split('\n').length, 3);
    assert.equal(format('plans fake', { token: 'test-plus-active-A', state: 'hold' }), 'test-plus-active-A: hold');
    // health check: the plan lines only from a verifier that reports them.
    const up = { ok: true, db: true, mqtt: { admin: true }, people_key: true, plus: true, plan_key: true, last_plan_sweep_ok: at };
    assert.equal(format('health check', up), 'ok\ndatabase: ok\nmqtt admin: connected\nPeople key: loaded\nPlan key: loaded\nPlans last swept with Play answering: 2026-12-20 10:30');
    assert.match(format('health check', { ...up, ok: false, plan_key: false }), /Plan key: NOT loaded/);
    assert.equal(format('health check', { ...up, plus: false, plan_key: false, last_plan_sweep_ok: null }), 'ok\ndatabase: ok\nmqtt admin: connected\nPeople key: loaded\nPlus: off (PLUS=off)');
  });
});

// ---------- PLUS=off, the migration, the fake Play ----------

test('PLUS=off: the sweep leaves a plus Home that was switched off as it is; with Plus back on, Play\'s word switches it on', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-off-kept-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const DB = path.join(dir, 'verifier.db');
  const start = Date.UTC(2026, 11, 1);
  const on = await serve(t, { dir, env: { DB } });
  on.play.set('tok-off', sub('ACTIVE', start + 2 * DAY));
  const h = (await on.pair('tok-off')).body;
  on.play.set('tok-run', sub('ACTIVE', start + 2 * DAY));
  const runs = (await on.pair('tok-run')).body;
  on.play.set('tok-off', sub('EXPIRED', start));
  on.clock += HOUR;
  await on.v.ops['plans check']({ home: h.homeId });
  const offAt = on.homeRow(h.homeId).disabled_at;
  assert.ok(offAt, 'switched off while Plus was on');
  await on.stop();

  // Plus is switched off, for days: sweep after sweep.
  const off = await serve(t, { dir, env: { DB, PLUS: 'off' }, start: start + 3 * DAY });
  // (Play would say it is paid again; with PLUS=off nobody asks.)
  off.play.set('tok-off', sub('ACTIVE', off.clock + 30 * DAY));
  for (let i = 0; i < 3; i++) {
    const out = await off.v.sweep();
    assert.deepEqual([out.enabled, out.disabled, out.deleted, out.failed], [0, 0, 0, 0]);
    off.clock += HOUR;
  }
  assert.equal(off.homeRow(h.homeId).disabled_at, offAt, 'not switched back on');
  // What the routes say about it is not this fix's: with PLUS=off every plus Home counts as
  // entitled, so the status route does not call it ended, while its logins stay switched off.
  assert.ok(off.v.entitled(h.homeId));
  assert.equal((await off.status(h.homeId, h.phone)).ended, false);
  assert.deepEqual(off.asked, [], 'Play is asked nothing');
  // One that ran keeps running, past its end: nothing lapses while Play isn't asked.
  assert.equal(off.homeRow(runs.homeId).disabled_at, null);
  assert.ok(off.v.entitled(runs.homeId));
  await off.stop();

  // Plus is back: Play is asked, says paid, and the sweep switches the Home on.
  const back = await serve(t, { dir, env: { DB }, start: start + 4 * DAY });
  back.play.set('tok-off', sub('ACTIVE', back.clock + 30 * DAY));
  back.play.set('tok-run', sub('ACTIVE', back.clock + 30 * DAY));
  const out = await back.v.sweep();
  assert.equal(out.enabled, 1);
  assert.equal(back.homeRow(h.homeId).disabled_at, null);
  await back.stop();
});

test('PLUS=off: every Plus request is 503, Play is asked nothing, nothing lapses; owners and founders are untouched', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-off-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const DB = path.join(dir, 'verifier.db');
  const start = Date.UTC(2026, 11, 1);
  const on = await serve(t, { dir, env: { DB } });
  on.play.set('tok-p', sub('ACTIVE', start + 2 * DAY));
  const p = (await on.pair('tok-p')).body;
  on.play.set('tok-ended', sub('ACTIVE', start + 2 * DAY));
  const gone = (await on.pair('tok-ended')).body;
  on.play.set('tok-ended', sub('EXPIRED', start));
  on.clock += HOUR;
  await on.v.ops['plans check']({ home: gone.homeId });
  assert.ok(on.homeRow(gone.homeId).disabled_at);
  const pro = (await on.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-OFF' } })).body;
  const code = (await on.v.ops['passes new']({ count: 2, days: 150, redeem_by: start + 400 * DAY })).codes;
  const f = (await on.call('POST', '/v1/homes', { body: { store: 'founder', purchaseToken: code[0], redeem_nonce: 'nonce-off-0000000001' } })).body;
  await on.stop();

  const off = await serve(t, { dir, env: { DB, PLUS: 'off' }, start: start + 200 * DAY });
  off.play.set('tok-p', sub('EXPIRED', start + 2 * DAY));
  off.play.set('tok-new', sub('ACTIVE', off.clock + 30 * DAY));
  const rows = () => JSON.stringify([off.v.db.prepare('select * from plans order by home').all(), off.v.db.prepare("select * from homes where kind = 'plus' order by id").all()]);
  const before = rows();

  assert.deepEqual(await off.pair('tok-new'), { status: 503, body: { error: 'plus_off' } });
  assert.deepEqual(await off.pair('tok-p'), { status: 503, body: { error: 'plus_off' } });
  assert.deepEqual(await off.plan(p.homeId, p.phone, 'tok-p'), { status: 503, body: { error: 'plus_off' } });
  assert.deepEqual(await off.plan(p.homeId, p.phone, 'tok-new', {}, 'upgrade'), { status: 503, body: { error: 'plus_off' } });
  await assert.rejects(async () => off.v.ops['plans check']({ home: p.homeId }), /PLUS is off/);

  const out = await off.v.sweep();
  // (The one Home switched off is the founder's, whose pass ended meanwhile.)
  assert.deepEqual([out.plans_checked, out.plans_failed, out.disabled, out.deleted, out.kept, out.failed], [0, 0, 1, 0, 0, 0]);
  assert.deepEqual(off.asked, [], 'Play is asked nothing');
  assert.ok(off.v.entitled(p.homeId), 'a plus Home 198 days past its end counts as entitled: nothing lapses while Play isn\'t asked');
  assert.equal(off.homeRow(p.homeId).disabled_at, null);
  assert.deepEqual(await off.status(p.homeId, p.phone), { kind: 'plus', expires_at: start + 5 * DAY, ended: false });
  assert.equal((await off.call('POST', `/v1/homes/${p.homeId}/hub`, { auth: p.phone })).status, 200);
  assert.ok(off.homeRow(gone.homeId) && off.planRow(gone.homeId), 'and none is deleted');
  assert.equal(out.enabled, 0, 'one that was switched off before stays off: Play can\'t be asked whether its plan is back');
  assert.equal(off.homeRow(gone.homeId).disabled_at, JSON.parse(before)[1].find((h) => h.id === gone.homeId).disabled_at);
  assert.deepEqual(JSON.parse(rows())[0], JSON.parse(before)[0], 'no plan row moved');

  // Owners and founders: as always.
  assert.deepEqual(await off.status(pro.homeId, pro.phone), { kind: null, expires_at: null, ended: false });
  assert.equal((await off.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-OFF-2' } })).status, 200);
  assert.deepEqual(await off.status(f.homeId, f.phone), { kind: 'founder', expires_at: start + HOUR + 150 * DAY, ended: true }, 'a founder\'s pass ends as it always did');
  assert.equal(off.homeRow(f.homeId).disabled_at, off.clock);
  assert.equal((await off.call('POST', '/v1/homes', { body: { store: 'founder', purchaseToken: code[1], redeem_nonce: 'nonce-off-0000000002' } })).status, 200);
  // A purchase of Pro still makes a plus Home an owner's.
  assert.deepEqual(await off.call('POST', `/v1/homes/${gone.homeId}/plan`, { auth: gone.phone, body: { purchaseToken: 'test-pro-OFF-3' } }), { status: 200, body: { kind: null, expires_at: null } });
  // The owner's commands that ask Play nothing still work.
  assert.equal((await off.v.ops['plans list']()).plans.length, 1);
  assert.equal((await off.v.ops['plans extend']({ home: p.homeId, days: 5 })).extend_until, off.clock + 5 * DAY);
  await off.v.ops['plans extend']({ home: p.homeId, days: 0 });

  const health = off.v.ops['health check']();
  assert.deepEqual([health.plus, health.last_plan_sweep_ok], [false, null]);
  await off.stop();

  // No plan key, PLUS=off: the check doesn't count the key.
  const bare = await serve(t, { dir: fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-bare-')), env: { PLUS: 'off', PLAN_KEY_FILE: '' } });
  assert.deepEqual(await bare.pair('tok-new'), { status: 503, body: { error: 'plus_off' } });
  await bare.stop();

  // Switched on again: Play is asked, and the plan that ended while it was off ends.
  const back = await serve(t, { dir, env: { DB }, start: start + 200 * DAY + HOUR });
  back.play.set('tok-p', sub('EXPIRED', start + 2 * DAY));
  const again = await back.v.sweep();
  assert.deepEqual([again.plans_checked, again.disabled, again.deleted, again.failed], [1, 1, 0, 0], 'off, and not deleted the hour Plus came back');
  assert.deepEqual(back.asked, ['tok-p']);
  assert.ok(!back.v.entitled(p.homeId));
  assert.equal(back.homeRow(p.homeId).expires_at, start + 5 * DAY, 'its end is the one it had, not the day Plus came back');
  assert.equal(back.v.ops['health check']().last_plan_sweep_ok, back.clock);
});

test('migration: a database made by the code before Plus opens with every row as it was', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-migrate-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const DB = path.join(dir, 'verifier.db');
  // test/fixtures/pre-plus.sql: sqlite3's dump of a database the verifier before Plus made
  // (main 5f9d513a): a purchase Home, a founder Home with its pass, and an ended founder Home.
  const old = new DatabaseSync(DB);
  old.exec(fs.readFileSync(path.join(here, 'fixtures', 'pre-plus.sql'), 'utf8'));
  const tables = old.prepare("select name from sqlite_master where type = 'table' order by name").all().map((r) => r.name);
  const dump = (db) => Object.fromEntries(tables.map((name) => [name, db.prepare(`select * from ${name} order by 1`).all().map((r) => ({ ...r }))]));
  const made = dump(old);
  old.close();
  // The one thing added to an existing row: homes.people_ok, empty (no Home here has People on or is installed).
  const before = { ...made, homes: made.homes.map((h) => ({ ...h, people_ok: null })) };
  assert.ok(!tables.includes('plans'));
  assert.deepEqual(before.homes.map((h) => h.kind), ['founder', null, 'founder']);
  const [ended, pro, live] = before.homes.map((h) => h.id);

  const start = Date.UTC(2026, 10, 15);
  for (const round of [1, 2]) {
    const s = await serve(t, { dir, env: { DB, PASS_SECRET: 'fixture-pass-secret' }, start });
    assert.deepEqual(dump(s.v.db), before, `opening ${round}: every existing row kept`);
    assert.deepEqual(s.v.db.prepare('select * from plans').all(), []);
    assert.deepEqual(s.v.db.prepare('select key from plan_meta').all().map((r) => r.key), ['last_sweep_ok']);
    assert.deepEqual(s.v.db.prepare('pragma table_info(plans)').all().map((c) => c.name),
      ['home', 'store', 'token_enc', 'linked', 'state', 'expires_at', 'checked_at', 'extend_until']);
    assert.deepEqual([s.v.entitled(pro), s.v.entitled(live), s.v.entitled(ended)], [true, true, false]);
    const out = await s.v.sweep();
    assert.deepEqual([out.disabled, out.enabled, out.deleted, out.plans_checked, out.plans_failed, out.failed], [0, 0, 0, 0, 0, 0]);
    assert.deepEqual(dump(s.v.db).homes, before.homes, 'and the sweep changes none of them');
    assert.deepEqual(s.asked, []);
    if (round === 2) {
      // The purchase pairs its Home as before; the founder's pass list reads as before.
      const again = await s.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-FIXTURE' } });
      assert.deepEqual([again.status, again.body.homeId, again.body.kind, again.body.expires_at], [200, pro, null, null]);
      assert.deepEqual((await s.v.ops['passes list']()).passes.map((p) => [p.home, p.state]).sort(), [[ended, 'ended, off'], [live, 'active']].sort());
      // And a plus Home lives beside them.
      s.play.set('tok-m', sub('ACTIVE', s.clock + 30 * DAY));
      assert.equal((await s.pair('tok-m')).status, 200);
      assert.deepEqual(dump(s.v.db).homes.filter((h) => h.kind !== 'plus'), before.homes);
    }
    await s.stop();
  }
});

test('VERIFY=fake without a hook, as the app\'s local runs use it: fake tokens, links, and `plans fake`', async (t) => {
  const s = await serve(t, { fake: true });
  const r = await s.pair('test-plus-active-A');
  assert.deepEqual([r.status, r.body.kind, r.body.expires_at], [200, 'plus', s.clock + 33 * DAY]);
  const A = r.body.homeId;
  assert.equal((await s.pair('test-plus-grace-G')).body.payment_issue, true);
  assert.deepEqual(await s.pair('test-plus-hold-H'), { status: 402, body: { error: 'no_plan', state: 'hold' } });
  assert.deepEqual(await s.pair('test-plus-expired-X'), { status: 402, body: { error: 'no_plan', state: 'expired' } });
  assert.deepEqual(await s.pair('test-plus-unacked-U'), { status: 402, body: { error: 'no_plan', state: 'unacknowledged' } });
  assert.deepEqual(await s.pair('test-plus-down-D'), { status: 503, body: { error: 'Play did not answer' } });
  assert.deepEqual(await s.pair('anything-else'), { status: 402, body: { error: 'no_plan' } });
  assert.equal((await s.call('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-FAKE' } })).status, 200, 'Pro as before');

  // Month to year: the old token ends, the new one names it.
  assert.deepEqual(await s.plan(A, r.body.phone, 'test-plus-active-B'), { status: 409, body: { error: 'home_has_plan' } });
  const [status, answer] = await s.v.command({ op: 'plans fake', args: { token: 'test-plus-active-A', state: 'expired' }, by: 'tester' });
  assert.deepEqual([status, answer.result], [200, { token: 'test-plus-active-A', state: 'expired' }]);
  assert.deepEqual(await s.plan(A, r.body.phone, 'test-plus-active-B~test-plus-active-A'), { status: 200, body: { kind: 'plus', expires_at: s.clock + 33 * DAY } });
  assert.equal((await s.pair('test-plus-active-C~test-plus-active-B~test-plus-active-A', { start_over: true })).body.homeId, A, 'a chain pairs the same Home');

  // A lapse and a return, driven as Play would.
  const held = 'test-plus-active-C~test-plus-active-B~test-plus-active-A';
  await s.v.ops['plans fake']({ token: held, state: 'hold' });
  s.clock += 8 * DAY;
  await s.v.sweep();
  assert.deepEqual([s.planRow(A).state, s.v.entitled(A)], ['hold', false]);
  await s.v.ops['plans fake']({ token: held, state: 'clear' });
  s.clock += HOUR;
  await s.v.sweep();
  assert.deepEqual([s.planRow(A).state, s.v.entitled(A)], ['active', true]);
  await assert.rejects(async () => s.v.ops['plans fake']({ token: 'test-pro-A', state: 'hold' }), /test-plus-/);
  await assert.rejects(async () => s.v.ops['plans fake']({ token: held, state: 'nonsense' }), /state:/);
});

// ---------- a real broker: logins off and on, and the deletion ----------

const have = (bin) => spawnSync('which', [bin]).status === 0;
const plugin = ['/opt/homebrew/lib/mosquitto_dynamic_security.so', '/usr/lib/mosquitto_dynamic_security.so', '/usr/lib/x86_64-linux-gnu/mosquitto_dynamic_security.so'].find((p) => fs.existsSync(p));
const skip = !have('mosquitto') || !have('mosquitto_ctrl') || !plugin ? 'mosquitto with dynamic security not installed' : false;
const freePort = () => new Promise((r) => { const srv = net.createServer(); srv.listen(0, () => { const p = srv.address().port; srv.close(() => r(p)); }); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

test('a plus Home against a real broker: off at the lapse, on at the return, deleted 90 days after its end', { skip }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-plus-broker-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const adminPw = crypto.randomBytes(12).toString('hex');
  assert.equal(spawnSync('mosquitto_ctrl', ['dynsec', 'init', path.join(dir, 'dynsec.json'), 'admin', adminPw]).status, 0);
  const port = await freePort();
  fs.writeFileSync(path.join(dir, 'mosquitto.conf'),
    `listener ${port} 127.0.0.1\nallow_anonymous false\npersistence false\nmax_queued_messages 200\nplugin ${plugin}\nplugin_opt_config_file ${dir}/dynsec.json\n`);
  const broker = spawn('mosquitto', ['-c', path.join(dir, 'mosquitto.conf')], { stdio: 'ignore' });
  t.after(() => broker.kill());
  await sleep(600);
  const url = `mqtt://127.0.0.1:${port}`;
  fs.writeFileSync(path.join(dir, 'plan.key'), crypto.randomBytes(32).toString('base64'), { mode: 0o600 });

  let clock = Date.UTC(2026, 11, 1);
  const play = new Map();
  const logs = [];
  const v = createVerifier({
    VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', MQTT_URL: url, ADMIN_USER: 'admin', ADMIN_PASSWORD: adminPw, HUB_URL: url, PHONE_URL: url,
    PLAN_KEY_FILE: path.join(dir, 'plan.key'), SWEEP_MS: '0', PAIR_PER_HOUR: '100',
  }, {
    now: () => clock, log: (m) => logs.push(String(m)), clearQuietMs: 400,
    subscription: async (token) => { const a = play.get(token); if (a === 'down') throw new Error('play 503'); return a ?? null; },
  });
  const httpPort = await v.start();
  t.after(() => v.stop());
  const call = async (method, route, body, auth) => {
    const res = await fetch(`http://127.0.0.1:${httpPort}${route}`, {
      method, body: body === undefined ? undefined : JSON.stringify(body),
      headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `10.1.${crypto.randomInt(250)}.${crypto.randomInt(250)}`, ...(auth ? { Authorization: `Basic ${Buffer.from(`${auth.username}:${auth.password}`).toString('base64')}` } : {}) },
    });
    return { status: res.status, body: await res.json() };
  };
  const canConnect = (c) => new Promise((resolve) => {
    const client = mqtt.connect(url, { username: c.username, password: c.password, clientId: `c-${crypto.randomBytes(6).toString('hex')}`, protocolVersion: 5, reconnectPeriod: 0 });
    client.once('connect', () => { client.end(true); resolve(true); });
    client.once('error', () => { client.end(true); resolve(false); });
  });
  const homeRow = (id) => v.db.prepare('select * from homes where id = ?').get(id);

  play.set('tok-r', sub('ACTIVE', clock + 20 * DAY));
  const r = (await call('POST', '/v1/homes', { store: 'play', purchaseToken: 'tok-r', product: PRODUCT })).body;
  const R = r.homeId;
  assert.ok(await canConnect(r.hub) && await canConnect(r.phone));

  await t.test('lapse: the hub\'s and the phone\'s logins are refused by the broker', async () => {
    play.set('tok-r', sub('EXPIRED', clock));
    clock += 8 * DAY;
    assert.equal((await v.sweep()).disabled, 1);
    assert.ok(!(await canConnect(r.hub)) && !(await canConnect(r.phone)));
  });

  await t.test('return through /plan with a new token: both logins work again, the same passwords', async () => {
    play.set('tok-r2', sub('ACTIVE', clock + 30 * DAY));
    assert.deepEqual(await call('POST', `/v1/homes/${R}/plan`, { store: 'play', purchaseToken: 'tok-r2', product: PRODUCT }, r.phone), { status: 200, body: { kind: 'plus', expires_at: clock + 33 * DAY } });
    assert.ok(await canConnect(r.hub) && await canConnect(r.phone));
  });

  await t.test('90 days after its end the Home is deleted, like an ended pass; not while Play can\'t be asked', async () => {
    play.set('tok-r2', sub('EXPIRED', clock));
    clock += 8 * DAY;
    await v.sweep();
    const endedAt = clock;
    assert.equal(homeRow(R).expires_at, endedAt);
    clock = endedAt + 60 * DAY;
    assert.deepEqual([(await v.sweep()).deleted, v.db.prepare('select checked_at from plans where home = ?').get(R).checked_at], [0, clock]);
    // Day 90, but Play has been silent for a month: nothing is deleted on an old answer.
    play.set('tok-r2', 'down');
    clock = endedAt + 89 * DAY;
    let out = await v.sweep();
    assert.deepEqual([out.deleted, out.plans_failed], [0, 1]);
    clock = endedAt + 90 * DAY + HOUR;
    out = await v.sweep();
    assert.deepEqual([out.deleted, out.plans_failed], [0, 1]);
    assert.ok(homeRow(R), 'kept');
    // Play answers: still ended, so it goes.
    play.set('tok-r2', sub('EXPIRED', endedAt));
    clock += HOUR;
    out = await v.sweep();
    assert.equal(out.deleted, 1, logs.join('\n'));
    assert.equal(homeRow(R), undefined);
    assert.equal(v.db.prepare('select count(*) as n from plans where home = ?').get(R).n, 0, 'its plan row with it');
    assert.ok(v.db.prepare('select 1 from tombstones where home = ?').get(R));
    assert.deepEqual(await call('GET', `/v1/homes/${R}`, undefined, r.phone), { status: 410, body: { error: 'deleted' } });
    assert.ok(!(await canConnect(r.hub)));
    // The token is free again: subscribing anew makes a new Home.
    play.set('tok-r2', sub('ACTIVE', clock + 30 * DAY));
    const anew = await call('POST', '/v1/homes', { store: 'play', purchaseToken: 'tok-r2', product: PRODUCT });
    assert.equal(anew.status, 200);
    assert.notEqual(anew.body.homeId, R);
  });

  await t.test('a plus Home that came back in time is never deleted', async () => {
    play.set('tok-k', sub('ACTIVE', clock + 20 * DAY));
    const k = (await call('POST', '/v1/homes', { store: 'play', purchaseToken: 'tok-k', product: PRODUCT })).body;
    for (let i = 0; i < 20; i++) {
      clock += 7 * DAY;
      play.set('tok-k', sub('ACTIVE', clock + 20 * DAY));
      const out = await v.sweep();
      assert.deepEqual([out.deleted, out.disabled], [0, 0]);
    }
    assert.ok(homeRow(k.homeId) && await canConnect(k.hub));
  });
});
