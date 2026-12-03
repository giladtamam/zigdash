// Run: node --test hub/test/
// The fake Shelly 1 Gen4 (fake-shelly.js), groundwork for a Shelly gate kind:
// it answers as Shelly's Gen2+ API docs say a real one does over MQTT.
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { fakeShelly } = require('./fake-shelly.js');

const T0 = Date.UTC(2026, 11, 3, 12, 0, 0);

function shelly(t, opts) {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: T0 });
  const s = fakeShelly(opts);
  t.after(() => s.stop());
  return s;
}

const result = (s, method, params) => {
  const r = s.call(method, params);
  assert.ok(r, `${method}: no reply`);
  assert.equal(r.error, undefined, `${method}: ${r.error && r.error.message}`);
  return r.result;
};

test('a request on <prefix>/rpc is answered on <src>/rpc with the device id as src', (t) => {
  const s = shelly(t);
  assert.equal(s.prefix, 'shelly1g4-a1b2c3d4e5f6');
  s.mqttIn('shelly1g4-a1b2c3d4e5f6/rpc', JSON.stringify({ id: 7, src: 'zigdash/shelly', method: 'Shelly.GetDeviceInfo' }));
  const r = JSON.parse(s.at('zigdash/shelly/rpc'));
  assert.equal(r.id, 7);
  assert.equal(r.src, 'shelly1g4-a1b2c3d4e5f6');
  assert.equal(r.dst, 'zigdash/shelly');
  assert.equal(r.result.id, 'shelly1g4-a1b2c3d4e5f6');
  assert.equal(r.result.mac, 'A1B2C3D4E5F6');
  assert.equal(r.result.gen, 4);
  for (const k of ['model', 'fw_id', 'ver', 'app', 'auth_en', 'auth_domain']) assert.ok(k in r.result, k);
  // Another topic, or a frame without src: nothing comes back.
  const n = s.published.length;
  s.mqttIn('other/rpc', JSON.stringify({ id: 8, src: 'x', method: 'Shelly.GetDeviceInfo' }));
  s.mqttIn(`${s.prefix}/rpc`, JSON.stringify({ id: 9, method: 'Shelly.GetDeviceInfo' }));
  s.mqttIn(`${s.prefix}/rpc`, 'not json');
  assert.equal(s.published.length, n);
});

test('errors as in the docs: missing id, bad id, unknown method', (t) => {
  const s = shelly(t);
  assert.deepEqual(s.call('Switch.GetStatus', {}).error, { code: -103, message: "Missing required 'id'" });
  assert.deepEqual(s.call('Input.GetStatus', { id: 7 }).error, { code: -105, message: 'Bad id=7' });
  assert.deepEqual(s.call('Switch.Set', { id: 0 }).error.code, -103);
  assert.equal(s.call('Light.Set', { id: 0, on: true }).error.code, 404);
  assert.equal(s.call('Switch.SetConfig', { id: 0, config: { in_mode: 'cycle' } }).error.code, -103);
  assert.equal(s.call('Sys.SetConfig', { config: { device: { mac: '000000000000' } } }).error.code, -103);
  assert.equal(s.call('Cloud.SetConfig', { config: { nope: 1 } }).error.code, -103);
  assert.equal(s.call('Sys.SetConfig', { config: { ui_data: null } }).error.code, -103);
  assert.equal(s.call('Switch.SetConfig', { id: 0, config: { power_restore_delay: 0 } }).error.code, -103);
  assert.equal(s.call('Switch.SetConfig', { id: 0, config: { auto_off_delay: -5 } }).error.code, -103);
});

test('Switch.Set answers was_on and notifies the change on <prefix>/events/rpc', (t) => {
  const s = shelly(t);
  assert.deepEqual(result(s, 'Switch.Set', { id: 0, on: true }), { was_on: false });
  assert.deepEqual(result(s, 'Switch.Set', { id: 0, on: true }), { was_on: true });
  const frame = JSON.parse(s.at(`${s.prefix}/events/rpc`));
  assert.equal(frame.method, 'NotifyStatus');
  assert.equal(frame.src, s.id);
  assert.equal(frame.params.ts, T0 / 1000);
  assert.deepEqual(frame.params['switch:0'], { id: 0, output: true, source: 'MQTT' });
  assert.equal(s.notifications().length, 1, 'no notification when nothing changed');
  const st = result(s, 'Switch.GetStatus', { id: 0 });
  assert.equal(st.output, true);
  assert.equal(st.source, 'MQTT');
  assert.equal(st.tag, null);
  result(s, 'Switch.Set', { id: 0, on: false, tag: 'zigdash' });
  assert.deepEqual(s.notifications().at(-1)['switch:0'], { id: 0, output: false, source: 'MQTT', tag: 'zigdash' });
  assert.equal(result(s, 'Switch.GetStatus', { id: 0 }).tag, 'zigdash');
});

test('toggle_after turns it back off, with the timer in the status meanwhile', (t) => {
  const s = shelly(t);
  result(s, 'Switch.Set', { id: 0, on: true, toggle_after: 2 });
  assert.deepEqual(s.notifications().at(-1)['switch:0'], { id: 0, output: true, source: 'MQTT', timer_started_at: T0 / 1000, timer_duration: 2, timer_type: 'toggle_after' });
  assert.equal(result(s, 'Switch.GetStatus', { id: 0 }).timer_duration, 2);
  t.mock.timers.tick(1999);
  assert.equal(s.output, true);
  t.mock.timers.tick(1);
  assert.equal(s.output, false);
  // The timer keys leave the status, so they are notified as null.
  assert.deepEqual(s.notifications().at(-1)['switch:0'], { id: 0, output: false, source: 'timer', timer_started_at: null, timer_duration: null, timer_type: null });
  assert.equal(result(s, 'Switch.GetStatus', { id: 0 }).timer_duration, undefined);
});

test('Switch config: auto_off turns it off, and the config round-trips', (t) => {
  const s = shelly(t);
  const before = result(s, 'Switch.GetConfig', { id: 0 });
  for (const k of ['auto_off', 'auto_off_delay', 'initial_state', 'in_mode']) assert.ok(k in before, k);
  assert.deepEqual(result(s, 'Switch.SetConfig', { id: 0, config: { auto_off: true, auto_off_delay: 5 } }), { restart_required: false });
  assert.deepEqual(s.notifications().at(-1).sys, { cfg_rev: 1 });
  const ev = JSON.parse(s.at(`${s.prefix}/events/rpc`));
  assert.equal(ev.method, 'NotifyEvent');
  assert.deepEqual(ev.params.events, [{ component: 'switch:0', id: 0, event: 'config_changed', restart_required: false, ts: T0 / 1000, cfg_rev: 1 }]);
  result(s, 'Switch.SetConfig', { id: 0, config: {} });
  assert.equal(result(s, 'Sys.GetConfig').cfg_rev, 1, 'an empty change is no change');
  assert.equal(result(s, 'Switch.GetConfig', { id: 0 }).auto_off_delay, 5);
  result(s, 'Switch.Set', { id: 0, on: true });
  t.mock.timers.tick(5000);
  assert.equal(s.output, false);
});

test('Sys, Cloud, BLE, Matter and MQTT configs round-trip', (t) => {
  const s = shelly(t);
  const sets = {
    Sys: { location: { tz: 'Europe/Sofia' } },
    Cloud: { enable: true },
    BLE: { rpc: { enable: false } },
    Matter: { enable: false },
    MQTT: { status_ntf: true },
  };
  for (const [c, patch] of Object.entries(sets)) {
    const r = result(s, `${c}.SetConfig`, { config: patch });
    assert.deepEqual(r, { restart_required: c === 'MQTT' || c === 'BLE' }, c);
  }
  assert.equal(result(s, 'Sys.GetConfig').location.tz, 'Europe/Sofia');
  assert.equal(result(s, 'Sys.GetConfig').location.lat, 32.794, 'the rest of location is kept');
  assert.equal(result(s, 'Sys.GetConfig').cfg_rev, 5);
  assert.deepEqual(result(s, 'Cloud.GetConfig'), { enable: true, server: 'iot.shelly.cloud:6012/jrpc' });
  assert.deepEqual(result(s, 'BLE.GetConfig'), { rpc: { enable: false } });
  assert.deepEqual(result(s, 'Matter.GetConfig'), { enable: false });
  assert.equal(result(s, 'Mqtt.GetConfig').status_ntf, true, 'method names match without case');
  // The MQTT password is set with the user and never shown.
  result(s, 'MQTT.SetConfig', { config: { user: 'shelly', pass: 'secret' } });
  assert.equal(result(s, 'MQTT.GetConfig').user, 'shelly');
  assert.ok(!('pass' in result(s, 'MQTT.GetConfig')));
});

test('Input.GetStatus, Wifi.GetStatus and the lists', (t) => {
  const s = shelly(t);
  s.scripts.push({ id: 1, name: 'gate', enable: true, running: true });
  s.schedules.jobs.push({ id: 1, enable: true, timespec: '0 0 8 * * MON', calls: [{ method: 'Switch.Set', params: { id: 0, on: false } }] });
  s.schedules.rev = 1;
  assert.deepEqual(result(s, 'Input.GetStatus', { id: 0 }), { id: 0, state: false });
  const w = result(s, 'Wifi.GetStatus');
  for (const k of ['sta_ip', 'status', 'ssid', 'rssi']) assert.ok(k in w, k);
  assert.deepEqual(result(s, 'Script.List'), { scripts: [{ id: 1, name: 'gate', enable: true, running: true }] });
  assert.equal(result(s, 'Schedule.List').jobs.length, 1);
  assert.equal(result(s, 'Schedule.List').rev, 1);
  assert.deepEqual(result(s, 'Webhook.List'), { hooks: [], rev: 0 });
});

test('the input drives the switch per in_mode', (t) => {
  const s = shelly(t);
  s.setInput(true); // follow
  assert.deepEqual(s.notifications().at(-2)['input:0'], { id: 0, state: true });
  assert.equal(s.output, true);
  s.setInput(false);
  assert.equal(s.output, false);
  s.configure('switch', { in_mode: 'flip' });
  s.setInput(true);
  assert.equal(s.output, true, 'each flip toggles');
  s.setInput(false);
  assert.equal(s.output, false);
  assert.throws(() => s.configure('switch', { in_mode: 'momentary' }), /in_mode/, 'only for a stateless input');
  s.configure('switch', { in_mode: 'activate', auto_off: true, auto_off_delay: 10 });
  t.mock.timers.tick(6000);
  s.setInput(false); s.setInput(true);
  assert.equal(s.output, true);
  t.mock.timers.tick(6000);
  assert.equal(s.output, true, 'each trigger restarts auto_off');
  t.mock.timers.tick(4000);
  assert.equal(s.output, false);
  s.configure('switch', { in_mode: 'detached', auto_off: false });
  s.setInput(false);
  s.setInput(true);
  assert.equal(s.output, false, 'detached: the input does nothing');
  assert.equal(result(s, 'Input.GetStatus', { id: 0 }).state, true);
});

test('offline: the Last Will says false, and requests go unanswered', (t) => {
  const s = shelly(t);
  assert.deepEqual(s.all(`${s.prefix}/online`), [{ topic: `${s.prefix}/online`, payload: 'true', retain: true }]);
  s.goOffline();
  assert.equal(s.at(`${s.prefix}/online`), 'false');
  assert.equal(s.call('Switch.Set', { id: 0, on: true }), undefined);
  assert.equal(s.output, false);
  s.goOnline();
  assert.equal(s.at(`${s.prefix}/online`), 'true');
  assert.ok(s.call('Switch.Set', { id: 0, on: true }).result);
});

test('a power cut applies initial_state', (t) => {
  const s = shelly(t);
  const cut = (initial, during) => { s.configure('switch', { initial_state: initial }); s.powerCut(during); return s.output; };
  result(s, 'Switch.Set', { id: 0, on: true });
  assert.equal(cut('restore_last'), true);
  assert.equal(cut('off'), false);
  assert.equal(cut('on'), true);
  assert.equal(cut('match_input', () => s.setInput(true)), true, 'the input flipped while the power was off');
  assert.equal(cut('match_input', () => s.setInput(false)), false);
  assert.equal(result(s, 'Switch.GetStatus', { id: 0 }).source, 'init');
  assert.deepEqual(s.all(`${s.prefix}/online`).slice(-2).map((m) => m.payload), ['false', 'true']);
  // A running toggle_after timer does not survive the cut.
  s.configure('switch', { initial_state: 'on' });
  result(s, 'Switch.Set', { id: 0, on: true, toggle_after: 3 });
  s.powerCut();
  t.mock.timers.tick(3000);
  assert.equal(s.output, true);
});

test('changes behind the Engine\'s back show in GetConfig, and MQTT changes wait for a restart', (t) => {
  const s = shelly(t);
  s.configure('switch', { auto_off: true, auto_off_delay: 30 });
  assert.equal(result(s, 'Switch.GetConfig', { id: 0 }).auto_off, true);
  s.configure('cloud', { enable: true });
  assert.throws(() => s.configure('switch', { initial_state: 'sometimes' }), /initial_state/);
  s.configure('mqtt', { topic_prefix: 'home/gate', status_ntf: true });
  assert.equal(s.prefix, 'shelly1g4-a1b2c3d4e5f6', 'until it restarts');
  s.powerCut();
  assert.equal(s.prefix, 'home/gate');
  assert.equal(s.at('home/gate/online'), 'true');
  assert.equal(s.call('Shelly.GetDeviceInfo').src, s.id);
  result(s, 'Switch.Set', { id: 0, on: true });
  assert.equal(JSON.parse(s.at('home/gate/status/switch:0')).output, true);
  assert.ok(s.at('home/gate/events/rpc'));
});

test('power_restore_delay holds initial_state back, and a command cancels it', (t) => {
  const s = shelly(t);
  s.configure('switch', { initial_state: 'match_input', power_restore_delay_enable: true, power_restore_delay: 10 });
  s.powerCut(() => s.setInput(true));
  assert.equal(s.output, false);
  const st = result(s, 'Switch.GetStatus', { id: 0 });
  assert.equal(st.timer_type, 'power_restore_delay');
  assert.equal(st.timer_duration, 10);
  // Detached, so flipping the input is no command: it is read when the delay ends, not at boot.
  s.configure('switch', { in_mode: 'detached' });
  s.powerCut(() => s.setInput(false));
  s.setInput(true);
  t.mock.timers.tick(10000);
  assert.equal(s.output, true);
  assert.equal(s.notifications().at(-1)['switch:0'].source, 'power_restore_delay');

  s.configure('switch', { initial_state: 'on' });
  s.powerCut();
  result(s, 'Switch.Set', { id: 0, on: false });
  t.mock.timers.tick(10000);
  assert.equal(s.output, false, 'the command cancelled the countdown');
  s.configure('switch', { power_restore_delay: null });
  assert.equal(result(s, 'Switch.GetConfig', { id: 0 }).power_restore_delay, 60, 'null resets it');
});
