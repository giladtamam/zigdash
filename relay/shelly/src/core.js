// The first program: asking, pressing, the button, the limits. Settings: STEP (one contact opens, stops and closes).
let checked = false;                   // settings read since the start, and right
let last = null, count = 0;            // the last pass given, until it's used
let seen = Shelly.getUptimeMs();       // the last running time seen
let closes = [{ t: seen, by: 'start' }]; // the last hour's closings; a start counts as one, so the waits hold through a restart
let buttonOff = Script.storage.getItem('off') === '1', offTimer = null;
let mine = null;                       // the press that is closing the contact, for closings.js

function contactOn() { return Shelly.getComponentStatus('switch', 0).output === true; }
function setChecked(ok) {
  checked = ok;
  if (!ok) last = null;                // a pass given before is nothing any more
}
function time() {
  let t = Shelly.getUptimeMs();
  if (t < seen) {                      // it started over: what was noted moves along with it, so no wait gets shorter
    last = null;
    for (let i = 0; i < closes.length; i++) closes[i].t += t - seen;
    if (mine) { mine.t += t - seen; mine.at += t - seen; }
    since += t - seen;                 // these two are in closings.js
    moved += t - seen;
  }
  seen = t;
  return t;
}
function blocked(by, t, gap) {         // in the hub's order: 20 of its own within the hour, then too soon after any closing
  let keep = [], own = 0;
  for (let i = 0; i < closes.length; i++) {
    if (t - closes[i].t >= 3600000) continue;
    keep.push(closes[i]);
    if (closes[i].by === by) own++;
  }
  closes = keep;
  if (own >= 20) return 'limit';
  return keep.length && t - keep[keep.length - 1].t < gap ? 'busy' : null;
}
function byOther(t) {                  // only the newest one counts for the waits: a contact that flaps mustn't fill the memory
  let l = closes[closes.length - 1];
  if (l && l.by === 'other') l.t = t; else closes.push({ t: t, by: 'other' });
}
function good(n) { return typeof n === 'string' && n !== '' && n === plain(n, 22); } // the server's 16 random bytes in plain characters
function onAsk(n) {
  if (!good(n)) return;
  last = null;
  if (!checked) return up('pass', { n: n, bad: bad });
  let t = time();
  last = { n: n, pass: t + '-' + (++count), at: t };
  up('pass', { n: n, pass: last.pass, sensor: sensor() });
}
function onPress(n, pass) {
  if (!good(n)) return;
  let t = time(), p = last, why = 'late';
  if (p && p.n === n && p.pass === pass) {
    last = null;                       // its own press: used up, whatever comes next
    if (checked && t - p.at <= 5000) {
      why = blocked('app', t, STEP ? 60000 : 3000);
      if (!why && STEP && sensor() !== 'closed') why = 'may_be_open';
      if (!why && contactOn()) why = 'switch'; // held closed already: there is nothing to press
    }
  }
  if (why) return up('done', { n: n, why: why });
  press('app', n, t, p.at);
}
function onButton(packet) {            // only when a button is used; newPress() is in packet.js
  if (!newPress(packet) || !checked || buttonOff) return;
  let t = time();
  if (!blocked('button', t, 3000) && !contactOn()) press('button', null, t, null);
}
function after(ms, f) {                // one timer, started again by each press, so its OFF never cuts a new one short
  if (offTimer !== null) Timer.clear(offTimer);
  offTimer = f ? Timer.set(ms, false, f) : null;
}
function press(by, n, t, at) {         // at: when its pass was given
  look();                              // in closings.js: an end nobody told us of comes before this closing
  closes.push({ t: t, by: by });
  mine = { by: by, n: n, at: at, t: t }; // the server is told 'ok' when its closing is seen (onContact in closings.js)
  after(500, during);
  Shelly.call('Switch.Set', { id: 0, on: true, toggle_after: 1 }, answered);
}
function answered(result, code) {
  if (code) missed();                  // an error; otherwise its closing may come a moment after the answer
}
function during() {                    // it must be closed now, also if the Shelly told nothing of it
  look();
  missed();
  after(1000, half);
}
function missed() {                    // it didn't close, and a closing from now on isn't this press's
  let m = mine;
  mine = null;
  if (m && m.n) up('done', { n: m.n, why: 'switch' });
}
function half() {                      // toggle_after (1 s) has opened it by now
  look();
  after(1500, off);                    // the third layer, after auto_off (2 s)
}
function off() {
  after(0, null);
  Shelly.call('Switch.Set', { id: 0, on: false }, look);
}
function onOk(m) {                     // the server's answer to each status
  if (!m) return;
  Shelly.emitEvent('zg_ok', {});       // what the guard waits for: the server, and this program hearing it
  confirmed(m.got);                    // in closings.js
  if (m.button !== buttonOff) return;  // nothing new, or it doesn't say
  buttonOff = !m.button;
  Script.storage.setItem('off', buttonOff ? '1' : '0');
}
