// The first program, last part: the server's messages, the statuses, and what happens every 30 s.
const DOWN = 'zg/' + ID + '/down/', UP = 'zg/' + ID + '/up/';
let from = seen, beats = 0;            // from: the running time when this program started
let tells = {};                        // what the last status told of err and down

function up(what, body) { MQTT.publish(UP + what, JSON.stringify(body), 0, false); }
function onMessage(topic, text) {
  try {
    let m = JSON.parse(text), what = topic.slice(DOWN.length);
    if (!m) return;
    if (what === 'ask') onAsk(m.n);
    if (what === 'press') onPress(m.n, m.pass);
    if (what === 'ok') onOk(m);
  } catch (e) { failed(e); }
}
function subscribe() {                 // one subscription for all it hears. Whether one outlives a new connection isn't said, so it's made anew
  MQTT.unsubscribe(DOWN + '#');
  MQTT.subscribe(DOWN + '#', onMessage);
}
function status() {
  watch();                             // in closings.js
  stop('tell');                        // one that waits has nothing more to say
  when.told = time();                  // a running time that starts over is seen here, so within a minute
  tells = { err: err, down: down };
  let b = {
    v: V, step: STEP, fw: Shelly.getDeviceInfo().ver, up: seen, from: from, starts: kept.starts, guard: !down, err: err,
    sensor: sensor(), batteries: batteries, button: !BUTTON ? null : !heard || !heardKept ? 'lost' : !buttonOff, bad: bad,
    stored: stored, closed: isClosed ? seen - when.closed : 0, list: kept.list
  };
  let s = Shelly.getComponentStatus('switch', 0); // one after the other, as the Shelly's memory is small
  b.tC = s.temperature ? s.temperature.tC : null;
  s = Shelly.getComponentStatus('wifi');
  b.rssi = s ? s.rssi : null;
  s = Shelly.getComponentStatus('script', Script.id);
  b.mem = s ? s.mem_free : null;
  s = null;
  up('alive', b);
}
function tell() {                      // a status soon: at most one in 2 s, and never from inside what the Shelly tells
  let ms = when.told + 2000 - time();
  after('tell', ms > 50 ? ms : 50, status);
}
function onStatus(s) {                 // each change of anything, as the Shelly tells it
  if (!s || !s.delta) return;
  if (s.component === 'switch:0' && typeof s.delta.output === 'boolean') { onContact(s); tell(); }
  if (s.component === 'input:0') tell(); // a wired sensor; with none the input is off
}
function onEvent(e) {                  // the guard has no way of its own to the server
  if (e.info && e.info.event === 'zg_err') failed('guard: ' + e.info.data.text);
}
function onConnect() {
  subscribe();
  tell();
}
function lookAfter() { Shelly.call('Script.GetStatus', { id: OTHER }, reply, found); } // the guard
function beat() {                      // every 30 s. Each on its own, so that an error in one doesn't stop the others
  beats++;
  let hourly = beats % 120 === 0;
  fire(lookAfter);
  if (!bad || bad.length || hourly) fire(readSettings);
  if (RADIO) fire(listen);
  if (DOOR && hourly) fire(keepDoor);
  if (beats % 2 === 0) fire(status);
}

Timer.set(30000, true, fire, beat);
Shelly.addStatusHandler(handle, onStatus);
Shelly.addEventHandler(handle, onEvent);
MQTT.setConnectHandler(fire, onConnect);
fire(readSettings);
if (RADIO) { BLE.Scanner.subscribe(onScan); fire(listen); }
if (MQTT.isConnected()) fire(onConnect); // this program was started again while the Shelly went on
