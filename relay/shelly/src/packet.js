// Part of the first program: the check of a Bluetooth packet from the button's address (the plan's §6).
// Stored as one value, so a restart changes nothing: the number of the last packet taken (n), and of the last press its
// first number (at) and its id. null: not set up, or the store was wiped, and then the button doesn't count.
let heard = null;
try { heard = JSON.parse(Script.storage.getItem('heard')); } catch (e) { heard = null; }
if (!heard || typeof heard.n !== 'number' || typeof heard.at !== 'number' || typeof heard.id !== 'number') heard = null;

function keepHeard(h) {                // says whether it's in the store: a press that isn't doesn't count
  let s = JSON.stringify(h);
  heard = h;
  Script.storage.setItem('heard', s);
  return Script.storage.getItem('heard') === s;
}
function setUpButton() {               // at the gate only, with a newly made key
  keepHeard({ n: -1, at: -1, id: -1 });
}
function newPress(d) {
  if (!heard || typeof d !== 'string' || d.length < 10 || !(d.charCodeAt(0) & 1)) return false; // not encrypted
  let k = d.length - 8, n = 0;
  for (let i = 3; i >= 0; i--) n = n * 256 + d.charCodeAt(k + i);
  if (n <= heard.n) return false;      // heard before
  let v = BTHome.parseData(d, BUTTON.addr, BUTTON.key);
  if (!v) return false;                // changed on the way, or another key
  let id = -1, single = false;
  for (let i = 0; i < v.length; i++) {
    if (v[i].objID === 0) id = v[i].val;
    if (v[i].objID === 0x3a && v[i].val === 1) single = true;
  }
  // Ids go from 0 to 255 and start over, each on a packet of its own at least: the same id within 256 packets is the same press.
  let fresh = single && id >= 0 && !(id === heard.id && n - heard.at < 256);
  return keepHeard(fresh ? { n: n, at: n, id: id } : { n: n, at: heard.at, id: heard.id }) && fresh;
}
