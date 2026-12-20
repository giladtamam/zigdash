#!/bin/sh
# monitor.sh's verifier check (the verifier's `health check`), its log
# checks (email, email-cap, notice-cap; docs/design/people-polish.md, change 6),
# the gates with no hub's alerts (boxes, box-*) and the daily "alive" message,
# each run alone (MONITOR_ONLY=verifier, logs, boxes, alive) with a stub
# `docker` (the health check's JSON, the verifier's log, the boxes' alerts)
# and a stub `curl` (Telegram) on a temporary state folder. Nothing real is
# called. Needs sh and python3, as monitor.sh does:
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
# docker exec <container> node cli.mjs boxes alerts --json: $stub/boxes.json;
# docker logs --since 6m <container>: $stub/logs. A failure when the file is
# missing. Its arguments are kept.
cat > "$tmp/bin/docker" <<'EOF'
#!/bin/sh
echo "$*" >> "$STUB/docker.calls"
case "$1" in
  exec) case "$*" in *"boxes alerts"*) f="$STUB/boxes.json" ;; *) f="$STUB/health.json" ;; esac ;;
  logs) f="$STUB/logs" ;;
  *) exit 1 ;;
esac
[ -f "$f" ] || { echo "Error response from daemon: No such container" >&2; exit 1; }
cat "$f"
EOF
# curl to Telegram: the message's text kept in $stub/sent, one a line; refused
# while $stub/curl.fail exists.
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
cat > /dev/null
[ -f "$STUB/curl.fail" ] && { echo '{"ok":false}'; exit 0; }
for a in "$@"; do
  case "$a" in text=*) printf '%s\n' "${a#text=}" >> "$STUB/sent" ;; esac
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
# The "alive" message's hour is this one, or $hour.
hour=""
run() {
  [ "$1" != alive ] || [ "$(date +%M%S)" -lt 5955 ] || sleep 6   # the script reads the clock again: not while the hour turns
  STUB="$stub" PATH="$tmp/bin:$PATH" STATE_DIR="$tmp/state" MONITOR_ONLY=$1 RETRY_SECONDS=0 \
    HEARTBEAT_TZ=UTC HEARTBEAT_HOUR="${hour:-$(TZ=UTC date +%H)}" UPLOAD_STAMP="$tmp/no-stamp" \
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

# ---------- logs: email, email-cap, notice-cap ----------
: > "$stub/logs"
CAP='2026-12-14T10:00:00Z verifier: sign-in and invite emails over 30 an hour or 90 a day in all (invites half of it, sign-in codes two thirds, at least 1); they answer 503'
DROP='verifier: a press notice dropped: phone 0123456789abcdef had 30 today'

# 6. Quiet log: nothing.
run logs
ok "quiet log: no message, the run passes" is "$(sent)/$code" "8/0"
ok "the verifier's log is read" has "$(cat "$stub/docker.calls")" "logs --since 6m test-verifier"

# 7. The email cap: its own name, once a day, no "recovered".
echo "$CAP" > "$stub/logs"
run logs
ok "cap line: one message" is "$(sent)/$code" "9/1"
ok "it is email-cap" has "$(last)" "ZigDash relay: email-cap failed."
ok "it quotes the cap" has "$(last)" "over 30 an hour or 90 a day"
ok "and is not the email check" is "$(grep -c 'email failed' "$stub/sent")" 0
run logs
ok "the same line in the next run: no second message" is "$(sent)" 9
: > "$stub/logs"
run logs
run logs
ok "line gone: no recovered message" is "$(sent)/$code" "9/0"
ok "line gone: no longer down" is "$(ls "$tmp/state" | grep -c '^email-cap\.\(down\|failing\)$')" 0
echo "$CAP" > "$stub/logs"
aged email-cap
run logs
ok "an hour later, capped again: quiet (once a day)" is "$(sent)" 9
aged email-cap 86401
run logs
ok "a day later: told again" is "$(sent)" 10

# 8. Dropped notices: their own name, while email-cap's day is still running.
printf '%s\n%s\n%s\n' "$DROP" "$DROP" "$DROP" > "$stub/logs"
run logs
ok "3 notices dropped: one message" is "$(sent)" 11
ok "it is notice-cap" has "$(last)" "ZigDash relay: notice-cap failed. 3 push notice(s) dropped in 6 minutes"
ok "no phone id in it" lacks "$(last)" "0123456789abcdef"
: > "$stub/logs"
run logs
run logs
ok "gone: no recovered message" is "$(sent)" 11

# 9. Email sending errors stay the email check's.
echo 'verifier: email refused (429)' > "$stub/logs"
run logs
ok "a 429: email failed" has "$(last)" "ZigDash relay: email failed."
ok "and no cap alert" is "$(sent)" 12

# 10. The log can't be read: email fails, the caps keep their state.
rm -f "$stub/logs"
touch "$tmp/state/notice-cap.down"
aged email 86401
run logs
ok "no log: email failed" has "$(last)" "Can't read the logs of test-verifier"
ok "notice-cap's state is left as it was" is "$( [ -f "$tmp/state/notice-cap.down" ] && echo kept )" kept

# 11. The verifier's client for the gates with no hub, by name.
printf '{"ok":false,"db":true,"mqtt":{"admin":true,"svc":true,"presence":true,"boxes":false},"people_key":true}' > "$stub/health.json"
aged verifier
run verifier
ok "boxes client down: told, by name" has "$(last)" "ZigDash relay: verifier failed. The client for gates with no hub is not connected to the broker."

# ---------- boxes: the gates with no hub's alerts ----------
NOW=1800000000000   # the verifier's clock in the stubbed answers, ms
B1=0123456789abcdef
B2=fedcba9876543210
# alert ID BOX KIND MINUTES_AGO [ENDED_MINUTES_AGO] [TEXT]: one row of `boxes alerts --json`.
alert() {
  if [ -n "${5:-}" ]; then e=$((NOW - $5 * 60000)); else e=null; fi
  printf '{"id":%s,"box":"%s","kind":"%s","text":"%s","began":%s,"ended":%s}' "$1" "$2" "$3" "${6:-what happened}" $((NOW - $4 * 60000)) "$e"
}
# alerts [ROW]...: the answer, the oldest first for each box and kind as the verifier sends it.
alerts() { rows=""; for r in "$@"; do rows="$rows${rows:+,}$r"; done; printf '{"now":%s,"alerts":[%s]}\n' "$NOW" "$rows" > "$stub/boxes.json"; }
# The boxes' own state files: box-*.
boxfiles() { (cd "$tmp/state" && ls | grep '^box-' | tr '\n' ' ' | sed 's/ $//'); }
# And the checks they belong to.
boxchecks() { boxfiles | tr ' ' '\n' | sed 's/\..*//' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
: > "$stub/sent"

# 12. None open: no message, no state file; the container is asked.
alerts
run boxes
ok "no alert open: no message, no state file, the run passes" is "$(sent)/$(boxfiles)/$code" "0//0"
ok "the boxes' alerts are asked for" has "$(cat "$stub/docker.calls")" "exec test-verifier node cli.mjs boxes alerts --json"

# 13. Each kind: one message, then quiet; closing again after an hour, the others after a day and not after an hour.
id=100
for kind in closing program firmware silent settings heat battery presses; do
  id=$((id + 1))
  name=box-012345-$kind-$id
  before=$(sent)
  alerts "$(alert $id $B1 $kind 10)"
  run boxes
  ok "$kind: one message" is "$(sent)/$code" "$((before + 1))/1"
  ok "$kind: it names the gate, the kind, the text, the age and the count" has "$(last)" "ZigDash relay: $name failed. The gate with no hub 012345: $kind, \"what happened\". It began 10 minutes ago"
  ok "$kind: how many are open, and what to run" has "$(last)" "1 of this kind open (boxes show, then boxes seen)."
  ok "$kind: not the whole id" lacks "$(last)" "$B1"
  case $kind in
    silent|settings|heat|battery|presses) ok "$kind: a state, not over yet" has "$(last)" "and is not over yet" ;;
    *) ok "$kind: not a state" lacks "$(last)" "over" ;;
  esac
  run boxes
  ok "$kind: the next run is quiet" is "$(sent)" "$((before + 1))"
  aged "$name"
  run boxes
  if [ $kind = closing ]; then
    ok "closing: an hour later, told again" is "$(sent)" "$((before + 2))"
  else
    ok "$kind: an hour later, quiet" is "$(sent)" "$((before + 1))"
    aged "$name" 86401
    run boxes
    ok "$kind: a day later, told again" is "$(sent)" "$((before + 2))"
  fi
  alerts
  run boxes
  ok "$kind: marked seen, no message, no state file" is "$(sent)/$(boxfiles)/$code" "$((before + 2))//0"
done

# 14. Two kinds and two boxes the same day: one message each.
alerts "$(alert 200 $B1 closing 5)" "$(alert 201 $B1 heat 5)" "$(alert 202 $B2 battery 5)"
run boxes
ok "two kinds, two boxes: one message each" is "$(sent)" 19
ok "the second box by its first 6" has "$(last)" "The gate with no hub fedcba: battery"
ok "three checks" is "$(boxfiles | tr ' ' '\n' | grep -c '\.last$')" 3

# 15. A second closing within the hour: quiet now; the next message says two.
alerts "$(alert 200 $B1 closing 6)" "$(alert 203 $B1 closing 1)" "$(alert 201 $B1 heat 6)" "$(alert 202 $B2 battery 6)"
run boxes
ok "second closing within the hour: no message" is "$(sent)" 19
ok "and no check of its own" lacks "$(boxfiles)" "closing-203"
aged box-012345-closing-200
run boxes
ok "an hour later: told again" is "$(sent)" 20
ok "it says that two are open, the oldest's text and age" has "$(last)" "box-012345-closing-200 failed. The gate with no hub 012345: closing, \"what happened\". It began 6 minutes ago. 2 of this kind open"

# 16. Marked seen: no "recovered", no state file; another closing five minutes later is told at once.
alerts
run boxes
ok "marked seen: no message, no state file" is "$(sent)/$(boxfiles)" "20/"
ok "no recovered" lacks "$(cat "$stub/sent")" "recovered"
alerts "$(alert 204 $B1 closing 0)"
run boxes
ok "five minutes later, a new closing: told at once" is "$(sent)" 21
ok "named after it" has "$(last)" "box-012345-closing-204 failed."
alerts
run boxes

# 17. Telegram refuses for an hour: told once it answers again, and only once.
alerts "$(alert 300 $B2 heat 1)"
touch "$stub/curl.fail"
i=0
while [ $i -lt 12 ]; do run boxes; i=$((i + 1)); done
ok "Telegram refusing for an hour: nothing sent, nothing marked" is "$(sent)/$( [ -f "$tmp/state/box-fedcba-heat-300.last" ] && echo marked )" "21/"
rm -f "$stub/curl.fail"
run boxes
ok "it answers again: told" is "$(sent)" 22
run boxes
ok "and only once" is "$(sent)" 22
alerts
run boxes

# 18. Begun and ended before this run, not marked seen: told; a state says it is over.
alerts "$(alert 400 $B1 heat 90 30)" "$(alert 401 $B2 closing 90 90)"
run boxes
ok "begun and ended before the run: both told" is "$(sent)" 24
ok "the state says it is over" has "$(grep 'box-012345-heat-400' "$stub/sent")" "It began 90 minutes ago, and was over 30 minutes ago."
ok "a closing does not" lacks "$(grep 'box-fedcba-closing-401' "$stub/sent")" "over"
alerts
run boxes

# 19. A line break in the text, and what looks like another row behind it: one message, no check for it.
alerts "$(alert 500 $B1 settings 3 '' 'wrong\nbox-abcdef-heat-9 forged\u2028x\ty\u2029z')"
run boxes
ok "a line break in the text: one message" is "$(sent)" 25
ok "it is one line, the breaks spaces" has "$(last)" "settings, \"wrong box-abcdef-heat-9 forged x y z\"."
ok "no check begun for the forged row" is "$(boxchecks)" box-012345-settings-500
alerts
run boxes

# More that a text may bring: half a character, a mark that turns the line round, quotes, spaces; and 5,000 characters.
alerts "$(alert 501 $B1 settings 3 '' '  a \ud800 half\u202e one,  \"0 of this kind open\"  ')"
run boxes
ok "half a character and a hidden mark: spaces; quotes: single ones" has "$(last)" "settings, \"a half one, '0 of this kind open'\". It began 3 minutes ago"
alerts "$(alert 502 $B1 settings 3 '' "$(printf '%290s' '')$(printf '%05000d' 0 | tr 0 Q)")"
run boxes
ok "a text of 5,000 characters after 290 spaces: 300 of them" is "$(last | tr -cd Q | wc -c | tr -d ' ')" 300
signs='$HOME `id` $(id) ${x} %s %d%% * ? ~ ; | & < > ( ) { } [ ] ! # EOF -K @/etc/passwd'
alerts "$(alert 504 $B1 settings 3 '' "$signs")"
run boxes
ok "signs that mean something to a shell, to printf or to curl: as they came" has "$(last)" "settings, \"$signs\". It began 3 minutes ago"
alerts "$(alert 503 $B1 settings 3 '' 'gâte')"
(export LC_ALL=C PYTHONUTF8=0 PYTHONCOERCECLOCALE=0; run boxes)
ok "another script, where the locale doesn't know it: as it is" has "$(last)" 'settings, "gâte".'
alerts
run boxes

# How long ago it began, in words; one in the future is from now.
id=510
for at in "-5 0 minutes" "1 1 minute" "119 119 minutes" "120 2 hours" "2879 47 hours" "2880 2 days"; do
  id=$((id + 1))
  alerts "$(alert $id $B1 firmware "${at%% *}")"
  run boxes
  ok "${at%% *} minutes ago: ${at#* }" has "$(last)" "It began ${at#* } ago. 1 of this kind open"
done
alerts
run boxes

# 20. The daily "alive" message alone, with one open and one marked seen: it names the first only.
alerts "$(alert 600 $B1 heat 2)" "$(alert 601 $B2 battery 2)"
run boxes
alerts "$(alert 600 $B1 heat 3)"
run boxes
ok "two told" is "$(sent)" 37
rm -f "$tmp/state/heartbeat.day"
hour=$((($(TZ=UTC date +%-H) + 2) % 24))
run alive
ok "alive: not in another hour" is "$(sent)" 37
hour=""
calls=$(grep -c . "$stub/docker.calls")
run alive
ok "alive: one message" is "$(sent)" 38
ok "it is the alive message" has "$(last)" "ZigDash relay monitor alive. Last backup upload: never."
ok "it names the open one" has "$(last)" "box-012345-heat-600"
ok "and not the one marked seen" lacks "$(last)" "fedcba"
ok "alive asks no one" is "$(grep -c . "$stub/docker.calls")" "$calls"
run alive
ok "alive: once a day" is "$(sent)" 38

# 21. The question fails (both tries), or the answer isn't the JSON: boxes failed once a day; no box's check begun or ended.
files_before=$(boxfiles)
calls=$(grep -c 'boxes alerts' "$stub/docker.calls")
rm -f "$stub/boxes.json"
run boxes
ok "docker exec fails: boxes failed" has "$(last)" "ZigDash relay: boxes failed. The open alerts of the gates with no hub could not be read"
ok "asked twice" is "$(grep -c 'boxes alerts' "$stub/docker.calls")" $((calls + 2))
ok "one message, the run fails" is "$(sent)/$code" "39/1"
run boxes
ok "the next run: quiet" is "$(sent)" 39
aged boxes
run boxes
ok "an hour later: quiet (once a day)" is "$(sent)" 39
n=39
for bad in 'usage: node cli.mjs passes new --count N' \
  "{\"now\":$NOW,\"alerts\":[{\"id\":\"7\",\"box\":\"$B1\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"../../etc/x\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"../../../../etc/\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"0123456789ABCDEF\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"${B1}0\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"he-at\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"heat1\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"abcdefghijklmnopqrstu\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":9223372036854775808,\"box\":\"$B1\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"heat-1\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"Heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":-7,\"box\":\"$B1\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"heat\",\"text\":\"x\",\"began\":1.5,\"ended\":null}]}" \
  "{\"now\":$NOW,\"alerts\":[{\"id\":7,\"box\":\"$B1\",\"kind\":\"closing\",\"text\":\"x\",\"began\":1,\"ended\":\"x\"}]}" \
  "{\"now\":$NOW,\"alerts\":{}}" '{"now":"1","alerts":[]}'; do
  printf '%s\n' "$bad" > "$stub/boxes.json"
  aged boxes 86401
  run boxes
  n=$((n + 1))
  ok "not the JSON ($bad): boxes failed" is "$(sent)/$(last | cut -c1-36)" "$n/ZigDash relay: boxes failed. The ope"
done
ok "no box's check begun or ended by it" is "$(boxfiles)" "$files_before"

# 22. Then, as after the verifier's container was replaced, the same answer as before: nothing told again.
alerts "$(alert 600 $B1 heat 40)"
run boxes
ok "the same answer: no box's alert told again" is "$(sent)" "$n"
run boxes
ok "boxes recovered after two passes" is "$(sent)/$(last)" "$((n + 1))/ZigDash relay: boxes recovered."
alerts
run boxes
ok "all box state gone" is "$(boxfiles)" ""

# 23. A MONITOR_ONLY it doesn't know runs nothing (never the whole watch, which calls real hosts).
calls=$(wc -l < "$stub/docker.calls" | tr -d ' ')
before=$(sent)
run bogus
ok "unknown MONITOR_ONLY: exit 2" is "$code" 2
ok "and nothing called" is "$(wc -l < "$stub/docker.calls" | tr -d ' ')/$(sent)" "$calls/$before"

# 24. A backslash in the text: told as it came, and one line in the output for each of the two that name it, also when Telegram refuses.
alerts "$(alert 700 $B1 settings 3 '' 'one\\ntwo \\c three')"
before=$(sent)
touch "$stub/curl.fail"
out=$(wc -l < "$tmp/out" | tr -d ' ')
run boxes
ok "a backslash, and Telegram refuses: two lines in the output" is "$(tail -n +$((out + 1)) "$tmp/out" | grep -cF ': settings, "one\ntwo \c three". It began 3 minutes ago')/$(($(wc -l < "$tmp/out") - out))" 2/2
rm -f "$stub/curl.fail"
out=$(wc -l < "$tmp/out" | tr -d ' ')
run boxes
ok "a backslash in the text: one message" is "$(sent)" $((before + 1))
ok "it is as it came" has "$(last)" ': settings, "one\ntwo \c three". It began 3 minutes ago'
ok "and so are the output's two lines" is "$(tail -n +$((out + 1)) "$tmp/out" | grep -cF ': settings, "one\ntwo \c three". It began 3 minutes ago')/$(($(wc -l < "$tmp/out") - out))" 2/2
alerts
run boxes

# 25. The server's clock set back between two closings: the one told first stays the oldest, so the hour stays.
alerts "$(alert 800 $B1 closing 5)"
run boxes
before=$(sent)
alerts "$(alert 800 $B1 closing 5)" "$(alert 801 $B1 closing 65)"
run boxes
ok "a later closing with an earlier time: no message" is "$(sent)" "$before"
aged box-012345-closing-800
run boxes
ok "an hour later: told again, by the first one's name" has "$(last)" "box-012345-closing-800 failed."
ok "with its time, and that two are open" has "$(last)" "It began 5 minutes ago. 2 of this kind open"

# 26. The same kind open at two gates: a check and a message each. A check that is over goes, also when the name of an open one begins
# with its name.
alerts "$(alert 20 $B1 closing 5)" "$(alert 21 $B2 closing 5)"
before=$(sent)
run boxes
ok "the same kind at two gates: one message each" is "$(sent)/$(boxchecks)" "$((before + 2))/box-012345-closing-20 box-fedcba-closing-21"
alerts "$(alert 200 $B1 closing 1)" "$(alert 21 $B2 closing 6)"
run boxes
ok "alert 20 marked seen, 200 open: told, and no file of 20 is left" is "$(sent)/$(boxchecks)" "$((before + 3))/box-012345-closing-200 box-fedcba-closing-21"

# 27. The daily message names what fails now, also an alert that couldn't be sent yet.
alerts "$(alert 900 $B1 heat 1)"
touch "$stub/curl.fail"
run boxes
rm -f "$stub/curl.fail" "$tmp/state/heartbeat.day"
run alive
ok "alive: an alert that wasn't sent yet is in it" has "$(last)" "Failing now: box-012345-heat-900"
alerts
run boxes
ok "the failed questions left nothing of python's or docker's in the output" is "$(grep -c 'Traceback\|No such container' "$tmp/out")" 0

# 28. A kind that this script doesn't know, as from a newer server: told too, once a day.
alerts "$(alert 910 $B1 newkind 1)"
before=$(sent)
run boxes
aged box-012345-newkind-910
run boxes
ok "a kind it doesn't know: told, and quiet an hour later" is "$(sent)" $((before + 1))
aged box-012345-newkind-910 86401
run boxes
ok "a day later: told again" is "$(sent)" $((before + 2))
alerts
run boxes

# 29. Two open ones of a state, as it came back, or as the text of the first was full: over once the later one is.
alerts "$(alert 920 $B1 settings 90 30 'one fault')" "$(alert 921 $B1 settings 20 '' 'another one')"
run boxes
ok "a state that goes on in a later alert isn't over" has "$(last)" "box-012345-settings-920 failed."
ok "it says so, from its beginning, and what is wrong by now" has "$(last)" ": settings, \"another one\". It began 90 minutes ago, and is not over yet. 2 of this kind open"
alerts "$(alert 920 $B1 settings 90 30 'one fault')" "$(alert 921 $B1 settings 20 5 'another one')"
aged box-012345-settings-920 86401
run boxes
ok "over once the later one is" has "$(last)" ": settings, \"another one\". It began 90 minutes ago, and was over 5 minutes ago. 2 of this kind open"
alerts
run boxes

# 30. The whole watch, which no test runs, is read instead: each check that can run alone is in it, once.
whole=$(sed '1,/^esac$/d' "$monitor" | grep -E '^(logs_check|presence_check|verifier_run|boxes_check|alive_check)$' | tr '\n' ' ')
ok "the whole watch runs each check once" is "$whole" "logs_check presence_check verifier_run boxes_check alive_check "

if [ "$failures" -gt 0 ]; then
  echo "$failures failed; the runs' output:"
  cat "$tmp/out"
  exit 1
fi
echo "all passed"
