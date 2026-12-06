// ZigGate people: notices to people's phones (P12), by Web Push (webpush.mjs)
// to the subscription each phone registers. Android only for now; an iPhone
// shows them in the app.
//
// Routes (server.mjs mounts them under /v1/people/):
//   GET    /v1/people/push/key  -> {publicKey}: the VAPID key to subscribe with; 503 push is off
//   POST   /v1/people/push      signed (people.mjs; a pending phone too), {endpoint, p256dh, auth}
//                               -> {registered:true}: the phone's one subscription, replacing any
//                               earlier; 400 endpoint (not https on a known push service) | keys
//   DELETE /v1/people/push      signed (a pending phone too) -> {deleted: true|false}
// Revoking a phone or its person, or deleting the person, deletes the phone's subscription.
//
// The known push services: Google's (fcm.googleapis.com: the app is its own
// UnifiedPush distributor on it, lib/alerts/alert_push.dart with
// embedded-fcm-distributor in android/app/build.gradle.kts, and accepts no
// other) and Mozilla's (updates.push.services.mozilla.com). Only https on the
// default port, so the verifier can't be made to POST anywhere else.
//
// Notices, each {v:1, kind, home, at, ...} (at: ms), never a gate's state or a
// phone number:
//   phone_waiting    {name, model}  to the Home's owner's phones approved for it: a person's new
//                                   phone (signed in for the first time, or accepting an invite)
//                                   waits for approval there (name: the owner's for them)
//   invite_accepted  {name}         to the inviting owner's phones approved for the Home
//   link_used        {label, gate, result}  to the link's creator's phones approved for its Home,
//                                   while they own it; result ok, unconfirmed or refused; at most
//                                   one a minute per link (kept in memory: a restart forgets it)
//   move_pending     {move, effective}  to the current owner's phones approved for the Home, and the
//                                   new owner's phones, pending ones too (move owner: an owner move),
//                                   or the new phone (move phone: an owner-phone move), once the
//                                   move's warning went. The move's kind is `move`, as `kind` is the notice's own.
// At most 30 sends a day per receiving phone, failed ones too (more dropped, logged). A 404 or 410
// from the push service deletes that subscription (not one registered since).
// Without a usable PEOPLE_VAPID_FILE nothing is sent (logged once).

import { cleanModel, readBody } from './people.mjs';
import { createVapid, sendPush, uaPublicKey, authSecret } from './webpush.mjs';

const DAY = 86400000;
export const PUSH_HOSTS = ['fcm.googleapis.com', 'updates.push.services.mozilla.com'];
export const NOTICES_PER_DAY = 30;  // per receiving phone
export const LINK_GAP_MS = 60000;   // one link_used per link this often

/** [endpoint] when it is https on a known push service (default port, no login), else null. */
export function pushEndpoint(endpoint) {
  if (typeof endpoint !== 'string' || endpoint.length > 1024) return null;
  let url;
  try { url = new URL(endpoint); } catch { return null; }
  if (url.protocol !== 'https:' || url.port !== '' || url.username || url.password || !PUSH_HOSTS.includes(url.hostname)) return null;
  return url.href;
}

/** What a link's press came to, as its creator is told: never why the Engine refused (it may be the gate's state). */
const pressResult = (why) => (why === 'ok' ? 'ok' : why === 'not_pressed' ? 'unconfirmed' : 'refused');

/**
 * The notices on [db] for [people] (createPeople's). [vapid] is readVapid's
 * key pair or null (nothing is sent); [fetch] reaches the push services.
 */
export function createNotices(db, people, { vapid = null, fetch = globalThis.fetch, now = Date.now, log = console.error } = {}) {
  db.exec(`
    create table if not exists people_push (phone text primary key, endpoint text, p256dh text, auth text, created integer);
    create table if not exists people_push_sent (phone text, at integer);
    create index if not exists people_push_sent_phone on people_push_sent (phone, at);
    create index if not exists people_push_sent_at on people_push_sent (at);
  `);
  const signer = vapid ? createVapid(vapid, { now }) : null;
  const inFlight = new Set();
  const linkAt = new Map(); // link id -> when its last link_used went
  let offLogged = false;

  // A revoked or deleted phone is told nothing more; nor is one signed out (it registers again after its next sign-in).
  const dropPhone = (phoneId) => {
    db.prepare('delete from people_push where phone = ?').run(phoneId);
    db.prepare('delete from people_push_sent where phone = ?').run(phoneId);
  };
  people.onPhoneGone(dropPhone);
  people.onSignOut(dropPhone);

  const ownerOf = (home) => db.prepare("select person from people_homes where home = ? and role = 'owner'").get(home)?.person ?? null;
  /** The person's phones, not revoked, that act in [home]. */
  const approvedPhones = (person, home) => (person ? people.phonesOf(person) : [])
    .filter((p) => p.revoked_at == null && people.phoneIn(p, home) === 'approved').map((p) => p.id);

  /** Sends [payload] to each of [phones] signed in now (a live session) with a subscription, within its 30 a day. */
  function deliver(phones, kind, home, fields) {
    const subs = [...new Set(phones)].filter((id) => people.signedIn(id)).map((id) => db.prepare('select * from people_push where phone = ?').get(id)).filter(Boolean);
    if (!subs.length) return;
    if (!signer) {
      if (!offLogged) log('verifier: push is off (no usable PEOPLE_VAPID_FILE); no push notices are sent');
      offLogged = true;
      return;
    }
    const t = now();
    db.prepare('delete from people_push_sent where at <= ?').run(t - DAY);
    const payload = { v: 1, kind, home, at: t, ...fields };
    for (const sub of subs) {
      if (db.prepare('select count(*) as n from people_push_sent where phone = ? and at > ?').get(sub.phone, t - DAY).n >= NOTICES_PER_DAY) {
        log(`verifier: a ${kind} notice dropped: phone ${sub.phone} had ${NOTICES_PER_DAY} today`);
        continue;
      }
      db.prepare('insert into people_push_sent (phone, at) values (?, ?)').run(sub.phone, t);
      const sending = sendPush(sub, payload, signer, { fetch }).then((status) => {
        // Gone: that subscription (not one registered since, even on the same endpoint) is deleted.
        if (status === 404 || status === 410) {
          db.prepare('delete from people_push where phone = ? and endpoint = ? and p256dh = ? and auth = ?')
            .run(sub.phone, sub.endpoint, sub.p256dh, sub.auth);
        } else if (status < 200 || status > 299) log(`verifier: the push service answered ${status} to a ${kind} notice`);
      }).catch((e) => log(`verifier: a ${kind} notice not sent (${e.message})`))
        .finally(() => inFlight.delete(sending));
      inFlight.add(sending);
    }
  }

  return {
    /** A person's phone [phoneId] waits for approval in [home]: its owner's phones are told. */
    phoneWaiting(phoneId, home) {
      const phone = people.phone(phoneId);
      if (!phone) return;
      const name = people.membership(phone.person, home)?.name ?? null;
      deliver(approvedPhones(ownerOf(home), home).filter((id) => id !== phoneId), 'phone_waiting', home, { name, model: cleanModel(phone.model) || null });
    },
    /** The invite [owner] (null: from before invites kept it, so the owner's) sent to [home] was accepted. */
    inviteAccepted(owner, home, name) {
      const to = owner ?? ownerOf(home);
      if (!to || people.membership(to, home)?.role !== 'owner') return;
      deliver(approvedPhones(to, home), 'invite_accepted', home, { name });
    },
    /** A press of [link] (its row) came to [why]; [gate] its name. */
    linkUsed(link, gate, why) {
      if (!link.creator || people.membership(link.creator, link.home)?.role !== 'owner') return;
      const t = now();
      const last = linkAt.get(link.id);
      if (last != null && t - last < LINK_GAP_MS) return;
      if (linkAt.size >= 1000) for (const [id, at] of linkAt) if (t - at >= LINK_GAP_MS) linkAt.delete(id);
      linkAt.set(link.id, t);
      deliver(approvedPhones(link.creator, link.home), 'link_used', link.home, { label: link.label, gate, result: pressResult(why) });
    },
    /**
     * A move of [kind] ('owner' or 'phone') for [home] from [owner] is pending
     * until [effective]: to [toPerson] (an owner move's, if they have an
     * account) or [phone] (an owner-phone move's).
     */
    movePending({ home, kind, owner, toPerson = null, phone = null, effective }) {
      const to = approvedPhones(owner, home);
      if (kind === 'owner' && toPerson) to.push(...people.phonesOf(toPerson).filter((p) => p.revoked_at == null).map((p) => p.id));
      if (kind === 'phone' && phone && people.phone(phone)?.revoked_at == null) to.push(phone);
      deliver(to, 'move_pending', home, { move: kind, effective });
    },
    /** The notices still on their way (tests). */
    idle: () => Promise.all([...inFlight]),
    /** The phone's subscription row, or null (tests). */
    subscription: (phoneId) => db.prepare('select * from people_push where phone = ?').get(phoneId) ?? null,

    /** The /v1/people/push routes. [send] is server.mjs's. False when not one of them. */
    async handle(req, res, { send }) {
      const path = new URL(req.url, 'http://x').pathname;
      if (req.method === 'GET' && path === '/v1/people/push/key') {
        return signer ? send(res, 200, { publicKey: signer.publicKey }) : send(res, 503, { error: 'push is off' });
      }
      if (path !== '/v1/people/push' || (req.method !== 'POST' && req.method !== 'DELETE')) return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body }, { pending: true });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });
      if (req.method === 'DELETE') {
        return send(res, 200, { deleted: db.prepare('delete from people_push where phone = ?').run(signed.phone.id).changes === 1 });
      }
      let json;
      try { json = JSON.parse(body.toString() || '{}'); } catch { json = null; }
      if (!json || typeof json !== 'object') return send(res, 400, { error: 'bad body' });
      const endpoint = pushEndpoint(json.endpoint);
      if (!endpoint) return send(res, 400, { error: 'endpoint' });
      if (!uaPublicKey(json.p256dh) || !authSecret(json.auth)) return send(res, 400, { error: 'keys' });
      db.prepare('insert or replace into people_push (phone, endpoint, p256dh, auth, created) values (?, ?, ?, ?, ?)')
        .run(signed.phone.id, endpoint, json.p256dh, json.auth, now());
      return send(res, 200, { registered: true });
    },
  };
}
