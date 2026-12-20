// In both programs: each looks after the other one (OTHER) every 30 s. What it tried is stored, as a restart wipes its memory.
let tries = load('tries'), lasts;      // lasts: what it tried could be stored
if (!tries || typeof tries.ups !== 'number') tries = { starts: 0, boots: 0, ups: 0 };
let triedAt = 0, fine = 0;             // fine: how often in a row the other one was found running
let down = false;                      // it was found stopped, or nothing could be found out (the first program tells the server)

// Always some seconds before it does what it notes, so that a crash doesn't take the note with it. If it can't count its tries,
// it acts as after three: once an hour.
function keepTries() { lasts = store('tries', tries); }
function begin() { Shelly.call('Script.Start', { id: OTHER }); }
function startOther() { Shelly.call('Script.SetConfig', { id: OTHER, config: { enable: true } }, reply, begin); } // a crash had switched it off
function found(s) {
  let t = Shelly.getUptimeMs();
  if (t < triedAt) triedAt = t;        // the running time started over
  if (s && s.running) {
    fine++;
    if (tries.starts && fine >= 20) { tries.starts = 0; keepTries(); } // ten minutes without a fault
    return;
  }
  fine = 0;
  down = true;
  // After crashes in a row the Shelly starts in its Safe Mode, where it starts no program, this one neither (docs). So nothing is
  // started until the Shelly has run for ten minutes: one that crashes it every time does that once in ten minutes at most.
  if (!s || t < 600000) return;
  if ((tries.starts >= 3 || !lasts) && t - triedAt < 3600000) return; // three starts didn't help: one an hour
  triedAt = t;
  tries.starts++;
  keepTries();
  Timer.set(5000, false, fire, startOther);
}

tries.ups++;                           // how often this program has started: something new to write, which shows whether it can
keepTries();
