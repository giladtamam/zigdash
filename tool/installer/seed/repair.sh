#!/bin/sh
# The seed package's install script, and the same file run by hand.
#
# After a factory reset the hub reinstalls every package in
# /mnt/user/.factory-seed and runs this at the first boot, before it has a
# network and so before it reinstalls Zigbee2MQTT. It puts back what the
# reset took: the support tunnel, the passwords, key-only SSH, the broker
# login and the Zigbee data.
#
#   repair.sh configure   what opkg runs after a reset: every block
#   repair.sh             by hand on a running hub: the password and broker
#                         blocks are left out (the live files are the
#                         current ones; the saved copies may be older)
#   repair.sh netkey      print the network key of a configuration.yaml
#                         read from stdin (used by baseline.sh)
#   repair.sh check [dir] are the saved copies ones a reset could put
#                         back? (used by build.sh)
#
# Rules: this file holds no secret (opkg keeps it readable by every user).
# Each block runs in its own shell, so one that fails is logged and the
# next still runs. It always ends with success. Every block is safe to
# run again.
#
# No "set -e" out here on purpose: nothing may stop the script early.
# shellcheck disable=SC2329,SC2012

R=${ZD_ROOT:-}
PATH=${PATH:+$PATH:}/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 022

PKG=zigdash-tunnel
OURS=$R/opt/zigdash-tunnel
KEEP=$OURS/etc
FACTORY=$R/mnt/misc/factory
LOG=$FACTORY/resets.log
BACKUPS=$R/mnt/user/.factory-backup
BASELINE=$BACKUPS/zigdash-baseline.tar.xz
Z2M=$R/opt/zigbee2mqtt
DATA=$Z2M/data
MEMBER=opt/zigbee2mqtt/data
STAMP_FILE=zigdash-baseline.stamp
MARK_BEGIN='# zigdash-installer begin'
MARK_END='# zigdash-installer end'

# One line to the reset log (and to stdout, which the hub keeps in its
# first-boot log). Never fails: a log that cannot be written is ignored.
# It runs in a shell of its own with "set -e" off, so a failure in here
# cannot end the block that called it.
log() {
	(
		set +e
		_line="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) $MODE $*"
		printf '%s\n' "$_line" 2>/dev/null
		mkdir -p "$FACTORY" 2>/dev/null
		{ printf '%s\n' "$_line" >>"$LOG"; } 2>/dev/null || exit 0
		# /mnt/misc is a few megabytes and also holds the installer's key.
		_n=$(wc -l <"$LOG" 2>/dev/null)
		if [ "${_n:-0}" -gt 400 ] 2>/dev/null; then
			tail -n 300 "$LOG" >"$LOG.new" 2>/dev/null && mv -f "$LOG.new" "$LOG" 2>/dev/null
			rm -f "$LOG.new" 2>/dev/null
		fi
		exit 0
	) || true
	return 0
}

fail() {
	log "  $*"
	exit 1
}

# run <number> <name>: one block in its own shell. Call it bare, never
# after "if" or before "&&": there the shell would ignore "set -e" inside.
run() {
	(
		set -e
		"block_$2"
	)
	_rc=$?
	if [ "$_rc" -eq 0 ]; then
		log "block $1 $2: ok"
	else
		log "block $1 $2: FAILED"
	fi
	return "$_rc"
}

# ---------------------------------------------------------------- block 1
# The tunnel, and the reset button's service off. Nothing below can stop it.
block_tunnel() {
	rc-update del factory-reset-button default >/dev/null 2>&1 || true
	rc-service factory-reset-button stop >/dev/null 2>&1 || true

	# The package's own folder first: it is the copy build.sh refreshes.
	src=$OURS/$PKG.openrc
	[ -f "$src" ] || src=$R/var/lib/opkg/info/$PKG.openrc
	[ -f "$src" ] || fail "tunnel: no service file"
	mkdir -p "$R/etc/init.d"
	cp -f "$src" "$R/etc/init.d/$PKG" || fail "tunnel: service file not copied"
	chmod 755 "$R/etc/init.d/$PKG"
	rc-update add "$PKG" default >/dev/null 2>&1 || log "  tunnel: adding the service to the runlevel reported an error"
	# After a reset the hub starts it itself once the network is up; a
	# start from here would pull the network up under the blocks below.
	if [ "$MODE" != reset ]; then
		rc-service "$PKG" start >/dev/null 2>&1 || true
	fi
	[ -x "$R/opt/bin/cloudflared" ] || fail "tunnel: the program is missing"
	[ -s "$OURS/token" ] || fail "tunnel: the token is missing"
}

# ---------------------------------------------------------------- block 2
# The hub's passwords (their hashes) back, so the default ones are not live.
# The saved password file: "name:field" lines only, the field a hash or a
# locked mark. An empty or broken field would open the account.
shadow_keep_ok() {
	[ -s "$1" ] || return 1
	awk -F: '
		NF != 2 || $1 !~ /^[a-z_][a-z0-9_-]*$/ { bad = 1 }
		$2 !~ /^\$[A-Za-z0-9.\/$=,+-]+$/ && $2 !~ /^[!*][A-Za-z0-9.\/$=,+!*-]*$/ { bad = 1 }
		END { exit (bad || NR == 0) }' "$1"
}

block_password() {
	f=$KEEP/shadow.keep
	sh=$R/etc/shadow
	[ -s "$f" ] || fail "password: no saved hashes"
	[ -f "$sh" ] || fail "password: no shadow file"
	shadow_keep_ok "$f" || fail "password: saved hashes not valid, nothing changed"
	tmp=$sh.zigdash.$$
	cp -p "$sh" "$tmp" || fail "password: no room for a copy"
	awk -F: -v OFS=: '
		NR == FNR { h[$1] = $2; next }
		($1 in h) { $2 = h[$1]; seen[$1] = 1 }
		{ print }
		END { for (u in h) if (!(u in seen)) exit 3 }' "$f" "$sh" >"$tmp" || {
		rm -f "$tmp"
		fail "password: a saved user is not on this hub, nothing changed"
	}
	if [ "$(wc -l <"$tmp")" != "$(wc -l <"$sh")" ]; then
		rm -f "$tmp"
		fail "password: the new file came out wrong, nothing changed"
	fi
	if cmp -s "$tmp" "$sh"; then
		rm -f "$tmp"
		return 0
	fi
	mv -f "$tmp" "$sh" || {
		rm -f "$tmp"
		fail "password: not written"
	}
	log "  password: saved hashes put back"
}

# Key-only SSH, only when the installer's key is there to sign in with.
block_sshd() {
	keys=$FACTORY/authorized_keys
	c=$R/etc/ssh/sshd_config
	if ! grep -v '^[[:space:]]*#' "$keys" 2>/dev/null |
		grep -qE '(^|[[:space:]])(ssh-(ed25519|rsa)|ecdsa-sha2-[a-z0-9-]+|sk-[a-z0-9@.-]+)[[:space:]]+AAAA'; then
		log "  sshd: no installer key, left as it is"
		return 0
	fi
	[ -f "$c" ] || fail "sshd: no settings file"
	if grep -qxF "$MARK_BEGIN" "$c"; then
		return 0
	fi
	tmp=$c.zigdash.$$
	cp -p "$c" "$tmp" || fail "sshd: no room for a copy"
	# At the top: sshd takes the first value it reads.
	{
		printf '%s\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n%s\n' "$MARK_BEGIN" "$MARK_END"
		cat "$c"
	} >"$tmp"
	# At the first boot sshd has not copied its host keys back yet, and
	# its check needs one.
	hk=
	for k in "$R"/mnt/user/ssh/ssh_host_*_key; do
		[ -f "$k" ] && hk=$k && break
	done
	err=$(sshd -t -f "$tmp" ${hk:+-h "$hk"} 2>&1) || {
		rm -f "$tmp"
		fail "sshd: the check refused the key-only lines, left as it was: $(printf '%s\n' "$err" | head -n 1 | cut -c1-120)"
	}
	mv -f "$tmp" "$c" || {
		rm -f "$tmp"
		fail "sshd: not written"
	}
	log "  sshd: key-only"
	pid=$(cat "$R/run/sshd.pid" 2>/dev/null) || pid=
	case $pid in
	'' | *[!0-9]*) ;;
	*) kill -HUP "$pid" 2>/dev/null || true ;;
	esac
}

# ---------------------------------------------------------------- block 3
# The broker: its settings and its password file, as they were.
# broker_keep_why <settings> <password file>: prints why the saved broker
# files cannot be put back, or nothing when they can.
broker_keep_why() {
	if [ ! -s "$1" ] || [ ! -s "$2" ]; then
		echo "no saved files"
		return 0
	fi
	if ! grep -qE '^[[:space:]]*allow_anonymous[[:space:]]+false' "$1" ||
		grep -qE '^[[:space:]]*allow_anonymous[[:space:]]+true' "$1"; then
		echo "saved settings allow anyone"
		return 0
	fi
	case $(awk '$1 == "password_file" { print $2; exit }' "$1") in
	*..*) echo "odd password file path" ;;
	/*) ;;
	*) echo "saved settings name no password file" ;;
	esac
	if ! grep -qE '^[^:#[:space:]]+:\$[^:[:space:]]+$' "$2" ||
		grep -vE '^[^:#[:space:]]+:\$[^:[:space:]]+$' "$2" | grep -q .; then
		echo "saved password file not valid"
	fi
	return 0
}

block_broker() {
	sc=$KEEP/mosquitto.conf
	sp=$KEEP/mosquitto.passwd
	c=$R/etc/mosquitto/mosquitto.conf
	why=$(broker_keep_why "$sc" "$sp" | head -n 1)
	[ -z "$why" ] || fail "broker: $why, nothing changed"
	pf=$(awk '$1 == "password_file" { print $2; exit }' "$sc")
	p=$R$pf
	dir=$(dirname "$p")
	changed=0

	if [ ! -d "$dir" ]; then
		mkdir -p "$dir"
		chown mosquitto:mosquitto "$dir"
	fi
	if ! cmp -s "$sp" "$p"; then
		tmp=$p.zigdash.$$
		install -m 600 "$sp" "$tmp" || fail "broker: password file not written"
		chown mosquitto:mosquitto "$tmp" || {
			rm -f "$tmp"
			fail "broker: no mosquitto user"
		}
		mv -f "$tmp" "$p"
		changed=1
	fi
	chown mosquitto:mosquitto "$p"
	chmod 600 "$p"

	if ! cmp -s "$sc" "$c"; then
		mkdir -p "$(dirname "$c")"
		if [ -f "$c" ] && [ ! -f "$c.stock" ]; then
			cp -p "$c" "$c.stock" || true
		fi
		tmp=$c.zigdash.$$
		cp "$sc" "$tmp" || fail "broker: settings not written"
		chmod 644 "$tmp"
		mv -f "$tmp" "$c"
		changed=1
	fi

	if [ "$changed" = 1 ]; then
		log "  broker: login put back"
		if rc-service mosquitto status >/dev/null 2>&1; then
			rc-service mosquitto restart >/dev/null 2>&1 || fail "broker: restart failed"
		fi
	fi
}

# ---------------------------------------------------------------- block 4
# The Zigbee data, only when the hub has none.

# member_cat <archive> <file in the data folder>: its text, or nothing.
member_cat() {
	tar -xJOf "$1" "$MEMBER/$2" 2>/dev/null || tar -xJOf "$1" "./$MEMBER/$2" 2>/dev/null || true
}

# stdin: configuration.yaml. stdout: the network key as "n,n,...", for
# the three ways it is written (a block list, an inline list, one word).
netkey() {
	awk '
	!found && /^[[:space:]]*network_key[[:space:]]*:/ {
		found = 1
		v = $0
		sub(/^[^:]*:[[:space:]]*/, "", v)
		sub(/[[:space:]]*#.*$/, "", v)
		if (v != "") {
			gsub(/[][ \t"\047]/, "", v)
			out = v
			exit
		}
		inlist = 1
		next
	}
	inlist && /^[[:space:]]*-[[:space:]]*[^[:space:]]/ {
		v = $0
		sub(/^[[:space:]]*-[[:space:]]*/, "", v)
		sub(/[[:space:]]*#.*$/, "", v)
		sub(/[[:space:]]+$/, "", v)
		out = out (out == "" ? "" : ",") v
		next
	}
	inlist && /^[[:space:]]*(#.*)?$/ { next }
	inlist { exit }
	END { if (out != "") print tolower(out) }'
}

# A real key: sixteen numbers. "GENERATE" and an empty value are not.
key_ok() {
	printf '%s\n' "$1" | grep -qE '^[0-9a-fx]+(,[0-9a-fx]+){15}$'
}

# At least one paired device: the coordinator alone is an empty network.
has_devices() {
	member_cat "$1" database.db | grep -qE '"type"[[:space:]]*:[[:space:]]*"(Router|EndDevice|GreenPower)"'
}

homeid() {
	tr -d '\n' | sed -n 's/.*"homeId"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]\{1,\}\)".*/\1/p'
}

stamp_ok() {
	case $1 in
	[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]_[0-9][0-9][0-9][0-9][0-9][0-9]) return 0 ;;
	esac
	return 1
}

# after_stamp <backup> <stamp>: was the backup made after the baseline?
# Its name and the stamp have the same form, so the text order is the
# time order. A backup named 1970 (the clock was not set) is never after.
after_stamp() {
	_t=$(basename "$1" .tar.xz)
	_t=${_t#backup-}
	stamp_ok "$2" || return 1
	stamp_ok "$_t" || return 1
	[ "$_t" != "$2" ] || return 1
	[ "$(printf '%s\n%s\n' "$2" "$_t" | sort | head -n 1)" = "$2" ]
}

# Reset backups only, newest name first. The baseline never matches.
reset_backups() {
	ls -1 "$BACKUPS"/backup-*.tar.xz 2>/dev/null | sort -r
}

# unpack <archive> <folder>: the data folder out of an archive.
unpack() {
	rm -rf "$2"
	mkdir -p "$2" || return 1
	tar -xJf "$1" -C "$2" "$MEMBER" 2>/dev/null ||
		tar -xJf "$1" -C "$2" "./$MEMBER" 2>/dev/null || return 1
	[ -d "$2/$MEMBER" ]
}

block_data() {
	if [ -f "$DATA/configuration.yaml" ]; then
		log "  data: already there, untouched"
		return 0
	fi
	[ -f "$BASELINE" ] || fail "data: no baseline copy, nothing restored"
	basekey=$(member_cat "$BASELINE" configuration.yaml | netkey)
	key_ok "$basekey" || fail "data: the baseline copy cannot be read, nothing restored"

	if [ ! -d "$Z2M" ]; then
		mkdir -p "$Z2M"
		chmod 755 "$Z2M"
	fi
	rm -rf "$Z2M"/.zigdash-restore.*
	work=$Z2M/.zigdash-restore.$$
	# However this block ends, the scratch folder (it holds the Home's
	# secrets while it exists) goes with it.
	trap 'rm -rf "$work"' EXIT
	mkdir -m 700 "$work"
	d=$work/a/$MEMBER
	used=
	extra=

	stamp=$(tar -xJOf "$BASELINE" "$STAMP_FILE" 2>/dev/null || tar -xJOf "$BASELINE" "./$STAMP_FILE" 2>/dev/null || true)

	# First choice: the newest reset backup that is this Home's network
	# with devices on it, and was made after the baseline (an older one
	# would bring back an older broker login, PIN and device list).
	for b in $(reset_backups); do
		# A baseline with no stamp cannot say what is newer: it is used itself.
		after_stamp "$b" "$stamp" || continue
		[ "$(member_cat "$b" configuration.yaml | netkey)" = "$basekey" ] || continue
		has_devices "$b" || continue
		unpack "$b" "$work/a" || continue
		[ -f "$d/configuration.yaml" ] && [ -f "$d/database.db" ] || continue
		[ "$(netkey <"$d/configuration.yaml")" = "$basekey" ] || continue
		used=$(basename "$b")
		break
	done

	# Second choice: the baseline, and over it the app's own files from
	# the newest reset backup of the same Home made after the baseline.
	if [ -z "$used" ]; then
		unpack "$BASELINE" "$work/a" || {
			rm -rf "$work"
			fail "data: the baseline copy did not unpack, nothing restored"
		}
		if [ ! -f "$d/configuration.yaml" ] || [ ! -f "$d/database.db" ]; then
			rm -rf "$work"
			fail "data: the baseline copy is not whole, nothing restored"
		fi
		used="the baseline copy"
		home=
		[ -f "$d/zigdash-remote.json" ] && home=$(homeid <"$d/zigdash-remote.json")
		if stamp_ok "$stamp" && [ -n "$home" ]; then
			for b in $(reset_backups); do
				after_stamp "$b" "$stamp" || continue
				[ "$(member_cat "$b" zigdash-remote.json | homeid)" = "$home" ] || continue
				unpack "$b" "$work/o" || continue
				n=0
				for j in "$work/o/$MEMBER"/zigdash-*.json; do
					# An empty file is a write cut short: the baseline's is better.
					[ -s "$j" ] || continue
					cp -p "$j" "$d/"
					n=$((n + 1))
				done
				extra=" with $n app files from $(basename "$b")"
				break
			done
		fi
	fi

	chown -R 1000:1000 "$d"
	# The settings file goes in last, so a restore cut short is never
	# taken for a finished one.
	mv "$d/configuration.yaml" "$d/configuration.yaml.zigdash-part"
	if [ -e "$DATA" ] || [ -L "$DATA" ]; then
		rmdir "$DATA" 2>/dev/null || mv "$DATA" "$Z2M/data.before-restore.$(date +%Y%m%d_%H%M%S).$$"
	fi
	mv "$d" "$DATA"
	mv "$DATA/configuration.yaml.zigdash-part" "$DATA/configuration.yaml"
	rm -rf "$work"
	sync 2>/dev/null || true
	log "  data: restored from $used$extra"
}

# ---------------------------------------------------------------- block 5
# The library path Zigbee2MQTT needs, as its service's environment.
block_libpath() {
	f=$R/etc/conf.d/zigbee2mqtt
	if grep -q '^export LD_LIBRARY_PATH=/opt/lib' "$f" 2>/dev/null; then
		return 0
	fi
	mkdir -p "$R/etc/conf.d"
	# shellcheck disable=SC2016
	printf '%s\n' '# zigdash-installer: node needs the libraries in /opt/lib' \
		'export LD_LIBRARY_PATH=/opt/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}' >>"$f"
}

# ------------------------------------------------------------------- main
case ${1:-} in
netkey)
	netkey
	exit 0
	;;
check)
	KEEP=${2:-$KEEP}
	shadow_keep_ok "$KEEP/shadow.keep" || {
		echo "saved password hashes not valid"
		exit 1
	}
	why=$(broker_keep_why "$KEEP/mosquitto.conf" "$KEEP/mosquitto.passwd" | head -n 1)
	[ -z "$why" ] || {
		echo "broker: $why"
		exit 1
	}
	exit 0
	;;
configure) MODE=reset ;;
*) MODE=manual ;;
esac

log "start"
run 1 tunnel
if [ "$MODE" = reset ]; then
	run 2 password
else
	log "block 2 password: left alone on a hand run"
fi
run 2 sshd
if [ "$MODE" = reset ]; then
	run 3 broker
else
	log "block 3 broker: left alone on a hand run"
fi
run 4 data
data_rc=$?
if [ "$data_rc" -eq 0 ]; then
	run 5 libpath
else
	log "block 5 libpath: left out, the data is not back"
fi
log "end"
exit 0
