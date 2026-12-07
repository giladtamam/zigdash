#!/bin/sh
# Takes the baseline copy of the Zigbee data folder: one file on the hub,
# in the folder a factory reset keeps. Run on the hub, as root, after the
# gate works and the clock is right, and again after any re-pairing or
# change of the broker login:
#
#   sh baseline.sh
#
# The copy never leaves the hub. It prints its stamp and SHA-256 for the
# customer file, and no secret.

set -eu
umask 077

R=${ZD_ROOT:-}
PATH=${PATH:+$PATH:}/usr/sbin:/usr/bin:/sbin:/bin
export PATH
HERE=$(cd "$(dirname "$0")" && pwd)

BACKUPS=$R/mnt/user/.factory-backup
OUT=$BACKUPS/zigdash-baseline.tar.xz
MEMBER=opt/zigbee2mqtt/data
DATA=$R/$MEMBER
STAMP_FILE=zigdash-baseline.stamp

die() {
	echo "baseline: $*" >&2
	exit 1
}
key_of() {
	sh "$HERE/repair.sh" netkey
}
key_ok() {
	printf '%s\n' "$1" | grep -qE '^[0-9a-fx]+(,[0-9a-fx]+){15}$'
}
has_devices() {
	grep -qE '"type"[[:space:]]*:[[:space:]]*"(Router|EndDevice|GreenPower)"'
}

[ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/repair.sh" ] || die "repair.sh is not beside this script"
# The stamp is compared with the dates in the reset backups' names.
[ "$(date +%Y)" -ge 2026 ] || die "the hub's clock is wrong"
[ -d "$BACKUPS" ] || die "no backup folder on this hub"
for f in configuration.yaml database.db coordinator_backup.json; do
	[ -s "$DATA/$f" ] || die "$f is missing from the data folder"
done
key=$(key_of <"$DATA/configuration.yaml")
key_ok "$key" || die "Zigbee2MQTT has not formed its network yet"
has_devices <"$DATA/database.db" || die "no device is paired yet"

W=$(mktemp -d "$BACKUPS/.zigdash-baseline.XXXXXX")
trap 'rm -rf "$W"' EXIT
trap 'exit 1' INT TERM

stamp=$(date +%Y%m%d_%H%M%S)
printf '%s\n' "$stamp" >"$W/$STAMP_FILE"
# Zigbee2MQTT may write while tar reads; tar then ends with 1. The copy
# is checked below either way.
rc=0
tar -cJf "$W/new.tar.xz" --exclude="$MEMBER/log" -C "$W" "$STAMP_FILE" -C "${R:-/}" "$MEMBER" 2>/dev/null || rc=$?
[ "$rc" -le 1 ] || die "the copy could not be written"

tar -tJf "$W/new.tar.xz" >"$W/list" || die "the copy cannot be read back"
for f in "$STAMP_FILE" "$MEMBER/configuration.yaml" "$MEMBER/database.db" "$MEMBER/coordinator_backup.json"; do
	grep -qxF "$f" "$W/list" || die "$f is not in the copy"
done
[ "$(tar -xJOf "$W/new.tar.xz" "$MEMBER/configuration.yaml" | key_of)" = "$key" ] || die "the copy's network key differs"
tar -xJOf "$W/new.tar.xz" "$MEMBER/database.db" | has_devices || die "the copy's device list is empty"
[ "$(tar -xJOf "$W/new.tar.xz" "$STAMP_FILE")" = "$stamp" ] || die "the copy's stamp differs"

chmod 600 "$W/new.tar.xz"
chown 0:0 "$W/new.tar.xz"
sync
mv -f "$W/new.tar.xz" "$OUT"
sync

echo "baseline  $OUT"
echo "stamp     $stamp"
echo "sha256    $(sha256sum <"$OUT" | cut -d' ' -f1)"
apps=$(grep -E "^$MEMBER/zigdash-[^/]*\.json\$" "$W/list" | sed "s#^$MEMBER/##" | tr '\n' ' ')
echo "app files ${apps:-none}"
if ! grep -qxF "$MEMBER/zigdash-remote.json" "$W/list"; then
	echo "baseline: note: taken before Remote control was turned on; take another at the house" >&2
fi
