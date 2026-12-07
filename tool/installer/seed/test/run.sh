#!/bin/sh
# Tests for repair.sh, baseline.sh and build.sh against a made-up hub
# under a scratch folder. Everything here is invented: no real key, name
# or address. Needs root, GNU tar, xz and ar; test/docker.sh gives that.
#
#   sh test/run.sh

set -u
SEED_DIR=$(cd "$(dirname "$0")/.." && pwd)
TOP=$(mktemp -d)
trap 'rm -rf "$TOP"' EXIT
PASS=0
FAIL=0

ok() {
	PASS=$((PASS + 1))
}
no() {
	FAIL=$((FAIL + 1))
	echo "FAIL: $*"
}
# t <what> <command...>: passes when the command succeeds.
t() {
	_w=$1
	shift
	if "$@" >/dev/null 2>&1; then ok; else no "$_w"; fi
}
# f <what> <command...>: passes when the command fails.
f() {
	_w=$1
	shift
	if "$@" >/dev/null 2>&1; then no "$_w"; else ok; fi
}
has() {
	grep -qF -- "$2" "$1"
}
mode() {
	ls -ld "$1" | cut -c1-10
}

# ---- stubs for what only a hub has ---------------------------------------
STUBS=$TOP/stubs
mkdir -p "$STUBS"
cat >"$STUBS/rc-service" <<'EOF'
#!/bin/sh
echo "rc-service $*" >>"$ZD_CALLS"
if [ "$2" = status ]; then
	[ -f "$ZD_ROOT/.running-$1" ]
	exit $?
fi
[ "$2" = stop ] && exit "${RC_STOP_RC:-0}"
exit 0
EOF
cat >"$STUBS/rc-update" <<'EOF'
#!/bin/sh
echo "rc-update $*" >>"$ZD_CALLS"
EOF
cat >"$STUBS/sshd" <<'EOF'
#!/bin/sh
echo "sshd $*" >>"$ZD_CALLS"
[ "${SSHD_RC:-0}" = 0 ] || echo "invented sshd complaint" >&2
exit "${SSHD_RC:-0}"
EOF
cat >"$STUBS/chown" <<'EOF'
#!/bin/sh
echo "chown $*" >>"$ZD_CALLS"
case "$1" in mosquitto*) exit "${CHOWN_MOSQUITTO_RC:-0}" ;; esac
case "$2" in 1000:*) exit "${CHOWN_USER_RC:-0}" ;; esac
exit 0
EOF
cat >"$STUBS/pkill" <<'EOF'
#!/bin/sh
echo "pkill $*" >>"$ZD_CALLS"
exit 0
EOF
cat >"$STUBS/pgrep" <<'EOF'
#!/bin/sh
echo "pgrep $*" >>"$ZD_CALLS"
exit "${PGREP_RC:-1}"
EOF
cat >"$STUBS/date" <<'EOF'
#!/bin/sh
if [ -n "${FAKE_YEAR:-}" ] && [ "${1:-}" = +%Y ]; then
	echo "$FAKE_YEAR"
	exit 0
fi
for d in /usr/bin /bin; do
	[ -x "$d/date" ] && exec "$d/date" "$@"
done
EOF
# What "opkg -o <root> --nodeps install <ipk>" does: files only, the
# control files beside the status file, no script run.
cat >"$STUBS/opkg" <<'EOF'
#!/bin/sh
echo "opkg $*" >>"$ZD_CALLS"
root=
ipk=
while [ $# -gt 0 ]; do
	case $1 in
	-o) root=$2; shift ;;
	-f) shift ;;
	install) ipk=$2; shift ;;
	esac
	shift
done
[ -n "$root" ] && [ -f "$ipk" ] || exit 1
d=$(mktemp -d) || exit 1
(cd "$d" && ar x "$ipk") || exit 1
[ "$(cat "$d/debian-binary")" = 2.0 ] || exit 1
tar -xJf "$d/data.tar.xz" -C "$root" || exit 1
mkdir -p "$root/var/lib/opkg/info" "$d/c"
tar -xzf "$d/control.tar.gz" -C "$d/c" || exit 1
for x in "$d"/c/*; do
	n=$(basename "$x")
	[ "$n" = control ] || cp -p "$x" "$root/var/lib/opkg/info/zigdash-tunnel.$n"
done
printf 'Package: zigdash-tunnel\nStatus: install ok unpacked\n' >"$root/var/lib/opkg/status"
rm -rf "$d"
EOF
chmod 755 "$STUBS"/*
PATH=$STUBS:$PATH
export PATH

# ---- a made-up hub ---------------------------------------------------------
KEY="1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16"
N=0
R=
newroot() {
	N=$((N + 1))
	R=$TOP/r$N
	ZD_ROOT=$R
	ZD_CALLS=$R/.calls
	export ZD_ROOT ZD_CALLS
	unset SSHD_RC CHOWN_MOSQUITTO_RC CHOWN_USER_RC FAKE_YEAR RC_STOP_RC PGREP_RC MK_FC
	mkdir -p "$R/etc/ssh" "$R/etc/mosquitto" "$R/etc/init.d" "$R/mnt/misc/factory" \
		"$R/mnt/user/.factory-backup" "$R/mnt/user/.factory-seed" "$R/mnt/user/ssh" \
		"$R/opt/bin" "$R/opt/zigdash-tunnel/etc" "$R/var/lib/opkg/info" "$R/run"
	: >"$ZD_CALLS"
	# After a reset: the stock passwords, stock sshd, an open broker.
	cat >"$R/etc/shadow" <<'EOF'
root:$5$stockroot$AAAA:19000:0:99999:7:::
daemon:*:19000:0:99999:7:::
mosquitto:*:19000:0:99999:7:::
smlight:$5$stockuser$BBBB:19000:0:99999:7:::
EOF
	chmod 600 "$R/etc/shadow"
	printf 'PermitRootLogin yes\nSubsystem sftp /usr/libexec/sftp-server\n' >"$R/etc/ssh/sshd_config"
	printf '# stock\n#listener\n' >"$R/etc/mosquitto/mosquitto.conf"
	echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIinvented installer' >"$R/mnt/misc/factory/authorized_keys"
	echo hostkey >"$R/mnt/user/ssh/ssh_host_ed25519_key"
	echo hostpub >"$R/mnt/user/ssh/ssh_host_ed25519_key.pub"
	chmod 600 "$R/mnt/user/ssh/ssh_host_ed25519_key"
	# What the package unpacked.
	printf '#!/bin/sh\n' >"$R/opt/bin/cloudflared"
	chmod 755 "$R/opt/bin/cloudflared"
	echo invented-token-value >"$R/opt/zigdash-tunnel/token"
	cp "$SEED_DIR/zigdash-tunnel.openrc" "$R/var/lib/opkg/info/zigdash-tunnel.openrc"
	printf 'root:$5$custroot$CCCC\nsmlight:$y$j9T$custuser$DDDD\n' >"$R/opt/zigdash-tunnel/etc/shadow.keep"
	printf 'listener 1883 0.0.0.0\nallow_anonymous false\npassword_file /var/lib/mosquitto/passwd\n' \
		>"$R/opt/zigdash-tunnel/etc/mosquitto.conf"
	echo 'z2m:$7$101$inventedhash' >"$R/opt/zigdash-tunnel/etc/mosquitto.passwd"
}

# mkdata <folder> <key form> <devices 0|1> <home id> <pin> <tag>
mkdata() {
	_d=$1/opt/zigbee2mqtt/data
	mkdir -p "$_d/zigdash-restore-previous/old"
	{
		echo 'mqtt:'
		echo '  server: mqtt://localhost:1883'
		echo 'advanced:'
		case $2 in
		block)
			echo '  network_key:'
			for _n in $KEY; do echo "    - $_n"; done
			;;
		inline) echo '  network_key: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]' ;;
		other)
			echo '  network_key:'
			for _n in $KEY; do echo "    - 9$_n"; done
			;;
		generate) echo '  network_key: GENERATE' ;;
		esac
		echo '  pan_id: 6754'
	} >"$_d/configuration.yaml"
	echo '{"id":1,"type":"Coordinator","ieeeAddr":"0x01"}' >"$_d/database.db"
	[ "$3" = 1 ] && echo '{"id":2,"type":"Router","ieeeAddr":"0x02"}' >>"$_d/database.db"
	if [ -n "${MK_FC:-}" ]; then
		printf '{"metadata": {"version": 1}, "network_key": {"key": "aa", "sequence_number": 0, "frame_counter": %s}, "devices": []}\n' "$MK_FC" >"$_d/coordinator_backup.json"
	else
		echo '{}' >"$_d/coordinator_backup.json"
	fi
	echo '{}' >"$_d/zigdash-restore-previous/old/coordinator_backup.json"
	[ -n "$4" ] && printf '{"url":"mqtts://x","homeId":"%s","username":"u","password":"p","key":"k"}' "$4" >"$_d/zigdash-remote.json"
	[ -n "$5" ] && printf '{"pin":"%s"}' "$5" >"$_d/zigdash-gates.json"
	echo "$6" >"$_d/state.json"
	return 0
}
# mkbackup <name stamp> <key form> <devices> <home> <pin> <tag> [prefix]
mkbackup() {
	_t=$TOP/mk.$$
	rm -rf "$_t"
	mkdir -p "$_t"
	mkdata "$_t" "$2" "$3" "$4" "$5" "$6"
	echo '{}' >"$_t/metadata.json"
	tar -cJf "$R/mnt/user/.factory-backup/backup-$1.tar.xz" -C "$_t" "${7:-}opt/zigbee2mqtt/data" metadata.json
	rm -rf "$_t"
}
# mkbaseline <stamp> <key form> <home> <pin>
mkbaseline() {
	_t=$TOP/mk.$$
	rm -rf "$_t"
	mkdir -p "$_t"
	mkdata "$_t" "$2" 1 "$3" "$4" baseline
	echo "$1" >"$_t/zigdash-baseline.stamp"
	tar -cJf "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" -C "$_t" zigdash-baseline.stamp opt/zigbee2mqtt/data
	rm -rf "$_t"
}
reset_run() {
	sh "$SEED_DIR/repair.sh" configure >"$R/.out" 2>&1
}
hand_run() {
	sh "$SEED_DIR/repair.sh" >"$R/.out" 2>&1
}
D() {
	echo "$R/opt/zigbee2mqtt/data"
}
LOG() {
	echo "$R/mnt/misc/factory/resets.log"
}
clean_restore() {
	[ -f "$(D)/configuration.yaml" ] && [ ! -e "$(D)/configuration.yaml.zigdash-part" ] &&
		! ls -d "$R"/opt/zigbee2mqtt/.zigdash-restore.* >/dev/null 2>&1
}

# ---- the key reader --------------------------------------------------------
newroot
mkdata "$TOP/k1" block 1 "" "" x
mkdata "$TOP/k2" inline 1 "" "" x
mkdata "$TOP/k3" generate 1 "" "" x
mkdata "$TOP/k4" other 1 "" "" x
want=1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16
k() { sh "$SEED_DIR/repair.sh" netkey <"$TOP/$1/opt/zigbee2mqtt/data/configuration.yaml"; }
[ "$(k k1)" = "$want" ] && ok || no "key: block list"
[ "$(k k2)" = "$want" ] && ok || no "key: inline list"
[ "$(k k3)" = generate ] && ok || no "key: GENERATE read as a word"
[ "$(k k4)" != "$want" ] && [ -n "$(k k4)" ] && ok || no "key: another key differs"
[ -z "$(printf 'advanced:\n  pan_id: 1\n' | sh "$SEED_DIR/repair.sh" netkey)" ] && ok || no "key: none"
[ "$(printf '  network_key: # set below\n    - 1 # one\n\n    - 2\n  pan_id: 3\n    - 4\n' | sh "$SEED_DIR/repair.sh" netkey)" = 1,2 ] && ok || no "key: comments and end of list"

# ---- 1: the newest reset backup is valid ----------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261205_100000 block 1 home1 2222 older
mkbackup 20261206_100000 block 1 home1 3333 newest
reset_run
t "1 exit 0" [ $? -eq 0 ]
t "1 restored" clean_restore
t "1 from the newest" has "$(D)/state.json" newest
t "1 newest pin" has "$(D)/zigdash-gates.json" 3333
t "1 sub-folder came too" [ -f "$(D)/zigdash-restore-previous/old/coordinator_backup.json" ]
t "1 owner set" has "$ZD_CALLS" "chown -R 1000:1000"
t "1 log names it" has "$(LOG)" "restored from backup-20261206_100000.tar.xz"
t "1 library path" has "$R/etc/conf.d/zigbee2mqtt" "export LD_LIBRARY_PATH=/opt/lib"
t "1 log has a reset line" has "$(LOG)" " reset start"

# ---- 2: the newest is an empty hub, an older one is valid ------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261205_100000 block 1 home1 2222 older
mkbackup 20261206_100000 other 0 "" "" empty
reset_run
t "2 restored" clean_restore
t "2 from the older" has "$(D)/state.json" older

# ---- 3: the newest is a new network with devices: not this Home's ----------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261205_100000 inline 1 home1 2222 older
mkbackup 20261206_100000 other 1 home1 9999 strange
reset_run
t "3 from the older (inline key matches)" has "$(D)/state.json" older

# ---- 3c: a valid backup from before the baseline is not the first choice ----
newroot
mkbaseline 20261205_100000 block home1 5555
mkbackup 20261202_100000 block 1 home1 2222 before-baseline
mkbackup 19700101_000300 block 1 home1 3333 no-clock
mkbackup 20261206_100000 generate 0 home1 6666 empty
reset_run
t "3c baseline used, not the older backup" has "$(D)/state.json" baseline
t "3c newest pin over it" has "$(D)/zigdash-gates.json" 6666

# ---- 3d: a baseline with no stamp is used itself -----------------------------
newroot
_t=$TOP/ns
mkdir -p "$_t"
mkdata "$_t" block 1 home1 5555 baseline
tar -cJf "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" -C "$_t" opt/zigbee2mqtt/data
mkbackup 20261202_100000 block 1 home1 2222 unknown-age
mkbackup old block 1 home1 3333 odd-name
reset_run
t "3d baseline used" has "$(D)/state.json" baseline
t "3d baseline pin kept" has "$(D)/zigdash-gates.json" 5555

# ---- 3b: same key but no device paired ------------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 0 home1 2222 nodevices
reset_run
t "3b baseline used" has "$(D)/state.json" baseline

# ---- 4: none valid: the baseline, with the newer app files ------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261205_100000 generate 0 home1 2222 empty1
mkbackup 20261206_100000 generate 0 home1 3333 empty2
reset_run
t "4 restored" clean_restore
t "4 baseline data" has "$(D)/state.json" baseline
t "4 device list is the baseline's" has "$(D)/database.db" Router
t "4 network key is the Home's" [ "$(sh "$SEED_DIR/repair.sh" netkey <"$(D)/configuration.yaml")" = "$want" ]
t "4 newest pin over it" has "$(D)/zigdash-gates.json" 3333
t "4 log says baseline" has "$(LOG)" "restored from the baseline copy with 2 app files from backup-20261206_100000.tar.xz"
t "4 baseline still there" [ -f "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" ]

# ---- 4b: an empty app file in the backup does not replace the baseline's ----
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 generate 0 home1 "" empty
_t=$TOP/e4b
mkdir -p "$_t"
mkdata "$_t" generate 0 home1 "" empty
: >"$_t/opt/zigbee2mqtt/data/zigdash-gates.json"
tar -cJf "$R/mnt/user/.factory-backup/backup-20261206_100000.tar.xz" -C "$_t" opt/zigbee2mqtt/data
reset_run
t "4b baseline pin kept over an empty file" has "$(D)/zigdash-gates.json" 1111
t "4b one app file taken" has "$(LOG)" "with 1 app files"

# ---- 5: app files of another Home are not taken ----------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 generate 0 home2 3333 empty
reset_run
t "5 baseline pin kept" has "$(D)/zigdash-gates.json" 1111
f "5 log names no app files" has "$(LOG)" "app files"

# ---- 6: a backup named 1970 is not newer than the baseline -----------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 19700101_000512 generate 0 home1 3333 empty
reset_run
t "6 baseline pin kept" has "$(D)/zigdash-gates.json" 1111

# ---- 7: a backup older than the baseline is not taken ----------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261130_235959 generate 0 home1 3333 empty
mkbackup 20261201_100000 generate 0 home1 4444 same-second
reset_run
t "7 baseline pin kept" has "$(D)/zigdash-gates.json" 1111

# ---- 7b: no Home id in the baseline: nothing laid over ----------------------
newroot
mkbaseline 20261201_100000 block "" 1111
mkbackup 20261206_100000 generate 0 home1 3333 empty
reset_run
t "7b baseline pin kept" has "$(D)/zigdash-gates.json" 1111

# ---- 8: a cut-short backup is passed over -----------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261205_100000 block 1 home1 2222 older
mkbackup 20261206_100000 block 1 home1 3333 newest
b=$R/mnt/user/.factory-backup/backup-20261206_100000.tar.xz
head -c 300 /dev/urandom >>"$TOP/pad"
mkdir -p "$TOP/big/opt/zigbee2mqtt/data"
mkdata "$TOP/big" block 1 home1 3333 newest
head -c 400000 /dev/urandom >"$TOP/big/opt/zigbee2mqtt/data/zz-large.bin"
tar -cJf "$TOP/big.tar.xz" -C "$TOP/big" opt/zigbee2mqtt/data
size=$(wc -c <"$TOP/big.tar.xz")
head -c $((size / 2)) "$TOP/big.tar.xz" >"$b"
reset_run
t "8 restored" clean_restore
t "8 from the older" has "$(D)/state.json" older
f "8 nothing of the broken one left" [ -e "$(D)/zz-large.bin" ]

# ---- 8b: member names that start with ./ -----------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 dotted ./
reset_run
t "8b restored" has "$(D)/state.json" dotted

# ---- 9: data already there: untouched ---------------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
mkdata "$R" generate 0 "" "" live
reset_run
t "9 untouched" has "$(D)/state.json" live
t "9 log says so" has "$(LOG)" "already there, untouched"
t "9 library path still written" [ -f "$R/etc/conf.d/zigbee2mqtt" ]

# ---- 10: a restore cut short, then run again --------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
mkdir -p "$(D)" "$R/opt/zigbee2mqtt/.zigdash-restore.999/a"
echo half >"$(D)/configuration.yaml.zigdash-part"
echo half >"$(D)/state.json"
reset_run
t "10 restored" clean_restore
t "10 from the backup" has "$(D)/state.json" newest
t "10 the half one is set aside, not lost" sh -c "grep -q half '$R'/opt/zigbee2mqtt/data.before-restore.*/state.json"
reset_run
t "10 a third run changes nothing" has "$(D)/state.json" newest

# ---- 11: no baseline: nothing restored, no library path ---------------------
newroot
mkbackup 20261206_100000 block 1 home1 3333 newest
reset_run
t "11 exit 0" [ $? -eq 0 ]
f "11 no data" [ -e "$(D)/configuration.yaml" ]
f "11 no library path" [ -e "$R/etc/conf.d/zigbee2mqtt" ]
t "11 log: failed" has "$(LOG)" "block 4 data: FAILED"
t "11 log: left out" has "$(LOG)" "block 5 libpath: left out"
t "11 tunnel still done" has "$(LOG)" "block 1 tunnel: ok"

# ---- 12: a baseline without a real key --------------------------------------
newroot
mkbaseline 20261201_100000 generate home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
reset_run
f "12 no data" [ -e "$(D)/configuration.yaml" ]
f "12 no scratch folder left" sh -c "ls -d '$R'/opt/zigbee2mqtt/.zigdash-restore.*"

# ---- 13: a broken baseline, no valid backup ---------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
bl=$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz
mkdir -p "$TOP/bb/opt/zigbee2mqtt/data"
mkdata "$TOP/bb" block 1 home1 1111 baseline
head -c 400000 /dev/urandom >"$TOP/bb/opt/zigbee2mqtt/data/zz-large.bin"
echo 20261201_100000 >"$TOP/bb/zigdash-baseline.stamp"
tar -cJf "$TOP/bb.tar.xz" -C "$TOP/bb" zigdash-baseline.stamp opt/zigbee2mqtt/data
size=$(wc -c <"$TOP/bb.tar.xz")
head -c $((size / 2)) "$TOP/bb.tar.xz" >"$bl"
reset_run
t "13 exit 0" [ $? -eq 0 ]
f "13 no data" [ -e "$(D)/configuration.yaml" ]
f "13 no scratch folder left" sh -c "ls -d '$R'/opt/zigbee2mqtt/.zigdash-restore.*"
f "13 no library path" [ -e "$R/etc/conf.d/zigbee2mqtt" ]

# ---- libpath alone, and unknown arguments ----------------------------------------
newroot
sh "$SEED_DIR/repair.sh" libpath >"$R/.out" 2>&1
t "lp exit 0" [ $? -eq 0 ]
t "lp the library line is there" grep -q '^export LD_LIBRARY_PATH=/opt/lib' "$R/etc/conf.d/zigbee2mqtt"
t "lp log: block 5" has "$(LOG)" "block 5 libpath: ok"
f "lp no other block ran" has "$(LOG)" "block 1"
f "lp sshd is left alone" has "$(LOG)" "sshd"
sh "$SEED_DIR/repair.sh" libpath >"$R/.out" 2>&1
t "lp twice: one line" [ "$(grep -c '^export LD_LIBRARY_PATH' "$R/etc/conf.d/zigbee2mqtt")" = 1 ]
newroot
sh "$SEED_DIR/repair.sh" libpaht >"$R/.out" 2>&1
t "unknown argument: exit 2" [ $? -eq 2 ]
t "unknown argument: says so" has "$R/.out" "unknown argument"
f "unknown argument: nothing logged" [ -s "$R/mnt/misc/factory/resets.log" ]
f "unknown argument: no library path" [ -e "$R/etc/conf.d/zigbee2mqtt" ]

# ---- recover: a new network was formed ------------------------------------------
recover_run() {
	sh "$SEED_DIR/repair.sh" recover "$@" >"$R/.out" 2>&1
}
FC() {
	tr -d '\n' <"$(D)/coordinator_backup.json" | sed -n 's/.*"frame_counter": *\([0-9]*\).*/\1/p'
}
ASIDE() {
	ls -d "$R"/opt/zigbee2mqtt/data.before-recover.* 2>/dev/null | head -n 1
}
# A hub whose Zigbee2MQTT formed a new network: another key, no devices.
newnet() {
	mkdata "$R" other 0 "${1:-}" "${2:-}" newnet
}
ago() {
	date -d "@$(($(date +%s) - $1))" +%Y%m%d_%H%M%S
}

# r1: the baseline, three days old, raised by three million.
newroot
MK_FC=5000
mkbaseline "$(ago $((2 * 86400 + 82800)))" block home1 1111
unset MK_FC
newnet
recover_run
t "r1 exit 0" [ $? -eq 0 ]
t "r1 restored" clean_restore
t "r1 the Home's key" [ "$(sh "$SEED_DIR/repair.sh" netkey <"$(D)/configuration.yaml")" = "$want" ]
t "r1 counter raised a million a day" [ "$(FC)" = 3005000 ]
t "r1 the rest of the file kept" has "$(D)/coordinator_backup.json" '"sequence_number": 0'
t "r1 stopped first" has "$ZD_CALLS" "rc-service zigbee2mqtt stop"
t "r1 started after" [ "$(grep -n 'zigbee2mqtt st' "$ZD_CALLS" | tail -n 1 | cut -d: -f2)" = "rc-service zigbee2mqtt start" ]
t "r1 old folder set aside" has "$(ASIDE)/state.json" newnet
t "r1 log names both numbers" has "$(LOG)" "frame counter 5000 raised to 3005000"
t "r1 log says recover" has "$(LOG)" " recover start"
t "r1 library path" has "$R/etc/conf.d/zigbee2mqtt" "LD_LIBRARY_PATH"
t "r1 no password or broker block" [ "$(grep -c 'block [23]' "$(LOG)")" = 0 ]

# r2: under a day old: one million. An amount given is used as it is.
newroot
MK_FC=7
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
recover_run
t "r2 one day's worth" [ "$(FC)" = 1000007 ]
newroot
MK_FC=7
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
recover_run 250
t "r2 the amount given" [ "$(FC)" = 257 ]

# r3: a later reset backup of the Home is the source, dated by its name;
# the baseline's older counter is not used.
newroot
MK_FC=100
mkbaseline "$(ago $((10 * 86400)))" block home1 1111
MK_FC=900000
mkbackup "$(ago $((86400 + 3600)))" block 1 home1 2222 frombackup
unset MK_FC
newnet
recover_run
t "r3 from the backup" has "$(D)/state.json" frombackup
t "r3 its counter, two days" [ "$(FC)" = 2900000 ]

# r4: the folder set aside is the same Home with newer app files: kept.
newroot
MK_FC=1
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet home1 9999
recover_run
t "r4 the newer PIN kept" has "$(D)/zigdash-gates.json" 9999
t "r4 log says so" has "$(LOG)" "app files from the folder set aside"
newroot
MK_FC=1
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet home2 9999
recover_run
t "r4 another Home's files are not" has "$(D)/zigdash-gates.json" 1111

# r5: refusals leave the hub as it was, Zigbee2MQTT stopped.
same_as_before() {
	[ -z "$(ASIDE)" ] && has "$(D)/state.json" newnet && ! ls -d "$R"/opt/zigbee2mqtt/.zigdash-restore.* >/dev/null 2>&1
}
newroot
mkbaseline "$(ago 3600)" block home1 1111
newnet
recover_run
t "r5 no counter in the copy: exit 1" [ $? -eq 1 ]
t "r5 no counter: as before" same_as_before
t "r5 no counter: said" has "$(LOG)" "no coordinator backup with one frame counter"
f "r5 no counter: not started" has "$ZD_CALLS" "rc-service zigbee2mqtt start"
t "r5 no counter: log says put back" has "$(LOG)" "back as it was"

newroot
MK_FC=3999999999
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
recover_run
t "r5 past the limit: exit 1" [ $? -eq 1 ]
t "r5 past the limit: as before" same_as_before

newroot
MK_FC=5
mkbaseline 20261201_100000 block home1 1111
unset MK_FC
newnet
FAKE_YEAR=1970
export FAKE_YEAR
recover_run
t "r5 wrong clock: exit 1" [ $? -eq 1 ]
t "r5 wrong clock: as before" same_as_before
recover_run 2000000
t "r5 wrong clock, amount given: done" [ "$(FC)" = 2000005 ]
unset FAKE_YEAR

newroot
MK_FC=5
_t=$TOP/mk.$$
rm -rf "$_t"
mkdir -p "$_t"
mkdata "$_t" block 1 home1 1111 baseline
tar -cJf "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" -C "$_t" opt/zigbee2mqtt/data
rm -rf "$_t"
unset MK_FC
newnet
recover_run
t "r5 a copy with no date: exit 1" [ $? -eq 1 ]
t "r5 a copy with no date: as before" same_as_before

newroot
MK_FC=5
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
PGREP_RC=0
ZD_STOP_WAIT=1
export PGREP_RC ZD_STOP_WAIT
recover_run 1000
t "r5 still running: exit 1" [ $? -eq 1 ]
unset PGREP_RC ZD_STOP_WAIT
t "r5 still running: folder untouched" same_as_before
t "r5 still running: said" has "$(LOG)" "Zigbee2MQTT did not stop"
t "r5 still running: looked for the program" has "$ZD_CALLS" "pgrep -f [/]opt/bin/zigbee2mqtt"
f "r5 still running: not started" has "$ZD_CALLS" "rc-service zigbee2mqtt start"

newroot
MK_FC=5
mkbaseline "$(date -d "@$(($(date +%s) + 172800))" +%Y%m%d_%H%M%S)" block home1 1111
unset MK_FC
newnet
recover_run
t "r5 a copy dated after now: exit 1" [ $? -eq 1 ]
t "r5 a copy dated after now: as before" same_as_before

# The newest reset backup has no counter: an older one, or the baseline, is used.
newroot
MK_FC=600
mkbaseline "$(ago $((5 * 86400)))" block home1 1111
unset MK_FC
mkbackup "$(ago 7200)" block 1 home1 2222 nocounter
newnet
recover_run
t "r5b falls back past a backup with no counter: exit 0" [ $? -eq 0 ]
t "r5b from the baseline" has "$(D)/state.json" baseline
t "r5b its counter, six days" [ "$(FC)" = 6000600 ]

# Ten digits are a valid amount; the limit is the counter's, not the digits'.
newroot
MK_FC=5
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
recover_run 1000000000
t "r5c a ten-digit amount" [ "$(FC)" = 1000000005 ]
newroot
MK_FC=5
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
recover_run 4000000000
t "r5c an amount past the limit: exit 1" [ $? -eq 1 ]
t "r5c an amount past the limit: as before" same_as_before

# No data folder at all, and a refusal: said plainly.
newroot
mkbaseline "$(ago 3600)" block home1 1111
recover_run
t "r5d nothing there, refused: exit 1" [ $? -eq 1 ]
t "r5d said" has "$(LOG)" "there was no data folder"

newroot
newnet
recover_run
t "r5 no baseline: exit 1" [ $? -eq 1 ]
t "r5 no baseline: as before" same_as_before
f "r5 no baseline: not even stopped" has "$ZD_CALLS" "rc-service zigbee2mqtt stop"

newroot
MK_FC=5
mkbaseline "$(ago 3600)" block home1 1111
unset MK_FC
newnet
for bad in 0 012 abc -5 12345678901 1.5; do
	recover_run "$bad"
	t "r5 amount $bad refused" [ $? -eq 1 ]
done
t "r5 bad amounts: as before" same_as_before

# r6: two counters in the file: refused, not guessed.
newroot
_t=$TOP/mk.$$
rm -rf "$_t"
mkdir -p "$_t"
mkdata "$_t" block 1 home1 1111 baseline
echo '{"network_key": {"frame_counter": 5}, "x": {"frame_counter": 6}}' >"$_t/opt/zigbee2mqtt/data/coordinator_backup.json"
ago 3600 >"$_t/zigdash-baseline.stamp"
tar -cJf "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" -C "$_t" zigdash-baseline.stamp opt/zigbee2mqtt/data
rm -rf "$_t"
newnet
recover_run
t "r6 two counters: exit 1" [ $? -eq 1 ]
t "r6 two counters: as before" same_as_before

# r7: a reset never touches the counter.
newroot
MK_FC=42
mkbaseline 20261201_100000 block home1 1111
unset MK_FC
reset_run
t "r7 a reset leaves the counter" [ "$(FC)" = 42 ]

# ---- block 1 -----------------------------------------------------------------
newroot
reset_run
t "b1 service file" cmp "$R/etc/init.d/zigdash-tunnel" "$SEED_DIR/zigdash-tunnel.openrc"
t "b1 service file mode" [ "$(mode "$R/etc/init.d/zigdash-tunnel")" = -rwxr-xr-x ]
t "b1 registered" has "$ZD_CALLS" "rc-update add zigdash-tunnel default"
f "b1 not started from here after a reset" has "$ZD_CALLS" "rc-service zigdash-tunnel start"
t "b1 reset button out of the runlevel" has "$ZD_CALLS" "rc-update del factory-reset-button default"
t "b1 reset button stopped" has "$ZD_CALLS" "rc-service factory-reset-button stop"

newroot
rm "$R/opt/bin/cloudflared" "$R/var/lib/opkg/info/zigdash-tunnel.openrc"
cp "$SEED_DIR/zigdash-tunnel.openrc" "$R/opt/zigdash-tunnel/"
reset_run
t "b1 service file from the package's folder" [ -f "$R/etc/init.d/zigdash-tunnel" ]
t "b1 missing program is logged" has "$(LOG)" "the program is missing"
t "b1 failure logged" has "$(LOG)" "block 1 tunnel: FAILED"
t "b1 the next blocks still ran" has "$(LOG)" "block 2 password: ok"

# ---- block 2: passwords --------------------------------------------------------
newroot
reset_run
t "pw root's hash back" has "$R/etc/shadow" 'root:$5$custroot$CCCC:19000:0:99999:7:::'
t "pw user's hash back" has "$R/etc/shadow" 'smlight:$y$j9T$custuser$DDDD:19000:0:99999:7:::'
t "pw other lines kept" has "$R/etc/shadow" 'mosquitto:*:19000:0:99999:7:::'
t "pw four lines" [ "$(wc -l <"$R/etc/shadow")" -eq 4 ]
t "pw mode kept" [ "$(mode "$R/etc/shadow")" = -rw------- ]
f "pw stock hash gone" has "$R/etc/shadow" stockuser
f "pw no temp file left" sh -c "ls '$R'/etc/shadow.zigdash.*"

for bad in 'smlight:' 'smlight:$5$a:b' 'smlight:plain' 'smlight' ''; do
	newroot
	printf '%s\n' "$bad" >"$R/opt/zigdash-tunnel/etc/shadow.keep"
	cp "$R/etc/shadow" "$TOP/shadow.before"
	reset_run
	t "pw bad saved line '$bad': unchanged" cmp "$R/etc/shadow" "$TOP/shadow.before"
	t "pw bad saved line '$bad': logged" has "$(LOG)" "block 2 password: FAILED"
	t "pw bad saved line '$bad': sshd block still ran" has "$(LOG)" "block 2 sshd: ok"
done

# A locked root is put back locked, not left on its stock password.
newroot
printf 'root:!\nsmlight:$5$custuser$DDDD\n' >"$R/opt/zigdash-tunnel/etc/shadow.keep"
reset_run
t "pw locked root stays locked" has "$R/etc/shadow" 'root:!:19000:0:99999:7:::'
f "pw locked root: stock hash gone" has "$R/etc/shadow" stockroot

newroot
printf 'ghost:$5$x$y\n' >"$R/opt/zigdash-tunnel/etc/shadow.keep"
cp "$R/etc/shadow" "$TOP/shadow.before"
reset_run
t "pw unknown user: unchanged" cmp "$R/etc/shadow" "$TOP/shadow.before"

# ---- block 2: the hub's password tool ---------------------------------------------
pam() { echo "$R/etc/pam.d/system-auth"; }
mkpam() {
	mkdir -p "$R/etc/pam.d"
	printf 'auth      required    pam_unix.so nullok\naccount   required    pam_unix.so\npassword  required    pam_unix.so shadow nullok%s\nsession   required    pam_unix.so\n' "$1" >"$(pam)"
}
newroot
mkpam " use_authtok"
mkbaseline 20261201_100000 block home1 1111
reset_run
f "pam the word is gone" has "$(pam)" use_authtok
t "pam the line is exactly the rest" grep -qx "password  required    pam_unix.so shadow nullok" "$(pam)"
t "pam four lines still" [ "$(wc -l <"$(pam)")" -eq 4 ]
t "pam other lines kept" has "$(pam)" "auth      required    pam_unix.so nullok"
t "pam logged" has "$(LOG)" "passwd works now"
t "pam block ok" has "$(LOG)" "block 2 passwdtool: ok"
cp "$(pam)" "$TOP/pam.1"
reset_run
t "pam a second run changes nothing" cmp -s "$(pam)" "$TOP/pam.1"

newroot
mkpam " use_authtok"
hand_run
f "pam a hand run fixes it too" has "$(pam)" use_authtok

# Rules of another shape (a module before pam_unix sets the password): untouched.
newroot
mkpam " use_authtok"
sed -i 's/^password/password  requisite   pam_pwquality.so\npassword/' "$(pam)"
cp "$(pam)" "$TOP/pam.2"
reset_run
t "pam two password lines: untouched" cmp -s "$(pam)" "$TOP/pam.2"

# The optional "-password" form and an indented rule count as rules too.
newroot
mkpam " use_authtok"
sed -i 's/^password/-password requisite   pam_pwquality.so\npassword/' "$(pam)"
cp "$(pam)" "$TOP/pam.2"
reset_run
t "pam a -password line before: untouched" cmp -s "$(pam)" "$TOP/pam.2"
newroot
mkpam " use_authtok"
sed -i 's/^password/  password requisite   pam_pwquality.so\npassword/' "$(pam)"
cp "$(pam)" "$TOP/pam.2"
reset_run
t "pam an indented password line before: untouched" cmp -s "$(pam)" "$TOP/pam.2"

# The word in the middle of the line: only it goes.
newroot
mkpam " use_authtok sha512"
reset_run
t "pam mid-line: the options around it kept" grep -qx "password  required    pam_unix.so shadow nullok sha512" "$(pam)"

# A longer word that starts the same is not the word.
newroot
mkpam " use_authtok_x"
cp "$(pam)" "$TOP/pam.2"
reset_run
t "pam a longer word: untouched" cmp -s "$(pam)" "$TOP/pam.2"

# No password rule at all.
newroot
mkpam " use_authtok"
sed -i '/^password/d' "$(pam)"
cp "$(pam)" "$TOP/pam.2"
reset_run
t "pam no password rule: untouched" cmp -s "$(pam)" "$TOP/pam.2"

# After a fix: nothing left beside the rules, and the next block ran.
newroot
mkpam " use_authtok"
reset_run
t "pam no scratch file left" sh -c "! ls '$R'/etc/pam.d/*.zigdash.* >/dev/null 2>&1"
t "pam the sshd block still ran" has "$(LOG)" "block 2 sshd: ok"

newroot
mkpam ""
cp "$(pam)" "$TOP/pam.3"
reset_run
t "pam already right: untouched" cmp -s "$(pam)" "$TOP/pam.3"
f "pam already right: no log line" has "$(LOG)" "passwd works now"

newroot
reset_run
t "pam no rules file: block ok" has "$(LOG)" "block 2 passwdtool: ok"

# ---- block 2: sshd -------------------------------------------------------------
newroot
sleep 300 &
sleeper=$!
echo "$sleeper" >"$R/run/sshd.pid"
reset_run
t "ssh first line is ours" [ "$(head -n 1 "$R/etc/ssh/sshd_config")" = "# zigdash-installer begin" ]
t "ssh passwords off" [ "$(sed -n 2p "$R/etc/ssh/sshd_config")" = "PasswordAuthentication no" ]
t "ssh keyboard off" [ "$(sed -n 3p "$R/etc/ssh/sshd_config")" = "KbdInteractiveAuthentication no" ]
t "ssh stock lines kept" has "$R/etc/ssh/sshd_config" "PermitRootLogin yes"
t "ssh checked with the saved host key" has "$ZD_CALLS" "-h $R/mnt/user/ssh/ssh_host_ed25519_key"
sleep 1
f "ssh running sshd told to read again" kill -0 "$sleeper"
kill "$sleeper" 2>/dev/null
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.once"
reset_run
t "ssh second run adds nothing" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.once"

newroot
: >"$R/mnt/misc/factory/authorized_keys"
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
reset_run
t "ssh empty key file: unchanged" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
t "ssh empty key file: logged" has "$(LOG)" "no installer key"

newroot
echo '# only a comment' >"$R/mnt/misc/factory/authorized_keys"
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
reset_run
t "ssh key file with no key: unchanged" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"

newroot
echo '# ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIinvented switched-off' >"$R/mnt/misc/factory/authorized_keys"
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
reset_run
t "ssh a commented-out key is no key: unchanged" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"

newroot
echo 'restrict,pty ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIinvented with-options' >"$R/mnt/misc/factory/authorized_keys"
reset_run
t "ssh a key with options counts" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"

newroot
rm "$R/mnt/misc/factory/authorized_keys"
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
reset_run
t "ssh no key file: unchanged" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"

newroot
SSHD_RC=1
export SSHD_RC
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
reset_run
t "ssh check fails: unchanged" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
t "ssh check fails: logged" has "$(LOG)" "block 2 sshd: FAILED"
t "ssh check fails: the reason is logged" has "$(LOG)" "invented sshd complaint"
f "ssh check fails: no temp file" sh -c "ls '$R'/etc/ssh/sshd_config.zigdash.*"
t "ssh check fails: broker block still ran" has "$(LOG)" "block 3 broker: ok"
unset SSHD_RC

# ---- block 3: broker -----------------------------------------------------------
newroot
: >"$R/.running-mosquitto"
reset_run
t "br settings back" cmp "$R/etc/mosquitto/mosquitto.conf" "$R/opt/zigdash-tunnel/etc/mosquitto.conf"
t "br stock settings kept beside" has "$R/etc/mosquitto/mosquitto.conf.stock" "# stock"
t "br password file back" cmp "$R/var/lib/mosquitto/passwd" "$R/opt/zigdash-tunnel/etc/mosquitto.passwd"
t "br password file mode" [ "$(mode "$R/var/lib/mosquitto/passwd")" = -rw------- ]
t "br password file owner" has "$ZD_CALLS" "chown mosquitto:mosquitto $R/var/lib/mosquitto/passwd.zigdash."
t "br restarted" has "$ZD_CALLS" "rc-service mosquitto restart"
: >"$ZD_CALLS"
reset_run
f "br second run: no restart" has "$ZD_CALLS" "rc-service mosquitto restart"

newroot
reset_run
f "br not running: not started" has "$ZD_CALLS" "rc-service mosquitto restart"

newroot
printf 'listener 1883\nallow_anonymous true\npassword_file /var/lib/mosquitto/passwd\n' >"$R/opt/zigdash-tunnel/etc/mosquitto.conf"
reset_run
t "br open saved settings refused" has "$R/etc/mosquitto/mosquitto.conf" "# stock"
t "br refused: logged" has "$(LOG)" "block 3 broker: FAILED"

newroot
printf 'allow_anonymous false\npassword_file /var/lib/mosquitto/passwd\nallow_anonymous true\n' >"$R/opt/zigdash-tunnel/etc/mosquitto.conf"
reset_run
t "br settings that open it again lower down refused" has "$R/etc/mosquitto/mosquitto.conf" "# stock"

newroot
echo 'z2m:plaintext' >"$R/opt/zigdash-tunnel/etc/mosquitto.passwd"
reset_run
t "br unhashed saved password refused" has "$R/etc/mosquitto/mosquitto.conf" "# stock"

# A command in the middle of a block fails: the block stops, the rest run.
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
CHOWN_MOSQUITTO_RC=1
export CHOWN_MOSQUITTO_RC
reset_run
t "iso exit 0" [ $? -eq 0 ]
t "iso broker failed" has "$(LOG)" "block 3 broker: FAILED"
t "iso settings not half-applied" has "$R/etc/mosquitto/mosquitto.conf" "# stock"
f "iso no password file left behind" sh -c "ls '$R'/var/lib/mosquitto/passwd*"
t "iso data block still ran" has "$(D)/state.json" newest
t "iso library path still written" [ -f "$R/etc/conf.d/zigbee2mqtt" ]
unset CHOWN_MOSQUITTO_RC

# A command with no check of its own fails in the middle of a block (the
# data cannot be given to the hub's user): the block must stop there, not
# carry on and put the data in place.
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
CHOWN_USER_RC=1
export CHOWN_USER_RC
reset_run
t "stop exit 0" [ $? -eq 0 ]
f "stop data not put in place" [ -e "$(D)/configuration.yaml" ]
t "stop logged" has "$(LOG)" "block 4 data: FAILED"
f "stop no library path" [ -e "$R/etc/conf.d/zigbee2mqtt" ]
f "stop no scratch folder left" sh -c "ls -d '$R'/opt/zigbee2mqtt/.zigdash-restore.*"
unset CHOWN_USER_RC
reset_run
t "stop the next run finishes it" clean_restore

# ---- a hand run on a running hub -----------------------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
cp "$R/etc/shadow" "$TOP/shadow.before"
hand_run
t "hand exit 0" [ $? -eq 0 ]
t "hand passwords left alone" cmp "$R/etc/shadow" "$TOP/shadow.before"
t "hand broker left alone" has "$R/etc/mosquitto/mosquitto.conf" "# stock"
t "hand key-only applied" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"
t "hand data restored" has "$(D)/state.json" newest
t "hand log says manual" has "$(LOG)" " manual start"
t "hand tunnel started" has "$ZD_CALLS" "rc-service zigdash-tunnel start"

# The service file build.sh refreshed wins over an older one opkg kept.
newroot
echo '# older' >"$R/var/lib/opkg/info/zigdash-tunnel.openrc"
cp "$SEED_DIR/zigdash-tunnel.openrc" "$R/opt/zigdash-tunnel/"
hand_run
t "hand newer service file wins" cmp "$R/etc/init.d/zigdash-tunnel" "$SEED_DIR/zigdash-tunnel.openrc"

# ---- the log --------------------------------------------------------------------
newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
: >"$R/.running-mosquitto"
sleep 300 &
sleeper=$!
echo "$sleeper" >"$R/run/sshd.pid"
rm -rf "$R/mnt/misc/factory"
: >"$R/mnt/misc/factory"
reset_run
t "log cannot be written: exit 0" [ $? -eq 0 ]
t "log cannot be written: passwords done" has "$R/etc/shadow" custuser
t "log cannot be written: broker restarted" has "$ZD_CALLS" "rc-service mosquitto restart"
t "log cannot be written: data back" clean_restore
t "log cannot be written: library path written" has "$R/etc/conf.d/zigbee2mqtt" LD_LIBRARY_PATH
t "log cannot be written: lines still go to stdout" has "$R/.out" "block 5 libpath: ok"
f "log cannot be written: nothing failed" has "$R/.out" FAILED
kill "$sleeper" 2>/dev/null

# The log's folder is there but the log cannot be opened: sshd is still
# told to read its settings again.
newroot
sleep 300 &
sleeper=$!
echo "$sleeper" >"$R/run/sshd.pid"
mkdir "$(LOG)"
reset_run
t "log is a folder: key-only applied" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"
sleep 1
f "log is a folder: sshd told to read again" kill -0 "$sleeper"
kill "$sleeper" 2>/dev/null

newroot
i=0
while [ $i -lt 500 ]; do
	echo "old line $i"
	i=$((i + 1))
done >"$(LOG)"
reset_run
t "log is kept short" [ "$(wc -l <"$(LOG)")" -le 400 ]
t "log keeps the newest lines" has "$(LOG)" " reset end"

newroot
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
reset_run
reset_run
t "twice: one library line" [ "$(grep -c LD_LIBRARY_PATH= "$R/etc/conf.d/zigbee2mqtt")" -eq 1 ]
t "twice: one marker" [ "$(grep -c 'zigdash-installer begin' "$R/etc/ssh/sshd_config")" -eq 1 ]
f "twice: nothing failed" has "$(LOG)" FAILED
t "repair.sh holds no test secret" sh -c "! grep -qE 'custuser|invented' '$SEED_DIR/repair.sh'"

# ---- baseline.sh -----------------------------------------------------------------
newroot
mkdata "$R" block 1 home1 1111 live
mkdir -p "$(D)/log"
echo noise >"$(D)/log/z.log"
out=$(sh "$SEED_DIR/baseline.sh" 2>&1)
t "bl exit 0" [ $? -eq 0 ]
bl=$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz
t "bl file mode" [ "$(mode "$bl")" = -rw------- ]
tar -tJf "$bl" >"$TOP/bl.list" 2>/dev/null
t "bl stamp inside" grep -qx zigdash-baseline.stamp "$TOP/bl.list"
t "bl settings inside" grep -qx opt/zigbee2mqtt/data/configuration.yaml "$TOP/bl.list"
t "bl app files inside" grep -qx opt/zigbee2mqtt/data/zigdash-gates.json "$TOP/bl.list"
f "bl logs left out" grep -q data/log/ "$TOP/bl.list"
t "bl stamp form" sh -c "tar -xJOf '$bl' zigdash-baseline.stamp | grep -qE '^[0-9]{8}_[0-9]{6}\$'"
t "bl prints the stamp" sh -c "echo '$out' | grep -q '^stamp '"
f "bl prints no key" sh -c "echo '$out' | grep -q '1,2,3'"
f "bl no scratch folder left" sh -c "ls -d '$R'/mnt/user/.factory-backup/.zigdash-baseline.*"
# ... and repair.sh restores from the file baseline.sh made.
rm -rf "$R/opt/zigbee2mqtt"
reset_run
t "bl repair restores from it" has "$(D)/state.json" live
t "bl restored key" [ "$(sh "$SEED_DIR/repair.sh" netkey <"$(D)/configuration.yaml")" = "$want" ]

newroot
mkdata "$R" generate 1 home1 1111 live
f "bl refuses a hub with no network" sh "$SEED_DIR/baseline.sh"
f "bl refused: no file" [ -e "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" ]
newroot
mkdata "$R" block 0 home1 1111 live
f "bl refuses a hub with no device" sh "$SEED_DIR/baseline.sh"
newroot
mkdata "$R" block 1 home1 1111 live
FAKE_YEAR=1970
export FAKE_YEAR
f "bl refuses a wrong clock" sh "$SEED_DIR/baseline.sh"
unset FAKE_YEAR
newroot
mkdata "$R" block 1 home1 1111 live
echo keep-me >"$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz"
rm "$(D)/database.db"
f "bl refuses a folder that is not whole" sh "$SEED_DIR/baseline.sh"
t "bl refused: the old copy is kept" has "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" keep-me

# ---- build.sh ----------------------------------------------------------------------
live_hub() {
	newroot
	# A hub in service: the customer's passwords, a broker with a login.
	cat >"$R/etc/shadow" <<'EOF'
root:$5$liveroot$EEEE:19000:0:99999:7:::
daemon:*:19000:0:99999:7:::
mosquitto:*:19000:0:99999:7:::
smlight:$5$liveuser$FFFF:19000:0:99999:7:::
EOF
	printf '# stock\nlistener 1883 0.0.0.0\nallow_anonymous false\npassword_file /var/lib/mosquitto/passwd\n' \
		>"$R/etc/mosquitto/mosquitto.conf"
	mkdir -p "$R/var/lib/mosquitto"
	echo 'z2m:$7$101$livehash' >"$R/var/lib/mosquitto/passwd"
	rm -rf "$R/opt/zigdash-tunnel/etc" "$R/var/lib/opkg"
	chmod 755 "$R/opt/zigdash-tunnel"
	chmod 644 "$R/opt/zigdash-tunnel/token"
	B=$TOP/b$N
	mkdir -p "$B"
	cp "$SEED_DIR/build.sh" "$SEED_DIR/repair.sh" "$SEED_DIR/cutoff.sh" "$SEED_DIR/zigdash-tunnel.openrc" "$B/"
}
live_hub
echo old >"$R/mnt/user/.factory-seed/zigdash-tunnel_20260101.000000_x.ipk"
echo skeleton >"$R/mnt/user/.factory-seed/user-skeleton.tar"
out=$(sh "$B/build.sh" 2>&1)
rc=$?
t "bd exit 0 ($out)" [ $rc -eq 0 ]
set -- "$R"/mnt/user/.factory-seed/zigdash-tunnel_*.ipk
ipk=$1
t "bd one package" [ $# -eq 1 ]
t "bd old package gone" [ ! -e "$R/mnt/user/.factory-seed/zigdash-tunnel_20260101.000000_x.ipk" ]
t "bd other seed files kept" has "$R/mnt/user/.factory-seed/user-skeleton.tar" skeleton
t "bd package mode" [ "$(mode "$ipk")" = -rw------- ]
t "bd prints the package's sum" sh -c "echo '$out' | grep -q \"^sha256    $(sha256sum <"$ipk" | cut -d' ' -f1)\""
f "bd prints no secret" sh -c "echo '$out' | grep -qE 'invented-token|liveuser|liveroot|livehash'"
t "bd saved hashes: user" has "$R/opt/zigdash-tunnel/etc/shadow.keep" 'smlight:$5$liveuser$FFFF'
t "bd saved hashes: root" has "$R/opt/zigdash-tunnel/etc/shadow.keep" 'root:$5$liveroot$EEEE'
t "bd saved hashes: two lines only" [ "$(wc -l <"$R/opt/zigdash-tunnel/etc/shadow.keep")" -eq 2 ]
t "bd saved folder mode" [ "$(mode "$R/opt/zigdash-tunnel/etc")" = drwx------ ]
t "bd token folder closed" [ "$(mode "$R/opt/zigdash-tunnel")" = drwx------ ]
t "bd token closed" [ "$(mode "$R/opt/zigdash-tunnel/token")" = -rw------- ]
t "bd hand-run copy placed" cmp "$R/opt/zigdash-tunnel/repair.sh" "$SEED_DIR/repair.sh"
f "bd no scratch folder left" sh -c "ls -d '$R'/mnt/user/.zigdash-build.*"
mkdir -p "$TOP/x"
(cd "$TOP/x" && ar x "$ipk")
t "bd archive parts, in order" [ "$(ar t "$ipk" | tr '\n' ' ')" = "debian-binary control.tar.gz data.tar.xz " ]
f "bd no half package left" sh -c "ls '$R'/mnt/user/.factory-seed/*.part"
t "bd live files given to root" has "$ZD_CALLS" "chown 0:0 $R/opt/zigdash-tunnel $R/opt/zigdash-tunnel/token"
f "bd no half-made folder left" [ -e "$R/opt/zigdash-tunnel/etc.new" ]
live_hub
sh "$B/build.sh" 2>&1 | head -n 1 >/dev/null
sleep 1
f "bd output cut short: no half-made folder" [ -e "$R/opt/zigdash-tunnel/etc.new" ]
f "bd output cut short: no scratch folder" sh -c "ls -d '$R'/mnt/user/.zigdash-build.*"
t "bd output cut short: the package is still placed" sh -c "ls '$R'/mnt/user/.factory-seed/zigdash-tunnel_*.ipk"
tar -tJvf "$TOP/x/data.tar.xz" >"$TOP/x/list"
f "bd no entry for ./ itself" grep -qE '[[:space:]]\./$' "$TOP/x/list"
t "bd /opt stays open" sh -c "grep -E '[[:space:]]\./opt/\$' '$TOP/x/list' | grep -q '^drwxr-xr-x'"
t "bd token entry closed" sh -c "grep -E 'zigdash-tunnel/token\$' '$TOP/x/list' | grep -q '^-rw-------'"
t "bd host key entry closed" sh -c "grep -E 'ssh_host_ed25519_key\$' '$TOP/x/list' | grep -q '^-rw-------'"
t "bd all owned by root" sh -c "! grep -v ' 0/0 ' '$TOP/x/list' | grep -q ."
mkdir -p "$TOP/x/c"
tar -xzf "$TOP/x/control.tar.gz" -C "$TOP/x/c"
t "bd install script is repair.sh" cmp "$TOP/x/c/postinst" "$SEED_DIR/repair.sh"
t "bd install script can run" [ -x "$TOP/x/c/postinst" ]
t "bd control names the package" has "$TOP/x/c/control" "Package: zigdash-tunnel"

# The package through a made-up reset: unpack as the hub does, then the
# install script, on a hub back at its stock state.
newroot
rm -rf "${R:?}/opt" "${R:?}/var" "${R:?}/mnt/user/ssh"
mkdir -p "$R/var/lib/opkg/info" "$TOP/x/d"
tar -xJf "$TOP/x/data.tar.xz" -C "$TOP/x/d"
mv "$TOP/x/d/opt" "$R/opt"
mv "$TOP/x/d/ssh" "$R/mnt/user/ssh"
cp -p "$TOP/x/c/postinst" "$R/var/lib/opkg/info/zigdash-tunnel.postinst"
cp -p "$TOP/x/c/openrc" "$R/var/lib/opkg/info/zigdash-tunnel.openrc"
mkbaseline 20261201_100000 block home1 1111
mkbackup 20261206_100000 block 1 home1 3333 newest
sh "$R/var/lib/opkg/info/zigdash-tunnel.postinst" configure >"$R/.out" 2>&1
t "e2e exit 0" [ $? -eq 0 ]
f "e2e nothing failed" has "$(LOG)" FAILED
t "e2e the customer's password is back" has "$R/etc/shadow" 'smlight:$5$liveuser$FFFF'
t "e2e root's password is back" has "$R/etc/shadow" 'root:$5$liveroot$EEEE'
t "e2e broker login back" has "$R/var/lib/mosquitto/passwd" livehash
t "e2e broker closed" has "$R/etc/mosquitto/mosquitto.conf" "allow_anonymous false"
t "e2e key-only" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"
t "e2e host key carried" has "$R/mnt/user/ssh/ssh_host_ed25519_key" hostkey
t "e2e data back" has "$(D)/state.json" newest
t "e2e tunnel registered" has "$ZD_CALLS" "rc-update add zigdash-tunnel default"
t "e2e the cut-off script came back too" cmp "$R/opt/zigdash-tunnel/cutoff.sh" "$SEED_DIR/cutoff.sh"

live_hub
f "bd refuses a wrong program sum" sh "$B/build.sh" 0000
f "bd refused: nothing placed" sh -c "ls '$R'/mnt/user/.factory-seed/zigdash-tunnel_*.ipk"
live_hub
t "bd accepts the right program sum" sh "$B/build.sh" "$(sha256sum <"$R/opt/bin/cloudflared" | cut -d' ' -f1)"
live_hub
printf '# stock\n' >"$R/etc/mosquitto/mosquitto.conf"
f "bd refuses a broker with no login" sh "$B/build.sh"
live_hub
rm "$R/opt/zigdash-tunnel/token"
f "bd refuses a hub with no token" sh "$B/build.sh"
live_hub
rm "$R"/mnt/user/ssh/*
f "bd refuses a hub with no host keys" sh "$B/build.sh"
live_hub
rm "$B/repair.sh"
f "bd refuses to build without repair.sh" sh "$B/build.sh"
live_hub
echo 'z2m:plaintext' >"$R/var/lib/mosquitto/passwd"
f "bd refuses a broker password file a reset could not put back" sh "$B/build.sh"
f "bd refused: nothing placed" sh -c "ls '$R'/mnt/user/.factory-seed/zigdash-tunnel_*.ipk"
live_hub
sh "$B/build.sh" >/dev/null 2>&1
cp "$R/opt/zigdash-tunnel/etc/mosquitto.passwd" "$TOP/keep.good"
echo 'z2m:plaintext' >"$R/var/lib/mosquitto/passwd"
f "bd refused build" sh "$B/build.sh"
t "bd refused: the last good saved copies stay" cmp "$R/opt/zigdash-tunnel/etc/mosquitto.passwd" "$TOP/keep.good"
f "bd refused: no half-made folder" [ -e "$R/opt/zigdash-tunnel/etc.new" ]
live_hub
echo 'allow_anonymous true' >>"$R/etc/mosquitto/mosquitto.conf"
f "bd refuses a broker opened again lower down" sh "$B/build.sh"
live_hub
printf '\n' >"$R/var/lib/mosquitto/passwd"
f "bd refuses a broker password file with no user" sh "$B/build.sh"
live_hub
sed -i 's/^root:[^:]*:/root:!:/' "$R/etc/shadow"
t "bd a locked root is fine" sh "$B/build.sh"
t "bd locked root saved as locked" has "$R/opt/zigdash-tunnel/etc/shadow.keep" 'root:!'
live_hub
sed -i 's/^root:[^:]*:/root::/' "$R/etc/shadow"
f "bd refuses a root with an empty password" sh "$B/build.sh"
# Built again from the folder the first build put the scripts in.
live_hub
sh "$B/build.sh" >/dev/null 2>&1
cp "$B/build.sh" "$R/opt/zigdash-tunnel/"
sleep 1
out=$(sh "$R/opt/zigdash-tunnel/build.sh" 2>&1)
t "bd builds again from its own folder ($out)" [ $? -eq 0 ]
t "bd again: still one package" [ "$(ls "$R"/mnt/user/.factory-seed/zigdash-tunnel_*.ipk | wc -l)" -eq 1 ]
t "bd again: prints the sum" sh -c "echo '$out' | grep -q '^sha256 '"
live_hub
FAKE_YEAR=1970
export FAKE_YEAR
f "bd refuses a wrong clock" sh "$B/build.sh"
unset FAKE_YEAR
live_hub
sed -i 's/^smlight:[^:]*:/smlight:!:/' "$R/etc/shadow"
f "bd refuses a hub user with no password" sh "$B/build.sh"

# ---- cutoff.sh -------------------------------------------------------------------
# A hub in service with everything in place, after one reset: built,
# repaired, key-only.
cut_hub() {
	live_hub
	sh "$B/build.sh" >/dev/null 2>&1
	cp "$R/etc/ssh/sshd_config" "$TOP/sshd.stock"
	mkbaseline 20261201_100000 block home1 1111
	mkbackup 20261206_100000 block 1 home1 3333 newest
	mkdata "$R" block 1 home1 1111 live
	mkdir -p "$R/var/lib/opkg/info" "$R/var/log"
	for x in control list openrc postinst; do echo x >"$R/var/lib/opkg/info/zigdash-tunnel.$x"; done
	echo keep >"$R/var/lib/opkg/info/zigbee2mqtt.postinst"
	printf 'Package: nodejs\nStatus: install ok installed\n\nPackage: zigdash-tunnel\nVersion: 1\nStatus: install ok installed\n\nPackage: zigbee2mqtt\nDepends: nodejs\nStatus: install ok installed\n\n' >"$R/var/lib/opkg/status"
	echo skeleton >"$R/mnt/user/.factory-seed/user-skeleton.tar"
	echo log >"$R/var/log/zigdash-tunnel.log"
	mkdir -p "$R/etc/runlevels/default"
	: >"$R/etc/runlevels/default/zigdash-tunnel"
	hand_run
	: >"$ZD_CALLS"
}
cut_hub
t "cut starts key-only" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"
sleep 300 &
sleeper=$!
echo "$sleeper" >"$R/run/sshd.pid"
out=$(ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" 2>&1)
t "cut exit 0" [ $? -eq 0 ]
printf '%s\n' "$out" >"$TOP/cut.out"
f "cut nothing reported undone" grep -q "NOT DONE" "$TOP/cut.out"
t "cut says the key is removed" grep -q "installer's key: removed" "$TOP/cut.out"
f "cut reset package gone" sh -c "ls '$R'/mnt/user/.factory-seed/zigdash-tunnel_*.ipk"
t "cut other seed files kept" has "$R/mnt/user/.factory-seed/user-skeleton.tar" skeleton
f "cut installer's key gone" [ -e "$R/mnt/misc/factory" ]
t "cut sshd settings back to stock" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.stock"
sleep 1
f "cut sshd told to read again" kill -0 "$sleeper"
kill "$sleeper" 2>/dev/null
t "cut out of the boot" has "$ZD_CALLS" "rc-update del zigdash-tunnel default"
t "cut tunnel stopped" has "$ZD_CALLS" "rc-service zigdash-tunnel stop"
f "cut service file gone" [ -e "$R/etc/init.d/zigdash-tunnel" ]
f "cut runlevel entry gone" [ -e "$R/etc/runlevels/default/zigdash-tunnel" ]
f "cut tunnel log gone" [ -e "$R/var/log/zigdash-tunnel.log" ]
t "cut leftover tunnel process asked to end" has "$ZD_CALLS" "pkill -x cloudflared"
f "cut program gone" [ -e "$R/opt/bin/cloudflared" ]
f "cut token, saved copies and scripts gone" [ -e "$R/opt/zigdash-tunnel" ]
f "cut package's files out of the hub's list" sh -c "ls '$R'/var/lib/opkg/info/zigdash-tunnel.*"
t "cut other packages' files kept" [ -f "$R/var/lib/opkg/info/zigbee2mqtt.postinst" ]
f "cut package's entry gone" grep -q "Package: zigdash-tunnel" "$R/var/lib/opkg/status"
t "cut other entries kept" [ "$(grep -c '^Package: ' "$R/var/lib/opkg/status")" -eq 2 ]
t "cut entries still whole" has "$R/var/lib/opkg/status" "Depends: nodejs"
t "cut Zigbee data kept" has "$(D)/state.json" live
t "cut baseline kept" [ -f "$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz" ]
t "cut reset backups kept" [ -f "$R/mnt/user/.factory-backup/backup-20261206_100000.tar.xz" ]
t "cut passwords untouched" has "$R/etc/shadow" liveuser
t "cut broker untouched" has "$R/etc/mosquitto/mosquitto.conf" "allow_anonymous false"
t "cut library path kept" [ -f "$R/etc/conf.d/zigbee2mqtt" ]

# sshd refuses the restored settings: everything else is still cut.
cut_hub
SSHD_RC=1
export SSHD_RC
out=$(ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" 2>&1)
t "cut2 exit 0" [ $? -eq 0 ]
printf '%s\n' "$out" >"$TOP/cut.out"
t "cut2 says what was not done" grep -q "NOT DONE: SSH" "$TOP/cut.out"
t "cut2 sshd settings left key-only, not half-written" has "$R/etc/ssh/sshd_config" "PasswordAuthentication no"
f "cut2 key still gone" [ -e "$R/mnt/misc/factory" ]
f "cut2 token still gone" [ -e "$R/opt/zigdash-tunnel" ]
f "cut2 no temp file" sh -c "ls '$R'/etc/ssh/sshd_config.zigdash.*"
unset SSHD_RC

# Run twice, and on a hub that was never key-only.
cut_hub
ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" >/dev/null 2>&1
cp "$SEED_DIR/cutoff.sh" "$TOP/cutoff-again.sh"
out=$(ZD_CUTOFF_INLINE=1 sh "$TOP/cutoff-again.sh" 2>&1)
t "cut3 a second run is harmless" [ $? -eq 0 ]
printf '%s\n' "$out" >"$TOP/cut.out"
f "cut3 nothing reported undone" grep -q "NOT DONE" "$TOP/cut.out"
t "cut3 sshd settings still stock" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.stock"

# The real way: the last part runs in a session of its own, and lives
# through a hang-up and a kill sent to everything in the caller's session.
cut_hub
sleep 300 &
sleeper=$!
echo "$sleeper" >"$R/run/sshd.pid"
setsid sh -c 'sh "$1" >/dev/null 2>&1; trap "" HUP; kill -HUP 0; kill -TERM 0; sleep 30' _ "$R/opt/zigdash-tunnel/cutoff.sh" >/dev/null 2>&1 &
sleep 1
f "cut4 token gone at once" [ -e "$R/opt/zigdash-tunnel/token" ]
f "cut4 saved copies gone at once" [ -e "$R/opt/zigdash-tunnel/etc" ]
t "cut4 the program is still there while the tunnel runs" [ -e "$R/opt/bin/cloudflared" ]
t "cut4 sshd not told yet" kill -0 "$sleeper"
sleep 5
f "cut4 then the folder goes" [ -e "$R/opt/zigdash-tunnel" ]
f "cut4 and the program" [ -e "$R/opt/bin/cloudflared" ]
t "cut4 and the tunnel is stopped" has "$ZD_CALLS" "rc-service zigdash-tunnel stop"
f "cut4 and sshd reads its settings again" kill -0 "$sleeper"
kill "$sleeper" 2>/dev/null

# The service will not stop and the tunnel process hangs on: the
# supervisor is ended, the process is killed, and the rest still happens.
cut_hub
mkdir -p "$R/var/run" "$R/mnt/user/.zigdash-build.abc"
echo 1 >"$R/var/run/zigdash-tunnel.pid"
RC_STOP_RC=1
PGREP_RC=0
export RC_STOP_RC PGREP_RC
ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" >/dev/null 2>&1
unset RC_STOP_RC PGREP_RC
t "cut9 supervisor ended" has "$ZD_CALLS" "pkill -f [s]upervise-daemon.*zigdash-tunnel"
t "cut9 hanging process killed" has "$ZD_CALLS" "pkill -KILL -x cloudflared"
f "cut9 program still deleted" [ -e "$R/opt/bin/cloudflared" ]
f "cut9 pid file gone" [ -e "$R/var/run/zigdash-tunnel.pid" ]
f "cut9 leftover build folder gone" [ -e "$R/mnt/user/.zigdash-build.abc" ]

# The package is the only one in the hub's list.
cut_hub
printf 'Package: zigdash-tunnel\nVersion: 1\nStatus: install ok installed\n' >"$R/var/lib/opkg/status"
out=$(ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" 2>&1)
printf '%s\n' "$out" >"$TOP/cut.out"
f "cut5 nothing reported undone" grep -q "NOT DONE" "$TOP/cut.out"
f "cut5 entry gone" grep -q "zigdash-tunnel" "$R/var/lib/opkg/status"

# The list has no blank line at its end, and the package is last.
cut_hub
printf 'Package: nodejs\nStatus: install ok installed\n\nPackage: zigbee2mqtt\nDepends: nodejs\n\nPackage: zigdash-tunnel\nVersion: 1' >"$R/var/lib/opkg/status"
ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" >/dev/null 2>&1
f "cut6 entry gone" grep -q "zigdash-tunnel" "$R/var/lib/opkg/status"
t "cut6 the two others kept whole" [ "$(grep -c '^Package: \|^Depends: nodejs\|^Status: ' "$R/var/lib/opkg/status")" -eq 4 ]
t "cut6 one blank line between entries" [ "$(grep -c '^$' "$R/var/lib/opkg/status")" -eq 2 ]

# The key-only block has lost its closing line: the settings are not cut short.
cut_hub
sed -i '/^# zigdash-installer end$/d' "$R/etc/ssh/sshd_config"
cp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
out=$(ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" 2>&1)
printf '%s\n' "$out" >"$TOP/cut.out"
t "cut7 settings left as they were" cmp "$R/etc/ssh/sshd_config" "$TOP/sshd.before"
t "cut7 reported" grep -q "NOT DONE: SSH" "$TOP/cut.out"
f "cut7 the rest still cut" [ -e "$R/opt/zigdash-tunnel" ]

# The runlevel entry survives rc-update (the stub does nothing): removed anyway.
cut_hub
mkdir "$R/mnt/user/.factory-seed/zigdash-tunnel_x.ipk"
out=$(ZD_CUTOFF_INLINE=1 sh "$R/opt/zigdash-tunnel/cutoff.sh" 2>&1)
printf '%s\n' "$out" >"$TOP/cut.out"
t "cut8 a package that cannot be removed is reported" grep -q "NOT DONE: the package in the reset" "$TOP/cut.out"
t "cut8 and the summary says so" grep -q "were NOT done" "$TOP/cut.out"

# ---- bench.sh: the hub's side of prepare-hub.sh ----------------------------
# With BusyBox's own mkpasswd. The broker client is a stand-in: it refuses
# a connection without the login "u"/"p" once the made-up broker has one.
cat >"$STUBS/mosquitto_sub" <<'K'
#!/bin/sh
if grep -q '^allow_anonymous false' "$ZD_ROOT/etc/mosquitto/mosquitto.conf"; then
	[ "$(tr '\n' ' ' <"$HOME/.config/mosquitto_sub" 2>/dev/null)" = "-u u -P p " ] || {
		echo "Connection error: Connection Refused: not authorised." >&2
		exit 5
	}
fi
if [ -f "$ZD_ROOT/.running-zigbee2mqtt" ]; then echo '{"state":"online"}'; else echo '{"state":"offline"}'; fi
K
chmod 755 "$STUBS/mosquitto_sub"
BENCH=$SEED_DIR/bench.sh
# bdir: a private folder as prepare-hub.sh makes one, with the named files
bdir() {
	BD=$(mktemp -d "$TOP/zd.XXXXXX")
	for _f in "$@"; do cp "$_f" "$BD/"; done
}
benchhub() {
	newroot
	rm -rf "$R/opt/zigdash-tunnel" "$R/opt/bin/cloudflared" "$R/mnt/misc/factory/authorized_keys"
	mkdir -p "$R/var/log" "$R/etc/pam.d" "$R/tmp"
	echo 'VERSION_ID=1.0.2' >"$R/etc/os-release"
	mkdata "$R" block 1 "" "" live
}
ufield() { awk -F: -v u="$1" '$1 == u { print $2 }' "$R/etc/shadow"; }

benchhub
out=$(sh "$BENCH" facts)
t "bench facts: os" [ "$(printf '%s\n' "$out" | sed -n 's/^os=//p')" = 1.0.2 ]
t "bench facts: not prepared" [ "$(printf '%s\n' "$out" | sed -n 's/^prepared=//p')" = no ]
t "bench facts: cpu" [ "$(printf '%s\n' "$out" | sed -n 's/^cpu=//p')" = "$(uname -m)" ]
mkdir "$R/opt/zigdash-tunnel"
t "bench facts: prepared" sh -c "sh '$BENCH' facts | grep -qx prepared=yes"
rmdir "$R/opt/zigdash-tunnel"
f "bench: an unknown word is refused" sh "$BENCH" nonsense
f "bench: a folder of another name is refused" sh "$BENCH" pwcheck "$TOP"
t "bench: and it is still there" [ -d "$TOP" ]

# place
echo program >"$TOP/cloudflared"
echo tunnel-token >"$TOP/token"
echo 'ssh-ed25519 AAAAinvented hub' >"$TOP/authorized_keys"
psum=$(sha256sum <"$TOP/cloudflared" | cut -d' ' -f1)
bdir "$TOP/cloudflared" "$TOP/token" "$TOP/authorized_keys" "$SEED_DIR/repair.sh"
f "place: another sum is refused" env ZD_Z2M_SETTLE=0 sh "$BENCH" place "$BD" 0000
f "place: nothing was placed" [ -e "$R/opt/bin/cloudflared" ]
f "place: the folder is gone" [ -e "$BD" ]
echo 'not a key' >"$TOP/notkey"
bdir "$TOP/cloudflared" "$TOP/token" "$SEED_DIR/repair.sh"
cp "$TOP/notkey" "$BD/authorized_keys"
f "place: something that is not a key is refused" env ZD_Z2M_SETTLE=0 sh "$BENCH" place "$BD" "$psum"
f "place: nothing was placed (key)" [ -e "$R/mnt/misc/factory/authorized_keys" ]
bdir "$TOP/cloudflared" "$TOP/token" "$TOP/authorized_keys" "$SEED_DIR/repair.sh"
f "place: Zigbee2MQTT not running afterwards is an error" env ZD_Z2M_SETTLE=0 sh "$BENCH" place "$BD" "$psum"
: >"$R/.running-zigbee2mqtt"
bdir "$TOP/cloudflared" "$TOP/token" "$TOP/authorized_keys" "$SEED_DIR/repair.sh"
out=$(ZD_Z2M_SETTLE=0 sh "$BENCH" place "$BD" "$psum")
t "place: says placed" [ "$out" = placed ]
t "place: the program" cmp "$R/opt/bin/cloudflared" "$TOP/cloudflared"
t "place: the token, closed" [ "$(mode "$R/opt/zigdash-tunnel/token")" = -rw------- ]
t "place: the token's folder, closed" [ "$(mode "$R/opt/zigdash-tunnel")" = drwx------ ]
t "place: the key" cmp "$R/mnt/misc/factory/authorized_keys" "$TOP/authorized_keys"
t "place: the library line" grep -q '^export LD_LIBRARY_PATH=/opt/lib' "$R/etc/conf.d/zigbee2mqtt"
t "place: Zigbee2MQTT restarted through its service" has "$ZD_CALLS" "rc-service zigbee2mqtt restart"
f "place: the folder is gone afterwards" [ -e "$BD" ]

# passwords
printf 'first-password\nsecond-password\n' >"$TOP/pw"
old_u=$(ufield smlight)
old_r=$(ufield root)
before=$(wc -l <"$R/etc/shadow")
bdir "$TOP/pw"
out=$(sh "$BENCH" pwcheck "$BD")
t "pwcheck: differ before" [ "$(echo $out)" = "user=differ root=differ" ]
bdir "$TOP/pw"
out=$(ZD_PW_WAIT=2 sh "$BENCH" setpw "$BD")
t "setpw: says set" [ "$out" = set ]
case $(ufield smlight) in '$5$'*) ok ;; *) no "setpw: the hub user's field is not SHA-256" ;; esac
case $(ufield root) in '$5$'*) ok ;; *) no "setpw: root's field is not SHA-256" ;; esac
t "setpw: the fields changed" [ "$(ufield smlight)" != "$old_u" ]
t "setpw: the line count is the same" [ "$(wc -l <"$R/etc/shadow")" = "$before" ]
t "setpw: the other users are untouched" grep -q '^mosquitto:\*:19000' "$R/etc/shadow"
bdir "$TOP/pw"
f "setpw: a second one while the first waits is refused" sh "$BENCH" setpw "$BD"
sleep 4
t "setpw: without confirm the old fields are back (user)" [ "$(ufield smlight)" = "$old_u" ]
t "setpw: without confirm the old fields are back (root)" [ "$(ufield root)" = "$old_r" ]
bdir "$TOP/pw"
f "confirm: too late is refused" sh "$BENCH" confirm "$BD"
t "setpw: the hub says it put them back" [ -e "$R/run/zd-pw.restored" ]
bdir "$TOP/pw"
ZD_PW_WAIT=2 sh "$BENCH" setpw "$BD" >/dev/null
bdir "$TOP/pw"
out=$(sh "$BENCH" confirm "$BD")
t "confirm: both match" [ "$(echo $out)" = "user=match root=match" ]
new_u=$(ufield smlight)
sleep 4
t "confirm: the new fields stay" [ "$(ufield smlight)" = "$new_u" ]
f "confirm: the saved old fields are gone" [ -e "$R/run/zd-pw.old" ]
bdir "$TOP/pw"
t "confirm: again, with nothing waiting, still agrees" sh "$BENCH" confirm "$BD"
f "confirm: the way back's copy of the script is gone" [ -e "$R/run/zd-bench.sh" ]
printf 'first-password\nanother\n' >"$TOP/pw2"
bdir
cp "$TOP/pw2" "$BD/pw"
out=$(sh "$BENCH" pwcheck "$BD")
t "pwcheck: one differs" [ "$(echo $out)" = "user=match root=differ" ]
# a wrong pair is not confirmed, and the old fields come back
bdir "$TOP/pw"
ZD_PW_WAIT=2 sh "$BENCH" setpw "$BD" >/dev/null
bdir
cp "$TOP/pw2" "$BD/pw"
f "confirm: a pair that does not match is refused" sh "$BENCH" confirm "$BD"
sleep 4
t "confirm refused: the fields before it are back" [ "$(ufield smlight)" = "$new_u" ]
# a mkpasswd that gives the old DES form
mkdir "$TOP/des"
printf '#!/bin/sh\ncat >/dev/null\necho abJnvWZ7kQp1c\n' >"$TOP/des/mkpasswd"
chmod 755 "$TOP/des/mkpasswd"
bdir "$TOP/pw"
f "setpw: a hash that is not SHA-256 is refused" env PATH="$TOP/des:$PATH" sh "$BENCH" setpw "$BD"
t "setpw refused: nothing changed" [ "$(ufield smlight)" = "$new_u" ]
f "setpw refused: no saved fields left" [ -e "$R/run/zd-pw.old" ]
bdir
f "setpw: no passwords sent is refused" sh "$BENCH" setpw "$BD"
if grep -rq 'first-password\|second-password' "$R" 2>/dev/null; then no "a password in plain form is on the hub"; else ok; fi

# broker
printf '%s\n' '-u u' '-P p' >"$TOP/mq"
bdir "$TOP/mq"
out=$(sh "$BENCH" broker "$BD")
t "broker: open is seen" sh -c "printf '%s\n' '$out' | grep -qx anon=open"
printf 'allow_anonymous false\n' >"$R/etc/mosquitto/mosquitto.conf"
bdir "$TOP/mq"
out=$(sh "$BENCH" broker "$BD")
t "broker: refused, online, one device" [ "$(echo $out)" = "anon=refused z2m=online devices=1" ]
printf '%s\n' '-u u' '-P wrong' >"$TOP/mqbad"
bdir
cp "$TOP/mqbad" "$BD/mq"
out=$(sh "$BENCH" broker "$BD")
t "broker: a wrong login is offline" [ "$(echo $out)" = "anon=refused z2m=offline devices=1" ]

# repair: this run's lines only
mkdir -p "$R/opt/zigdash-tunnel"
cp "$SEED_DIR/repair.sh" "$R/opt/zigdash-tunnel/repair.sh"
echo "an older line: FAILED" >"$R/mnt/misc/factory/resets.log"
bdir
out=$(sh "$BENCH" repair "$BD")
if printf '%s\n' "$out" | grep -q 'an older line'; then no "repair: an older line is shown"; else ok; fi
t "repair: this run's lines" sh -c "printf '%s\n' '$out' | grep -q 'manual start'"

# checks
echo 'info: Adapter network matches config' >"$R/var/log/zigbee2mqtt.log"
echo 'password  required  pam_unix.so shadow nullok' >"$R/etc/pam.d/system-auth"
bdir
out=$(sh "$BENCH" checks "$BD")
line() { printf '%s\n' "$out" | sed -n "s/^$1=//p"; }
t "checks: anon" [ "$(line anon)" = refused ]
t "checks: library line" [ "$(line libline)" = yes ]
t "checks: running" [ "$(line z2m)" = running ]
t "checks: log" [ "$(line log)" = matches ]
t "checks: devices" [ "$(line devices)" = 1 ]
t "checks: no cutoff.sh yet" [ "$(line cutoff)" = no ]
t "checks: button off" [ "$(line button)" = off ]
t "checks: no package" [ "$(line package)" = none ]
t "checks: no baseline" [ "$(line baseline)" = no ]
t "checks: passwd rule" [ "$(line passwdrule)" = repaired ]
: >"$R/.running-factory-reset-button"
echo 'info: Forming from config' >>"$R/var/log/zigbee2mqtt.log"
echo 'password required pam_unix.so use_authtok' >"$R/etc/pam.d/system-auth"
echo a >"$R/mnt/user/.factory-seed/zigdash-tunnel_1_x.ipk"
bdir
out=$(sh "$BENCH" checks "$BD")
t "checks: button on" [ "$(line button)" = on ]
t "checks: a formed network" [ "$(line log)" = formed ]
t "checks: stock passwd rule" [ "$(line passwdrule)" = stock ]
t "checks: the package's sum" [ "$(line package)" = "$(sha256sum <"$R/mnt/user/.factory-seed/zigdash-tunnel_1_x.ipk" | cut -d' ' -f1)" ]
echo b >"$R/mnt/user/.factory-seed/zigdash-tunnel_2_x.ipk"
bdir
out=$(sh "$BENCH" checks "$BD")
t "checks: two packages" [ "$(line package)" = many ]
t "bench: nothing left behind" [ -z "$(ls -d "$TOP"/zd.* 2>/dev/null)" ]

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
