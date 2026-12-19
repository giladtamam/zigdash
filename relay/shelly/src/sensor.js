// The sensor on the closed gate. Wired: a magnet contact on the Shelly's own input; a cut cable reads as open.
let batteries = {};                    // of the button and of a Bluetooth sensor

function sensor() {                    // null: there is none
  if (DOOR) return time() - when.door < 180000 ? door : 'unknown'; // silent for 3 minutes
  if (!SENSOR) return null;
  let s = Shelly.getComponentStatus('input', 0).state;
  return s === true ? 'closed' : s === false ? 'open' : 'unknown';
}
