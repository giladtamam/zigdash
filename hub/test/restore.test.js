// node --test hub/test/restore.test.js
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const zlib = require('zlib');
const Restore = require('../zigdash-restore.js');

/** A zip of {name: string|Buffer}, deflated when [deflate]. */
function zip(entries, deflate = true) {
  const locals = [];
  const centrals = [];
  let offset = 0;
  for (const [name, content] of Array.isArray(entries) ? entries : Object.entries(entries)) {
    const data = Buffer.from(content);
    const body = deflate ? zlib.deflateRawSync(data) : data;
    const n = Buffer.from(name);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(deflate ? 8 : 0, 8);
    local.writeUInt32LE(body.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(n.length, 26);
    const central = Buffer.alloc(46);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(deflate ? 8 : 0, 10);
    central.writeUInt32LE(body.length, 20);
    central.writeUInt32LE(data.length, 24);
    central.writeUInt16LE(n.length, 28);
    central.writeUInt32LE(offset, 42);
    locals.push(local, n, body);
    centrals.push(central, n);
    offset += 30 + n.length + body.length;
  }
  const cd = Buffer.concat(centrals);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(Object.keys(entries).length, 8);
  end.writeUInt16LE(Object.keys(entries).length, 10);
  end.writeUInt32LE(cd.length, 12);
  end.writeUInt32LE(offset, 16);
  return Buffer.concat([...locals, cd, end]);
}

test('reads stored and deflated zips', () => {
  for (const deflate of [true, false]) {
    const files = Restore.unzip(zip({ 'configuration.yaml': 'a: 1\n', 'sub/x.json': '{}' }, deflate));
    assert.deepStrictEqual(files.map((f) => [f.name, f.data.toString()]), [
      ['configuration.yaml', 'a: 1\n'],
      ['sub/x.json', '{}'],
    ]);
  }
  assert.throws(() => Restore.unzip(Buffer.from('not a zip at all, really not')));
});

test('writes only into the data folder, never logs or itself', () => {
  for (const ok of ['configuration.yaml', 'database.db', 'extension/zigdash-engine.js']) assert.ok(Restore.writable(ok), ok);
  for (const no of ['../etc/passwd', '/abs', 'a/../b', 'log/2026/x.txt', 'z.log', 'extension/zigdash-restore.js',
    'zigdash-restore-previous/x', 'a\\b', '']) assert.ok(!Restore.writable(no), no);
});

test('never brings back the Engine\'s secret files, wherever they are in the zip', () => {
  const secret = ['zigdash-remote.json', 'zigdash-people.json', 'zigdash-people-key.json', 'zigdash-gates.json'];
  for (const name of secret) {
    assert.ok(!Restore.writable(name), name);
    assert.ok(!Restore.writable(`sub/${name}`), `sub/${name}`);
    assert.ok(!Restore.writable(`a/b/${name}`), `a/b/${name}`);
  }
  for (const ok of ['zigdash-chat.json', 'zigdash-people-key.json/x', 'zigdash-gates.jsonx', 'my-zigdash-remote.json',
    'state.json']) {
    assert.ok(Restore.writable(ok), ok);
  }
});

test('nor copies of them', () => {
  for (const no of ['zigdash-people.json.bak', 'zigdash-gates.json.bad-1796000000000', 'zigdash-people.json.tmp',
    'zigdash-people-key.json.tmp', 'sub/zigdash-remote.json.old']) {
    assert.ok(!Restore.writable(no), no);
  }
});

test('nor them under another spelling of the name', () => {
  for (const no of ['ZigDash-Remote.JSON', 'zigdash-remote.json.', 'zigdash-remote.json. .', 'zigdash-people.json ',
    'zigdash-people-key.json:$DATA', 'zigdash-gates.json::$DATA', 'sub/ZIGDASH-GATES.JSON.TMP:x']) {
    assert.ok(!Restore.writable(no), no);
  }
});

test('moves the frame counter past the margin, leaves other files alone', () => {
  const out = JSON.parse(Restore.bumpCounter(Buffer.from(JSON.stringify({ network_key: { key: 'k', frame_counter: 5 } }))));
  assert.strictEqual(out.network_key.frame_counter, 5 + Restore.COUNTER_MARGIN);
  assert.strictEqual(Restore.bumpCounter(Buffer.from('nope')).toString(), 'nope');
});

function harness() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zd-restore-'));
  fs.mkdirSync(path.join(dir, 'extension'));
  fs.writeFileSync(path.join(dir, 'configuration.yaml'), 'pan_id: GENERATE\n');
  fs.writeFileSync(path.join(dir, 'database.db'), 'new network\n');
  fs.writeFileSync(path.join(dir, 'extension', 'zigdash-restore.js'), '// me');
  const published = [];
  let handler;
  const ext = new Restore(
    {}, { subscribe: () => {}, unsubscribe: async () => {}, publish: (t, p, o) => published.push([`${o.baseTopic}/${t}`, JSON.parse(p)]) },
    {}, () => {}, { onMQTTMessage: (_, fn) => { handler = fn; }, removeListeners: () => {} },
    () => {}, () => {}, () => {}, {}, { info() {}, warning() {}, error() {} });
  ext.dataDir = dir;
  ext.selfPath = path.join(dir, 'extension', 'zigdash-restore.js');
  let exited = 0;
  ext.exit = () => { exited++; };
  ext.start();
  return { dir, ext, published, send: (msg) => handler({ topic: 'zigdash/backup/restore', message: JSON.stringify(msg) }), exited: () => exited };
}

test('a restore writes the backup, keeps the old files, removes itself and stops', async () => {
  const h = harness();
  const backup = zip({
    'configuration.yaml': 'pan_id: 0x2ef6\n',
    'database.db': 'old network\n',
    'coordinator_backup.json': JSON.stringify({ network_key: { key: 'k', frame_counter: 10 } }),
    'log/x.log': 'nope',
  });
  h.send({ tx: 't1', zip: backup.toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: 0x2ef6\n');
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'database.db'), 'utf8'), 'old network\n');
  const coord = JSON.parse(fs.readFileSync(path.join(h.dir, 'coordinator_backup.json'), 'utf8'));
  assert.strictEqual(coord.network_key.frame_counter, 10 + Restore.COUNTER_MARGIN);
  assert.ok(!fs.existsSync(path.join(h.dir, 'log')));
  const [kept] = fs.readdirSync(path.join(h.dir, 'zigdash-restore-previous'));
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'zigdash-restore-previous', kept, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  assert.ok(!fs.existsSync(path.join(h.dir, 'extension', 'zigdash-restore.js')));
  assert.deepStrictEqual(h.published, [['zigdash/backup/restore/result', { tx: 't1', status: 'writing', files: 3 }]]);
  assert.strictEqual(h.exited(), 0);
  await new Promise((r) => setTimeout(r, 1700));
  assert.strictEqual(h.exited(), 1);
});

test('a restore leaves the hub\'s own secret files as they are and writes the rest', async () => {
  const h = harness();
  fs.writeFileSync(path.join(h.dir, 'zigdash-people-key.json'), 'this hub\'s key');
  const backup = zip({
    'configuration.yaml': 'pan_id: 0x2ef6\n',
    'state.json': '{"a":1}',
    'zigdash-remote.json': 'old login',
    'zigdash-people.json': 'old people',
    'zigdash-people-key.json': 'old key',
    'zigdash-gates.json': 'old gates',
    'extension/zigdash-people-key.json': 'old key',
  });
  h.send({ tx: 't3', zip: backup.toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'state.json'), 'utf8'), '{"a":1}');
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'zigdash-people-key.json'), 'utf8'), 'this hub\'s key');
  for (const gone of ['zigdash-remote.json', 'zigdash-people.json', 'zigdash-gates.json', 'extension/zigdash-people-key.json']) {
    assert.ok(!fs.existsSync(path.join(h.dir, gone)), gone);
  }
  assert.deepStrictEqual(h.published, [['zigdash/backup/restore/result', { tx: 't3', status: 'writing', files: 2 }]]);
  await new Promise((r) => setTimeout(r, 1700));
});

test('a zip without a configuration is refused and nothing changes', () => {
  const h = harness();
  h.send({ tx: 't2', zip: zip({ 'database.db': 'x' }).toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  assert.strictEqual(h.published[0][1].status, 'error');
  assert.ok(fs.existsSync(path.join(h.dir, 'extension', 'zigdash-restore.js')));
});

test('only the last two restores keep copies of the files they replaced', async () => {
  const h = harness();
  const previous = path.join(h.dir, 'zigdash-restore-previous');
  for (const old of ['2026-01-01T00-00-00-000Z', '2026-02-01T00-00-00-000Z', '2026-03-01T00-00-00-000Z']) {
    fs.mkdirSync(path.join(previous, old), { recursive: true });
    fs.writeFileSync(path.join(previous, old, 'configuration.yaml'), old);
  }
  h.send({ tx: 't1', zip: zip({ 'configuration.yaml': 'pan_id: 0x2ef6\n' }).toString('base64') });
  const left = fs.readdirSync(previous).sort();
  assert.strictEqual(left.length, 2);
  assert.strictEqual(left[0], '2026-03-01T00-00-00-000Z');
  assert.ok(left[1] > '2026-11-01', 'the copy from this restore stays');
  await new Promise((r) => setTimeout(r, 1700));
});

test('a write that fails half way puts every file back and answers', async () => {
  const h = harness();
  h.ext.fs = { ...fs, renameSync: (from, to) => {
    if (to.endsWith('database.db')) throw new Error('disk full');
    return fs.renameSync(from, to);
  } };
  h.send({ tx: 't3', zip: zip({
    'configuration.yaml': 'pan_id: 0x2ef6\n',
    'state.json': '{}',
    'database.db': 'old network\n',
  }).toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'database.db'), 'utf8'), 'new network\n');
  assert.ok(!fs.existsSync(path.join(h.dir, 'state.json')));
  assert.ok(!fs.existsSync(path.join(h.dir, 'database.db.zigdash-restore')));
  assert.deepStrictEqual(h.published, [['zigdash/backup/restore/result', { tx: 't3', status: 'error', error: 'disk full' }]]);
  assert.ok(fs.existsSync(path.join(h.dir, 'extension', 'zigdash-restore.js')));
  assert.strictEqual(h.ext.busy, false);
  await new Promise((r) => setTimeout(r, 1700));
  assert.strictEqual(h.exited(), 0);
});

test('a failed restore keeps the older copies and leaves no copy of its own', async () => {
  const h = harness();
  const previous = path.join(h.dir, 'zigdash-restore-previous');
  for (const old of ['2026-01-01T00-00-00-000Z', '2026-02-01T00-00-00-000Z']) {
    fs.mkdirSync(path.join(previous, old), { recursive: true });
  }
  h.ext.fs = { ...fs, renameSync: (from, to) => {
    if (to.endsWith('database.db')) throw Object.assign(new Error('no space'), { code: 'ENOSPC' });
    return fs.renameSync(from, to);
  } };
  h.send({ tx: 't4', zip: zip({ 'configuration.yaml': 'x\n', 'database.db': 'y\n' }).toString('base64') });
  assert.deepStrictEqual(fs.readdirSync(previous).sort(), ['2026-01-01T00-00-00-000Z', '2026-02-01T00-00-00-000Z']);
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  await new Promise((r) => setTimeout(r, 1700));
});

test('copying the current files fails: nothing changes and it answers', async () => {
  const h = harness();
  h.ext.fs = { ...fs, copyFileSync: () => { throw Object.assign(new Error('no space'), { code: 'ENOSPC' }); } };
  h.send({ tx: 't5', zip: zip({ 'configuration.yaml': 'x\n' }).toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  assert.strictEqual(h.published[0][1].status, 'error');
  assert.ok(!fs.existsSync(path.join(h.dir, 'zigdash-restore-previous')) ||
    fs.readdirSync(path.join(h.dir, 'zigdash-restore-previous')).length === 0);
  assert.strictEqual(h.ext.busy, false);
  await new Promise((r) => setTimeout(r, 1700));
  assert.strictEqual(h.exited(), 0);
});

test('a file listed twice is put back as it was, not deleted', async () => {
  const h = harness();
  h.ext.fs = { ...fs, renameSync: (from, to) => {
    if (to.endsWith('state.json')) throw new Error('read-only');
    return fs.renameSync(from, to);
  } };
  h.send({ tx: 't6', zip: zip([
    ['configuration.yaml', 'a\n'], ['configuration.yaml', 'b\n'], ['state.json', '{}'],
  ]).toString('base64') });
  assert.strictEqual(fs.readFileSync(path.join(h.dir, 'configuration.yaml'), 'utf8'), 'pan_id: GENERATE\n');
  await new Promise((r) => setTimeout(r, 1700));
});

test('start waits for its subscription and survives a refused one', async () => {
  let errors = 0;
  const ext = new Restore(
    {}, { subscribe: async () => { throw new Error('nope'); }, unsubscribe: async () => {} },
    {}, () => {}, { onMQTTMessage: () => {}, removeListeners: () => {} },
    () => {}, () => {}, () => {}, {}, { info() {}, warning() {}, error() { errors++; } });
  await ext.start();
  assert.strictEqual(errors, 1);
});
