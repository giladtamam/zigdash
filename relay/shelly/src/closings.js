// Every closing of the contact, whoever caused it (the plan's appendix B). Those the server hasn't confirmed are in one stored
// list, since the guard restarts a Shelly that has no 4G. Each has a name of its own (id): whatever happens to the store, a new
// closing is never taken for one the server already has.
let kept = load('closings'), stored;   // stored: whether the list could be written the last time
let isNew = !kept || !kept.list || !kept.list.push || typeof kept.starts !== 'number';
if (isNew) kept = { list: [], starts: 0, own: null }; // starts: of this program; own: what the Shelly's own count should say
let isClosed = false;                  // since when.closed

function keepClosings() { stored = store('closings', kept); } // if not, the list goes on in memory, and the status says so
function name() { return kept.starts + '-' + seen + '-' + Math.floor(Math.random() * 1000000000); }
function many(c) { return c.many === undefined ? 1 : c.many; } // how many closings an entry stands for
function odd(c) {                      // how many of them weren't right: nobody asked for it, over 2.5 s, or its end wasn't seen
  if (c.many !== undefined) return c.odd;
  return c.by === 'other' || c.ms === null || c.ms > 2500 ? 1 : 0;
}
function both(a, b) { return { id: name(), many: many(a) + many(b), odd: odd(a) + odd(b) }; }
function add(c) {
  let l = kept.list;
  if (l.length >= 8) {                 // nothing got through for long: the two oldest become one entry, only numbers
    l[1] = both(l[0], l[1]);
    l = l.slice(1);
  }
  l.push(c);
  kept.list = l;
}
function ended(ms) {                   // the one that is closed now is always the last
  let c = kept.list[kept.list.length - 1];
  if (c && c.many === undefined && c.ms === undefined) c.ms = ms;
}
function onContact(s) {                // each change, as the Shelly tells it. Never commands the contact: that can freeze it (docs)
  if (s.delta.output === isClosed) return;
  isClosed = s.delta.output;
  let t = time();
  if (isClosed) {
    let m = mine, c = { id: m && m.n ? m.n : name(), by: m ? m.by : 'other' };
    c.at = Shelly.getComponentStatus('sys').unixtime; // null while it has no clock
    mine = null;
    if (!m) {
      c.from = plain(s.delta.source, 20);
      when.closed = t;                 // the waits count it too. A press counts from its command on, so it's never counted too short
    } else if (m.n) { c.after = t - m.at; up('done', { n: m.n, ok: true }); } // after: ms since its pass
    add(c);
    if (kept.own !== null) kept.own++;
  } else ended(t - when.closed);
  when.moved = t;
  keepClosings();
}
function look() {                      // the contact as it is now: today's firmware can drop what it tells in bursts (docs)
  onContact({ delta: { output: contactOn(), source: 'found closed' } });
}
function compare() {                   // the Shelly's own count, if this model has one: closings that came and went untold
  let c = Shelly.getComponentStatus('switch', 0).counts;
  if (!c || isClosed || time() - when.moved < 3000) return;
  let was = kept.own, now = c.switch_on;
  if (now === was) return;
  kept.own = now;                      // the first time, or lower (it started over, or lost its last few with the power): only a new base
  if (was !== null && now > was) add({ id: name(), by: 'other', from: 'its own count', many: now - was, odd: now - was });
  keepClosings();
}
function watch() {                     // with each status, before it is made
  look();
  if (isClosed && time() - when.closed > 2500) off();
  compare();
}
function confirmed(got) {              // written down by the server, with their ends
  if (!got || !got.indexOf) return;
  let left = [];
  for (let i = 0; i < kept.list.length; i++) if (got.indexOf(kept.list[i].id) < 0) left.push(kept.list[i]);
  if (left.length === kept.list.length) return;
  kept.list = left;
  keepClosings();
}

if (isNew) add({ id: name(), by: 'store', many: 0, odd: 1 }); // told like a closing that wasn't right: what came before is lost
ended(null);                           // one that went on when the program stopped: nobody saw its end
kept.starts++;
let known = kept.own;
look();                                // closed already: a closing like any other, and nobody asked for it
kept.own = known;                      // it may be the one that went on when the program stopped, so it isn't counted here: the
compare();                             // Shelly's own count may tell it a second time then, but never hides another one behind it.
keepClosings();                        // And a count that began again with the Shelly is known before the next closing
