// ZigDash relay verifier (3.1, zigdash-3.0.md §5).
//
// A small HTTP service beside the relay broker. It admits a Home only after
// checking a purchase of Pro (Google Play, or the App Store: apple.mjs), then creates the Home's broker
// logins through Mosquitto's dynamic-security plugin: one role confined to
// homes/<id>/#, one client for the hub and one per phone. Phones it paired
// can ask for more phone logins (for the QR code) and remove phones.
//
// It never sees device data: that travels sealed between hub and phones.
// It stores: purchase hash (Play token, or Apple original transaction) → home, and scrypt hashes of phone passwords;
// for founders' passes the code's keyed hash, its dates and its Home; the Chat topics it granted per Home; and
// a tombstone (Home, date) for a year after a Home's deletion.
//
// Env: PORT, DB, MQTT_URL, ADMIN_USER, ADMIN_PASSWORD, HUB_URL, PHONE_URL,
//      VERIFY (play | fake), PLAY_PACKAGE, PLAY_PRODUCT, GOOGLE_SA (path to JSON key),
//      APPLE_BUNDLE, APPLE_ENVIRONMENTS (Production[,Sandbox]).
//      TRUSTED_PROXIES (loopback and private ranges): comma-separated addresses or CIDR ranges
//      of the proxy (Caddy, on the Docker network; every container there is trusted too). Only
//      from one of them is the last X-Forwarded-For entry the client's address; from anywhere
//      else the socket's address is, whatever the header says.
//
// ZigDash Chat (docs/design/chat-linking.md §2), off until both secrets are set:
//   CHAT_TICKET_SECRET_FILE (or CHAT_TICKET_SECRET)  signs Chat tickets; the chat service holds it too
//   CHAT_ACL_SECRET_FILE (or CHAT_ACL_SECRET)        the chat service's key to the internal ACL route
//   CHAT_ROLE (zigdash-chat)                         the chat service's dynamic-security role
//   INTERNAL_PORT (8788)                             the internal route's own port: Caddy never
//                                                    proxies it, so only containers on the verifier's
//                                                    Docker networks can reach it
//   TICKETS_PER_HOUR (20)                            tickets per Home an hour (each one asks Play)
//
//   POST /v1/homes/<id>/chat-ticket   phone Basic login, {purchase_token, client_id?, request_topic?,
//                                     answer_topic?} (topics only with client_id, both or neither)
//                                     -> {ticket, home_id, client_id, request_topic,
//                                     answer_topic, exp}; 401 wrong login, 402 purchase not valid or not
//                                     this Home's, 400 bad body, 429, 503 (Chat off, or Play unreachable)
//   POST /v1/internal/chat-acl        INTERNAL_PORT only, header X-Chat-Acl-Secret, no forwarding
//                                     headers: {home_id, request_topic, answer_topic, op: add|remove}
//                                     adds or removes the chat role's three ACL entries for one client;
//                                     402 pass_ended on an add for a Home that is not entitled
//   GET  /v1/internal/home/<id>       INTERNAL_PORT only, same header: {entitled, ended_at} for the chat
//                                     service; 410 deleted (a tombstone), 404 unknown (never "deleted")
//
// Founders' pass (docs/design/founders-pass.md, its appendix is the wire contract): a code from the
// owner admits one Home for remote control and Chat for a number of days instead of a purchase.
//   PASS_SECRET_FILE (or PASS_SECRET)  keys the codes' hashes (passes.mjs); passes are off without it
//   CHAT_INTERNAL_URL                  the chat service's internal listener, told of changed and deleted
//                                      Homes (unset: no pushes)
//   ADMIN_SOCKET                       a Unix socket for the owner's commands (cli.mjs), inside the
//                                      container only (Compose: /tmp/zigdash-verifier.sock); unset: none
//   SWEEP_MS (3600000)                 how often ended passes are swept (0: at start only)
//   CODE_FAILS_LOGGED_PER_HOUR (1000)  wrong codes an hour, all addresses together, before a log line
//
//   POST /v1/homes {store:"founder", purchaseToken:<code>, redeem_nonce}
//                                     -> {homeId, hub, phone, kind:"founder", expires_at}; 402 no_pass,
//                                     deadline or revoked; 409 code_used; the same nonce within 15
//                                     minutes (a lost answer) gets fresh logins for the same Home
//   GET  /v1/homes/<id>               phone login -> {kind, expires_at, ended}
//   POST /v1/homes/<id>/upgrade       phone login, {purchaseToken, store} -> {kind:null}; 402
//                                     no_purchase, 409 purchase_has_home
//   Any /v1/homes/<id>/... of a deleted Home: 410 deleted, without a login.
//
// ZigGate people (people.mjs): people, their phones' device keys, signed sessions and Home
// memberships; a deleted Home's memberships go with it. Requests signed by the phone's device key
// (X-ZD-Phone, X-ZD-Time, X-ZD-Nonce, X-ZD-Sig); a refused signature is 401 {error: <reason>}.
//   DELETE /v1/people/me              signed -> {deleted:true, homes}, the number's open invites revoked and,
//                                     for 30 days, a sign-in on it not a first phone; 409 owner while they
//                                     own a Home unless ?homes=off (then [homes], the ones they owned, leave
//                                     People); 403 pending unless the phone is approved in all their Homes
//   POST   /v1/people/owner           signed (pending too, in no Home) and phone login, {home}
//                                     -> {home, role:"owner"}; 409 owned,
//                                     401 not a phone of this home, 400 home missing
// Sign-in (signin.mjs) by an emailed code, or by SMS where PEOPLE_CONTACTS lets it:
//   PEOPLE_CONTACTS (email)           comma-separated kinds of contact people sign in and are reached
//                                     by: email, sms; a kind left out answers 400 contact, and with
//                                     email only no SMS is ever sent
// Email, by Resend, off until PEOPLE_EMAIL_KEY_FILE is set (start answers 503 email is off):
//   PEOPLE_EMAIL_KEY_FILE             the Resend API key (mode 600)
//   PEOPLE_EMAIL_FROM (ZigDash <codes@zigdash.app>)
//                                     the sender, a domain Resend has checked (SPF, DKIM)
//   PEOPLE_EMAIL_PER_HOUR (30)        emails sent an hour in all; over it (or the day's) start is 503 email busy
//   PEOPLE_EMAIL_PER_DAY (90)         emails sent a day in all (Resend's free tier is about 100)
// SMS, off until an SMS provider is given (only the tests' fake for now):
//   PEOPLE_SMS_PREFIXES (+972)        comma-separated number prefixes codes are sent to (Israeli
//                                     mobiles only, +9725XXXXXXXX, whatever they say)
//   PEOPLE_SMS_PER_HOUR (100)         codes sent an hour in all; over it (or the day's) start is 503
//   PEOPLE_SMS_PER_DAY (500)          codes sent a day in all
//   PEOPLE_INVITE_BASE (https://zigdash.app/i/)
//                                     the invite's link, the token appended; https and ending in /
//                                     (the app opens only https://zigdash.app/i/ links)
//   GET    /v1/people/notice          -> {text, version}
//   POST   /v1/people/signin/start    {email | number, devicePub, model, notice, lang?} -> {ok:true}; 429 {retry_after}
//   POST   /v1/people/signin/verify   {email | number, code, devicePub} -> {phone, person, pending}
// The svc channel to each Home's Engine (svc.mjs), off until PEOPLE_KEY_FILE is set:
//   PEOPLE_KEY_FILE                   32 random bytes (hex or base64) encrypting the service keys at rest
//                                     and keying deleted contacts' hashes (without it, a key kept in the
//                                     database: set it in production, and keep it, or those hashes lapse)
//   POST   /v1/people/service         signed by the owner and phone login, {home} -> {servicePub}
//   POST   /v1/people/engine          signed by the owner and phone login, {home, enginePub} -> {home}
//   DELETE /v1/people/service         signed by the owner and phone login, {home} -> {deleted:true}
//   Every Home role is denied publishing homes/<id>/svc/c; only the zigdash-svc login may.
// Installed Homes (presence.mjs), always on: for the Homes the installer added with
// `homes install`, whether the hub is connected and since when, read from the hubs'
// retained homes/<id>/hub with the zigdash-presence login (which can do nothing else).
// Gates with no hub (boxlink.mjs, box.mjs; relay/shelly), always on: one login of their own (zigdash-box), whether
// there are boxes or not, started after presence's and never holding up the start. Each box is a Home of kind 'box'
// (boxhomes.mjs, the admin's `boxes add`): no purchase, no hub or phone logins and no Chat, so the /v1/homes/<id>
// routes and the internal ones refuse it; its gate is reached through gates.mjs and press.mjs as a hub's is.
// `homes delete` and its owner's deletion end it.
// Phone approval is per Home: a phone acts only in the Homes it is approved for (a person's first
// phone in all of theirs; any later one by each Home's owner).
// A person's gates (gates.mjs), signed, approved phones only (/home a pending one too):
//   GET    /v1/people/home            -> {homes: [{home, name?, role, gates: [{key, name}], offline?, pending?}]};
//                                     approved for none: {homes: [], pending: <count>}
//   GET    /v1/people/state?home=…&gate=…
//                                     -> {state: open|closed|unknown|unavailable}; 403 not a member,
//                                     pending or not a gate for People, 429 {retry_after} within 10 s of the last
// Invites, members and phone approvals (invites.mjs), signed, approved phones only, the Home's owner
// but for accept; invites take at most half of PEOPLE_SMS_PER_HOUR and _PER_DAY (PEOPLE_EMAIL_…
// by email), and have their own limits, apart from sign-in's, per address (the owner's: 10 an
// hour) and per contact (the invited one):
//   POST   /v1/people/invites         {home, name, email | number} -> {id, expires}, replacing the contact's
//                                     open invite to the Home; 429 {retry_after} over 20 a day for the Home,
//                                     30 for the owner, or the contact's or address's limits
//   POST   /v1/people/invites/accept  {token}, by a phone of a person with the invited contact (a pending one too) -> {home, role:"member"}
//                                     (said again, changing nothing, to the member a used one joined); 410 gone. An open
//                                     invite to an email address also joins at that address's sign-in (signin.mjs, invites.mjs)
//   GET    /v1/people/invites?home=   -> {invites: [{id, name, contact_masked, expires}]}
//   DELETE /v1/people/invites/<id>    -> {deleted:true}
//   GET    /v1/people/members?home=   -> {members: [{person, name, role, phones: [{phone, model, signedInAt, approved}]}]}
//   PATCH  /v1/people/members         {home, person, name} -> {person, name}
//   DELETE /v1/people/members         {home, person} -> {removed:true}, their open invites revoked; 409 owner
//   PUT    /v1/people/homes/<home>/name {name} -> {home, name}: the Home's name in /home; 400 name
//   POST   /v1/people/press           signed, approved for the Home, {home, gate, id} -> {ok:true} | {why}; 401 pending
//                                     (approved for no Home), 403, 429
//                                     (press.mjs: who may press; the Engine decides whether)
//   POST   /v1/people/phones/<id>/approve | /reject {home} -> {phone, approved}: for that Home only; an
//                                     owner's own phone only from another of their phones
// One-time links for a courier or a visitor (links.mjs): the owner's, signed as invites.mjs's routes;
// the page needs no sign-in:
//   POST   /v1/people/links           {home, gate, label, days, presses} -> {id, url, expires}; 403 not a gate
//                                     for people, 409 too many (20 live a Home)
//   GET    /v1/people/links?home=     -> {links: [{id, gate, label, expires, pressesLeft, revoked}]}: live, or
//                                     ended in the last 30 days (older ones are deleted)
//   DELETE /v1/people/links/<id>      -> {revoked:true}
//                                     (creating and revoking: 429 {retry_after} past 30 an hour per owner)
//   GET    /l/<token>                 the page (HTML): never presses; 410 for a link that no longer works
//   POST   /l/<token>/press           the page's button, nonce=… -> the result page; 429 page over the limits
// Admin and support (support.mjs): the installer's `people …` commands (cli.mjs) over the admin
// socket, each a support audit row. An ownership move (or the owner's new phone) takes effect 48 h
// later in the hourly sweep; the owner is told at once by email (or SMS) and the Engine notice, and either
// cancels it before then:
//   POST   /v1/people/move/cancel     {token} (the warning's, single use) -> {cancelled:true, home}; 410 gone,
//                                     429 {retry_after} past 30 tries an hour per address;
//                                     or {home, effective?} with the Home's phone login -> {cancelled:true, home};
//                                     404 no move, 409 changed (effective isn't the pending move's)
//   GET    /m/<token>                 the warning link's page (HTML): what is moving, a Cancel button; never cancels
//   POST   /m/<token>/cancel          the page's button -> cancelled, or 410 for a token that no longer works
// A move is refused unless the Home's Engine answers first (or --no-notice, kept in the audit).
// Press log rows and link uses are kept 12 months, finished moves and audit rows 24 (checked daily).
// Notices to people's phones by Web Push (notices.mjs, webpush.mjs), off until PEOPLE_VAPID_FILE is set:
//   PEOPLE_VAPID_FILE                 the VAPID key pair, a P-256 private JWK (mode 600)
//   GET    /v1/people/push/key        -> {publicKey}; 503 push is off
//   POST   /v1/people/push            signed (a pending phone too), {endpoint, p256dh, auth} -> {registered:true}:
//                                     one per phone; 400 endpoint (https on FCM's or Mozilla's) | keys
//   DELETE /v1/people/push            signed -> {deleted}
//   phone_waiting, invite_accepted, link_used and move_pending, at most 30 a day per phone.

import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import { DatabaseSync } from 'node:sqlite';
import mqtt from 'mqtt';
import { verifyAppleTransaction } from './apple.mjs';
import { signTicket } from './ticket.mjs';
import { codeHash, newCode, rateKey } from './passes.mjs';
import { createPeople } from './people.mjs';
import { CONTACT_KINDS, createSignin, INVITE_BASE, readEmailKey, resendEmail } from './signin.mjs';
import { createSvc, readPeopleKey, svcDeny, PING_MS } from './svc.mjs';
import { createPresence, SWEEP_MS } from './presence.mjs';
import { createClientWatch, DOWN_AFTER_MS } from './health.mjs';
import { createGates } from './gates.mjs';
import { createInvites } from './invites.mjs';
import { createPress } from './press.mjs';
import { createLinks } from './links.mjs';
import { createSupport } from './support.mjs';
import { createNotices } from './notices.mjs';
import { readVapid } from './webpush.mjs';
import { wall } from './box.mjs';
import { createBoxLink } from './boxlink.mjs';
import { createBoxHomes } from './boxhomes.mjs';

const DAY = 86400000;
const RETRY_MS = 15 * 60000;  // a lost redeem answer may be asked for again this long, with the same nonce
const KEEP_DAYS = 90;         // an ended founder Home is deleted this long after its end
const YEAR = 365 * DAY;       // tombstones, and passes after their Home's, are kept this long
// Loopback and the private ranges Docker networks use: Caddy reaches :8787 only from there.
const PRIVATE_RANGES = '127.0.0.0/8,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,::1/128,fc00::/7';

/** A BlockList of [spec]'s comma-separated addresses and CIDR ranges; [log] names a bad entry (skipped). */
function proxyList(spec, log) {
  const list = new net.BlockList();
  for (const entry of String(spec).split(',').map((e) => e.trim()).filter(Boolean)) {
    const [address, bits] = entry.split('/');
    const type = net.isIPv4(address) ? 'ipv4' : net.isIPv6(address) ? 'ipv6' : null;
    const prefix = bits === undefined ? (type === 'ipv4' ? 32 : 128) : Number(bits);
    if (!type || !Number.isInteger(prefix) || prefix < 0 || prefix > (type === 'ipv4' ? 32 : 128) || (bits !== undefined && !/^\d+$/.test(bits))) {
      log(`verifier: TRUSTED_PROXIES entry ${JSON.stringify(entry)} is not an address or range; skipped`);
      continue;
    }
    list.addSubnet(address, prefix, type);
  }
  return list;
}

/** [value] as a link base (https, ending in /), else [fallback], logged. */
function linkBase(value, fallback, name, log) {
  if (value === undefined || value === '') return fallback;
  if (/^https:\/\/[^/?#\s]+\/(?:[^?#\s]*\/)?$/.test(value)) return value;
  log(`verifier: ${name} is not an https link ending in /; ${fallback} it is`);
  return fallback;
}

/** [value] as a whole number from 1 up, or [fallback] (with a log line naming [name] when it was set but bad). */
function positive(value, fallback, name, log) {
  if (value === undefined || value === '') return fallback;
  const n = Number(value);
  if (Number.isInteger(n) && n > 0) return n;
  log(`verifier: ${name} is not a whole number from 1 up; ${fallback} it is`);
  return fallback;
}

/** PEOPLE_CONTACTS's kinds (email, sms; comma-separated), or ['email'] when unset; an unknown one is logged and left out. */
function contactKinds(value, log) {
  if (value === undefined || value === '') return ['email'];
  const kinds = value.split(',').map((k) => k.trim()).filter(Boolean);
  const unknown = kinds.filter((k) => !CONTACT_KINDS.includes(k));
  if (unknown.length) log(`verifier: PEOPLE_CONTACTS has ${unknown.join(', ')}; only email and sms are kinds`);
  const known = CONTACT_KINDS.filter((k) => kinds.includes(k));
  return known.length ? known : ['email'];
}

/** An address without its IPv4-mapped prefix (::ffff:1.2.3.4 is 1.2.3.4). */
const plainAddress = (a) => String(a || '').replace(/^::ffff:(?=\d+\.\d+\.\d+\.\d+$)/i, '');

/** A secret from [name]_FILE (preferred; a missing file means not set) or [name]; null when neither is set. */
function secretFrom(env, name) {
  const file = env[`${name}_FILE`];
  const value = file ? (fs.existsSync(file) ? fs.readFileSync(file, 'utf8').trim() : '') : env[name];
  return value ? String(value) : null;
}

const sameSecret = (a, b) => {
  const x = Buffer.from(String(a || '')), y = Buffer.from(String(b || ''));
  return x.length === y.length && x.length > 0 && crypto.timingSafeEqual(x, y);
};

/**
 * Hooks, tests only: [purchaseValid] stands in for Google Play (a refund, an outage); [now] for the
 * clock; [log] for console.error; [clearQuietMs] for the 3 s a clearing round waits; [pushTimeoutMs]
 * for the 5 s the chat service gets to answer; [sms] for the SMS provider (signin.mjs's fakeSms); [email] for
 * the email provider (fakeEmail);
 * [svcPingMs] for the 5 minutes between svc pings; [svcAnswerMs] for the 5 s an Engine gets to answer;
 * [pushFetch] for the fetch that reaches the push services; [healthDownMs] for the 30 s an MQTT client may
 * be away before `health check` counts it down.
 */
export function createVerifier(env = process.env, hooks = {}) {
  const now = hooks.now || Date.now;
  const log = hooks.log || ((...a) => console.error(...a));
  const cfg = {
    port: Number(env.PORT || 8787),
    db: env.DB || ':memory:',
    mqttUrl: env.MQTT_URL || 'mqtt://mosquitto:1883',
    adminUser: env.ADMIN_USER || 'admin',
    adminPassword: env.ADMIN_PASSWORD,
    hubUrl: env.HUB_URL || 'mqtts://relay.zigdash.app:8883',
    phoneUrl: env.PHONE_URL || 'wss://relay.zigdash.app/mqtt',
    verify: env.VERIFY || 'play',
    playPackage: env.PLAY_PACKAGE || 'com.giladtamam.zigdash',
    playProduct: env.PLAY_PRODUCT || 'zigdash_pro',
    googleSa: env.GOOGLE_SA,
    appleBundle: env.APPLE_BUNDLE || 'com.giladtamam.zigdash',
    appleEnvironments: (env.APPLE_ENVIRONMENTS || 'Production').split(','),
    maxPhones: Number(env.MAX_PHONES || 5),
    pairPerHour: Number(env.PAIR_PER_HOUR || 10),
    chatTicketSecret: secretFrom(env, 'CHAT_TICKET_SECRET'),
    chatAclSecret: secretFrom(env, 'CHAT_ACL_SECRET'),
    chatRole: env.CHAT_ROLE || 'zigdash-chat',
    internalPort: Number(env.INTERNAL_PORT ?? 8788),
    ticketsPerHour: Number(env.TICKETS_PER_HOUR || 20),
    passSecret: secretFrom(env, 'PASS_SECRET'),
    chatInternalUrl: env.CHAT_INTERNAL_URL ? env.CHAT_INTERNAL_URL.replace(/\/$/, '') : null,
    adminSocket: env.ADMIN_SOCKET || null,
    sweepMs: Number(env.SWEEP_MS ?? 3600000),
    codeFailsLogged: Number(env.CODE_FAILS_LOGGED_PER_HOUR || 1000),
    peopleKey: readPeopleKey(env.PEOPLE_KEY_FILE, log),
    contacts: contactKinds(env.PEOPLE_CONTACTS, log),
    smsPrefixes: (env.PEOPLE_SMS_PREFIXES || '+972').split(',').map((p) => p.trim()).filter(Boolean),
    smsPerHour: positive(env.PEOPLE_SMS_PER_HOUR, 100, 'PEOPLE_SMS_PER_HOUR', log),
    smsPerDay: positive(env.PEOPLE_SMS_PER_DAY, 500, 'PEOPLE_SMS_PER_DAY', log),
    emailFrom: env.PEOPLE_EMAIL_FROM || 'ZigDash <codes@zigdash.app>',
    emailPerHour: positive(env.PEOPLE_EMAIL_PER_HOUR, 30, 'PEOPLE_EMAIL_PER_HOUR', log),
    emailPerDay: positive(env.PEOPLE_EMAIL_PER_DAY, 90, 'PEOPLE_EMAIL_PER_DAY', log),
    trustedProxies: env.TRUSTED_PROXIES ?? PRIVATE_RANGES,
    inviteBase: linkBase(env.PEOPLE_INVITE_BASE, INVITE_BASE, 'PEOPLE_INVITE_BASE', log),
  };
  const trustedProxies = proxyList(cfg.trustedProxies, log);
  const trusted = (address) => net.isIP(address) !== 0 && trustedProxies.check(address, net.isIPv4(address) ? 'ipv4' : 'ipv6');
  /**
   * The client's address: from a trusted proxy the last X-Forwarded-For entry
   * (the one the proxy added; any before it came from the client), otherwise
   * the socket's.
   */
  function clientAddress(req) {
    const socket = plainAddress(req.socket.remoteAddress);
    if (!trusted(socket)) return socket;
    const last = plainAddress(String(req.headers['x-forwarded-for'] || '').split(',').at(-1).trim());
    return net.isIP(last) ? last : socket;
  }


  // ---------- storage ----------
  const db = new DatabaseSync(cfg.db);
  // A write during the nightly backup waits up to 2 s instead of failing.
  db.exec('pragma busy_timeout = 2000');
  db.exec(`
    create table if not exists homes (id text primary key, token_hash text unique, created integer);
    create table if not exists phones (username text primary key, home text, pw_hash text, created integer);
    create table if not exists passes (hash text primary key, created integer, redeem_by integer, days integer,
      redeemed_at integer, redeem_nonce text, expires_at integer, revoked_at integer, home text);
    create table if not exists chat_acls (home text, request_topic text, answer_topic text, primary key (home, request_topic));
    create table if not exists tombstones (home text primary key, deleted_at integer, notified_at integer);
  `);
  // Homes from before the founders' pass lack these three; added in place, every row kept.
  // kind: null for a purchase, 'founder' for a pass, 'box' for a gate with no hub (boxhomes.mjs: no purchase, token_hash
  // null); expires_at: a pass's end; disabled_at: when its logins and Chat access were switched off on the broker.
  const columns = new Set(db.prepare('pragma table_info(homes)').all().map((c) => c.name));
  for (const [name, type] of [['kind', 'text'], ['expires_at', 'integer'], ['disabled_at', 'integer']]) {
    if (!columns.has(name)) db.exec(`alter table homes add column ${name} ${type}`);
  }
  const people = createPeople(db, { key: cfg.peopleKey, now });
  const notices = createNotices(db, people, { vapid: readVapid(env.PEOPLE_VAPID_FILE, log), fetch: hooks.pushFetch, now, log });
  const emailKey = hooks.email ? null : readEmailKey(env.PEOPLE_EMAIL_KEY_FILE, log);
  const signin = createSignin(db, people, {
    sms: hooks.sms || null, email: hooks.email || (emailKey ? resendEmail({ key: emailKey, from: cfg.emailFrom, log }) : null),
    contacts: cfg.contacts, prefixes: cfg.smsPrefixes, smsPerHour: cfg.smsPerHour, smsPerDay: cfg.smsPerDay,
    emailPerHour: cfg.emailPerHour, emailPerDay: cfg.emailPerDay, log, now, notices, unexpectedMs: hooks.signinUnexpectedMs,
  });
  // The MQTT clients the verifier keeps, for `health check` (health.mjs): the svc one only with the People key.
  const clientWatch = createClientWatch(['admin', ...(cfg.peopleKey ? ['svc'] : []), 'presence', 'boxes'],
    { now, downAfterMs: hooks.healthDownMs ?? DOWN_AFTER_MS });
  const svc = createSvc(db, people, {
    key: cfg.peopleKey, mqttUrl: cfg.mqttUrl, log, now, pingMs: hooks.svcPingMs ?? PING_MS, answerMs: hooks.svcAnswerMs,
    control: (commands) => control(commands), settle: (commands) => settle(commands), onLink: (up) => clientWatch.set('svc', up),
  });
  // Installed Homes: whether their hub is connected (presence.mjs). Its own broker login, with or without the People key.
  const presence = createPresence(db, {
    mqttUrl: cfg.mqttUrl, log, now, sweepMs: hooks.presenceSweepMs ?? SWEEP_MS, askMs: hooks.presenceAskMs,
    control: (commands) => control(commands), settle: (commands) => settle(commands), onLink: (up) => clientWatch.set('presence', up),
  });
  // The gates with no hub (boxlink.mjs, box.mjs): one login of their own, whether there are boxes or not. The boxes' clock is the
  // real one but for its wall time, which is the verifier's (the tests move it).
  const boxLink = createBoxLink(db, {
    mqttUrl: cfg.mqttUrl, log, clock: { ...wall, now }, retryMs: hooks.boxRetryMs, onButton: (b) => press.onButton(b),
    control: (commands) => control(commands), settle: (commands) => settle(commands), onLine: (up) => { clientWatch.set('boxes', up); boxHomes.line(up); },
  });
  // A box's Home (boxhomes.mjs): gates.mjs and press.mjs reach its gate through box.mjs, every other Home's through its hub.
  const boxHomes = createBoxHomes(db, {
    boxLink, svc, people, personOf: (ref) => support.personOf(ref), hubUrl: cfg.hubUrl, now, log,
    dropHomeRows: (home, o) => dropHomeRows(home, o), bury: (home, o) => bury(home, o),
  });
  const gates = createGates(people, boxHomes.svc, { now });
  const invites = createInvites(db, people, signin, { now, notices, inviteBase: cfg.inviteBase });
  const press = createPress(db, people, boxHomes.svc, { now, log });
  const links = createLinks(db, people, svc, press, { now, notices, isBox: boxHomes.isBox });
  // A deleted person's press log rows keep the press, not the person; their links are revoked and kept the same way.
  people.onDelete((person) => {
    press.forgetPerson(person.id);
    boxLink.boxes.forgetPerson(person.id);
    links.forgetPerson(person.id);
  });
  // Links follow the owner: one who stops owning a Home (an ownership move) has their links for it revoked.
  people.onOwnerLeft((person, home) => links.forgetOwner(person, home));
  // A box's moves tell no hub, also once its Home is deleted: box.mjs keeps its row until the broker has dropped its login.
  const boxRow = db.prepare('select 1 from boxes where id = ?');
  const isBoxEver = (home) => boxHomes.isBox(home) || !!boxRow.get(String(home));
  const support = createSupport(db, people, signin, svc, { now, log, notices, isBox: isBoxEver });
  // A deleted owner's Homes leave People with them, in the deletion's transaction: the service keys
  // (taken, to tell the Engine a pending move is off), pending moves, links, the invites' contacts,
  // the people in its press log (the presses kept without them);
  // people.mjs then drops every membership and the Home's name. The verifier never sends People
  // `off` (it holds no Home key): without the service keys every press is refused. Afterwards,
  // best effort: the memory of the Home, then each move_cancelled signed with the taken key.
  people.onOwnedHomeGone((home) => {
    const der = svc.takeKey(home);
    const cancels = support.voidHome(home);
    links.dropHome(home);
    invites.closeHome(home);
    press.forgetHome(home);
    return async () => {
      svc.forgetHome(home);
      if (!der) return;
      for (const body of cancels) {
        await svc.noticeWith(home, der, body).catch((e) => log(`verifier: a deleted owner's move cancel notice not sent (${e && e.message})`));
      }
    };
  });
  // A box's Home goes with its owner too, as no one else can have it (boxhomes.mjs); once that is committed, its box is ended.
  people.onOwnedHomeGone((home) => boxHomes.ownerGone(home));
  const homeRow = (id) => db.prepare('select * from homes where id = ?').get(id);
  const deleted = (id) => !!db.prepare('select 1 from tombstones where home = ?').get(id);
  const phonesOf = (id) => db.prepare('select username from phones where home = ?').all(id).map((p) => p.username);
  const chatRows = (id) => db.prepare('select request_topic, answer_topic from chat_acls where home = ?').all(id);
  /** Purchase Homes as before; a founder Home until its pass ends (revoking ends it at once); a box's never (it has no purchase). */
  const entitled = (home) => !!home && home.kind !== 'box' && (home.kind !== 'founder' || (home.expires_at != null && now() < home.expires_at));
  const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
  const secret = () => crypto.randomBytes(24).toString('base64url');
  const hashPw = (pw) => {
    const salt = crypto.randomBytes(16);
    return `${salt.toString('hex')}:${crypto.scryptSync(pw, salt, 32).toString('hex')}`;
  };
  // A phone login's check: scrypt is slow on purpose, so it runs off the event loop, at most
  // PW_HASHING at once (PW_QUEUE more wait; past that, refused unchecked).
  const PW_HASHING = 4, PW_QUEUE = 64;
  let hashing = 0;
  const hashWaiters = [];
  async function scryptOff(pw, salt) {
    if (hashing >= PW_HASHING) {
      if (hashWaiters.length >= PW_QUEUE) throw new Error('busy');
      await new Promise((r) => hashWaiters.push(r)); // the slot is handed over
    } else hashing++;
    try {
      return await new Promise((resolve, reject) => crypto.scrypt(pw, salt, 32, (e, k) => (e ? reject(e) : resolve(k))));
    } finally {
      const next = hashWaiters.shift();
      if (next) next(); else hashing--;
    }
  }
  const checkPw = async (pw, stored) => {
    const [salt, h] = String(stored).split(':');
    if (!salt || !h) return false;
    const want = Buffer.from(h, 'hex');
    const got = await scryptOff(pw, Buffer.from(salt, 'hex'));
    return got.length === want.length && crypto.timingSafeEqual(got, want);
  };

  // ---------- the broker's dynamic security ----------
  let admin;
  const pending = new Map();
  function control(commands) {
    if (!commands.length) return Promise.resolve([]);
    if (hooks.control) return hooks.control(commands); // tests without a broker
    const correlationData = crypto.randomBytes(8).toString('hex');
    const tagged = commands.map((c, i) => ({ ...c, correlationData: `${correlationData}-${i}` }));
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => { pending.delete(correlationData); reject(new Error('broker did not answer')); }, 8000);
      timer.unref(); // a call left when stop ends the admin connection holds nothing up
      pending.set(correlationData, { resolve: (r) => { clearTimeout(timer); resolve(r); }, count: commands.length, got: [] });
      admin.publish('$CONTROL/dynamic-security/v1', JSON.stringify({ commands: tagged }));
    });
  }
  function onControlResponse(_topic, payload) {
    let msg;
    try { msg = JSON.parse(payload.toString()); } catch { return; }
    for (const r of msg.responses || []) {
      const [id] = String(r.correlationData || '').split('-');
      const p = pending.get(id);
      if (!p) continue;
      p.got.push(r);
      if (p.got.length >= p.count) { pending.delete(id); p.resolve(p.got); }
    }
  }
  const failed = (responses) => responses.filter((r) => r.error && !/already exists/i.test(r.error));
  /** Runs commands whose "already exists" and "not found" both mean done (switching, deleting). */
  async function settle(commands) {
    const bad = (await control(commands)).filter((r) => r.error && !/already exists|not found/i.test(r.error));
    if (bad.length) throw new Error(bad[0].error);
  }

  async function createHomeOnBroker(homeId) {
    const role = `home-${homeId}`;
    const acls = ['publishClientSend', 'publishClientReceive', 'subscribePattern', 'unsubscribePattern']
      .map((acltype) => ({ acltype, topic: `homes/${homeId}/#`, priority: 5, allow: true }));
    acls.push(svcDeny(homeId)); // only the verifier posts on svc/c (svc.mjs)
    const r = await control([{ command: 'createRole', rolename: role, acls }]);
    if (failed(r).length) throw new Error(failed(r)[0].error);
  }
  async function createClient(username, password, homeId) {
    const r = await control([{ command: 'createClient', username, password, roles: [{ rolename: `home-${homeId}` }] }]);
    if (failed(r).length) throw new Error(failed(r)[0].error);
  }
  async function setPassword(username, password) {
    const r = await control([{ command: 'setClientPassword', username, password }]);
    if (failed(r).length) throw new Error(failed(r)[0].error);
  }
  async function deleteClient(username) {
    await control([{ command: 'deleteClient', username }]);
  }
  /** The hub's login, created or given a new password (the old one stops working). */
  async function renewHub(homeId) {
    const password = secret();
    try { await createClient(`hub-${homeId}`, password, homeId); } catch { /* exists */ }
    await setPassword(`hub-${homeId}`, password);
    return { url: cfg.hubUrl, username: `hub-${homeId}`, password };
  }

  // A Chat client's two relay topics on the chat service's role: it may send
  // requests on one and read answers on the other, nothing else of the Home.
  const chatAcls = (req, ans) => [
    { acltype: 'publishClientSend', topic: req },
    { acltype: 'subscribeLiteral', topic: ans },
    { acltype: 'publishClientReceive', topic: ans },
  ];
  async function chatAcl(op, req, ans) {
    const rolename = cfg.chatRole;
    if (op === 'add') {
      const created = await control([{ command: 'createRole', rolename }]);
      if (failed(created).length) throw new Error(failed(created)[0].error);
      const r = await control(chatAcls(req, ans).map((a) => ({ command: 'addRoleACL', rolename, ...a, priority: 0, allow: true })));
      if (failed(r).length) throw new Error(failed(r)[0].error);
    } else {
      const r = await control(chatAcls(req, ans).map((a) => ({ command: 'removeRoleACL', rolename, ...a })));
      const bad = failed(r).filter((x) => !/not found/i.test(x.error));
      if (bad.length) throw new Error(bad[0].error);
    }
  }

  // ---------- founders' pass: switching off, on, and deleting ----------
  // Every broker change for one Home runs under its lock, one after another:
  // the sweep, the owner's commands, an upgrade, a Chat ACL add, new logins.
  const locks = new Map();
  function withLock(homeId, fn) {
    const run = (locks.get(homeId) || Promise.resolve()).then(() => fn());
    const tail = run.catch(() => {});
    locks.set(homeId, tail);
    tail.then(() => { if (locks.get(homeId) === tail) locks.delete(homeId); });
    return run;
  }

  /**
   * Switches a Home's broker access off (its hub and phone logins disabled: the
   * broker drops them and refuses them while disabled, the flag persists; the
   * chat role's ACLs for its Chat links removed) or back on. The caller holds
   * the Home's lock. The Home is read again before every command; should it
   * have changed sides meanwhile, the other direction runs instead. False when
   * the Home isn't on the asked side of entitled() (nothing done).
   */
  async function switchHome(homeId, on, depth = 0) {
    const wanted = () => { const h = homeRow(homeId); return !!h && (on ? entitled(h) : h.kind === 'founder' && !entitled(h)); };
    if (!wanted()) return false;
    const command = on ? 'enableClient' : 'disableClient';
    const steps = [
      ...[`hub-${homeId}`, ...phonesOf(homeId)].map((username) => () => settle([{ command, username }])),
      ...chatRows(homeId).map((r) => async () => {
        await chatAcl(on ? 'add' : 'remove', r.request_topic, r.answer_topic);
        // The chat service removes links without the lock: one removed meanwhile stays removed.
        if (on && !db.prepare('select 1 from chat_acls where home = ? and request_topic = ?').get(homeId, r.request_topic)) {
          await chatAcl('remove', r.request_topic, r.answer_topic);
        }
      }),
    ];
    for (const step of steps) {
      if (!wanted()) return depth < 2 ? switchHome(homeId, !on, depth + 1) : false;
      await step();
    }
    db.prepare('update homes set disabled_at = ? where id = ?').run(on ? null : now(), homeId);
    return true;
  }
  /** Back on for a Home that is entitled again (upgrade, extend, unrevoke); then the chat service is told. */
  async function reenable(homeId) {
    await withLock(homeId, () => switchHome(homeId, true));
    await tellChat('/v1/internal/home-changed', homeId);
  }

  /**
   * The chat service's internal listener, told that a Home changed (it drops
   * its cached status) or was deleted (it removes the Home's Chat links). Never
   * called under a Home's lock: the service may call back. True on a 200.
   */
  async function tellChat(path, homeId) {
    if (!cfg.chatInternalUrl || !cfg.chatAclSecret) return false;
    try {
      const res = await fetch(`${cfg.chatInternalUrl}${path}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Chat-Acl-Secret': cfg.chatAclSecret },
        body: JSON.stringify({ home_id: homeId }),
        signal: AbortSignal.timeout(hooks.pushTimeoutMs || 5000),
      });
      if (res.status === 200) return true;
      log(`verifier: the chat service answered ${res.status} to ${path}`);
    } catch (e) {
      log(`verifier: the chat service did not answer ${path}: ${e.message}`);
    }
    return false;
  }

  /**
   * Clears a Home's retained messages on the relay: a temporary client in the
   * Home's role subscribes at QoS 0 to homes/<id>/#, waits for 3 s without a
   * message, unsubscribes and publishes an empty retained message on every
   * topic that came retained; again until a round brings nothing (at most 20
   * rounds: the broker may hold back part of a large burst). The client has a
   * random login and is deleted in any case. False when 20 rounds weren't enough.
   */
  const clearing = new Set();
  async function clearRetained(homeId) {
    const quietMs = hooks.clearQuietMs || 3000;
    const username = `clear-${crypto.randomBytes(8).toString('hex')}`;
    const topic = `homes/${homeId}/#`;
    clearing.add(username);
    let client;
    // One round: subscribed until 3 s pass without a message (or 30 s in all: not settled).
    const round = () => new Promise((resolve, reject) => {
      const seen = new Set();
      const stop = () => { clearTimeout(quiet); clearTimeout(limit); client.off('message', onMessage); };
      const finish = (settled) => { stop(); resolve({ seen, settled }); };
      const onMessage = (t, payload, packet) => { if (packet.retain && payload.length) seen.add(t); quiet.refresh(); };
      const quiet = setTimeout(() => finish(true), quietMs);
      const limit = setTimeout(() => finish(false), quietMs * 10);
      client.on('message', onMessage);
      client.subscribeAsync(topic, { qos: 0 }).then(() => quiet.refresh(), (e) => { stop(); reject(e); });
    });
    try {
      await createHomeOnBroker(homeId); // its role again, if an earlier try got as far as deleting it
      const password = secret();
      await createClient(username, password, homeId);
      client = await mqtt.connectAsync(cfg.mqttUrl, {
        username, password, clientId: `clear-${crypto.randomBytes(8).toString('hex')}`,
        protocolVersion: 5, clean: true, reconnectPeriod: 0, connectTimeout: 10000,
      });
      for (let i = 0; i < 20; i++) {
        const { seen, settled } = await round();
        await client.unsubscribeAsync(topic);
        if (settled && !seen.size) return true;
        for (const t of seen) client.publish(t, '', { qos: 0, retain: true });
      }
      return false;
    } finally {
      if (client) client.end(true);
      await deleteClient(username).catch((e) => log(`verifier: a clearing login is left (${e.message}); the next sweep removes it`));
      clearing.delete(username);
    }
  }
  /** Clearing logins a crash left behind (none in use here). */
  async function removeLeftClearing() {
    const [r] = await control([{ command: 'listClients', verbose: false, count: -1, offset: 0 }]);
    const left = ((r && r.data && r.data.clients) || []).filter((u) => typeof u === 'string' && u.startsWith('clear-') && !clearing.has(u));
    await settle(left.map((username) => ({ command: 'deleteClient', username })));
  }

  /**
   * Deletes a Home (an ended founder Home 90 days on, or any Home on the
   * owner's command): logins off, retained messages cleared, then its logins,
   * role, Chat ACLs and rows; a tombstone stays. [due] re-checks, under the
   * lock, that it is still to be deleted. The chat service is told after the
   * lock is released. A box's Home has none of these: boxhomes.mjs deletes its
   * rows and ends the box, and the chat service isn't told. Returns 'deleted',
   * 'kept' (retained messages not cleared yet: everything stays for the next
   * try), 'missing' or 'not_due'.
   */
  async function deleteHome(homeId, due = () => true) {
    let box = false;
    const outcome = await withLock(homeId, async () => {
      const home = homeRow(homeId);
      if (!home) return 'missing';
      if (!due(home)) return 'not_due';
      // A box's: no logins, retained messages or Chat links of a Home; the chat service never knew it.
      if (home.kind === 'box') { box = true; return boxHomes.remove(homeId); }
      const clients = [`hub-${homeId}`, ...phonesOf(homeId)];
      await settle(clients.map((username) => ({ command: 'disableClient', username })));
      if (!(await clearRetained(homeId))) {
        log('verifier: a Home\'s retained messages did not settle in 20 rounds; kept for the next sweep');
        return 'kept';
      }
      await settle([...clients.map((username) => ({ command: 'deleteClient', username })), { command: 'deleteRole', rolename: `home-${homeId}` }]);
      for (const r of chatRows(homeId)) await chatAcl('remove', r.request_topic, r.answer_topic);
      db.exec('begin');
      try {
        dropHomeRows(homeId);
        db.exec('commit');
      } catch (e) {
        db.exec('rollback');
        presence.reload(); // its row is back
        throw e;
      }
      return 'deleted';
    });
    if (outcome === 'deleted' && !box) await notifyDeleted(homeId);
    return outcome;
  }
  /** A deleted Home's rows, and what People keeps of it, inside the caller's transaction; a tombstone stays ([told]: the chat
   * service has nothing to hear of it). */
  function dropHomeRows(homeId, { told = false } = {}) {
    for (const table of ['chat_acls', 'phones']) db.prepare(`delete from ${table} where home = ?`).run(homeId);
    db.prepare('delete from homes where id = ?').run(homeId);
    people.dropHome(homeId);
    invites.dropHome(homeId);
    press.dropHome(homeId);
    links.dropHome(homeId);
    support.dropHome(homeId);
    svc.dropHome(homeId);
    presence.dropHome(homeId);
    bury(homeId, { told });
  }
  const bury = (homeId, { told = false } = {}) =>
    db.prepare('insert or replace into tombstones (home, deleted_at, notified_at) values (?, ?, ?)').run(homeId, now(), told ? now() : null);
  async function notifyDeleted(homeId) {
    if (!(await tellChat('/v1/internal/home-deleted', homeId))) return false;
    db.prepare('update tombstones set notified_at = ? where home = ?').run(now(), homeId);
    return true;
  }

  /**
   * The hourly sweep (also at start, and `passes sweep`): ended founder Homes
   * switched off once; Homes entitled again but still off switched on; founder
   * Homes 90 days past their end deleted; deletions the chat service hasn't
   * answered told again; old tombstones, passes and rate keys dropped.
   */
  let sweeping = null;
  const sweep = () => (sweeping ||= runSweep().finally(() => { sweeping = null; }));
  async function runSweep() {
    const out = { disabled: 0, enabled: 0, deleted: 0, kept: 0, notified: 0, failed: 0 };
    const each = async (rows, fn) => {
      for (const { id } of rows) {
        try { await fn(id); } catch (e) { out.failed++; log(`verifier: sweep: ${e.message}`); }
      }
    };
    try { await removeLeftClearing(); } catch (e) { log(`verifier: sweep: ${e.message}`); }
    await each(db.prepare("select id from homes where kind = 'founder' and disabled_at is null and expires_at <= ?").all(now()), async (id) => {
      if (await withLock(id, () => switchHome(id, false))) out.disabled++;
    });
    await each(db.prepare('select id from homes where disabled_at is not null').all(), async (id) => {
      if (!entitled(homeRow(id))) return;
      if (await withLock(id, () => switchHome(id, true))) { out.enabled++; await tellChat('/v1/internal/home-changed', id); }
    });
    await each(db.prepare('select home as id from tombstones where notified_at is null').all(), async (id) => {
      if (await notifyDeleted(id)) out.notified++;
    });
    const dueBefore = () => now() - KEEP_DAYS * DAY;
    await each(db.prepare("select id from homes where kind = 'founder' and expires_at <= ?").all(dueBefore()), async (id) => {
      const r = await deleteHome(id, (h) => h.kind === 'founder' && h.expires_at <= dueBefore());
      if (r === 'deleted') out.deleted++;
      if (r === 'kept') out.kept++;
    });
    const cut = now() - YEAR;
    db.prepare(`delete from passes where created < ?
      and not exists (select 1 from homes h where h.id = passes.home and h.kind = 'founder')
      and not exists (select 1 from tombstones t where t.home = passes.home and t.deleted_at >= ?)`).run(cut, cut);
    db.prepare('delete from tombstones where deleted_at < ?').run(cut);
    pruneAttempts();
    // Ownership moves 48 h old applied; the people data's retention once a day.
    try {
      const moved = support.tick();
      out.moves_applied = moved.applied;
      out.moves_void = moved.void;
    } catch (e) { log(`verifier: sweep: ${e.message}`); }
    return out;
  }

  // ---------- Google Play ----------
  let googleToken = null;
  async function googleAccessToken() {
    if (googleToken && googleToken.exp > Date.now() + 60000) return googleToken.value;
    const sa = JSON.parse(fs.readFileSync(cfg.googleSa, 'utf8'));
    const now = Math.floor(Date.now() / 1000);
    const enc = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const unsigned = `${enc({ alg: 'RS256', typ: 'JWT' })}.${enc({
      iss: sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher',
      aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
    })}`;
    const sig = crypto.sign('RSA-SHA256', Buffer.from(unsigned), sa.private_key).toString('base64url');
    const res = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${unsigned}.${sig}` }),
    });
    if (!res.ok) throw new Error(`google token ${res.status}`);
    const j = await res.json();
    googleToken = { value: j.access_token, exp: Date.now() + j.expires_in * 1000 };
    return googleToken.value;
  }

  /** True when [purchaseToken] is a completed purchase of Pro. */
  async function purchaseValid(purchaseToken) {
    if (hooks.purchaseValid) return hooks.purchaseValid(purchaseToken);
    if (cfg.verify === 'fake') return purchaseToken.startsWith('test-pro-');
    const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(cfg.playPackage)}` +
      `/purchases/productsv2/tokens/${encodeURIComponent(purchaseToken)}`;
    const res = await fetch(url, { headers: { Authorization: `Bearer ${await googleAccessToken()}` } });
    if (res.status === 404 || res.status === 400) return false;
    if (!res.ok) throw new Error(`play ${res.status}`);
    const j = await res.json();
    const state = j.purchaseStateContext && j.purchaseStateContext.purchaseState;
    const items = j.productLineItem || [];
    return state === 'PURCHASED' && items.some((i) => i.productId === cfg.playProduct);
  }

  /**
   * What binds a purchase to its Home, or null without Pro: the Play token,
   * or the App Store's original transaction id (the same across reinstalls
   * and restores, unlike the signed transaction itself).
   */
  async function purchaseKey(store, token) {
    if (store === 'apple') {
      if (cfg.verify === 'fake') return token.startsWith('test-pro-') ? `apple:${token}` : null;
      const t = verifyAppleTransaction(token, {
        bundleId: cfg.appleBundle, product: cfg.playProduct, environments: cfg.appleEnvironments,
      });
      return t ? `apple:${t.originalTransactionId}` : null;
    }
    return (await purchaseValid(token)) ? token : null;
  }

  // ---------- HTTP ----------
  const attempts = new Map(); // rate key (an address, an IPv6 /64, ticket:<home>) -> [times]
  /** More than [limit] calls under [key] in the last hour. */
  function overLimit(key, limit) {
    const t = now();
    const list = (attempts.get(key) || []).filter((x) => t - x < 3600000);
    list.push(t);
    attempts.delete(key);
    attempts.set(key, list); // the most recent key last, for pruneAttempts
    if (attempts.size > 20000) pruneAttempts();
    return list.length > limit;
  }
  const rateLimited = (ip) => overLimit(rateKey(ip), cfg.pairPerHour);
  /** Drops keys without a call in the last hour; past 10,000 keys, the least recent ones. */
  function pruneAttempts() {
    const t = now();
    for (const [key, list] of attempts) if (!list.some((x) => t - x < 3600000)) attempts.delete(key);
    for (const key of attempts.keys()) { if (attempts.size <= 10000) break; attempts.delete(key); }
  }
  // Wrong founder's codes from all addresses together: only logged (once an
  // hour) above the ceiling. 50 random bits make guessing hopeless anyway.
  let codeFails = { hour: -1, count: 0 };
  function countWrongCode() {
    const hour = Math.floor(now() / 3600000);
    if (codeFails.hour !== hour) codeFails = { hour, count: 0 };
    if (++codeFails.count === cfg.codeFailsLogged + 1) log(`verifier: more than ${cfg.codeFailsLogged} wrong founder's codes this hour`);
  }
  const send = (res, status, body) => {
    res.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify(body));
  };
  /**
   * The body as JSON; null when it isn't, is over 32 KiB (the connection is dropped) or the
   * client went away: always settles, so a handler never waits for good.
   */
  const readJson = (req) => new Promise((resolve) => {
    let raw = '';
    const onData = (c) => {
      raw += c;
      if (raw.length <= 32768) return;
      req.off('data', onData);
      raw = '';
      resolve(null);
      req.destroy();
    };
    req.on('data', onData);
    req.on('end', () => { try { resolve(JSON.parse(raw || '{}')); } catch { resolve(null); } });
    req.on('close', () => resolve(null)); // after 'end' (settled already) or without it
    req.on('error', () => resolve(null));
  });
  // Wrong phone logins, per client address and per login (username): past these an hour, a login isn't even
  // hashed (only a username of the Home costs a hash at all); the route answers 429. Each check
  // counts before it hashes (so many at once can't all slip under) and is taken back when it
  // passes. A login that passed is remembered 10 minutes by a hash of its stored hash and the
  // password (never the password), so a phone's calls don't hash each time, and a Home's own
  // phones keep working while someone else is limited.
  // Per login, not per Home: one leaked username can't lock its Home's other phones out.
  const PW_FAILS_PER_ADDRESS = 20, PW_FAILS_PER_LOGIN = 100, PW_OK_MS = 10 * 60000;
  const pwFails = new Map();
  const pwOk = new Map();
  const failsOf = (key) => (pwFails.get(key) || []).filter((x) => now() - x < 3600000);
  function pwFailed(key, at) {
    const list = failsOf(key);
    list.push(at);
    pwFails.delete(key);
    pwFails.set(key, list);
    if (pwFails.size > 20000) for (const k of pwFails.keys()) { if (pwFails.size <= 10000) break; pwFails.delete(k); }
  }
  function pwPassed(key, at) {
    const list = pwFails.get(key);
    const i = list ? list.lastIndexOf(at) : -1;
    if (i >= 0) list.splice(i, 1);
  }
  /** An error a route answers with its [status] (server.mjs's catch). */
  const refusal = (status, message) => Object.assign(new Error(message), { status });
  /**
   * The phone a request's Basic credentials belong to, or null. Throws a 429 refusal past the
   * wrong logins' limits and a 503 one when too many are being checked.
   */
  async function phoneOf(req, homeId) {
    const m = /^Basic (.+)$/.exec(req.headers.authorization || '');
    if (!m) return null;
    const [username, ...rest] = Buffer.from(m[1], 'base64').toString().split(':');
    const password = rest.join(':');
    const rowOf = () => db.prepare('select * from phones where username = ? and home = ?').get(username, homeId);
    const row = rowOf();
    if (!row) return null;
    const remembered = sha(`${row.pw_hash}\n${password}`);
    if ((pwOk.get(remembered) ?? 0) > now()) return row;
    const address = `pw-ip:${rateKey(clientAddress(req))}`, home = `pw-login:${homeId}:${username}`;
    if (failsOf(address).length >= PW_FAILS_PER_ADDRESS || failsOf(home).length >= PW_FAILS_PER_LOGIN) {
      throw refusal(429, 'too many attempts');
    }
    const at = now();
    pwFailed(address, at);
    pwFailed(home, at);
    let ok;
    try { ok = await checkPw(password, row.pw_hash); } catch {
      pwPassed(address, at);
      pwPassed(home, at);
      throw refusal(503, 'busy');
    }
    if (!ok) return null;
    pwPassed(address, at);
    pwPassed(home, at);
    // Removed (or its password changed) while it was checked: no longer a phone of the Home, and not remembered.
    const after = rowOf();
    if (!after || after.pw_hash !== row.pw_hash) return null;
    pwOk.set(remembered, now() + PW_OK_MS);
    if (pwOk.size > 5000) for (const [k, until] of pwOk) { if (pwOk.size <= 4000) break; if (until <= now() || pwOk.size > 4500) pwOk.delete(k); }
    return after;
  }
  /** Inside the Home's lock: the caller is still a phone of it (a start over queued ahead may have removed it). */
  const stillPhone = (me, homeId) => !!db.prepare('select 1 from phones where username = ? and home = ?').get(me.username, homeId);
  const phoneCount = (homeId) => db.prepare('select count(*) as n from phones where home = ?').get(homeId).n;
  async function newPhone(homeId) {
    if (phoneCount(homeId) >= cfg.maxPhones) return null;
    // 64 random bits (phones made before kept their 24-bit suffix; any username still logs in).
    const username = `phone-${homeId}-${crypto.randomBytes(8).toString('hex')}`;
    const password = secret();
    await createClient(username, password, homeId);
    db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)').run(username, homeId, hashPw(password), now());
    return { url: cfg.phoneUrl, username, password };
  }

  /**
   * A founder's code instead of a purchase (POST /v1/homes, store "founder").
   * A code admits once: its first use creates the Home (or, for a code from
   * `passes reissue`, joins the Home it was made for); the same code with the
   * same redeem_nonce within 15 minutes (the answer was lost) gets fresh hub
   * and phone logins for that Home; any other later use is refused.
   */
  async function redeem(res, token, nonce) {
    if (!cfg.passSecret) return send(res, 503, { error: 'passes are off' });
    if (typeof nonce !== 'string' || !/^[A-Za-z0-9_-]{16,64}$/.test(nonce)) return send(res, 400, { error: 'redeem_nonce missing' });
    const hash = codeHash(cfg.passSecret, token);
    const pass = hash && db.prepare('select * from passes where hash = ?').get(hash);
    if (!pass) { countWrongCode(); return send(res, 402, { error: 'no_pass' }); }
    if (pass.revoked_at != null) return send(res, 402, { error: 'revoked' });
    const t = now();
    let homeId = pass.home;
    if (pass.redeemed_at != null) {
      const retry = pass.redeem_nonce === nonce && t - pass.redeemed_at <= RETRY_MS;
      if (!retry || !entitled(homeRow(homeId))) return send(res, 409, { error: 'code_used' });
    } else {
      if (t > pass.redeem_by) return send(res, 402, { error: 'deadline' });
      // A reissued code joins its Home, which must still have its pass.
      if (homeId && !entitled(homeRow(homeId))) return send(res, 402, { error: 'deadline' });
      // A full Home is refused before the code is claimed: the code stays good.
      if (homeId && phoneCount(homeId) >= cfg.maxPhones) return send(res, 409, { error: 'phone limit reached' });
      // Claimed here, before anything is awaited: two requests can't both claim it.
      db.exec('begin');
      try {
        if (homeId) {
          db.prepare('update passes set redeemed_at = ?, redeem_nonce = ? where hash = ?').run(t, nonce, hash);
        } else {
          homeId = crypto.randomBytes(8).toString('hex');
          const expiresAt = t + pass.days * DAY;
          db.prepare('update passes set redeemed_at = ?, redeem_nonce = ?, home = ?, expires_at = ? where hash = ?').run(t, nonce, homeId, expiresAt, hash);
          db.prepare('insert into homes (id, token_hash, created, kind, expires_at) values (?, ?, ?, ?, ?)')
            .run(homeId, sha(`founder:${hash}`), t, 'founder', expiresAt);
        }
        db.exec('commit');
      } catch (e) { db.exec('rollback'); throw e; }
    }
    const logins = await withLock(homeId, async () => {
      if (!entitled(homeRow(homeId))) return null;
      await createHomeOnBroker(homeId); // already there for a reissued code or a retry
      // Limit first: a refusal leaves the hub's login as it was.
      if (phoneCount(homeId) >= cfg.maxPhones) return { full: true };
      return { hub: await renewHub(homeId), phone: await newPhone(homeId) };
    });
    if (!logins) return send(res, 409, { error: 'code_used' });
    if (logins.full || !logins.phone) return send(res, 409, { error: 'phone limit reached' });
    const home = homeRow(homeId);
    return send(res, 200, { homeId, ...logins, kind: home.kind ?? null, expires_at: home.expires_at ?? null });
  }

  /** The public routes; a refusal thrown on the way (phoneOf's 429 and 503) is answered here. */
  async function handle(req, res) {
    try {
      return await route(req, res);
    } catch (e) {
      if (!(e && Number.isInteger(e.status))) throw e;
      if (res.headersSent) return res.destroy();
      return send(res, e.status, { error: e.message });
    }
  }
  async function route(req, res) {
    const ip = clientAddress(req);
    const url = new URL(req.url, 'http://x');
    const parts = url.pathname.split('/').filter(Boolean); // v1 homes :id phones :username

    if (req.method === 'POST' && url.pathname === '/v1/homes') {
      if (rateLimited(ip)) return send(res, 429, { error: 'too many attempts' });
      const body = await readJson(req);
      const token = body && typeof body.purchaseToken === 'string' ? body.purchaseToken : '';
      if (!token || token.length > 16384) return send(res, 400, { error: 'purchaseToken missing' });
      if (body.store === 'founder') return redeem(res, token, body.redeem_nonce);
      const store = body.store === 'apple' ? 'apple' : 'play';
      const key = await purchaseKey(store, token);
      if (!key) return send(res, 402, { error: 'no Pro purchase' });
      const tokenHash = sha(key);
      const bound = db.prepare('select id from homes where token_hash = ?').get(tokenHash);
      // One purchase, one Home. Pairing the same purchase again (a reinstall)
      // returns the same Home with a fresh hub login and a new phone. The app
      // makes a new Home key with it, so every phone paired before goes dead
      // (docs/design/remote-setup-fix.md). `start_over` says whether the
      // person was asked: false refuses a Home that has a phone, true clears
      // the Home first. Apps before 3.12.1 send neither and get the old answer.
      const homeId = bound ? bound.id : crypto.randomBytes(8).toString('hex');
      if (!bound) {
        await createHomeOnBroker(homeId);
        db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(homeId, tokenHash, now());
      }
      const startOver = typeof body.start_over === 'boolean' ? body.start_over : null;
      const made = await withLock(homeId, async () => {
        const phones = phonesOf(homeId);
        if (startOver === true) {
          // The broker first: if it fails, the row stays and the hub's login is untouched.
          for (const username of phones) {
            await settle([{ command: 'deleteClient', username }]);
            db.prepare('delete from phones where username = ?').run(username);
          }
          // After every phone is gone, not before: a failed request leaves People on,
          // and a removed phone can no longer make a new service key.
          svc.dropHome(homeId); // People goes off on the hub with the old key
        } else if (startOver === false) {
          if (phones.length) return { error: 'home_in_use' };
        } else if (phones.length >= cfg.maxPhones) {
          // Limit first: a refusal leaves the hub's login as it was.
          return { error: 'phone limit reached' };
        }
        return { hub: await renewHub(homeId), phone: await newPhone(homeId) };
      });
      if (made.error) return send(res, 409, { error: made.error });
      if (!made.phone) return send(res, 409, { error: 'phone limit reached' });
      return send(res, 200, { homeId, hub: made.hub, phone: made.phone });
    }

    // A deleted Home answers 410 to everything, without a login: its phones are gone.
    if (parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && deleted(parts[2])) return send(res, 410, { error: 'deleted' });

    // What the app shows on the Remote and Chat screens.
    if (req.method === 'GET' && parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && parts.length === 3) {
      if (!(await phoneOf(req, parts[2]))) return send(res, 401, { error: 'not a phone of this home' });
      const home = homeRow(parts[2]);
      return send(res, 200, { kind: home.kind ?? null, expires_at: home.expires_at ?? null, ended: !entitled(home) });
    }

    // A founder Home becomes a purchase Home, with the owner's consent in the
    // app: same Home, phones and Chat links; switched back on if it was off.
    if (req.method === 'POST' && parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && parts[3] === 'upgrade' && parts.length === 4) {
      const homeId = parts[2];
      if (!(await phoneOf(req, homeId))) return send(res, 401, { error: 'not a phone of this home' });
      if (overLimit(`upgrade:${homeId}`, cfg.pairPerHour)) return send(res, 429, { error: 'too many attempts' });
      const body = await readJson(req);
      const token = body && typeof body.purchaseToken === 'string' ? body.purchaseToken : '';
      if (!token || token.length > 16384) return send(res, 400, { error: 'purchaseToken missing' });
      let key;
      try { key = await purchaseKey(body.store === 'apple' ? 'apple' : 'play', token); } catch { return send(res, 503, { error: 'Play did not answer' }); }
      if (!key) return send(res, 402, { error: 'no_purchase' });
      const tokenHash = sha(key);
      const outcome = await withLock(homeId, async () => {
        const home = homeRow(homeId);
        if (!home) return 'deleted';
        const bound = db.prepare('select id from homes where token_hash = ?').get(tokenHash);
        if (bound && bound.id !== homeId) return 'taken';
        if (!bound && home.kind !== 'founder') return 'not_founder';
        db.prepare('update homes set token_hash = ?, kind = null, expires_at = null where id = ?').run(tokenHash, homeId);
        await switchHome(homeId, true);
        return 'ok';
      });
      if (outcome === 'deleted') return send(res, 410, { error: 'deleted' });
      if (outcome === 'taken') return send(res, 409, { error: 'purchase_has_home' });
      if (outcome === 'not_founder') return send(res, 400, { error: 'not a founder home' });
      await tellChat('/v1/internal/home-changed', homeId);
      return send(res, 200, { kind: null });
    }

    // A paired phone renews the hub's login, to hand it to a hub that lost it
    // (remote turned off on the hub only, or the Engine reinstalled).
    if (req.method === 'POST' && parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && parts[3] === 'hub' && parts.length === 4) {
      const homeId = parts[2];
      const me = await phoneOf(req, homeId);
      if (!me) return send(res, 401, { error: 'not a phone of this home' });
      const hub = await withLock(homeId, async () => (!stillPhone(me, homeId) ? 'gone' : entitled(homeRow(homeId)) ? renewHub(homeId) : null));
      if (hub === 'gone') return send(res, 401, { error: 'not a phone of this home' });
      if (!hub) return send(res, 402, { error: 'pass_ended' });
      return send(res, 200, { hub });
    }

    if (parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && parts[3] === 'phones') {
      const homeId = parts[2];
      const me = await phoneOf(req, homeId);
      if (!me) return send(res, 401, { error: 'not a phone of this home' });
      if (req.method === 'GET' && parts.length === 4) {
        return send(res, 200, db.prepare('select username, created from phones where home = ?').all(homeId));
      }
      if (req.method === 'POST' && parts.length === 4) {
        const phone = await withLock(homeId, async () => (!stillPhone(me, homeId) ? 'gone' : entitled(homeRow(homeId)) ? (await newPhone(homeId)) || 'full' : null));
        if (phone === 'gone') return send(res, 401, { error: 'not a phone of this home' });
        if (!phone) return send(res, 402, { error: 'pass_ended' });
        return phone !== 'full' ? send(res, 200, { phone }) : send(res, 409, { error: 'phone limit reached' });
      }
      if (req.method === 'DELETE' && parts.length === 5) {
        const row = db.prepare('select username from phones where username = ? and home = ?').get(parts[4], homeId);
        if (!row) return send(res, 404, { error: 'no such phone' });
        await deleteClient(row.username);
        db.prepare('delete from phones where username = ?').run(row.username);
        return send(res, 200, { removed: row.username });
      }
    }
    // Chat: a phone of this Home with a Pro purchase that is still valid now
    // gets a ticket for the chat service. Play only in this beta. A founder
    // Home needs no purchase: its phone's login is enough, and after its pass
    // ends only tickets without link topics (to list and remove links).
    if (req.method === 'POST' && parts[0] === 'v1' && parts[1] === 'homes' && parts[2] && parts[3] === 'chat-ticket' && parts.length === 4) {
      const homeId = parts[2];
      if (!cfg.chatTicketSecret) return send(res, 503, { error: 'chat is off' });
      if (!(await phoneOf(req, homeId))) return send(res, 401, { error: 'not a phone of this home' });
      if (overLimit(`ticket:${homeId}`, cfg.ticketsPerHour)) return send(res, 429, { error: 'too many tickets' });
      const body = await readJson(req);
      const home = homeRow(homeId);
      const founder = !!home && home.kind === 'founder';
      // purchase_token as the app sends it; purchaseToken as /v1/homes takes it.
      const raw = body && (body.purchase_token ?? body.purchaseToken);
      const token = typeof raw === 'string' ? raw : '';
      if (!founder && (!token || token.length > 16384)) return send(res, 400, { error: 'purchase_token missing' });
      if (!body) return send(res, 400, { error: 'bad body' });
      // A link names the client and its two topics; a removal only the client; a listing nothing.
      const fields = { home_id: homeId, client_id: null, request_topic: null, answer_topic: null };
      if (body.client_id !== undefined) {
        if (typeof body.client_id !== 'string' || !/^[A-Za-z0-9_-]{1,40}$/.test(body.client_id)) return send(res, 400, { error: 'bad client_id' });
        fields.client_id = body.client_id;
      }
      if (body.request_topic !== undefined || body.answer_topic !== undefined) {
        const topic = new RegExp(`^homes/${homeId}/x/[0-9a-f]{24}$`);
        if (!fields.client_id || !topic.test(String(body.request_topic)) || !topic.test(String(body.answer_topic)) ||
            body.request_topic === body.answer_topic) {
          return send(res, 400, { error: 'client_id, request_topic and answer_topic must name one Chat client of this home' });
        }
        Object.assign(fields, { request_topic: body.request_topic, answer_topic: body.answer_topic });
      }
      if (founder) {
        if (fields.request_topic && !entitled(home)) return send(res, 402, { error: 'pass_ended' });
      } else {
        if (!home || home.token_hash !== sha(token)) return send(res, 402, { error: 'not the purchase of this home' });
        let valid;
        try { valid = await purchaseValid(token); } catch { return send(res, 503, { error: 'Play did not answer' }); }
        if (!valid) return send(res, 402, { error: 'no Pro purchase' });
      }
      const { ticket, payload } = signTicket(cfg.chatTicketSecret, fields);
      return send(res, 200, { ticket, ...fields, exp: payload.exp });
    }

    if (parts[0] === 'v1' && parts[1] === 'people' && (await signin.handle(req, res, { send, address: ip, phoneOf, entitled: (id) => entitled(homeRow(id)) })) !== false) return;
    if ((parts[0] === 'm' || (parts[0] === 'v1' && parts[1] === 'people')) && (await support.handle(req, res, { send, phoneOf, address: ip })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await people.handle(req, res, { send, phoneOf })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await svc.handle(req, res, { send, phoneOf })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await gates.handle(req, res, { send })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await invites.handle(req, res, { send, address: ip })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await press.handle(req, res, { send })) !== false) return;
    if (parts[0] === 'v1' && parts[1] === 'people' && (await notices.handle(req, res, { send })) !== false) return;
    if ((parts[0] === 'l' || (parts[0] === 'v1' && parts[1] === 'people')) && (await links.handle(req, res, { send, address: ip })) !== false) return;

    if (req.method === 'GET' && url.pathname === '/v1/health') return send(res, 200, { ok: true });
    return send(res, 404, { error: 'not found' });
  }

  /**
   * The internal port: only the chat service, from the Docker network, with
   * its secret. Anything that came through a proxy (Caddy adds forwarding
   * headers) is refused, in case this port is ever proxied by mistake.
   */
  async function handleInternal(req, res) {
    const url = new URL(req.url, 'http://x');
    const status = /^\/v1\/internal\/home\/([0-9a-f]{16})$/.exec(url.pathname);
    const route = req.method === 'POST' && url.pathname === '/v1/internal/chat-acl' ? 'acl' : req.method === 'GET' && status ? 'status' : null;
    if (!route) return send(res, 404, { error: 'not found' });
    if (req.headers['x-forwarded-for'] || req.headers['x-forwarded-host'] || req.headers.forwarded || req.headers['x-real-ip']) {
      return send(res, 403, { error: 'internal only' });
    }
    if (!cfg.chatAclSecret) return send(res, 503, { error: 'chat is off' });
    if (!sameSecret(req.headers['x-chat-acl-secret'], cfg.chatAclSecret)) return send(res, 401, { error: 'no' });

    // A Home's status for the chat service. An unknown Home is 404, never
    // "deleted": a lost or restored database must not unlink anyone.
    if (route === 'status') {
      const homeId = status[1];
      if (deleted(homeId)) return send(res, 410, { error: 'deleted' });
      const home = homeRow(homeId);
      if (!home) return send(res, 404, { error: 'unknown' });
      const ok = entitled(home);
      return send(res, 200, { entitled: ok, ended_at: ok ? null : home.expires_at ?? null });
    }

    const body = await readJson(req);
    const homeId = body && typeof body.home_id === 'string' && /^[0-9a-f]{16}$/.test(body.home_id) ? body.home_id : null;
    if (!homeId || !['add', 'remove'].includes(body.op)) return send(res, 400, { error: 'home_id and op (add or remove) needed' });
    const topic = new RegExp(`^homes/${homeId}/x/[0-9a-f]{24}$`);
    if (!topic.test(String(body.request_topic)) || !topic.test(String(body.answer_topic)) || body.request_topic === body.answer_topic) {
      return send(res, 400, { error: 'request_topic and answer_topic must be two of this home\'s chat topics' });
    }
    if (body.op === 'remove') {
      // Without the Home's lock (the chat service removes links after a deletion; a missing Home is fine).
      db.prepare('delete from chat_acls where home = ? and request_topic = ?').run(homeId, body.request_topic);
      await chatAcl('remove', body.request_topic, body.answer_topic);
      return send(res, 200, { ok: true, op: 'remove' });
    }
    if (!homeRow(homeId)) return send(res, 404, { error: 'no such home' });
    // Kept per Home, so switching off, on and deleting can take them back and give them again.
    const added = await withLock(homeId, async () => {
      if (!entitled(homeRow(homeId))) return false;
      await chatAcl('add', body.request_topic, body.answer_topic);
      db.prepare('insert or replace into chat_acls (home, request_topic, answer_topic) values (?, ?, ?)').run(homeId, body.request_topic, body.answer_topic);
      return true;
    });
    if (!added) return send(res, 402, { error: 'pass_ended' });
    return send(res, 200, { ok: true, op: 'add' });
  }

  // ---------- the owner's commands (cli.mjs) ----------
  const DAYS_MAX = 3650;
  /** A pass by its code or by a prefix of its hash (at least 6 hex), which must be unique. */
  function passOf(ref) {
    const text = String(ref || '');
    if (/^[0-9a-f]{6,64}$/.test(text)) {
      const rows = db.prepare("select * from passes where hash like ? || '%'").all(text);
      if (rows.length > 1) throw new Error('more than one pass starts with that; give more of it');
      if (rows.length) return rows[0];
    }
    const hash = cfg.passSecret && codeHash(cfg.passSecret, text);
    const row = hash && db.prepare('select * from passes where hash = ?').get(hash);
    if (!row) throw new Error('no such pass');
    return row;
  }
  const days = (n, fallback) => {
    if (n === undefined || n === null) return fallback;
    const d = Number(n);
    if (!Number.isInteger(d) || d < 0 || d > DAYS_MAX) throw new Error(`days: a whole number from 0 to ${DAYS_MAX}`);
    return d;
  };
  const view = (p) => ({
    hash: p.hash.slice(0, 12), created: p.created, redeem_by: p.redeem_by, days: p.days, redeemed_at: p.redeemed_at,
    expires_at: p.expires_at, revoked_at: p.revoked_at, home: p.home,
    state: p.revoked_at != null ? 'revoked' : p.home && deleted(p.home) ? 'deleted'
      : p.redeemed_at == null ? (now() > p.redeem_by ? 'deadline passed' : 'not used')
        : !homeRow(p.home) ? 'no home' : homeRow(p.home).kind !== 'founder' ? 'upgraded'
          : entitled(homeRow(p.home)) ? 'active' : homeRow(p.home).disabled_at ? 'ended, off' : 'ended',
  });
  /** Inserts a pass under a new code; the code is returned once and kept nowhere. */
  function insertPass(fields) {
    for (;;) {
      const code = newCode();
      const hash = codeHash(cfg.passSecret, code);
      if (db.prepare('select 1 from passes where hash = ?').get(hash)) continue;
      db.prepare('insert into passes (hash, created, redeem_by, days, expires_at, home) values (?, ?, ?, ?, ?, ?)')
        .run(hash, now(), fields.redeem_by, fields.days, fields.expires_at ?? null, fields.home ?? null);
      return { code, hash: hash.slice(0, 12) };
    }
  }
  const ops = {
    'passes new': ({ count = 1, days: d, redeem_by: by } = {}) => {
      if (!cfg.passSecret) throw new Error('PASS_SECRET_FILE is missing');
      const n = Number(count);
      if (!Number.isInteger(n) || n < 1 || n > 500) throw new Error('count: 1 to 500');
      const fields = { days: days(d, 90), redeem_by: by ?? now() + 60 * DAY };
      if (fields.days < 1) throw new Error('days: at least 1');
      return { codes: Array.from({ length: n }, () => insertPass(fields).code), ...fields };
    },
    'passes list': () => ({ passes: db.prepare('select * from passes order by created').all().map(view) }),
    // A lost founder's new code for the same Home (the old one stays used).
    'passes reissue': ({ home: homeId, redeem_by: by } = {}) => {
      if (!cfg.passSecret) throw new Error('PASS_SECRET_FILE is missing');
      const home = homeRow(String(homeId));
      if (!home) throw new Error(deleted(String(homeId)) ? 'that Home was deleted' : 'no such Home');
      if (home.kind === 'box') throw new Error('that Home is a gate with no hub: it has no pass');
      if (home.kind !== 'founder') throw new Error('that Home is on Pro now: its owner pairs with the purchase');
      if (!entitled(home)) throw new Error('that Home\'s pass has ended: extend it first');
      const last = db.prepare('select days from passes where home = ? order by created desc').get(home.id);
      const fields = { home: home.id, days: last ? last.days : 90, expires_at: home.expires_at, redeem_by: by ?? now() + 60 * DAY };
      return { ...insertPass(fields), ...fields };
    },
    // Ends a pass now: its Home (if the code was used) is switched off at once.
    'passes revoke': async ({ pass } = {}) => {
      const p = passOf(pass);
      const home = p.redeemed_at != null && p.home ? homeRow(p.home) : null;
      db.prepare('update passes set revoked_at = ? where hash = ?').run(p.revoked_at ?? now(), p.hash);
      if (home && home.kind === 'founder') {
        db.prepare('update homes set expires_at = min(expires_at, ?) where id = ?').run(now(), home.id);
        await withLock(home.id, () => switchHome(home.id, false));
        await tellChat('/v1/internal/home-changed', home.id);
      }
      return view(passOf(p.hash));
    },
    'passes unrevoke': async ({ pass } = {}) => {
      const p = passOf(pass);
      db.prepare('update passes set revoked_at = null where hash = ?').run(p.hash);
      const home = p.redeemed_at != null && p.home ? homeRow(p.home) : null;
      if (home && home.kind === 'founder') {
        db.prepare('update homes set expires_at = ? where id = ?').run(p.expires_at, home.id);
        await reenable(home.id);
      }
      return view(passOf(p.hash));
    },
    // A later deadline to enter the code, and/or a new length: N days from
    // the day the code was entered (0 ends a used pass now; the sweep then
    // switches its Home off). A Home in time again is switched back on.
    'passes extend': async ({ pass, redeem_by: by, days: d } = {}) => {
      const p = passOf(pass);
      if (p.home && deleted(p.home)) throw new Error('that Home was deleted');
      if (by != null) db.prepare('update passes set redeem_by = ? where hash = ?').run(by, p.hash);
      const n = days(d, null);
      if (n !== null) {
        if (p.expires_at == null) {
          db.prepare('update passes set days = ? where hash = ?').run(n, p.hash);
        } else {
          const expiresAt = p.expires_at - p.days * DAY + n * DAY;
          db.prepare('update passes set days = ?, expires_at = ? where home = ? and expires_at is not null').run(n, expiresAt, p.home);
          if (p.revoked_at == null) db.prepare("update homes set expires_at = ? where id = ? and kind = 'founder'").run(expiresAt, p.home);
        }
      }
      if (p.home && homeRow(p.home)) await reenable(p.home);
      return view(passOf(p.hash));
    },
    'passes sweep': () => sweep(),
    // Any Home, a purchase Home too (a deletion request by email).
    'homes delete': async ({ home: homeId } = {}) => {
      const id = String(homeId || '');
      if (!/^[0-9a-f]{16}$/.test(id)) throw new Error('a Home ID is 16 hex characters');
      if (deleted(id)) return { home: id, outcome: 'already deleted' };
      const outcome = await deleteHome(id);
      if (outcome === 'missing') throw new Error('no such Home');
      return { home: id, outcome };
    },
    // Installed Homes (presence.mjs): the Homes the installer set up, whose hub going offline is alerted.
    // Under the Home's lock, as deleteHome is, so the two can't leave a row for a deleted Home.
    'homes install': ({ home: homeId } = {}) => {
      const id = String(homeId || '');
      if (!/^[0-9a-f]{16}$/.test(id)) throw new Error('a Home ID is 16 hex characters');
      return withLock(id, async () => {
        const home = homeRow(id);
        if (!home) throw new Error(deleted(id) ? 'that Home was deleted' : 'no such Home');
        if (home.kind === 'box') throw new Error('that Home is a gate with no hub: there is no hub to watch');
        return { home: id, outcome: (await presence.install(id)) ? 'installed' : 'already installed' };
      });
    },
    'homes uninstall': ({ home: homeId } = {}) => {
      const id = String(homeId || '');
      if (!/^[0-9a-f]{16}$/.test(id)) throw new Error('a Home ID is 16 hex characters');
      return withLock(id, async () => ({ home: id, outcome: presence.dropHome(id) ? 'uninstalled' : 'not installed' }));
    },
    // The installed Homes as presence.mjs keeps them, and the boxes beside them (boxhomes.mjs).
    'homes status': () => {
      const s = presence.status();
      return { ...s, homes: [...s.homes, ...boxHomes.commands.status()] };
    },
    // A gate with no hub, and its Home with its owner (boxhomes.mjs). The box's password is in the answer only.
    'boxes add': (args) => boxHomes.add(args),
    'boxes list': () => boxHomes.commands.list(),
    'boxes show': (args) => boxHomes.commands.show(args),
    'boxes button': (args) => boxHomes.commands.button(args),
    // Under the Home's lock, as homes delete is, so a deletion can't leave a login made again.
    'boxes renew': (args) => withLock(String(args?.home ?? ''), () => boxHomes.commands.renew(args)),
    'boxes alerts': () => boxHomes.commands.alerts(),
    'boxes seen': (args) => boxHomes.commands.seen(args),
    // The private deep check (health.mjs): {ok, db, mqtt: {client: connected}, people_key}.
    'health check': () => {
      let answers = false;
      try {
        db.prepare('select 1 from homes limit 1').get();
        answers = true;
      } catch (e) {
        log(`verifier: health check: database: ${e.message}`);
      }
      const mqttClients = clientWatch.report();
      const key = !!cfg.peopleKey;
      return { ok: answers && key && Object.values(mqttClients).every(Boolean), db: answers, mqtt: mqttClients, people_key: key };
    },
    // ZigGate people: the installer's commands (support.mjs).
    ...support.ops,
  };

  /**
   * One command as cli.mjs sends it, {op, args, by}: [status, {ok, result} |
   * {error}]. Every command is a support audit row (support.mjs): [by] who ran
   * it on the host, as cli.mjs read it. Except `homes status`, `health check` and
   * `boxes alerts`: they only read, and the monitor runs them every five minutes
   * (288 rows a day each would bury the rest).
   */
  async function command(body) {
    const op = body && ops[body.op];
    if (!op) return [404, { error: 'no such command' }];
    const by = typeof body.by === 'string' && body.by ? body.by.slice(0, 64) : 'unknown';
    const args = body.args && typeof body.args === 'object' ? body.args : {};
    const audited = !['homes status', 'health check', 'boxes alerts'].includes(body.op);
    let result;
    try {
      result = await op({ ...args, by });
    } catch (e) {
      const error = String(e.message || e).slice(0, 200);
      if (audited) try { support.audit(by, body.op, args, `error: ${error}`); } catch (a) { log(`verifier: audit row not written (${a.message})`); }
      return [400, { error }];
    }
    // Ran: its answer stands even if the audit row can't be written (logged). A move's row names it.
    const ok = /^people (move-owner|owner-phone)$/.test(body.op) && typeof result?.id === 'string' ? `ok: move ${result.id}` : 'ok';
    if (audited) try { support.audit(by, body.op, args, ok); } catch (e) { log(`verifier: audit row not written (${e.message})`); }
    return [200, { ok: true, result }];
  }
  /** cli.mjs asks over a Unix socket inside the container. */
  const adminServer = http.createServer(async (req, res) => {
    const body = await readJson(req);
    if (req.method !== 'POST') return send(res, 404, { error: 'no such command' });
    send(res, ...(await command(body)));
  });

  // A handler that threw after answering (or starting to) can't answer again: the connection ends.
  const answerFailure = (res, status) => (e) => {
    if (res.headersSent) return res.destroy();
    send(res, status, { error: String(e.message || e).slice(0, 120) });
  };
  const server = http.createServer((req, res) => { handle(req, res).catch(answerFailure(res, 500)); });
  const internal = http.createServer((req, res) => { handleInternal(req, res).catch(answerFailure(res, 502)); });
  let sweepTimer = null;

  return {
    cfg,
    /** The owner's commands, as cli.mjs runs them; and what tests drive directly. */
    ops,
    /** One command as the admin socket takes it, audited: [status, answer]. */
    command,
    sweep,
    deleteHome,
    withLock,
    entitled: (homeId) => entitled(homeRow(homeId)),
    db,
    people,
    /** Sign-in (signin.mjs's), for tests that add an onSignedIn callback. */
    signin,
    svc,
    presence,
    boxLink,
    press,
    links,
    support,
    notices,
    /** The public routes, for tests that serve them without a broker. */
    handle,
    async start() {
      clientWatch.start();
      // A new clientId each start: a fixed one could be taken over by any login connecting with it.
      admin = mqtt.connect(cfg.mqttUrl, { username: cfg.adminUser, password: cfg.adminPassword, clientId: `zigdash-verifier-${crypto.randomBytes(8).toString('hex')}`, protocolVersion: 5 });
      admin.on('error', (e) => console.error('verifier mqtt:', e.message));
      admin.on('connect', () => clientWatch.set('admin', true));
      admin.on('close', () => clientWatch.set('admin', false));
      await new Promise((resolve, reject) => {
        admin.once('connect', resolve);
        setTimeout(() => reject(new Error('could not reach the broker')), 10000);
      });
      await admin.subscribeAsync('$CONTROL/dynamic-security/v1/response');
      admin.on('message', onControlResponse);
      await new Promise((r) => server.listen(cfg.port, r));
      if (cfg.internalPort >= 0 && !Number.isNaN(cfg.internalPort)) await new Promise((r) => internal.listen(cfg.internalPort, r));
      if (cfg.adminSocket) {
        fs.rmSync(cfg.adminSocket, { force: true });
        await new Promise((r) => adminServer.listen(cfg.adminSocket, r));
        fs.chmodSync(cfg.adminSocket, 0o600);
      }
      // In the background: retried until the broker takes it, never holding up the routes.
      // A box's Home has no role home-<id> to fix.
      svc.start(db.prepare("select id from homes where kind is not 'box'").all().map((h) => h.id));
      presence.start();
      boxHomes.endLost();
      boxLink.start();
      // The first sweep once serving (a deletion's clearing can take minutes).
      await sweep().catch((e) => log(`verifier: sweep: ${e.message}`));
      if (cfg.sweepMs > 0) {
        sweepTimer = setInterval(() => sweep().catch((e) => log(`verifier: sweep: ${e.message}`)), cfg.sweepMs);
        sweepTimer.unref();
      }
      return server.address().port;
    },
    /** The internal route's port (INTERNAL_PORT, or the one picked for 0). */
    internalPort: () => internal.address() && internal.address().port,
    async stop() {
      clearInterval(sweepTimer);
      svc.stop();
      presence.stop();
      boxLink.stop();
      await sweeping?.catch(() => {});
      for (const s of [adminServer, internal, server]) if (s.listening) await new Promise((r) => s.close(r));
      admin && admin.end(true);
      db.close();
    },
  };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const v = createVerifier();
  v.start().then((port) => console.log(`zigdash verifier on :${port}, internal :${v.internalPort()}, verify=${v.cfg.verify}, chat=${v.cfg.chatTicketSecret && v.cfg.chatAclSecret ? 'on' : 'off'}, passes=${v.cfg.passSecret ? 'on' : 'off'}`))
    .catch((e) => { console.error(`verifier: start: ${e.message}`); process.exit(1); });
}
