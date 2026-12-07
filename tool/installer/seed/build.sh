#!/bin/sh
# Makes the seed package from this hub's live files and puts it in the
# reset's seed folder. Run on the hub, as root, from a folder that holds
# this file, repair.sh, cutoff.sh and zigdash-tunnel.openrc:
#
#   sh build.sh [sha256 the tunnel program must have]
#
# Run it again whenever something in the package changes: a new token, a
# rebuilt program, a changed password or broker login. It prints the
# package's name and SHA-256 for the customer file, and no secret.
#
# The package is never installed with opkg on a running hub, only placed.

set -eu
umask 077

R=${ZD_ROOT:-}
PATH=${PATH:+$PATH:}/usr/sbin:/usr/bin:/sbin:/bin
export PATH
HERE=$(cd "$(dirname "$0")" && pwd)

PKG=zigdash-tunnel
HUB_USER=${ZD_HUB_USER:-smlight}
USERPART=$R/mnt/user
SEED=$USERPART/.factory-seed
OURS=$R/opt/zigdash-tunnel
KEEP=$OURS/etc
PROGRAM=$R/opt/bin/cloudflared
WANT_SUM=${1:-}

die() {
	echo "build: $*" >&2
	exit 1
}
mode_of() {
	ls -ld "$1" | cut -c1-10
}
sum_of() {
	sha256sum <"$1" | cut -d' ' -f1
}

[ "$(id -u)" = 0 ] || die "run as root"
[ "$(date +%Y)" -ge 2026 ] || die "the hub's clock is wrong"
[ -d "$SEED" ] || die "no seed folder on this hub"
for f in repair.sh cutoff.sh "$PKG.openrc"; do
	[ -f "$HERE/$f" ] || die "$f is not beside this script"
done
sh -n "$HERE/repair.sh" || die "repair.sh does not parse"
sh -n "$HERE/cutoff.sh" || die "cutoff.sh does not parse"
[ -x "$PROGRAM" ] || die "the tunnel program is not installed"
[ -s "$OURS/token" ] || die "no tunnel token"
set -- "$USERPART"/ssh/ssh_host_*_key
[ -f "$1" ] || die "no saved SSH host keys"

program_sum=$(sum_of "$PROGRAM")
if [ -n "$WANT_SUM" ] && [ "$WANT_SUM" != "$program_sum" ]; then
	die "the tunnel program is not the build expected"
fi
if [ ! -s "$R/mnt/misc/factory/authorized_keys" ]; then
	echo "build: note: no installer key in /mnt/misc/factory; after a reset SSH would stay on passwords" >&2
fi

# ---- the saved copies of what /etc and /var lose at a reset -------------
# Made in a folder beside the saved copies and checked there, so a
# refused build leaves the last good copies as they were.
chmod 700 "$OURS"
chmod 600 "$OURS/token"
chown 0:0 "$OURS" "$OURS/token"
NEW=$OURS/etc.new
rm -rf "$NEW"
mkdir "$NEW"
trap 'rm -rf "$NEW"' EXIT
# PIPE too: with the output piped to a reader that stops early, the last
# lines would otherwise end this shell without its clean-up.
trap 'exit 1' INT TERM HUP PIPE

# root's field is saved whatever it is (a hash, or locked): after a reset
# root has a stock password again and may sign in over SSH.
awk -F: -v u="$HUB_USER" '$1 == u || $1 == "root" { print $1 ":" $2 }' \
	"$R/etc/shadow" >"$NEW/shadow.keep"
grep -q "^$HUB_USER:\\$" "$NEW/shadow.keep" || die "the hub user has no password"
grep -q "^root:." "$NEW/shadow.keep" || die "root has no password and is not locked"

conf=$R/etc/mosquitto/mosquitto.conf
grep -qE '^[[:space:]]*allow_anonymous[[:space:]]+false' "$conf" || die "the broker has no login yet"
if grep -qE '^[[:space:]]*allow_anonymous[[:space:]]+true' "$conf"; then
	die "the broker's settings also allow anyone"
fi
pf=$(awk '$1 == "password_file" { print $2; exit }' "$conf")
case $pf in
/*) ;;
*) die "the broker's settings name no password file" ;;
esac
[ -s "$R$pf" ] || die "the broker's password file is empty"
cp "$conf" "$NEW/mosquitto.conf"
cp "$R$pf" "$NEW/mosquitto.passwd"
# The same test the install script will make after a reset: better to
# hear it now than then.
why=$(sh "$HERE/repair.sh" check "$NEW") || die "a reset could not put this back: $why"
mkdir -p "$KEEP"
chmod 700 "$KEEP"
for f in shadow.keep mosquitto.conf mosquitto.passwd; do
	mv -f "$NEW/$f" "$KEEP/$f"
done
chmod 600 "$KEEP"/*
chown 0:0 "$KEEP" "$KEEP"/*

# ---- stage ---------------------------------------------------------------
W=$(mktemp -d "$USERPART/.zigdash-build.XXXXXX")
rmdir "$NEW" 2>/dev/null || true
trap 'rm -rf "$W" "$NEW"' EXIT
trap 'exit 1' INT TERM

mkdir -p "$W/data/opt/bin" "$W/data/opt/zigdash-tunnel/etc" "$W/data/ssh" "$W/control"
# These folders already exist on the hub; the package must not tighten them.
chmod 755 "$W/data" "$W/data/opt" "$W/data/opt/bin" "$W/data/ssh" "$W/control"
chmod 700 "$W/data/opt/zigdash-tunnel" "$W/data/opt/zigdash-tunnel/etc"

install -m 755 "$PROGRAM" "$W/data/opt/bin/cloudflared"
install -m 600 "$OURS/token" "$W/data/opt/zigdash-tunnel/token"
for f in shadow.keep mosquitto.conf mosquitto.passwd; do
	install -m 600 "$KEEP/$f" "$W/data/opt/zigdash-tunnel/etc/$f"
done
install -m 755 "$HERE/repair.sh" "$W/data/opt/zigdash-tunnel/repair.sh"
install -m 755 "$HERE/cutoff.sh" "$W/data/opt/zigdash-tunnel/cutoff.sh"
install -m 644 "$HERE/$PKG.openrc" "$W/data/opt/zigdash-tunnel/$PKG.openrc"
cp -p "$USERPART"/ssh/ssh_host_*_key* "$W/data/ssh/"
for k in "$W"/data/ssh/ssh_host_*_key; do
	chmod 600 "$k"
done

version=$(date -u +%Y%m%d.%H%M%S)
arch=$(uname -m)
ipk=${PKG}_${version}_${arch}.ipk
cat >"$W/control/control" <<EOF
Package: $PKG
Version: $version
Architecture: $arch
Maintainer: installer
Description: Installer support tunnel, with this hub's own keys and settings
Priority: optional
EOF
install -m 755 "$HERE/repair.sh" "$W/control/postinst"
install -m 644 "$HERE/$PKG.openrc" "$W/control/openrc"
chmod 644 "$W/control/control"
echo 2.0 >"$W/debian-binary"

(cd "$W/control" && tar --numeric-owner --owner=0 --group=0 -czf ../control.tar.gz .)
# ./opt and ./ssh by name: the archive must not carry an entry for "./"
# itself, whose mode would land on /mnt/user.
(cd "$W/data" && tar --numeric-owner --owner=0 --group=0 -cJf ../data.tar.xz ./opt ./ssh)
tar -tJvf "$W/data.tar.xz" >"$W/list"
if grep -qE '[[:space:]]\./$' "$W/list"; then
	die "the package would change the mode of /mnt/user"
fi
for dname in ./opt/ ./opt/bin/ ./ssh/; do
	grep -E "[[:space:]]$dname\$" "$W/list" | grep -q '^drwxr-xr-x' || die "wrong mode on $dname in the package"
done
(cd "$W" && ar r "$ipk" debian-binary control.tar.gz data.tar.xz >"$W/ar.out" 2>&1) || {
	cat "$W/ar.out" >&2
	die "the package could not be packed"
}
[ -s "$W/$ipk" ] || die "the package was not made"

# ---- try it the way a reset does: files only, into an empty root ---------
T=$W/try
mkdir -p "$T/root"
printf 'option lock_file %s/opkg.lock\n' "$T" >"$T/opkg.conf"
# With the mask a reset runs under; nothing in here is open, the scratch
# folder above it is closed.
(
	umask 022
	TMPDIR=$T opkg -f "$T/opkg.conf" -o "$T/root" --nodeps install "$W/$ipk" >"$T/out" 2>&1
) || {
	tail -n 5 "$T/out" >&2
	die "the package does not install"
}
cmp -s "$T/root/opt/bin/cloudflared" "$PROGRAM" || die "try: the program differs"
cmp -s "$T/root/opt/zigdash-tunnel/token" "$OURS/token" || die "try: the token differs"
for f in shadow.keep mosquitto.conf mosquitto.passwd; do
	cmp -s "$T/root/opt/zigdash-tunnel/etc/$f" "$KEEP/$f" || die "try: $f differs"
done
for k in "$USERPART"/ssh/ssh_host_*_key*; do
	cmp -s "$T/root/ssh/$(basename "$k")" "$k" || die "try: a host key differs"
done
for k in "$T"/root/ssh/ssh_host_*_key; do
	[ "$(mode_of "$k")" = -rw------- ] || die "try: a private host key is open"
done
cmp -s "$T/root/var/lib/opkg/info/$PKG.postinst" "$HERE/repair.sh" || die "try: the install script differs"
cmp -s "$T/root/opt/zigdash-tunnel/cutoff.sh" "$HERE/cutoff.sh" || die "try: the cut-off script differs"
cmp -s "$T/root/var/lib/opkg/info/$PKG.openrc" "$HERE/$PKG.openrc" || die "try: the service file differs"
[ "$(mode_of "$T/root/opt")" = drwxr-xr-x ] || die "try: /opt came out closed"
[ "$(mode_of "$T/root/opt/bin")" = drwxr-xr-x ] || die "try: /opt/bin came out closed"
[ "$(mode_of "$T/root/ssh")" = drwxr-xr-x ] || die "try: /ssh came out closed"
[ "$(mode_of "$T/root/opt/zigdash-tunnel")" = drwx------ ] || die "try: the token's folder is open"
[ "$(mode_of "$T/root/opt/zigdash-tunnel/etc")" = drwx------ ] || die "try: the saved copies are open"
[ "$(mode_of "$T/root/opt/zigdash-tunnel/token")" = -rw------- ] || die "try: the token is open"
grep -q "^Status: install .* unpacked\$" "$T/root/var/lib/opkg/status" || die "try: the package is not waiting for its install script"

# ---- place ---------------------------------------------------------------
# The scratch folder is on the same partition, so this is one rename:
# the seed folder never holds half a package.
chmod 600 "$W/$ipk"
chown 0:0 "$W/$ipk"
sync
mv -f "$W/$ipk" "$SEED/$ipk"
for old in "$SEED"/"$PKG"_*.ipk; do
	[ "$old" = "$SEED/$ipk" ] || rm -f "$old"
done
# The same script and service file for a hand run on this hub.
cmp -s "$HERE/repair.sh" "$OURS/repair.sh" || install -m 755 "$HERE/repair.sh" "$OURS/repair.sh"
cmp -s "$HERE/cutoff.sh" "$OURS/cutoff.sh" || install -m 755 "$HERE/cutoff.sh" "$OURS/cutoff.sh"
cmp -s "$HERE/$PKG.openrc" "$OURS/$PKG.openrc" || install -m 644 "$HERE/$PKG.openrc" "$OURS/$PKG.openrc"
chmod 755 "$OURS/repair.sh" "$OURS/cutoff.sh"
chmod 644 "$OURS/$PKG.openrc"
chown 0:0 "$OURS/repair.sh" "$OURS/cutoff.sh" "$OURS/$PKG.openrc"
sync

echo "package   $ipk"
echo "sha256    $(sum_of "$SEED/$ipk")"
echo "program   $program_sum"
echo "built     $(date -u +%Y-%m-%dT%H:%M:%SZ)"
