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
/** A good week, in short: 60 presses, 10 minutes apart, three by the button and one at the web page, each noted as ours. The witness is
 * 40 ms behind, and the contact bounces. [change]({presses, closings, tries, lines, alerts, hands, seen}) puts something into it; seen:
 * the witness's {at, ms}. */
function week(change = () => {}) {
  const w = { presses: [], closings: [], tries: [], lines: [{ at: T, what: 'it is connected' }], alerts: [], hands: [], days: [{ day: '2026-12-20', statuses: 700, cold: 38.1, warm: 44.6, mem: 9100, rssi: -71, first: 1, last: 4 }], seen: [] };
  for (let i = 0; i < 60; i++) {
    const at = T + (i + 1) * 10 * M, n = `press-${i}`, frozen = i % 10 === 9 ? 'after the press, both, 5 s' : null;
    w.tries.push({ id: i + 1, at, who: 'robot', frozen, answer: 'ok', ms: 350 });
    w.presses.push({ n, at: at + 180, person: String(i + 1), why: 'ok', counts: 1, passed: 180, took: 350 });
    w.closings.push({ id: n, since: at - 20000, heard: at + 1400, by: 'app', source: null, at: Math.floor(at / 1000), after: 210, ms: 1010, going: 0, many: null, odd: null });
    w.seen.push({ at: at + 120 + 210 + 40, ms: 1010 });
  }
  for (const [i, by] of ['button', 'button', 'other', 'button'].entries()) {
    const at = T + (i * 100 + 5) * M;
    w.closings.push({ id: `c-${i}`, since: at - 20000, heard: at + 1500, by, source: by === 'other' ? 'HTTP_in' : null, at: Math.floor(at / 1000), after: null, ms: 1000, going: 0, many: null, odd: null });
    w.seen.push({ at: at + 40, ms: 1000 }); w.hands.push({ at: at - M, until: at + M, what: by === 'other' ? 'its web page' : 'the button' });
    if (by === 'other') w.alerts.push({ kind: 'closing', closing: `c-${i}`, text: 'closed by "HTTP_in"', began: at + 1500, seen: null });
  }
  w.text = (list) => [`${(T / 1000).toFixed(9)} start`, ...list.toSorted((a, b) => a.at - b.at).flatMap(({ at, ms }) => [[at, 'closed'], [at + 0.4, 'open'], [at + 0.9, 'closed'], ...(ms === Infinity ? [] : [[at + ms, 'open'], [at + ms + 0.3, 'closed'], [at + ms + 0.5, 'open']])]).map(([x, what]) => `${(x / 1000).toFixed(9)} ${what}`), ''].join('\n');
  const text = change(w) ?? w.text(w.seen), by = (k) => (a, b) => b[k] - a[k];
  const data = { now: T + 11 * 60 * M, tries: w.tries, presses: w.presses.sort(by('at')), closings: w.closings.sort(by('heard')), alerts: w.alerts, hands: w.hands, lines: w.lines, days: w.days, bytes: { up: 4e6, down: 2e6, pieces: 20000, connections: 3, since: T } };
  const r = compare(data, text); assert.deepEqual(compare({ ...data, closings: data.closings.toReversed(), presses: data.presses.toReversed() }, text).bad.sort(), r.bad.toSorted(), 'in any order');
  return { r, own: report(data), data, text };
}
let n = 0;
const ok = (name, f) => { f(); n++; console.log('ok', name); };
const one = (change, ...want) => { const { r } = week(change); assert.equal(r.bad.length, want.length, JSON.stringify(r.bad)); want.forEach((x, i) => assert.match(r.bad[i], x)); assert.match(r.text, /NOT RIGHT/); };
const says = (change, ...want) => { const { own } = week(change); assert.equal(own.bad.length, want.length, JSON.stringify(own.bad)); want.forEach((x, i) => assert.match(own.bad[i], x)); if (want.length) assert.match(own.text, /NOT RIGHT/); };
/** A closing that the server has, with its alert; [o]: what is different in it. It belongs to no press, and nobody has noted it. */
const extra = (w, o, alert = true) => { const c = { id: 'x-1', since: T + 32 * M, heard: T + 33 * M + 900, by: 'other', source: 'input', at: (T + 33 * M) / 1000, after: null, ms: 1000, going: 0, many: null, odd: null, ...o }; w.closings.push(c); if (alert) w.alerts.push({ kind: 'closing', closing: c.id, text: 'x', began: c.heard, seen: null }); return c; };
const noted = (w, from, minutes) => { w.hands.push({ at: T + from * M, until: T + (from + minutes) * M, what: 'ours' }); };
/** How many are wrong when the witness sees these [ms] later or earlier. */
const off = (ms, pick = () => true) => week((w) => { for (const [i, x] of w.seen.entries()) if (pick(i)) x.at += ms; }).r.bad.length;

ok('a good week: each belongs to one on the other side, a bouncing contact is one closing', () => {
  const { r, own } = week(); assert.deepEqual([r.bad, own.bad], [[], []]); assert.match(r.text, /^the witness saw 64 closings since 2026-12-20 08:00:00.000; the server has 64 one by one\n/); assert.match(r.text, /-20 to -20 ms/); assert.ok(!/NOT RIGHT/.test(r.text + own.text));
  for (const x of [/the robot: 54 presses \(54 ok\); confirmed within 3 s: 100.0%/, /frozen: 6 presses/, /after the press: 6 ok; the contact closed in 6/, /64 \(60 app, 3 button, 1 other\)/, /away: 0 times\nby our hand, 2026-12-20 08:04 to 08:06, the button: closings 1 button\n[^]*11:24 to 11:26, its web page: closings 1 other\n[^]*\n2026-12-20: 700 statuses, 38.1 to 44.6 degrees C inside, 9100 bytes of memory free at least, signal -71 at worst, its program's starts 1 to 4\n/, /529 MB in 30 days \(6.0 MB and about 2.1 MB of its wrapping since 2026-12-20 08:00; 3 connections\)/, /alerts: 1 closing; not seen yet: 1\nnothing here that we can't explain$/]) assert.match(own.text, x);
  assert.match(week((w) => { w.alerts.length = 0; w.closings.splice(62, 1); w.seen.splice(62, 1); }).own.text, /alerts: none/);
  const none = { tries: [], presses: [], closings: [], alerts: [], hands: [], lines: [], days: [], now: T + M, bytes: { up: 0, down: 0, pieces: 0, connections: 0, since: T } }; // before anything has come
  assert.equal(report(none).text.replace(/\ndata: .*/, ''), 'the robot: 0 presses (none); confirmed within 3 s: -% (the mark: 98%)\nclosings on the list: 0 (none)\naway: 0 times\nalerts: none\nnothing here that we can\'t explain');
  assert.equal(compare(none, '').text, 'the witness saw 0 closings; the server has 0 one by one\neach closing belongs to one on the other side, none late, none long');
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
  one((w) => { w.seen[5].ms = 2510; w.seen[6].ms = 2490; }, /closed for 2.51 s: .*press-5 \(app\)/); one((w) => { w.seen[62].ms = 5000; }, /closed for 5.00 s: .*c-2 \(other HTTP_in\)/); says((w) => { w.closings[5].ms = 2600; w.alerts.push({ kind: 'closing', closing: 'press-5', began: T }); }, /closed for 2.60 s: press-5/);
  one((w) => { w.seen.push({ at: T + 33 * M, ms: 3000 }); }, /closed for 3.00 s: 2026-12-20 08:33:00.000$/, /not on the server's list/);
  one((w) => { const last = w.seen.sort((a, b) => a.at - b.at).at(-1); last.ms = Infinity; }, /closed, and still: .*press-59/);
});
ok('a closing that the witness saw too, and that nobody asked for: at night, or a second one right after a press', () => {
  for (const at of [T + 33 * M, T + 34 * M, T + 10 * M + 1600 + 330]) { const add = (w) => { extra(w, { at: Math.floor(at / 1000), heard: at + 900 }); w.seen.push({ at, ms: 1000 }); }; assert.deepEqual(week(add).r.bad, [], 'both sides have it'); says(add, /^nobody asked for it: x-1 \(other input\), 2026-12-20 08:/); }
  says((w) => { w.hands.splice(2, 1); }, /nobody asked for it: c-2 \(other HTTP_in\), 2026-12-20 11:25:00/); says((w) => { w.hands.splice(0, 1); }, /by the button, and we noted nothing: c-0 \(button\), 2026-12-20 08:05:00/);
});
ok('each kind of closing that isn\'t right: it has to be ours, and to have its alert', () => {
  for (const [o, want] of [
    [{}, /^nobody asked for it: x-1/], [{ by: 'app', source: null }, /^by a press that was never sent: x-1 \(app\)/], [{ by: 'other', source: 'its own count', at: null, ms: null, many: 1, odd: 1 }, /^the Shelly counted 1 that it told nothing of: x-1/], [{ by: 'store', source: null, at: null, ms: null, many: 0, odd: 1 }, /^its list of closings was lost: x-1/],
    [{ by: null, source: null, at: null, ms: null, many: 3, odd: 2 }, /^told only as numbers: closings 3, faults 2: x-1 \(a sum\)/], [{ id: 'press-3', by: 'app', source: null, ms: null }, /^nobody saw its end: press-3/], [{ id: 'press-3', by: 'app', source: null, ms: 2501 }, /^closed for 2.50 s: press-3/],
  ]) {
    const put = (w, alert) => { if (o.id) w.closings.splice(3, 1); extra(w, { after: 200, ...o }, alert); }; says((w) => put(w, true), want); says((w) => { put(w, true); noted(w, 30, 10); }); says((w) => { put(w, false); noted(w, 30, 10); }, /^the server raised no alert for (x-1|press-3)/);
  }
  // Those that are told only as numbers, none of them wrong: what closed them isn't said, so they have to be ours.
  for (const mine of [false, true]) says((w) => { extra(w, { id: 's', by: null, source: null, at: null, ms: null, many: 5, odd: 0 }, false); if (mine) noted(w, 30, 10); }, ...(mine ? [] : [/^told only as numbers: closings 5, and we noted nothing: s \(a sum\), 2026-12-20 08:33:00.900$/]));
  // Right by itself: one that goes on, a press of 2.5 s. And one with no end beside a sum: it is in that.
  for (const o of [{ going: 1, ms: null, id: 'press-3' }, { ms: 2500, id: 'press-3' }]) says((w) => { w.closings.splice(3, 1); extra(w, { by: 'app', source: null, after: 200, ...o }, false); });
  const told = T + 33 * M + 900, both = (since) => (w) => { extra(w, { by: 'button', ms: null }, false); extra(w, { id: 's', by: null, source: null, at: null, ms: null, since, heard: T + 35 * M, many: 2, odd: 0 }, false); noted(w, 30, 10); };
  for (const since of [told, told + 2500, told - 2500]) says(both(since)); for (const since of [told + 2501, told - 2501, T + 34.9 * M, null]) says(both(since), /no alert for x-1/); // the sum that came next, no other
  says((w) => { both(told)(w); w.closings.find((c) => c.id === 's').many = 1; }, /no alert for x-1/); says((w) => { both(told)(w); w.closings.find((c) => c.id === 'x-1').ms = 2600; }, /no alert for x-1/);
  says((w) => { both(told)(w); Object.assign(w.closings.find((c) => c.id === 'x-1'), { by: null, source: null, at: null, many: 3, odd: 1 }); }, /no alert for x-1 \(a sum\): told only as numbers: closings 3, faults 1$/); // a sum has no end to miss
});
ok('what is ours: from a second before our note until a second after it', () => {
  for (const [from, minutes, mine] of [[33, 5, true], [33 + 1 / 60, 5, true], [33 + 1.1 / 60, 5, false], [30, 3, true], [30, 3 - 1 / 60, true], [30, 3 - 1.1 / 60, false]]) says((w) => { extra(w); noted(w, from, minutes); }, ...(mine ? [] : [/^nobody asked for it/]));
  assert.match(week((w) => { extra(w); extra(w, { id: 'x-2' }); extra(w, { id: 'x-3', by: 'button' }, false); noted(w, 32, 2); }).own.text, /by our hand, 2026-12-20 08:32 to 08:34, ours: closings 2 other, 1 button\n/);
});
ok('those that the server has as a number: the rest of what the witness saw is among them, and some may be told twice', () => {
  const sum = (many, o = {}) => ({ id: `s-${many}`, since: T + 390 * M, heard: T + 400 * M, by: null, source: null, at: null, after: null, ms: null, going: 0, many, odd: 0, ...o }), away = (k) => (w) => { for (let i = 0; i < k; i++) w.seen.push({ at: T + (391 + i) * M, ms: 1000 }); };
  const { r, own } = week((w) => { away(4)(w); w.closings.push(sum(3), sum(1)); }); assert.deepEqual(r.bad, []); assert.match(r.text, /64 one by one and 4 as a number\nthere only as a number: 2026-12-20 14:31:00.000, /); assert.match(own.text, /: 64 \(60 app, 3 button, 1 other\), and 4 as a number\n/);
  one((w) => { away(4)(w); w.closings.push(sum(3)); }, /not on the server's list \(which has only 3 as a number then\): 2026-12-20 14:31:00.000/); assert.deepEqual(week((w) => { away(2)(w); w.closings.push(sum(3)); }).r.bad, []); assert.ok(!/only as a number/.test(week((w) => { w.closings.push(sum(3)); }).r.text));
  const begun = week((w) => { noted(w, 399, 2); w.closings.push({ ...sum(0), by: 'store', odd: 1 }); w.alerts.push({ kind: 'closing', closing: 's-0', began: T }); }); assert.deepEqual([begun.r.bad, begun.own.bad], [[], []]); assert.match(begun.own.text, /: 64 \(60 app, 3 button, 1 other\)\n/); // a list that was begun anew is no closing
});
ok('the first list of a box that was never heard before needs no alert and no note; a later one needs both', () => {
  const list = (since, alert) => (w) => { extra(w, { id: 's-1', since, by: 'store', source: null, at: null, ms: null, many: 0, odd: 1 }, alert); };
  says(list(null, false)); says(list(T + 32 * M, true), /^its list of closings was lost: s-1/); says(list(T + 32 * M, false), /^the server raised no alert for s-1/, /^its list of closings was lost/);
});
ok('a number stands only for its own time: from the status before it, give or take what a frozen link can hold back, until it came', () => {
  const sum = (many, since, heard) => ({ id: `s-${since}-${heard}`, since: since && T + since * M, heard: T + heard * M, by: null, source: null, at: null, after: null, ms: null, going: 0, many, odd: 0 }), seen = (w, ...at) => { for (const ms of at) w.seen.push({ at: T + ms, ms: 1000 }); };
  const bad = (sums, ...at) => week((w) => { w.closings.push(...sums.map((x) => sum(...x))); seen(w, ...at); }).r.bad.map((x) => /: 2026-12-20 ([\d:.]+)/.exec(x)[1]);
  assert.deepEqual(bad([[2, 60, 61]], 503 * M), ['16:23:00.000'], 'a number from the first hour, a closing hours later'); assert.deepEqual(bad([[2, 60, 61]], 33 * M), ['08:33:00.000'], 'or before');
  for (const [at, want] of [[94 * M, []], [94 * M - 1, ['09:33:59.999']], [98 * M + 500, []], [98 * M + 501, ['09:38:00.501']]]) assert.deepEqual(bad([[1, 96, 98]], at), want, String(at)); // between two of the robot's
  assert.deepEqual(bad([[1, null, 98]], 33 * M), [], 'the first status of all: whatever was before it');
  // Two whose times overlap: each takes what the other one can't. And a number is used once.
  assert.deepEqual(bad([[1, 92, 94], [1, 95, 98]], 91 * M, 93.5 * M), []); assert.deepEqual(bad([[1, 92, 94], [1, 95, 98]], 93.5 * M, 97 * M), []); assert.deepEqual(bad([[1, 92, 94], [1, 95, 98]], 91 * M, 93.5 * M, 97 * M), ['09:31:00.000']); assert.deepEqual(bad([[1, 95, 98], [1, 92, 94]], 91 * M, 93.5 * M), [], 'in any order');
  // So for one that stands alone on the list, but has no time of its own. One that has its time keeps its own.
  assert.deepEqual(week((w) => { extra(w, { id: 'x-1', by: 'button', source: null, at: (T + 97.5 * M) / 1000, since: T + 96 * M, heard: T + 97.6 * M }, false); extra(w, { id: 'x-2', by: 'button', source: null, at: null, since: T + 96 * M, heard: T + 98 * M }, false); seen(w, 95 * M, 97.5 * M + 40); }).r.bad, []);
  const alone = (at) => week((w) => { extra(w, { by: 'button', source: null, at: null, since: T + 96 * M, heard: T + 98 * M }, false); seen(w, at); }).r.bad.length; assert.deepEqual([94 * M, 98 * M + 500, 94 * M - 501, 98 * M + 501].map(alone), [0, 0, 2, 2]);
  assert.deepEqual(week((w) => { for (const [i, since, heard] of [[1, 92, 94], [2, 95, 98]]) extra(w, { id: `x-${i}`, by: 'button', source: null, at: null, since: T + since * M, heard: T + heard * M }, false); seen(w, 91 * M, 93.5 * M); }).r.bad, []);
});
ok('what came before the witness isn\'t held against it; it began again, and a line that is torn', () => {
  const { r } = week((w) => { for (const k of ['closings', 'presses', 'tries']) w[k].unshift(); w.closings.push({ id: 'before', heard: T - M, by: 'button', source: null, at: T / 1000 - 60, after: null, ms: 1000, going: 0, many: null, odd: null }, { id: 's-9', heard: T - M, by: null, source: null, at: null, after: null, ms: null, going: 0, many: 9, odd: 0 }); }); assert.deepEqual(r.bad, []);
  one((w) => `${w.text(w.seen)}17662`, /can't be read: "17662"/);
  assert.equal(week(() => '').r.bad.length, 64); // an empty file
  const { closings, starts } = witnessed('1.0 start\n2.0 closed\n3.0 open\n4.0 closed\n9.0 start\n10.0 open\n11.0 closed\n11.7 closed\n12.5 open\n'); assert.deepEqual([closings, starts], [[{ at: 2000, ms: 1000 }, { at: 11000, ms: 1500 }], [1000, 9000]]);
  const gap = (ms) => witnessed(`2 closed\n3 open\n${(3000 + ms) / 1000} closed\n4 open\n`).closings.length; assert.deepEqual([1, 19, 20, 21].map(gap), [1, 1, 2, 2]); // how long a contact bounces
});
ok('without the time of the Shelly: by when it was told, after those that have one', () => {
  const blind = (w) => { for (const c of w.closings) if (c.by !== 'app') c.at = null; }; assert.deepEqual(week(blind).r.bad, []);
  one((w) => { blind(w); w.seen.push({ at: T + 3 * M, ms: 1000 }); }, /not on the server's list: 2026-12-20 08:03:00.000/); one((w) => { blind(w); w.seen.splice(62, 1); }, /not seen by the witness: c-2/);
});
ok('what the server\'s side shows alone: an answer that wasn\'t so, how long it was away, the alerts', () => {
  says((w) => { w.closings.splice(8, 1); }, /said to be pressed, and no closing: press-8/);
  for (const why of ['late', 'busy', 'may_be_open', 'limit', 'offline', 'hidden']) says((w) => { w.presses[8].why = why; }, new RegExp(`said "${why}", and it closed: press-8`));
  assert.deepEqual(week((w) => { w.closings.splice(8, 1); w.seen.splice(8, 1); w.presses[8].why = 'late'; w.presses[9].why = 'not_pressed'; w.presses[10].why = null; }).own.bad, []);
  assert.match(week((w) => { w.alerts.push({ kind: 'silent', text: 'x', began: T, seen: 5 }, { kind: 'silent', text: 'x', began: T, seen: null }); }).own.text, /alerts: 1 closing, 2 silent; not seen yet: 2/);
});
ok('a long outage, a start of its program, an alert: it was us, or it isn\'t right', () => {
  const lines = (w, ...at) => { w.lines = at.map((x, i) => ({ what: ['it is connected', 'it is not connected', 'it is heard'][x[1] ?? i % 2], at: T + x[0] * M })); }, away = (...at) => week((w) => lines(w, ...at)).own;
  const a = away([0], [10], [12], [100], [110, 1], [130, 0], [131, 2], [650, 1]); assert.match(a.text, /\naway: 3 times, the longest 30.0 minutes from 2026-12-20 09:40:00.000\n/); assert.deepEqual(a.bad, ['away for 30.0 minutes from 2026-12-20 09:40:00.000']);
  const b = away([0], [10], [12], [100]); assert.match(b.text, /away: 2 times, the longest 560.0 minutes from 2026-12-20 09:40:00.000 and still\n/); assert.equal(b.bad.length, 1); assert.deepEqual(away([0], [10], [25], [100], [102]).bad, []);
  assert.deepEqual(away([0], [10], [50], [100], [103], [200], [215, 0], [300, 1], [315.1, 0], [400, 1], [520, 0]).bad.map((x) => x.slice(0, 22)), ['away for 120.0 minutes', 'away for 40.0 minutes ', 'away for 15.1 minutes ']);
  for (const [from, minutes, back, mine] of [[90, 20, 125, true], [90, 20, 125.1, false], [101, 60, 130, false], [90, 5, 130, false]]) says((w) => { lines(w, [0], [100], [back]); noted(w, from, minutes); }, ...(mine ? [] : [/^away for/])); says((w) => { lines(w, [0], [100]); noted(w, 90, 20); }, /and still$/); says((w) => { lines(w, [0], [100]); noted(w, 90, 60 * 10); });
  const started = (w) => { w.lines.push({ what: 'its program has started 5 times, 4 when last heard; the Shelly went on', at: T + 33 * M }); }; says(started, /^its program has started 5 times.*, 2026-12-20 08:33:00.000$/); says((w) => { started(w); noted(w, 30, 10); });
  for (const kind of ['program', 'silent', 'settings', 'heat', 'battery', 'presses', 'firmware']) { const alert = (w) => { w.alerts.push({ kind, text: 'what it is', began: T + 33 * M, seen: 1, closing: null }); }; says(alert, new RegExp(`^alert ${kind}: what it is, 2026-12-20 08:33:00.000$`)); says((w) => { alert(w); noted(w, 30, 10); }); }
});
ok('what was before the week begins isn\'t looked at', () => {
  const before = (w) => {
    const at = T - 30 * M; extra(w, { id: 'x-0', at: at / 1000, heard: at }, false); w.alerts.push({ kind: 'silent', text: 'x', began: at, seen: null }); w.tries.push({ id: 900, at, who: 'hand', frozen: null, answer: 'offline', ms: 1 }); w.presses.push({ n: 'old', at, person: '900', why: 'ok', passed: 1 });
    w.lines.unshift({ what: 'it is not connected', at: T - 50 * M }, { what: 'its program has started 5 times', at }); w.days.unshift({ ...w.days[0], day: '2026-12-19' }); w.hands.push({ at: T - 70 * M, until: T - 69 * M, what: 'the first hour' });
  };
  const { data } = week(before), all = report(data), { text, bad } = report(data, T); assert.deepEqual(bad, []); assert.ok(!/2026-12-19|the first hour|silent|by hand/.test(text)); assert.equal(all.bad.length, 6, JSON.stringify(all.bad)); assert.match(all.text, /2026-12-19: 700[^]*the first hour|the first hour[^]*2026-12-19: 700/);
  assert.deepEqual([T + 15 * 60 * M, T + 16 * 60 * M].map((from) => /2026-12-20: 700/.test(report(data, from).text)), [true, false]); // a day belongs to it until the day ends
});
ok('the robot\'s mark: only its own, only those that weren\'t frozen, only within 3 s', () => {
  const tries = (w) => { w.tries[0].ms = 3001; w.tries[3].ms = 3000; w.tries[1].answer = 'offline'; w.tries[2].answer = null; w.tries[9].answer = 'late'; for (const [who, frozen, answer] of [['hand', null, 'offline'], ['hand', 'before the ask, up, 5 s', 'ok'], ['tile', null, 'ok']]) w.tries.push({ id: 90 + w.tries.length, at: T, who, frozen, answer, ms: 1 }); };
  const { text } = week(tries).own; for (const x of [/the robot: 53 presses \(52 ok, 1 offline\); confirmed within 3 s: 96.2%/, /the middle one 0.35 s, the slowest 3.00 s/, /frozen: 7 presses[^]*after the press: 1 late, 5 ok; the contact closed in 6/, /the owner's tile: 1 ok\nby hand: 1 offline\n/]) assert.match(text, x);
  const many = (n, worse) => (w) => { for (let i = 0; i < n - 54; i++) w.tries.push({ id: 200 + i, at: T, who: 'robot', frozen: null, answer: 'ok', ms: 350 }); for (let i = 0; i < worse; i++) w.tries[i].answer = 'offline'; }; says(many(100, 2)); says(many(100, 3), /^fewer than 98%/); says(many(99, 50));
});
ok('from the command line: 1 when something isn\'t right', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'compare-')), run = (change, ...args) => { const { data, text } = week(change); fs.writeFileSync(path.join(dir, 'data.json'), JSON.stringify(data)); fs.writeFileSync(path.join(dir, 'contact.log'), text); const p = spawnSync(process.execPath, [path.join(path.dirname(fileURLToPath(import.meta.url)), 'compare.mjs'), ...(args.length ? args : ['data.json', 'contact.log'])], { cwd: dir, encoding: 'utf8' }); return [p.status, p.stdout]; };
  try { const [code, text] = run(); assert.equal(code, 0); assert.match(text, /the robot: 54[^]*the witness saw 64/); assert.equal(run((w) => { w.seen.pop(); })[0], 1); assert.equal(run((w) => { w.presses[8].why = 'late'; })[0], 1); assert.equal(run((w) => { extra(w, { at: T / 1000 - 60, heard: T - 59000 }); })[0], 0, 'before the witness began'); assert.equal(run(undefined, 'data.json')[0], 2); } finally { fs.rmSync(dir, { recursive: true }); }
});
console.log(`${n} cases pass`);
