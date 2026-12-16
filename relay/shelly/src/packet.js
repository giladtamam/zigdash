// Only with a button or a Bluetooth sensor: listening, and the check of each packet.
function unsealed(d, from, newest) {   // what it says, {n, v}, if its number is above [newest] and it is sealed with the key of [from]
  if (typeof d !== 'string' || d.length < 10 || !(d.charCodeAt(0) & 1)) return null; // not encrypted
  let k = d.length - 8, n = 0;
  for (let i = 3; i >= 0; i--) n = n * 256 + d.charCodeAt(k + i);
  if (n <= newest) return null;        // heard before
  let v = BTHome.parseData(d, from.addr, from.key);
  return v ? { n: n, v: v } : null;    // null: changed on the way, or another key
}
function value(v, id) {                // of the first object with this id; undefined if there is none
  for (let i = 0; i < v.length; i++) if (v[i].objID === id) return v[i].val;
}
function battery(whose, v) {
  let b = value(v, 1);
  if (typeof b === 'number') batteries[whose] = b;
}
function onPacket(r) {
  if (!r || typeof r.advData !== 'string') return; // the start or the end of listening
  let from = r.addr.toLowerCase(), d = BLE.GAP.parseServiceData(r.advData, 'fcd2');
  if (BUTTON && from === BUTTON.addr) onButton(d);
  if (DOOR && from === SENSOR.addr) onDoor(d);
}
function onScan(event, r) { handle(r, onPacket); }
function listen() {                    // at the start, and again at a beat if it has ended
  if (BLE.Scanner.isRunning()) return;
  let addrs = [];                      // in small and in capital letters: how the Shelly compares them isn't said
  if (BUTTON) addrs.push(BUTTON.addr, BUTTON.addr.toUpperCase());
  if (DOOR) addrs.push(SENSOR.addr, SENSOR.addr.toUpperCase());
  if (!BLE.Scanner.start({ duration_ms: BLE.Scanner.INFINITE_SCAN, active: false, filters: [{ addrs: addrs }] })) failed('Bluetooth does not listen');
}
