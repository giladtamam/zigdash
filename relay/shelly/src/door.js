// Only with a Bluetooth sensor on the closed gate. It can miss a change for a minute, so it only shows "Open" and "Closed".
let door = 'unknown';                  // its last word
let doorN = +load('door'), doorKept = doorN; // the number of its last packet; stored once an hour, as it speaks every minute

function onDoor(d) {
  let p = unsealed(d, SENSOR, doorN);
  if (!p) return;
  doorN = p.n;
  battery('sensor', p.v);
  let w = value(p.v, 0x2d), was = sensor();
  if (w === undefined) return;
  door = w ? 'open' : 'closed';
  when.door = time();
  if (door !== was) tell();
}
function keepDoor() {
  if (doorN !== doorKept && store('door', doorN)) doorKept = doorN;
}
