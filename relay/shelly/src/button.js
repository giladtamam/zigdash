// Only with a button. heard is stored as one value, so a restart changes nothing: the number of the button's last packet taken
// (n), and of its last press the first number (at) and the id. null: not set up, or the store was wiped, and then the button
// doesn't count.
let heard = load('heard'), heardKept = true; // heardKept: the last one could be stored
if (!heard || typeof heard.n !== 'number' || typeof heard.at !== 'number' || typeof heard.id !== 'number') heard = null;

function keepHeard(n, at, id) {        // says whether it's in the store: a press that isn't doesn't count
  heard = { n: n, at: at, id: id };
  heardKept = store('heard', heard);
  return heardKept;
}
function setUpButton() { keepHeard(-1, -1, -1); } // run by hand at the gate only, with a newly made key
function newPress(d) {
  let p = heard && unsealed(d, BUTTON, heard.n);
  if (!p) return false;
  let id = value(p.v, 0), n = p.n;
  battery('button', p.v);
  // Ids go from 0 to 255 and start over, each on a packet of its own at least: the same id within 256 packets is the same press.
  let fresh = value(p.v, 0x3a) === 1 && id >= 0 && !(id === heard.id && n - heard.at < 256);
  return keepHeard(n, fresh ? n : heard.at, fresh ? id : heard.id) && fresh;
}
function onButton(packet) {            // a single press, 3 s after any other closing, 20 an hour: like the gate's own remote, whatever the sensor says
  if (!newPress(packet) || !checked || buttonOff) return;
  let t = time();
  if (!blocked('button', t, 3000) && !contactOn()) press('button', null, t, null);
}
