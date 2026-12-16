// Small faults, one at a time, everywhere in a program: a condition that always or never holds, a part of one left out, a limit that
// is off by one, a number twice or half as big, a text that is another one, a statement that isn't there. In a database's statement
// the same: a condition left out or turned around, a limit that is off by one.
const WORD = /[A-Za-z_$]/, OPS = ['===', '!==', '...', '<=', '>=', '&&', '||', '??', '?.', '++', '--', '+=', '-=', '=>'];

function tokens(text) {
  const out = [], inside = []; let deep = 0; // [inside]: how deep each text with parts of code in it stands
  const string = (i, from) => { // the rest of a text in backticks, up to its end or to the next part of code
    let j = i; while (text[j] !== '`' && !text.startsWith('${', j)) j += text[j] === '\\' ? 2 : 1;
    const code = text[j] === '$'; out.push({ s: text.slice(from, code ? j + 2 : j + 1), kind: 'text', from, to: code ? j + 2 : j + 1, end: j, deep });
    if (code) { inside.push(deep); deep++; return j + 2; } return j + 1;
  };
  for (let i = 0; i < text.length;) {
    const c = text[i]; let j = i + 1, kind = 'sign';
    if (/\s/.test(c)) { i++; continue; }
    if (text.startsWith('//', i)) { i = text.indexOf('\n', i); if (i < 0) break; continue; }
    if (text.startsWith('/*', i)) { i = text.indexOf('*/', i) + 2; continue; }
    if (c === '}' && inside.at(-1) === deep - 1) { inside.pop(); deep--; i = string(i + 1, i); continue; }
    if (c === '`') { i = string(i + 1, i); continue; }
    const last = out.at(-1);
    if (c === '/' && (!last || (last.kind === 'sign' && ![')', ']', '}'].includes(last.s)) || last.s === 'return')) { kind = 'regex'; for (let set = false; set || text[j] !== '/'; j++) { if (text[j] === '\\') j++; else if (text[j] === '[') set = true; else if (text[j] === ']') set = false; } j++; while (/[a-z]/.test(text[j])) j++; }
    else if (c === "'" || c === '"') { kind = 'text'; while (text[j] !== c) j += text[j] === '\\' ? 2 : 1; j++; }
    else if (/\d/.test(c)) { kind = 'number'; while (/[\w.]/.test(text[j] ?? '')) j++; }
    else if (WORD.test(c)) { kind = 'word'; while (/[\w$]/.test(text[j] ?? '')) j++; }
    else j = i + (OPS.find((o) => text.startsWith(o, i))?.length ?? 1);
    const s = text.slice(i, j);
    if ('}])'.includes(s)) deep--;
    out.push({ s, kind, from: i, to: j, end: j - 1, deep });
    if ('{[('.includes(s)) deep++;
    i = j;
  }
  return out;
}
const STOPS = [',', ';', '=', '+=', '-=', 'return', '?', ':', '=>'];
const FLIP = new Map([['===', '!=='], ['!==', '==='], ['<', '<='], ['<=', '<'], ['>', '>='], ['>=', '>'], ['++', '--'], ['--', '++'], ['+=', '-='], ['-=', '+=']]);
const SQL = /^['"`](select|insert|update|delete) /;

/** [{line, what, text}]: each with one fault. */
export function mutants(text) {
  const t = tokens(text), out = [], lineOf = (at) => text.slice(0, at).split('\n').length;
  const add = (from, to, by, what) => { const next = text.slice(0, from) + by + text.slice(to); if (next !== text) out.push({ line: lineOf(from), what: `${what}: ${text.slice(from, to).replace(/\s+/g, ' ').slice(0, 90) || text.slice(Math.max(0, from - 12), from + 1)} -> ${by === '' ? '(nothing)' : by}`, text: next }); };
  /** Where what stands left (by -1) or right (by 1) of token [i] ends: at a sign of its own depth, or at the bracket around it. */
  const edge = (i, by, more = []) => {
    let j = i + by;
    while (t[j] && t[j].deep >= t[i].deep && !(t[j].deep === t[i].deep && ([...STOPS, ...more].includes(t[j].s) || (by < 0 && t[j].s === '}')))) j += by;
    return j - by;
  };
  t.forEach((x, i) => {
    const before = t[i - 1]?.s, after = t[i + 1]?.s;
    if (x.kind === 'number') { const n = Number(x.s); if (n === 0) add(x.from, x.to, '1', 'number'); else if (n === 1) add(x.from, x.to, '0', 'number'); else { add(x.from, x.to, String(n * 2), 'number'); add(x.from, x.to, String(Math.floor(n / 2)), 'number'); } }
    if (x.kind === 'text' && SQL.test(x.s)) {
      const at = (re, f) => { for (const m of x.s.matchAll(re)) { const [len, by, what] = f(m); add(x.from + m.index, x.from + m.index + len, by, what); } };
      const name = x.s.slice(0, 40).replace(/\s+/g, ' ');
      at(/ and [^()]*?(?= and | or | order |\)|['"`]$)/g, (m) => [m[0].length, '', `condition in "${name}"`]);
      at(/ is null| is not /g, (m) => [m[0].length, m[0] === ' is null' ? ' is not null' : ' is ', `condition in "${name}"`]);
      at(/ not in /g, (m) => [m[0].length, ' in ', `condition in "${name}"`]);
      at(/ (<>|<=|>=|<|>) /g, (m) => [m[0].length, ` ${{ '<>': '=', '<=': '<', '>=': '>', '<': '<=', '>': '>=' }[m[1]]} `, `sign in "${name}"`]);
      at(/ = (\d)/g, (m) => [m[0].length, ` = ${1 - m[1]}`, `number in "${name}"`]);
      at(/max\(/g, () => [4, 'min(', `in "${name}"`]); at(/ desc/g, () => [5, '', `in "${name}"`]);
    } else if (x.kind === 'text' && x.to - x.from > 2) {
      if (x.s.includes(',') && x.s.includes('.') && !x.s.includes(' ')) for (const part of x.s.slice(1, -1).split(',').filter((p) => p.includes('.'))) { const at = x.from + x.s.indexOf(part); add(at, text[at + part.length] === ',' ? at + part.length + 1 : at + part.length, '', 'left out'); }
      else if (x.end > x.from + 1) add(x.end, x.end, '!', 'text');
    }
    if (x.s === 'true' || x.s === 'false') add(x.from, x.to, x.s === 'true' ? 'false' : 'true', 'value');
    const flip = FLIP.get(x.s);
    if (flip) add(x.from, x.to, flip, `sign in "${text.slice(t[edge(i, -1, ['&&', '||', '??'])].from, t[edge(i, 1, ['&&', '||', '??'])].to).slice(0, 60)}"`);
    if (x.s === '-' && before && !STOPS.includes(before)) add(x.from, x.to, '+', 'sign');
    if (x.s === '&&' || x.s === '||' || x.s === '??') {
      const l = edge(i, -1, x.s === '&&' ? ['&&', '||', '??'] : ['||', '??']), r = edge(i, 1, ['&&', '||', '??']);
      add(t[l].from, t[i + 1].from, '', 'left out'); add(t[i - 1].to, t[r].to, '', 'left out');
    }
    if (x.s === '?') { const l = edge(i, -1); for (const by of ['true ', 'false ']) add(t[l].from, t[i].from, by, 'always'); }
    if ((x.s === 'if' || x.s === 'while') && after === '(') { let j = i + 2; while (!(t[j].s === ')' && t[j].deep === t[i + 1].deep)) j++; for (const by of ['true', 'false']) if (!(x.s === 'while' && by === 'true')) add(t[i + 1].to, t[j].from, by, 'always'); }
    if (x.s === ';') { // a statement of its own
      let l = i; while (l > 0 && !(t[l - 1].deep <= x.deep && [';', '{', '}'].includes(t[l - 1].s))) l--;
      if (l < i && t[l].deep === x.deep && !['let', 'const', 'for', 'if', 'else', 'function', 'import', 'export', 'try', 'catch', 'while'].includes(t[l].s)) add(t[l].from, x.to, '', 'left out');
      else if (l < i && ['if', 'else', 'for'].includes(t[l].s)) { // what stands behind an if: from its bracket on
        let j = l; if (t[j].s === 'else') j++; if (['if', 'for'].includes(t[j]?.s)) { let k = j + 2; while (t[k] && !(t[k].s === ')' && t[k].deep === t[j + 1].deep)) k++; if (k < i && !['if', 'for', '{'].includes(t[k + 1].s)) add(t[k + 1].from, x.to, ';', 'left out'); } else if (j < i) add(t[j].from, x.to, ';', 'left out');
      }
    }
  });
  const seen = new Set();
  return out.filter((m) => !seen.has(m.text) && seen.add(m.text));
}
