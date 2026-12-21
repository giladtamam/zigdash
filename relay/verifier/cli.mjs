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
// offline is alerted. `homes status` and `health check` are the commands not
// kept in the audit log (the monitor runs them every five minutes); --json is
// what the monitor reads.
//   ... homes install <home id>           also marks the Home for People
//   ... homes uninstall <home id>         the mark for People stays
//   ... homes status [--json]             installed Homes only, each with its mark
//
// People only on prepared hubs (docs/design/people-prepared-hubs.md): People can
// be turned on only for a Home that is marked. The list only reads and is not
// kept in the audit log; on and off are.
//   ... homes people [--json]             every Home that is marked, has People on or has an owner
//   ... homes people <home id> on|off     the mark by hand; off turns nothing off
//
// The verifier's private deep check (health.mjs): the database, each MQTT
// client it keeps, the People key, the plan key and the last plan sweep.
//   ... health check [--json]
//
// ZigDash Plus (docs/design/pro-subscription.md): the plans of plus Homes. A
// token is never shown, only the start of its hash.
//   ... plans list
//   ... plans show <home id>
//   ... plans extend <home id> <days>     on until then whatever Play says; 0 takes it back
//   ... plans check <home id>             asks Play now
//   ... plans fake <token> <state|clear>  VERIFY=fake only: what the fake Play says about a token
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
       node cli.mjs homes people [--json]
       node cli.mjs homes people <home id> on|off
       node cli.mjs health check [--json]
       node cli.mjs plans list
       node cli.mjs plans show|check <home id>
       node cli.mjs plans extend <home id> <days>
       node cli.mjs people show <email|number|person id>
       node cli.mjs people revoke <person|phone|email|number>
       node cli.mjs people delete <person|email|number>
       node cli.mjs people move-owner <home id> <new owner's email|number> [--remove-old] [--no-notice]
       node cli.mjs people owner-phone <home id> <phone id> [--no-notice]
       node cli.mjs people moves
       node cli.mjs people audit [--limit N]`;

// Flags that take no value.
const SWITCHES = new Set(['remove-old', 'no-notice', 'json']);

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

/** The command to send for argv: {op, args}; `homes status --json`, `homes people --json` and `health check --json` also carry json: true (for the printing, not sent). */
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
    case 'homes people': {
      // No Home word at all: the list. With one: on or off, nothing else. An empty one (an
      // unset shell variable) is a mistake, not the list.
      if (target === undefined) return flags.json === true ? { op, args: {}, json: true } : { op, args: {} };
      if (!target || (words[3] !== 'on' && words[3] !== 'off')) throw new Error(USAGE);
      return { op, args: { home: target, people: words[3] } };
    }
    case 'plans list': return { op, args: {} };
    case 'plans show': case 'plans check': return { op, args: { home: need() } };
    case 'plans extend': {
      if (!/^\d+$/.test(String(words[3] ?? ''))) throw new Error(USAGE);
      return { op, args: { home: need(), days: Number(words[3]) } };
    }
    case 'plans fake': {
      if (!words[3]) throw new Error(USAGE);
      return { op, args: { token: need(), state: words[3] } };
    }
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

const yesNo = (b) => (b ? 'yes' : 'no');
const day = (t) => (t == null ? '-' : new Date(t).toISOString().slice(0, 16).replace('T', ' '));

/** Rows under [head], in columns. */
function table(head, rows) {
  const width = head.map((h, i) => Math.max(h.length, ...rows.map((row) => row[i].length)));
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
      ` on ${day(r.effective)} UTC unless cancelled. ${r.warned === 'email' ? 'Email' : 'SMS'} to the owner sent; Engine notice ${r.notice ? 'sent' : 'not sent (--no-notice)'}.`;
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
    // A verifier before the mark answers no `people`.
    return `${client}\n${table(['home', 'state', 'since', 'people'], r.homes.map((h) => [h.home, h.state || 'unknown', day(h.changed_at), h.people === undefined ? '-' : yesNo(h.people)]))}`;
  }
  if (op === 'homes people') {
    const rows = r.homes || [r];
    if (!rows.length) return 'no Home is marked for People, has People on or has an owner';
    return table(['home', 'people may be turned on', 'people on', 'installed'], rows.map((h) => [h.home, yesNo(h.people_ok), yesNo(h.people_on), yesNo(h.installed)]));
  }
  if (op === 'plans list' || op === 'plans show' || op === 'plans extend' || op === 'plans check') {
    const rows = op === 'plans list' ? r.plans : [r];
    if (!rows.length) return 'no plans';
    return table(['home', 'state', 'on', 'plan ends', 'on until', 'extended to', 'asked Play', 'token', 'replaced'], rows.map((p) => [
      p.home, p.state || '-', p.on ? 'yes' : p.disabled_at ? 'no, off' : 'no', day(p.ends), day(p.on_until), day(p.extend_until), day(p.checked_at), p.token, p.replaced || '-',
    ]));
  }
  if (op === 'plans fake') return `${r.token}: ${r.state}`;
  if (op === 'health check') {
    return [
      r.ok ? 'ok' : 'NOT ok',
      `database: ${r.db ? 'ok' : 'NOT answering'}`,
      ...Object.entries(r.mqtt).map(([name, up]) => `mqtt ${name}: ${up ? 'connected' : 'NOT connected (30 s or more)'}`),
      `People key: ${r.people_key ? 'loaded' : 'NOT loaded'}`,
      // A verifier before Plus answers neither.
      ...(r.plus === false ? ['Plus: off (PLUS=off)'] : r.plus === true ? [
        `Plan key: ${r.plan_key ? 'loaded' : 'NOT loaded'}`,
        `Plans last swept with Play answering: ${day(r.last_plan_sweep_ok)}`,
      ] : []),
    ].join('\n');
  }
  if (op === 'homes delete') {
    return r.outcome === 'kept' ? `Home ${r.home}: its retained messages did not settle; nothing deleted yet, run it again`
      : `Home ${r.home}: ${r.outcome}`;
  }
  return `${r.hash}  ${r.state}  ends ${day(r.expires_at)}  enter by ${day(r.redeem_by)}  home ${r.home || '-'}`;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    const { json, ...command } = commandOf(process.argv.slice(2));
    let by = whoRuns();
    if (!by && command.op.startsWith('people ')) {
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
