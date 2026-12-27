// node --test .github/claude/status.test.mjs
// One case for each stage a task can be in, and the edges between them.

import assert from 'node:assert/strict';
import { test } from 'node:test';

import { STAGES, stageOf, worst } from './status.mjs';

const task = (over = {}) => ({ issueOpen: true, running: false, finishedRuns: 0, pr: null, score: null, check: null, guard: null, ...over });
const open = { open: true, merged: false };

test('every stage can be reached', () => {
  const seen = [
    stageOf(task()),
    stageOf(task({ running: true })),
    stageOf(task({ finishedRuns: 1 })),
    stageOf(task({ finishedRuns: 1, pr: open, check: 'running' })),
    stageOf(task({ finishedRuns: 1, pr: open, score: 7, check: 'passed' })),
    stageOf(task({ finishedRuns: 1, pr: open, score: 9, check: 'passed', guard: 'passed' })),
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
  assert.equal(stageOf(task({ pr: open, score: 9, check: 'passed', guard: null })), 'Ready to merge');
  assert.equal(stageOf(task({ pr: open, score: 8, check: 'passed', guard: 'passed' })), 'Needs fixes');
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
