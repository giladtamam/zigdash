#!/bin/sh
# Tests for prepare-hub.sh's steps on the hub (4 to 10), `check` and
# `done`, against test/fake-curl.py and a made-up hub under a scratch
# folder. The stand-in for ssh signs in the way the real one would (key
# or password, against the hub's own files) and then runs the command
# against that folder; seed/bench.sh is the real one, the other seed
# scripts are stand-ins (seed/test/run.sh tests the real ones).
# Everything here is invented. Run: sh test/hub.sh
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
hasnt() { case $2 in *"$3"*) no "$1: '$3' is in the output" ;; *) ok ;; esac }
bad() { if [ "$RC" != 0 ]; then ok; else no "$1"; fi; }
good() { if [ "$RC" = 0 ]; then ok; else no "$1 (ended with $RC): $(printf '%s' "$OUT" | tail -n 3)"; fi; }

# ---- the installer's computer: stand-ins ------------------------------
mkdir "$W/bin" "$W/hubbin" "$W/seed"
printf '#!/bin/sh\nexec python3 "%s/fake-curl.py" "$@"\n' "$HERE" >"$W/bin/curl"
cat >"$W/bin/ssh-keygen" <<'K'
#!/bin/sh
case " $* " in
*" -y "*) [ -e "$FAKE/nopass" ]; exit ;;
esac
while [ $# -gt 0 ]; do
	[ "$1" = -f ] && f=$2
	shift
done
echo "private $f" >"$f"
echo "ssh-ed25519 AAAAinvented$(basename "$f")" >"$f.pub"
K
cat >"$W/bin/ssh-keyscan" <<'K'
#!/bin/sh
[ -e "$FAKE/noscan" ] && exit 1
for a; do :; done
echo "$a ssh-ed25519 ${FAKE_HOSTKEY:-HOSTKEY}"
K
cat >"$W/bin/ssh-agent" <<'K'
#!/bin/sh
echo "ssh-agent $*" >>"$FAKE/agent"
[ "$1" = -s ] && echo 'SSH_AUTH_SOCK=/nowhere; export SSH_AUTH_SOCK; SSH_AGENT_PID=1; export SSH_AGENT_PID;'
exit 0
K
printf '#!/bin/sh\necho "ssh-add" >>"$FAKE/agent"\n' >"$W/bin/ssh-add"
printf '#!/bin/sh\nexit 0\n' >"$W/bin/cloudflared"

# ssh: the sign-in is decided the way sshd would, from the hub's files.
cat >"$W/bin/ssh" <<'K'
#!/bin/sh
echo "$*" >>"$FAKE/sshargv"
mode=
key=
kh=
proxy=
while [ $# -gt 0 ]; do
	case $1 in
	-o)
		case $2 in
		PreferredAuthentications=*) mode=${2#*=} ;;
		UserKnownHostsFile=*) kh=${2#*=} ;;
		ProxyCommand=*) proxy=tunnel ;;
		esac
		shift 2
		;;
	-i | -F)
		[ "$1" = -i ] && key=$2
		shift 2
		;;
	-*) shift ;;
	*)
		target=$1
		shift
		break
		;;
	esac
done
H=$FAKE/hub
[ -d "$H" ] && [ ! -e "$FAKE/down" ] || exit 255
grep -qx "zd-hub ssh-ed25519 HOSTKEY" "$kh" 2>/dev/null || {
	echo "Host key verification failed." >&2
	exit 255
}
keyonly=
grep -qx '# zigdash-installer begin' "$H/etc/ssh/sshd_config" && keyonly=1
case $mode in
none)
	if [ -n "$keyonly" ]; then
		echo "$target: Permission denied (publickey)." >&2
	else
		echo "$target: Permission denied (publickey,password)." >&2
	fi
	exit 255
	;;
publickey)
	[ ! -e "$FAKE/keyfail" ] && [ -f "$key.pub" ] &&
		cmp -s "$key.pub" "$H/mnt/misc/factory/authorized_keys" || exit 255
	;;
password)
	[ -z "$keyonly" ] || exit 255
	"$SSH_ASKPASS" | ZD_ROOT=$H "$FAKE_HUBBIN/pwok" || exit 255
	;;
*) exit 255 ;;
esac
echo "${proxy:-bench} $mode: $*" >>"$FAKE/ssh"
cd "$FAKE/hubhome" || exit 255
ZD_ROOT=$H TMPDIR=$H/tmp PATH=$FAKE_HUBBIN:$PATH ZD_Z2M_SETTLE=0 ZD_PW_WAIT=${FAKE_PW_WAIT:-4} \
	exec sh -c "$*"
K

# ---- the hub: stand-ins for what only a hub has -----------------------
# mkpasswd: "$5$salt$" and the SHA-256 of salt and password.
cat >"$W/hubbin/mkpasswd" <<'K'
#!/bin/sh
echo "mkpasswd $*" >>"$FAKE/hubargv"
salt=
while [ $# -gt 0 ]; do
	case $1 in
	-S) salt=$2; shift ;;
	-m | -P) shift ;;
	esac
	shift
done
IFS= read -r pw
if [ -z "$salt" ]; then
	# a new hash: was the passwords file already on the computer?
	if ls "$FAKE_HOME"/hubs/*/passwords >/dev/null 2>&1; then echo yes; else echo no; fi >>"$FAKE/file-at-set"
	[ -e "$FAKE/des" ] && { echo abJnvWZ7kQp1c; exit 0; }
	salt=s$(date +%s)$$
fi
printf '$5$%s$%s\n' "$salt" "$(printf '%s%s' "$salt" "$pw" | sha256sum | cut -d' ' -f1)"
K
# pwok: is the password on standard input the hub user's?
cat >"$W/hubbin/pwok" <<'K'
#!/bin/sh
IFS= read -r pw
f=$(awk -F: '$1 == "smlight" { print $2 }' "$ZD_ROOT/etc/shadow")
salt=$(printf '%s' "$f" | cut -d'$' -f3)
[ -n "$salt" ] && [ "$(printf '%s\n' "$pw" | "$FAKE_HUBBIN/mkpasswd" -m sha256 -S "$salt" -P 0)" = "$f" ]
K
cat >"$W/hubbin/sudo" <<'K'
#!/bin/sh
echo "sudo $*" >>"$FAKE/hubargv"
while :; do
	case $1 in
	-S | -k) shift ;;
	-p) shift 2 ;;
	*) break ;;
	esac
done
IFS= read -r pw
printf '%s\n' "$pw" | "$FAKE_HUBBIN/pwok" || exit 1
# "nosudo-new": sudo fails while a password change waits to be confirmed.
[ -e "$FAKE/nosudo-new" ] && [ -e "$ZD_ROOT/run/zd-pw.old" ] && exit 1
ZD_FAKE_ROOT=1 exec "$@"
K
cat >"$W/hubbin/id" <<'K'
#!/bin/sh
if [ -n "${ZD_FAKE_ROOT:-}" ]; then echo 0; else echo 1000; fi
K
cat >"$W/hubbin/uname" <<'K'
#!/bin/sh
cat "$FAKE/cpu" 2>/dev/null || echo riscv64
K
cat >"$W/hubbin/date" <<'K'
#!/bin/sh
if [ "${1:-}" = +%s ] && [ -e "$FAKE/clockoff" ]; then echo 1000; exit 0; fi
exec /bin/date "$@"
K
printf '#!/bin/sh\nexit 0\n' >"$W/hubbin/chown"
# "badsum": the hub, as root, reads another sum than the computer did.
REAL_SUM=$(command -v sha256sum)
cat >"$W/hubbin/sha256sum" <<K
#!/bin/sh
if [ -e "\$FAKE/badsum" ] && [ -n "\${ZD_FAKE_ROOT:-}" ]; then echo "0000  -"; exit 0; fi
exec $REAL_SUM "\$@"
K
cat >"$W/hubbin/rc-service" <<'K'
#!/bin/sh
echo "rc-service $*" >>"$FAKE/hubcalls"
case "$1 $2" in
"zigbee2mqtt status") [ -f "$ZD_ROOT/.running-zigbee2mqtt" ] ;;
"zigbee2mqtt restart")
	[ -e "$FAKE/z2mdead" ] && exit 1
	: >"$ZD_ROOT/.running-zigbee2mqtt"
	echo "info: zh:controller: Adapter network matches config" >>"$ZD_ROOT/var/log/zigbee2mqtt.log"
	;;
"factory-reset-button status") [ -f "$ZD_ROOT/.running-factory-reset-button" ] ;;
esac
K
printf '#!/bin/sh\ncat "$ZD_ROOT/.runlevel"\n' >"$W/hubbin/rc-update"
# "nowatch": a hub on which the way back does not outlive the call.
printf '#!/bin/sh\n[ -e "$FAKE/nowatch" ] && exit 0\nexec "$@"\n' >"$W/hubbin/setsid"
# The broker: open until the installer has given it a login ("broker-set"),
# then only the login in the computer's passwords file.
cat >"$W/hubbin/mosquitto_sub" <<'K'
#!/bin/sh
echo "mosquitto_sub $*" >>"$FAKE/hubargv"
if [ -e "$FAKE/broker-set" ]; then
	want="-u zigdash -P $(sed -n 's/^broker_password=//p' "$FAKE_HOME"/hubs/*/passwords 2>/dev/null) "
	[ "$(tr '\n' ' ' <"$HOME/.config/mosquitto_sub" 2>/dev/null)" = "$want" ] || {
		echo "Connection error: Connection Refused: not authorised." >&2
		exit 5
	}
fi
if [ -f "$ZD_ROOT/.running-zigbee2mqtt" ]; then echo '{"state":"online"}'; else echo '{"state":"offline"}'; fi
K

# ---- the seed scripts: bench.sh is the real one -----------------------
cp "$HERE/../seed/bench.sh" "$W/seed/bench.sh"
echo "# stand-in" >"$W/seed/zigdash-tunnel.openrc"
echo "echo cut" >"$W/seed/cutoff.sh"
cat >"$W/seed/repair.sh" <<'K'
#!/bin/sh
R=$ZD_ROOT
case ${1:-} in
libpath)
	mkdir -p "$R/etc/conf.d"
	echo 'export LD_LIBRARY_PATH=/opt/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}' >>"$R/etc/conf.d/zigbee2mqtt"
	exit 0
	;;
'') ;;
*) exit 2 ;;
esac
log=$R/mnt/misc/factory/resets.log
echo "t manual start" >>"$log"
if [ -e "$FAKE/repairfail" ]; then
	echo "t manual block 1 tunnel: FAILED" >>"$log"
	exit 0
fi
echo "t manual block 1 tunnel: ok" >>"$log"
echo "t manual block 2 sshd: ok" >>"$log"
printf '# zigdash-installer begin\nPasswordAuthentication no\n# zigdash-installer end\n' >"$R/etc/ssh/sshd_config"
rm -f "$R/.running-factory-reset-button"
grep -v factory-reset-button "$R/.runlevel" >"$R/.runlevel.new"
mv "$R/.runlevel.new" "$R/.runlevel"
sed 's/ use_authtok//' "$R/etc/pam.d/system-auth" >"$R/etc/pam.d/system-auth.new"
mv "$R/etc/pam.d/system-auth.new" "$R/etc/pam.d/system-auth"
# The tunnel comes up: one connector, four connections.
python3 -c 'import json, sys
p = sys.argv[1]; s = json.load(open(p))
for t in s["tunnels"]:
    t["connections"] = [{"id": "c%d" % i, "client_id": "one"} for i in range(4)]
json.dump(s, open(p, "w"))' "$FAKE/state.json"
exit 0
K
cat >"$W/seed/baseline.sh" <<'K'
#!/bin/sh
R=$ZD_ROOT
echo baseline >>"$FAKE/hubcalls"
t=$(mktemp -d) || exit 1
mkdir -p "$t/opt/zigbee2mqtt/data"
for f in configuration.yaml database.db coordinator_backup.json; do echo x >"$t/opt/zigbee2mqtt/data/$f"; done
(cd "$t" && tar -cJf "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" opt/zigbee2mqtt/data/configuration.yaml \
	opt/zigbee2mqtt/data/database.db opt/zigbee2mqtt/data/coordinator_backup.json) || exit 1
rm -rf "$t"
echo "baseline  /mnt/user/.factory-backup/zigdash-baseline.tar.xz"
echo "stamp     20261207_120000"
echo "sha256    b0b0"
echo "app files none"
K
cat >"$W/seed/build.sh" <<'K'
#!/bin/sh
R=$ZD_ROOT
echo "build $*" >>"$FAKE/hubcalls"
[ -e "$FAKE/buildfail" ] && { echo "build: invented refusal" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
echo package >"$R/mnt/user/.factory-seed/zigdash-tunnel_1_riscv64.ipk"
cp "$here/repair.sh" "$here/cutoff.sh" "$R/opt/zigdash-tunnel/"
echo "package   zigdash-tunnel_1_riscv64.ipk"
echo "sha256    $(sha256sum <"$R/mnt/user/.factory-seed/zigdash-tunnel_1_riscv64.ipk" | cut -d' ' -f1)"
echo "program   $1"
echo "built     2026-12-07T12:00:00Z"
K
chmod +x "$W"/bin/* "$W"/hubbin/*

# the tests' "the hub's time is well over"
ZD_DRILL_OVER=20
export ZD_DRILL_OVER
echo SECRET-TOKEN >"$W/token"
chmod 600 "$W/token"
echo "invented tunnel program" >"$W/program"
PSUM=$(sha256sum <"$W/program" | cut -d' ' -f1)
N=0

stockfield() { printf '%s\n' "$1" | "$W/hubbin/mkpasswd" -m sha256 -S stock -P 0; }

# A stock hub on the bench, and an account with the notification on.
fresh() {
	N=$((N + 1))
	FAKE=$W/fake$N
	HOMEDIR=$W/home$N
	FAKE_HOME=$HOMEDIR
	FAKE_HUBBIN=$W/hubbin
	export FAKE FAKE_HOME FAKE_HUBBIN
	unset FAKE_PW_WAIT FAKE_HOSTKEY
	H=$FAKE/hub
	mkdir -p "$FAKE/hubhome" "$HOMEDIR" "$H/etc/ssh" "$H/etc/mosquitto" "$H/etc/pam.d" "$H/tmp" "$H/run" \
		"$H/mnt/misc/factory" "$H/mnt/user/.factory-backup" "$H/mnt/user/.factory-seed" \
		"$H/opt/zigbee2mqtt/data" "$H/var/log"
	cat >"$FAKE/state.json" <<'J'
{"n": 0, "tunnels": [], "apps": [], "dns": [], "cfg": {},
 "alerts": [{"alert_type": "tunnel_health_event", "enabled": true, "mechanisms": {"email": [{"id": "x"}]}}]}
J
	printf 'ACCOUNT=A\nZONE=Z\nZONE_NAME=example.test\nEMAIL=me@example.test\nIDP=idp-1\nPROGRAM=%s\nPROGRAM_SHA256=%s\nPROGRAM_CPU=riscv64\n' \
		"$W/program" "$PSUM" >"$HOMEDIR/settings"
	printf '| Password | [written by hand] |\nInstalled on: [date]\n' >"$HOMEDIR/handover-sheet.md"
	# the way back was drilled on this OS version before
	echo "1.0.2 passed 2026-12-07 hub-000000" >"$HOMEDIR/drills"
	printf 'root:%s:1:0:99999:7:::\ndaemon:*:1::::::\nsmlight:%s:1:0:99999:7:::\n' \
		"$(stockfield stockroot)" "$(stockfield stockpw)" >"$H/etc/shadow"
	echo 'VERSION_ID=1.0.2' >"$H/etc/os-release"
	: >"$H/etc/ssh/sshd_config"
	echo 'password  required  pam_unix.so shadow nullok use_authtok' >"$H/etc/pam.d/system-auth"
	printf ' factory-reset-button | default\n sshd | default\n' >"$H/.runlevel"
	: >"$H/.running-factory-reset-button"
	echo '{"id":1,"type":"Coordinator"}' >"$H/opt/zigbee2mqtt/data/database.db"
	: >"$FAKE/file-at-set"
	: >"$FAKE/ssh"
	: >"$FAKE/hubargv"
	IN=$FAKE/in
	: >"$IN"
}
# What the installer does at step 6's pause, done beforehand.
paired() {
	: >"$FAKE/broker-set"
	echo '{"id":2,"type":"Router"}' >>"$H/opt/zigbee2mqtt/data/database.db"
}
run() { # -> output in $OUT, status in $RC; standard input from $IN
	OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed \
		ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 \
		sh "$SCRIPT" "$@" 2>&1 <"$IN")
	RC=$?
}
st() { python3 -c 'import json,sys
s=json.load(open(sys.argv[1]))
print(eval(sys.argv[2]))' "$FAKE/state.json" "$1"; }
tw() { python3 -c 'import json,sys
p=sys.argv[1]; s=json.load(open(p)); exec(sys.argv[2]); json.dump(s,open(p,"w"))' "$FAKE/state.json" "$1"; }
counts() { st '"%d %d %d" % (len(s["tunnels"]), len(s["apps"]), len(s["dns"]))'; }
label() { ls "$HOMEDIR/hubs" 2>/dev/null | head -1; }
D() { echo "$HOMEDIR/hubs/$(label)"; }
rec() { sed -n "s/^$1=//p" "$(D)/record"; }
pw() { sed -n "s/^$1=//p" "$(D)/passwords"; }
state() { tr '\n' ' ' <"$(D)/state"; }
field() { awk -F: -v u="$1" '$1 == u { print $2 }' "$H/etc/shadow"; }
verbs() { sed -n 's#.*bench\.sh \([a-z]*\) .*#\1#p' "$FAKE/ssh" | tr '\n' ' '; }
# No secret in any argument, on the computer or on the hub, in a remote
# command or in what the terminal showed.
nosecret() {
	_all=$(cat "$FAKE/argv" "$FAKE/sshargv" "$FAKE/ssh" "$FAKE/hubargv" 2>/dev/null)$OUT
	for _s in SECRET-TOKEN TUNNEL-SECRET stockpw stockroot $(sed -n 's/^[a-z]*_password=//p' "$(D)/passwords" 2>/dev/null); do
		case $_all in *"$_s"*) no "$1: a secret is in an argument or the output" ;; esac
	done
	ok
}
hubsum() { (cd "$H" && find . -type f ! -path './tmp/*' ! -name 'resets.log' -exec cksum {} + | sort | cksum); }
# A whole run, for the cases that start from a prepared hub.
prepared() {
	fresh
	paired
	printf 'stockpw\n\n' >"$IN"
	run new 10.0.0.5
	[ "$RC" = 0 ] || no "set-up for the next case failed: $(printf '%s' "$OUT" | tail -n 2)"
	L=$(label)
}

echo "new on a stock hub: every step, the files, no secret shown"
fresh
paired
# the installer's own settings, the last line without its end
printf '# mine begin\nHost other\n  User me' >"$W/config.before"
mkdir -p "$HOMEDIR/ssh"
cp "$W/config.before" "$HOMEDIR/ssh/config"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
good "new ends well"
L=$(label)
is "state" "$(state)" "step2 step3 step4 step5 step6 step7a step7 step8 step9 "
is "the hub's calls, in order" "$(verbs)" "place pwcheck setpw confirm broker seed repair checks pwcheck "
is "the passwords file is closed" "$(ls -l "$(D)/passwords" | cut -c1-10)" "-rw-------"
is "the sheet is closed" "$(ls -l "$(D)/handover-sheet.md" | cut -c1-10)" "-rw-------"
has "the sheet has the hub's password" "$(cat "$(D)/handover-sheet.md")" "| $(pw hub_password) |"
is "passwords: 20 characters" "$(pw hub_password | tr -d '\n' | wc -c | tr -d ' ')" 20
case $(pw hub_password)$(pw root_password)$(pw broker_password) in *[lIO01o]*) no "a character that is easy to misread" ;; *) ok ;; esac
is "the file was there before a password was set" "$(sort -u "$FAKE/file-at-set" | tr '\n' ' ')" "yes "
printf '%s\n' "$(pw hub_password)" | ZD_ROOT=$H "$W/hubbin/pwok" && ok || no "the hub user's password is not the file's"
case $(field root) in '$5$'*) ok ;; *) no "root's field is not SHA-256" ;; esac
if [ "$(field root)" != "$(stockfield stockroot)" ]; then ok; else no "root still has the stock password"; fi
is "the other lines of the password file are untouched" "$(grep -c . "$H/etc/shadow")" 3
is "the key is the hub's" "$(cat "$H/mnt/misc/factory/authorized_keys")" "$(cat "$HOMEDIR/keys/$L.pub")"
is "the token is on the hub, closed" "$(ls -l "$H/opt/zigbee2mqtt/../zigdash-tunnel/token" | cut -c1-10)" "-rw-------"
has "the token on the hub is the tunnel's" "$(cat "$H/opt/zigdash-tunnel/token")" "TUNNEL-SECRET-t0001"
is "the program is on the hub" "$(sha256sum <"$H/opt/bin/cloudflared" | cut -d' ' -f1)" "$PSUM"
is "record: the package's sum" "$(rec package_sha256)" "$(sha256sum <"$H/mnt/user/.factory-seed/zigdash-tunnel_1_riscv64.ipk" | cut -d' ' -f1)"
is "record: baseline" "$(rec baseline_stamp)" "20261207_120000"
is "record: devices" "$(rec devices)" 1
has "record: the house's lines" "$(rec at_the_house_1)" "homes install"
is "the hub's host key is saved" "$(cat "$(D)/known_hosts")" "zd-hub ssh-ed25519 HOSTKEY"
has "the SSH settings have this hub's block" "$(cat "$HOMEDIR/ssh/config")" "Host $L"
has "and still the installer's own" "$(cat "$HOMEDIR/ssh/config")" "Host other"
grep -qx '  User me' "$HOMEDIR/ssh/config" && grep -qx "# zigdash $L begin" "$HOMEDIR/ssh/config" && ok || no "the block ran into the installer's last line"
grep -q -- '-F /dev/null' "$FAKE/sshargv" && ! grep -qv -- '-F /dev/null' "$FAKE/sshargv" && ok || no "an ssh call read the installer's own settings"
is "nothing is left in the hub's temporary folder" "$(ls "$H/tmp" | wc -l | tr -d ' ')" 0
nosecret "new"
is "three passwords were looked for" "$(sed -n 's/^[a-z]*_password=//p' "$(D)/passwords" | wc -l | tr -d ' ')" 3
hasnt "the hostname is not shown" "$OUT" "$(rec host | cut -d. -f1)"
has "it says what is left by hand" "$OUT" "restore drill"
# the stock password is gone, and passwords are off altogether
grep -q '^bench password: sudo .*bench.sh confirm ' "$FAKE/ssh" && ok || no "the confirm did not come through a password sign-in"
has "all checks passed" "$OUT" "ok    SSH is key-only in the hub's settings"
hasnt "no check failed" "$OUT" "FAIL"

echo "check on the prepared hub: passes, changes nothing"
before=$(hubsum)
: >"$FAKE/calls"
: >"$FAKE/ssh"
: >"$IN"
run check "$L"
good "check passes"
is "the hub is as it was" "$(hubsum)" "$before"
is "no call that changes the account" "$(grep -v '^GET \|^UNSIGNED' "$FAKE/calls" | wc -l | tr -d ' ')" 0
is "two calls on the hub" "$(verbs)" "checks pwcheck "
is "all through the tunnel" "$(grep -c '^bench' "$FAKE/ssh")" 0
has "it says the passwords are still there" "$OUT" "prepare-hub.sh done $L"
is "17 lines, all ok" "$(printf '%s\n' "$OUT" | grep -c '^ok ')" 17
has "the passwords are compared with the file" "$OUT" "ok    the hub's passwords are the ones in the passwords file"
nosecret "check"

echo "check: each thing that is wrong is named"
chk() { # what to break, the line that must fail
	prepared
	eval "$1"
	: >"$IN"
	run check "$L"
	bad "check must fail: $2"
	has "named" "$OUT" "FAIL  $2"
	is "only that one: $2" "$(printf '%s\n' "$OUT" | grep -c '^FAIL')" "${3:-1}"
}
chk ': >"$FAKE/open"' "an unsigned request is sent to the Access sign-in"
chk 'tw "s[\"apps\"][0][\"session_duration\"]=\"24h\""' "the application, the routes and the DNS record are as written"
chk 'tw "s[\"tunnels\"][0][\"connections\"].append({\"id\":\"c9\",\"client_id\":\"two\"})"' "the tunnel shows exactly one connector"
chk 'tw "s[\"tunnels\"][0][\"connections\"]=[]"' "the tunnel shows exactly one connector"
chk 'rm "$H/.running-zigbee2mqtt"' "Zigbee2MQTT is running"
chk 'echo "info: Forming from config" >>"$H/var/log/zigbee2mqtt.log"' "its log says the network matches the config"
chk 'echo "{\"type\":\"EndDevice\"}" >>"$H/opt/zigbee2mqtt/data/database.db"' "the device count is the bench's (1)"
chk 'rm "$H/opt/zigdash-tunnel/cutoff.sh"' "cutoff.sh is on the hub"
chk ': >"$H/.running-factory-reset-button"' "the reset button's service is stopped and out of the boot"
chk 'echo " factory-reset-button | default" >>"$H/.runlevel"' "the reset button's service is stopped and out of the boot"
chk 'echo more >>"$H/mnt/user/.factory-seed/zigdash-tunnel_1_riscv64.ipk"' "the reset package is the one build.sh printed"
chk 'echo x >"$H/mnt/user/.factory-seed/zigdash-tunnel_2_riscv64.ipk"' "the reset package is the one build.sh printed"
chk 'rm "$H/mnt/user/.factory-backup/zigdash-baseline.tar.xz"' "the baseline lists its files"
chk 'echo "password required pam_unix.so use_authtok" >"$H/etc/pam.d/system-auth"' "the passwd rule is the repaired one"
chk 'rm "$H/etc/conf.d/zigbee2mqtt"' "the library line is in Zigbee2MQTT's service settings"
chk 'rm "$FAKE/broker-set"' "the broker refuses a connection without a login"
# the key refused: the sign-in fails, and nothing on the hub is read
chk ': >"$FAKE/keyfail"' "a sign-in through the tunnel with the hub's key"
is "no call on the hub without the key" "$(verbs)" "place pwcheck setpw confirm broker seed repair checks pwcheck "
# passwords taken again: the probe and the hub's own line both say so
chk ': >"$H/etc/ssh/sshd_config"' "the hub offers the key only" 2
# the hub's passwords are no longer the file's (someone changed them by hand)
chk 'sed -i.bak "s/^root_password=.*/root_password=another/" "$(D)/passwords"' "the hub's passwords are the ones in the passwords file"
chk 'rm "$H/etc/pam.d/system-auth"' "the passwd rule is the repaired one"

echo "refused before anything is changed"
refuse() { # what to arrange, the message
	fresh
	eval "$1"
	printf '%s\n\n' "${3:-stockpw}" >"$IN"
	run new "${4:-10.0.0.5}"
	bad "new must refuse: $2"
	has "says why" "$OUT" "$2"
	is "no hub folder: $2" "$(label)" ""
	is "no call that changes the account: $2" "$(grep -v '^GET ' "$FAKE/calls" 2>/dev/null | wc -l | tr -d ' ')" 0
	is "nothing run as root: $2" "$(verbs)" ""
}
refuse 'echo VERSION_ID=1.0.3 >"$H/etc/os-release"' "OS version is not one these scripts were proven on"
refuse 'mkdir -p "$H/opt/zigdash-tunnel"' "already prepared"
refuse 'echo x86_64 >"$FAKE/cpu"' "not built for this hub's CPU"
refuse ': >"$FAKE/clockoff"' "clock is more than two minutes off"
refuse ':' "does not take the stock sign-in" wrongpw
refuse ': >"$FAKE/noscan"' "no hub answers at that address"
refuse ':' "does not look like a hub's address" stockpw '10.0.0.5;id'
refuse 'echo changed >>"$W/program.other"; sed -i.bak "s#^PROGRAM=.*#PROGRAM=$W/program.other#" "$HOMEDIR/settings"' "not the one PROGRAM_SHA256 names"
refuse 'tw "s[\"alerts\"]=[]"' "no tunnel health notification"

echo "step 4: a program that is not the build expected is not placed"
fresh
paired
printf 'stockpw\n\n' >"$IN"
# the hub's own check: the computer's copy is right, the hub reads another sum
: >"$FAKE/badsum"
run new 10.0.0.5
bad "new must stop"
has "step 4 named" "$OUT" "step 4"
if [ ! -e "$H/opt/bin/cloudflared" ] && [ ! -e "$H/mnt/misc/factory/authorized_keys" ]; then ok; else no "something was placed"; fi
is "state stops at 3" "$(state)" "step2 step3 "
is "the folder on the hub is gone" "$(ls "$H/tmp" | wc -l | tr -d ' ')" 0

echo "step 5: a hash that is not SHA-256 changes nothing; resume keeps the file and takes the stock password for sudo"
fresh
paired
: >"$FAKE/des"
orig=$(cat "$H/etc/shadow")
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop at step 5"
has "says why" "$OUT" "SHA-256"
is "state stops at 4" "$(state)" "step2 step3 step4 "
is "the password file on the hub is untouched" "$(cat "$H/etc/shadow")" "$orig"
is "the passwords file was there first" "$(sort -u "$FAKE/file-at-set" | tr '\n' ' ')" "yes "
sum1=$(cksum <"$(D)/passwords")
rm "$FAKE/des"
: >"$FAKE/ssh"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
good "resume finishes"
has "it asked for the stock password" "$OUT" "stock password"
is "the same passwords file" "$(cksum <"$(D)/passwords")" "$sum1"
is "finished steps are not done again" "$(verbs)" "pwcheck setpw confirm broker seed repair checks pwcheck "
nosecret "resume after a stop in step 5"
grep -q '^bench publickey: sudo -S -k' "$FAKE/ssh" && ok || no "resume after step 4 should sign in with the key"

echo "step 5: sudo fails with the new password: the hub puts the old fields back"
fresh
paired
: >"$FAKE/nosudo-new"
orig=$(cat "$H/etc/shadow")
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
has "says the hub puts them back" "$OUT" "puts the old passwords back"
is "no folder with the passwords is left on the hub" "$(ls "$H/tmp" | wc -l | tr -d ' ')" 0
nosecret "a failed step 5"
if [ "$(cat "$H/etc/shadow")" != "$orig" ]; then ok; else no "the new fields should be in place for now"; fi
sleep 7
is "the old fields are back" "$(cat "$H/etc/shadow")" "$orig"
if [ -e "$H/run/zd-pw.old" ]; then no "the saved fields were left behind"; else ok; fi
rm "$FAKE/nosudo-new"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
good "resume then finishes"
printf '%s\n' "$(pw hub_password)" | ZD_ROOT=$H "$W/hubbin/pwok" && ok || no "the password is not the file's after resume"

echo "step 5: resumed while the hub still waits for the confirm: the passwords are kept, not put back"
fresh
paired
FAKE_PW_WAIT=6
export FAKE_PW_WAIT
: >"$FAKE/nosudo-new"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
rm "$FAKE/nosudo-new"
if [ -e "$H/run/zd-pw.old" ]; then ok; else no "the test is too slow: the hub has already put the old fields back"; fi
: >"$FAKE/ssh"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
good "resume finishes"
grep -q '^bench password: sudo .*bench.sh confirm ' "$FAKE/ssh" && ok || no "on a key resume the confirm did not come through a password sign-in"
if grep -q '^bench publickey: sudo .*bench.sh confirm ' "$FAKE/ssh"; then no "the confirm came through the key"; else ok; fi
sleep 7
printf '%s\n' "$(pw hub_password)" | ZD_ROOT=$H "$W/hubbin/pwok" && ok || no "the hub put the old password back after a finished run"
if [ "$(field root)" != "$(stockfield stockroot)" ]; then ok; else no "root has the stock password after a finished run"; fi
: >"$IN"
run check "$(label)"
good "check agrees"
unset FAKE_PW_WAIT

echo "step 5: the drill of a --step run"
fresh
paired
rm "$HOMEDIR/drills"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "without a drill on this OS version a plain run stops at step 5"
has "says to use --step" "$OUT" "resume --step"
is "nothing was set" "$(sed -n 's#.*bench\.sh \(setpw\) .*#\1#p' "$FAKE/ssh")" ""
fresh
paired
rm "$HOMEDIR/drills"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" new --step 10.0.0.5 2>&1 <"$IN")
RC=$?
good "new --step finishes"
has "the drill passed" "$OUT" "the drill passed"
has "recorded" "$(rec drill)" "passed"
has "and for the OS version" "$(cat "$HOMEDIR/drills")" "1.0.2 passed"
is "set twice, confirmed once" "$(verbs)" "place pwcheck setpw pwcheck setpw confirm broker seed repair checks pwcheck "
printf '%s\n' "$(pw hub_password)" | ZD_ROOT=$H "$W/hubbin/pwok" && ok || no "after the drill the password is not the file's"
fresh
paired
rm "$HOMEDIR/drills"
: >"$FAKE/nowatch"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" new --step 10.0.0.5 2>&1 <"$IN")
RC=$?
bad "a hub whose way back does not run stops the drill"
has "says so" "$OUT" "THE DRILL FAILED"
is "step 5 is not marked" "$(state)" "step2 step3 step4 "
is "the failure is recorded" "$(rec drill)" "failed"
has "it says what state the hub is in" "$OUT" "live and not confirmed"
if [ ! -e "$HOMEDIR/drills" ]; then ok; else no "a pass was written"; fi
rm "$FAKE/nowatch"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
run resume --step "$(label)"
bad "resume does not go round a failed drill"
has "says so again" "$OUT" "THE DRILL FAILED"
is "still not marked" "$(state)" "step2 step3 step4 "
run resume "$(label)"
bad "nor does a plain resume"
# the run is stopped during the drill's wait and resumed at once: the
# drill still runs on the hub, so nothing is decided
fresh
paired
rm "$HOMEDIR/drills"
FAKE_PW_WAIT=15
export FAKE_PW_WAIT
printf '#!/bin/sh\n[ "$1" = 6 ] && kill "$PPID"\nexec /bin/sleep "$@"\n' >"$W/bin/sleep"
chmod +x "$W/bin/sleep"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" new --step 10.0.0.5 2>&1 <"$IN")
RC=$?
rm "$W/bin/sleep"
bad "the run was stopped in the wait"
has "the drill was begun" "$(rec drill)" "started "
printf '\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
run resume --step "$(label)"
bad "resumed at once: it stops"
has "and says nothing is decided" "$OUT" "nothing is decided"
hasnt "not that the drill failed" "$OUT" "THE DRILL FAILED"
has "still only begun" "$(rec drill)" "started "
has "it says how long" "$OUT" " seconds: prepare-hub.sh resume --step"
sleep 16
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=10 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" resume --step "$(label)" 2>&1 <"$IN")
RC=$?
good "after the hub's time is up it drills again and finishes"
has "the drill passed" "$OUT" "the drill passed"
unset FAKE_PW_WAIT
# the hub's time is long over and the new passwords are still live: failed
fresh
paired
rm "$HOMEDIR/drills"
: >"$FAKE/nowatch"
printf '#!/bin/sh\n[ "$1" = 6 ] && kill "$PPID"\nexec /bin/sleep "$@"\n' >"$W/bin/sleep"
chmod +x "$W/bin/sleep"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" new --step 10.0.0.5 2>&1 <"$IN")
rm "$W/bin/sleep"
sed -i.bak 's/^drill=started .*/drill=started 1000/' "$(D)/record"
printf '\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
run resume --step "$(label)"
bad "long after the drill began, matching passwords are a failed drill"
has "says so" "$OUT" "THE DRILL FAILED"
is "recorded" "$(rec drill)" "failed"
# a record without the OS version is not drilled or set
fresh
paired
: >"$FAKE/des"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
rm "$FAKE/des"
grep -v '^os=' "$(D)/record" >"$(D)/record.new"
mv "$(D)/record.new" "$(D)/record"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
bad "a record with no OS version stops step 5"
has "says why" "$OUT" "no OS version"
# a failed drill stays failed when another hub has passed since
fresh
paired
: >"$FAKE/des"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
rm "$FAKE/des"
echo "drill=failed" >>"$(D)/record"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
bad "a failed drill stops the hub although the OS version has a pass"
has "says so" "$OUT" "THE DRILL FAILED"

# the hub cannot be read after the wait: nothing is decided
fresh
paired
rm "$HOMEDIR/drills"
printf '#!/bin/sh\n[ "$1" = 6 ] && : >"$FAKE/down"\nexec /bin/sleep "$@"\n' >"$W/bin/sleep"
chmod +x "$W/bin/sleep"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" new --step 10.0.0.5 2>&1 <"$IN")
RC=$?
rm "$W/bin/sleep" "$FAKE/down"
bad "a hub that does not answer after the wait stops the run"
has "says the result is unknown" "$OUT" "could not be read"
hasnt "and does not say the drill failed" "$OUT" "THE DRILL FAILED"
has "not recorded as failed" "$(rec drill)" "started "
printf 'stockpw\n\n\n\n\n\n\n\n\n\n\n' >"$IN"
OUT=$(PATH="$W/bin:$PATH" ZD_HOME=$HOMEDIR ZD_KEYS=$HOMEDIR/keys ZD_SEED_DIR=$W/seed ZD_DRILL_WAIT=6 \
	ZD_SSH_CONFIG=$HOMEDIR/ssh/config ZD_TOKEN_FILE=$W/token ZD_CONNECT_WAIT=0 sh "$SCRIPT" resume --step "$(label)" 2>&1 <"$IN")
RC=$?
good "resume --step drills again and finishes"
has "the drill passed this time" "$OUT" "the drill passed"

echo "step 2: a stop at the key keeps the hub's address"
fresh
paired
: >"$FAKE/nopass"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "a key without a passphrase stops new"
is "the address is in the record" "$(rec addr)" "10.0.0.5"
rm "$FAKE/nopass"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
good "resume goes on to the hub and finishes"
is "all steps" "$(state)" "step2 step3 step4 step5 step6 step7a step7 step8 step9 "

echo "step 5: set and confirmed but not marked: resume does not set again"
fresh
paired
: >"$FAKE/buildfail"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "stopped at step 7"
grep -v '^step[56]$' "$(D)/state" >"$(D)/state.new"
mv "$(D)/state.new" "$(D)/state"
f1=$(field smlight)
rm "$FAKE/buildfail"
: >"$FAKE/ssh"
printf '\n' >"$IN"
run resume "$(label)"
good "resume finishes"
is "the field was not written again" "$(sed -n 's#.*bench\.sh \(setpw\) .*#\1#p' "$FAKE/ssh")" ""
hasnt "no stock password was asked for" "$OUT" "stock password"
[ -n "$f1" ] && ok

echo "step 6: an open broker, Zigbee2MQTT offline, no device"
fresh
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "an open broker stops step 6"
has "says so" "$OUT" "without a login"
is "state stops at 5" "$(state)" "step2 step3 step4 step5 "
: >"$FAKE/broker-set"
printf '\n' >"$IN"
run resume "$(label)"
bad "no device stops step 6"
has "says so" "$OUT" "no device is paired"
echo '{"type":"Router"}' >>"$H/opt/zigbee2mqtt/data/database.db"
rm "$H/.running-zigbee2mqtt"
printf '\n' >"$IN"
run resume "$(label)"
bad "Zigbee2MQTT offline stops step 6"
has "says so" "$OUT" "not online"
: >"$H/.running-zigbee2mqtt"
: >"$IN"
run resume "$(label)"
bad "no Enter at the pause stops the run"
has "says how to go on" "$OUT" "stopped at the pause"
printf '\n' >"$IN"
run resume "$(label)"
good "then it finishes"

echo "step 7: a refusal by build.sh"
fresh
paired
: >"$FAKE/buildfail"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
has "step 7 named" "$OUT" "step 7"
has "the script's own line is shown" "$OUT" "invented refusal"
is "state: begun, not done" "$(state)" "step2 step3 step4 step5 step6 step7a "

echo "step 8: the key is refused while the password still works: repair.sh is not run"
fresh
paired
: >"$FAKE/keyfail"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
has "says repair.sh was not run" "$OUT" "repair.sh was NOT run"
if [ ! -e "$H/mnt/misc/factory/resets.log" ]; then ok; else no "repair.sh ran"; fi
is "passwords still sign in" "$(cat "$H/etc/ssh/sshd_config")" ""
is "state stops at 7" "$(state)" "step2 step3 step4 step5 step6 step7a step7 "
rm "$FAKE/keyfail"
: >"$FAKE/ssh"
: >"$IN"
run resume "$(label)"
good "resume finishes"
is "only what was left" "$(verbs)" "repair checks pwcheck "

echo "step 8: a FAILED line from repair.sh stops the run"
fresh
paired
: >"$FAKE/repairfail"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
has "the line is shown" "$OUT" "block 1 tunnel: FAILED"
is "state stops at 7" "$(state)" "step2 step3 step4 step5 step6 step7a step7 "

echo "step 9: a failed check stops the run before the sheet"
fresh
paired
: >"$FAKE/open"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
bad "new must stop"
has "step 9 named" "$OUT" "step 9: a check failed"
if [ ! -e "$(D)/handover-sheet.md" ]; then ok; else no "a sheet was written"; fi

echo "remove after a stop at each step: the account, the key and the SSH settings are cleared"
for stop in 'GET token' des open-broker buildfail keyfail; do
	fresh
	paired
	mkdir -p "$HOMEDIR/ssh"
	cp "$W/config.before" "$HOMEDIR/ssh/config"
	case $stop in
	'GET token') echo 'GET /token[?]' >"$FAKE/fail" ;;
	open-broker) rm "$FAKE/broker-set" ;;
	*) : >"$FAKE/$stop" ;;
	esac
	printf 'stockpw\n\n' >"$IN"
	run new 10.0.0.5
	bad "$stop: new must stop"
	is "$stop: one of each in the account" "$(counts)" "1 1 1"
	L=$(label)
	printf 'yes\n' >"$IN"
	run remove "$L"
	good "$stop: remove"
	is "$stop: the account is empty" "$(counts)" "0 0 0"
	is "$stop: the SSH settings are as before" "$(cat "$HOMEDIR/ssh/config")" "$(cat "$W/config.before")"
	if [ ! -e "$HOMEDIR/keys/$L" ] && [ ! -e "$(D)/passwords" ] && [ ! -e "$(D)/known_hosts" ]; then ok; else no "$stop: a key, the passwords or the host key is left"; fi
	case $stop in
	buildfail | keyfail) has "$stop: it asks about cutoff.sh" "$OUT" "Was cutoff.sh run" ;;
	*) hasnt "$stop: it does not ask about cutoff.sh" "$OUT" "Was cutoff.sh run" ;;
	esac
done

echo "remove of a prepared hub: refused while it is on the tunnel; after the cut-off, only on yes"
prepared
printf 'yes\n' >"$IN"
: >"$FAKE/calls"
run remove "$L"
bad "a hub on its tunnel is not removed"
is "no call that deletes" "$(grep -c '^DELETE\|^PUT' "$FAKE/calls")" 0
tw 's["tunnels"][0]["connections"]=[]'
printf 'no\n' >"$IN"
run remove "$L"
bad "no means no"
is "still there" "$(counts)" "1 1 1"
printf 'yes\n' >"$IN"
run remove "$L"
good "yes removes"
is "the account is empty" "$(counts)" "0 0 0"
hasnt "this hub's block is out of the SSH settings" "$(cat "$HOMEDIR/ssh/config")" "$L"

echo "remove: a linked SSH settings file stays a link"
fresh
paired
: >"$FAKE/des"
mkdir -p "$HOMEDIR/ssh" "$HOMEDIR/dot"
printf 'Host other\n' >"$HOMEDIR/dot/config"
ln -s "$HOMEDIR/dot/config" "$HOMEDIR/ssh/config"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
: >"$IN"
run remove "$(label)"
good "remove"
if [ -L "$HOMEDIR/ssh/config" ]; then ok; else no "the link was replaced by a file"; fi
is "and holds the installer's own lines only" "$(cat "$HOMEDIR/dot/config")" "Host other"
is "nothing else is left beside it" "$(ls "$HOMEDIR/dot" | tr '\n' ' ')" "config "
has "it says the hub needs a reset" "$OUT" "factory-reset it"

echo "done: only with the password, only when finished"
prepared
printf 'wrong\n' >"$IN"
run done "$L"
bad "a wrong password deletes nothing"
if [ -f "$(D)/passwords" ] && [ -f "$(D)/handover-sheet.md" ]; then ok; else no "something was deleted"; fi
p=$(pw hub_password)
printf '%s\n' "$p" >"$IN"
run "done" "$L"
good "the right one"
if [ ! -e "$(D)/passwords" ] && [ ! -e "$(D)/handover-sheet.md" ]; then ok; else no "a file is left"; fi
hasnt "the password is not shown" "$OUT" "$p"
run "done" "$L"
bad "a second done has nothing to delete"
# check afterwards asks for the password for sudo
printf '%s\n' "$p" >"$IN"
run check "$L"
good "check after done"
has "it asked for the password" "$OUT" "password (for sudo)"
hasnt "and no longer says the files are there" "$OUT" "prepare-hub.sh done"
printf 'wrong\n' >"$IN"
run check "$L"
bad "check with a wrong sudo password fails"
fresh
paired
: >"$FAKE/keyfail"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
printf '%s\n' "$(pw hub_password)" >"$IN"
run "done" "$(label)"
bad "done on an unfinished hub is refused"
if [ -f "$(D)/passwords" ]; then ok; else no "the passwords were deleted"; fi

echo "--step waits after every step"
fresh
paired
printf 'stockpw\n' >"$IN"
run new --step 10.0.0.5
bad "with no Enter it stops"
has "after step 2" "$OUT" "stopped after step 2"
is "nothing in the account yet" "$(counts)" "0 0 0"
printf '\n\n\n\n\n\n\n\n\n\n' >"$IN"
: >"$FAKE/ssh"
run resume --step "$(label)"
bad "the stock password is asked for again, and an empty one is refused"
printf 'stockpw\n\n\n\n\n\n\n\n\n\n' >"$IN"
run resume --step "$(label)"
good "with the Enters it finishes"
has "it waited" "$OUT" "step 8 is done. Enter to go on."

echo "a hub whose host key is not the saved one is not signed in to"
fresh
paired
: >"$FAKE/des"
printf 'stockpw\n\n' >"$IN"
run new 10.0.0.5
rm "$FAKE/des"
echo "zd-hub ssh-ed25519 ANOTHER" >"$(D)/known_hosts"
: >"$FAKE/ssh"
printf 'stockpw\n\n' >"$IN"
run resume "$(label)"
bad "resume must stop"
has "says it is the host key" "$OUT" "host key is not the one saved"
is "no command ran on the hub" "$(wc -l <"$FAKE/ssh" | tr -d ' ')" 0

echo "usage"
fresh
for a in "check" "done" "new a b" "audit x" "check --step hub-aaaaaa" "new --step a b"; do
	# shellcheck disable=SC2086
	run $a
	bad "'$a' must be refused"
done
run check hub-aaaaaa
bad "check of an unknown hub"
is "no hub was contacted" "$(wc -l <"$FAKE/ssh" | tr -d ' ')" 0

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
