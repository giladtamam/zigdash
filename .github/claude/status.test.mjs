import { readFileSync } from 'node:fs';
// node --test .github/claude/status.test.mjs
// One case for each stage a task can be in, and the edges between them.

import assert from 'node:assert/strict';
import { test } from 'node:test';

import { BREAK_HEAD, STAGES, isCheckJob, lowest, scoreIn, stageOf, worst } from './status.mjs';

const task = (over = {}) => ({ issueOpen: true, running: false, finishedRuns: 0, pr: null, score: null, breakScore: null, breakRan: true, check: null, guard: null, ...over });
const open = { open: true, merged: false };

test('every stage can be reached', () => {
  const seen = [
    stageOf(task()),
    stageOf(task({ running: true })),
    stageOf(task({ finishedRuns: 1 })),
    stageOf(task({ finishedRuns: 1, pr: open, check: 'running' })),
    stageOf(task({ finishedRuns: 1, pr: open, score: 7, check: 'passed' })),
    stageOf(task({ finishedRuns: 1, pr: open, score: 9, breakScore: 9, check: 'passed', guard: 'passed' })),
    stageOf(task({ issueOpen: false, finishedRuns: 2, pr: { open: false, merged: true }, score: 9 })),
    stageOf(task({ issueOpen: false })),
  ];
  assert.deepEqual(seen, STAGES);
});

test('a run that is going wins over everything else: a fix round on an open pull request is Building', () => {
  assert.equal(stageOf(task({ running: true, finishedRuns: 1, pr: open, score: 7, check: 'failed' })), 'Building');
});

test('an open pull request is In review until both the score and the checks are in', () => {
  assert.equal(stageOf(task({ pr: open })), 'In review');
  assert.equal(stageOf(task({ pr: open, score: 9, check: 'running' })), 'In review');
  assert.equal(stageOf(task({ pr: open, score: 9, check: 'passed', guard: 'running' })), 'In review');
  assert.equal(stageOf(task({ pr: open, check: 'passed' })), 'In review');
  assert.equal(stageOf(task({ pr: open, score: 9 })), 'In review');
});

test('a red check or guard needs fixes whatever the score, even before the score is in', () => {
  assert.equal(stageOf(task({ pr: open, score: 9, check: 'failed' })), 'Needs fixes');
  assert.equal(stageOf(task({ pr: open, score: 10, check: 'passed', guard: 'failed' })), 'Needs fixes');
  assert.equal(stageOf(task({ pr: open, check: 'failed' })), 'Needs fixes');
});

test('9 is ready, 8 is not; a branch with no guard yet (older integration branches) can still be ready', () => {
  assert.equal(stageOf(task({ pr: open, score: 9, breakScore: 10, check: 'passed', guard: null })), 'Ready to merge');
  assert.equal(stageOf(task({ pr: open, score: 8, breakScore: 9, check: 'passed', guard: 'passed' })), 'Needs fixes');
});

test('ready takes 9 from both reviewers; one low score is enough for Needs fixes', () => {
  const green = { pr: open, check: 'passed', guard: 'passed' };
  assert.equal(stageOf(task({ ...green, score: 10, breakScore: 7 })), 'Needs fixes');
  assert.equal(stageOf(task({ ...green, score: 9, breakScore: null })), 'In review');
  assert.equal(stageOf(task({ ...green, score: null, breakScore: 9 })), 'In review');
  assert.equal(stageOf(task({ ...green, score: 6, breakScore: null })), 'Needs fixes');
  assert.equal(stageOf(task({ ...green, score: null, breakScore: 4 })), 'Needs fixes');
});

test('a branch where break-review does not run yet is ready on the one score', () => {
  const green = { pr: open, check: 'passed', guard: null, breakRan: false };
  assert.equal(stageOf(task({ ...green, score: 9 })), 'Ready to merge');
  assert.equal(stageOf(task({ ...green, score: 8 })), 'Needs fixes');
  assert.equal(stageOf(task({ ...green })), 'In review');
});

test('a review\'s score is read from its text; one with no usable answer has none', () => {
  assert.equal(scoreIn(`${BREAK_HEAD}\n\nScore: 7/10\n\n1. …`), 7);
  assert.equal(scoreIn('Score: 10 / 10'), 10);
  assert.equal(scoreIn(`${BREAK_HEAD}\n\nNo usable answer this time (failure). See https://…`), null);
  assert.equal(scoreIn(null), null);
  assert.equal(lowest(10, 7), 7);
  assert.equal(lowest(9, null), 9);
  assert.equal(lowest(null, null), null);
});

test('a merged pull request is Merged even while the issue stays open (integration branches don\'t close issues)', () => {
  assert.equal(stageOf(task({ issueOpen: true, pr: { open: false, merged: true } })), 'Merged');
});

test('a pull request closed without a merge: the task is Built again while its issue is open, Closed after', () => {
  assert.equal(stageOf(task({ finishedRuns: 1, pr: { open: false, merged: false } })), 'Built');
  assert.equal(stageOf(task({ issueOpen: false, finishedRuns: 1, pr: { open: false, merged: false } })), 'Closed');
});

test('the worst check run decides', () => {
  const runs = [
    { name: 'engine', status: 'completed', conclusion: 'success' },
    { name: 'verifier', status: 'in_progress', conclusion: null },
    { name: 'guard', status: 'completed', conclusion: 'failure' },
    { name: 'review', status: 'completed', conclusion: 'skipped' },
  ];
  const ci = (n) => ['engine', 'verifier'].includes(n);
  assert.equal(worst(runs, ci), 'running');
  assert.equal(worst(runs, (n) => n === 'guard'), 'failed');
  assert.equal(worst(runs, (n) => n === 'engine'), 'passed');
  assert.equal(worst(runs, (n) => n === 'nothing'), null);
  assert.equal(worst([...runs, { name: 'engine', status: 'completed', conclusion: 'failure' }], ci), 'failed');
});

test("check's jobs: the test matrix and the job before the split count, reviewers don't", () => {
  for (const n of ['codegen', 'analyze', 'android', 'test (0)', 'test (7)', 'engine', 'converters', 'verifier', 'analyze-and-test']) assert.ok(isCheckJob(n), n);
  for (const n of ['guard', 'review', 'break', 'test', 'test (x)', 'status']) assert.ok(!isCheckJob(n), n);
  const runs = [
    { name: 'test (3)', status: 'completed', conclusion: 'failure' },
    { name: 'engine', status: 'completed', conclusion: 'success' },
  ];
  assert.equal(worst(runs, isCheckJob), 'failed');
});

test('every job of check.yml counts as a check job', () => {
  const yml = readFileSync(new URL('../workflows/check.yml', import.meta.url), 'utf8');
  const ids = [...yml.slice(yml.indexOf('\njobs:')).matchAll(/^ {2}([\w-]+):$/gm)].map((m) => m[1]);
  assert.ok(ids.length >= 9, ids.join(' '));
  // A matrix job is named "id (value)".
  for (const id of ids) assert.ok(isCheckJob(id) || isCheckJob(`${id} (0)`), id);
});
