// node --test .github/claude/guard.test.mjs
// Each case is a mistake a past pull request made, or the same one done right.

import assert from 'node:assert/strict';
import { test } from 'node:test';

import { areasOf, judge } from './guard.mjs';

const BODY = 'Adds the invite row to the People screen and its widget test. Closes #69.\n\nTested: flutter test test/features/people (41 passed, 0 skipped).';
const FORM = (areas) => `### Goal\n\nInvites on the People screen.\n\n### Done when\n\n- a test\n\n### Areas\n\n${areas}\n\n### Where\n\n_No response_`;

const pr = (over = {}) => ({
  title: 'People: invites on the owner\'s screen',
  body: BODY,
  branch: 'claude/issue-69-20261205-0513',
  labels: [],
  files: [{ path: 'lib/features/people/people_screen.dart' }, { path: 'test/features/people/people_screen_test.dart' }],
  issue: { number: 69, body: FORM('App') },
  ...over,
});

const one = (result, pattern) => {
  assert.equal(result.problems.length, 1, result.problems.join('\n'));
  assert.match(result.problems[0], pattern);
};

test('a clean pull request passes', () => {
  assert.deepEqual(judge(pr()), { problems: [], notes: [] });
});

test('#70: an app task that changes the verifier is stopped, and told the way out', () => {
  const r = judge(pr({ files: [{ path: 'lib/features/people/people_client.dart' }, { path: 'relay/verifier/people.mjs' }] }));
  one(r, /Outside the areas of issue #69 \(app\): relay\/verifier\/people\.mjs\./);
  assert.match(r.problems[0], /scope-ok/);
});

test('the same change passes when the issue names both areas', () => {
  const files = [{ path: 'lib/features/people/people_client.dart' }, { path: 'relay/verifier/people.mjs' }];
  assert.deepEqual(judge(pr({ files, issue: { number: 69, body: FORM('App, Server (relay/)') } })).problems, []);
});

test('the owner can allow it with the label scope-ok', () => {
  const r = judge(pr({ labels: ['claude', 'scope-ok'], files: [{ path: 'relay/verifier/people.mjs' }] }));
  assert.deepEqual(r.problems, []);
  assert.equal(r.notes.length, 1);
});

test('the glossary, the design notes and the front page are free for every task', () => {
  assert.deepEqual(judge(pr({ files: [{ path: 'CONTEXT.md' }, { path: 'docs/adr/0031-people.md' }, { path: 'README.md' }, { path: '.gitignore' }, { path: 'lib/main.dart' }] })).problems, []);
});

test('a site task may change the site builder but no other tool', () => {
  const issue = { number: 69, body: FORM('Site (landing/)') };
  assert.deepEqual(judge(pr({ issue, files: [{ path: 'landing/gate/index.html' }, { path: 'tool/build_site.py' }] })).problems, []);
  one(judge(pr({ issue, files: [{ path: 'tool/build_release.sh' }] })), /tool\/build_release\.sh/);
});

test('an older issue with no areas is not checked, and says so', () => {
  const r = judge(pr({ issue: { number: 69, body: '### Goal\n\nSomething.' }, files: [{ path: 'relay/verifier/people.mjs' }] }));
  assert.deepEqual(r.problems, []);
  assert.match(r.notes[0], /names no areas/);
});

test('a hand-written issue can name its areas in one line', () => {
  assert.deepEqual(areasOf('Read first: monitor.sh\n\nAreas: server\n'), ['server']);
  assert.deepEqual(areasOf('**Areas:** app, Engine and the verifier'), ['app', 'engine', 'server']);
  assert.equal(areasOf('The app shows a row.'), null);
  assert.deepEqual(areasOf('## Areas\n- app\n- server\n'), ['app', 'server']);
  assert.deepEqual(areasOf('### Areas\r\n\r\nApp (lib/, test/, android/, ios/), Engine (hub/, node-red/)\r\n\r\n### Where\r\n\r\nrelay'), ['app', 'engine']);
});

test('the form\'s own option labels each mean one area', () => {
  const labels = { 'App (lib/, test/, android/, ios/)': 'app', 'Engine (hub/, node-red/)': 'engine', 'Server (relay/)': 'server',
    'Site (landing/)': 'site', 'Tools (tool/)': 'tools', 'Store text (store/, fastlane/)': 'store' };
  for (const [label, area] of Object.entries(labels)) assert.deepEqual(areasOf(FORM(label)), [area], label);
});

test('a rename is judged at both ends', () => {
  const issue = { number: 69, body: FORM('App') };
  one(judge(pr({ issue, files: [{ path: 'docs/old-privacy.md', status: 'renamed' }, { path: 'store/PRIVACY.md', status: 'moved' }] })), /store\/PRIVACY\.md: the privacy policy/);
  one(judge(pr({ issue, files: [{ path: 'lib/x.mjs', status: 'renamed' }, { path: 'relay/x.mjs', status: 'moved' }] })), /Outside the areas.*relay\/x\.mjs/);
});

test('a branch with no issue is checked for everything but areas', () => {
  const r = judge(pr({ branch: 'claude/project-thread-5pok2z', issue: null, files: [{ path: 'relay/verifier/people.mjs' }] }));
  assert.deepEqual(r.problems, []);
  assert.match(r.notes[0], /No issue behind this branch/);
});

test('#48: an empty description', () => {
  one(judge(pr({ body: '' })), /has no description/);
  one(judge(pr({ body: '<!-- write here -->\n\nCloses #69' })), /has no description/);
});

test('a description that never names its issue', () => {
  one(judge(pr({ body: BODY.replace('Closes #69.', 'Done.') })), /Closes #69/);
  one(judge(pr({ body: BODY.replace('#69', '#690') })), /Closes #69/);
  assert.deepEqual(judge(pr({ body: BODY.replace('#69', 'https://github.com/o/r/issues/69') })).problems, []);
});

test('#32 and #51: a title cut in the middle', () => {
  one(judge(pr({ title: 'Verifier: ZigGate people store and signed sessions (#31' })), /title is cut off/);
  one(judge(pr({ title: 'Verifier: invites, members and phone approvals (people P7' })), /title is cut off/);
  one(judge(pr({ title: 'Engine: zigdash/gate/<key>/state for Shelly gates…' })), /title is cut off/);
  assert.deepEqual(judge(pr({ title: 'Engine: `zigdash/gate/<key>/state` for Shelly gates (#13)' })).problems, []);
  assert.deepEqual(judge(pr({ title: 'Setup: step 1) asks for the hub, in `code' })).problems, []);
});

test('the factory\'s own files and the privacy policy are the owner\'s, whatever the issue says', () => {
  const issue = { number: 69, body: FORM('App, Store text (store/, fastlane/), Site (landing/)') };
  one(judge(pr({ issue, files: [{ path: '.github/workflows/check.yml' }] })), /\.github\/workflows\/check\.yml: the factory's own files/);
  one(judge(pr({ issue, labels: ['scope-ok'], files: [{ path: '.github/claude/rules.md' }] })), /the factory's own files/);
  one(judge(pr({ issue, files: [{ path: 'store/PRIVACY.md' }] })), /privacy policy/);
  one(judge(pr({ issue, files: [{ path: 'docs/privacy.md' }] })), /privacy policy/);
  one(judge(pr({ issue, files: [{ path: 'landing/de/privacy/index.html' }] })), /privacy policy/);
  assert.deepEqual(judge(pr({ issue, files: [{ path: 'store/listing.md' }] })).problems, []);
});

test('a converter task adds converters and cases, never the check that runs them', () => {
  const issue = { number: 70, body: FORM('Engine (hub/, node-red/)') };
  one(judge(pr({ issue, files: [{ path: 'hub/test/z2m/converters.test.ts' }] })), /the converters' check is the owner's/);
  one(judge(pr({ issue, labels: ['scope-ok'], files: [{ path: 'hub/test/z2m/converters.sh' }] })), /the converters' check is the owner's/);
  assert.deepEqual(judge(pr({ issue, files: [{ path: 'hub/converters/a_panel.mjs' }, { path: 'hub/converters/a_panel.cases.json' }] })).problems, []);
});

test('a key file is refused; removing one is fine', () => {
  for (const path of ['android/key.properties', '.analytics_key_selfhost', 'android/app/upload.jks', 'relay/.env', 'tool/.telegram_bot', 'ios/AuthKey_ABC.p8']) {
    one(judge(pr({ issue: null, files: [{ path, status: 'added' }] })), /looks like a key or a secret/);
  }
  assert.deepEqual(judge(pr({ issue: null, files: [{ path: 'relay/.env', status: 'removed' }] })).problems, []);
  assert.deepEqual(judge(pr({ issue: null, files: [{ path: 'lib/core/key_properties.dart' }, { path: 'relay/verifier/environment.mjs' }] })).problems, []);
  // Certificates made for the tests, and example files, are in the repo on purpose.
  assert.deepEqual(judge(pr({ issue: null, files: [{ path: 'test/fixtures/tls/test_only_key.pem' }, { path: 'relay/verifier/test/apple/root.pem' }, { path: 'relay/.env.example' }] })).problems, []);
  one(judge(pr({ issue: null, files: [{ path: 'android/app/src/test/upload.jks' }] })), /looks like a key or a secret/);
});

test('the version line and applicationIdSuffix', () => {
  const patch = '@@ -1,6 +1,6 @@\n name: zigdash\n-version: 3.22.2+180\n+version: 3.22.3+181\n';
  one(judge(pr({ files: [{ path: 'pubspec.yaml', patch }] })), /version line changed/);
  const dep = '@@ -40,6 +40,7 @@\n   drift: ^2.20.0\n+  install_referrer: ^1.2.1\n';
  assert.deepEqual(judge(pr({ files: [{ path: 'pubspec.yaml', patch: dep }] })).problems, []);
  const gradle = '@@ -30,6 +30,7 @@\n         debug {\n+            applicationIdSuffix = ".debug"\n';
  one(judge(pr({ files: [{ path: 'android/app/build.gradle.kts', patch: gradle }] })), /applicationIdSuffix/);
});

test('several mistakes are all listed at once', () => {
  const r = judge(pr({ title: 'Verifier: sign-in fixes (#38', body: '', files: [{ path: 'relay/verifier/signin.mjs' }, { path: '.github/workflows/claude.yml' }] }));
  assert.equal(r.problems.length, 4, r.problems.join('\n'));
});
