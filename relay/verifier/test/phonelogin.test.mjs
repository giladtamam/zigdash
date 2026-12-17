// A Home's relay phone logins (server.mjs phoneOf): scrypt runs off the event
// loop, a few at once; wrong logins are limited per address and per Home before
// they're hashed; a login that passed isn't hashed again for 10 minutes; logins
// stored before all this still pass. No broker needed. The clock is a hook.
import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { createVerifier } from '../server.mjs';

test('phone logins', async (t) => {
  let clock = Date.UTC(2026, 11, 1);
  const v = createVerifier({ VERIFY: 'fake', PORT: '0', INTERNAL_PORT: '-1' }, { now: () => clock });
  const server = http.createServer((req, res) => { v.handle(req, res).catch((e) => { res.writeHead(500); res.end(JSON.stringify({ error: e.message })); }); });
  // Idle connections stay open: making 80 logins blocks this process for seconds, and one closed meanwhile would fail the next fetch.
  server.keepAliveTimeout = 0;
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(async () => { await new Promise((r) => server.close(r)); await v.stop(); });
  const port = server.address().port;

  // Hashes counted: every scrypt the verifier runs goes through crypto.scrypt. A test may set [hold]:
  // the hashes that start meanwhile wait for it.
  let hashes = 0, running = 0, most = 0, onHash = null, hold = null;
  const realScrypt = crypto.scrypt;
  crypto.scrypt = (...a) => {
    hashes++;
    onHash?.();
    running++;
    most = Math.max(most, running);
    const done = a.at(-1);
    const run = () => realScrypt(...a.slice(0, -1), (e, k) => { running--; done(e, k); });
    if (hold) hold.then(run); else run();
  };
  t.after(() => { crypto.scrypt = realScrypt; });

  /** A Home with [n] phone logins, stored the way /v1/homes has always stored them (salt:scrypt). */
  const homeWith = (n = 1) => {
    const home = crypto.randomBytes(8).toString('hex');
    v.db.prepare('insert into homes (id, token_hash, created) values (?, ?, ?)').run(home, crypto.randomBytes(8).toString('hex'), clock);
    const logins = [];
    for (let i = 0; i < n; i++) {
      const login = { username: `phone-${home}-${crypto.randomBytes(3).toString('hex')}`, password: crypto.randomBytes(24).toString('base64url') };
      const salt = crypto.randomBytes(16);
      v.db.prepare('insert into phones (username, home, pw_hash, created) values (?, ?, ?, ?)')
        .run(login.username, home, `${salt.toString('hex')}:${crypto.scryptSync(login.password, salt, 32).toString('hex')}`, clock);
      logins.push(login);
    }
    return { home, logins };
  };
  const get = async (home, c, from = '203.0.113.7') => {
    const res = await fetch(`http://127.0.0.1:${port}/v1/homes/${home}`, {
      headers: { Authorization: `Basic ${Buffer.from(`${c.username}:${c.password}`).toString('base64')}`, 'X-Forwarded-For': from },
    });
    return res.status;
  };

  await t.test('a login stored before this change still passes; a wrong one does not', async () => {
    const { home, logins: [a] } = homeWith();
    assert.equal(await get(home, a), 200);
    assert.equal(await get(home, { ...a, password: 'nope' }), 401);
  });

  await t.test('an unknown username costs no hash', async () => {
    const { home } = homeWith();
    const before = hashes;
    for (let i = 0; i < 5; i++) assert.equal(await get(home, { username: `phone-${home}-zzzzzz`, password: 'x' }), 401);
    assert.equal(hashes, before);
  });

  await t.test('a login that passed is not hashed again for 10 minutes', async () => {
    const { home, logins: [a] } = homeWith();
    const before = hashes;
    assert.equal(await get(home, a), 200);
    assert.equal(await get(home, a), 200);
    assert.equal(await get(home, a), 200);
    assert.equal(hashes, before + 1);
    clock += 11 * 60000;
    assert.equal(await get(home, a), 200);
    assert.equal(hashes, before + 2);
  });

  await t.test('past 20 wrong logins from one address, no more hashes from it for an hour', async () => {
    const { home, logins: [a, b] } = homeWith(2);
    assert.equal(await get(home, a, '198.51.100.1'), 200); // remembered
    const before = hashes;
    for (let i = 0; i < 20; i++) assert.equal(await get(home, { ...a, password: `wrong${i}` }, '198.51.100.1'), 401);
    assert.equal(hashes, before + 20);
    // Refused unhashed now (429, not "not a phone"), even a right password not yet remembered.
    assert.equal(await get(home, { ...a, password: 'wrong-again' }, '198.51.100.1'), 429);
    assert.equal(await get(home, b, '198.51.100.1'), 429);
    assert.equal(hashes, before + 20);
    // A remembered login still passes; another address is not limited.
    assert.equal(await get(home, a, '198.51.100.1'), 200);
    assert.equal(await get(home, b, '198.51.100.2'), 200);
    clock += 61 * 60000;
    assert.equal(await get(home, { ...b, password: 'x' }, '198.51.100.1'), 401);
    assert.equal(hashes, before + 22);
  });

  await t.test('past 100 wrong tries of one login from many addresses: that login is not hashed; its Home\'s other phones are', async () => {
    const { home, logins: [a, sibling] } = homeWith(2);
    const other = homeWith();
    const before = hashes;
    for (let i = 0; i < 100; i++) assert.equal(await get(home, { ...a, password: 'x' }, `192.0.2.${i + 1}`), 401);
    assert.equal(hashes, before + 100);
    assert.equal(await get(home, a, '192.0.2.200'), 429);
    assert.equal(hashes, before + 100);
    // A leaked username locks only itself: the Home's other phone and another Home go on.
    assert.equal(await get(home, sibling, '192.0.2.202'), 200);
    assert.equal(await get(other.home, other.logins[0], '192.0.2.201'), 200);
    clock += 61 * 60000;
  });

  await t.test('a login whose password changed while it was checked passes not, and is not remembered', async () => {
    const { home, logins: [a] } = homeWith();
    const salt = crypto.randomBytes(16);
    onHash = () => v.db.prepare('update phones set pw_hash = ? where username = ?')
      .run(`${salt.toString('hex')}:${crypto.scryptSync('new', salt, 32).toString('hex')}`, a.username);
    assert.equal(await get(home, a, '100.64.4.1'), 401);
    onHash = null;
    const before = hashes;
    assert.equal(await get(home, a, '100.64.4.1'), 401, 'the old password: checked again, wrong');
    assert.equal(hashes, before + 1);
  });

  await t.test('many logins at once: all checked, at most 4 hashing together', async () => {
    const { home, logins } = homeWith(12);
    most = 0;
    const got = await Promise.all(logins.map((c, i) => get(home, c, `100.64.0.${i + 1}`)));
    assert.deepEqual(got, logins.map(() => 200));
    assert.ok(most <= 4 && most >= 2, `${most} at once`);
  });

  await t.test('wrong logins at once from one address: still at most 20 hashed', async () => {
    const { home, logins: [a] } = homeWith();
    const before = hashes;
    const got = await Promise.all(Array.from({ length: 60 }, (_, i) => get(home, { ...a, password: `w${i}` }, '100.64.2.1')));
    assert.equal(got.filter((x) => x === 401).length, 20);
    assert.equal(got.filter((x) => x === 429).length, 40);
    assert.equal(hashes, before + 20);
    clock += 61 * 60000;
  });

  await t.test('logins that pass are not counted against the limit', async () => {
    const { home, logins } = homeWith(25);
    const got = [];
    for (const c of logins) got.push(await get(home, c, '100.64.3.1'));
    assert.deepEqual(got, logins.map(() => 200));
    assert.equal(await get(home, { ...logins[0], password: 'x' }, '100.64.3.1'), 401, 'the first wrong one is still checked');
  });

  await t.test('more than 4 hashing and 64 waiting: the rest answer 503, nothing hangs', async () => {
    const homes = Array.from({ length: 80 }, () => homeWith());
    // No hash ends before all 80 are here: on a slow machine one did, and let a 69th in.
    let here = 0, release;
    hold = new Promise((r) => { release = r; });
    const count = () => { if (++here === homes.length) setImmediate(release); };
    server.on('request', count);
    let got;
    try {
      got = await Promise.all(homes.map((h, i) => get(h.home, h.logins[0], `100.65.${i >> 8}.${(i & 255) + 1}`)));
    } finally {
      release();
      hold = null;
      server.off('request', count);
    }
    assert.equal(got.filter((x) => x === 200).length, 68);
    assert.equal(got.filter((x) => x === 503).length, 12);
    // The queue drained: a login passes again.
    assert.equal(await get(homes[79].home, homes[79].logins[0], '100.65.9.9'), 200);
  });

  await t.test('a login removed while it was being checked does not pass', async () => {
    const { home, logins: [a] } = homeWith();
    onHash = () => v.db.prepare('delete from phones where username = ?').run(a.username);
    t.after(() => { onHash = null; });
    assert.equal(await get(home, a, '100.64.1.1'), 401);
    onHash = null;
  });
});
