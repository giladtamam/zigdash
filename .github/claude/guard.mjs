// The factory's guard: mistakes that came back in past claude/… pull requests,
// turned into checks. Run by .github/workflows/factory-guard.yml, always from
// the base branch, so a pull request can't soften it. Each message says what
// to do instead. The list of rules and where each came from:
// .github/claude/README.md, "Every mistake becomes a check".
//
//   node .github/claude/guard.mjs <pull request number>
//
// Needs `gh` signed in (GH_TOKEN) and GITHUB_REPOSITORY.

import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

// What an issue's "Areas" may name, and the paths each one covers.
export const AREAS = {
  app: ['lib/', 'test/', 'integration_test/', 'test_driver/', 'assets/', 'android/', 'ios/', 'web/',
    'drift_schemas/', 'bin/', 'pubspec.yaml', 'pubspec.lock', 'l10n.yaml', 'analysis_options.yaml'],
  engine: ['hub/', 'node-red/'],
  server: ['relay/'],
  site: ['landing/', 'tool/build_site.py', 'tool/site_tests/'],
  tools: ['tool/'],
  store: ['store/', 'fastlane/'],
};

// Words the issue form and hand-written issues use for each area.
const AREA_WORDS = {
  app: /\bapp\b/i,
  engine: /\b(engine|hub)\b/i,
  server: /\b(server|verifier|relay)\b/i,
  site: /\b(site|website|landing)\b/i,
  tools: /\btools?\b/i,
  store: /\b(store|listing)\b/i,
};

// Any task may touch these: the domain words and the design notes.
const FREE = ['CONTEXT.md', 'docs/'];

// Never from a claude/… branch, whatever the issue says.
const OWNER_ONLY = [
  { test: (p) => p.startsWith('.github/'), why: 'the factory\'s own files and workflows are the owner\'s' },
  { test: (p) => p === 'store/PRIVACY.md' || p === 'store/TERMS.md' || /^landing\/.*(privacy|terms)/.test(p), why: 'the privacy policy and the terms are the owner\'s' },
];

const SECRET_FILE = /(^|\/)(key\.properties|\.analytics_key[^/]*|\.telegram_bot|\.env(\.[^/]*)?|[^/]*founder-codes[^/]*|[^/]*\.(jks|keystore|p8|p12|pem|mobileprovision))$/;

const under = (path, prefixes) => prefixes.some((p) => (p.endsWith('/') ? path.startsWith(p) : path === p));

/** The areas an issue names: the form's "### Areas" section, or a line "Areas: app, server". */
export function areasOf(issueBody) {
  const body = issueBody || '';
  const section = body.match(/^#{2,3}\s*Areas?\s*\n+([\s\S]*?)(?=\n#{2,3}\s|$)/m);
  const line = body.match(/^\s*\**Areas?\**\s*:\s*(.+)$/im);
  const text = section ? section[1] : line ? line[1] : null;
  if (text === null) return null;
  return Object.keys(AREAS).filter((a) => AREA_WORDS[a].test(text));
}

function balanced(text) {
  const pairs = { ')': '(', ']': '[' };
  const open = [];
  for (const ch of text) {
    if (ch === '(' || ch === '[') open.push(ch);
    else if (pairs[ch] && open.pop() !== pairs[ch]) return false;
  }
  return open.length === 0 && (text.match(/`/g) || []).length % 2 === 0;
}

/**
 * @param {{title: string, body: string, branch: string, labels: string[],
 *   files: {path: string, status?: string, patch?: string}[],
 *   issue?: {number: number, body: string} | null}} pr
 * @returns {{problems: string[], notes: string[]}}
 */
export function judge(pr) {
  const problems = [];
  const notes = [];
  const issueNumber = pr.issue?.number ?? null;

  // 1. The pull request's own text. Empty in #25 #27 #32 #48, the title cut
  //    in #25 #27 #32 #48 #51 #55; the reviewers had to guess what it was for.
  const title = (pr.title || '').trim();
  if (!balanced(title) || /(…|\.\.\.)$/.test(title)) {
    problems.push(`The title is cut off: "${title}". Write a whole title of at most 70 characters, with every bracket closed.`);
  }
  const body = (pr.body || '').replace(/<!--[\s\S]*?-->/g, '').trim();
  if (body.length < 80) {
    problems.push('The pull request has no description. Say what changed and why, what was tested, and what is left open.');
  } else if (issueNumber && !new RegExp(`#${issueNumber}\\b`).test(body)) {
    problems.push(`The description doesn't name its issue. Add a line "Closes #${issueNumber}" (or "Part of #${issueNumber}" when more parts follow).`);
  }

  // 2. Files that are the owner's alone.
  for (const f of pr.files) {
    const hit = OWNER_ONLY.find((o) => o.test(f.path));
    if (hit) problems.push(`${f.path}: ${hit.why}. Take the file out of this pull request and say in a comment what you needed there.`);
    if (SECRET_FILE.test(f.path) && f.status !== 'removed') {
      problems.push(`${f.path} looks like a key or a secret. Take it out of the branch's history, not only out of the last commit, and tell the owner: a pushed secret must be replaced.`);
    }
    const added = (f.patch || '').split('\n').filter((l) => l.startsWith('+') && !l.startsWith('+++'));
    if (f.path === 'pubspec.yaml' && added.some((l) => /^\+version:/.test(l))) {
      problems.push('pubspec.yaml: the version line changed. Versions are set at release, by the owner. Put the old line back.');
    }
    if (f.path === 'android/app/build.gradle.kts' && added.some((l) => /applicationIdSuffix/.test(l))) {
      problems.push('android/app/build.gradle.kts: an applicationIdSuffix line was added. It splits the app into two on the phone. Remove it.');
    }
  }

  // 3. Files outside what the issue asked for. Must-change in #43 #63 #70 #75
  //    #127: server code changed by an app task, a screen nobody named.
  const areas = pr.issue ? areasOf(pr.issue.body) : null;
  if (!pr.issue) {
    notes.push('No issue behind this branch (its name is not claude/issue-N-…), so the areas were not checked.');
  } else if (areas === null || areas.length === 0) {
    notes.push(`Issue #${issueNumber} names no areas, so they were not checked. New tasks get them from the Build task form; an older issue can add a line "Areas: app, server".`);
  } else if (pr.labels.includes('scope-ok')) {
    notes.push('Label scope-ok: the owner allowed files outside the issue\'s areas.');
  } else {
    const allowed = areas.flatMap((a) => AREAS[a]);
    const outside = pr.files.map((f) => f.path)
      .filter((p) => !under(p, allowed) && !under(p, FREE) && !OWNER_ONLY.some((o) => o.test(p)));
    if (outside.length) {
      const shown = outside.slice(0, 8).join(', ') + (outside.length > 8 ? ` and ${outside.length - 8} more` : '');
      problems.push(`Outside the areas of issue #${issueNumber} (${areas.join(', ')}): ${shown}. Take these changes out. If the task can't be done without them, leave them in, say why in the description, and the owner decides (label scope-ok).`);
    }
  }

  return { problems, notes };
}

function gh(args) {
  return execFileSync('gh', args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
}

function main() {
  const number = process.argv[2];
  const repo = process.env.GITHUB_REPOSITORY;
  if (!/^\d+$/.test(number || '') || !repo) {
    console.error('usage: GITHUB_REPOSITORY=owner/name node guard.mjs <pull request number>');
    process.exit(2);
  }
  const pull = JSON.parse(gh(['api', `repos/${repo}/pulls/${number}`]));
  const files = JSON.parse(gh(['api', '--paginate', '--slurp', `repos/${repo}/pulls/${number}/files?per_page=100`]))
    .flat().map((f) => ({ path: f.filename, status: f.status, patch: f.patch }));
  const branch = pull.head.ref;
  const m = branch.match(/^claude\/issue-(\d+)-/);
  let issue = null;
  if (m) {
    const got = JSON.parse(gh(['api', `repos/${repo}/issues/${m[1]}`]));
    issue = { number: Number(m[1]), body: got.body || '' };
  }
  const { problems, notes } = judge({
    title: pull.title, body: pull.body || '', branch, labels: pull.labels.map((l) => l.name), files, issue,
  });
  for (const n of notes) console.log(`note: ${n}`);
  for (const p of problems) console.log(`::error::${p.replace(/\n/g, ' ')}`);
  if (problems.length) {
    console.log(`\n${problems.length} to fix. What each rule is for: .github/claude/README.md`);
    process.exit(1);
  }
  console.log(`factory-guard: ${files.length} files, nothing to fix.`);
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) main();
