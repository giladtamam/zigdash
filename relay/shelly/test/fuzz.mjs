// node relay/shelly/test/fuzz.mjs [seed] [rounds] : random days at a gate, with someone who records the button and plays it back.
// The first program runs as it is built, with its own statuses, beats and timers.
// Besides presses: power cuts, also while the contact is closed and some so soon after a write that it didn't last; the program
// stopping and started again while the Shelly goes on; a running time that starts over; settings going wrong; a command that
// fails; changes of the contact that the Shelly doesn't tell; a contact that follows its command late, that sticks, or that
// something else closes, also while the program is down; a Shelly with a count of its own, kept through a power cut, in part or
// not at all, and one without; a store that is spoiled or can't be written; statuses and answers that get lost; a line that breaks
// and comes back. What the docs leave open (subscriptions, timers) is one way or the other for each round. Not in it: the guard
// (run.mjs has its cases), and a lost write of the button's number (whether the store lasts is found out on the desk).
// Checked after every step, in real time:
// - for the app the contact closes only by the last pass, once, within 5 s, after the waits, and on a step-by-step gate only
//   while the sensor reads closed; at most 20 times an hour each since the last start;
// - a press of the button closes it once at most, ever; and a genuine press that nothing forbids does close it;
// - at each status that gets through: the server has every closing the program knew of, with who and how long or in a sum, unless
//   it went with the power before it got through; what came untold is found by the Shelly's own count; an alert is open for each
//   that wasn't right, and for no other; and for each new list, but not for that of a gate never heard before.
import assert from 'node:assert/strict';
import { clean, device, listener, lose, seal, single, status as battery } from './fake.mjs';

let x = Number(process.argv[2] || 1) | 0; // mulberry32: every seed its own days, none repeated
const rnd = () => { x = (x + 0x6d2b79f5) | 0; let t = Math.imul(x ^ (x >>> 15), 1 | x); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const pick = (a) => a[Math.floor(rnd() * a.length)];
const n = { steps: 0, app: 0, button: 0, other: 0, odd: 0, sums: 0, counted: 0, lost: 0, replays: 0, cuts: 0, starts: 0, jumps: 0, spoiled: 0, genuine: 0, full: 0, held: 0, again: 0 };

for (let round = 0; round < Number(process.argv[3] || 300); round++) {
  const STEP = rnd() < 0.5, wait = STEP ? 60000 : 3000;
  const told = pick(['before', 'after']), layers = pick([3, 3, 2, 1]), link = pick([0.5, 0.15, 0.01]); // link: how often a status gets through
  const busy = rnd() < 0.3, waits = busy ? [100, 900, 3000, 3100, 5001, 20000] : [0, 1, 100, 900, 2000, 2999, 3000, 4999, 5001, 20000, 61000, 400000]; // busy: many presses, few restarts
  const forgets = pick([0, 0, 0.3, 1]); // how often the Shelly doesn't tell of a change of one of our own presses
  const lag = pick([0, 0, 0, 30, 400]);  // the contact closes this long after the command was answered
  const store = new Map(), book = { closings: [], made: [], sums: new Map() }, all = book.closings, own = pick([null, { n: 7, lasts: true }, { n: 0, lasts: false }, { n: 900, lasts: true, late: true }]); // late: a power cut can cost it its last few
  const open = { second: pick(['adds', 'replaces', 'refuses']), keeps: rnd() < 0.5, twice: rnd() < 0.3, frees: pick(['before', 'after']), numbers: rnd() < 0.5 }; // what the docs leave open
  const start = () => device({ STEP, store, book, own, settled: false, told, layers, lag, t: Math.floor(rnd() * 5000), drops: (on, who) => who.by !== 'other' && rnd() < forgets, ...open });
  let d = start();
  let real = 0, life = 0, number = 0, id = Math.floor(rnd() * 256), press = 0, off = false, right = true;
  let longer = -1e9; // a press may have to wait longer than it must, counted from then; never shorter
  let closings = [{ at: 0, by: 'start' }]; // since the last start, in real time
  let counted = [];                        // the same, as the program may count them after its counter started over
  const passes = [], recorded = [], closedBy = new Map(), server = listener();
  const pass = (ms) => { d.pass(ms); real += ms; };
  const settle = () => { if (lag || forgets) pass(600); }; // half a second after a press the program has seen its closing, however late or untold

  // ---- the closings: the real ones (all) against what the server has
  const chain = (r) => { const ids = [r.id]; for (const i of ids) for (const s of book.sums.get(i) || []) if (!ids.includes(s)) ids.push(s); return ids; }; // its entry, and the sums that went into
  const wrong = (r) => r.by === 'other' || r.found || (!r.doubt && (r.cut || r.ms > 2500)); // found: only as a number, by the Shelly's own count
  const look = layers === 2 ? 1000 : 500; // how long after an end that wasn't told the program looks: 0.5, 1.5 and 3 s after a press
  const nearly = (r) => r.by !== 'other' && r.ms + (layers === 2 && r.dropped ? look : lag) > 2500; // a press counts from its command, so one of nearly 2.5 s may be told as over it
  const could = (r) => wrong(r) || nearly(r) || r.doubt;  // doubt: its end went with the power or a spoiled store, while the server knew of it, alone or in a sum
  let fresh = null; // the new lists in the first status that got through
  const check = () => {
    const rest = d.run('!isClosed && time() - when.moved >= 3000');
    const inRow = new Map(), news = new Map(); // row id: the real ones it stands for; how many new stores
    for (const m of book.made) if (!m.gone) { const ids = chain(m).filter((i) => server.rows.has(i)); assert.ok(ids.length, 'each new store'); for (const i of ids) news.set(i, (news.get(i) || 0) + 1); }
    for (const r of all) {
      if (r.gone) continue;
      if (!r.id) { assert.ok(!own || !rest, 'the count of its own finds what it was not told of'); continue; }
      const ids = chain(r).filter((i) => server.rows.has(i));
      assert.ok(ids.length, 'every closing');
      for (const i of ids) inRow.set(i, [...(inRow.get(i) || []), r]);
      assert.ok(!wrong(r) || ids.some((i) => server.alerts.has(i)), 'an alert for each that was not right');
    }
    for (const row of server.rows.values()) {
      if (row.by === 'store') { assert.equal(server.alerts.has(row.id), !fresh.has(row.id), 'a new list is told, but not of a gate that was never heard'); continue; }
      const rs = inRow.get(row.id) || [];
      if (row.many !== undefined) { const bad = (f) => rs.filter(f).length + (news.get(row.id) || 0), twice = book.twice || 0; assert.ok(rs.length <= row.many && row.many <= rs.length + twice && bad(wrong) <= row.odd && row.odd <= bad(could) + twice, `a sum that is wrong: ${JSON.stringify([row, rs, twice])}`); continue; }
      const [r] = rs; assert.equal(rs.length, 1, 'one row, one closing'); assert.equal(row.by, r.by); if (r.by === 'app') assert.equal(row.id, r.n);
      if (row.ms === undefined) assert.equal(r, all.findLast((c) => c.id), 'only the one going on has no length');
      else if (row.ms === null) assert.ok(r.cut || r.doubt || row.unknown, `no length, but its end was seen: ${JSON.stringify([row, r])}`);
      else if (r.by !== 'other') assert.ok(row.ms >= r.ms && row.ms <= r.ms + look, `the length of a press: ${JSON.stringify([row, r])}`);
      else if (r.late) assert.ok(r.dropped || row.ms <= r.ms); else if (r.dropped) assert.ok(row.ms >= r.ms && row.ms <= Math.max(1500, r.ms + 500)); else assert.equal(row.ms, r.ms);
      if (!row.unknown && !(r.doubt && row.ms === null) && (wrong(r) || !nearly(r))) assert.equal(server.alerts.has(row.id), wrong(r) || row.ms > 2500, `an alert only for one that was not right: ${JSON.stringify([row, r])}`);
    }
  };
  const status = () => { const answer = server.hear(d.closings()); fresh ??= new Set([...server.rows.values()].filter((r) => r.by === 'store').map((r) => r.id)); check(); if (rnd() < 0.7) d.ok(answer); }; // or the answer is lost
  const inStore = () => { try { const k = JSON.parse(store.get('closings')); return Array.isArray(k.list) && typeof k.starts === 'number' ? k.list : null; } catch { return null; } }; // null: spoiled
  /** What a start finds in the store. What is neither there nor at the server has gone with the power; the Shelly's own count may find it. */
  const left = () => {
    const there = new Map((inStore() || []).map((c) => [c.id, c]));
    const alive = (i) => chain({ id: i }).some((k) => there.has(k) || server.rows.has(k));
    const lasting = [...book.sums].map(([i, sums]) => [i, sums.filter(alive)]); book.sums.clear();
    for (const [i, sums] of lasting) if (sums.length) book.sums.set(i, sums);
    for (const m of book.made) if (!alive(m.id)) m.gone = true;
    for (const r of all) {
      if (!r.id || r.gone) continue;
      const ids = chain(r), kept = there.get(r.id), row = server.rows.get(r.id);
      const ended = ids.map((i) => server.rows.get(i)).some((w) => w && (w.many !== undefined || typeof w.ms === 'number')); // the server has its end
      if (ids.some((i) => there.has(i))) { if (kept && kept.many === undefined && kept.ms === undefined) { if (ended) r.doubt = true; else r.cut = true; } }
      else if (!ids.some((i) => server.rows.has(i))) { r.id = undefined; r.lost = true; r.late = r.cut = r.found = false; n.lost++; }
      else if (row && row.many === undefined && row.ms === undefined) { r.doubt = true; r.cut = false; }
    }
  };
  const again = () => { life++; closings = [{ at: real, by: 'start' }]; counted = []; };
  const restart = () => { // a power cut: the contact opens, and nobody sees when
    n.cuts++; d.stop(); d.contact = false; store.fails = null;
    if (rnd() < 0.5) lose(store, 'closings', d.now()); // what was written in the last second doesn't last
    left();
    if (own?.late) own.n -= Math.floor(rnd() * 4);
    if (!own || !own.lasts || own.late || !inStore()) for (const r of all) if (!r.id) r.gone = true; // nothing can be relied on to find these any more
    d = start(); right = true; again(); // a new stand-in has the right settings
  };

  // ---- presses
  const closed = (by, at = real) => { closings.push({ at, by }); counted.push({ at, by }); n[by]++; };
  const sinceLast = () => real - closings.at(-1).at;
  const hear = (p, who) => {
    const before = sinceLast(), times = d.hear(p);
    assert.ok(times <= 1);
    if (!times) return false;
    closedBy.set(who, (closedBy.get(who) || 0) + 1);
    assert.equal(closedBy.get(who), 1, `press ${who} closed the contact twice`);
    assert.ok(before >= 3000, 'too soon for the button'); assert.ok(!off, 'switched off'); assert.ok(right, 'wrong settings');
    closed('button');
    return true;
  };
  for (let step = 0; step < 250; step++) {
    n.steps++;
    pass(pick(waits));
    d.sensor = pick(['closed', 'closed', 'open', 'unknown']);
    const what = rnd();
    if (what < 0.28) { const k = `n${step}`, p = d.ask(k).pass; if (right) passes.push({ n: k, pass: p, at: real, life }); else assert.equal(p, undefined); }
    else if (what < 0.5 && passes.length) {
      const p = rnd() < 0.7 ? passes.at(-1) : pick(passes), before = sinceLast(), ons = d.ons, was = d.contact, at = real, from = d.sent.length;
      d.broken = rnd() < 0.03; d.press(p.n, p.pass); if (d.broken) longer = real; d.broken = false; settle(); const r = d.sent.slice(from).at(-1)?.[1];
      if (!r) { assert.ok(p.used && p === passes.at(-1) && p.life === life && d.ons === ons, 'only the same press again has no answer'); n.again++; } else if (d.ons > ons) {
        assert.equal(p, passes.at(-1), 'only the last pass'); assert.equal(p.life, life, 'a pass from before'); assert.ok(at - p.at <= 5000, 'fresh');
        assert.ok(!p.used, 'once'); p.used = true; assert.equal(r.ok, true); assert.ok(before >= wait, 'too soon for the app'); if (STEP) assert.equal(d.sensor, 'closed');
        assert.ok(right, 'wrong settings'); closed('app', at);
      } else assert.ok(r.why, was ? 'held closed: not pressed' : 'refused');
      if (r) assert.equal(r.n, p.n); if (r?.why) p.used = p === passes.at(-1) || p.used;
    } else if (what < 0.73) { // a genuine press: 1 to 40 packets on the air within 1.5 s, each recorded by someone, some heard
      press++; id = (id + 1) & 255;
      const open = sinceLast() >= 3000 && real - longer >= 3000 && !d.contact && !off && right && counted.filter((c) => c.by === 'button' && real - c.at < 3600000).length < 20;
      const many = 1 + Math.floor(rnd() * 40), same = rnd() < 0.5; let heard = false, opened = false;
      for (let i = 0; i < many; i++) {
        if (!same || !i) number++;
        const p = single(id, number);
        if (i < 3 || rnd() < 0.2) recorded.push({ p, press });
        if (rnd() < 0.25) { heard = true; if (hear(p, press)) opened = true; }
        pass(Math.floor(1500 / many));
      }
      settle();
      if (heard && open) { assert.ok(opened, 'a genuine press must open'); n.genuine++; }
    } else if (what < 0.78) { number++; if (rnd() < 0.5) id = (id + 1) & 255; const p = rnd() < 0.7 ? battery(id, number) : seal('0164', number); if (rnd() < 0.7) assert.equal(d.hear(p), 0); }
    else if (what < 0.89 && recorded.length) { // played back, often a recent one and often right after a restart
      if (rnd() < (busy ? 0.01 : 0.3)) restart();
      pass(pick([0, 3000, 61000]));
      const r = rnd() < 0.6 ? recorded.at(-1 - Math.floor(rnd() * Math.min(8, recorded.length))) : pick(recorded);
      n.replays++; hear(r.p, r.press); settle();
    } else if (what < 0.91) { if (!busy || rnd() < 0.1) restart(); }
    else if (what < 0.93) { // the program stops and is started again; the Shelly goes on, and something may close the contact meanwhile
      if (busy && rnd() > 0.1) continue;
      n.starts++; d.stop(); store.fails = null; left();
      if (!own) for (const r of all) if (!r.id) r.gone = true;
      if (rnd() < 0.4) { pass(3000); if (!d.contact) { d.who = { by: 'other' }; d.move(true, 'HTTP_in'); n.other++; pass(pick([100, 3000])); if (!own) all.at(-1).gone = true; if (rnd() < 0.5) d.move(false, 'HTTP_in'); } }
      pass(pick([0, 100, 30000]));
      if (d.contact && all.at(-1).gone) all.at(-1).gone = false; // still closed at the start: that is seen
      d.start(); again(); if (d.contact) { pass(pick([0, 2000, 70000])); d.closings(); pass(3000); d.closings(); longer = real; }
    } else if (what < 0.94 && (!busy || rnd() < 0.1)) { n.spoiled++; store.set('closings', pick(['x', '', '{}', '{"list":7,"starts":1}'])); store.log = []; restart(); } // the next start makes a new one
    else if (what < 0.955) { // its counter starts over (it takes weeks to fill); the program looks at it every minute
      if (d.t > 120000) { if (rnd() < 0.5) d.run('time()'); const gap = d.t - d.run('seen'); if (gap && d.run('isClosed')) continue; n.jumps++; life++; d.jump(Math.floor(rnd() * 50)); d.run('time()'); counted = counted.map((c) => ({ ...c, at: c.at + gap })); longer = real; }
    } else if (what < 0.965) { // something else closes it, for a second or for longer, and meanwhile both kinds of press come
      if (!d.contact && !d.run('isClosed')) { // an end it wasn't told of and hasn't seen yet would hide this one, which is known
        const before = closings.length; closed('other');
        if (rnd() < 0.5) { d.strange(); real += 1000; } else {
          d.who = { by: 'other' }; d.deaf = rnd() < 0.3; d.move(true, 'HTTP_in')(); const unseen = d.deaf; pass(pick([100, 2600, 3100, 10000]));
          if (unseen) { closings.splice(before, 1); counted.pop(); } // the waits don't know of it
          if (d.contact && !unseen) { // the OFF of a press just before may have opened it
            const k = `h${step}`, p = d.ask(k).pass; if (right) passes.push({ n: k, pass: p, at: real, life, used: true });
            assert.ok(d.press(k, p).why); number++; id = (id + 1) & 255; assert.equal(d.hear(single(id, number)), 0); n.held++;
          }
          d.move(false, 'HTTP_in')(); d.deaf = false; longer = real;
          if (unseen && !all.at(-1).id && !own) all.at(-1).gone = true; // it came and went, and nothing can tell
        }
      }
    }
    else if (what < 0.97) { d.stuck = true; pass(pick([4000, 70000])); if (rnd() < 0.5) d.closings(); d.stuck = false; d.closings(); pass(3000); if (d.contact) { d.closings(); } longer = real; }
    else if (what < 0.975) { store.fails = { k: 'closings', how: pick(['loud', 'silent']) }; } // until the next start
    else if (what < 0.977) { d.s.disconnect(); pass(pick([0, 100, 30000])); d.s.connect(); }
    else if (what < 0.981) { right = !right; d.settings(right); }
    else if (what < 0.99) { off = !off; d.ok({ button: !off }); }
    else { const away = 200 + Math.floor(rnd() * 120); number += away; id = (id + away) & 255; pass(3600000); } // away for days
    if (rnd() < link) status();
    for (const by of ['app', 'button']) { const mine = closings.filter((c) => c.by === by && real - c.at < 3600000).length; assert.ok(mine <= 20, '20 an hour'); if (mine === 20) n.full++; }
  }
  pass(10000); status(); pass(10000); status(); clean();
  n.odd += server.alerts.size; for (const r of server.rows.values()) { if (r.from === 'its own count') n.counted += r.many; else if (r.many > 1) n.sums++; }
}
console.log(`${n.steps} steps: ${n.app} closings by the app, ${n.button} by the button, ${n.other} by something else (${n.held} held through both kinds of press); ${n.odd} alerts, ${n.sums} sums, ${n.counted} found only by the Shelly's own count, ${n.lost} gone with the power; ${n.replays} replays, ${n.cuts} power cuts, ${n.starts} starts of the program alone, ${n.spoiled} spoiled stores, ${n.jumps} counters starting over; ${n.genuine} genuine presses that had to open; ${n.again} times the same press from the app again; the 20 an hour reached at ${n.full} steps. No rule broken.`);
