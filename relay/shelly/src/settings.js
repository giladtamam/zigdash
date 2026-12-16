// The Shelly's own settings (the plan's §7), read at the start and each hour, and at each beat while something is wrong. While one
// isn't as it should be there are no passes and no button, and each status names it.
let bad = null;                        // the names of those that are wrong, at most 8; null: not read yet
let wrong = [], asked = -1;            // of the reading that goes on now; asked: which of LISTS, -1: none goes on

// name=value: exactly so, and one that this firmware doesn't know is wrong too. A name alone: off, or this model doesn't have it.
// In one string, as it takes a quarter of the memory of a list.
const WANT = 'switch:0.in_mode=detached,switch:0.in_locked=' + LOCKED + ',switch:0.initial_state=off,switch:0.auto_on=false,' +
  'switch:0.auto_off=true,switch:0.auto_off_delay=2,' +
  'input:0.type=switch,input:0.factory_reset=false,input:0.invert=false,input:0.enable=' + (SENSOR === 'wired') + ',' +
  'mqtt.topic_prefix=zg/' + ID + ',mqtt.ssl_ca=' + CA + ',mqtt.enable_rpc=false,mqtt.enable_control=false,mqtt.rpc_ntf=false,mqtt.status_ntf=false,' +
  'ble.rpc.enable=false,wifi.ap.enable=false,cloud.enable,matter.enable,zigbee.enable,modbus.enable,ws.enable,' +
  'sys.rpc_udp.listen_port,sys.debug.mqtt.enable,sys.debug.websocket.enable,sys.debug.udp.addr,';
const LISTS = ['Schedule.List', 'Webhook.List', 'Script.List', 'Shelly.GetComponents']; // empty, but for our own two programs

function readSettings() {
  wrong = [];
  if (asked >= 0) { wrong.push(LISTS[asked]); return judge(); } // no answer since the last beat
  let part = null, config = null;      // the component read last: each is read once
  for (let a = 0, b = 0; a < WANT.length; a = b + 1) {
    b = WANT.indexOf(',', a);
    let want = WANT.slice(a, b).split('='), path = want[0].split('.');
    if (path[0] !== part) { part = path[0]; config = Shelly.getComponentConfig(part); }
    let v = config;
    for (let i = 1; i < path.length; i++) v = v === null || v === undefined ? undefined : v[path[i]];
    if (want.length > 1 ? '' + v !== want[1] : v) wrong.push(want[0]);
  }
  if (Shelly.getDeviceInfo().auth_en !== true) wrong.push('password');
  askNext();
}
function askNext() {
  asked++;
  if (asked >= LISTS.length) return judge();
  Shelly.call(LISTS[asked], asked === 3 ? { dynamic_only: true } : {}, reply, onList);
}
function onList(r, code) {
  if (asked < 0) return;               // it came too late
  let list = !code && r && (r.jobs || r.hooks || r.scripts || r.components);
  if (!list || !list.push) wrong.push(LISTS[asked]);
  else for (let i = 0; i < list.length; i++) {
    let x = list[i];
    if (asked === 2 ? x.id !== Script.id && x.id !== OTHER && (x.enable || x.running) : ('' + x.key).indexOf('script:') !== 0) wrong.push(LISTS[asked] + ' ' + plain(x.key || x.id, 30));
  }
  askNext();
}
function judge() {
  asked = -1;
  bad = wrong.slice(0, 8);
  checked = !bad.length;
  if (!checked) last = null;           // a pass given before is nothing any more
}
