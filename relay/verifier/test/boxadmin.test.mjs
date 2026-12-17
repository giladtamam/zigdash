// The admin looks after a gate with no hub (boxhomes.mjs's commands, cli.mjs): its row in `homes status`, a move to another owner
// with no hub to tell, and `boxes list`, `show`, `button`, `renew`, `alerts` and `seen`; on a real Mosquitto (test/boxsetup.mjs;
// skipped when mosquitto isn't installed).
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { commandOf, format } from '../cli.mjs';
import { boxServer, keyPair, skip, sleep, until } from './boxsetup.mjs';

const ID = 'f'.repeat(16);
// Nothing the Shelly sent may steer the admin's terminal.
const CONTROL = /[\x00-\x1f\x7f-\x9f]/;
const printable = (text) => text.split('\n').every((line) => !CONTROL.test(line));

test('cli.mjs: the boxes commands as they are sent; a word too many or an unknown flag is refused', () => {
  assert.deepEqual(commandOf(['boxes', 'list']), { op: 'boxes list', args: {} });
  assert.deepEqual(commandOf(['boxes', 'show', ID]), { op: 'boxes show', args: { home: ID } });
  assert.deepEqual(commandOf(['boxes', 'show', ID, '--json']), { op: 'boxes show', args: { home: ID }, json: true });
  assert.deepEqual(commandOf(['boxes', 'button', ID, 'on']), { op: 'boxes button', args: { home: ID, on: true } });
  assert.deepEqual(commandOf(['boxes', 'button', ID, 'off']), { op: 'boxes button', args: { home: ID, on: false } });
  assert.deepEqual(commandOf(['boxes', 'renew', ID]), { op: 'boxes renew', args: { home: ID } });
  assert.deepEqual(commandOf(['boxes', 'alerts']), { op: 'boxes alerts', args: {} });
  assert.deepEqual(commandOf(['boxes', 'alerts', '--json']), { op: 'boxes alerts', args: {}, json: true });
  assert.deepEqual(commandOf(['boxes', 'seen', ID, 'heat']), { op: 'boxes seen', args: { home: ID, kind: 'heat' } });
  for (const argv of [
    ['boxes', 'list', ID], ['boxes', 'list', '--json'], ['boxes', 'show'], ['boxes', 'show', ID, 'x'], ['boxes', 'show', ID, '--json=yes'],
    ['boxes', 'show', ID, '--all'], ['boxes', 'button', ID], ['boxes', 'button', ID, 'yes'], ['boxes', 'button', ID, 'on', '--json'],
    ['boxes', 'renew'], ['boxes', 'renew', ID, '--force'], ['boxes', 'alerts', 'x'], ['boxes', 'alerts', '--limit', '5'], ['boxes', 'seen', ID],
    ['boxes', 'seen', ID, 'heat', 'x'], ['boxes', 'seen', ID, 'heat', '--json'],
  ]) assert.throws(() => commandOf(argv), /usage/, argv.join(' '));
});

test('cli.mjs: a month of alerts of one faulty gate can be printed', () => {
  const alerts = Array.from({ length: 150000 }, (_, i) => ({ id: i, box: ID, kind: 'closing', text: 'x', began: 1, ended: 1 }));
  assert.equal(format('boxes alerts', { alerts }).split('\n').length, alerts.length + 1);
});

test('cli.mjs: boxes alerts runs without anyone named (the monitor sets nobody); the others ask who runs them', () => {
  const run = (...argv) => spawnSync(process.execPath, ['cli.mjs', ...argv], { cwd: new URL('..', import.meta.url).pathname, env: { PATH: process.env.PATH, ADMIN_SOCKET: '/nonexistent/zd.sock' }, encoding: 'utf8' });
  assert.match(run('boxes', 'alerts', '--json').stderr, /could not reach the verifier/);
  for (const argv of [['boxes', 'list'], ['boxes', 'show', ID], ['boxes', 'button', ID, 'off'], ['boxes', 'renew', ID], ['boxes', 'seen', ID, 'heat']]) assert.match(run(...argv).stderr, /who is running this\?/, argv.join(' '));
});

test('looking after a gate with no hub: homes status, a move with no hub to tell, the boxes commands', { skip }, async (t) => {
  const x = await boxServer(t);
  const { b, logged, clock, advance, api, as, signUp, command, boxOf, press, shelly, fresh } = x;
  const v = () => x.v;
  const audits = (op) => v().db.prepare('select * from people_audit where op = ? order by id').all(op);
  const ok = async (op, args) => { const [s, r] = await command(op, args); assert.equal(s, 200, `${op}: ${JSON.stringify(r)}`); return r.result; };
  const refused = async (op, args) => { const [s, r] = await command(op, args); assert.equal(s, 400, `${op}: ${JSON.stringify(r)}`); return r.error; };
  const status = async () => (await ok('homes status')).homes;
  const add = async (args) => ok('boxes add', { who: owner.person.id, phone: owner.phone.id, ...args });

  const owner = signUp({ email: 'owner@example.com' });
  const heir = signUp({ phoneNumber: '+972500000061' });
  // The Shelly of `one` says something into an alert now and then: it is printed clean.
  const one = await add({ name: 'Parking gate', sensor: 'wired', button: true });
  const two = await add({ name: 'Garage' });
  const never = await add({ name: 'Never heard' });
  const c1 = await shelly(one.install), c2 = await shelly(two.install);

  // An installed Home on a hub beside them: its row as today.
  const made = await api('POST', '/v1/homes', { body: { purchaseToken: 'test-pro-installed' } });
  assert.equal(made.status, 200);
  const hubHome = made.body.homeId;
  const hub = await b.connect(made.body.hub.username, made.body.hub.password, { clientId: `hub-${hubHome}` });
  assert.ok(!hub.error, hub.error);
  await hub.publishAsync(`homes/${hubHome}/hub`, 'online', { retain: true });
  await ok('homes install', { home: hubHome });

  await t.test('homes status: in the first minute of our line the boxes are unknown; then online, offline and never heard', async () => {
    await until('the hub online', async () => (await status()).find((h) => h.home === hubHome)?.state === 'online');
    const rows = await status();
    const hubRow = rows.find((h) => h.home === hubHome);
    assert.deepEqual(Object.keys(hubRow), ['home', 'state', 'changed_at'], 'no kind on a hub\'s row');
    assert.equal(typeof hubRow.changed_at, 'number');
    for (const box of [one, two, never]) assert.deepEqual(rows.find((h) => h.home === box.home), { home: box.home, state: null, changed_at: null, kind: 'box' });

    advance(60000);
    await fresh();
    const since = boxOf(two.home).since;
    c2.end(true); // gone without a word: its will says false
    await until('two offline', () => boxOf(two.home).connected === false);
    const after = await status();
    assert.deepEqual(after.filter((h) => h.kind === 'box'), [
      { home: one.home, state: 'online', changed_at: boxOf(one.home).since },
      { home: two.home, state: 'offline', changed_at: boxOf(two.home).since },
      { home: never.home, state: null, changed_at: null },
    ].map((r) => ({ ...r, kind: 'box' })).sort((p, q) => (p.home < q.home ? -1 : 1)));
    assert.ok(boxOf(two.home).since >= since);
    assert.equal(after.find((h) => h.home === hubHome).state, 'online');
    const text = format('homes status', await ok('homes status'));
    assert.match(text, new RegExp(`\\n${one.home}\\s+online\\s+\\S+ \\S+\\s+box \\(no hub\\)`));
    assert.match(text, new RegExp(`\\n${never.home}\\s+unknown\\s+-\\s+box \\(no hub\\)`));
    assert.match(text, new RegExp(`\\n${hubHome}\\s+online\\s+\\S+ \\S+\\n`), 'an installed Home\'s row as today');
    assert.equal(audits('homes status').length, 0);
  });

  // ---------- a move of a box: no hub to tell ----------
  const tokenOf = (mail) => /\/m\/([A-Za-z0-9_-]{22})/.exec(mail.text)[1];
  // Whatever would tell a hub: nothing of it may be asked for a box.
  const asked = [];
  for (const f of ['isOn', 'ping', 'notice', 'noticeWith']) {
    const was = v().svc[f];
    v().svc[f] = (home, ...rest) => { if ([one.home, two.home, never.home].includes(home)) asked.push([f, home]); return was(home, ...rest); };
  }
  const pending = [];
  const movePending = v().notices.movePending;
  v().notices.movePending = (m) => { pending.push(m); return movePending(m); };
  const hubLines = () => logged.filter((l) => /notice|Engine/.test(l));

  await t.test('move-owner of a box without --no-notice: the owner warned, no hub asked or told, the link cancels it', async () => {
    const before = hubLines().length;
    const r = await ok('people move-owner', { home: one.home, to: '+972500000061' });
    assert.equal(r.notice, null);
    assert.equal(r.warned, 'email');
    assert.match(format('people move-owner', r), /Email to the owner sent; no Engine notice: a gate with no hub, there is no hub to tell\.$/);
    const mail = x.email.sent.at(-1);
    assert.equal(mail.to, 'owner@example.com');
    assert.deepEqual(pending.map((p) => [p.home, p.kind]), [[one.home, 'owner']], 'the phones are told');
    assert.deepEqual(await api('POST', '/v1/people/move/cancel', { body: { token: tokenOf(mail) } }), { status: 200, body: { cancelled: true, home: one.home } });
    await sleep(50);
    assert.deepEqual(asked, [], 'nothing asked of a hub, at the start or the cancel');
    assert.equal(hubLines().length, before, 'nothing logged about a hub');
    assert.equal(audits('people move-owner').at(-1).outcome, `ok: move ${r.id}`);
  });

  await t.test('another one is applied 48 hours on, and the new owner opens the gate', async () => {
    const r = await ok('people move-owner', { home: one.home, to: '+972500000061' });
    assert.equal(r.notice, null);
    advance(48 * 3600000 + 1000);
    const swept = await v().sweep();
    assert.equal(swept.moves_applied, 1);
    assert.equal(v().people.membership(heir.person.id, one.home).role, 'owner');
    assert.equal(v().people.membership(owner.person.id, one.home).role, 'member');
    await fresh();
    assert.deepEqual(await press(heir, one.home), { status: 200, body: { ok: true } });
    assert.deepEqual(asked, []);
  });

  await t.test('owner-phone of a box: the same, and the phone opens the gate once it applies', async () => {
    const key = keyPair(), phone = v().people.addPhone(heir.person.id, { publicKey: key.publicKey, model: 'Pixel 10' });
    v().people.createSession(phone.id);
    const r = await ok('people owner-phone', { home: one.home, phone: phone.id });
    assert.equal(r.notice, null);
    assert.equal(r.warned, 'sms', 'the owner now has a number only');
    assert.match(format('people owner-phone', r), /SMS to the owner sent; no Engine notice: a gate with no hub, there is no hub to tell\.$/);
    const sms = x.sms.sent.at(-1);
    assert.equal(sms.number, '+972500000061');
    assert.deepEqual(pending.at(-1).kind, 'phone');
    assert.deepEqual(await api('POST', '/v1/people/move/cancel', { body: { token: /\/m\/([A-Za-z0-9_-]{22})/.exec(sms.text)[1] } }), { status: 200, body: { cancelled: true, home: one.home } });
    const again = await ok('people owner-phone', { home: one.home, phone: phone.id, no_notice: true });
    assert.equal(again.notice, null, '--no-notice changes nothing for a box');
    advance(48 * 3600000 + 1000);
    assert.equal((await v().sweep()).moves_applied, 1);
    assert.equal(v().people.phoneIn(v().people.phone(phone.id), one.home), 'approved');
    await fresh();
    const viaNew = { person: heir.person, phone: { id: phone.id }, key };
    assert.deepEqual(await press(viaNew, one.home), { status: 200, body: { ok: true } });
    await sleep(50);
    assert.deepEqual(asked, []);
  });

  await t.test('a move of a box that the sweep finds void (its phone revoked meanwhile): no hub is told', async () => {
    const spare = v().people.addPhone(heir.person.id, { publicKey: keyPair().publicKey, model: 'Spare' });
    const r = await ok('people owner-phone', { home: one.home, phone: spare.id });
    v().people.revokePhone(spare.id);
    advance(48 * 3600000 + 1000);
    assert.equal((await v().sweep()).moves_void, 1);
    await sleep(50);
    assert.equal(v().db.prepare('select outcome from people_moves where id = ?').get(r.id).outcome, 'void');
    assert.deepEqual(asked, []);
    assert.ok(!logged.some((l) => l.includes(`move ${r.id}`)), 'nothing logged about a hub');
    await fresh();
  });

  // ---------- the boxes commands ----------
  const show = (home) => ok('boxes show', { home });

  await t.test('boxes list: each live box, its text, its audit row', async () => {
    const r = await ok('boxes list');
    assert.equal(r.line, true);
    const row = r.boxes.find((x1) => x1.id === one.home);
    assert.deepEqual(row, {
      id: one.home, name: 'Parking gate', step: false, sensor: 'wired', button: true, connected: true, since: boxOf(one.home).since,
      heard_at: boxOf(one.home).heard_at, alerts: 0,
    });
    assert.deepEqual(r.boxes.find((x1) => x1.id === never.home), { id: never.home, name: 'Never heard', step: false, sensor: null, button: null, connected: null, since: null, heard_at: null, alerts: 0 });
    const text = format('boxes list', r);
    assert.match(text, /^box\s+name\s+contact\s+sensor\s+button\s+connected\s+since\s+last heard\s+open alerts\n/);
    assert.match(text, new RegExp(`\\n${one.home}\\s+Parking gate\\s+opens\\s+wired\\s+on\\s+yes\\s`));
    assert.match(text, new RegExp(`\\n${never.home}\\s+Never heard\\s+opens\\s+none\\s+none\\s+unknown\\s+-\\s+-\\s+0`));
    assert.deepEqual(audits('boxes list').map((a) => [a.actor, a.outcome]), [['installer', 'ok']]);
  });

  await t.test('boxes show: its last status clean, its presses and closings, 10 lines each and all in --json, the counts of 14 days', async () => {
    // Who presses has a name in this Home, which goes to the gate's own log.
    v().db.prepare("update people_homes set name = 'Dana, flat 4' where person = ? and home = ?").run(heir.person.id, one.home);
    // Taps: one that reaches the gate within 3 s, one confirmed later, one to a gate that is off.
    advance(4000);
    await fresh();
    assert.deepEqual(await press(heir, one.home), { status: 200, body: { ok: true } });
    advance(4000);
    await fresh();
    c1.hold = 'done';
    const slow = press(heir, one.home);
    await until('the press out', () => c1.pressed.length === 3);
    await sleep(3100);
    await c1.say('done', { n: c1.pressed.at(-1), ok: true });
    assert.deepEqual((await slow).body, { ok: true });
    c1.hold = null;
    advance(160000); // its last status is too old: the gate is off
    assert.deepEqual(await press(heir, one.home), { status: 200, body: { why: 'offline' } });
    // Then a status with control characters in what the Shelly says of itself, and 12 presses of its button.
    const at = Math.floor(clock() / 1000);
    c1.fw = '1.5\x1b]0;owned\x07';
    await c1.alive({ v: '1.2\x1b[31m', rssi: -61, tC: 44.5, batteries: { button: 81, 'x\x1by': 50 }, bad: ['pin\x1b[2J'], err: 'e\r\nrm -rf', list: Array.from({ length: 12 }, (_, i) => ({ id: `b-${i}`, by: 'button', at: at - 100 + i, ms: 300 })) });
    await until('the status', () => boxOf(one.home).status.rssi === -61);

    const r = await show(one.home);
    assert.ok(!/\\u00[0-9a-f]{2}/.test(JSON.stringify(r)) && !CONTROL.test(JSON.stringify(r)), 'nothing unprintable in the answer');
    assert.deepEqual(r.status, { signal: -61, temperature: 44.5, batteries: { button: 81, x_y: 50 }, program: '1.2_[31m', firmware: '1.5_]0;owned_', wrong: ['pin_[2J'], sensor: 'closed', error: 'e__rm -rf' });
    assert.equal(r.id, one.home);
    assert.equal(r.connected, true);
    const people = r.people_presses;
    assert.equal(people.filter((p) => p.by === 'button').length, 12);
    assert.deepEqual(people.filter((p) => p.by === 'app').slice(0, 3).map((p) => [p.why, p.person]), [['offline', heir.person.id], ['ok', heir.person.id], ['ok', heir.person.id]]);
    assert.ok(people.every((p) => Object.keys(p).join() === 'at,by,why,phone_off,person'), 'no name, no contact');
    assert.equal(v().boxLink.boxes.presses(one.home)[0].name, 'Dana, flat 4');
    assert.ok(heir.person.name && !JSON.stringify(r).includes(heir.person.name) && !JSON.stringify(r).includes('Dana') && !JSON.stringify(r).includes('+97250') && !JSON.stringify(r).includes('@example'));
    assert.equal(r.box_presses.length, 4, 'every press that reached the Shelly');
    assert.ok(r.box_presses[0].took > 3000 && r.box_presses[1].took <= 3000, JSON.stringify(r.box_presses));
    assert.equal(r.closings.length, 12);
    assert.deepEqual(r.counts, { days: 14, taps: { ok: 4, offline: 1 }, confirmed: { within: 3, later: 1 } });
    // The text: 10 lines of each, clean.
    const text = format('boxes show', r);
    assert.ok(printable(text), text);
    assert.match(text, /taps and button presses we answered \(the last 10 of 17\)/);
    assert.match(text, /presses that reached the Shelly \(the last 4 of 4\)/);
    assert.match(text, /closings of its contact \(the last 10 of 12\)/);
    assert.match(text, /firmware 1\.5_\]0;owned_, wrong settings \["pin_\[2J"\]/);
    assert.match(text, /without the taps that were late when they arrived \(they are kept nowhere\): taps by their answer: offline 1, ok 4; presses confirmed within 3 s of the ask: 3, later: 1\./);
    assert.match(text, new RegExp(`\\n\\S+ \\S+\\s+app\\s+offline\\s+\\d+\\s+${heir.person.id}\\n`));
    // The firmware's alert is clean too.
    assert.equal(r.alerts, r.open_alerts.length, 'the count, as in boxes list');
    assert.ok(r.open_alerts.some((a) => a.kind === 'firmware' && !CONTROL.test(a.text)), JSON.stringify(r.open_alerts));
    assert.equal(audits('boxes show').length, 1);
  });

  await t.test('boxes show: whatever stands in its list of closings is printed clean, and a Shelly whose clock is wrong can\'t spoil it', async () => {
    const add1 = v().db.prepare("insert into box_closings (box, id, since, heard, by, source, at, after, ms, going, many, odd) values (?, ?, 1, 1, ?, ?, ?, ?, ?, 0, ?, ?)");
    add1.run(one.home, 'z-1', 'b\x1by', 's\x1b[2J', 'at\x1b', 'af\x9bter', 'ms\x1b]0;x\x07', null, null);
    add1.run(one.home, 'z-2', null, null, null, null, null, 'ma\x1bny', 'o\x9bdd');
    v().db.prepare("insert into box_alerts (box, kind, text, began) values (?, 'settings', 'setting\x1b[2J', 1)").run(one.home);
    await c1.alive({ list: [{ id: 'b-ahead', by: 'button', at: Number.MAX_SAFE_INTEGER, ms: 300 }] });
    await until('its press', () => v().boxLink.boxes.closings(one.home).some((c) => c.id === 'b-ahead'));
    const r = await show(one.home);
    const alerts = await ok('boxes alerts'), both = JSON.stringify([r, alerts]);
    assert.ok(!CONTROL.test(both) && !/\\u00[0-9a-f]{2}/.test(both), 'nothing unprintable in the answers');
    assert.ok(alerts.alerts.some((a) => a.text === 'setting_[2J'));
    const { since, heard, ...z1 } = r.closings.find((c) => c.id === 'z-1');
    assert.deepEqual(z1, { id: 'z-1', at: null, after: 'af_ter', by: 'b_y', source: 's_[2J', ms: 'ms_]0;x_', going: false, many: null, odd: null });
    assert.equal(r.people_presses[0].by, 'button');
    assert.ok(r.people_presses[0].at <= clock(), 'not later than now');
    const text = format('boxes show', r);
    assert.ok(printable(text), text);
    assert.ok(printable(format('boxes alerts', alerts)));
    v().db.prepare("delete from box_closings where id in ('z-1', 'z-2')").run();
    v().db.prepare('delete from box_alerts where began = 1').run();
  });

  await t.test('boxes button: the gate hears the new setting with the answer to its next status; one with none is an error', async () => {
    const okOf = () => c1.got.filter(([topic]) => topic.endsWith('/down/ok')).map(([, m]) => JSON.parse(m));
    const r = await ok('boxes button', { home: one.home, on: false });
    assert.deepEqual(r, { home: one.home, name: 'Parking gate', button: false });
    assert.equal(format('boxes button', r), `box ${one.home} "Parking gate": its button is off now; the gate hears of it within a minute.`);
    const n = okOf().length;
    await c1.alive();
    await until('the answer', () => okOf().length > n);
    assert.equal(okOf().at(-1).button, false);
    await ok('boxes button', { home: one.home, on: true });
    await c1.alive();
    await until('the answer', () => okOf().at(-1).button === true);
    assert.equal(await refused('boxes button', { home: two.home, on: true }), 'that gate has no button of its own');
    assert.deepEqual(audits('boxes button').map((a) => a.outcome), ['ok', 'ok', 'error: that gate has no button of its own']);
  });

  await t.test('boxes renew: printed once as add prints it; the broker cuts off the old password and refuses it, and takes the new one', async () => {
    const old = await shelly(two.install);
    await until('connected', () => boxOf(two.home).connected === true);
    const r = await ok('boxes renew', { home: two.home });
    await until('cut off', () => !old.connected);
    await until('said so', () => boxOf(two.home).connected === false);
    assert.equal((await status()).find((h) => h.home === two.home).state, 'offline', 'until it is set up with the new one');
    const { pass } = r.install.server;
    assert.deepEqual(r, { home: two.home, name: 'Garage', install: { id: two.home, step: false, sensor: null, button: null, server: { host: 'relay.example:8883', user: `box-${two.home}`, pass } } });
    assert.notEqual(pass, two.install.server.pass);
    const text = format('boxes renew', r);
    assert.ok(text.includes(JSON.stringify(r.install, null, 2)) && /Shown once, kept nowhere/.test(text) && /The old one no longer works/.test(text) && /Then run deploy\/backup-db\.sh/.test(text) && !/Bluetooth/.test(text), text);
    assert.ok((await b.connect(`box-${two.home}`, two.install.server.pass, { clientId: 'old-two' })).error, 'the old password is refused');
    const c = await b.connect(`box-${two.home}`, pass, { clientId: 'new-two' });
    assert.ok(!c.error, c.error);
    c.end(true);
    for (const { name } of v().db.prepare("select name from sqlite_master where type = 'table'").all()) {
      assert.ok(!JSON.stringify(v().db.prepare(`select * from ${name}`).all()).includes(pass), name);
    }
    assert.ok(!logged.join('\n').includes(pass));
    assert.deepEqual(audits('boxes renew').map((a) => [a.args, a.outcome]), [[JSON.stringify({ home: two.home }), 'ok']]);
  });

  const loginOf = async (home) => !(await b.control([{ command: 'getClient', username: `box-${home}` }]))[0].error;
  /** While the broker is asked to make [home]'s login for `boxes renew`, [f] happens. */
  const during = (home, f) => { x.trap = async (commands) => { if (commands.some((c) => c.command === 'createClient' && c.username === `box-${home}`)) { x.trap = null; await f(); } }; };

  await t.test('boxes renew, and its owner\'s account is deleted meanwhile: no password, and no login is left', async () => {
    const leaver = signUp({ email: 'leaver@example.com' });
    const four = await ok('boxes add', { who: leaver.person.id, phone: leaver.phone.id, name: 'Yard' });
    assert.equal(await loginOf(four.home), true);
    during(four.home, () => assert.equal(v().people.deletePerson(leaver.person.id), 'deleted'));
    assert.equal(await refused('boxes renew', { home: four.home }), 'its Home was deleted meanwhile: nothing to set up');
    await until('its rows gone', () => !boxOf(four.home));
    assert.equal(await loginOf(four.home), false);
  });

  await t.test('boxes renew, and homes delete meanwhile: it waits, and no login is left', async () => {
    const five = await add({ name: 'Shed' });
    let deleting, still;
    during(five.home, async () => { deleting = ok('homes delete', { home: five.home }); await sleep(100); still = x.boxHomes().includes(five.home); });
    assert.ok((await ok('boxes renew', { home: five.home })).install.server.pass);
    assert.equal(still, true, 'the Home stays until the new password is made');
    assert.equal((await deleting).outcome, 'deleted');
    await until('its rows gone', () => !boxOf(five.home));
    assert.equal(await loginOf(five.home), false);
  });

  await t.test('boxes renew while our own line to the gates is down: refused, nothing changed; gone in the middle: an error, and done again it says offline', async () => {
    const six = await add({ name: 'Barrier' }), c = await shelly(six.install);
    // Only that line: the server's other work with the broker goes on. It comes back by itself.
    const cut = async () => { await b.control([{ command: 'disableClient', username: 'zigdash-box' }]); await until('our line down', () => !v().boxLink.isUp()); };
    await cut();
    assert.equal(await refused('boxes renew', { home: six.home }), 'the broker can\'t be reached: nothing was changed');
    assert.ok(c.connected, 'its password is the old one');
    await until('our line', () => v().boxLink.isUp(), 15000);
    during(six.home, cut);
    assert.equal(await refused('boxes renew', { home: six.home }), 'the broker can\'t be reached (no connection to the broker): run it again (the old password may have stopped working)');
    await until('cut off', () => !c.connected);
    await until('our line', () => v().boxLink.isUp(), 15000);
    assert.equal(boxOf(six.home).connected, true, 'that it is gone couldn\'t be said');
    assert.ok((await ok('boxes renew', { home: six.home })).install.server.pass);
    await until('offline', () => boxOf(six.home).connected === false);
    await ok('homes delete', { home: six.home });

    // The owner's account deleted in that moment too: that is what it says, and no login is left.
    const leaver = signUp({ email: 'leaver2@example.com' }), seven = await ok('boxes add', { who: leaver.person.id, phone: leaver.phone.id, name: 'Lane' });
    during(seven.home, async () => { v().people.deletePerson(leaver.person.id); await until('forgotten', () => !boxOf(seven.home)); await cut(); });
    assert.equal(await refused('boxes renew', { home: seven.home }), 'its Home was deleted meanwhile: nothing to set up');
    await until('our line', () => v().boxLink.isUp(), 15000);
    await until('no login', async () => !(await loginOf(seven.home)));
  });

  let ended;
  await t.test('boxes alerts and seen: seen marks exactly what it prints, other kinds and boxes stay; an ended box is in none of the lists', async () => {
    // A box that has ended, with an alert open: its rows stay until the broker has dropped its login.
    ended = await add({ name: 'Ended' });
    const c3 = await shelly(ended.install);
    await c3.alive({ tC: 95 });
    await until('its alert', () => v().boxLink.boxes.alerts().some((a) => a.box === ended.home));
    x.trap = async (commands) => { if (commands.some((c) => c.command === 'deleteClient' && c.username === `box-${ended.home}`)) throw new Error('away'); };
    assert.equal((await ok('homes delete', { home: ended.home })).outcome, 'deleted');
    await until('not dropped', () => logged.some((l) => l.startsWith(`boxes: ${ended.home} not dropped yet`)));
    x.trap = null;
    assert.ok(v().boxLink.boxes.alerts().some((a) => a.box === ended.home), 'its rows are still there');

    c1.fw = '1.6';
    await c1.alive({ tC: 90 });
    await c2Again();
    await until('the alerts', () => v().boxLink.boxes.alerts().filter((a) => a.box === one.home).length >= 3);
    const audited = v().db.prepare('select count(*) as n from people_audit').get().n;
    const r = await ok('boxes alerts');
    assert.equal(v().db.prepare('select count(*) as n from people_audit').get().n, audited, 'not in the audit log');
    assert.deepEqual(Object.keys(r), ['now', 'alerts']);
    assert.ok(r.alerts.every((a) => Object.keys(a).join() === 'id,box,kind,text,began,ended'));
    assert.ok(!r.alerts.some((a) => a.box === ended.home), 'not the ended box\'s');
    const mine = r.alerts.filter((a) => a.box === one.home);
    const firmware = mine.filter((a) => a.kind === 'firmware');
    assert.equal(firmware.length, 2);
    assert.ok(firmware[0].id < firmware[1].id && firmware[0].began <= firmware[1].began, 'the oldest first');
    assert.ok(mine.some((a) => a.kind === 'heat'));
    assert.ok(r.alerts.some((a) => a.box === two.home && a.kind === 'heat'));
    assert.match(format('boxes alerts', r), /^alert\s+box\s+kind\s+began\s+ended\s+what\n/);
    assert.ok(!(await ok('boxes list')).boxes.some((x1) => x1.id === ended.home));
    assert.ok(!(await status()).some((h) => h.home === ended.home), 'nor in homes status');

    // Another of that kind since: it is marked too, and printed.
    c1.fw = '1.7';
    await c1.alive({ tC: 90 });
    await until('a third', () => v().boxLink.boxes.alerts().filter((a) => a.box === one.home && a.kind === 'firmware').length === 3);
    const s = await ok('boxes seen', { home: one.home, kind: 'firmware' });
    const open = v().boxLink.boxes.alerts();
    assert.equal(s.seen.length, 3);
    assert.deepEqual(s.seen.map((a) => a.id), [...firmware.map((a) => a.id), s.seen[2].id]);
    assert.ok(!open.some((a) => a.box === one.home && a.kind === 'firmware'), 'all of them marked');
    const marked = v().db.prepare('select id from box_alerts where seen is not null').all().map((a) => a.id);
    assert.deepEqual(marked.sort(), s.seen.map((a) => a.id).sort(), 'exactly those it printed');
    assert.ok(open.some((a) => a.box === one.home && a.kind === 'heat'), 'another kind stays');
    assert.ok(open.some((a) => a.box === two.home && a.kind === 'heat'), 'another box stays');
    const text = format('boxes seen', s);
    assert.ok(text.startsWith('marked seen:\n') && s.seen.every((a) => text.includes(`${a.id}`)) && printable(text), text);
    assert.equal(format('boxes seen', await ok('boxes seen', { home: one.home, kind: 'firmware' })), `box ${one.home}: no open alerts of kind firmware; nothing marked`);
    assert.match(await refused('boxes seen', { home: one.home, kind: 'fire' }), /^kind: one of closing, program, firmware, silent, settings, heat, battery, presses$/);
    assert.deepEqual(audits('boxes seen').map((a) => a.outcome), ['ok', 'ok', 'error: kind: one of closing, program, firmware, silent, settings, heat, battery, presses']);
  });
  /** The Garage's Shelly again, after its password was renewed, hot. */
  async function c2Again() {
    const renewed = await ok('boxes renew', { home: two.home });
    const c = await shelly(renewed.install);
    await c.alive({ tC: 91 });
    await until('its heat', () => v().boxLink.boxes.alerts().some((a) => a.box === two.home && a.kind === 'heat'));
  }

  await t.test('an unknown id, a Home on a hub, an ended box, a wrong id: errors in plain words, each with its audit row', async () => {
    const before = audits('boxes show').length;
    for (const [home, error] of [
      ['0123456789abcdef', 'no such gate with no hub'],
      [hubHome, 'that Home is on a hub: it is not a gate with no hub'],
      [ended.home, 'that gate with no hub has ended: its Home was deleted'],
      ['nope', 'a Home ID is 16 hex characters'],
    ]) {
      for (const [op, args] of [['boxes show', {}], ['boxes button', { on: true }], ['boxes renew', {}], ['boxes seen', { kind: 'heat' }]]) {
        assert.equal(await refused(op, { home, ...args }), error, `${op} ${home}`);
      }
    }
    assert.deepEqual(audits('boxes show').slice(before).map((a) => a.outcome), [
      'error: no such gate with no hub', 'error: that Home is on a hub: it is not a gate with no hub',
      'error: that gate with no hub has ended: its Home was deleted', 'error: a Home ID is 16 hex characters',
    ]);
  });

  await t.test('a move of a box whose Home is deleted: void, and no hub is told', async () => {
    const r = await ok('people move-owner', { home: two.home, to: '+972500000062' });
    assert.equal(r.notice, null);
    await ok('homes delete', { home: two.home });
    await sleep(50);
    assert.equal(v().db.prepare('select outcome from people_moves where id = ?').get(r.id).outcome, 'void');
    assert.deepEqual(asked, []);
    assert.ok(!logged.some((l) => l.includes(`move ${r.id}`)), 'nothing logged about a hub');
  });

  await t.test('homes status: our line down and just back, unknown; a minute later as the broker keeps it', async () => {
    await b.stop();
    await until('the line down', () => !v().boxLink.isUp());
    assert.match(format('boxes list', await ok('boxes list')), /^our line to the broker is down: what follows is from before\nbox /);
    assert.deepEqual((await status()).find((h) => h.home === one.home), { home: one.home, state: null, changed_at: null, kind: 'box' });
    await b.start();
    await until('the line back', () => v().boxLink.isUp(), 15000);
    // Its will said false as the broker went down; its Shelly comes back too.
    await shelly(one.install);
    await until('connected again', () => boxOf(one.home).connected === true);
    assert.deepEqual((await status()).find((h) => h.home === one.home), { home: one.home, state: null, changed_at: null, kind: 'box' }, 'just back');
    advance(60000);
    const row = (await status()).find((h) => h.home === one.home);
    assert.equal(row.state, 'online', 'what the broker kept of it');
    assert.equal(row.changed_at, boxOf(one.home).since);
    assert.ok(!(await status()).some((h) => h.home === two.home), 'the deleted one isn\'t listed');
  });

  await t.test('boxes show: presses of 14 days are counted, older ones are kept and not counted', async () => {
    const before = await show(one.home);
    advance(13 * 24 * 3600000);
    assert.deepEqual((await show(one.home)).counts, { days: 14, taps: { ok: 2, offline: 1 }, confirmed: { within: 1, later: 1 } }, 'without those of the days before');
    advance(2 * 24 * 3600000);
    const r = await show(one.home);
    assert.deepEqual(r.counts, { days: 14, taps: {}, confirmed: { within: 0, later: 0 } });
    assert.deepEqual([r.people_presses.length, r.box_presses.length], [before.people_presses.length, before.box_presses.length]);
  });

  await t.test('a member whose account is deleted: their presses stay in both logs, without them', async () => {
    await fresh();
    assert.deepEqual(await press(owner, one.home), { status: 200, body: { ok: true } });
    const own = async () => { const r = await show(one.home); return [r.people_presses[0].person, r.box_presses[0].person]; };
    const kept = (await show(one.home)).box_presses.length;
    assert.deepEqual(await own(), [owner.person.id, owner.person.id]);
    assert.equal((await ok('people delete', { who: owner.person.id })).outcome, 'deleted');
    assert.deepEqual(await own(), [null, null]);
    assert.equal((await show(one.home)).box_presses.length, kept);
    assert.ok(!JSON.stringify(v().db.prepare('select * from box_presses').all()).includes(owner.person.id));
  });
});
