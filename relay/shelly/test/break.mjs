// node relay/shelly/test/break.mjs [part.js …] : breaks the Shelly's programs on purpose, everywhere, one small fault at a time
// (mutants.mjs), and builds them. Each fault must be noticed by the cases or by the random days: one that isn't means that nothing
// checks that piece of code, or that it isn't needed. Those that change nothing that matters are listed in SAME, with the reason.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { mutants } from './mutants.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), src = path.join(here, '../src');
const SAME = JSON.parse(fs.readFileSync(path.join(here, 'same.json'), 'utf8')); // {part: {fault: reason}}
const only = process.argv.slice(2), parts = fs.readdirSync(src).filter((f) => !only.length || only.includes(f));
const faults = parts.flatMap((file) => { const text = fs.readFileSync(path.join(src, file), 'utf8'), n = {}; return mutants(text).map((m) => { const what = m.what, k = n[what] = (n[what] ?? 0) + 1; return { file, line: m.line, what: k > 1 ? `${what} (${k})` : what, text: m.text }; }); });
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-break-'));
const fails = (broken, ...args) => new Promise((done) => {
  const p = spawn(process.execPath, args, { cwd: here, stdio: 'ignore', env: { ...process.env, BROKEN: broken } }), t = setTimeout(() => p.kill('SIGKILL'), 120000);
  p.on('close', (code) => { clearTimeout(t); done(code !== 0); });
});
const missed = [], by = { 'run.mjs': 0, 'more.mjs': 0, 'fuzz.mjs': 0 };
let next = 0;
const work = async () => {
  for (let i = next++; i < faults.length; i = next++) {
    const { file, line, what, text } = faults[i], broken = path.join(root, `${i}.json`);
    fs.writeFileSync(broken, JSON.stringify({ file, text }));
    const found = (await fails(broken, 'run.mjs') && 'run.mjs') || (await fails(broken, 'more.mjs') && 'more.mjs') || (await fails(broken, 'fuzz.mjs', '1', '80') && 'fuzz.mjs');
    if (found) by[found]++; else missed.push({ file, line, what, why: SAME[file]?.[what] });
    fs.rmSync(broken);
  }
};
try { await Promise.all(Array.from({ length: Math.max(2, os.availableParallelism() - 1) }, work)); } finally { fs.rmSync(root, { recursive: true, force: true }); }
const open = missed.filter((m) => !m.why).sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line);
for (const m of open) console.log(`NOT NOTICED ${m.file}:${m.line} ${m.what}`);
const stale = parts.flatMap((f) => Object.keys(SAME[f] ?? {}).filter((what) => !missed.some((m) => m.file === f && m.what === what)).map((what) => `${f}: ${what}`));
for (const s of stale) console.log(`listed in same.json, but it is noticed or isn't there any more: ${s}`);
console.log(`${faults.length} faults: ${by['run.mjs']} noticed by the cases, ${by['more.mjs']} by the other cases, ${by['fuzz.mjs']} by the random days; ${missed.length - open.length} change nothing (same.json), ${open.length} not noticed`);
process.exit(open.length || stale.length ? 1 : 0);
