#!/bin/sh
# prepare-hub.sh: the installer's bench steps for one hub, from the
# installer's computer.
#
#   prepare-hub.sh new [--step] <hub address>
#                                 a stock hub on the bench: steps 1 to 9.
#                                 --step waits after every step.
#   prepare-hub.sh new            the Cloudflare side only (steps 2 and 3)
#   prepare-hub.sh resume [--step] <label>
#                                 go on after a stop
#   prepare-hub.sh check <label>  the checks only; changes nothing. It
#                                 signs in to the hub through its tunnel.
#   prepare-hub.sh done <label>   delete the two plain files with the passwords
#   prepare-hub.sh audit          read every hub's Cloudflare objects; touches no hub
#   prepare-hub.sh remove <label> take a hub's Cloudflare objects away
#
# On the hub the work is done by seed/bench.sh and the seed scripts.
#
# Nothing about a customer is in this file. It reads:
#   $ZD_HOME/settings   ACCOUNT= ZONE= ZONE_NAME= EMAIL= IDP= and, optional,
#                       OWN_TUNNELS= OWN_APPS= OWN_DNS= (names, comma separated);
#                       for a hub also PROGRAM= (the tunnel program built
#                       for the hub), PROGRAM_SHA256= and PROGRAM_CPU=
#   $ZD_HOME/handover-sheet.md   the sheet to fill, when it is there
#   the API token       from the Keychain (item "zigdash-hubs-cf"), or from
#                       the 600 file named in ZD_TOKEN_FILE
# and writes one folder per hub, $ZD_HOME/hubs/<label>/ (mode 700): the
# state, the record, the hub's host key, and until `done` the passwords
# and the filled sheet; the hub's own key in $ZD_KEYS; one block in
# ~/.ssh/config.

set -u
umask 077

ZD_HOME=${ZD_HOME:-$HOME/Documents/ziggate-install}
API=https://api.cloudflare.com/client/v4
KEYS=${ZD_KEYS:-$HOME/keys}
HERE=$(cd "$(dirname "$0")" && pwd)
# ZD_SEED_DIR and ZD_SSH_CONFIG let the tests stand in for the seed
# scripts and keep away from the real ~/.ssh.
SEED=${ZD_SEED_DIR:-$HERE/seed}
SSH_CONFIG=${ZD_SSH_CONFIG:-$HOME/.ssh/config}
HUB_USER=${ZD_HUB_USER:-smlight}
# OS versions the seed scripts were proven on.
OS_OK="1.0.2"
# No letter or digit that is easy to misread.
PWCHARS='a-km-np-zA-HJ-NP-Z2-9'
STEP=
AUTH=
SUDOPW=
PROXY=
ADDR=
KH=
AGENT=
ECHO_OFF=
CHECKING=
CT=20
RD=
RD_LIVE=
HUB_OS=

say() { printf '%s\n' "$*"; }
die() {
	say "prepare-hub: $*" >&2
	exit 1
}

TMP=$(mktemp -d) || die "no temporary folder"
trap 'trap "" INT TERM HUP; [ -z "$ECHO_OFF" ] || stty echo 2>/dev/null; [ -z "$RD_LIVE" ] || { CT=5; unpush; }; [ -z "$AGENT" ] || ssh-agent -k >/dev/null 2>&1; rm -rf "${TMP:?}"' EXIT
trap 'exit 1' INT TERM HUP

# ---- settings and the token -------------------------------------------

setting() {
	sed -n "s/^$1=//p" "$ZD_HOME/settings" 2>/dev/null | head -1
}

load_settings() {
	[ -f "$ZD_HOME/settings" ] || die "no settings file at $ZD_HOME/settings"
	ACCOUNT=$(setting ACCOUNT)
	ZONE=$(setting ZONE)
	ZONE_NAME=$(setting ZONE_NAME)
	EMAIL=$(setting EMAIL)
	IDP=$(setting IDP)
	OWN_TUNNELS=$(setting OWN_TUNNELS)
	OWN_APPS=$(setting OWN_APPS)
	OWN_DNS=$(setting OWN_DNS)
	for v in "$ACCOUNT" "$ZONE" "$ZONE_NAME" "$EMAIL" "$IDP"; do
		[ -n "$v" ] || die "the settings file needs ACCOUNT, ZONE, ZONE_NAME, EMAIL and IDP"
	done
	export ZONE_NAME EMAIL IDP OWN_TUNNELS OWN_APPS OWN_DNS
}

# The token never becomes an argument: it goes from the Keychain into a
# header file that curl reads.
load_token() {
	if [ -n "${ZD_TOKEN_FILE:-}" ]; then
		[ -f "$ZD_TOKEN_FILE" ] || die "no token file at the path in ZD_TOKEN_FILE"
		case $(ls -l "$ZD_TOKEN_FILE") in
		-r[w-]-------*) ;;
		*) die "the token file can be read by others; make it 600" ;;
		esac
		tok=$(tr -d '\r\n' <"$ZD_TOKEN_FILE") || tok=
		[ -n "$tok" ] || die "the token file is empty"
	else
		tok=$(security find-generic-password -s zigdash-hubs-cf -w 2>/dev/null) || tok=
		[ -n "$tok" ] || die "no API token in the Keychain (item zigdash-hubs-cf)"
	fi
	printf 'Authorization: Bearer %s\n' "$tok" >"$TMP/hdr"
	tok=
}

# cf METHOD PATH [json file] -> the answer's body on standard output
cf() {
	_m=$1
	_p=$2
	printf 'url = "%s%s"\n' "$API" "$_p" >"$TMP/url"
	if [ -n "${3:-}" ]; then
		curl -sS -m 30 -X "$_m" -H @"$TMP/hdr" -H 'Content-Type: application/json' \
			--data @"$3" -K "$TMP/url"
	else
		curl -sS -m 30 -X "$_m" -H @"$TMP/hdr" -K "$TMP/url"
	fi
}

# py 'code' : python over the JSON on standard input, as `j`
py() {
	python3 -c 'import sys, json, os
try:
    j = json.load(sys.stdin)
except Exception:
    sys.exit(3)
def alert_on(j):
    # on, with no filter at all (every tunnel, every change), and sent to someone
    for p in j.get("result") or []:
        if p.get("alert_type") != "tunnel_health_event" or not p.get("enabled"): continue
        if any(v for v in (p.get("filters") or {}).values()): continue
        if not any(v for v in (p.get("mechanisms") or {}).values()): continue
        return True
    return False
def whole():
    # a list answer that is only its first page must not read as the whole
    if not j.get("success"): sys.exit(1)
    r = j.get("result") or []
    n = (j.get("result_info") or {}).get("total_count")
    if not isinstance(r, list) or n is None or n > len(r): sys.exit(4)
    return r
'"$1"
}

ok() { py 'sys.exit(0 if j.get("success") else 1)'; }

# ---- the record --------------------------------------------------------

rec_get() { sed -n "s/^$1=//p" "$DIR/record" 2>/dev/null | head -1; }

rec_set() {
	rec_del "$1"
	printf '%s=%s\n' "$1" "$2" >>"$DIR/record"
}

rec_del() {
	[ -f "$DIR/record" ] || return 0
	grep -v "^$1=" "$DIR/record" >"$DIR/record.new" || :
	mv -f "$DIR/record.new" "$DIR/record"
}

done_step() { grep -qx "step$1" "$DIR/state" 2>/dev/null; }
mark_step() { done_step "$1" || say "step$1" >>"$DIR/state"; }

hub_dir() {
	case $1 in
	hub-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
	*) die "a label looks like hub-1a2b3c" ;;
	esac
	LABEL=$1
	DIR=$ZD_HOME/hubs/$LABEL
}

# ---- reading the account ----------------------------------------------

tunnel_by_name() { # -> id, or nothing
	cf GET "/accounts/$ACCOUNT/cfd_tunnel?name=$1&is_deleted=false" |
		N=$1 py 'r = [t for t in whole() if t.get("name") == os.environ["N"] and not t.get("deleted_at")]
if len(r) > 1: sys.exit(5)
print(r[0]["id"] if r else "")'
}

apps_json() { cf GET "/accounts/$ACCOUNT/access/apps?per_page=1000"; }

app_ids_for() { # label host -> ids of applications named so or on that hostname
	_i=
	[ -z "${DIR:-}" ] || _i=$(rec_get app)
	apps_json | L=$1 H=$2 I=$_i py 'e = os.environ
for a in whole():
    if a.get("name") == e["L"] or a.get("domain") == e["H"] or e["H"] in (a.get("self_hosted_domains") or []) or (e["I"] and a.get("id") == e["I"]):
        print(a["id"])'
}

dns_ids_for() { # host -> record ids
	cf GET "/zones/$ZONE/dns_records?name=$1" |
		py 'for r in whole(): print(r["id"])'
}

# The id to work on. One read of the account's whole list of live
# tunnels: the one with this hub's label, or the one with the recorded
# id (a tunnel renamed in the dashboard is still this hub's). Nothing
# printed means the tunnel is gone; a list that cannot be read, or two
# different tunnels, is a failure, never "gone".
tunnel_now() {
	cf GET "/accounts/$ACCOUNT/cfd_tunnel?is_deleted=false&per_page=1000" |
		L=$LABEL I=$(rec_get tunnel) py 'e = os.environ
ids = {t["id"] for t in whole() if not t.get("deleted_at") and (t.get("name") == e["L"] or (e["I"] and t.get("id") == e["I"]))}
if len(ids) > 1: sys.exit(5)
print("".join(ids))'
}

# One hub is one connector; a connector holds several connections.
connectors() { # tunnel id -> how many programs are attached
	cf GET "/accounts/$ACCOUNT/cfd_tunnel/$1" |
		py 'c = (j.get("result") or {}).get("connections")
if not j.get("success") or not isinstance(c, list): sys.exit(1)
print(len({x.get("client_id") for x in c}))'
}

connections() { # tunnel id -> how many
	cf GET "/accounts/$ACCOUNT/cfd_tunnel/$1" |
		py 'c = (j.get("result") or {}).get("connections")
if not j.get("success") or not isinstance(c, list): sys.exit(1)
print(len(c))'
}

# ---- the read-back -----------------------------------------------------

# Each prints nothing when the object is as this script writes it, or
# one line per difference.

check_app() { # app id, host
	cf GET "/accounts/$ACCOUNT/access/apps/$1" | H=$2 py '
if not j.get("success"): sys.exit(1)
a = j["result"]; e = os.environ
def want(k, v):
    if a.get(k) != v: print("application: %s is %r" % (k, a.get(k)))
want("type", "self_hosted")
if a.get("domain") != e["H"]: print("application: domain is not the hub hostname")
want("session_duration", "1h")
want("allowed_idps", [e["IDP"]])
want("auto_redirect_to_identity", True)
want("skip_interstitial", True)
want("app_launcher_visible", False)
doms = a.get("self_hosted_domains")
if doms not in (None, [], [e["H"]]): print("application: %d other hostnames" % len(doms))
dest = a.get("destinations")
if dest not in (None, [], [{"type": "public", "uri": e["H"]}]): print("application: %d other destinations" % len(dest))
p = a.get("policies") or []
if len(p) != 1:
    print("application: %d policies" % len(p))
else:
    p = p[0]
    if p.get("decision") != "allow": print("policy: decision %r" % p.get("decision"))
    if p.get("include") != [{"email": {"email": e["EMAIL"]}}]: print("policy: include is not the one address")
    if p.get("exclude"): print("policy: has an exclude")
    if p.get("require"): print("policy: has a require")
    # its own hour: a sign-in made at another application cannot renew it
    if p.get("session_duration") != "1h": print("policy: its session is not one hour")
' || say "application: cannot be read"
}

check_route() { # tunnel id, host
	cf GET "/accounts/$ACCOUNT/cfd_tunnel/$1/configurations" | H=$2 py '
if not j.get("success"): sys.exit(1)
c = (j.get("result") or {}).get("config") or {}
i = c.get("ingress") or []
if (c.get("warp-routing") or {}).get("enabled"): print("routes: private network routing is on")
slim = [{k: v for k, v in r.items() if k in ("hostname", "service", "path") and v} for r in i]
if slim != [{"hostname": os.environ["H"], "service": "ssh://localhost:22"}, {"service": "http_status:404"}]:
    print("routes: not the two this script writes (%d rules)" % len(i))
' || say "routes: cannot be read"
}

check_dns() { # tunnel id, host
	cf GET "/zones/$ZONE/dns_records?name=$2" | T=$1 py '
r = whole()
if len(r) != 1: print("DNS: %d records for the hostname" % len(r)); sys.exit(0)
r = r[0]
if r.get("type") != "CNAME" or r.get("content") != os.environ["T"] + ".cfargotunnel.com" or not r.get("proxied"):
    print("DNS: the record is not a proxied CNAME to this tunnel")
' || say "DNS: cannot be read"
}

# ---- taking a hub's Cloudflare objects away ---------------------------

# Order: DNS record (seen gone), routes emptied, tunnel, and only then
# the application. Stops at the first failure, so the application is
# always still in front of whatever is left. Ids leave the record as
# their objects are seen gone. Objects found under the label or the
# hostname but not in the record are taken the same way.
cf_clear() {
	host=$(rec_get host)
	[ -n "$host" ] || die "the record has no hostname"

	tid=$(tunnel_now) || die "the tunnels cannot be read; nothing was touched"
	if [ -n "$tid" ]; then
		n=$(connections "$tid") || die "the tunnel cannot be read; nothing was touched"
		[ "$n" = 0 ] || die "a hub is still on this tunnel ($n connections); nothing was touched"
	fi

	for id in $(dns_ids_for "$host" || say FAIL); do
		[ "$id" != FAIL ] || die "the DNS records cannot be read"
		cf DELETE "/zones/$ZONE/dns_records/$id" | ok || die "the DNS record could not be deleted; nothing else was touched"
	done
	left=$(dns_ids_for "$host") || die "the DNS records cannot be read"
	[ -z "$left" ] || die "the DNS record is still there; nothing else was touched"
	rec_del dns

	if [ -n "$tid" ]; then
		printf '%s' '{"config":{"ingress":[{"service":"http_status:404"}]}}' >"$TMP/empty"
		cf PUT "/accounts/$ACCOUNT/cfd_tunnel/$tid/configurations" "$TMP/empty" | ok ||
			die "the tunnel's routes could not be emptied; the application is left in place"
		cf DELETE "/accounts/$ACCOUNT/cfd_tunnel/$tid" | ok ||
			die "the tunnel could not be deleted; the application is left in place"
		gone=$(tunnel_now) || die "the tunnels cannot be read; the application is left in place"
		[ -z "$gone" ] || die "the tunnel is still there; the application is left in place"
	fi
	rec_del tunnel

	ids=$(app_ids_for "$LABEL" "$host") || die "the applications cannot be read"
	for id in $ids; do
		cf DELETE "/accounts/$ACCOUNT/access/apps/$id" | ok || die "the application could not be deleted"
	done
	ids=$(app_ids_for "$LABEL" "$host") || die "the applications cannot be read"
	[ -z "$ids" ] || die "the application is still there"
	rec_del app
}

# Is anything of this hub in the record or in the account?
cf_leftovers() {
	[ -n "$(rec_get tunnel)$(rec_get app)$(rec_get dns)" ] && return 0
	host=$(rec_get host)
	t=$(tunnel_by_name "$LABEL") || die "the tunnels cannot be read"
	a=$(app_ids_for "$LABEL" "$host") || die "the applications cannot be read"
	d=$(dns_ids_for "$host") || die "the DNS records cannot be read"
	[ -n "$t$a$d" ]
}

# ---- step 1 (the account's part) --------------------------------------

step1_account() {
	cf GET "/user/tokens/verify" | ok || die "the API token is not valid"
	cf GET "/accounts/$ACCOUNT/cfd_tunnel?per_page=1" | ok || die "the token cannot read tunnels"
	cf GET "/accounts/$ACCOUNT/access/apps?per_page=1" | ok || die "the token cannot read Access applications"
	cf GET "/zones/$ZONE/dns_records?per_page=1" | ok || die "the token cannot read the zone's DNS"
	cf GET "/accounts/$ACCOUNT/alerting/v3/policies" |
		py 'if not j.get("success"): sys.exit(2)
sys.exit(0 if alert_on(j) else 1)'
	case $? in
	0) ;;
	1) die "the account has no tunnel health notification that is on" ;;
	*) die "the token cannot read notifications" ;;
	esac
}

# ---- step 2: names, folder, key ---------------------------------------

rand() { # how many, alphabet (for tr)
	# ZD_TEST_RANDOM is for the tests only: it lets them fix the names.
	LC_ALL=C tr -dc "$2" <"${ZD_TEST_RANDOM:-/dev/urandom}" | head -c "$1"
}

step2() {
	LABEL=hub-$(rand 6 '0-9a-f')
	host=$(rand 16 'a-z0-9').$ZONE_NAME
	[ ${#LABEL} = 10 ] && [ "${host%%.*}" != "$host" ] && [ "$(printf '%s' "${host%%.*}" | wc -c | tr -d ' ')" = 16 ] ||
		die "the random source gave too little"
	t=$(tunnel_by_name "$LABEL") || die "the tunnels cannot be read"
	a=$(app_ids_for "$LABEL" "$host") || die "the applications cannot be read"
	d=$(dns_ids_for "$host") || die "the DNS records cannot be read"
	[ -z "$t$a$d" ] || die "the account already has that label or hostname; run it again"
	DIR=$ZD_HOME/hubs/$LABEL
	[ ! -e "$DIR" ] || die "that hub's folder already exists; run it again"
	mkdir -p "$DIR" && chmod 700 "$ZD_HOME/hubs" "$DIR" || die "the hub's folder could not be made"
	: >"$DIR/state"
	: >"$DIR/record"
	rec_set label "$LABEL"
	rec_set host "$host"
	rec_set made "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	# before the key: a stop there must not lose the hub's address
	[ -z "$ADDR" ] || rec_set addr "$ADDR"
	[ -z "$HUB_OS" ] || rec_set os "$HUB_OS"
	mark_step 2
	step2_key
}

# A key with no passphrase is deleted and refused.
key_checked() {
	if ssh-keygen -y -P '' -f "$1" >/dev/null 2>&1; then
		rm -f "$1" "$1.pub"
		die "the key has no passphrase; it was deleted. Run: prepare-hub.sh resume $LABEL"
	fi
}

# A key for this hub alone. ssh-keygen asks the installer for the
# passphrase itself; an empty one is refused.
step2_key() {
	key=$KEYS/$LABEL
	# ZD_TEST_NO_KEY is for the tests only: no key is made.
	[ -n "${ZD_TEST_NO_KEY:-}" ] && return 0
	if [ ! -f "$key" ]; then
		mkdir -p "$KEYS" && chmod 700 "$KEYS"
		say "A key for this hub. Give it a passphrase:"
		ssh-keygen -q -t ed25519 -C "$LABEL" -f "$key" || die "no key was made"
	fi
	# also a key left by a run that was killed before this check
	key_checked "$key"
	rec_set key "$key"
}

# ---- step 3: Cloudflare ------------------------------------------------

step3() {
	host=$(rec_get host)
	if cf_leftovers; then
		say "clearing what an earlier run left in the account"
		cf_clear
	fi

	# The tunnel.
	L=$LABEL python3 -c 'import json, os
print(json.dumps({"name": os.environ["L"], "config_src": "cloudflare"}))' >"$TMP/req"
	tid=$(cf POST "/accounts/$ACCOUNT/cfd_tunnel" "$TMP/req" |
		py 'if not j.get("success"): sys.exit(1)
print(j["result"]["id"])') || step3_fail "the tunnel could not be made"
	rec_set tunnel "$tid"

	# The application and its one policy, before any route or record.
	L=$LABEL H=$host python3 -c 'import json, os
e = os.environ
print(json.dumps({"name": e["L"], "domain": e["H"], "type": "self_hosted",
    "session_duration": "1h", "allowed_idps": [e["IDP"]],
    "auto_redirect_to_identity": True, "app_launcher_visible": False,
    "skip_interstitial": True}))' >"$TMP/req"
	aid=$(cf POST "/accounts/$ACCOUNT/access/apps" "$TMP/req" |
		py 'if not j.get("success"): sys.exit(1)
print(j["result"]["id"])') || step3_fail "the Access application could not be made"
	rec_set app "$aid"
	python3 -c 'import json, os
print(json.dumps({"name": "Installer only", "decision": "allow",
    "session_duration": "1h",
    "include": [{"email": {"email": os.environ["EMAIL"]}}]}))' >"$TMP/req"
	cf POST "/accounts/$ACCOUNT/access/apps/$aid/policies" "$TMP/req" | ok ||
		step3_fail "the application's policy could not be made"

	diff=$(check_app "$aid" "$host")
	[ -z "$diff" ] || {
		say "$diff"
		step3_fail "the application is not as written"
	}

	# Only now the route, then the record.
	H=$host python3 -c 'import json, os
print(json.dumps({"config": {"ingress": [
    {"hostname": os.environ["H"], "service": "ssh://localhost:22"},
    {"service": "http_status:404"}]}}))' >"$TMP/req"
	cf PUT "/accounts/$ACCOUNT/cfd_tunnel/$tid/configurations" "$TMP/req" | ok ||
		step3_fail "the tunnel's route could not be set"
	H=$host T=$tid python3 -c 'import json, os
e = os.environ
print(json.dumps({"type": "CNAME", "name": e["H"],
    "content": e["T"] + ".cfargotunnel.com", "proxied": True}))' >"$TMP/req"
	did=$(cf POST "/zones/$ZONE/dns_records" "$TMP/req" |
		py 'if not j.get("success"): sys.exit(1)
print(j["result"]["id"])') || step3_fail "the DNS record could not be made"
	rec_set dns "$did"

	diff=$(
		check_route "$tid" "$host"
		check_dns "$tid" "$host"
	)
	[ -z "$diff" ] || {
		say "$diff"
		step3_fail "the route or the DNS record is not as written"
	}
	mark_step 3
}

# The undo of step 3: the Cloudflare objects only. The folder, the key
# and the names of step 2 stay, for `resume`.
step3_fail() {
	say "prepare-hub: step 3: $1; taking back what this run made" >&2
	(cf_clear) || die "the undo stopped; run: prepare-hub.sh resume $LABEL (it clears first)"
	die "step 3 failed and was undone; run: prepare-hub.sh resume $LABEL"
}

# ---- reaching the hub --------------------------------------------------

# Every sign-in names its one method, so a check can never pass by
# another route, reads the hub's host key from this hub's own file, and
# takes nothing from the installer's own SSH settings.
sshx() {
	ssh -F /dev/null ${PROXY:+-o} ${PROXY:+"ProxyCommand=$PROXY"} -o ControlPath=none \
		-o UserKnownHostsFile="$KH" -o HostKeyAlias=zd-hub -o StrictHostKeyChecking=yes \
		-o ConnectTimeout="$CT" "$@"
}

# hub IN CMD: run CMD on the hub, IN as its standard input. $AUTH is
# "key", or the file that holds the password to sign in with (it reaches
# ssh through the askpass helper, never as an argument).
hub() {
	_in=$1
	shift
	case $AUTH in
	key)
		sshx -o LogLevel=ERROR -o IdentitiesOnly=yes -o PreferredAuthentications=publickey \
			-o PasswordAuthentication=no -o KbdInteractiveAuthentication=no \
			-i "$(rec_get key)" "$HUB_USER@$ADDR" "$@" <"$_in"
		;;
	*)
		ZD_ASK_FILE=$AUTH SSH_ASKPASS=$TMP/ask SSH_ASKPASS_REQUIRE=force DISPLAY=${DISPLAY:-none} \
			sshx -o LogLevel=ERROR -o PubkeyAuthentication=no -o PreferredAuthentications=password \
			-o KbdInteractiveAuthentication=no -o NumberOfPasswordPrompts=1 \
			"$HUB_USER@$ADDR" "$@" <"$_in"
		;;
	esac
}

# What the hub offers before any sign-in.
probe() {
	sshx -o BatchMode=yes -o PreferredAuthentications=none -o PubkeyAuthentication=no \
		"$HUB_USER@$ADDR" true </dev/null 2>&1
}

# Why a sign-in failed, in words; the hub's own answer is never shown.
why_not() {
	case $(probe) in
	*"Host key verification failed"*) say "the hub's host key is not the one saved for it" ;;
	*"Permission denied"*) say "the hub refused the sign-in" ;;
	*) say "the hub did not answer" ;;
	esac
}

ask_helper() {
	printf '#!/bin/sh\ncat "$ZD_ASK_FILE"\n' >"$TMP/ask"
	chmod 700 "$TMP/ask"
}

# ask_secret PROMPT FILE: typed without echo, into a private file
ask_secret() {
	printf '%s' "$1" >&2
	ECHO_OFF=1
	stty -echo 2>/dev/null
	IFS= read -r _s || _s=
	stty echo 2>/dev/null
	ECHO_OFF=
	say >&2
	printf '%s\n' "$_s" >"$2"
	_s=
	[ -s "$2" ] && [ "$(wc -c <"$2" | tr -d ' ')" -gt 1 ]
}

need_stock() {
	[ -s "$TMP/stock" ] && return 0
	ask_secret "The hub's stock password: " "$TMP/stock" || die "no password was typed"
}

pw_part() { sed -n "s/^$1=//p" "$DIR/passwords" | head -1; }

# The passphrase is asked for once a run: the key goes into an agent of
# this run's own, which ends with it.
agent_up() {
	[ -z "$AGENT" ] || return 0
	# never an agent this run did not start
	unset SSH_AGENT_PID SSH_AUTH_SOCK
	eval "$(ssh-agent -s)" >/dev/null 2>&1
	[ -n "${SSH_AGENT_PID:-}" ] || die "no ssh-agent"
	AGENT=1
	say "The passphrase of this hub's key:"
	ssh-add -q -t 3600 "$(rec_get key)" || die "the key was not unlocked"
}

# The key, then the saved password, then the stock one.
sign_in() {
	if done_step 4 && [ -f "$(rec_get key)" ]; then
		agent_up
		AUTH=key
		hub /dev/null true 2>/dev/null && return 0
	fi
	if [ -f "$DIR/passwords" ]; then
		pw_part hub_password >"$TMP/pw.hub"
		AUTH=$TMP/pw.hub
		hub /dev/null true 2>/dev/null && return 0
	fi
	need_stock
	AUTH=$TMP/stock
	hub /dev/null true 2>/dev/null ||
		die "no sign-in with the key, the saved password or that password: $(why_not)"
}

# Signing in is not sudo: the saved password first, then the one typed.
sudo_find() {
	[ -z "$SUDOPW" ] || return 0
	if [ -f "$DIR/passwords" ]; then
		pw_part hub_password >"$TMP/pw.hub"
		if hub "$TMP/pw.hub" "sudo -S -k -p '' true" 2>/dev/null; then
			SUDOPW=$TMP/pw.hub
			return 0
		fi
	fi
	if done_step 5 || [ -n "$CHECKING" ]; then
		[ -s "$TMP/typed" ] || ask_secret "The hub user's password (for sudo): " "$TMP/typed" ||
			die "no password was typed"
		SUDOPW=$TMP/typed
	else
		need_stock
		SUDOPW=$TMP/stock
	fi
	hub "$SUDOPW" "sudo -S -k -p '' true" 2>/dev/null || {
		SUDOPW=
		die "the hub does not take that password for sudo"
	}
}

# push [FILE...]: a private folder on the hub ($RD) holding bench.sh and
# the named files. The call that follows, as root, deletes it.
push() {
	RD=$(hub /dev/null 'umask 077; mktemp -d "${TMPDIR:-/tmp}/zd.XXXXXX"' 2>/dev/null) || return 1
	case $RD in
	/*/zd.??????) ;;
	*) return 1 ;;
	esac
	RD_LIVE=1
	_st=$TMP/stage
	rm -rf "${TMP:?}/stage"
	mkdir "$_st" || return 1
	cp "$SEED/bench.sh" "$_st/" || return 1
	for _f in "$@"; do
		cp "$_f" "$_st/" || return 1
	done
	(cd "$_st" && COPYFILE_DISABLE=1 tar --format ustar -cf - .) |
		hub /dev/stdin "tar -xf - -C $RD" 2>/dev/null || {
		unpush
		return 1
	}
	rm -rf "${TMP:?}/stage"
}

# The folder is deleted by the call that runs in it. When that call
# never ran (sudo refused, the connection lost) it is taken away here.
unpush() {
	rm -rf "${TMP:?}/stage"
	RD_LIVE=
	case $RD in
	/*/zd.??????) hub /dev/null "rm -rf $RD" 2>/dev/null ;;
	esac
	return 0
}

# root VERB [ARG]: one bench.sh call as root, its answer in $OUT; sudo's
# password on standard input. Called bare, never inside $( ): it clears
# the mark that the folder is still on the hub.
root() {
	if OUT=$(hub "$SUDOPW" "sudo -S -k -p '' sh $RD/bench.sh $1 $RD ${2:-}"); then
		RD_LIVE=
		return 0
	fi
	unpush
	return 1
}

val() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }

scan_host() {
	ssh-keyscan -T 10 -t ed25519 "$ADDR" 2>/dev/null |
		awk '$2 == "ssh-ed25519" { print "zd-hub", $2, $3; exit }' >"$TMP/kh"
	[ -s "$TMP/kh" ] || die "no hub answers at that address"
}

load_program() {
	PROGRAM=$(setting PROGRAM)
	PROGRAM_SHA256=$(setting PROGRAM_SHA256)
	PROGRAM_CPU=$(setting PROGRAM_CPU)
	for v in "$PROGRAM" "$PROGRAM_SHA256" "$PROGRAM_CPU"; do
		[ -n "$v" ] || die "for a hub the settings file needs PROGRAM, PROGRAM_SHA256 and PROGRAM_CPU"
	done
	[ -f "$PROGRAM" ] || die "no tunnel program at the path in PROGRAM"
	if command -v sha256sum >/dev/null 2>&1; then
		_sum=$(sha256sum <"$PROGRAM" | cut -d' ' -f1)
	else
		_sum=$(shasum -a 256 <"$PROGRAM" | cut -d' ' -f1)
	fi
	[ "$_sum" = "$PROGRAM_SHA256" ] || die "the tunnel program is not the one PROGRAM_SHA256 names"
	for f in bench.sh baseline.sh build.sh repair.sh cutoff.sh zigdash-tunnel.openrc; do
		[ -f "$SEED/$f" ] || die "$f is missing from the seed scripts"
	done
	command -v cloudflared >/dev/null 2>&1 || die "this computer has no cloudflared (the checks sign in through the tunnel)"
}

# ---- step 1 (the hub's part): before anything is changed -------------

step1_hub() {
	case $ADDR in
	*[!A-Za-z0-9.:-]* | -* | '') die "that does not look like a hub's address" ;;
	esac
	scan_host
	KH=$TMP/kh
	need_stock
	AUTH=$TMP/stock
	OUT=$(hub "$SEED/bench.sh" 'sh -s facts' 2>/dev/null) || die "the hub does not take the stock sign-in"
	HUB_OS=$(val os)
	case " $OS_OK " in
	*" $HUB_OS "*) ;;
	*) die "the hub's OS version is not one these scripts were proven on ($OS_OK)" ;;
	esac
	[ "$(val cpu)" = "$PROGRAM_CPU" ] || die "the tunnel program is not built for this hub's CPU"
	[ "$(val prepared)" = no ] || die "this hub is already prepared (/opt/zigdash-tunnel is there)"
	_c=$(val clock)
	case $_c in
	'' | *[!0-9]*) die "the hub's clock cannot be read" ;;
	esac
	_d=$(($(date +%s) - _c))
	[ "${_d#-}" -le 120 ] || die "the hub's clock is more than two minutes off; set it first"
}

# ---- step 2's SSH part: the host key and the settings block ----------

step2_ssh() {
	KH=$DIR/known_hosts
	if [ ! -s "$KH" ]; then
		[ -s "$TMP/kh" ] || scan_host
		cp "$TMP/kh" "$KH" || die "the hub's host key could not be saved"
	fi
	grep -qxF "# zigdash $LABEL begin" "$SSH_CONFIG" 2>/dev/null && return 0
	mkdir -p "$(dirname "$SSH_CONFIG")" || die "no folder for the SSH settings"
	{
		# a file whose last line has no end would swallow the first line
		if [ -s "$SSH_CONFIG" ] && [ -n "$(tail -c 1 "$SSH_CONFIG")" ]; then
			say ""
		fi
		printf '# zigdash %s begin\n' "$LABEL"
		printf 'Host %s\n' "$LABEL"
		printf '  HostName %s\n' "$(rec_get host)"
		printf '  User %s\n' "$HUB_USER"
		printf '  IdentityFile %s\n' "$KEYS/$LABEL"
		printf '  IdentitiesOnly yes\n'
		printf '  UserKnownHostsFile %s\n' "$KH"
		printf '  HostKeyAlias zd-hub\n'
		printf '  ProxyCommand cloudflared access ssh --hostname %%h\n'
		printf '# zigdash %s end\n' "$LABEL"
	} >>"$SSH_CONFIG" || die "the SSH settings could not be written"
	chmod 600 "$SSH_CONFIG"
}

ssh_forget() {
	rm -f "$DIR/known_hosts"
	grep -qxF "# zigdash $LABEL begin" "$SSH_CONFIG" 2>/dev/null || return 0
	grep -qxF "# zigdash $LABEL end" "$SSH_CONFIG" || return 0
	awk -v b="# zigdash $LABEL begin" -v e="# zigdash $LABEL end" '
		$0 == b { skip = 1 }
		!skip { print }
		$0 == e { skip = 0 }' "$SSH_CONFIG" >"$TMP/sshconfig" || return 1
	# Onto the file a link points at, in one rename: the link stays a
	# link and the settings are never half written.
	_t=$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$SSH_CONFIG") || return 1
	cp "$TMP/sshconfig" "$_t.zigdash.$$" && chmod 600 "$_t.zigdash.$$" && mv -f "$_t.zigdash.$$" "$_t"
}

# ---- step 4: onto the hub ---------------------------------------------

step4() {
	tid=$(rec_get tunnel)
	cf GET "/accounts/$ACCOUNT/cfd_tunnel/$tid/token" |
		py 'r = j.get("result")
if not j.get("success") or not isinstance(r, str) or not r: sys.exit(1)
sys.stdout.write(r + "\n")' >"$TMP/token" || die "step 4: the tunnel's token could not be fetched"
	cp "$PROGRAM" "$TMP/cloudflared" && cp "$(rec_get key).pub" "$TMP/authorized_keys" ||
		die "step 4: the program or the public key cannot be read"
	sudo_find
	push "$TMP/token" "$TMP/cloudflared" "$TMP/authorized_keys" "$SEED/repair.sh" ||
		die "step 4: the files could not be sent to the hub"
	rm -f "$TMP/token"
	root place "$PROGRAM_SHA256" || die "step 4: the hub refused; see the line above"
	case $OUT in
	*placed*) ;;
	*) die "step 4: the hub did not say the files are in place" ;;
	esac
}

# ---- step 5: passwords ------------------------------------------------

# Always the system's random source: the tests' seam for the names
# never reaches a password.
rand_pw() { LC_ALL=C tr -dc "$PWCHARS" </dev/urandom | head -c 20; }

new_passwords() {
	{
		say "hub_user=$HUB_USER"
		say "hub_password=$(rand_pw)"
		say "root_password=$(rand_pw)"
		say "broker_user=zigdash"
		say "broker_password=$(rand_pw)"
	} >"$DIR/passwords.new"
	for k in hub_password root_password broker_password; do
		[ "$(sed -n "s/^$k=//p" "$DIR/passwords.new" | tr -d '\n' | wc -c | tr -d ' ')" = 20 ] || {
			rm -f "$DIR/passwords.new"
			die "the random source gave too little"
		}
	done
	chmod 600 "$DIR/passwords.new"
	mv "$DIR/passwords.new" "$DIR/passwords"
}

pw_both() {
	{
		pw_part hub_password
		pw_part root_password
	} >"$TMP/pw"
}

step5_set() {
	pw_both
	push "$TMP/pw" || die "step 5: the hub cannot be reached; nothing was changed"
	root setpw || die "step 5: the passwords were not set; see the line above"
	[ "$OUT" = set ] || die "step 5: the passwords were not set"
}

# The way back is tried before it is relied on: once for each OS
# version, on a --step run. The passwords are set and NOT confirmed; the
# hub must put the old ones back by itself. $ZD_HOME/drills keeps the
# versions it passed on; without a line there, step 5 goes no further.
drilled() { grep -q "^$(rec_get os) passed " "$ZD_HOME/drills" 2>/dev/null; }

drill_failed() {
	rec_set drill failed
	die "step 5: THE DRILL FAILED: the hub did not put the old passwords back.
  This hub now has the passwords of $DIR/passwords, live and not confirmed.
  The way back does not work on this hub's OS: prepare no hub with this script until it is understood.
  To give this hub up: factory-reset it (that gives the stock passwords), delete /mnt/misc/factory/authorized_keys, then: prepare-hub.sh remove $LABEL"
}

# Does the hub take the NEW password (sign-in and sudo)? Then it did
# not put the old ones back.
new_pw_live() {
	pw_part hub_password >"$TMP/pw.hub"
	_a=$AUTH
	case $AUTH in key) ;; *) AUTH=$TMP/pw.hub ;; esac
	hub "$TMP/pw.hub" "sudo -S -k -p '' true" 2>/dev/null
	_r=$?
	AUTH=$_a
	return "$_r"
}

step5_drill() {
	say "step 5, the drill: the passwords are set and not confirmed."
	say "The hub must put the old ones back by itself; waiting a little over two minutes."
	rec_set drill "started $(date +%s)"
	step5_set
	sleep "${ZD_DRILL_WAIT:-135}"
	_unread="step 5: the drill's result could not be read (the hub did not answer). Nothing is decided; run: prepare-hub.sh resume --step $LABEL"
	# read: 0 the old passwords are back, 1 they are not
	drill_read() {
		pw_both
		if push "$TMP/pw" && root pwcheck 2>/dev/null; then
			[ "$(val user)$(val root)" = differdiffer ]
			return
		fi
		# sudo refused with the old password is the failure itself
		new_pw_live || die "$_unread"
		return 1
	}
	if ! drill_read; then
		# no verdict before the hub's time is well over
		_left=$((${ZD_DRILL_OVER:-200} - ($(date +%s) - $(rec_get drill | sed -n 's/^started //p'))))
		[ "$_left" -le 0 ] || sleep "$_left"
		drill_read || drill_failed
	fi
	rec_set drill "passed $(date -u +%Y-%m-%dT%H:%M:%SZ)"
	say "$(rec_get os) passed $(date -u +%Y-%m-%d) $LABEL" >>"$ZD_HOME/drills"
	say "the drill passed: the old passwords came back."
}

step5() {
	# Saved before anything is set, and never written over.
	[ -f "$DIR/passwords" ] || new_passwords
	pw_part hub_password >"$TMP/pw.hub"
	sudo_find
	pw_both
	push "$TMP/pw" || die "step 5: the hub cannot be reached"
	root pwcheck 2>/dev/null || die "step 5: the hub's passwords cannot be compared"
	_m=$(val user)$(val root)
	[ -n "$(rec_get os)" ] || die "step 5: this hub's record has no OS version; it was made by an older script. Start it again: remove, then new"
	# a failed drill stops this hub whatever passed elsewhere since
	[ "$(rec_get drill)" != failed ] || drill_failed
	if ! drilled; then
		[ -n "$STEP" ] || die "step 5: the way back from a wrong password has not been tried on this OS version. Run this hub with --step: prepare-hub.sh resume --step $LABEL"
		# in place already, with no drill passed: an earlier drill's
		# passwords, which the hub did not take back
		if [ "$_m" = matchmatch ]; then
			# a drill that was stopped during its wait is still running
			# on the hub: nothing is decided until its time is up
			_t0=$(rec_get drill | sed -n 's/^started //p')
			case $_t0 in
			'' | *[!0-9]*) drill_failed ;;
			esac
			_left=$((${ZD_DRILL_OVER:-200} - ($(date +%s) - _t0)))
			[ "$_left" -le 0 ] ||
				die "step 5: a drill is still running on the hub; nothing is decided. In $_left seconds: prepare-hub.sh resume --step $LABEL"
			drill_failed
		fi
		step5_drill
		_m=differdiffer
	fi
	[ "$_m" = matchmatch ] || step5_set
	# A new sign-in and sudo, both with the new password: only that keeps
	# them. Also when they were already in place: an earlier run may have
	# stopped before this, and the hub would still put the old ones back.
	_late="the hub puts the old passwords back within two minutes; then: prepare-hub.sh resume $LABEL"
	_was=$AUTH
	AUTH=$TMP/pw.hub
	SUDOPW=$TMP/pw.hub
	pw_both
	push "$TMP/pw" || die "step 5: no sign-in with the new password; $_late"
	root confirm 2>/dev/null || die "step 5: sudo or the new passwords did not hold; $_late"
	[ "$(val user)$(val root)" = matchmatch ] || die "step 5: the new passwords did not hold; $_late"
	rm -f "$TMP/pw"
	# The stock password is gone.
	if [ -s "$TMP/stock" ] && ! cmp -s "$TMP/stock" "$TMP/pw.hub"; then
		AUTH=$TMP/stock
		if hub /dev/null true 2>/dev/null; then
			die "step 5: the hub still takes the stock password"
		fi
	fi
	case $_was in
	key) AUTH=key ;;
	*) AUTH=$TMP/pw.hub ;;
	esac
}

# ---- step 6: the pause, then the broker and the devices ---------------

step6() {
	say ""
	say "On the hub's page: give the broker the login in the passwords file"
	say "($DIR/passwords) and save; restart Zigbee2MQTT."
	say "Pair the relay (and the sensor), set its inching, press the bench button."
	printf '%s' "Enter when it answers. "
	read -r _ || die "stopped at the pause; go on with: prepare-hub.sh resume $LABEL"
	printf '%s %s\n%s %s\n' -u "$(pw_part broker_user)" -P "$(pw_part broker_password)" >"$TMP/mq"
	sudo_find
	push "$TMP/mq" || die "step 6: the hub cannot be reached"
	rm -f "$TMP/mq"
	root broker || die "step 6: the broker could not be asked"
	[ "$(val anon)" = refused ] || die "step 6: the broker still takes a connection without a login"
	[ "$(val z2m)" = online ] || die "step 6: Zigbee2MQTT is not online with the login in the passwords file"
	_n=$(val devices)
	case $_n in
	'' | *[!0-9]* | 0) die "step 6: no device is paired" ;;
	esac
	rec_set devices "$_n"
}

# ---- step 7: the baseline and the reset package -----------------------

step7() {
	sudo_find
	push "$SEED/baseline.sh" "$SEED/build.sh" "$SEED/repair.sh" "$SEED/cutoff.sh" \
		"$SEED/zigdash-tunnel.openrc" || die "step 7: the hub cannot be reached"
	# From here a reset may put this hub's passwords back: remove asks.
	mark_step 7a
	root seed "$PROGRAM_SHA256" || die "step 7: baseline.sh or build.sh refused; see the line above"
	line() { printf '%s\n' "$OUT" | sed -n "s/^$1  *//p" | head -1; }
	_ps=$(line 'p:sha256')
	[ -n "$_ps" ] && [ -n "$(line 'b:sha256')" ] || die "step 7: the scripts did not print their lines"
	rec_set baseline_stamp "$(line 'b:stamp')"
	rec_set baseline_sha256 "$(line 'b:sha256')"
	rec_set package "$(line 'p:package')"
	rec_set package_sha256 "$_ps"
	rec_set built "$(line 'p:built')"
}

# ---- step 8: the key proved, then repair.sh ---------------------------

step8() {
	agent_up
	AUTH=key
	# Proved first: repair.sh turns password sign-in off.
	hub /dev/null true 2>/dev/null ||
		die "step 8: no sign-in with this hub's key ($(why_not)); repair.sh was NOT run"
	sudo_find
	push || die "step 8: the hub cannot be reached"
	root repair || die "step 8: repair.sh could not be run"
	case $OUT in
	*FAILED*)
		printf '%s\n' "$OUT" | grep FAILED >&2
		die "step 8: repair.sh reported a failed block"
		;;
	esac
	case $OUT in
	*"sshd: ok"*) ;;
	*) die "step 8: repair.sh did not report its blocks" ;;
	esac
}

# ---- the checks --------------------------------------------------------

unsigned() { # hostname -> "status redirect"
	printf 'url = "https://%s/"\n' "$1" >"$TMP/url2"
	curl -sS -m 20 -o /dev/null -w '%{http_code} %{redirect_url}' -K "$TMP/url2" 2>/dev/null
}

# One line per check; never a password, token or hostname. Signs in
# through the tunnel. Ends with 1 when any check failed.
do_checks() {
	host=$(rec_get host)
	tid=$(rec_get tunnel)
	aid=$(rec_get app)
	[ -n "$host" ] && [ -n "$tid" ] && [ -n "$aid" ] || die "the record has no hostname, tunnel or application"
	bad=0
	c() { # name, got, wanted
		if [ "$2" = "$3" ]; then
			say "ok    $1"
		else
			say "FAIL  $1"
			bad=1
		fi
	}

	case $(unsigned "$host") in
	"302 https://"*".cloudflareaccess.com/"*) c "an unsigned request is sent to the Access sign-in" y y ;;
	*) c "an unsigned request is sent to the Access sign-in" n y ;;
	esac

	diff=$(
		check_app "$aid" "$host"
		check_route "$tid" "$host"
		check_dns "$tid" "$host"
	)
	c "the application, the routes and the DNS record are as written" "$diff" ""
	[ -z "$diff" ] || printf '%s\n' "$diff" | sed 's/^/        /'

	c "the tunnel shows exactly one connector" "$(connectors "$tid" || say unreadable)" 1

	KH=$DIR/known_hosts
	ADDR=$host
	PROXY="cloudflared access ssh --hostname $host"
	# The first connection through the tunnel may wait for the Access
	# sign-in in the browser; it gets the time for that.
	agent_up
	AUTH=key
	say "      (signing in through the tunnel; a browser page may open for the Access sign-in)"
	CT=180
	if hub /dev/null true 2>/dev/null; then _tun=y; else _tun=n; fi
	CT=20
	case $(probe) in
	*"Permission denied (publickey)."*) c "the hub offers the key only" y y ;;
	*) c "the hub offers the key only" n y ;;
	esac

	if [ "$_tun" = y ]; then
		c "a sign-in through the tunnel with the hub's key" y y
		sudo_find
		if push && root checks; then
			c "the broker refuses a connection without a login" "$(val anon)" refused
			c "the library line is in Zigbee2MQTT's service settings" "$(val libline)" yes
			c "Zigbee2MQTT is running" "$(val z2m)" running
			c "its log says the network matches the config" "$(val log)" matches
			_n=$(rec_get devices)
			if [ -n "$_n" ]; then
				c "the device count is the bench's ($_n)" "$(val devices)" "$_n"
			else
				case $(val devices) in
				'' | 0) c "at least one device is paired" n y ;;
				*) c "at least one device is paired" y y ;;
				esac
			fi
			c "cutoff.sh is on the hub" "$(val cutoff)" yes
			c "the reset button's service is stopped and out of the boot" "$(val button)" off
			_p=$(rec_get package_sha256)
			if [ -n "$_p" ]; then
				c "the reset package is the one build.sh printed" "$(val package)" "$_p"
			else
				case $(val package) in
				none | many | '') c "one reset package is in place" n y ;;
				*) c "one reset package is in place" y y ;;
				esac
			fi
			c "the baseline lists its files" "$(val baseline)" yes
			c "the passwd rule is the repaired one" "$(val passwdrule)" repaired
			c "SSH is key-only in the hub's settings" "$(val keyonly)" yes
		else
			c "the hub's own checks could be read" n y
		fi
		# While the passwords file is still here: it is the hub's.
		if [ -f "$DIR/passwords" ]; then
			pw_both
			if push "$TMP/pw" && root pwcheck 2>/dev/null; then
				c "the hub's passwords are the ones in the passwords file" "$(val user)$(val root)" matchmatch
			else
				c "the hub's passwords are the ones in the passwords file" n y
			fi
			rm -f "$TMP/pw"
		fi
	else
		c "a sign-in through the tunnel with the hub's key" n y
		say "        by hand, to see why: ssh $LABEL"
	fi
	if [ -f "$DIR/passwords" ]; then
		say "note: the passwords file and the sheet are still in this hub's folder."
		say "      When they are in the password manager: prepare-hub.sh done $LABEL"
	fi
	[ "$bad" = 0 ]
}

# ---- step 9: the checks, the record, the sheet ------------------------

write_sheet() {
	if [ ! -f "$ZD_HOME/handover-sheet.md" ]; then
		say "note: no handover-sheet.md in $ZD_HOME; no sheet was written."
		return 0
	fi
	T=$ZD_HOME/handover-sheet.md P=$DIR/passwords O=$DIR/handover-sheet.md python3 -c 'import os, datetime
e = os.environ
pw = dict(l.rstrip("\n").split("=", 1) for l in open(e["P"]) if "=" in l)
t = open(e["T"]).read()
t = t.replace("[written by hand]", pw["hub_password"], 1)
t = t.replace("Installed on: [date]", "Installed on: " + datetime.date.today().isoformat(), 1)
fd = os.open(e["O"], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, t.encode())
os.close(fd)' || die "step 9: the sheet could not be written"
}

step9() {
	tid=$(rec_get tunnel)
	# repair.sh has just started the tunnel's service.
	_i=0
	while [ "$_i" -lt "${ZD_CONNECT_WAIT:-12}" ]; do
		[ "$(connectors "$tid" 2>/dev/null)" = 1 ] && break
		sleep 5
		_i=$((_i + 1))
	done
	do_checks || die "step 9: a check failed. When it is put right: prepare-hub.sh resume $LABEL"
	rec_set checked "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	rec_set at_the_house_1 "when Remote control is on: homes install <the Home's id> on the verifier"
	rec_set at_the_house_2 "when the gate works there: baseline.sh again on the hub"
	write_sheet
}

# ---- new / resume ------------------------------------------------------

pause_step() {
	[ -n "$STEP" ] || return 0
	printf '%s' "step $1 is done. Enter to go on. "
	read -r _ || die "stopped after step $1; go on with: prepare-hub.sh resume $LABEL"
}

run_steps() {
	done_step 2 || die "this hub's folder has no finished step 2"
	[ -n "$(rec_get key)" ] || step2_key
	ADDR=$(rec_get addr)
	[ -z "$ADDR" ] || step2_ssh
	if ! done_step 3; then
		step3
		pause_step 3
	fi
	if [ -z "$ADDR" ]; then
		say "$LABEL: steps 2 and 3 done (names, key, Cloudflare)."
		say "No hub address was given, so no hub was touched."
		return 0
	fi
	KH=$DIR/known_hosts
	[ -n "$AUTH" ] || sign_in
	for n in 4 5 6 7 8 9; do
		done_step "$n" && continue
		"step$n" || die "step $n did not finish"
		mark_step "$n"
		say "$LABEL: step $n done"
		pause_step "$n"
	done
	say "$LABEL: prepared."
	say "Print the sheet and put the passwords into the password manager, then:"
	say "    prepare-hub.sh done $LABEL"
	say "Still by hand on the bench: the reset button's line, one restore drill,"
	say "the day left running."
}

cmd_new() {
	ADDR=${1:-}
	load_settings
	load_token
	ask_helper
	step1_account
	if [ -n "$ADDR" ]; then
		load_program
		step1_hub
	fi
	step2
	say "label: $LABEL"
	pause_step 2
	run_steps
}

cmd_resume() {
	hub_dir "${1:-}"
	[ -f "$DIR/record" ] || die "no folder for $LABEL"
	[ -z "$(rec_get removed)" ] || die "$LABEL was removed; a new hub starts with: prepare-hub.sh new"
	load_settings
	load_token
	ask_helper
	step1_account
	[ -z "$(rec_get addr)" ] || load_program
	run_steps
}

# ---- check / done ------------------------------------------------------

cmd_check() {
	hub_dir "${1:-}"
	[ -f "$DIR/record" ] || die "no folder for $LABEL"
	[ -s "$DIR/known_hosts" ] || die "$LABEL has no saved host key; it was not prepared with a hub"
	load_settings
	load_token
	ask_helper
	command -v cloudflared >/dev/null 2>&1 || die "this computer has no cloudflared"
	CHECKING=1
	say "$LABEL:"
	do_checks
}

cmd_done() {
	hub_dir "${1:-}"
	[ -f "$DIR/record" ] || die "no folder for $LABEL"
	[ -f "$DIR/passwords" ] || die "$LABEL has no passwords file; nothing to delete"
	done_step 9 || die "$LABEL is not finished; its passwords are still needed"
	ask_secret "The hub user's password, typed from the password manager: " "$TMP/typed" ||
		die "no password was typed; nothing was deleted"
	pw_part hub_password >"$TMP/have"
	cmp -s "$TMP/typed" "$TMP/have" || die "that is not the password in the file; nothing was deleted"
	rm -f "$DIR/passwords" "$DIR/handover-sheet.md"
	mark_step 10
	rec_set finished "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	say "$LABEL: the passwords file and the sheet are deleted."
}

# ---- remove ------------------------------------------------------------

cmd_remove() {
	hub_dir "${1:-}"
	[ -f "$DIR/record" ] || die "no folder for $LABEL"
	load_settings
	load_token
	tid=$(tunnel_now) || die "the tunnels cannot be read"
	if [ -n "$tid" ]; then
		n=$(connections "$tid") || die "the tunnel cannot be read"
		if [ "$n" != 0 ]; then
			say "$LABEL is still on its tunnel ($n connections). Nothing was changed."
			say "Run cutoff.sh on the hub first; the tunnel is the way to it."
			say "If the hub was stolen: rotate the tunnel's token with disconnect, then remove."
			exit 1
		fi
	fi
	if done_step 7 || done_step 7a; then
		printf '%s' "Was cutoff.sh run on this hub, or is the hub never coming back (stolen, dead)? [yes/no] "
		read -r ans || ans=
		[ "$ans" = yes ] || die "nothing was changed"
	fi
	cf_clear
	key=$(rec_get key)
	if [ -n "$key" ]; then
		rm -f "$key" "$key.pub"
	fi
	rm -f "$DIR/passwords" "$DIR/handover-sheet.md"
	ssh_forget || say "note: this hub's block in the SSH settings could not be taken out"
	rec_set removed "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	if done_step 4 && ! done_step 7a; then
		say "note: steps on this hub were done. Before it is used again: factory-reset it"
		say "      and delete /mnt/misc/factory/authorized_keys."
	fi
	say "$LABEL: nothing of it is left in the Cloudflare account."
}

# ---- audit -------------------------------------------------------------

# Reads the account only. For every tunnel named hub-xxxxxx: one
# application on its hostname, one policy, the two routes, the one DNS
# record. Names whatever it cannot match to a clean hub.
cmd_audit() {
	load_settings
	load_token
	cf GET "/accounts/$ACCOUNT/cfd_tunnel?is_deleted=false&per_page=1000" >"$TMP/tunnels"
	apps_json >"$TMP/apps"
	cf GET "/zones/$ZONE/dns_records?per_page=5000" >"$TMP/dns"
	cf GET "/accounts/$ACCOUNT/alerting/v3/policies" >"$TMP/alerts"
	for f in tunnels apps dns; do
		py 'whole()' <"$TMP/$f" || die "the account's $f cannot be read whole"
	done
	ok <"$TMP/alerts" || die "the account's notifications cannot be read"

	# hubs: "label id connections"
	py 'import re
for t in j["result"]:
    if re.fullmatch(r"hub-[0-9a-f]{6}", t.get("name") or ""):
        print(t["name"], t["id"], len(t.get("connections") or []))' <"$TMP/tunnels" >"$TMP/hubs" ||
		die "the hubs could not be listed"

	bad=0
	hubs=0
	: >"$TMP/seen_apps"
	: >"$TMP/seen_dns"
	while read -r label tid conns; do
		hubs=$((hubs + 1))
		host=$(cf GET "/accounts/$ACCOUNT/cfd_tunnel/$tid/configurations" |
			py 'if not j.get("success"): sys.exit(1)
i = ((j.get("result") or {}).get("config") or {}).get("ingress") or []
print(next((r.get("hostname") for r in i if r.get("hostname")), ""))') || host=
		diff=
		if [ -z "$host" ]; then
			diff="routes: no hostname"
		else
			ids=$(L=$label H=$host py 'for a in j["result"]:
    if a.get("name") == os.environ["L"] or a.get("domain") == os.environ["H"] or os.environ["H"] in (a.get("self_hosted_domains") or []):
        print(a["id"])' <"$TMP/apps")
			n=$(printf '%s\n' "$ids" | grep -c .)
			if [ "$n" != 1 ]; then
				diff="application: $n for this hub"
			else
				diff=$(check_app "$ids" "$host")
			fi
			printf '%s\n' "$ids" >>"$TMP/seen_apps"
			d=$(
				check_route "$tid" "$host"
				check_dns "$tid" "$host"
			)
			[ -z "$d" ] || diff="$diff${diff:+
}$d"
			H=$host py 'for r in j["result"]:
    if r.get("name") == os.environ["H"]: print(r["id"])' <"$TMP/dns" >>"$TMP/seen_dns"
		fi
		if [ -z "$diff" ]; then
			say "$label: clean, $conns connections"
		else
			bad=$((bad + 1))
			say "$label: NOT CLEAN, $conns connections"
			printf '%s\n' "$diff" | sed 's/^/    /'
		fi
	done <"$TMP/hubs"

	# What matched no clean hub.
	other=$(SEEN=$TMP/seen_apps py 'seen = set(open(os.environ["SEEN"]).read().split())
own = set(x for x in os.environ.get("OWN_APPS", "").split(",") if x)
for a in j["result"]:
    if a["id"] not in seen and a.get("name") not in own:
        print("    application not matched: %s" % a.get("name"))' <"$TMP/apps") || die "the applications could not be compared"
	other2=$(py 'import re
own = set(x for x in os.environ.get("OWN_TUNNELS", "").split(",") if x)
for t in j["result"]:
    n = t.get("name") or ""
    if not re.fullmatch(r"hub-[0-9a-f]{6}", n) and n not in own:
        print("    tunnel not matched: %s" % n)' <"$TMP/tunnels") || die "the tunnels could not be compared"
	other3=$(SEEN=$TMP/seen_dns HUBS=$TMP/hubs OWNT=$TMP/tunnels py 'seen = set(open(os.environ["SEEN"]).read().split())
own = set(x for x in os.environ.get("OWN_TUNNELS", "").split(",") if x)
tun = {t["id"]: t.get("name") for t in json.load(open(os.environ["OWNT"]))["result"]}
owndns = set(x for x in os.environ.get("OWN_DNS", "").split(",") if x)
for r in j["result"]:
    c = r.get("content") or ""
    if not c.endswith(".cfargotunnel.com") or r["id"] in seen: continue
    t = tun.get(c.split(".")[0])
    if t in own or r.get("name") in owndns: continue
    print("    DNS record not matched: id %s -> %s" % (r["id"], t or "a tunnel this account does not have"))' <"$TMP/dns") || die "the DNS records could not be compared"
	alert=$(py 'print("on" if alert_on(j) else "MISSING")' <"$TMP/alerts") || die "the notifications could not be worked out"

	say "hubs: $hubs, not clean: $bad"
	say "tunnel health notification: $alert"
	if [ -n "$other$other2$other3" ]; then
		say "not matched to a clean hub or to the settings file's own names:"
		[ -z "$other2" ] || say "$other2"
		[ -z "$other" ] || say "$other"
		[ -z "$other3" ] || say "$other3"
	fi
	[ "$bad" = 0 ] && [ "$alert" = on ] && [ -z "$other$other2$other3" ]
}

# ---- main --------------------------------------------------------------

usage() {
	say "usage: prepare-hub.sh new [--step] [<hub address>] | resume [--step] <label> |" >&2
	say "       check <label> | done <label> | audit | remove <label>" >&2
	exit 2
}

cmd=${1:-}
[ $# -gt 0 ] && shift
if [ "${1:-}" = --step ]; then
	case $cmd in
	new | resume) STEP=1 ;;
	*) usage ;;
	esac
	shift
fi
[ $# -le 1 ] || usage
case $cmd in
new) cmd_new "${1:-}" ;;
resume) cmd_resume "${1:-}" ;;
check) cmd_check "${1:-}" ;;
done) cmd_done "${1:-}" ;;
remove) cmd_remove "${1:-}" ;;
audit)
	[ $# = 0 ] || usage
	cmd_audit
	;;
*) usage ;;
esac
