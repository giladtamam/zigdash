#!/bin/sh
# An encrypted backup of the verifier's database, which holds phone numbers
# (ZigGate people): a consistent copy by `sqlite3 .backup` (safe while the
# verifier runs), checked, then encrypted before it is written to the backup
# folder. The plain copy only ever sits in a private temporary folder.
#
# Run on the host, from cron or a timer, with sqlite3 and age:
#   BACKUP_DIR=/var/backups/zigdash-relay BACKUP_AGE_RECIPIENT=age1… deploy/backup-db.sh
# Settings, from the environment:
#   BACKUP_DIR             the folder the encrypted backups go to (required)
#   BACKUP_AGE_RECIPIENT   an age public key (required): encrypted with `age -r`, which
#                          authenticates what it encrypts (ChaCha20-Poly1305), so a
#                          changed backup fails to decrypt instead of restoring altered rows
#   BACKUP_KEEP_DAYS       older backups in BACKUP_DIR are deleted (30)
#   VERIFIER_DB            the database (deploy/verifier-data/verifier.db)
# age only: `openssl enc` has no authenticated mode, so BACKUP_PASS_FILE (an
# earlier openssl option) is refused rather than used. Backups it made
# (verifier-….db.enc) are still pruned after BACKUP_KEEP_DAYS; to read one:
# `openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass file:… -in verifier-….db.enc -out verifier.db`.
# Restore: `age -d -i key.txt verifier-….db.age > verifier.db`; stop the
# verifier, put it in deploy/verifier-data/, start it. Keep the age identity
# off this host: without it no backup can be read.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
db="${VERIFIER_DB:-$here/verifier-data/verifier.db}"
dest="${BACKUP_DIR:?folder for the encrypted backups}"
keep="${BACKUP_KEEP_DAYS:-30}"
[ -f "$db" ] || { echo "no database at $db"; exit 1; }
if [ -n "${BACKUP_PASS_FILE:-}" ]; then
  echo "BACKUP_PASS_FILE (openssl) is no longer used: openssl enc is unauthenticated; set BACKUP_AGE_RECIPIENT"
  exit 1
fi
[ -n "${BACKUP_AGE_RECIPIENT:-}" ] || { echo "set BACKUP_AGE_RECIPIENT: a backup is never written unencrypted"; exit 1; }
command -v age >/dev/null || { echo "age is not installed"; exit 1; }
command -v sqlite3 >/dev/null || { echo "sqlite3 is not installed"; exit 1; }

umask 077
tmp=$(mktemp -d)
out=
trap 'rm -rf "$tmp"; [ -z "$out" ] || rm -f "$out.part"' EXIT
trap 'exit 1' INT TERM
sqlite3 "$db" ".backup '$tmp/verifier.db'"
[ "$(sqlite3 "$tmp/verifier.db" 'pragma integrity_check')" = ok ] || { echo "the copy failed its integrity check"; exit 1; }

mkdir -p "$dest"
out="$dest/verifier-$(date -u +%Y%m%dT%H%M%SZ).db.age"
age -r "$BACKUP_AGE_RECIPIENT" -o "$tmp/out" "$tmp/verifier.db"
# Whole or not at all: a backup appears under its name only once written.
mv "$tmp/out" "$out.part"
mv "$out.part" "$out"
written=$out
out=
find "$dest" -maxdepth 1 -name 'verifier-*.db.age' -mtime +"$keep" -delete
find "$dest" -maxdepth 1 -name 'verifier-*.db.enc' -mtime +"$keep" -delete
echo "backup written: $written"
