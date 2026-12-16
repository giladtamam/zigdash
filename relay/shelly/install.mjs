// The settings of the plan's §7, as the Shelly's own commands.
/** [b]: the box's file as readBox() gives it. */
export function settings(b) {
  return [
    // In any other mode the gate's own movement would switch the contact; and an input toggled five times in the first minute after a
    // start would reset the Shelly. With no wired sensor the input is off and locked: nothing can come in there.
    ['Switch.SetConfig', { id: 0, config: { in_mode: 'detached', in_locked: b.locked, initial_state: 'off', auto_on: false, auto_off: true, auto_off_delay: 2 } }],
    ['Input.SetConfig', { id: 0, config: { type: 'switch', invert: false, factory_reset: false, enable: b.sensor === 'wired' } }],
    ['BLE.SetConfig', { config: { enable: true, rpc: { enable: false } } }],
    ['Cloud.SetConfig', { config: { enable: false } }],
    ['Matter.SetConfig', { config: { enable: false } }],
    ['Modbus.SetConfig', { config: { enable: false } }],
    ['Ws.SetConfig', { config: { enable: false } }],
    ['Sys.SetConfig', { config: { debug: { mqtt: { enable: false }, websocket: { enable: false }, udp: { addr: null } }, rpc_udp: { dst_addr: null, listen_port: null } } }],
    ['Mqtt.SetConfig', { config: { enable: true, ssl_ca: b.ca, topic_prefix: `zg/${b.id}`, rpc_ntf: false, status_ntf: false, enable_rpc: false, enable_control: false } }],
    ['Wifi.SetConfig', { config: { ap: { enable: false } } }],
  ];
}
