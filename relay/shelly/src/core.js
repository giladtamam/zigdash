// Asking, pressing and the limits.
// The limits belong with the hub's Engine and the server's box.mjs: one table of cases runs in the tests of all three (test/rules.json).
let checked = false;                   // the settings were read since the start, and are right (settings.js)
let last = null, count = 0;            // the last pass given: {n, pass, at, used}
let mine = null;                       // the press that is closing the contact, for closings.js
let buttonOff = load('off') === 1;     // by the server: a lost button

function contactOn() { return Shelly.getComponentStatus('switch', 0).output === true; }
function blocked(by, t, gap) {         // in the hub's order: 20 of its own within the hour, then too soon after any closing
  let l = presses[by];
  if (l.length >= 20 && t - l[0] < 3600000) return 'limit';
  return t - when.closed < gap ? 'busy' : null;
}
function good(n) { return n !== '' && n === plain(n, 22); } // the server's 16 random bytes in plain characters
function onAsk(n) {
  if (!good(n)) return;
  if (!checked) return up('pass', { n: n, bad: bad || ['not read yet'] });
  let t = time();
  if (!last || last.n !== n) last = { n: n, pass: t + '-' + (++count), at: t, used: false }; // the same ask again: its pass again
  up('pass', { n: n, pass: last.pass, sensor: sensor() });
}
function onPress(n, pass) {
  if (!good(n)) return;
  let t = time(), p = last, why = 'late';
  if (p && p.n === n && p.pass === pass) {
    if (p.used) return;                // the same message again: the first one has its answer, or will have it
    p.used = true;                     // whatever comes next
    if (t - p.at <= 5000) {
      why = blocked('app', t, STEP ? 60000 : 3000);
      if (!why && STEP && (SENSOR !== 'wired' || sensor() !== 'closed')) why = 'may_be_open';
      if (!why && contactOn()) why = 'switch'; // held closed already: there is nothing to press
    }
  }
  if (why) return up('done', { n: n, why: why });
  press('app', n, t, p.at);
}
function press(by, n, t, at) {         // at: when its pass was given
  look();                              // in closings.js: an end nobody told us of comes before this closing
  presses[by].push(t);
  if (presses[by].length > 20) presses[by] = presses[by].slice(1);
  when.closed = t;                     // a press counts from its command on, also one whose contact doesn't close
  mine = { by: by, n: n, at: at };     // the server is told 'ok' when its closing is seen (onContact in closings.js)
  after('contact', 500, during);       // one timer, started again by each press, so its OFF never cuts a new one short
  Shelly.call('Switch.Set', { id: 0, on: true, toggle_after: 1 }, reply, answered);
}
function answered(result, code) {
  if (code) missed();                  // an error; otherwise its closing may come a moment after the answer
}
function during() {                    // it must be closed now, also if the Shelly told nothing of it
  look();
  missed();
  after('contact', 1000, half);
}
function missed() {                    // it didn't close, and a closing from now on isn't this press's
  let m = mine;
  mine = null;
  if (m && m.n) up('done', { n: m.n, why: 'switch' });
}
function half() {                      // toggle_after (1 s) has opened it by now
  look();
  after('contact', 1500, off);         // the third layer, after auto_off (2 s)
}
function off() {
  stop('contact');
  Shelly.call('Switch.Set', { id: 0, on: false }, reply, look);
}
function onOk(m) {                     // the server's answer to each status
  Shelly.emitEvent('zg_ok', {});       // what the guard waits for: the server, and this program hearing it
  confirmed(m.got);                    // in closings.js
  if (err === tells.err) err = null;   // told: in main.js
  if (tells.down) down = false;
  if (m.button !== buttonOff) return;  // nothing new, or it doesn't say
  buttonOff = !m.button;
  store('off', buttonOff ? 1 : 0);
}
