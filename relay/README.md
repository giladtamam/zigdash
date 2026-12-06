# ZigDash relay (3.1)

Remote control from away for Pro (docs/design/zigdash-3.0.md §5). Two parts:

- `verifier/` — admits a Home after a Pro purchase (Google Play, checked with
  Google's API; or the App Store, whose signed transaction is checked offline
  in `apple.mjs`; `APPLE_ENVIRONMENTS=Production,Sandbox` admits TestFlight
  purchases too) and creates its
  broker logins (one role per Home, a hub login, phone logins); paired phones
  add and remove phones. A founder's code admits a Home for a number of days
  instead of a purchase (below). Tests run against a real local Mosquitto:
  `cd relay/verifier && pnpm install && pnpm test`.
- `deploy/` — Docker Compose for one host: Mosquitto 2.1.2 with dynamic
  security (8883 for hubs, WebSocket behind Caddy for phones) and the verifier.

The relay never reads device data: hubs and phones seal it with the Home's key
(hub/src/engine.js). Topic names on the relay are opaque.

## Deploying (each step needs the owner's OK; nothing here has been run)

1. DNS: `relay.zigdash.app` A record to the host (GoDaddy, owner).
2. Caddy: the host's Caddy (the grocery app's, container
   `israel-grocery-shopper-caddy-1`) imports `/etc/caddy/sites/*.caddy`, the
   host folder `/opt/caddy-sites` mounted read-only (grocery repo
   `deploy/Caddyfile` and `compose.production.yml`, from its MR !624; until a
   grocery release with it, the live Caddyfile still holds these blocks
   inline). Nothing of ZigDash is in the grocery repo, and grocery deploys
   never write `/opt/caddy-sites`: whoever changes a ZigDash site file deploys
   it and reloads Caddy, from this checkout:

   ```sh
   scp relay/deploy/Caddyfile.snippet grocery-vps:/tmp/zigdash-relay.caddy
   scp tool/zigdash-chat/deploy/Caddyfile.snippet grocery-vps:/tmp/zigdash-chat.caddy
   ssh grocery-vps 'set -e; C=israel-grocery-shopper-caddy-1; cd /opt/caddy-sites
     rm -rf /root/caddy-sites.bak && mkdir -p /root/caddy-sites.bak && cp -rp ./. /root/caddy-sites.bak/
     install -m 644 /tmp/zigdash-relay.caddy /tmp/zigdash-chat.caddy . && rm /tmp/zigdash-*.caddy
     if docker exec $C caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile; then
       docker exec $C caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
     else rm -f ./*.caddy; cp -rp /root/caddy-sites.bak/. . && echo "invalid: rolled back"; exit 1; fi'
   ```

   A file that doesn't validate must never stay there: the next grocery
   deploy would restart Caddy on it and take all nine sites down. Caddy must
   be on the shared network named in `EDGE_NETWORK`; it obtains the
   certificates. Needs Caddy 2.8 or later (`log_skip` keeps the token paths
   `/l/*` and `/m/*` out of any access log).
3. Firewall: open 8883/tcp (ufw).
4. Broker admin: `mosquitto_ctrl dynsec init deploy/data/dynsec.json admin <pw>`.
5. Play: a service account with "View financial data" on the Play Console app,
   its JSON key in `deploy/secrets/play-service-account.json` (owner).
6. `deploy/.env`: `ADMIN_PASSWORD`, `EDGE_NETWORK`, `CADDY_CERT_DIR` (Caddy's
   `.../certificates/acme-v02.api.letsencrypt.org-directory/relay.zigdash.app`).
   Run `deploy/sync-certs.sh` once Caddy has the certificate, then
   `docker compose up -d --build` in `deploy/`.
7. Certificate renewals: `zigdash-relay-certs.timer` runs `sync-certs.sh` daily;
   it copies a renewed certificate and sends Mosquitto SIGHUP.
8. Backups: the verifier's database holds email addresses and phone numbers, so it is only
   ever backed up encrypted: `deploy/backup-db.sh` runs daily from root's crontab
   (03:47) with its settings in `/etc/zigdash-verifier-backup.env` (root, 600):
   `BACKUP_DIR=/var/backups/zigdash-verifier`, `BACKUP_AGE_RECIPIENT` (an age
   public key; age authenticates the backup; the identity stays off the host),
   `BACKUP_KEEP_DAYS`, and for the off-box copy `R2_ENDPOINT`, `R2_BUCKET`,
   `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` (a write key for that bucket only;
   the bucket's 30-day lock refuses deletes). Each run encrypts the database
   and Mosquitto's `data/dynsec.json` (required, checked as JSON), uploads both,
   then touches `uploaded.stamp`. Its plain copies only sit in
   `/var/backups/zigdash-verifier/tmp` (root, 700) during a run. Cron line:
   `47 3 * * * set -a; . /etc/zigdash-verifier-backup.env; set +a; { sh /opt/zigdash-relay/deploy/backup-db.sh 2>&1 || echo "backup failed"; } | logger -t zigdash-backup`
   (output: `journalctl -t zigdash-backup`). Restoring: see "Restore drill" below.
   Monitoring: `deploy/monitor.sh` runs every 5 minutes from root's crontab,
   settings in `/etc/zigdash-monitor.env` (root, 600: `TELEGRAM_BOT_TOKEN`,
   `TELEGRAM_CHAT_ID`):
   `*/5 * * * * set -a; . /etc/zigdash-monitor.env; set +a; flock -n /run/zigdash-monitor.lock sh /opt/zigdash-relay/deploy/monitor.sh 2>&1 | logger -t zigdash-monitor`
   It checks `/v1/health` through Caddy, an MQTT connect on 8883, both
   certificates (443 and 8883, at least 10 days left), email sending errors in
   the verifier's log, whether the verifier started with its email key, and the
   upload stamp's age (< 26 h). It messages the owner through @zigdash_bot: one
   alert per check an hour (after a "recovered", 3 failing runs in a row alert
   again at once), "recovered" after two passes, and a daily "alive" message at
   09:00 Israel time. Its output, with an hourly "all checks ok", is in syslog
   (`journalctl -t zigdash-monitor`). From outside, the Cloudflare Worker
   `zigdash-uptime` (`tool/uptime-worker/`, cron every 5 minutes, KV
   `zigdash-uptime`, secrets `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`) checks
   `/v1/health` the same way and sends its own 09:00 "alive", so the host being
   down alerts as well. Test: `node --test tool/uptime-worker/test/check.test.mjs`.
9. Before go-live: the legal groundwork (wayfinder ticket 11).

## Restore drill (repeat monthly)

Proves the off-box copy can be read back. Backups are only ever decrypted on
the owner's Mac (the age identity, `~/keys/verifier-backup-age.txt`, never goes
to the host); nothing here touches the running verifier or Mosquitto.

1. On the host, as root, with `/etc/zigdash-verifier-backup.env` loaded: list
   the bucket (`GET $R2_ENDPOINT/$R2_BUCKET?list-type=2`, `curl --aws-sigv4
   "aws:amz:auto:s3"`, the key passed in a `-K -` config on stdin) and download
   the newest `verifier-*.db.age` and `dynsec-*.json.age` into a root-only
   folder (e.g. `/var/backups/zigdash-verifier/drill`, mode 700). Their sha256
   should match the local copies of the same name.
2. Copy both to a private temporary folder on the Mac (`ssh host 'sudo cat …' >
   file`), then delete the host's drill folder.
3. On the Mac: `age -d -i ~/keys/verifier-backup-age.txt` each file;
   `sqlite3 verifier.db 'pragma integrity_check'` must print `ok`; count rows per
   table; parse `dynsec.json` and count `clients` and `roles` only. Print no
   names, addresses or numbers.
4. Delete the decrypted files and the `.age` copies from the Mac.

Last run 2026-12-06: integrity ok, 28 tables (people 2, homes 4, phones 8),
dynsec 15 clients and 7 roles.

To actually restore: see the header of `deploy/backup-db.sh`; restore the
database only when a migration broke it (a restore loses Homes made since).

## Founders' passes (docs/design/founders-pass.md)

Remote control and Chat for one Home, for 90 days from the day its code is
entered; then the Home is switched off (logins disabled, Chat ACLs removed),
and 90 days later deleted with its retained messages, unless upgraded to Pro.
The hourly sweep in the verifier does both.

Deploy order: the chat service first (its internal listener on 8791), then the
verifier, then the Worker.

1. The codes' key, once (mode 600, readable by the container's user, uid 1000;
   not in the database or its backups; keep a copy offline: without it no
   unused code can be entered, while Homes already admitted go on):
   `openssl rand -base64 32 | sudo install -m 600 -o 1000 -g 1000 /dev/stdin deploy/secrets/pass-secret`
2. `docker compose up -d --build` in `deploy/` (Compose sets `PASS_SECRET_FILE`,
   `CHAT_INTERNAL_URL` and `ADMIN_SOCKET`; the verifier adds its new columns
   and tables to an existing database by itself).
3. The owner's commands, from `deploy/` (codes are printed once and kept
   nowhere; dates are YYYY-MM-DD, the end of that day UTC):

   | command | what it does |
   | --- | --- |
   | `docker compose exec verifier node cli.mjs passes new --count N [--days 90] [--redeem-by D]` | N new codes (to be entered by D, default 60 days) |
   | `... passes list` | every pass by its hash prefix, with its state and Home |
   | `... passes revoke <prefix or code>` | ends the pass now; its Home is switched off at once |
   | `... passes unrevoke <prefix or code>` | its date back; the Home switched on if still in time |
   | `... passes extend <prefix or code> [--redeem-by D] [--days N]` | a later deadline, and/or N days from the day the code was entered; a Home in time again is switched on |
   | `... passes reissue <home id> [--redeem-by D]` | a new code for a lost founder's Home (same end) |
   | `... passes sweep` | the hourly sweep, now |
   | `... homes delete <home id>` | deletes any Home (a deletion request), its Chat links too |

   `--days N` counts from the day the code was entered: on a pass entered long
   ago, a small N ends it in the past, and 90 days past its end the next sweep
   deletes the Home.

## ZigGate people: support (verifier/support.mjs)

The installer's commands, from `deploy/`, each kept in the support audit log
with who ran it (`-e ZIGDASH_ADMIN=$USER` names them; without it they refuse to run):

| command | what it does |
| --- | --- |
| `docker compose exec -e ZIGDASH_ADMIN=$USER verifier node cli.mjs people show <email, number or person id>` | the person, their Homes, phones and sessions |
| `... people revoke <person, phone, email or number>` | ends their sessions; their phones wait for approval again |
| `... people delete <person, email or number>` | as Delete account in the app; not while they own a Home |
| `... people move-owner <home id> <email or number> [--remove-old] [--no-notice]` | after checking the customer's identity: that contact's person owns the Home 48 hours later, unless the owner (the warning's link) or a phone of the Home cancels; the owner gets a warning (by email, else SMS) and the Engine a notice at once. Refused while the Home's Engine doesn't answer, unless `--no-notice` (kept in the audit) |
| `... people owner-phone <home id> <phone id> [--no-notice]` | the owner's new phone (every old one lost) approved for the Home 48 hours later, told the same way and refused the same way while the Engine doesn't answer |
| `... people moves` | the pending moves |
| `... people audit [--limit N]` | the audit log, newest first |

The audit log keeps email addresses and phone numbers masked (n***@g***.com,
+97250****123); a finished move forgets the new owner's contact, and a deleted
person's contacts, id and phones leave the moves and the audit rows that name
them. Press log rows and link uses are kept 12 months; finished moves and audit
rows 24 months (the verifier deletes older ones daily).
