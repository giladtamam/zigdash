#!/bin/sh
# An encrypted backup of the verifier's database, which holds phone numbers
# (ZigGate people): a consistent copy by `sqlite3 .backup` (safe while the
# verifier runs), checked, then encrypted before it is written to the backup
# folder. The plain copy only ever sits in a private temporary folder.
#
# Run on the host, from cron or a timer, with sqlite3 and age (or openssl):
#   BACKUP_DIR=/var/backups/zigdash-relay BACKUP_AGE_RECIPIENT=age1… deploy/backup-db.sh
# Settings, from the environment:
#   BACKUP_DIR             the folder the encrypted backups go to (required)
#   BACKUP_AGE_RECIPIENT   an age public key: encrypted with `age -r` (preferred), or
#   BACKUP_PASS_FILE       a file holding a passphrase: `openssl enc -aes-256-cbc -pbkdf2`
#   BACKUP_KEEP_DAYS       older backups in BACKUP_DIR are deleted (30)
#   VERIFIER_DB            the database (deploy/verifier-data/verifier.db)
# Restore: `age -d -i key.txt verifier-….db.age > verifier.db`, or
# `openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass file:… -in verifier-….db.enc -out verifier.db`;
# stop the verifier, put it in deploy/verifier-data/, start it. Keep the age
# identity or the passphrase off this host: without it no backup can be read.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
db="${VERIFIER_DB:-$here/verifier-data/verifier.db}"
dest="${BACKUP_DIR:?folder for the encrypted backups}"
keep="${BACKUP_KEEP_DAYS:-30}"
[ -f "$db" ] || { echo "no database at $db"; exit 1; }
if [ -n "${BACKUP_AGE_RECIPIENT:-}" ]; then
  command -v age >/dev/null || { echo "age is not installed"; exit 1; }
  ext=age
elif [ -n "${BACKUP_PASS_FILE:-}" ]; then
  [ -r "$BACKUP_PASS_FILE" ] || { echo "cannot read $BACKUP_PASS_FILE"; exit 1; }
  command -v openssl >/dev/null || { echo "openssl is not installed"; exit 1; }
  ext=enc
else
  echo "set BACKUP_AGE_RECIPIENT or BACKUP_PASS_FILE: a backup is never written unencrypted"
  exit 1
fi
command -v sqlite3 >/dev/null || { echo "sqlite3 is not installed"; exit 1; }

umask 077
tmp=$(mktemp -d)
out=
trap 'rm -rf "$tmp"; [ -z "$out" ] || rm -f "$out.part"' EXIT
trap 'exit 1' INT TERM
sqlite3 "$db" ".backup '$tmp/verifier.db'"
[ "$(sqlite3 "$tmp/verifier.db" 'pragma integrity_check')" = ok ] || { echo "the copy failed its integrity check"; exit 1; }

mkdir -p "$dest"
out="$dest/verifier-$(date -u +%Y%m%dT%H%M%SZ).db.$ext"
if [ "$ext" = age ]; then
  age -r "$BACKUP_AGE_RECIPIENT" -o "$tmp/out" "$tmp/verifier.db"
else
  openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -pass "file:$BACKUP_PASS_FILE" -in "$tmp/verifier.db" -out "$tmp/out"
fi
# Whole or not at all: a backup appears under its name only once written.
mv "$tmp/out" "$out.part"
mv "$out.part" "$out"
written=$out
out=
find "$dest" -maxdepth 1 -name 'verifier-*.db.age' -mtime +"$keep" -delete
find "$dest" -maxdepth 1 -name 'verifier-*.db.enc' -mtime +"$keep" -delete
echo "backup written: $written"
