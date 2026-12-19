// The table of rules.json for its three runners (run.mjs here, ../../verifier/test/rules.test.mjs, ../../../hub/test/rules.test.js):
// its cases checked, the past of each as presses in order, and that past pressed.
import fs from 'node:fs';

const TABLE = new URL('./rules.json', import.meta.url);
const S = 1000, M = 60 * S, H = 60 * M, D = 24 * H;
const WHO = ['hub', 'server', 'shelly'];
const ANSWERS = ['ok', 'limit', 'busy', 'may_be_open', 'not_people'];
const KINDS = ['app', 'button'];
const FIELDS = new Set(['name', 'by', 'gate', 'sensor', 'last', 'tried', 'presses', 'refused', 'note', ...WHO]);
const whole = (x) => Number.isSafeInteger(x) && x >= 0;
const only = (o, keys, what) => { for (const k of Object.keys(o)) if (!keys.includes(k)) throw new Error(`${what}: a field this runner doesn't know: ${k}`); };

/** One case checked: a field that nobody knows, or a value that isn't one, stops every runner. */
function check(c, i) {
  const what = `rules.json, case ${i + 1} (${c.name})`;
  for (const k of Object.keys(c)) if (!FIELDS.has(k)) throw new Error(`${what}: a field this runner doesn't know: ${k}`);
  if (typeof c.name !== 'string' || !c.name) throw new Error(`${what}: no name`);
  if (!KINDS.includes(c.by) || !['pulse', 'step'].includes(c.gate) || !['none', 'closed', 'open', 'unknown'].includes(c.sensor)) throw new Error(`${what}: by, gate or sensor`);
  if (c.note !== undefined && typeof c.note !== 'string') throw new Error(`${what}: note`);
  const decide = c.by === 'button' ? ['hub', 'shelly'] : WHO;
  if (c.by === 'button' && c.server !== undefined) throw new Error(`${what}: the server never decides about the button`);
  if (decide.some((w) => !ANSWERS.includes(c[w]))) throw new Error(`${what}: an answer is missing, or isn't one`);
  if (new Set(decide.map((w) => c[w])).size > 1 && !c.note) throw new Error(`${what}: the answers differ, and no note says why`);
  const p = c.presses ?? {};
  only(p, KINDS, what);
  for (const k of Object.keys(p)) { only(p[k], ['hour', 'day', 'before'], what); if (!whole(p[k].hour) || !whole(p[k].day) || p[k].hour > p[k].day || !whole(p[k].before ?? 0)) throw new Error(`${what}: presses of the ${k}`); }
  if (c.last !== undefined) {
    only(c.last, ['by', 'ago'], what);
    if (!KINDS.includes(c.last.by) || !whole(c.last.ago) || c.last.ago > M) throw new Error(`${what}: last (at most a minute ago, the longest wait)`);
    if (!(p[c.last.by]?.hour >= 1)) throw new Error(`${what}: the last closing is one of the presses of the hour`);
  }
  if (c.tried !== undefined) {
    only(c.tried, ['ago', 'sensor'], what);
    if (!whole(c.tried.ago) || c.tried.ago >= (c.last?.ago ?? M)) throw new Error(`${what}: tried (after the last closing, less than a minute ago)`);
    if (c.tried.sensor !== undefined && (c.tried.sensor !== 'open' || c.gate !== 'step' || c.sensor === 'none')) throw new Error(`${what}: the sensor of the tried one (open, on a step-by-step gate that has one)`);
    const told = c.by === 'button' ? ['ok'] : ['ok', 'limit']; // of the button's refusals the hub writes one a minute
    if (decide.some((w) => !told.includes(c[w]))) throw new Error(`${what}: after a tried one only ${told.join(' or ')}, as a second reason so soon isn't told`);
  }
  only(c.refused ?? {}, decide, what);
  for (const k of Object.values(c.refused ?? {})) if (!whole(k) || k < 1) throw new Error(`${what}: refused`);
}

/** [n] times, evenly from [from] ms ago to [to] ms ago; a single one is at [to]. */
const spread = (n, from, to) => Array.from({ length: n }, (_, i) => (n === 1 ? to : from - Math.round((i * (from - to)) / (n - 1))));
/** The kinds taken in turn, for as long as there are both. */
function turns(counts) {
  const out = [];
  for (let left = { ...counts }; KINDS.some((k) => left[k] > 0);) for (const k of KINDS) if (left[k] > 0) { out.push(k); left[k]--; }
  return out;
}

/**
 * The past of a case: its presses, the oldest first, each {by, ago, sensor}, the kinds in turn and a minute apart at least (the longest wait),
 * the last closing at its own time, and then the one that is to be refused ({tried}). They lie at the edges, so that an hour or a day
 * of another length is noticed: the last one before the day is exactly a day old and the last one before the hour exactly an hour,
 * which both count no more; with none there, the first of the day or of the hour is a millisecond younger and still counts. Where
 * several come before the hour and others in it, the last of them is two hours old: no hour then has more presses than the case says.
 */
export function past(c) {
  const p = c.presses ?? {}, n = (k, w) => p[k]?.[w] ?? 0, kinds = (f) => turns(Object.fromEntries(KINDS.map((k) => [k, f(k)])));
  const before = kinds((k) => n(k, 'before')), day = kinds((k) => n(k, 'day') - n(k, 'hour')), hour = kinds((k) => n(k, 'hour') - (c.last?.by === k ? 1 : 0));
  const at = (list, from, to) => spread(list.length, from, to).map((ago, i) => ({ by: list[i], ago }));
  const apart = day.length > 1 && hour.length > 0;
  const out = [
    ...at(before, D + H, D),
    ...at(day, D - (before.length ? 2 * M : 1), apart ? 2 * H : H),
    ...at(hour, H - (day.length && !apart ? 2 * M : 1), 2 * M),
    ...(c.last ? [c.last] : []),
  ];
  for (let i = 1; i < out.length; i++) if (out[i - 1].ago - out[i].ago < M) throw new Error(`rules.json, ${c.name}: too many presses to lie apart`);
  if (c.tried) out.push({ by: c.by, ...c.tried, tried: true });
  return out.map((one) => ({ sensor: 'closed', ...one }));
}

/**
 * The past of [c] pressed, each at its time by [press]({by, ago, sensor}), which gives the program's answer. Each goes through, but for
 * those that the program's own limit refuses, as many as the case says, and the one that was tried, which must be refused.
 */
export function pressed(c, press) {
  let refused = 0;
  for (const one of c.past) {
    const got = press(one), fine = [!one.tried ? 'ok' : one.sensor === 'open' ? 'may_be_open' : 'busy', 'limit'];
    if (!fine.includes(got)) throw new Error(`the ${one.by} ${one.ago} ms before was ${got}, not ${fine.join(' or ')}`);
    if (got === 'limit') refused++;
  }
  if (refused !== c.refused) throw new Error(`${refused} of the presses before were refused by the limit, not ${c.refused}`);
}

/** The cases with an answer of [who]'s. None is an error: a runner that runs nothing passes for nothing. */
export function rules(who) {
  if (!WHO.includes(who)) throw new Error(`no runner ${who}`);
  const table = JSON.parse(fs.readFileSync(TABLE, 'utf8'));
  only(table, ['about', 'cases'], 'rules.json');
  table.cases.forEach(check);
  if (new Set(table.cases.map((c) => c.name)).size < table.cases.length) throw new Error('rules.json: two cases have the same name');
  const mine = table.cases.filter((c) => c[who] !== undefined);
  if (!mine.length) throw new Error(`rules.json has no case for the ${who}`);
  return mine.map((c) => ({ ...c, want: c[who], past: past(c), refused: c.refused?.[who] ?? 0 }));
}
