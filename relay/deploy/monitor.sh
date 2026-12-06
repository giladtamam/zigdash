#!/bin/sh
# The relay's 5-minute watch (docs/design/people-release.md, A5). Per check: at
# most one Telegram message to the owner an hour while it fails; a short
# "recovered" message after two passes in a row following an alert. Once a day
# (HEARTBEAT_HOUR) an "alive" message, so a dead cron or bot is noticed too.
#
# Run on the host from root's crontab, with the settings in a root-only file:
#   */5 * * * * set -a; . /etc/zigdash-monitor.env; set +a; flock -n /run/zigdash-monitor.lock sh /opt/zigdash-relay/deploy/monitor.sh 2>&1 | logger -t zigdash-monitor
# Settings, from the environment:
#   TELEGRAM_BOT_TOKEN    the bot's token (required; never on a command line)
#   TELEGRAM_CHAT_ID      the owner's chat (required)
#   HEALTH_URL            the verifier's health route, through Caddy as phones reach it
#                         (https://relay.zigdash.app/v1/health)
#   MQTT_HOST, MQTT_PORT  the broker as hubs reach it, TLS (relay.zigdash.app, 8883)
#   VERIFIER_CONTAINER    for the email check (zigdash-relay-verifier-1)
#   UPLOAD_STAMP          touched by backup-db.sh after each off-box upload
#                         (/var/backups/zigdash-verifier/uploaded.stamp)
#   UPLOAD_MAX_MINUTES    the stamp's allowed age (1560 = 26 h)
#   STATE_DIR             per-check state (/var/lib/zigdash-monitor)
#   QUIET_SECONDS         at most one alert per check in this time (3600)
#   HEARTBEAT_HOUR, HEARTBEAT_TZ   the daily "alive" message (09, Asia/Jerusalem)
# Output (what was sent, what fails) goes to syslog through the cron line.
# Needs curl, python3, docker, find and coreutils' timeout on the host.
set -u
: "${TELEGRAM_BOT_TOKEN:?}" "${TELEGRAM_CHAT_ID:?}"
health_url="${HEALTH_URL:-https://relay.zigdash.app/v1/health}"
mqtt_host="${MQTT_HOST:-relay.zigdash.app}"
mqtt_port="${MQTT_PORT:-8883}"
verifier="${VERIFIER_CONTAINER:-zigdash-relay-verifier-1}"
upload_stamp="${UPLOAD_STAMP:-/var/backups/zigdash-verifier/uploaded.stamp}"
upload_max_min="${UPLOAD_MAX_MINUTES:-1560}"
state="${STATE_DIR:-/var/lib/zigdash-monitor}"
quiet="${QUIET_SECONDS:-3600}"
umask 077
mkdir -p "$state"

# Sends $1 to the owner; succeeds only when Telegram answers ok. The token goes
# to curl on stdin (-K -), so it never shows in the process list.
send() {
  answer=$(printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$TELEGRAM_BOT_TOKEN" |
    timeout 20 curl -sS --max-time 15 -K - --data-urlencode "chat_id=$TELEGRAM_CHAT_ID" \
      --data-urlencode "text=$1")
  case "$answer" in
    *'"ok":true'*) echo "sent: $1 (message_id $(printf '%s' "$answer" | grep -o '"message_id":[0-9]*' | cut -d: -f2))" ;;
    *) echo "not sent: $1"; return 1 ;;
  esac
}

# State per check NAME, in STATE_DIR:
#   NAME.last    time of the last alert; kept across recoveries, so a flapping
#                check still alerts at most once per QUIET_SECONDS
#   NAME.down    present from an alert until "recovered" is sent
#   NAME.passes  passes in a row while down
# Files change only after Telegram took the message, so a failed send is
# retried on the next run.
fail() { # fail NAME MESSAGE
  failed=1
  echo "failing: $1: $2"
  rm -f "$state/$1.passes"
  now=$(date +%s)
  last=$(cat "$state/$1.last" 2>/dev/null || echo 0)
  if [ $((now - last)) -ge "$quiet" ] && send "ZigDash relay: $1 failed. $2"; then
    echo "$now" > "$state/$1.last"
    touch "$state/$1.down"
  fi
}
pass() { # pass NAME [norecover]
  [ -f "$state/$1.down" ] || return 0
  if [ "${2:-}" = norecover ]; then rm -f "$state/$1.down" "$state/$1.passes"; return 0; fi
  n=$(( $(cat "$state/$1.passes" 2>/dev/null || echo 0) + 1 ))
  if [ "$n" -ge 2 ]; then
    send "ZigDash relay: $1 recovered." && rm -f "$state/$1.down" "$state/$1.passes"
  else
    echo "$n" > "$state/$1.passes"
  fi
}
failed=0

# Retried once after 5 s, so a single blip doesn't message the owner.
twice() { "$@" || { sleep 5; "$@"; }; }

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

# (c) Email sending (signin.mjs, on stderr). A sending problem alerts at once:
#   "verifier: email not sent (timed out|no answer)"   Resend unreachable
#   "verifier: email refused (401|403|429|5xx)"         key, quota or provider down
#   "verifier: PEOPLE_EMAIL_KEY_FILE unreadable"        email is off
# Other refusals (a 422 for one bad address) alert only at 3 or more in the
# window. No "recovered" message for this one: it has no steady state.
if logs=$(timeout 20 docker logs --since 6m "$verifier" 2>&1); then
  lines=$(printf '%s\n' "$logs" | grep -E 'verifier: (email (not sent|refused)|PEOPLE_EMAIL_KEY_FILE unreadable)')
  serious=$(printf '%s\n' "$lines" | grep -cE 'not sent|refused \((401|403|429|5[0-9][0-9])\)|unreadable')
  total=$(printf '%s\n' "$lines" | grep -c .)
  if [ "$serious" -gt 0 ]; then
    fail email "Sign-in/invite emails are not going out ($serious sending error(s) in 6 minutes, e.g. $(printf '%s\n' "$lines" | grep -E 'not sent|refused \((401|403|429|5)|unreadable' | tail -1 | sed 's/.*verifier: //'))."
  elif [ "$total" -ge 3 ]; then
    fail email "$total sign-in/invite emails refused in 6 minutes."
  else
    pass email norecover
  fi
else
  fail email "Can't read the logs of $verifier."
fi

# (d) The off-box backup upload (backup-db.sh touches uploaded.stamp after each
# successful upload, daily at 03:47): the stamp is younger than 26 hours.
if [ -n "$(find "$upload_stamp" -mmin -"$upload_max_min" 2>/dev/null)" ]; then
  pass backup
else
  fail backup "No off-box backup upload in $((upload_max_min / 60)) hours ($upload_stamp missing or old)."
fi

# Once a day, in the hour HEARTBEAT_HOUR (owner's time): alive, with the upload's age.
tz="${HEARTBEAT_TZ:-Asia/Jerusalem}"
if [ "$(TZ="$tz" date +%H)" = "${HEARTBEAT_HOUR:-09}" ] && [ "$(cat "$state/heartbeat.day" 2>/dev/null)" != "$(TZ="$tz" date +%F)" ]; then
  if up=$(stat -c %Y "$upload_stamp" 2>/dev/null); then
    age="$(( ($(date +%s) - up) / 3600 )) h ago"
  else
    age="never"
  fi
  down=$(cd "$state" && ls -- *.down 2>/dev/null | sed 's/\.down$//' | tr '\n' ' ')
  send "ZigDash relay monitor alive. Last backup upload: $age.${down:+ Still failing: $down}" &&
    TZ="$tz" date +%F > "$state/heartbeat.day"
fi

exit "$failed"
