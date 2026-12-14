// Installed Homes: whether the hub of a Home the installer set up is connected
// to the relay (docs/design/installer-support.md, 4.2). Only for those Homes.
//
// Every hub keeps a plain retained message on homes/<id>/hub: `online`, or
// `offline` (its MQTT will); an empty one when Remote control is turned off.
// This module has its own broker login and dynamic-security role
// (zigdash-presence): it may subscribe to homes/+/hub and receive it, nothing
// else; it can publish nowhere. Not tied to PEOPLE_KEY_FILE.
//
// The broker cannot filter by a list, so every Home's presence reaches this
// process. A message for a Home that is not installed is dropped at the first
// line of onMessage: nothing stored, nothing logged.
//
// Table installed_homes (home, since, state, changed_at): one row per
// installed Home; state is 'online', 'offline' or NULL (unknown), changed_at
// when the state last changed (NULL when unknown). No history.
//
// Start never blocks the verifier: the login and the connection are retried
// with backoff until the broker takes them (as svc.mjs does); afterwards the
// client reconnects by itself.

import crypto from 'node:crypto';
import mqtt from 'mqtt';

export const PRESENCE_ROLE = 'zigdash-presence';
export const SWEEP_MS = 60000; // after a subscription: Homes not seen by then are unknown
const ASK_MS = 5000; // an install's wait for the broker's acknowledgements
const CONNECT_MS = 10000;
const RETRY_FIRST_MS = 1000; // the wait between start attempts, doubling
const RETRY_MAX_MS = 60000;
const PAYLOAD_MAX_BYTES = 16;
const TOPIC = 'homes/+/hub';
const TOPIC_RE = /^homes\/([0-9a-f]{16})\/hub$/;

// Written out in full: dynamic security lets a client receive anything by default.
export const PRESENCE_ACLS = [
  { acltype: 'subscribePattern', topic: TOPIC, priority: 0, allow: true },
  { acltype: 'publishClientReceive', topic: TOPIC, priority: 0, allow: true },
  { acltype: 'publishClientReceive', topic: '#', priority: -1, allow: false },
  { acltype: 'publishClientSend', topic: '#', priority: -1, allow: false },
  { acltype: 'unsubscribePattern', topic: TOPIC, priority: 0, allow: true },
];

/**
 * Presence of installed Homes on [db]. [control] and [settle] are server.mjs's
 * dynamic-security calls; [mqttUrl] the broker; [sweepMs] the wait after a
 * subscription before unseen Homes become unknown; [askMs] how long an install
 * waits for the broker; [onLink] told when the client is connected and subscribed
 * (true) or loses its connection (false).
 */
export function createPresence(db, { mqttUrl, control, settle, log = console.error, now = Date.now, sweepMs = SWEEP_MS, askMs = ASK_MS, onLink = () => {} } = {}) {
  db.exec('create table if not exists installed_homes (home text primary key, since integer, state text, changed_at integer)');
  const load = () => new Set(db.prepare('select home from installed_homes').all().map((r) => r.home));
  const unknown = (home) => db.prepare('update installed_homes set state = null, changed_at = null where home = ?').run(home);

  let installed = load(); // the installed Homes, in memory: what every message is checked against
  let client = null;
  let current = null; // the newest connection made; older ones' events are ignored
  let trying = null; // the client of a start attempt not yet connected
  const retryTimers = new Set();
  let stopped = true;
  let ready = null;
  const endWaiting = new Set(); // settles start's retried step when stopped first
  // Set together when the homes/+/hub subscription is acknowledged, cleared together when the connection closes.
  let connected = false;
  let connectedSince = null;
  const seen = new Set(); // Homes with a message on this connection
  let swept = false; // this connection's sweep ran
  let sweepTimer = null;

  /** Installed Homes without a message on this connection: their stored state can no longer be trusted. */
  function sweep() {
    clearTimeout(sweepTimer);
    sweepTimer = null;
    for (const home of installed) if (!seen.has(home)) unknown(home);
    swept = true; // last: a write that threw (a busy database) leaves the sweep to be tried again
  }

  function onMessage(topic, payload) {
    const home = TOPIC_RE.exec(topic)?.[1];
    if (!home || !installed.has(home)) return; // not an installed Home: this is all that happens
    if (stopped || payload.length > PAYLOAD_MAX_BYTES) return;
    const text = payload.toString();
    if (text === '') unknown(home); // Remote control was turned off: no time is kept for a Home that left
    else if (text === 'online' || text === 'offline') {
      // Only a change moves changed_at: a retained message delivered again after a reconnect leaves it.
      db.prepare('update installed_homes set state = ?, changed_at = ? where home = ? and state is not ?').run(text, now(), home, text);
    } else return;
    seen.add(home);
  }

  function onConnect(c) {
    if (c !== current || stopped) return;
    // Before the subscribe: the broker may send a retained message ahead of its acknowledgement.
    seen.clear();
    c.subscribe(TOPIC, { qos: 1 }, (e, granted) => {
      if (c !== current || stopped || !c.connected || connected) return;
      const refused = e?.message || (granted?.some((g) => g.qos >= 128) ? 'refused' : null);
      if (refused) return log(`verifier presence: subscribe: ${refused}`);
      connected = true;
      connectedSince = now();
      onLink(true);
      swept = false;
      sweepTimer = setTimeout(() => {
        if (c !== current || stopped || !connected) return;
        // A throw in a timer would end the whole verifier.
        try { sweep(); } catch (e) { log(`verifier presence: sweep: ${e.message}`); }
      }, sweepMs);
      sweepTimer.unref();
    });
  }

  function onClose(c) {
    if (c !== current) return;
    connected = false;
    connectedSince = null;
    onLink(false);
    clearTimeout(sweepTimer);
    sweepTimer = null;
  }

  /** [promise], or a rejection after [ms]. */
  const within = (promise, ms) => new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('the broker did not answer')), Math.max(1, ms));
    timer.unref();
    promise.then((v) => { clearTimeout(timer); resolve(v); }, (e) => { clearTimeout(timer); reject(e); });
  });

  /**
   * The retained message of one Home, asked for now: the homes/+/hub subscription
   * does not replay it. A subscription to the Home's own topic, taken off as soon
   * as it is acknowledged, without waiting for a message: the broker sends the
   * retained one (if any) between the two acknowledgements, and a Home with none
   * must not leave a second subscription behind. Skipped while disconnected: the
   * next connection's subscription covers it.
   */
  async function ask(home) {
    const c = client;
    if (!c || c !== current || !connected) return;
    const topic = `homes/${home}/hub`;
    const until = Date.now() + askMs; // one allowance for both steps
    try {
      await within(c.subscribeAsync(topic, { qos: 1 }), until - Date.now());
    } catch (e) {
      log(`verifier presence: an installed Home's state not asked for (${e.message})`);
    }
    // In any case, also after a late or missing acknowledgement. A closed connection took the subscription with it.
    if (c !== current || !c.connected) return;
    await within(c.unsubscribeAsync(topic), until - Date.now()).catch((e) => log(`verifier presence: unsubscribe: ${e.message}`));
  }

  /** Throws once stop has run, so a start attempt sends nothing more. */
  const alive = () => { if (stopped) throw new Error('stopped'); };

  /** [step] until it works, waiting RETRY_FIRST_MS, then twice as long each time up to RETRY_MAX_MS; settles on stop too. */
  function retried(name, step) {
    return new Promise((resolve) => {
      endWaiting.add(resolve);
      const done = () => { endWaiting.delete(resolve); resolve(); };
      const attempt = (wait) => step().then(done, (e) => {
        if (stopped) return done();
        log(`verifier presence: ${name}: ${e.message}; again in ${wait / 1000} s`);
        const timer = setTimeout(() => { retryTimers.delete(timer); attempt(Math.min(wait * 2, RETRY_MAX_MS)); }, wait);
        timer.unref();
        retryTimers.add(timer);
      });
      attempt(RETRY_FIRST_MS);
    });
  }

  /** One start attempt: the role and login (a new password), then the client, connected. */
  async function join() {
    await settle([{ command: 'createRole', rolename: PRESENCE_ROLE }]);
    alive();
    await settle(PRESENCE_ACLS.map((a) => ({ command: 'addRoleACL', rolename: PRESENCE_ROLE, ...a })));
    alive();
    const password = crypto.randomBytes(24).toString('base64url');
    const [made] = await control([{ command: 'createClient', username: PRESENCE_ROLE, password, roles: [{ rolename: PRESENCE_ROLE }] }]);
    if (made?.error) {
      // There from an earlier start: a new password, enabled, and the role in case it was taken off.
      if (!/already exists/i.test(made.error)) throw new Error(made.error);
      alive();
      await settle([{ command: 'setClientPassword', username: PRESENCE_ROLE, password }, { command: 'enableClient', username: PRESENCE_ROLE }]);
      alive();
      const [r] = await control([{ command: 'getClient', username: PRESENCE_ROLE }]);
      alive();
      if (!r?.data?.client?.roles?.some((x) => x.rolename === PRESENCE_ROLE)) await settle([{ command: 'addClientRole', username: PRESENCE_ROLE, rolename: PRESENCE_ROLE }]);
    }
    alive();
    // A clean session and no automatic resubscribe: the one standing subscription is made on
    // every connect below, and an install's short one must never come back after a reconnect.
    const c = mqtt.connect(mqttUrl, {
      username: PRESENCE_ROLE, password, clientId: `zigdash-presence-${crypto.randomBytes(8).toString('hex')}`,
      protocolVersion: 5, clean: true, resubscribe: false,
    });
    trying = current = c;
    c.on('error', (e) => log('verifier presence mqtt:', e.message));
    c.on('connect', () => onConnect(c));
    c.on('close', () => onClose(c));
    c.on('message', (topic, payload) => {
      if (c !== current) return;
      try { onMessage(topic, payload); } catch (e) { log('verifier presence:', e.message); }
    });
    // The first connect, or the attempt fails (refused, dropped, ended by stop, or too slow) and the client is ended.
    await new Promise((resolve, reject) => {
      const off = () => { clearTimeout(timer); c.off('connect', ok); for (const e of ['error', 'close', 'end']) c.off(e, fail); };
      const fail = (why) => { off(); reject(new Error(`client: ${why?.message || 'connection closed'}`)); };
      const ok = () => { off(); resolve(); };
      const timer = setTimeout(() => fail(new Error('could not reach the broker')), CONNECT_MS);
      timer.unref();
      c.once('connect', ok);
      for (const e of ['error', 'close', 'end']) c.once(e, fail);
    }).catch((e) => { onClose(c); c.end(true); throw e; }).finally(() => { trying = null; });
    if (stopped) return c.end(true);
    client = c;
  }

  const presence = {
    isInstalled: (home) => installed.has(home),
    /**
     * [home] as an installed Home, its state unknown, then its retained message asked
     * for. False, and nothing changed, when it is installed already. The caller holds
     * the Home's lock and has checked that the Home exists.
     */
    async install(home) {
      if (db.prepare('insert or ignore into installed_homes (home, since, state, changed_at) values (?, ?, null, null)').run(home, now()).changes !== 1) {
        installed.add(home);
        return false;
      }
      installed.add(home);
      await ask(home);
      return true;
    },
    /** [home] no longer installed (uninstall, or the Home deleted): its row gone. True when it was. */
    dropHome(home) {
      installed.delete(home);
      seen.delete(home);
      return db.prepare('delete from installed_homes where home = ?').run(home).changes === 1;
    },
    /** The installed Homes read again from the table (a caller's transaction with dropHome in it was rolled back). */
    reload() { installed = load(); },
    /**
     * {connected, connected_since, now, homes: [{home, state, changed_at}]}, times in
     * epoch ms; state null = unknown. Runs the sweep itself when it is due and the timer
     * has not fired yet, so no caller sees a row the sweep would have cleared.
     */
    status() {
      const at = now();
      // Not guarded: if the sweep cannot write, the caller gets the error, not rows the sweep would have cleared.
      if (connected && !swept && at - connectedSince >= sweepMs) sweep();
      return {
        connected, connected_since: connectedSince, now: at,
        homes: db.prepare('select home, state, changed_at from installed_homes order by home').all().map((r) => ({ home: r.home, state: r.state, changed_at: r.changed_at })),
      };
    },
    /** At verifier start, without blocking it: the role, the login and the client, retried with backoff until they work. */
    start() {
      stopped = false;
      ready = retried('login', join);
    },
    /** Once start's client is up (its subscription may still be on its way), or stop ran. */
    ready: () => ready,
    stop() {
      stopped = true;
      for (const timer of retryTimers) clearTimeout(timer);
      retryTimers.clear();
      for (const end of [...endWaiting]) end();
      clearTimeout(sweepTimer);
      sweepTimer = null;
      connected = false;
      connectedSince = null;
      trying?.end(true);
      client?.end(true);
      trying = client = current = null;
    },
  };
  return presence;
}
