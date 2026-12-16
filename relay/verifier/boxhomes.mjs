// The gates with no hub ("boxes", box.mjs and boxlink.mjs) as Homes of the live server. A box is a row in `homes` of kind 'box', with
// the box's own id and no purchase: no hub login, no phone logins and no role home-<id>, so every /v1/homes/<id>/… route stays shut.
// People see it as any other gate: gates.mjs and press.mjs are given one object (svc) that sends a box's calls to box.mjs and every
// other Home's to the hub's (svc.mjs). Here too: the admin's `boxes add`, and the end of a box with its Home.
//
// The end of a box, by `homes delete` or with its owner's account: first, in one transaction, its Home's rows and a tombstone marked
// as told (the chat service never knew it); then, right after the commit and before anything is awaited, boxes.end, so no ask and
// no press goes out to it any more; then boxLink.drop, which may fail while the broker is away (boxlink.mjs tries again each hour).
// box.mjs's own transactions don't nest, so inside another one only boxes.end would be safe; it isn't called there either, so a
// deletion that rolls back leaves the box as it was. At start, a box with no Home is ended: the server stopped between the two.

import { cleanName } from './invites.mjs';

/** What gates.mjs and press.mjs ask of a Home's hub. */
const CALLS = ['isOn', 'lastPong', 'ping', 'stateOf', 'press'];

/** The broker's address as a Shelly takes it, host:port, from [url] (HUB_URL, mqtts://relay.example:8883). */
export function brokerHost(url) {
  const u = new URL(url);
  return `${u.hostname}:${u.port || (u.protocol === 'mqtt:' ? 1883 : 8883)}`;
}

/**
 * The boxes' Homes on [db]: [boxLink] is createBoxLink's, [svc] createSvc's, [people] createPeople's; [personOf] finds a person as
 * the `people …` commands do (support.mjs); [hubUrl] is the broker's address for hubs, which boxes use too. server.mjs's
 * [dropHomeRows](home, {told}) deletes a Home's rows as for any Home, and [bury](home, {told}) leaves its tombstone; both inside
 * the caller's transaction.
 */
export function createBoxHomes(db, { boxLink, svc, people, personOf, hubUrl, now = Date.now, log = console.error, dropHomeRows, bury }) {
  const kindOf = db.prepare('select kind from homes where id = ?');
  const isBox = (home) => kindOf.get(String(home))?.kind === 'box';
  /** All of [f]'s writes or none; people.mjs's own transactions join it. */
  function tx(f) {
    db.exec('begin');
    try { const x = f(); db.exec('commit'); return x; } catch (e) { db.exec('rollback'); throw e; }
  }
  /** The phone [phoneId] of [person], not revoked; throws otherwise. */
  function phoneOf(person, phoneId) {
    const phone = people.phone(String(phoneId ?? ''));
    if (!phone || phone.person !== person.id || phone.revoked_at != null) throw new Error('that phone is not one of theirs, or it is revoked');
    return phone;
  }

  /**
   * `boxes add`: the box (its row, login and role), then its Home, named as the gate, with [who] as its owner on [phone]. What the
   * box's file for relay/shelly/install.mjs needs from here is returned once: the password is kept nowhere.
   */
  async function add({ who, phone: phoneId, name, step = false, sensor = null, button = false } = {}) {
    const person = personOf(who), { id: phone } = phoneOf(person, phoneId);
    const clean = cleanName(name);
    if (!clean) throw new Error('name: 1 to 40 characters');
    if (![null, 'wired', 'bluetooth'].includes(sensor ?? null)) throw new Error('sensor: wired or bluetooth');
    if (!boxLink.isUp()) throw new Error('the broker can\'t be reached: nothing was made');
    let made;
    try {
      made = await boxLink.add({ name: clean, step: !!step, sensor: sensor ?? null, button: !!button });
    } catch (e) { // boxlink.mjs has ended the box: its next round drops it
      throw new Error(`the broker can't be reached (${e.message}): nothing was made`);
    }
    try {
      tx(() => {
        const owner = personOf(person.id); // as they are now, after the wait for the broker
        phoneOf(owner, phone);
        db.prepare("insert into homes (id, token_hash, created, kind) values (?, null, ?, 'box')").run(made.id, now());
        people.setHomeName(made.id, clean);
        if (people.claimOwner(owner.id, made.id, phone) !== 'ok') throw new Error('the new Home has an owner already');
      });
    } catch (e) {
      end(made.id);
      throw e;
    }
    return {
      home: made.id, name: clean, owner: person.id, phone, step: !!step, sensor: sensor ?? null, button: !!button,
      people: !step || sensor === 'wired', // box.mjs: a step-by-step gate is opened only while a wired sensor reads it closed
      install: { id: made.id, step: !!step, server: { host: brokerHost(hubUrl), user: made.user, pass: made.pass } },
    };
  }

  /** A box with no Home, after its deletion is committed or when it got none: nothing more goes to it at once, and its login, role
   * and kept message go. */
  function end(id) {
    boxLink.boxes.end(id);
    boxLink.drop(id).catch((e) => log(`boxes: ${id} not dropped yet: ${e.message}; tried again each hour`));
  }

  return {
    isBox,
    add,
    /** `homes delete` of a box's Home, under its lock (server.mjs): 'deleted'. */
    remove(id) {
      tx(() => dropHomeRows(id, { told: true }));
      end(id);
      return 'deleted';
    },
    /**
     * people.onOwnedHomeGone, inside the deletion of the owner's account, after the hooks every Home gets: a box's Home goes too,
     * and the box once that is committed.
     */
    ownerGone(home) {
      if (!isBox(home)) return undefined;
      db.prepare('delete from homes where id = ?').run(home);
      bury(home, { told: true });
      return () => end(home);
    },
    /** At start: each box that has no Home is ended (boxlink.mjs drops it). */
    endLost() {
      for (const b of boxLink.boxes.list()) {
        if (b.ended !== null || isBox(b.id)) continue;
        boxLink.boxes.end(b.id);
        log(`boxes: ${b.id} has no Home; ended`);
      }
    },
    /** svc for gates.mjs and press.mjs: each call, with every argument it was given, to the box or to the hub; and isBox. */
    svc: { ...Object.fromEntries(CALLS.map((f) => [f, (home, ...rest) => (isBox(home) ? boxLink.boxes.svc : svc)[f](home, ...rest)])), isBox },
  };
}
