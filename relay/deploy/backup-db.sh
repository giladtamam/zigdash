#!/bin/sh
# An encrypted backup of the verifier's database, which holds phone numbers
# (ZigGate people): a consistent copy by `sqlite3 .backup` (safe while the
# verifier runs), checked, then encrypted before it is written to the backup
# folder. The plain copy only ever sits in a private temporary folder
# (BACKUP_DIR/tmp, root only).
#
# Run on the host, from cron or a timer, with sqlite3, age and python3:
#   BACKUP_DIR=/var/backups/zigdash-verifier BACKUP_AGE_RECIPIENT=age1… deploy/backup-db.sh
# As installed (root's crontab, settings in /etc/zigdash-verifier-backup.env):
#   47 3 * * * set -a; . /etc/zigdash-verifier-backup.env; set +a; { sh /opt/zigdash-relay/deploy/backup-db.sh 2>&1 || echo "backup failed"; } | logger -t zigdash-backup
# Settings, from the environment:
#   BACKUP_DIR             the folder the encrypted backups go to (required)
#   BACKUP_AGE_RECIPIENT   an age public key (required): encrypted with `age -r`, which
#                          authenticates what it encrypts (ChaCha20-Poly1305), so a
#                          changed backup fails to decrypt instead of restoring altered rows
#   BACKUP_KEEP_DAYS       older backups in BACKUP_DIR are deleted (30)
#   VERIFIER_DB            the database (deploy/verifier-data/verifier.db)
#   DYNSEC_JSON            Mosquitto's dynamic security file, encrypted next to the
#                          database (deploy/data/dynsec.json; it changes with every
#                          new Home and phone). Required: missing or not valid JSON,
#                          the run fails and nothing is uploaded
#   R2_ENDPOINT, R2_BUCKET, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY
#                          when all set, both encrypted files are also uploaded
#                          (S3 API, curl --aws-sigv4) to a Cloudflare R2 bucket whose
#                          30-day lock refuses deletes; only after both uploads
#                          succeed is BACKUP_DIR/uploaded.stamp touched (monitored)
# Restore: `age -d -i key.txt verifier-….db.age > verifier.db`; stop the
# verifier, put it in deploy/verifier-data/, start it. Same for
# dynsec-….json.age → deploy/data/dynsec.json (stop Mosquitto first). Keep the age identity
# off this host: without it no backup can be read.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
db="${VERIFIER_DB:-$here/verifier-data/verifier.db}"
dest="${BACKUP_DIR:?folder for the encrypted backups}"
keep="${BACKUP_KEEP_DAYS:-30}"
[ -f "$db" ] || { echo "no database at $db"; exit 1; }
[ -n "${BACKUP_AGE_RECIPIENT:-}" ] || { echo "set BACKUP_AGE_RECIPIENT: a backup is never written unencrypted"; exit 1; }
command -v age >/dev/null || { echo "age is not installed"; exit 1; }
command -v sqlite3 >/dev/null || { echo "sqlite3 is not installed"; exit 1; }
command -v python3 >/dev/null || { echo "python3 is not installed"; exit 1; }
dyn="${DYNSEC_JSON:-$here/data/dynsec.json}"
[ -f "$dyn" ] || { echo "no dynsec.json at $dyn"; exit 1; }

umask 077
mkdir -p "$dest"
mkdir -p -m 700 "$dest/tmp"
chmod 700 "$dest/tmp"
tmp=$(mktemp -d "$dest/tmp/run.XXXXXX")
out=
dynout=
# Removes a half-written backup (either file) when the run stops early.
trap 'rm -rf "$tmp"; [ -z "$out" ] || rm -f "$out.part"; [ -z "$dynout" ] || rm -f "$dynout.part"' EXIT
trap 'exit 1' INT TERM
# .timeout: wait up to 5 s for a write the verifier is doing instead of failing.
sqlite3 "$db" ".timeout 5000" ".backup '$tmp/verifier.db'"
[ "$(sqlite3 "$tmp/verifier.db" 'pragma integrity_check')" = ok ] || { echo "the copy failed its integrity check"; exit 1; }
# dynsec.json: a copy, checked as JSON, is what gets encrypted (Mosquitto may
# rewrite the file meanwhile).
cp "$dyn" "$tmp/dynsec.json"
python3 -m json.tool "$tmp/dynsec.json" >/dev/null || { echo "dynsec.json is not valid JSON"; exit 1; }

out="$dest/verifier-$(date -u +%Y%m%dT%H%M%SZ).db.age"
age -r "$BACKUP_AGE_RECIPIENT" -o "$tmp/out" "$tmp/verifier.db"
# Whole or not at all: a backup appears under its name only once written.
mv "$tmp/out" "$out.part"
mv "$out.part" "$out"
written=$out
out=
stamp=$(basename "$written" .db.age | sed 's/^verifier-//')
dynout="$dest/dynsec-$stamp.json.age"
age -r "$BACKUP_AGE_RECIPIENT" -o "$tmp/dyn" "$tmp/dynsec.json"
mv "$tmp/dyn" "$dynout.part"
mv "$dynout.part" "$dynout"
dynwritten=$dynout
dynout=
find "$dest" -maxdepth 1 \( -name 'verifier-*.db.age' -o -name 'dynsec-*.json.age' \) -mtime +"$keep" -delete
# Stray half-written files from a run that was killed (older than a day).
find "$dest" -maxdepth 1 -name '*.part' -mtime +0 -delete
find "$dest/tmp" -mindepth 1 -maxdepth 1 -mtime +0 -exec rm -rf {} +
echo "backup written: $written and $dynwritten"

# Off the box: Cloudflare R2 (EU), write key only usable for this bucket.
if [ -n "${R2_ENDPOINT:-}" ] && [ -n "${R2_BUCKET:-}" ] && [ -n "${R2_ACCESS_KEY_ID:-}" ] && [ -n "${R2_SECRET_ACCESS_KEY:-}" ]; then
  up() {
    sum=$(sha256sum "$1" | cut -d' ' -f1)
    # The key goes in a curl config read from stdin, never on the command line.
    printf 'user = "%s:%s"\n' "$R2_ACCESS_KEY_ID" "$R2_SECRET_ACCESS_KEY" |
      curl -sS -f --max-time 300 --retry 3 -K - --aws-sigv4 "aws:amz:auto:s3" \
        -H "x-amz-content-sha256: $sum" -T "$1" \
        "$R2_ENDPOINT/$R2_BUCKET/$(basename "$1")" -o /dev/null
  }
  up "$written"
  up "$dynwritten"
  touch "$dest/uploaded.stamp"
  echo "uploaded to R2: $R2_BUCKET"
fi
