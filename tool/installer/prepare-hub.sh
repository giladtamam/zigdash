#!/bin/sh
# prepare-hub.sh: the installer's bench steps for one hub, from the
# installer's computer.
#
# This file holds the Cloudflare side: the names, the tunnel, the Access
# application, the route and the DNS record of one hub, the read-back,
# `audit` and `remove`. The steps on the hub itself (4 to 10) are not in
# it yet: `new` stops after step 3 and says so.
#
#   prepare-hub.sh new            names, key, Cloudflare (steps 2 and 3)
#   prepare-hub.sh resume <label> go on after a stop
#   prepare-hub.sh audit          read every hub's Cloudflare objects; touches no hub
#   prepare-hub.sh remove <label> take a hub's Cloudflare objects away
#
# Nothing about a customer is in this file. It reads:
#   $ZD_HOME/settings   ACCOUNT= ZONE= ZONE_NAME= EMAIL= IDP= and, optional,
#                       OWN_TUNNELS= OWN_APPS= OWN_DNS= (names, comma separated)
#   the API token       from the Keychain (item "zigdash-hubs-cf"), or from
#                       the 600 file named in ZD_TOKEN_FILE
# and writes one folder per hub, $ZD_HOME/hubs/<label>/ (mode 700).

set -u
umask 077

ZD_HOME=${ZD_HOME:-$HOME/Documents/ziggate-install}
API=https://api.cloudflare.com/client/v4
KEYS=${ZD_KEYS:-$HOME/keys}

say() { printf '%s\n' "$*"; }
die() {
	say "prepare-hub: $*" >&2
	exit 1
}

TMP=$(mktemp -d) || die "no temporary folder"
trap 'rm -rf "${TMP:?}"' EXIT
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
    # on, for every tunnel, and sent to someone
    for p in j.get("result") or []:
        if p.get("alert_type") != "tunnel_health_event" or not p.get("enabled"): continue
        if (p.get("filters") or {}).get("tunnel_id"): continue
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

# ---- new / resume ------------------------------------------------------

run_steps() {
	done_step 2 || die "this hub's folder has no finished step 2"
	[ -n "$(rec_get key)" ] || step2_key
	done_step 3 || step3
	say "$LABEL: steps 2 and 3 done (names, key, Cloudflare)."
	say "The steps on the hub (4 to 10) are not built into this script yet."
}

cmd_new() {
	load_settings
	load_token
	step1_account
	step2
	say "label: $LABEL"
	run_steps
}

cmd_resume() {
	hub_dir "${1:-}"
	[ -f "$DIR/record" ] || die "no folder for $LABEL"
	[ -z "$(rec_get removed)" ] || die "$LABEL was removed; a new hub starts with: prepare-hub.sh new"
	load_settings
	load_token
	step1_account
	run_steps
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
	if done_step 7; then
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
	rec_set removed "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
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

case ${1:-} in
new)
	[ $# = 1 ] || die "usage: prepare-hub.sh new"
	cmd_new
	;;
resume) cmd_resume "${2:-}" ;;
remove) cmd_remove "${2:-}" ;;
audit) cmd_audit ;;
*)
	say "usage: prepare-hub.sh new | resume <label> | audit | remove <label>" >&2
	exit 2
	;;
esac
