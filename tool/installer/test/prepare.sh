#!/bin/sh
# Tests for prepare-hub.sh's Cloudflare side, against test/fake-curl.py.
# Run: sh test/prepare.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SCRIPT=$HERE/../prepare-hub.sh
W=$(mktemp -d) || exit 1
trap 'rm -rf "${W:?}"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
no() {
	fail=$((fail + 1))
	echo "FAIL: $1"
}
is() { if [ "$2" = "$3" ]; then ok; else no "$1: got '$2', wanted '$3'"; fi; }
has() { case $2 in *"$3"*) ok ;; *) no "$1: '$3' not in the output" ;; esac }
bad() { if [ "$RC" != 0 ]; then ok; else no "$1"; fi; }

mkdir "$W/bin"
printf '#!/bin/sh\nexec python3 "%s/fake-curl.py" "$@"\n' "$HERE" >"$W/bin/curl"
printf '#!/bin/sh\necho ssh "$@" >>"$FAKE/ssh"\n' >"$W/bin/ssh"
chmod +x "$W/bin/curl" "$W/bin/ssh"
N=0

# Each case gets folders of its own; nothing is deleted between cases.
fresh() {
	N=$((N + 1))
	FAKE=$W/fake$N
	HOMEDIR=$W/home$N
	export FAKE
	mkdir -p "$FAKE" "$HOMEDIR"
	cat >"$FAKE/state.json" <<'J'
{"n": 0, "tunnels": [], "apps": [], "dns": [], "cfg": {},
 "alerts": [{"alert_type": "tunnel_health_event", "enabled": true}]}
J
	printf 'ACCOUNT=A\nZONE=Z\nZONE_NAME=example.test\nEMAIL=me@example.test\nIDP=idp-1\n' >"$HOMEDIR/settings"
}
run() { # -> output in $OUT, status in $RC
	OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$W/keys ZD_NO_KEY=1 \
		ZD_TOKEN_CMD='echo SECRET-TOKEN' sh "$SCRIPT" "$@" 2>&1)
	RC=$?
}
st() { python3 -c 'import json,sys
s=json.load(open(sys.argv[1]))
print(eval(sys.argv[2]))' "$FAKE/state.json" "$1"; }
tw() { python3 -c 'import json,sys
p=sys.argv[1]; s=json.load(open(p)); exec(sys.argv[2]); json.dump(s,open(p,"w"))' "$FAKE/state.json" "$1"; }
counts() { st '"%d %d %d" % (len(s["tunnels"]), len(s["apps"]), len(s["dns"]))'; }
writes() { grep -v '^GET ' "$FAKE/calls" | sed 's#/[tapd][0-9]\{4\}#/ID#g' | tr '\n' ';'; }
label() { ls "$HOMEDIR/hubs" | head -1; }
rec() { sed -n "s/^$1=//p" "$HOMEDIR/hubs/$(label)/record"; }

MADE='POST /accounts/A/cfd_tunnel;POST /accounts/A/access/apps;POST /accounts/A/access/apps/ID/policies;PUT /accounts/A/cfd_tunnel/ID/configurations;POST /zones/Z/dns_records;'
GONE='DELETE /zones/Z/dns_records/ID;PUT /accounts/A/cfd_tunnel/ID/configurations;DELETE /accounts/A/cfd_tunnel/ID;DELETE /accounts/A/access/apps/ID;'

echo "new: the order, the record, no secret shown"
fresh
run new
is "new ends well" "$RC" 0
is "the calls that change, in order" "$(writes)" "$MADE"
is "one of each" "$(counts)" "1 1 1"
L=$(label)
is "the tunnel has the label" "$(st 's["tunnels"][0]["name"]')" "$L"
is "record: tunnel" "$(rec tunnel)" "t0001"
is "record: app" "$(rec app)" "a0002"
is "record: dns" "$(rec dns)" "d0004"
is "state" "$(tr '\n' ' ' <"$HOMEDIR/hubs/$L/state")" "step2 step3 "
case $(cat "$FAKE/argv")$OUT in *SECRET-TOKEN*) no "the token is in an argument or the output" ;; *) ok ;; esac
has "the hostname is under the zone" "$(rec host)" ".example.test"
is "the hostname's first part is 16 long" "$(rec host | cut -d. -f1 | tr -d '\n' | wc -c | tr -d ' ')" 16
is "folder mode" "$(ls -ld "$HOMEDIR/hubs/$L" | cut -c1-10)" "drwx------"
case $OUT in *"$(rec host)"*) no "the hostname is shown" ;; *) ok ;; esac

echo "a failure at each call that changes: undone, then resume makes each once"
for f in 'POST cfd_tunnel$' 'POST access/apps$' 'POST policies$' 'PUT configurations$' 'POST dns_records$'; do
	fresh
	echo "$f" >"$FAKE/fail"
	run new
	bad "$f: new should fail"
	case $f in
	'PUT configurations$')
		# the undo itself needs that call: it stops, the application stays
		is "$f: the application is left" "$(st 'len(s["apps"])')" 1
		is "$f: no DNS record" "$(st 'len(s["dns"])')" 0
		;;
	*)
		is "$f: nothing left" "$(counts)" "0 0 0"
		is "$f: no ids in the record" "$(rec tunnel)$(rec app)$(rec dns)" ""
		;;
	esac
	: >"$FAKE/fail"
	run resume "$(label)"
	is "$f: resume ends well" "$RC" 0
	is "$f: one of each after resume" "$(counts)" "1 1 1"
done

echo "the read-back: a wrong value stops and is undone"
for t in '{"session_duration":"24h"}' '{"allowed_idps":["idp-1","pin"]}' '{"auto_redirect_to_identity":false}' \
	'{"skip_interstitial":false}' '{"app_launcher_visible":true}' '{"type":"ssh"}' '{"domain":"other.example.test"}'; do
	fresh
	echo "$t" >"$FAKE/tamper"
	run new
	bad "$t: new should fail"
	has "$t: named" "$OUT" "application:"
	is "$t: nothing left" "$(counts)" "0 0 0"
	is "$t: no record was written" "$(grep -c 'POST /zones' "$FAKE/calls")" 0
done
for t in '{"decision":"bypass"}' '{"include":[{"everyone":{}}]}' '{"exclude":[{"email":{"email":"x@y"}}]}' '{"session_duration":"730h"}'; do
	fresh
	echo "$t" >"$FAKE/tamper-policy"
	run new
	bad "policy $t: new should fail"
	has "policy $t: named" "$OUT" "policy:"
	is "policy $t: nothing left" "$(counts)" "0 0 0"
done
fresh
echo '{"proxied":false}' >"$FAKE/tamper-dns"
run new
bad "dns: new should fail"
has "dns: named" "$OUT" "DNS:"
is "dns: nothing left" "$(counts)" "0 0 0"

echo "an undo that stops leaves the application; resume clears and makes each once"
fresh
printf 'POST dns_records$\nDELETE cfd_tunnel\n' >"$FAKE/fail"
run new
bad "new should fail"
is "tunnel and application left" "$(counts)" "1 1 0"
has "says to resume" "$OUT" "resume"
: >"$FAKE/fail"
run resume "$(label)"
is "resume ends well" "$RC" 0
is "one of each" "$(counts)" "1 1 1"

echo "an object made but not recorded is found by its name"
fresh
run new
L=$(label)
grep -v '^tunnel=\|^app=\|^dns=' "$HOMEDIR/hubs/$L/record" >"$HOMEDIR/hubs/$L/r2"
mv -f "$HOMEDIR/hubs/$L/r2" "$HOMEDIR/hubs/$L/record"
echo step2 >"$HOMEDIR/hubs/$L/state"
run resume "$L"
is "resume ends well" "$RC" 0
is "still one of each" "$(counts)" "1 1 1"

echo "step 1: no tunnel notification, nothing is made"
fresh
tw 's["alerts"][0]["enabled"]=False'
run new
bad "new should fail"
has "says why" "$OUT" "notification"
is "nothing made" "$(writes)" ""
if [ ! -d "$HOMEDIR/hubs" ]; then ok; else no "no folder should be made"; fi

echo "remove: a connector attached, nothing is deleted"
fresh
run new
L=$(label)
tw 's["tunnels"][0]["connections"]=[1,2]'
: >"$FAKE/calls"
run remove "$L"
bad "remove should refuse"
is "no call that changes" "$(writes)" ""
has "names cutoff.sh" "$OUT" "cutoff.sh"
has "names the stolen hub" "$OUT" "stolen"

echo "remove: before step 7 no question; the order"
fresh
run new
L=$(label)
: >"$FAKE/calls"
run remove "$L" </dev/null
is "remove ends well" "$RC" 0
is "the order" "$(writes)" "$GONE"
is "nothing left" "$(counts)" "0 0 0"
is "ids out of the record" "$(rec tunnel)$(rec app)$(rec dns)" ""

echo "remove: after step 7 it asks"
fresh
run new
L=$(label)
echo step7 >>"$HOMEDIR/hubs/$L/state"
echo secret >"$HOMEDIR/hubs/$L/passwords"
: >"$FAKE/calls"
OUT=$(echo no | PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_NO_KEY=1 ZD_TOKEN_CMD='echo SECRET-TOKEN' sh "$SCRIPT" remove "$L" 2>&1)
RC=$?
bad "a no should stop it"
is "no: nothing changed" "$(writes)" ""
OUT=$(echo yes | PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_NO_KEY=1 ZD_TOKEN_CMD='echo SECRET-TOKEN' sh "$SCRIPT" remove "$L" 2>&1)
is "yes: ends well" "$?" 0
is "yes: nothing left" "$(counts)" "0 0 0"
if [ ! -e "$HOMEDIR/hubs/$L/passwords" ]; then ok; else no "the passwords file should be deleted"; fi

echo "remove: a failing step leaves the application"
for f in 'DELETE dns_records' 'PUT configurations' 'DELETE cfd_tunnel'; do
	fresh
	run new
	L=$(label)
	echo "$f" >"$FAKE/fail"
	run remove "$L" </dev/null
	bad "$f: remove should fail"
	is "$f: the application is left" "$(st 'len(s["apps"])')" 1
done

echo "audit"
fresh
run new
L=$(label)
: >"$FAKE/calls"
run audit
is "clean account" "$RC" 0
has "clean" "$OUT" "$L: clean"
has "count" "$OUT" "hubs: 1, not clean: 0"
is "audit changes nothing" "$(writes)" ""
if [ ! -e "$FAKE/ssh" ]; then ok; else no "audit must not contact a hub"; fi
cp "$FAKE/state.json" "$W/clean.json"
aud() { # change, the words wanted
	cp "$W/clean.json" "$FAKE/state.json"
	tw "$1"
	run audit
	bad "audit should fail for: $2"
	has "audit names" "$OUT" "$2"
}
aud 'a=dict(s["apps"][0]); a["id"]="a9"; a["name"]="x"; s["apps"].append(a)' "application: 2 for this hub"
aud 't=s["tunnels"][0]["id"]; s["cfg"][t]["ingress"].insert(1,{"hostname":"w.example.test","service":"http://localhost:80"})' "routes: not the two"
aud 's["apps"][0]["policies"][0]["include"].append({"email":{"email":"x@y"}})' "policy: include"
aud 's["apps"][0]["policies"].append({"decision":"allow","include":[{"everyone":{}}]})' "application: 2 policies"
aud 's["apps"][0]["session_duration"]="24h"' "session_duration"
aud 's["dns"]=[]' "DNS: 0 records"
aud 's["tunnels"].append({"id":"t9","name":"other","connections":[]})' "tunnel not matched: other"
aud 's["apps"].append({"id":"a9","name":"web","domain":"w.example.test","policies":[]})' "application not matched: web"
aud 's["dns"].append({"id":"d9","name":"w.example.test","type":"CNAME","content":"t0001.cfargotunnel.com","proxied":True})' "DNS record not matched: w.example.test"
aud 's["alerts"]=[]' "notification: MISSING"
aud 's["tunnels"][0]["name"]="renamed"' "tunnel not matched: renamed"
cp "$W/clean.json" "$FAKE/state.json"
tw 's["tunnels"].append({"id":"t9","name":"mine","connections":[]}); s["apps"].append({"id":"a9","name":"web","policies":[]}); s["dns"].append({"id":"d9","name":"old.example.test","type":"CNAME","content":"gone.cfargotunnel.com","proxied":True})'
printf 'OWN_TUNNELS=mine\nOWN_APPS=web\nOWN_DNS=old.example.test\n' >>"$HOMEDIR/settings"
run audit
is "the owner's own objects pass" "$RC" 0

echo "labels"
fresh
run remove 'hub-zzzzzz'
bad "a bad label should be refused"
run resume '../x'
bad "a path should be refused"

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
