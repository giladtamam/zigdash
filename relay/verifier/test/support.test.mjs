// ZigGate people: admin and support (support.mjs, cli.mjs's `people …`) with
// the fake SMS provider. No broker: the verifier's public routes are served
// here without start(), and the Engine notice is caught on svc. The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { expectContact, offerPeople } from './expect.mjs';
import { createVerifier } from '../server.mjs';
import { signedText } from '../people.mjs';
import { NOTICE, fakeEmail, fakeSms } from '../signin.mjs';
import { MOVE_EMAIL, MOVE_TEXT, maskMoved, moveDate } from '../support.mjs';
import { commandOf, format, parseArgs, whoRuns } from '../cli.mjs';

const HOUR = 3600000, DAY = 86400000;
// The Engine's check on a notice's masked contact (hub/src/people.js).
const ENGINE_MASKED_RE = /^\+?[0-9]{0,6}\*{4,}[0-9]{0,4}$|^[a-z0-9*]\*{3}@[a-z0-9*]\*{3}\.[a-z0-9-]{1,63}$/;

const pick = (o, keys) => Object.fromEntries(keys.map((k) => [k, o[k]]));

function deviceKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
  return { publicKey: publicKey.export({ format: 'jwk' }).x, privateKey };
}

test('the move text and mask', () => {
  assert.equal(maskMoved('+972501234123'), '+97250****123');
  assert.ok(ENGINE_MASKED_RE.test(maskMoved('+972501234123')));
  const t = Date.UTC(2026, 11, 6, 18, 30);
  assert.equal(moveDate(t), '6 Dec 2026, 20:30 (Israel time)', 'Israel time, named');
  assert.equal(moveDate(t, 'he'), '6 בדצמ׳ 2026, 20:30 (שעון ישראל)');
  assert.equal(MOVE_TEXT('owner', '+97250****123', t, 'TOKEN'),
    'Ownership of your ZigDash gate is moving to +97250****123 on 6 Dec 2026, 20:30 (Israel time). Not you? Open ZigDash to cancel: https://relay.zigdash.app/m/TOKEN');
  assert.equal(MOVE_TEXT('phone', '****', t, 'TOKEN'),
    'A new phone is being added as the owner of your ZigDash gate on 6 Dec 2026, 20:30 (Israel time). Not you? Open ZigDash to cancel: https://relay.zigdash.app/m/TOKEN');
  assert.ok(ENGINE_MASKED_RE.test('****'), 'an owner-phone move\'s notice masks everything');
});

test('cli: people commands', () => {
  assert.deepEqual(commandOf(['people', 'show', '0501234567']), { op: 'people show', args: { who: '0501234567' } });
  assert.deepEqual(commandOf(['people', 'move-owner', '--remove-old', 'aaaaaaaaaaaaaaaa', '0501234567']),
    { op: 'people move-owner', args: { home: 'aaaaaaaaaaaaaaaa', to: '0501234567', remove_old: true, no_notice: false } }, 'a switch takes no value');
  assert.equal(commandOf(['people', 'move-owner', 'aaaaaaaaaaaaaaaa', '0501234567', '--no-notice']).args.no_notice, true);
  assert.deepEqual(commandOf(['people', 'move-owner', 'aaaaaaaaaaaaaaaa', '0501234567']).args.remove_old, false);
  assert.deepEqual(commandOf(['people', 'owner-phone', 'aaaaaaaaaaaaaaaa', 'bbbbbbbbbbbbbbbb']),
    { op: 'people owner-phone', args: { home: 'aaaaaaaaaaaaaaaa', phone: 'bbbbbbbbbbbbbbbb', no_notice: false } });
  assert.equal(commandOf(['people', 'owner-phone', '--no-notice', 'aaaaaaaaaaaaaaaa', 'bbbbbbbbbbbbbbbb']).args.no_notice, true);
  assert.deepEqual(commandOf(['people', 'audit', '--limit', '5']), { op: 'people audit', args: { limit: 5 } });
  assert.throws(() => commandOf(['people', 'move-owner', 'aaaaaaaaaaaaaaaa']), /usage/);
  assert.throws(() => commandOf(['people', 'show']), /usage/);
  assert.throws(() => commandOf(['people', 'audit', '--limit']), /usage/);
  assert.deepEqual(parseArgs(['--days', '3', 'x']), { words: ['x'], flags: { days: '3' } }, 'other flags still take one');
  assert.equal(whoRuns({ ZIGDASH_ADMIN: 'gilad', USER: 'root' }), 'gilad');
  assert.equal(whoRuns({ SUDO_USER: 'dana', USER: 'root' }), 'dana');
  assert.equal(whoRuns({}), null, 'inside the container: nobody named');
  assert.equal(format('people moves', { moves: [] }), 'no pending moves');
});

/** A verifier on 127.0.0.1, its routes served without start(), and calls against it. */
async function serve(hooks) {
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1', PEOPLE_CONTACTS: 'email,sms' }, hooks);
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  let lastIp = 0;
  const call = async (method, path, { body, headers = {} } = {}) => {
    const res = await fetch(`http://127.0.0.1:${port}${path}`, {
      method, headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `198.51.100.${++lastIp % 250}`, ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  return { v, call, port: () => port, stop: async () => { await new Promise((r) => server.close(r)); await v.stop(); } };
}

test('ZigGate people: admin and support', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const logged = [];
  const { v, call, port, stop } = await serve({
    now: () => clock, sms, log: (...a) => logged.push(a.join(' ')),
    control: async (commands) => commands.map((c) => ({ command: c.command })), // the broker's commands, answered as done
  });
  t.after(stop);
  const people = v.people;
  // The Engine notice: People on for every Home here, each notice kept.
  const notices = [];
  v.svc.isOn = () => true;
  v.svc.ping = async () => ({ hub: 'hub', gates: [] });
  v.svc.notice = async (home, body) => { notices.push({ home, body }); };
  /** A command as cli.mjs sends it over the admin socket, by [by]. */
  const run = async (op, args, by = 'installer') => {
    const [status, answer] = await v.command({ op, args, by });
    if (status !== 200) throw new Error(answer.error);
    return answer.result;
  };

  /** Signs [number] in on a new device by SMS, as the app does: {person, phone, key, pending}. */
  const signIn = async (number) => {
    v.db.prepare('delete from people_signin_starts where key = ?').run(`number:${number}`);
    const key = deviceKey();
    expectContact(v, { number });
    const s = await call('POST', '/v1/people/signin/start', { body: { number, devicePub: key.publicKey, model: 'Pixel 9', notice: NOTICE.version } });
    assert.equal(s.status, 200, JSON.stringify(s.body));
    const r = await call('POST', '/v1/people/signin/verify', { body: { number, code: sms.lastCode(number), devicePub: key.publicKey } });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    return { ...r.body, key };
  };
  let homes = 0;
  /** A new Home with one relay phone login, owned by [number]'s person (signed in if new). */
  const ownedHome = async (number) => {
    const home = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, `t${++homes}`, clock);
    offerPeople(v, home);
    const login = { username: `phone-${home}-abcdef`, password: crypto.randomBytes(24).toString('base64url') };
    const salt = crypto.randomBytes(16);
    v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
      .run(login.username, home, `${salt.toString('hex')}:${crypto.scryptSync(login.password, salt, 32).toString('hex')}`, clock);
    const owner = people.personByNumber(number) ? null : await signIn(number);
    assert.equal(people.claimOwner(people.personByNumber(number).id, home), 'ok');
    return { home, owner, basic: { Authorization: `Basic ${Buffer.from(`${login.username}:${login.password}`).toString('base64')}` } };
  };
  /** A live link of [creator] for [home], as links.mjs keeps it. */
  const link = (home, creator) => {
    const id = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into people_links (id, home, gate, label, hash, creator, created, expires_at, presses) values (?, ?, ?, ?, ?, ?, ?, ?, ?)')
      .run(id, home, 'gate1', 'Courier', crypto.randomBytes(16).toString('hex'), creator, clock, clock + 7 * DAY, 3);
    return id;
  };
  const revoked = (id) => v.db.prepare('select revoked_at from people_links where id = ?').get(id).revoked_at != null;
  const lastSms = (number) => sms.sent.filter((s) => s.number === number).at(-1)?.text;
  const tokenIn = (text) => /\/m\/([A-Za-z0-9_-]{22})$/.exec(text)[1];
  const audit = () => v.db.prepare('select * from people_audit order by id').all();
  const moveRow = (id) => v.db.prepare('select * from people_moves where id = ?').get(id);
  const preapproved = (person) => v.db.prepare('select * from people_preapproved where person = ?').all(person);
  /** A signed request of [phone] (its id) with [key], as people.mjs's verify takes it. */
  const act = (phone, key) => {
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText('GET', '/v1/people/home', time, nonce, Buffer.alloc(0))), key.privateKey);
    return people.verify({ method: 'GET', path: '/v1/people/home', headers: { 'x-zd-phone': phone, 'x-zd-time': time, 'x-zd-nonce': nonce, 'x-zd-sig': sig.toString('base64url') }, body: Buffer.alloc(0) });
  };

  /** Headers signing [method] [path] with [body] (a string) for [who] ({phone, key}). */
  const signBody = (who, method, path, body) => {
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText(method, path, time, nonce, Buffer.from(body))), who.key.privateKey);
    return { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') };
  };

  await t.test('move-owner: an SMS to the owner and the Engine notice at once; nothing moves before 48 h', async () => {
    const { home } = await ownedHome('+972501100001');
    const from = notices.length;
    const r = await run('people move-owner', { home, to: '050-110-0123' });
    assert.equal(r.kind, 'owner');
    assert.equal(r.effective, clock + 48 * HOUR);
    assert.equal(r.masked, '+97250****123');
    assert.equal(r.notice, true);
    assert.equal(lastSms('+972501100001'), MOVE_TEXT('owner', '+97250****123', r.effective, tokenIn(lastSms('+972501100001'))));
    assert.deepEqual(notices.slice(from), [{ home, body: { kind: 'owner_move', masked: '+97250****123', effective: r.effective } }]);
    assert.ok(ENGINE_MASKED_RE.test(notices.at(-1).body.masked));
    assert.equal(v.db.prepare('select count(*) as n from people_moves where token_hash = ?').get(tokenIn(lastSms('+972501100001'))).n, 0, 'the token kept only as a hash');
    assert.deepEqual((await run('people moves', {})).moves.map((m) => [m.id, m.home, m.to, m.by]), [[r.id, home, '+972501100123', 'installer']]);
    await assert.rejects(run('people move-owner', { home, to: '+972501100124' }), /a move is already pending/, 'one pending move per Home');
    clock += 47 * HOUR;
    const ticked = v.support.tick();
    assert.deepEqual([ticked.applied, ticked.void], [0, 0]);
    assert.deepEqual(pick(ticked.retained, ['presses', 'link_uses', 'moves', 'audit', 'preapproved']), { presses: 0, link_uses: 0, moves: 0, audit: 0, preapproved: 0 });
    assert.equal(people.membership(people.personByNumber('+972501100001').id, home).role, 'owner');
    clock += HOUR;
    assert.equal(v.support.tick().applied, 1, 'at 48 h');
    assert.equal(moveRow(r.id).to_contact, null, 'a finished move forgets the contact');
  });

  await t.test('two move-owner runs at once for one Home: one moves, the other is refused', async () => {
    const { home } = await ownedHome('+972501110001');
    const ping = v.svc.ping;
    let release;
    const answered = new Promise((r) => { release = r; });
    let waiting = 0;
    v.svc.ping = async () => { waiting++; await answered; return { hub: 'hub', gates: [] }; };
    const sent = sms.sent.length;
    let a, b;
    try {
      const both = Promise.allSettled([
        run('people move-owner', { home, to: '+972501110123' }),
        run('people move-owner', { home, to: '+972501110124' }),
      ]);
      while (waiting < 2) await new Promise((r) => setImmediate(r)); // both passed the first check
      release();
      [a, b] = await both;
    } finally { v.svc.ping = ping; }
    assert.deepEqual([a.status, b.status].sort(), ['fulfilled', 'rejected'], 'one moves, one is refused');
    assert.match((a.status === 'rejected' ? a : b).reason.message, /a move is already pending/);
    assert.equal(v.db.prepare('select count(*) as n from people_moves where home = ? and finished_at is null').get(home).n, 1);
    assert.equal(sms.sent.slice(sent).filter((s) => s.number === '+972501110001').length, 1, 'one SMS to the owner');
    assert.throws(() => v.db.prepare(`insert into people_moves (id, home, kind, created, effective_at, token_hash)
      values ('dup0000000000000', ?, 'owner', ?, ?, 'h-dup')`).run(home, clock, clock + 48 * HOUR), /UNIQUE/, 'the index keeps one pending move per Home');
    assert.equal((await run('people moves', {})).moves.filter((m) => m.home === home).length, 1);
    v.db.prepare(`update people_moves set finished_at = ?, outcome = 'cancelled', to_contact = null where home = ? and finished_at is null`).run(clock, home);
  });

  await t.test('after 48 h: the new number\'s person owns the Home, the old owner is a member and their links for it are revoked', async () => {
    const { home, owner } = await ownedHome('+972501200001');
    const { home: other } = await ownedHome('+972501200001');
    const member = await signIn('+972501200002');
    people.addToHome(member.person, home, 'member');
    const ownLink = link(home, owner.person), otherHome = link(other, owner.person), memberLink = link(home, member.person);
    const invite = (h) => {
      const id = crypto.randomBytes(8).toString('hex');
      v.db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at, owner) values (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(id, h, crypto.randomBytes(16).toString('hex'), '+972501200077', 'Dan', clock, clock + 72 * HOUR, owner.person);
      return id;
    };
    const ownInvite = invite(home), otherInvite = invite(other);
    const inviteRevoked = (id) => v.db.prepare('select revoked_at from people_invites where id = ?').get(id).revoked_at != null;
    await run('people move-owner', { home, to: '+972501200123' });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    const newOwner = people.personByNumber('+972501200123');
    assert.ok(newOwner, 'created');
    assert.equal(people.membership(newOwner.id, home).role, 'owner');
    assert.equal(people.membership(owner.person, home).role, 'member');
    assert.equal(people.membership(owner.person, other).role, 'owner', 'their other Home stays theirs');
    assert.ok(revoked(ownLink), 'the old owner\'s link for the Home');
    assert.ok(!revoked(otherHome), 'their link for another Home stays');
    assert.ok(!revoked(memberLink), 'a member\'s link stays');
    assert.ok(inviteRevoked(ownInvite), 'the old owner\'s open invite to the Home');
    assert.ok(!inviteRevoked(otherInvite), 'their invite to another Home stays');
    assert.deepEqual((await run('people moves', {})).moves, []);
    assert.equal(v.support.tick().applied, 0, 'applied once');

    // Their next sign-in is approved for that Home only: a first phone in a Home isn't approved for all.
    const signed = await signIn('+972501200123');
    assert.equal(signed.pending, false);
    assert.equal(people.phoneIn(people.phone(signed.phone), home), 'approved');
    assert.equal(people.phone(signed.phone).approved, 0);
    assert.equal(v.db.prepare('select count(*) as n from people_preapproved where person = ?').get(newOwner.id).n, 0, 'taken once');
  });

  await t.test('an existing person becomes owner; with --remove-old the old owner leaves the Home', async () => {
    const { home, owner } = await ownedHome('+972501300001');
    const next = await signIn('+972501300002');
    const second = await signIn('+972501300002'); // a later phone: pending everywhere
    assert.equal(second.pending, true);
    people.addToHome(next.person, home, 'member', 'Dor');
    await run('people move-owner', { home, to: '+972501300002', remove_old: true });
    clock += 48 * HOUR + 1;
    await v.sweep().catch(() => {}); // the sweep's broker steps fail here; the moves still run
    assert.equal(people.membership(next.person, home).role, 'owner');
    assert.equal(people.membership(next.person, home).name, 'Dor', 'the owner\'s name for them kept');
    assert.equal(people.membership(owner.person, home), null, 'removed');
    assert.equal(people.phoneIn(people.phone(next.phone), home), 'approved', 'their first phone acts in the Home already');
    assert.deepEqual(preapproved(next.person), [], 'so no sign-in is approved for them');
    assert.equal(people.phoneIn(people.phone(second.phone), home), 'pending', 'existing phones wait as before');
    const third = await signIn('+972501300002');
    assert.equal(third.pending, true, 'a later sign-in waits for the owner\'s approval, theirs');
    assert.equal(people.phoneIn(people.phone(third.phone), home), 'pending');
    assert.deepEqual(await run('people delete', { who: owner.person }), { person: owner.person, outcome: 'deleted' }, 'an old owner, after the move');
  });

  await t.test('a move\'s approval of the next sign-in: 7 days, and spent once a phone of theirs acts in the Home', async () => {
    // A SIM swap 200 days after the move: the number's sign-in gets nothing.
    const { home } = await ownedHome('+972501320001');
    await run('people move-owner', { home, to: '+972501320123' });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    const moved = people.personByNumber('+972501320123');
    assert.deepEqual(preapproved(moved.id).map((r) => r.expires_at), [clock + 7 * DAY]);
    clock += 200 * DAY;
    const swapped = await signIn('+972501320123');
    assert.equal(swapped.pending, true, 'not approved for the Home');
    assert.equal(people.phone(swapped.phone).approved, 0, 'nor as a first phone for all of theirs');
    assert.equal(people.phoneIn(people.phone(swapped.phone), home), 'pending');
    assert.equal(act(swapped.phone, swapped.key).reason, 'pending');

    // Within the 7 days, approved; a day after them, not.
    const { home: h2 } = await ownedHome('+972501320002');
    await run('people move-owner', { home: h2, to: '+972501320124' });
    clock += 48 * HOUR;
    v.support.tick();
    clock += 7 * DAY - 1;
    assert.equal((await signIn('+972501320124')).pending, false);
    const { home: h3 } = await ownedHome('+972501320003');
    await run('people move-owner', { home: h3, to: '+972501320125' });
    clock += 48 * HOUR;
    v.support.tick();
    clock += 8 * DAY;
    assert.equal((await signIn('+972501320125')).pending, true);
    assert.equal(v.support.retain().preapproved, 0, 'taken by that sign-in');

    // Spent the first time a phone of theirs acts in the Home.
    const { home: h4 } = await ownedHome('+972501320004');
    const { home: elsewhere } = await ownedHome('+972501320005');
    const p = people.createPerson({ phoneNumber: '+972501320126' });
    const key = deviceKey();
    const phone = people.addPhone(p.id, { publicKey: key.publicKey, model: 'Pixel 9' });
    people.addToHome(p.id, elsewhere, 'member');
    people.approvePhone(phone.id, elsewhere);
    people.createSession(phone.id);
    await run('people move-owner', { home: h4, to: '+972501320126' });
    clock += 48 * HOUR;
    v.support.tick();
    assert.equal(preapproved(p.id).length, 1, 'their phone isn\'t approved for that Home');
    assert.ok(act(phone.id, key).ok);
    assert.equal(preapproved(p.id).length, 1, 'acting in another Home spends nothing');
    people.approvePhone(phone.id, h4);
    assert.deepEqual(act(phone.id, key).homes.map((h) => h.home).sort(), [h4, elsewhere].sort());
    assert.deepEqual(preapproved(p.id), [], 'spent');
    assert.equal(people.phoneIn(people.phone((await signIn('+972501320126')).phone), h4), 'pending');

    // Expired rows go with the daily retention.
    const { home: h5 } = await ownedHome('+972501320006');
    await run('people move-owner', { home: h5, to: '+972501320127' });
    clock += 48 * HOUR;
    v.support.tick();
    clock += 7 * DAY;
    assert.equal(v.support.retain().preapproved, 1);
  });

  await t.test('a move the new owner never signed in for approves nothing once they no longer own the Home', async () => {
    const { home } = await ownedHome('+972501350001');
    await signIn('+972501350002'); // B's first phone, before any move
    await run('people move-owner', { home, to: '+972501350002' });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    await run('people move-owner', { home, to: '+972501350003', remove_old: true });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    const b = people.personByNumber('+972501350002');
    assert.equal(people.membership(b.id, home), null);
    people.addToHome(b.id, home, 'member');
    const later = await signIn('+972501350002');
    assert.equal(later.pending, true);
    assert.equal(people.phoneIn(people.phone(later.phone), home), 'pending', 'no approval left over from the first move');
    // A new owner revoked before signing in: their sign-in approves nothing until the revoke is lifted.
    const { home: h3 } = await ownedHome('+972501350020');
    await run('people move-owner', { home: h3, to: '+972501350021' });
    clock += 48 * HOUR;
    v.support.tick();
    await run('people revoke', { who: '+972501350021' });
    const revokedOne = await signIn('+972501350021');
    assert.equal(people.phoneIn(people.phone(revokedOne.phone), h3), 'pending');
    // Applied but not marked before a restart: applied, not void.
    const { home: h2 } = await ownedHome('+972501350010');
    const r = await run('people move-owner', { home: h2, to: '+972501350011' });
    people.moveOwner(h2, people.createPerson({ phoneNumber: '+972501350011' }).id);
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    assert.equal(v.db.prepare('select outcome from people_moves where id = ?').get(r.id).outcome, 'applied');
  });

  await t.test('the owner cancels by the SMS link: single use, then nothing moves', async () => {
    const { home } = await ownedHome('+972501400001');
    await run('people move-owner', { home, to: '+972501400123' });
    const token = tokenIn(lastSms('+972501400001'));
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { token: 'x'.repeat(22) } }), { status: 410, body: { error: 'gone' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { token } }), { status: 200, body: { cancelled: true, home } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { token } }), { status: 410, body: { error: 'gone' } }, 'single use');
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 0);
    assert.equal(people.membership(people.personByNumber('+972501400001').id, home).role, 'owner');
    assert.equal(people.personByNumber('+972501400123'), null);
    assert.deepEqual({ ...v.db.prepare('select outcome, to_contact from people_moves where home = ?').get(home) },
      { outcome: 'cancelled by the owner\'s warning', to_contact: null });
  });

  await t.test('the SMS link\'s page: shows the move, never cancels on a load; its button cancels once', async () => {
    const { home } = await ownedHome('+972501450001');
    await run('people move-owner', { home, to: '+972501450123' });
    const url = /https:\/\/relay\.zigdash\.app(\/m\/[A-Za-z0-9_-]{22})$/.exec(lastSms('+972501450001'))[1];
    const page = async (method, path, lang = 'en') => {
      const r = await fetch(`http://127.0.0.1:${port()}${path}`, { method, headers: { 'Accept-Language': lang, 'X-Forwarded-For': '203.0.113.45' } });
      return { status: r.status, html: await r.text(), csp: r.headers.get('content-security-policy') };
    };
    const shown = await page('GET', url);
    assert.equal(shown.status, 200);
    assert.match(shown.html, /Ownership of your ZigDash gate is moving/);
    const { effective } = (await run('people moves', {})).moves.find((m) => m.home === home);
    assert.ok(shown.html.includes(`On ${moveDate(effective)}`) && shown.html.includes('(Israel time)'), 'the same date as the SMS, its zone named');
    assert.match(shown.html, new RegExp(`action="${url}/cancel"`));
    assert.match(shown.csp, /default-src 'none'/);
    const he = (await page('GET', url, 'he-IL')).html;
    assert.match(he, /dir="rtl"/);
    assert.ok(he.includes(`ב-${moveDate(effective, 'he')}`) && he.includes('(שעון ישראל)'));
    assert.equal((await run('people moves', {})).moves.filter((m) => m.home === home).length, 1, 'a load cancels nothing');
    const done = await page('POST', `${url}/cancel`);
    assert.deepEqual([done.status, /Cancelled/.test(done.html)], [200, true]);
    assert.equal((await page('POST', `${url}/cancel`)).status, 410, 'single use');
    assert.match((await page('GET', url)).html, /This link no longer works/);
    assert.equal((await page('GET', '/m/nope')).status, 410);
    for (let i = 0; i < 40; i++) assert.equal((await page('GET', '/m/nope')).status, 410, 'a page load doesn\'t count');
    let presses = 2;
    while ((await page('POST', '/m/nope/cancel')).status === 410) presses++;
    assert.equal(presses, 30, '30 presses an hour from that address');
    assert.equal((await page('GET', url)).status, 410, 'a load still answers');
  });

  await t.test('a move left unsent by a restart is void; nothing moves', async () => {
    const { home } = await ownedHome('+972501460001');
    v.db.prepare(`insert into people_moves (id, home, kind, from_person, to_contact, created, effective_at, token_hash)
      values ('unsent0000000000', ?, 'owner', ?, '+972501460123', ?, ?, 'h-unsent')`)
      .run(home, people.personByNumber('+972501460001').id, clock, clock + 48 * HOUR);
    assert.deepEqual((await run('people moves', {})).moves.filter((m) => m.home === home), [], 'not listed');
    clock += 48 * HOUR;
    const out = v.support.tick();
    assert.equal(out.applied, 0);
    assert.equal(v.db.prepare('select outcome from people_moves where id = ?').get('unsent0000000000').outcome, 'void');
    assert.equal(people.personByNumber('+972501460123'), null);
  });

  await t.test('a full-home phone cancels with its relay login; a due move\'s token no longer cancels', async () => {
    const { home, basic } = await ownedHome('+972501500001');
    await run('people move-owner', { home, to: '+972501500123' });
    const wrong = { Authorization: `Basic ${Buffer.from(`phone-${home}-abcdef:nope`).toString('base64')}` };
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home }, headers: wrong }), { status: 401, body: { error: 'not a phone of this home' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home } }), { status: 401, body: { error: 'not a phone of this home' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home: 'nope' } }), { status: 400, body: { error: 'home missing' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic }), { status: 200, body: { cancelled: true, home } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic }), { status: 404, body: { error: 'no move' } });
    assert.equal(v.db.prepare('select outcome from people_moves where home = ?').get(home).outcome,
      `cancelled by a phone of the Home (phone-${home}-abcdef)`, 'which login');

    // A stale screen (an older move's effective) never cancels the move pending now.
    const stale = v.db.prepare('select effective_at from people_moves where home = ?').get(home).effective_at;
    clock += HOUR;
    await run('people move-owner', { home, to: '+972501500125' });
    const current = v.db.prepare(`select effective_at from people_moves where home = ? and finished_at is null`).get(home).effective_at;
    assert.notEqual(current, stale);
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home, effective: stale }, headers: basic }), { status: 409, body: { error: 'changed' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home, effective: String(current) }, headers: basic }), { status: 400, body: { error: 'bad effective' } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home, effective: current + 0.5 }, headers: basic }), { status: 400, body: { error: 'bad effective' } });
    assert.equal(v.db.prepare('select count(*) n from people_moves where home = ? and finished_at is null').get(home).n, 1, 'still pending');
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home, effective: current }, headers: basic }), { status: 200, body: { cancelled: true, home } });
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home, effective: current }, headers: basic }), { status: 404, body: { error: 'no move' } });

    await run('people move-owner', { home, to: '+972501500124' });
    const token = tokenIn(lastSms('+972501500001'));
    clock += 48 * HOUR;
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { token } }), { status: 410, body: { error: 'gone' } }, 'due: too late');
    assert.deepEqual(await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic }), { status: 404, body: { error: 'no move' } });
    assert.equal(v.support.tick().applied, 1);

  });

  await t.test('token cancels: 30 tries an hour per address', async () => {
    const from = { 'X-Forwarded-For': '203.0.113.77' };
    for (let i = 0; i < 30; i++) {
      assert.equal((await call('POST', '/v1/people/move/cancel', { body: { token: crypto.randomBytes(16).toString('base64url') }, headers: from })).status, 410);
    }
    const over = await call('POST', '/v1/people/move/cancel', { body: { token: 'y'.repeat(22) }, headers: from });
    assert.equal(over.status, 429);
    assert.ok(over.body.retry_after > 0);
  });

  await t.test('owner-phone: the owner\'s new phone approved for the Home 48 h later, told the same way', async () => {
    const { home, basic } = await ownedHome('+972501600001');
    const lost = await signIn('+972501600001'); // every earlier phone lost: this one waits
    assert.equal(lost.pending, true);
    await assert.rejects(run('people owner-phone', { home, phone: crypto.randomBytes(8).toString('hex') }), /no such phone/);
    const from = notices.length;
    const r = await run('people owner-phone', { home, phone: lost.phone });
    assert.equal(r.kind, 'phone');
    assert.equal(r.masked, '****');
    assert.equal(lastSms('+972501600001'), MOVE_TEXT('phone', '****', r.effective, tokenIn(lastSms('+972501600001'))));
    assert.deepEqual(notices.slice(from), [{ home, body: { kind: 'owner_phone', effective: r.effective } }], 'never the owner\'s own number');
    clock += 24 * HOUR;
    v.support.tick();
    assert.equal(people.phoneIn(people.phone(lost.phone), home), 'pending');
    clock += 24 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    assert.equal(people.phoneIn(people.phone(lost.phone), home), 'approved');
    await assert.rejects(run('people owner-phone', { home, phone: lost.phone }), /approved for the Home already/);

    // Cancelled by a phone of the Home: nothing approved.
    const kept = await signIn('+972501600001');
    await run('people owner-phone', { home, phone: kept.phone });
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic })).status, 200);
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 0);
    assert.equal(people.phoneIn(people.phone(kept.phone), home), 'pending');

    // A phone revoked meanwhile: void.
    const another = await signIn('+972501600001');
    await run('people owner-phone', { home, phone: another.phone });
    assert.equal(people.revokePhone(another.phone), true);
    clock += 48 * HOUR;
    assert.deepEqual([v.support.tick().void, people.phone(another.phone).revoked_at != null], [1, true]);
  });

  await t.test('an SMS that can\'t go records nothing; no move without the Engine notice unless --no-notice', async () => {
    const { home } = await ownedHome('+972501700001');
    const pendingOf = async () => (await run('people moves', {})).moves.filter((m) => m.home === home);
    sms.fail = true;
    await assert.rejects(run('people move-owner', { home, to: '+972501700123' }), /SMS to the owner failed/);
    sms.fail = false;
    assert.deepEqual(await pendingOf(), []);
    const texts = sms.sent.length, from = notices.length;
    // People off, or the hub away: refused before any SMS.
    v.svc.isOn = () => false;
    await assert.rejects(run('people move-owner', { home, to: '+972501700123' }), /People is off.*--no-notice/);
    v.svc.isOn = () => true;
    const ping = v.svc.ping;
    v.svc.ping = async () => { throw new Error('timeout'); };
    await assert.rejects(run('people owner-phone', { home, phone: crypto.randomBytes(8).toString('hex') }), /no such phone/);
    await assert.rejects(run('people move-owner', { home, to: '+972501700123' }), /Engine didn't answer \(timeout\)/);
    assert.deepEqual([sms.sent.length, notices.length, await pendingOf()], [texts, from, []]);
    // --no-notice moves without it, and the audit says so.
    v.svc.isOn = () => false;
    const r = await run('people move-owner', { home, to: '+972501700123', no_notice: true });
    assert.equal(r.notice, false);
    assert.equal(notices.length, from);
    assert.equal(JSON.parse(audit().at(-1).args).no_notice, true);
    assert.match(format('people move-owner', r), /Engine notice not sent \(--no-notice\)/);
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { token: tokenIn(lastSms('+972501700001')) } })).status, 200);
    v.svc.isOn = () => true;
    v.svc.ping = ping;
    // --no-notice where the notice can go: it still goes. An owner-phone move all the way through.
    const lost = await signIn('+972501700001');
    const viaPhone = await run('people owner-phone', { home, phone: lost.phone, no_notice: true });
    assert.equal(viaPhone.notice, true);
    assert.deepEqual(notices.at(-1), { home, body: { kind: 'owner_phone', effective: viaPhone.effective } });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    assert.equal(people.phoneIn(people.phone(lost.phone), home), 'approved');
    // The hub answered but the notice failed: the move is void.
    const notice = v.svc.notice;
    v.svc.notice = async () => { throw new Error('broker away'); };
    await assert.rejects(run('people move-owner', { home, to: '+972501700124' }), /Engine notice failed \(broker away\): the move is void/);
    v.svc.notice = notice;
    assert.deepEqual(await pendingOf(), []);
    const voided = v.db.prepare('select outcome, to_contact from people_moves where home = ? order by created desc, rowid desc').get(home);
    assert.deepEqual({ ...voided }, { outcome: 'void: the Engine notice failed', to_contact: null });
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { token: tokenIn(lastSms('+972501700001')) } })).status, 410);
    await assert.rejects(run('people move-owner', { home: 'f'.repeat(16), to: '+972501700123' }), /no such Home/);
    await assert.rejects(run('people move-owner', { home, to: '+15551234567' }), /Israeli mobile/);
  });

  await t.test('every cancel and void of a move whose SMS went tells the Engine with the move\'s fields; an applied or unsent one doesn\'t', async () => {
    const settle = () => new Promise((r) => setImmediate(r));
    const told = async (from) => { await settle(); return notices.slice(from).filter((n) => n.body.kind === 'move_cancelled'); };
    const { home, basic } = await ownedHome('+972501750001');
    const ownerSms = () => tokenIn(lastSms('+972501750001'));

    // The SMS's token, by the API: the owner move's masked number and day.
    let from = notices.length;
    let r = await run('people move-owner', { home, to: '+972501750123' });
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { token: ownerSms() } })).status, 200);
    assert.deepEqual(await told(from), [{ home, body: { kind: 'move_cancelled', masked: '+97250****123', effective: r.effective } }]);

    // The page's button, for an owner-phone move: its day only.
    const lost = await signIn('+972501750001');
    from = notices.length;
    r = await run('people owner-phone', { home, phone: lost.phone });
    const page = await fetch(`http://127.0.0.1:${port()}/m/${ownerSms()}/cancel`, { method: 'POST', headers: { 'X-Forwarded-For': '198.51.100.251' } });
    assert.equal(page.status, 200);
    assert.deepEqual(await told(from), [{ home, body: { kind: 'move_cancelled', effective: r.effective } }]);

    // {home}, by a phone of the Home: the row read before it changes.
    from = notices.length;
    r = await run('people move-owner', { home, to: '+972501750124' });
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic })).status, 200);
    assert.deepEqual(await told(from), [{ home, body: { kind: 'move_cancelled', masked: '+97250****124', effective: r.effective } }]);
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic })).status, 404);
    assert.deepEqual(await told(from + 2), [], 'nothing to cancel: nothing told');

    // The sweep's void (the phone revoked meanwhile).
    const revokedPhone = await signIn('+972501750001');
    from = notices.length;
    r = await run('people owner-phone', { home, phone: revokedPhone.phone });
    people.revokePhone(revokedPhone.phone);
    clock += 48 * HOUR;
    assert.equal(v.support.tick().void, 1);
    assert.deepEqual(await told(from), [{ home, body: { kind: 'move_cancelled', effective: r.effective } }]);

    // Applied: no cancel.
    const kept = await signIn('+972501750001');
    from = notices.length;
    await run('people owner-phone', { home, phone: kept.phone });
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    assert.deepEqual(await told(from), []);

    // SMS never went (sent_at null): neither its {home} cancel nor its sweep void tells anyone.
    from = notices.length;
    const insert = (id) => v.db.prepare(`insert into people_moves (id, home, kind, from_person, to_contact, created, effective_at, token_hash)
      values (?, ?, 'owner', ?, '+972501750125', ?, ?, ?)`).run(id, home, people.personByNumber('+972501750001').id, clock, clock + 48 * HOUR, `h-${id}`);
    insert('unsent0000000001');
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { home }, headers: basic })).status, 200);
    insert('unsent0000000002');
    clock += HOUR;
    assert.equal(v.support.tick().void, 1);
    assert.deepEqual(await told(from), []);

    // The new owner deleted: void, told with the number as it was masked.
    const gone = await signIn('+972501750126');
    from = notices.length;
    r = await run('people move-owner', { home, to: '+972501750126' });
    await run('people delete', { who: gone.person });
    assert.deepEqual(await told(from), [{ home, body: { kind: 'move_cancelled', masked: '+97250****126', effective: r.effective } }]);

    // Void because the move's notice failed: the cancel still goes where it can (the move may have arrived).
    const sendNotice = v.svc.notice;
    v.svc.notice = async (h, body) => { if (body.kind === 'owner_move') throw new Error('broker away'); return sendNotice(h, body); };
    from = notices.length;
    try {
      await assert.rejects(run('people move-owner', { home, to: '+972501750128' }), /the move is void/);
      assert.deepEqual((await told(from)).map((n) => n.body.masked), ['+97250****128']);
    } finally { v.svc.notice = sendNotice; }

    // The Home deleted, People already off there: best effort, logged, never a throw.
    const notice = v.svc.notice;
    r = await run('people move-owner', { home, to: '+972501750127' });
    v.svc.notice = async () => { throw new Error('people off'); };
    const logs = logged.length;
    try {
      assert.doesNotThrow(() => v.support.dropHome(home));
      await settle();
    } finally { v.svc.notice = notice; }
    assert.equal(moveRow(r.id).outcome, 'void');
    assert.ok(logged.slice(logs).some((l) => l.includes(`move ${r.id} cancel notice not sent (people off)`)));
    assert.ok(logged.slice(logs).every((l) => !l.includes('+97250')), 'no number in the log');
  });

  await t.test('an owner deleted: their Home leaves People, its pending move is called off at the hub, everything else is untouched', async () => {
    const { home, owner, basic } = await ownedHome('+972501900001');
    const { home: kept } = await ownedHome('+972501900009');
    const member = await signIn('+972501900002');
    people.addToHome(member.person, home, 'member', 'Noa');
    people.addToHome(member.person, kept, 'member');
    people.setHomeName(home, 'Beach house');
    // People on here: a service key row, as svc.mjs keeps it (no PEOPLE_KEY in this harness: the key taken is stood in for).
    for (const h of [home, kept]) v.db.prepare('insert or replace into people_svc (home, service_pub, service_priv, engine_pub, created) values (?, ?, ?, ?, ?)').run(h, 'pub', Buffer.from('x'), 'e', clock);
    const ownLink = link(home, owner.person), keptLink = link(kept, member.person);
    v.db.prepare('insert into people_link_uses (id, link, home, creator, at, why) values (?, ?, ?, ?, ?, ?)').run(crypto.randomBytes(8).toString('hex'), ownLink, home, owner.person, clock, 'ok');
    const invite = (h, contact, by) => {
      const id = crypto.randomBytes(8).toString('hex');
      v.db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at, owner) values (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(id, h, crypto.randomBytes(16).toString('hex'), contact, 'Dan', clock, clock + 72 * HOUR, by);
      return id;
    };
    const ownInvite = invite(home, '+972501900077', owner.person), keptInvite = invite(kept, '+972501900078', null);
    const move = await run('people move-owner', { home, to: '050-190-0123' });
    const taken = [], told = [];
    const { takeKey, noticeWith } = v.svc;
    v.svc.takeKey = (h) => { taken.push(h); takeKey(h); return Buffer.from('der'); };
    v.svc.noticeWith = async (h, der, body) => { told.push({ home: h, der: der.toString(), body }); };
    const sign = (who, method, path) => {
      const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
      const sig = crypto.sign(null, Buffer.from(signedText(method, path, time, nonce, Buffer.alloc(0))), who.key.privateKey);
      return { 'X-ZD-Phone': who.phone, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') };
    };
    // Their presses in the Home, their address in the sign-in tables (a live code, both rate buckets).
    const pressed = (h, who) => v.db.prepare('insert into people_presses (id, home, gate, person, phone, at, why, method) values (?, ?, ?, ?, ?, ?, ?, ?)')
      .run(crypto.randomBytes(8).toString('hex'), h, 'g', who.person, who.phone, clock, 'ok', 'app');
    pressed(home, member); pressed(home, owner); pressed(kept, member);
    const ownerNumber = '+972501900001';
    assert.equal((await call('POST', '/v1/people/signin/start', { body: { number: ownerNumber, devicePub: deviceKey().publicKey, model: 'Pixel 9', notice: NOTICE.version } })).status, 200);
    v.db.prepare('insert into people_signin_starts (key, at) values (?, ?)').run(`invite-number:${ownerNumber}`, clock);
    const signinRows = () => [
      v.db.prepare('select count(*) as n from people_codes where contact = ?').get(ownerNumber).n,
      v.db.prepare('select count(*) as n from people_signin_starts where key in (?, ?)').get(`number:${ownerNumber}`, `invite-number:${ownerNumber}`).n,
    ];
    assert.deepEqual(signinRows(), [1, 3], "a live code; two starts of its own and one invite");
    let boom = false;
    // The failure comes after every deletion hook (onOwnedHomeGone, onDelete) has run.
    people.onPhoneGone(() => { if (boom) throw new Error('boom'); });
    const snapshot = () => JSON.stringify(['people', 'people_homes', 'people_svc', 'people_links', 'people_link_uses', 'people_invites', 'people_moves',
      'people_home_names', 'people_phones', 'people_sessions', 'people_presses', 'people_audit', 'people_deleted', 'people_codes', 'people_signin_starts']
      .map((t) => v.db.prepare(`select * from ${t} order by rowid`).all()));
    try {
      // An app before 3.12 (no ?homes=off): refused as before, nothing changed.
      const unchanged = snapshot();
      assert.deepEqual(await call('DELETE', '/v1/people/me', { headers: sign(owner, 'DELETE', '/v1/people/me') }), { status: 409, body: { error: 'owner' } });
      assert.equal(snapshot(), unchanged);
      // The flag is signed with the path: a signature for the bare path doesn't carry it.
      const bare = await call('DELETE', '/v1/people/me?homes=off', { headers: sign(owner, 'DELETE', '/v1/people/me') });
      assert.equal(bare.status, 401);
      assert.equal(snapshot(), unchanged);
      assert.deepEqual(taken, []);

      // A failure mid-way leaves everything as it was.
      boom = true;
      const before = snapshot();
      const failed = await call('DELETE', '/v1/people/me?homes=off', { headers: sign(owner, 'DELETE', '/v1/people/me?homes=off') });
      assert.equal(failed.status, 500);
      assert.equal(snapshot(), before, 'the transaction rolled back');
      assert.deepEqual(told, [], 'nothing told for a deletion that didn\'t happen');
      assert.deepEqual(taken, [home], 'it got as far as the Home');
      taken.length = 0;
      boom = false;

      const r = await call('DELETE', '/v1/people/me?homes=off', { headers: sign(owner, 'DELETE', '/v1/people/me?homes=off') });
      assert.deepEqual(r, { status: 200, body: { deleted: true, homes: [home] } });
      // Nothing of the address left in the sign-in tables.
      assert.deepEqual(signinRows(), [0, 0]);
      // The Home's press log keeps the presses without anyone; another Home's keeps its member.
      assert.deepEqual(v.db.prepare('select person, phone from people_presses where home = ?').all(home).map((x) => ({ ...x })),
        [{ person: null, phone: null }, { person: null, phone: null }]);
      assert.deepEqual({ ...v.db.prepare('select person from people_presses where home = ?').get(kept) }, { person: member.person });
      assert.equal(people.person(owner.person), null);
      // Members' presses refused: the Home is in nobody's list, its service keys are gone, and its name.
      assert.deepEqual(people.membersOf(home), []);
      assert.ok(!act(member.phone, member.key).homes.some((h) => h.home === home));
      assert.ok(act(member.phone, member.key).homes.some((h) => h.home === kept), 'their other Home stays');
      assert.equal(v.db.prepare('select count(*) as n from people_svc where home = ?').get(home).n, 0);
      assert.equal(v.db.prepare('select count(*) as n from people_svc where home = ?').get(kept).n, 1);
      assert.equal(people.homeName(home), null);
      assert.deepEqual(taken, [home]);
      // Links dead, no use left without its link.
      assert.equal(v.db.prepare('select count(*) as n from people_links where id = ?').get(ownLink).n, 0);
      assert.equal(revoked(keptLink), false);
      assert.equal(v.db.prepare('select count(*) as n from people_link_uses u where not exists (select 1 from people_links l where l.id = u.link)').get().n, 0);
      // The pending move is void, and the Engine heard it's off, signed with the taken key.
      assert.equal(moveRow(move.id).outcome, 'void');
      assert.equal(moveRow(move.id).to_contact, null);
      assert.deepEqual(told, [{ home, der: 'der', body: { kind: 'move_cancelled', masked: '+97250****123', effective: moveRow(move.id).effective_at } }]);
      // Invites: the Home's open one revoked, no address or name kept; another Home's untouched.
      const inv = (id) => v.db.prepare('select contact, name, revoked_at from people_invites where id = ?').get(id);
      assert.deepEqual({ ...inv(ownInvite), revoked_at: inv(ownInvite).revoked_at != null }, { contact: '', name: '', revoked_at: true });
      assert.deepEqual({ ...inv(keptInvite) }, { contact: '+972501900078', name: 'Dan', revoked_at: null });
      // Someone may claim it again (its hub login).
      const again = await signIn('+972501900003');
      const claimed = await call('POST', '/v1/people/owner', { body: { home }, headers: { ...signBody(again, 'POST', '/v1/people/owner', JSON.stringify({ home })), ...basic } });
      assert.deepEqual(claimed, { status: 200, body: { home, role: 'owner' } });
    } finally {
      boom = false;
      v.svc.takeKey = takeKey;
      v.svc.noticeWith = noticeWith;
    }
  });

  await t.test('an owner deleted: a failing or silent Engine notice doesn\'t hold up the deletion', async () => {
    const { home: a, owner: one } = await ownedHome('+972501910001');
    const { home: b, owner: two } = await ownedHome('+972501910002');
    for (const h of [a, b]) v.db.prepare('insert or replace into people_svc (home, service_pub, service_priv, engine_pub, created) values (?, ?, ?, ?, ?)').run(h, 'pub', Buffer.from('x'), 'e', clock);
    await run('people move-owner', { home: a, to: '050-191-0123' });
    await run('people move-owner', { home: b, to: '050-191-0124' });
    const { takeKey, noticeWith } = v.svc;
    v.svc.takeKey = (h) => { takeKey(h); return Buffer.from('der'); };
    try {
      v.svc.noticeWith = async () => { throw new Error('relay away'); };
      assert.equal(await people.deletePersonAndTell(one.person), 'deleted');
      assert.equal(people.person(one.person), null);
      v.svc.noticeWith = () => new Promise(() => {}); // never answers
      const started = Date.now();
      assert.equal(await people.deletePersonAndTell(two.person, { waitMs: 50 }), 'deleted');
      assert.ok(Date.now() - started < 2000);
      assert.equal(people.person(two.person), null);
    } finally {
      v.svc.takeKey = takeKey;
      v.svc.noticeWith = noticeWith;
    }
  });

  await t.test('show, revoke and delete; every command an audit row', async () => {
    const { home, owner } = await ownedHome('+972501800001');
    const r = await run('people show', { who: '0501800001' }, 'dana');
    assert.equal(r.person, owner.person);
    assert.deepEqual(r.homes, [{ home, role: 'owner', name: null }]);
    assert.equal(r.phones.length, 1);
    assert.equal(r.phones[0].all, true);
    assert.deepEqual(r.phones[0].homes, [{ home, state: 'approved' }]);
    assert.equal(r.sessions.length, 1);
    const text = JSON.stringify(r);
    assert.ok(!text.includes(owner.key.publicKey), 'no device keys');
    const sessionId = v.db.prepare('select id from people_sessions where phone = ?').get(owner.phone).id;
    assert.ok(!text.includes(sessionId), 'no session ids');
    assert.match(format('people show', r), /\+972501800001/);
    assert.deepEqual((await run('people show', { who: owner.person })).person, owner.person);
    await assert.rejects(run('people show', { who: '+972509999999' }), /no such person/);

    assert.deepEqual(await run('people revoke', { who: owner.phone }), { phone: owner.phone, revoked: true });
    const later = await signIn('+972501800001');
    assert.deepEqual(await run('people revoke', { who: owner.person }), { person: owner.person, sessions_ended: 1 });
    assert.equal(people.person(owner.person).revoked_at, clock);
    assert.equal(people.phone(later.phone).approved, 0);

    const member = await signIn('+972501800002');
    people.addToHome(member.person, home, 'member');
    // Kept as given until the person they name is deleted.
    const before = audit().slice(-5);
    assert.deepEqual(JSON.parse(before[0].args), { who: '+97250****001' }, 'numbers kept masked');
    assert.deepEqual(JSON.parse(before[1].args), { who: owner.person }, 'ids as they are');
    // An owner too (the email path of the deletion page): their Home leaves People, the member with it.
    assert.deepEqual(await run('people delete', { who: owner.person }), { person: owner.person, outcome: 'deleted' });
    assert.equal(people.person(owner.person), null);
    assert.deepEqual(people.homesOf(member.person), []);
    assert.deepEqual(await run('people delete', { who: '+972501800002' }), { person: member.person, outcome: 'deleted' });
    assert.equal(people.person(member.person), null);

    const rows = audit().slice(-7);
    assert.deepEqual(rows.map((a) => [a.actor, a.op, a.outcome]), [
      ['dana', 'people show', 'ok'],
      ['installer', 'people show', 'ok'],
      ['installer', 'people show', 'error: no such person'],
      ['installer', 'people revoke', 'ok'],
      ['installer', 'people revoke', 'ok'],
      ['installer', 'people delete', 'ok'],
      ['installer', 'people delete', 'ok'],
    ]);
    assert.deepEqual(JSON.parse(rows[0].args), { who: '(deleted)' }, 'a deleted person leaves the audit rows that named them');
    assert.deepEqual(JSON.parse(rows[1].args), { who: '(deleted)' });
    assert.deepEqual(JSON.parse(rows[5].args), { who: '(deleted)' }, 'not whom a delete deleted');
    assert.deepEqual(JSON.parse(rows[6].args), { who: '(deleted)' }, 'not whom a delete deleted');
    assert.equal(rows[0].at, clock);
    const listed = await run('people audit', { limit: 2 });
    assert.deepEqual(listed.rows.map((a) => a.op), ['people delete', 'people delete'], 'newest first (the listing itself is kept after)');
    assert.equal(audit().at(-1).op, 'people audit');
    assert.match(format('people audit', listed), /people delete/);
    const [status] = await v.command({ op: 'passes revoke', args: { pass: 'ZD-ABCD-EFGH-JK' }, by: 'x' });
    assert.equal(status, 400);
    assert.deepEqual(JSON.parse(audit().at(-1).args), { pass: '(a code)' }, 'a pass\'s code is never kept');
    const moves = audit().filter((a) => a.op === 'people move-owner');
    assert.ok(moves.length >= 5 && moves.some((a) => a.outcome.startsWith('error: ')) && moves.some((a) => /^ok: move [0-9a-f]{16}$/.test(a.outcome)));
    assert.ok(moves.every((a) => !/\+9725[0-9]{8}|05[0-9]-?[0-9]{3}-?[0-9]{4}/.test(a.args)), 'no whole number in any of them');
    assert.ok(moves.some((a) => JSON.parse(a.args).to === '+97250****123'), '050-110-0123 masked as the SMS says it');
  });

  await t.test('an email address is never kept whole in the audit; its person is the subject', async () => {
    const noa = people.createPerson({ email: 'noa@gmail.com' });
    assert.equal((await run('people show', { who: 'noa@gmail.com' })).person, noa.id, 'an email finds its person');
    assert.equal((await run('people revoke', { who: ' Noa@Gmail.com ' })).person, noa.id, 'as kept: lower case, trimmed');
    await assert.rejects(run('people show', { who: 'stranger@example.org' }), /no such person/);
    const rows = audit().slice(-3);
    assert.deepEqual(rows.map((a) => JSON.parse(a.args).who), ['n***@g***.com', 'n***@g***.com', 's***@e***.org'], 'masked only');
    assert.deepEqual(rows.map((a) => a.subject), [noa.id, noa.id, null], 'the subject is the person when known');
    assert.ok(!audit().some((a) => /noa@|stranger@/i.test(a.args)), 'no address in the audit');
    await run('people delete', { who: 'noa@gmail.com' });
    assert.equal(people.person(noa.id), null);
    assert.deepEqual(audit().slice(-4).map((a) => [JSON.parse(a.args).who, a.subject]),
      [['(deleted)', null], ['(deleted)', null], ['s***@e***.org', null], ['(deleted)', null]], 'their rows scrubbed with them');
  });

  await t.test('a move whose owner goes while the Engine is asked: nothing recorded, nobody warned', async () => {
    const { home, owner } = await ownedHome('+972501870001');
    const ping = v.svc.ping;
    const sent = sms.sent.length;
    v.svc.ping = async () => { people.deletePerson(owner.person); return { hub: 'hub', gates: [] }; };
    try {
      await assert.rejects(run('people move-owner', { home, to: '+972501870002' }), /owner changed/);
    } finally { v.svc.ping = ping; }
    assert.equal(v.db.prepare('select count(*) as n from people_moves where home = ?').get(home).n, 0);
    assert.equal(sms.sent.length, sent, 'no warning');
    // A phone revoked meanwhile: the same.
    const { home: h2, owner: o2 } = await ownedHome('+972501870003');
    const spare = await signIn('+972501870003');
    const sent2 = sms.sent.length;
    v.svc.ping = async () => { people.revokePhone(spare.phone); return { hub: 'hub', gates: [] }; };
    try {
      await assert.rejects(run('people owner-phone', { home: h2, phone: spare.phone }), /phone went/);
    } finally { v.svc.ping = ping; }
    assert.equal(v.db.prepare('select count(*) as n from people_moves where home = ?').get(h2).n, 0);
    assert.equal(sms.sent.length, sent2);
    assert.ok(o2.person);
  });

  await t.test('a deletion rolled back tells no Engine its move is off; committed, it does', async () => {
    const { home } = await ownedHome('+972501880001');
    const to = await signIn('+972501880002');
    const r = await run('people move-owner', { home, to: '+972501880002' });
    const settle = () => new Promise((res) => setImmediate(res));
    let boom = true;
    people.onPhoneGone(() => { if (boom) throw new Error('boom'); });
    const before = notices.length;
    try {
      assert.throws(() => people.deletePerson(to.person), /boom/);
      await settle();
      assert.equal(moveRow(r.id).outcome, null, 'still pending');
      assert.deepEqual(notices.slice(before), [], 'nothing sent for a deletion that didn\'t happen');
    } finally { boom = false; }
    assert.equal(people.deletePerson(to.person), 'deleted');
    await settle();
    assert.equal(moveRow(r.id).outcome, 'void');
    assert.deepEqual(notices.slice(before).map((n) => [n.home, n.body.kind]), [[home, 'move_cancelled']]);
  });

  await t.test('deleting a person waits for their voided move\'s notice, at most waitMs', async () => {
    const send = v.svc.notice;
    try {
      const { home } = await ownedHome('+972501890001');
      const to = await signIn('+972501890002');
      await run('people move-owner', { home, to: '+972501890002' });
      let told = false;
      v.svc.notice = async () => { await new Promise((res) => setTimeout(res, 100)); told = true; };
      assert.equal(await people.deletePersonAndTell(to.person), 'deleted');
      assert.equal(told, true, 'the answer came after the Engine was told');

      const { home: h2 } = await ownedHome('+972501890003');
      const slow = await signIn('+972501890004');
      await run('people move-owner', { home: h2, to: '+972501890004' });
      v.svc.notice = () => new Promise(() => {}); // never answers
      const started = Date.now();
      assert.equal(await people.deletePersonAndTell(slow.person, { waitMs: 50 }), 'deleted');
      assert.ok(Date.now() - started < 2000);
    } finally { v.svc.notice = send; }
  });

  await t.test('people delete scrubs the person from the moves and the audit', async () => {
    const { home } = await ownedHome('+972501850001');
    const gone = await signIn('+972501850002');
    await run('people show', { who: '+972501850002' });
    await run('people show', { who: gone.person });
    await run('people revoke', { who: '050-185-0002' });
    const r = await run('people move-owner', { home, to: '+972501850002' });
    assert.equal(moveRow(r.id).to_contact, '+972501850002');
    const later = await signIn('+972501850002');
    await run('people revoke', { who: later.phone });
    // Another person whose number masks the same way keeps their rows.
    const twin = await signIn('+972501859002');
    await run('people show', { who: '+972501859002' });
    await run('people delete', { who: gone.person });
    assert.deepEqual({ ...v.db.prepare('select outcome, to_contact from people_moves where id = ?').get(r.id) }, { outcome: 'void', to_contact: null },
      'a pending move to them is void');
    const rows = audit().slice(-7).map((a) => JSON.parse(a.args));
    assert.deepEqual(rows.map((a) => a.who ?? a.to), ['(deleted)', '(deleted)', '(deleted)', '(deleted)', '(deleted)', '+97250****002', '(deleted)']);
    assert.ok(!audit().some((a) => a.args.includes(gone.person) || a.args.includes(later.phone)));
    assert.equal(audit().at(-2).subject, twin.person);
    assert.ok(audit().slice(-7).every((a, i) => i === 5 ? a.subject === twin.person : a.subject === null));
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 0);
    assert.equal(people.personByNumber('+972501850002'), null, 'nobody recreated for the number');

    // A move-owner row names a number with no person yet: once the move makes one, deleting them scrubs it.
    const { home: h2 } = await ownedHome('+972501850010');
    await run('people move-owner', { home: h2, to: '+972501850011' });
    const row = audit().at(-1).id;
    assert.equal(audit().at(-1).subject, null);
    assert.match(audit().at(-1).outcome, /^ok: move [0-9a-f]{16}$/, 'the row names its move');
    clock += 48 * HOUR;
    v.support.tick();
    const made = people.personByNumber('+972501850011');
    await run('people move-owner', { home: h2, to: '+972501850012', remove_old: true });
    clock += 48 * HOUR;
    v.support.tick();
    await run('people delete', { who: made.id });
    assert.deepEqual(JSON.parse(audit().find((a) => a.id === row).args), { home: h2, to: '(deleted)' });
    // An owner-phone move's phone goes with its person.
    const { home: h3 } = await ownedHome('+972501850020');
    const extra = await signIn('+972501850020');
    const op = await run('people owner-phone', { home: h3, phone: extra.phone });
    assert.equal((await call('POST', '/v1/people/move/cancel', { body: { token: tokenIn(lastSms('+972501850020')) } })).status, 200);
    v.db.prepare("update people_homes set role = 'member' where home = ?").run(h3);
    await run('people delete', { who: '+972501850020' });
    assert.equal(moveRow(op.id).phone, null);
  });

  await t.test('a pre-approval row without an expiry (from before it had one) approves nothing', async () => {
    const { home } = await ownedHome('+972501870001');
    const p = people.createPerson({ phoneNumber: '+972501870002' });
    people.addToHome(p.id, home, 'member');
    v.db.prepare('insert into people_preapproved (person, home, expires_at) values (?, ?, null)').run(p.id, home);
    const signed = await signIn('+972501870002');
    assert.equal(signed.pending, true);
    assert.equal(people.phoneIn(people.phone(signed.phone), home), 'pending');
  });

  await t.test('retention: press log and link uses 12 months, finished moves and audit rows 24', async () => {
    const t0 = clock;
    const old = t0 - 366 * DAY, older = t0 - 731 * DAY, recent = t0 - 364 * DAY;
    const ins = (sql, ...a) => v.db.prepare(sql).run(...a);
    ins('insert into people_presses (id, home, gate, person, at, why) values (?, ?, ?, ?, ?, ?)', 'p-old', 'h', 'g', 'x', old, 'ok');
    ins('insert into people_presses (id, home, gate, person, at, why) values (?, ?, ?, ?, ?, ?)', 'p-new', 'h', 'g', 'x', recent, 'ok');
    ins('insert into people_link_uses (id, link, home, at, why) values (?, ?, ?, ?, ?)', 'u-old', 'l', 'h', old, 'ok');
    ins('insert into people_link_uses (id, link, home, at, why) values (?, ?, ?, ?, ?)', 'u-new', 'l', 'h', recent, 'ok');
    ins('insert into people_moves (id, home, kind, created, effective_at, finished_at, outcome) values (?, ?, ?, ?, ?, ?, ?)', 'm-older', 'h', 'owner', older, older, older, 'applied');
    ins('insert into people_moves (id, home, kind, created, effective_at, finished_at, outcome) values (?, ?, ?, ?, ?, ?, ?)', 'm-old', 'h', 'owner', old, old, old, 'applied');
    ins('insert into people_audit (at, actor, op, args, outcome) values (?, ?, ?, ?, ?)', older, 'a', 'people show', '{}', 'ok');
    ins('insert into people_audit (at, actor, op, args, outcome) values (?, ?, ?, ?, ?)', old, 'a', 'people show', '{}', 'ok');
    // A day after the last run: the tick runs it.
    clock += DAY;
    const lapsed = v.db.prepare('select count(*) as n from people_preapproved where expires_at <= ?').get(clock).n;
    v.db.prepare('insert into people_preapproved (person, home, expires_at) values (?, ?, ?)').run('p-lapsed', 'h', clock - 1);
    const out = v.support.tick().retained;
    assert.deepEqual(pick(out, ['presses', 'link_uses', 'moves', 'audit', 'preapproved']), { presses: 1, link_uses: 1, moves: 1, audit: 1, preapproved: lapsed + 1 });
    assert.equal(v.db.prepare('select count(*) as n from people_preapproved where expires_at <= ?').get(clock).n, 0);
    const ids = (table) => v.db.prepare(`select id from ${table} where id in ('p-old','p-new','u-old','u-new','m-older','m-old')`).all().map((r) => r.id).sort();
    assert.deepEqual(ids('people_presses'), ['p-new']);
    assert.deepEqual(ids('people_link_uses'), ['u-new']);
    assert.deepEqual(ids('people_moves'), ['m-old']);
    assert.equal(v.db.prepare('select count(*) as n from people_audit where at = ?').get(old).n, 1);
    assert.equal(v.support.tick().retained, undefined, 'once a day');
    clock += DAY;
    assert.ok(v.support.tick().retained, 'the next day');
  });

  await t.test('retention: a quiet server\'s expired rows are gone after retain(); the minutes-long ones every hour', async () => {
    const t0 = clock;
    const ins = (sql, ...a) => v.db.prepare(sql).run(...a);
    ins('insert into people_codes (contact, hash, salt, expires_at, tries) values (?, ?, ?, ?, ?)', 'q-code-old', Buffer.from('h'), 's', t0 - 1, 0);
    ins('insert into people_codes (contact, hash, salt, expires_at, tries) values (?, ?, ?, ?, ?)', 'q-code-live', Buffer.from('h'), 's', t0 + 60000, 0);
    ins('insert into people_signin_starts (key, at) values (?, ?)', 'q-start-old', t0 - DAY - 1);
    ins('insert into people_signin_starts (key, at) values (?, ?)', 'q-start-new', t0 - HOUR);
    // An hourly tick (retain ran less than a day ago) already takes these two.
    const hourly = v.support.tick();
    assert.equal(hourly.retained, undefined);
    const has = (sql, ...a) => v.db.prepare(sql).get(...a) != null;
    assert.equal(has('select 1 from people_codes where contact = ?', 'q-code-old'), false);
    assert.equal(has('select 1 from people_codes where contact = ?', 'q-code-live'), true);
    assert.equal(has('select 1 from people_signin_starts where key = ?', 'q-start-old'), false);
    assert.equal(has('select 1 from people_signin_starts where key = ?', 'q-start-new'), true);

    ins('insert into people_invites (id, home, hash, contact, name, created, expires_at) values (?, ?, ?, ?, ?, ?, ?)', 'q-inv-old', 'h', 'q-h1', 'x', 'X', t0 - 4 * DAY, t0 - DAY);
    ins('insert into people_invites (id, home, hash, contact, name, created, expires_at) values (?, ?, ?, ?, ?, ?, ?)', 'q-inv-open', 'h', 'q-h2', 'x', 'X', t0, t0 + DAY);
    ins('insert into people_deleted (hash, deleted_at) values (?, ?)', 'q-del-old', t0 - 31 * DAY);
    ins('insert into people_deleted (hash, deleted_at) values (?, ?)', 'q-del-new', t0 - DAY);
    ins('insert into people_nonces (phone, nonce, seen_at) values (?, ?, ?)', 'q', 'n-old', t0 - 6 * 60000);
    ins('insert into people_nonces (phone, nonce, seen_at) values (?, ?, ?)', 'q', 'n-new', t0 - 60000);
    ins('insert into people_push_sent (phone, at) values (?, ?)', 'q-push-old', t0 - DAY - 1);
    ins('insert into people_push_sent (phone, at) values (?, ?)', 'q-push-new', t0 - HOUR);
    const linkRow = (id, expires, revoked = null) => ins('insert into people_links (id, home, gate, label, hash, created, expires_at, presses, revoked_at) values (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      id, 'h', 'g', 'L', `hash-${id}`, t0 - 90 * DAY, expires, 3, revoked);
    linkRow('q-link-ended', t0 - 31 * DAY);
    linkRow('q-link-revoked', t0 + DAY, t0 - 31 * DAY);
    linkRow('q-link-recent', t0 - DAY);
    ins('insert into people_link_uses (id, link, home, at, why) values (?, ?, ?, ?, ?)', 'q-use', 'q-link-ended', 'h', t0 - 32 * DAY, 'ok');
    ins('insert into people_link_nonces (hash, link, expires_at) values (?, ?, ?)', 'q-ln-old', 'q-link-recent', t0 - 1);
    ins('insert into people_link_nonces (hash, link, expires_at) values (?, ?, ?)', 'q-ln-ended', 'q-link-ended', t0 + 60000);
    ins('insert into people_link_nonces (hash, link, expires_at) values (?, ?, ?)', 'q-ln-live', 'q-link-recent', t0 + 60000);
    const session = (id, expires, revoked = null) =>
      ins('insert into people_sessions (id, phone, created, expires_at, revoked_at) values (?, ?, ?, ?, ?)', id, 'q-phone', t0 - 100 * DAY, expires, revoked);
    session('q-s-expired', t0 - DAY - 1);
    session('q-s-revoked', t0 + 80 * DAY, t0 - DAY - 1);
    session('q-s-just-revoked', t0 + 80 * DAY, t0 - HOUR);
    session('q-s-just-expired', t0 - HOUR);
    session('q-s-live', t0 + 80 * DAY);

    const r = v.support.retain();
    assert.equal(r.sessions, 2);
    for (const [id, kept] of [['q-s-expired', false], ['q-s-revoked', false], ['q-s-just-revoked', true], ['q-s-just-expired', true], ['q-s-live', true]]) {
      assert.equal(has('select 1 from people_sessions where id = ?', id), kept, id);
    }
    assert.equal(has('select 1 from people_invites where id = ?', 'q-inv-old'), false);
    assert.equal(has('select 1 from people_invites where id = ?', 'q-inv-open'), true);
    assert.equal(has('select 1 from people_deleted where hash = ?', 'q-del-old'), false);
    assert.equal(has('select 1 from people_deleted where hash = ?', 'q-del-new'), true);
    assert.equal(has('select 1 from people_nonces where nonce = ?', 'n-old'), false);
    assert.equal(has('select 1 from people_nonces where nonce = ?', 'n-new'), true);
    assert.equal(has('select 1 from people_push_sent where phone = ?', 'q-push-old'), false);
    assert.equal(has('select 1 from people_push_sent where phone = ?', 'q-push-new'), true);
    assert.deepEqual(v.db.prepare("select id from people_links where id like 'q-link-%' order by id").all().map((r) => r.id), ['q-link-recent']);
    assert.equal(has('select 1 from people_link_uses where id = ?', 'q-use'), false);
    assert.deepEqual(v.db.prepare("select hash from people_link_nonces where hash like 'q-ln-%'").all().map((r) => r.hash), ['q-ln-live']);
  });

  await t.test('a deleted person\'s invite rows keep no address or name: to them, or sent by them', async () => {
    const { home, owner } = await ownedHome('+972501920001');
    const invitee = await signIn('+972501920002');
    const ins = (id, contact, by) => v.db.prepare('insert into people_invites (id, home, hash, contact, name, created, expires_at, owner) values (?, ?, ?, ?, ?, ?, ?, ?)')
      .run(id, home, `hash-${id}`, contact, 'Someone', clock, clock + DAY, by);
    ins('d-to', '+972501920002', owner.person);
    ins('d-other', '+972501920003', owner.person);
    v.db.prepare("update people_invites set used_at = ? where id = 'd-to'").run(clock);
    assert.equal(people.deletePerson(invitee.person), 'deleted');
    const row = (id) => ({ ...v.db.prepare('select contact, name, home, owner from people_invites where id = ?').get(id) });
    assert.deepEqual(row('d-to'), { contact: '', name: '', home, owner: owner.person }, 'home, sender and time kept for the caps');
    assert.deepEqual(row('d-other'), { contact: '+972501920003', name: 'Someone', home, owner: owner.person });
    // The sender deleted too: every invite they sent keeps nothing of whom it was to.
    assert.equal(await people.deletePersonAndTell(owner.person, { waitMs: 50 }), 'deleted');
    assert.deepEqual(row('d-other'), { contact: '', name: '', home, owner: owner.person });
  });

  assert.ok(!logged.some((l) => l.includes('move not applied')), logged.join('\n'));
});

test('invites have their own SMS bucket per number: they never lock sign-in', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const sms = fakeSms();
  const { v, call, stop } = await serve({ now: () => clock, sms });
  t.after(stop);
  const key = deviceKey();
  const person = v.people.createPerson({ name: 'Gilad', phoneNumber: '+972502100001' });
  const phone = v.people.addPhone(person.id, { publicKey: key.publicKey, model: 'Pixel 9' });
  v.people.approvePhone(phone.id);
  v.people.createSession(phone.id);
  const homes = Array.from({ length: 11 }, () => crypto.randomBytes(8).toString('hex'));
  for (const h of homes) v.people.claimOwner(person.id, h);
  const { signedText } = await import('../people.mjs');
  const invite = (home, number) => {
    const path = '/v1/people/invites', body = { home, name: 'Dan', number };
    const time = String(Math.floor(clock / 1000)), nonce = crypto.randomBytes(12).toString('base64url');
    const sig = crypto.sign(null, Buffer.from(signedText('POST', path, time, nonce, Buffer.from(JSON.stringify(body)))), key.privateKey);
    return call('POST', path, { body, headers: { 'X-ZD-Phone': phone.id, 'X-ZD-Time': time, 'X-ZD-Nonce': nonce, 'X-ZD-Sig': sig.toString('base64url') } });
  };
  const start = () => call('POST', '/v1/people/signin/start', { body: { number: '+972502100099', devicePub: deviceKey().publicKey, notice: NOTICE.version } });
  // 10 invites to one number within a day: its invite bucket's day limit.
  for (let i = 0; i < 10; i++) {
    assert.equal((await invite(homes[i], '+972502100099')).status, 200, `invite ${i}`);
    clock += 2 * HOUR;
  }
  assert.equal((await invite(homes[10], '+972502100099')).status, 429, 'the 11th in a day');
  assert.equal((await start()).status, 200, 'sign-in on the number still works');
  // And sign-in codes don't use up invites'.
  for (let i = 0; i < 2; i++) assert.equal((await start()).status, 200);
  assert.equal((await start()).status, 429, 'sign-in keeps its own 3 an hour');
  clock += DAY;
  assert.equal((await invite(homes[10], '+972502100099')).status, 200);
});

test('moves by email: the warning email in the owner\'s language, a move to an email, the CLI and the audit masked', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const email = fakeEmail(), sms = fakeSms();
  const { v, stop } = await serve({ now: () => clock, email, sms, log: () => {} });
  t.after(stop);
  const people = v.people;
  const notices = [];
  v.svc.isOn = () => true;
  v.svc.ping = async () => ({ hub: 'hub', gates: [] });
  v.svc.notice = async (home, body) => { notices.push({ home, body }); };
  const run = async (op, args) => {
    const [status, answer] = await v.command({ op, args, by: 'installer' });
    if (status !== 200) throw new Error(answer.error);
    return answer.result;
  };
  /** A new Home owned by a new person with [fields] (createPerson's) and [lang]. */
  const ownedHome = (fields, lang = null) => {
    const home = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, home, clock);
    offerPeople(v, home);
    const person = people.createPerson(fields);
    if (lang) people.setLang(person.id, lang);
    assert.equal(people.claimOwner(person.id, home), 'ok');
    return { home, person };
  };
  const tokenIn = (text) => /\/m\/([A-Za-z0-9_-]{22})$/m.exec(text)[1];
  const audit = () => v.db.prepare('select * from people_audit order by id').all();
  const t0 = Date.UTC(2026, 11, 6, 18, 30);

  await t.test('the move email: its subject by kind and language; both languages, Hebrew first, when unknown', () => {
    assert.deepEqual(MOVE_EMAIL('owner', 'n***@g***.com', t0, 'TOKEN', 'en'), {
      subject: 'Your ZigDash gate\'s ownership is moving',
      text: MOVE_TEXT('owner', 'n***@g***.com', t0, 'TOKEN'),
    });
    assert.equal(MOVE_EMAIL('phone', '****', t0, 'TOKEN', 'en').subject, 'A new owner phone for your ZigDash gate');
    const he = MOVE_EMAIL('owner', 'n***@g***.com', t0, 'TOKEN', 'he');
    assert.equal(he.subject, 'הבעלות על השער שלך ב-ZigDash עוברת');
    assert.ok(he.text.includes('n***@g***.com') && he.text.endsWith('https://relay.zigdash.app/m/TOKEN') && !/[a-zA-Z]{4}/.test(he.text.replace(/https:\S+|ZigDash|n\*\*\*@g\*\*\*\.com/g, '')));
    assert.equal(MOVE_EMAIL('phone', '****', t0, 'TOKEN', 'he').subject, 'טלפון בעלים חדש לשער שלך ב-ZigDash');
    const both = MOVE_EMAIL('owner', 'n***@g***.com', t0, 'TOKEN', null);
    assert.equal(both.subject, 'הבעלות על השער שלך ב-ZigDash עוברת / Your ZigDash gate\'s ownership is moving');
    assert.equal(both.text, `${he.text}\n\n${MOVE_TEXT('owner', 'n***@g***.com', t0, 'TOKEN')}`);
  });

  await t.test('an owner move to an email: the owner warned by email with the whole address, the notice and audit masked; the new owner made by email', async () => {
    const { home, person: owner } = ownedHome({ email: 'gilad@example.com' }, 'en');
    const r = await run('people move-owner', { home, to: ' Noa@Gmail.com ' });
    assert.equal(r.masked, 'n***@g***.com');
    assert.equal(r.warned, 'email');
    const m = email.sent.at(-1);
    assert.equal(m.to, 'gilad@example.com');
    assert.deepEqual({ subject: m.subject, text: m.text }, MOVE_EMAIL('owner', 'noa@gmail.com', r.effective, tokenIn(m.text), 'en'));
    assert.ok(m.text.includes('moving to noa@gmail.com on') && !m.text.includes('***'), 'the warning names the whole address');
    assert.equal(sms.sent.length, 0);
    assert.deepEqual(notices.at(-1).body, { kind: 'owner_move', masked: 'n***@g***.com', effective: r.effective });
    assert.ok(ENGINE_MASKED_RE.test(notices.at(-1).body.masked), 'a shape the Engine takes');
    assert.ok(!ENGINE_MASKED_RE.test('noa@gmail.com') && !ENGINE_MASKED_RE.test('n***@gmail.com'), 'never a whole address');
    assert.equal(v.db.prepare('select to_contact from people_moves where id = ?').get(r.id).to_contact, 'email:noa@gmail.com');
    assert.equal(JSON.parse(audit().at(-1).args).to, 'n***@g***.com', 'the audit keeps the address masked');
    assert.ok(!audit().some((a) => a.args.includes('noa@') || a.args.includes('gmail')), 'no whole address');
    assert.match(format('people move-owner', r), /to n\*\*\*@g\*\*\*\.com .*Email to the owner sent/);
    assert.deepEqual((await run('people moves', {})).moves.map((x) => x.to), ['noa@gmail.com']);
    const shown = await run('people show', { who: 'gilad@example.com' });
    assert.deepEqual(shown.contacts, ['gilad@example.com']);
    assert.equal(shown.moves.length, 1);
    assert.match(format('people show', shown).split('\n')[0], /gilad@example\.com/);
    clock += 48 * HOUR;
    assert.equal(v.support.tick().applied, 1);
    const noa = people.personByContact({ kind: 'email', value: 'noa@gmail.com', key: 'email:noa@gmail.com' });
    assert.equal(noa.phone_number, null);
    assert.equal(noa.lang, null, 'a person made by a move has no language');
    assert.equal(people.membership(noa.id, home).role, 'owner');
    assert.equal(people.membership(owner.id, home).role, 'member');
    assert.deepEqual((await run('people show', { who: 'NOA@gmail.com' })).contacts, ['noa@gmail.com']);
    await assert.rejects(run('people move-owner', { home, to: 'noa@gmail.com' }), /that contact owns the Home already/);
    await assert.rejects(run('people move-owner', { home, to: 'a..b@x.com' }), /the new owner's email/);
    assert.deepEqual(JSON.parse(audit().at(-1).args), { home, to: '(an address)' }, 'a mistyped address isn\'t kept either');
    await assert.rejects(run('people show', { who: 'noa@gmail..com' }), /no such person/);
    assert.deepEqual(JSON.parse(audit().at(-1).args), { who: '(an address)' });
  });

  await t.test('the warning in the owner\'s language: Hebrew, or both when unknown; email first for an owner with both', async () => {
    const { home: he } = ownedHome({ email: 'dana@example.com' }, 'he');
    const phone = people.addPhone(people.personByContact({ kind: 'email', value: 'dana@example.com', key: 'email:dana@example.com' }).id,
      { publicKey: crypto.generateKeyPairSync('ed25519').publicKey.export({ format: 'jwk' }).x, model: 'Pixel 9' });
    const r = await run('people owner-phone', { home: he, phone: phone.id });
    assert.equal(email.sent.at(-1).subject, 'טלפון בעלים חדש לשער שלך ב-ZigDash');
    assert.equal(email.sent.at(-1).text, MOVE_EMAIL('phone', '****', r.effective, tokenIn(email.sent.at(-1).text), 'he').text);
    const { home: both } = ownedHome({ email: 'avi@example.com', phoneNumber: '+972501900001' });
    const sent = sms.sent.length;
    const r2 = await run('people move-owner', { home: both, to: '+972501900002' });
    assert.equal(sms.sent.length, sent, 'email first: no SMS');
    const m = email.sent.at(-1);
    assert.equal(m.to, 'avi@example.com');
    assert.deepEqual({ subject: m.subject, text: m.text }, MOVE_EMAIL('owner', '+97250****002', r2.effective, tokenIn(m.text), null));
    assert.ok(m.subject.startsWith('הבעלות') && m.text.indexOf('הבעלות') < m.text.indexOf('Ownership'), 'Hebrew first');
    assert.ok(!m.text.includes('+972501900002'), 'a number target stays masked (maskMoved)');
  });

  await t.test('an owner warned by SMS of a move to an email: the whole address in the text; the notice, move_cancelled and audit masked', async () => {
    const { home } = ownedHome({ phoneNumber: '+972501900020' });
    people.createPerson({ email: 'noam@gmail.com' });
    const sent = email.sent.length, from = notices.length;
    const r = await run('people move-owner', { home, to: 'noam@gmail.com' });
    assert.equal(r.warned, 'sms');
    assert.equal(email.sent.length, sent);
    const s = sms.sent.at(-1);
    assert.equal(s.number, '+972501900020');
    assert.equal(s.text, MOVE_TEXT('owner', 'noam@gmail.com', r.effective, tokenIn(s.text)));
    assert.ok(!s.text.includes('***'), 'the SMS names the whole address');
    assert.deepEqual(notices.slice(from).map((n) => n.body), [{ kind: 'owner_move', masked: 'n***@g***.com', effective: r.effective }]);
    assert.equal(JSON.parse(audit().at(-1).args).to, 'n***@g***.com');
    await run('people delete', { who: 'noam@gmail.com' });
    assert.deepEqual(notices.at(-1).body, { kind: 'move_cancelled', masked: 'n***@g***.com', effective: r.effective }, 'the hub\'s phones never see the whole address');
    assert.ok(!notices.some((n) => JSON.stringify(n.body).includes('noam@')) && !audit().some((a) => a.args.includes('noam@')));
  });

  await t.test('a warning email that fails moves nothing; deleting the email person voids and scrubs', async () => {
    const { home } = ownedHome({ email: 'rina@example.com' }, 'en');
    email.fail = true;
    await assert.rejects(run('people move-owner', { home, to: 'tal@example.com' }), /the email to the owner failed: nothing is moved/);
    email.fail = false;
    assert.equal(v.db.prepare('select count(*) as n from people_moves where home = ?').get(home).n, 0);
    const tal = people.createPerson({ email: 'tal@example.com' });
    const r = await run('people move-owner', { home, to: 'tal@example.com' });
    await run('people show', { who: 'tal@example.com' });
    assert.equal(audit().at(-1).subject, tal.id);
    await run('people delete', { who: 'tal@example.com' });
    assert.deepEqual({ ...v.db.prepare('select outcome, to_contact from people_moves where id = ?').get(r.id) }, { outcome: 'void', to_contact: null });
    assert.equal(notices.at(-1).body.masked, 't***@e***.com', 'move_cancelled names the address masked');
    assert.deepEqual(JSON.parse(audit().at(-2).args), { who: '(deleted)' }, 'the show row scrubbed');
    assert.deepEqual(JSON.parse(audit().at(-3).args), { home, to: '(deleted)' }, 'the move row too');
  });
});

test('moves need a contact of the owner\'s that can be sent to; the CLI takes an email', async (t) => {
  assert.deepEqual(commandOf(['people', 'move-owner', 'aaaaaaaaaaaaaaaa', 'noa@gmail.com']).args,
    { home: 'aaaaaaaaaaaaaaaa', to: 'noa@gmail.com', remove_old: false, no_notice: false });
  assert.deepEqual(commandOf(['people', 'show', 'noa@gmail.com']).args, { who: 'noa@gmail.com' });
  const clock = Date.UTC(2026, 11, 1);
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' }, { now: () => clock, sms: fakeSms(), log: () => {} });
  t.after(() => v.stop());
  v.svc.isOn = () => true;
  v.svc.ping = async () => ({ hub: 'hub', gates: [] });
  v.svc.notice = async () => {};
  const home = 'bbbbbbbbbbbbbbbb';
  v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, home, clock);
  offerPeople(v, home);
  const owner = v.people.createPerson({ phoneNumber: '+972501900010' });
  assert.equal(v.people.claimOwner(owner.id, home), 'ok');
  const run = async (args) => v.command({ op: 'people move-owner', args, by: 'installer' });
  assert.match((await run({ home, to: '+972501900011' }))[1].error, /SMS is off/, 'PEOPLE_CONTACTS email only: no move to a number');
  assert.match((await run({ home, to: 'noa@gmail.com' }))[1].error, /none of the owner's contacts can be sent to/, 'their number is off, no email');
});
