#!/bin/sh
# The relay's 5-minute watch (docs/design/people-release.md, A5): one Telegram
# message to the owner when a check fails, then quiet for that check for an
# hour; a short "recovered" message when it passes again after an alert.
#
# Run on the host from root's crontab, with the settings in a root-only file:
#   */5 * * * * set -a; . /etc/zigdash-monitor.env; set +a; sh /opt/zigdash-relay/deploy/monitor.sh >/dev/null 2>&1 || logger -t zigdash-monitor failed
# Settings, from the environment:
#   TELEGRAM_BOT_TOKEN    the bot's token (required; never on a command line)
#   TELEGRAM_CHAT_ID      the owner's chat (required)
#   HEALTH_URL            the verifier's health route, through Caddy as phones reach it
#                         (https://relay.zigdash.app/v1/health)
#   MQTT_HOST, MQTT_PORT  the broker as hubs reach it, TLS (relay.zigdash.app, 8883)
#   VERIFIER_CONTAINER    for the email check (zigdash-relay-verifier-1)
#   STATE_DIR             alert stamps (/var/lib/zigdash-monitor)
#   QUIET_SECONDS         quiet time per check after an alert (3600)
#   UPLOAD_STAMP          touched by backup-db.sh after each off-box upload
#                         (/var/backups/zigdash-verifier/uploaded.stamp)
#   UPLOAD_MAX_MINUTES    the stamp's allowed age (1560 = 26 h)
# Needs curl, python3, find and docker on the host.
set -u
: "${TELEGRAM_BOT_TOKEN:?}" "${TELEGRAM_CHAT_ID:?}"
health_url="${HEALTH_URL:-https://relay.zigdash.app/v1/health}"
mqtt_host="${MQTT_HOST:-relay.zigdash.app}"
mqtt_port="${MQTT_PORT:-8883}"
verifier="${VERIFIER_CONTAINER:-zigdash-relay-verifier-1}"
state="${STATE_DIR:-/var/lib/zigdash-monitor}"
quiet="${QUIET_SECONDS:-3600}"
upload_stamp="${UPLOAD_STAMP:-/var/backups/zigdash-verifier/uploaded.stamp}"
upload_max_min="${UPLOAD_MAX_MINUTES:-1560}"
umask 077
mkdir -p "$state"

# Sends $1 to the owner; succeeds only when Telegram answers ok. The token goes
# to curl on stdin (-K -), so it never shows in the process list.
send() {
  answer=$(printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$TELEGRAM_BOT_TOKEN" |
    curl -sS --max-time 15 -K - --data-urlencode "chat_id=$TELEGRAM_CHAT_ID" \
      --data-urlencode "text=$1")
  case "$answer" in
    *'"ok":true'*) echo "sent: $1 (message_id $(printf '%s' "$answer" | grep -o '"message_id":[0-9]*' | cut -d: -f2))" ;;
    *) echo "not sent: $1"; return 1 ;;
  esac
}

# report NAME OK MESSAGE: alert once per quiet period while failing; one
# "recovered" when it passes after an alert. A stamp is written only after
# Telegram took the message, so a failed send is retried on the next run.
failed=0
report() {
  stamp="$state/$1.alerted"
  if [ "$2" = ok ]; then
    if [ -f "$stamp" ] && send "ZigDash relay: $1 recovered."; then rm -f "$stamp"; fi
    return
  fi
  failed=1
  now=$(date +%s)
  last=$(cat "$stamp" 2>/dev/null || echo 0)
  if [ $((now - last)) -ge "$quiet" ] && send "ZigDash relay: $1 failed. $3"; then
    echo "$now" > "$stamp"
  fi
}

# Retried once after 5 s, so a single blip doesn't message the owner.
twice() { "$@" || { sleep 5; "$@"; }; }

# (a) The verifier answers 200 through Caddy.
health() { [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$health_url")" = 200 ]; }
if twice health; then report health ok; else report health fail "$health_url does not answer 200."; fi

# (b) Mosquitto answers an MQTT connect over TLS on the hubs' port. Any CONNACK
# passes (this anonymous connect is refused with "not authorized", which still
# proves the broker answers); a bad certificate fails the TLS handshake.
mqtt() {
  python3 - "$mqtt_host" "$mqtt_port" <<'EOF'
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
if twice mqtt >/dev/null 2>&1; then report mqtt ok; else report mqtt fail "No MQTT answer on $mqtt_host:$mqtt_port."; fi

# (c) No email failures in the verifier's log (signin.mjs logs them with
# console.error, so they are on stderr). Unreadable logs count as a failure.
if logs=$(docker logs --since 6m "$verifier" 2>&1); then
  n=$(printf '%s\n' "$logs" | grep -cE 'verifier: email (not sent|refused)')
  if [ "$n" -eq 0 ]; then report email ok; else report email fail "$n sign-in/invite email(s) not sent in the last 6 minutes."; fi
else
  report email fail "Can't read the logs of $verifier."
fi

# (d) The off-box backup upload (backup-db.sh touches uploaded.stamp after each
# successful upload, daily at 03:47): the stamp is younger than 26 hours.
if [ -n "$(find "$upload_stamp" -mmin -"$upload_max_min" 2>/dev/null)" ]; then
  report backup ok
else
  report backup fail "No off-box backup upload in $((upload_max_min / 60)) hours ($upload_stamp missing or old)."
fi

exit "$failed"
