// The first program begins here: its errors, its timers and the running time.
let err = null;                        // the last error, until the server has answered a status that told it
function plain(s, most) {              // plain characters only: JSON.stringify raises an error on text that isn't valid (docs)
  let p = '';
  s = '' + s;
  for (let i = 0; i < s.length && i < most; i++) {
    let k = s.charCodeAt(i);
    p += k > 31 && k < 123 && k !== 34 && k !== 92 ? s[i] : '_';
  }
  return p;
}
function failed(e) { err = plain(e, 80); }

let jobs = {};                         // the timers that run once, by name
function stop(name) {
  let j = jobs[name];
  jobs[name] = null;
  if (j) Timer.clear(j.h);
}
function once(j) {                     // forgotten before its work begins: a timer that clears itself can crash the Shelly (mended in 2.2.2)
  if (jobs[j.name] !== j) return;
  jobs[j.name] = null;
  fire(j.f);
}
function after(name, ms, f) {          // one for each name, started again by each call
  stop(name);
  let j = { name: name, f: f };
  j.h = Timer.set(ms, false, once, j);
  jobs[name] = j;
}

let seen = Math.floor(Shelly.getUptimeMs()); // the last running time seen, in whole ms
// The running time of: the contact's last closing (a start counts as one, so the waits hold through a restart), its last change,
// the last status, the Bluetooth sensor's last word. And of the last 20 presses of each kind.
let when = { closed: seen, moved: seen - 3000, told: seen - 2000, door: seen }, presses = { app: [], button: [] };
function time() {
  let t = Math.floor(Shelly.getUptimeMs()), back = t - seen;
  seen = t;
  if (back < 0) {                      // it started over: what was noted moves along with it, so no wait gets shorter
    last = null;
    if (mine) mine.at += back;
    for (let k in when) when[k] += back;
    for (let k in presses) for (let i = 0; i < presses[k].length; i++) presses[k][i] += back;
  }
  return t;
}
