# Rules for Claude runs on GitHub

Read by both workflows (`claude.yml` builds, `claude-review.yml` scores).
Kept here, not in a root CLAUDE.md, so local Claude Code sessions are not
changed by the factory.

## First, in your own words

Before any code, start your comment with **In my words**: the goal as you
understand it, each "Done when" item with the test or picture that will show
it, and the files you expect to change. A wrong guess then costs the owner one
message, not a whole run.

- If the issue has no "Done when" you can test, post that part and stop.
- If the comment that started you asks only for a plan (`@claude plan this`),
  post that part and stop.
- On a pull request (`@claude fix the review`) skip this part: go to the
  review items.

## Scope

- Do only what the issue asks. One issue, one branch, one pull request.
- Change files only in the issue's **Areas**. `factory-guard` fails the pull
  request otherwise and names the files. If the task truly can't be done
  without one of them, keep it, say why in the description, and the owner
  decides. `CONTEXT.md` and `docs/` are free for every task.
- If the issue is unclear or too big for one pull request, say so in a
  comment and stop. Don't guess.
- Never merge, tag, release, or touch `main` directly.
- Out of scope here, always left to the owner: Play and App Store uploads,
  version bumps in `pubspec.yaml`, the privacy policy, the relay server,
  `landing/` deploys, and anything that needs a real phone, hub or gate
  (installing on a hub, SSH, pressing a relay). Engine code in `hub/` is in
  scope; running it on a real hub is not.

## Never commit

- Secrets of any kind: keys, tokens, passwords, `key.properties`,
  `.analytics_key*`, keystores, founder codes. If you see one, stop and say so.
- An `applicationIdSuffix` line in `android/app/build.gradle.kts`.
- Files unrelated to the issue. Stage paths one by one, never `git add -A`.
- Anything under `.github/`, the privacy policy or the terms.

`factory-guard` checks what a file name or a changed line can show: key files,
`applicationIdSuffix`, `.github/`, the policy, the version line. A secret
inside an ordinary file it can't see: that stays with you.

## Code

- Match the surrounding code: naming, comment density, idiom. Words in
  `CONTEXT.md` are the domain words (Home, tile, dashboard, Engine…).
- UI: one action per screen, short labels, no explanations or footnotes in
  the UI. New user-facing strings go through l10n (`lib/l10n/*.arb`, English
  first; other languages may be AI-translated).
- Add or update tests for what you change.

## Checks before you push

- `flutter analyze` clean.
- `flutter test` for the parts you touched. Golden images only render on
  Linux: if a golden changes on purpose, update it with
  `flutter test --update-goldens <file>` and say so in the PR.
- Generated code current: `dart run build_runner build --delete-conflicting-outputs`.
- Strings changed: `flutter gen-l10n`, and commit the regenerated
  `lib/l10n/app_localizations*.dart` files.
- Hub Engine changes (`hub/src/*`, `node-red/*`): `node hub/build.mjs`, then
  `node --test hub/test/*.test.js`.
- Converters (`hub/converters/*`): `hub/test/z2m/converters.sh`. It clones
  and installs Zigbee2MQTT first: give the command ten minutes.

## Proof

A task is done when each "Done when" item is shown, not when the code is
written. End your comment with **Proof**:

- for each "Done when" item, the test that shows it (file and test name). It
  must fail without your change: a test that passes either way shows nothing.
- every command you ran, with how many tests passed, failed and were skipped.
  A skipped test is not a pass: say which and why.
- what only a real phone, hub or gate can show, under "For the owner to try".

What counts, by area:

- **App screen or tile:** a widget test that goes the way a user would (taps,
  not calls into the notifier), through the real router when the change is
  about where the user lands. A changed look also needs its golden picture
  (`test/goldens/`, rendered here on Linux).
- **Engine (`hub/`):** a test in `hub/test/` against the fake devices there,
  through the MQTT messages a real hub would get.
- **Converter (`hub/converters/`):** its `.cases.json`, with a case for every
  datapoint each way it is used, run by `hub/test/z2m/converters.sh` in the
  real Zigbee2MQTT. Never a stand-in for Zigbee2MQTT written for the test. The
  datapoints come from the issue: if one is missing there, stop and ask, don't
  guess. See `hub/converters/README.md`.
- **Server (`relay/`):** a test in `relay/verifier/test` through the HTTP or
  MQTT entry; `relay/deploy/test` for the watch. They need Mosquitto, which
  this run doesn't have: write them, say in Proof that only `check` runs
  them, and the reviewer reads its result.
- **Site (`landing/`):** the page as `tool/build_site.py` builds it. No job
  runs `tool/site_tests` yet, so a site change is for the owner to open and
  read: say which pages under "For the owner to try".

The description of the pull request says what changed and why and names the
issue (`Closes #N`, or `Part of #N` when more parts follow). In the link you
post for creating it, write every bracket as `%28` and `%29`, in the title and
in the text: a raw bracket ends the link, which cuts the title there and loses
the description. `factory-guard` fails an empty or cut one.

## Review score

Two reviewers score the pull request 1–10: `claude-review` (a comment from
github-actions) and `break-review` (a pull request review headed "Break
review"). 9 or more from both means it is ready for the owner. Below 9,
each lists what must change; the owner asks for fixes with
`@claude fix the review`, which means the latest of BOTH reviews (`gh pr view
<n> --comments` lists the comment and the review).
Fix every must-change item; if the two disagree, follow the rules and say which
you followed and why. The fix push is scored again by both.

`claude-review` waits for `check` and is told its result: not green means 8 at
most. It also goes through "Done when" item by item, and an item with no proof
is a must-change item.

`break-review` never reads the rules and gives no opinion on style: it only
tries to break the change (odd inputs, twice at once, restart, offline, someone
without the right, tests that pass either way) and lists each break with the
steps. A break it lists is fixed together with a test that fails without the
fix. If you are sure a listed break can't happen, don't change the code for it:
say why in the pull request, with the line that prevents it.

## When a mistake comes back

A mistake that a reviewer or the owner had to point out twice gets fixed where
it can't come back, in this order: change the code so the wrong way isn't
possible; else a lint rule or a test whose message says what to do instead;
a line in this file only when it takes judgment. When you fix a review item of
that kind, add the test or lint in the same pull request (in the issue's
areas; the checks under `.github/` are the owner's).
