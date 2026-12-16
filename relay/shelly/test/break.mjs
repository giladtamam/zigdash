// node tool/shelly_sketch/break.mjs : breaks the programs on purpose, one fault at a time, in a copy outside the repo.
// Each fault must be noticed by run.mjs or fuzz.mjs; one that isn't means the checks don't check that rule.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const faults = [
  ['a counter starting over forgets the closings', 'core.js', 'for (let i = 0; i < closes.length; i++) closes[i].t += t - seen;', 'closes = [];'],
  ['a counter starting over keeps the pass', 'core.js', '    last = null;\n    for (let i', '    for (let i'],
  ['a counter starting over spoils the length of a closing', 'core.js', '    since += t - seen; ', '    '],
  ['a counter starting over spoils a press that is under way', 'core.js', '    if (mine) { mine.t += t - seen; mine.at += t - seen; }\n', ''],
  ['a status does not look at the running time', 'closings.js', '  time();                              // so', '  // so'],
  ['a start is not a closing', 'core.js', "let closes = [{ t: seen, by: 'start' }];", 'let closes = [];'],
  ['no 5 s on the pass', 'core.js', 't - p.at <= 5000', 'true'],
  ['a pass works again and again', 'core.js', '    last = null;                       // its own press', '    // its own press'],
  ['wrong settings keep the pass', 'core.js', '  if (!ok) last = null;', '  '],
  ['60 s becomes 3 s', 'core.js', 'STEP ? 60000 : 3000', '3000'],
  ['the sensor is not asked', 'core.js', "if (!why && STEP && sensor() !== 'closed')", 'if (false)'],
  ['no 20 an hour', 'core.js', "if (own >= 20) return 'limit';", ''],
  ['a number that isn\'t one of ours is taken', 'core.js', " && n === plain(n, 22)", ''],
  ['the OFF is not put off', 'core.js', '  if (offTimer !== null) Timer.clear(offTimer);\n', ''],
  ['a switched-off button is forgotten at a restart', 'core.js', "let buttonOff = Script.storage.getItem('off') === '1'", 'let buttonOff = false'],
  ['an answer that says nothing of the button switches it on', 'core.js', 'if (m.button !== buttonOff) return;', 'if (m.button === undefined) m.button = true; if (m.button !== buttonOff) return;'],
  ['a press while something else holds it closed', 'core.js', "if (!why && contactOn()) why = 'switch';", ''],
  ['a press that closed nothing claims the next closing', 'core.js', '  if (code) missed(); ', '  '],
  ['a press claims a closing that comes later', 'core.js', '  mine = null;\n  if (m && m.n)', '  if (m && m.n)'],
  ['a press that closed nothing is confirmed', 'core.js', "up('done', { n: m.n, why: 'switch' })", "up('done', { n: m.n, ok: true })"],
  ['a press that the Shelly did not tell of is counted too short', 'closings.js', 'since = m ? m.t : t;', 'since = t;'],
  ['a press is never confirmed', 'closings.js', " up('done', { n: m.n, ok: true });", ''],
  ['a closing of our own that the Shelly did not tell of is missed', 'core.js', '  look();\n  missed();', '  missed();'],
  ['an end that the Shelly did not tell of is seen late', 'core.js', '  look();\n  after(1500, off);', '  after(1500, off);'],
  ['a contact that flaps fills the memory', 'core.js', "if (l && l.by === 'other') l.t = t; else ", ''],
  ['old numbers are taken', 'packet.js', 'if (n <= heard.n) return false;', ''],
  ['the same id is never a new press', 'packet.js', 'id === heard.id && n - heard.at < 256', 'id === heard.id'],
  ['a status wipes the press id', 'packet.js', ': { n: n, at: heard.at, id: heard.id }', ': { n: n, at: n, id: id }'],
  ['a press that could not be stored counts', 'packet.js', "return Script.storage.getItem('heard') === s;", 'return true;'],
  ['a closing is not stored', 'closings.js', "try { Script.storage.setItem('closings', s); } catch (e) { }", ''],
  ['a store that can\'t be written stops the program', 'closings.js', "try { Script.storage.setItem('closings', s); } catch (e) { }", "Script.storage.setItem('closings', s);"],
  ['a store that can\'t be written is not told', 'closings.js', "stored = Script.storage.getItem('closings') === s;", ''],
  ['every closing has the same name', 'closings.js', "return kept.starts + '-' + seen + '-' + Math.floor(Math.random() * 1000000000);", "return 'x';"],
  ['in a sum, one that nobody asked for counts as right', 'closings.js', "c.by === 'other' || c.ms === null", 'c.ms === null'],
  ['in a sum, one that lasted too long counts as right', 'closings.js', ' || c.ms > 2500', ''],
  ['in a sum, one whose end was not seen counts as right', 'closings.js', 'c.ms === null || ', ''],
  ['a sum forgets how many there were', 'closings.js', 'many: many(a) + many(b)', 'many: 1'],
  ['the list grows without end', 'closings.js', 'if (kept.list.length >= 8)', 'if (false)'],
  ['a strange name of the source stops the list', 'closings.js', 'c.from = plain(s.delta.source, 20);', "c.from = ('' + s.delta.source).slice(0, 20);"],
  ['a closing by something else does not start the waits', 'closings.js', ' byOther(t);', ''],
  ['the same status told twice is a second closing', 'closings.js', ' || s.delta.output === isClosed', ''],
  ['start-up code before the functions it calls', 'closings.js', 'function keepClosings()', 'look();\nfunction keepClosings()'],
  ['one that went on when the program stopped is left open', 'closings.js', 'ended(null);                           // one', '// one'],
  ['closed already at the start is not noted', 'closings.js', 'look();                                // closed already', '// closed already'],
  ['a new store is not told', 'closings.js', 'if (isNew) add(', 'if (false) add('],
  ['a stuck contact is not told to open', 'closings.js', '  if (isClosed && time() - since > 2500) off();', '  //'],
  ['the Shelly\'s own count is not looked at', 'closings.js', '  compare();\n}\nfunction closings', '}\nfunction closings'],
  ['the Shelly\'s own count is not looked at when the program starts', 'closings.js', 'compare();                             // Shelly', '// Shelly'],
  ['one found closed at the start hides another one', 'closings.js', 'kept.own = known; ', ''],
  ['a count of its own that went back is told as closings', 'closings.js', 'was !== null && now > was', 'was !== null'],
  ['a count of its own that went back is forgotten at the next start', 'closings.js', '  if (was !== null && now > was) add(', '  if (was !== null && now < was) return;\n  if (was !== null) add('],
  ['the two counts are compared while the contact moves', 'closings.js', ' || time() - moved < 3000', ''],
  ['a closing is sent again after it was written down', 'closings.js', 'if (got.indexOf(kept.list[i].id) < 0) left.push', 'left.push'],
  ['the server writes a closing off before it ended', 'fake.mjs', 'got: list.filter((c) => s.rows.has(c.id) && (c.many !== undefined || c.ms !== undefined))', 'got: list'],
  ['the server names one that it did not write down', 'fake.mjs', 's.rows.has(c.id) && ', ''],
  ['the server takes any number of new entries', 'fake.mjs', 'if (!had && full()) continue;', ''],
  ['the server takes one that went into a sum for one not right', 'fake.mjs', 'if (!list.some((c) => c.many > 1)) open(r, 1);', 'open(r, 1);'],
  ['the server does not tell of one that went with the power', 'fake.mjs', 'if (!list.some((c) => c.many > 1)) open(r, 1);', ''],
  ['the server takes what isn\'t an entry', 'fake.mjs', 'shape(c) && ', ''],
  ['the server does not tell of a contact that is closed right now', 'fake.mjs', '    if (closed > 2500 && list.length) open(list.at(-1), 1);', '    //'],
  ['the server does not notice a press it never sent', 'fake.mjs', " || (c.by === 'app' && knows !== null && !knows.includes(c.id))", ''],
  ['the guard forgets its tries', 'guard.js', "try { Script.storage.setItem('tries', s); } catch (e) { }", ''],
  ['a store that can\'t be written stops the guard', 'guard.js', "try { Script.storage.setItem('tries', s); } catch (e) { }", "Script.storage.setItem('tries', s);"],
  ['the guard does not notice that it can\'t store', 'guard.js', "lasts = Script.storage.getItem('tries') === s;", ''],
  ['the guard writes nothing new at its start', 'guard.js', 'tries.ups++;', ''],
  ['the guard starts it right after its note, and a crash takes the note with it', 'guard.js', 'Timer.set(5000, false, startOther);', 'startOther();'],
  ['the guard starts a crashing program at once, again and again', 'guard.js', '  if ((crashed || tries.starts) && t < 600000) return;', ''],
  ['the guard does not ask whether it crashed the Shelly', 'guard.js', 'crashed || ', ''],
  ['the guard restarts the Shelly just before a start that is due', 'guard.js', '  if (!runs && ((tries.starts < 3 && lasts) || t - triedAt >= 3600000)) return;', ''],
  ['a program started again does not get its five minutes', 'guard.js', '  heardAt = t;                         // it gets its five minutes\n', ''],
  ['the guard does not switch a crashed program on', 'guard.js', 'config: { enable: true }', 'config: { enable: false }'],
];
const here = path.dirname(fileURLToPath(import.meta.url));
for (const [name, file, from] of faults) if (fs.readFileSync(path.join(here, file), 'utf8').split(from).length !== 2) throw new Error(`can't break it: ${name}`);
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-sketch-'));
const fails = (dir, ...args) => spawnSync(process.execPath, args, { cwd: dir }).status !== 0;
let missed = 0;
try {
  faults.forEach(([name, file, from, to], i) => {
    const dir = path.join(root, String(i)), f = path.join(dir, file);
    fs.cpSync(here, dir, { recursive: true });
    fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace(from, () => to));
    const by = [fails(dir, 'run.mjs') && 'the cases', fails(dir, 'fuzz.mjs', '1', '150') && 'the random days'].filter(Boolean);
    if (!by.length) missed++;
    console.log(by.length ? `noticed by ${by.join(' and ')}:` : 'NOT NOTICED:', name);
  });
} finally { fs.rmSync(root, { recursive: true, force: true }); }
console.log(`${faults.length} faults, ${missed} not noticed`);
process.exit(missed ? 1 : 0);
