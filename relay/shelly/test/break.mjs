// node relay/shelly/test/break.mjs [part.js … | box.mjs] : breaks the Shelly's programs and the server's part on purpose, everywhere,
// one small fault at a time (mutants.mjs). Each fault must be noticed by the cases or by the random days: one that isn't means that
// nothing checks that piece of code, or that it isn't needed. Those that change nothing that matters are in same.json, with the reason.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { mutants } from './mutants.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), src = path.join(here, '../src'), verifier = path.join(here, '../../verifier');
const SAME = JSON.parse(fs.readFileSync(path.join(here, 'same.json'), 'utf8')); // {part: {fault: reason}}
const CHECKS = { // in this order, up to the first one that notices
  programs: [['the cases', 'run.mjs'], ['the other cases', 'more.mjs'], ['the random days', 'fuzz.mjs', '1', '80']],
  server: [['the cases', path.join(verifier, 'test/box.test.mjs')], ['the whole way', 'chain.mjs', '1', '30'], ['the random days', 'fuzz.mjs', '1', '80']],
};
const only = process.argv.slice(2), files = [...fs.readdirSync(src).map((f) => [f, path.join(src, f), 'programs']), ['box.mjs', path.join(verifier, 'box.mjs'), 'server']].filter(([f]) => !only.length || only.includes(f));
const faults = files.flatMap(([file, at, kind]) => { const n = {}; return mutants(fs.readFileSync(at, 'utf8')).map((m) => { const k = n[m.what] = (n[m.what] ?? 0) + 1; return { file, kind, line: m.line, what: k > 1 ? `${m.what} (${k})` : m.what, text: m.text }; }); });
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-break-'));
const fails = (kind, broken, ...args) => new Promise((done) => {
  const p = spawn(process.execPath, [...(kind === 'server' ? ['--import', './broken.mjs'] : []), ...args], { cwd: here, stdio: 'ignore', env: { ...process.env, BROKEN: broken } }), t = setTimeout(() => p.kill('SIGKILL'), 120000);
  p.on('close', (code) => { clearTimeout(t); done(code !== 0); });
});
// First as it is: a check that fails without a fault would seem to notice each one.
for (const [file, at, kind] of new Map(files.map((f) => [f[2], f])).values()) {
  const whole = path.join(root, `${kind}.json`);
  fs.writeFileSync(whole, JSON.stringify({ file, text: fs.readFileSync(at, 'utf8') }));
  for (const [name, ...args] of CHECKS[kind]) if (await fails(kind, whole, ...args)) { console.log(`with no fault in it this fails already: ${name} (${path.basename(args[0])})`); fs.rmSync(root, { recursive: true, force: true }); process.exit(1); }
}
const missed = [], by = {};
let next = 0;
const work = async () => {
  for (let i = next++; i < faults.length; i = next++) {
    const { file, kind, line, what, text } = faults[i], broken = path.join(root, `${i}.json`);
    fs.writeFileSync(broken, JSON.stringify({ file, text }));
    let found = null;
    for (const [name, ...args] of CHECKS[kind]) if (await fails(kind, broken, ...args)) { found = name; break; }
    if (found) by[found] = (by[found] ?? 0) + 1; else missed.push({ file, line, what, why: SAME[file]?.[what] });
    fs.rmSync(broken);
  }
};
try { await Promise.all(Array.from({ length: Math.max(2, os.availableParallelism() - 1) }, work)); } finally { fs.rmSync(root, { recursive: true, force: true }); }
const open = missed.filter((m) => !m.why).sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line);
for (const m of open) console.log(`NOT NOTICED ${m.file}:${m.line} ${m.what}`);
const stale = files.flatMap(([f]) => Object.keys(SAME[f] ?? {}).filter((what) => !missed.some((m) => m.file === f && m.what === what)).map((what) => `${f}: ${what}`));
for (const s of stale) console.log(`listed in same.json, but it is noticed or isn't there any more: ${s}`);
console.log(`${faults.length} faults: ${Object.entries(by).map(([k, v]) => `${v} noticed by ${k}`).join(', ')}; ${missed.length - open.length} change nothing (same.json), ${open.length} not noticed`);
process.exit(open.length || stale.length ? 1 : 0);
