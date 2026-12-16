// Builds a box's two programs from src/ and the box's own file:
//   node relay/shelly/build.mjs <box.json> <folder>     writes press.js and guard.js there
// What it writes holds the button's key, so never into a git checkout. The box's file:
//   { "id": "16 hex characters", "step": false, "sensor": null, "locked": true, "button": null, "ca": "ca.pem", "press": 1, "guard": 2 }
// step: one contact opens, stops and closes. sensor: null, "wired", or { "addr": "aa:bb:cc:dd:ee:ff", "key": "32 hex" }.
// locked: whether the Shelly's input is locked (switch in_locked); without a wired sensor always. button: null or { addr, key }.
// ca: the list our server's certificate is checked with, the Shelly's own (ca.pem) or one we put there (user_ca.pem).
// press, guard: the numbers the Shelly gave the two programs.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const VERSION = 1; // of the programs, told in each status. Raise it with each change that goes onto a Shelly.
const PARTS = { // a box without a button has no code for one
  press: (b) => ['shared.js', 'base.js', 'core.js', 'closings.js', 'sensor.js', b.radio && 'packet.js', b.button && 'button.js', b.door && 'door.js', 'settings.js', 'lookafter.js', 'main.js'].filter(Boolean),
  guard: () => ['shared.js', 'lookafter.js', 'guard.js'],
};
/** Names that are called by hand on the Shelly (Script.Eval), and so keep theirs. */
const KEEP = ['setUpButton', 'onButton', 'kept', 'heard'];
const SRC = fileURLToPath(new URL('./src/', import.meta.url));

/** The box's file, checked and with nothing left out. */
export function readBox(b) {
  const no = (why) => { throw new Error(`the box's file: ${why}`); };
  const radio = (d, what) => {
    if (!d || typeof d !== 'object' || !/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(d.addr ?? '') || !/^[0-9a-f]{32}$/i.test(d.key ?? '')) no(`${what} needs addr (aa:bb:cc:dd:ee:ff) and key (32 hex characters)`);
    return { addr: d.addr.toLowerCase(), key: d.key.toLowerCase() };
  };
  const { id, step, sensor = null, button = null, ca = 'ca.pem', press = 1, guard = 2 } = b ?? {};
  if (!/^[0-9a-f]{16}$/.test(id ?? '')) no('id is 16 hex characters');
  if (typeof step !== 'boolean') no('step is true or false');
  const locked = b.locked ?? sensor !== 'wired';
  if (typeof locked !== 'boolean' || (!locked && sensor !== 'wired')) no('locked is false only with a wired sensor');
  if (!['ca.pem', 'user_ca.pem'].includes(ca)) no('ca is ca.pem or user_ca.pem');
  if (![press, guard].every((n) => Number.isInteger(n) && n > 0) || press === guard) no('press and guard are the numbers of the two programs');
  const door = sensor !== null && sensor !== 'wired';
  return { id, step, sensor: door ? radio(sensor, 'sensor') : sensor, door, locked, button: button && radio(button, 'button'), radio: door || !!button, ca, press, guard };
}

/** Whether [to] is in a git checkout: secrets don't belong there. */
export function inCheckout(to) {
  for (let d = to; d !== path.dirname(d); d = path.dirname(d)) if (fs.existsSync(path.join(d, '.git'))) return true;
  return false;
}

/** The text in pieces: words and numbers, strings, signs, line ends. Comments are left out. */
function pieces(text) {
  const out = [];
  for (let i = 0; i < text.length;) {
    const c = text[i];
    if (text.startsWith('//', i)) { i = text.indexOf('\n', i); if (i < 0) break; continue; }
    if (text.startsWith('/*', i)) throw new Error('only // comments');
    let j = i + 1;
    if (c === "'") { while (text[j] !== "'") { if (text[j] === '\n' || text[j] === undefined) throw new Error(`a string that doesn't end: ${text.slice(i, i + 40)}`); j += text[j] === '\\' ? 2 : 1; } j++; }
    else if (/\w/.test(c)) while (/\w/.test(text[j] ?? '')) j++;
    out.push(text.slice(i, j)); i = j;
  }
  return out;
}

/** Without comments and spaces it can do without, each top-level statement on a line of its own: a script has about 25 KB, and
 * the Shelly keeps a function's text in there (measured by its own examples, http-integrations/wienergy). */
export function strip(text) {
  let out = '', deep = 0, gap = false;
  for (const p of pieces(text)) {
    if (p === '\n' && !deep) { out = out.trimEnd(); if (out && !out.endsWith('\n')) out += '\n'; gap = false; continue; }
    if (/^\s$/.test(p)) { gap = true; continue; }
    const before = out.at(-1) ?? '';
    if (gap && ((/\w/.test(before) && /\w/.test(p[0])) || (before === p && /[+-]/.test(p)))) out += ' ';
    if (p === '}' && before === ';') out = out.slice(0, -1); // the last one before a } isn't needed
    out += p; gap = false;
    if ('{[('.includes(p)) deep++; else if ('}])'.includes(p)) deep--;
  }
  if (deep) throw new Error('a bracket that is left open');
  return out.trimEnd() + '\n';
}

/** Short names: each long one costs memory wherever it stands. First inside each function (no function stands in another one, so
 * its names are its own), then the program's own functions and variables. Returns what does the second to a piece of code: to the
 * program, and to what the tests and Script.Eval run inside it. */
export function shorten(code) {
  const own = [...code.matchAll(/^function (\w+)/gm)].map((m) => m[1]);
  for (const line of code.split('\n')) if (/^(let|const) /.test(line)) own.push(...names(pieces(line), 0));
  // _a, _b … $a, $b …: nothing else here begins like that, and they can't be a pin's name, which Espruino knows (A0, D1).
  const letters = [...'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'], short = new Map();
  const free = ['_', '$'].flatMap((a) => letters.map((b) => a + b));
  for (const name of own) if (!KEEP.includes(name) && name.length > 2 && !short.has(name)) short.set(name, free.shift() ?? name);
  return (text) => rename(pieces(text), short);
}
const isName = (p) => /^[A-Za-z_$]/.test(p ?? '');
/** A name that stands alone: not x.name, and not the name in {name: x}. */
function alone(all, i) {
  const near = (by) => { let j = i + by; while (/^\s$/.test(all[j] ?? '')) j += by; return all[j] ?? ''; };
  return isName(all[i]) && near(-1) !== '.' && !(near(1) === ':' && /^[{,]$/.test(near(-1)));
}
const rename = (all, to) => all.map((p, i) => (to.has(p) && alone(all, i) ? to.get(p) : p)).join('');
/** The names that each let or const from piece [i] on gives. */
function names(all, i) {
  const out = [];
  for (; i < all.length; i++) {
    if (all[i] !== 'let' && all[i] !== 'const') continue;
    for (let deep = 0, next = true, j = i + 1; j < all.length; j++) {
      if (next && isName(all[j])) { out.push(all[j]); next = false; }
      if ('{[('.includes(all[j])) deep++; else if ('}])'.includes(all[j])) deep--;
      if (deep < 0 || (!deep && (all[j] === ';' || all[j] === 'in'))) break;
      if (!deep && all[j] === ',') next = true;
    }
  }
  return out;
}
/** Each function's own names, one letter each. */
export function shortInside(code) {
  return code.split('\n').map((line) => {
    if (!line.startsWith('function ')) return line;
    const all = pieces(line), open = all.indexOf('('), own = new Set();
    for (let i = open + 1; all[i] !== ')'; i++) if (isName(all[i])) own.add(all[i]);
    for (const n of names(all, open)) own.add(n);
    const others = new Set(all.filter((p, i) => alone(all, i) && (!own.has(p) || p.length === 1)));
    const free = [...'abcdefghijklmnopqrstuvwxyz'].filter((c) => !others.has(c)), to = new Map();
    for (const n of own) if (n.length > 1) { if (!free.length) throw new Error(`too many names in ${line.slice(0, 40)}`); to.set(n, free.shift()); }
    return rename(all, to);
  }).join('\n');
}

/** What the Shelly's JavaScript doesn't have, or what its docs warn of. */
export function refuse(code) {
  if (/[^\x00-\x7f]/.test(code)) throw new Error("the Shelly can't read a character that is not plain");
  const bare = code.replace(/'(?:\\.|[^'\\\n])*'/g, "''");
  const found = [
    [/["`]/, 'a string that is not in single quotes'], [/=>/, 'an arrow function'],
    [/\?\.|\?\?/, '?. or ??'], [/\.\.\./, '...'], [/\b(class|async|await|import|export|of|yield|eval|with|var)\b/, 'a word it does not know, or we do not use'],
    [/\b(let|const)\s*[[{]/, 'a name taken out of an object'], [/[(,=:]\s*\/[^/]/, 'a regular expression'], [/.\bfunction\b/, 'a function inside another one'],
    [/\.(splice|shift|unshift|join|charAt|lastIndexOf)\(|\bparseFloat\(/, 'a method that some firmware lacks (http-integrations/wienergy)'],
  ].find(([r]) => r.test(bare));
  if (found) throw new Error(`the Shelly can't read ${found[1]}: ${bare.match(found[0])[0]}`);
  if (bare.split('\n').some((line) => line.includes('Timer.clear') && !line.startsWith('function stop('))) throw new Error('only stop() may clear a timer'); // one that clears itself can crash 2.2.1
  return code;
}

/** The two programs of this box: {press, guard}, each {code, short}; short() puts names into code the way the build did.
 * [read] gives a part's text (the tests put faults in). */
export function build(box, read = (f) => fs.readFileSync(path.join(SRC, f), 'utf8')) {
  const b = readBox(box), js = (x) => JSON.stringify(x).replace(/"(\w+)":/g, '$1:').replaceAll('"', "'");
  const head = {
    press: `const V = ${VERSION}, ID = ${js(b.id)}, STEP = ${b.step}, SENSOR = ${js(b.sensor)}, DOOR = ${b.door}, LOCKED = ${b.locked}, BUTTON = ${js(b.button)}, RADIO = ${b.radio}, CA = ${js(b.ca)}, OTHER = ${b.guard};\n`,
    guard: `const OTHER = ${b.press};\n`,
  };
  return Object.fromEntries(Object.entries(PARTS).map(([name, parts]) => {
    const long = shortInside(refuse([head[name], ...parts(b).map(read)].map(strip).join(''))), short = shorten(long);
    return [name, { code: short(long), short }];
  }));
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [file, folder] = process.argv.slice(2);
  if (!file || !folder) { console.error('node relay/shelly/build.mjs <box.json> <folder>'); process.exit(2); }
  const to = path.resolve(folder);
  if (inCheckout(to)) { console.error(`${to} is in a git checkout; the programs hold the button's key`); process.exit(1); }
  fs.mkdirSync(to, { recursive: true, mode: 0o700 });
  for (const [name, { code }] of Object.entries(build(JSON.parse(fs.readFileSync(file, 'utf8'))))) {
    fs.writeFileSync(path.join(to, `${name}.js`), code, { mode: 0o600 });
    console.log(`${path.join(to, `${name}.js`)}: ${Buffer.byteLength(code)} bytes`);
  }
}
