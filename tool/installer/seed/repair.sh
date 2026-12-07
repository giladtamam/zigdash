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
#   repair.sh recover [n] by hand, as root, when Zigbee2MQTT has formed a
#                         NEW network (its log says "Forming from config",
#                         the devices are gone): stops Zigbee2MQTT, sets
#                         the data folder aside, puts the Home's data back
#                         as block 4 would, raises the coordinator backup's
#                         frame counter (by n, or by 1,000,000 for each
#                         day since the copy was made) and starts
#                         Zigbee2MQTT. Ends with 1 when nothing was changed.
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
# Set by "recover" only.
RAISE=
ASIDE=
RAISE_PER_DAY=1000000
# The counter is 32 bits; the adapter adds its own margin on a restore.
RAISE_CEILING=4000000000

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

# The hub's own password tool. The stock rules tell it to reuse a new
# password "from the module before", and there is none, so passwd and
# chpasswd always fail and the customer could never change the password.
# Only that one word is taken out, and only from rules of that shape.
block_passwdtool() {
	f=$R/etc/pam.d/system-auth
	[ -f "$f" ] || return 0
	# One password rule in all, counting indented ones and the optional
	# "-password" form: with a second module the word may be wanted.
	[ "$(grep -cE '^[[:space:]]*-?password[[:space:]]' "$f")" -eq 1 ] || return 0
	grep -qE '^password[[:space:]].*pam_unix\.so.*[[:space:]]use_authtok([[:space:]]|$)' "$f" || return 0
	tmp=$f.zigdash.$$
	cp -p "$f" "$tmp" || fail "password tool: no room for a copy"
	sed -E 's/^(password[[:space:]].*pam_unix\.so.*)[[:space:]]use_authtok([[:space:]]|$)/\1\2/' "$f" >"$tmp" || {
		rm -f "$tmp"
		fail "password tool: not written"
	}
	if grep -qE '^password[[:space:]].*use_authtok' "$tmp" ||
		[ "$(wc -l <"$tmp")" != "$(wc -l <"$f")" ] ||
		! grep -qE '^password[[:space:]].*pam_unix\.so' "$tmp"; then
		rm -f "$tmp"
		fail "password tool: the rules came out wrong, left as they were"
	fi
	mv -f "$tmp" "$f" || {
		rm -f "$tmp"
		fail "password tool: not written"
	}
	log "  password tool: passwd works now"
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

# fc_of <coordinator backup>: its network frame counter, or nothing when
# the file has none or more than one.
fc_of() {
	[ -f "$1" ] || return 0
	[ "$(grep -o '"frame_counter"' "$1" | wc -l)" -eq 1 ] || return 0
	tr -d '\n' <"$1" |
		sed -n 's/.*"frame_counter"[[:space:]]*:[[:space:]]*\([0-9]\{1,10\}\)[[:space:]]*[,}].*/\1/p'
}

# raise_counter <data folder> <when the copy was made>: a device drops
# every frame whose counter is not above the last one it heard, so a copy
# put back onto a coordinator that lost its network must start well above
# where the Home had got to since the copy was made.
raise_counter() {
	cb=$1/coordinator_backup.json
	fc=$(fc_of "$cb")
	[ -n "$fc" ] || fail "recover: the copy has no coordinator backup with one frame counter, nothing changed"
	if [ "$RAISE" = auto ]; then
		stamp_ok "$2" || fail "recover: the copy has no date; give the amount to raise by, nothing changed"
		[ "$(date +%Y)" -ge 2026 ] || fail "recover: the hub's clock is wrong; give the amount to raise by, nothing changed"
		then=$(date -D '%Y%m%d_%H%M%S' -d "$2" +%s 2>/dev/null) || then=
		now=$(date +%s)
		case $then in
		'' | *[!0-9]*) fail "recover: the copy's date cannot be read; give the amount to raise by, nothing changed" ;;
		esac
		[ "$now" -ge "$then" ] || fail "recover: the copy is dated after now; give the amount to raise by, nothing changed"
		add=$((((now - then) / 86400 + 1) * RAISE_PER_DAY))
	else
		add=$RAISE
	fi
	new=$((fc + add))
	[ "$new" -lt "$RAISE_CEILING" ] || fail "recover: the frame counter would pass its limit ($fc + $add), nothing changed"
	tmp=$cb.zigdash.$$
	cp -p "$cb" "$tmp" || fail "recover: no room for a copy, nothing changed"
	sed "s/\(\"frame_counter\"[[:space:]]*:[[:space:]]*\)[0-9]\{1,\}/\1$new/" "$cb" >"$tmp" || {
		rm -f "$tmp"
		fail "recover: the frame counter was not written, nothing changed"
	}
	if [ "$(fc_of "$tmp")" != "$new" ]; then
		rm -f "$tmp"
		fail "recover: the frame counter did not come out right, nothing changed"
	fi
	mv -f "$tmp" "$cb"
	raised=", frame counter $fc raised to $new"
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
	made=
	raised=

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
		# For a recover the copy must also carry a frame counter to raise.
		[ -z "$RAISE" ] || [ -n "$(fc_of "$d/coordinator_backup.json")" ] || continue
		used=$(basename "$b")
		made=${used#backup-}
		made=${made%.tar.xz}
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
		made=$stamp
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

	if [ -n "$RAISE" ]; then
		# The folder set aside may hold the app's newest files (people,
		# PIN): the same Home's are kept.
		home=
		[ -f "$d/zigdash-remote.json" ] && home=$(homeid <"$d/zigdash-remote.json")
		if [ -n "$ASIDE" ] && [ -n "$home" ] && [ -f "$ASIDE/zigdash-remote.json" ] &&
			[ "$(homeid <"$ASIDE/zigdash-remote.json")" = "$home" ]; then
			n=0
			for j in "$ASIDE"/zigdash-*.json; do
				[ -s "$j" ] || continue
				cp -p "$j" "$d/"
				n=$((n + 1))
			done
			extra="$extra, $n app files from the folder set aside"
		fi
		raise_counter "$d" "$made"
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
	log "  data: restored from $used$extra$raised"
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
recover)
	MODE=recover
	RAISE=${2:-auto}
	case $RAISE in
	auto) ;;
	'' | *[!0-9]* | 0* | ???????????*)
		echo "recover: the amount to raise by is a whole number"
		exit 1
		;;
	esac
	if [ "$(id -u)" != 0 ]; then
		echo "recover: run as root"
		exit 1
	fi
	log "start"
	if [ ! -f "$BASELINE" ]; then
		log "recover: no baseline copy, nothing changed"
		exit 1
	fi
	# Stopped first, and seen stopped: on its way down Zigbee2MQTT writes
	# its files again.
	z2m_up() {
		pgrep -f '[/]opt/bin/zigbee2mqtt' >/dev/null 2>&1 ||
			pgrep -f '[s]upervise-daemon.*zigbee2mqtt' >/dev/null 2>&1
	}
	rc-service zigbee2mqtt stop >/dev/null 2>&1
	n=0
	while z2m_up && [ "$n" -lt "${ZD_STOP_WAIT:-30}" ]; do
		sleep 1
		n=$((n + 1))
	done
	if z2m_up; then
		log "recover: Zigbee2MQTT did not stop, nothing changed"
		exit 1
	fi
	if [ -e "$DATA" ] || [ -L "$DATA" ]; then
		ASIDE=$Z2M/data.before-recover.$(date +%Y%m%d_%H%M%S).$$
		if ! mv "$DATA" "$ASIDE"; then
			log "recover: the data folder could not be set aside, nothing changed; Zigbee2MQTT is stopped"
			exit 1
		fi
	fi
	run 4 data
	data_rc=$?
	if [ "$data_rc" -ne 0 ]; then
		if [ -z "$ASIDE" ]; then
			log "recover: there was no data folder and there is none now; Zigbee2MQTT is stopped"
		elif [ ! -e "$DATA" ] && mv "$ASIDE" "$DATA"; then
			log "recover: the data folder is back as it was; Zigbee2MQTT is stopped"
		else
			log "recover: NOT put back as it was: look at $Z2M; Zigbee2MQTT is stopped"
		fi
		exit 1
	fi
	run 5 libpath
	rc-service zigbee2mqtt start >/dev/null 2>&1 || log "recover: Zigbee2MQTT did not start"
	[ -z "$ASIDE" ] || log "recover: the old folder is $ASIDE; delete it once the gate answers"
	log "recover: when the gate answers, run baseline.sh again"
	log "end"
	exit 0
	;;
libpath)
	# Block 5 alone: on a stock hub Zigbee2MQTT cannot start without it,
	# and pairing comes before the full run.
	MODE=libpath
	if [ "$(id -u)" != 0 ]; then
		echo "libpath: run as root"
		exit 1
	fi
	log "start"
	run 5 libpath
	log "end"
	exit 0
	;;
configure) MODE=reset ;;
'') MODE=manual ;;
*)
	# An unknown word must never fall through to the hand run, which
	# turns key-only SSH on.
	echo "repair.sh: unknown argument: $1" >&2
	exit 2
	;;
esac

log "start"
run 1 tunnel
if [ "$MODE" = reset ]; then
	run 2 password
else
	log "block 2 password: left alone on a hand run"
fi
run 2 passwdtool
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
