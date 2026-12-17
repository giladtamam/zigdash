// node relay/shelly/test/whole.mjs : the whole way on this computer, in real time, in about five minutes: a phone's signed tap, the live
// server as it is (../../verifier), a real broker over TLS, and a simulated Shelly (../fake/live.mjs) with its own two programs, put
// on it by the real installer. With the admin's commands as they are typed, and the relay's watch (../../deploy/monitor.sh) on stubs
// that send nothing. By hand, not in GitHub's checks: before any of it goes to the real server. Needs mosquitto with its mosquitto_pub,
// openssl and dash.
import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { boxServer, freePort, keyPair, skip, sleep, until } from '../../verifier/test/boxsetup.mjs';
import { NOTICE } from '../../verifier/signin.mjs';
import { ADDR, KEY } from '../fake/bthome.mjs';
import { talk } from '../install.mjs';

const at = (...p) => fileURLToPath(new URL(path.posix.join('../../', ...p), import.meta.url));
const say = (...a) => console.log(new Date().toISOString().slice(11, 23), ...a);
/** Runs [cmd]: {code, out}. */
const run = (cmd, args, o = {}) => new Promise((ok) => { const p = spawn(cmd, args, o); let out = ''; for (const s of [p.stdout, p.stderr]) s.on('data', (d) => { out += d; }); p.on('close', (code) => ok({ code, out: out.trim() })); });

test('the whole way', { skip }, async (t) => {
  const x = await boxServer(t), dir = fs.mkdtempSync('/tmp/zd-whole-'), socket = path.join(dir, 'admin.sock'); // a socket's path has to be short
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  // A listener with TLS beside the plain one, as on our server, with a certificate of our own making.
  const ssl = (...a) => execFileSync('openssl', a, { cwd: dir, stdio: 'ignore' }), tls = await freePort(), key = ['-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes'];
  ssl('req', '-x509', ...key, '-keyout', 'ca.key', '-out', 'ca.pem', '-days', '2', '-subj', '/CN=rehearsal');
  ssl('req', ...key, '-keyout', 'server.key', '-out', 'server.csr', '-subj', '/CN=localhost');
  fs.writeFileSync(path.join(dir, 'ext'), 'subjectAltName=DNS:localhost\n');
  ssl('x509', '-req', '-in', 'server.csr', '-CA', 'ca.pem', '-CAkey', 'ca.key', '-CAcreateserial', '-out', 'server.crt', '-days', '2', '-extfile', 'ext');
  await x.b.stop();
  fs.appendFileSync(path.join(x.b.dir, 'mosquitto.conf'), `listener ${tls} 127.0.0.1\ncertfile ${dir}/server.crt\nkeyfile ${dir}/server.key\n`);
  await x.b.start();
  Object.assign(x.env, { HUB_URL: `mqtts://localhost:${tls}`, ADMIN_SOCKET: socket });
  delete x.hooks.control; // the server's own way to the broker's logins
  await x.restart(); await until('our line', () => x.v.boxLink.isUp());

  const verifier = at('verifier'), cli = (...argv) => run(process.execPath, ['cli.mjs', ...argv], { cwd: verifier, env: { ...process.env, ADMIN_SOCKET: socket, ZIGDASH_ADMIN: 'tester' } });
  // The watch: docker is this server's own command line, and what would go to Telegram goes into a file.
  const stubs = path.join(dir, 'stubs'), state = path.join(dir, 'state'), sent = path.join(dir, 'sent');
  for (const d of [stubs, state]) fs.mkdirSync(d);
  fs.writeFileSync(sent, '');
  const stub = (name, text) => fs.writeFileSync(path.join(stubs, name), `#!/bin/sh\n${text}\n`, { mode: 0o755 });
  stub('docker', `[ "$1" = exec ] || exit 1\nshift 2\ncd '${verifier}' && ADMIN_SOCKET='${socket}' "$@"`);
  stub('curl', `cat > /dev/null\nfor a in "$@"; do case "$a" in text=*) printf '%s\\n' "\${a#text=}" >> '${sent}' ;; esac; done\necho '{"ok":true}'`);
  stub('timeout', 'shift\nexec "$@"');
  let told = 0;
  /** One run of the watch's part [only]: what it told. */
  const watch = async (only) => {
    await run('dash', [at('deploy/monitor.sh')], { env: { PATH: `${stubs}:${process.env.PATH}`, STATE_DIR: state, MONITOR_ONLY: only, RETRY_SECONDS: '0', TELEGRAM_BOT_TOKEN: 'none', TELEGRAM_CHAT_ID: '1', VERIFIER_CONTAINER: 'verifier' } });
    const all = fs.readFileSync(sent, 'utf8').split('\n').filter(Boolean), news = all.slice(told);
    told = all.length;
    for (const l of news) say('   told:', l);
    return news;
  };

  // ---------- the gate is added, and its Shelly set up ----------
  const owner = x.signUp({ email: 'owner@example.com' });
  let r = await cli('boxes', 'add', 'owner@example.com', owner.phone.id, '--name', 'Parking gate', '--sensor', 'wired', '--button');
  assert.equal(r.code, 0, r.out);
  const copied = (out) => JSON.parse(out.slice(out.indexOf('{'), out.lastIndexOf('}') + 1)), made = copied(r.out), home = made.id;
  /** The box's file: what the command printed, with the button's own address and key filled in. */
  const file = path.join(dir, 'box.json'), write = (from) => { assert.deepEqual([from.sensor, from.button], ['wired', { addr: '', key: '' }]); fs.writeFileSync(file, JSON.stringify({ ...from, button: { addr: ADDR, key: KEY }, ca: 'user_ca.pem', caFile: path.join(dir, 'ca.pem'), password: 'its own' })); };
  write(made);
  const web = await freePort(), folder = path.join(dir, 'shelly'), shelly = spawn(process.execPath, [at('shelly/fake/live.mjs'), folder, String(web)], { stdio: ['ignore', 'pipe', 'inherit'], env: { ...process.env, KEEPALIVE: '20', SECURE: '1' } });
  t.after(() => shelly.kill());
  shelly.stdout.on('data', (d) => say(`   the Shelly: ${d.toString().trim().replace(/^\S+Z /gm, '')}`));
  const play = async (o) => (await fetch(`http://127.0.0.1:${web}/play`, { method: 'POST', body: JSON.stringify(o) })).json();
  const installer = async (...a) => { const i = await run(process.execPath, [at('shelly/install.mjs'), file, `127.0.0.1:${web}`, ...a]); assert.equal(i.code, 0, i.out); return i.out; };
  /** What the contact really did. */
  const moved = () => { const f = path.join(folder, 'contact.log'); return (fs.existsSync(f) ? fs.readFileSync(f, 'utf8') : '').split('\n').filter(Boolean).map((l) => l.split(' ')).map(([when, what]) => ({ when: Number(when) * 1000, what })); };
  const closings = () => moved().filter((m) => m.what === 'closed').length;
  await until('its web address', () => play({ do: 'look' }).then(() => true, () => false)); await sleep(4000); await play({ do: 'wire', state: 'closed' });
  say(await installer()); await until('it is heard', () => x.boxOf(home)?.on, 20000); say(await installer('button')); await sleep(3500); // a start counts as a closing

  // ---------- taps ----------
  const rest = () => sleep(3100); // one in 3 s
  /** A tap of [who]'s: the answer, and how often the contact closed. */
  const tap = async (what, who = owner, { id, off = 0 } = {}) => {
    const n = closings(), a = await x.press(who, home, 'gate', id, { time: Math.floor(Date.now() / 1000) + off }); await sleep(1400);
    const got = [a.status, a.body.ok ?? a.body.why ?? a.body.error, closings() - n]; say(`${what}: ${got.join(', ')}`); return got;
  };
  const OPENED = [200, true, 1], same = assert.deepEqual;
  same(await x.homeOf(owner, home), { home, name: 'Parking gate', role: 'owner', gates: [{ key: 'gate', name: 'Parking gate' }] });
  same((await x.as(owner, 'GET', `/v1/people/state?home=${home}&gate=gate`)).body, { state: 'closed' });
  same(await tap('a tap', owner, { id: 'one' }), OPENED); const [c, o] = moved().slice(-2); assert.ok(o.when - c.when > 900 && o.when - c.when < 1500, `closed for ${o.when - c.when} ms`);
  same(await tap('the same tap again', owner, { id: 'one' }), [200, true, 0]); await rest();
  same(await tap('one that was held up for 7 s', owner, { off: -7 }), [200, 'late', 0]); same(await tap('a phone 4 s ahead', owner, { off: 4 }), [200, 'late', 0]); same(await tap('the next tap', owner), OPENED);
  // A stranger; one who was invited, signed in as the app does, and was removed.
  same(await tap('a stranger', x.signUp({ phoneNumber: '+972500000039' })), [403, 'not a member', 0]);
  const number = '+972500000033', mine = keyPair(), ask = async (...a) => { const b = await x.api(...a); assert.equal(b.status, 200, JSON.stringify(b.body)); return b.body; };
  assert.equal((await x.as(owner, 'POST', '/v1/people/invites', { home, name: 'Mom', number: '050-000-0033' })).status, 200); const [, token] = /\/i\/([A-Za-z0-9_-]{22})$/.exec(x.sms.sent.at(-1).text);
  await ask('POST', '/v1/people/signin/start', { body: { number, devicePub: mine.publicKey, model: 'Pixel 9', notice: NOTICE.version } });
  const signed = await ask('POST', '/v1/people/signin/verify', { body: { number, code: x.sms.lastCode(number), devicePub: mine.publicKey } }), mom = { person: { id: signed.person }, phone: { id: signed.phone }, key: mine };
  assert.equal((await x.as(mom, 'POST', '/v1/people/invites/accept', { token })).status, 200); await rest(); same(await tap('one who was invited', mom), OPENED);
  assert.equal((await x.as(owner, 'DELETE', '/v1/people/members', { home, person: mom.person.id })).status, 200); await rest(); same(await tap('and removed', mom), [403, 'not a member', 0]);

  // ---------- its own button, also switched off by the server ----------
  /** Presses the button, with [ms] to see what comes of it: how often the contact closed. */
  const button = async (what, ms) => { const n = closings(); await play({ do: 'button' }); await sleep(ms); say(`${what}: ${closings() - n}`); return closings() - n; };
  await rest(); assert.equal(await button('the button', 4000), 1);
  same(x.v.db.prepare("select person, why from people_presses where method = 'button'").all().map((p) => ({ ...p })), [{ person: null, why: 'ok' }]);
  for (const [word, n] of [['off', 0], ['on', 1]]) { r = await cli('boxes', 'button', home, word); assert.equal(r.code, 0, r.out); await sleep(62000); assert.equal(await button(`the button, switched ${word}`, 4000), n); }

  // ---------- the watch: silent so far, also about a gate that is new ----------
  for (const only of ['boxes', 'presence', 'verifier']) same(await watch(only), []);
  await talk(`127.0.0.1:${web}`, 'its own')('Switch.Set', { id: 0, on: true, toggle_after: 1 }); await sleep(4000); // by hand, on its own web page
  let news = await watch('boxes'); assert.equal(news.length, 1); assert.match(news[0], /closing, "closed by 'HTTP_in', nobody asked for it/); same(await watch('boxes'), []);
  r = await cli('boxes', 'seen', home, 'closing'); assert.equal(r.code, 0, r.out); same(await watch('boxes'), []);

  // ---------- each is away for a moment, and it's back by itself ----------
  /** Once it has been heard again after [since], and its start, which counts as a closing, is over. */
  const back = async (since) => { await until('it is back', () => x.v.boxLink.isUp() && x.boxOf(home)?.on && x.boxOf(home).heard_at > since + 500, 90000); await sleep(3200); };
  let since = Date.now(), n = closings(); await play({ do: 'cut' }); await back(since); assert.equal(closings(), n, 'its power cut moves nothing'); same(await tap('after a power cut'), OPENED); await rest();
  await x.b.stop(); same(await tap('the broker is away'), [200, 'offline', 0]); news = await watch('verifier'); assert.equal(news.length, 1); assert.match(news[0], /the client for gates with no hub is not connected to the broker/);
  since = Date.now(); await x.b.start(); await back(since); same(await tap('the broker is back'), OPENED); await rest();
  since = Date.now(); await x.restart(); await back(since); same(await tap('after a restart of the server'), OPENED); await rest();

  // ---------- a new password: the old one is worth nothing, and it is set up again ----------
  r = await cli('boxes', 'renew', home); assert.equal(r.code, 0, r.out); const again = copied(r.out); assert.notEqual(again.server.pass, made.server.pass);
  await until('it is cut off', () => x.boxOf(home).connected === false, 20000); same(await tap('with the old password'), [200, 'offline', 0]);
  write(again); since = Date.now(); say(await installer()); await back(since); await installer('button'); same(await tap('with the new one'), OPENED);

  // ---------- the hour's limit; and each closing is on the server's list, once ----------
  let last; for (let i = 0; i < 12; i++) { await rest(); last = await tap('one more'); if (last[1] !== true) break; } same(last, [200, 'limit', 0]);
  assert.equal(x.v.db.prepare("select count(*) as n from people_presses where method = 'app' and why = 'ok'").get().n, 12);
  for (const a of [['boxes', 'show', home], ['boxes', 'list'], ['homes', 'status']]) { r = await cli(...a); assert.equal(r.code, 0, r.out); console.log(`\n${r.out}\n`); }
  const has = x.v.boxLink.boxes.closings(home).reduce((s, e) => s + (e.many ?? 1), 0); say(`the contact closed ${closings()} times, and the server has ${has}`); assert.equal(has, closings()); same(await watch('boxes'), []);

  // ---------- the alerts that a good gate never gives: by the one status that ../../README.md says how to send, as it stands there ----------
  const [line] = /^mosquitto_pub [^`]*'$/m.exec(fs.readFileSync(at('README.md'), 'utf8')), its = { '<broker>': 'localhost', 8883: tls, '<home id>': home, '<password>': again.server.pass }, kinds = (l) => l.map((x) => / hub \w+: (\w+), "/.exec(x)[1]).sort();
  r = await run('sh', ['-c', line.replace(/<.*?>|8883/g, (w) => its[w])], { env: { ...process.env, SSL_CERT_FILE: path.join(dir, 'ca.pem') } }); assert.equal(r.code, 0, r.out); await sleep(1000);
  same(kinds(await watch('boxes')), ['battery', 'firmware', 'heat', 'program', 'settings']); assert.equal(await button('its button, so its battery is known again', 4000), 1); // and a status comes soon after it
  same(x.v.boxLink.boxes.alerts().map((a) => [a.kind, a.ended !== null]), [['battery', true], ['firmware', true], ['firmware', true], ['heat', true], ['program', true], ['settings', true]]);
  for (const kind of ['battery', 'firmware', 'heat', 'program', 'settings']) { r = await cli('boxes', 'seen', home, kind); assert.equal(r.code, 0, r.out); } same(await watch('boxes'), []);

  // ---------- its Home is deleted ----------
  r = await cli('homes', 'delete', home); assert.equal(r.code, 0, r.out); await rest(); same(await tap('its Home is deleted'), [403, 'not a member', 0]); await sleep(2000);
  const { online, faults, uncaught } = await play({ do: 'look' }); same([online, faults, uncaught], [false, [], []]); assert.equal(await button('its own button still opens it, as a remote would', 1500), 1);
  same(x.logged.filter((l) => !/boxes|a box's tap|ECONNREFUSED/.test(l)), [], 'nothing else in the server\'s log');
});
