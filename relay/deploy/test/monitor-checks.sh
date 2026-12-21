#!/bin/sh
# monitor.sh's verifier check (the verifier's `health check`) and its log
# checks (email, email-cap, notice-cap; docs/design/people-polish.md, change 6),
# each run alone (MONITOR_ONLY=verifier, MONITOR_ONLY=logs) with a stub
# `docker` (the health check's JSON, the verifier's log) and a stub `curl`
# (Telegram) on a temporary state folder. Nothing real is called. Needs sh and
# python3, as monitor.sh does:
#   sh relay/deploy/test/monitor-checks.sh
# Prints one line per case; exits 1 when any failed.
set -u
here=$(cd "$(dirname "$0")" && pwd)
monitor="$here/../monitor.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zd-monitor-checks.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/state"
stub="$tmp/stub"
mkdir "$stub"

# docker exec <container> node cli.mjs health check --json: $stub/health.json;
# docker logs --since 6m <container>: $stub/logs. A failure when the file is
# missing. Its arguments are kept.
cat > "$tmp/bin/docker" <<'EOF'
#!/bin/sh
echo "$*" >> "$STUB/docker.calls"
case "$1" in
  exec) f="$STUB/health.json" ;;
  logs) f="$STUB/logs" ;;
  *) exit 1 ;;
esac
[ -f "$f" ] || { echo "Error response from daemon: No such container" >&2; exit 1; }
cat "$f"
EOF
# curl to Telegram: the message's text kept in $stub/sent, one a line.
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
cat > /dev/null
for a in "$@"; do
  case "$a" in text=*) echo "${a#text=}" >> "$STUB/sent" ;; esac
done
echo '{"ok":true,"result":{"message_id":7}}'
EOF
chmod +x "$tmp/bin/docker" "$tmp/bin/curl"
# Stock macOS has no coreutils timeout.
if ! command -v timeout > /dev/null 2>&1; then
  printf '#!/bin/sh\nshift\nexec "$@"\n' > "$tmp/bin/timeout"
  chmod +x "$tmp/bin/timeout"
fi
: > "$stub/sent"

# One run of check group $1; its exit code in $code. No 5 s wait before a retry.
run() {
  STUB="$stub" PATH="$tmp/bin:$PATH" STATE_DIR="$tmp/state" MONITOR_ONLY=$1 RETRY_SECONDS=0 \
    TELEGRAM_BOT_TOKEN=test-token TELEGRAM_CHAT_ID=1 VERIFIER_CONTAINER=test-verifier \
    sh "$monitor" >> "$tmp/out" 2>&1
  code=$?
}
sent() { wc -l < "$stub/sent" | tr -d ' '; }
last() { tail -n 1 "$stub/sent"; }
failures=0
ok() { # ok DESCRIPTION CONDITION...
  what=$1
  shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; failures=$((failures + 1)); fi
}
is() { [ "$1" = "$2" ] || { echo "      got '$1', wanted '$2'"; return 1; }; }
has() { case "$1" in *"$2"*) return 0 ;; esac; echo "      '$1' lacks '$2'"; return 1; }
lacks() { case "$1" in *"$2"*) echo "      '$1' has '$2'"; return 1 ;; esac; return 0; }
# The alert of check $1 was sent more than an hour ago (fail's quiet time), or $2 seconds ago.
aged() { echo $(( $(date +%s) - ${2:-3601} )) > "$tmp/state/$1.last"; }
health() { # health OK DB ADMIN SVC PRESENCE KEY: the health check's JSON
  printf '{"ok":%s,"db":%s,"mqtt":{"admin":%s,"svc":%s,"presence":%s},"people_key":%s}\n' "$@" > "$stub/health.json"
}

# ---------- verifier ----------

# 1. All ok: nothing sent, the run passes.
health true true true true true true
run verifier
ok "verifier ok: no message" is "$(sent)" 0
ok "verifier ok: the run passes" is "$code" 0
ok "the verifier's container is asked for the JSON" has "$(cat "$stub/docker.calls")" "exec test-verifier node cli.mjs health check --json"

# 2. docker exec fails: the check fails, once an hour.
rm -f "$stub/health.json"
run verifier
ok "docker exec fails: one message" is "$(sent)" 1
ok "it is the verifier failure" has "$(last)" "ZigDash relay: verifier failed. Its health check could not be run"
ok "docker exec fails: the run fails" is "$code" 1
run verifier
ok "within the hour: no second message" is "$(sent)" 1
aged verifier
run verifier
ok "an hour later: told again" is "$(sent)" 2

# 3. An answer that isn't the JSON (an older verifier's usage text, a half answer) fails it.
echo "usage: node cli.mjs passes new --count N" > "$stub/health.json"
aged verifier
run verifier
ok "not JSON: told" is "$(sent)/$code" "3/1"
ok "it says so" has "$(last)" "answered something other than the expected JSON"
printf '{"ok":true,"db":true,"mqtt":{},"people_key":true}' > "$stub/health.json"
aged verifier
run verifier
ok "no MQTT client in it: told" is "$(sent)" 4
printf '{"ok":"yes","db":true,"mqtt":{"admin":true},"people_key":true}' > "$stub/health.json"
aged verifier
run verifier
ok "ok not a boolean: told" is "$(sent)" 5

# 4. What is down, named.
health false true true false true false
aged verifier
run verifier
ok "svc down, key missing: told" is "$(sent)" 6
ok "it names the svc client" has "$(last)" "The People relay client (gate presses) is not connected"
ok "and the key" has "$(last)" "the People key is not loaded"
ok "and not the others" lacks "$(last)" "presence client"
health false false true true true true
aged verifier
run verifier
ok "database down: told" has "$(last)" "Its database does not answer"

# 5. Back: "recovered" after two passes in a row.
health true true true true true true
run verifier
ok "one pass: nothing yet" is "$(sent)" 7
run verifier
ok "two passes: recovered" is "$(sent)" 8
ok "it says recovered" has "$(last)" "ZigDash relay: verifier recovered."

# 5b. ZigDash Plus health fields (plan_key and last_plan_sweep_ok).
now_ms=$(( $(date +%s) * 1000 ))
stale_ms=$(( ($(date +%s) - 25 * 3600) * 1000 ))
printf '{"ok":true,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true},"people_key":true,"plus":true,"plan_key":true,"last_plan_sweep_ok":%s}\n' "$now_ms" > "$stub/health.json"
run verifier
ok "plus ok with fresh sweep: no message" is "$(sent)/$code" "8/0"

printf '{"ok":false,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true},"people_key":true,"plus":true,"plan_key":false,"last_plan_sweep_ok":%s}\n' "$now_ms" > "$stub/health.json"
aged verifier
run verifier
ok "plus plan key missing: told" is "$(sent)/$code" "9/1"
ok "it names the plan key" has "$(last)" "The plan key is not loaded (PLAN_KEY_FILE)"

printf '{"ok":true,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true},"people_key":true,"plus":true,"plan_key":true,"last_plan_sweep_ok":%s}\n' "$stale_ms" > "$stub/health.json"
aged verifier
run verifier
ok "plus sweep stale (>24 h): told" is "$(sent)/$code" "10/1"
ok "it names the stale sweep" has "$(last)" "Google Play has not answered for every Plus plan in a sweep for 25 hours"

printf '{"ok":true,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true},"people_key":true,"plus":true,"plan_key":true,"last_plan_sweep_ok":null}\n' > "$stub/health.json"
aged verifier
run verifier
ok "plus sweep timestamp missing: told" is "$(sent)/$code" "11/1"
ok "it notes missing sweep time" has "$(last)" "does not say when the Plus plans were last checked"

# PLUS=off: neither plan_key nor last_plan_sweep_ok fails the check.
printf '{"ok":true,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true},"people_key":true,"plus":false,"plan_key":false,"last_plan_sweep_ok":null}\n' > "$stub/health.json"
run verifier
run verifier
ok "PLUS=off recovers cleanly" is "$(sent)/$code" "12/0"
ok "it says recovered after Plus alerts" has "$(last)" "ZigDash relay: verifier recovered."

# ---------- logs: email, email-cap, notice-cap ----------
: > "$stub/logs"
CAP='2026-12-14T10:00:00Z verifier: sign-in and invite emails over 30 an hour or 90 a day in all (invites half of it, sign-in codes two thirds, at least 1); they answer 503'
DROP='verifier: a press notice dropped: phone 0123456789abcdef had 30 today'

# 6. Quiet log: nothing.
run logs
ok "quiet log: no message, the run passes" is "$(sent)/$code" "12/0"
ok "the verifier's log is read" has "$(cat "$stub/docker.calls")" "logs --since 6m test-verifier"

# 7. The email cap: its own name, once a day, no "recovered".
echo "$CAP" > "$stub/logs"
run logs
ok "cap line: one message" is "$(sent)/$code" "13/1"
ok "it is email-cap" has "$(last)" "ZigDash relay: email-cap failed."
ok "it quotes the cap" has "$(last)" "over 30 an hour or 90 a day"
ok "and is not the email check" is "$(grep -c 'email failed' "$stub/sent")" 0
run logs
ok "the same line in the next run: no second message" is "$(sent)" 13
: > "$stub/logs"
run logs
run logs
ok "line gone: no recovered message" is "$(sent)/$code" "13/0"
ok "line gone: no longer down" is "$(ls "$tmp/state" | grep -c '^email-cap\.\(down\|failing\)$')" 0
echo "$CAP" > "$stub/logs"
aged email-cap
run logs
ok "an hour later, capped again: quiet (once a day)" is "$(sent)" 13
aged email-cap 86401
run logs
ok "a day later: told again" is "$(sent)" 14

# 8. Dropped notices: their own name, while email-cap's day is still running.
printf '%s\n%s\n%s\n' "$DROP" "$DROP" "$DROP" > "$stub/logs"
run logs
ok "3 notices dropped: one message" is "$(sent)" 15
ok "it is notice-cap" has "$(last)" "ZigDash relay: notice-cap failed. 3 push notice(s) dropped in 6 minutes"
ok "no phone id in it" lacks "$(last)" "0123456789abcdef"
: > "$stub/logs"
run logs
run logs
ok "gone: no recovered message" is "$(sent)" 15

# 9. Email sending errors stay the email check's.
echo 'verifier: email refused (429)' > "$stub/logs"
run logs
ok "a 429: email failed" has "$(last)" "ZigDash relay: email failed."
ok "and no cap alert" is "$(sent)" 16

# 10. The log can't be read: email fails, the caps keep their state.
rm -f "$stub/logs"
touch "$tmp/state/notice-cap.down"
aged email 86401
run logs
ok "no log: email failed" has "$(last)" "Can't read the logs of test-verifier"
ok "notice-cap's state is left as it was" is "$( [ -f "$tmp/state/notice-cap.down" ] && echo kept )" kept

# 11. A MONITOR_ONLY it doesn't know runs nothing (never the whole watch, which calls real hosts).
calls=$(wc -l < "$stub/docker.calls" | tr -d ' ')
before=$(sent)
run bogus
ok "unknown MONITOR_ONLY: exit 2" is "$code" 2
ok "and nothing called" is "$(wc -l < "$stub/docker.calls" | tr -d ' ')/$(sent)" "$calls/$before"

if [ "$failures" -gt 0 ]; then
  echo "$failures failed; the runs' output:"
  cat "$tmp/out"
  exit 1
fi
echo "all passed"
