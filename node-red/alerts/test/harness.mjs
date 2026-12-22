// Runs the function-node bodies in node-red/alerts/*.js as Node-RED would,
// through a scripted day at home, and checks what gets published.
// Usage: node node-red/alerts/test/harness.mjs
import crypto from 'node:crypto';
import fs from 'node:fs';
import assert from 'node:assert/strict';
const dir = new URL('../', import.meta.url).pathname;
const load = name => new Function('msg', 'flow', 'env', 'node', 'Buffer', 'crypto', fs.readFileSync(dir + name + '.js', 'utf8'));
const fns = Object.fromEntries(['ingest', 'restore', 'watch', 'push', 'result', 'test', 'heartbeat'].map(n => [n, load(n)]));

let store = {};
const flow = { get: k => store[k], set: (k, v) => { store[k] = v; } };
const warnings = [];
const node = { warn: w => warnings.push(w), error: w => warnings.push('ERR ' + w) };
const run = (name, msg) => {
    const r = fns[name](msg, flow, { get: () => undefined }, node, Buffer, crypto);
    if (r === null || r === undefined) return [[]];
    if (!Array.isArray(r)) return [[r]];
    return r.map(o => o === null || o === undefined ? [] : Array.isArray(o) ? o : [o]);
};
const topicOf = outs => Object.fromEntries(outs.map(m => [m.topic, m.payload]));

// A fake phone: its Web Push keys, so the harness can decrypt what the hub sends.
const phoneEcdh = crypto.createECDH('prime256v1'); phoneEcdh.generateKeys();
const phoneAuth = crypto.randomBytes(16);
const decrypt = body => {
    const salt = body.subarray(0, 16), asPub = body.subarray(21, 86), ct = body.subarray(86);
    const secret = phoneEcdh.computeSecret(asPub);
    const ikm = Buffer.from(crypto.hkdfSync('sha256', secret, phoneAuth, Buffer.concat([Buffer.from('WebPush: info\0'), phoneEcdh.getPublicKey(), asPub]), 32));
    const cek = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: aes128gcm\0'), 16));
    const nonce = Buffer.from(crypto.hkdfSync('sha256', ikm, salt, Buffer.from('Content-Encoding: nonce\0'), 12));
    const d = crypto.createDecipheriv('aes-128-gcm', cek, nonce);
    d.setAuthTag(ct.subarray(ct.length - 16));
    const plain = Buffer.concat([d.update(ct.subarray(0, ct.length - 16)), d.final()]);
    return JSON.parse(plain.subarray(0, plain.length - 1).toString());
};
const { privateKey, publicKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
const pubJwk = publicKey.export({ format: 'jwk' });
const vapidPub = Buffer.concat([Buffer.from([4]), Buffer.from(pubJwk.x, 'base64url'), Buffer.from(pubJwk.y, 'base64url')]).toString('base64url');

const config = {
    version: 1, connection: 'home-1', home: 'My Home', base: 'zigbee2mqtt', timeZone: 'Asia/Jerusalem',
    vapid: { publicKey: vapidPub, privateJwk: privateKey.export({ format: 'jwk' }) },
    phones: [{ id: 'p1', name: 'Galaxy', endpoint: 'https://fcm.googleapis.com/fcm/send/abc', p256dh: phoneEcdh.getPublicKey().toString('base64url'), auth: phoneAuth.toString('base64url') },
             { id: 'p2', name: 'Old phone', endpoint: 'https://fcm.googleapis.com/fcm/send/old', p256dh: phoneEcdh.getPublicKey().toString('base64url'), auth: phoneAuth.toString('base64url') }],
    ntfy: { server: 'https://ntfy.sh', topic: 'zd-test' }, pushover: null,
    text: { leak: '💧 Leak — {name} ({home})', leakCleared: '✅ {name} is dry again', opened: '🚪 {name} opened ({home})', battery: '🔋 Battery low — {name}, {value}% ({home})', test: 'ZigDash test alert' },
    alerts: [
        { id: 'a1', kind: 'leak', devices: [{ ieee: '0x1', topic: 'zigbee2mqtt/Kitchen sensor', name: 'Kitchen sensor' }] },
        { id: 'a2', kind: 'opened', devices: [{ ieee: '0x2', topic: 'zigbee2mqtt/Front door', name: 'Front door' }], from: '23:00', to: '06:00' },
        { id: 'a3', kind: 'battery', devices: [{ ieee: '0x3', topic: 'zigbee2mqtt/Bedroom sensor', name: 'Bedroom sensor' }], threshold: 20 },
        { id: 'a4', kind: 'smoke', enabled: false, devices: [{ ieee: '0x4', topic: 'zigbee2mqtt/Off detector', name: 'Off detector' }] },
    ],
};
const at = (h, m = 0) => { // a Date whose wall time in Asia/Jerusalem is h:m today
    const d = new Date(); const local = new Date(d.toLocaleString('en-US', { timeZone: 'Asia/Jerusalem' }));
    const diff = d - local; local.setHours(h, m, 0, 0); return new Date(local.getTime() + diff);
};
const RealDate = Date;
const clock = t => { globalThis.Date = class extends RealDate { constructor(...a) { super(...(a.length ? a : [t])); } static now() { return t.getTime(); } }; };

let step = 0;
const check = (what, fn) => { step++; try { fn(); console.log(`ok ${step}: ${what}`); } catch (e) { console.log(`FAIL ${step}: ${what}\n   ${e.message}`); process.exitCode = 1; } };

// 1. Config arrives.
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(config) });
check('config indexed by topic; a switched-off alert is left out', () => assert.deepEqual(Object.keys(store.index).sort(), ['zigbee2mqtt/Bedroom sensor', 'zigbee2mqtt/Front door', 'zigbee2mqtt/Kitchen sensor']));

// 2. Retained memory: nothing yet.
run('restore', { topic: 'zigdash/alerts/state', payload: '' });

// 3. A dry kitchen sensor reports: seeds, no alert.
clock(at(14));
let [ev, pub] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: false, battery: 90 } });
check('first dry report only seeds', () => { assert.equal(ev.length, 0); assert.ok(topicOf(pub)['zigdash/alerts/state']); });

// 4. Same report again (a /get republish): nothing.
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: false } });
check('a republish of the same state is silent', () => { assert.equal(ev.length, 0); assert.equal(pub.length, 0); });

// 5. Leak!
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: true } });
check('dry -> wet fires a leak', () => { assert.equal(ev.length, 1); assert.equal(ev[0].payload.kind, 'leak'); assert.equal(ev[0].payload.connection, 'home-1'); assert.equal(ev[0].payload.cleared, false); assert.equal(ev[0].payload.name, 'Kitchen sensor'); });
check('recent alerts published', () => assert.equal(JSON.parse(topicOf(pub)['zigdash/alerts/recent'])[0].kind, 'leak'));
let [reqs] = run('push', ev[0]);
check('one push per live phone, plus ntfy', () => {
    assert.deepEqual(reqs.map(r => r.phone || r.channel), ['p1', 'p2', 'ntfy']);
    const r = reqs[0];
    assert.equal(r.headers.Urgency, 'high'); assert.equal(r.headers['Content-Encoding'], 'aes128gcm');
    assert.match(r.headers.Authorization, /^vapid t=.+,k=.+$/);
    assert.equal(decrypt(r.payload).kind, 'leak');
    assert.equal(reqs[2].payload, '💧 Leak — Kitchen sensor (My Home)');
    assert.equal(reqs[2].headers.Priority, '5');
});
check('VAPID JWT verifies against the public key', () => {
    const t = reqs[0].headers.Authorization.match(/t=([^,]+)/)[1];
    const [h, p, s] = t.split('.');
    assert.ok(crypto.verify('sha256', Buffer.from(h + '.' + p), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')));
    assert.equal(JSON.parse(Buffer.from(p, 'base64url')).aud, 'https://fcm.googleapis.com');
});

// 6. Leak republished while still wet: silent. Then it dries: cleared alert.
[ev] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: true, linkquality: 10 } });
check('still wet is silent', () => assert.equal(ev.length, 0));
[ev] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: false } });
check('wet -> dry fires cleared', () => { assert.equal(ev[0].payload.cleared, true); });
[reqs] = run('push', ev[0]);
check('cleared text and lower priority', () => { assert.equal(reqs[2].payload, '✅ Kitchen sensor is dry again'); assert.equal(reqs[2].headers.Priority, '4'); });

// 7. Old phone's registration is gone: 410 marks it dead.
[pub] = run('result', { statusCode: 410, phone: 'p2', payload: '' });
check('410 marks the phone dead and publishes state', () => { assert.ok(store.dead.p2); assert.ok(topicOf(pub)['zigdash/alerts/state']); });
[reqs] = run('push', ev[0]);
check('a dead phone is skipped', () => assert.deepEqual(reqs.map(r => r.phone || r.channel), ['p1', 'ntfy']));

// 8. Door at 14:00 (outside 23:00-06:00): opening is silent. At 02:00: fires. Open stays open: silent.
run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: true } });
[ev] = run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: false } });
check('door opened at 14:00 is outside the hours', () => assert.equal(ev.length, 0));
run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: true } });
clock(at(2));
[ev] = run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: false } });
check('door opened at 02:00 fires', () => assert.equal(ev[0]?.payload.kind, 'opened'));
[ev] = run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: false } });
check('door still open is silent', () => assert.equal(ev.length, 0));

// 9. Battery: 80 seeds; 15 fires; 12 silent; 50 clears the mark; 10 fires again.
[ev] = run('watch', { topic: 'zigbee2mqtt/Bedroom sensor', payload: { battery: 80 } });
check('battery 80 seeds', () => assert.equal(ev.length, 0));
[ev] = run('watch', { topic: 'zigbee2mqtt/Bedroom sensor', payload: { battery: 15 } });
check('battery 15 fires with the value', () => { assert.equal(ev[0].payload.kind, 'battery'); assert.equal(ev[0].payload.value, 15); });
[reqs] = run('push', ev[0]);
check('battery text', () => assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '🔋 Battery low — Bedroom sensor, 15% (My Home)'));
[ev] = run('watch', { topic: 'zigbee2mqtt/Bedroom sensor', payload: { battery: 12 } });
check('battery 12 is silent (already reported)', () => assert.equal(ev.length, 0));
run('watch', { topic: 'zigbee2mqtt/Bedroom sensor', payload: { battery: 50 } });
[ev] = run('watch', { topic: 'zigbee2mqtt/Bedroom sensor', payload: { battery: 10 } });
check('after a new battery, low fires again', () => assert.equal(ev.length, 1));

// 10. Restart: memory comes back from the retained state; a leak republish does not refire.
const retainedState = topicOf(run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: true } })[1])['zigdash/alerts/state'];
store = {};
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(config) });
run('restore', { topic: 'zigdash/alerts/state', payload: retainedState });
[ev] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: true } });
check('after a restart with memory, the retained wet state does not refire', () => assert.equal(ev.length, 0));
check('dead phones survive the restart', () => assert.ok(store.dead.p2));

// 11. Restart with NO memory: a leak in progress at first sight fires (better late than never); an open door does not.
store = {};
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(config) });
run('restore', { topic: 'zigdash/alerts/state', payload: '' });
[ev] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: true } });
check('a leak at first sight with no memory fires', () => assert.equal(ev.length, 1));
[ev] = run('watch', { topic: 'zigbee2mqtt/Front door', payload: { contact: false } });
check('an open door at first sight does not', () => assert.equal(ev.length, 0));

// 12. Test alert to one phone, and its result.
[ev] = run('test', { topic: 'zigdash/alerts/test', payload: '{"phone":"p1"}' });
[reqs] = run('push', ev[0]);
check('a test goes only to the asked phone', () => { assert.deepEqual(reqs.map(r => r.phone), ['p1']); assert.equal(decrypt(reqs[0].payload).kind, 'test'); });
[pub] = run('result', { statusCode: 201, phone: 'p1', isTest: true, payload: '' });
check('the test result reaches ZigDash', () => assert.deepEqual(JSON.parse(topicOf(pub)['zigdash/alerts/test/result']).ok, true));

// 12b. New keys in a new config: the cached token is not reused.
const before = reqs[0].headers.Authorization;
const k2 = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
const j2 = k2.publicKey.export({ format: 'jwk' });
const pub2 = Buffer.concat([Buffer.from([4]), Buffer.from(j2.x, 'base64url'), Buffer.from(j2.y, 'base64url')]).toString('base64url');
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify({ ...config, vapid: { publicKey: pub2, privateJwk: k2.privateKey.export({ format: 'jwk' }) } }) });
[ev] = run('test', { topic: 'zigdash/alerts/test', payload: '{"phone":"p1"}' });
[reqs] = run('push', ev[0]);
check('a new key pair signs a new token with the new public key', () => {
    const a = reqs[0].headers.Authorization;
    assert.notEqual(a.match(/t=([^,]+)/)[1], before.match(/t=([^,]+)/)[1]);
    assert.equal(a.match(/k=(.+)$/)[1], pub2);
    const [h, p, sg] = a.match(/t=([^,]+)/)[1].split('.');
    assert.ok(crypto.verify('sha256', Buffer.from(h + '.' + p), { key: k2.publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(sg, 'base64url')));
});

// 13. Config removed: everything stops.
run('ingest', { topic: 'zigdash/alerts/config', payload: '' });
[ev] = run('watch', { topic: 'zigbee2mqtt/Kitchen sensor', payload: { water_leak: false } });
check('no config, no alerts', () => { assert.equal(ev.length, 0); assert.equal(store.cfg, null); });
check('heartbeat', () => assert.equal(run('heartbeat', {})[0][0].payload, 'online'));
check('only the 410 was warned about', () => assert.deepEqual(warnings, ['alerts: push answered 410']));

// ---------- 14. v2 alerts: CO + reading limits (docs/design/alert-limits.md) ----------
warnings.length = 0;
store = {};
const configWithPushover = {
    ...config,
    pushover: { user: 'u1', token: 't1' },
};
const v2Rules = {
    version: 2,
    text: {
        co: '⚠️ Carbon monoxide — {name}',
        coValue: '⚠️ Carbon monoxide — {name}, {value} ppm',
        coCleared: '✅ No more carbon monoxide at {name}',
        limitAbove: '📈 {name} — {reading} {value} (above {limit})',
        limitBelow: '📉 {name} — {reading} {value} (below {limit})',
    },
    alerts: [
        { id: 'v2co', kind: 'co', enabled: true, devices: [{ ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO' }] },
        { id: 'v2voc', kind: 'limit', enabled: true, property: 'voc', reading: 'VOC', direction: 'above', limit: 50, unit: 'ppb',
          devices: [{ ieee: '0xair', topic: 'zigbee2mqtt/Air sensor', name: 'Air sensor' }] },
        { id: 'v2temp', kind: 'limit', enabled: true, property: 'temperature', reading: 'Temperature', direction: 'below', limit: 18, unit: '°C',
          devices: [{ ieee: '0xair', topic: 'zigbee2mqtt/Air sensor', name: 'Air sensor' }] },
        { id: 'v2hcho', kind: 'limit', enabled: true, property: 'formaldehyd', reading: 'Formaldehyde', direction: 'above', limit: 0.08, unit: 'mg/m³',
          devices: [{ ieee: '0xair', topic: 'zigbee2mqtt/Air sensor', name: 'Air sensor' }] },
        { id: 'v2co0', kind: 'limit', enabled: true, property: 'co', reading: 'CO', direction: 'above', limit: 0, unit: 'ppm',
          devices: [{ ieee: '0xco', topic: 'zigbee2mqtt/Hallway CO', name: 'Hallway CO' }] },
        { id: 'v2neg', kind: 'limit', enabled: true, property: 'temperature', reading: 'Temperature', direction: 'below', limit: -5, unit: '°C',
          devices: [{ ieee: '0xfrz', topic: 'zigbee2mqtt/Freezer', name: 'Freezer' }] },
    ],
};
let tMs = at(14).getTime();
const setTime = ms => { tMs = ms; clock(new RealDate(ms)); };
setTime(tMs);

run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(configWithPushover) });
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(v2Rules) });
run('restore', { topic: 'zigdash/alerts/state', payload: '' });

// 14a. CO alarm: seed false -> fire true (urgent) -> republish silent -> clear false.
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: false, co: 0 } });
check('CO initial false seeds silently without polluting v1 mem', () => {
    assert.equal(ev.length, 0);
    assert.equal((store.mem || {})['zigbee2mqtt/Hallway CO'], undefined);
    assert.equal(store.mem2['v2co\0zigbee2mqtt/Hallway CO'].active, false);
});
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: true, co: 45 } });
check('CO false -> true fires urgent alarm with ppm and limit co>0', () => {
    const coEv = ev.find(e => e.payload.kind === 'co');
    assert.ok(coEv);
    assert.equal(coEv.payload.cleared, false);
    assert.equal(coEv.payload.value, 45);
    const [reqs] = run('push', coEv);
    const ntfy = reqs.find(r => r.channel === 'ntfy');
    const po = reqs.find(r => r.channel === 'pushover');
    assert.equal(ntfy.headers.Priority, '5');
    assert.equal(ntfy.payload, '⚠️ Carbon monoxide — Hallway CO, 45 ppm');
    assert.equal(po.payload.priority, 2);
    assert.equal(po.payload.retry, 60);
    assert.equal(decrypt(reqs[0].payload).kind, 'co');
});
[ev] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: true, co: 45 } });
check('CO republish while true is silent', () => assert.equal(ev.length, 0));
[ev] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: false, co: 0 } });
check('CO true -> false fires cleared at normal priority and resets co>0 at 0', () => {
    assert.equal(ev.length, 1);
    assert.equal(ev[0].payload.kind, 'co');
    assert.equal(ev[0].payload.cleared, true);
    const [reqs] = run('push', ev[0]);
    assert.equal(reqs.find(r => r.channel === 'ntfy').headers.Priority, '4');
    assert.equal(reqs.find(r => r.channel === 'pushover').payload.priority, 1);
    assert.equal(store.mem2['v2co0\0zigbee2mqtt/Hallway CO'].active, false);
});

// 14b. Fresh hub with carbon_monoxide: true fires immediately.
store = {};
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(configWithPushover) });
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(v2Rules) });
run('restore', { topic: 'zigdash/alerts/state', payload: '' });
[ev] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: true } });
check('CO true at first sight with no memory fires immediately', () => {
    assert.equal(ev.length, 1);
    assert.equal(ev[0].payload.kind, 'co');
    assert.equal(ev[0].payload.value, null);
    const [reqs] = run('push', ev[0]);
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '⚠️ Carbon monoxide — Hallway CO');
});

// 14c. Limit above + deadband + cooldown + chatty sensor zero-state-write + v2-only mem isolation.
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 49, temperature: 19, formaldehyd: 0.05 } });
check('v2-only device seeds mem2 and never touches v1 mem', () => {
    assert.equal(ev.length, 0);
    assert.deepEqual(store.mem || {}, {});
});
let statePubs = 0;
for (let i = 0; i < 50; i++) {
    const [e2, p2] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 40 + (i % 9) } });
    assert.equal(e2.length, 0);
    if (topicOf(p2)['zigdash/alerts/state']) statePubs++;
}
check('50 chatty readings below limit produce zero state writes', () => assert.equal(statePubs, 0));

[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 51 } });
check('VOC 49 -> 51 crosses limit above 50 and sends normal-priority push', () => {
    assert.equal(ev.length, 1);
    assert.equal(ev[0].payload.kind, 'limit');
    assert.equal(ev[0].payload.property, 'voc');
    assert.equal(ev[0].payload.value, 51);
    const [reqs] = run('push', ev[0]);
    assert.equal(reqs.find(r => r.channel === 'ntfy').headers.Priority, '4');
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '📈 Air sensor — VOC 51 ppb (above 50 ppb)');
    assert.equal(reqs.find(r => r.channel === 'pushover').payload.priority, 1);
});
statePubs = 0;
for (let i = 0; i < 50; i++) {
    const [e2, p2] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 48 + (i % 10) } });
    assert.equal(e2.length, 0);
    if (topicOf(p2)['zigdash/alerts/state']) statePubs++;
}
check('50 chatty readings above/within deadband produce zero pushes and zero state writes', () => assert.equal(statePubs, 0));

// Drop past deadband (50 - 2.5 = 47.5 -> 47 resets), then re-cross within 5 min cooldown -> suppressed.
[ev, pub] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 47 } });
check('VOC 47 resets latched state without cleared push', () => {
    assert.equal(ev.length, 0);
    assert.equal(store.mem2['v2voc\0zigbee2mqtt/Air sensor'].active, false);
});
setTime(tMs + 60 * 1000); // +1 min (still in 5 min cooldown)
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 55 } });
check('re-crossing within 5 min cooldown is suppressed and stays unlatched', () => {
    assert.equal(ev.length, 0);
    assert.equal(store.mem2['v2voc\0zigbee2mqtt/Air sensor'].active, false);
});
setTime(tMs + 4 * 60 * 1000); // +5 min total
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 52 } });
check('crossing after 5 min cooldown fires again', () => assert.equal(ev.length, 1));

// 14d. Backward hub clock jump during cooldown must not permanently suppress triggers.
run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 40 } }); // reset
setTime(tMs - 60 * 60 * 1000); // clock jumps back 1 hour
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 55 } });
check('backward clock jump does not permanently suppress limit trigger', () => assert.equal(ev.length, 1));

// 14e. Limit below (temperature < 18, deadband 0.5 -> resets >= 18.5) and negative limit (< -5, resets >= -4.5).
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { temperature: 17 } });
check('temperature below 18 fires with compact °C formatting', () => {
    assert.equal(ev.length, 1);
    const [reqs] = run('push', ev[0]);
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '📉 Air sensor — Temperature 17°C (below 18°C)');
});
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { temperature: 18.2 } });
check('temperature 18.2 stays latched inside 0.5°C deadband', () => assert.equal(store.mem2['v2temp\0zigbee2mqtt/Air sensor'].active, true));
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { temperature: 18.5 } });
check('temperature 18.5 resets below-18 latch', () => assert.equal(store.mem2['v2temp\0zigbee2mqtt/Air sensor'].active, false));

run('watch', { topic: 'zigbee2mqtt/Freezer', payload: { temperature: -4 } });
[ev] = run('watch', { topic: 'zigbee2mqtt/Freezer', payload: { temperature: -5.5 } });
check('negative limit below -5 fires', () => assert.equal(ev.length, 1));
run('watch', { topic: 'zigbee2mqtt/Freezer', payload: { temperature: -4.5 } });
check('negative limit resets at -4.5', () => assert.equal(store.mem2['v2neg\0zigbee2mqtt/Freezer'].active, false));

// 14f. IEEE 754 decimal boundary: formaldehyd > 0.08 resets at exact 0.07 and formats 0.08 without rounding to 0.1.
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { formaldehyd: 0.09 } });
check('formaldehyd 0.09 > 0.08 fires and keeps exact 3-decimal formatting', () => {
    assert.equal(ev.length, 1);
    const [reqs] = run('push', ev[0]);
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '📈 Air sensor — Formaldehyde 0.09 mg/m³ (above 0.08 mg/m³)');
});
run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { formaldehyd: 0.07 } });
check('formaldehyd resets at exact 0.07 despite IEEE 754 0.08-0.01', () => {
    assert.equal(store.mem2['v2hcho\0zigbee2mqtt/Air sensor'].active, false);
});

// 14g. Editing rule threshold changes sig and re-evaluates immediately.
const editedRules = {
    ...v2Rules,
    alerts: v2Rules.alerts.map(a => a.id === 'v2voc' ? { ...a, limit: 30 } : a),
};
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(editedRules) });
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 35 } });
check('editing rule limit changes sig and triggers on new threshold', () => assert.equal(ev.length, 1));

// 14h. Startup arrival order (state -> config -> rules AND state -> rules -> config) preserves both mem and mem2.
const savedState = JSON.stringify({
    mem: { 'zigbee2mqtt/Kitchen sensor': { leak: true } },
    mem2: { 'v2co\0zigbee2mqtt/Hallway CO': { active: true } },
    dead: {},
});
store = {};
run('restore', { topic: 'zigdash/alerts/state', payload: savedState });
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(configWithPushover) });
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(v2Rules) });
check('startup state -> config -> rules preserves mem and mem2', () => {
    assert.equal(store.mem['zigbee2mqtt/Kitchen sensor'].leak, true);
    assert.equal(store.mem2['v2co\0zigbee2mqtt/Hallway CO'].active, true);
});
store = {};
run('restore', { topic: 'zigdash/alerts/state', payload: savedState });
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(v2Rules) });
run('ingest', { topic: 'zigdash/alerts/config', payload: JSON.stringify(configWithPushover) });
check('startup state -> rules -> config preserves mem and mem2', () => {
    assert.equal(store.mem['zigbee2mqtt/Kitchen sensor'].leak, true);
    assert.equal(store.mem2['v2co\0zigbee2mqtt/Hallway CO'].active, true);
});

// 14i. Single-pass template replacement, hideNames cleanup, and missing v2.text English fallbacks.
store.v2 = { version: 2, alerts: [] }; // empty text -> English fallback
[reqs] = run('push', { payload: { v: 1, kind: 'limit', name: 'Sensor {value} $&', home: 'My Home', cleared: false, value: 62, property: 'voc', reading: 'VOC', direction: 'above', limit: 50, unit: 'ppb' } });
check('single-pass template replacement + missing v2.text fallback', () => {
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '📈 Sensor {value} $& — VOC 62 ppb (above 50 ppb)');
});
store.cfg = { ...configWithPushover, hideNames: true };
[reqs] = run('push', { payload: { v: 1, kind: 'co', name: 'Hallway CO', home: 'My Home', cleared: false, value: 45 } });
check('hideNames cleans up coValue em-dash and comma', () => {
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '⚠️ Carbon monoxide — 45 ppm');
});
[reqs] = run('push', { payload: { v: 1, kind: 'limit', name: 'Air sensor', home: 'My Home', cleared: false, value: 62, property: 'voc', reading: 'VOC', direction: 'above', limit: 50, unit: 'ppb' } });
check('hideNames cleans up limit em-dash', () => {
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '📈 VOC 62 ppb (above 50 ppb)');
});

// 14j. Malformed rules, prototype keys/topics, non-string text, non-numeric values, and config-cleared disables v2 rules.
store.cfg = configWithPushover;
run('ingest', { topic: 'zigdash/alerts/rules', payload: '{not json' });
run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify({
    version: 2,
    alerts: [
        { id: '', kind: 'co', devices: [{ topic: 'zigbee2mqtt/X', ieee: '0x', name: 'X' }] },
        { id: 'bad1', kind: 'limit', property: 'voc', direction: 'sideways', limit: 10, devices: [{ topic: 'zigbee2mqtt/X', ieee: '0x', name: 'X' }] },
        { id: 'bad2', kind: 'limit', property: 'voc', direction: 'above', limit: null, devices: [{ topic: 'zigbee2mqtt/X', ieee: '0x', name: 'X' }] },
        { id: 'proto', kind: 'limit', property: 'toString', direction: 'above', limit: 0, devices: [{ topic: 'zigbee2mqtt/Air sensor', ieee: '0xair', name: 'Air sensor' }] },
        { id: 'protoTopic', kind: 'co', devices: [{ topic: 'constructor', ieee: '0xp', name: 'P' }, { topic: '__proto__', ieee: '0xp2', name: 'P2' }] },
    ],
}) });
[ev] = run('watch', { topic: 'zigbee2mqtt/Air sensor', payload: { voc: 'unknown', formaldehyd: null } });
check('malformed rules, prototype keys/topics, and non-numeric values are safely ignored', () => assert.equal(ev.length, 0));

store.v2 = { version: 2, text: { co: 12345 }, alerts: [] };
[reqs] = run('push', { payload: { v: 1, kind: 'co', name: 'Hallway CO', home: 'My Home', cleared: false, value: null } });
check('non-string text entry in v2.text does not throw in push.js', () => {
    assert.equal(reqs.find(r => r.channel === 'ntfy').payload, '12345');
});

run('ingest', { topic: 'zigdash/alerts/rules', payload: JSON.stringify(v2Rules) });
run('ingest', { topic: 'zigdash/alerts/config', payload: '' });
[ev] = run('watch', { topic: 'zigbee2mqtt/Hallway CO', payload: { carbon_monoxide: true } });
check('empty config stops v2 rules even when rules topic is still retained', () => assert.equal(ev.length, 0));

globalThis.Date = RealDate;
console.log(process.exitCode ? 'SOME CHECKS FAILED' : 'all checks passed');
