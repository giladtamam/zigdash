// The second program, the guard: looks after the first one (lookafter.js) and the way to our server.
let heardAt = Shelly.getUptimeMs();    // the last time the first program heard the server

function failed(e) { Shelly.emitEvent('zg_err', { text: '' + e }); } // the first program tells the server
function onEvent(e) {                  // the first program heard the server
  if (!e.info || e.info.event !== 'zg_ok') return;
  heardAt = Shelly.getUptimeMs();
  if (tries.boots) { tries.boots = 0; keepTries(); }
}
function lookAtLink() {
  let t = Shelly.getUptimeMs();
  if (t < heardAt) heardAt = t;        // the running time started over
  if (t - heardAt < 300000 || t - triedAt < 300000) return; // 5 minutes without the server; a program that was started just now gets its own five
  if (t < (tries.boots < 3 && lasts ? 600000 : 3600000)) return; // 10 minutes after a start; after three restarts, an hour
  tries.boots++;
  keepTries();
  Shelly.call('Shelly.Reboot', { delay_ms: 5000 });
}
function looked(s) {                   // the link comes second: a program that is down and has a start left is started first
  found(s);
  lookAtLink();
}
function beat() { Shelly.call('Script.GetStatus', { id: OTHER }, reply, looked); }

Timer.set(30000, true, fire, beat);
Shelly.addEventHandler(handle, onEvent);
