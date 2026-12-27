// The factory's tasks as one JSON file, for the "Factory tasks" dashboard:
// every issue labelled `claude`, its stage, runs, pull requests, score and CI.
// Reads only, through `gh` (signed in), from inside a checkout of the repo.
//
//   node .github/claude/status.mjs > tasks.json
//
// The file carries its own code (meta), so a reader can check how each row
// was worked out.

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

function gh(args) {
  for (let attempt = 1; ; attempt += 1) {
    try {
      return execFileSync('gh', args, { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe'] });
    } catch (e) {
      if (attempt === 4) throw e;
      execFileSync('sleep', [String(attempt * 5)]);
    }
  }
}
const api = (path) => JSON.parse(gh(['api', '--paginate', '--slurp', path])).flat();

const repo = JSON.parse(gh(['repo', 'view', '--json', 'nameWithOwner'])).nameWithOwner;
const minutes = (from, to) => Math.round((new Date(to) - new Date(from)) / 60000);

const issues = api(`repos/${repo}/issues?labels=claude&state=all&per_page=100`).filter((i) => !i.pull_request);
const pulls = api(`repos/${repo}/pulls?state=all&per_page=100`).filter((p) => p.head.ref.startsWith('claude/'));
const runs = JSON.parse(gh(['run', 'list', '--workflow', 'claude.yml', '--limit', '500',
  '--json', 'databaseId,displayTitle,status,conclusion,createdAt,updatedAt,url']));

// The reviewer's latest score, and CI on the pull request's last commit.
function scoreOf(number) {
  const mine = api(`repos/${repo}/issues/${number}/comments?per_page=100`)
    .filter((c) => c.user.login === 'github-actions[bot]' && /Score:\s*\d+\s*\/\s*10/.test(c.body));
  const last = mine.pop();
  return last ? Number(last.body.match(/Score:\s*(\d+)\s*\/\s*10/)[1]) : null;
}
function checksOf(sha) {
  const all = api(`repos/${repo}/commits/${sha}/check-runs?per_page=100`).flatMap((r) => r.check_runs || [r]);
  const worst = (names) => {
    const mine = all.filter((c) => names(c.name));
    if (!mine.length) return null;
    if (mine.some((c) => c.status !== 'completed')) return 'running';
    if (mine.some((c) => ['failure', 'timed_out', 'cancelled'].includes(c.conclusion))) return 'failed';
    return 'passed';
  };
  const ci = ['analyze-and-test', 'engine', 'workers', 'verifier', 'shelly'];
  return { check: worst((n) => ci.includes(n)), guard: worst((n) => n === 'guard') };
}

const rows = issues.map((issue) => {
  const mine = pulls.filter((p) => p.head.ref.startsWith(`claude/issue-${issue.number}-`))
    .sort((a, b) => a.number - b.number);
  const pr = mine.filter((p) => p.state === 'open').pop() || mine.filter((p) => p.merged_at).pop() || mine[mine.length - 1] || null;
  const itsRuns = runs.filter((r) => r.displayTitle === issue.title || (pr && r.displayTitle === pr.title));
  const running = itsRuns.find((r) => r.status !== 'completed');
  const done = itsRuns.filter((r) => r.status === 'completed');
  const score = pr ? scoreOf(pr.number) : null;
  const { check, guard } = pr && pr.state === 'open' ? checksOf(pr.head.sha) : { check: null, guard: null };

  let stage;
  if (running) stage = 'Building';
  else if (pr && pr.state === 'open') {
    if (score === null || check === 'running') stage = 'In review';
    else if (score >= 9 && check !== 'failed' && guard !== 'failed') stage = 'Ready to merge';
    else stage = 'Needs fixes';
  } else if (pr && pr.merged_at) stage = 'Merged';
  else if (issue.state === 'closed') stage = 'Closed';
  else if (done.length) stage = 'Built';
  else stage = 'Waiting';

  const last = pr?.merged_at || running?.createdAt || pr?.updated_at || issue.updated_at;
  return {
    issue: issue.number,
    task: issue.title.replace(/^Task:\s*/, ''),
    stage,
    branch: pr ? pr.base.ref : (issue.labels.map((l) => l.name).find((n) => !['claude'].includes(n)) || 'main'),
    labels: issue.labels.map((l) => l.name).filter((n) => n !== 'claude').join(', '),
    pull_request: pr ? pr.number : null,
    pull_requests: mine.length,
    score,
    check,
    guard,
    runs: itsRuns.length,
    run_minutes: done.reduce((sum, r) => sum + minutes(r.createdAt, r.updatedAt), 0),
    opened: issue.created_at,
    merged: pr?.merged_at || null,
    hours_to_merge: pr?.merged_at ? Math.round(minutes(issue.created_at, pr.merged_at) / 6) / 10 : null,
    updated: last,
    url: pr && stage !== 'Waiting' ? pr.html_url : issue.html_url,
    run_url: running ? running.url : null,
  };
}).sort((a, b) => new Date(b.updated) - new Date(a.updated));

process.stdout.write(JSON.stringify({
  rows,
  meta: [
    { label: 'status.mjs', value: readFileSync(fileURLToPath(import.meta.url), 'utf8'), type: 'code', lang: 'javascript' },
    { label: 'Input', value: `GitHub: ${repo} (issues labelled claude, claude/… pull requests, runs of claude.yml)` },
    { label: 'Read at', value: new Date().toISOString() },
  ],
}));
