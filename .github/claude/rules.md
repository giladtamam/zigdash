# Rules for Claude runs on GitHub

Read by both workflows (`claude.yml` builds, `claude-review.yml` scores).
Kept here, not in a root CLAUDE.md, so local Claude Code sessions are not
changed by the factory.

## Scope

- Do only what the issue asks. One issue, one branch, one pull request.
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

## Review score

Two reviewers score the pull request 1–10: `claude-review` (a comment from
github-actions) and `neon-review` (a pull request review headed "Neon review",
Gemini 4 Neon). 9 or more from both means it is ready for the owner. Below 9,
each lists what must change; the owner asks for fixes with
`@claude fix the review`, which means the latest of BOTH reviews (`gh pr view
<n> --comments` lists the comment and the review).
Fix every must-change item; if the two disagree, follow the rules and say which
you followed and why. The fix push is scored again by both.
