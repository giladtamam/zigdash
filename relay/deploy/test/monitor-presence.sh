#!/bin/sh
# monitor.sh's installed Homes check (docs/design/installer-support.md, 4.3),
# with the gates with no hub beside them (kind 'box'), run alone
# (MONITOR_ONLY=presence) with a stub `docker` (the verifier's `homes status
# --json`) and a stub `curl` (Telegram) on a temporary state folder. Nothing
# real is called. Needs sh and python3, as monitor.sh does:
#   sh relay/deploy/test/monitor-presence.sh
# Prints one line per case; exits 1 when any failed.
set -u
here=$(cd "$(dirname "$0")" && pwd)
monitor="$here/../monitor.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zd-monitor-presence.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/state"
stub="$tmp/stub"
mkdir "$stub"

# docker exec <container> node cli.mjs homes status --json: the JSON in
# $stub/json, or a failure when there is none. Its arguments are kept.
cat > "$tmp/bin/docker" <<'EOF'
#!/bin/sh
echo "$*" >> "$STUB/docker.calls"
[ -f "$STUB/json" ] || { echo "could not reach the verifier" >&2; exit 1; }
cat "$STUB/json"
EOF
# curl to Telegram: the message's text kept in $stub/sent, one a line; refused
# while $stub/curl.fail exists.
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
cat > /dev/null
[ -f "$STUB/curl.fail" ] && { echo '{"ok":false}'; exit 0; }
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

NOW=1800000000000   # the verifier's clock in the stubbed answers, ms
H1=0123456789abcdef
H2=fedcba9876543210

# answer CONNECTED SECONDS_CONNECTED [HOME STATE SECONDS_IN_STATE]...: the verifier's JSON.
# STATE box:online, box:offline or box:unknown is a gate with no hub's row (kind 'box').
answer() {
  connected=$1 since=$2
  shift 2
  rows=""
  while [ $# -ge 3 ]; do
    case $2 in box:*) st=${2#box:} kind=',"kind":"box"' ;; *) st=$2 kind="" ;; esac
    if [ "$st" = unknown ]; then row="{\"home\":\"$1\",\"state\":null,\"changed_at\":null$kind}"
    else row="{\"home\":\"$1\",\"state\":\"$st\",\"changed_at\":$((NOW - $3 * 1000))$kind}"; fi
    rows="$rows${rows:+,}$row"
    shift 3
  done
  if [ "$connected" = true ]; then cs=$((NOW - since * 1000)); else cs=null; fi
  printf '{"connected":%s,"connected_since":%s,"now":%s,"homes":[%s]}\n' "$connected" "$cs" "$NOW" "$rows" > "$stub/json"
}
# One run of the check; its exit code in $code.
run() {
  STUB="$stub" PATH="$tmp/bin:$PATH" STATE_DIR="$tmp/state" MONITOR_ONLY=presence \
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
# This check's own state files (fail/pass keep theirs: presence.last, presence.recovered, ...).
files() { (cd "$tmp/state" && ls | grep -E '^presence(-home\.|\.down_since$)' | tr '\n' ' ' | sed 's/ $//'); }

# 1. The CLI fails (verifier down, or an image without the command): nothing happens.
rm -f "$stub/json"
run
ok "CLI fails: no message" is "$(sent)" 0
ok "CLI fails: no state" is "$(files)" ""
ok "CLI fails: the check does not fail the run" is "$code" 0
ok "the verifier's container is asked for the JSON" has "$(cat "$stub/docker.calls")" "exec test-verifier node cli.mjs homes status --json"

# 2. Not the JSON (an older verifier's usage text, a half answer): nothing happens.
echo "usage: node cli.mjs passes new --count N" > "$stub/json"
run
ok "not JSON: no message, no state" is "$(sent)/$(files)" "0/"
printf '{"connected":true,"connected_since":1,"now":2,"homes":[{"home":"../../etc/x","state":"offline","changed_at":1}]}' > "$stub/json"
run
ok "a Home id that is not one: no message, no state" is "$(sent)/$(files)" "0/"

# 3. Presence client away: from the first run no Home is judged, though H1's stored row says offline for 2 hours.
answer false 0 $H1 offline 7200
run
ok "connected false, first minute: no message" is "$(sent)" 0
ok "connected false: first seen kept, no Home file" is "$(files)" "presence.down_since"
first=$(cat "$tmp/state/presence.down_since")
run
ok "connected false again: the first time stays" is "$(cat "$tmp/state/presence.down_since")" "$first"
ok "under 15 minutes: the run passes" is "$code" 0
: > "$tmp/state/presence.down_since" # cut to nothing (a full disk): the count starts again, the run goes on
run
ok "empty first-seen file: the run passes" is "$code" 0
ok "empty first-seen file: written again" is "$( [ -s "$tmp/state/presence.down_since" ] && echo yes )" yes
ok "empty first-seen file: no message" is "$(sent)" 0

# 4. Away for 15 minutes: fail presence, once; still no Home judged.
echo $(( $(date +%s) - 901 )) > "$tmp/state/presence.down_since"
run
ok "15 minutes away: one message" is "$(sent)" 1
ok "it is the presence failure" has "$(last)" "ZigDash relay: presence failed."
ok "it says what isn't told meanwhile" has "$(last)" "an installed Home's hub or a gate with no hub going offline is not told until it is"
ok "the run fails" is "$code" 1
run
ok "next run: quiet (fail's own rule)" is "$(sent)" 1
ok "and still no Home judged" lacks "$(cat "$stub/sent")" "the hub of installed Home"
ok "fail's state is the usual one" is "$(cd "$tmp/state" && ls presence.failing presence.down 2>/dev/null | tr '\n' ' ')" "presence.down presence.failing "

# 5. Connected again 30 s ago: pass presence, but no Home is judged within 60 s.
answer true 30 $H1 offline 7200
run
ok "connected: presence.down_since removed" lacks "$(files)" "presence.down_since"
ok "within 60 s of connecting: no Home message" is "$(sent)" 1
ok "the run passes" is "$code" 0

# 6. Connected for 2 minutes: the second pass says recovered, and H1 (offline 2 h) is told once.
answer true 120 $H1 offline 7200 $H2 offline 600
run
ok "recovered + one offline message" is "$(sent)" 3
ok "presence recovered" has "$(cat "$stub/sent")" "ZigDash relay: presence recovered."
ok "the offline message names the first 6 characters" has "$(last)" "installed Home 012345 has been offline for 120 minutes"
ok "and not the whole id" lacks "$(cat "$stub/sent")" "$H1"
ok "H2, offline for 10 minutes, is not told" lacks "$(cat "$stub/sent")" "fedcba"
ok "one state file, for H1" has "$(files)" "presence-home.$H1"
run
run
ok "once per outage" is "$(sent)" 3

# 7. Back: one message, once.
answer true 600 $H1 online 60 $H2 online 60
run
ok "back: one message" is "$(sent)" 4
ok "it says back" has "$(last)" "installed Home 012345 is back."
ok "its state file is gone" lacks "$(files)" "presence-home"
run
ok "back only once (H2 was never told, so no back for it)" is "$(sent)" 4

# 8. Unknown never alerts; an outage told earlier is closed without a message.
answer true 600 $H1 unknown 0 $H2 unknown 0
run
ok "unknown: no message" is "$(sent)" 4
answer true 600 $H1 offline 1801
run
ok "a new outage is told (just over 30 minutes)" is "$(sent)" 5
answer true 600 $H1 offline 1800 $H2 offline 1800
rm -f "$tmp/state/presence-home.$H1"
run
ok "exactly 30 minutes is not over 30 minutes" is "$(sent)" 5
answer true 600 $H1 offline 4000
run
ok "told" is "$(sent)" 6
answer true 600 $H1 unknown 0
run
ok "told, then unknown: file cleared, no message" is "$(sent)/$(files | grep -c presence-home)" "6/0"
answer true 600 $H1 online 5
run
ok "then online: no back (the outage was closed)" is "$(sent)" 6

# 9. Two Homes offline in one run: one message for both. A Home no longer listed: its file removed, no message.
answer true 600 $H1 offline 4000 $H2 offline 4000
run
ok "two Homes told in one message" is "$(sent)/$(files | tr ' ' '\n' | grep -c presence-home)" "7/2"
ok "it names both, with their minutes" has "$(last)" "the hubs of 2 installed Homes have been offline for over 30 minutes: 012345 (66 minutes), fedcba (66 minutes)."
answer true 600 $H2 offline 4100
run
ok "H1 uninstalled: its file removed, H2's kept, no message" is "$(sent)/$(files)" "7/presence-home.$H2"
answer true 600
run
ok "no Homes left: no files, no message" is "$(sent)/$(files)" "7/"

# 10. Telegram refuses: nothing is marked, so the next run tells it.
answer true 600 $H1 offline 4000
touch "$stub/curl.fail"
run
ok "send failed: no state file" is "$(sent)/$(files)" "7/"
rm -f "$stub/curl.fail"
run
ok "the next run sends it" is "$(sent)/$(files)" "8/presence-home.$H1"

# 11. While the presence client is away again, an alerted Home's file is kept and nothing is said;
# and a failing CLI in between leaves everything as it is.
answer false 0 $H1 online 5
run
rm -f "$stub/json"
run
ok "away / CLI failing: no back yet, files kept" is "$(sent)/$(files)" "8/presence-home.$H1 presence.down_since"
answer true 600 $H1 online 5
run
ok "connected again: back" is "$(sent)" 9
ok "all state cleaned up" is "$(files)" ""

# 12. Twelve Homes offline in one run (a street's power cut): one message, the first 10, then "and 2 more".
twelve=""
for i in 0 1 2 3 4 5 6 7 8 9 a b; do twelve="$twelve a0${i}0000000000000"; done
offline_all() { args=""; for h in $twelve; do args="$args $h offline $1"; done; answer true 600 $args; }
online_all() { args=""; for h in $twelve; do args="$args $h online 5"; done; answer true 600 $args; }
offline_all 3600
touch "$stub/curl.fail"
run
ok "12 offline, send failed: no Home's state changed" is "$(sent)/$(files)" "9/"
rm -f "$stub/curl.fail"
run
ok "12 offline: one message" is "$(sent)" 10
ok "it lists 10, with their minutes" has "$(last)" "the hubs of 12 installed Homes have been offline for over 30 minutes: a00000 (60 minutes), a01000 (60 minutes), a02000 (60 minutes), a03000 (60 minutes), a04000 (60 minutes), a05000 (60 minutes), a06000 (60 minutes), a07000 (60 minutes), a08000 (60 minutes), a09000 (60 minutes), and 2 more."
ok "and not the 11th" lacks "$(last)" "a0a000"
ok "every one of the 12 is marked, the 2 more too" is "$(files | tr ' ' '\n' | grep -c presence-home)" 12
offline_all 3900
run
ok "5 minutes later: no message for any of them" is "$(sent)" 10
online_all
touch "$stub/curl.fail"
run
ok "12 back, send failed: every file kept" is "$(sent)/$(files | tr ' ' '\n' | grep -c presence-home)" "10/12"
rm -f "$stub/curl.fail"
run
ok "12 back: one message" is "$(sent)" 11
ok "it lists 10, then how many more" has "$(last)" "the hubs of 12 installed Homes are back: a00000, a01000, a02000, a03000, a04000, a05000, a06000, a07000, a08000, a09000, and 2 more."
ok "every file removed" is "$(files)" ""

# ---------- gates with no hub (kind 'box') ----------
X1=0a1b2c3d4e5f6071
X2=0b0000000000000f
: > "$stub/sent"

# 13. A box and a hub offline in the same run, then back in the same run: each in its own words.
answer true 600 $H1 offline 4000 $X1 box:offline 1919
run
ok "a box and a hub offline: two messages" is "$(sent)" 2
ok "the hub's words as before" is "$(head -n 1 "$stub/sent")" "ZigDash relay: the hub of installed Home 012345 has been offline for 66 minutes."
ok "the box's own words" is "$(last)" "ZigDash relay: the gate with no hub 0a1b2c has been offline for 31 minutes: its power, its Wi-Fi or its internet."
ok "both marked" is "$(files)" "presence-home.$H1 presence-home.$X1"
run
ok "once per outage" is "$(sent)" 2
answer true 600 $H1 online 60 $X1 box:online 60
run
ok "both back: two messages" is "$(sent)" 4
ok "the hub's back as before" has "$(cat "$stub/sent")" "ZigDash relay: the hub of installed Home 012345 is back."
ok "the box's back" is "$(last)" "ZigDash relay: the gate with no hub 0a1b2c is back."
ok "no state left" is "$(files)" ""

# 14. A box told as offline, then unknown, then offline again: not told again; then back: told once.
answer true 600 $X1 box:offline 4000
run
ok "box offline: told" is "$(sent)" 5
answer true 600 $X1 box:unknown 0
run
run
ok "box unknown: no message, its outage kept" is "$(sent)/$(files)" "5/presence-home.$X1"
answer true 600 $X1 box:offline 60
run
ok "offline again: not told again" is "$(sent)" 5
answer true 600 $X1 box:online 5
run
ok "then back: told" is "$(sent)" 6
ok "it says the box is back" is "$(last)" "ZigDash relay: the gate with no hub 0a1b2c is back."
run
ok "back only once" is "$(sent)/$(files)" "6/"

# 15. A box unknown from the start, or offline for 30 minutes or less: never told.
answer true 600 $X1 box:unknown 0 $X2 box:offline 1800
run
ok "box unknown or not over 30 minutes: nothing" is "$(sent)/$(files)" "6/"

# 16. A hub in the same three states: as today (unknown closes its outage quietly, so offline again is told again).
answer true 600 $H1 offline 4000
run
answer true 600 $H1 unknown 0
run
ok "hub told, then unknown: closed quietly" is "$(sent)/$(files)" "7/"
answer true 600 $H1 offline 4000
run
ok "hub offline again: told again" is "$(sent)" 8
answer true 600 $H1 online 5
run
ok "hub back: told" is "$(sent)/$(files)" "9/"

# 17. Two boxes in one run: one message for both, in the boxes' words.
answer true 600 $X1 box:offline 4000 $X2 box:offline 4000 $H2 online 5
run
ok "two boxes: one message" is "$(sent)" 10
ok "it names both" is "$(last)" "ZigDash relay: 2 gates with no hub have been offline for over 30 minutes (their power, their Wi-Fi or their internet): 0a1b2c (66 minutes), 0b0000 (66 minutes)."
answer true 600 $X1 box:online 5 $X2 box:online 5
run
ok "both back: one message" is "$(last)" "ZigDash relay: 2 gates with no hub are back: 0a1b2c, 0b0000."
ok "no state left" is "$(files)" ""

# 18. A row of a kind it doesn't know: not the expected answer, nothing happens, for the hub beside it either.
printf '{"connected":true,"connected_since":1,"now":2000000,"homes":[{"home":"%s","state":"offline","changed_at":1,"kind":"car"},{"home":"%s","state":"offline","changed_at":1}]}' "$X1" "$H1" > "$stub/json"
run
ok "unknown kind: no message, no state" is "$(sent)/$(files)" "11/"

# 19. Telegram refuses a box's messages: nothing is marked or closed, so the next run tells it.
touch "$stub/curl.fail"
answer true 600 $X1 box:offline 4000
run
ok "a box offline, send failed: no state file" is "$(sent)/$(files)" "11/"
rm -f "$stub/curl.fail"
run
ok "the next run sends it" is "$(sent)/$(files)" "12/presence-home.$X1"
touch "$stub/curl.fail"
answer true 600 $X1 box:online 5
run
ok "a box back, send failed: its file kept" is "$(sent)/$(files)" "12/presence-home.$X1"
rm -f "$stub/curl.fail"
run
ok "the next run says it is back" is "$(sent)/$(last)" "13/ZigDash relay: the gate with no hub 0a1b2c is back."
ok "no state left" is "$(files)" ""

if [ "$failures" -gt 0 ]; then
  echo "$failures failed; the runs' output:"
  cat "$tmp/out"
  exit 1
fi
echo "all passed"
