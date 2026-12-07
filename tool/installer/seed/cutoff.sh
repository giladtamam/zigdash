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
# The tunnel is stopped last and from a process of its own, so a session
# that rides on the tunnel still sees the steps before it.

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

if [ "$(id -u)" != 0 ]; then
	say "cutoff: run as root"
	exit 1
fi

# 1. What a factory reset would bring the tunnel back from.
rm -f "$SEED"/"$PKG"_*.ipk "$SEED"/"$PKG"_*.ipk.part
set -- "$SEED"/"$PKG"_*.ipk
if [ -e "$1" ]; then bad "the package in the reset's folder"; else say "reset package: removed"; fi

# 2. The installer's key (and the reset log beside it).
rm -rf "$FACTORY"
if [ -e "$FACTORY" ]; then bad "the installer's key"; else say "installer's key: removed"; fi

# 3. SSH takes the hub's password again.
c=$R/etc/ssh/sshd_config
if [ -f "$c" ] && grep -qxF "$MARK_BEGIN" "$c"; then
	tmp=$c.zigdash.$$
	if cp -p "$c" "$tmp" &&
		awk -v b="$MARK_BEGIN" -v e="$MARK_END" '
			$0 == b { skip = 1; next }
			$0 == e { skip = 0; next }
			!skip { print }' "$c" >"$tmp" &&
		[ -s "$tmp" ] && ! grep -qxF "$MARK_BEGIN" "$tmp" &&
		sshd -t -f "$tmp" >/dev/null 2>&1 &&
		mv -f "$tmp" "$c"; then
		say "SSH: takes the password again"
	else
		rm -f "$tmp"
		bad "SSH still refuses passwords (sign in on the hub's own page)"
	fi
else
	say "SSH: was not key-only"
fi

# 4. The tunnel out of the boot, and the package out of the hub's list
# (an OS update would otherwise run its install script again).
rc-update del "$PKG" default >/dev/null 2>&1 || true
rm -f "$INFO/$PKG".*
if [ -f "$STATUS" ] && grep -q "^Package: $PKG\$" "$STATUS"; then
	tmp=$STATUS.zigdash.$$
	if awk -v p="Package: $PKG" '
		BEGIN { RS = ""; ORS = "\n\n" }
		{ split($0, l, "\n"); if (l[1] != p) print }' "$STATUS" >"$tmp" &&
		! grep -q "^Package: $PKG\$" "$tmp" && [ -s "$tmp" ]; then
		mv -f "$tmp" "$STATUS"
	else
		rm -f "$tmp"
		bad "the package's entry in the hub's list"
	fi
fi
say "tunnel: out of the boot"

# 5. Last, apart from this session: stop the tunnel, delete its token,
# program, service file and folder (this script with it), and have sshd
# read its settings again.
last() {
	rc-service "$PKG" stop >/dev/null 2>&1
	pkill -x cloudflared >/dev/null 2>&1
	rm -f "$R/etc/init.d/$PKG" "$R/opt/bin/cloudflared" "$R/var/log/$PKG.log"
	rm -rf "$OURS"
	pid=$(cat "$R/run/sshd.pid" 2>/dev/null)
	case $pid in
	'' | *[!0-9]*) ;;
	*) kill -HUP "$pid" 2>/dev/null ;;
	esac
	sync 2>/dev/null
	return 0
}

if [ "$BAD" = 0 ]; then
	say "tunnel: stopping now. The installer has no way in any more."
else
	say "tunnel: stopping now. Some steps above were NOT done; tell the installer."
fi
if [ "${ZD_CUTOFF_INLINE:-}" = 1 ]; then
	last
else
	# A copy of this shell, cut loose from the session.
	(
		trap '' HUP
		sleep 2
		last
	) >/dev/null 2>&1 &
fi
exit 0
