// The owner's commands for founders' passes and Home deletion
// (docs/design/founders-pass.md, "Codes"), run in the verifier's container:
//
//   docker compose exec verifier node cli.mjs passes new --count N [--days 90] [--redeem-by 2027-01-31]
//   docker compose exec verifier node cli.mjs passes list
//   docker compose exec verifier node cli.mjs passes revoke <hash prefix or code>
//   docker compose exec verifier node cli.mjs passes unrevoke <hash prefix or code>
//   docker compose exec verifier node cli.mjs passes extend <hash prefix or code> [--redeem-by D] [--days N]
//   docker compose exec verifier node cli.mjs passes reissue <home id> [--redeem-by D]
//   docker compose exec verifier node cli.mjs passes sweep
//   docker compose exec verifier node cli.mjs homes delete <home id>
//
// Installed Homes, for the installer (presence.mjs): the Homes whose hub going
// offline is alerted, and beside them the gates with no hub (kind 'box').
// `homes status`, `health check` and `boxes alerts` are the commands not kept in
// the audit log (the monitor runs them every five minutes); --json is what the
// monitor reads.
//   ... homes install <home id>
//   ... homes uninstall <home id>
//   ... homes status [--json]
//
// A gate with no hub (a Shelly, relay/shelly), with its Home and its owner on one of their phones; --step: one
// contact opens, stops and closes it. What the box's file for relay/shelly/install.mjs needs from here is printed
// once: its password is kept nowhere. Refused without ZIGDASH_ADMIN, as the people commands are.
//   ... boxes add <owner's email|number|person id> <phone id> --name "Parking gate" [--step] [--sensor wired|bluetooth] [--button]
// Looking after one (boxhomes.mjs): each box; one with its last status, open alerts, the last presses and closings (--json: all
// that is kept) and the counts of 14 days; its button on or off; a new password, printed once as add prints it; the open alerts of
// all (it runs without ZIGDASH_ADMIN: the monitor reads it); marking those of a kind seen, printing exactly what it marked.
//   ... boxes list
//   ... boxes show <home id> [--json]
//   ... boxes button <home id> on|off
//   ... boxes renew <home id>
//   ... boxes alerts [--json]
//   ... boxes seen <home id> <kind>
//
// The verifier's private deep check (health.mjs): the database, each MQTT
// client it keeps, and the People key.
//   ... health check [--json]
//
// ZigGate people, for the installer (support.mjs):
//   ... people show <email|number|person id>
//   ... people revoke <person|phone|email|number>
//   ... people delete <person|email|number>
//   ... people move-owner <home id> <new owner's email|number> [--remove-old] [--no-notice]
//   ... people owner-phone <home id> <phone id> [--no-notice]
//   ... people moves
//   ... people audit [--limit 50]
// Every command is kept in the support audit log with who ran it: ZIGDASH_ADMIN,
// else SUDO_USER or USER. Inside the container neither is set, so pass it in:
// `docker compose exec -e ZIGDASH_ADMIN=$USER verifier node cli.mjs …`; a
// people command refuses to run without it (others are kept as the container's user).
//
// It asks the running verifier over its Unix socket (ADMIN_SOCKET), so every
// broker change goes through the verifier's own per-Home locks. New codes are
// printed here once and kept nowhere (the verifier stores their keyed hash
// only, and logs nothing about them). Dates: YYYY-MM-DD, the end of that day UTC.

import http from 'node:http';
import os from 'node:os';

const USAGE = `usage: node cli.mjs passes new --count N [--days 90] [--redeem-by YYYY-MM-DD]
       node cli.mjs passes list
       node cli.mjs passes revoke|unrevoke <hash prefix or code>
       node cli.mjs passes extend <hash prefix or code> [--redeem-by YYYY-MM-DD] [--days N]
       node cli.mjs passes reissue <home id> [--redeem-by YYYY-MM-DD]
       node cli.mjs passes sweep
       node cli.mjs homes delete <home id>
       node cli.mjs homes install|uninstall <home id>
       node cli.mjs homes status [--json]
       node cli.mjs health check [--json]
       node cli.mjs boxes add <owner's email|number|person id> <phone id> --name NAME [--step] [--sensor wired|bluetooth] [--button]
       node cli.mjs boxes list
       node cli.mjs boxes show <home id> [--json]
       node cli.mjs boxes button <home id> on|off
       node cli.mjs boxes renew <home id>
       node cli.mjs boxes alerts [--json]
       node cli.mjs boxes seen <home id> <kind>
       node cli.mjs people show <email|number|person id>
       node cli.mjs people revoke <person|phone|email|number>
       node cli.mjs people delete <person|email|number>
       node cli.mjs people move-owner <home id> <new owner's email|number> [--remove-old] [--no-notice]
       node cli.mjs people owner-phone <home id> <phone id> [--no-notice]
       node cli.mjs people moves
       node cli.mjs people audit [--limit N]`;

// Flags that take no value.
const SWITCHES = new Set(['remove-old', 'no-notice', 'json', 'step', 'button']);

/** Positional words and --flags of argv. */
export function parseArgs(argv) {
  const words = [], flags = {};
  for (let i = 0; i < argv.length; i++) {
    const m = /^--([a-z-]+)(?:=(.*))?$/.exec(argv[i]);
    if (!m) { words.push(argv[i]); continue; }
    flags[m[1]] = m[2] !== undefined ? m[2] : SWITCHES.has(m[1]) ? true : argv[++i];
  }
  return { words, flags };
}

/** YYYY-MM-DD as the last millisecond of that day, UTC. */
export function endOfDay(text) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(text || ''));
  const t = m ? Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]) + 1) - 1 : NaN;
  if (Number.isNaN(t) || new Date(t).getUTCDate() !== Number(m[3])) throw new Error(`not a date (YYYY-MM-DD): ${text}`);
  return t;
}

// The boxes commands but add: their number of words, and whether they take --json.
const BOX_WORDS = { 'boxes list': [2, false], 'boxes alerts': [2, true], 'boxes show': [3, true], 'boxes renew': [3, false], 'boxes button': [4, false], 'boxes seen': [4, false] };

/** The command to send for argv: {op, args}; `homes status --json`, `health check --json` and the boxes' --json also carry json: true (for the printing, not sent). */
export function commandOf(argv) {
  const { words, flags } = parseArgs(argv);
  const [group, verb, target] = words;
  const op = `${group} ${verb}`;
  const by = flags['redeem-by'] !== undefined ? endOfDay(flags['redeem-by']) : undefined;
  const need = () => { if (!target) throw new Error(USAGE); return target; };
  switch (op) {
    case 'passes new': return { op, args: { count: Number(flags.count ?? 1), days: flags.days, redeem_by: by } };
    case 'passes list': case 'passes sweep': return { op, args: {} };
    case 'passes revoke': case 'passes unrevoke': return { op, args: { pass: need() } };
    case 'passes extend': return { op, args: { pass: need(), redeem_by: by, days: flags.days } };
    case 'passes reissue': return { op, args: { home: need(), redeem_by: by } };
    case 'homes delete': case 'homes install': case 'homes uninstall': return { op, args: { home: need() } };
    case 'homes status': case 'health check': return flags.json === true ? { op, args: {}, json: true } : { op, args: {} };
    case 'people show': case 'people revoke': case 'people delete': return { op, args: { who: need() } };
    case 'people move-owner': {
      if (!words[3]) throw new Error(USAGE);
      return { op, args: { home: need(), to: words[3], remove_old: flags['remove-old'] === true, no_notice: flags['no-notice'] === true } };
    }
    case 'people owner-phone': {
      if (!words[3]) throw new Error(USAGE);
      return { op, args: { home: need(), phone: words[3], no_notice: flags['no-notice'] === true } };
    }
    case 'people moves': return { op, args: {} };
    case 'boxes add': {
      // A typing mistake (--steps, --step=yes, --sensor with nothing after it) would record the gate wrongly: only what is known is taken.
      const { name, sensor, step = false, button = false, ...other } = flags;
      if (words.length !== 4 || typeof name !== 'string' || ('sensor' in flags && typeof sensor !== 'string') ||
        [step, button].some((x) => typeof x !== 'boolean') || Object.keys(other).length) throw new Error(USAGE);
      return { op, args: { who: need(), phone: words[3], name, step, sensor: sensor ?? null, button } };
    }
    case 'boxes list': case 'boxes alerts': case 'boxes show': case 'boxes renew': case 'boxes button': case 'boxes seen': {
      // A word too many or a flag it doesn't know is a mistake in typing it.
      const [count, takesJson] = BOX_WORDS[op], { json, ...other } = flags;
      if (words.length !== count || Object.keys(other).length || (json !== undefined && (!takesJson || json !== true))) throw new Error(USAGE);
      if (op === 'boxes button' && !['on', 'off'].includes(words[3])) throw new Error(USAGE);
      const args = count === 2 ? {} : op === 'boxes button' ? { home: target, on: words[3] === 'on' } : op === 'boxes seen' ? { home: target, kind: words[3] } : { home: target };
      return json ? { op, args, json: true } : { op, args };
    }
    case 'people audit': {
      const limit = 'limit' in flags ? Number(flags.limit) : 50;
      if (!Number.isInteger(limit) || limit < 1) throw new Error(USAGE);
      return { op, args: { limit } };
    }
    default: throw new Error(USAGE);
  }
}

/** Sends one command to the verifier's socket: the result, or throws its error. */
export function ask(socketPath, command) {
  return new Promise((resolve, reject) => {
    const req = http.request({ socketPath, path: '/', method: 'POST', headers: { 'Content-Type': 'application/json' } }, (res) => {
      let raw = '';
      res.on('data', (c) => { raw += c; });
      res.on('end', () => {
        let body;
        try { body = JSON.parse(raw); } catch { return reject(new Error(`the verifier answered ${res.statusCode}`)); }
        return body.ok ? resolve(body.result) : reject(new Error(body.error || `the verifier answered ${res.statusCode}`));
      });
    });
    req.on('error', (e) => reject(new Error(`could not reach the verifier at ${socketPath} (${e.code || e.message}); is it running?`)));
    req.end(JSON.stringify(command));
  });
}

const day = (t) => (t == null ? '-' : new Date(t).toISOString().slice(0, 16).replace('T', ' '));

/** Rows under [head], in columns. */
function table(head, rows) {
  const width = head.map((h, i) => rows.reduce((w, row) => Math.max(w, row[i].length), h.length)); // one by one: there may be very many
  return [head, ...rows].map((row) => row.map((c, i) => c.padEnd(width[i])).join('  ').trimEnd()).join('\n');
}

/** The pending moves as a table. */
const movesTable = (moves) => table(['move', 'home', 'kind', 'to', 'takes effect', 'remove old', 'by'],
  moves.map((m) => [m.id, m.home, m.kind, m.to, day(m.effective), m.remove_old ? 'yes' : 'no', m.by || '-']));

/** Who ran a command on the host: ZIGDASH_ADMIN, SUDO_USER or USER, or null. */
export const whoRuns = (env = process.env) => env.ZIGDASH_ADMIN || env.SUDO_USER || env.USER || null;

/** What the owner reads for a command's result. */
export function format(op, r) {
  if (op === 'passes new') {
    return [...r.codes, `${r.codes.length} code(s), ${r.days} days each, to be entered by ${day(r.redeem_by)} UTC. Shown once: copy them now.`].join('\n');
  }
  if (op === 'passes reissue') return `${r.code}\nfor Home ${r.home} (pass ${r.hash}), ends ${day(r.expires_at)} UTC, to be entered by ${day(r.redeem_by)} UTC. Shown once.`;
  if (op === 'passes list') {
    if (!r.passes.length) return 'no passes';
    const head = ['hash', 'state', 'created', 'enter by', 'days', 'entered', 'ends', 'revoked', 'home'];
    return table(head, r.passes.map((p) => [p.hash, p.state, day(p.created), day(p.redeem_by), String(p.days), day(p.redeemed_at), day(p.expires_at), day(p.revoked_at), p.home || '-']));
  }
  if (op === 'people show') {
    const lines = [`person ${r.person}  ${r.name ?? '(no name)'}  ${r.contacts.join('  ')}  since ${day(r.created)}${r.revoked_at ? `  revoked ${day(r.revoked_at)}` : ''}`];
    lines.push('', r.homes.length ? table(['home', 'role', 'name'], r.homes.map((h) => [h.home, h.role, h.name ?? '-'])) : 'in no Home');
    lines.push('', r.phones.length ? table(['phone', 'model', 'signed in', 'revoked', 'approved'], r.phones.map((p) => [
      p.phone, p.model || '-', day(p.signed_in_at), day(p.revoked_at),
      p.all ? 'all Homes' : p.homes.map((h) => `${h.home}: ${h.state}`).join(', ') || '-',
    ])) : 'no phones');
    lines.push('', r.sessions.length ? table(['session of phone', 'created', 'expires', 'ended'], r.sessions.map((x) => [x.phone, day(x.created), day(x.expires_at), day(x.revoked_at)])) : 'no sessions');
    if (r.moves.length) lines.push('', movesTable(r.moves));
    return lines.join('\n');
  }
  if (op === 'people revoke') {
    return r.phone ? `phone ${r.phone}: ${r.revoked ? 'revoked' : 'no such phone'}` : `person ${r.person}: revoked, ${r.sessions_ended} session(s) ended`;
  }
  if (op === 'people delete') return `person ${r.person}: ${r.outcome}`;
  if (op === 'people move-owner' || op === 'people owner-phone') {
    return `move ${r.id}: ${r.kind === 'owner' ? `ownership of Home ${r.home} to ${r.masked}` : `the owner's phone for Home ${r.home}`}` +
      ` on ${day(r.effective)} UTC unless cancelled. ${r.warned === 'email' ? 'Email' : 'SMS'} to the owner sent; ` +
      `${r.notice === null ? 'no Engine notice: a gate with no hub, there is no hub to tell' : `Engine notice ${r.notice ? 'sent' : 'not sent (--no-notice)'}`}.`;
  }
  if (op === 'people moves') return r.moves.length ? movesTable(r.moves) : 'no pending moves';
  if (op === 'people audit') {
    return r.rows.length ? table(['at', 'by', 'command', 'args', 'outcome'], r.rows.map((a) => [day(a.at), a.actor, a.op, a.args, a.outcome])) : 'no audit rows';
  }
  if (op === 'passes sweep') return Object.entries(r).map(([k, v]) => `${k}: ${v}`).join(', ');
  if (op === 'homes install' || op === 'homes uninstall') return `Home ${r.home}: ${r.outcome}`;
  if (op === 'homes status') {
    const client = r.connected ? `presence client connected since ${day(r.connected_since)} UTC` : 'presence client NOT connected: the states below may be old';
    if (!r.homes.length) return `${client}\nno installed Homes`;
    if (!r.homes.some((h) => h.kind === 'box')) return `${client}\n${table(['home', 'state', 'since'], r.homes.map((h) => [h.home, h.state || 'unknown', day(h.changed_at)]))}`;
    // Beside them the gates with no hub: unknown while their own line is down, or just back.
    return `${client}\n${table(['home', 'state', 'since', 'kind'], r.homes.map((h) => [h.home, h.state || 'unknown', day(h.changed_at), h.kind === 'box' ? 'box (no hub)' : '']))}`;
  }
  if (op === 'health check') {
    return [
      r.ok ? 'ok' : 'NOT ok',
      `database: ${r.db ? 'ok' : 'NOT answering'}`,
      ...Object.entries(r.mqtt).map(([name, up]) => `mqtt ${name}: ${up ? 'connected' : 'NOT connected (30 s or more)'}`),
      `People key: ${r.people_key ? 'loaded' : 'NOT loaded'}`,
    ].join('\n');
  }
  if (op === 'boxes add') {
    return [
      `Home ${r.home} "${r.name}": a gate with no hub, owned by ${r.owner} on phone ${r.phone}.`,
      `Its contact ${r.step ? 'opens, stops and closes it (--step)' : 'only opens it'}; sensor: ${r.sensor ?? 'none'}; button at the gate: ${r.button ? 'yes' : 'none'}.`,
      ...(r.people ? [] : ['The app can\'t open it: a step-by-step gate opens only with a wired sensor that reads it closed.']),
      ...fileLines(r.install),
    ].join('\n');
  }
  if (op.startsWith('boxes ')) return formatBox(op, r);
  if (op === 'homes delete') {
    return r.outcome === 'kept' ? `Home ${r.home}: its retained messages did not settle; nothing deleted yet, run it again`
      : `Home ${r.home}: ${r.outcome}`;
  }
  return `${r.hash}  ${r.state}  ends ${day(r.expires_at)}  enter by ${day(r.redeem_by)}  home ${r.home || '-'}`;
}

/** What `boxes add` and `boxes renew` print for the box's file. */
const fileLines = (install) => [
  'For the box\'s file (relay/shelly/install.mjs). Shown once, kept nowhere: copy it now.',
  JSON.stringify(install, null, 2),
  ...([install.sensor, install.button].some((x) => x?.addr === '') ? ['The empty addr and key are the Bluetooth device\'s own: fill them in.'] : []),
  'Then run deploy/backup-db.sh: until the next backup this login is only in the broker\'s own file.',
];
const yes = (x) => (x === null ? 'unknown' : x ? 'yes' : 'no');
const buttonOf = (b) => (b === null ? 'none' : b ? 'on' : 'off');
/** A value of a status, already made printable by the verifier. */
const shown = (x) => (x === null || x === undefined ? '-' : typeof x === 'object' ? JSON.stringify(x) : String(x));
const alertsTable = (alerts) => table(['alert', 'box', 'kind', 'began', 'ended', 'what'], alerts.map((a) => [String(a.id), a.box, a.kind, day(a.began), day(a.ended), a.text]));
/** The newest 10 of [rows] under [title], in columns. */
const last10 = (title, head, rows, f) => (rows.length ? `${title} (the last ${Math.min(rows.length, 10)} of ${rows.length}):\n${table(head, rows.slice(0, 10).map(f))}` : `${title}: none`);

/** What the owner reads for a `boxes …` command but add. */
function formatBox(op, r) {
  if (op === 'boxes list') {
    const line = r.line ? '' : 'our line to the broker is down: what follows is from before\n';
    if (!r.boxes.length) return `${line}no gates with no hub`;
    return line + table(['box', 'name', 'contact', 'sensor', 'button', 'connected', 'since', 'last heard', 'open alerts'], r.boxes.map((b) => [
      b.id, b.name, b.step ? 'opens, stops, closes' : 'opens', b.sensor ?? 'none', buttonOf(b.button), yes(b.connected), day(b.since), day(b.heard_at), String(b.alerts),
    ]));
  }
  if (op === 'boxes show') {
    const s = r.status, taps = Object.entries(r.counts.taps).map(([why, n]) => `${why} ${n}`).join(', ') || 'none';
    return [
      `box ${r.id} "${r.name}": its contact ${r.step ? 'opens, stops and closes it' : 'only opens it'}; sensor: ${r.sensor ?? 'none'}; button at the gate: ${buttonOf(r.button)}.`,
      `connected: ${yes(r.connected)} since ${day(r.since)} UTC${r.line ? '' : ' (our line to the broker is down)'}; its program last heard ${day(r.heard_at)} UTC.`,
      s ? `last status: signal ${shown(s.signal)}, temperature ${shown(s.temperature)}, batteries ${shown(s.batteries)}, program ${shown(s.program)}, firmware ${shown(s.firmware)}, ` +
        `wrong settings ${Array.isArray(s.wrong) && !s.wrong.length ? 'none' : shown(s.wrong)}, sensor ${shown(s.sensor)}, error ${shown(s.error)}` : 'no status heard yet',
      '', r.open_alerts.length ? `open alerts:\n${alertsTable(r.open_alerts)}` : 'open alerts: none',
      '', last10('taps and button presses we answered', ['at', 'by', 'answer', 'phone\'s clock off (ms)', 'person'], r.people_presses,
        (p) => [day(p.at), p.by ?? '-', p.why ?? '-', p.phone_off === null ? '-' : String(p.phone_off), p.person ?? '-']),
      '', last10('presses that reached the Shelly', ['at', 'answer', 'took (ms)'], r.box_presses, (p) => [day(p.at), p.why ?? 'no answer yet', p.took === null ? '-' : String(p.took)]),
      '', last10('closings of its contact', ['heard', 'by', 'lasted (ms)', 'what'], r.closings, (c) => [
        day(c.heard), c.by ?? '-', c.ms === null ? (c.going ? 'still closed' : 'end not seen') : String(c.ms),
        c.many !== null ? `${c.many} told as numbers, ${c.odd} not right` : c.source ? `"${c.source}"` : c.id,
      ]),
      '', `the last ${r.counts.days} days, without the taps that were late when they arrived (they are kept nowhere): taps by their answer: ${taps}; ` +
        `presses confirmed within 3 s of the ask: ${r.counts.confirmed.within}, later: ${r.counts.confirmed.later}.`,
    ].join('\n');
  }
  if (op === 'boxes button') return `box ${r.home} "${r.name}": its button is ${r.button ? 'on' : 'off'} now; the gate hears of it within a minute.`;
  if (op === 'boxes renew') {
    return [
      `box ${r.home} "${r.name}": a new password for its Shelly. The old one no longer works.`,
      ...fileLines(r.install),
    ].join('\n');
  }
  if (op === 'boxes alerts') return r.alerts.length ? alertsTable(r.alerts) : 'no open alerts';
  if (op === 'boxes seen') return r.seen.length ? `marked seen:\n${alertsTable(r.seen)}` : `box ${r.home}: no open alerts of kind ${r.kind}; nothing marked`;
  throw new Error(`no printing for ${op}`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    const { json, ...command } = commandOf(process.argv.slice(2));
    let by = whoRuns();
    if (!by && /^(people|boxes) /.test(command.op) && command.op !== 'boxes alerts') { // the monitor reads alerts and sets nobody
      throw new Error('who is running this? docker compose exec -e ZIGDASH_ADMIN=$USER verifier node cli.mjs … (kept in the audit log)');
    }
    if (!by) { try { by = os.userInfo().username; } catch { by = 'unknown'; } }
    const result = await ask(process.env.ADMIN_SOCKET || '/tmp/zigdash-verifier.sock', { ...command, by });
    // --json: the raw result on one line (deploy/monitor.sh reads it).
    console.log(json ? JSON.stringify(result) : format(command.op, result));
  } catch (e) {
    console.error(e.message);
    process.exit(1);
  }
}
