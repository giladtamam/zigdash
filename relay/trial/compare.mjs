// Holds what the witness saw of the contact against what the server knows, and both against the marks of the week:
//   node compare.mjs <data.json> <contact.log>     data.json: what "node trial.mjs data" says; contact.log: what witness.sh wrote
// The week begins with the first line of contact.log; what was before it isn't looked at. The witness knows nothing of the Shelly, so
// the two are matched by their times alone. And on a desk nothing happens by itself: every closing is by a press of the app, or in a
// time that we have noted as ours (the command `hand`), and so is every start, every long outage and every alert. All else isn't right.
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const BOUNCE_MS = 20;   // edges closer than this are one closing: a contact bounces
const CLOCKS_MS = 500;  // how far the two clocks, and the way of a message, may be apart
const HELD_MS = 120000; // how long a frozen link can hold a message back: by then the broker has cut the connection
const LATE_MS = 8500, LONG_MS = 2500, QUICK_MS = 3000, AWAY_MS = 900000;
const MARK = 0.98, ENOUGH = 100; // the robot's share, once it has pressed so often
const s = (ms) => `${(ms / 1000).toFixed(2)} s`, when = (ms) => new Date(ms).toISOString().replace('T', ' ').slice(0, 23);
const name = (c) => `${c.id} (${c.by ?? 'a sum'}${c.source ? ` ${c.source}` : ''})`, kinds = (list, of) => Object.entries(Object.groupBy(list, of)).map(([k, v]) => `${v.length} ${k}`).join(', ') || 'none';

/** What the witness wrote, a line each: "<seconds> closed|open|start". {closings: [{at, ms}], starts, torn: the lines that are none}. */
export function witnessed(text) {
  const closings = [], starts = [], torn = [];
  let on = null; // since when it is closed
  for (const line of text.split('\n').map((x) => x.trim()).filter(Boolean)) {
    const m = /^(\d+\.?\d*) (closed|open|start)$/.exec(line);
    if (!m) { torn.push(line); continue; } // the power went while it was writing
    const at = Number(m[1]) * 1000, last = closings.at(-1);
    if (m[2] === 'start') { starts.push(at); on = null; }
    else if (m[2] === 'closed') { if (on === null) on = last && at - (last.at + last.ms) < BOUNCE_MS ? closings.pop().at : at; }
    else if (on !== null) { closings.push({ at: on, ms: at - on }); on = null; }
  }
  if (on !== null) closings.push({ at: on, ms: Infinity });
  return { closings, starts, torn };
}

/** What the server has of each closing: when it must have been, from and to. One with no time of its own, as each that is only a number,
 * came after what the server had last heard before it was made, since that had all there was to tell. */
function expected({ presses, closings }) {
  const of = new Map(presses.map((p) => [p.n, p])), single = [], sums = [];
  for (const c of closings) {
    const p = of.get(c.id), blind = { c, from: (c.since ?? -Infinity) - HELD_MS, to: c.heard };
    if (c.many !== null) { sums.push({ ...blind, left: c.many }); continue; }
    // A press: the pass was given between the ask and the moment we read it, and the contact closed [after] that.
    if (p) single.push({ c, ask: p.at - p.passed, from: p.at - p.passed + c.after, to: p.at + c.after });
    else if (c.at) single.push({ c, from: c.at * 1000 - 1000, to: c.at * 1000 + 2000 }); // the Shelly's clock, in whole seconds
    else single.push(blind);
  }
  return { single, sums };
}

/** {bad: [in words], text}. */
export function compare(data, text) {
  const { closings, starts, torn } = witnessed(text), since = starts[0] ?? -Infinity, { single, sums } = expected(data);
  const bad = torn.map((x) => `a line of the witness that can't be read: "${x.slice(0, 60)}"`), free = new Set(closings), offs = [];
  const mine = single.filter((x) => x.to >= since).sort((a, b) => b.from - a.from);
  for (const x of mine) { // the one that began last first, and each takes the nearest that is left: so none is taken that another one needs
    const near = [...free].filter((w) => w.at >= x.from - CLOCKS_MS && w.at <= x.to + CLOCKS_MS).sort((a, b) => Math.abs(a.at - x.to) - Math.abs(b.at - x.to))[0];
    if (!near) { bad.push(`on the server's list, not seen by the witness: ${name(x.c)}, about ${when(x.to)}`); continue; }
    free.delete(near); near.by = x.c;
    if (x.ask === undefined) continue;
    offs.push(near.at - x.to);
    if (near.at - x.ask > LATE_MS) bad.push(`later than ${s(LATE_MS)} after its ask: ${name(x.c)}, ${s(near.at - x.ask)}`);
  }
  for (const w of closings) if (w.ms > LONG_MS) bad.push(`${w.ms === Infinity ? 'closed, and still' : `closed for ${s(w.ms)}`}: ${when(w.at)}${w.by ? `, ${name(w.by)}` : ''}`);
  // Each of the rest must be one of those that the server has as a number, and of a number for that time. These may be more: what the
  // Shelly didn't know to be written down when it made a sum is in it a second time.
  const known = sums.filter((x) => x.to >= since).reduce((a, x) => a + x.c.many, 0), only = [];
  for (const w of [...free].toReversed()) { // the last one first, and each to the sum that began last
    const then = sums.filter((x) => w.at >= x.from && w.at <= x.to + CLOCKS_MS), sum = then.filter((x) => x.left).sort((a, b) => b.from - a.from)[0];
    if (sum) { sum.left--; only.unshift(w); continue; }
    const many = then.reduce((a, x) => a + x.c.many, 0);
    bad.push(`seen by the witness, not on the server's list${many ? ` (which has only ${many} as a number then)` : ''}: ${when(w.at)}, for ${s(w.ms)}${data.presses.some((p) => w.at >= p.at - p.passed && w.at <= p.at + LATE_MS) ? ', within 8.5 s of a press' : ''}`);
  }
  offs.sort((a, b) => a - b);
  const lines = [
    `the witness saw ${closings.length} closings${starts.length ? ` since ${starts.map(when).join(', and again since ')}` : ''}; the server has ${mine.length} one by one${known ? ` and ${known} as a number` : ''}`,
    ...(only.length ? [`there only as a number: ${only.map((w) => when(w.at)).join(', ')}`] : []),
    ...(offs.length ? [`the witness against the server, for presses: ${offs[0].toFixed(0)} to ${offs.at(-1).toFixed(0)} ms (the middle one ${offs[offs.length >> 1].toFixed(0)}): this is the clocks and the way there`] : []),
    ...(bad.length ? bad.map((x) => `NOT RIGHT: ${x}`) : ['each closing belongs to one on the other side, none late, none long']),
  ];
  return { bad, text: lines.join('\n') };
}

/** Why a closing isn't right by itself; null: it is. [sent]: the names of the presses. The server has to raise an alert for each. */
const wrong = (c, sent) => (c.by === 'store' ? 'its list of closings was lost' : c.source === 'its own count' ? `the Shelly counted ${c.many} that it told nothing of`
  : c.many !== null ? (c.odd ? `told only as numbers: closings ${c.many}, faults ${c.odd}` : null)
  : c.by === 'other' ? 'nobody asked for it' : c.by === 'app' && !sent.has(c.id) ? 'by a press that was never sent'
  : c.going ? null : c.ms === null ? 'nobody saw its end' : c.ms > LONG_MS ? `closed for ${s(c.ms)}` : null);

/** How it stands against the marks, from the server's side alone: {bad, text}. What was before [since] isn't looked at. */
export function report(data, since = -Infinity) {
  const { bytes, now, hands } = data, [tries, presses, lines] = [data.tries, data.presses, data.lines].map((list) => list.filter((x) => x.at >= since));
  const at = (c) => (c.at ? c.at * 1000 : c.heard), closings = data.closings.filter((c) => at(c) >= since), alerts = data.alerts.filter((a) => a.began >= since), days = data.days.filter((d) => Date.parse(d.day) + 86400000 > since);
  /** It was by our own hand: it began in a time that we noted (give or take a second: the Shelly tells whole ones), and was over a quarter of an hour after that. */
  const ours = (from, to = from) => hands.some((h) => from >= h.at - 1000 && from <= h.until + 1000 && to <= h.until + AWAY_MS);
  const robot = tries.filter((t) => t.who === 'robot' && !t.frozen && t.answer !== null), frozen = tries.filter((t) => t.frozen), quick = robot.filter((t) => t.answer === 'ok' && t.ms <= QUICK_MS), count = (list) => kinds(list, (t) => t.answer ?? 'none yet');
  const of = new Map(data.closings.map((c) => [c.id, c])), tryOf = new Map(presses.map((p) => [p.person, p])), sent = new Set(data.presses.map((p) => p.n)), alerted = new Set(data.alerts.map((a) => a.closing)), out = [], bad = [];
  out.push(`the robot: ${robot.length} presses (${count(robot)}); confirmed within 3 s: ${robot.length ? ((quick.length / robot.length) * 100).toFixed(1) : '-'}% (the mark: 98%)`);
  if (robot.length >= ENOUGH && quick.length < MARK * robot.length) bad.push('fewer than 98% of the robot\'s presses were confirmed within 3 s');
  const sorted = robot.filter((t) => t.answer === 'ok').map((t) => t.ms).sort((a, b) => a - b); if (sorted.length) out.push(`  the middle one ${s(sorted[sorted.length >> 1])}, the slowest ${s(sorted.at(-1))}`);
  if (frozen.length) {
    out.push(`with the link frozen: ${frozen.length} presses (the mark: 50)`);
    for (const [point, list] of Object.entries(Object.groupBy(frozen, (t) => t.frozen.split(', ')[0]))) { const ns = list.map((t) => tryOf.get(String(t.id))?.n), closed = ns.filter((n) => of.has(n)); out.push(`  ${point}: ${count(list)}; the contact closed in ${closed.length}`); }
  }
  for (const other of ['tile', 'hand']) { const list = tries.filter((t) => t.who === other && !t.frozen); if (list.length) out.push(`${other === 'tile' ? 'the owner\'s tile' : 'by hand'}: ${count(list)}`); }
  for (const p of presses) {
    const c = of.get(p.n); if (!c) { if (p.why === 'ok') bad.push(`said to be pressed, and no closing: ${p.n}, ${when(p.at)}`); continue; }
    if (['late', 'busy', 'may_be_open', 'limit', 'offline', 'hidden'].includes(p.why)) bad.push(`said "${p.why}", and it closed: ${p.n}, ${when(p.at)}`);
    if (p.passed + c.after > LATE_MS) bad.push(`may have closed later than ${s(LATE_MS)} after its ask: ${p.n}, ${s(p.passed + c.after)}`);
  }
  for (const c of closings) {
    if (c.by === 'store' && c.since === null) continue; // the first list of a box that was never heard before
    const why = wrong(c, sent), sum = data.closings.some((x) => x.many > 1 && Math.abs(x.since - c.heard) <= LONG_MS); // one with no end is in the sum that came next, if one did
    if (why && !alerted.has(c.id) && !(c.ms === null && c.many === null && sum)) bad.push(`the server raised no alert for ${name(c)}: ${why}`);
    // So has the button's, and any that are told only as numbers: nobody can say what closed those.
    if ((why || c.by === 'button' || c.many !== null) && !ours(at(c))) bad.push(`${why ?? `${c.many === null ? 'by the button' : `told only as numbers: closings ${c.many}`}, and we noted nothing`}: ${name(c)}, ${when(at(c))}`);
  }
  const single = (list) => list.filter((c) => c.many === null), more = closings.reduce((a, c) => a + c.many, 0); // an entry with a number may have 0: a list that was begun anew
  out.push(`closings on the list: ${single(closings).length} (${kinds(single(closings), (c) => c.by)})${more ? `, and ${more} as a number` : ''}`);
  const gone = []; // {from, to}; to is null while it goes on
  for (const l of lines) { if (l.what === 'it is not connected' && gone.at(-1)?.to !== null) gone.push({ from: l.at, to: null }); else if (l.what === 'it is connected' && gone.at(-1)?.to === null) gone.at(-1).to = l.at; }
  const long = (g) => (g.to ?? now) - g.from, away = gone.toSorted((a, b) => long(b) - long(a)), told = (g) => `${(long(g) / 60000).toFixed(1)} minutes from ${when(g.from)}${g.to === null ? ' and still' : ''}`;
  out.push(`away: ${gone.length} times${away.length ? `, the longest ${told(away[0])}` : ''}`);
  for (const g of away) if (long(g) > AWAY_MS && !ours(g.from, g.to ?? now)) bad.push(`away for ${told(g)}`);
  for (const l of lines) if (l.what.startsWith('its program has started') && !ours(l.at)) bad.push(`${l.what}, ${when(l.at)}`);
  for (const a of alerts) if (a.kind !== 'closing' && !ours(a.began)) bad.push(`alert ${a.kind}: ${a.text}, ${when(a.began)}`);
  for (const h of hands.filter((x) => x.until >= since)) { const mine = closings.filter((c) => c.by !== 'app' && at(c) >= h.at - 1000 && at(c) <= h.until + 1000); out.push(`by our hand, ${when(h.at).slice(0, 16)} to ${when(h.until).slice(11, 16)}, ${h.what}: closings ${kinds(single(mine), (c) => c.by)}`); }
  for (const d of days) out.push(`${d.day}: ${d.statuses} statuses, ${d.cold} to ${d.warm} degrees C inside, ${d.mem} bytes of memory free at least, signal ${d.rssi} at worst, its program's starts ${d.first} to ${d.last}`);
  const time = (now - bytes.since) / 86400000, mb = (bytes.up + bytes.down) / 1e6, pieces = (bytes.pieces * 2 * 52) / 1e6; // each piece and its receipt: 52 bytes of TCP/IP each
  out.push(`data: ${(((mb + pieces) / time) * 30).toFixed(0)} MB in 30 days (${mb.toFixed(1)} MB and about ${pieces.toFixed(1)} MB of its wrapping since ${when(bytes.since).slice(0, 16)}; ${bytes.connections} connections)`);
  out.push(alerts.length ? `alerts: ${kinds(alerts, (a) => a.kind)}; not seen yet: ${alerts.filter((a) => a.seen === null).length}` : 'alerts: none');
  out.push(...(bad.length ? bad.map((x) => `NOT RIGHT: ${x}`) : ['nothing here that we can\'t explain']));
  return { bad, text: out.join('\n') };
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [dataFile, log] = process.argv.slice(2);
  if (!log) { console.error('node compare.mjs <data.json> <contact.log>'); process.exit(2); }
  const data = JSON.parse(fs.readFileSync(dataFile, 'utf8')), text = fs.readFileSync(log, 'utf8'), all = [report(data, witnessed(text).starts[0]), compare(data, text)];
  console.log(all.map((x) => x.text).join('\n'));
  process.exitCode = all.some((x) => x.bad.length) ? 1 : 0;
}
