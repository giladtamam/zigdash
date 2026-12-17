// The way between the gates with no hub (box.mjs) and the broker. One login of our own (zigdash-box), which reaches every box's
// topics and nothing else; and for each box a login and a role of its own (box-<id>), which reach only that box's topics:
//
//   zg/<id>/up/{pass,done,alive}   from the box: never kept by the broker, QoS 0. These three and no other: a login that was stolen
//                                  could otherwise leave any number of kept messages there, in the memory that all hubs share
//   zg/<id>/online                 "true", or "false" by its will: the one message that is kept
//   zg/<id>/down/{ask,press,ok}    to the box: never kept, QoS 0, and never put in a queue here while our line is down, so that
//                                  no press goes out later than it was asked for
//
// Start never blocks and never throws: the login and the connection are tried again and again until the broker takes them.

import crypto from 'node:crypto';
import mqtt from 'mqtt';
import { createBoxes } from './box.mjs';

export const BOX_ROLE = 'zigdash-box';
const CONNECT_MS = 10000, RETRY_FIRST_MS = 1000, RETRY_MAX_MS = 60000, TICK_MS = 30000, DROP_EVERY_MS = 3600000;

const may = (topic, ...types) => types.map((acltype) => ({ acltype, topic, priority: 1, allow: true }));
const READ = ['subscribePattern', 'publishClientReceive', 'unsubscribePattern'];
// Written out: the broker lets a client receive anything by default.
const ELSE = ['publishClientSend', 'publishClientReceive', 'subscribePattern'].map((acltype) => ({ acltype, topic: '#', priority: 0, allow: false }));
/** What our own login may. It also writes `online`: an empty one takes a dropped box's away. */
export const BOX_ACLS = [...may('zg/+/up/#', ...READ), ...may('zg/+/online', ...READ, 'publishClientSend'), ...may('zg/+/down/#', 'publishClientSend'), ...ELSE];
/** What the box [id] may. */
export const boxAcls = (id) => [...['up/pass', 'up/done', 'up/alive', 'online'].flatMap((x) => may(`zg/${id}/${x}`, 'publishClientSend')), ...may(`zg/${id}/down/#`, ...READ), ...ELSE];

/**
 * The boxes on [db], and their broker at [mqttUrl]. [control] and [settle] are server.mjs's dynamic-security calls: the answers to some
 * commands, and commands for which "already exists" and "not found" mean done. [before](what) is told of each message right before it
 * goes out (the trial freezes the link there). [onLine](up) is told when our line to the broker comes up or goes down. The rest goes
 * to createBoxes.
 */
export function createBoxLink(db, { mqttUrl, control, settle, log = console.error, retryMs = RETRY_FIRST_MS, before = () => {}, onLine = () => {}, ...rest }) {
  let client = null, up = false, stopped = true, timer = null, ticking = null, droppedAt = 0;
  const boxes = createBoxes(db, {
    ...rest, log,
    send(id, what, body) {
      if (!up) return false;
      before(what);
      client.publish(`zg/${id}/down/${what}`, JSON.stringify(body), { qos: 0 });
      return true;
    },
  });
  const line = (now) => { if (up !== now) { up = now; boxes.line(now); onLine(now); } };
  const secret = () => crypto.randomBytes(24).toString('base64url');

  /** A login with a role of its own, made or made right again. Returns its password, a new one each time. */
  async function login(name, acls) {
    const password = secret();
    await settle([{ command: 'createRole', rolename: name }]);
    await settle(acls.map((a) => ({ command: 'addRoleACL', rolename: name, ...a })));
    await settle([{ command: 'createClient', username: name, password }]);
    await settle([{ command: 'setClientPassword', username: name, password }, { command: 'enableClient', username: name }]);
    const [r] = await control([{ command: 'getClient', username: name }]); // the role, unless it has it: a second time is an error
    if (!r?.data?.client?.roles?.some((x) => x.rolename === name)) await settle([{ command: 'addClientRole', username: name, rolename: name }]);
    return password;
  }

  async function join() {
    const password = await login(BOX_ROLE, BOX_ACLS);
    if (stopped) return;
    // A clean session, and nothing waits in it while it is away (send, above, refuses then; queueQoSZero is for the moment in between).
    const c = client = mqtt.connect(mqttUrl, { username: BOX_ROLE, password, clientId: `${BOX_ROLE}-${crypto.randomBytes(8).toString('hex')}`, protocolVersion: 5, clean: true, resubscribe: false, queueQoSZero: false });
    // The broker doesn't take us as it did: our login was changed, or an older state of its logins was put back. mqtt.js gives up then, so
    // we begin again after a moment, with a new password.
    let joined = false;
    const again = () => { if (joined && !stopped) { joined = false; c.end(true); timer = setTimeout(() => attempt(retryMs), 10 * retryMs); } };
    c.on('error', (e) => { log(`boxes mqtt: ${e.message}`); if (typeof e.code === 'number') again(); }); // a number: the broker's own reason
    c.on('close', () => line(false));
    c.on('message', (topic, payload, packet) => boxes.up(topic, payload, { retain: packet.retain }));
    c.on('connect', () => c.subscribe(['zg/+/up/#', 'zg/+/online'], { qos: 0 }, (e, granted) => {
      if (stopped || !c.connected) return;
      if (e || granted.some((g) => g.qos >= 128)) { log(`boxes: subscribe: ${e?.message ?? 'refused'}`); return again(); }
      line(true);
    }));
    await new Promise((resolve, reject) => { // the first time, or it starts over with a new password
      const late = setTimeout(() => reject(new Error('could not reach the broker')), CONNECT_MS);
      c.once('connect', () => { clearTimeout(late); resolve(); });
      c.once('close', () => { clearTimeout(late); reject(new Error('refused by the broker')); });
    }).catch((e) => { c.end(true); throw e; });
    joined = true;
  }
  const attempt = (wait) => join().catch((e) => {
    if (stopped) return;
    log(`boxes: ${e.message}; again in ${wait / 1000} s`);
    timer = setTimeout(() => attempt(Math.min(wait * 2, RETRY_MAX_MS)), wait);
  });

  const it = {
    boxes,
    isUp: () => up,
    start() {
      stopped = false;
      attempt(retryMs);
      ticking = setInterval(() => {
        boxes.tick();
        if (!up || Date.now() - droppedAt < DROP_EVERY_MS) return;
        droppedAt = Date.now();
        for (const b of boxes.list()) if (b.ended) it.drop(b.id).catch((e) => log(`boxes: ${b.id} not dropped yet: ${e.message}`));
      }, TICK_MS);
      ticking.unref();
    },
    stop() { stopped = true; clearTimeout(timer); clearInterval(ticking); line(false); client?.end(true); },
    /** A new box: its row, its login and role. Returns {id, user, pass} for its installer; the password isn't kept. */
    async add(box) {
      const id = crypto.randomBytes(8).toString('hex');
      boxes.add({ ...box, id });
      try { return { id, user: `box-${id}`, pass: await login(`box-${id}`, boxAcls(id)) }; } catch (e) { boxes.end(id); throw e; } // the next round drops it
    },
    /**
     * A new password for it, for a Shelly that is set up again. The old one stops working: the broker cuts off who is connected with it,
     * and sends no will then, so we say for the box that it's gone (not for one that was never there). Without our line that can't be
     * said, and it would be taken for connected: an error, and it has to be done again.
     */
    async renew(id) {
      const made = { id, user: `box-${id}`, pass: await login(`box-${id}`, boxAcls(id)) };
      if (!up) throw new Error('no connection to the broker');
      if (boxes.list().some((x) => x.id === id && x.connected !== null)) client.publish(`zg/${id}/online`, 'false', { qos: 0, retain: true });
      return made;
    },
    /** Nothing more goes to it or comes from it, at once. Its login, role and kept message go, then its rows; if the broker can't be reached, this throws and is tried again each hour. */
    async drop(id) {
      boxes.end(id);
      await settle([{ command: 'deleteClient', username: `box-${id}` }, { command: 'deleteRole', rolename: `box-${id}` }]);
      if (!up) throw new Error('no connection to the broker');
      await client.publishAsync(`zg/${id}/online`, '', { qos: 1, retain: true });
      boxes.forget(id);
    },
  };
  return it;
}
