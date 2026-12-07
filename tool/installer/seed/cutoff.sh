#!/bin/sh
# Ends the installer's access to this hub, for good. Run on the hub, as
# root; it is the one line on the customer's handover sheet:
#
#   sudo sh /opt/zigdash-tunnel/cutoff.sh
#
# It removes the support tunnel, its token and program, the installer's
# SSH key, the package a factory reset would reinstall them from, and the
# saved copies; and lets SSH take the hub's password again. Neither a
# reboot nor a factory reset brings any of it back.
#
# It leaves the Zigbee data, its baseline copy, the hub's passwords and
# the broker alone: they are the customer's.
#
# Every step is tried even if one before it fails; what failed is printed.
# Everything that can be deleted while the tunnel runs is deleted and
# checked first. The tunnel is stopped last, from a session of its own,
# so a sign-in that rides on the tunnel still sees the steps before it;
# SSH starts taking the password only after the tunnel is gone.

R=${ZD_ROOT:-}
PATH=${PATH:+$PATH:}/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 022

PKG=zigdash-tunnel
OURS=$R/opt/zigdash-tunnel
SEED=$R/mnt/user/.factory-seed
FACTORY=$R/mnt/misc/factory
INFO=$R/var/lib/opkg/info
STATUS=$R/var/lib/opkg/status
RUNLEVEL=$R/etc/runlevels/default/$PKG
MARK_BEGIN='# zigdash-installer begin'
MARK_END='# zigdash-installer end'
BAD=0

say() {
	printf '%s\n' "$*"
}
bad() {
	BAD=1
	say "NOT DONE: $*"
}
there() {
	[ -e "$1" ] || [ -L "$1" ]
}

if [ "$(id -u)" != 0 ]; then
	say "cutoff: run as root"
	exit 1
fi

# 1. What a factory reset would bring the tunnel back from.
rm -f "$SEED"/"$PKG"_*.ipk "$SEED"/"$PKG"_*.ipk.part
left=0
for x in "$SEED"/"$PKG"_*; do
	there "$x" && left=1
done
if [ "$left" = 1 ]; then bad "the package in the reset's folder"; else say "reset package: removed"; fi

# 2. The installer's key (and the reset log beside it).
rm -rf "$FACTORY"
if there "$FACTORY"; then bad "the installer's key"; else say "installer's key: removed"; fi

# 3. The tunnel's token, the saved copies of the passwords and the
# broker login, and the repair script: none is needed to stop the tunnel.
# A build cut short by a power cut may have left its scratch folder.
rm -rf "$R"/mnt/user/.zigdash-build.*
rm -rf "${OURS:?}/token" "${OURS:?}/etc" "${OURS:?}/etc.new" "${OURS:?}/repair.sh" "${OURS:?}/$PKG.openrc"
left=0
for x in "$OURS/token" "$OURS/etc" "$OURS/etc.new" "$OURS/repair.sh" "$OURS/$PKG.openrc" "$R"/mnt/user/.zigdash-build.*; do
	there "$x" && left=1
done
if [ "$left" = 1 ]; then bad "the token and the saved copies"; else say "token and saved copies: removed"; fi

# 4. SSH's settings take the hub's password again. sshd reads them only
# at the very end, once the tunnel is gone.
c=$R/etc/ssh/sshd_config
if [ -f "$c" ] && grep -qxF "$MARK_BEGIN" "$c"; then
	tmp=$c.zigdash.$$
	if cp -p "$c" "$tmp" &&
		awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
			$0 == b { skip = 1; next }
			$0 == e && skip { skip = 0; next }
			!skip { print }
			END { if (skip) exit 1 }' "$c" >"$tmp" &&
		[ -s "$tmp" ] && ! grep -qxF "$MARK_BEGIN" "$tmp" &&
		sshd -t -f "$tmp" >/dev/null 2>&1 &&
		mv -f "$tmp" "$c"; then
		say "SSH: will take the password again"
	else
		rm -f "$tmp"
		bad "SSH still refuses passwords (sign in on the hub's own page)"
	fi
else
	say "SSH: was not key-only"
fi

# 5. The tunnel out of the boot, and the package out of the hub's list
# (an OS update would otherwise run its install script again).
rc-update del "$PKG" default >/dev/null 2>&1 || true
rm -f "$RUNLEVEL"
if there "$RUNLEVEL"; then bad "the tunnel is still started at boot"; else say "tunnel: out of the boot"; fi

rm -f "$INFO/$PKG".*
left=0
for x in "$INFO/$PKG".*; do
	there "$x" && left=1
done
if [ -f "$STATUS" ] && grep -qx "Package: $PKG" "$STATUS"; then
	tmp=$STATUS.zigdash.$$
	before=$(grep -c '^Package: ' "$STATUS")
	ours=$(grep -cx "Package: $PKG" "$STATUS")
	if awk -v p="Package: $PKG" '
		/^[[:space:]]*$/ {
			if (buf != "" && !skip) printf "%s\n", buf
			buf = ""
			skip = 0
			next
		}
		{
			if ($0 == p) skip = 1
			buf = buf $0 "\n"
		}
		END { if (buf != "" && !skip) printf "%s\n", buf }' "$STATUS" >"$tmp" &&
		! grep -qx "Package: $PKG" "$tmp" &&
		[ "$(grep -c '^Package: ' "$tmp")" -eq $((before - ours)) ]; then
		mv -f "$tmp" "$STATUS" || left=1
	else
		left=1
	fi
	rm -f "$tmp"
fi
if [ "$left" = 1 ]; then bad "the package's entry in the hub's list"; else say "package entry: removed"; fi

# 6. Last, in a session of its own: stop the tunnel, delete its program,
# service file and folder (this script with it), then have sshd read its
# settings again.
# shellcheck disable=SC2016
LAST='
trap "" HUP TERM INT
R=$1
PKG=$2
sleep "$3"
running() { pgrep -x cloudflared >/dev/null 2>&1; }
rc-service "$PKG" stop >/dev/null 2>&1
pkill -f "[s]upervise-daemon.*$PKG" >/dev/null 2>&1
pkill -x cloudflared >/dev/null 2>&1
n=0
while running && [ "$n" -lt 5 ]; do
	sleep 1
	n=$((n + 1))
done
running && pkill -KILL -x cloudflared >/dev/null 2>&1
rm -f "$R/etc/init.d/$PKG" "$R/opt/bin/cloudflared" "$R/var/log/$PKG.log" "$R/var/run/$PKG.pid"
rm -rf "$R/opt/zigdash-tunnel"
pid=$(cat "$R/run/sshd.pid" 2>/dev/null)
case $pid in
"" | *[!0-9]*) ;;
*) kill -HUP "$pid" 2>/dev/null ;;
esac
sync 2>/dev/null
exit 0
'

# On the disk before anything is promised.
sync 2>/dev/null || true

if [ "$BAD" = 0 ]; then
	say "tunnel: stopping now. The installer has no way in any more."
else
	say "tunnel: stopping now. Some steps above were NOT done; tell the installer."
fi
if [ "${ZD_CUTOFF_INLINE:-}" = 1 ]; then
	sh -c "$LAST" _ "$R" "$PKG" 0
elif command -v setsid >/dev/null 2>&1; then
	setsid sh -c "$LAST" _ "$R" "$PKG" 2 </dev/null >/dev/null 2>&1 &
	# Time for it to be in its own session before this one may end.
	sleep 1
else
	(
		trap '' HUP TERM INT
		sh -c "$LAST" _ "$R" "$PKG" 2
	) </dev/null >/dev/null 2>&1 &
	sleep 1
fi
exit 0
