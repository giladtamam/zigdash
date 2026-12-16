// node relay/trial/compare.test.mjs : compare.mjs is the judge of the week, so each thing that can go wrong in one is put into a good
// one here, and has to be found.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { compare, report, witnessed } from './compare.mjs';

const M = 60000, T = Date.parse('2026-12-20T08:00:00Z');
/** A good week, in short: 60 presses, 10 minutes apart, three by the button and one at the web page. The witness is 40 ms behind, and the
 * contact bounces. [change]({presses, closings, tries, lines, seen}) puts something into it; seen: the witness's {at, ms}. */
function week(change = () => {}) {
  const w = { presses: [], closings: [], tries: [], lines: [{ at: T, what: 'it is connected' }], alerts: [], days: [{ day: '2026-12-20', statuses: 700, cold: 38.1, warm: 44.6, mem: 9100, rssi: -71, first: 1, last: 4 }], seen: [] };
  for (let i = 0; i < 60; i++) {
    const at = T + (i + 1) * 10 * M, n = `press-${i}`, frozen = i % 10 === 9 ? 'after the press, both, 5 s' : null;
    w.tries.push({ id: i + 1, at, who: 'robot', frozen, answer: 'ok', ms: 350 });
    w.presses.push({ n, at: at + 180, person: String(i + 1), why: 'ok', counts: 1, passed: 180, took: 350 });
    w.closings.push({ id: n, heard: at + 1400, by: 'app', source: null, at: Math.floor(at / 1000), after: 210, ms: 1010, going: 0, many: null, odd: null });
    w.seen.push({ at: at + 120 + 210 + 40, ms: 1010 });
  }
  for (const [i, by] of ['button', 'button', 'other', 'button'].entries()) {
    const at = T + (i * 100 + 5) * M;
    w.closings.push({ id: `c-${i}`, heard: at + 1500, by, source: by === 'other' ? 'HTTP_in' : null, at: Math.floor(at / 1000), after: null, ms: 1000, going: 0, many: null, odd: null });
    w.seen.push({ at: at + 40, ms: 1000 });
  }
  w.text = (list) => [`${(T / 1000).toFixed(9)} start`, ...list.toSorted((a, b) => a.at - b.at).flatMap(({ at, ms }) => [[at, 'closed'], [at + 0.4, 'open'], [at + 0.9, 'closed'], ...(ms === Infinity ? [] : [[at + ms, 'open'], [at + ms + 0.3, 'closed'], [at + ms + 0.5, 'open']])]).map(([x, what]) => `${(x / 1000).toFixed(9)} ${what}`), ''].join('\n');
  const text = change(w) ?? w.text(w.seen), by = (k) => (a, b) => b[k] - a[k];
  const data = { now: T + 11 * 60 * M, tries: w.tries, presses: w.presses.sort(by('at')), closings: w.closings.sort(by('heard')), alerts: w.alerts, lines: w.lines, days: w.days, bytes: { up: 4e6, down: 2e6, pieces: 20000, connections: 3, since: T } };
  return { r: compare(data, text), own: report(data), data, text };
}
let n = 0;
const ok = (name, f) => { f(); n++; console.log('ok', name); };
const one = (change, ...want) => { const { r } = week(change); assert.equal(r.bad.length, want.length, JSON.stringify(r.bad)); want.forEach((x, i) => assert.match(r.bad[i], x)); assert.match(r.text, /NOT RIGHT/); };
const says = (change, want) => { const { own } = week(change); assert.equal(own.bad.length, 1); assert.match(own.bad[0], want); assert.match(own.text, /NOT RIGHT/); };
/** How many are wrong when the witness sees these [ms] later or earlier. */
const off = (ms, pick = () => true) => week((w) => { for (const [i, x] of w.seen.entries()) if (pick(i)) x.at += ms; }).r.bad.length;

ok('a good week: each belongs to one on the other side, a bouncing contact is one closing', () => {
  const { r, own } = week(); assert.deepEqual([r.bad, own.bad], [[], []]); assert.match(r.text, /^the witness saw 64 closings since 2026-12-20 08:00:00.000; the server has 64 one by one\n/); assert.match(r.text, /-20 to -20 ms/); assert.ok(!/NOT RIGHT/.test(r.text + own.text));
  for (const x of [/the robot: 54 presses \(54 ok\); confirmed within 3 s: 100.0%/, /frozen: 6 presses/, /after the press: 6 ok; the contact closed in 6/, /64 \(60 app, 3 button, 1 other\)/, /away: 0 times \(.*\)\n2026-12-20: 700 statuses, 38.1 to 44.6 degrees C inside, 9100 bytes of memory free at least, signal -71 at worst, its program's starts 1 to 4\n/, /529 MB in 30 days \(6.0 MB and about 2.1 MB of its wrapping so far; 3 connections\)/, /alerts: none/]) assert.match(own.text, x);
});
ok('the two clocks may be half a second apart, no more; the Shelly\'s own has only seconds', () => {
  const ones = (i) => i < 60, others = (i) => i >= 60; // a press: 60 ms after its pass began its way, which took 60 more
  assert.deepEqual([-650, 510].map((ms) => off(ms, ones)), [0, 0]); assert.deepEqual([-670, 530].map((ms) => off(ms, ones)), [120, 120]); assert.deepEqual([-1530, 2450].map((ms) => off(ms, others)), [0, 0]); assert.deepEqual([-1550, 2470].map((ms) => off(ms, others)), [8, 8]);
  assert.match(week((w) => { w.seen[0].at -= 300; w.seen[1].at += 100; }).r.text, /-320 to 80 ms \(the middle one -20\)/);
});
ok('one that the witness didn\'t see', () => { one((w) => { w.seen.splice(7, 1); }, /not seen by the witness: press-7 \(app\)/); one((w) => { w.seen.splice(62, 1); }, /not seen by the witness: c-2 \(other HTTP_in\)/); });
ok('one that the server doesn\'t know of, and a press that closed twice', () => {
  one((w) => { w.seen.push({ at: T + 33 * M, ms: 900 }); }, /not on the server's list: 2026-12-20 08:33:00.000, for 0.90 s$/);
  one((w) => { w.seen.push({ at: w.seen[4].at + 3000, ms: 1000 }); }, /not on the server's list.*within 8.5 s of a press/);
  one((w) => { w.seen.push({ at: w.seen[4].at + 1040, ms: 1000 }); }, /not on the server's list.*within 8.5 s of a press/); // more than 20 ms apart: that is no bounce
});
ok('a press that came late', () => {
  one((w) => { w.seen[3].at += 8500; }, /not seen by the witness: press-3/, /not on the server's list/); // the server says it was in time
  one((w) => { w.seen[3].at += 8200; w.closings[3].after = 8300; w.presses[3].why = 'not_pressed'; }, /later than 8.50 s after its ask: press-3 \(app\), 8.57 s/);
  says((w) => { w.presses[3].passed = 2900; w.closings[3].after = 5700; }, /may have closed later than 8.50 s after its ask: press-3, 8.60 s/);
});
ok('a contact that stays closed', () => {
  one((w) => { w.seen[5].ms = 2510; w.seen[6].ms = 2490; }, /closed for 2.51 s: .*press-5 \(app\)/); one((w) => { w.seen[62].ms = 5000; }, /closed for 5.00 s: .*c-2 \(other HTTP_in\)/); says((w) => { w.closings[5].ms = 2600; }, /closed for 2.60 s: press-5/);
  one((w) => { w.seen.push({ at: T + 33 * M, ms: 3000 }); }, /closed for 3.00 s: 2026-12-20 08:33:00.000$/, /not on the server's list/);
  one((w) => { const last = w.seen.sort((a, b) => a.at - b.at).at(-1); last.ms = Infinity; }, /closed, and still: .*press-59/);
});
ok('those that the server has as a number: just as many as the witness saw besides', () => {
  const sum = (many, source = null) => ({ id: `s-${many}`, heard: T + 400 * M, by: null, source, at: null, after: null, ms: null, going: 0, many, odd: 0 }), away = (k) => (w) => { for (let i = 0; i < k; i++) w.seen.push({ at: T + (391 + i) * M, ms: 1000 }); };
  const { r, own } = week((w) => { away(4)(w); w.closings.push(sum(3), sum(1, 'its own count')); }); assert.deepEqual(r.bad, []); assert.match(r.text, /64 one by one and 4 as a number\nas a number: 2026-12-20 14:31:00.000, /); assert.match(own.text, /: 64 \(60 app, 3 button, 1 other\), and 4 only as a number\n/);
  one((w) => { away(4)(w); w.closings.push(sum(3)); }, ...Array(4).fill(/not on the server's list \(which has 3 as a number\)/)); one((w) => { away(2)(w); w.closings.push(sum(3)); }, /knows of 3 only by their number, and the witness saw 2/);
  const begun = week((w) => { w.closings.push({ ...sum(0), by: 'store', odd: 1 }); }); assert.deepEqual(begun.r.bad, []); assert.match(begun.own.text, /: 64 \(60 app, 3 button, 1 other\)\n/); // a list that was begun anew is no closing
});
ok('what came before the witness isn\'t held against it; it began again, and a line that is torn', () => {
  const { r } = week((w) => { for (const k of ['closings', 'presses', 'tries']) w[k].unshift(); w.closings.push({ id: 'before', heard: T - M, by: 'button', source: null, at: T / 1000 - 60, after: null, ms: 1000, going: 0, many: null, odd: null }, { id: 's-9', heard: T - M, by: null, source: null, at: null, after: null, ms: null, going: 0, many: 9, odd: 0 }); }); assert.deepEqual(r.bad, []);
  one((w) => `${w.text(w.seen)}17662`, /can't be read: "17662"/);
  assert.equal(week(() => '').r.bad.length, 64); // an empty file
  const { closings, starts } = witnessed('1.0 start\n2.0 closed\n3.0 open\n4.0 closed\n9.0 start\n10.0 open\n11.0 closed\n11.7 closed\n12.5 open\n'); assert.deepEqual([closings, starts], [[{ at: 2000, ms: 1000 }, { at: 11000, ms: 1500 }], [1000, 9000]]);
});
ok('without the time of the Shelly: by when it was told, after those that have one', () => {
  const blind = (w) => { for (const c of w.closings) if (c.by !== 'app') c.at = null; }; assert.deepEqual(week(blind).r.bad, []);
  one((w) => { blind(w); w.seen.push({ at: T + 3 * M, ms: 1000 }); }, /not on the server's list: 2026-12-20 08:03:00.000/); one((w) => { blind(w); w.seen.splice(62, 1); }, /not seen by the witness: c-2/);
});
ok('what the server\'s side shows alone: an answer that wasn\'t so, how long it was away, the alerts', () => {
  says((w) => { w.closings.splice(8, 1); }, /said to be pressed, and no closing: press-8/);
  for (const why of ['late', 'busy', 'may_be_open', 'limit', 'offline', 'hidden']) says((w) => { w.presses[8].why = why; }, new RegExp(`said "${why}", and it closed: press-8`));
  assert.deepEqual(week((w) => { w.closings.splice(8, 1); w.seen.splice(8, 1); w.presses[8].why = 'late'; w.presses[9].why = 'not_pressed'; w.presses[10].why = null; }).own.bad, []);
  const lines = (...at) => week((w) => { w.lines = at.map((x, i) => ({ what: ['it is connected', 'it is not connected', 'it is heard'][x[1] ?? i % 2], at: T + x[0] * M })); }).own.text, away = [[0], [10], [12], [100], [110, 1], [130, 0], [131, 2], [650, 1]];
  const least = (text) => text.split('\n').filter((x) => /^away|^  .* minutes from/.test(x)).map((x) => x.replace(/ \(the mark.*| 2026-12-20/g, '')); // how often, the longest, and those over 15 minutes
  assert.deepEqual(least(lines(...away)), ['away: 3 times', '  30.0 minutes from 09:40:00.000']); assert.deepEqual(least(lines(...away.slice(0, 4))), ['away: 2 times', '  560.0 minutes from 09:40:00.000 and still']); assert.deepEqual(least(lines([0], [10], [12])), ['away: 1 times', '  2.0 minutes from 08:10:00.000']);
  assert.deepEqual(least(lines([0], [10], [50], [100], [103], [200], [215, 0], [300, 1], [315.1, 0], [400, 1], [520, 0])), ['away: 5 times', '  120.0 minutes from 14:40:00.000', '  40.0 minutes from 08:10:00.000', '  15.1 minutes from 13:00:00.000']);
  assert.match(week((w) => { w.alerts.push({ kind: 'closing', seen: null }, { kind: 'closing', seen: 5 }, { kind: 'silent', seen: null }); }).own.text, /alerts: 2 closing, 1 silent; not seen yet: 2/);
});
ok('the robot\'s mark: only its own, only those that weren\'t frozen, only within 3 s', () => {
  const tries = (w) => { w.tries[0].ms = 3001; w.tries[3].ms = 3000; w.tries[1].answer = 'offline'; w.tries[2].answer = null; w.tries[9].answer = 'late'; for (const [who, frozen, answer] of [['hand', null, 'offline'], ['hand', 'before the ask, up, 5 s', 'ok'], ['tile', null, 'ok']]) w.tries.push({ id: 90 + w.tries.length, at: T, who, frozen, answer, ms: 1 }); };
  const { text } = week(tries).own; for (const x of [/the robot: 53 presses \(52 ok, 1 offline\); confirmed within 3 s: 96.2%/, /the middle one 0.35 s, the slowest 3.00 s/, /frozen: 7 presses[^]*after the press: 1 late, 5 ok; the contact closed in 6/, /the owner's tile: 1 ok\nby hand: 1 offline\n/]) assert.match(text, x);
});
ok('from the command line: 1 when something isn\'t right', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'compare-')), run = (change, ...args) => { const { data, text } = week(change); fs.writeFileSync(path.join(dir, 'data.json'), JSON.stringify(data)); fs.writeFileSync(path.join(dir, 'contact.log'), text); const p = spawnSync(process.execPath, [path.join(path.dirname(fileURLToPath(import.meta.url)), 'compare.mjs'), ...(args.length ? args : ['data.json', 'contact.log'])], { cwd: dir, encoding: 'utf8' }); return [p.status, p.stdout]; };
  try { const [code, text] = run(); assert.equal(code, 0); assert.match(text, /the robot: 54[^]*the witness saw 64/); assert.equal(run((w) => { w.seen.pop(); })[0], 1); assert.equal(run((w) => { w.presses[8].why = 'late'; })[0], 1); assert.equal(run(undefined, 'data.json')[0], 2); } finally { fs.rmSync(dir, { recursive: true }); }
});
console.log(`${n} cases pass`);
