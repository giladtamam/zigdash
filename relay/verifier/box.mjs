// A gate on a Shelly with no hub ("a box"): what the server does for it, which for other gates the hub's Engine does. Who may press
// is decided elsewhere (press.mjs); here: may the gate be pressed now, the press itself and what came of it, the list of the
// contact's closings, and the alerts. The Shelly's programs are in relay/shelly, the messages in its README.
// It belongs with the hub's Engine and the Shelly's program: one table of cases runs in the tests of all three (relay/shelly/test/rules.json).
//
// Nothing here knows of the network or waits by itself: boxlink.mjs brings the messages of zg/<id>/up/# and zg/<id>/online (up),
// sends ours (send), and says whether our own line to the broker is up (line).
//
// A press. The danger of a mobile link is a press that arrives late, when the person has driven off. So:
//   1. ask {n}. The Shelly answers with a pass (or with the settings that are wrong). It is taken within 3 s at most, by the clock
//      when it is read: our own database can hold everything up for 2 s. Without one nothing is ever sent for this tap.
//   2. Is the person still allowed? On a step-by-step gate: does the sensor read closed, in this very answer?
//   3. The press is written down, so that a restarted server knows of it, and sent with the pass. The Shelly takes it only within
//      5 s of giving the pass: 8 s after the ask at the latest.
//   4. done, once the contact is seen closed. None 8.5 s after the ask: "couldn't confirm" (not_pressed).
// The rules are the hub's (hub/src/people.js), in its order: 12 an hour and 60 a day; nothing within 3 s of another closing, on a
// step-by-step gate within 60 s; only while the sensor reads closed there. And what tells whether a gate is open (its state, "busy",
// "may be open") is free for a minute after a press, else once in 10 s and 50 times a day; past that just "refused".
//
// The closings. Each status carries those that the Shelly doesn't know to be written down. They are written down here, with an alert
// for each that wasn't right, all or nothing, and then named in our answer. So nothing is lost, and nothing is told twice. Each status
// has all that there is to tell, so what is new in one has happened since the one before it (since).
//
// Alerts: a row each, open until marked seen. closing, program and firmware: one for each time. The others are states: one row when it
// begins, the next only after it has ended, or when something goes wrong in it, for the first time or again, after we have marked it seen
// or where its text has no room for it.

import crypto from 'node:crypto';

export const PASS_MS = 3000; // from the ask
export const DONE_MS = 8500; // from the ask: 3 s and 5 s, and half a second for the contact and the way
export const FRESH_MS = 150000; // a gate is on while its last status is at most this old (one comes each minute)
export const LIMITS = { hour: 12, day: 60 };
export const HEAT = 80; // the Shelly's own temperature. To be set from the desk: where the air beside it is at 40 °C
const GAP_MS = 3000;
const STEP_GAP_MS = 60000;
const LONG_MS = 2500; // a closing that lasts longer isn't right
const SILENT_MS = 180000;
const NEW_MS = 24 * 3600000; // a gate that was added is new for this long: its button may still have to be set up, at the gate
const BY_GUARD_MS = 20000; // the Shelly starts its programs within this; one that began later was started by the guard, or by hand
const FREE_MS = 60000, TELL_GAP_MS = 10000, TELL_PER_DAY = 50;
const UP_PER_S = 20, UP_MAX_BYTES = 4096;
const NEW_PER_HOUR = 100;
const TEXT = 300; // the characters of an alert
const UNREAD = 'its settings can\'t be read', LOW = { button: 'the battery of its button is low', sensor: 'the battery of its sensor is low' };
const HOUR_MS = 3600000, DAY_MS = 24 * HOUR_MS, KEEP_MS = 30 * DAY_MS;
const UP_RE = /^zg\/([0-9a-f]{16})\/(online|up\/pass|up\/done|up\/alive)$/;
const NAME_RE = /^[\w-]{1,40}$/;
const REFUSED = new Set(['late', 'busy', 'may_be_open', 'limit']); // the Shelly's own: the contact was not closed

/** The real clock; server.mjs gives box.mjs its own `now` in it, which the tests move. */
export const wall = { now: Date.now, mono: () => performance.now(), at: (ms, f) => setTimeout(f, ms), drop: (h) => clearTimeout(h) };
const whole = (x) => Number.isSafeInteger(x) && x >= 0;
/** Text of the Shelly's, as it may stand in an alert (and as the admin's commands print it, boxhomes.mjs). */
export const plain = (s, most = 80) => String(s).replace(/[^\x20-\x7e]/g, '_').slice(0, most);

/** An entry of the Shelly's list, as its program makes them. One that stands for many is only numbers, and where they come from. */
const shape = (c) => !!c && typeof c.id === 'string' && NAME_RE.test(c.id) && ['undefined', 'string'].includes(typeof c.from) && (c.many !== undefined
  ? whole(c.many) && whole(c.odd) && [undefined, 'other', 'store'].includes(c.by) && [c.at, c.after, c.ms].every((x) => x === undefined)
  : ['app', 'button', 'other'].includes(c.by) && c.odd === undefined && (c.ms === undefined || c.ms === null || whole(c.ms)) && (c.after === undefined || whole(c.after)) && (c.at === undefined || c.at === null || whole(c.at)));
/** When [c] was, in ms: by the Shelly's clock, but not later than now; now itself if that clock isn't set, or says longer ago than we keep a closing. */
const whenOf = (c, now) => { const at = (c.at ?? 0) * 1000; return at > now - KEEP_MS ? Math.min(at, now) : now; };

/**
 * The gates with no hub, on [db]. [send](id, what, body) sends one message to a box and says whether it could go out; [clock] is
 * {now, mono, at, drop}; [limits] the presses an hour and a day; [heat] where the alert for the temperature begins; [onButton] is told
 * of each press of a gate's own button, {box, id, at}, inside the transaction that writes it down.
 */
export function createBoxes(db, { send, clock = wall, limits = LIMITS, heat = HEAT, onButton = () => {}, log = () => {} }) {
  db.exec(`
    create table if not exists boxes (id text primary key, name text, step integer, sensor text, button integer, created integer, ended integer,
      online integer, online_at integer, heard_at integer, status text, told text);
    create table if not exists box_presses (n text primary key, box text, at integer, person text, name text, why text, counts integer, passed integer, took integer);
    create index if not exists box_presses_box_at on box_presses (box, at);
    create table if not exists box_closings (box text, id text, since integer, heard integer, by text, source text, at integer, after integer, ms integer, going integer,
      many integer, odd integer, primary key (box, id));
    create index if not exists box_closings_box_heard on box_closings (box, heard);
    create index if not exists box_closings_going on box_closings (box) where going = 1;
    create table if not exists box_alerts (id integer primary key, box text, kind text, closing text, text text, began integer, ended integer, seen integer);
    create index if not exists box_alerts_box_closing on box_alerts (box, closing);
    create index if not exists box_alerts_box_began on box_alerts (box, began);
    create index if not exists box_alerts_going on box_alerts (box, kind) where ended is null;
  `);
  const q = Object.fromEntries(Object.entries({
    add: 'insert into boxes (id, name, step, sensor, button, created) values (?, ?, ?, ?, ?, ?)',
    end: 'update boxes set ended = ? where id = ?',
    button: 'update boxes set button = ? where id = ?',
    online: 'update boxes set online = ?, online_at = ? where id = ?',
    heard: 'update boxes set heard_at = ?, status = ? where id = ?',
    told: 'update boxes set told = ? where id = ?',
    press: 'insert into box_presses (n, box, at, person, name, why, counts, passed) values (?, ?, ?, ?, ?, ?, 1, ?)',
    pressOf: 'select * from box_presses where n = ? and box = ?',
    answered: 'update box_presses set why = ?, counts = ?, took = ? where n = ?',
    nobody: 'update box_presses set person = null, name = null where person = ?',
    counted: 'select count(*) as day, sum(at > ?) as hour from box_presses where box = ? and counts = 1 and at > ?',
    pressed: "select max(at) as at from box_presses where box = ? and counts = 1 and why is not 'hidden'",
    closed: "select max(heard) as at from box_closings where box = ? and by in ('button', 'other')",
    may: "select 1 from box_presses where n = ? and box = ? and (why is null or why in ('ok', 'not_pressed'))", // sent, and not refused
    closing: 'select * from box_closings where box = ? and id = ?',
    going: 'select * from box_closings where box = ? and going = 1',
    unseen: 'update box_closings set going = 0, ms = null where box = ? and id = ?',
    write: `insert into box_closings (box, id, since, heard, by, source, at, after, ms, going, many, odd) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      on conflict (box, id) do update set ms = excluded.ms, going = excluded.going`,
    news: 'select count(*) as n from box_closings where box = ? and heard > ?',
    alert: 'insert into box_alerts (box, kind, closing, text, began, ended) values (?, ?, ?, ?, ?, ?)',
    alertOf: 'select id from box_alerts where box = ? and closing = ?',
    others: "select count(*) as n from box_alerts where box = ? and kind <> 'closing' and began > ?",
    state: 'select id, text, seen from box_alerts where box = ? and kind = ? and ended is null',
    more: 'update box_alerts set text = ? where id = ?',
    over: 'update box_alerts set ended = ? where id = ?',
    open: 'select * from box_alerts where seen is null order by box, kind, id',
    seen: 'update box_alerts set seen = ? where id = ?',
  }).map(([k, sql]) => [k, db.prepare(sql)]));

  const boxes = new Map(db.prepare('select * from boxes').all().map((r) => [r.id, { ...r }])); // as in the table; changed only once that is written
  const flying = new Map(); // id -> the press that has no answer yet
  const failed = new Map(); // id -> how many presses in a row came to nothing though the gate was on, or came late
  const unread = new Map(); // id -> since when its program says that it hasn't read its settings
  const buckets = new Map(); // id -> {tokens, at}
  let lineSince = null; // our own line to the broker; null: it is down
  let prunedAt = clock.now();

  const now = () => clock.now();
  const live = (id) => { const r = boxes.get(id); return r && r.ended === null ? r : null; };
  const isOn = (r) => lineSince !== null && now() - r.heard_at <= FRESH_MS; // never heard: null, so long ago
  const trouble = (e) => log(`boxes: ${e.message}`);
  /** All of [f]'s writes or none. */
  function all(f) {
    db.exec('begin immediate');
    try { const x = f(); db.exec('commit'); return x; } catch (e) { try { db.exec('rollback'); } catch { /* it has ended already */ } throw e; }
  }

  // ---------- alerts ----------
  /** A closing that wasn't right: one row, with what is known of it by now. Only of one that is written down, so it's 100 an hour at most. */
  function notRight(r, closing, text) {
    const had = q.alertOf.get(r.id, closing);
    if (had) q.more.run(text, had.id); else if (q.closing.get(r.id, closing)) q.alert.run(r.id, 'closing', closing, text, now(), now());
  }
  /** A row of another kind, if there is place: at most 100 an hour. Closings have a limit of their own. */
  function once(r, kind, text, ended = now()) {
    const place = q.others.get(r.id, now() - HOUR_MS).n < NEW_PER_HOUR;
    if (place) q.alert.run(r.id, kind, null, text, now(), ended);
    return place;
  }
  /** What an alert says of [causes] when it begins: as much as has room. */
  const said = (causes) => { const text = causes.join('; '); return text.length > TEXT ? `${text.slice(0, TEXT - 4)} ...` : text; };
  /**
   * A state that goes on, with all its [causes] as they are now; [before]: those that it had when we last heard of it. It has one row, to
   * which each cause is added. Once that has no room, or we have marked it seen and nobody looks at it any more, a cause that is new, or is
   * back, begins another row, with all that is wrong by then. Returns the causes that are told: without a new one that had no place.
   */
  function begins(r, kind, causes, before = causes) {
    const going = q.state.get(r.id, kind), open = going?.seen === null ? `; ${going.text}; ` : '', says = (x) => open.includes(`; ${x}; `);
    if (open) {
      const text = [going.text, ...causes.filter((x) => !says(x))].join('; ');
      if (text.length <= TEXT) { q.more.run(text, going.id); return causes; }
    }
    const told = causes.filter((x) => before.includes(x) || says(x));
    if (!going || told.length < causes.length) {
      if (!once(r, kind, said(causes), null)) return told;
      if (going) q.over.run(now(), going.id);
    }
    return causes;
  }
  function ends(r, kind) { const going = q.state.get(r.id, kind); if (going) q.over.run(now(), going.id); }
  /** One more press that came to nothing though the gate was on, or a tap that came late: told from the third in a row on. */
  function inVain(r, more = '') {
    const n = (failed.get(r.id) ?? 0) + 1;
    failed.set(r.id, n);
    if (n >= 3) begins(r, 'presses', [`three presses in a row came to nothing${more}`]);
  }
  /** One that closed the contact, even if we heard of it too late to say so. */
  function wentWell(r) { failed.delete(r.id); ends(r, 'presses'); }

  // ---------- a press ----------
  /** One answer that says something about whether the gate is open: whether there is one left. */
  function spend(r) {
    const t = now(), since = t - q.pressed.get(r.id).at; // below 0: our clock was set back
    if (since >= 0 && since <= FREE_MS) return true;
    const told = JSON.parse(r.told ?? '[]').filter((at) => t - at < DAY_MS);
    if (told.length >= TELL_PER_DAY || t - told.at(-1) < TELL_GAP_MS) return false;
    const text = JSON.stringify([...told, t]);
    q.told.run(text, r.id);
    r.told = text;
    return true;
  }
  /** The same for what the Shelly refused: if it can't be counted, it isn't told. */
  const mayTell = (r) => { try { return spend(r); } catch (e) { trouble(e); return false; } };
  /** Why the gate may not be pressed now; null: it may. */
  function refusal(r) {
    const t = now(), n = q.counted.get(t - HOUR_MS, r.id, t - DAY_MS);
    if (n.hour >= limits.hour || n.day >= limits.day) return 'limit';
    const since = t - Math.max(q.pressed.get(r.id).at, q.closed.get(r.id).at); // below 0: our clock was set back
    const busy = flying.has(r.id) || (since >= 0 && since < (r.step ? STEP_GAP_MS : GAP_MS));
    if (!busy) return null;
    return spend(r) ? 'busy' : 'refused';
  }
  /** The end of a press. [well]: it closed the contact (true), came to nothing though the gate was on (false), or was refused (null). */
  function over(r, f, answer, well) {
    flying.delete(r.id);
    clock.drop(f.timer);
    try {
      if (well === true) wentWell(r);
      if (well === false) inVain(r);
    } catch (e) { trouble(e); }
    f.done(answer);
  }

  /**
   * One press of [id]'s gate. [allowed]() is asked again once the Shelly has answered: true, or why not any more. [done] gets
   * {ok: true}; {why}: offline (nothing was sent), not_pressed (it may have gone through), late, busy, may_be_open, limit or
   * refused; or {gone: what allowed() said}.
   */
  function press(id, { person = null, name = null, allowed = () => true }, done) {
    const r = live(id);
    if (!r || !isOn(r)) return done({ why: 'offline' });
    let why;
    try { why = refusal(r); } catch (e) { trouble(e); why = 'offline'; }
    if (why) return done({ why });
    const f = { n: crypto.randomBytes(16).toString('base64url'), at: clock.mono(), sent: false, person, name, allowed, done };
    flying.set(id, f);
    f.timer = clock.at(PASS_MS, () => over(r, f, { why: 'offline' }, false));
    if (!send(id, 'ask', { n: f.n })) over(r, f, { why: 'offline' }, null);
  }

  function onPass(r, m) {
    const f = flying.get(r.id);
    if (!f || f.sent || m.n !== f.n) return;
    const passed = clock.mono() - f.at;
    // Too late, or a setting is wrong (the status says which): as if there were no answer.
    if (passed > PASS_MS || typeof m.pass !== 'string' || !NAME_RE.test(m.pass)) return over(r, f, { why: 'offline' }, false);
    try {
      const still = f.allowed();
      if (still !== true) return over(r, f, { gone: still }, null);
      if (r.step && m.sensor !== 'closed') {
        if (spend(r)) return over(r, f, { why: 'may_be_open' }, null);
        q.press.run(f.n, r.id, now(), f.person, f.name, 'hidden', passed);
        return over(r, f, { why: 'refused' }, null);
      }
      q.press.run(f.n, r.id, now(), f.person, f.name, null, passed);
    } catch (e) { // what can't be written down isn't sent
      trouble(e);
      return over(r, f, { why: 'offline' }, null);
    }
    f.sent = true;
    clock.drop(f.timer);
    f.timer = clock.at(DONE_MS - (clock.mono() - f.at), () => { answered(f.n, 'not_pressed', 1, null); over(r, f, { why: 'not_pressed' }, false); });
    if (!send(r.id, 'press', { n: f.n, pass: m.pass })) { answered(f.n, 'offline', 0, null); over(r, f, { why: 'offline' }, null); }
  }
  function answered(n, why, counts, took) { try { q.answered.run(why, counts, took, n); } catch (e) { trouble(e); } } // if not, it counts

  function onDone(r, m) {
    const p = typeof m.n === 'string' ? q.pressOf.get(m.n, r.id) : null;
    if (!p || (p.why !== null && p.why !== 'not_pressed')) return; // none of ours, or it has its answer
    const f = flying.get(r.id), mine = f?.n === m.n, took = mine ? Math.round(clock.mono() - f.at) : null;
    const why = m.ok === true ? 'ok' : REFUSED.has(m.why) ? m.why : 'not_pressed'; // "switch": it didn't close in time, and may yet
    const well = why === 'ok' ? true : why === 'late' || why === 'not_pressed' ? false : null;
    let say = why;
    answered(m.n, why, REFUSED.has(why) ? 0 : 1, took); // first: one that was refused doesn't count, so it doesn't make telling free
    if (mine && (why === 'busy' || why === 'may_be_open') && !mayTell(r)) {
      say = 'refused';
      if (why === 'may_be_open') answered(m.n, 'hidden', 1, took); // it takes a place, so "is it open?" can't be asked for ever
    }
    if (mine) over(r, f, why === 'ok' ? { ok: true } : { why: say }, well); // else our own answer was first: nobody waits for this one
    else if (well === true) wentWell(r);
  }

  // ---------- a status ----------
  /** Whether a closing wasn't right: nobody asked for it, it lasted too long, its end wasn't seen, or it's by a press that we never sent
   * or that the Shelly refused. */
  const odd = (r, c) => (c.many !== undefined ? c.odd > 0 : c.by === 'other' || c.ms === null || c.ms > LONG_MS || (c.by === 'app' && !q.may.get(c.id, r.id)));
  function words(r, c) {
    if (c.by === 'store') return 'its program found no list of closings and began a new one';
    if (c.from === 'its own count') return `the Shelly's own count has ${c.many} more than we were told of`;
    if (c.many !== undefined) return `told only as numbers: closings ${c.many}, faults ${c.odd}`; // a lost list is a fault too, and no closing
    const who = c.by === 'button' ? 'the button' : c.by === 'app' ? (q.may.get(c.id, r.id) ? 'a press from the app' : 'a press that we never sent, or that it had refused') : `"${plain(c.from, 20)}", nobody asked for it`;
    return `closed by ${who}${typeof c.ms === 'number' ? `, for ${(c.ms / 1000).toFixed(1)} s` : c.ms === null ? ', and its end wasn\'t seen' : ', and still closed'}`;
  }

  /** The list of closings: written down, with their alerts. Returns the names of those that are done with, and what was wrong with it. */
  function closings(r, m) {
    const t = now(), wrong = new Set(), got = [];
    const told = Array.isArray(m.list) ? m.list.slice(0, 20) : [];
    const list = told.filter((c, i) => shape(c) && told.findIndex((x) => x?.id === c.id) === i);
    if (!Array.isArray(m.list) || list.length < m.list.length) wrong.add('an entry of its list has the wrong shape');
    // One that went on when we last heard of it and isn't there: it is in a sum by now, which says whether it was right, or it went with
    // the power, and nobody saw its end.
    for (const c of q.going.all(r.id)) {
      if (list.some((x) => x.id === c.id)) continue;
      q.unseen.run(r.id, c.id);
      if (!list.some((x) => x.many > 1)) notRight(r, c.id, words(r, { id: c.id, by: c.by, from: c.source, ms: null }));
    }
    for (const c of list) {
      const had = q.closing.get(r.id, c.id), going = c.many === undefined && c.ms === undefined;
      if (!had && q.news.get(r.id, t - HOUR_MS).n >= NEW_PER_HOUR) { wrong.add('more than 100 closings in an hour'); continue; }
      q.write.run(r.id, c.id, r.heard_at, t, c.by ?? null, c.from === undefined ? null : plain(c.from, 20), c.at ?? null, c.after ?? null, c.ms ?? null, going ? 1 : 0, c.many ?? null, c.odd ?? null);
      // A gate that was never heard before has no list yet: that is as it should be, also when this status comes again.
      const first = c.by === 'store' && (had ? had.since : r.heard_at) === null;
      if (odd(r, c) && !first) notRight(r, c.id, words(r, c));
      if (!had && c.by === 'button') onButton({ box: r.id, id: c.id, at: whenOf(c, t) });
      if (!going) got.push(c.id);
    }
    if (m.closed > LONG_MS && list.length) notRight(r, list.at(-1).id, `${words(r, list.at(-1))}, for ${Math.round(m.closed / 1000)} s already`);
    return { got, wrong };
  }

  /** The states, and what has happened once. Returns what is wrong in those that can have more than one cause, which is kept with the status. */
  function states(r, m, wrong) {
    const t = now(), last = JSON.parse(r.status), had = { settings: [], battery: [], ...last?.causes };
    if (m.from > BY_GUARD_MS && (m.from !== last?.from || m.starts !== last?.starts)) once(r, 'program', 'its program had stopped and was started again');
    if (last && m.fw !== last.fw) once(r, 'firmware', `its firmware is ${plain(m.fw)} now, and was ${plain(last.fw)}`); // it may have updated itself
    if (m.bad !== null) unread.delete(r.id); else if (!unread.has(r.id)) unread.set(r.id, t);
    // What it has against what it was added with. Without the sensor that we count on, a step-by-step gate never opens from the app; and
    // where only one of the two knows that it is step-by-step, only that one keeps it from being closed when it's open.
    const other = ['sensor', 'button'].filter((x) => m[x] !== undefined && (m[x] === null) !== (r[x] === null))
      .map((x) => `it has ${m[x] === null ? `no ${x}, and was added with one` : `a ${x}, and was added without one`}`);
    const causes = {
      // Last what `boxes show` has in full, as a long text is cut: the settings' names, and the error.
      settings: [
        ...(typeof m.step === 'boolean' && m.step !== !!r.step ? [`it is ${m.step ? '' : 'not '}set up as step-by-step, and was added ${m.step ? 'without' : 'with'} --step`] : []), ...other,
        ...(m.guard === false ? ['its other program was found stopped'] : []), ...(m.stored === false ? ['its list can\'t be stored'] : []),
        ...(m.bad === null && (t - unread.get(r.id) > SILENT_MS || had.settings.includes(UNREAD)) ? [UNREAD] : []), ...wrong,
        ...(m.button === 'lost' && t - r.created >= NEW_MS ? ['its button has to be set up'] : []),
        ...(Array.isArray(m.bad) ? m.bad.slice(0, 8).map((x) => `setting ${plain(x)}`) : []), ...(typeof m.err === 'string' ? [`error: ${plain(m.err)}`] : []),
      ],
      // Low is under 20, until it is over 30; one that isn't told is as it was.
      battery: Object.keys(LOW).filter((k) => { const v = m.batteries?.[k], was = had.battery.includes(LOW[k]); return typeof v !== 'number' ? was : was ? v <= 30 : v < 20; }).map((k) => LOW[k]),
    };
    for (const kind in causes) if (causes[kind].length) causes[kind] = begins(r, kind, causes[kind], had[kind]); else ends(r, kind);
    if (m.tC > heat) begins(r, 'heat', [`over ${heat} degrees C inside the Shelly`]); else if (typeof m.tC === 'number' && m.tC < heat - 5) ends(r, 'heat');
    ends(r, 'silent');
    return causes;
  }

  function onAlive(r, m) {
    let got = [];
    try {
      const t = now(), { list, ...rest } = m; let status; // the list is in its own table
      got = all(() => { const c = closings(r, m); status = JSON.stringify({ ...rest, causes: states(r, m, c.wrong) }); q.heard.run(t, status, r.id); return c.got; });
      Object.assign(r, { heard_at: t, status });
    } catch (e) { trouble(e); } // nothing was written, so nothing is named: it all comes again
    send(r.id, 'ok', { ...(r.button !== null && { button: !!r.button }), got });
  }

  function onOnline(r, text) {
    const online = text === 'true' ? 1 : text === 'false' ? 0 : null, t = now();
    if (online === r.online) return; // the broker's kept message, again
    q.online.run(online, t, r.id);
    Object.assign(r, { online, online_at: t });
  }

  /** False when [id] has sent more than 20 messages a second. */
  function take(id) {
    const t = clock.mono(), b = buckets.get(id) ?? { tokens: UP_PER_S, at: t };
    b.tokens = Math.min(UP_PER_S, b.tokens + ((t - b.at) / 1000) * UP_PER_S);
    b.at = t;
    buckets.set(id, b);
    if (b.tokens < 1) return false;
    b.tokens--;
    return true;
  }

  const it = {
    /** A message of a box. [retain]: the broker had kept it; only `online` may be. */
    up(topic, payload, { retain = false } = {}) {
      const [, id, what] = UP_RE.exec(topic) ?? [], r = live(id);
      if (!r || payload.length > UP_MAX_BYTES || (retain && what !== 'online') || !take(id)) return;
      try {
        if (what === 'online') return onOnline(r, payload.toString());
        let m = null; try { m = JSON.parse(payload.toString()); } catch { /* below */ }
        if (!m || typeof m !== 'object' || Array.isArray(m)) return;
        ({ 'up/pass': onPass, 'up/done': onDone, 'up/alive': onAlive })[what](r, m);
      } catch (e) { trouble(e); }
    },
    /** Our own line to the broker came up, or went down. */
    line(up) { lineSince = up ? (lineSince ?? now()) : null; },
    /** Every half minute: who is connected but says nothing, and what is old enough to go. */
    tick() {
      const t = now();
      try {
        for (const r of boxes.values()) {
          if (r.ended !== null || r.online !== 1 || lineSince === null) continue;
          if (t - Math.max(r.heard_at, r.online_at, lineSince) > SILENT_MS) begins(r, 'silent', ['as far as the broker knows it is connected, but its program says nothing']);
        }
        if (t - prunedAt < HOUR_MS) return;
        prunedAt = t;
        db.prepare('delete from box_presses where at < ?').run(t - KEEP_MS);
        db.prepare('delete from box_closings where heard < ?').run(t - KEEP_MS);
        db.prepare('delete from box_alerts where seen < ?').run(t - KEEP_MS);
      } catch (e) { trouble(e); }
    },
    press,

    /** A new box. [sensor]: 'wired', 'bluetooth' or null; [button]: whether the gate has one of its own. */
    add({ id, name, step = false, sensor = null, button = false }) {
      if (!/^[0-9a-f]{16}$/.test(id) || typeof name !== 'string' || !name || ![null, 'wired', 'bluetooth'].includes(sensor)) throw new Error('a box needs an id, a name and the kind of its sensor');
      q.add.run(id, name, step ? 1 : 0, sensor, button ? 1 : null, now());
      boxes.set(id, { ...db.prepare('select * from boxes where id = ?').get(id) });
    },
    /** Nothing is sent to it or taken from it any more. Its row stays until the broker has dropped its login (forget). */
    end(id) {
      const r = live(id); if (!r) return;
      q.end.run(now(), id);
      r.ended = now();
      const f = flying.get(id); if (f) over(r, f, { why: f.sent ? 'not_pressed' : 'offline' }, null);
    },
    forget(id) {
      all(() => { for (const [t, c] of [['boxes', 'id'], ['box_presses', 'box'], ['box_closings', 'box'], ['box_alerts', 'box']]) db.prepare(`delete from ${t} where ${c} = ?`).run(id); });
      for (const m of [boxes, failed, unread, buckets]) m.delete(id);
    },
    /** A deleted person's presses stay, without the person and their name. */
    forgetPerson: (person) => { q.nobody.run(person); },
    /** Switches the gate's own button on or off: it hears of it with our next answer. False: it has none, also by its own last status. */
    button(id, on) {
      const r = live(id); if (!r || (r.button ?? JSON.parse(r.status)?.button ?? null) === null) return false;
      q.button.run(on ? 1 : 0, id);
      r.button = on ? 1 : 0;
      return true;
    },
    /** Each box, with whether it is connected and since when, and its last status. */
    list: () => [...boxes.values()].map((r) => ({ id: r.id, name: r.name, step: !!r.step, sensor: r.sensor, button: r.button === null ? null : !!r.button, ended: r.ended, connected: r.online === null ? null : !!r.online, since: r.online_at, on: r.ended === null && isOn(r), heard_at: r.heard_at, status: JSON.parse(r.status) })),
    /** The presses of the last 30 days, and the closings, the newest first. */
    presses: (id) => db.prepare('select * from box_presses where box = ? order by at desc').all(id),
    closings: (id) => db.prepare('select * from box_closings where box = ? order by rowid desc').all(id),
    /** The alerts that nobody has marked seen. */
    alerts: () => q.open.all(),
    /** Marks the open ones of one kind as seen, exactly those that it returns. */
    seen: (id, kind) => all(() => { const open = q.open.all().filter((a) => a.box === id && a.kind === kind); for (const a of open) q.seen.run(now(), a.id); return open; }),

    /** What press.mjs, gates.mjs and links.mjs ask of a home's hub (svc.mjs), answered for a box at once and from memory. */
    svc: {
      isOn: (home) => !!live(home),
      lastPong(home) {
        const r = live(home);
        return r && isOn(r) ? { hub: now(), gates: [{ key: 'gate', name: r.name, people: !r.step || r.sensor === 'wired' }], at: now() } : null;
      },
      async ping(home) { const p = it.svc.lastPong(home); if (!p) throw Object.assign(new Error('away'), { code: 'away' }); return p; },
      async stateOf(home, gate) {
        const r = live(home);
        if (!r || gate !== 'gate') return { unknownGate: true };
        if (!spend(r)) return { unavailable: true };
        const s = isOn(r) ? JSON.parse(r.status).sensor : null;
        return { state: s === 'open' || s === 'closed' ? s : 'unknown' };
      },
      press: (home, { id, person, name }, allowed) => new Promise((done) => { press(home, { person, name, allowed }, (a) => done({ id, ...a })); }),
      /** A tap that press.mjs refused as late when it came. Nothing goes to the gate; but if it's our clock that is off, nobody can open it. */
      late(home) {
        const r = live(home);
        try { if (r) inVain(r, ', the last one as it came late: the phone\'s clock or ours may be off'); } catch (e) { trouble(e); }
      },
    },
  };
  return it;
}
