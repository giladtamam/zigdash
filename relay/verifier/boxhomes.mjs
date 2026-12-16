// The gates with no hub ("boxes", box.mjs and boxlink.mjs) as Homes of the live server. A box is a row in `homes` of kind 'box', with
// the box's own id and no purchase: no hub login, no phone logins and no role home-<id>, so every /v1/homes/<id>/… route stays shut.
// People see it as any other gate: gates.mjs and press.mjs are given one object (svc) that sends a box's calls to box.mjs and every
// other Home's to the hub's (svc.mjs). Here too: the admin's `boxes add`, and the end of a box with its Home.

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
 * the `people …` commands do (support.mjs); [hubUrl] is the broker's address for hubs, which boxes use too.
 */
export function createBoxHomes(db, { boxLink, svc, people, personOf, hubUrl, now = Date.now }) {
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
    const person = personOf(who);
    phoneOf(person, phoneId);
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
        const owner = personOf(person.id), phone = phoneOf(owner, phoneId); // as they are now, after the wait for the broker
        db.prepare("insert into homes (id, token_hash, created, kind) values (?, null, ?, 'box')").run(made.id, now());
        people.setHomeName(made.id, clean);
        if (people.claimOwner(owner.id, made.id, phone.id) !== 'ok') throw new Error('the new Home has an owner already');
      });
    } catch (e) {
      boxLink.boxes.end(made.id);
      throw e;
    }
    return {
      home: made.id, name: clean, owner: person.id, phone: phoneId, step: !!step, sensor: sensor ?? null, button: !!button,
      people: !step || sensor === 'wired', // box.mjs: a step-by-step gate is opened only while a wired sensor reads it closed
      install: { id: made.id, step: !!step, server: { host: brokerHost(hubUrl), user: made.user, pass: made.pass } },
    };
  }

  return {
    isBox,
    add,
    /** svc for gates.mjs and press.mjs: each call, with every argument it was given, to the box or to the hub. */
    svc: Object.fromEntries(CALLS.map((f) => [f, (home, ...rest) => (isBox(home) ? boxLink.boxes.svc : svc)[f](home, ...rest)])),
  };
}
