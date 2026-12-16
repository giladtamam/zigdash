// The table of rules.json for its three runners (run.mjs here, ../../verifier/test/rules.test.mjs, ../../../hub/test/rules.test.js):
// its cases checked, and the past of each as presses in order.
import fs from 'node:fs';

const TABLE = new URL('./rules.json', import.meta.url);
const S = 1000, M = 60 * S, H = 60 * M;
const WHO = ['hub', 'server', 'shelly'];
const ANSWERS = ['ok', 'limit', 'busy', 'may_be_open', 'not_people'];
const KINDS = ['app', 'button'];
const FIELDS = new Set(['name', 'by', 'gate', 'sensor', 'last', 'presses', 'note', ...WHO]);
const whole = (x) => Number.isSafeInteger(x) && x >= 0;
const only = (o, keys, what) => { for (const k of Object.keys(o)) if (!keys.includes(k)) throw new Error(`${what}: a field this runner doesn't know: ${k}`); };

/** One case checked: a field that nobody knows, or a value that isn't one, stops every runner. */
function check(c, i) {
  const what = `rules.json, case ${i + 1} (${c.name})`;
  for (const k of Object.keys(c)) if (!FIELDS.has(k)) throw new Error(`${what}: a field this runner doesn't know: ${k}`);
  if (typeof c.name !== 'string' || !c.name) throw new Error(`${what}: no name`);
  if (!KINDS.includes(c.by) || !['pulse', 'step'].includes(c.gate) || !['none', 'closed', 'open', 'unknown'].includes(c.sensor)) throw new Error(`${what}: by, gate or sensor`);
  if (c.note !== undefined && typeof c.note !== 'string') throw new Error(`${what}: note`);
  const said = WHO.filter((w) => c[w] !== undefined);
  if (!said.length || said.some((w) => !ANSWERS.includes(c[w]))) throw new Error(`${what}: an answer that isn't one`);
  if (c.by === 'button' && c.server !== undefined) throw new Error(`${what}: the server never decides about the button`);
  const p = c.presses ?? {};
  only(p, KINDS, what);
  for (const k of Object.keys(p)) { only(p[k], ['hour', 'day'], what); if (!whole(p[k].hour) || !whole(p[k].day) || p[k].hour > p[k].day) throw new Error(`${what}: presses of the ${k}`); }
  if (c.last !== undefined) {
    only(c.last, ['by', 'ago'], what);
    if (!KINDS.includes(c.last.by) || !whole(c.last.ago) || c.last.ago >= 2 * M) throw new Error(`${what}: last`);
    if (!(p[c.last.by]?.hour >= 1)) throw new Error(`${what}: the last closing is one of the presses of the hour`);
  }
}

/** [n] times, evenly from [from] ms ago to [to] ms ago. */
const spread = (n, from, to) => Array.from({ length: n }, (_, i) => (n === 1 ? from : from - Math.round((i * (from - to)) / (n - 1))));
/** The kinds taken in turn, so that neither comes in a row. */
function turns(counts) {
  const out = [];
  for (let left = { ...counts }; KINDS.some((k) => left[k] > 0);) for (const k of KINDS) if (left[k] > 0) { out.push(k); left[k]--; }
  return out;
}

/**
 * The past of a case: its presses, the oldest first, each {by, ago}. Those of the day before the hour lie from 23 h to 1 h 1 s ago,
 * those of the hour from 59 min to 2 min ago, each kind in turn and at least 80 s apart, and the last closing at its own time.
 */
export function past(c) {
  const p = c.presses ?? {}, n = (k, w) => p[k]?.[w] ?? 0;
  const day = turns(Object.fromEntries(KINDS.map((k) => [k, n(k, 'day') - n(k, 'hour')])));
  const hour = turns(Object.fromEntries(KINDS.map((k) => [k, n(k, 'hour') - (c.last?.by === k ? 1 : 0)])));
  const at = (kinds, from, to) => spread(kinds.length, from, to).map((ago, i) => ({ by: kinds[i], ago }));
  const out = [...at(day, 23 * H, H + 61 * S), ...at(hour, 59 * M, 2 * M), ...(c.last ? [c.last] : [])];
  for (let i = 1; i < out.length; i++) if (out[i - 1].ago - out[i].ago < (i === out.length - 1 && c.last ? 0 : 80 * S)) throw new Error(`rules.json, ${c.name}: too many presses to lie apart`);
  return out;
}

/** The cases with an answer of [who]'s. None is an error: a runner that runs nothing passes for nothing. */
export function rules(who) {
  if (!WHO.includes(who)) throw new Error(`no runner ${who}`);
  const table = JSON.parse(fs.readFileSync(TABLE, 'utf8'));
  only(table, ['about', 'cases'], 'rules.json');
  table.cases.forEach(check);
  const mine = table.cases.filter((c) => c[who] !== undefined);
  if (!mine.length) throw new Error(`rules.json has no case for the ${who}`);
  return mine.map((c) => ({ ...c, want: c[who], past: past(c) }));
}
