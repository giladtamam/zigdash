#!/bin/sh
# The relay's 5-minute watch (docs/design/people-release.md, A5). Per check: at
# most one Telegram message to the owner an hour while it fails (but after a
# "recovered", 3 failing runs in a row alert again at once); a short
# "recovered" message after two passes in a row following an alert. Once a day
# (HEARTBEAT_HOUR) an "alive" message, so a dead cron or bot is noticed too.
# The gates with no hub (relay/README.md, "Gates with no hub"): each open alert
# a check of its own, box-<first 6 of the box's id>-<kind>-<id of the oldest
# open alert of that kind>, and a box offline for 30 minutes told as an
# installed Home's hub is, in words of its own.
#
# Run on the host from root's crontab, with the settings in a root-only file:
#   */5 * * * * set -a; . /etc/zigdash-monitor.env; set +a; flock -n /run/zigdash-monitor.lock sh /opt/zigdash-relay/deploy/monitor.sh 2>&1 | logger -t zigdash-monitor
# Settings, from the environment:
#   TELEGRAM_BOT_TOKEN    the bot's token (required; never on a command line)
#   TELEGRAM_CHAT_ID      the owner's chat (required)
#   HEALTH_URL            the verifier's health route, through Caddy as phones reach it
#                         (https://relay.zigdash.app/v1/health)
#   MQTT_HOST, MQTT_PORT  the broker as hubs reach it, TLS (relay.zigdash.app, 8883)
#   HTTPS_PORT            Caddy's port on the same host, for the certificate check (443)
#   CERT_MIN_DAYS         certificates must be valid this many more days (10)
#   VERIFIER_CONTAINER    for the log checks, the installed Homes, the verifier's
#                         health check and the boxes' alerts (zigdash-relay-verifier-1)
#   UPLOAD_STAMP          touched by backup-db.sh after each off-box upload
#                         (/var/backups/zigdash-verifier/uploaded.stamp)
#   UPLOAD_MAX_MINUTES    the stamp's allowed age (1560 = 26 h)
#   STATE_DIR             per-check state (/var/lib/zigdash-monitor)
#   QUIET_SECONDS         at most one alert per check in this time (3600), for
#                         health, mqtt, verifier and a box's closing (box-*-closing-*;
#                         without the early second alert)
#   QUIET_LONG_SECONDS    the same for the slow checks: cert, backup, email,
#                         email-key, email-cap, notice-cap, presence, boxes and a
#                         box's other alerts (86400)
#   HEARTBEAT_HOUR, HEARTBEAT_TZ   the daily "alive" message (9, Asia/Jerusalem)
#   PRESENCE_DOWN_SECONDS     the verifier's presence client may be away this long (900)
#   PRESENCE_OFFLINE_SECONDS  an installed Home's hub, or a box, offline longer than this is told (1800)
#   PRESENCE_SETTLE_SECONDS   no Home is judged this soon after the presence client connected (60)
#   MONITOR_ONLY          presence, verifier, logs, boxes or alive (the daily
#                         message): runs that alone (deploy/test/monitor-presence.sh,
#                         deploy/test/monitor-checks.sh). No test runs the whole
#                         watch: it opens real connections to the relay from
#                         python, which no stub catches.
#   RETRY_SECONDS         the wait before a failing check's one retry (5; the tests set 0)
# Output (what was sent, what fails, an hourly "all ok") goes to syslog through
# the cron line. Needs curl, python3, docker, find and coreutils' timeout.
set -u
: "${TELEGRAM_BOT_TOKEN:?}" "${TELEGRAM_CHAT_ID:?}"
health_url="${HEALTH_URL:-https://relay.zigdash.app/v1/health}"
mqtt_host="${MQTT_HOST:-relay.zigdash.app}"
mqtt_port="${MQTT_PORT:-8883}"
https_port="${HTTPS_PORT:-443}"
cert_min_days="${CERT_MIN_DAYS:-10}"
verifier="${VERIFIER_CONTAINER:-zigdash-relay-verifier-1}"
upload_stamp="${UPLOAD_STAMP:-/var/backups/zigdash-verifier/uploaded.stamp}"
upload_max_min="${UPLOAD_MAX_MINUTES:-1560}"
state="${STATE_DIR:-/var/lib/zigdash-monitor}"
quiet="${QUIET_SECONDS:-3600}"
quiet_long="${QUIET_LONG_SECONDS:-86400}"
realert_fails=3
presence_down="${PRESENCE_DOWN_SECONDS:-900}"
presence_offline="${PRESENCE_OFFLINE_SECONDS:-1800}"
presence_settle="${PRESENCE_SETTLE_SECONDS:-60}"
umask 077
mkdir -p "$state"

# Sends $1 to the owner; succeeds only when Telegram answers ok. The token goes
# to curl on stdin (-K -), so it never shows in the process list. Here and in
# fail, printf prints the text, not echo: dash's echo would break the line at a
# \n in it and stop at a \c.
send() {
  answer=$(printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$TELEGRAM_BOT_TOKEN" |
    timeout 20 curl -sS --max-time 15 -K - --data-urlencode "chat_id=$TELEGRAM_CHAT_ID" \
      --data-urlencode "text=$1")
  case "$answer" in
    *'"ok":true'*) printf 'sent: %s (message_id %s)\n' "$1" "$(printf '%s' "$answer" | grep -o '"message_id":[0-9]*' | cut -d: -f2)" ;;
    *) printf 'not sent: %s\n' "$1"; return 1 ;;
  esac
}

# State per check NAME, in STATE_DIR:
#   NAME.last       time of the last alert; kept across recoveries
#   NAME.down       from an alert until "recovered" is sent
#   NAME.passes     passes in a row while down
#   NAME.fails      failing runs in a row
#   NAME.recovered  "recovered" was sent and no alert since: then 3 failing runs
#                   in a row alert even inside the quiet hour (health, mqtt and
#                   verifier only)
#   NAME.failing    failing now, alerted or not (the heartbeat lists these)
# Alert files change only after Telegram took the message, so a failed send is
# retried on the next run.
count() { cat "$state/$1" 2>/dev/null || echo 0; }
fail() { # fail NAME MESSAGE
  failed=1
  printf 'failing: %s: %s\n' "$1" "$2"
  rm -f "$state/$1.passes"
  touch "$state/$1.failing"
  fails=$(( $(count "$1.fails") + 1 ))
  echo "$fails" > "$state/$1.fails"
  now=$(date +%s)
  last=$(count "$1.last")
  case "$1" in
    health|mqtt|verifier) q=$quiet; realert=$realert_fails ;;
    box-*-closing-*) q=$quiet; realert=999999 ;;   # a box's closing: every hour, no early re-alert
    *) q=$quiet_long; realert=999999 ;;   # slow checks: once a day, no early re-alert
  esac
  if [ $((now - last)) -ge "$q" ] || { [ -f "$state/$1.recovered" ] && [ "$fails" -ge "$realert" ]; }; then
    if send "ZigDash relay: $1 failed. $2"; then
      echo "$now" > "$state/$1.last"
      touch "$state/$1.down"
      rm -f "$state/$1.recovered"
    fi
  fi
}
pass() { # pass NAME [norecover]
  rm -f "$state/$1.failing" "$state/$1.fails"
  [ -f "$state/$1.down" ] || return 0
  if [ "${2:-}" = norecover ]; then rm -f "$state/$1.down" "$state/$1.passes"; return 0; fi
  n=$(( $(count "$1.passes") + 1 ))
  if [ "$n" -ge 2 ]; then
    send "ZigDash relay: $1 recovered." && rm -f "$state/$1.down" "$state/$1.passes" && touch "$state/$1.recovered"
  else
    echo "$n" > "$state/$1.passes"
  fi
}
failed=0

# Retried once after 5 s, so a single blip doesn't message the owner.
twice() { "$@" || { sleep "${RETRY_SECONDS:-5}"; "$@"; }; }

# The first 6 characters of a Home's id: enough for the installer, not the id.
first6() { printf '%s' "${1%"${1#??????}"}"; }
# The first 10 of the space-separated HOME or HOME:SECONDS in $1, as
# "012345 (66 minutes), fedcba (31 minutes)", then ", and N more".
first10() {
  i=0 out=""
  for e in $1; do
    i=$((i + 1))
    [ "$i" -le 10 ] || continue
    item=$(first6 "${e%%:*}")
    case "$e" in *:*) item="$item ($((${e#*:} / 60)) minutes)" ;; esac
    out="$out${out:+, }$item"
  done
  [ "$i" -le 10 ] || out="$out, and $((i - 10)) more"
  printf '%s' "$out"
}

# (g) Installed Homes (docs/design/installer-support.md, 4.3; verifier/presence.mjs):
# one message when the hub of a Home the installer set up has been offline for
# 30 minutes, one when it is back. Apart from fail/pass, which alert again
# every hour and need two passes to recover: here it is once per outage. The
# Homes of one run share one message, one for those gone offline and one for
# those back (the first 10, then how many more), and each Home's file changes
# only after its message was sent. State:
#   presence.down_since    when the verifier's presence client was first seen
#                          away (kept here, so it survives a verifier that keeps
#                          restarting); `fail presence` once that is 15 minutes
#   presence-home.HOME     an offline message was sent for this Home
# A Home's state is unknown when its hub has no presence on the relay (Remote
# control off, or not seen since the presence client connected): never told.
# A verifier restart tells nothing: the time a state changed is stored, and
# the same state arriving again does not move it.
# The gates with no hub are rows too (kind 'box'; verifier/boxhomes.mjs), in
# messages of their own: there is no hub. A box is told once offline, once
# back, as a hub; but for a box unknown only says that the server can't tell
# just now (its own line to the broker is down, or came up less than a minute
# ago), so it changes nothing, where a hub's outage told earlier is closed
# quietly. Like a hub, a box is judged only while the presence client is
# connected. Defined here, run after (f).
presence_check() {
  # A failing call, or an answer that isn't the expected JSON (an older verifier
  # prints its usage): nothing to do; a dead verifier is check (a).
  json=$(timeout 20 docker exec "$verifier" node cli.mjs homes status --json 2>/dev/null) || return 0
  # "up SECONDS-CONNECTED" or "down 0", then "HOME STATE SECONDS-IN-STATE KIND"
  # per Home (KIND hub or box), the times taken against the verifier's own clock
  # (its `now`, in ms).
  homes=$(printf '%s' "$json" | timeout 20 python3 -c '
import json, re, sys
d = json.load(sys.stdin)
now, rows = d["now"], d["homes"]
if type(d["connected"]) is not bool or type(now) is not int or type(rows) is not list:
    sys.exit(1)
if d["connected"] and type(d["connected_since"]) is not int:
    sys.exit(1)
out = ["up %d" % ((now - d["connected_since"]) // 1000) if d["connected"] else "down 0"]
for h in rows:
    home, state, at, kind = h["home"], h["state"], h["changed_at"], h.get("kind")
    if not re.fullmatch("[0-9a-f]{16}", home) or kind not in (None, "box"):
        sys.exit(1)
    if state not in ("online", "offline") or type(at) is not int:
        state, at = "unknown", now
    out.append("%s %s %d %s" % (home, state, (now - at) // 1000, kind or "hub"))
print("\n".join(out))
' 2>/dev/null) || return 0
  head=$(printf '%s\n' "$homes" | head -n 1)
  if [ "${head%% *}" != up ]; then
    # Not connected: a stored state may be old, so no Home is judged, from the first run.
    t=$(date +%s)
    # -s: a file cut to nothing (a full disk) starts the count again.
    [ -s "$state/presence.down_since" ] || echo "$t" > "$state/presence.down_since"
    since=$(count presence.down_since)
    case $since in ''|*[!0-9]*) since=$t; echo "$t" > "$state/presence.down_since" ;; esac
    away=$(( t - since ))
    if [ "$away" -ge "$presence_down" ]; then
      fail presence "The verifier's presence client has not been connected to the broker for $((away / 60)) minutes: an installed Home's hub or a gate with no hub going offline is not told until it is (docker logs $verifier, lines with 'verifier presence')."
    fi
    return 0
  fi
  rm -f "$state/presence.down_since"
  pass presence
  # Rows not yet confirmed or cleared since the presence client connected never alert.
  [ "${head#* }" -ge "$presence_settle" ] || return 0
  listed=" "
  off="" off_n=0 back="" back_n=0   # this run's news: "HOME:SECONDS ..." and "HOME ..."
  boff="" boff_n=0 bback="" bback_n=0   # the same for the boxes
  while read -r home st age kind; do
    [ "$home" != up ] && [ -n "$home" ] || continue
    listed="$listed$home "
    f="$state/presence-home.$home"
    case "$kind $st" in
      "hub offline")
        if [ ! -f "$f" ] && [ "$age" -gt "$presence_offline" ]; then off="$off$home:$age " off_n=$((off_n + 1)); fi ;;
      "hub online")
        if [ -f "$f" ]; then back="$back$home " back_n=$((back_n + 1)); fi ;;
      "box offline")
        if [ ! -f "$f" ] && [ "$age" -gt "$presence_offline" ]; then boff="$boff$home:$age " boff_n=$((boff_n + 1)); fi ;;
      "box online")
        if [ -f "$f" ]; then bback="$bback$home " bback_n=$((bback_n + 1)); fi ;;
      box\ *) ;;   # a box unknown: the server can't tell just now; nothing changes
      *) rm -f "$f" ;;   # a hub unknown: nothing told, and an outage told earlier is closed quietly
    esac
  done <<EOF
$homes
EOF
  if [ "$off_n" -eq 1 ]; then
    e=${off% }
    msg="the hub of installed Home $(first6 "${e%%:*}") has been offline for $((${e#*:} / 60)) minutes."
  else
    msg="the hubs of $off_n installed Homes have been offline for over $((presence_offline / 60)) minutes: $(first10 "$off")."
  fi
  if [ "$off_n" -gt 0 ] && send "ZigDash relay: $msg"; then
    for e in $off; do date +%s > "$state/presence-home.${e%%:*}"; done
  fi
  if [ "$back_n" -eq 1 ]; then
    msg="the hub of installed Home $(first6 "${back% }") is back."
  else
    msg="the hubs of $back_n installed Homes are back: $(first10 "$back")."
  fi
  if [ "$back_n" -gt 0 ] && send "ZigDash relay: $msg"; then
    for h in $back; do rm -f "$state/presence-home.$h"; done
  fi
  if [ "$boff_n" -eq 1 ]; then
    e=${boff% }
    msg="the gate with no hub $(first6 "${e%%:*}") has been offline for $((${e#*:} / 60)) minutes: its power, its Wi-Fi or its internet."
  else
    msg="$boff_n gates with no hub have been offline for over $((presence_offline / 60)) minutes (their power, their Wi-Fi or their internet): $(first10 "$boff")."
  fi
  if [ "$boff_n" -gt 0 ] && send "ZigDash relay: $msg"; then
    for e in $boff; do date +%s > "$state/presence-home.${e%%:*}"; done
  fi
  if [ "$bback_n" -eq 1 ]; then
    msg="the gate with no hub $(first6 "${bback% }") is back."
  else
    msg="$bback_n gates with no hub are back: $(first10 "$bback")."
  fi
  if [ "$bback_n" -gt 0 ] && send "ZigDash relay: $msg"; then
    for h in $bback; do rm -f "$state/presence-home.$h"; done
  fi
  # Homes no longer installed.
  for f in "$state"/presence-home.*; do
    [ -e "$f" ] || continue
    case "$listed" in *" ${f##*.} "*) ;; *) rm -f "$f" ;; esac
  done
  return 0
}

# (h) The verifier's own deep check (verifier/health.mjs; `health check` over
# its admin socket): its database answers, each MQTT client it keeps is
# connected (one away for less than 30 s, as in a broker restart, still counts
# as connected), and the People key is loaded. Unlike presence_check, a failed
# docker exec, or an answer that isn't the expected JSON, fails it. Defined
# here, run after (g). Its reason is left in $why.
verifier_check() {
  if ! json=$(timeout 20 docker exec "$verifier" node cli.mjs health check --json 2>/dev/null); then
    why="Its health check could not be run (docker exec $verifier node cli.mjs health check)."
    return 1
  fi
  why=$(printf '%s' "$json" | timeout 20 python3 -c '
import json, re, sys
NAMES = {
    "admin": "the broker admin client (new Homes and phones)",
    "svc": "the People relay client (gate presses)",
    "presence": "the presence client (installed Homes)",
    "boxes": "the client for gates with no hub",
}
try:
    d = json.loads(sys.stdin.read())
    mqtt = d["mqtt"]
    if any(type(d[k]) is not bool for k in ("ok", "db", "people_key")) or type(mqtt) is not dict or not mqtt:
        raise ValueError
    if any(not re.fullmatch("[a-z]+", k) or type(v) is not bool for k, v in mqtt.items()):
        raise ValueError
except Exception:
    print("Its health check answered something other than the expected JSON.")
    sys.exit(1)
down = [] if d["db"] else ["its database does not answer"]
down += ["%s is not connected to the broker" % NAMES.get(k, "MQTT client " + k) for k, v in mqtt.items() if not v]
if not d["people_key"]:
    down.append("the People key is not loaded")
if d["ok"] and not down:
    sys.exit(0)
text = "; ".join(down) or "its health check says not ok"
print(text[0].upper() + text[1:] + ".")
sys.exit(1)
' 2>/dev/null)
}
verifier_run() {
  why=""
  if twice verifier_check; then pass verifier; else fail verifier "${why:-Its health check failed.} (docker logs $verifier)"; fi
}

# (d) The verifier's log lines of the last 6 minutes (on stderr), each kind its
# own check. Defined here, run after (c).
#   email: a sending problem alerts at once:
#     "verifier: email not sent (timed out|no answer)"   Resend unreachable
#     "verifier: email refused (401|403|429|5xx)"         key, quota or provider down
#   Other refusals (a 422 for one bad address) alert only at 3 or more in the
#   window.
#   email-cap: "verifier: sign-in and invite emails over ..." (signin.mjs, at
#   most once an hour): the sign-in codes and invites of the hour or the day are
#   used up, and the next ones are refused until the cap frees up.
#   notice-cap: "verifier: a ... notice dropped" (notices.mjs): a phone already
#   had its 30 push notices of the day.
# None sends a "recovered" message: they have no steady state. The two caps
# alert at most once a day each.
serious_re='not sent|refused \((401|403|429|5[0-9][0-9])\)'
logs_check() {
  if ! logs=$(timeout 20 docker logs --since 6m "$verifier" 2>&1); then
    fail email "Can't read the logs of $verifier."
    return 0
  fi
  lines=$(printf '%s\n' "$logs" | grep -E 'verifier: email (not sent|refused)')
  serious=$(printf '%s\n' "$lines" | grep -cE "$serious_re")
  total=$(printf '%s\n' "$lines" | grep -c .)
  if [ "$serious" -gt 0 ]; then
    fail email "Sign-in/invite emails are not going out ($serious sending error(s) in 6 minutes, e.g. $(printf '%s\n' "$lines" | grep -E "$serious_re" | tail -1 | sed 's/.*verifier: //'))."
  elif [ "$total" -ge 3 ]; then
    fail email "$total sign-in/invite emails refused in 6 minutes."
  else
    pass email norecover
  fi
  cap=$(printf '%s\n' "$logs" | grep 'verifier: sign-in and invite emails over ' | tail -1 | sed 's/.*verifier: //')
  if [ -n "$cap" ]; then
    fail email-cap "Sign-in codes and invites are refused for now: $cap."
  else
    pass email-cap norecover
  fi
  dropped=$(printf '%s\n' "$logs" | grep -c 'verifier: a .* notice dropped')
  if [ "$dropped" -gt 0 ]; then
    fail notice-cap "$dropped push notice(s) dropped in 6 minutes: a phone already had its 30 of the day."
  else
    pass notice-cap norecover
  fi
}

# (i) The gates with no hub's open alerts (verifier/boxhomes.mjs; `boxes alerts`
# over its admin socket): {now, alerts: [{id, box, kind, text, began, ended}]},
# the oldest first for each box and kind. A failed docker exec, or an answer
# that isn't that JSON (tried twice), fails `boxes`, once a day, and begins or
# ends no box's check. Otherwise each box and kind with something open is a
# check of its own, named after its oldest open alert,
#   box-<first 6 of the box's id>-<kind>-<that alert's id>
# failing while that alert is open: a closing told every hour, the other kinds
# once a day (fail's rule). A new name is a new check, so the first alert after
# the owner marked the ones before seen (`boxes seen`) is told at once. Once its
# alert is no longer the oldest open one, the check ends without a message and
# its state files go. What a Shelly sent is never trusted, though the verifier
# has cleaned it: every control character in it becomes a space, a double quote a
# single one, and it is cut at 300 characters (Telegram takes 4096 in all).
# Defined here, run after (h).
BOX_STATES='silent settings heat battery presses'   # kinds that are states: open until marked seen, with an end
boxes_ask() {
  json=$(timeout 20 docker exec "$verifier" node cli.mjs boxes alerts --json 2>/dev/null) || return 1
  # "NAME MESSAGE" per box and kind with an open alert.
  rows=$(printf '%s' "$json" | PYTHONIOENCODING=utf-8 BOX_STATES="$BOX_STATES" timeout 20 python3 -c '
import json, os, re, sys, unicodedata
d = json.load(sys.stdin)
now, alerts = d["now"], d["alerts"]
if type(now) is not int or type(alerts) is not list:
    sys.exit(1)
groups = {}
for a in alerts:
    if type(a) is not dict or type(a["id"]) is not int or not 0 <= a["id"] < 2**63 or type(a["text"]) is not str:
        sys.exit(1)
    if type(a["box"]) is not str or not re.fullmatch("[0-9a-f]{16}", a["box"]):
        sys.exit(1)
    if type(a["kind"]) is not str or not re.fullmatch("[a-z]{1,20}", a["kind"]):   # also a kind this script does not know: once a day
        sys.exit(1)
    if type(a["began"]) is not int or (a["ended"] is not None and type(a["ended"]) is not int):
        sys.exit(1)
    groups.setdefault((a["box"], a["kind"]), []).append(a)
def ago(t):
    m = max(0, now - t) // 60000
    if m < 120:
        return "%d minute%s" % (m, "" if m == 1 else "s")
    if m < 2880:
        return "%d hours" % (m // 60)
    return "%d days" % (m // 1440)
def clean(s):
    s = "".join(" " if unicodedata.category(c) in ("Cc", "Cf", "Cs", "Zl", "Zp") else c for c in s)
    return re.sub(" +", " ", s).strip()[:300].replace("\"", "\u0027")
states = os.environ["BOX_STATES"].split()
for (box, kind), xs in sorted(groups.items()):
    a = min(xs, key=lambda x: x["id"])   # not by `began`: the server may have set its clock back since
    text, when = a["text"], "It began %s ago" % ago(a["began"])
    if kind in states:   # each is a piece of the same state: the last one says what was wrong by then, and it goes on while one of them does
        text = max(xs, key=lambda x: x["id"])["text"]
        ends = [x["ended"] for x in xs]
        when += ", and is not over yet" if None in ends else ", and was over %s ago" % ago(max(ends))
    print("box-%s-%s-%d The gate with no hub %s: %s, \"%s\". %s. %d of this kind open (boxes show, then boxes seen)." % (
        box[:6], kind, a["id"], box[:6], kind, clean(text), when, len(xs)))
' 2>/dev/null)
}
boxes_check() {
  if ! twice boxes_ask; then
    fail boxes "The open alerts of the gates with no hub could not be read (docker exec $verifier node cli.mjs boxes alerts --json): none is told until they can."
    return 0
  fi
  pass boxes
  open=" "
  while read -r name msg; do
    [ -n "$name" ] || continue
    open="$open$name "
    fail "$name" "$msg"
  done <<EOF
$rows
EOF
  # Checks whose alert is no longer the oldest open one: ended quietly, every file gone.
  for f in "$state"/box-*; do
    [ -e "$f" ] || continue
    name=${f##*/}
    name=${name%%.*}
    case "$open" in *" $name "*) ;; *) rm -f "$state/$name".* ;; esac
  done
  return 0
}

# Once a day, in the hour HEARTBEAT_HOUR (owner's time): alive, with the upload's
# age and the checks failing now. Defined here, run last.
alive_check() {
  tz="${HEARTBEAT_TZ:-Asia/Jerusalem}"
  want=$(printf '%s' "${HEARTBEAT_HOUR:-9}" | sed 's/^0*//')
  if [ "$(TZ="$tz" date +%-H)" -eq "${want:-0}" ] && [ "$(cat "$state/heartbeat.day" 2>/dev/null)" != "$(TZ="$tz" date +%F)" ]; then
    if up=$(stat -c %Y "$upload_stamp" 2>/dev/null); then
      age="$(( ($(date +%s) - up) / 3600 )) h ago"
    else
      age="never"
    fi
    down=$(cd "$state" && ls -- *.failing 2>/dev/null | sed 's/\.failing$//' | tr '\n' ' ' | sed 's/ *$//')
    send "ZigDash relay monitor alive. Last backup upload: $age.${down:+ Failing now: $down}" &&
      TZ="$tz" date +%F > "$state/heartbeat.day"
  fi
}

# A value it doesn't know runs nothing: never the whole watch by mistake.
case "${MONITOR_ONLY:-}" in
  '') ;;
  presence) presence_check; exit "$failed" ;;
  verifier) verifier_run; exit "$failed" ;;
  logs) logs_check; exit "$failed" ;;
  boxes) boxes_check; exit "$failed" ;;
  alive) alive_check; exit "$failed" ;;
  *) echo "MONITOR_ONLY is presence, verifier, logs, boxes or alive, not '$MONITOR_ONLY'" >&2; exit 2 ;;
esac

# (a) The verifier answers 200 through Caddy.
health() { [ "$(timeout 20 curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$health_url")" = 200 ]; }
if twice health; then pass health; else fail health "$health_url does not answer 200."; fi

# (b) Mosquitto answers an MQTT connect over TLS on the hubs' port. Any CONNACK
# passes (this anonymous connect is refused with "not authorized", which still
# proves the broker answers); a bad certificate fails the TLS handshake.
mqtt() {
  timeout 20 python3 - "$mqtt_host" "$mqtt_port" <<'EOF'
import socket, ssl, sys
host, port = sys.argv[1], int(sys.argv[2])
cid = b"zigdash-monitor"
var = b"\x00\x04MQTT\x04\x02\x00\x1e" + len(cid).to_bytes(2, "big") + cid
with socket.create_connection((host, port), timeout=10) as raw:
    with ssl.create_default_context().wrap_socket(raw, server_hostname=host) as s:
        s.settimeout(10)
        s.sendall(b"\x10" + bytes([len(var)]) + var)
        sys.exit(0 if s.recv(4)[:2] == b"\x20\x02" else 1)
EOF
}
if twice mqtt >/dev/null 2>&1; then pass mqtt; else fail mqtt "No MQTT answer on $mqtt_host:$mqtt_port."; fi

# (c) Certificates: both TLS ports (Caddy's and Mosquitto's copy, synced by
# sync-certs.sh) valid for CERT_MIN_DAYS more days. A port that can't be
# reached at all is left to checks (a) and (b).
days=$(timeout 30 python3 - "$mqtt_host" "$https_port" "$mqtt_port" <<'EOF' 2>/dev/null
import socket, ssl, sys, time
host, out = sys.argv[1], []
for port in sys.argv[2:]:
    try:
        with socket.create_connection((host, int(port)), timeout=10) as raw:
            with ssl.create_default_context().wrap_socket(raw, server_hostname=host) as s:
                left = (ssl.cert_time_to_seconds(s.getpeercert()["notAfter"]) - time.time()) / 86400
                out.append(f"{port}:{int(left)}")
    except Exception:
        pass
print(" ".join(out))
EOF
)
short=$(for d in $days; do [ "${d#*:}" -ge "$cert_min_days" ] || printf '%s ' "$d"; done)
if [ -n "$short" ]; then
  fail cert "Certificate expires soon on $mqtt_host (port:days left): ${short% }. Check Caddy's renewal and sync-certs.sh."
elif [ -n "$days" ]; then
  pass cert
fi

# (d) The verifier's log lines: email, email-cap, notice-cap; defined above.
logs_check

# (e) Email key: the verifier reads PEOPLE_EMAIL_KEY_FILE once, at start, and
# logs "PEOPLE_EMAIL_KEY_FILE unreadable" when email is off. When that line is
# seen, email-key.started keeps the container's StartedAt: the check fails while
# the container is the same one (even after its log rotated) and is read again
# only after a restart, passing when the new start's log lacks the line.
keymsg="Email is off: the verifier couldn't read its Resend key at start (deploy/secrets/people-email-key, mode 600, uid 1000); fix it and restart the verifier."
if started=$(timeout 20 docker inspect -f '{{.State.StartedAt}}' "$verifier" 2>/dev/null) && [ -n "$started" ]; then
  if [ "$(cat "$state/email-key.started" 2>/dev/null)" = "$started" ]; then
    fail email-key "$keymsg"
  elif startlogs=$(timeout 20 docker logs --since "$started" "$verifier" 2>&1); then
    if printf '%s\n' "$startlogs" | grep -q 'verifier: PEOPLE_EMAIL_KEY_FILE unreadable'; then
      echo "$started" > "$state/email-key.started"
      fail email-key "$keymsg"
    else
      rm -f "$state/email-key.started"
      pass email-key
    fi
  fi
fi

# (f) The off-box backup upload (backup-db.sh touches uploaded.stamp after each
# successful upload, daily at 03:47): the stamp is younger than 26 hours.
if [ -n "$(find "$upload_stamp" -mmin -"$upload_max_min" 2>/dev/null)" ]; then
  pass backup
else
  fail backup "No off-box backup upload in $((upload_max_min / 60)) hours ($upload_stamp missing or old)."
fi

# (g) Installed Homes: defined above.
presence_check

# (h) The verifier's health check: defined above.
verifier_run

# (i) The gates with no hub's alerts: defined above.
boxes_check

# The daily "alive" message: defined above.
alive_check

# One "all ok" line in syslog an hour, so a quiet log still shows the runs.
if [ "$failed" = 0 ] && [ -z "$(find "$state/ok.logged" -mmin -60 2>/dev/null)" ]; then
  echo "all checks ok"
  touch "$state/ok.logged"
fi

exit "$failed"
