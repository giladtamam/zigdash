#!/bin/sh
# The hub's side of prepare-hub.sh: what the installer's computer asks a
# hub on the bench to do or to tell. prepare-hub.sh copies this file into
# a private folder on the hub for each call and runs it; it is not part
# of the reset package.
#
#   bench.sh facts               OS version, CPU, prepared or not, clock
#   bench.sh place <dir> <sha>   the tunnel program, its token and the
#                                installer's key into place; the library
#                                path; Zigbee2MQTT restarted and running
#   bench.sh pwcheck <dir>       are the two passwords in <dir>/pw the
#                                hub user's and root's?
#   bench.sh setpw <dir>         set them (SHA-256). The old fields come
#                                back by themselves unless "confirm"
#                                follows within two minutes.
#   bench.sh confirm <dir>       pwcheck, and when both match: keep them
#   bench.sh watch               (started by setpw, from a copy of this
#                                file in /run) puts the old fields back
#                                when no confirm came
#   bench.sh broker <dir>        anonymous refused? Zigbee2MQTT online
#                                with the login in <dir>/mq? devices
#   bench.sh seed <dir> <sha>    baseline.sh, then build.sh <sha>
#   bench.sh repair <dir>        repair.sh by hand; prints its log lines
#   bench.sh checks <dir>        what `prepare-hub.sh check` reads
#
# <dir> is the private folder (…/zd.XXXXXX); every call but "facts" needs
# root and deletes the folder when it ends. Secrets come in files of
# that folder, never as arguments, and nothing here prints one.

set -u
umask 077

R=${ZD_ROOT:-}
PATH=${PATH:+$PATH:}/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset XDG_CONFIG_HOME

HUB_USER=${ZD_HUB_USER:-smlight}
OURS=$R/opt/zigdash-tunnel
FACTORY=$R/mnt/misc/factory
SHADOW=$R/etc/shadow
DATA=$R/opt/zigbee2mqtt/data
OLD=$R/run/zd-pw.old
KEPT=$R/run/zd-pw.ok
BACK=$R/run/zd-pw.restored
# Made by whichever comes first, "confirm" or the way back: never both.
LOCK=$R/run/zd-pw.lock
SELF=$R/run/zd-bench.sh
D=

die() {
	echo "bench: $*" >&2
	exit 1
}

# The private folder of this call; gone when the call ends.
work() {
	[ "$(id -u)" = 0 ] || die "run as root"
	case ${1:-} in
	*/zd.??????) ;;
	*) die "no folder given" ;;
	esac
	[ -d "$1" ] || die "the folder is not there"
	D=$1
	trap 'rm -rf "${D:?}"' EXIT
	trap 'exit 1' INT TERM HUP
}

field_of() { awk -F: -v u="$1" '$1 == u { print $2 }' "$SHADOW"; }

# hash <password> [salt] : the SHA-256 form, the password on standard input
hash() {
	if [ -n "${2:-}" ]; then
		printf '%s\n' "$1" | mkpasswd -m sha256 -S "$2" -P 0
	else
		printf '%s\n' "$1" | mkpasswd -m sha256 -P 0
	fi
}

# matches <user> <password>
matches() {
	_f=$(field_of "$1")
	case $_f in
	'$5$'*'$'*) ;;
	*) return 1 ;;
	esac
	_salt=$(printf '%s' "$_f" | cut -d'$' -f3)
	[ -n "$_salt" ] && [ "$(hash "$2" "$_salt" 2>/dev/null)" = "$_f" ]
}

# put_fields <file of "user:field" lines> : those fields into /etc/shadow
put_fields() {
	_tmp=$SHADOW.zigdash.$$
	cp -p "$SHADOW" "$_tmp" || return 1
	awk -F: -v OFS=: '
		NR == FNR { h[$1] = $2; next }
		($1 in h) { $2 = h[$1]; seen[$1] = 1 }
		{ print }
		END { for (u in h) if (!(u in seen)) exit 3 }' "$1" "$SHADOW" >"$_tmp" || {
		rm -f "$_tmp"
		return 1
	}
	if [ "$(wc -l <"$_tmp")" != "$(wc -l <"$SHADOW")" ]; then
		rm -f "$_tmp"
		return 1
	fi
	mv -f "$_tmp" "$SHADOW" || {
		rm -f "$_tmp"
		return 1
	}
}

read_pw() {
	[ -s "$D/pw" ] || die "no passwords were sent"
	{
		IFS= read -r P1 || P1=
		IFS= read -r P2 || P2=
	} <"$D/pw"
	rm -f "$D/pw"
	[ -n "$P1" ] && [ -n "$P2" ] || die "two passwords are needed"
}

pwcheck() {
	u=differ
	r=differ
	matches "$HUB_USER" "$P1" && u=match
	matches root "$P2" && r=match
	echo "user=$u"
	echo "root=$r"
	[ "$u$r" = matchmatch ]
}

z2m_up() { rc-service zigbee2mqtt status >/dev/null 2>&1; }

anon() {
	mkdir -p "$D/none"
	_o=$(HOME=$D/none mosquitto_sub -h 127.0.0.1 -t zigbee2mqtt/bridge/state -C 1 -W 3 2>&1)
	_rc=$?
	if [ "$_rc" = 0 ]; then
		echo open
	else
		case $_o in
		*"not authori"*) echo refused ;;
		*) echo unknown ;;
		esac
	fi
}

devices() {
	grep -cE '"type"[[:space:]]*:[[:space:]]*"(Router|EndDevice|GreenPower)"' "$DATA/database.db" 2>/dev/null || :
}

case ${1:-} in
facts)
	echo "os=$(sed -n 's/^VERSION_ID=//p' "$R/etc/os-release" 2>/dev/null | tr -d '"' | head -n 1)"
	echo "cpu=$(uname -m)"
	if [ -e "$OURS" ]; then echo prepared=yes; else echo prepared=no; fi
	echo "clock=$(date +%s)"
	;;

place)
	work "${2:-}"
	sum=${3:-}
	for f in cloudflared token authorized_keys repair.sh; do
		[ -s "$D/$f" ] || die "$f was not sent"
	done
	[ -n "$sum" ] && [ "$(sha256sum <"$D/cloudflared" | cut -d' ' -f1)" = "$sum" ] ||
		die "the tunnel program is not the build expected; nothing was placed"
	grep -qE '^(ssh-(ed25519|rsa)|ecdsa-sha2-[a-z0-9-]+|sk-[a-z0-9@.-]+)[[:space:]]+AAAA' "$D/authorized_keys" ||
		die "that is not a public key; nothing was placed"
	# sshd reads the key as the user: its folder must stay open.
	(umask 022 && mkdir -p "$R/opt/bin" "$FACTORY") || die "the folders could not be made"
	mkdir -p "$OURS" || die "the folders could not be made"
	chmod 700 "$OURS"
	install -m 755 "$D/cloudflared" "$R/opt/bin/cloudflared" || die "the program was not placed"
	install -m 600 "$D/token" "$OURS/token" || die "the token was not placed"
	install -m 644 "$D/authorized_keys" "$FACTORY/authorized_keys" || die "the key was not placed"
	chown 0:0 "$R/opt/bin/cloudflared" "$OURS" "$OURS/token" "$FACTORY/authorized_keys"
	sh "$D/repair.sh" libpath >/dev/null || die "the library path was not set"
	grep -q '^export LD_LIBRARY_PATH=/opt/lib' "$R/etc/conf.d/zigbee2mqtt" 2>/dev/null ||
		die "the library path was not set"
	rc-service zigbee2mqtt restart >/dev/null 2>&1
	sleep "${ZD_Z2M_SETTLE:-15}"
	z2m_up || die "Zigbee2MQTT is not running after its restart"
	echo placed
	;;

pwcheck)
	work "${2:-}"
	read_pw
	pwcheck || :
	;;

setpw)
	work "${2:-}"
	read_pw
	[ ! -e "$OLD" ] || die "an earlier change is still waiting; try again in two minutes"
	h1=$(hash "$P1") || die "mkpasswd failed; nothing was changed"
	h2=$(hash "$P2") || die "mkpasswd failed; nothing was changed"
	case $h1 in '$5$'*'$'*) ;; *) die "mkpasswd did not give the SHA-256 form; nothing was changed" ;; esac
	case $h2 in '$5$'*'$'*) ;; *) die "mkpasswd did not give the SHA-256 form; nothing was changed" ;; esac
	mkdir -p "$R/run"
	rmdir "$LOCK" 2>/dev/null
	rm -f "$KEPT" "$BACK"
	awk -F: -v u="$HUB_USER" '$1 == u || $1 == "root" { print $1 ":" $2 }' "$SHADOW" >"$OLD"
	[ "$(wc -l <"$OLD" | tr -d ' ')" = 2 ] || {
		rm -f "$OLD"
		die "the hub user or root is not in the password file; nothing was changed"
	}
	# The way back, on the hub itself and started before anything is
	# changed: without "confirm" (a new sign-in and sudo with the new
	# password) the old fields return. It runs from a copy of this file,
	# in a session of its own, so it outlives this call and its sudo.
	cp "$0" "$SELF" && chmod 700 "$SELF" || {
		rm -f "$OLD"
		die "the way back could not be set up; nothing was changed"
	}
	if command -v setsid >/dev/null 2>&1; then
		setsid sh "$SELF" watch </dev/null >/dev/null 2>&1 &
	else
		sh "$SELF" watch </dev/null >/dev/null 2>&1 &
	fi
	printf '%s:%s\nroot:%s\n' "$HUB_USER" "$h1" "$h2" >"$D/new"
	put_fields "$D/new" || {
		rm -f "$OLD"
		die "the password file could not be written; nothing was changed"
	}
	echo set
	;;

watch)
	[ "$(id -u)" = 0 ] || exit 1
	trap '' HUP INT TERM
	n=0
	while [ "$n" -lt "${ZD_PW_WAIT:-120}" ]; do
		[ -e "$OLD" ] || break
		[ -e "$KEPT" ] && break
		sleep 1
		n=$((n + 1))
	done
	if [ -e "$OLD" ] && [ ! -e "$KEPT" ] && mkdir "$LOCK" 2>/dev/null; then
		put_fields "$OLD" && : >"$BACK"
		rm -f "$OLD"
	fi
	rm -f "$SELF"
	;;

confirm)
	work "${2:-}"
	read_pw
	pwcheck || exit 1
	# A change that still waits: kept only if the way back has not begun.
	if [ -e "$OLD" ]; then
		mkdir "$LOCK" 2>/dev/null || die "too late: the old passwords are being put back"
		: >"$KEPT"
		rm -f "$OLD"
	fi
	;;

broker)
	work "${2:-}"
	[ -s "$D/mq" ] || die "no broker login was sent"
	mkdir -p "$D/h/.config"
	mv "$D/mq" "$D/h/.config/mosquitto_sub"
	echo "anon=$(anon)"
	s=$(HOME=$D/h mosquitto_sub -h 127.0.0.1 -t zigbee2mqtt/bridge/state -C 1 -W 5 2>/dev/null) || s=
	case $s in
	*online*) echo z2m=online ;;
	*) echo z2m=offline ;;
	esac
	echo "devices=$(devices)"
	;;

seed)
	work "${2:-}"
	sh "$D/baseline.sh" >"$D/b.out" || die "baseline.sh refused"
	sed 's/^/b:/' "$D/b.out"
	sh "$D/build.sh" "${3:-}" >"$D/p.out" || die "build.sh refused"
	sed 's/^/p:/' "$D/p.out"
	;;

repair)
	work "${2:-}"
	log=$FACTORY/resets.log
	n=0
	[ ! -f "$log" ] || n=$(wc -l <"$log" | tr -d ' ')
	[ -f "$OURS/repair.sh" ] || die "no repair.sh on this hub (build.sh places it)"
	sh "$OURS/repair.sh" >/dev/null 2>&1
	tail -n "+$((${n:-0} + 1))" "$log" 2>/dev/null
	;;

checks)
	work "${2:-}"
	echo "anon=$(anon)"
	if grep -q '^export LD_LIBRARY_PATH=/opt/lib' "$R/etc/conf.d/zigbee2mqtt" 2>/dev/null; then
		echo libline=yes
	else
		echo libline=no
	fi
	if z2m_up; then echo z2m=running; else echo z2m=stopped; fi
	last=$(grep -E 'network matches config|Forming' "$R/var/log/zigbee2mqtt.log" 2>/dev/null | tail -n 1)
	case $last in
	*"network matches config"*) echo log=matches ;;
	'') echo log=none ;;
	*) echo log=formed ;;
	esac
	echo "devices=$(devices)"
	if [ -f "$OURS/cutoff.sh" ]; then echo cutoff=yes; else echo cutoff=no; fi
	if rc-service factory-reset-button status >/dev/null 2>&1 ||
		rc-update show default 2>/dev/null | grep -q 'factory-reset-button '; then
		echo button=on
	else
		echo button=off
	fi
	set -- "$R"/mnt/user/.factory-seed/zigdash-tunnel_*.ipk
	if [ $# = 1 ] && [ -f "$1" ]; then
		echo "package=$(sha256sum <"$1" | cut -d' ' -f1)"
	elif [ $# -gt 1 ]; then
		echo package=many
	else
		echo package=none
	fi
	b=$R/mnt/user/.factory-backup/zigdash-baseline.tar.xz
	if [ -s "$b" ] && tar -tJf "$b" >"$D/list" 2>/dev/null &&
		grep -qx 'opt/zigbee2mqtt/data/configuration.yaml' "$D/list" &&
		grep -qx 'opt/zigbee2mqtt/data/database.db' "$D/list" &&
		grep -qx 'opt/zigbee2mqtt/data/coordinator_backup.json' "$D/list"; then
		echo baseline=yes
	else
		echo baseline=no
	fi
	if [ ! -f "$R/etc/pam.d/system-auth" ]; then
		echo passwdrule=nofile
	elif grep -qE '^password[[:space:]].*use_authtok' "$R/etc/pam.d/system-auth"; then
		echo passwdrule=stock
	else
		echo passwdrule=repaired
	fi
	if grep -qx '# zigdash-installer begin' "$R/etc/ssh/sshd_config" 2>/dev/null; then
		echo keyonly=yes
	else
		echo keyonly=no
	fi
	;;

*)
	echo "bench.sh: unknown argument" >&2
	exit 2
	;;
esac
