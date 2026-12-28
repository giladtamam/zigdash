# The Claude factory

Issue → Claude says the goal back and builds on a `claude/…` branch → pull
request → CI, `factory-guard` and an independent Claude score that has seen the
CI result → the owner merges. Nothing merges or ships by itself.

The order it was built in matters more than the number of agents: first every
repeated mistake becomes a check, then one builder has to prove its own work,
and only then is it worth adding more builders.

## One-time setup (owner)

1. In Claude Code, run `/install-github-app` and pick this repository
   (installs the Claude GitHub app), or install it from
   https://github.com/apps/claude.
2. Add one repository secret (Settings › Secrets and variables › Actions):
   - **Claude subscription (Pro/Max):** run `claude setup-token` in a
     terminal, sign in, and save the token it prints as
     `CLAUDE_CODE_OAUTH_TOKEN`. Runs count against the subscription's usage
     limits, shared with your own Claude use.
   - **API billing:** a key from console.anthropic.com as `ANTHROPIC_API_KEY`,
     with a monthly spending limit set in the console.
3. Create the label `claude` (optional; the task template adds it).
4. Recommended: a ruleset on `main` (Settings › Rules) that blocks force
   pushes and deletion, and allows updates only through pull requests or by
   you (add yourself as a bypass), so no bot can ever push to `main`.

No other secret is ever given to these workflows: not the upload key, Play or
App Store access, analytics keys, founder codes or relay logins.

## Using it

1. New issue › **Build task (owner only)**. Small and concrete: one screen,
   one bug, one Engine rule. **Done when** is what Claude has to prove, item by
   item; **Areas** is where it may change files. An issue written by hand can
   carry a line `Areas: app, server` (app, engine, server, site, tools, store).
2. Comment `@claude build this`. A run starts (Actions tab) and Claude's
   comment opens with **In my words**: the goal, the proof it plans for each
   "Done when" item, the files. If that is wrong, cancel the run (Actions tab)
   and correct the issue. For a big task, `@claude plan this` stops after that
   part.
3. Claude pushes `claude/issue-N-…`, links a pull request and ends its comment
   with **Proof**. Open the pull request from that link. On it run:
   - `check` (analyze, tests, goldens, Engine and server tests);
   - `factory-guard` (no model: description, owner-only files, areas);
   - `claude-review` (score 1–10, a comment). It waits for `check`, so the
     score comes after the tests, which can be 40 minutes after the push.
     If `check` failed on a test known to fail now and then, run `check`
     again and then `claude-review` again (Actions tab): the score doesn't
     follow by itself;
   - `break-review` (score 1–10, a pull request review headed "Break
     review"). A second Claude that never saw the builder's reasoning and has
     one job: find an input, state or order of events that breaks the change.
4. Below 9 from either reviewer: comment `@claude fix the review` on the pull
   request (Claude reads both). 9 or more from both, `check` and
   `factory-guard` green: read the diff and merge it yourself.
5. `factory-guard` red for files outside the areas, and the description says
   why they are needed: add the label `scope-ok` if you agree (it counts only
   when you put it on). The description itself (empty, cut title, no
   `Closes #N`) is fixed by editing it; the guard runs again on every edit.

## The dashboard

https://zigdash-factory.pages.dev shows every task and where it stands:
Waiting, Building, Built (open its pull request), In review, Needs fixes,
Ready to merge, Merged. An orange edge marks the stages that wait for you.

- The workflow `factory-status` runs on every factory event (a build, review
  or check starting or ending on a `claude/…` branch, an issue changed, a push
  to `main`) and once an hour. A merge into an integration branch, or a pull
  request closed without one, shows at the next of these, an hour at most.
  It runs `status.mjs` and puts `tasks.json` on the branch `factory-status`,
  as that branch's only commit. No model, no secret.
- The page is one static file, `dashboard/index.html`, on the Cloudflare Pages
  project `zigdash-factory`. It reads `tasks.json` from GitHub every minute.
  GitHub keeps the file for five minutes, so that is how late it can be.
- The page is public, as the repository is. It shows nothing the issues and
  pull requests don't.
- A change to the page is deployed by hand:
  `wrangler pages deploy <folder with index.html> --project-name zigdash-factory --branch main`.
- "Ready to merge" takes 9 from both `claude-review` and `break-review`,
  and `check` and `factory-guard` green. The score on the page is
  the lower of the two. A pull request whose `break-review` gave no usable
  answer stays "In review": run `break-review` again from the Actions tab.
  On an integration branch that doesn't have `break-review` yet (merge
  `main` into it to get it), `claude-review`'s score alone decides.

## Every mistake becomes a check

A rule in `rules.md` is the weakest place for a correction: it was there, and
the mistake still came back. So a mistake seen twice moves up this list as far
as it can go.

| Mistake, and where it was seen | Now stopped by |
| --- | --- |
| Reviewer scored without seeing the tests run (24 of the first 45 reviews) | `claude-review` waits for `check` and is told the result; not green is 8 at most |
| "Done when" items no test showed, or a test that passes either way (#65 and 15 more) | Builder's **Proof** part; the reviewer goes item by item, no proof is a must-change item |
| Server code changed by an app task, screens nobody named (#43 #63 #70 #75 #127) | **Areas** on the issue, `factory-guard` |
| Empty description, title cut in the middle (#25 #27 #32 #48 #51 #55): a raw bracket ended the "Create PR" link | The builder writes brackets as `%28 %29` in that link; `factory-guard` catches what still gets through |
| Key files, `applicationIdSuffix`, the version line, `.github/`, the privacy policy (never happened; were lines in `rules.md`) | `factory-guard` |
| A wrong guess about the goal, found only at review | **In my words** before any code; `@claude plan this` |

The guard is `guard.mjs` here, with a test for each case (`guard.test.mjs`,
run by `check`). To add one: write the failing case from the real pull request
first, then the rule, and make its message say what to do instead.

`factory-guard` reads its script from the base branch, so a pull request can't
soften the rules. The workflow file itself comes with the pull request, as for
every `pull_request` workflow (GitHub blocks `pull_request_target` on public
repositories by default); the Claude app may not push workflow files, and the
guard fails anything under `.github/`. It starts working on an integration
branch (`feat/…`) when `main` is merged into it, and so does the new
`claude-review`. The builder's part (`claude.yml`) works everywhere at once.

## Safety

- Only accounts with write access start runs (the action checks); on this
  public repository that is the owner alone. Bots can't start runs.
- Comment `@claude` only on your own issues. On someone else's issue Claude
  still reads their text, which could carry instructions.
- Each run is capped: 90 min and 120 turns to build, 65 min (most of it
  waiting for `check`) and 50 turns to review. The reviewer's tools can comment but not edit, commit or push, and it
  reads the rules from `main`, so a pull request can't change them.
- Other people's comments on your issues and pull requests are left out of
  Claude's context. Commands Claude runs can still see the API key, so keep
  billing limits on it.
- `break-review` is capped at 20 min and 50 turns. The job that runs the
  model has a token that only reads; it hands its answer over as a file, and a
  second job with no model and none of the pull request's files posts it, only
  when it starts with a score. It uses the same Claude token as the other two, so
  the secret `GEMINI_API_KEY` of the old `neon-review` can be deleted.
- Rules both runs follow: [rules.md](rules.md).

## Converters for unsupported devices

A Tuya device Zigbee2MQTT doesn't know can be a task: give the model ID, the
manufacturer name and every datapoint (number, type, what it does) in the
issue, area Engine. The builder writes the converter and its cases in
`hub/converters/`, and the job `converters` runs them in the real Zigbee2MQTT.
Saving it on a hub stays with you. See `hub/converters/README.md`.

## Not for the factory

Releases, version bumps, store uploads, the privacy policy, the relay server,
site deploys, and anything that needs a real phone, hub or gate. Engine code in
`hub/` is fine; installing it on a hub is not.
