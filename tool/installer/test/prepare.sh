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
# ssh-keygen: makes the two files; "-y -P ''" succeeds only for a key
# without a passphrase, which is what $FAKE/nopass stands for.
cat >"$W/bin/ssh-keygen" <<'K'
#!/bin/sh
case " $* " in
*" -y "*) [ -e "$FAKE/nopass" ]; exit ;;
esac
while [ $# -gt 0 ]; do
	[ "$1" = -f ] && f=$2
	shift
done
echo key >"$f"
echo pub >"$f.pub"
K
chmod +x "$W/bin/curl" "$W/bin/ssh" "$W/bin/ssh-keygen"
echo SECRET-TOKEN >"$W/token"
chmod 600 "$W/token"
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
 "alerts": [{"alert_type": "tunnel_health_event", "enabled": true, "mechanisms": {"email": [{"id": "x"}]}}]}
J
	printf 'ACCOUNT=A\nZONE=Z\nZONE_NAME=example.test\nEMAIL=me@example.test\nIDP=idp-1\n' >"$HOMEDIR/settings"
}
run() { # -> output in $OUT, status in $RC
	OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_TEST_NO_KEY=${NOKEY-1} \
		ZD_TOKEN_FILE=$W/token sh "$SCRIPT" "$@" 2>&1)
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
H1=$(rec host | cut -d. -f1)
case $(cat "$FAKE/argv")$OUT in *"$H1"*) no "the hostname is in an argument or the output" ;; *) ok ;; esac
case $(cat "$FAKE/argv") in *t0001* | *a0002*) no "an id is in an argument" ;; *) ok ;; esac
has "the hostname is under the zone" "$(rec host)" ".example.test"
is "the hostname's first part is 16 long" "$(rec host | cut -d. -f1 | tr -d '\n' | wc -c | tr -d ' ')" 16
is "folder mode" "$(ls -ld "$HOMEDIR/hubs/$L" | cut -c1-10)" "drwx------"
case $OUT in *"$(rec host)"*) no "the hostname is shown" ;; *) ok ;; esac

echo "a failure at each call that changes: undone, then resume makes each once"
for f in 'POST cfd_tunnel[?]' 'POST access/apps[?]' 'POST policies[?]' 'PUT configurations[?]' 'POST dns_records[?]'; do
	fresh
	echo "$f" >"$FAKE/fail"
	run new
	bad "$f: new should fail"
	case $f in
	'PUT configurations[?]')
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
for t in '{"decision":"bypass"}' '{"include":[{"everyone":{}}]}' '{"exclude":[{"email":{"email":"x@y"}}]}' '{"session_duration":"730h"}' '{"session_duration":null}'; do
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
printf 'POST dns_records[?]\nDELETE cfd_tunnel\n' >"$FAKE/fail"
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
OUT=$(echo no | PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_TEST_NO_KEY=1 ZD_TOKEN_FILE=$W/token sh "$SCRIPT" remove "$L" 2>&1)
RC=$?
bad "a no should stop it"
is "no: nothing changed" "$(writes)" ""
OUT=$(echo yes | PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_TEST_NO_KEY=1 ZD_TOKEN_FILE=$W/token sh "$SCRIPT" remove "$L" 2>&1)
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
case $OUT in *"$(rec host | cut -d. -f1)"*) no "audit shows the hostname" ;; *) ok ;; esac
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
aud 's["dns"].append({"id":"d9","name":"w.example.test","type":"CNAME","content":"t0001.cfargotunnel.com","proxied":True})' "DNS record not matched: id d9"
aud 's["alerts"]=[]' "notification: MISSING"
aud 's["alerts"][0]["enabled"]=False' "notification: MISSING"
aud 's["alerts"][0]["filters"]={"tunnel_id":["t1"]}' "notification: MISSING"
aud 's["alerts"][0]["filters"]={"new_status":["TUNNEL_STATUS_TYPE_HEALTHY"]}' "notification: MISSING"
aud 's["alerts"][0]["mechanisms"]={"email":[]}' "notification: MISSING"
aud 's["tunnels"][0]["name"]="renamed"' "tunnel not matched: renamed"
cp "$W/clean.json" "$FAKE/state.json"
tw 's["tunnels"].append({"id":"t9","name":"mine","connections":[]}); s["apps"].append({"id":"a9","name":"web","policies":[]}); s["dns"].append({"id":"d9","name":"old.example.test","type":"CNAME","content":"gone.cfargotunnel.com","proxied":True})'
printf 'OWN_TUNNELS=mine\nOWN_APPS=web\nOWN_DNS=old.example.test\n' >>"$HOMEDIR/settings"
run audit
is "the owner's own objects pass" "$RC" 0

echo "reads that fail or come back unreadable"
for g in 'GET access/apps/a' 'GET configurations' 'GET dns_records.name='; do
	for kind in garbage fail; do
		fresh
		echo "$g" >"$FAKE/$kind"
		run new
		bad "$kind $g: new should fail"
		: >"$FAKE/$kind"
		if [ ! -d "$HOMEDIR/hubs" ]; then
			# the names could not be checked against the account: stopped before anything
			is "$kind $g: nothing made" "$(writes)" ""
			continue
		fi
		run resume "$(label)"
		is "$kind $g: resume ends well" "$RC" 0
		is "$kind $g: one of each" "$(counts)" "1 1 1"
	done
done
fresh
run new
L=$(label)
tw 's["apps"][0]["policies"][0]["include"]=[{"everyone":{}}]'
echo 'GET access/apps/a' >"$FAKE/garbage"
run audit
bad "audit: an unreadable application is not clean"
has "audit says so" "$OUT" "application: cannot be read"
: >"$FAKE/garbage"
for g in 'GET cfd_tunnel[?]' 'GET access/apps[?]' 'GET dns_records[?]'; do
	for kind in garbage fail short; do
		echo "$g" >"$FAKE/$kind"
		run audit
		bad "audit with $kind $g should fail"
		: >"$FAKE/calls"
		run remove "$L" </dev/null
		bad "remove with $kind $g should fail"
		case $g in
		'GET access/apps[?]') ;; # read last: the application is what is left
		*) is "remove with $kind $g: nothing changed" "$(writes)" "" ;;
		esac
		is "remove with $kind $g: the application is left" "$(st 'len(s["apps"])')" 1
		: >"$FAKE/$kind"
		fresh
		run new
		L=$(label)
	done
done

echo "an undo that cannot read the tunnels deletes nothing more"
fresh
echo 'POST dns_records[?]' >"$FAKE/fail"
echo 'POST dns_records[?]' >"$FAKE/arm"
echo 'GET cfd_tunnel[?]' >"$FAKE/garbage-armed"
run new
bad "new should fail"
is "the tunnel and the application are left" "$(counts)" "1 1 0"
has "says to resume" "$OUT" "resume"
case $OUT in *"$(rec host | cut -d. -f1)"*) no "a failing new shows the hostname" ;; *) ok ;; esac
rm -f "$FAKE/armed"
: >"$FAKE/fail"
: >"$FAKE/arm"
run resume "$(label)"
is "resume ends well" "$RC" 0
is "one of each" "$(counts)" "1 1 1"

echo "more of the read-back"
fresh
echo '{"self_hosted_domains":["a.example.test","b.example.test"]}' >"$FAKE/tamper"
run new
bad "other hostnames: new should fail"
has "other hostnames: named" "$OUT" "other hostnames"
fresh
echo '{"require":[{"email":{"email":"x@y"}}]}' >"$FAKE/tamper-policy"
run new
bad "require: new should fail"
has "require: named" "$OUT" "policy: has a require"
fresh
echo '{"ingress":[{"hostname":"w.example.test","service":"http://localhost:80"},{"service":"http_status:404"}]}' >"$FAKE/tamper-route"
run new
bad "route: new should fail"
has "route: named" "$OUT" "routes:"
for t in '{"type":"A"}' '{"content":"other.cfargotunnel.com"}'; do
	fresh
	echo "$t" >"$FAKE/tamper-dns"
	run new
	bad "dns $t: new should fail"
	has "dns $t: named" "$OUT" "DNS:"
done

echo "step 1 and step 2 refusals"
fresh
echo 'GET tokens/verify' >"$FAKE/fail"
run new
bad "a token that does not verify"
is "nothing made" "$(writes)" ""
fresh
printf 'a%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 >"$W/rand"
tw 's["tunnels"].append({"id":"t9","name":"hub-aaaaaa","connections":[]})'
ZD_TEST_RANDOM=$W/rand
export ZD_TEST_RANDOM
run new
bad "a label the account has"
has "says so" "$OUT" "already has"
is "nothing made" "$(writes)" ""
fresh
tw 's["apps"].append({"id":"a9","name":"x","domain":"aaaaaaaaaaaaaaaa.example.test","policies":[]})'
run new
bad "a hostname the account has"
is "nothing made" "$(writes)" ""
unset ZD_TEST_RANDOM

echo "remove: a DNS record that stays, a tunnel that is already gone"
fresh
run new
L=$(label)
echo 'DELETE dns_records' >"$FAKE/stuck"
: >"$FAKE/calls"
run remove "$L" </dev/null
bad "the record is still there"
is "only the record was tried" "$(writes)" "DELETE /zones/Z/dns_records/ID;"
is "the application is left" "$(st 'len(s["apps"])')" 1
: >"$FAKE/stuck"
tw 's["tunnels"]=[]'
run remove "$L" </dev/null
is "a tunnel deleted by hand does not block" "$RC" 0
is "nothing left" "$(counts)" "0 0 0"

echo "the key"
fresh
NOKEY= run new
is "new with a key ends well" "$RC" 0
L=$(label)
is "the key is recorded" "$(rec key)" "$HOMEDIR/keys/$L"
if [ -f "$HOMEDIR/keys/$L" ]; then ok; else no "the key file is missing"; fi
fresh
: >"$FAKE/nopass"
NOKEY= run new
bad "a key without a passphrase"
L=$(label)
if [ ! -e "$HOMEDIR/keys/$L" ]; then ok; else no "the key without a passphrase should be deleted"; fi
is "nothing made in the account" "$(writes)" ""
has "says to resume" "$OUT" "resume $L"
rm -f "$FAKE/nopass"
NOKEY= run resume "$L"
is "resume after it ends well" "$RC" 0
is "one of each" "$(counts)" "1 1 1"
is "the key is recorded" "$(rec key)" "$HOMEDIR/keys/$L"

echo "the safety gates of remove"
gate() { # name, what is wanted in the output; the account must be untouched
	bad "$1: remove should refuse"
	is "$1: no call that changes" "$(writes)" ""
	is "$1: all three still there" "$(counts)" "1 1 1"
	[ -z "${2:-}" ] || has "$1: says" "$OUT" "$2"
}
fresh
run new
L=$(label)
tw 's["tunnels"][0]["connections"]=[1]'
echo 'GET cfd_tunnel/t' >"$FAKE/garbage"
: >"$FAKE/calls"
run remove "$L" </dev/null
gate "connections unreadable" "cannot be read"
: >"$FAKE/garbage"
echo 'GET cfd_tunnel/t' >"$FAKE/fail"
: >"$FAKE/calls"
run remove "$L" </dev/null
gate "connections read fails" "cannot be read"
: >"$FAKE/fail"
tw 's["tunnels"][0]["name"]="renamed"'
: >"$FAKE/calls"
run remove "$L" </dev/null
gate "a renamed tunnel with a connector" "still on its tunnel"
tw 's["tunnels"][0]["connections"]=[]; s["tunnels"].append({"id":"t9","name":"'"$L"'","connections":[]})'
: >"$FAKE/calls"
run remove "$L" </dev/null
bad "two tunnels for one hub: remove should refuse"
is "two tunnels: no call that changes" "$(writes)" ""
fresh
run new
L=$(label)
echo 'GET cfd_tunnel[?]' >"$FAKE/nocount"
: >"$FAKE/calls"
run remove "$L" </dev/null
gate "a list without its total" "cannot be read"
: >"$FAKE/nocount"
echo 'DELETE cfd_tunnel' >"$FAKE/stuck"
run remove "$L" </dev/null
bad "a tunnel that stays: remove should fail"
is "a tunnel that stays: the application is left" "$(st 'len(s["apps"])')" 1
has "a tunnel that stays: says" "$OUT" "still there"
: >"$FAKE/stuck"
echo 'DELETE access/apps' >"$FAKE/stuck"
run remove "$L" </dev/null
bad "an application that stays: remove should fail"
has "an application that stays: says" "$OUT" "application is still there"
is "an application that stays: its id stays in the record" "$(rec app)" "a0002"
case $OUT in *"nothing of it is left"*) no "it must not say nothing is left" ;; *) ok ;; esac
: >"$FAKE/stuck"
run remove "$L" </dev/null
is "then it goes" "$RC" 0
is "nothing left" "$(counts)" "0 0 0"

echo "remove: an application found only by its other hostnames; the key"
fresh
NOKEY= run new
L=$(label)
tw 'a=s["apps"][0]; h=a["domain"]; a["name"]="x"; a["domain"]="other.example.test"; a["self_hosted_domains"]=[h,"other.example.test"]'
grep -v '^app=' "$HOMEDIR/hubs/$L/record" >"$HOMEDIR/hubs/$L/r2"
mv -f "$HOMEDIR/hubs/$L/r2" "$HOMEDIR/hubs/$L/record"
run remove "$L" </dev/null
is "remove ends well" "$RC" 0
is "the application is gone too" "$(counts)" "0 0 0"
if [ ! -e "$HOMEDIR/keys/$L" ] && [ ! -e "$HOMEDIR/keys/$L.pub" ]; then ok; else no "the hub key should be deleted"; fi
run resume "$L"
bad "resume after remove"
has "says it was removed" "$OUT" "was removed"
is "nothing made" "$(counts)" "0 0 0"

echo "names are compared, not taken from the first answer"
fresh
tw 's["tunnels"].append({"id":"t9","name":"other","connections":[]})'
echo 'GET cfd_tunnel[?]' >"$FAKE/anyname"
run new
is "another tunnel is not this label" "$RC" 0
is "two tunnels now" "$(st 'len(s["tunnels"])')" 2

echo "step 1, step 2 and resume: more refusals"
for g in 'GET cfd_tunnel.per_page=1$' 'GET access/apps.per_page=1$' 'GET dns_records.per_page=1$' 'GET alerting'; do
	for kind in garbage fail; do
		fresh
		echo "$g" >"$FAKE/$kind"
		run new
		bad "$kind $g: new should fail"
		is "$kind $g: nothing made" "$(writes)" ""
	done
done
fresh
ZD_TEST_RANDOM=$W/rand
export ZD_TEST_RANDOM
tw 's["dns"].append({"id":"d9","name":"aaaaaaaaaaaaaaaa.example.test","type":"A","content":"1.2.3.4"})'
run new
bad "a hostname with a DNS record already"
has "says so" "$OUT" "already has"
is "nothing made" "$(writes)" ""
unset ZD_TEST_RANDOM
fresh
run new
L=$(label)
echo step2 >"$HOMEDIR/hubs/$L/state"
tw 's["alerts"]=[]'
: >"$FAKE/calls"
run resume "$L"
bad "resume also needs the notification"
is "nothing changed" "$(writes)" ""

echo "the token file and a key left behind"
fresh
chmod 644 "$W/token"
run new
bad "a token file others can read"
has "says so" "$OUT" "600"
is "no call at all" "$(cat "$FAKE/calls" 2>/dev/null)" ""
chmod 600 "$W/token"
fresh
ZD_TEST_RANDOM=$W/rand
export ZD_TEST_RANDOM
mkdir -p "$HOMEDIR/keys"
echo key >"$HOMEDIR/keys/hub-aaaaaa"
: >"$FAKE/nopass"
NOKEY= run new
bad "a key left without a passphrase"
if [ ! -e "$HOMEDIR/keys/hub-aaaaaa" ]; then ok; else no "it should be deleted"; fi
is "nothing made in the account" "$(writes)" ""
unset ZD_TEST_RANDOM

echo "remove: a read that fails right after a delete"
fresh
run new
L=$(label)
H1=$(rec host | cut -d. -f1)
echo 'DELETE dns_records/' >"$FAKE/arm"
echo 'GET dns_records.name=' >"$FAKE/garbage-armed"
: >"$FAKE/calls"
run remove "$L" </dev/null
bad "the record's absence cannot be seen"
is "only the record was tried" "$(writes)" "DELETE /zones/Z/dns_records/ID;"
is "tunnel and application left" "$(st '"%d %d" % (len(s["tunnels"]), len(s["apps"]))')" "1 1"
case $OUT in *"$H1"*) no "a failing remove shows the hostname" ;; *) ok ;; esac
fresh
run new
L=$(label)
echo 'DELETE cfd_tunnel/' >"$FAKE/arm"
echo 'GET cfd_tunnel[?]' >"$FAKE/garbage-armed"
run remove "$L" </dev/null
bad "the tunnel's absence cannot be seen"
is "the application is left" "$(st 'len(s["apps"])')" 1
is "its id stays in the record" "$(rec app)" "a0002"
fresh
run new
L=$(label)
echo 'DELETE access/apps/' >"$FAKE/arm"
echo 'GET access/apps[?]' >"$FAKE/garbage-armed"
run remove "$L" </dev/null
bad "the application's absence cannot be seen"
case $OUT in *"nothing of it is left"*) no "it must not say nothing is left" ;; *) ok ;; esac
is "its id stays in the record" "$(rec app)" "a0002"

echo "more refusals"
fresh
run new
L=$(label)
echo step2 >"$HOMEDIR/hubs/$L/state"
tw 's["tunnels"][0]["connections"]=[1]'
echo 'GET cfd_tunnel/t' >"$FAKE/garbage"
: >"$FAKE/calls"
run resume "$L"
bad "a resume that cannot read the tunnel's connections"
is "nothing changed" "$(writes)" ""
fresh
run new
L=$(label)
grep -v '^tunnel=\|^app=\|^dns=' "$HOMEDIR/hubs/$L/record" >"$HOMEDIR/hubs/$L/r2"
mv -f "$HOMEDIR/hubs/$L/r2" "$HOMEDIR/hubs/$L/record"
echo step2 >"$HOMEDIR/hubs/$L/state"
tw 's["apps"]=[]; s["dns"]=[]; s["tunnels"].append({"id":"t9","name":"'"$L"'","connections":[]})'
: >"$FAKE/calls"
run resume "$L"
bad "two tunnels with one label and nothing recorded"
is "nothing changed" "$(writes)" ""
fresh
NOKEY= run new
L=$(label)
echo 'DELETE dns_records' >"$FAKE/stuck"
run remove "$L" </dev/null
bad "a remove that stops"
if [ -f "$HOMEDIR/keys/$L" ]; then ok; else no "a remove that stops must keep the key"; fi
fresh
run new
L=$(label)
tw 'a=s["apps"][0]; a["name"]="x"; a["domain"]="other.example.test"'
run remove "$L" </dev/null
is "an application renamed and moved goes by its recorded id" "$(counts)" "0 0 0"
fresh
echo '{"warp-routing":{"enabled":true}}' >"$FAKE/tamper-route"
run new
bad "private network routing"
has "named" "$OUT" "private network routing"
fresh
run new
L=$(label)
grep -v '^tunnel=' "$HOMEDIR/hubs/$L/record" >"$HOMEDIR/hubs/$L/r2"
mv -f "$HOMEDIR/hubs/$L/r2" "$HOMEDIR/hubs/$L/record"
echo step2 >"$HOMEDIR/hubs/$L/state"
tw 's["tunnels"].append({"id":"t9","name":"'"$L"'","connections":[]})'
: >"$FAKE/calls"
run resume "$L"
bad "two tunnels with one label"
is "nothing changed" "$(writes)" ""
fresh
run new
L=$(label)
echo step2 >"$HOMEDIR/hubs/$L/state"
tw 's["tunnels"][0]["connections"]=[1]'
: >"$FAKE/calls"
run resume "$L"
bad "a resume that would clear a tunnel with a hub on it"
is "nothing changed" "$(writes)" ""
fresh
run new
L=$(label)
tw 'del s["tunnels"][0]["connections"]'
: >"$FAKE/calls"
run remove "$L" </dev/null
bad "an answer without its connections"
is "nothing changed" "$(writes)" ""
fresh
ZD_TEST_RANDOM=$W/rand
export ZD_TEST_RANDOM
mkdir -p "$HOMEDIR/hubs/hub-aaaaaa"
run new
bad "a folder that exists"
is "nothing made" "$(writes)" ""
fresh
printf 'aaaaaaaaaa' >"$W/short"
ZD_TEST_RANDOM=$W/short
run new
bad "a random source that gives too little"
is "nothing made" "$(writes)" ""
unset ZD_TEST_RANDOM
fresh
echo '{"destinations":[{"type":"public","uri":"w.example.test"}]}' >"$FAKE/tamper"
run new
bad "another destination"
has "named" "$OUT" "other destinations"
fresh
rm -f "$W/token2"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_TEST_NO_KEY=1 ZD_TOKEN_FILE=$W/token2 sh "$SCRIPT" audit 2>&1)
RC=$?
bad "a token file that is not there"
has "names the file, not the Keychain" "$OUT" "ZD_TOKEN_FILE"

echo "labels"
fresh
run remove 'hub-zzzzzz'
bad "a bad label should be refused"
run resume '../x'
bad "a path should be refused"

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
