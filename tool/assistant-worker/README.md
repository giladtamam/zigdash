# ZigDash assistant Worker

The server half of the in-app troubleshooting assistant
(docs/design/assistant-in-app-2026-11.md). A Cloudflare Worker that takes the
app's Support details, triage answers, locale and conversation, prepends the
system prompt and the knowledge text, calls the Claude API once and returns
the answer. It stores no bodies and logs none; a Durable Object keeps only
money, calls in flight and hourly counts (docs/design/help-chat-fixes.md).

## Files

| File | What |
|---|---|
| `system_prompt.md` | The operator prompt (hand-written, under 80 lines) |
| `facts.md` | Facts about ZigDash the app's strings do not state (hand-written) |
| `build_knowledge.dart` | Reads `lib/l10n/app_en.arb` + `facts.md`, writes `knowledge.md`, then stamps `worker.js` from `worker.template.js` |
| `knowledge.md` | Generated; the tips, guide steps, error texts, Home Assistant help, broker-form checks, SMLIGHT notes |
| `worker.template.js` | The Worker source to edit |
| `worker.js` | Generated: the template with prompt + knowledge embedded as one string constant |
| `limiter.mjs` | The limiter, pure and synchronous: reservations, stops, calls in flight, hourly counts |
| `entry.mjs` | wrangler's `main`: re-exports `worker.js` and adds the `Limiter` Durable Object (the only file that imports `cloudflare:workers`) |
| `wrangler.toml` | Name, route, the limits as `[vars]`, the Durable Object and its migration |
| `test/*.test.mjs` | `env -u NODE_OPTIONS node --test tool/assistant-worker/test/*.test.mjs` (CI job `workers`) |
| `eval/cases.json`, `eval/run.sh` | 20 situations for hand grading |

## Regenerate

From the worktree root, with the Flutter SDK pinned in `.fvmrc` (3.47.5):

```sh
env -u NODE_OPTIONS ~/development/flutter-3.47.5/bin/dart tool/assistant-worker/build_knowledge.dart
env -u NODE_OPTIONS node --check tool/assistant-worker/worker.js
```

The output is deterministic (no timestamps): running it twice changes
nothing. Rebuild whenever `app_en.arb`, `facts.md`, `system_prompt.md` or
`worker.template.js` change, and commit `knowledge.md` and `worker.js` with
them. The script prints the sizes (chars / 4 is the token estimate) and any
string keys the lists did not pick up.

## Deploy

Only with the owner's OK. Since 2026-12 it is deployed with wrangler, not
the dashboard paste (a Durable Object needs a migration).

1. **Before the first wrangler deploy only:** download the current code from
   the dashboard and write down the vars (names and values, no secrets) to
   `~/keys/assistant-worker-backup-2026-12/`.
2. **The salt, once:** generate it into a file and set it without printing
   it or adding a newline, then delete the file:

   ```sh
   cd tool/assistant-worker
   f=$(mktemp); openssl rand -hex 32 | tr -d '\n' > "$f"
   env -u NODE_OPTIONS pnpm dlx --allow-build=esbuild --allow-build=workerd wrangler@4 secret put IP_SALT < "$f"; rm -f "$f"
   env -u NODE_OPTIONS pnpm dlx --allow-build=esbuild --allow-build=workerd wrangler@4 secret list   # shows ANTHROPIC_API_KEY and IP_SALT
   ```

   Without `IP_SALT` every call answers 503.
3. Rebuild (above), run the tests, then:

   (pnpm is this Mac's package runner; `--allow-build` lets wrangler's
   esbuild and workerd install. The dry run was checked on 2026-12-06 with
   wrangler 4.171.0, and `wrangler dev` ran the Limiter locally.)

   ```sh
   env -u NODE_OPTIONS pnpm dlx --allow-build=esbuild --allow-build=workerd wrangler@4 deploy --dry-run
   env -u NODE_OPTIONS pnpm dlx --allow-build=esbuild --allow-build=workerd wrangler@4 deploy
   ```

4. Check: the dashboard (Worker › Settings › Variables and Secrets) shows
   exactly the `[vars]` of `wrangler.toml` and no others (no `keep_vars`, so
   the old `COST_STOP_USD=60`, `PER_HOUR_ALL` and the like are gone); GET
   answers 405; one real setup question answers (the curl below).
5. The KV namespace `zigdash-assistant-rate` is no longer read. Delete it
   only with the owner's OK, a month after the deploy.

The `ANTHROPIC_API_KEY` belongs to a dedicated Anthropic workspace with a
hard monthly spend **limit** of $50 (plan W1), below which the Worker's own
stops hold: setup $3/day and $30/month, home $1/day and $10/month.

```sh
curl -s -X POST https://assistant.giladha.com/v1/chat -H 'content-type: application/json' \
  -d '{"details":"ZigDash 3.10.3 (146) · Android 14 · Pixel 7\nOpened from: Setup › No connection found\nConnection: none\nZigbee2MQTT: not found\nLast error: none\nLast scan: /24 · 254 hosts tried · 0 brokers · Wi-Fi","triage":{"running":"yes","platform":"smlight"},"locale":"en","app":"3.10.3","build":"146","messages":[]}'
```

## The endpoint

`POST /v1/chat`, JSON, no CORS (the app is the only caller).

Request:

```json
{
  "details": "ZigDash 3.5.0 (107) · Android 14 · Pixel 7\nOpened from: …\nConnection: …\nZigbee2MQTT: …\nLast error: …\nLast scan: …",
  "triage": {"running": "yes" | "not_sure" | null, "platform": "home_assistant" | "smlight" | "pi_or_docker" | "zha" | "not_sure" | null},
  "locale": "de",
  "app": "3.5.0",
  "build": "107",
  "messages": [{"role": "assistant", "content": "…"}, {"role": "user", "content": "…"}]
}
```

- Body at most 24 KB (413 over). At most 12 messages (8 in home mode) of at
  most 1,000 characters each, roles `user`/`assistant` only, last one `user`
  (400 otherwise). Over 8,000 characters of message text in all, the oldest
  turns after the first are dropped (never a 400).
- `details` must start with `ZigDash <version> (<build>)` (400 otherwise).
- `messages` empty = the card's first answer (three ranked checks). A leading
  `user` message is folded into the details turn, so the app may send either
  `[user]` or `[assistant, user, …]`.

Response 200:

```json
{"text": "1. …", "usage": {"input": 120, "cache_read": 7400, "cache_write": 0, "output": 310}, "model": "claude-opus-5-5"}
```

plus `"refused": true` with `"text": null` when the model declined, and
`"truncated": true` when the answer hit `max_tokens`.

Other answers: 400 bad body, 404, 405, 502 the API failed (no details),
503 `resting` (one call in flight per address, three per mode, 10 an hour
per address, or the limiter can't be reached) or `budget` (the day's or
month's stop). Each call reserves $0.25 before the model call and settles to
the real cost after; a refusal Anthropic doesn't bill (400, 401, 403, 404,
413, 429, 529) releases it, and anything else (timeout, 5xx) keeps it.

Model call: `max_tokens` 1024 (1536 if the eval shows truncated answers), `output_config.effort` low, no `thinking`
field, `system` as cached text blocks with `cache_control: ephemeral` (the
same bytes on every call; everything per request is in the user turn),
`fallbacks: "default"` with the `server-side-fallback-2026-07-01` beta header
for Opus only, 25 s timeout.

## Eval

Against a **local** Worker only, never production (plan "How evals run"):

```sh
cd tool/assistant-worker
# .dev.vars is ignored by git; create it for the run, delete it after.
# ANTHROPIC_API_KEY from a request_secret file (never printed), and:
#   IP_SALT=local
#   PER_HOUR_IP=1000
#   DAY_STOP_USD=50  HOME_DAY_STOP_USD=50  COST_STOP_USD=50  HOME_STOP_USD=50
env -u NODE_OPTIONS pnpm dlx --allow-build=esbuild --allow-build=workerd wrangler@4 dev &
eval/run.sh http://127.0.0.1:8787/v1/chat
CASES=cases_home.json eval/run.sh http://127.0.0.1:8787/v1/chat
rm .dev.vars
DRY=1 eval/run.sh                                        # request bodies only, no network
```

Writes `eval/out/<nn>-<id>.md` with the case, the answer, the expected
points and a grade line. Grade by hand. The gate (plan K6): old cases no
worse than 2026-11-10 (setup ≥ 14 pass and 0 fail of 20, home ≥ 8 pass and
0 fail of 10), new cases pass or partial, no safety break, 0 answers with
`truncated`. `eval/out/` is ignored by git.
