// The second program, the guard: looks after the first one (OTHER) and the way to our server. What it tried is stored, as a
// restart wipes its memory. The first program looks after this one with the same lookAfter() and found().
let tries = null, lasts = true;        // lasts: what it tried could be stored
try { tries = JSON.parse(Script.storage.getItem('tries')); } catch (e) { tries = null; }
if (!tries || typeof tries.starts !== 'number' || typeof tries.boots !== 'number' || typeof tries.ups !== 'number') tries = { starts: 0, boots: 0, ups: 0 };
let heardAt = Shelly.getUptimeMs(), triedAt = 0, good = 0;
let runs = true;                       // the first program, as it was found last

function keepTries() {                 // always some seconds before it does what it notes, so that a crash doesn't take the note with it
  let s = JSON.stringify(tries);
  try { Script.storage.setItem('tries', s); } catch (e) { }
  lasts = Script.storage.getItem('tries') === s; // if it can't count its tries, it acts as after three: once an hour
}
function begin() { Shelly.call('Script.Start', { id: OTHER }); }
function startOther() { Shelly.call('Script.SetConfig', { id: OTHER, config: { enable: true } }, begin); } // a crash had switched it off
function found(s, code) {
  if (code || !s) return;
  let t = Shelly.getUptimeMs();
  if (t < triedAt) triedAt = t;        // the running time jumped back
  runs = s.running;
  if (runs) {
    good++;
    if (tries.starts && good >= 20) { tries.starts = 0; keepTries(); } // ten minutes without a fault
    return;
  }
  good = 0;
  // After crashes in a row the Shelly starts in its Safe Mode, where it starts no program, this one neither (docs). So one that
  // crashed the Shelly (its status says so), or that was started before, waits until the Shelly has run for ten minutes.
  let crashed = s.errors && s.errors.indexOf && s.errors.indexOf('crashed') >= 0;
  if ((crashed || tries.starts) && t < 600000) return;
  if ((tries.starts >= 3 || !lasts) && t - triedAt < 3600000) return; // three starts didn't help: one an hour
  triedAt = t;
  heardAt = t;                         // it gets its five minutes
  tries.starts++;
  keepTries();
  Timer.set(5000, false, startOther);
}
function lookAfter() { Shelly.call('Script.GetStatus', { id: OTHER }, found); } // every 30 s

function onEvent(e) {                  // the first program heard the server
  if (!e || !e.info || e.info.event !== 'zg_ok') return;
  heardAt = Shelly.getUptimeMs();
  if (tries.boots) { tries.boots = 0; keepTries(); }
}
function lookAtLink() {                // every 30 s
  let t = Shelly.getUptimeMs();
  if (t < heardAt) heardAt = t;
  if (t - heardAt < 300000) return;    // 5 minutes without the server
  if (t < (tries.boots < 3 && lasts ? 600000 : 3600000)) return; // 10 minutes after a start; after three restarts, an hour
  if (!runs && ((tries.starts < 3 && lasts) || t - triedAt >= 3600000)) return; // the first program is down and has a start left: that comes first
  tries.boots++;
  keepTries();
  Shelly.call('Shelly.Reboot', { delay_ms: 5000 });
}

tries.ups++;                           // how often this program has started: something new to write, which shows whether it can
keepTries();
