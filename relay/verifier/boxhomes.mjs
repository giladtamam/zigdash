// The gates with no hub ("boxes", box.mjs and boxlink.mjs) as Homes of the live server. A box is a row in `homes` of kind 'box', with
// the box's own id and no purchase: no hub login, no phone logins and no role home-<id>, so every /v1/homes/<id>/… route stays shut.
// People see it as any other gate: gates.mjs and press.mjs are given one object (svc) that sends a box's calls to box.mjs and every
// other Home's to the hub's (svc.mjs). Here too: the admin's `boxes add`, and the end of a box with its Home.
//
// The end of a box, by `homes delete` or with its owner's account: first, in one transaction, its Home's rows and a tombstone marked
// as told (the chat service never knew it); then, right after the commit and before anything is awaited, boxes.end, so no ask and
// no press goes out to it any more; then boxLink.drop, which may fail while the broker is away (boxlink.mjs tries again each hour).
// box.mjs's own transactions don't nest, so inside another one only boxes.end would be safe; it isn't called there either, so a
// deletion that rolls back leaves the box as it was. At start, a box with no Home is ended (the server stopped between the two), and
// so is one whose Home nobody owns (its owner's account was deleted while an older server ran, which knows nothing of boxes).
//
// The admin's other commands for a box (cli.mjs): its row in `homes status`, `boxes list`, `show`, `button`, `renew`, `alerts` and
// `seen`. Only a box that is live: an unknown id, a Home on a hub or a box that has ended is an error in plain words. No person's
// name or contact is in an answer (a press names the person's id), and what a Shelly sent is printable text only (box.mjs's plain).

import { cleanName } from './invites.mjs';
import { plain } from './box.mjs';

/** What gates.mjs and press.mjs ask of a Home's hub. */
const CALLS = ['isOn', 'lastPong', 'ping', 'stateOf', 'press'];
/** The kinds of a box's alert (box.mjs). */
export const ALERT_KINDS = ['closing', 'program', 'firmware', 'silent', 'settings', 'heat', 'battery', 'presses'];
/** After our line to the broker came up, what the broker keeps of each box may not be here yet: `homes status` says unknown. */
export const SETTLE_MS = 60000;
const COUNT_MS = 14 * 24 * 3600000; // `boxes show`'s counts
const CONFIRMED_MS = 3000; // a press confirmed within this of the ask

/** What a Shelly sent, safe to print: numbers as they are, text as box.mjs puts it into an alert, at most 20 entries of a list. */
function clean(x, depth = 0) {
  if (x === null || x === undefined || typeof x === 'boolean') return x ?? null;
  if (typeof x === 'number') return Number.isFinite(x) ? x : null;
  if (typeof x === 'string') return plain(x);
  if (typeof x !== 'object' || depth >= 2) return null;
  if (Array.isArray(x)) return x.slice(0, 20).map((v) => clean(v, depth + 1));
  return Object.fromEntries(Object.entries(x).slice(0, 20).map(([k, v]) => [plain(k, 20), clean(v, depth + 1)]));
}

/** The broker's address as a Shelly takes it, host:port, from [url] (HUB_URL, mqtts://relay.example:8883). */
export function brokerHost(url) {
  const u = new URL(url);
  return `${u.hostname}:${u.port || (u.protocol === 'mqtt:' ? 1883 : 8883)}`;
}

/**
 * The boxes' Homes on [db]: [boxLink] is createBoxLink's, [svc] createSvc's, [people] createPeople's; [personOf] finds a person as
 * the `people …` commands do (support.mjs); [hubUrl] is the broker's address for hubs, which boxes use too. server.mjs's
 * [dropHomeRows](home, {told}) deletes a Home's rows as for any Home and leaves its tombstone, inside the caller's transaction.
 */
export function createBoxHomes(db, { boxLink, svc, people, personOf, hubUrl, now = Date.now, log = console.error, dropHomeRows }) {
  const kindOf = db.prepare('select kind from homes where id = ?');
  const isBox = (home) => kindOf.get(String(home))?.kind === 'box';
  let lineSince = null; // our own line to the broker, in [now]'s clock; null: it is down
  let pressesOf = null; // of press.mjs's table, which is made after this module

  // ---------- the admin's commands ----------
  /** The live box [id], as box.mjs lists it; otherwise an error in plain words. */
  function liveBox(id) {
    const home = String(id ?? '');
    if (!/^[0-9a-f]{16}$/.test(home)) throw new Error('a Home ID is 16 hex characters');
    const kind = kindOf.get(home)?.kind, b = boxLink.boxes.list().find((x) => x.id === home);
    if (kind !== undefined && kind !== 'box') throw new Error('that Home is on a hub: it is not a gate with no hub');
    if (b && b.ended !== null) throw new Error('that gate with no hub has ended: its Home was deleted');
    if (!b || kind === undefined) {
      throw new Error(db.prepare('select 1 from tombstones where home = ?').get(home) ? 'that Home was deleted' : 'no such gate with no hub');
    }
    return b;
  }
  const live = () => boxLink.boxes.list().filter((b) => b.ended === null && isBox(b.id));
  const alertView = (a) => ({ id: a.id, box: a.box, kind: a.kind, text: plain(a.text, 300), began: a.began, ended: a.ended });
  /** The open alerts of the boxes [ids], oldest first for each box and kind. */
  const openOf = (ids) => boxLink.boxes.alerts().filter((a) => ids.has(a.box)).map(alertView);
  const row = (b, open) => ({
    id: b.id, name: b.name, step: b.step, sensor: b.sensor, button: b.button, connected: b.connected, since: b.since, heard_at: b.heard_at,
    alerts: open.filter((a) => a.box === b.id).length,
  });
  /** Its last status, as far as the admin reads it. */
  function statusOf(b) {
    const s = b.status;
    if (!s || typeof s !== 'object') return null;
    return clean({ signal: s.rssi, temperature: s.tC, batteries: s.batteries, program: s.v, firmware: s.fw, wrong: s.bad, sensor: s.sensor, error: s.err });
  }

  const commands = {
    /** {now, line, boxes: [{id, name, step, sensor, button, connected, since, heard_at, alerts}]}: each live box. */
    list() {
      const boxes = live(), open = openOf(new Set(boxes.map((b) => b.id)));
      return { now: now(), line: boxLink.isUp(), boxes: boxes.sort((x, y) => (x.id < y.id ? -1 : 1)).map((b) => row(b, open)) };
    },
    /** One box: its row (with the number of its open alerts), its last status, those alerts (open_alerts), every press and closing that is kept, the newest first, and the counts of the last 14 days. */
    show({ home } = {}) {
      const b = liveBox(home), t = now(), open = openOf(new Set([b.id]));
      pressesOf ??= db.prepare('select at, method, why, phone_off, person from people_presses where home = ? order by at desc, rowid desc');
      const peoplePresses = pressesOf.all(b.id)
        .map((p) => ({ at: p.at, by: p.method, why: p.why, phone_off: p.phone_off, person: p.person }));
      const boxPresses = boxLink.boxes.presses(b.id).map((p) => ({ at: p.at, why: p.why, took: p.took, person: p.person }));
      const closings = boxLink.boxes.closings(b.id).map((c) => clean({
        id: c.id, since: c.since, heard: c.heard, at: c.at === null ? null : c.at * 1000, after: c.after, by: c.by, source: c.source, ms: c.ms, going: !!c.going,
        many: c.many, odd: c.odd,
      }));
      // A tap that was late when it arrived is kept nowhere (press.mjs): not counted.
      const taps = {}, confirmed = { within: 0, later: 0 };
      for (const p of peoplePresses) if (p.by === 'app' && p.at > t - COUNT_MS) taps[p.why] = (taps[p.why] ?? 0) + 1;
      // took is null for a done that came after our own answer (not_pressed): later too.
      for (const p of boxPresses) if (p.why === 'ok' && p.at > t - COUNT_MS) confirmed[p.took !== null && p.took <= CONFIRMED_MS ? 'within' : 'later']++;
      return {
        now: t, line: boxLink.isUp(), ...row(b, open), status: statusOf(b), open_alerts: open,
        people_presses: peoplePresses, box_presses: boxPresses, closings, counts: { days: COUNT_MS / 86400000, taps, confirmed },
      };
    },
    /** Its own button on or off: the gate hears of it with the answer to its next status. */
    button({ home, on } = {}) {
      const b = liveBox(home);
      if (typeof on !== 'boolean') throw new Error('on or off');
      if (!boxLink.boxes.button(b.id, on)) throw new Error('that gate has no button of its own');
      return { home: b.id, name: b.name, button: on };
    },
    /** A new password for a Shelly that is set up again: returned once, as `boxes add` does; the old one stops working. Under the Home's lock (server.mjs). */
    async renew({ home } = {}) {
      const b = liveBox(home);
      if (!boxLink.isUp()) throw new Error('the broker can\'t be reached: nothing was changed');
      let made, failed;
      try { made = await boxLink.renew(b.id); } catch (e) { failed = e; }
      // Its owner's account may have gone meanwhile (not under this lock): its login goes again.
      const still = boxLink.boxes.list().find((x) => x.id === b.id);
      if (!still || still.ended !== null || !isBox(b.id)) { // its Home goes before the box is ended
        end(b.id);
        throw new Error('its Home was deleted meanwhile: nothing to set up');
      }
      if (failed) throw new Error(`the broker can't be reached (${failed.message}): run it again (the old password may have stopped working)`);
      return { home: b.id, name: b.name, install: forFile(b, made) };
    },
    /** {now, alerts: [{id, box, kind, text, began, ended}]}: the open alerts of every live box. */
    alerts: () => ({ now: now(), alerts: openOf(new Set(live().map((b) => b.id))) }),
    /** The open alerts of [kind] marked seen: exactly those that are returned. */
    seen({ home, kind } = {}) {
      const b = liveBox(home);
      if (!ALERT_KINDS.includes(kind)) throw new Error(`kind: one of ${ALERT_KINDS.join(', ')}`);
      return { home: b.id, kind, seen: boxLink.boxes.seen(b.id, kind).map(alertView) };
    },
    /**
     * `homes status`'s rows of the boxes, as deploy/monitor.sh reads them: {home, state, changed_at, kind: 'box'}. state online or
     * offline, from what the broker keeps (box.mjs's connected and since); null, with changed_at, when the box was never heard, while
     * our own line is down, and in the first minute after it came up.
     */
    status() {
      const settled = lineSince !== null && now() - lineSince >= SETTLE_MS;
      return live().sort((x, y) => (x.id < y.id ? -1 : 1)).map((b) => {
        const known = settled && b.connected !== null;
        return { home: b.id, state: known ? (b.connected ? 'online' : 'offline') : null, changed_at: known ? b.since : null, kind: 'box' };
      });
    },
  };
  /** All of [f]'s writes or none; people.mjs's own transactions join it. */
  function tx(f) {
    db.exec('begin');
    try { const x = f(); db.exec('commit'); return x; } catch (e) { db.exec('rollback'); throw e; }
  }
  /** What the box's file for relay/shelly/install.mjs needs from here, so that the two agree. What only a Bluetooth button or sensor
   * knows is left empty, and the installer refuses it so. */
  function forFile({ id, step, sensor, button }, { user, pass }) {
    const radio = { addr: '', key: '' };
    return { id, step, sensor: sensor === 'bluetooth' ? radio : sensor, button: button === null ? null : radio, server: { host: brokerHost(hubUrl), user, pass } };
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
      install: forFile({ id: made.id, step: !!step, sensor: sensor ?? null, button: button ? true : null }, made),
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
    commands,
    /** boxlink.mjs's onLine: our own line to the broker came up, or went down. */
    line(up) { lineSince = up ? (lineSince ?? now()) : null; },
    /** `homes delete` of a box's Home, under its lock (server.mjs): 'deleted'. */
    remove(id) {
      tx(() => dropHomeRows(id, { told: true }));
      end(id);
      return 'deleted';
    },
    /**
     * people.onOwnedHomeGone, inside the deletion of the owner's account, after the hooks every Home gets: a box's Home goes too, as
     * by `homes delete`, and the box once that is committed.
     */
    ownerGone(home) {
      if (!isBox(home)) return undefined;
      dropHomeRows(home, { told: true });
      return () => end(home);
    },
    /** At start: each box that has no Home, or whose Home nobody owns, is ended (boxlink.mjs drops it). */
    endLost() {
      for (const b of boxLink.boxes.list()) {
        const home = isBox(b.id);
        if (b.ended !== null || (home && people.membersOf(b.id)[0]?.role === 'owner')) continue;
        if (home) tx(() => dropHomeRows(b.id, { told: true }));
        boxLink.boxes.end(b.id);
        log(`boxes: ${b.id} has no Home${home ? ' that anybody owns' : ''}; ended`);
      }
    },
    /** svc for gates.mjs and press.mjs: each call, with every argument it was given, to the box or to the hub; and isBox, and late (a box's only). */
    svc: { ...Object.fromEntries(CALLS.map((f) => [f, (home, ...rest) => (isBox(home) ? boxLink.boxes.svc : svc)[f](home, ...rest)])), isBox, late: boxLink.boxes.svc.late },
  };
}
