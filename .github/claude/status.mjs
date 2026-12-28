// The factory's tasks as one JSON file, for the "Factory tasks" dashboard:
// every issue the factory worked on or is asked to (label `claude`, a
// claude/issue-N-… pull request, or a run of claude.yml that did work), with
// its stage, runs, pull request, score and CI.
// Reads only, through `gh` (signed in), from inside a checkout of the repo.
//
//   node .github/claude/status.mjs [previous tasks.json] > tasks.json
//
// With the file of the run before, the score of a pull request that was
// already merged or closed there is taken from it, not asked again: the
// workflow that keeps the dashboard current (factory-status.yml) runs on
// every factory event and has a limited number of API calls an hour.
//
// The file carries its own code (meta), so a reader can check how each row
// was worked out.

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';

export const STAGES = ['Waiting', 'Building', 'Built', 'In review', 'Needs fixes', 'Ready to merge', 'Merged', 'Closed'];

/**
 * Where a task stands. `pr` is the task's pull request (the open one, else the
 * merged one, else the last), `check` and `guard` are 'passed' | 'failed' |
 * 'running' | null on its last commit. `score` is claude-review's and
 * `breakScore` is break-review's: ready takes 9 from both. `breakRan` says
 * break-review ran on the last commit: an integration branch that doesn't have
 * the workflow yet is ready on claude-review's score alone.
 * @param {{issueOpen: boolean, running: boolean, finishedRuns: number,
 *   pr: {open: boolean, merged: boolean} | null,
 *   score: number | null, breakScore: number | null, breakRan: boolean, check: string | null, guard: string | null}} t
 */
export function stageOf(t) {
  if (t.running) return 'Building';
  if (t.pr?.open) {
    if (t.check === 'failed' || t.guard === 'failed') return 'Needs fixes';
    // No CI at all (it never started, say on a conflict) is not a pass.
    if (t.check === null || t.check === 'running' || t.guard === 'running') return 'In review';
    // One low score is enough to know, even if the other never came.
    if ([t.score, t.breakScore].some((s) => s !== null && s < 9)) return 'Needs fixes';
    return t.score === null || (t.breakRan && t.breakScore === null) ? 'In review' : 'Ready to merge';
  }
  if (t.pr?.merged) return 'Merged';
  if (!t.issueOpen) return 'Closed';
  return t.finishedRuns > 0 ? 'Built' : 'Waiting';
}

/**
 * check.yml's jobs. The Flutter tests are a matrix, named "test (0)" and on;
 * analyze-and-test is the one job they were before, still on commits pushed
 * before the split.
 */
export function isCheckJob(name) {
  return ['codegen', 'analyze', 'android', 'apk', 'engine', 'converters', 'workers', 'verifier', 'shelly', 'analyze-and-test'].includes(name) || /^test \(\d+\)$/.test(name);
}

/** The worst result among the check runs that `names` picks. */
export function worst(checkRuns, names) {
  const mine = checkRuns.filter((c) => names(c.name));
  if (!mine.length) return null;
  if (mine.some((c) => ['failure', 'timed_out', 'cancelled'].includes(c.conclusion))) return 'failed';
  if (mine.some((c) => c.status !== 'completed')) return 'running';
  return 'passed';
}

export const BREAK_HEAD = '**Break review**';

/** The score a review gives, or null: "No usable answer" has none. */
export function scoreIn(body) {
  const m = /Score:\s*(\d+)\s*\/\s*10/.exec(body || '');
  return m ? Number(m[1]) : null;
}

/** The lower of the scores that are in, or null when none is. */
export function lowest(...scores) {
  const there = scores.filter((s) => s !== null && s !== undefined);
  return there.length ? Math.min(...there) : null;
}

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

function main() {
  const api = (path) => JSON.parse(gh(['api', '--paginate', '--slurp', path])).flat();
  const repo = JSON.parse(gh(['repo', 'view', '--json', 'nameWithOwner'])).nameWithOwner;
  const minutes = (from, to) => Math.round((new Date(to) - new Date(from)) / 60000);

  const everything = api(`repos/${repo}/issues?state=all&per_page=100`);
  // A fork can name its branch claude/issue-N-… too: only this repository's count.
  const pulls = api(`repos/${repo}/pulls?state=all&per_page=100`)
    .filter((p) => p.head.ref.startsWith('claude/') && p.head.repo?.full_name === repo);
  // Every comment on an issue starts claude.yml; a run that had no "@claude"
  // from the owner is skipped in seconds and is no work.
  const runs = JSON.parse(gh(['run', 'list', '--workflow', 'claude.yml', '--limit', '1000',
    '--json', 'databaseId,displayTitle,status,conclusion,createdAt,updatedAt,url']))
    .filter((r) => r.conclusion !== 'skipped');

  const worked = new Set(runs.map((r) => r.displayTitle));
  const built = new Set(pulls.map((p) => Number((p.head.ref.match(/^claude\/issue-(\d+)-/) || [])[1])));
  // A run is known by its issue's title, and anyone can open an issue with a
  // copied title: a title alone counts only on an issue of the owner's.
  const ours = (i) => ['OWNER', 'MEMBER', 'COLLABORATOR'].includes(i.author_association);
  const issues = everything.filter((i) => !i.pull_request
    && (i.labels.some((l) => l.name === 'claude') || built.has(i.number) || (worked.has(i.title) && ours(i))));

  // Rows of the run before whose pull request can't get a new score.
  const settled = new Map();
  if (process.argv[2]) {
    try {
      for (const row of JSON.parse(readFileSync(process.argv[2], 'utf8')).rows) {
        if (row.pull_request && ['Merged', 'Closed'].includes(row.stage) && row.score !== null) settled.set(row.pull_request, ['review_score' in row ? row.review_score : row.score, row.break_score ?? null]);
      }
    } catch { /* no file of the run before, or not ours: ask for everything */ }
  }

  // [claude-review's score, break-review's score]. The first is its last
  // comment, the second its one pull request review, which it updates in place.
  const scoresOf = (pr) => {
    if (pr.state !== 'open' && settled.has(pr.number)) return settled.get(pr.number);
    const bot = (x) => x.user?.login === 'github-actions[bot]';
    const last = api(`repos/${repo}/issues/${pr.number}/comments?per_page=100`)
      .filter((c) => bot(c) && scoreIn(c.body) !== null).pop();
    const broke = api(`repos/${repo}/pulls/${pr.number}/reviews?per_page=100`)
      .filter((r) => bot(r) && (r.body || '').startsWith(BREAK_HEAD)).pop();
    return [last ? scoreIn(last.body) : null, broke ? scoreIn(broke.body) : null];
  };
  const checksOf = (sha) => {
    const all = api(`repos/${repo}/commits/${sha}/check-runs?per_page=100`).flatMap((r) => r.check_runs || []);
    // A reviewer still at work on this commit: the score on the page is the
    // one before the last push, so the checks count as running.
    const reviewers = (n) => ['review', 'break', 'break-post'].includes(n);
    const scoring = worst(all, reviewers) === 'running';
    return { breakRan: all.some((c) => c.name === 'break' && c.conclusion !== 'skipped'), check: scoring ? 'running' : worst(all, isCheckJob), guard: worst(all, (n) => n === 'guard') };
  };

  const rows = issues.map((issue) => {
    const mine = pulls.filter((p) => p.head.ref.startsWith(`claude/issue-${issue.number}-`)).sort((a, b) => a.number - b.number);
    const pr = mine.filter((p) => p.state === 'open').pop() || mine.filter((p) => p.merged_at).pop() || mine[mine.length - 1] || null;
    // Only the owner can put a label on, so a labelled issue of a stranger's counts too.
    const itsRuns = ours(issue) || mine.length || issue.labels.some((l) => l.name === 'claude')
      ? runs.filter((r) => r.displayTitle === issue.title || mine.some((p) => r.displayTitle === p.title)) : [];
    const running = itsRuns.find((r) => r.status !== 'completed');
    const done = itsRuns.filter((r) => r.status === 'completed');
    const [score, breakScore] = pr ? scoresOf(pr) : [null, null];
    const { check, guard, breakRan } = pr && pr.state === 'open' ? checksOf(pr.head.sha) : { check: null, guard: null, breakRan: false };
    const stage = stageOf({
      issueOpen: issue.state === 'open', running: !!running, finishedRuns: done.length,
      pr: pr ? { open: pr.state === 'open', merged: !!pr.merged_at } : null, score, breakScore: breakRan ? breakScore : null, breakRan, check, guard,
    });
    const labels = issue.labels.map((l) => l.name).filter((n) => n !== 'claude');
    return {
      issue: issue.number,
      task: issue.title.replace(/^Task:\s*/, ''),
      stage,
      branch: pr ? pr.base.ref : 'main',
      labels: labels.join(', '),
      pull_request: pr ? pr.number : null,
      pull_requests: mine.length,
      // The lower of the two is the one that decides, so it is the one shown.
      score: lowest(score, pr?.state === 'open' && !breakRan ? null : breakScore),
      review_score: score,
      break_score: breakScore,
      check,
      guard,
      runs: itsRuns.length,
      run_minutes: done.reduce((sum, r) => sum + minutes(r.createdAt, r.updatedAt), 0),
      opened: issue.created_at,
      merged: pr?.merged_at || null,
      hours_to_merge: pr?.merged_at ? Math.round(minutes(issue.created_at, pr.merged_at) / 6) / 10 : null,
      updated: running?.createdAt || pr?.merged_at || pr?.updated_at || issue.updated_at,
      url: pr ? pr.html_url : issue.html_url,
      run_url: running ? running.url : null,
      run_started: running ? running.createdAt : null,
    };
  }).sort((a, b) => new Date(b.updated) - new Date(a.updated));

  process.stdout.write(JSON.stringify({
    rows,
    meta: [
      { label: 'status.mjs', value: readFileSync(fileURLToPath(import.meta.url), 'utf8'), type: 'code', lang: 'javascript' },
      { label: 'Input', value: `GitHub: ${repo} (issues the factory worked on, claude/… pull requests, runs of claude.yml that were not skipped)` },
      { label: 'Read at', value: new Date().toISOString() },
    ],
  }));
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) main();
